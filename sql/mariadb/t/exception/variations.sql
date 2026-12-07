-- variations.sql for exception
-- Our own edge cases around Oracle exception handling (sql_mode=ORACLE).
-- Each case prints its ID first. The Oracle behaviour in the comments is
-- from Oracle's documentation and was not run.
-- Run with --force: several cases are expected to fail.

SET sql_mode=ORACLE;
DROP TABLE IF EXISTS t1;
DROP PROCEDURE IF EXISTS p1;
DROP FUNCTION IF EXISTS f1;
CREATE TABLE t1 (a INT);
INSERT INTO t1 VALUES (10),(20);

-- ---------------------------------------------------------------
-- E1: unhandled NO_DATA_FOUND (SELECT INTO finds no row, no handler)
-- Oracle: ORA-01403, the procedure stops, 'after' is never shown.
-- ---------------------------------------------------------------
SELECT 'E1' AS id;
DELIMITER $$
CREATE PROCEDURE p1 AS
  v INT := 0;
BEGIN
  SELECT a INTO v FROM t1 WHERE a = 99;
  SELECT 'after SELECT INTO' AS reached, v;
END;
$$
DELIMITER ;
CALL p1();
DROP PROCEDURE p1;

-- ---------------------------------------------------------------
-- E2: SQLCODE and SQLERRM inside WHEN OTHERS
-- Oracle: SQLCODE -1422, SQLERRM 'ORA-01422: exact fetch returns more than requested number of rows'.
-- ---------------------------------------------------------------
SELECT 'E2' AS id;
DELIMITER $$
CREATE PROCEDURE p1 AS
  v INT;
BEGIN
  SELECT a INTO v FROM t1;
EXCEPTION
  WHEN OTHERS THEN SELECT SQLCODE AS sqlcode, SQLERRM AS sqlerrm;
END;
$$
DELIMITER ;
CALL p1();
DROP PROCEDURE p1;

-- ---------------------------------------------------------------
-- E3: SQLCODE and SQLERRM for a user-defined exception
-- Oracle: SQLCODE 1, SQLERRM 'User-Defined Exception'.
-- ---------------------------------------------------------------
SELECT 'E3' AS id;
DELIMITER $$
CREATE PROCEDURE p1 AS
  e EXCEPTION;
BEGIN
  RAISE e;
EXCEPTION
  WHEN OTHERS THEN SELECT SQLCODE AS sqlcode, SQLERRM AS sqlerrm;
END;
$$
DELIMITER ;
CALL p1();
DROP PROCEDURE p1;

-- ---------------------------------------------------------------
-- E4: RAISE_APPLICATION_ERROR caught by WHEN OTHERS
-- Oracle: SQLCODE -20001, SQLERRM 'ORA-20001: custom message'.
-- ---------------------------------------------------------------
SELECT 'E4' AS id;
DELIMITER $$
CREATE PROCEDURE p1 AS
BEGIN
  RAISE_APPLICATION_ERROR(-20001, 'custom message');
EXCEPTION
  WHEN OTHERS THEN SELECT SQLCODE AS sqlcode, SQLERRM AS sqlerrm;
END;
$$
DELIMITER ;
CALL p1();
DROP PROCEDURE p1;

-- ---------------------------------------------------------------
-- E5: PRAGMA EXCEPTION_INIT, give an error number a name
-- Oracle: accepted; WHEN e_dup catches the duplicate key (ORA-00001).
-- ---------------------------------------------------------------
SELECT 'E5' AS id;
DROP TABLE IF EXISTS t2;
CREATE TABLE t2 (a INT PRIMARY KEY);
DELIMITER $$
CREATE PROCEDURE p1 AS
  e_dup EXCEPTION;
  PRAGMA EXCEPTION_INIT(e_dup, -1);
BEGIN
  INSERT INTO t2 VALUES (1);
  INSERT INTO t2 VALUES (1);
EXCEPTION
  WHEN e_dup THEN SELECT 'caught e_dup' AS result;
END;
$$
DELIMITER ;
CALL p1();
DROP PROCEDURE IF EXISTS p1;
DROP TABLE t2;

-- ---------------------------------------------------------------
-- E6: ZERO_DIVIDE
-- Oracle: 1/0 raises ZERO_DIVIDE (ORA-01476), the handler runs.
-- E6a: is the name ZERO_DIVIDE known? E6b: what does 1/0 do without a handler name?
-- ---------------------------------------------------------------
SELECT 'E6a' AS id;
DELIMITER $$
CREATE PROCEDURE p1 AS
  v NUMBER;
BEGIN
  v := 1/0;
  SELECT 'no exception' AS result, v;
