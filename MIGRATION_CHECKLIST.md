# Oracle to MariaDB migration checklist

What we had to change to move Oracle's HR sample schema (tables, data, triggers, procedures) to
MariaDB 11.8.9 with `sql_mode=ORACLE`. Each row is one thing to look for in your own Oracle scripts.
Every row was seen in a run unless it says *not tested*. **silent** = no error, so you will only
find it by checking. The full story and evidence for each row is in
[corpus/hr_migration_findings.md](corpus/hr_migration_findings.md) (F = finding number there).

## Before you start

1. Load each script with `--force`, so one error does not hide the rest, and save the errors to a log.
2. Fix the first real error, rerun, and count again. Many errors are cascades from an earlier one.
3. **0 errors is not the end.** MariaDB only checks stored code when it runs. Call every procedure
   and fire every trigger at least once.
4. Check the result: `SHOW CREATE TABLE`, row counts against Oracle, a test update.

## 1. Script and client commands

| Oracle | What MariaDB does | Fix | F |
|---|---|---|---|
| SQL*Plus lines: `rem`, `Prompt`, `SET ...`, `SET VERIFY OFF` | error 1064; the line is glued to the next statement, so that one fails too | `rem` becomes `--`; delete `Prompt` and `SET` lines | 1, 16 |
| `ALTER SESSION SET NLS_LANGUAGE=...` | removed together with the SQL*Plus lines (*not tested* on its own) | delete | 16 |
| PL/SQL blocks ended by `/` | the client cuts each block at its first `;` | put `DELIMITER /` before the blocks and `DELIMITER ;` after | 11 |
| Installer: `ACCEPT`, `SPOOL`, `&variables`, `CREATE USER ... QUOTA`, `all_users` | SQL*Plus and Oracle administration, no equivalent | not ported; a short script drops and recreates the database and runs the files in order | Part 1 |

## 2. Tables, constraints and indexes

| Oracle | What MariaDB does | Fix | F |
|---|---|---|---|
| Named NOT NULL: `CONSTRAINT x_nn NOT NULL` | error 1064 | plain `NOT NULL` | 2 |
| `ORGANIZATION INDEX` | error 1064 | remove | 3 |
| `NUMBER` without a size | becomes `DOUBLE` (floating point), **silent** | give a size, e.g. `NUMBER(10)` | 10 |
| `NUMBER(p,s)`, `VARCHAR2(n)`, `DATE` | `decimal(p,s)`, `varchar(n)`, `datetime` | none needed (DATE keeps a time part in both) | 10 |
| `CREATE UNIQUE INDEX x` then `ADD CONSTRAINT x PRIMARY KEY` | two identical indexes, **silent** | drop the `CREATE UNIQUE INDEX` line | 9 |
| One `ALTER TABLE ... ADD (pk, fk, fk, fk)` | if one clause fails, none is applied: the table is left with no keys, **silent** after the first error | one `ALTER TABLE` per constraint | 6 |
| Self-referencing FK without a column: `REFERENCES employees` | error 150 in the script (cause not found) | name the column: `REFERENCES employees (employee_id)` | 7 |
| Error 150 "incorrectly formed" | can also mean the referenced table was never created | look for an earlier failed `CREATE TABLE` | 8 |
| View `WITH READ ONLY` | error 1064 | remove; the view becomes updatable (idea, *not tested*: grant only `SELECT`) | 4 |
| `COMMENT ON TABLE` / `COMMENT ON COLUMN` | error 1064 | removed, documentation lost (idea, *not tested*: `COMMENT` clause in `CREATE TABLE`) | 5 |

## 3. Loading data

| Oracle | What MariaDB does | Fix | F |
|---|---|---|---|
| `TO_DATE('17-06-2013', 'dd-MM-yyyy')` | 11.8: function does not exist (1305). It exists from 12.3 | `STR_TO_DATE('17-06-2013', '%d-%m-%Y')`, or MariaDB 12.3+ | 12 |
| `ALTER TABLE ... DISABLE / ENABLE CONSTRAINT` during the load | removed | `SET foreign_key_checks=0;` ... `=1;`. Unlike Oracle's ENABLE, this does not recheck the rows, so run a check query yourself | 14 |
| An error inside a `BEGIN ... END` insert block | nothing from that block was loaded (whether earlier rows in the block are undone is *not tested*) | fix the error; check the row counts | 13 |

## 4. Procedures and triggers

| Oracle | What MariaDB does | Fix | F |
|---|---|---|---|
| `RAISE_APPLICATION_ERROR(-20205, 'msg')` | loads fine, then fails **at run time** with error 1305 (procedure does not exist) | `SIGNAL SQLSTATE '45000' SET MYSQL_ERRNO = 20205, MESSAGE_TEXT = 'msg'` | 19 |
| Statement trigger (no `FOR EACH ROW`) on `INSERT OR UPDATE OR DELETE` | error 1064: only row triggers, one event each | one `FOR EACH ROW` trigger per event, each with its own name (runs per row, not per statement) | 17 |
| `ALTER TRIGGER x DISABLE` | error 1064, triggers cannot be disabled | if Oracle keeps it disabled, do not create it in MariaDB | 18 |
| `TO_CHAR(SYSDATE, 'DY') IN ('SAT','SUN')` | returns `Sat`, not `SAT`; matches only because the collation ignores case | `UPPER(TO_CHAR(SYSDATE, 'DY'))` | 19 |

## Works unchanged

`CREATE SEQUENCE ... NOCACHE NOCYCLE`, `CHECK` constraints, composite primary keys, circular foreign
keys (once both tables exist), comma joins in a view, `CREATE OR REPLACE PROCEDURE ... IS`, `%type`
parameters, `:old` and `sysdate` in triggers, `TO_CHAR(SYSDATE, 'HH24:MI')`, and
`AFTER UPDATE OF col1, col2` (fires only for those columns).

For language-level differences found outside the HR schema (empty string vs NULL, variable vs column
names, argument truncation, package specs), see [FINDINGS.md](FINDINGS.md).
