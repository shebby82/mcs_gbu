Verified and found this issue exists only in PFAADEV, in all other DEV/CRT environments desj_pr_kill_session procedure is in VALID state.

Compared the privs etc for SYSTEM user with working instances everything looks same.

Hence, recreated the procedure using below syntax (from DE2) and it is in valid status now. Please verify if that is working as expected.

SQL> show con_name

CON_NAME
------------------------------
PFAADEV
SQL> @cr8_kill.sql
 20  /

Procedure created.

SQL>  select owner,object_name, object_type,status from dba_objects where object_name='DESJ_PR_KILL_SESSION';

OWNER
--------------------------------------------------------------------------------
OBJECT_NAME
--------------------------------------------------------------------------------
OBJECT_TYPE             STATUS
----------------------- -------
SYSTEM
DESJ_PR_KILL_SESSION
PROCEDURE               VALID


SQL> alter procedure DESJ_PR_KILL_SESSION compile;

Procedure altered.

SQL> select owner,object_name, object_type,status from dba_objects where object_name='DESJ_PR_KILL_SESSION';

OWNER
--------------------------------------------------------------------------------
OBJECT_NAME
--------------------------------------------------------------------------------
OBJECT_TYPE             STATUS
----------------------- -------
SYSTEM
DESJ_PR_KILL_SESSION
PROCEDURE               VALID

 cat cr8_kill.sql
CREATE OR REPLACE NONEDITIONABLE PROCEDURE "SYSTEM"."DESJ_PR_KILL_SESSION" (
    pn_sid    NUMBER,
    pn_serial NUMBER,
    pn_instid NUMBER)
AS
  lv_user VARCHAR2(30);
BEGIN
  select username into lv_user from gv$session where sid = pn_sid and serial# = pn_serial and inst_id = pn_instid;
  IF lv_user IS NOT NULL AND lv_user NOT IN ('SYS','SYSTEM') THEN
    EXECUTE immediate 'alter system kill session ''' || pn_sid || ',' || pn_serial ||',@'||pn_instid|| '''';
  ELSE
    raise_application_error(-20000,'Attempt to kill protected system session has been blocked.');
END IF;
EXCEPTION
WHEN NO_DATA_FOUND THEN
dbms_output.put_line('The SID ' || pn_sid || ' with the serial ' || pn_serial || ' @'||pn_instid||' does not exist or cannot be killed.');
WHEN OTHERS THEN
dbms_output.put_line('An error occured while executing procedure desj_pr_kill_session: ' ||sqlerrm);
END desj_pr_kill_session; 