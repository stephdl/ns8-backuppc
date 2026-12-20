*** Settings ***
Library    SSHLibrary
Resource    backuppc.resource

*** Test Cases ***
Check if backuppc is removed correctly
    ${rc} =    Execute Command    remove-module --no-preserve ${module_id}
    ...    return_rc=True  return_stdout=False
    Should Be Equal As Integers    ${rc}  0

Clean the test environment
    Execute Command    podman rm -f ${CLIENT_NAME} ${SMB_NAME} ${FTP_NAME} bpc-ci-mail bpc-ci-mail2
    Restore the smarthost
    Execute Command    rm -rf /root/bpc-ci-*
    ${domains} =    Run task    cluster/list-user-domains    null
    ${names} =    Evaluate    [d['name'] for d in $domains['domains']]
    IF    '${LDAP_DOMAIN}' in ${names}
        Run task    cluster/remove-internal-domain    {"domain":"${LDAP_DOMAIN}"}
    END
