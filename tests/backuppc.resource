*** Settings ***
Documentation    Shared variables and keywords of the BackupPC suites.
Library    SSHLibrary
Library    String
Resource    api.resource

*** Variables ***
${CLUSTER_USER}     admin
${CLUSTER_PASSWORD}    Nethesis,1234
${TEST_HOST}        backuppc.ns8-ci.test
${AUTH_USER}        backupadmin
${AUTH_PASS}        Nethesis,1234
${ADMIN_EMAIL}      admin@ns8-ci.test
# Two scenarios, chosen by the CI for each run:
# - install: add-module installs the image under test on a clean node, then every suite runs on it.
# - update: add-module installs the stable release of the nethforge, 15_update moves it to
#   the image under test with update-module, then the other suites run on the updated module.
${SCENARIO}         install
# Users of the OpenLDAP domain that 30_ldap creates
${LDAP_DOMAIN}      ldap.ns8-ci.test
${LDAP_ADMIN}       bpcadmin
${LDAP_USER}        bpcuser
${LDAP_OTHER}       otheruser
${LDAP_PASS}        Nethesis,1234
# Same pin as backuppc-app/Containerfile, so the node pulls an image it may already hold
${CLIENT_IMAGE}     docker.io/library/alpine:3.25.1
${CLIENT_NAME}      bpc-ci-client
${CLIENT_PORT}      10022
# The module pod reaches the node loopback at this address (slirp4netns allow_host_loopback)
${CLIENT_ADDR}      10.0.2.2
${BPC_BIN}          /usr/local/BackupPC/bin
# A samba container plays an smb server. Same image pin as the client, samba comes from apk.
${SMB_NAME}         bpc-ci-smb
${SMB_HOST}         bpc-smb
${SMB_SHARE}        bpcshare
${SMB_USER}         bpcsmb
# Alphanumeric only, so the quoting of the shell commands stays simple
${SMB_PASS}         BpcSmb2026Ci
${SMB_DIR}          /data/smb
${SMB_NONASCII}     café-été.txt
# A vsftpd container plays an ftp server. Same image pin as the client, vsftpd comes from apk.
${FTP_NAME}         bpc-ci-ftp
${FTP_HOST}         bpc-ftp
${FTP_USER}         bpcftp
${FTP_PASS}         BpcFtp2026Ci
${FTP_DIR}          /data/ftp
${FTP_PORT}         10021
${FTP_NONASCII}     café-été.txt
${CLIENT_HOST}      bpc-client
${CLIENT_TAR_HOST}  bpc-client-tar
# Pinned, small SMTP catcher with an API
${MAIL_IMAGE}       docker.io/axllent/mailpit:v1.29.1
${SMARTHOST_SAVED}  ${NONE}

*** Keywords ***
Login to cluster-admin
    New Page    https://${NODE_ADDR}/cluster-admin/
    Fill Text    text="Username"    ${CLUSTER_USER}
    Click    button >> text="Continue"
    Fill Text    text="Password"    ${CLUSTER_PASSWORD}
    Click    button >> text="Log in"
    Wait For Elements State    css=#main-content    visible    timeout=10s

Fetch page
    [Documentation]    Fetch a page through Traefik with the basic credentials
    [Arguments]    ${path}    ${credentials}=${AUTH_USER}:${AUTH_PASS}    ${expected_rc}=0
    ${output}  ${rc} =    Execute Command
    ...    curl -fkL -u '${credentials}' -H "Host: ${TEST_HOST}" 'https://127.0.0.1${path}'
    ...    return_rc=True
    Should Be Equal As Integers    ${rc}  ${expected_rc}
    RETURN    ${output}

Module environment
    [Arguments]    ${name}    ${module}=${module_id}
    ${out} =    Execute Command    runagent -m ${module} printenv ${name}
    RETURN    ${out.strip()}

Services are active
    [Arguments]    ${module}=${module_id}
    ${rc} =    Execute Command
    ...    runagent -m ${module} systemctl --user is-active backuppc.service backuppc-app.service
    ...    return_rc=True    return_stdout=False
    Should Be Equal As Integers    ${rc}    0

