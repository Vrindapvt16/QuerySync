# sp-param (MDEV-10596, MDEV-13919, MDEV-34316, MDEV-35229)

Status: baseline done for all four parts and matching the .result. Variations run on MariaDB and the key claims checked in Oracle. Gaps: SPP-G1 (named notation, confirmed, known), SPP-G2 (argument truncation, confirmed for CHAR and VARCHAR; the CHAR cap is a deliberate mapping), SPP-G3 (NOCOPY ignored, by design, low impact).

## Source
- Test: mysql-test/suite/compat/oracle/t/sp-param.test
  (MariaDB/server, branch: main; file last changed in commit 0350ad8,
  MDEV-30041 "don't set utf8_is_utf8mb3 by default in the old-mode")
- Result: mysql-test/suite/compat/oracle/r/sp-param.result
- Include: sp-param.inc (expanded by hand for 8 types), include/test_db_charset_latin1.inc and test_db_charset_restore.inc (replaced by a latin1 database), include/keyword_non_reserved.inc (not available, reconstructed from the .result)
- MDEV refs: MDEV-10596, MDEV-13919, MDEV-34316, MDEV-35229

## Environment
- MariaDB 12.3.3, container mariadb-oracle-mode-12, sql_mode ORACLE (strict blocks use ORACLE,STRICT_TRANS_TABLES). Baseline and variations both ran here.
- Runnable file: sp-param.sql, run with SOURCE in database sp_param_test (created as latin1, like the original test database)
- Client connection was utf8mb4 (utf8mb4_uca1400_ai_ci)
- Oracle checks: container oracle-free (Oracle AI Database 26ai Free 23.26.3, FREEPDB1), SQL*Plus (the Oracle check script is not kept in the repo)

## What the test checks
- MDEV-10596: routine parameters and RETURN can use CHAR, NCHAR, BINARY, VARCHAR, VARCHAR2, NVARCHAR, VARBINARY, RAW without a length.
- MDEV-13919: for a VARCHAR parameter without a length, the usable length comes from the variable passed in. Too long a value gives error 1406 (strict) or truncation plus warning 1265 (non-strict).
- MDEV-34316: Oracle mode accepts the NOCOPY keyword in parameter lists and ignores it. Plain mode does not.
- MDEV-35229: NOCOPY can still be used as an ordinary name in Oracle mode.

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

### Part 3 (MDEV-34316, NOCOPY keyword)
| Case | .result | Observed | Same? |
|---|---|---|---|
| Oracle mode: function with IN, OUT, IN OUT, INOUT, each with and without NOCOPY | created, no error | created, no error | yes |
| Oracle mode: procedure with the same 8 forms | created, no error | created, no error | yes |
| Plain mode (sql_mode=''): 6 statements with IN / OUT / INOUT NOCOPY | error 4161, Unknown data type | error 4161, Unknown data type ('p_in', 'p_out', 'p_inout') | yes |

- Inference from the error text: in plain mode NOCOPY is read as the parameter name, so the next word (p_in) is taken as the type. The keyword is not rejected as such, it is just not recognized.
- Limit of the test: it only creates and drops the routines. It never calls them, so "ignored" here means "accepted", not "has no effect on behavior". Variation SPP-C1 covers this.
- NOCOPY is also accepted after plain IN. Oracle only allows NOCOPY after OUT or IN OUT (documentation, to verify). See SPP-P3.

### Part 4 (MDEV-35229, NOCOPY as a name)
- The include file was not available, so these statements were rebuilt from the .result. "Matches" means matches the .result. The rebuilt statements are not the original.
- Worked without error in Oracle mode: table name, column name, table alias and column alias, trigger name, prepared statement name, function name, procedure name, parameter name, NOCOPY used as the mode word after a parameter named nocopy, local variable and label in an anonymous block. All results match the .result.
- Note 1585 ("same name as a native function") appears on CREATE FUNCTION nocopy and on SELECT nocopy(1). The .result shows it too, and the test comment itself calls it erroneous. Known quirk, not our finding. The warning text is taken from the .result, the terminal only showed "1 warning".

## Variations
MariaDB run in one pass (variations.sql). Oracle column: "tested" = run in the Oracle container; "documentation" = not tested.

| ID | Input | Oracle | MariaDB | Same? |
|---|---|---|---|---|
| SPP-S1 | parameter DEFAULT 'x' and q := 5, call with 0, 1, 2 arguments | accepts (documentation) | works: (x,5), (abc,5), (abc,7) | yes |
| SPP-S2 | named notation in CALL: ps2(pb => 'b', pa => 'a') | tested: accepts, prints pa=a pb=b | error 1054, Unknown column 'pb' | no |
| SPP-S2b | named notation inside a block | tested (same call): accepts | error 1327, Undeclared variable: pb | no |
| SPP-S2c | named notation in a function call in SELECT | accepts (documentation) | error 1064, syntax error near '=>' | no |
| SPP-S3 | function with an OUT parameter, called from a block | allowed from PL/SQL (documentation) | works: r = 2, o = 2 | yes |
| SPP-D1 | CHAR parameter, 2001 chars, SELECT form, non-strict and strict | not compared (SQL context, see D1b) | 2000 + warning 1265 in both modes | not compared |
| SPP-D1b | same, local variable inside a block, strict | tested: length 2001 | 2000 + warning 1265 | no |
| SPP-D2 | VARCHAR parameter, 4001 chars, SELECT form, both modes | not compared (SQL context, see D2b) | 4000 + warning 1265 in both modes | not compared |
| SPP-D2b | same, argument from a VARCHAR(5000) variable inside a block, strict | tested: length 4001 | 4000 + warning 1265 (rerun 2026-12-04, variable declared VARCHAR(5000)) | no |
| SPP-D3 | value of an OUT parameter at entry | NULL (expectation) | NULL; caller's variable is 1 after the call | yes |
| SPP-D4 | OUT parameter after an unhandled error | tested: v stays 0 | v stays 0 | yes |
| SPP-D4b | same with OUT NOCOPY | tested: v = 1 | v stays 0 (NOCOPY ignored) | no |
| SPP-P1 | VARCHAR2(10) with a size in a parameter | tested: rejected, PLS-00103, object INVALID | accepted | no |
| SPP-P2 | INOUT instead of IN OUT | tested: rejected, PLS-00103, object INVALID | accepted | no |
| SPP-P3 | IN NOCOPY | tested: rejected, PLS-00103, object INVALID | accepted | no |
| SPP-C1 | OUT NOCOPY parameter returns its value | returns value (documentation) | 42 | yes |

