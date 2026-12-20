*** Settings ***
Documentation    LDAP authentication and rights. An OpenLDAP domain holds an administrator, in
...              the group "domain admins", and two plain users.
Library    SSHLibrary
Resource    backuppc.resource

*** Keywords ***
Configure the LDAP mode
    [Arguments]    ${admin_group}
    Run task    module/${module_id}/configure-module
    ...    {"host":"${TEST_HOST}","lets_encrypt":false,"ldap_domain":"${LDAP_DOMAIN}","auth_user":"","auth_pass":"","admin_group":"${admin_group}","admin_email":"${ADMIN_EMAIL}"}
    ...    decode_json=${FALSE}
    Wait Until Keyword Succeeds    90 seconds    3 seconds    Services are active
    # The service restarts after the configuration: wait for the container and its init
    Wait Until Keyword Succeeds    120 seconds    3 seconds    BackupPC command    test -f /run/backuppc-init.done

Page of
    [Arguments]    ${user}    ${path}
    ${page} =    Wait Until Keyword Succeeds    60 seconds    3 seconds    Fetch page
    ...    ${path}    ${user}:${LDAP_PASS}
    RETURN    ${page}

*** Test Cases ***
Install OpenLDAP with an admin and a plain user
    ${domains} =    Run task    cluster/list-user-domains    null
    ${names} =    Evaluate    [d['name'] for d in $domains['domains']]
    IF    '${LDAP_DOMAIN}' not in ${names}
        ${response} =    Run task    cluster/add-internal-provider    {"image":"openldap","node":1}
        Set Suite Variable    ${mid_ldap}    ${response['module_id']}
        Run task    module/${mid_ldap}/configure-module
        ...    {"domain":"${LDAP_DOMAIN}","admuser":"${LDAP_ADMIN}","admpass":"${LDAP_PASS}","provision":"new-domain"}
        Run task    module/${mid_ldap}/add-user
        ...    {"user":"${LDAP_USER}","display_name":"Plain User","password":"${LDAP_PASS}"}
        Run task    module/${mid_ldap}/add-user
        ...    {"user":"${LDAP_OTHER}","display_name":"Other User","password":"${LDAP_PASS}"}
    END
    # The administrator lands in "domain admins" at the provisioning. Add it if a version does not.
    ${user} =    Run task    cluster/get-domain-user    {"domain":"${LDAP_DOMAIN}","user":"${LDAP_ADMIN}"}
    ${groups} =    Evaluate    [g['group'].lower() for g in $user['user']['groups']]
    IF    'domain admins' not in ${groups}
        ${provider} =    Evaluate    [d for d in $domains['domains'] if d['name'] == '${LDAP_DOMAIN}'][0]['providers'][0]['id']
        Run task    module/${provider}/alter-group
        ...    {"group":"domain admins","users":["${LDAP_ADMIN}"]}
    END

With no admin group the legacy admins stay
    # An empty group on purpose: a first configuration without the key stores "domain admins"
    Start the client
    Configure the LDAP mode    ${EMPTY}
    ${admins} =    BackupPC command    grep CgiAdminUsers /etc/backuppc/config.pl
    Should Contain    ${admins}    backuppc administrator
    Should Not Contain    ${admins}    ${LDAP_ADMIN}
    ${page} =    Page of    ${LDAP_ADMIN}    /index.cgi?action=editConfig
    Should Contain    ${page}    Only privileged users

The domain admins group gives the global config
    Configure the LDAP mode    domain admins
    ${page} =    Page of    ${LDAP_ADMIN}    /index.cgi?action=editConfig
    Should Not Contain    ${page}    Only privileged users
    Should Contain    ${page}    Server

Check if basic mode needs a password when none is stored
    # The LDAP mode above stored an empty password, so there is nothing to keep
    ${stdout}    ${stderr}    ${rc} =    Execute Command
    ...    api-cli run module/${module_id}/configure-module --data '{"host":"${TEST_HOST}","lets_encrypt":false,"ldap_domain":"basic","auth_user":"${AUTH_USER}","auth_pass":""}'
    ...    return_stdout=True    return_stderr=True    return_rc=True
    Should Not Be Equal As Integers    ${rc}    0
    ${config} =    Run task    module/${module_id}/get-configuration    {}
    Should Be Equal    ${config}[ldap_domain]    ${LDAP_DOMAIN}

The plain user sees only its host
    Add a host    ${CLIENT_HOST}    ${LDAP_USER}
    Add a host    other-client    ${LDAP_OTHER}
    ${page} =    Page of    ${LDAP_USER}    /index.cgi
    Should Contain    ${page}    ${CLIENT_HOST}
    Should Not Contain    ${page}    other-client

The plain user is refused another host
    ${page} =    Page of    ${LDAP_USER}    /index.cgi?host=other-client
    Should Contain    ${page}    Only privileged users

The plain user logs in in uppercase
    ${upper} =    Convert To Upper Case    ${LDAP_USER}
    ${page} =    Page of    ${upper}    /index.cgi
    Should Contain    ${page}    ${CLIENT_HOST}
    Should Not Contain    ${page}    other-client