Enable the nethforge
    # The stable release is published there, not in the default NS8 repositories.
    # A node that has it keeps its own name for it, and it may be disabled.
    ${repos} =    Run task    cluster/list-repositories    null
    ${found} =    Evaluate    [r for r in $repos if r['url'].rstrip('/') == 'https://forge.nethserver.org/ns8/updates']
    IF    not $found
        Run task    cluster/add-repository
        ...    {"name":"nethforge","url":"https://forge.nethserver.org/ns8/updates/","status":true}
    ELSE IF    not $found[0]['status']
        Run task    cluster/alter-repository    {"name":"${found}[0][name]","status":true}
    END
    # A stale cache would not list the module
    Run task    cluster/clean-repositories-cache    null

BackupPC command
    [Documentation]    Run a shell command in the BackupPC container, as the backuppc user unless told
    ...                otherwise. The command travels as base64, so its quotes need no escaping.
    [Arguments]    ${command}    ${user}=backuppc    ${rc_expected}=0
    ${b64} =    Evaluate    base64.b64encode($command.encode()).decode()    modules=base64
    ${out}  ${err}  ${rc} =    Execute Command
    ...    runagent -m ${module_id} podman exec -u ${user} backuppc-app sh -c "$(echo ${b64} | base64 -d)"
    ...    return_stdout=True    return_stderr=True    return_rc=True
    Should Be Equal As Integers    ${rc}    ${rc_expected}    ${command}${\n}stdout: ${out}${\n}stderr: ${err}
    RETURN    ${out}

Write a file in BackupPC
    [Documentation]    Write text to a file of the BackupPC container, owned by backuppc
    [Arguments]    ${path}    ${content}
    ${b64} =    Evaluate    base64.b64encode($content.encode()).decode()    modules=base64
    BackupPC command    echo ${b64} | base64 -d > ${path} && chown backuppc:backuppc ${path}    user=root

Client command
    [Arguments]    ${command}
    ${b64} =    Evaluate    base64.b64encode($command.encode()).decode()    modules=base64
    ${out}  ${err}  ${rc} =    Execute Command
    ...    podman exec ${CLIENT_NAME} sh -c "$(echo ${b64} | base64 -d)"
    ...    return_stdout=True    return_stderr=True    return_rc=True
    Should Be Equal As Integers    ${rc}    0    ${command}${\n}stdout: ${out}${\n}stderr: ${err}
    RETURN    ${out}

Samba command
    [Arguments]    ${command}
    ${b64} =    Evaluate    base64.b64encode($command.encode()).decode()    modules=base64
    ${out}  ${err}  ${rc} =    Execute Command
    ...    podman exec ${SMB_NAME} sh -c "$(echo ${b64} | base64 -d)"
    ...    return_stdout=True    return_stderr=True    return_rc=True
    Should Be Equal As Integers    ${rc}    0    ${command}${\n}stdout: ${out}${\n}stderr: ${err}
    RETURN    ${out}

