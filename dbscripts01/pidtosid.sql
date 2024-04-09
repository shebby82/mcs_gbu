select v.sid,v.username,v.status,v.event from v$session v, v$process  where paddr = addr   and spid ='&pid';
