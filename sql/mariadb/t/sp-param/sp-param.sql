-- sp-param.sql
-- Runnable copy of mysql-test/suite/compat/oracle/t/sp-param.test
-- Converted for the mariadb command-line client.
-- Marks used: "(added)" = new line, "removed:" = test-framework command,
-- "expected error:" = the original test expects this statement to fail,
-- "reconstructed" = rebuilt from the .result because the include file
-- was not available, "expanded" = include file pasted in by hand.
-- Changes:
--  * include/test_db_charset_*.inc replaced by a throwaway database
--  * sp-param.inc expanded by hand for the 8 types (Part A)
--  * the CREATE FUNCTION in Part A is wrapped in DELIMITER / (added)
--  * include/keyword_non_reserved.inc reconstructed from the .result
--  * SET sql_mode=DEFAULT became SET sql_mode='' (plain MariaDB mode)
--  * ps-protocol switches removed
--  * # comments turned into -- # comments
-- Run in a fresh client session. The script ends in sql_practice.

DROP DATABASE IF EXISTS sp_param_test;
CREATE DATABASE sp_param_test CHARACTER SET latin1 COLLATE latin1_swedish_ci;
USE sp_param_test;

SET sql_mode=ORACLE;

-- #
-- # MDEV-10596 Allow VARCHAR and VARCHAR2 without length as a data type of routine parameters and in RETURN clause
-- #

-- expanded: sp-param.inc, type = CHAR, length = 2000
DELIMITER /
CREATE FUNCTION f1(param CHAR) RETURN CHAR AS BEGIN RETURN param; END;
/
DELIMITER ;
SHOW CREATE FUNCTION f1;
SELECT LENGTH(f1(REPEAT('a',2000)));
CREATE TABLE t1 AS SELECT f1(REPEAT('a',2000)) AS a;
SHOW CREATE TABLE t1;
DROP TABLE t1;
DROP FUNCTION f1;

-- expanded: type = NCHAR, length = 2000
DELIMITER /
CREATE FUNCTION f1(param NCHAR) RETURN NCHAR AS BEGIN RETURN param; END;
/
DELIMITER ;
SHOW CREATE FUNCTION f1;
SELECT LENGTH(f1(REPEAT('a',2000)));
CREATE TABLE t1 AS SELECT f1(REPEAT('a',2000)) AS a;
SHOW CREATE TABLE t1;
DROP TABLE t1;
DROP FUNCTION f1;

-- expanded: type = BINARY, length = 2000
DELIMITER /
CREATE FUNCTION f1(param BINARY) RETURN BINARY AS BEGIN RETURN param; END;
/
DELIMITER ;
SHOW CREATE FUNCTION f1;
SELECT LENGTH(f1(REPEAT('a',2000)));
CREATE TABLE t1 AS SELECT f1(REPEAT('a',2000)) AS a;
SHOW CREATE TABLE t1;
DROP TABLE t1;
DROP FUNCTION f1;

-- expanded: type = VARCHAR, length = 4000
DELIMITER /
CREATE FUNCTION f1(param VARCHAR) RETURN VARCHAR AS BEGIN RETURN param; END;
/
DELIMITER ;
SHOW CREATE FUNCTION f1;
SELECT LENGTH(f1(REPEAT('a',4000)));
CREATE TABLE t1 AS SELECT f1(REPEAT('a',4000)) AS a;
SHOW CREATE TABLE t1;
DROP TABLE t1;
DROP FUNCTION f1;

-- expanded: type = VARCHAR2, length = 4000
DELIMITER /
CREATE FUNCTION f1(param VARCHAR2) RETURN VARCHAR2 AS BEGIN RETURN param; END;
/
DELIMITER ;
SHOW CREATE FUNCTION f1;
SELECT LENGTH(f1(REPEAT('a',4000)));
CREATE TABLE t1 AS SELECT f1(REPEAT('a',4000)) AS a;
SHOW CREATE TABLE t1;
DROP TABLE t1;
DROP FUNCTION f1;

