
COL SQL_PROFILE for a30
SET LINES 400 PAGES 400
COL BEGIN_INTERVAL_TIME FOR A30
COL END_INTERVAL_TIME FOR A30
COL TIME_TAKEN FOR A30


SELECT sq.PLAN_HASH_VALUE,sq.OPTIMIZER_COST,sq.SQL_PROFILE,sn.BEGIN_INTERVAL_TIME,sn.END_INTERVAL_TIME,
sn.END_INTERVAL_TIME-sn.BEGIN_INTERVAL_TIME "TIME_TAKEN"
FROM 
dba_hist_sqlstat sq,dba_hist_snapshot sn
WHERE sq.snap_id=sn.snap_id
and sq.sql_id='&SQL_ID' ORDER BY 5 DESC
/


select inst_id, sql_id, executions, disk_reads, buffer_gets, plan_hash_value, sql_profile ,elapsed_time/1000000/decode(executions,0,1,executions) secs_per_exec  
from gv$sql where sql_id='&sqlid'
order by  plan_hash_value, executions
/



SELECT DISTINCT sql_id, plan_hash_value,count(*)
FROM dba_hist_sqlstat q,
    (
    SELECT /*+ NO_MERGE */ MIN(snap_id) min_snap, MAX(snap_id) max_snap
    FROM dba_hist_snapshot ss
    WHERE ss.begin_interval_time BETWEEN (SYSDATE - &No_Days) AND SYSDATE
    ) s
WHERE q.snap_id BETWEEN s.min_snap AND s.max_snap
  AND q.sql_id IN ( '&SQLID')
GROUP BY sql_id, plan_hash_value
/


select 
  SQL_ID 
, PLAN_HASH_VALUE 
, sum(EXECUTIONS_DELTA) EXECUTIONS
, sum(ROWS_PROCESSED_DELTA) CROWS
, trunc(sum(CPU_TIME_DELTA)/1000000/60) CPU_MINS
, trunc(sum(ELAPSED_TIME_DELTA)/1000000/60)  ELA_MINS
from DBA_HIST_SQLSTAT 
where SQL_ID in (
'&sqlid') 
group by SQL_ID , PLAN_HASH_VALUE
order by SQL_ID, CPU_MINS
/


SET LINES 400 PAGES 400
col execs for 999,999,999
col avg_etime for 999,999.999
col avg_lio for 999,999,999.9
col begin_interval_time for a30
col node for 99999
break on plan_hash_value on startup_time skip 1
select ss.snap_id, ss.instance_number node, begin_interval_time, sql_id, plan_hash_value,
nvl(executions_delta,0) execs,
(elapsed_time_delta/decode(nvl(executions_delta,0),0,1,executions_delta))/1000000 avg_etime,
(buffer_gets_delta/decode(nvl(buffer_gets_delta,0),0,1,executions_delta)) avg_lio
from DBA_HIST_SQLSTAT S, DBA_HIST_SNAPSHOT SS
where sql_id = '&SQLID'
and ss.snap_id = S.snap_id
and ss.instance_number = S.instance_number
and executions_delta > 0
order by 3 desc
/



COL USERNAME FOR A12
COL MACHINE A35
COL SAMPLE_TIME FOR A30
select u.username,a.SQL_ID,a.SAMPLE_TIME,a.TIME_WAITED,a.MACHINE,s.ROWS_PROCESSED_TOTAL,
s.elapsed_time_total/decode(s.EXECUTIONS_TOTAL,0,1,s.EXECUTIONS_TOTAL)/1e6 elapsed
from dba_hist_active_sess_history a,dba_users u,dba_hist_sqlstat s
where a.user_id=u.user_id and  a.sql_id=s.sql_id and a.sql_id in ('&SQLID') order by sample_time desc;
