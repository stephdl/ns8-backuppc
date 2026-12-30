*** Settings ***
Documentation    The module behind Traefik in the basic authentication mode. Runs in both
...              scenarios: after 15_update it checks the updated module.
Library    SSHLibrary
Library    Collections
Resource    backuppc.resource

*** Test Cases ***
Configure backuppc with the current settings
    # The stable release of the update scenario knows no admin_email: set it here,
    # so the read back below holds in both scenarios
    Run task    module/${module_id}/configure-module
    ...    {"host":"${TEST_HOST}","lets_encrypt":false,"ldap_domain":"basic","auth_user":"${AUTH_USER}","auth_pass":"${AUTH_PASS}","admin_email":"${ADMIN_EMAIL}"}
    ...    decode_json=${FALSE}
    Wait Until Keyword Succeeds    90 seconds    3 seconds    Services are active

Check if backuppc configuration reads back
    ${config} =    Run task    module/${module_id}/get-configuration    {}
    Should Be Equal    ${config}[host]    ${TEST_HOST}
    Should Be Equal    ${config}[ldap_domain]    basic
    Should Be Equal    ${config}[admin_email]    ${ADMIN_EMAIL}
    Should Contain    ${config}    admin_group
    Should Not Contain    ${config}    http2https
    Should Not Contain    ${config}    auth_pass

Check if an empty password keeps the basic password
    Run task    module/${module_id}/configure-module
    ...    {"host":"${TEST_HOST}","lets_encrypt":false,"ldap_domain":"basic","auth_user":"${AUTH_USER}","auth_pass":"","admin_email":"${ADMIN_EMAIL}"}
    ...    decode_json=${FALSE}
    Wait Until Keyword Succeeds    90 seconds    3 seconds    Services are active
    Wait Until Keyword Succeeds    60s    5s    Fetch page    /    ${AUTH_USER}:${AUTH_PASS}

Check if the password stays out of the module environment
    ${redis} =    Execute Command    redis-cli hget module/${module_id}/environment AUTH_PASS
    Should Be Empty    ${redis.strip()}
    ${env} =    Execute Command    runagent -m ${module_id} printenv AUTH_PASS
    Should Be Empty    ${env.strip()}
    ${mode} =    Execute Command    runagent -m ${module_id} sh -c 'stat -c %a "$AGENT_STATE_DIR/secrets/auth.env"'
    Should Be Equal    ${mode.strip()}    600
    Fetch page    /    ${AUTH_USER}:${AUTH_PASS}

Check if get-health reports the data volume
    ${health} =    Run task    module/${module_id}/get-health    {}
    Should Not Be Equal    ${health}[disk]    ${NONE}
    Dictionary Should Contain Key    ${health}[disk]    total
    Dictionary Should Contain Key    ${health}[disk]    used
    Dictionary Should Contain Key    ${health}[disk]    free
    Dictionary Should Contain Key    ${health}[disk]    percent
    # null on the default storage, a mount point on an additional volume
    Dictionary Should Contain Key    ${health}[disk]    mount
    Should Be True    0 <= ${health}[disk][percent] <= 100
    Should Not Be True    ${health}[stopped_by_backup]

Check if the old http2https input is still accepted
    # HTTPS is always forced now, whatever an old client still sends
    Run task    module/${module_id}/configure-module
    ...    {"host":"${TEST_HOST}","http2https":false,"lets_encrypt":false,"ldap_domain":"basic","auth_user":"${AUTH_USER}","auth_pass":"${AUTH_PASS}","admin_email":"${ADMIN_EMAIL}"}
    ...    decode_json=${FALSE}
    ${route} =    Run task    module/traefik1/get-route    {"instance":"${module_id}"}
    Should Be True    ${route}[http2https]

Check if the interface is served through Traefik
    ${page} =    Wait Until Keyword Succeeds    60s    5s    Fetch page    /
    Should Contain    ${page}    BackupPC

Check if the interface refuses a wrong password
    # curl exits 22 on the 401 that -f turns into a failure
    Fetch page    /    ${AUTH_USER}:wrong-password    22

Check if the basic user is a BackupPC admin
    ${page} =    Fetch page    /index.cgi?action=editConfig
    Should Not Contain    ${page}    Only privileged users

Check if every stored binary path exists
    # Only plain absolute paths are tested: a hash such as ClientShareName2Path
    # holds no binary, and "sudo /usr/bin/rsync" belongs to the client
    ${output}  ${rc} =    Execute Command
    ...    runagent -m ${module_id} podman exec backuppc-app perl -e 'our %Conf; do "/etc/backuppc/config.pl"; die "config.pl: $@" if $@; die "config.pl not read" unless %Conf; for my $k (sort grep { /Path$/ } keys %Conf) { next if ref $Conf{$k} or !defined $Conf{$k}; my ($p) = split " ", $Conf{$k}; print "$k=$p " if defined $p && $p =~ m{^/} && ! -x $p }'
    ...    return_rc=True
    Should Be Equal As Integers    ${rc}  0
    Should Be Empty    ${output}
    ${rc} =    Execute Command
    ...    runagent -m ${module_id} podman exec backuppc-app test ! -e /etc/backuppc/config.ple
    ...    return_rc=True  return_stdout=False
    Should Be Equal As Integers    ${rc}  0

Check if container time follows the node
    ${node_tz} =    Execute Command    timedatectl show -p Timezone --value
    ${container_tz}  ${rc} =    Execute Command
    ...    runagent -m ${module_id} podman exec backuppc-app printenv TZ
    ...    return_rc=True
    Should Be Equal As Integers    ${rc}  0
    Should Be Equal    ${container_tz}    ${node_tz}

Check if Apache logs reach journald
    # The earlier cases fetched / through Traefik, so Apache logged it
    ${rc} =    Execute Command
    ...    journalctl --no-pager CONTAINER_NAME=backuppc-app | grep -q 'GET /'
    ...    return_rc=True  return_stdout=False
    Should Be Equal As Integers    ${rc}  0

Check if the admin refresh timer is active
    ${output}  ${rc} =    Execute Command
    ...    runagent -m ${module_id} systemctl --user is-active backuppc-admins.timer
    ...    return_rc=True
    Should Be Equal As Integers    ${rc}  0
    Should Be Equal    ${output}    active