-- expanded: type = NVARCHAR, length = 4000
DELIMITER /
CREATE FUNCTION f1(param NVARCHAR) RETURN NVARCHAR AS BEGIN RETURN param; END;
/
DELIMITER ;
SHOW CREATE FUNCTION f1;
SELECT LENGTH(f1(REPEAT('a',4000)));
CREATE TABLE t1 AS SELECT f1(REPEAT('a',4000)) AS a;
SHOW CREATE TABLE t1;
DROP TABLE t1;
DROP FUNCTION f1;

-- expanded: type = VARBINARY, length = 4000
DELIMITER /
CREATE FUNCTION f1(param VARBINARY) RETURN VARBINARY AS BEGIN RETURN param; END;
/
DELIMITER ;
SHOW CREATE FUNCTION f1;
SELECT LENGTH(f1(REPEAT('a',4000)));
CREATE TABLE t1 AS SELECT f1(REPEAT('a',4000)) AS a;
SHOW CREATE TABLE t1;
DROP TABLE t1;
DROP FUNCTION f1;

-- expanded: type = RAW, length = 4000
DELIMITER /
CREATE FUNCTION f1(param RAW) RETURN RAW AS BEGIN RETURN param; END;
/
DELIMITER ;
SHOW CREATE FUNCTION f1;
SELECT LENGTH(f1(REPEAT('a',4000)));
CREATE TABLE t1 AS SELECT f1(REPEAT('a',4000)) AS a;
SHOW CREATE TABLE t1;
DROP TABLE t1;
DROP FUNCTION f1;

-- 
-- MDEV-13919 sql_mode=ORACLE: Derive length of VARCHAR SP parameters with no length from actual parameters
-- 
set sql_mode= 'oracle,strict_trans_tables';
DELIMITER /
CREATE OR REPLACE PROCEDURE p1(pinout INOUT varchar, pin IN varchar)
AS
BEGIN
  pinout:=pin;
END;
/
call p1(@w,'0123456789')
/
declare w varchar(10);
begin
  call p1(w,'0123456789');
end;
/
-- expected error: ER_DATA_TOO_LONG
declare w varchar(5);
begin
  call p1(w,'0123456789');
end;
/
declare w varchar(20);
begin
  w:='aaa';
  call p1(w,'0123456789');
end;
/
-- expected error: ER_DATA_TOO_LONG
declare w varchar(8);
begin
  w:='aaa';
  call p1(w,'0123456789');
end;
/
declare str varchar(6000);
        pout varchar(6000);
begin
  str:=lpad('x',6000,'y');
  call p1(pout,str);
  select length(pout);
end;
/
-- expected error: ER_DATA_TOO_LONG
declare str varchar(6000);
        pout varchar(4000);
begin
  str:=lpad('x',6000,'y');
  call p1(pout,str);
  select length(pout);
end;
/
declare str varchar(40000);
        pout varchar(60000);
begin
  str:=lpad('x',40000,'y');
  call p1(pout,str);
  select length(pout);
end;
/
-- expected error: ER_DATA_TOO_LONG
declare str text(80000);
        pout text(80000);
begin
  str:=lpad('x',80000,'y');
  call p1(pout,str);
  select length(pout);
end;
/
declare str text(80000);
        pout text(80000);
begin
  str:=lpad('x',60000,'y');
  call p1(pout,str);
  select length(pout);
end;
/
drop procedure p1
/
DELIMITER ;


-- #
-- # Procedure, non-strict mode
-- #

SET sql_mode=ORACLE;
DELIMITER /
CREATE PROCEDURE p1(pinout INOUT varchar, pin IN varchar)
AS
BEGIN
  pinout:=pin;
END;
/
CREATE PROCEDURE p2(len INT)
AS
  pinout VARCHAR(10);
  pin VARCHAR(30);
BEGIN
  pin:= REPEAT('x', len);
  p1(pinout, pin);
  SELECT LENGTH(pinout);
END;
/
DELIMITER ;
CALL p2(10);
CALL p2(11);
DROP PROCEDURE p1;
DROP PROCEDURE p2;


-- #
-- # Function, not-strict mode
-- #

SET sql_mode=ORACLE;
DELIMITER /
CREATE FUNCTION f1(pin VARCHAR, padlen INT) RETURN TEXT
AS
BEGIN
  pin:=LPAD(pin, padlen);
  RETURN pin;
END;
/
CREATE PROCEDURE p2(padlen INT) AS
  str TEXT :='x';
BEGIN
  SELECT LENGTH(f1(str,padlen));
