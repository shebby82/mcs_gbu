set lines 1000
set pages 1000
col INPUT_TYPE for a10
col status for a30
col TIME_TAKEN_DISPLAY for a20
alter session set nls_date_format='DD-MON-YYYY:HH24:MI:SS';
select start_time , end_time , input_type ,INPUT_BYTES/1024/1024,OUTPUT_BYTES/1024/1024,COMPRESSION_RATIO,time_taken_display ,status  from v$rman_backup_job_details where trunc(START_TIME)>sysdate-360 and  input_type like '%DB%' order by start_time DESC;
