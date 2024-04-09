REM $Header: lsw_config_check_database.sql  $
REM dbdrv: none 

/*=========================================================================+
 |  Copyright (c) 2015, Oracle and/or its affiliates. All rights reserved. |
 +=========================================================================+
 | FILENAME                 : lsw_config_check_database.sql                |
 | DESCRIPTION              : tests a DMW database                         |
 | NOTE:                    : Must be executed from the APPS account       |
 | UPDATED:                 : 02-APR-2015                                  |
 *=========================================================================*/
 
/* Disclaimer: THESE CHECKS ARE NOT COMPREHENSIVE AND ARE NOT MEANT TO REPLACE INSTRUCTIONS IN THE INSTALLATION GUIDES. */

SET VERIFY OFF;
WHENEVER SQLERROR EXIT FAILURE ROLLBACK;
WHENEVER OSERROR EXIT FAILURE ROLLBACK;

set pages 0
set linesize 32000
set feed off
set heading on
set trim on
set trims on
set term on

COLUMN short_name new_value globalshortname noprint
COLUMN global_name new_value globalname noprint
COLUMN sysdate_ts new_value currts noprint
COLUMN ON_RAC new_value gonrac noprint

DEFINE appsuser = 'APPS'

ACCEPT notVerbose DEFAULT Y PROMPT 'Enter Y for verbose mode, N to list failure messages only [Y]: '
ACCEPT dispTblSpace DEFAULT N PROMPT 'Enter Y to display tablespace information (This can sometimes take a while.) [N]: '

PROMPT
PROMPT Connect to the &appsuser account of a DMW databasse
ACCEPT tnsString PROMPT 'DMW database tnsnames alias or connect string: '
ACCEPT appsPW PROMPT '&appsuser password: ' HIDE
PROMPT
CONNECT &&appsuser/&appsPW@&&tnsString;
PROMPT
PROMPT Connected as &&appsuser@&&tnsString;
PROMPT


SELECT global_name FROM global_name;
SELECT name short_name FROM v$database;
SELECT TO_CHAR(sysdate,'YYYYMMDDHH24MISS') sysdate_ts FROM DUAL;
select value ON_RAC from v$parameter where name='cluster_database';

DEFINE logpath = 'lsw_health_checks_db_&globalshortname._&currts..log'
ACCEPT logpath DEFAULT &&logpath PROMPT 'logfile pathname [&&logpath]: ' 
SPOOL "&&logpath"
set serveroutput on size 1000000 format truncate

