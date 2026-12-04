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
| SUM of 0.1 + 0.2 = 0.3 on plain NUMBER (**silent**) | true (exact decimal, per documentation) | false, no warning | Confirmed on MariaDB |
| 23-digit value in plain NUMBER (**silent**) | up to 38 digits kept (per documentation) | about 17 digits kept (1.2345678901234568e22), no warning | Confirmed on MariaDB |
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