*** Settings ***
Documentation    BackupPC is published behind Traefik and protected by the web
...              server. This suite uses the basic authentication mode, so no
...              account provider is needed. 30_ldap tests the LDAP mode.
Library    SSHLibrary
Resource    backuppc.resource

*** Test Cases ***
Check if backuppc is installed correctly
    # install: the image under test. update: the stable release of the stephdl forge,
    # that 15_update moves to the image under test.
    IF    '${SCENARIO}' == 'update'
        Enable the stephdl forge
        ${image} =    Set Variable    backuppc
    ELSE
        ${image} =    Set Variable    ${IMAGE_URL}
    END
    ${output}  ${rc} =    Execute Command    add-module ${image} 1
    ...    return_rc=True
    Should Be Equal As Integers    ${rc}  0
    &{output} =    Evaluate    ${output}
    Set Global Variable    ${module_id}    ${output.module_id}

Check if backuppc can be configured
    # ldap_domain basic selects the web server's own authentication, so the
    # suite needs no user domain. The fields are those of the stable release,
    # which the update scenario installs first.
    Run task    module/${module_id}/configure-module
    ...    {"host":"${TEST_HOST}","lets_encrypt":false,"http2https":true,"ldap_domain":"basic","auth_user":"${AUTH_USER}","auth_pass":"${AUTH_PASS}"}
    ...    decode_json=${FALSE}
