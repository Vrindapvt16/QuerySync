# Test: exception

## Source
- Original: `mysql-test/suite/compat/oracle/t/exception.test` (MariaDB/server, branch: main; file last changed in commit 1b95e46, 2025-04-07, "Fix typos in mysql-test/"; tests come from MDEV-10840, MDEV-10587 and MDEV-12088).
- Baseline script: `exception.sql` (the upstream test converted for the mariadb client: `--echo` became `-- #`, `--error X` became a `-- expected error: X` comment, `DELIMITER $$;` / `DELIMITER ;$$` became `DELIMITER $$` / `DELIMITER ;`, plus a cleanup line at the top marked "(added)").
- Variations: `variations.sql` (10 cases, E1 to E10, written by us).

## Environment
- MariaDB 11.8.9 (container mariadb-oracle-mode) and MariaDB 12.3.3 (container mariadb-oracle-mode-12), `sql_mode=ORACLE`.
- Throwaway database `exc_test`, dropped after the run.
- Output was identical on both versions: 17 ERROR lines for exception.sql, 7 for variations.sql.
- Oracle was not run for this topic. The Oracle column below comes from Oracle's PL/SQL documentation.

## What the test checks
- Predefined exceptions in handlers: NO_DATA_FOUND, TOO_MANY_ROWS, DUP_VAL_ON_INDEX, INVALID_CURSOR, and WHEN OTHERS.
- RAISE: with a name, bare RAISE (re-raise) inside and outside a handler, RAISE outside a stored routine.
- User-defined exceptions (`e EXCEPTION;`), caught by name or by OTHERS, and left unhandled.
- Nested blocks and which handler catches what.
- MDEV-12088: handlers inside a block that also changes data.

## Baseline result
Every case gives the same result as the upstream `exception.result`, on both versions. Main points:

| Test | MariaDB result |
|---|---|
| NO_DATA_FOUND / TOO_MANY_ROWS / DUP_VAL_ON_INDEX in a handler | caught |
| RAISE with a name outside a stored routine | ERROR 1319 Undefined CONDITION (4 times) |
| Bare RAISE outside a handler | ERROR 1645 |
| `RAISE xxx` (unknown name) | ERROR 1319 |
| `RAISE no_data_found` in a procedure, not handled | only Warning 1329, no error |
| INVALID_CURSOR not handled | ERROR 1326 |
| DUP_VAL_ON_INDEX not handled | ERROR 1062, message printed unformatted (`Duplicate entry '%-.192sT' for key %d`), same as in .result |
| TOO_MANY_ROWS not handled | ERROR 1172 |
| Re-raise from a handler, p1(0) / p1(2) | Warning 1329 / ERROR 1172 |
| Function with WHEN OTHERS | returns 'Exception' |
| Same exception handled twice in one block | ERROR 1413 |
| Unhandled user-defined exception | ERROR 1644 "Unhandled user-defined exception condition" |
| MDEV-12088 | rows 10, 20, 30, 31 |

Note: the mariadb client prints ERROR lines (stderr) before the output of the statement they belong to, so the order in a saved output file looks shifted.

## Baseline difference
None. The upstream expected output and our run match.

## Variations
Oracle column: from Oracle's documentation, not run.