declare
  bVerbose CONSTANT BOOLEAN := UPPER('&&notVerbose') <> 'N';
  bDisplTblSpace BOOLEAN := UPPER ('&&dispTblSpace') = 'Y';
  DT_FMT CONSTANT VARCHAR2(30) := 'DD-MON-YYYY HH24:MI:SS';
 
  globalName CONSTANT varchar2(1000) := '&&globalname';
  globalShortName CONSTANT varchar2(1000) := '&&globalshortname';
  testts CONSTANT DATE := TO_DATE('&&currts','YYYYMMDDHH24MISS');
  gonrac CONSTANT varchar2(20) := '&&gonrac';
  
  db_hostname CONSTANT VARCHAR2(200) := fnd_profile.value_specific('CDR_DBHOST_NAME');
  db_shorthostname CONSTANT VARCHAR2(200) := regexp_replace(db_hostname,'\..*$');
  db_port CONSTANT VARCHAR2(20) := fnd_profile.value_specific('CDR_DBPORT_NUM');
  
  TMS_MIN_INSTALL CONSTANT VARCHAR2(30) := '5.3.1';
  ORACLE_VERSION CONSTANT VARCHAR2(30) := '19.0.0.0.0';
  JDK_MIN_VER CONSTANT number := '1.8';
  
  sPdbServiceName varchar2(100) :=null;
  
  earliest_release_num VARCHAR2(30);
  
  asterisks CONSTANT NUMBER := 10; -- for asterisks
 
  TYPE v100TblType IS TABLE OF VARCHAR2(100);
  cnt NUMBER;
  sectionCnt NUMBER := 1;
  
  TYPE v1000ArrType IS TABLE OF VARCHAR2(1000) INDEX BY BINARY_INTEGER;
  printArr v1000ArrType;
  instances v1000ArrType;
  startupTime DATE;
  b_success BOOLEAN;
  
  /*logReference *******/
  lLogRefBlockStart CONSTANT number :=1;
  lLogRefBlockCONT CONSTANT number :=2;
  lLogRefBlockEnd CONSTANT number :=0;
  hash CONSTANT NUMBER := 5; -- for hash
  
  
  TYPE v30DictType IS TABLE OF VARCHAR2(30) INDEX BY VARCHAR2(30);
  releases v30DictType;
  
  FUNCTION getReleaseNum (
    piReleaseStr VARCHAR2
  ) RETURN NUMBER IS
  BEGIN
    RETURN to_number(regexp_replace(piReleaseStr,'\.([[:digit:]]+)',lpad('\1',4,'0'),instr(piReleaseStr,'.')+1));
  EXCEPTION WHEN OTHERS THEN RETURN NULL;
  END getReleaseNum;

  
  PROCEDURE log_msg( p_msg VARCHAR2, p_suppress_if_not_verbose BOOLEAN DEFAULT TRUE) IS
  BEGIN
    IF bVerbose OR NOT p_suppress_if_not_verbose THEN
     printArr(printArr.COUNT+1) := p_msg;
    END IF;
  END log_msg;
  
  PROCEDURE log_error( p_msg VARCHAR2) IS
  BEGIN
    b_success := FALSE;
    printArr(printArr.COUNT+1) := NULL;
    printArr(printArr.COUNT+1) := lpad(' ',asterisks, '*') || 'FAILURE: ' || p_msg || rpad(' ',asterisks,'*');
    printArr(printArr.COUNT+1) := NULL;
  END log_error;
  
  PROCEDURE log_reference( p_msg VARCHAR2
            , p_singleLine boolean DEFAULT TRUE
            , p_BlkFlag number DEFAULT 2) IS
  BEGIN
    IF p_singleLine = TRUE then 
    printArr(printArr.COUNT+1) := NULL;
    printArr(printArr.COUNT+1) := p_msg ||' ';  
    printArr(printArr.COUNT+1) := NULL;
  ELSE 
    IF p_BlkFlag = lLogRefBlockStart THEN 
      printArr(printArr.COUNT+1) := NULL;
      printArr(printArr.COUNT+1) := 'REFERENCES ----> ';  
      printArr(printArr.COUNT+1) := ' ' ||  p_msg ||' ';  
    ELSIF p_BlkFlag = lLogRefBlockCONT THEN 
      printArr(printArr.COUNT+1) := ' ' ||  p_msg ||' ';
    ELSIF p_BlkFlag = lLogRefBlockEnd THEN 
      printArr(printArr.COUNT+1) := ' ' ||  p_msg ||' ';
      printArr(printArr.COUNT+1) := NULL;
    
    END IF;
  END IF;
  
  

  END log_reference;
  
  PROCEDURE log_section (p_title VARCHAR2) IS
    lTitle VARCHAR2(1000);
    maxwidth NUMBER := 78;
    lastLine VARCHAR2(1000) := '-';
  BEGIN
    lTitle :=  p_title || CASE WHEN b_success IS NOT NULL THEN ': ' || CASE WHEN b_success THEN 'SUCCESS' ELSE 'FAILURE' END END;
    DBMS_OUTPUT.PUT_LINE(NULL);
    DBMS_OUTPUT.PUT_LINE(rpad('-',maxwidth,'-'));
    DBMS_OUTPUT.PUT_LINE(lpad(' ',asterisks, '-') || lTitle || rpad(' ',maxwidth-(length(lTitle)+asterisks),'-'));
    DBMS_OUTPUT.PUT_LINE(rpad('-',maxwidth,'-'));
    DBMS_OUTPUT.PUT_LINE(NULL);
    FOR i IN 1 .. printArr.COUNT LOOP
      IF printArr(i) IS NULL AND (i = 1 or i= printArr.COUNT or lastLine IS NULL) THEN
        NULL;
      ELSE
        DBMS_OUTPUT.PUT_LINE(printArr(i));
      END IF;
      lastLine := printArr(i);
    END LOOP;
    printArr.DELETE;
    b_success := NULL;
    
  END log_section;
  

  PROCEDURE testJobQueue IS
    QUEUE_ENABLED CONSTANT cdr_job_queues_log.message%TYPE := 'dequeued from control Q: _JOBCONTROL_ENABLE';
    QUEUE_DISABLED CONSTANT cdr_job_queues_log.message%TYPE := 'dequeued from control Q: _JOBCONTROL_DISABLE';
    QUEUE_BEGIN  CONSTANT cdr_job_queues_log.message%TYPE := 'Begin Procedure cdr_exe_job_queues.process_queues()';
    QUEUE_END  CONSTANT cdr_job_queues_log.message%TYPE := 'End Procedure cdr_exe_job_queues.process_queues()';
    QUEUE_STOPPED CONSTANT cdr_job_queues_log.message%TYPE := 'dequeued from control Q: _JOBCONTROL_STOP';
    
    QUEUE_JOB CONSTANT cdr_job_queues_log.message%TYPE := 'dequeued from processing Q job id:';
    
    msg cdr_job_queues_log.message%TYPE;
    ts cdr_job_queues_log.log_stamp%TYPE;
    bNoJobs BOOLEAN := TRUE;
     
  begin
    b_success := TRUE;
  log_reference ('REFERENCE ----> See http://docs.oracle.com/cd/E54418_01/doc.24/e52195.pdf >> Section 18 Stopping and Starting Services and Queues');
    BEGIN
      SELECT * INTO msg, ts FROM (
        SELECT message, log_stamp
        FROM cdr_job_queues_log
        WHERE message in (QUEUE_ENABLED, QUEUE_BEGIN, QUEUE_END, QUEUE_STOPPED, QUEUE_DISABLED)
        ORDER BY log_stamp DESC, log_message_id DESC
      ) WHERE ROWNUM = 1;
      
      IF ts < startupTime THEN
        log_error('The job queue has not been restarted since the last time the database was started. Please restart.');
      ELSE
      
        CASE msg
        WHEN QUEUE_STOPPED THEN
          log_error('Job queue has been stopped. Please restart the queue. It might be run the stop processing command first.');
        WHEN QUEUE_END THEN
          log_error('Job queue process has ended. Please restart the queue.');
        WHEN QUEUE_BEGIN THEN
          log_error('Job queue has been started but has not been enabled. Please enable it.');
        WHEN QUEUE_DISABLED THEN
          log_error('Job queue has been disabled. Please enable it.');
        ELSE -- enabled
          log_msg('The job queue was last enabled on ' || TO_CHAR(ts, DT_FMT) || ' and appears to still be running.'); 
          log_msg('Please examine the following statistics on jobs. If there are a lot of recent jobs left pending or failed then the queue might need restarting.');
          log_msg('Last 10 jobs since queue was enabled:');    
          FOR i IN (
            SELECT job_id, NVL(execution_start_ts,submission_ts) ts, replace(job_status_rc,'$JOBSTATUSES$') status
            FROM cdr_jobs
            WHERE company_id = cdr_def_factory_utils.getcompanyid
            and job_id in (
            select * from (
              select to_number(replace(message,QUEUE_JOB)) job_id 
              from cdr_job_queues_log
              where log_stamp > ts
              and message like QUEUE_JOB || '%'
              order by log_stamp desc
              ) WHERE ROWNUM <=10
           )
          ) LOOP
            bNoJobs := FALSE;
            log_msg('Job ID: ' || i.job_id || '  Timestamp: ' || to_char(i.ts, DT_FMT) || '  Status: ' || i.status);
          END LOOP;
          IF bNoJobs THEN
            log_msg('No jobs have been started since the queue was enabled');
          ELSE
            log_msg('Summary of all jobs since the queue was enabled:');
            FOR i IN (
              select replace(job_status_rc,'$JOBSTATUSES$') status, count(*) cnt, max(NVL(execution_start_ts,submission_ts)) maxts from cdr_jobs
              where company_id = cdr_def_factory_utils.getcompanyid
              and job_id in (
              select to_number(replace(message,QUEUE_JOB)) job_id 
              from cdr_job_queues_log
              where log_stamp > ts
              and message like QUEUE_JOB || '%'
              ) group by job_status_rc order by maxts desc 
            ) LOOP
               log_msg('Status: ' || RPAD(i.status,15) || ' Latest Timestamp: ' || to_char(i.maxts, DT_FMT) || '  Job count: ' || i.cnt);
            END LOOP;
          END IF;
        END CASE;
      END IF;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      log_error('Job queue has never been used. It needs to be started');
    END;
  
    log_section(sectionCnt || ' ' ||'Job Queue');
  
  sectionCnt:= sectionCnt+1;
  END testJobQueue;


  PROCEDURE testMsgQueue IS
    QUEUE_ENABLED CONSTANT cdr_msg_queues_log.message%TYPE := 'dequeued from control Q: _MSGCONTROL_ENABLE';
    QUEUE_DISABLED CONSTANT cdr_msg_queues_log.message%TYPE := 'dequeued from control Q: _MSGCONTROL_DISABLE';
    QUEUE_BEGIN  CONSTANT cdr_msg_queues_log.message%TYPE := 'Begin Procedure cdr_exe_msg_submission.process_queues()';
    QUEUE_END  CONSTANT cdr_msg_queues_log.message%TYPE := 'End Procedure cdr_exe_msg_submission.process_queues()';
    QUEUE_STOPPED CONSTANT cdr_msg_queues_log.message%TYPE := 'dequeued from control Q: _MSGCONTROL_STOP';
    
    QUEUE_JOB CONSTANT cdr_msg_queues_log.message%TYPE := 'dequeued from processing Q job id:';
    
    msg cdr_msg_queues_log.message%TYPE;
    ts cdr_msg_queues_log.log_stamp%TYPE;
    bNoJobs BOOLEAN := TRUE;
     
  begin
    b_success := TRUE;
  log_reference ('REFERENCE ----> See http://docs.oracle.com/cd/E54418_01/doc.24/e52195.pdf >> Section 18 Stopping and Starting Services and Queues');
    BEGIN
      SELECT * INTO msg, ts FROM (
        SELECT message, log_stamp
        FROM cdr_msg_queues_log
        WHERE message in (QUEUE_ENABLED, QUEUE_BEGIN, QUEUE_END, QUEUE_STOPPED, QUEUE_DISABLED)
        ORDER BY log_stamp DESC, log_message_id DESC
      ) WHERE ROWNUM = 1;
      
      IF ts < startupTime THEN
        log_error('The message queue has not been restarted since the last time the database was started. Please restart.');
      ELSE
      
        CASE msg
        WHEN QUEUE_STOPPED THEN
          log_error('Message queue has been stopped. Please restart the queue. It might be run the stop processing command first.');
        WHEN QUEUE_END THEN
          log_error('Message queue process has ended. Please restart the queue.');
        WHEN QUEUE_BEGIN THEN
          log_error('Message queue has been started but has not been enabled. Please enable it.');

        WHEN QUEUE_DISABLED THEN
          log_error('Message queue has been disabled. Please enable it.');
        ELSE -- enabled
          log_msg('The message queue was last enabled on ' || TO_CHAR(ts, DT_FMT) || ' and appears to still be running.'); 
          log_msg('Please examine the following statistics. If there are a lot of recent failures then the queue might need restarting.');
          log_msg('Last 10 messages since queue was enabled:');    
          FOR i IN (
            SELECT log_message_id,  log_stamp, 
            case when message like 'Submission Successful%' then 'Submission Success'
                when message like 'CreateSubmission Failed%' then 'Submission Failure'
                when message like 'Validation of Message%' then 'Validation Failure'
                when message like 'Submission Request%' then 'Interpretation Failure'
                end status
            FROM (
              select * 
              from cdr_msg_queues_log
              where log_stamp > ts
              and msgid IS NOT NULL
              order by log_stamp desc
              ) WHERE ROWNUM <=10
          ) LOOP
            bNoJobs := FALSE;
            log_msg('Message ID: ' || i.log_message_id || '  Timestamp: ' || to_char(i.log_stamp, DT_FMT) || '  Status: ' || i.status);
          END LOOP;
          IF bNoJobs THEN
            log_msg('No messages have been logged since the queue was enabled');
          ELSE
            log_msg('Summary of all messages since the queue was enabled:');
            FOR i IN (
              select status, count(*) cnt, max(log_stamp) maxts from (
              select case when message like 'Submission Successful%' then 'Submission Success'
                when message like 'CreateSubmission Failed%' then 'Submission Failure'
                when message like 'Validation of Message%' then 'Validation Failure'
                when message like 'Submission Request%' then 'Interpretation Failure'
                end status
              , log_stamp from cdr_msg_queues_log
              where log_stamp > ts
              and msgid IS NOT NULL
              ) group by status order by maxts desc 
            ) LOOP
               log_msg('Status: ' || RPAD(i.status,25) || ' Latest Timestamp: ' || to_char(i.maxts, DT_FMT) || '  Job count: ' || i.cnt);
            END LOOP;
          END IF;
        END CASE;
      END IF;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      log_error('Message queue has never been used. It needs to be started');
    END;
  
    log_section(sectionCnt || ' ' ||'Message Queue');
    sectionCnt:= sectionCnt+1;
  END testMsgQueue;
  
  PROCEDURE testInvalidObjects IS
    CURSOR cuApps IS 
    SELECT object_name, object_type 
    FROM user_objects 
    WHERE (object_name LIKE 'DME%' OR object_name LIKE 'CDR%' or object_name LIKE 'FND%') 
    AND status = 'INVALID';
    TYPE appstbltype IS TABLE of cuApps%ROWTYPE;
    appstbl appstbltype;
    
    CURSOR cuAdapters IS
    SELECT f.name domain_name, a.name adapter_name, s.schema_name, o.object_name, o.object_type
    FROM cdr_inst_schemas s
    INNER JOIN cdr_namings w ON w.company_id = s.company_id AND w.obj_id = s.wa_obj_id 
    INNER JOIN cdr_namings a ON A.company_id = w.company_id AND a.obj_id = w.namespace_obj_id
    INNER JOIN cdr_namings f ON f.company_id = a.company_id AND f.obj_id = a.namespace_obj_id
    INNER JOIN dba_objects o ON o.owner = s.schema_name
    WHERE f.object_type_rc   = '$OBJTYPES$ADAPTERDOMAIN'
    AND f.company_id = TO_NUMBER(Fnd_Profile.VALUE('COMPANY_ID'))
    AND o.status = 'INVALID';
    TYPE adaptbltype IS TABLE of cuAdapters%ROWTYPE;
    adaptbl adaptbltype;

    header VARCHAR2(4000);
    
    FUNCTION getHeader(
      p_owner VARCHAR2
    , p_name VARCHAR2
    , p_type VARCHAR2) 
    RETURN VARCHAR2 IS
      retval VARCHAR2(4000);
    BEGIN
      SELECT text 
      INTO retval
      FROM dba_source
      WHERE owner = p_owner
      AND name = p_name
      AND type = p_type

      AND text LIKE '%/*%$Header:%*/%';
      RETURN retval;
    EXCEPTION WHEN OTHERS THEN RETURN NULL;
    END getHeader;
    
  BEGIN
  
  log_reference ('Please contact LSW Support for further information in case of invalid objects');
  
    b_success := TRUE;
    OPEN cuApps;
    FETCH cuApps BULK COLLECT INTO appstbl;
    CLOSE cuApps;
    IF appstbl.COUNT > 0 THEN
      log_error('Invalid APPS objects found');
      FOR i IN 1 .. appstbl.COUNT LOOP
        log_msg('Object name: ' || rpad(appstbl(i).object_name,31) || 'type: ' || appstbl(i).object_type, FALSE);
        header := getHeader(UPPER('&&appsuser'), appstbl(i).object_name, appstbl(i).object_type);
        IF header IS NOT NULL THEN
          log_msg(header, FALSE);
        END IF;
      END LOOP;
    ELSE
      log_msg(' All APPS objects are valid');
    END IF;
  
    log_section(sectionCnt || ' ' ||'APPS objects');
  sectionCnt:= sectionCnt+1;
    b_success := TRUE;
  log_reference ('Please contact LSW Support for further information in case of invalid Adapter objects');
    OPEN cuAdapters;
    FETCH cuAdapters BULK COLLECT INTO adaptbl;
    CLOSE cuAdapters;
    IF adaptbl.COUNT > 0 THEN
      log_error('Invalid adapter objects found');
      FOR i IN 1 .. adaptbl.COUNT LOOP
        log_msg('Domain: ' || rpad(adaptbl(i).domain_name,30) || ' Adapter: ' || rpad(adaptbl(i).adapter_name,40) || ' Schema: ' || rpad(adaptbl(i).schema_name,20) ||
        ' Object name: ' || rpad(adaptbl(i).object_name,31) || 'type: ' || adaptbl(i).object_type, FALSE);
        header := getHeader(adaptbl(i).schema_name, adaptbl(i).object_name, adaptbl(i).object_type);
        IF header IS NOT NULL THEN
          log_msg(header, FALSE);
        END IF;
     END LOOP;
    ELSE
      log_msg(' All Adapter objects are valid');
    END IF;
  
    log_section(sectionCnt|| ' ' ||'Adapter objects');
    sectionCnt:= sectionCnt+1;
  END testInvalidObjects;
  
  PROCEDURE testTMS IS
    defKey CONSTANT VARCHAR2(3) := 'DMW';
    
    CURSOR cuIntCols IS
    SELECT def_int_col_id, col_name
    FROM tms_user_int_cols
    WHERE def_integration_key = defKey
    ORDER BY def_int_col_id;
    TYPE intColsType IS TABLE OF cuIntCols%ROWTYPE;
    intCols intColsType;
    intColsChk v100TblType;

    
  BEGIN
    log_reference ('REFERENCE ----> See https://mosemp.us.oracle.com/epmos/faces/DocumentDisplay?id=2088698.1 >> Section 14 TMS Updates  >>  14.1 Run Scripts');
    b_success := TRUE;
    intColsChk := v100TblType('Therapeutic Area', 'Study', 'Data Model', 'Table', 'Column', 'Subject ID', 'Visit', 'Discrepancy');
    
    IF getReleaseNum(releases('OPA')) < getReleaseNum(TMS_MIN_INSTALL) THEN
      log_error('OPA Release: Minimum Expected Value: ' || TMS_MIN_INSTALL || '  Actual Value: ' || releases('OPA'));
    END IF;
    IF getReleaseNum(releases('TMS')) < getReleaseNum(TMS_MIN_INSTALL) THEN
      log_error('TMS Release: Minimum Expected Value: ' || TMS_MIN_INSTALL || '  Actual Value: ' || releases('TMS'));
    END IF;
    
    FOR i IN (
      SELECT DISTINCT 'OPA_SETTINGS' table_name, 'SETTING_LOCATION' column_name, setting_location instance_name
      FROM opa_settings
      WHERE setting_location NOT IN ('ALL',globalname)
      UNION ALL
      SELECT DISTINCT 'OPA_ACCOUNTS' table_name, 'INSTANCE_NAME' column_name, instance_name
      FROM opa_accounts
      WHERE instance_name <> globalname
      UNION ALL
      SELECT DISTINCT 'TMS_DEF_INSTANCES' table_name, 'DEF_INSTANCE_NAME' column_name, def_instance_name
      FROM tms_def_instances
      WHERE def_instance_name <> globalname
      UNION ALL
      SELECT DISTINCT 'TMS_DEF_INT_INSTANCES' table_name, 'DEF_INSTANCE_NAME' column_name, def_instance_name
      FROM tms_def_int_instances
      WHERE def_instance_name <> globalname
      UNION ALL
      SELECT DISTINCT 'TMS_DEF_INT_INSTANCES' table_name, 'DEF_SYNC_INSTANCE_NAME' column_name, def_sync_instance_name
      FROM tms_def_int_instances
      WHERE def_sync_instance_name <> globalname
      UNION ALL
      SELECT DISTINCT 'TMS_DEF_SYNC_INSTANCES' table_name, 'DEF_SYNC_INSTANCE_NAME' column_name, def_sync_instance_name
      FROM tms_def_sync_instances
      WHERE def_sync_instance_name <> globalname
    ) LOOP
      IF b_success  THEN
        log_error('Invalid OPA/TMS ownership instance names found');
      END IF;
      log_msg('Table: ' || rpad(i.table_name,30) || ' Column: ' || rpad(i.column_name, 30) || ' Instance name: ' || i.instance_name, FALSE);
    END LOOP;
    IF b_success THEN
      log_msg('All OPA/TMS ownership instance names are valid');
    END IF;

    log_section(sectionCnt || ' ' ||'OPA/TMS ownership');
  sectionCnt:= sectionCnt+1;
  log_reference ('REFERENCE ----> See http://docs.oracle.com/cd/E54418_01/doc.24/e52291.pdf  >> Section  6.3 Run Script dmetmsseeddata.sql');
    b_success := TRUE;
    SELECT COUNT(*) INTO cnt
    FROM tms_def_int_instances
    WHERE def_integration_key = defkey and def_instance_name = globalname and def_sync_instance_name = globalname;
    IF cnt = 0 THEN
      log_error(defKey || ' has not been registered as an integration in TMS_DEF_INT_INSTANCES for ' || globalname);
    END IF;
    SELECT COUNT(*) INTO cnt
    FROM tms_def_integrations
    WHERE def_integration_key = defkey;
    IF cnt = 0 THEN
      log_error(defKey || ' has not been registered as an integration in TMS_DEF_INTEGRATIONS');
    END IF;    
    
    OPEN cuIntCols;
    FETCH cuIntCols BULK COLLECT INTO intCols;
    CLOSE cuIntCols;
    IF intCols.COUNT < 8 THEN
      log_error('Missing Integration Column Definitions for ' || defKey || ' integration');
    ELSIF intCols.COUNT > 8 THEN
      log_error('Too many Integration Column Definitions for ' || defKey || ' integration');
    ELSE
      FOR i in 1 .. intCols.COUNT LOOP
        IF intCols(i).def_int_col_id <> i OR intCols(i).col_name <> intColsChk(i) THEN
          log_error('Invalid Integration Column Definition for ' || defKey);
          EXIT;
        END IF;
      END LOOP;
    END IF;
    IF b_success THEN
      log_msg(' TMS seed data is valid');
    END IF;
  
  
    log_section(sectionCnt || ' ' ||'TMS seed data');
  sectionCnt:= sectionCnt+1;    
    IF bVerbose THEN
      FOR i IN (
        select dict.name base_dictionary, any_data_flag
        , (select count(*) from tms_user_def_dict_domains where base_dictionary_id = dict.def_dictionary_id) domain_count
        from tms_user_dictionaries dict
        where dict.def_dictionary_type = 'B' and dict.def_dictionary_status = 'A'
        AND dict.vta_level_required_flag = 'Y'
      ) LOOP
        log_msg('Dictionary: ' || RPAD(i.base_dictionary,60) || ' Any Data?: ' || i.any_data_flag || ' Num of Domains: ' || i.domain_count);
      END LOOP;
    
      log_section(sectionCnt || ' ' ||'Active TMS coding terminologies');
    sectionCnt:= sectionCnt+1;
    END IF;
 
  END testTMS;
  
  PROCEDURE testDbParameters IS
    lValues v1000ArrType;
    lParam gv$parameter.name%TYPE;
    lVersion gv$instance.version%TYPE;
    idx NUMBER;
    lExpectedProcesses NUMBER := 1000;
    lSubSectionCnt number := 1;
    lExpectedAQTMProcs NUMBER := 1;
    lExpectedOpenLink NUMBER := 5;
    lExpectedOpenLinkPerInst NUMBER := 200;
    lExpectedJavaProcesses NUMBER := 2147483648;
    lExpectedParallelMaxServer NUMBER := 64;


    FUNCTION checkParam (
      p_param VARCHAR2
    , p_val VARCHAR2
    , equal BOOLEAN DEFAULT TRUE
    , ignoreCase BOOLEAN DEFAULT TRUE
    ) RETURN v1000ArrType IS
      vals v1000ArrType;
    BEGIN
  
    IF equal THEN 
    log_msg(sectionCnt || '.'||lSubSectionCnt||') '||upper(p_param)||' ');
    lSubSectionCnt := lSubSectionCnt+1;
    END IF;
      FOR i IN (
        SELECT inst_id, TRIM(value) val, COUNT(DISTINCT TRIM(value)) OVER() valcnt
        FROM gv$parameter
        WHERE name = p_param
        ORDER BY inst_id
      ) loop
        
        IF equal AND vals.COUNT = 0 OR i.valcnt > 1 THEN
          IF i.val is not null AND ((i.val = TRIM(p_val)) OR (ignoreCase AND UPPER(i.val) = UPPER(TRIM(p_val)))) THEN
            log_msg(' SUCCESS. '|| p_param || 
            CASE WHEN i.valcnt > 1 THEN ' - Instance ' || instances(i.inst_id) END ||
            ': value is ' || i.val);  
          ELSE
            log_error(p_param || CASE WHEN i.valcnt > 1 THEN ' - Instance ' || instances(i.inst_id) END ||
            ': Expected value: '||p_val||'   Actual value: ' || i.val);
          END IF;
        END IF;
        IF vals.COUNT = 0 OR i.valcnt > 1 THEN
          vals(i.inst_id) := i.val;
        END IF;
      END LOOP;
    
      RETURN vals;
    END checkParam;

  
     FUNCTION checkParamV1(
      p_param VARCHAR2
    , p_val VARCHAR2
    , equal BOOLEAN 
    , ignoreCase BOOLEAN DEFAULT TRUE
    ) RETURN v1000ArrType IS
      vals v1000ArrType;
    BEGIN
  
  
  
    IF equal THEN 
    log_msg(sectionCnt || '.yuytutyutyu'||lSubSectionCnt||') '||upper(p_param)||' ');
    lSubSectionCnt := lSubSectionCnt+1;
    END IF;
      FOR i IN (
        SELECT a.inst_id, TRIM(a.name) val, COUNT(DISTINCT a.inst_id) OVER() valcnt
        from gV$ACTIVE_SERVICES a,
            gv$pdbs b
        where a.inst_id = b.inst_id
            and a.con_name = b.name
            and b.name!='PDB$SEED'
            and upper(a.name) !=b.name
            and CLB_GOAL ='LONG'
      ) loop
        IF vals.COUNT = 0 OR i.valcnt > 1 THEN
          vals(i.inst_id) := i.val;
        END IF;
      END LOOP;
    
      RETURN vals;
    END checkParamV1;
    
  BEGIN
    b_success := TRUE;
  log_reference ('For '||sectionCnt||'.1, '||
          sectionCnt||'.2, ' ||
          sectionCnt||'.3, ' ||
          sectionCnt||'.4  ' ||
          sectionCnt||'.5, ' ||
          sectionCnt||'.6, ' ||
          sectionCnt||'.7, ' ||
          sectionCnt||'.8:' ||
  ' See https://docs.oracle.com/cd/E54418_01/doc.24/e52194.pdf >> Section 5.5.1 Set Up Your Environment >> 5.5.1.2 Edit init.ora '
          , false, lLogRefBlockStart);
  log_reference ('For '||sectionCnt||'.9: Documentation in progress '
          , false, lLogRefBlockCONT); 
          
  log_reference ('For '||sectionCnt||'.10: '||          
  'See https://docs.oracle.com/cd/E54418_01/doc.24/e52194.pdf >> Section 3.5 Change Default Password Settings '
          , false, lLogRefBlockCONT);
        
  log_reference ('For '|| sectionCnt||'.11: https://mosemp.us.oracle.com/epmos/faces/DocumentDisplay?id=957512.1'
          , false, lLogRefBlockend);          
  
  log_msg(sectionCnt || '.'||lSubSectionCnt||') SERVICE_NAMES ');
  lSubSectionCnt := lSubSectionCnt+1;
    lParam := 'service_names';
    lValues := checkParamV1( 'service_name',NULL, FALSE);
    IF lValues.COUNT > 0 THEN
      idx := lValues.FIRST;
      LOOP
      sPdbServiceName :=lValues(idx);
        IF TRIM(lValues(idx)) IS NULL THEN
        
           log_error(lParam || CASE WHEN lValues.COUNT > 1 THEN ' for Instance ' || instances(idx) END ||
           ': Expected value: '|| globalshortname || ', ' || globalname ||'   Actual value: ' || lValues(idx));
       
        ELSE
          log_msg(' SUCCESS. '||lParam || CASE WHEN lValues.COUNT > 1 THEN ' for Instance ' || instances(idx) END ||
          ': value is ' || lValues(idx));  
        END IF;
        EXIT WHEN idx = lValues.LAST;
        idx := lValues.NEXT(idx);
      END LOOP;
    END IF;

    IF gonrac ='TRUE' THEN
      log_msg(sectionCnt || '.'||lSubSectionCnt||') REMOTE_LISTENER ');
      lSubSectionCnt := lSubSectionCnt+1; 

      lParam := 'remote_listener';
      lValues := checkParam(lParam, NULL, FALSE); 
      IF lValues.COUNT > 0 THEN
        idx := lValues.FIRST;
        LOOP
            Begin
              IF regexp_count(REPLACE(lValues(idx),' '),db_hostname||':'||db_port|| '$', 1, 'i')  = 0 THEN
                
                 log_error(lParam || CASE WHEN lValues.COUNT > 1 THEN ' for Instance ' || instances(idx) END ||
                 ': Expected value: '|| db_hostname||':'||db_port || '  Actual value: ' || lValues(idx));
            
              ELSE
                log_msg(' SUCCESS. '||lParam || CASE WHEN lValues.COUNT > 1 THEN ' for Instance ' || instances(idx) END ||
                        ': value is ' || lValues(idx));    
              END IF;
    
    
              EXIT WHEN idx = lValues.LAST;
              idx := lValues.NEXT(idx);
            EXCEPTION WHEN OTHERS THEN
              log_error(lParam || CASE WHEN lValues.COUNT > 1 THEN ' for Instance ' || instances(idx) END ||
                 ': Expected value: '|| db_hostname||':'||db_port || '  Actual value: ' || lValues(idx));
          
            END;
        END LOOP;
      END IF;
    
    ELSE

      log_msg(sectionCnt || '.'||lSubSectionCnt||') LOCAL_LISTENER ');
      lSubSectionCnt := lSubSectionCnt+1; 
                        
      lParam := 'local_listener';
      lValues := checkParam( lParam,NULL, FALSE);
      IF lValues.COUNT > 0 THEN
        idx := lValues.FIRST;
        LOOP
          Begin
              IF regexp_count(REPLACE(lValues(idx),' '),db_hostname||':'||db_port|| '$', 1, 'i')  = 0 THEN
                
                 log_error(lParam || CASE WHEN lValues.COUNT > 1 THEN ' for Instance ' || instances(idx) END ||
                 ': Expected value: '|| db_hostname||':'||db_port || '  Actual value: ' || lValues(idx));
            
              ELSE
                log_msg(' SUCCESS. '||lParam || CASE WHEN lValues.COUNT > 1 THEN ' for Instance ' || instances(idx) END ||
                        ': value is ' || lValues(idx));    
              END IF;
    
    
              EXIT WHEN idx = lValues.LAST;
              idx := lValues.NEXT(idx);
            EXCEPTION WHEN OTHERS THEN
              log_error(lParam || CASE WHEN lValues.COUNT > 1 THEN ' for Instance ' || instances(idx) END ||
                 ': Expected value: '|| db_hostname||':'||db_port || '  Actual value: ' || lValues(idx));          
            END;
        END LOOP;
      END IF; 

    END IF;


  
  log_msg(sectionCnt || '.'||lSubSectionCnt||') Compatible ');
  lSubSectionCnt := lSubSectionCnt+1;   
    BEGIN
      SELECT DISTINCT version INTO lVersion FROM gv$instance;
      lParam := 'compatible';
      lValues := checkParam(lParam, NULL, FALSE);
      IF lValues.COUNT > 0 THEN
        idx := lValues.FIRST;
        LOOP
          IF lVersion LIKE lValues(idx) || '%' THEN
            log_msg(' SUCCESS. '||lParam || CASE WHEN lValues.COUNT > 1 THEN ' for Instance ' || instances(idx) END ||': value is ' || lValues(idx));  
          ELSE
            log_error(lParam || CASE WHEN lValues.COUNT > 1 THEN ' for Instance ' || instances(idx) END || ': Expected value: ' || lVersion || '  Actual value: ' || lValues(idx)); 
      
          END IF;
          EXIT WHEN idx = lValues.LAST;
          idx := lValues.NEXT(idx);
        END LOOP;
      END IF;
    EXCEPTION WHEN TOO_MANY_ROWS THEN
      log_error('multiple instance database has conflicting versions in its instances');
   
    END;

  log_msg(sectionCnt || '.'||lSubSectionCnt||') JOB_QUEUE_PROCESSES ');
  lSubSectionCnt := lSubSectionCnt+1;   

    lParam := 'job_queue_processes';
    lValues := checkParam(lParam, NULL, FALSE);
    IF lValues.COUNT > 0 THEN
      idx := lValues.FIRST;
      LOOP
        BEGIN
          IF TO_NUMBER(lValues(idx)) < lExpectedProcesses THEN
             log_error(lParam || CASE WHEN lValues.COUNT > 1 THEN ' for Instance ' || instances(idx) END ||
             ': Expected value: '|| lExpectedProcesses ||'   Actual value: ' || lValues(idx));
       
          ELSE
            log_msg(' SUCCESS. '||lParam || CASE WHEN lValues.COUNT > 1 THEN ' for Instance ' || instances(idx) END ||
            ': value is ' || lValues(idx));  
          END IF;
          EXIT WHEN idx = lValues.LAST;
          idx := lValues.NEXT(idx);
        EXCEPTION WHEN OTHERS THEN
          log_error(lParam || CASE WHEN lValues.COUNT > 1 THEN ' for Instance ' || instances(idx) END ||
             ': Expected value: '|| lExpectedProcesses ||'   Actual value: ' || lValues(idx));
      
        END;
      END LOOP;
    END IF;