END;
/
DELIMITER ;
CALL p2(65535);
CALL p2(65536);
DROP PROCEDURE p2;
DROP FUNCTION f1;


-- #
-- # Procedure, utf8mb3 formal parameter, latin actual parameter
-- #

SET sql_mode='ORACLE,STRICT_TRANS_TABLES';
DELIMITER /
CREATE PROCEDURE p1(pinout INOUT VARCHAR CHARACTER SET utf8mb3,
                    pin IN VARCHAR CHARACTER SET utf8mb3)
AS
BEGIN
  pinout:=pin;
END;
/
CREATE PROCEDURE p2(padlen INT) AS
  str VARCHAR(40000) CHARACTER SET latin1;
  pout VARCHAR(60000) CHARACTER SET latin1;
BEGIN
  str:=lpad('x',padlen,'y');
  p1(pout,str);
  SELECT length(pout);
END;
/
DELIMITER ;
CALL p2(21844);
-- expected error: ER_DATA_TOO_LONG
CALL p2(21845);
-- expected error: ER_DATA_TOO_LONG
CALL p2(21846);
DROP PROCEDURE p2;
DROP PROCEDURE p1;


-- #
-- # Procedure, utf8mb3 formal parameter, utf8mb3 actual parameter
-- #

SET sql_mode='ORACLE,STRICT_TRANS_TABLES';
DELIMITER /
CREATE PROCEDURE p1(pinout INOUT VARCHAR CHARACTER SET utf8mb3,
                    pin IN VARCHAR CHARACTER SET utf8mb3)
AS
BEGIN
  pinout:=pin;
END;
/
CREATE PROCEDURE p2(padlen INT) AS
  str TEXT CHARACTER SET utf8mb3;
  pout TEXT CHARACTER SET utf8mb3;
BEGIN
  str:=lpad('x',padlen,'y');
  p1(pout,str);
  SELECT length(pout);
END;
/
DELIMITER ;
CALL p2(21844);
-- expected error: ER_DATA_TOO_LONG
CALL p2(21845);
-- expected error: ER_DATA_TOO_LONG
CALL p2(21846);
DROP PROCEDURE p2;
DROP PROCEDURE p1;


-- #
-- # Function, latin1 formal parameter, latin1 actual parameter
-- #

SET sql_mode='ORACLE,STRICT_TRANS_TABLES';
DELIMITER /
CREATE FUNCTION f1(pin VARCHAR CHARACTER SET latin1, padlen INT) RETURN TEXT
AS
BEGIN
  pin:=LPAD(pin, padlen);
  RETURN pin;
END;
/
CREATE PROCEDURE p2(padlen INT) AS
  str TEXT CHARACTER SET latin1 :='x';
BEGIN
  SELECT LENGTH(f1(str,padlen));
END;
/
DELIMITER ;
CALL p2(65532);
-- expected error: ER_DATA_TOO_LONG
CALL p2(65533);
-- expected error: ER_DATA_TOO_LONG
CALL p2(65534);
-- expected error: ER_DATA_TOO_LONG
CALL p2(65535);
-- expected error: ER_DATA_TOO_LONG
CALL p2(65536);
DROP PROCEDURE p2;
DROP FUNCTION f1;


-- #
-- # Function, utf8mb3 formal parameter, utf8mb3 actual parameter
-- #

SET sql_mode='ORACLE,STRICT_TRANS_TABLES';
DELIMITER /
CREATE FUNCTION f1(pin VARCHAR CHARACTER SET utf8mb3, padlen INT) RETURN TEXT
AS
BEGIN
  pin:=LPAD(pin, padlen);
  RETURN pin;
END;
/
CREATE PROCEDURE p2(padlen INT) AS
  str TEXT CHARACTER SET utf8mb3 := 'x';
BEGIN
  SELECT LENGTH(f1(str,padlen));
END;
/
DELIMITER ;
CALL p2(21844);
-- expected error: ER_DATA_TOO_LONG
CALL p2(21845);
-- expected error: ER_DATA_TOO_LONG
CALL p2(21846);
DROP PROCEDURE p2;
DROP FUNCTION f1;


-- #
-- # Function, utf8mb3 formal parameter, latin1 actual parameter
-- #