EXCEPTION
  WHEN ZERO_DIVIDE THEN SELECT 'caught ZERO_DIVIDE' AS result;
END;
$$
DELIMITER ;
CALL p1();
DROP PROCEDURE IF EXISTS p1;

SELECT 'E6b' AS id;
DELIMITER $$
CREATE PROCEDURE p1 AS
  v NUMBER;
BEGIN
  v := 1/0;
  SELECT 'no exception' AS result, v;
EXCEPTION
  WHEN OTHERS THEN SELECT 'caught by OTHERS' AS result, SQLCODE AS sqlcode;
END;
$$
DELIMITER ;
CALL p1();
SET sql_mode='ORACLE,STRICT_ALL_TABLES,ERROR_FOR_DIVISION_BY_ZERO';
CALL p1();
SET sql_mode=ORACLE;
DROP PROCEDURE p1;

-- ---------------------------------------------------------------
-- E7: VALUE_ERROR, string too long for a variable
-- Oracle: ORA-06502 (VALUE_ERROR), the handler runs.
-- E7a: name VALUE_ERROR. E7b: WHEN OTHERS, non-strict and strict.
-- ---------------------------------------------------------------
SELECT 'E7a' AS id;
DELIMITER $$
CREATE PROCEDURE p1 AS
  v VARCHAR2(3);
BEGIN
  v := 'abcdef';
  SELECT 'no exception' AS result, v;
EXCEPTION
  WHEN VALUE_ERROR THEN SELECT 'caught VALUE_ERROR' AS result;
END;
$$
DELIMITER ;
CALL p1();
DROP PROCEDURE IF EXISTS p1;

SELECT 'E7b' AS id;
DELIMITER $$
CREATE PROCEDURE p1 AS
  v VARCHAR2(3);
BEGIN
  v := 'abcdef';
  SELECT 'no exception' AS result, v;
EXCEPTION
  WHEN OTHERS THEN SELECT 'caught by OTHERS' AS result, SQLCODE AS sqlcode;
END;
$$
DELIMITER ;
CALL p1();
SET sql_mode='ORACLE,STRICT_ALL_TABLES';
CALL p1();
SET sql_mode=ORACLE;
DROP PROCEDURE p1;

-- ---------------------------------------------------------------
-- E8: INVALID_NUMBER, text that is not a number
-- Oracle: ORA-01722 (or ORA-06502 in PL/SQL), the handler runs.
-- ---------------------------------------------------------------
SELECT 'E8' AS id;
DELIMITER $$
CREATE PROCEDURE p1 AS
  v NUMBER;
BEGIN
  v := 'abc';
  SELECT 'no exception' AS result, v;
EXCEPTION
  WHEN OTHERS THEN SELECT 'caught by OTHERS' AS result, SQLCODE AS sqlcode;
END;
$$
DELIMITER ;
CALL p1();
DROP PROCEDURE p1;

-- ---------------------------------------------------------------
-- E9: error in the DECLARE section of an inner block
-- Oracle: the inner block's own handler does NOT catch it; it goes to the
-- outer block ('outer handler').
-- ---------------------------------------------------------------
SELECT 'E9' AS id;
DELIMITER $$
CREATE PROCEDURE p1 AS
BEGIN
  DECLARE
    v INT := (SELECT a FROM t1);
  BEGIN
    SELECT 'inner body' AS reached;
  EXCEPTION
    WHEN OTHERS THEN SELECT 'inner handler' AS caught_by;
  END;
EXCEPTION
  WHEN OTHERS THEN SELECT 'outer handler' AS caught_by;
END;
$$
DELIMITER ;
CALL p1();
DROP PROCEDURE p1;

-- ---------------------------------------------------------------
-- E10: an error inside a handler goes to the outer block
-- Oracle: 'outer caught: ...' (the inner handler's own error is not
-- caught by the same block).
-- ---------------------------------------------------------------
SELECT 'E10' AS id;
DELIMITER $$
CREATE PROCEDURE p1 AS
  v INT;
BEGIN
  BEGIN
    SELECT a INTO v FROM t1;
  EXCEPTION
    WHEN TOO_MANY_ROWS THEN
      SELECT a INTO v FROM t1 WHERE a = 99;
    WHEN NO_DATA_FOUND THEN
      SELECT 'same block caught NO_DATA_FOUND' AS caught_by;
  END;
  SELECT 'after inner block' AS reached;
EXCEPTION
  WHEN NO_DATA_FOUND THEN SELECT 'outer caught NO_DATA_FOUND' AS caught_by;
END;
$$
DELIMITER ;
CALL p1();
DROP PROCEDURE p1;

DROP TABLE t1;
