*** Settings ***
Documentation    Backups of a real client, restored through the CGI as the plain LDAP user
...              who owns the host. Needs the domain and the host of 30_ldap.
Library    SSHLibrary
Library    Collections
Resource    backuppc.resource

*** Variables ***
${SHARE}    /data/rsync
${TAR_SHARE}    /data/tar
${USER_CRED}    ${LDAP_USER}:${LDAP_PASS}
# Filled by the first case: the others fail clearly when it did not pass
@{nums}
@{states}
${SMB_NUM}    ${EMPTY}
${FTP_NUM}    ${EMPTY}
${FTP_MD5}    ${EMPTY}

*** Test Cases ***
Full, incremental and second full rsync backups
    Start the client
    Add a host    ${CLIENT_HOST}    ${LDAP_USER}
    # md5 of the client after each change, to compare with the restore of each backup
    @{states} =    Create List
    @{nums} =    Create List
    ${num} =    Run a dump    ${CLIENT_HOST}    f
    Last backup is clean    ${CLIENT_HOST}    full
    ${md5} =    Client md5 list    ${SHARE}
    Append To List    ${states}    ${md5}
    Append To List    ${nums}    ${num}
    Client command    printf "second\\n" > ${SHARE}/second.txt && printf "alpha changed\\n" >> ${SHARE}/a.txt
    # rsync compares whole seconds
    Sleep    2s
    ${num} =    Run a dump    ${CLIENT_HOST}    i
    Last backup is clean    ${CLIENT_HOST}    incr
    ${md5} =    Client md5 list    ${SHARE}
    Append To List    ${states}    ${md5}
    Append To List    ${nums}    ${num}
    Client command    printf "third\\n" > ${SHARE}/third.txt
    ${num} =    Run a dump    ${CLIENT_HOST}    f
    Last backup is clean    ${CLIENT_HOST}    full
    ${md5} =    Client md5 list    ${SHARE}
    Append To List    ${states}    ${md5}
    Append To List    ${nums}    ${num}
    Set Suite Variable    ${states}
    Set Suite Variable    ${nums}

Each rsync backup restores with the right md5
    Should Not Be Empty    ${nums}    the first case did not make the backups
    FOR    ${num}    ${expected}    IN ZIP    ${nums}    ${states}
        ${dir} =    Download restore    ${CLIENT_HOST}    ${num}    tar    ${SHARE}    ${USER_CRED}
        ${md5} =    Local md5 list    ${dir}
        Should Be Equal    ${md5}    ${expected}    backup ${num}
    END

Tar over SSH backup restores with the right md5
    Add a host    ${CLIENT_TAR_HOST}    ${LDAP_USER}    tar
    ${num} =    Run a dump    ${CLIENT_TAR_HOST}    f
    Last backup is clean    ${CLIENT_TAR_HOST}    full
    ${expected} =    Client md5 list    ${TAR_SHARE}
    ${dir} =    Download restore    ${CLIENT_TAR_HOST}    ${num}    tar    ${TAR_SHARE}    ${USER_CRED}
    ${md5} =    Local md5 list    ${dir}
    Should Be Equal    ${md5}    ${expected}

The zip download holds the right files
    Should Not Be Empty    ${nums}    the first case did not make the backups
    ${dir} =    Download restore    ${CLIENT_HOST}    ${nums}[-1]    zip    ${SHARE}    ${USER_CRED}
    ${md5} =    Local md5 list    ${dir}
    Should Be Equal    ${md5}    ${states}[-1]
    ${names} =    Execute Command    python3 -m zipfile -l ${dir}.zip
    Should Contain    ${names}    a.txt
    Should Contain    ${names}    third.txt

The tar download holds the right files
    Should Not Be Empty    ${nums}    the first case did not make the backups
    ${dir} =    Download restore    ${CLIENT_HOST}    ${nums}[-1]    tar    ${SHARE}    ${USER_CRED}
    ${names} =    Execute Command    tar -tf ${dir}.tar
    Should Contain    ${names}    a.txt
    Should Contain    ${names}    sub/random.bin
    Should Contain    ${names}    third.txt
    ${md5} =    Local md5 list    ${dir}
    Should Be Equal    ${md5}    ${states}[-1]

