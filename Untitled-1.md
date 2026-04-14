
OMCS: 3. Execute
./publishutils.sh U

Currently combo_dm.sh is running under screen session 24113.L26_05 and publishutils.sh U is running under screen session 28581.L26_05_UNPUB.

Please monitor the RFC. Once customer confirms, proceed with the next steps from OMCS: 4.Validation of ODI studio, Topology-Oracle.
Audience : Public
Template : Activity Plan



[root@alyaexa04pra-sm3d81 ~]# df -hP /var
Filesystem                    Size  Used Avail Use% Mounted on
/dev/mapper/VGExaDb-LVDbVar1   10G  7.7G  2.4G  77% /var
[root@alyaexa04pra-sm3d81 ~]# cd /var
[root@alyaexa04pra-sm3d81 var]# du -sh * |grep G
4.3G    cache
12G     log
2.2G    opt
