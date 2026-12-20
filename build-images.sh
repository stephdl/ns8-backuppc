#!/bin/bash

#
# Copyright (C) 2023 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

# Terminate on error
set -e

# Prepare variables for later use
images=()
# The image will be pushed to GitHub container registry
repobase="${REPOBASE:-ghcr.io/nethserver}"
# Configure the image name
reponame="backuppc"
# Node.js 25+ no longer ships Corepack, install it from npm
# renovate: datasource=npm packageName=corepack
corepack_version=0.37.0
# Base of the BackupPC image. Renovate tracks every docker.io/library/ reference
alpine_image=docker.io/library/alpine:3.25.1
# renovate: datasource=github-tags packageName=backuppc/backuppc
backuppc_version=4.4.0
# renovate: datasource=github-tags packageName=backuppc/backuppc-xs
backuppc_xs_version=0.62
# renovate: datasource=github-tags packageName=backuppc/rsync-bpc
rsync_bpc_version=3.1.3.3
# renovate: datasource=cpan packageName=Net::FTP::AutoReconnect
net_ftp_autoreconnect_version=0.3

# Run the BackupPC image with fresh volumes and check what the module and
# config.pl rely on. Any failed check stops the build, so nothing is pushed.
smoke_test() (
    set -e
    local image="$1"
    local name="backuppc-smoke-$$"
    local user="smoke"
    # A literal $ checks that the password reaches htpasswd unchanged
    # shellcheck disable=SC2016
    local pass='Sm0ke$pass'
    local port i pid newpid

    # shellcheck disable=SC2329 # called by the trap
    cleanup() {
        podman rm -f "${name}" >/dev/null 2>&1 || :
        for vol in data conf home logs; do
            podman volume rm -f "${name}-${vol}" >/dev/null 2>&1 || :
        done
    }
    trap cleanup EXIT
    fail() {
        echo "Smoke test failed: $*" 1>&2
        podman logs "${name}" 1>&2 || :
        exit 1
    }

    echo "Smoke test of ${image}..."
    podman run -d --name "${name}" \
        --cap-add NET_RAW \
        -p 127.0.0.1::80 \
        --volume "${name}-data:/var/lib/backuppc" \
        --volume "${name}-conf:/etc/backuppc" \
        --volume "${name}-home:/home/backuppc" \
        --volume "${name}-logs:/www/logs" \
        --env AUTH_METHOD=BASIC \
        --env AUTH_USER="${user}" \
        --env AUTH_PASS="${pass}" \
        --env TZ=Europe/Paris \
        --env SMTP_HOST=smtp.smoke.test \
        --env SMTP_PORT=587 \
        --env SMTP_FROM=backuppc@smoke.test \
        "${image}" >/dev/null

    wait_init() {
        for i in $(seq 1 60); do
            podman exec "${name}" test -f /run/backuppc-init.done && return 0
            sleep 1
        done
        fail "the init did not finish within 60 seconds"
    }
    wait_init
    podman exec "${name}" test -f /etc/backuppc/config.pl || fail "no /etc/backuppc/config.pl"
    port=$(podman port "${name}" 80/tcp | cut -d: -f2)

    podman exec "${name}" sh -c 'tar --version | head -1' | grep -q "GNU tar" || fail "/bin/tar is not GNU tar"
    for path in /usr/local/bin/par2 /bin/ping6 /usr/sbin/sendmail /usr/local/bin/rsync_bpc; do
        podman exec "${name}" test -x "${path}" || fail "${path} is missing"
    done
    # rsync_bpc prints its version on stderr. The 3.1.3.3 tag still says
    # 3.1.3.1 in version.h, so check the series only.
    podman exec "${name}" perl -MNet::FTP::AutoReconnect -e1 || fail "Net::FTP::AutoReconnect is missing"
    podman exec "${name}" perl -I/usr/local/BackupPC/lib -e 'use BackupPC::Xfer::Ftp; exit($BackupPC::Xfer::Ftp::FTPLibOK ? 0 : 1)' || fail "the FTP transfer method cannot load its modules"
    podman exec "${name}" /usr/local/bin/rsync_bpc --version 2>&1 | grep -q "^rsync_bpc *version 3\.1\.3\." || fail "rsync_bpc does not run or is not 3.1.3.x"

    for i in $(seq 1 30); do
        podman exec -u backuppc "${name}" /usr/local/BackupPC/bin/BackupPC_serverMesg status info 2>/dev/null | grep -q "^Got reply" && break
        [ "$i" -eq 30 ] && fail "BackupPC_serverMesg gets no reply"
        sleep 1
    done

    for i in $(seq 1 30); do
        [ "$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:${port}/index.cgi")" = 401 ] && break
        [ "$i" -eq 30 ] && fail "Apache does not answer 401 without credentials"
        sleep 1
    done
    [ "$(curl -s -o /dev/null -w '%{http_code}' -u "${user}:${pass}" "http://127.0.0.1:${port}/index.cgi")" = 200 ] || fail "Apache does not answer 200 to the basic user"
    curl -s -u "${user}:${pass}" "http://127.0.0.1:${port}/index.cgi" | grep -q BackupPC || fail "index.cgi body has no BackupPC for the basic user"

    admins_are() {
        podman exec "${name}" grep -qx "\$Conf{CgiAdminUsers} = '$1';" /etc/backuppc/config.pl || fail "$2: CgiAdminUsers is not '$1'"
    }
    admins_are "backuppc ${user}" "first start"
    podman exec "${name}" test ! -e /etc/backuppc/config.ple || fail "config.ple exists"
    podman exec "${name}" date +%Z | grep -Eqx 'CET|CEST' || fail "the container time does not follow TZ"
    podman exec "${name}" grep -qx "host smtp.smoke.test" /etc/msmtprc || fail "msmtprc has no SMTP_HOST"
    # BackupPC sends with -f backuppc: msmtp must keep its own sender
    podman exec -u backuppc "${name}" /usr/sbin/sendmail --pretend -t -f backuppc </dev/null 2>&1 | grep -qx "from = backuppc@smoke.test" || fail "msmtp does not keep the SMTP_FROM sender"

    pid=$(podman exec "${name}" pgrep -f '/usr/local/BackupPC/bin/BackupPC$')
    podman exec "${name}" kill -9 "${pid}"
    for i in $(seq 1 30); do
        sleep 1
        newpid=$(podman exec "${name}" pgrep -f '/usr/local/BackupPC/bin/BackupPC$' || :)
        if [ -n "${newpid}" ] && [ "${newpid}" != "${pid}" ] && podman exec -u backuppc "${name}" /usr/local/BackupPC/bin/BackupPC_serverMesg status info 2>/dev/null | grep -q "^Got reply"; then
            break
        fi
        [ "$i" -eq 30 ] && fail "BackupPC is not restarted after a kill"
    done

    # An install from 6.0.4 has no managed-names file: names other than
    # "backuppc administrator" are hand edits, and survive a restart
    podman exec "${name}" rm -f /etc/backuppc/.managed-admins
    podman exec "${name}" backuppc-set-conf CgiAdminUsers "backuppc administrator john"
    # 6.0.4 also left a config.ple in the conf volume
    podman exec "${name}" cp /etc/backuppc/config.pl /etc/backuppc/config.ple
    # podman restart keeps /run, unlike the module that replaces the container
    podman exec "${name}" rm -f /run/backuppc-init.done
    podman restart "${name}" >/dev/null
    wait_init
    admins_are "backuppc ${user} john" "hand edit after restart"
    podman exec "${name}" test ! -e /etc/backuppc/config.ple || fail "the old config.ple is still there after a restart"
    podman exec "${name}" stat -c '%U %a' /etc/backuppc/.managed-admins | grep -qx "backuppc 600" || fail ".managed-admins is not backuppc 600"

    # A group replaces the list, and clearing it drops the former members
    podman exec --env AUTH_METHOD=LDAP --env BPC_ADMIN_USERS=grpuser "${name}" backuppc-set-admins >/dev/null
    admins_are "grpuser" "group set"
    podman exec --env AUTH_METHOD=LDAP --env BPC_ADMIN_USERS= "${name}" backuppc-set-admins >/dev/null
    admins_are "backuppc administrator" "group cleared"

    # A hand-added name stays, and a new AUTH_USER replaces the old one
    podman exec "${name}" backuppc-set-conf CgiAdminUsers "backuppc administrator carol"
    podman exec --env AUTH_METHOD=BASIC --env AUTH_USER=alice "${name}" backuppc-set-admins >/dev/null
    admins_are "backuppc alice carol" "basic user alice"
    podman exec --env AUTH_METHOD=BASIC --env AUTH_USER=bob "${name}" backuppc-set-admins >/dev/null
    admins_are "backuppc bob carol" "basic user bob"
    podman exec "${name}" test ! -e /etc/backuppc/config.ple || fail "config.ple exists"

    # Back up a local dir with tar, then restore it and compare: this goes
    # through BackupPC-XS, the compressed pool and the attrib files
    podman exec -i "${name}" sh -s <<'SCRIPT' || fail "the local backup and restore test failed"
set -e
bin=/usr/local/BackupPC/bin
src=/tmp/bpc-smoke-src
dst=/tmp/bpc-smoke-restore
as_backuppc() { s6-setuidgid backuppc "$@"; }
show_log() {
    cat /tmp/bpc-smoke-dump.log 1>&2 || :
    as_backuppc "$bin/BackupPC_zcat" /var/lib/backuppc/pc/localhost/XferLOG."$1".z 1>&2 || :
    exit 1
}
md5_list() { (cd "$1" && find . -type f -exec md5sum {} + | sort); }

mkdir -p "$src/sub" "$dst" /etc/backuppc/pc
chown backuppc:backuppc /etc/backuppc/pc
printf 'alpha\n' > "$src/a.txt"
head -c 300000 /dev/urandom > "$src/sub/random.bin"
printf 'accent\n' > "$src/café.txt"
chown -R backuppc:backuppc "$src" "$dst"

# No ssh: BackupPC runs tar itself, without a shell, so no + escapes
cat > /etc/backuppc/pc/localhost.pl <<'PL'
$Conf{XferMethod} = 'tar';
$Conf{TarShareName} = ['/tmp/bpc-smoke-src'];
$Conf{TarClientCmd} = '/usr/bin/env LC_ALL=C $tarPath -c -v -f - -C $shareName --totals';
$Conf{TarFullArgs} = '$fileList';
$Conf{TarIncrArgs} = '--newer=$incrDate $fileList';
$Conf{PingCmd} = '';
PL
chown backuppc:backuppc /etc/backuppc/pc/localhost.pl
printf 'localhost 0 backuppc\n' >> /etc/backuppc/hosts
# BackupPC_dump asks the daemon for the host lock, so the daemon must know
# it. The daemon may still be starting after a restart: send the reload again.
i=0
until as_backuppc "$bin/BackupPC_serverMesg" status hosts 2>/dev/null | grep -q '"localhost"'; do
    i=$((i + 1))
    [ "$i" -le 40 ] || { echo "the daemon does not know the localhost host" 1>&2; exit 1; }
    as_backuppc "$bin/BackupPC_serverMesg" server reload >/dev/null 2>&1 || :
    sleep 0.5
done

as_backuppc "$bin/BackupPC_dump" -f localhost >/tmp/bpc-smoke-dump.log 2>&1 || show_log 0
# tar --newer works on whole seconds
sleep 2
printf 'changed\n' >> "$src/a.txt"
as_backuppc "$bin/BackupPC_dump" -i localhost >/tmp/bpc-smoke-dump.log 2>&1 || show_log 1

# backups fields: 2 type, 9 nFilesNew, 11 xferErrs, 12 xferBadFile,
# 13 xferBadShare, 14 tarErrs. The incremental must store only a.txt.
awk -F'\t' '
    $1 == 0 && $2 == "full" && $11 + $12 + $13 + $14 == 0 { full = 1 }
    $1 == 1 && $2 == "incr" && $11 + $12 + $13 + $14 == 0 && $9 == 1 { incr = 1 }
    END { exit !(full && incr && NR == 2) }
' /var/lib/backuppc/pc/localhost/backups || { cat /var/lib/backuppc/pc/localhost/backups 1>&2; show_log 1; }

listing=$(as_backuppc "$bin/BackupPC_ls" -h localhost -n 1 -s "$src" -R /)
for f in /a.txt /café.txt /sub/random.bin; do
    printf '%s\n' "$listing" | grep -q " ${f} (" || { echo "BackupPC_ls does not list ${f}" 1>&2; exit 1; }
done

as_backuppc "$bin/BackupPC_tarCreate" -h localhost -n -1 -s "$src" . | as_backuppc tar -x -C "$dst"
[ "$(md5_list "$src")" = "$(md5_list "$dst")" ] || { echo "the restored files differ" 1>&2; exit 1; }
[ "$(md5_list "$dst" | wc -l)" -eq 3 ] || { echo "the restore has not 3 files" 1>&2; exit 1; }
SCRIPT

    echo "Smoke test passed"
)

echo "Build the BackupPC image..."
buildah build \
    --file backuppc-app/Containerfile \
    --build-arg ALPINE_IMAGE="${alpine_image}" \
    --build-arg BACKUPPC_VERSION="${backuppc_version}" \
    --build-arg BACKUPPC_XS_VERSION="${backuppc_xs_version}" \
    --build-arg RSYNC_BPC_VERSION="${rsync_bpc_version}" \
    --build-arg NET_FTP_AUTORECONNECT_VERSION="${net_ftp_autoreconnect_version}" \
    --tag "${repobase}/backuppc-app" \
    backuppc-app
smoke_test "${repobase}/backuppc-app"
images+=("${repobase}/backuppc-app")

# Create a new empty container image
container=$(buildah from scratch)

# Reuse existing nodebuilder-backuppc container, to speed up builds
if ! buildah containers --format "{{.ContainerName}}" | grep -q nodebuilder-backuppc; then
    echo "Pulling NodeJS runtime..."
    buildah from --name nodebuilder-backuppc -v "${PWD}:/usr/src:Z" docker.io/library/node:26.15.0-slim
    buildah run nodebuilder-backuppc sh -c "npm install -g corepack@${corepack_version} && corepack enable"
fi

# The About page shows the upstream version: take it from backuppc_version, restore the file on exit
cp ui/public/metadata.json ui/public/metadata.json.orig
trap 'mv -f ui/public/metadata.json.orig ui/public/metadata.json' EXIT
jq --arg v "${backuppc_version}" '.upstream_name |= gsub("version set automatically"; $v)' \
    ui/public/metadata.json.orig > ui/public/metadata.json

echo "Build static UI files with node..."
buildah run \
    --workingdir=/usr/src/ui \
    --env="NODE_OPTIONS=--openssl-legacy-provider" \
    nodebuilder-backuppc \
    sh -c "yarn install && yarn build"

# Add imageroot directory to the container image
buildah add "${container}" imageroot /imageroot
buildah add "${container}" ui/dist /ui
buildah config --entrypoint=/ \
    --label="org.nethserver.authorizations=traefik@node:routeadm cluster:accountconsumer" \
    --label="org.nethserver.tcp-ports-demand=1" \
    --label="org.nethserver.rootfull=0" \
    --label="org.nethserver.volumes=data" \
    --label="org.nethserver.images=${repobase}/backuppc-app:${IMAGETAG:-latest}" \
    --label="org.nethserver.min-core=3.20.1" \
    "${container}"
# Commit the image
buildah commit "${container}" "${repobase}/${reponame}"

# Append the image URL to the images array
images+=("${repobase}/${reponame}")

#
# NOTICE:
#
# It is possible to build and publish multiple images.
#
# 1. create another buildah container
# 2. add things to it and commit it
# 3. append the image url to the images array
#

#
# Setup CI when pushing to Github. 
# Warning! docker::// protocol expects lowercase letters (,,)
if [[ -n "${CI}" ]]; then
    # Set output value for Github Actions
    printf "images=%s\n" "${images[*],,}" >> "${GITHUB_OUTPUT}"
else
    # Just print info for manual push
    printf "Publish the images with:\n\n"
    for image in "${images[@],,}"; do printf "  buildah push %s docker://%s:%s\n" "${image}" "${image}" "${IMAGETAG:-latest}" ; done
    printf "\n"
fi