A restore in place gives back content, owner and mode
    Should Not Be Empty    ${nums}    the first case did not make the backups
    ${owner} =    Client stat    ${SHARE}/owned.txt
    Should Be Equal    ${owner}    1234:1234:640
    Client command    printf "damaged\\n" > ${SHARE}/a.txt && chown 99:99 ${SHARE}/owned.txt && chmod 600 ${SHARE}/owned.txt
    Direct restore    ${CLIENT_HOST}    ${nums}[-1]    ${SHARE}    ${USER_CRED}
    ${md5} =    Client md5 list    ${SHARE}
    Should Be Equal    ${md5}    ${states}[-1]
    ${owner} =    Client stat    ${SHARE}/owned.txt
    Should Be Equal    ${owner}    1234:1234:640

A full smb backup of the share is clean
    Start the samba server
    Add a host    ${SMB_HOST}    ${LDAP_USER}    smb
    ${num} =    Run a dump    ${SMB_HOST}    f
    Last backup is clean    ${SMB_HOST}    full
    # The backup list is not enough: the files must be in the backup
    ${list} =    BackupPC command    ${BPC_BIN}/BackupPC_ls -h ${SMB_HOST} -n ${num} -s ${SMB_SHARE} -R /
    Should Contain    ${list}    a.txt
    Should Contain    ${list}    sub/random.bin
    Should Contain    ${list}    ${SMB_NONASCII}
    Set Suite Variable    ${SMB_NUM}    ${num}

An smb restore to a sub dir of the share gives the right md5
    Should Not Be Empty    ${SMB_NUM}    the smb backup case did not pass
    Samba command    rm -rf ${SMB_DIR}/restored
    ${expected} =    Samba md5 list    ${SMB_DIR}    restored
    Should Contain    ${expected}    ${SMB_NONASCII}
    Direct restore    ${SMB_HOST}    ${SMB_NUM}    ${SMB_SHARE}    ${USER_CRED}    /restored/
    ${md5} =    Samba md5 list    ${SMB_DIR}/restored
    Should Contain    ${md5}    ${SMB_NONASCII}
    Should Be Equal    ${md5}    ${expected}

A full and an incremental ftp backup are clean
    Start the ftp server
    Add a host    ${FTP_HOST}    ${LDAP_USER}    ftp
    ${num} =    Run a dump    ${FTP_HOST}    f
    Last backup is clean    ${FTP_HOST}    full
    # The backup list is not enough: the files must be in the backup
    ${list} =    BackupPC command    ${BPC_BIN}/BackupPC_ls -h ${FTP_HOST} -n ${num} -s ${FTP_DIR} -R /
    Should Contain    ${list}    a.txt
    Should Contain    ${list}    sub/random.bin
    Should Contain    ${list}    ${FTP_NONASCII}
    # The size changes, so the incremental sees it even with the minute precision of ftp times
    Ftp command    printf "second\\n" > ${FTP_DIR}/second.txt && printf "alpha changed\\n" >> ${FTP_DIR}/a.txt && chown ${FTP_USER} ${FTP_DIR}/second.txt
    ${num} =    Run a dump    ${FTP_HOST}    i
    Last backup is clean    ${FTP_HOST}    incr
    ${list} =    BackupPC command    ${BPC_BIN}/BackupPC_ls -h ${FTP_HOST} -n ${num} -s ${FTP_DIR} -R /
    Should Contain    ${list}    second.txt
    ${md5} =    Ftp md5 list    ${FTP_DIR}
    Set Suite Variable    ${FTP_NUM}    ${num}
    Set Suite Variable    ${FTP_MD5}    ${md5}

An ftp restore gives the right md5
    [Documentation]    A download, not a direct restore: BackupPC 4.4.0 disables the direct restore of ftp hosts.
    Should Not Be Empty    ${FTP_NUM}    the ftp backup case did not pass
    ${dir} =    Download restore    ${FTP_HOST}    ${FTP_NUM}    tar    ${FTP_DIR}    ${USER_CRED}
    ${md5} =    Local md5 list    ${dir}
    Should Contain    ${md5}    ${FTP_NONASCII}
    Should Be Equal    ${md5}    ${FTP_MD5}
