-- oracle_checks.sql for sp-param (QuerySync, Area 18)
-- Runs in the Oracle container (SQL*Plus), NOT in MariaDB.
-- Run: docker exec -it oracle-free sqlplus <user>/<pw>@FREEPDB1
--      then @/scripts/<path to this file>
-- Purpose: settle the claims marked "Oracle: ... (documentation, verify)" in
-- variations.sql. Each case prints a label first.
-- SQL*Plus commands here (SET, PROMPT, SHOW ERRORS) come from the client,
-- not from the database. Errors do not stop the script.
-- Same case IDs as variations.sql. MariaDB uses SELECT to show values;
-- here DBMS_OUTPUT.PUT_LINE does that.

SET ECHO ON
SET SERVEROUTPUT ON
SET DEFINE OFF

PROMPT === SPP-D1b: CHAR parameter, 2001 characters, inside a PL/SQL block ===
PROMPT MariaDB gave 2000 + warning 1265. Expect 2001 here.
CREATE OR REPLACE FUNCTION fd1(p CHAR) RETURN CHAR AS BEGIN RETURN p; END;
/
SHOW ERRORS
DECLARE
  s VARCHAR2(3000);
  r VARCHAR2(3000);
BEGIN
  s := RPAD('a', 2001, 'a');
  r := fd1(s);
  DBMS_OUTPUT.PUT_LINE('D1b length = ' || LENGTH(r));
END;
/

PROMPT === SPP-D2: VARCHAR parameter, 4001 characters, inside a PL/SQL block ===
PROMPT MariaDB gave 4000 + warning 1265. Expect 4001 here.
CREATE OR REPLACE FUNCTION fd2(p VARCHAR) RETURN VARCHAR AS BEGIN RETURN p; END;
/
SHOW ERRORS
DECLARE
  s VARCHAR2(5000);
  r VARCHAR2(5000);
BEGIN
  s := RPAD('a', 4001, 'a');
  r := fd2(s);
  DBMS_OUTPUT.PUT_LINE('D2 length = ' || LENGTH(r));
END;
/

PROMPT === SPP-S2: named notation ===
PROMPT MariaDB gave errors 1054 / 1327 / 1064. Expect: pa=a pb=b
CREATE OR REPLACE PROCEDURE ps2(pa IN VARCHAR2, pb IN VARCHAR2) AS
BEGIN
  DBMS_OUTPUT.PUT_LINE('pa=' || pa || ' pb=' || pb);
END;
/
SHOW ERRORS
BEGIN
  ps2(pb => 'b', pa => 'a');
END;
/

PROMPT === SPP-P1: a size in a parameter type, VARCHAR2(10) ===
PROMPT MariaDB accepted it. Expect Oracle to reject it (compilation errors).
CREATE OR REPLACE PROCEDURE pp1(p IN VARCHAR2(10)) AS BEGIN NULL; END;
/
SHOW ERRORS

PROMPT === SPP-P2: INOUT instead of IN OUT ===
PROMPT MariaDB accepted it. Expect Oracle to reject it.
CREATE OR REPLACE PROCEDURE pp2(p INOUT NUMBER) AS BEGIN NULL; END;
/
SHOW ERRORS

PROMPT === SPP-P3: NOCOPY after plain IN ===
PROMPT MariaDB accepted it. Expect Oracle to reject it.
CREATE OR REPLACE PROCEDURE pp3(p IN NOCOPY NUMBER) AS BEGIN NULL; END;
/
SHOW ERRORS

PROMPT === P1-P3 status: an INVALID row or no row at all means Oracle rejected it ===
SELECT object_name, status FROM user_objects WHERE object_name IN ('PP1', 'PP2', 'PP3');

PROMPT === SPP-D4 / D4b: OUT parameter after an unhandled error ===
PROMPT MariaDB: v = 0 in both. Expect Oracle: D4 v = 0. D4b (NOCOPY) may be 1.
PROMPT (RAISE_APPLICATION_ERROR replaces SIGNAL, which is MariaDB only.)
CREATE OR REPLACE PROCEDURE pe(x OUT NUMBER) AS
BEGIN
  x := 1;
  RAISE_APPLICATION_ERROR(-20001, 'boom');
END;
/
SHOW ERRORS
CREATE OR REPLACE PROCEDURE pe2(x OUT NOCOPY NUMBER) AS
BEGIN
  x := 1;
  RAISE_APPLICATION_ERROR(-20001, 'boom');
END;
/
SHOW ERRORS
DECLARE
  v NUMBER := 0;
BEGIN
  BEGIN
    pe(v);
  EXCEPTION
    WHEN OTHERS THEN NULL;
  END;
  DBMS_OUTPUT.PUT_LINE('D4 v = ' || v);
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
  DBMS_OUTPUT.PUT_LINE('D4b v = ' || v);
END;
/

PROMPT === cleanup (errors for objects that do not exist can be ignored) ===
DROP FUNCTION fd1;
DROP FUNCTION fd2;
DROP PROCEDURE ps2;
DROP PROCEDURE pp1;
DROP PROCEDURE pp2;
DROP PROCEDURE pp3;
DROP PROCEDURE pe;
DROP PROCEDURE pe2;