Start the samba server
    [Documentation]    A rootful alpine container with smbd, on the host network and bound to the
    ...                node loopback only. The module pod reaches it like the sshd client.
    ${running} =    Execute Command    podman ps --quiet --filter 'name=^${SMB_NAME}$'
    IF    not $running
        Execute Command    podman rm -f ${SMB_NAME}
        ${rc} =    Execute Command
        ...    podman run -d --name ${SMB_NAME} --network host ${CLIENT_IMAGE} sh -c 'apk add --no-cache samba-server samba-common-tools && mkdir -p /etc/samba ${SMB_DIR} && printf "[global]\\ninterfaces = lo\\nbind interfaces only = yes\\nsmb ports = 445\\ndisable netbios = yes\\nunix charset = UTF-8\\nmap to guest = never\\n\\n[${SMB_SHARE}]\\npath = ${SMB_DIR}\\nread only = no\\nvalid users = ${SMB_USER}\\n" > /etc/samba/smb.conf && adduser -D -H ${SMB_USER} && chown ${SMB_USER} ${SMB_DIR} && printf "${SMB_PASS}\\n${SMB_PASS}\\n" | smbpasswd -a -s ${SMB_USER} && exec smbd --foreground --no-process-group --debug-stdout'
        ...    return_rc=True    return_stdout=False
        Should Be Equal As Integers    ${rc}    0
    END
    Wait Until Keyword Succeeds    180 seconds    3 seconds    Samba command    pgrep -x smbd
    # Known content, with a sub dir and a non-ASCII name, owned by the share user
    Samba command    test -f ${SMB_DIR}/a.txt || { mkdir -p ${SMB_DIR}/sub && printf "alpha\\n" > ${SMB_DIR}/a.txt && head -c 300000 /dev/urandom > ${SMB_DIR}/sub/random.bin && printf "accent\\n" > "${SMB_DIR}/sub/${SMB_NONASCII}" && chown -R ${SMB_USER} ${SMB_DIR} ; }
    # Proves that the module pod reaches the share
    Wait Until Keyword Succeeds    60 seconds    3 seconds    BackupPC command
    ...    smbclient //${CLIENT_ADDR}/${SMB_SHARE} -U ${SMB_USER}%${SMB_PASS} -m SMB3 -c ls

Samba md5 list
    [Documentation]    md5 of every file under a dir of the share, sorted. A top dir name in
    ...                ${exclude} is skipped, to keep a restore out of the source list.
    [Arguments]    ${dir}    ${exclude}=${EMPTY}
    ${prune} =    Set Variable If    '${exclude}' != ''    -path ./${exclude} -prune -o    ${EMPTY}
    ${out} =    Samba command    cd ${dir} && find . ${prune} -type f -exec md5sum {} + | LC_ALL=C sort -k2
    RETURN    ${out}

Ftp command
    [Arguments]    ${command}
    ${b64} =    Evaluate    base64.b64encode($command.encode()).decode()    modules=base64
    ${out}  ${err}  ${rc} =    Execute Command
    ...    podman exec ${FTP_NAME} sh -c "$(echo ${b64} | base64 -d)"
    ...    return_stdout=True    return_stderr=True    return_rc=True
    Should Be Equal As Integers    ${rc}    0    ${command}${\n}stdout: ${out}${\n}stderr: ${err}
    RETURN    ${out}

Start the ftp server
    [Documentation]    A rootful alpine container with vsftpd, on the host network and bound to the
    ...                node loopback only. The module pod reaches it at the slirp host address, so
    ...                passive answers must name that address, not 127.0.0.1.
    ${running} =    Execute Command    podman ps --quiet --filter 'name=^${FTP_NAME}$'
    IF    not $running
        Execute Command    podman rm -f ${FTP_NAME}
        ${rc} =    Execute Command
        ...    podman run -d --name ${FTP_NAME} --network host ${CLIENT_IMAGE} sh -c 'apk add --no-cache vsftpd && mkdir -p /etc/vsftpd /var/run/vsftpd/empty && printf "listen=YES\\nlisten_ipv6=NO\\nlisten_address=127.0.0.1\\nlisten_port=${FTP_PORT}\\nbackground=NO\\nanonymous_enable=NO\\nlocal_enable=YES\\nwrite_enable=YES\\nlocal_umask=022\\ncheck_shell=NO\\npasv_enable=YES\\npasv_address=${CLIENT_ADDR}\\npasv_min_port=10030\\npasv_max_port=10039\\nseccomp_sandbox=NO\\nisolate=NO\\nisolate_network=NO\\n" > /etc/vsftpd/vsftpd.conf && adduser -D -h ${FTP_DIR} ${FTP_USER} && echo "${FTP_USER}:${FTP_PASS}" | chpasswd && exec vsftpd /etc/vsftpd/vsftpd.conf'
        ...    return_rc=True    return_stdout=False
        Should Be Equal As Integers    ${rc}    0
    END
    Wait Until Keyword Succeeds    180 seconds    3 seconds    Ftp command    pgrep -x vsftpd
    # Known content, with a sub dir and a non-ASCII name, owned by the ftp user
    Ftp command    test -f ${FTP_DIR}/a.txt || { mkdir -p ${FTP_DIR}/sub && printf "alpha\\n" > ${FTP_DIR}/a.txt && head -c 300000 /dev/urandom > ${FTP_DIR}/sub/random.bin && printf "accent\\n" > "${FTP_DIR}/sub/${FTP_NONASCII}" && chown -R ${FTP_USER} ${FTP_DIR} ; }
    # Proves login and a passive data connection from the module pod, through slirp
    Wait Until Keyword Succeeds    60 seconds    3 seconds    BackupPC command
    ...    perl -MNet::FTP -e '$f = Net::FTP->new("${CLIENT_ADDR}", Port => ${FTP_PORT}, Passive => 1) or die "connect"; $f->login("${FTP_USER}", "${FTP_PASS}") or die "login"; @l = $f->dir("${FTP_DIR}"); die "empty" unless @l;'

