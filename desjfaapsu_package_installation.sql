4-B002D9C DESJFAAPSU: L26.05 DB package installation, DataModel and Code Migration
ACTION PLAN
----------------
A-PREPARATION RFC 4-B002D9C 13-Apr 10:00-11:00 *** Wait end of back-up RFC 4-B0021Q6
DESJ: 1. Run OFSAAINFO_TEST_ENV_FUNCTIONALITY date of today
DESJ: 2. Verify Fast Recovery Area Space Usage (RECO)
DESJ: 7. Close DESJ_OBIEE DB access
DESJ: 8. Lock DB users
OMCS: 9. Put application monitoring in Blackout>>set OFSAA BO Blackout set from CRS - 72 hours (do if DM)
OMCS: 10. Shut down OFSAA services and ODI
OMCS: 11. Restart OFSAA servives and ODI
DESJ: 12. Run OFSAAINFO_TEST_ENV_FUNCTIONALITY date of today
-------------------------------------------------------------
B-CRONTAB 13-Apr 11:00
Login as oracle user and comment GSS jobs:
OMCS: 1. [oracle@desjexa03npa-m4pfd1 etc]# vi crontab
OMCS: 2. [oracle@desjexa03npa-m4pfd1 etc]# pwd

OMCS: 3. /etc
[oracle@desjexa03npa-m4pfd1 etc]#
# PFAAPSU cron
OMCS: 4.
CRON_TZ=America/New_York
TZ=America/New_York

00 6 * * 1-5 /home/oracle/oodgss/bin/mc_analyze_FAAPSU.ksh -instance FAAPSU1 -pdb PFAAPSU -analyze_type STALEONLY -stale_pct 20 -logfile /home/oracle/oodgss/log/daily_PFAAPSU
00 6 * * 6 /home/oracle/oodgss/bin/mc_analyze_FAAPSU.ksh -instance FAAPSU1 -pdb PFAAPSU -analyze_type STALEONLY -stale_pct 0 -logfile /home/oracle/oodgss/log/weekly_PFAAPSU
OMCS: 5. Put this line in comments in the crontab stats:
00 6 * * 1-5 /home/oracle/oodgss/bin/mc_analyze_FAAPSU.ksh -instance FAAPSU1 -pdb PFAAPSU -analyze_type STALEONLY -stale_pct 20 -logfile /home/oracle/oodgss/log/daily_PFAAPSU
-------------------------------------------------------------
C-DM 13-Apr 11:00-13:30 (2h30)
OMCS: $ cd /interface/j_desj/desjfaapsu/src/desjpatch/4-B002D9C/DatamodelScripts
$ screen -L -S L26_05
bash
./combo_dm.sh
13-Apr 11:00-13:00
DESJ: ATOMIC upload: duration=2h
13-Apr 13:00-13:30
DESJ: Validation, Unmapping and Generate datasource: duration=30min
-------------------------------------------------------------
D-UNPUBLISH ALL 13 Apr 11:00-11:30 (in parallele with C-DM)
OMCS: 1. ODI back-up
login to desjfaapsuapp05.desjardins.com
pbrun cit-dba -u oracle
bash
cd /interface/j_desj/desjfaapsu/src/desjpatch/4-B002D9C/DatamodelScripts
sqlplus desjdba@PFAAPSU
start ODI_DIH_BACKUP.sql

OMCS: 2. Unpublish metadata: Navigate to path.
screen -L -S L26_05_UNPUB
cd $FIC_HOME/ficdb/bin

OMCS: 3. Execute
./publishutils.sh U
Specify the User Id and Password when prompted (OMCSADMIN or MVT code)

OMCS: 4.Validation of ODI studio, Topology-Oracle:
- *_mappings should not be there: select count(1) from desj_odi_repo.snp_model ;  
- if exist, need to fix it   ======>(WE ARE HERE)
-------------------------------------------------------------
E-AFTER DM 13-Apr 13:30-14:30 (1h)
DESJ: 1. ADI refresh and TDS refresh
OMCS: 2. Whenever there is a TDS refresh / ADI refresh done.
Below needs to be verified in OFSAAINFO topology :
oracle.net.crypto_checksum_types_client should be SHA512
DESJ: 3. UnLock DB users
DESJ: 4. Open DESJ_OBIEE DB access
DESJ: Validation of DESJ_OBIEE DB access
-------------------------------------------------------------
F-CODE 13-Apr 14:30-21:30 (7h)
note: 1. code migrations : 1h (avec partitions)
note: 2. MénageTBS: 6h
14-Apr 09:00-10:00
DESJ: 3. Validation TBS (Deybys)
-------------------------------------------------------------
G-AFTER CODE 14-Apr 10:00-15:00 (5h)
OMCS: 1A. Publish metadata: Navigate to path.
screen -L -S L26_05_PUB
cd $FIC_HOME/ficdb/bin
OMCS: 1B. Execute
./publishutils.sh P
Specify the User Id and Password when prompted (OMCSADMIN or MVT code)
DESJ: 3. Run OFSAAINFO_TEST_ENV_FUNCTIONALITY date of today
DESJ: 4. TEST PMF: Run OFSAAINFO_RUN_FSDF_T2T_FCS_WF date of 2100-01-01 (no DIH in this batch)
DESJ: 5. Open CTRLM batches
-------------------------------------------------------------
H-CRONTAB 14-Apr-14:00
Login as oracle user and comment GSS jobs:
OMCS: 1. [oracle@desjexa03npa-m4pfd1 etc]# vi crontab
OMCS: 2. [oracle@desjexa03npa-m4pfd1 etc]# pwd
OMCS: 3. /etc
[oracle@desjexa03npa-m4pfd1 etc]#
# PFAAPSU cron
OMCS: 4.
CRON_TZ=America/New_York
TZ=America/New_York

#00 6 * * 1-5 /home/oracle/oodgss/bin/mc_analyze_FAAPSU.ksh -instance FAAPSU1 -pdb PFAAPSU -analyze_type STALEONLY -stale_pct 20 -logfile /home/oracle/oodgss/log/daily_PFAAPSU
00 6 * * 6 /home/oracle/oodgss/bin/mc_analyze_FAAPSU.ksh -instance FAAPSU1 -pdb PFAAPSU -analyze_type STALEONLY -stale_pct 0 -logfile /home/oracle/oodgss/log/weekly_PFAAPSU
OMCS: 5. Uncomment this line in the crontab stats:
#00 6 * * 1-5 /home/oracle/oodgss/bin/mc_analyze_FAAPSU.ksh -instance FAAPSU1 -pdb PFAAPSU -analyze_type STALEONLY -stale_pct 20 -logfile /home/oracle/oodgss/log/daily_PFAAPSU