| ID | Input | Oracle (documentation) | MariaDB 11.8.9 and 12.3.3 | Same? |
|---|---|---|---|---|
| E1 | `SELECT a INTO v ... WHERE a=99` (no row), no handler, then another SELECT | ORA-01403, block stops | no error, only Warning 1329; next statement runs and v stays 0 | No (**silent**) |
| E2 | SQLCODE / SQLERRM for TOO_MANY_ROWS in WHEN OTHERS | -1422, "ORA-01422: exact fetch returns more than requested number of rows" | 1172, "Result consisted of more than one row" | No |
| E3 | SQLCODE / SQLERRM for a user-defined exception | 1, "User-Defined Exception" | 1644, "Unhandled user-defined exception condition" | No |
| E4 | `RAISE_APPLICATION_ERROR(-20001,'custom message')` with WHEN OTHERS | caught, SQLCODE -20001, message 'custom message' | caught, but SQLCODE 1305 "PROCEDURE exc_test.RAISE_APPLICATION_ERROR does not exist" | No |
| E5 | `PRAGMA EXCEPTION_INIT(e_dup,-1)` | accepted, duplicate insert caught as e_dup | ERROR 1064 syntax error, procedure is not created (CALL then gives 1305) | No |
| E6a | `WHEN ZERO_DIVIDE` around `v := 1/0` | caught | ERROR 1319 Undefined CONDITION (name unknown) | No |
| E6b | `v := 1/0` with WHEN OTHERS, in ORACLE mode and with STRICT_ALL_TABLES,ERROR_FOR_DIVISION_BY_ZERO | ORA-01476 raised and caught | no exception in either mode, v is NULL | No (**silent**) |
| E7a | `WHEN VALUE_ERROR` around `v VARCHAR2(3) := 'abcdef'` | caught | ERROR 1319 Undefined CONDITION | No |
| E7b | same string with WHEN OTHERS, non-strict and STRICT_ALL_TABLES | ORA-06502 caught | caught by OTHERS, SQLCODE 1265, in both modes | Partly (caught, different code) |
| E8 | `v NUMBER := 'abc'` with WHEN OTHERS | ORA-06502 caught | caught by OTHERS, SQLCODE 1366 | Partly (caught, different code) |
| E9 | error in an inner block's DECLARE initializer (`v INT := (SELECT a FROM t1)`, 2 rows), inner and outer WHEN OTHERS | inner handler does not catch it, outer handler does | neither handler catches it; ERROR 1242 "Subquery returns more than 1 row" reaches the caller | No |
| E10 | NO_DATA_FOUND raised inside a TOO_MANY_ROWS handler | goes to the outer block's handler | "outer caught NO_DATA_FOUND" | Yes |

## Gap candidates (ranked by migration impact)
1. **E1, NO_DATA_FOUND not raised.** A `SELECT INTO` that finds no row and has no handler only gives Warning 1329, and the procedure goes on with the old value of the variable. Oracle code that relies on the block stopping can write wrong data with no error. Same behaviour as the baseline case "RAISE no_data_found in a procedure".
2. **E6b, division by zero is silent.** `1/0` in PL/SQL code gives NULL and no exception, even with STRICT_ALL_TABLES and ERROR_FOR_DIVISION_BY_ZERO. A ZERO_DIVIDE handler can never run.
3. **E9, error in a DECLARE section escapes the outer handler.** In Oracle the enclosing block's handler catches it; in MariaDB it goes straight to the caller.
4. **E4 / E5, RAISE_APPLICATION_ERROR and PRAGMA EXCEPTION_INIT are not supported.** RAISE_APPLICATION_ERROR fails only at run time (1305), so the procedure is created and looks fine. PRAGMA EXCEPTION_INIT stops the CREATE. Workaround: `SIGNAL SQLSTATE '45000' SET MYSQL_ERRNO=..., MESSAGE_TEXT=...` (used in the HR port).
5. **E6a / E7a, ZERO_DIVIDE and VALUE_ERROR are not defined names.** Only NO_DATA_FOUND, TOO_MANY_ROWS, DUP_VAL_ON_INDEX and INVALID_CURSOR are known. Handlers with other names fail with 1319.
6. **E2 / E3 / E7b / E8, SQLCODE returns MariaDB error numbers** (positive, e.g. 1172, 1644, 1265, 1366) instead of Oracle's negative codes. Code that tests `SQLCODE = -1422` or similar never matches.

## Low-impact differences
- The unhandled DUP_VAL_ON_INDEX message is printed unformatted (`'%-.192sT' for key %d`). Upstream .result shows the same text, so it is known.
- SQLERRM texts are MariaDB messages, not ORA- messages.

## Jira
Not checked yet for this topic.

## Observations about the method
- The upstream test ran unchanged after the syntax conversion, and its .result was a reliable baseline.
- The most important findings came from the variations, not the upstream test: the upstream test covers the four names MariaDB supports, so the missing names and silent cases do not show up there.

## Limits
- Oracle was not run; the Oracle column is from documentation.
- Only PL/SQL blocks inside stored procedures and functions were tested, not triggers or packages.
- Warnings were read from the client output only (no SHOW WARNINGS after each statement).