Ftp md5 list
    [Documentation]    md5 of every file under a dir of the ftp server, sorted
    [Arguments]    ${dir}
    ${out} =    Ftp command    cd ${dir} && find . -type f -exec md5sum {} + | LC_ALL=C sort -k2
    RETURN    ${out}

Start the client
    [Documentation]    A rootful alpine container with sshd, rsync and tar plays the machine to
    ...                back up. It uses the host network, bound to the node loopback only.
    ${running} =    Execute Command    podman ps --quiet --filter 'name=^${CLIENT_NAME}$'
    IF    not $running
        Execute Command    podman rm -f ${CLIENT_NAME}
        ${rc} =    Execute Command
        ...    podman run -d --name ${CLIENT_NAME} --network host ${CLIENT_IMAGE} sh -c 'apk add --no-cache openssh rsync tar && ssh-keygen -A && mkdir -p /root/.ssh && exec /usr/sbin/sshd -D -e -p ${CLIENT_PORT} -o ListenAddress=127.0.0.1'
        ...    return_rc=True    return_stdout=False
        Should Be Equal As Integers    ${rc}    0
    END
    Wait Until Keyword Succeeds    180 seconds    3 seconds    Client command    pgrep -x sshd
    # Known content, with one file of another owner and mode
    Client command    test -f /data/rsync/a.txt || { mkdir -p /data/rsync/sub /data/tar/sub && printf "alpha\\n" > /data/rsync/a.txt && head -c 300000 /dev/urandom > /data/rsync/sub/random.bin && printf "owned\\n" > /data/rsync/owned.txt && chown 1234:1234 /data/rsync/owned.txt && chmod 640 /data/rsync/owned.txt && cp -a /data/rsync/. /data/tar/ ; }
    Authorize the module key

Authorize the module key
    ${keys} =    BackupPC command    cat /home/backuppc/.ssh/id_*.pub
    Should Not Be Empty    ${keys}
    ${b64} =    Evaluate    base64.b64encode($keys.encode()).decode()    modules=base64
    Client command    echo ${b64} | base64 -d > /root/.ssh/authorized_keys && chmod 600 /root/.ssh/authorized_keys
    Wait Until Keyword Succeeds    60 seconds    3 seconds    BackupPC command
    ...    ssh -q -p ${CLIENT_PORT} -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o BatchMode=yes root@${CLIENT_ADDR} true