SET sql_mode='ORACLE,STRICT_TRANS_TABLES';
DELIMITER /
CREATE FUNCTION f1(pin VARCHAR CHARACTER SET utf8mb3, padlen INT) RETURN TEXT
AS
BEGIN
  pin:=LPAD(pin, padlen);
  RETURN pin;
END;
/
CREATE PROCEDURE p2(padlen INT) AS
  str TEXT CHARACTER SET latin1 := 'x';
BEGIN
  SELECT LENGTH(f1(str,padlen));
END;
/
DELIMITER ;
CALL p2(21844);
-- expected error: ER_DATA_TOO_LONG
CALL p2(21845);
-- expected error: ER_DATA_TOO_LONG
CALL p2(21846);
DROP PROCEDURE p2;
DROP FUNCTION f1;


-- #
-- # Function, latin1 formal parameter, utf8mb3 actual parameter
-- #

SET sql_mode='ORACLE,STRICT_TRANS_TABLES';
DELIMITER /
CREATE FUNCTION f1(pin VARCHAR CHARACTER SET latin1, padlen INT) RETURN TEXT
AS
BEGIN
  pin:=LPAD(pin, padlen);
  RETURN pin;
END;
/
CREATE PROCEDURE p2(padlen INT) AS
  str TEXT CHARACTER SET utf8mb3 := 'x';
BEGIN
  SELECT LENGTH(f1(str,padlen));
END;
/
DELIMITER ;
CALL p2(65532);
-- expected error: ER_DATA_TOO_LONG
CALL p2(65533);
-- expected error: ER_DATA_TOO_LONG
CALL p2(65534);
-- expected error: ER_DATA_TOO_LONG
CALL p2(65535);
-- expected error: ER_DATA_TOO_LONG
CALL p2(65536);
DROP PROCEDURE p2;
DROP FUNCTION f1;

-- (replaces include/test_db_charset_restore.inc)
ALTER DATABASE sp_param_test CHARACTER SET utf8mb4 COLLATE utf8mb4_uca1400_ai_ci;

-- # 
-- # MDEV-34316 sql_mode=ORACLE: Ignore the NOCOPY keyword in stored routine parameters
-- # 

SET sql_mode=ORACLE;

-- # 
-- # sql_mode=ORACLE. Test with function
-- # 

DELIMITER /

CREATE OR REPLACE FUNCTION example_func(
  p_in1 IN VARCHAR(255),
  p_in2 IN NOCOPY VARCHAR(255),
  p_out1 OUT INT,
  p_out2 OUT NOCOPY INT,
  p_in_out1 IN OUT VARCHAR(255),
  p_in_out2 IN OUT NOCOPY VARCHAR(255),
  p_in_out3 INOUT NUMBER,
  p_in_out4 INOUT NOCOPY NUMBER) RETURN NUMBER AS
BEGIN
  RETURN 0;
END;
/

DELIMITER ;

DROP FUNCTION example_func;

-- # 
-- # sql_mode=ORACLE. Test with procedure
-- # 

DELIMITER /

CREATE OR REPLACE PROCEDURE example_proc(
  p_in1 IN VARCHAR(255),
  p_in2 IN NOCOPY VARCHAR(255),
  p_out1 OUT INT,
  p_out2 OUT NOCOPY INT,
  p_in_out1 IN OUT VARCHAR(255),
  p_in_out2 IN OUT NOCOPY VARCHAR(255),
  p_in_out3 INOUT NUMBER,
  p_in_out4 INOUT NOCOPY NUMBER) AS
BEGIN
END;
/

DELIMITER ;

DROP PROCEDURE example_proc;

-- (changed from SET sql_mode=DEFAULT: DEFAULT gives ORACLE mode on this server)
SET sql_mode='';
DELIMITER $$

-- # 
-- # sql_mode=DEFAULT to perform the negative test case. Test with function, IN NOCOPY
-- # 

-- expected error: ER_UNKNOWN_DATA_TYPE
CREATE OR REPLACE FUNCTION example_func(IN NOCOPY p_in INT) RETURNS INT
BEGIN
  RETURN 0;
END;
$$

-- # 
-- # sql_mode=DEFAULT to perform the negative test case. Test with function, OUT NOCOPY
-- # 

