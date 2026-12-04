# Test: variables

## Source
-- Original: mysql-test/suite/compat/oracle/t/variables.test
  (MariaDB/server, branch: main; file last changed in commit 054d00a,
  "A fix for MDEV-10411 Providing compatibility for basic PL/SQL constructs")
- References MDEV-10411, part 6 (assignment operator)
- Baseline script: variables.sql (the SQL part of the original test, with
  DELIMITER lines for the mariadb client)
- Variations: variations.sql (13 additional tests written by the team)

## Environment
- MariaDB 11.8.9 (container mariadb-oracle-mode), sql_mode ORACLE,
  database sql_practice. Variations run in one pass with SOURCE.
- Platform: Linux (Docker). lower_case_table_names was not checked; the
  table-name result below fits the Linux default (0).
- Oracle comparison: not run. The Oracle column below comes from
  documentation or from other topics, as marked.

## What the test checks
How the assignment operator := behaves in ORACLE mode when the name on the
left is a system variable, a local procedure variable, or both.

## Baseline result
| Case | MariaDB (Oracle mode) |
|---|---|
| `max_sort_length:=1030;` outside any routine | sets the system variable (@@max_sort_length = 1030) |
| inside a procedure, before any DECLARE of that name | sets the system variable |
| after `DECLARE max_sort_length INT DEFAULT 1031` in an inner block | local value 1031, @@max_sort_length stays 1030 |
| `max_sort_length:=1032` in the inner block | only the local variable changes (1032), @@ stays 1030 |
| after the inner block ends | @@max_sort_length is still 1030 |
| `max_sort_length:=DEFAULT` | resets the system variable to its default |

- Local variables shadow system variables in := assignments. The system
  variable is only affected when no local variable of that name is in scope.
- MariaDB's own ORACLE mode documentation lists := for system variables as
  a feature, so this is documented behavior.
- Status: ran successfully and behaves as the test describes. Not compared
  against the .result file.
- Oracle: no equivalent (Oracle has no assignable system variables); an
  assignment to an undeclared name is a compile error (documentation, not run).

## Variations
All 13 tests run in one pass. Oracle column: documentation unless marked.

| # | Test | Oracle | MariaDB (actual) | Same? |
|---|---|---|---|---|
| 1 | NUMBER variables, 0.1 + 0.2 = 0.3 | equal | not equal | no |
| 2 | `max_sort_length := 1030;` at top level, then `:= DEFAULT` | error, no such variable | system variable set to 1030, DEFAULT resets it to 1024 | no |
| 3 | `DATE '2026-12-01' - DATE '2026-11-20'` | 11 days | 81 (DATEDIFF gives 11) | no, silent |
| 4 | `'' IS NULL` | NULL (tested in type_varchar2 on Oracle 26ai) | not NULL | no, silent |
| 5 | local variable with the same name as a column, `WHERE salary = 999` | column wins, 0 rows | variable wins, 2 rows | no, silent |
| 6 | assign 'abcdef' to a VARCHAR2(3) variable | ORA-06502 | 'abc' (length 3) with a warning | no |
| 7 | assign to an IN parameter | compile error (PLS-00363) | allowed, result 2 | no |
| 8 | PLS_INTEGER overflow | numeric overflow error | CREATE PROCEDURE fails, error 4161 unknown data type 'PLS_INTEGER' | no, gap |
| 9 | FOR loop variable shadows an outer variable (control) | 1, 2, then 100 | 1, 2, then 100 | yes |
| 10 | `'a' \|\| NULL \|\| 'b'` | 'ab' | 'ab' | yes |
| 11 | `CREATE TABLE emp`, then `SELECT * FROM EMP` | works (unquoted names are case-insensitive) | ERROR 1146, table sql_practice.EMP doesn't exist | no |
| 12 | read a shadowed outer variable with `procedure_name.variable` | inner 2, outer 1 | inner 2; `t12.x` gives ERROR 1109 Unknown table 't12' | no, gap |
| 13 | assign to a CONSTANT variable | compile error | CREATE PROCEDURE fails, error 4161 unknown data type 'CONSTANT' | no, gap |

Details:
- Test 1: same cause as type_number D2. NUMBER becomes DOUBLE, also for
  PL/SQL variables, so the sum is not exactly 0.3. Declaring NUMBER(10,2)
  gives DECIMAL(10,2).
- Test 2: a typo in a variable name that happens to match a system
  variable changes a server setting without an error (the baseline shows
  the same fallback inside a procedure).
- Test 3: MariaDB turns the dates into YYYYMMDD numbers (20261201 -
  20261120 = 81). Use DATEDIFF() or TIMESTAMPDIFF() when porting.
- Test 4: the EMPTY_STRING_IS_NULL mode flag is documented by MariaDB; the
  two commented lines in variations.sql that enable it were not run.
- Test 5: in a SQL statement inside a routine, MariaDB resolves the name
  to the local variable before the column. Queries return different
  rows without an error.
- Test 6: no error, only a warning on the CALL.
- Test 7: Oracle rejects the procedure at compile time; MariaDB accepts
  it. Lenient, but code that Oracle would reject can pass here.
- Tests 8 and 13: the error 4161 comes at CREATE time, so the later CALL
  fails with 1305 (procedure does not exist). That is a follow-on error.
- Test 10: matches Oracle; MariaDB documents that || ignores NULL in
  ORACLE mode.
- Test 11: depends on lower_case_table_names, so it is a server setting
  and not an ORACLE mode difference. Run last because the error stops a
  non-interactive script.

## Gap candidates
- Date subtraction (test 3), silent, high impact, known: MDEV-19928
  (Confirmed bug) and MDEV-34556 (planned Oracle-compatible datetime
  arithmetic).
- Local variable beats column name (test 5), silent, high impact. No ticket
  found in a quick search.
- Long string into VARCHAR2(3) is truncated with only a warning (test 6),
  silent; same pattern as the argument truncation in sp-param.
- Unsupported syntax, known: PLS_INTEGER (test 8, MDEV-35989), CONSTANT
  (test 13, MDEV-27505); qualified variable name (test 12, no ticket found).
- Lenient acceptance: assignment to an IN parameter (test 7), raised on the
  developers' list in 2017.

## Jira
- Test 3: MDEV-19928 (sql_mode=ORACLE: add/subtract numbers from date,
  status Confirmed, unresolved), MDEV-34556 (datetime arithmetic: datetime
  minus datetime gives a number of days).
- Test 8: MDEV-35989 (PLS_INTEGER as an alias for INT); status not checked.
- Test 13: MDEV-27505 (CONSTANT in a variable declaration is not
  supported; a developer comment calls it outside the supported subset).
- Test 7: the 2017 developers' list message about MDEV-10596 notes that
  Oracle gives PLS-00363 for this and MariaDB allows it.
- Test 5: no ticket found in a quick search. Tests 6 and 12: not searched.

## Observations about the method
- The error in test 11 stops the script when run non-interactively, so
  error-producing tests go last. In the interactive client SOURCE carries on.
- Expected Oracle results in this file are from documentation unless marked.
- An earlier run of this file covered only tests 1 to 4 and the table-name
  test; this full run replaces it.

## Limits
Oracle side not run for the variations. Only one MariaDB version (11.8.9).