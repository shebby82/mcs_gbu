SET LINES 400 PAGES 400
select * from TABLE(dbms_xplan.display_awr('&SQL'));
