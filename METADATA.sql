set array 1
set head on
set pagesize 0
set lines 400
set long 1000000
set linesize 1000000
set feedback on
set trimspool on
set numformat 9999999999999999.999
set echo on
set colsep ';'
SPOOL D:\REPKS_STATEMENT_UPLOAD.SPL

SELECT DBMS_METADATA.GET_DDL('PACKAGE','REPKS_STATEMENT_UPLOAD') FROM DUAL;

set echo off
spool off 


