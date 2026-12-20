*** Settings ***
Documentation    The module sends its mail through the cluster smarthost. A mail catcher on the
...              node plays the smarthost. The admin email was set by 20_web.
Library    SSHLibrary
Resource    backuppc.resource

*** Variables ***
${CATCHER_A}    bpc-ci-mail
${CATCHER_B}    bpc-ci-mail2

*** Keywords ***
The module uses the smarthost
    [Arguments]    ${host}    ${port}
    ${env} =    Execute Command    runagent -m ${module_id} cat smarthost.env
    Should Contain    ${env}    SMTP_HOST=${host}
    Should Contain    ${env}    SMTP_PORT=${port}
    # msmtprc is written when the container starts, so it proves the restart
    BackupPC command    grep -qx "host ${host}" /etc/msmtprc && grep -qx "port ${port}" /etc/msmtprc

Send the admin a mail
    BackupPC command    ${BPC_BIN}/BackupPC_sendEmail -u ${ADMIN_EMAIL}

*** Test Cases ***
Set a mail catcher as the cluster smarthost
    ${saved} =    Read the smarthost
    Set Global Variable    ${SMARTHOST_SAVED}    ${saved}
    ${addr} =    Node address
    Set Suite Variable    ${addr}
    Start a mail catcher    ${CATCHER_A}    10025    18025
    Set the smarthost    ${addr}    10025
    ${now} =    Read the smarthost
    Should Be Equal As Integers    ${now}[port]    10025
    Should Be True    ${now}[enabled]

The module picks up the smarthost without a restart by hand
    Wait Until Keyword Succeeds    120 seconds    3 seconds    The module uses the smarthost    ${addr}    10025
    Wait Until Keyword Succeeds    120 seconds    3 seconds    Services are active

BackupPC mails the admin through the smarthost
    ${config} =    Run task    module/${module_id}/get-configuration    {}
    Should Be Equal    ${config}[admin_email]    ${ADMIN_EMAIL}
    Wait Until Keyword Succeeds    60 seconds    3 seconds    Send the admin a mail
    Wait Until Keyword Succeeds    60 seconds    3 seconds    Mail arrived    18025    ${ADMIN_EMAIL}

A smarthost change is used without a restart by hand
    Start a mail catcher    ${CATCHER_B}    10026    18026
    Set the smarthost    ${addr}    10026
    Wait Until Keyword Succeeds    120 seconds    3 seconds    The module uses the smarthost    ${addr}    10026
    Wait Until Keyword Succeeds    120 seconds    3 seconds    Services are active
    ${before} =    Catcher messages    18025
    Wait Until Keyword Succeeds    60 seconds    3 seconds    Send the admin a mail
    Wait Until Keyword Succeeds    60 seconds    3 seconds    Mail arrived    18026    ${ADMIN_EMAIL}
    ${after} =    Catcher messages    18025
    Length Should Be    ${after}    ${{len($before)}}    the old smarthost got the new mail