Host configuration
    [Arguments]    ${method}
    ${ssh} =    Set Variable    -q -x -p ${CLIENT_PORT} -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -l root
    IF    '${method}' == 'rsync'
        ${conf} =    Catenate    SEPARATOR=\n
        ...    $Conf{XferMethod} = 'rsync';
        ...    $Conf{RsyncShareName} = ['/data/rsync'];
        ...    $Conf{RsyncClientPath} = '/usr/bin/rsync';
        ...    $Conf{RsyncSshArgs} = ['-e', '$sshPath ${ssh}'];
    ELSE IF    '${method}' == 'smb'
        ${conf} =    Catenate    SEPARATOR=\n
        ...    $Conf{XferMethod} = 'smb';
        ...    $Conf{SmbShareName} = ['${SMB_SHARE}'];
        ...    $Conf{SmbShareUserName} = '${SMB_USER}';
        ...    $Conf{SmbSharePasswd} = '${SMB_PASS}';
        ...    $Conf{SmbClientPath} = '/usr/bin/smbclient';
    ELSE IF    '${method}' == 'ftp'
        ${conf} =    Catenate    SEPARATOR=\n
        ...    $Conf{XferMethod} = 'ftp';
        ...    $Conf{FtpShareName} = ['${FTP_DIR}'];
        ...    $Conf{FtpUserName} = '${FTP_USER}';
        ...    $Conf{FtpPasswd} = '${FTP_PASS}';
        ...    $Conf{FtpPassive} = 1;
        ...    $Conf{FtpPort} = ${FTP_PORT};
        ...    $Conf{FtpFollowSymlinks} = 0;
    ELSE
        ${conf} =    Catenate    SEPARATOR=\n
        ...    $Conf{XferMethod} = 'tar';
        ...    $Conf{TarShareName} = ['/data/tar'];
        ...    $Conf{TarClientPath} = '/bin/tar';
        ...    $Conf{TarClientCmd} = '$sshPath ${ssh} -n $host env LC_ALL=C $tarPath -c -v -f - -C $shareName+ --totals';
        ...    $Conf{TarClientRestoreCmd} = '$sshPath ${ssh} $host env LC_ALL=C $tarPath -x -p --numeric-owner --same-owner -v -f - -C $shareName+';
    END
    # slirp gives no ICMP, so the ping is off
    ${conf} =    Catenate    SEPARATOR=\n    ${conf}
    ...    $Conf{ClientNameAlias} = '${CLIENT_ADDR}';
    ...    $Conf{PingCmd} = '';
    # Only the suite starts dumps: the daemon never starts its own
    ...    $Conf{BackupsDisable} = 1;
    ...    ${EMPTY}
    RETURN    ${conf}

Add a host
    [Documentation]    Create or rewrite a host of BackupPC and wait until the daemon knows it.
    ...                The backups already made are kept.
    [Arguments]    ${name}    ${user}    ${method}=rsync
    ${conf} =    Host configuration    ${method}
    # A fresh install has no per-host config directory
    BackupPC command    mkdir -p /etc/backuppc/pc && chown backuppc:backuppc /etc/backuppc/pc    user=root
    Write a file in BackupPC    /etc/backuppc/pc/${name}.pl    ${conf}
    BackupPC command    grep -v "^${name} " /etc/backuppc/hosts > /tmp/hosts.new; cat /tmp/hosts.new > /etc/backuppc/hosts; echo "${name} 0 ${user}" >> /etc/backuppc/hosts; rm -f /tmp/hosts.new
    # The daemon may still be starting: send the reload again until it lists the host
    Wait Until Keyword Succeeds    60 seconds    2 seconds    Daemon knows the host    ${name}

Daemon knows the host
    [Arguments]    ${name}
    BackupPC command    ${BPC_BIN}/BackupPC_serverMesg server reload
    BackupPC command    ${BPC_BIN}/BackupPC_serverMesg status hosts | grep -q '"${name}"'

Run a dump
    [Documentation]    Run a backup in the foreground. -f is a full, -i an incremental.
    ...                Returns the number of the new backup.
    [Arguments]    ${host}    ${mode}
    ${before} =    Backup count    ${host}
    ${out}  ${err}  ${rc} =    Execute Command
    ...    runagent -m ${module_id} podman exec -u backuppc backuppc-app ${BPC_BIN}/BackupPC_dump -${mode} ${host}
    ...    return_stdout=True    return_stderr=True    return_rc=True
    Should Be Equal As Integers    ${rc}    0    stdout: ${out}${\n}stderr: ${err}
    ${after} =    Backup count    ${host}
    Should Be Equal As Integers    ${after}    ${{int($before) + 1}}    stdout: ${out}${\n}stderr: ${err}
    ${num} =    BackupPC command    tail -n 1 /var/lib/backuppc/pc/${host}/backups | cut -f1
    RETURN    ${num}