Notes:
- The same unsupported feature (S2, S2b, S2c) shows three different errors depending on the call form. The error code alone does not classify a case.
- The first run of P1 to P3 had no DELIMITER, so the client cut the statements. That was a script mistake. The results above are from the fixed run.
- Oracle stores a procedure with compile errors as an INVALID object ("created with compilation errors"). Rejected here means PLS-00103 plus status INVALID.
- Pattern across the baseline and these runs (inference, limited cases): strict mode raises 1406 when a value is assigned to a variable that is too small, including the copy-back of an INOUT parameter. It only warns (1265) when an argument is passed into a parameter that is too small.

## Gap candidates (ranked by expected migration impact)
1. SPP-G1, named notation (S2, S2b, S2c), known. Syntax gap, MariaDB fails in all three forms tested. Oracle accepts `=>` (tested for the CALL-style block form). Common in Oracle code. High impact. Already tracked (see Jira).
2. SPP-G2, argument truncation (D1b, D2b). MariaDB cuts an argument to 2000 (CHAR) or 4000 (VARCHAR) characters with only warning 1265, also in strict mode, no error. Oracle keeps 2001 for CHAR inside a block (tested). For VARCHAR, MariaDB gives 4000 and Oracle 4001 in the same block form (D2b, tested). Data is lost without an error. High impact. The CHAR cap comes from the mapping chosen in MDEV-10596 (PL/SQL itself allows up to 32k, per MDEV-13919). For VARCHAR, MDEV-13919 describes the length being taken from the actual argument. D2b passes a variable declared VARCHAR(5000) and still gets 4000 (rerun on 12.3.3, 2026-12-04), so the cut does not come from the caller's declaration; it comes from the parameter's 4000 default. The Part 2 procedure cases (INOUT, varchar(6000)) do keep 6000. Not tested: whether the difference depends on function vs procedure or IN vs INOUT.
3. SPP-G3, NOCOPY is ignored (D4b), by design (MDEV-34316). After an unhandled error Oracle with NOCOPY leaves the caller's variable at 1 (tested), MariaDB leaves it at 0. A real behavioral difference, but Oracle's documentation does not guarantee this behavior, so code should not depend on it. Low impact.

## Low-impact differences
- Character set columns in SHOW CREATE FUNCTION depend on the client connection, not on the feature.
- SPP-P1 to P3 (confirmed in Oracle): MariaDB accepts parameter forms Oracle rejects (size in a parameter type, INOUT, IN NOCOPY). Low impact for migration, but MariaDB cannot be used to check that code is valid Oracle.

## Jira
- G1: MDEV-19915 (Bug, Open: calling a procedure with "=>" in ORACLE mode gives the same error 1054 as S2), MDEV-35965 (Oracle: named and mixed notations for routine call parameters) and MDEV-38329 (named parameters in CALL, general request). Status of the last two not checked.
- G2: the 2000/4000 mapping is defined in MDEV-10596; on the developers' list in 2017 the reporter said Oracle does not work this way. MDEV-13919 (closed) describes inheriting the length from the argument. No separate ticket for the truncation seen.
- G3: MDEV-34316 (NOCOPY accepted and ignored in Oracle mode).

## Observations about the method
- Include files matter. test_db_charset_latin1.inc makes the test database latin1. In a utf8mb4 database (sql_practice) the non-strict function test returned 16383 instead of 65532. That was a setup difference, not a finding.
- In the interactive client, SOURCE continued after the expected errors. They do not stop the script there.
- Expected-error lines are comments in sp-param.sql, so each ERROR in the output must be checked against its "expected error" comment.
- A rebuilt include file (Part 4) gives a weaker baseline: it proves the .result, not the original test.
- Inside blocks, SELECT is how MariaDB shows values. Oracle needs DBMS_OUTPUT.PUT_LINE, so some variations needed a small rewrite for the Oracle run (SIGNAL became RAISE_APPLICATION_ERROR).
- SQL context and PL/SQL context are different in Oracle (a function called from SELECT has size limits on what it returns). Compare Oracle against the block form, not the SELECT form.
- A multi-statement routine needs DELIMITER even for one-liners. A missing DELIMITER gives 1064 errors that look like findings but are not.
- Document which container and version each run used. Two MariaDB containers exist, and the notes must say which one produced a result.

## Limits
All runs on MariaDB 12.3.3. Part 4 uses a rebuilt include file. Oracle cells marked "documentation" were not run.