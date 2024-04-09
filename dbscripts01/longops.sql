SET LINES 400
SELECT SID, SERIAL#, opname, SOFAR, TOTALWORK,
ROUND(SOFAR/TOTALWORK*100,2) COMPLETE
FROM   V$SESSION_LONGOPS
WHERE
TOTALWORK != 0
AND    SOFAR != TOTALWORK
order by 1;

set lines 400
set pages 400
col MESSAGE FOR A90
col stime for a20
SELECT sid, to_char(start_time,'hh24:mi:ss') stime,message,( sofar/totalwork)* 100 percent 
FROM v$session_longops WHERE sofar/totalwork < 1;



col SOFAR format 999999999999
col TOTALWORK format 999999999999
set lines 400
set pages 400
col MESSAGE FOR A80
col stime for a20
select s.sid,s.username,SOFAR,TOTALWORK,round(SOFAR*100/TOTALWORK) "Percent Complete", round(TIME_REMAINING/60) TIME_REMAINING_MINS,round(last_call_et/60) MINS
from v$session_longops l,v$session s
where s.sid in
(select sid from v$session where username is not null and status='ACTIVE')
and  TIME_REMAINING <> 0
and s.sid=l.sid
order by 4 desc
/
SET LINES 400
SELECT SID, SERIAL#, opname, SOFAR, TOTALWORK,
ROUND(SOFAR/TOTALWORK*100,2) COMPLETE
FROM   V$SESSION_LONGOPS
WHERE
TOTALWORK != 0
AND    SOFAR != TOTALWORK
order by 1;
