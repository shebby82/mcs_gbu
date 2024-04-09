SET LINES 400
SET PAGES 400
SET ECHO ON
COL OBJECT_NAME FOR A30
COL OWNER for a20
select owner,count(object_name) INVALIDS from dba_objects where status ='INVALID'  group by owner order by owner;
select owner,object_type,count(object_type) from dba_objects where status='INVALID' group by owner,object_type;
SELECT COUNT(*) FROM DBA_OBJECTS WHERE STATUS='INVALID';
select object_name,object_type,owner,CREATED,LAST_DDL_TIME,TIMESTAMP,status from dba_objects where status='INVALID' AND OWNER!='ARCHIVE';

