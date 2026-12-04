# Test: sp-anonymous

## Source
- Original: mysql-test/suite/compat/oracle/t/sp-anonymous.test
  (MariaDB/server, branch: main; file last changed in commit 81f3214,
  MDEV-10655 "Anonymous blocks")
- References MDEV-10655 (anonymous blocks)
- Baseline script: sp-anonymous.sql (adapted: --source/--error/--echo lines
  as comments, DELIMITER lines for the mariadb client, DROP TABLE IF EXISTS
  t1 added at the top)
- Variations: variations.sql

## Environment
- MariaDB 12.3.3 (12.3.3-MariaDB-ubu2404), container mariadb-oracle-mode-12,
  sql_mode=ORACLE, database sql_practice, InnoDB.
  This test and func_to_date ran on this newer server (TO_DATE needs it);
  type_number, type_varchar2 and type_date ran on 11.8.9.
- Oracle comparison: Oracle AI Database 26ai Free 23.26.3.0.0 (Docker),
  container oracle-free, run in SQL*Plus with "/" as block terminator.
- AUTOCOMMIT=OFF for the transaction tests and variations.

## What the test checks
Anonymous blocks (PL/SQL blocks run without CREATE PROCEDURE or CALL):
plain BEGIN NOT ATOMIC, DECLARE ... BEGIN ... END, labels and loops, and
what COMMIT, ROLLBACK and a duplicate-key error do to the surrounding
transaction, with and without an exception handler.

## Baseline result

Part 1: syntax accepted

| ID | Case in the original test | MariaDB (Oracle mode) |
|---|---|---|
| S1 | BEGIN NOT ATOMIC ... END, no declarations | runs |
| S2 | BEGIN NOT ATOMIC with DECLARE ... BEGIN ... END, label, WHILE loop | runs |
| S3 | plain BEGIN ... END and DECLARE ... BEGIN ... END (Oracle style) | runs |

Part 2: transaction behavior. Every case starts with row 10 inserted, then
the block inserts 20 and 30 (T5 and T6: 20 twice, with a primary key).

| ID | What happens | Table after (MariaDB) | Oracle |
|---|---|---|---|
| T1 | ROLLBACK inside the block | empty | same |
| T2 | ROLLBACK after the block | empty | same |
| T3 | COMMIT inside the block | 10, 20, 30 | same |
| T4 | COMMIT after the block | 10, 20, 30 | same |
| T5 | duplicate key, no handler, then COMMIT | error 1062; 10, 20 | different, see ANON-D1 |
| T6 | duplicate key, WHEN DUP_VAL_ON_INDEX THEN NULL, then COMMIT | no error; 10, 20 | same |

- T1 to T6 were repeated with declared variables (a20 INT:=20, a30
  INT:=30). Results are identical, so declaring variables does not change
  transaction behavior. ROLLBACK undoes table changes, not procedural
  variables.
- Oracle column: from documentation (not run), except T5, which was run
  as ANON-D1.
- S1, S2: BEGIN NOT ATOMIC is MariaDB syntax, so no Oracle comparison.

Status: output matches sp-anonymous.result apart from InnoDB/charset.
The one error (1062, T5) is the statement the test expects to fail.

## Variations
| ID | Input | Oracle | MariaDB (Oracle mode) | Same? |
|---|---|---|---|---|
| ANON-D1 | 10 committed; block inserts 20 twice, no handler | ORA-00001, table has 10 (tested) | error 1062, table has 10, 20 | no, different data left behind (both raise an error) |
| ANON-D2 | 10 committed, 5 inserted but not committed; block inserts 20 twice, no handler | ORA-00001, table has 5, 10 (tested) | not run (ANON-D1 suggests 5, 10, 20) | no, expected from ANON-D1 |
| ANON-M1 | same as ANON-D1, with EXCEPTION WHEN OTHERS THEN NULL | no error, table has 10, 20 (tested) | no error, table has 10, 20 | yes |

## Gap candidates (ranked by migration impact)
### ANON-G1: unhandled error leaves the block's earlier work in place (ANON-D1, ANON-D2), high impact, known
- Oracle treats the whole anonymous block as one statement: if an error
  leaves the block unhandled, everything the block did is rolled back.
  The Oracle run confirms it (ORA-06512 points at the second insert,
  and the first insert of 20 is gone).
- The rollback is block-level only: in ANON-D2 the uncommitted row 5
  inserted before the block was kept by Oracle (tested).
- MariaDB only undoes the failing statement. The earlier insert stays in
  the open transaction.
- Both sides raise an error, so the difference is in the data left behind,
  and a client that only checks "did it fail" will not notice.
- Impact: Oracle code that relies on this will leave partial data.
  Migrated code needs explicit ROLLBACK or a handler.
- Known: raised on the MariaDB developers' mailing list in April 2018
  ("sql_mode=oracle : Rollback on error"). The thread describes Oracle as
  rolling back the whole transaction, which is broader than what ANON-D2
  shows. Outcome of the discussion not seen.

## Low-impact differences and matches
- Anonymous blocks start no transaction of their own in either database.
  COMMIT/ROLLBACK inside a block act on the session transaction. This is
  a match (Oracle side from documentation), not a gap. In ORACLE mode
  BEGIN starts a block, not a transaction; START TRANSACTION is used
  instead (MDEV-10655).
- When the error is handled inside the block, both keep the earlier insert
  (ANON-M1, tested on both).

## Jira
- MDEV-10655 (anonymous blocks): the feature this test covers.
- ANON-G1: discussed on the developers' mailing list in 2018 (see above);
  no Jira ticket found in a quick search.

## Observations about the method
- DELIMITER is a mariadb client command; SQL*Plus needs "/" instead.
  The two scripts are not interchangeable.
- Oracle mode accepts plain BEGIN/DECLARE blocks; NOT ATOMIC is needed
  only outside Oracle mode.
- Check AUTOCOMMIT before any transaction test. With 1, a later ROLLBACK
  cannot undo anything.
- Each variation starts with COMMIT of a known row (10) for a clean start.

## Limits
MariaDB 12.3.3 only. Not tested: ANON-D2 on MariaDB, the same error inside
a stored procedure (the 2018 thread suggests the same behavior), nested
blocks with the handler in the outer block, PRAGMA AUTONOMOUS_TRANSACTION.
SQLCODE, SQLERRM and RAISE_APPLICATION_ERROR are not covered here.