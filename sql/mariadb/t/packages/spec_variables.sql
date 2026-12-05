-- packages S1-S3: variables and constants in the package SPEC.
-- Oracle accepts all three (see the commented blocks in oracle/emp_pkg_state.sql).
-- Run with: mariadb --force --show-warnings (so each case runs after an error).
SET sql_mode=ORACLE;

-- S1a: spec variable without a default
DELIMITER $$
CREATE OR REPLACE PACKAGE pkg_s1a IS
  g_x NUMBER;
  FUNCTION f RETURN NUMBER;
END pkg_s1a;
$$
DELIMITER ;

-- S1b: spec variable with a default
DELIMITER $$
CREATE OR REPLACE PACKAGE pkg_s1b IS
  g_pub NUMBER := 7;
  FUNCTION f RETURN NUMBER;
END pkg_s1b;
$$
DELIMITER ;

-- S2: spec constant
DELIMITER $$
CREATE OR REPLACE PACKAGE pkg_s2 IS
  c_x CONSTANT NUMBER := 7;
  FUNCTION f RETURN NUMBER;
END pkg_s2;
$$
DELIMITER ;

-- S3: spec with only a function declaration (control case)
DELIMITER $$
CREATE OR REPLACE PACKAGE pkg_s3 IS
  FUNCTION f RETURN NUMBER;
END pkg_s3;
$$
DELIMITER ;

SELECT ROUTINE_NAME, ROUTINE_TYPE FROM information_schema.ROUTINES
WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME LIKE 'pkg_s%';

DROP PACKAGE IF EXISTS pkg_s1a;
DROP PACKAGE IF EXISTS pkg_s1b;
DROP PACKAGE IF EXISTS pkg_s2;
DROP PACKAGE IF EXISTS pkg_s3;