-- expected error: ER_UNKNOWN_DATA_TYPE
CREATE OR REPLACE FUNCTION example_func(OUT NOCOPY p_out INT) RETURNS INT
BEGIN
  RETURN 0;
END;
$$

-- # 
-- # sql_mode=DEFAULT to perform the negative test case. Test with function, INOUT NOCOPY
-- # 

-- expected error: ER_UNKNOWN_DATA_TYPE
CREATE OR REPLACE FUNCTION example_func(INOUT NOCOPY p_inout INT) RETURNS INT
BEGIN
  RETURN 0;
END;
$$

-- # 
-- # sql_mode=DEFAULT to perform the negative test case. Test with procedure, IN NOCOPY
-- # 

-- expected error: ER_UNKNOWN_DATA_TYPE
CREATE OR REPLACE PROCEDURE example_proc(IN NOCOPY p_in INT)
BEGIN
END;
$$

-- # 
-- # sql_mode=DEFAULT to perform the negative test case. Test with procedure, OUT NOCOPY
-- # 

-- expected error: ER_UNKNOWN_DATA_TYPE
CREATE OR REPLACE PROCEDURE example_proc(OUT NOCOPY p_out INT)
BEGIN
END;
$$

-- # 
-- # sql_mode=DEFAULT to perform the negative test case. Test with procedure, INOUT NOCOPY
-- # 

-- expected error: ER_UNKNOWN_DATA_TYPE
CREATE OR REPLACE PROCEDURE example_proc(INOUT NOCOPY p_inout INT)
BEGIN
END;
$$

DELIMITER ;


-- #
-- # MDEV-35229 NOCOPY has become reserved word bringing wide incompatibility
-- #

SET sql_mode=ORACLE;

-- reconstructed from the .result, include/keyword_non_reserved.inc not available
CREATE TABLE nocopy (a INT);
DROP TABLE nocopy;
CREATE TABLE t1 (nocopy int);
SELECT nocopy AS nocopy FROM t1 AS nocopy;
DROP TABLE t1;
CREATE TABLE nocopy (nocopy INT);
CREATE TRIGGER nocopy AFTER INSERT ON nocopy FOR EACH ROW BEGIN END;
DROP TRIGGER nocopy;
DROP TABLE nocopy;
PREPARE nocopy FROM 'select 1';
EXECUTE nocopy;
DEALLOCATE PREPARE nocopy;

-- Statements like "CREATE FUNCTION nocopy" and "SELECT nocopy()" below
-- erroneously print a warning:
--   This function 'nocopy' has the same name as a native function
-- Though it is not really a function, it is just a keyword.
-- The warning is not printed with ps protocol. The original test disables
-- ps protocol here.

-- removed: --disable_ps_protocol

-- nocopy is a parameter name
DELIMITER $$
CREATE FUNCTION nocopy (nocopy INT) RETURN INT AS
BEGIN
  RETURN nocopy;
END;
$$
DELIMITER ;
SELECT nocopy(1);
DROP FUNCTION nocopy;

-- The first nocopy is a parameter name, the second nocopy is the mode
DELIMITER $$
CREATE FUNCTION nocopy (nocopy nocopy INT) RETURN INT AS
BEGIN
  RETURN nocopy;
END;
$$
DELIMITER ;
SELECT nocopy(1);
DROP FUNCTION nocopy;

-- removed: --enable_ps_protocol


-- nocopy is a parameter name
DELIMITER $$
CREATE PROCEDURE nocopy (nocopy INT) AS
BEGIN
  SELECT nocopy;
END;
$$
DELIMITER ;
CALL nocopy(1);
DROP PROCEDURE nocopy;

-- The first nocopy is a parameter name, the second nocopy is the mode
DELIMITER $$
CREATE PROCEDURE nocopy (nocopy nocopy INT) AS
BEGIN
  SELECT nocopy;
END;
$$
DELIMITER ;
CALL nocopy(1);
DROP PROCEDURE nocopy;

DELIMITER $$
DECLARE
  nocopy INT := 1;
BEGIN
<<nocopy>>
  WHILE 1
  LOOP
    SELECT nocopy;
    LEAVE nocopy;
  END LOOP;
END;
$$
DELIMITER ;


-- #
-- # End of 11.7 tests
-- #

-- (added) go back to the normal working database
USE sql_practice;