Backup count
    [Arguments]    ${host}
    ${count} =    BackupPC command    cat /var/lib/backuppc/pc/${host}/backups 2>/dev/null | wc -l
    RETURN    ${count.strip()}

Last backup is clean
    [Documentation]    The last backup has the given type and no transfer error
    [Arguments]    ${host}    ${type}
    ${line} =    BackupPC command    tail -n 1 /var/lib/backuppc/pc/${host}/backups
    @{f} =    Split String    ${line}    \t
    Should Be Equal    ${f}[1]    ${type}
    # fields 11 to 14: xferErrs, xferBadFile, xferBadShare, tarErrs
    ${errors} =    Evaluate    int($f[10]) + int($f[11]) + int($f[12]) + int($f[13])
    Should Be Equal As Integers    ${errors}    0    ${line}

Backup type
    [Arguments]    ${host}    ${num}
    ${type} =    BackupPC command    awk -F"\t" '$1 == ${num} { print $2 }' /var/lib/backuppc/pc/${host}/backups
    RETURN    ${type}

CGI request
    [Documentation]    POST a form to the BackupPC CGI through Traefik. Each field is name=value.
    ...                The body goes to the output file when one is given, else it is returned.
    [Arguments]    ${fields}    ${credentials}=${AUTH_USER}:${AUTH_PASS}    ${output}=${EMPTY}
    ${data} =    Evaluate    ' '.join("--data-urlencode '%s'" % f for f in $fields)
    ${target} =    Set Variable If    '${output}' != ''    -o '${output}'    ${EMPTY}
    ${out}  ${rc} =    Execute Command
    ...    curl -fk -u '${credentials}' -H "Host: ${TEST_HOST}" ${data} ${target} 'https://127.0.0.1/index.cgi'
    ...    return_rc=True
    Should Be Equal As Integers    ${rc}    0
    RETURN    ${out}

Download restore
    [Documentation]    Download a whole backup as tar or zip through the CGI, unpack it and
    ...                return the directory
    [Arguments]    ${host}    ${num}    ${kind}    ${share}    ${credentials}=${AUTH_USER}:${AUTH_PASS}
    ${type} =    Set Variable If    '${kind}' == 'tar'    1    2
    ${dir} =    Set Variable    /root/bpc-ci-${host}-${num}-${kind}
    Execute Command    rm -rf ${dir} ${dir}.${kind}
    @{fields} =    Create List    action=Restore    host=${host}    num=${num}    share=${share}
    ...    fcbMax=1    fcb0=/    type=${type}    relative=1    compressLevel=5
    CGI request    ${fields}    ${credentials}    ${dir}.${kind}
    Execute Command    mkdir -p ${dir}
    IF    '${kind}' == 'tar'
        ${rc} =    Execute Command    tar -xf ${dir}.tar -C ${dir}    return_rc=True    return_stdout=False
    ELSE
        ${rc} =    Execute Command    python3 -m zipfile -e ${dir}.zip ${dir}    return_rc=True    return_stdout=False
    END
    Should Be Equal As Integers    ${rc}    0
    RETURN    ${dir}

Direct restore
    [Documentation]    Restore a backup onto the client through the CGI, in place or under a path of the share
    [Arguments]    ${host}    ${num}    ${share}    ${credentials}=${AUTH_USER}:${AUTH_PASS}    ${path}=/
    ${before} =    BackupPC command    cat /var/lib/backuppc/pc/${host}/restores 2>/dev/null | wc -l
    @{fields} =    Create List    action=Restore    host=${host}    num=${num}    share=${share}
    ...    fcbMax=1    fcb0=/    type=4    hostDest=${host}    shareDest=${share}    pathHdr=${path}
    CGI request    ${fields}    ${credentials}
    Wait Until Keyword Succeeds    180 seconds    3 seconds    Restore is done    ${host}    ${before.strip()}

