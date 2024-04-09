Steps to test the database configuration using lsw_health_checks_database.sql

Prerequisites for running the script:
1) TNSNames alias or Connectstring
2) APPS password

Steps to run the script
1) Open a command window in the same directory where lsw_health_checks_database.sql is stored

2) Run sqlplus in nolog mode

    sqlplus /nolog
    
3) Start the lsw_health_checks_database script
  
    @lsw_health_checks_database.sql
    
3) The following prompts will appear.

  Enter Y for verbose mode, N to list failure messages only [Y]:
Choose N and hit return to only get failure messages. Any other key will run in the default verbose mode.
  
  Enter Y to display tablespace information (This can sometimes take a while.) [N]:  
Choose Y and hit return to display tablespace information as part of the report. Any other key will not display this regardless of verbose mode.

4) The next prompt asks for connection information

DMW database tnsnames alias or connect string:

Example responses would be:
    <tnsname> (alias defined in tnsnames.ora)
    
    (DESCRIPTION=(ADDRESS=(PROTOCOL=tcp)(HOST=<example.com>)(PORT=1521))(CONNECT_DATA=(SID=<sidname>)))

Note: If using the full connection string, please enclose in double quotes if the there are spaces in the string.

5) A prompt will appear for the APPS password. Please supply the hidden response. It will not be saved to the resulting spool file.

APPS password:

6) After successfully connecting, a prompt appears with a log file name generated from the SID and the system timestamp. 
Accepting the default will create the output file in the current directory.

logfile pathname [lsw_health_checks_db__<tnsname>_<timestamp>.log]:

7) Entering the log file or accepting the default will then process the tests. Results will be both in the console window and the log file. 







