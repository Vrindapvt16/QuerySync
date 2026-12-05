# Test: packages

## Source
- Not taken from a MariaDB compat/oracle test file: these are our own tests,
  written while learning and promoted to a topic on 2026-12-04. There is no
  upstream commit to cite.
- First recorded in MariaDb_Topics/findings_mariadb.md (git history, folder
  since removed). That file is kept here as findings_mariadb.md until the
  README takes over its HR commands.

## Files
| File | Database | What it does |
|---|---|---|
| setup_employees.sql | MariaDB | employees table (4 rows) and emp_seq; uses database sql_practice |
| emp_pkg_v1.sql | MariaDB | spec + body with one function, get_salary(1) and get_salary(99) |
| emp_pkg_state.sql | MariaDB | adds a body variable g_calls and call_count() |
| emp_pkg_state_test.sql | MariaDB | SELECT emp_pkg.g_calls from outside the package |
| spec_variables.sql | MariaDB | S1a, S1b, S2, S3: variable / constant in the spec, run with --force |
| pkg_demo.sql | MariaDB | CONSTANT in the package body; no result recorded (see Not run) |
| oracle/setup_employees.sql | Oracle | same table and sequence for SQL*Plus |
| oracle/emp_pkg_state.sql | Oracle | package with g_calls (+3 per call) and an initialization block; commented-out versions with spec variables and constants below it |
| oracle/emp_pkg_state_test.sql | Oracle | reads emp_pkg.g_calls from an anonymous block |

## Environment
- MariaDB 11.8.9, sql_mode=ORACLE, database sql_practice
- Oracle comparison: Oracle AI Database 26ai Free 23.26.3 (Docker), SQL*Plus
- spec_variables.sql was also run on MariaDB 12.3.3 (database lab); the rest was not.

## What the test checks
Whether an Oracle package (spec + body) loads unchanged in Oracle mode,
where package-level variables and constants may be declared, what happens
when a body-only variable is read from outside, and whether package state
lasts for the session.

## Results (MariaDB 11.8.9 vs Oracle, both run)
| ID | Check | Oracle | MariaDB (Oracle mode) | Same? |
|---|---|---|---|---|
| P1 | CREATE PACKAGE + BODY, one function, %TYPE, NO_DATA_FOUND handler (emp_pkg_v1.sql) | created | created, no code change (only DELIMITER, a client command) | yes |
| P2 | get_salary(1) / get_salary(99) | 5000 / NULL | 5000 / NULL | yes |
| P3 | variable in the package body, g_calls NUMBER := 0 | accepted | accepted | yes |
| P4 | counter after two calls, same session | 2 | 2 | yes |
| P5 | second run, same session, no recompile | continues (4) | continues (4) | yes |
| P6 | after reconnecting | restarts at 0 | restarts at 0 | yes |
| P7 | call_count() with parentheses | works | works | yes |
| S1a | variable in the spec, no default (g_x NUMBER;) | accepted | ERROR 1064 syntax error | no, gap |
| S1b | variable in the spec with a default (g_pub NUMBER := 7;) | accepted | ERROR 1064 syntax error | no, gap |
| S2 | constant in the spec (c_x CONSTANT NUMBER := 7;) | accepted | ERROR 1064 syntax error | no, gap |
| S3 | spec with only a function declaration | accepted | accepted | yes |
| V1 | SELECT emp_pkg.g_calls, a body-only variable, from outside | PLS-00302 "component must be declared" | ERROR 1109 Unknown table 'emp_pkg' | both reject; different error |

S1a to S3 come from spec_variables.sql, rerun on 2026-12-04 on MariaDB 11.8.9
(sql_practice) and 12.3.3 (lab) with the same result on both: ERROR 1064 at
'g_x NUMBER;', 'g_pub NUMBER := 7;' and 'c_x CONSTANT NUMBER := 7;'; only
pkg_s3 was created. The Oracle versions are the commented blocks in
oracle/emp_pkg_state.sql.

## Gap candidates
### G1: variables and constants in the package spec (S1a, S1b, S2), high impact
- Oracle accepts public variables and constants in the spec; MariaDB 11.8.9
  and 12.3.3
  gives a syntax error, so the package spec is not created.
- Spec constants (limits, codes, settings) are common in Oracle code.
- Jira: not checked yet.

### G2: error for a non-public package member (V1), low impact
- Both databases reject the reference, which is correct. MariaDB reads
  emp_pkg.g_calls as table.column and reports error 1109 (unknown table),
  which does not point to the package.

## MariaDB not tested (Oracle only)
These were seen on Oracle only. They are not findings about MariaDB.
- Private subprogram: a function only in the body compiles; calling it from
  outside fails with PLS-00302 when the caller compiles.
- Recompiling: rerunning unchanged code kept the counter (22 -> 33); after
  the source changed, the counter restarted at 0 in the same session.
  Inferred from the run log, not confirmed.
- Two sessions: session 2 ran CREATE OR REPLACE while session 1 held state.
  Session 1's next call raised ORA-04068 (with 04061, 04065, 06508); the
  call after that worked with fresh state and the initialization block ran
  again. Whether unchanged source also invalidates was not tested.
- Package initialization block (BEGIN section of the body).
- call_count without parentheses works in Oracle.

## Not run
- pkg_demo.sql (CONSTANT in the body): no result recorded.
- MariaDB 12.3.3 for P1 to P7 and V1 (only S1a to S3 were run there).
- Jira search for G1.

## Limits
Run on MariaDB 11.8.9, with one small package; the spec cases also on 12.3.3.
