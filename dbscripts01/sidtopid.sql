select v.sid,v.username,v.status,v.event,vp.spid from v$session v, v$process vp  where v.paddr = vp.addr   and v.sid ='&sid';

