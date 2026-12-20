*** Settings ***
Documentation    Runs only in the update scenario. 10_install installed the stable release of
...              the nethforge: move it to the image under test and check that nothing set
...              or saved is lost.
Library    SSHLibrary
Resource    backuppc.resource
Suite Setup    Skip If    '${SCENARIO}' != 'update'    scenario is ${SCENARIO}, nothing to update

*** Keywords ***
Module state
    [Documentation]    md5 of the hosts file, the per-host configs and the SSH keys.
    ...                The new image may add a missing key, so keys are compared line by line.
    ${out} =    BackupPC command    cd /etc/backuppc && md5sum hosts pc/*.pl && md5sum /home/backuppc/.ssh/id_*
    RETURN    ${out}

*** Test Cases ***
Back up the client with the stable release
    Start the client
    Add a host    ${CLIENT_HOST}    ${AUTH_USER}
    Run a dump    ${CLIENT_HOST}    f
    Last backup is clean    ${CLIENT_HOST}    full
    ${md5} =    Client md5 list    /data/rsync
    Set Suite Variable    ${md5_old_backup}    ${md5}

Record the module before the update
    ${image} =    Module environment    IMAGE_URL
    Should Not Be Equal    ${image}    ${IMAGE_URL}    the stable release must not be the image under test
    ${state} =    Module state
    Set Suite Variable    ${state_before}    ${state}
    ${list} =    BackupPC command    cat /var/lib/backuppc/pc/${CLIENT_HOST}/backups
    Set Suite Variable    ${backups_before}    ${list}

Update backuppc to the image under test
    ${rc} =    Execute Command
    ...    api-cli run update-module --data '{"force":true,"module_url":"${IMAGE_URL}","instances":["${module_id}"]}'
    ...    return_rc=True    return_stdout=False
    Should Be Equal As Integers    ${rc}    0
    ${image} =    Module environment    IMAGE_URL
    Should Be Equal    ${image}    ${IMAGE_URL}
    Wait Until Keyword Succeeds    90 seconds    3 seconds    Services are active
    # The daemon answers without any manual start
    Wait Until Keyword Succeeds    90 seconds    3 seconds    BackupPC command
    ...    ${BPC_BIN}/BackupPC_serverMesg status info | grep -q "^Got reply"

The password moves out of the environment
    ${redis} =    Execute Command    redis-cli hget module/${module_id}/environment AUTH_PASS
    Should Be Empty    ${redis.strip()}
    Fetch page    /    ${AUTH_USER}:${AUTH_PASS}

The old backup is listed with BackupPC_ls
    ${out} =    BackupPC command    ${BPC_BIN}/BackupPC_ls -h ${CLIENT_HOST} -n 0 -s /data/rsync -R /
    Should Contain    ${out}    a.txt
    Should Contain    ${out}    random.bin
    Should Contain    ${out}    owned.txt

A file of the old backup restores with the right md5
    ${dir} =    Download restore    ${CLIENT_HOST}    0    tar    /data/rsync
    ${md5} =    Local md5 list    ${dir}
    Should Be Equal    ${md5}    ${md5_old_backup}

The hosts and SSH keys are kept
    ${state} =    Module state
    ${missing} =    Evaluate    sorted(set($state_before.splitlines()) - set($state.splitlines()))
    Should Be Empty    ${missing}    changed or lost after the update
    ${list} =    BackupPC command    cat /var/lib/backuppc/pc/${CLIENT_HOST}/backups
    Should Contain    ${list}    ${backups_before}

An incremental works after the update
    Client command    printf "after the update\\n" > /data/rsync/after.txt
    Run a dump    ${CLIENT_HOST}    i
    Last backup is clean    ${CLIENT_HOST}    incr
    ${out} =    BackupPC command    ${BPC_BIN}/BackupPC_ls -h ${CLIENT_HOST} -n -1 -s /data/rsync -R /
    Should Contain    ${out}    after.txt
