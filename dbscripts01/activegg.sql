col EVENT FOR A30
COL MACHINE FOR A20
COL MODULE FOR A20
COL PROGRAM FOR A20
COL ACTION FOR A10
SET LINES 400 PAGES 400
select sid,serial#,event,machine,sql_id,seconds_in_wait,prev_sql_id,status,program,action from gv$session where taddr in(select addr from gv$transaction);

