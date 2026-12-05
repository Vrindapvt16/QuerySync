# Findings: MariaDB sql_mode=ORACLE vs Oracle Database

Seven topics from MariaDB's `compat/oracle` tests, plus one topic of our own (packages), each run on MariaDB and compared with
Oracle AI Database 26ai Free 23.26.3, plus variations of our own. MariaDB 11.8.9 for
type_number, type_varchar2, type_date and variables; 12.3.3 for func_to_date, sp-anonymous
and sp-param (TO_DATE does not exist before 12.3); packages on 11.8.9. Newer builds were not retested.

Running every topic on both versions with `sql/mariadb/run_all.sh` (saved output in `sql/mariadb/results/`) gives the same error count for every file on 11.8.9 and 12.3.3, except func_to_date: 264 against 57 errors in the baseline and 4 against 1 in the variations, because `TO_DATE` only exists from 12.3.

**How to read:** *Confirmed* = seen in a run. *Per documentation* / *not tested* = not run.
**silent** = no error is raised (at most a warning). *Known* = a MariaDB ticket or mailing-list
thread exists. Jira checks were quick keyword searches, so "no ticket found" is not proof that
none exists.

## Most interesting findings

### 1. Wrong results or lost data, without an error
- **A local variable named like a column wins inside a query.** `WHERE salary = 999` matched 2 rows
  where Oracle matches 0 (Oracle per documentation). No ticket found.
- **TO_DATE:** missing date parts default to today's date, where Oracle uses the 1st of the month.
  An impossible date such as `2025-02-30` gives NULL plus a warning, even with `STRICT_ALL_TABLES`;
  Oracle raises ORA-01839. No ticket found.
- **Routine arguments are cut at 2000 (CHAR) or 4000 (VARCHAR) characters, with only warning 1265,**
  where Oracle keeps them (tested on Oracle for the block form). In strict mode, copying a too-long
  value back into a variable raises an error (1406), but passing it in only warns.
- **`''` stays an empty string,** where Oracle makes it NULL (tested on Oracle). A separate
  `EMPTY_STRING_IS_NULL` flag exists; `sql_mode=ORACLE` does not include it.
- **Plain `NUMBER` is `DOUBLE`:** a 23-digit value keeps about 17 digits (Oracle keeps all 23,
  tested). Intentional, but a migration risk for money and ID columns.
- **`DATE - DATE` returns 81 instead of 11 days** (Oracle per documentation). Known: MDEV-19928,
  a confirmed bug.

### 2. Oracle syntax rejected, with no ticket found
- `NUMBER(5,-2)` (negative scale) and `NUMBER(*,2)` (star precision): syntax error.
- `NVARCHAR2(n)`: unknown data type (a 2018 comment on MDEV-10343 asks for it).
- `VARCHAR2(n CHAR)` and `(n BYTE)`: syntax error (BYTE is related to MDEV-18687).
- `procedure_name.variable` to reach a shadowed outer variable: error 1109.

### 3. Oracle-side evidence that sharpens a known difference
- After an unhandled error in an anonymous block, Oracle undoes only that block: an uncommitted
  row from before the block survives (tested). MariaDB keeps the block's earlier statements. A 2018
  developers' list thread describes this as Oracle rolling back the whole transaction.

### 4. Reproduced and already tracked
Named notation `name => value` (MDEV-19915, open bug), `PLS_INTEGER` (MDEV-35989), `CONSTANT`
variables (MDEV-27505), qualified types in stored programs (MDEV-23353), one-argument TO_DATE
(MDEV-38514), NOCOPY accepted and ignored (by design, MDEV-34316).

## Contents
| Topic | MariaDB | Main result |
|---|---|---|
| type_number | 11.8.9 | NUMBER maps to DOUBLE; negative scale and `*` precision rejected |
| type_varchar2 | 11.8.9 | `''` is not NULL; CHAR/BYTE and NVARCHAR2 rejected |
| type_date | 11.8.9 | DATE becomes datetime in Oracle mode; no new gap |
| variables | 11.8.9 | local variable beats column name; `DATE - DATE` gives 81 |
| func_to_date | 12.3.3 | missing parts default to today; invalid dates give NULL |
| sp-anonymous | 12.3.3 | unhandled error leaves the block's earlier work in place |
| sp-param | 12.3.3 | named notation fails; long arguments cut at 2000/4000 |
| packages | 11.8.9 | spec variables and constants rejected; package state per session matches |



## type_number: NUMBER type mapping
MariaDB 11.8.9 (sql_mode=ORACLE) vs Oracle AI Database 26ai Free 23.26.3.
Tests how MariaDB maps Oracle's NUMBER when creating a table
(details: sql/mariadb/t/type_number/notes.md).

