# Test: func_to_date

## Source
- Original: mysql-test/suite/compat/oracle/t/func_to_date.test
  (MariaDB/server, branch: main; file last changed in commit 0350ad8,
  MDEV-30041 "don't set utf8_is_utf8mb3 by default in the old-mode")
- Baseline script: func_to_date.sql (converted; SET sql_mode='' added at
  the top because the original runs in plain mode until it sets ORACLE;
  SET NAMES utf8mb4)
- Variations: run interactively in both clients (statements and results
  are in the Variations table below)

## Environment
- MariaDB 12.3.3 (container mariadb-oracle-mode-12), database sql_practice;
  server global sql_mode contains ORACLE
- Oracle AI Database 26ai Free 23.26.3
- TO_DATE does not exist on 11.8.9 (ERROR 1305); added in 12.3 (MDEV-19683)

## What the test checks
TO_DATE(text, format): converts text to a date using a format pattern.
Covers all format elements, odd inputs, error handling,
DEFAULT ... ON CONVERSION ERROR, NLS_DATE_LANGUAGE and recent bug fixes.

## Baseline result
Matches the .result. Differences: InnoDB instead of MyISAM (environment).
SET NAMES utf8 means utf8mb3 on this server, which broke four COLLATE
statements and showed utf8mb3 in SHOW CREATE VIEW; fixed with utf8mb4 and
rerun clean. The test freezes the clock at 2004-11-09, so missing date
parts are filled with that date in the baseline.

## Variations
| ID | Input | Oracle 26ai | MariaDB 12.3.3 | Same? |
|---|---|---|---|---|
| D1 | TO_DATE('14:30:25','HH24:MI:SS') | 2026-11-01 14:30:25 | today's date at the time of the run, 14:30:25 | no, silent |
| D2 | TO_DATE('Oct','MON') | 2026-10-01 | month Oct, day of the current date (baseline: 2004-10-09) | no, silent |
| D3 | TO_DATE('2025-02-30','YYYY-MM-DD') | ORA-01839 | NULL plus warning 1411 | no, silent |
| S1 | TO_DATE('26-OCT-25') (one argument) | 2025-10-26 | ERROR 1064 | no, gap (known) |

## Gap candidates
- G1 (silent, high impact): missing date parts. Oracle fills a missing
  year or month with the current one and a missing day with 1; MariaDB
  takes today's date. The test comments say "Uses current day", so it
  looks deliberate, but it differs from Oracle (D1, D2 tested).
- G2 (silent, high impact): impossible dates give NULL plus warning 1411
  in MariaDB, also in sql_mode=ORACLE, and an error (ORA-01839) in Oracle.
  Only the impossible-date case was tested on Oracle. Oracle code that
  relies on the error, for example in an exception handler, silently gets
  NULL. Strict mode does not change it: with STRICT_ALL_TABLES added to
  the ORACLE sql_mode the result is still NULL plus a warning (tested).
- G3 (syntax, known): one-argument TO_DATE is accepted by Oracle and
  rejected by MariaDB; the test expects this error, so it is a known
  limitation.

## Observations
- Bad pattern or syntax gives a loud error (3047 or 1064); bad data gives
  NULL plus warning 1411.
- The test's own "Different results compared to Oracle" section lists
  differences already known to the developers (for example RR with
  4-digit years gives NULL). They are known, not new findings.
- FF (fractional seconds) is accepted by MariaDB; MariaDB developers note
  in the patch review that Oracle's TO_DATE returns an error for it
  (documented, not tested here).

## Jira
Searched TO_DATE tickets created since 30 Oct 2025 (81 results).
- G3: related to MDEV-38514 (single-argument TO_DATE); see also MDEV-38515
  (single NULL argument, Closed as Won't Fix). Status of MDEV-38514 not
  checked.
- G1, G2: no ticket found.
- Other TO_DATE tickets seen, not about these gaps: MDEV-38774 (TO_CHAR to
  TO_DATE round trip fails for some languages, Open), MDEV-39229 (crash
  with some lc_time_names locales, Open), MDEV-39271 (crash, fixed in
  12.3.2; this server is 12.3.3).

## Method notes
- The session's frozen clock and +03:00 time zone from the test file leak
  into later queries; use a fresh client for variations.

## Limits
MariaDB 12.3.3 only (TO_DATE does not exist on 11.8.9). Not tested: FF on Oracle.