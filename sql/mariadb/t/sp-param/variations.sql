-- variations.sql for sp-param (QuerySync, Area 18)
-- Edge cases near MDEV-10596, MDEV-13919 and MDEV-34316.
-- Run: USE sql_practice; SOURCE /scripts/t/sp-param/variations.sql
-- Errors do not stop the script in the interactive client. Each case below
-- says what we expect. "Oracle:" lines are expectations from documentation,
-- NOT tested. Follow-on errors ("procedure does not exist" after a failed
-- CREATE) are not separate findings.
-- Classes: S = syntax gap, D = silent difference, P = permissiveness, C = control.
-- This version: P1-P3 now have DELIMITER (the first run cut them at the
-- first ";"); S2b, S2c, D1b and D4b added; SHOW WARNINGS added to D1/D2.

DROP DATABASE IF EXISTS sp_param_var;
CREATE DATABASE sp_param_var;
USE sp_param_var;

-- ---------------------------------------------------------------
-- SPP-S1: default values for parameters (DEFAULT and :=)
-- Question: does MariaDB parse them, and does CALL without the argument work?
-- Oracle: accepts both; ps1 can be called with 0, 1 or 2 arguments.
-- ---------------------------------------------------------------
SET sql_mode=ORACLE;
DELIMITER /
CREATE OR REPLACE PROCEDURE ps1(p IN VARCHAR2 DEFAULT 'x', q IN NUMBER := 5) AS
BEGIN
  SELECT p, q;
END;
/
DELIMITER ;
CALL ps1();
CALL ps1('abc');
CALL ps1('abc', 7);
DROP PROCEDURE IF EXISTS ps1;

-- ---------------------------------------------------------------
-- SPP-S2 / S2b / S2c: named notation (parameter => value)
-- S2 = CALL form, S2b = inside a block, S2c = in a function call.
-- Oracle: accepts all three (documentation). Positional calls are the control.
-- ---------------------------------------------------------------
SET sql_mode=ORACLE;
DELIMITER /
CREATE OR REPLACE PROCEDURE ps2(pa IN VARCHAR2, pb IN VARCHAR2) AS
BEGIN
  SELECT pa, pb;
END;
/
CREATE OR REPLACE FUNCTION fn2(pa IN VARCHAR2, pb IN VARCHAR2) RETURN VARCHAR2 AS
BEGIN
  RETURN pa || pb;
END;
/
DELIMITER ;
CALL ps2(pb => 'b', pa => 'a');
CALL ps2('a', 'b');
DELIMITER /
BEGIN
  ps2(pb => 'b', pa => 'a');
END;
/
DELIMITER ;
SELECT fn2('a', 'b');
SELECT fn2(pb => 'b', pa => 'a');
DROP PROCEDURE IF EXISTS ps2;
DROP FUNCTION IF EXISTS fn2;

-- ---------------------------------------------------------------
-- SPP-S3: function with an OUT parameter, called from a PL/SQL block
-- Oracle: allowed from PL/SQL (not from plain SQL). Expect r = 2, o = 2.
-- ---------------------------------------------------------------
SET sql_mode=ORACLE;
DELIMITER /
CREATE OR REPLACE FUNCTION fo(a IN NUMBER, b OUT NUMBER) RETURN NUMBER AS
BEGIN
  b := a * 2;
  RETURN a + 1;
END;
/
DECLARE
  r NUMBER;
  o NUMBER;
BEGIN
  r := fo(1, o);
  SELECT r, o;
END;
/
DELIMITER ;
DROP FUNCTION IF EXISTS fo;

-- ---------------------------------------------------------------
-- SPP-D1: CHAR parameter with 2001 characters (default max is 2000)
-- Run non-strict, then strict, with SHOW WARNINGS after each.
-- D1b: strict mode, argument from a local variable inside a block.
-- Oracle: no 2000 cap inside PL/SQL, expect 2001 (documentation, verify).
-- Compare Oracle with D1b only. The SELECT form is MariaDB-only, because
-- Oracle limits what a function can return to SQL.
-- ---------------------------------------------------------------
SET sql_mode=ORACLE;
DELIMITER /
CREATE OR REPLACE FUNCTION fd1(p CHAR) RETURN CHAR AS BEGIN RETURN p; END;
/
DELIMITER ;
SELECT LENGTH(fd1(REPEAT('a',2001)));
SHOW WARNINGS;
SET sql_mode='ORACLE,STRICT_TRANS_TABLES';
SELECT LENGTH(fd1(REPEAT('a',2001)));
SHOW WARNINGS;
-- D1b
DELIMITER /
DECLARE
  s VARCHAR(3000);
  r VARCHAR(3000);
BEGIN
  s := RPAD('a', 2001, 'a');
  r := fd1(s);
  SELECT LENGTH(r);
END;
/
DELIMITER ;
SHOW WARNINGS;
SET sql_mode=ORACLE;
DROP FUNCTION IF EXISTS fd1;