| Check | Oracle | MariaDB | Status |
|---|---|---|---|
| NUMBER | NUMBER | DOUBLE | Confirmed |
| NUMBER(10,2) | NUMBER(10,2) | DECIMAL(10,2) | Confirmed |
| NUMBER(10) / NUMBER(38) | accepted | DECIMAL(10,0) / DECIMAL(38,0) | Confirmed, same |
| NUMBER(39) | rejected, ORA-01727 | accepted, DECIMAL(39,0) | Confirmed, low impact |
| NUMBER(5,-2) (negative scale) | accepted, rounds to hundreds (12345 → 12300, 12350 → 12400) | ERROR 1064 syntax error | Confirmed, gap |
| NUMBER(*,2) (star precision) | accepted | ERROR 1064 syntax error | Confirmed, gap |
| SUM of 0.1 + 0.2 = 0.3 on plain NUMBER (**silent**) | exact decimal (per documentation, not run on Oracle) | false, no warning | Confirmed on MariaDB |
| 23-digit value in plain NUMBER (**silent**) | all 23 digits kept (observed) | about 17 digits kept (1.2345678901234568e22), no warning | Confirmed |

The plain NUMBER → DOUBLE mapping is intentional (it matches MariaDB's own test result),
so it is a migration risk, not a bug. It matters for money, totals and ID columns.
The two gaps are not a simple fix: DECIMAL has no negative scale, and `*` could
perhaps be treated as precision 38.

Jira: searched for both gaps, nothing found.

## type_varchar2: VARCHAR2 handling
MariaDB 11.8.9 (sql_mode=ORACLE) vs Oracle AI Database 26ai Free 23.26.3.
Tests the VARCHAR2 name, VARCHAR2(n), CAST, and the string rules around them
(details: sql/mariadb/t/type_varchar2/notes.md).

| Check | Oracle | MariaDB | Status |
|---|---|---|---|
| `varchar2` as a table name | rejected, ORA-00903 | accepted | Confirmed, low impact (column name not tested) |
| VARCHAR2(10) | accepted | varchar(10) | Confirmed |
| CAST(123 AS VARCHAR2(10)) | 123 | 123 | Confirmed, same |
| CAST(123 AS VARCHAR2) | ORA-00906 | syntax error 1064 | Confirmed, same (both reject) |
| `''` stored in a VARCHAR2 column (**silent**) | NULL (IS NULL true) | not NULL, LENGTH 0 | Confirmed, high impact |
| VARCHAR2(10 CHAR) / VARCHAR2(10 BYTE) | accepted | ERROR 1064 | Confirmed, gap |
| NVARCHAR2(10) | accepted | ERROR 4161 unknown data type | Confirmed, gap |
| 10 umlauts into VARCHAR2(10) | ORA-12899 (20 bytes > 10) | accepted (10 characters, 20 bytes) | Confirmed, MariaDB more permissive |
| VARCHAR2(5000) | ORA-00910 (default 4000-byte limit) | accepted | Confirmed, MariaDB more permissive |

The empty-string difference is the highest-impact finding: it is silent, and
sql_mode=ORACLE alone does not change it. MariaDB documents a separate flag,
EMPTY_STRING_IS_NULL, for this (documented, not tested). Length units also differ:
Oracle counts bytes by default, MariaDB counts characters, so Oracle to MariaDB is
safe and MariaDB to Oracle can fail for non-ASCII data.

Jira: G2 (BYTE) is related to MDEV-18687; G3 (NVARCHAR2) was asked about in a 2018
comment on MDEV-10343, with no separate ticket; G1 is covered by MariaDB's
EMPTY_STRING_IS_NULL flag.

## variables: assignment and PL/SQL variables
MariaDB 11.8.9 (sql_mode=ORACLE); Oracle side from documentation unless marked
(details: sql/mariadb/t/variables/notes.md).

| Check | Oracle | MariaDB | Status |
|---|---|---|---|
| `:=` to a name with no local variable (`max_sort_length := 1030`) | compile error | sets the system variable (documented MariaDB feature) | Confirmed on MariaDB |
| `DATE '2026-12-01' - DATE '2026-11-20'` (**silent**) | 11 days | 81, no error | Confirmed on MariaDB, known (MDEV-19928) |
| local variable named like a column, `WHERE salary = 999` (**silent**) | column wins, 0 rows | variable wins, 2 rows | Confirmed on MariaDB |
| `'abcdef'` into a `VARCHAR2(3)` variable | ORA-06502 | cut to 'abc', warning only | Confirmed on MariaDB |
| assignment to an IN parameter | compile error (PLS-00363) | allowed | Confirmed on MariaDB |
| `PLS_INTEGER` / `CONSTANT` variables | accepted | ERROR 4161 unknown data type | Confirmed, gap, known (MDEV-35989, MDEV-27505) |
| `procedure_name.variable` to reach a shadowed variable | works | ERROR 1109 Unknown table | Confirmed, gap |
| `'' IS NULL` (**silent**) | NULL (tested in type_varchar2) | not NULL | Confirmed |
| NUMBER variables, 0.1 + 0.2 = 0.3 | equal | not equal (NUMBER is DOUBLE) | Confirmed on MariaDB |
| `CREATE TABLE emp`, then `SELECT * FROM EMP` | works | ERROR 1146 with the Linux default lower_case_table_names=0 | Confirmed, server setting |
| NULL in `\|\|` concatenation; FOR loop variable shadowing | same as MariaDB | same | Confirmed, same |

The silent ones matter most: date subtraction returns a wrong number, and a local variable that shares
a column's name changes which rows a query returns, neither with an error. The unsupported
syntax (PLS_INTEGER, CONSTANT) at least fails loudly at CREATE time.

Jira: date subtraction is tracked (MDEV-19928 confirmed bug, MDEV-34556); PLS_INTEGER (MDEV-35989) and
CONSTANT (MDEV-27505) are tracked; no ticket found for variable-versus-column precedence.


## type_date: DATE and qualified types
MariaDB 11.8.9 (plain mode vs sql_mode=ORACLE). No Oracle run; Oracle's DATE holds
date and time (per documentation)
(details: sql/mariadb/t/type_date/notes.md).

| Check | Plain mode | Oracle mode | Status |
|---|---|---|---|
| `DATE` | date | datetime | Confirmed |
| `mariadb_schema.DATE` | date | date | Confirmed |
| `oracle_schema.DATE` | datetime | datetime | Confirmed |
| Qualified type in a stored program (return type, parameter, variable) | n/a | ERROR 1064 (the test file expects 4161) | Confirmed, known limitation (MDEV-23353) |
| ALTER datetime column to `mariadb_schema.DATE` | n/a | time of day dropped (2001-01-01 14:30:45 → 2001-01-01), Note 1265 only | Confirmed |

No new gap: the only limitation found is already known (MDEV-23353).
Qualified types exist to keep the meaning of DATE stable across sql_mode
changes, which broke replication before (MDEV-19632). The type change
drops the time of day with only a Note, so migration scripts should check warnings.

Jira: MDEV-23353 (qualified types in stored programs) is known and listed as Open;
MDEV-19632 is the replication fix that introduced qualified types.


## func_to_date: TO_DATE(text, format)
MariaDB 12.3.3 (sql_mode=ORACLE) vs Oracle AI Database 26ai Free 23.26.3.
TO_DATE exists only from 12.3 (MDEV-19683); on 11.8.9 it gives ERROR 1305
(details: sql/mariadb/t/func_to_date/notes.md).

| Check | Oracle | MariaDB | Status |
|---|---|---|---|
| `TO_DATE('14:30:25','HH24:MI:SS')` (time only, **silent**) | 1st of the current month, 14:30:25 | today's date, 14:30:25 | Confirmed |
| `TO_DATE('Oct','MON')` (month only, **silent**) | current year, Oct 1 | Oct with today's day | Confirmed |
| `TO_DATE('2025-02-30','YYYY-MM-DD')` (**silent**) | ORA-01839 | NULL plus warning 1411, also with STRICT_ALL_TABLES | Confirmed |
| `TO_DATE('26-OCT-25')` (one argument) | 2025-10-26 | ERROR 1064 | Confirmed, known limitation |
| `FF` (fractional seconds) in the format | error (per MariaDB developer review) | accepted | Not tested on Oracle |

Two silent, high-impact differences: missing date parts default to today's date instead of
the 1st of the month, and impossible dates give NULL plus a warning instead of an error, so Oracle
code relying on the error (for example in an exception handler) quietly gets NULL.

Jira: the one-argument gap relates to MDEV-38514; no ticket found for the other two
(81 TO_DATE tickets since Oct 2025 checked).

## sp-anonymous: anonymous blocks and transactions
MariaDB 12.3.3 (sql_mode=ORACLE) vs Oracle AI Database 26ai Free 23.26.3
(details: sql/mariadb/t/sp-anonymous/notes.md).

| Check | Oracle | MariaDB | Status |
|---|---|---|---|
| `DECLARE ... BEGIN ... END` anonymous block | native syntax | accepted in ORACLE mode (`BEGIN NOT ATOMIC` needed outside it) | Confirmed on MariaDB |
| ROLLBACK or COMMIT inside the block | acts on the session transaction (per documentation) | same | Confirmed on MariaDB |
| Block inserts 20 twice, no handler (10 committed before) | ORA-00001, table has 10 (whole block undone) | error 1062, table has 10, 20 | Confirmed, difference (known) |
| Same, with an uncommitted row 5 before the block | ORA-00001, table has 5, 10 (only the block undone) | not run | Confirmed on Oracle |
| Same as the first, with `EXCEPTION WHEN OTHERS THEN NULL` | no error, table has 10, 20 | no error, table has 10, 20 | Confirmed, same |

Both sides raise an error in the unhandled case, but MariaDB leaves the block's earlier
statements in the open transaction while Oracle undoes the whole block (and only the block:
an uncommitted row from before it survives). A client that only checks "did it fail" will not
notice the partial data. This was raised on the developers' mailing list in April 2018;
migrated code needs an explicit ROLLBACK or a handler.

Jira: MDEV-10655 is the anonymous-block feature; no Jira ticket found for the rollback difference.

## sp-param: routine parameters
MariaDB 12.3.3 (sql_mode=ORACLE) vs Oracle AI Database 26ai Free 23.26.3
(details: sql/mariadb/t/sp-param/notes.md).

| Check | Oracle | MariaDB | Status |
|---|---|---|---|
| 8 types without a length in parameters and RETURN (CHAR, NCHAR, BINARY, VARCHAR, VARCHAR2, NVARCHAR, VARBINARY, RAW) | length taken from the argument | fixed lengths: 2000 (CHAR, NCHAR, BINARY) and 4000 (the others) | Confirmed, matches the test result |
| Named notation `pb => 'b'` in CALL, in a block, in a function call | accepted (tested for the block form) | ERROR 1054 / 1327 / 1064 depending on the form | Confirmed, gap, known (MDEV-19915) |
| 2001-character argument to a CHAR parameter, in a block, strict mode (**silent**) | 2001 kept | cut to 2000, warning 1265 only | Confirmed |
| 4001-character argument to a VARCHAR parameter, same setup, from a VARCHAR(5000) variable (**silent**) | 4001 kept | cut to 4000, warning 1265 only | Confirmed |
| `NOCOPY` keyword | honoured as a hint | accepted and ignored (by design, MDEV-34316) | Confirmed, low impact |
| OUT NOCOPY parameter after an unhandled error | caller's variable is 1 | caller's variable stays 0 | Confirmed, low impact |
| `VARCHAR2(10)` in a parameter, `INOUT`, `IN NOCOPY` | rejected (PLS-00103, object INVALID) | accepted | Confirmed, low impact |

The silent one matters most: an argument longer than 2000 (CHAR) or 4000 (VARCHAR) is cut without an
error, while Oracle keeps it. In strict mode MariaDB raises an error when a too-long value is copied
back into a variable (1406), but only a warning when it is passed in as an argument (1265). The CHAR
cap comes from the mapping chosen in MDEV-10596; for VARCHAR, MDEV-13919 describes taking the length
from the actual argument, but a VARCHAR(5000) variable passed to a function still arrives as 4000
(procedure INOUT cases in the same topic do keep 6000; function vs procedure not separated). Named notation is a common
Oracle habit and fails in every form tested.

Jira: named notation is tracked (MDEV-19915 open bug, MDEV-35965 and MDEV-38329 feature requests);
the CHAR cap follows the MDEV-10596 mapping; NOCOPY is covered by MDEV-34316.

## packages: package spec, body and state
MariaDB 11.8.9 (sql_mode=ORACLE) vs Oracle AI Database 26ai Free 23.26.3. Our own tests, not from
a compat/oracle test file (details: sql/mariadb/t/packages/notes.md).

| Check | Oracle | MariaDB | Status |
|---|---|---|---|
| Package spec + body with one function, `%TYPE`, `NO_DATA_FOUND` handler | created; get_salary(1) = 5000, (99) = NULL | same, no code change | Confirmed, same |
| Variable in the body, state over calls | 2, then 4 in the same session; 0 after reconnecting | same | Confirmed, same |
| Variable in the spec (`g_x NUMBER;` or `g_pub NUMBER := 7;`) | accepted | ERROR 1064 syntax error (11.8.9 and 12.3.3) | Confirmed, gap |
| Constant in the spec (`c_x CONSTANT NUMBER := 7;`) | accepted | ERROR 1064 syntax error (11.8.9 and 12.3.3) | Confirmed, gap |
| `emp_pkg.g_calls` (body-only variable) read from outside | PLS-00302 component must be declared | ERROR 1109 Unknown table 'emp_pkg' | Confirmed, both reject, different error |

Oracle code with public variables or constants in the package spec does not load unchanged; the
spec is rejected with a syntax error, on 11.8.9 and 12.3.3 (spec_variables.sql). Package state itself
behaves the same.

MariaDB not tested (Oracle only): private subprograms (PLS-00302 from outside), the initialization
block, and ORA-04068 when another session replaces the package.

Jira: not checked yet for the spec gap.
