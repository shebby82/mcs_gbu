select   'alter system kill session '''||sid||','||serial#||','||'@'||inst_id||''';'  from gv$session where SID=&SID;
