*** Settings ***
Documentation    The cluster backup of the module, with the pool backup off and on. Runs in both
...              scenarios: after 15_update it checks that the updated module keeps the pool out
...              and never stops BackupPC.
Library    SSHLibrary
Resource    backuppc.resource
Suite Teardown    Clean the cluster backup

*** Variables ***
${backup_id}    ${EMPTY}

*** Keywords ***
Set the pool backup
    [Documentation]    Send the stored settings back with backup_pool, as the Save button does
    [Arguments]    ${enabled}
    ${config} =    Run task    module/${module_id}/get-configuration    {}
    # No comprehension here: it would not see the Robot variables
    ${keys} =    Evaluate    ("host", "lets_encrypt", "ldap_domain", "auth_user", "admin_group", "admin_email")
    # get-configuration no longer returns the password: an empty one keeps the stored one
    ${input} =    Evaluate
    ...    json.dumps(dict(zip($keys, map($config.get, $keys)), auth_pass="", backup_pool=$enabled))
    ...    modules=json
    Run task    module/${module_id}/configure-module    ${input}    decode_json=${FALSE}
    Wait Until Keyword Succeeds    90 seconds    3 seconds    Services are active
    Wait Until Keyword Succeeds    120 seconds    3 seconds    BackupPC command    test -f /run/backuppc-init.done

App invocation
    [Documentation]    Changes each time backuppc-app.service starts again
    ${id} =    Execute Command
    ...    runagent -m ${module_id} systemctl --user show -p InvocationID --value backuppc-app.service
    Should Not Be Empty    ${id}
    RETURN    ${id.strip()}

Node time
    ${now} =    Execute Command    date +%s
    RETURN    ${now.strip()}

App stops since
    [Documentation]    Stop lines that the module systemd user manager logged for the app since a time
    [Arguments]    ${since}
    ${uid} =    Execute Command    id -u ${module_id}
    ${out} =    Execute Command
    ...    journalctl --no-pager -o cat --since @${since} _UID=${uid.strip()} USER_UNIT=backuppc-app.service | grep -E 'Stopping|Stopped' || true
    RETURN    ${out.strip()}

Run the cluster backup
    ${rc} =    Execute Command    api-cli run cluster/run-backup --data '{"id": ${backup_id}}'
    ...    return_rc=True    return_stdout=False
    Should Be Equal As Integers    ${rc}    0

Volumes of the last snapshot
    [Documentation]    The volume entries of the snapshot. The header line lists the paths of
    ...                state-include.conf, data included, so only entries count.
    # Entries are named /volumes/..., without the /srv of the header, so list it all and keep the volume directories
    ${out}  ${err}  ${rc} =    Execute Command
    ...    runagent -m ${module_id} restic-wrapper --backup ${backup_id} ls latest
    ...    return_stdout=True    return_stderr=True    return_rc=True
    Should Be Equal As Integers    ${rc}    0    ${err}
    ${volumes} =    Evaluate    re.findall(r"(?m)^/volumes/[^/\s]+$", $out)    modules=re
    Should Not Be Empty    ${volumes}    no volume entry in the snapshot${\n}${out[:2000]}
    RETURN    ${volumes}

Clean the cluster backup
    Run Keyword And Ignore Error    Set the pool backup    ${FALSE}
    IF    '${backup_id}' != ''
        Execute Command    api-cli run cluster/remove-backup --data '{"id": ${backup_id}}'
    END

*** Test Cases ***
The pool is off by default
    ${config} =    Run task    module/${module_id}/get-configuration    {}
    Should Be Equal    ${config}[backup_pool]    ${FALSE}
    ${env} =    Module environment    BACKUP_POOL
    Should Not Be Equal    ${env}    True

Add a cluster backup of the module
    # The local repository of the node, created like the core does when it is missing
    ${repository}  ${rc} =    Execute Command    api-cli run cluster/list-backup-repositories | python3 -c 'import json,sys; print(next((r["id"] for r in json.load(sys.stdin)["repositories"] if r["provider"] == "cluster"), ""))'
    ...    return_rc=True
    Should Be Equal As Integers    ${rc}    0
    IF    '${repository}' == ''
        ${repository}  ${rc} =    Execute Command    api-cli run cluster/add-backup-repository --data "{\\"name\\": \\"Node local\\", \\"provider\\": \\"cluster\\", \\"url\\": \\"webdav:http://$(redis-cli hget node/1/vpn ip_address):4694\\", \\"password\\": \\"$(openssl rand -hex 32)\\", \\"parameters\\": {}}" | python3 -c 'import json,sys; print(json.load(sys.stdin)["id"])'
        ...    return_rc=True
        Should Be Equal As Integers    ${rc}    0
    END
    ${output}  ${rc} =    Execute Command    api-cli run cluster/add-backup --data '{"name": "backuppc-ci", "repository": "${repository}", "schedule": "daily", "retention": 1, "instances": ["${module_id}"], "enabled": true}'
    ...    return_rc=True
    Should Be Equal As Integers    ${rc}    0
    Set Suite Variable    ${backup_id}    ${output.strip()}

Off leaves the pool out and BackupPC running
    Should Not Be Empty    ${backup_id}    no cluster backup to run
    ${before} =    App invocation
    ${since} =    Node time
    Run the cluster backup
    ${volumes} =    Volumes of the last snapshot
    Should Contain    ${volumes}    /volumes/conf
    Should Not Contain    ${volumes}    /volumes/data
    ${listing} =    Execute Command
    ...    runagent -m ${module_id} restic-wrapper --backup ${backup_id} ls latest
    Should Contain    ${listing}    /state/secrets/auth.env
    Services are active
    ${after} =    App invocation
    Should Be Equal    ${after}    ${before}    BackupPC restarted during the backup
    ${stops} =    App stops since    ${since}
    Should Be Empty    ${stops}

On saves the pool and stops BackupPC
    Should Not Be Empty    ${backup_id}    no cluster backup to run
    Set the pool backup    ${TRUE}
    ${config} =    Run task    module/${module_id}/get-configuration    {}
    Should Be Equal    ${config}[backup_pool]    ${TRUE}
    ${before} =    App invocation
    ${since} =    Node time
    Run the cluster backup
    ${volumes} =    Volumes of the last snapshot
    Should Contain    ${volumes}    /volumes/data
    ${stops} =    App stops since    ${since}
    Should Not Be Empty    ${stops}    no stop of backuppc-app.service in the journal
    Wait Until Keyword Succeeds    90 seconds    3 seconds    Services are active
    ${after} =    App invocation
    Should Not Be Equal    ${after}    ${before}    BackupPC was not stopped
