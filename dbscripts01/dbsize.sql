select (a.data_size+b.temp_size+c.redo_size)/1024/1024/1024 "DBSize GB"
from ( select nvl(sum(bytes),0) data_size
from dba_data_files ) a,
( select nvl(sum(bytes),0) temp_size
from dba_temp_files ) b,
( select nvl(sum(bytes),0) redo_size
from sys.v_$log ) c;


set lines 400 pages 400
select DF.TOTAL/1048576/1024 "DataFile Size Gb",  
LOG.TOTAL/1048576/1024 "Redo Log Size Gb",   
Temp.TOTAL/1048576/1024 "Temp Log Size Gb", 
CONTROL.TOTAL/1048576 "Control File Size Mb", 
(DF.TOTAL + LOG.TOTAL + CONTROL.TOTAL)/1048576/1024 + Temp.TOTAL/1048576/1024 "Total 
Size GB" from dual,
(select sum(a.bytes) TOTAL from dba_data_files a) DF,     
(select sum(b.bytes) TOTAL from v$log b) LOG,      
(select sum(c.bytes) TOTAL from dba_temp_files c) Temp,   
(select sum((cffsz+1)*cfbsz) TOTAL from x$kcccf d) CONTROL;