Restore is done
    [Arguments]    ${host}    ${before}
    ${line} =    BackupPC command    test $(wc -l < /var/lib/backuppc/pc/${host}/restores) -gt ${before} && tail -n 1 /var/lib/backuppc/pc/${host}/restores
    @{f} =    Split String    ${line}    \t
    Should Be Equal    ${f}[3]    ok    ${line}

Local md5 list
    [Arguments]    ${dir}
    ${out} =    Execute Command    cd ${dir} && find . -type f -exec md5sum {} + | LC_ALL=C sort -k2
    RETURN    ${out}

Client md5 list
    [Arguments]    ${share}
    ${out} =    Client command    cd ${share} && find . -type f -exec md5sum {} + | LC_ALL=C sort -k2
    RETURN    ${out}

Client stat
    [Arguments]    ${path}
    ${out} =    Client command    stat -c "%u:%g:%a" ${path}
    RETURN    ${out}

Node address
    [Documentation]    The primary address of the node. The module pod reaches it through the
    ...                host stack, and the smarthost check connects to it from the node itself.
    ${addr} =    Execute Command    ip -4 route get 1.1.1.1 | grep -o 'src [0-9.]*' | cut -d' ' -f2
    Should Not Be Empty    ${addr}
    RETURN    ${addr.strip()}

Start a mail catcher
    [Documentation]    Mailpit on the host network, bound to the node address for SMTP and to the
    ...                loopback for its API. Small, pinned, and its API lists what it received,
    ...                which a bare SMTP sink in alpine would not.
    [Arguments]    ${name}    ${smtp_port}    ${api_port}
    ${addr} =    Node address
    Execute Command    podman rm -f ${name}
    ${out}  ${err}  ${rc} =    Execute Command
    ...    podman run -d --name ${name} --network host ${MAIL_IMAGE} --smtp ${addr}:${smtp_port} --listen 127.0.0.1:${api_port}
    ...    return_stdout=True    return_stderr=True    return_rc=True
    Should Be Equal As Integers    ${rc}    0    ${out}${\n}${err}
    Wait Until Keyword Succeeds    60 seconds    2 seconds    Catcher messages    ${api_port}

Catcher messages
    [Documentation]    Recipients of every mail the catcher holds, one per entry
    [Arguments]    ${api_port}
    ${json} =    Execute Command    curl -sf http://127.0.0.1:${api_port}/api/v1/messages
    ${to} =    Evaluate    [t['Address'].lower() for m in json.loads($json)['messages'] for t in m['To']]    modules=json
    RETURN    ${to}

Read the smarthost
    ${smarthost} =    Run task    cluster/get-smarthost    null
    RETURN    ${smarthost}

Set the smarthost
    [Arguments]    ${host}    ${port}    ${enabled}=true
    Run task    cluster/set-smarthost
    ...    {"host":"${host}","port":${port},"username":"","password":"","enabled":${enabled},"encrypt_smtp":"none","tls_verify":false}

Restore the smarthost
    [Documentation]    Put back the setting saved before the mail cases, else disable it
    ${saved} =    Get Variable Value    ${SMARTHOST_SAVED}    ${NONE}
    IF    $saved is None
        Set the smarthost    localhost    587    false
        RETURN
    END
    ${host} =    Set Variable    ${saved}[host]
    ${enc} =    Set Variable    ${saved}[encrypt_smtp]
    ${verify} =    Evaluate    str($saved['tls_verify']).lower()
    ${enabled} =    Evaluate    str($saved['enabled']).lower()
    Run task    cluster/set-smarthost
    ...    {"host":"${host}","port":${saved}[port],"username":"${saved}[username]","password":"${saved}[password]","enabled":${enabled},"encrypt_smtp":"${enc}","tls_verify":${verify}}

Mail arrived
    [Arguments]    ${api_port}    ${recipient}
    ${to} =    Catcher messages    ${api_port}
    Should Contain    ${to}    ${recipient.lower()}
