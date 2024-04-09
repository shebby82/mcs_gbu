break on report
set pages 50000
set lines 300
compute sum of "Total_GB" on report
compute sum of "Free_GB" on report
set pages 1234
set lines 132
select a.TABLESPACE_NAME, round(total,1) Total_GB, round(free) Free_GB,
round(100*(1-free/total),1) "Used%",round(100 * (free / total)) "% FREE"
from (select TABLESPACE_NAME,sum(BYTES)/(1024*1024*1024) total from
dba_data_files group by TABLESPACE_NAME) a
,(select TABLESPACE_NAME,sum(BYTES)/(1024*1024*1024) free from
dba_free_space group by TABLESPACE_NAME) b
where a.TABLESPACE_NAME=b.TABLESPACE_NAME(+) order by 5 ;
