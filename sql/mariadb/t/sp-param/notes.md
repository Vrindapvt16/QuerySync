# sp-param (Parts 1-2: MDEV-10596, MDEV-13919)

Status: baseline done and matching the .result. Variations not started. No confirmed gaps.
Not yet written up: Part 3 (MDEV-34316, NOCOPY) and Part 4 (MDEV-35229, NOCOPY as a name).

## Source
- Test: mysql-test/suite/compat/oracle/t/sp-param.test
- Result: mysql-test/suite/compat/oracle/r/sp-param.result
- Include: sp-param.inc (expanded by hand for 8 types), include/test_db_charset_latin1.inc and test_db_charset_restore.inc (replaced, see below)
- Branch / commit: TODO (fill in)
- MDEV refs in scope: MDEV-10596, MDEV-13919

## Environment
- MariaDB 11.8.9, container mariadb-oracle-mode, sql_mode ORACLE (strict blocks use ORACLE,STRICT_TRANS_TABLES)
- Runnable file: sp-param.sql, run with SOURCE in database sp_param_test (created as latin1, like the original test database)
- Client connection was utf8mb4 (utf8mb4_uca1400_ai_ci)

## What the test checks
- MDEV-10596: routine parameters and RETURN can use CHAR, NCHAR, BINARY, VARCHAR, VARCHAR2, NVARCHAR, VARBINARY, RAW without a length.
- MDEV-13919: for a VARCHAR parameter without a length, the usable length comes from the variable passed in. Too long a value gives error 1406 (strict) or truncation plus warning 1265 (non-strict).

## Baseline result
### Part 1 (MDEV-10596)
All 8 match the .result. Same pattern for function return type, LENGTH() result and the CREATE TABLE ... AS SELECT column.

| Type | Return type / column | Character set (latin1 database) | Test length | Same? |
|---|---|---|---|---|
| CHAR | varchar(2000) | latin1 | 2000 | yes |
| NCHAR | varchar(2000) | utf8mb3 | 2000 | yes |
| BINARY | varbinary(2000) | none | 2000 | yes |
| VARCHAR | varchar(4000) | latin1 | 4000 | yes |
| VARCHAR2 | varchar(4000) | latin1 | 4000 | yes |
| NVARCHAR | varchar(4000) | utf8mb3 | 4000 | yes |
| VARBINARY | varbinary(4000) | none | 4000 | yes |
| RAW | varbinary(4000) | none | 4000 | yes |

- Default maximum without a length: 2000 for CHAR/NCHAR/BINARY, 4000 for the others.
- Not a finding: the SHOW CREATE FUNCTION columns character_set_client / collation_connection show utf8mb4 here and latin1 in the .result. That is the client connection.
- Correction to an earlier table: CHAR, VARCHAR and VARCHAR2 showed utf8mb4 when run in sql_practice. In the latin1 database they give latin1. NCHAR and NVARCHAR gave utf8mb3 in both.

### Part 2 (MDEV-13919)
Strict mode, INOUT procedure p1(pinout INOUT varchar, pin IN varchar):

| Case (receiving variable, value length) | .result | Observed | Same? |
|---|---|---|---|
| @w session variable, 10 | ok | ok | yes |
| varchar(10), 10 | ok | ok | yes |
| varchar(5), 10 | 1406 on pinout | 1406 on pinout | yes |
| varchar(20), starts as 'aaa', 10 | ok | ok | yes |
| varchar(8), 10 | 1406 on pinout | 1406 on pinout | yes |
| varchar(6000), 6000 | 6000 | 6000 | yes |
| varchar(4000) receiver, 6000 | 1406 on pinout | 1406 on pinout | yes |
| varchar(60000) receiver, 40000 | 40000 | 40000 | yes |
| text(80000), 80000 | 1406 on pin | 1406 on pin | yes |
| text(80000), 60000 | 60000 | 60000 | yes |

Non-strict mode:

| Case | .result | Observed | Same? |
|---|---|---|---|
| procedure p2(10) into varchar(10) | 10 | 10 | yes |
| procedure p2(11) into varchar(10) | 10 + warning 1265 | 10 + 1 warning | yes |
| function LPAD to 65535 | 65532 + warning 1265 | 65532 + 1 warning | yes |
| function LPAD to 65536 | 65532 + warning 1265 | 65532 + 1 warning | yes |

Strict mode, character-set blocks (last length that works; the next one gives 1406 on pin):

| Block | Formal param charset | Actual variable charset | Last OK length | Same? |
|---|---|---|---|---|
| procedure | utf8mb3 | latin1 | 21844 | yes |
| procedure | utf8mb3 | utf8mb3 | 21844 | yes |
| function | latin1 | latin1 | 65532 | yes |
| function | utf8mb3 | utf8mb3 | 21844 | yes |
| function | utf8mb3 | latin1 | 21844 | yes |
| function | latin1 | utf8mb3 | 65532 | yes |

- Observed: the limit follows the formal parameter's character set, not the actual variable's.
- Inference (not tested separately): 21844 x 3 bytes = 65532, so the limit looks like a byte limit of about 65532 per parameter.

## Variations
Not started. Candidate ideas, all untested:

| ID | Input | Oracle | MariaDB | Same? |
|---|---|---|---|---|
| SPP-V1 | 2001 chars into a CHAR-parameter function, 4001 into a VARCHAR one | expectation (documentation, verify): no 2000/4000 cap, size comes from the caller, up to 32767 bytes | not run | - |
| SPP-V2 | same as V1 in non-strict mode: truncation or error? | not run | not run | - |

## Gap candidates (ranked)
- None confirmed.
- Hypothesis only: MariaDB's 2000/4000 default maximum may differ from Oracle taking the caller's size (SPP-V1). If a value is cut off silently in non-strict mode, that would be a silent difference. Do not call it a gap before it is run.

## Low-impact differences
- Character set columns in SHOW CREATE FUNCTION depend on the client connection, not on the feature.

## Observations about the method
- Include files matter. test_db_charset_latin1.inc makes the test database latin1. In a utf8mb4 database (sql_practice) the non-strict function test returned 16383 instead of 65532. That was a setup difference, not a finding.
- In the interactive client, SOURCE continued after the expected 1406 errors. They do not stop the script there.
- Expected-error lines are comments in sp-param.sql, so each ERROR in the output must be checked against its "expected error" comment.
- The warning text for the "1 warning" lines is not shown in the terminal. Use SHOW WARNINGS if the text matters; it is taken from the .result here.

## Next steps
- Fill in branch/commit.
- Run SPP-V1 and SPP-V2 (one hour time-box for the file overall).
- Write up Parts 3-4 (NOCOPY).
- Check Oracle only for the claim in SPP-V1, if the variation shows a difference.