lValues := checkParam('global_names','FALSE');

  log_msg(sectionCnt || '.'||lSubSectionCnt||') parallel_max_servers ');
  lSubSectionCnt := lSubSectionCnt+1;   

    lParam := 'parallel_max_servers';
    lValues := checkParam(lParam, NULL, FALSE);
    IF lValues.COUNT > 0 THEN
      idx := lValues.FIRST;
      LOOP
        BEGIN
          IF TO_NUMBER(lValues(idx)) < lExpectedParallelMaxServer THEN
             log_error(lParam || CASE WHEN lValues.COUNT > 1 THEN ' for Instance ' || instances(idx) END ||
             ': Expected value: '|| lExpectedParallelMaxServer ||'   Actual value: ' || lValues(idx));
       
          ELSE
            log_msg(' SUCCESS. '||lParam || CASE WHEN lValues.COUNT > 1 THEN ' for Instance ' || instances(idx) END ||
            ': value is ' || lValues(idx));  
          END IF;
          EXIT WHEN idx = lValues.LAST;
          idx := lValues.NEXT(idx);
        EXCEPTION WHEN OTHERS THEN
          log_error(lParam || CASE WHEN lValues.COUNT > 1 THEN ' for Instance ' || instances(idx) END ||
             ': Expected value: '|| lExpectedParallelMaxServer ||'   Actual value: ' || lValues(idx));
      
        END;
      END LOOP;
    END IF;

    

  log_msg(sectionCnt || '.'||lSubSectionCnt||') aq_tm_processes ');
  lSubSectionCnt := lSubSectionCnt+1;   
    lParam := 'aq_tm_processes';
    lValues := checkParam(lParam, NULL, FALSE);
    IF lValues.COUNT > 0 THEN
      idx := lValues.FIRST;
      LOOP
        BEGIN
          IF TO_NUMBER(lValues(idx)) < lExpectedAQTMProcs THEN
             log_error(lParam || CASE WHEN lValues.COUNT > 1 THEN ' for Instance ' || instances(idx) END ||
             ': Expected value: '|| lExpectedAQTMProcs ||'   Actual value: ' || lValues(idx));
       
          ELSE
            log_msg(' SUCCESS. '||lParam || CASE WHEN lValues.COUNT > 1 THEN ' for Instance ' || instances(idx) END ||
            ': value is ' || lValues(idx));  
          END IF;
          EXIT WHEN idx = lValues.LAST;
          idx := lValues.NEXT(idx);
        EXCEPTION WHEN OTHERS THEN
          log_error(lParam || CASE WHEN lValues.COUNT > 1 THEN ' for Instance ' || instances(idx) END ||
             ': Expected value: '|| lExpectedAQTMProcs ||'   Actual value: ' || lValues(idx));
      
        END;
      END LOOP;
    END IF;
    
  log_msg(sectionCnt || '.'||lSubSectionCnt||') open_links ');
  lSubSectionCnt := lSubSectionCnt+1; 

    
    lParam := 'open_links';
    lValues := checkParam(lParam, NULL, FALSE);    
    IF lValues.COUNT > 0 THEN
      idx := lValues.FIRST;
      LOOP
        BEGIN
          IF TO_NUMBER(lValues(idx)) < lExpectedOpenLink THEN
             log_error(lParam || CASE WHEN lValues.COUNT > 1 THEN ' for Instance ' || instances(idx) END ||
             ': Expected value: '|| lExpectedOpenLink ||'   Actual value: ' || lValues(idx));
       
          ELSE
            log_msg(' SUCCESS. '||lParam || CASE WHEN lValues.COUNT > 1 THEN ' for Instance ' || instances(idx) END ||
            ': value is ' || lValues(idx));  
          END IF;
          EXIT WHEN idx = lValues.LAST;
          idx := lValues.NEXT(idx);
        EXCEPTION WHEN OTHERS THEN
          log_error(lParam || CASE WHEN lValues.COUNT > 1 THEN ' for Instance ' || instances(idx) END ||
             ': Expected value: '|| lExpectedOpenLink ||'   Actual value: ' || lValues(idx));
      
        END;
      END LOOP;
    END IF;

  log_msg(sectionCnt || '.'||lSubSectionCnt||') open_links_per_instance ');
  lSubSectionCnt := lSubSectionCnt+1;     
    
    lParam := 'open_links_per_instance';
    lValues := checkParam(lParam, NULL, FALSE);    
    IF lValues.COUNT > 0 THEN
      idx := lValues.FIRST;
      LOOP
        BEGIN
          IF TO_NUMBER(lValues(idx)) < lExpectedOpenLinkPerInst THEN
             log_error(lParam || CASE WHEN lValues.COUNT > 1 THEN ' for Instance ' || instances(idx) END ||
             ': Expected value: '|| lExpectedOpenLinkPerInst ||'   Actual value: ' || lValues(idx));
       
          ELSE
            log_msg(' SUCCESS. '||lParam || CASE WHEN lValues.COUNT > 1 THEN ' for Instance ' || instances(idx) END ||
            ': value is ' || lValues(idx));  
          END IF;
          EXIT WHEN idx = lValues.LAST;
          idx := lValues.NEXT(idx);
        EXCEPTION WHEN OTHERS THEN
          log_error(lParam || CASE WHEN lValues.COUNT > 1 THEN ' for Instance ' || instances(idx) END ||
             ': Expected value: '|| lExpectedOpenLinkPerInst ||'   Actual value: ' || lValues(idx));
      
        END;
      END LOOP;
    END IF;    

  log_msg(sectionCnt || '.'||lSubSectionCnt||') processes ');
  lSubSectionCnt := lSubSectionCnt+1; 

    lParam := 'processes';
    lValues := checkParam(lParam, NULL, FALSE);    
    IF lValues.COUNT > 0 THEN
      idx := lValues.FIRST;
      LOOP
        BEGIN
          IF TO_NUMBER(lValues(idx)) < lExpectedProcesses THEN
             log_error(lParam || CASE WHEN lValues.COUNT > 1 THEN ' for Instance ' || instances(idx) END ||
             ': Expected value: '|| lExpectedProcesses ||'   Actual value: ' || lValues(idx));
       
          ELSE
            log_msg(' SUCCESS. '||lParam || CASE WHEN lValues.COUNT > 1 THEN ' for Instance ' || instances(idx) END ||
            ': value is ' || lValues(idx));  
          END IF;
          EXIT WHEN idx = lValues.LAST;
          idx := lValues.NEXT(idx);
        EXCEPTION WHEN OTHERS THEN
          log_error(lParam || CASE WHEN lValues.COUNT > 1 THEN ' for Instance ' || instances(idx) END ||
             ': Expected value: '|| lExpectedProcesses ||'   Actual value: ' || lValues(idx));
      
        END;
      END LOOP;
    END IF;    

  log_msg(sectionCnt || '.'||lSubSectionCnt||') java_pool_size ');
  lSubSectionCnt := lSubSectionCnt+1;  

    lParam := 'java_pool_size';
    lValues := checkParam(lParam, NULL, FALSE);    
    IF lValues.COUNT > 0 THEN
      idx := lValues.FIRST;
      LOOP
        BEGIN
          IF TO_NUMBER(lValues(idx)) < lExpectedJavaProcesses THEN
             log_error(lParam || CASE WHEN lValues.COUNT > 1 THEN ' for Instance ' || instances(idx) END ||
             ': Expected value: '|| lExpectedJavaProcesses ||'   Actual value: ' || lValues(idx));
       
          ELSE
            log_msg(' SUCCESS. '||lParam || CASE WHEN lValues.COUNT > 1 THEN ' for Instance ' || instances(idx) END ||
            ': value is ' || lValues(idx));  
          END IF;
          EXIT WHEN idx = lValues.LAST;
          idx := lValues.NEXT(idx);
        EXCEPTION WHEN OTHERS THEN
          log_error(lParam || CASE WHEN lValues.COUNT > 1 THEN ' for Instance ' || instances(idx) END ||
             ': Expected value: '|| lExpectedJavaProcesses ||'   Actual value: ' || lValues(idx));
      
        END;
      END LOOP;
    END IF;    




    lValues := checkParam('open_cursors','1000');
    lValues := checkParam('optimizer_features_enable','19.1.0');
    lValues := checkParam('sec_case_sensitive_logon','FALSE');
    lValues := checkParam('_system_trig_enabled','TRUE');
    lValues := checkParam('_sql_plan_directive_mgmt_control','0');
    lValues := checkParam('_optimizer_dsdir_usage_control','0');
    lValues := checkParam('_optimizer_gather_stats_on_conventional_dml','FALSE');
    lValues := checkParam('_optimizer_use_stats_on_conventional_dml','FALSE');
    lValues := checkParam('container_data','CURRENT_DICTIONARY'); 
    lValues := checkParam('use_large_pages','Only');
    lValues := checkParam('java_jit_enabled','TRUE');
    lValues := checkParam('_optimizer_gather_stats_on_load','FALSE');
    lValues := checkParam('_column_tracking_level','1');
    lValues := checkParam('_enable_NUMA_support','FALSE');
    lValues := checkParam('_enable_NUMA_optimization','FALSE');
    lValues := checkParam('_gc_persistent_read_mostly','FALSE');
    lValues := checkParam('shared_pool_size','0');
    log_msg(' For Shared Pool DB parameter please execute below sql from CDB and make sure the shared_pool_size is set at CDB:
                      SELECT
                                  case when a.con_id=0 then ''CDB$ROOT''
                                  else pdb_name
                                  end con_nam,
                                  name,
                                  value
                              FROM
                                  v$system_parameter   a
                                  LEFT JOIN dba_pdbs   b
                                  ON ( a.con_id = b.pdb_id )
                              WHERE
                                name IN (''shared_pool_size'');
            ');

    
  



    log_section(sectionCnt || ' ' ||'Global Database Parameters');
  sectionCnt:= sectionCnt+1;
  END testDbParameters;
  
  PROCEDURE testSystemProfiles IS 
    profVal VARCHAR2(500);
    tmpChar VARCHAR2(500);
    LSHAppId NUMBER := 3006;
  lSubSectionCnt number := 1;
    
    FUNCTION checkProfile(p_profile VARCHAR2
                       ,p_val     VARCHAR2
                       ,equal     BOOLEAN := TRUE
                       ,ignoreCase BOOLEAN := FALSE
                       ,lErrMsg VARCHAR2 DEFAULT NULL
                       ) RETURN VARCHAR2 IS
      val    VARCHAR2(255);
    BEGIN
    IF p_profile ='LSW_SSO_INTEGRATED' THEN
      log_msg(sectionCnt || '.'||lSubSectionCnt||') '||upper(p_profile)||' and LSW_SSO_LOGOUT_SUCCESS_URL ');
    ELSIF p_profile <>'LSW_SSO_LOGOUT_SUCCESS_URL' THEN
      log_msg(sectionCnt || '.'||lSubSectionCnt||') '||upper(p_profile)||' ');
    END IF;
    lSubSectionCnt := lSubSectionCnt+1;
      val := FND_PROFILE.VALUE_SPECIFIC(p_profile, null, null, LSHAppId);
      if p_profile ='CDR_DB_SERVICE_NAME' THEN
        if val IS NOT NULL  
            and val = sPdbServiceName  THEN
          log_msg(' SUCCESS. '||p_profile||': value is defined ' || val);
        ELSE
          log_error( CASE WHEN lErrMsg IS NOT NULL THEN lErrMsg || ' ' end || 
            p_profile||': Should be defined same as v$PDB.name');
        end if;
      ELSIF p_profile IN ('CDR_SCAN_HOST_NAME','CDR_SCAN_PORT_NUM') 
            and gonrac ='TRUE' then
        if val IS NOT NULL THEN
          log_msg(' SUCCESS. '||p_profile||': value is defined ' || val);
        ELSE
          log_error( CASE WHEN lErrMsg IS NOT NULL THEN lErrMsg || ' ' end || 
            p_profile||': Should be defined, no value is set ');
        end if;
      ELSIF (equal) THEN
        IF val is not null AND ((val = p_val) OR (ignoreCase AND UPPER(val) = UPPER(p_val))) THEN
          log_msg(' SUCCESS. '||p_profile||': value is ' || val);
        ELSE 
          log_error( CASE WHEN lErrMsg IS NOT NULL THEN lErrMsg || ' ' end || 
            p_profile||': Expected value: '||p_val||'   Actual value: ' || val);
        END IF;
      END IF;
      RETURN val;
    END;
    
  BEGIN
    b_success := TRUE;
  
  log_reference ('For '||sectionCnt||'.1 : See http://docs.oracle.com/cd/E54418_01/doc.24/e52291.pdf >>  Section 4 Integrate Oracle Health Sciences InForm >> 4.2 Use Character Semantics '
        , false, lLogRefBlockStart);
  log_reference ('For '||sectionCnt||'.2 : See https://mosemp.us.oracle.com/epmos/faces/DocumentDisplay?id=1960221.1 >> 4.1.4 Bug 20162272'
        , false, lLogRefBlockCONT);
        
  log_reference ('For '||sectionCnt||'.3 : See https://docs.oracle.com/cd/E54418_01/doc.24/e52194.pdf>> Section  5.11.1 Set AuditTrail:Activate Profile to Yes '
        , false, lLogRefBlockCONT);
  log_reference ('For '||sectionCnt||'.4 : See https://docs.oracle.com/cd/E54418_01/doc.24/e52194.pdf >>  Section 7.9.2 Change Your FND_Validation_Level Profile '
        , false, lLogRefBlockCONT);       
  log_reference ('For '||sectionCnt||'.5 : Ignore if your environment is not integrated with IAMS, otherwise contact LSW Support '
        , false, lLogRefBlockCONT);
  log_reference ('For '||sectionCnt||'.6 : See http://docs.oracle.com/cd/E54418_01/doc.24/e52292.pdf >> Section 8 Administration'||
          ' >> Setting Profiles >> Increase the Maximum Number of Nested Domains ', false, lLogRefBlockCONT);
  log_reference ('For '||sectionCnt||'.7 : See http://docs.oracle.com/cd/E54418_01/doc.24/e52195.pdf  >> Section 3 Setting Profile Values >> Setting Native Client Encoding  '
        , false, lLogRefBlockCONT);
  log_reference ('For '||sectionCnt||'.8 : See http://docs.oracle.com/cd/E54418_01/doc.24/e52195.pdf '||
          '>>Section 3 Setting Profile Values >> Gathering Work Area Schema Statistics' , false, lLogRefBlockend);
        

  
          
    profVal := checkProfile('LSH_USE_CHAR_SEMANTICS','$YESNO$YES');
    profVal := checkProfile('DMW:BLIND_INFORM_HIDDEN_ITEMS','$YESNO$YES');
        
    profVal := checkProfile('AUDITTRAIL:ACTIVATE', 'Y', TRUE, TRUE
      , ' This check applies only to Production environments. ' );
    profVal := checkProfile('FND_VALIDATION_LEVEL', 'ERROR');
    profVal := checkProfile('LSW_SSO_INTEGRATED', '$YESNO$YES', TRUE, TRUE
      , '(only if IAMS integration expected, otherwise ignore):');
      
    IF profVal = '$YESNO$YES' THEN
      profVal := checkProfile('LSW_SSO_LOGOUT_SUCCESS_URL',null, FALSE);
      IF profVal IS NULL OR length(profVal) = 0 THEN
        log_error('LSW_SSO_LOGOUT_SUCCESS_URL: Value may not be NULL in Single-Sign-On environments');
    
      END IF;
    END IF;

    profVal := checkProfile('LSH: DOMAIN NESTING LEVELS','LEVEL_9', FALSE);
    IF (profVal IS NOT NULL) THEN
      tmpCHAR := substr(profVal, -1);
      IF (TO_NUMBER(tmpCHAR) >= 6) THEN
        log_msg(' SUCCESS. LSH: DOMAIN NESTING LEVELS: value is '||profVal);
      ELSE
        log_error('LSH: DOMAIN NESTING LEVELS: Expected value: LEVEL_9   Actual value:'||profVal);
    
      END IF;
    END IF;
    profVal := checkProfile('FND_NATIVE_CLIENT_ENCODING', 'UTF8');
    profVal := checkProfile('CDR_GATHER_WASCHEMA_STATS','$YESNO$YES');
    profVal := checkProfile('CDR_DB_SERVICE_NAME','$YESNO$YES');
    profVal := checkProfile('CDR_SCAN_HOST_NAME','$YESNO$YES');
    profVal := checkProfile('CDR_SCAN_PORT_NUM','$YESNO$YES');
        
    log_section(sectionCnt || ' ' ||'System Profile Values');
  sectionCnt:= sectionCnt+1;
    IF bVerbose THEN
      FOR i IN (
        select profile_option_name, fnd_profile.value_specific(profile_option_name, null, null, lshAppId) val
        from fnd_profile_options
        where application_id = LSHAppId
        order by profile_option_name
      ) LOOP
        log_msg(RPAD(i.profile_option_name || ':',52) || i.val);
      END LOOP;
    
      log_section(sectionCnt || ' ' ||'DMW/LSH profile settings');
    sectionCnt:= sectionCnt+1;    
    END IF;
  
  END testSystemProfiles;

  PROCEDURE testDpServer IS
    tmpAll  NUMBER;
    tmpText NUMBER;
    tmpSAS  NUMBER;
    tmpRootFolders NUMBER;
    tmpNum NUMBER;
  lSubSectionCnt number :=1;
                dpServerDate DATE;
                now          DATE;
  BEGIN
    b_success := TRUE;
  
  log_reference ('For '||sectionCnt||'.1 : See http://docs.oracle.com/cd/E54418_01/doc.24/e52291.pdf >>  Section 5 Configure File Watcher Support'
        , false, lLogRefBlockStart);
  log_reference ('For '||sectionCnt||'.2 : See http://oracle.pharma.com/cdr/esr.xsd'  , false, lLogRefBlockend);

    log_msg(sectionCnt || '.'||lSubSectionCnt||') DP Server Setup');
    lSubSectionCnt := lSubSectionCnt+1; 
  -- Verify the DP Server was started after the profile values for File Watcher Root Folders were modified
    SELECT COUNT(root_dir) INTO tmpRootFolders FROM dme_watcher_root_folders;
    IF (tmpRootFolders > 0) THEN
      IF (tmpRootFolders = 3 OR tmpRootFolders = 6) THEN
        log_msg(' Valid. File Watcher Root Folders are valid. Number of root folders: '||tmpRootFolders);
      ELSE
        log_error('DMW:FWR_ROOT_FOLDER% profile values are not set properly. Expected number: 3 or 6. Actual number: '||tmpRootFolders);
      END IF;
    ELSE
      log_error('Stop and restart the DP Server so the application is updated with the File Watcher Root Folders.');
    END IF;
  
  -- Verify the DP Servers for File Watcher have db sessions.
    BEGIN
      SELECT value_number INTO tmpAll from dme_watcher_options WHERE option_name = 'DPSERVER_ALL';
    EXCEPTION WHEN NO_DATA_FOUND THEN
        tmpAll := NULL;
    END;
    BEGIN
      SELECT value_number INTO tmpText from dme_watcher_options WHERE option_name = 'DPSERVER_TEXT';
    EXCEPTION WHEN NO_DATA_FOUND THEN
        tmpText := NULL;
    END;
    BEGIN
      SELECT value_number INTO tmpSAS from dme_watcher_options WHERE option_name = 'DPSERVER_SAS';
    EXCEPTION WHEN NO_DATA_FOUND THEN
        tmpSAS := NULL;
    END;
    IF (tmpAll IS NULL AND tmpText IS NULL AND tmpSAS IS NULL) THEN
      log_error('No DP Server is Configured for File Watcher. Select the DP Server(s) in the DMW admin screen.');
    ELSE
      IF (tmpAll IS NOT NULL AND tmpRootFolders = 3) THEN
                    log_msg(' Valid. One DP Server to load both SAS and Text is configured for File Watcher.');
        SELECT count(*) INTO tmpNum FROM gv$session   
        WHERE upper(substr(machine,1,decode(instr(machine,'.'),0,length(machine),instr(machine,'.')-1))) = upper(
          (SELECT substr(machine,1,decode(instr(machine,'.'),0,length(machine),instr(machine,'.')-1)) FROM cdr_service_locations_v WHERE service_location_id =
            (SELECT value_number FROM dme_watcher_options WHERE option_name = 'DPSERVER_ALL')
                  )
        ) AND username = 'CDR_DPSERVER';
        IF (tmpNum < 1) THEN
          log_error('The DP Server for File Watcher is not running.  Please start the DP Server for both Text and SAS');
                                ELSE
                                  log_msg(' The DP Server for File Watcher is running.');
        END IF;
      ELSE
        IF (tmpText IS NOT NULL) THEN
                                  log_msg(' Valid. A DP Server to load Text files is configured for File Watcher.');
          SELECT count(*) INTO tmpNum FROM gv$session   
          WHERE upper(substr(machine,1,decode(instr(machine,'.'),0,length(machine),instr(machine,'.')-1))) = upper(
            (SELECT substr(machine,1,decode(instr(machine,'.'),0,length(machine),instr(machine,'.')-1)) FROM cdr_service_locations_v WHERE service_location_id =
              (SELECT value_number FROM dme_watcher_options WHERE option_name = 'DPSERVER_TEXT')
                  )
          ) AND username = 'CDR_DPSERVER';
          IF (tmpNum < 1) THEN
            log_error('The Text DP Server for File Watcher is not running.  Please start the Text DP Server.');
                                  ELSE
                                    log_msg(' Valid. The DP Server for text loads is running.');
            END IF;
        END IF;
        IF (tmpSAS IS NOT NULL) THEN
                                  log_msg(' Valid. A DP Server to load SAS files is configured for File Watcher.');
          SELECT count(*) INTO tmpNum FROM gv$session   
          WHERE upper(substr(machine,1,decode(instr(machine,'.'),0,length(machine),instr(machine,'.')-1))) = upper(
            (SELECT substr(machine,1,decode(instr(machine,'.'),0,length(machine),instr(machine,'.')-1)) FROM cdr_service_locations_v WHERE service_location_id =
              (SELECT value_number FROM dme_watcher_options WHERE option_name = 'DPSERVER_SAS')
                  )
          ) AND username = 'CDR_DPSERVER';
          IF (tmpNum < 1) THEN
            log_error('The SAS DP Server for File Watcher is not running.  Please start the SAS DP Server.');
                                  ELSE
                                    log_msg(' Valid. The DP Server for SAS loads is running.');
          END IF;
        END IF;
      END IF;
    END IF;
  
    log_msg(sectionCnt || '.'||lSubSectionCnt||') XML Schema Setup');
    lSubSectionCnt := lSubSectionCnt+1; 
  
-- Check if the xml schema is installed
    SELECT count(*)  INTO tmpNum FROM DBA_XML_SCHEMAS 
    WHERE owner = 'APPS' AND schema_url = 'http://oracle.pharma.com/cdr/esr.xsd';
    IF (tmpNum <> 1) THEN
      log_error('XML Schema is missing. Please run the LSH Post_installation to register the XML schema http://oracle.pharma.com/cdr/esr.xsd.');
    ELSE
      log_msg(' Valid. The XML Schema, http://oracle.pharma.com/cdr/esr.xsd, is registered.');
    END IF;
  
    log_section(sectionCnt || ' ' ||'DP server');
  sectionCnt:= sectionCnt+1;
  END testDpServer;
  
  PROCEDURE testServiceLocations IS
    enabled VARCHAR2(30);
    suggested_count NUMBER := 100;
    CURSOR cuSvc IS
      SELECT location_name, service_type_rc, machine, enabled_flag_rc, number_execution_entries,launch_wait, reuse_wait_time  
      FROM cdr_services s
      INNER JOIN cdr_service_locations l
      ON l.service_location_id = s.service_location_id
      ORDER BY DECODE(service_type_rc,'$SERVICETYPES$PLSQL',0,1), location_name,service_type_rc;
    TYPE svcTbltype IS TABLE OF cuSvc%ROWTYPE;
    svcTbl svcTblType;
    
    plsql_defined BOOLEAN := FALSE;
    service_num NUMBER := 100;
    plsql_service_num NUMBER := 500;
    wait_num NUMBER := 30;
    reuse_num NUMBER := 5;
    errMsg VARCHAR2(1000);
--    lshMT_machine VARCHAR2(1000);
    
  BEGIN
    b_success := TRUE;
  log_reference ('REFERENCE ----> See http://docs.oracle.com/cd/E54418_01/doc.24/e52195.pdf >> Section 1 Setting Up Services >> Defining Service Locations');
  
--    lshMT_machine := regexp_replace(fnd_profile.value_specific('APPS_WEB_AGENT'), '.*//([^:/]+).*','\1');
    
    OPEN cuSvc;
    FETCH cuSvc BULK COLLECT INTO svcTbl;
    CLOSE cuSvc;
    
    FOR i IN 1 .. svcTbl.COUNT LOOP
      IF i > 1 AND NOT plsql_defined THEN
        log_error('The PLSQL service has not been defined');
      END IF;
      IF svcTbl(i).service_type_rc = '$SERVICETYPES$PLSQL' THEN
        IF plsql_defined THEN
          log_error('More than one PLSQL service is defined');
        END IF;
        plsql_defined := TRUE;
        IF svcTbl(i).enabled_flag_rc <> '$YESNO$YES' THEN
          log_error('The PLSQL service has not been enabled');
        END IF;
        IF UPPER(globalShortName) LIKE   UPPER(svcTbl(i).location_name||'%') 
            and svcTbl(i).enabled_flag_rc = '$YESNO$YES' THEN
          log_error('The PLSQL service location name should match the SID. Expected result: ' || 
            globalShortname || '  Actual result: ' || svcTbl(i).location_name);
        END IF;

      END IF;
      IF svcTbl(i).enabled_flag_rc = '$YESNO$YES' 
        AND svcTbl(i).service_type_rc IN ('$SERVICETYPES$PLSQL')
              --- *** add sas services?
      THEN
        errmsg := NULL;
        IF svcTbl(i).number_execution_entries < plsql_service_num THEN
          errMsg := errMsg || '    Number of Instances: Expected: ' || plsql_service_num || '  Actual: ' ||  svcTbl(i).number_execution_entries;
        END IF;
        IF svcTbl(i).launch_wait < wait_num THEN
          errMsg := errMsg || '    Launch Wait: Expected: ' || wait_num || '  Actual: ' ||  svcTbl(i).launch_wait;
        END IF;
        IF svcTbl(i).reuse_wait_time < reuse_num THEN
          errMsg := errMsg || '    Reuse Wait: Expected: ' || reuse_num || '  Actual: ' ||  svcTbl(i).reuse_wait_time;
        END IF;
        
        IF errmsg IS NOT NULL THEN
          log_error('Location: ' || svcTbl(i).location_name || '  Service type: ' || SUBSTR(svcTbl(i).service_type_rc, INSTR(svcTbl(i).service_type_rc, '$', 2)+1) ||
          '  ' || TRIM(errMsg));
        END IF;
          
      END IF;
      
      IF svcTbl(i).enabled_flag_rc = '$YESNO$YES' 
        AND svcTbl(i).service_type_rc IN ( '$SERVICETYPES$PLSQLDEV', '$SERVICETYPES$TEXT', '$SERVICETYPES$CDRUNZIP')
              --- *** add sas services?
      THEN
        errmsg := NULL;
        IF svcTbl(i).number_execution_entries < service_num THEN
          errMsg := errMsg || '    Number of Instances: Expected: ' || service_num || '  Actual: ' ||  svcTbl(i).number_execution_entries;
        END IF;
        IF svcTbl(i).launch_wait < wait_num THEN
          errMsg := errMsg || '    Launch Wait: Expected: ' || wait_num || '  Actual: ' ||  svcTbl(i).launch_wait;
        END IF;
        IF svcTbl(i).reuse_wait_time < reuse_num THEN
          errMsg := errMsg || '    Reuse Wait: Expected: ' || reuse_num || '  Actual: ' ||  svcTbl(i).reuse_wait_time;
        END IF;
        
        IF errmsg IS NOT NULL THEN
          log_error('Location: ' || svcTbl(i).location_name || '  Service type: ' || SUBSTR(svcTbl(i).service_type_rc, INSTR(svcTbl(i).service_type_rc, '$', 2)+1) ||
          '  ' || TRIM(errMsg));
        END IF;
          
      END IF;
      
    END LOOP;
  
    log_section(sectionCnt || ' ' ||'Service Locations');
  sectionCnt:= sectionCnt+1;
    IF bVerbose THEN
      FOR i IN 1 .. svcTbl.COUNT LOOP
        IF svcTbl(i).enabled_flag_rc = '$YESNO$YES' THEN
          log_msg('Location: ' || RPAD(svcTbl(i).location_name, 30) || ' Service: ' ||
            RPAD(SUBSTR(svcTbl(i).service_type_rc, INSTR(svcTbl(i).service_type_rc, '$', 2)+1), 16) ||
            ' Instances:' || LPAD(svcTbl(i).number_execution_entries, 5) ||
            '  Launch wait: ' || LPAD(svcTbl(i).launch_wait, 4) ||
            '  Reuse wait: ' || LPAD(svcTbl(i).reuse_wait_time, 4) ||
            '  Machine: ' || svcTbl(i).machine
            );
        END IF;
      END LOOP;
    
      log_section(sectionCnt || ' ' ||'Enabled service locations');
      sectionCnt:= sectionCnt+1;
    END IF;
 
  END testServiceLocations;
  
  PROCEDURE tablespaces IS
  BEGIN
       b_success := TRUE;
     log_reference ('Please contact LSW Support for further information in case of failure');
      FOR i IN (
                select tablespace_name from (
            select  tablespace_name from dba_tables
            where  (owner like 'CDR%' or owner in ('TMS','OPA','SYS','APPLSYS','CTXSYS'))
            and tablespace_name is not null
            union
            select  tablespace_name from dba_indexes 
            where  (table_owner like 'CDR%'  or table_owner in ('TMS','OPA','SYS', 'APPLSYS','CTXSYS'))
            and tablespace_name is not null
          ) t 
          where NOT EXISTS(select tablespace_name from dba_free_space s where s.tablespace_name = t.tablespace_name)
      ) LOOP
        IF b_success THEN
            log_error('Tablespaces with no free space');
            bDisplTblSpace := TRUE;
        END IF;
        log_msg(i.tablespace_name,FALSE);
      END LOOP;
      IF b_success THEN
        log_msg('All tablespaces appear to have free space. See details below (assuming the tablespace option was chosen.)', FALSE);
      END IF;
      log_section(sectionCnt || ' ' ||'Tablespaces');
    sectionCnt:= sectionCnt+1;
   IF bDisplTblSpace THEN
      
      
      FOR i IN (
        select tot_free*100/tot_size pct_free, t.* from (
          select tablespace_name, 
            (select sum(bytes)/1048576 from dba_data_files f where f.tablespace_name = s.tablespace_name) tot_size,
          sum(bytes)/1048576 tot_free,
          max(bytes)/1024 max_free
          from dba_free_space s
          where tablespace_name IN (
            select  tablespace_name from dba_tables
            where  (owner like 'CDR%' or owner in ('TMS','OPA','SYS','APPLSYS','CTXSYS'))
            union
            select  tablespace_name from dba_indexes 
            where  (table_owner like 'CDR%'  or table_owner in ('TMS','OPA','SYS', 'APPLSYS','CTXSYS'))
          )
          group by tablespace_name
        ) t
        order by pct_free
      ) LOOP
        log_msg('Tablespace: ' || rpad(i.tablespace_name,30) || 
          'Total Size:' || to_char(i.tot_size,'999,999') || ' mb    Free: ' || to_char(i.tot_free, '999,999') ||
          ' mb ' || to_char(i.pct_free, '999.99') || '%  Max Free:' || to_char(i.max_free, '999,999,999') || ' kb', FALSE);
      END LOOP;
      
      log_section(sectionCnt || ' ' ||'Tablespace Information');      
      sectionCnt:= sectionCnt+1;
    END IF;
  END tablespaces;
  
  PROCEDURE testAccounts IS
  BEGIN
    b_success := TRUE;
  log_reference ('REFERENCE ----> See https://docs.oracle.com/cd/E54418_01/doc.24/e52194.pdf >> Section 3.5 Change Default Password Settings');
    FOR i IN (
      select username, account_status, expiry_date
      from dba_users
      where username in ('CDR','APPS','TMS','OPA')
      and (account_status <> 'OPEN' or expiry_date IS NOT NULL)
      order by username
    ) LOOP
      log_error('Account ' || i.username || ' should be open and the password should not expire. Currently the status is ' || i.account_status || 
      CASE WHEN i.expiry_date IS NOT NULL THEN ' and the expiration date is ' || TO_DATE(i.expiry_date) END || '.');
    END LOOP;
    IF b_success THEN
      log_msg(' All critical accounts are active and passwords are not in danger of expiring.');
    END IF;
  log_section(sectionCnt || ' ' ||'Critical DB Accounts');
    sectionCnt:= sectionCnt+1;
  END testAccounts;
  
  PROCEDURE testNetworkEncryption IS

    l_nDummy number;
    l_bFlag boolean:= FALSE;
    CURSOR cuEncryptionType IS 
    select 1 
      from gv$session_connect_info 
      where sid = sys_context('userenv','sid')
      AND network_service_banner NOT like 'TCP/IP NT Protocol Adapter for Linux%'
      AND network_service_banner NOT like 'Encryption service for Linux%'
      AND network_service_banner NOT like 'Crypto-checksumming service for Linux%';
      
  BEGIN
    b_success := TRUE;
    
    Open cuEncryptionType;
    FETCH  cuEncryptionType INTO l_nDummy;
    l_bFlag := cuEncryptionType%FOUND;
    CLOSE cuEncryptionType;
    

    IF l_bFlag THEN
      log_msg('******WARNING***** ');
      log_msg('*       Network Encryption Type has additional configuration: This need review        *');
      log_msg('*       Please contact Product Support for further assistance         *');
      log_msg('******WARNING***** ');
      b_success:= FALSE;
    END IF;
    IF b_success THEN
      log_msg(' All Network Encryption Configuration is set correctly');
    END IF;
    log_section(sectionCnt || ' ' ||'Network Encryption Configuration');
    sectionCnt:= sectionCnt+1;

  END testNetworkEncryption;

  PROCEDURE testValidateAdapters IS
    spec_lob varchar2(4000);
    body_lob varchar2(4000);
    spec_src varchar2(4000);
    body_src varchar2(4000);
    spec_status NUMBER;
    body_status NUMBER;
    
    C_MATCH CONSTANT NUMBER := 0;
    C_MISMATCH CONSTANT NUMBER := 1;
    C_NO_LOBHEADER CONSTANT NUMBER := 2;
    C_NO_SRCHEADER CONSTANT NUMBER := 3;
    C_MULTI_SRCHEADER CONSTANT NUMBER := 4;
    
  BEGIN
    b_success := TRUE;
  log_reference ('Please contact LSW Support for further information in case of failure.
ORACLECLINICAL_ADAPTER failures are known issues, tracked under Bug 25119447.' );
    for i in (
    SELECT file_clob, s.schema_name, f.name family_name, a.name adapter_name, sc.oracle_package_name
    FROM cdr_namings f
    INNER JOIN cdr_namings a
      ON a.company_id = f.company_id
      AND a.namespace_obj_id = f.obj_id
      AND a.object_type_rc = '$OBJTYPES$ADAPTERAREA'
      AND instr(a.name,'~',1,1) <>1
    INNER JOIN cdr_namings pd
      ON pd.company_id = a.company_id
      AND pd.namespace_obj_id = a.obj_id
      AND pd.object_type_rc = '$OBJTYPES$PROGRAM'
      AND instr(pd.name,'~',1,1) <>1
    INNER JOIN cdr_namings scnm
      ON scnm.company_id = pd.company_id
      AND scnm.namespace_obj_id = pd.obj_id
      AND scnm.object_type_rc = '$OBJTYPES$SOURCECODE'
      AND instr(scnm.name,'~',1,1) <>1
    INNER JOIN cdr_source_codes sc
      ON sc.company_id = scnm.company_id
      AND sc.obj_id = scnm.obj_id
      AND sc.obj_ver = cdr_def_namingversion.getMaxVersion(scnm.company_id, scnm.obj_id)
    INNER JOIN cdr_srccode_clobs scc
      ON scc.company_id = sc.company_id
      AND scc.sc_obj_id = sc.obj_id
      AND scc.sc_obj_ver = sc.obj_ver
    INNER JOIN cdr_namings w
      ON w.company_id = a.company_id
      AND w.namespace_obj_id = a.obj_id
      AND w.object_type_rc = '$OBJTYPES$WORKAREA'
      AND instr(w.name,'~',1,1) <>1
    INNER JOIN cdr_namings pi
      ON pi.company_id = w.company_id
      AND pi.namespace_obj_id = w.obj_id
      AND pi.object_type_rc = '$OBJTYPES$PROGRAMINST'
      AND instr(pi.name,'~',1,1) <>1
    INNER JOIN cdr_naming_versions piv
      ON piv.company_id = pi.company_id
      AND piv.obj_id = pi.obj_id
      AND piv.obj_ver = cdr_def_namingversion.getMaxVersion(pi.company_id, pi.obj_id)
      AND piv.accessible_ts > SYSDATE
    LEFT OUTER JOIN cdr_inst_schemas s
      ON s.company_id = w.company_id and s.wa_obj_id = w.obj_id
      AND primary_schema_flag_rc = '$YESNO$YES'
    WHERE f.company_id         = cdr_def_factory_utils.getCompanyId
    AND f.object_type_rc       = '$OBJTYPES$ADAPTERDOMAIN'
    AND instr(f.name,'~',1,1) <>1
    AND pd.company_id = piv.ref_company_id
    AND pd.obj_id = piv.ref_obj_id
    AND cdr_def_namingversion.getMaxVersion(pi.company_id, pi.obj_id) = piv.ref_obj_ver
    ORDER BY f.name,a.name
    ) loop
      spec_status := C_MATCH;
      body_status := C_MATCH;
  --    dbms_output.put_line(idx || ': ' || i.family_name || '.' || i.adapter_name || ': ' || i.schema_name || ': ' || i.oracle_package_name);
      spec_lob := regexp_substr(i.file_clob,'\/\* +\$Header\:.*\$ *\*\/',1,1);
      IF length(spec_lob) > 0 THEN
        BEGIN
          SELECT distinct regexp_substr(text,'\/\* +\$Header\:.*\$ *\*\/') INTO spec_src
          FROM dba_source
          WHERE owner LIKE i.schema_name || '%'
          AND name = i.oracle_package_name
          AND type = 'PACKAGE'
          AND text like '%/*%$Header:%*/%'; 
        EXCEPTION WHEN NO_DATA_FOUND THEN
          spec_status := C_NO_SRCHEADER;
        WHEN TOO_MANY_ROWS THEN
          spec_status := C_MULTI_SRCHEADER;
        END;
        IF spec_lob <> spec_src THEN
          spec_status := C_MISMATCH;
        END IF;
      ELSE
        spec_status := C_NO_LOBHEADER;
      END IF;
      body_lob := regexp_substr(i.file_clob,'\/\* +\$Header\:.*\$ *\*\/',1,2);
      IF length(body_lob) > 0 THEN
        BEGIN
          SELECT distinct regexp_substr(text,'\/\* +\$Header\:.*\$ *\*\/') INTO body_src
          FROM dba_source
          WHERE owner LIKE i.schema_name || '%'
          AND name = i.oracle_package_name
          AND type = 'PACKAGE BODY'
          AND text like '%/*%$Header:%*/%'; 
        EXCEPTION WHEN NO_DATA_FOUND THEN
          body_status := C_NO_SRCHEADER;
        WHEN TOO_MANY_ROWS THEN
          body_status := C_MULTI_SRCHEADER;
        END;
        IF body_lob <> body_src THEN
          body_status := C_MISMATCH;
        END IF;
      ELSE
        body_status := C_NO_LOBHEADER;
      END IF;
      
      IF spec_status = C_NO_LOBHEADER AND body_status = C_NO_LOBHEADER THEN
        NULL; -- no headers to check
      ELSIF spec_status = C_MATCH AND body_status = C_MATCH THEN
        IF bVerbose THEN
          log_msg(i.family_name || ' - ' || i.adapter_name || ' ' || i.oracle_package_name);
          log_msg(' + package spec header: ' || spec_lob);
          log_msg(' + package body header: ' || body_lob);
        END IF;
      ELSE
        log_error(i.family_name || ' - ' || i.adapter_name || ': ' || i.schema_name || '.' || i.oracle_package_name || ' problems found ' ||
        CASE WHEN spec_status = C_MATCH THEN ' in body'  WHEN body_status = C_MATCH THEN ' in spec' END);
        CASE spec_status
          WHEN C_MATCH THEN log_msg(' + package spec header: ' || spec_lob);
          WHEN C_MISMATCH THEN log_msg(lpad(' ',asterisks, '*') || 'package spec mismatch: LOB Header: ' || spec_lob || '  Source Header: ' || spec_src, FALSE);
          WHEN C_NO_SRCHEADER THEN log_msg(lpad(' ',asterisks, '*') || 'package spec not installed', FALSE);
          WHEN C_MULTI_SRCHEADER THEN log_msg(lpad(' ',asterisks, '*') || 'package spec has multiple headers', FALSE);
          WHEN C_NO_LOBHEADER THEN log_msg(lpad(' ',asterisks, '*') || 'package spec missing in LOB', FALSE);
        END CASE;
        CASE body_status
          WHEN C_MATCH THEN log_msg(' + package body header: ' || body_lob);
          WHEN C_MISMATCH THEN log_msg(lpad(' ',asterisks, '*') || 'package body mismatch: LOB Header: ' || body_lob || '  Source Header: ' || body_src, FALSE);
          WHEN C_NO_SRCHEADER THEN log_msg(lpad(' ',asterisks, '*') || 'package body not installed', FALSE);
          WHEN C_MULTI_SRCHEADER THEN log_msg(lpad(' ',asterisks, '*') || 'package body has multiple headers', FALSE);
          WHEN C_NO_LOBHEADER THEN log_msg(lpad(' ',asterisks, '*') || 'package body missing in LOB', FALSE);
        END CASE;
      END IF;
    end loop;
  
     log_section(sectionCnt || ' ' ||'Installed adapter package versions');
  sectionCnt:= sectionCnt+1;     
    IF bVerbose THEN
      FOR i IN (
        SELECT adnm.name domain_name, adapter_name, adapter_version, adapter_type
        FROM cdr_adapter_areas aa
        INNER JOIN cdr_namings aanm
        ON aanm.company_id = aa.company_id AND aanm.obj_id = aa.obj_id
        INNER JOIN cdr_namings adnm ON adnm.company_id = aanm.company_id and adnm.obj_id = aanm.namespace_obj_id
        WHERE active_flag_rc = '$YESNO$YES'
        ORDER BY domain_name, adapter_name    
      ) LOOP
        log_msg('Domain: ' || RPAD(i.domain_name,30) || ' Adapter: ' || rpad(i.adapter_name,40) || 
        ' Type: ' || RPAD(i.adapter_type,10) || ' Version: ' || i.adapter_version);
      END LOOP;
    
      log_section(sectionCnt || ' ' ||'Active Adapters');
      sectionCnt:= sectionCnt+1;
    END IF;
     
  END testValidateAdapters;
  
  PROCEDURE testReleaseVersions IS
    bBadOracleVersion BOOLEAN := FALSE;
    earliest  VARCHAR2(30);
  BEGIN
    BEGIN
      select release INTO earliest
      from applied_releases 
      where product like 'DMW%'
      and applied in (
      select min(applied) from applied_releases where product like 'DMW%'
      ) and rownum = 1;
      earliest_release_num := getReleaseNum(earliest);
    EXCEPTION WHEN NO_DATA_FOUND THEN
      earliest_release_num := 0;
    END;
    
    FOR i IN (
      select product, release, applied, SUBSTR(product,1, INSTR(product,' ')-1) category
      from applied_releases
      where (SUBSTR(product,1, INSTR(product,' ')-1),applied) IN 
      (select SUBSTR(product,1, INSTR(product,' ')-1) ,max(applied)
      from applied_releases
      group by SUBSTR(product,1, INSTR(product,' ')-1))
      order by product    
   ) LOOP
      releases(i.category) := i.release;
      log_msg(RPAD(i.category || ':', 6) || RPAD(i.product,20) || 'Release: ' || RPAD(i.release, 15) || 'Applied Date: ' || TO_CHAR(i.applied, DT_FMT), FALSE);
    END LOOP;
    log_section(sectionCnt || ' ' ||'Applied releases');
  sectionCnt:= sectionCnt+1;    

    
    b_success := TRUE;
  log_reference ('REFERENCE ----> See https://docs.oracle.com/cd/E54418_01/doc.24/e52194.pdf >> Section 2.2 Technology Stack ');
    FOR i IN (
      SELECT banner_full, version 
      FROM (SELECT rownum rn, banner_full ,banner FROM v$version) v 
      INNER JOIN product_component_version p ON v.banner LIKE p.product || '%'
      ORDER BY v.rn
    ) LOOP
      IF i.version <> ORACLE_VERSION THEN
        bBadOracleVersion := TRUE;
      END IF;
      log_msg(i.banner_full,FALSE);
    END LOOP;
    IF bBadOracleVersion THEN
      log_error('Oracle version should be ' || ORACLE_VERSION);
    
    END IF;
  
    log_section(sectionCnt || ' ' ||'Oracle versions');
  sectionCnt:= sectionCnt+1;     
   
  END testReleaseVersions;

  PROCEDURE testFlags IS -- Check with Gail
    MinTestVersion CONSTANT VARCHAR2(30) := '2.4.0.0.4';
  BEGIN
    IF getReleaseNum(releases('DMW')) >= getReleaseNum(MinTestVersion) AND getReleaseNum(MinTestVersion) > earliest_release_num THEN
      b_success := TRUE;
      log_reference ('REFERENCE ----> See Release Notes');
    
      SELECT COUNT(*) INTO cnt
      FROM dme_flag_states
      WHERE state_priority IS NULL
      AND rownum = 1;
      IF cnt > 0 THEN
        log_error('STATE_PRIORITY column in DME_FLAG_STATES should not have records with null values');
      END IF;
      IF b_success THEN
        log_msg('Flag database objects are valid');
      END IF;
      
      log_section(sectionCnt || ' ' ||'Flag database objects');
  sectionCnt:= sectionCnt+1;    
    END IF;
  END testFlags;


  procedure testJavaClassAreValid IS 
    rowCnt number := 0;
    lSubSectionCnt number :=1;
  BEGIN
    b_success := TRUE;

      select count(*) INTO rowCnt 
        from dba_objects 
        where object_type = 'JAVA CLASS' 
        and object_name like '%Cdr%' 
        and status ='INVALID';


      IF rowCnt > 0 THEN
        log_error('One or more application related java objects are invalid ');
      END IF;
      IF b_success THEN
        log_msg('Application related java objects are Valid');
      END IF;

    log_section(sectionCnt || ' ' ||'Application related java DB Objects/Classes ');
    sectionCnt:= sectionCnt+1;   
  END testJavaClassAreValid;


  procedure testGlobalName IS 
    rowCnt number := 0;
    lSubSectionCnt number :=1;
  BEGIN
    b_success := TRUE;

      SELECT count(*) INTO rowCnt
      FROM global_name
      where global_name = upper(global_name);


      IF rowCnt = 0 THEN
        log_error('Global Name is not compatible with TMS. Please set Global Name in all upper case');
      END IF;
      IF b_success THEN
        log_msg('Global Name is compatible with TMS.');
      END IF;

    log_section(sectionCnt || ' ' ||'Global Name compatibility with TMS ');
    sectionCnt:= sectionCnt+1;   
  END testGlobalName;
  
  procedure testJdkVerison IS 
    l_sJdkVersion varchar2(100);
    lSubSectionCnt number :=1;
  BEGIN
    b_success := TRUE;

      SELECT dbms_java.get_jdk_version
      INTO l_sJdkVersion FROM dual;


      IF to_number(substr(l_sJdkVersion,0,3))  < JDK_MIN_VER THEN
        log_error('JDK version not valid : Minimum Expected Value: ' || JDK_MIN_VER || '  Actual Value: ' || l_sJdkVersion);
      END IF;
      IF b_success THEN
        log_msg('JDK version valid, current JDK version is :' ||l_sJdkVersion);
      END IF;

    log_section(sectionCnt || ' ' ||'Oracle Database JDK Version check ');
    sectionCnt:= sectionCnt+1;   
  END testJdkVerison;
  

  
  procedure testIndexTypes IS 
    rowCnt number := 0;
    lSubSectionCnt number :=1;
  BEGIN
    b_success := TRUE;

      select count(distinct index_name) INTO rowCnt 
      from dba_ind_columns 
      where table_name = 'TYPE$'
      and column_name IN('ROOTTOID', 'SUPERTOID')
      and (index_name like 'I_TYPE3%'
         or index_name like 'I_TYPE4%'
         ) ;


      IF rowCnt < 2 THEN
        log_error('2 required indexes for TYPE$ not defined correctly');
      END IF;
      IF b_success THEN
        log_msg('2 required indexes for TYPE$ defined correctly');
      END IF;

    log_section(sectionCnt || ' ' ||'Required index check, for TYPE$ tables check ');
    sectionCnt:= sectionCnt+1;   
  END testIndexTypes;
  

BEGIN

  FOR i IN (
    select inst_id, instance_name
    from gv$instance
  ) LOOP
    instances(i.inst_id) := i.instance_name;
  END LOOP;
  SELECT max(startup_time) INTO startupTime
  FROM gv$instance;

  DBMS_OUTPUT.PUT_LINE('Health Check for database: ' || globalname || ' on ' || TO_CHAR(testts,dt_fmt));
  DBMS_OUTPUT.PUT_LINE(null);
  DBMS_OUTPUT.PUT_LINE('Disclaimer: THESE CHECKS ARE NOT COMPREHENSIVE AND ARE NOT MEANT TO REPLACE INSTRUCTIONS IN THE INSTALLATION GUIDES.');

  testReleaseVersions; -- this should always be first
 
  testJobQueue;
  testMsgQueue;
  testInvalidObjects;
  testValidateAdapters;
  testTMS;
  testFlags;
  testDBParameters;
  testNetworkEncryption;
  testAccounts;
  testDpServer;
  testServiceLocations;
  testJavaClassAreValid;
  testGlobalName;
  testJdkVerison;
  testIndexTypes;
  testSystemProfiles;
   

  tablespaces;
  
  
  DBMS_OUTPUT.PUT_LINE(null);
--
END;
/

spool out;
exit;