-- ---------------------------------------------------------------
-- SPP-D2: VARCHAR parameter with 4001 characters (default max is 4000)
-- Same question as D1. Oracle expectation inside PL/SQL: 4001 (documentation, verify).
-- ---------------------------------------------------------------
SET sql_mode=ORACLE;
DELIMITER /
CREATE OR REPLACE FUNCTION fd2(p VARCHAR) RETURN VARCHAR AS BEGIN RETURN p; END;
/
DELIMITER ;
SELECT LENGTH(fd2(REPEAT('a',4001)));
SHOW WARNINGS;
SET sql_mode='ORACLE,STRICT_TRANS_TABLES';
SELECT LENGTH(fd2(REPEAT('a',4001)));
SHOW WARNINGS;
-- D2b: strict mode, argument from a local variable inside a block.
-- Variable declared VARCHAR(5000), the same as in the Oracle run.
DELIMITER /
DECLARE
  s VARCHAR(5000);
  r VARCHAR(5000);
BEGIN
  s := RPAD('a', 4001, 'a');
  r := fd2(s);
  SELECT LENGTH(r);
END;
/
DELIMITER ;
SHOW WARNINGS;
SET sql_mode=ORACLE;
DROP FUNCTION IF EXISTS fd2;

-- ---------------------------------------------------------------
-- SPP-D3: value of an OUT parameter at procedure entry
-- Oracle: NULL (expectation). Likely a match.
-- Note: SELECT shows the value in MariaDB; an Oracle run needs DBMS_OUTPUT.
-- ---------------------------------------------------------------
SET sql_mode=ORACLE;
DELIMITER /
CREATE OR REPLACE PROCEDURE po(x OUT NUMBER) AS
BEGIN
  SELECT x;
  x := 1;
END;
/
DECLARE
  v NUMBER := 5;
BEGIN
  po(v);
  SELECT v;
END;
/
DELIMITER ;
DROP PROCEDURE IF EXISTS po;

-- ---------------------------------------------------------------
-- SPP-D4: OUT parameter after an unhandled error in the procedure
-- D4b: same with OUT NOCOPY.
-- Oracle (no NOCOPY): v stays 0, OUT values are copied back only on
-- normal completion (documentation, verify). With NOCOPY Oracle gives no
-- guarantee and v may already be 1 (documentation, verify).
-- Oracle run: replace SIGNAL with RAISE_APPLICATION_ERROR(-20001, 'boom').
-- ---------------------------------------------------------------
SET sql_mode=ORACLE;
DELIMITER /
CREATE OR REPLACE PROCEDURE pe(x OUT NUMBER) AS
BEGIN
  x := 1;
  SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'boom';
END;
/
CREATE OR REPLACE PROCEDURE pe2(x OUT NOCOPY NUMBER) AS
BEGIN
  x := 1;
  SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'boom';
END;
/
DECLARE
  v NUMBER := 0;
BEGIN
  BEGIN
    pe(v);
  EXCEPTION
    WHEN OTHERS THEN NULL;
  END;
  SELECT v;
END;
/
DECLARE
  v NUMBER := 0;
BEGIN
  BEGIN
    pe2(v);
  EXCEPTION
    WHEN OTHERS THEN NULL;
  END;
  SELECT v;
END;
/
DELIMITER ;
DROP PROCEDURE IF EXISTS pe;
DROP PROCEDURE IF EXISTS pe2;

-- ---------------------------------------------------------------
-- SPP-P1: a size in a parameter type, VARCHAR2(10)
-- Oracle: rejects (formal parameters take no size, documentation, verify).
-- MariaDB: expect accept (the test itself uses VARCHAR(255)).
-- ---------------------------------------------------------------
SET sql_mode=ORACLE;
DELIMITER /
CREATE OR REPLACE PROCEDURE pp1(p IN VARCHAR2(10)) AS BEGIN NULL; END;
/
DELIMITER ;
DROP PROCEDURE IF EXISTS pp1;

-- ---------------------------------------------------------------
-- SPP-P2: INOUT instead of IN OUT
-- Oracle: rejects INOUT (documentation, verify). MariaDB: expect accept.
-- ---------------------------------------------------------------
SET sql_mode=ORACLE;
DELIMITER /
CREATE OR REPLACE PROCEDURE pp2(p INOUT NUMBER) AS BEGIN NULL; END;
/
DELIMITER ;
DROP PROCEDURE IF EXISTS pp2;

-- ---------------------------------------------------------------
-- SPP-P3: NOCOPY after plain IN
-- Oracle: NOCOPY is only allowed after OUT or IN OUT (documentation syntax
-- diagram, verify). MariaDB: the test already accepts this form.
-- ---------------------------------------------------------------
SET sql_mode=ORACLE;
DELIMITER /
CREATE OR REPLACE PROCEDURE pp3(p IN NOCOPY NUMBER) AS BEGIN NULL; END;
/
DELIMITER ;
DROP PROCEDURE IF EXISTS pp3;

-- ---------------------------------------------------------------
-- SPP-C1: control, does an OUT NOCOPY parameter really return its value?
-- Expect o = 42 in both.
-- ---------------------------------------------------------------
SET sql_mode=ORACLE;
DELIMITER /
CREATE OR REPLACE PROCEDURE pc1(o OUT NOCOPY NUMBER) AS
BEGIN
  o := 42;
END;
/
DECLARE
  v NUMBER;
BEGIN
  pc1(v);
  SELECT v;
END;
/
DELIMITER ;
DROP PROCEDURE IF EXISTS pc1;

-- back to the normal working database
DROP DATABASE IF EXISTS sp_param_var;
USE sql_practice;