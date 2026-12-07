# QuerySync: Area 18, [Oracle Compatibility and Incremental Migration](https://mariadb.org/bachelor_hackathon_2026-09/)

QuerySync checks how well MariaDB's `sql_mode=ORACLE` runs real Oracle SQL and PL/SQL. We did two things:

1. **Topic tests.** We re-ran tests from MariaDB's own `mysql-test/suite/compat/oracle` suite, added variations of our own, and compared each result with a real Oracle database.
2. **A real migration.** We ported Oracle's HR sample schema (tables, data, triggers, procedures) to MariaDB in Oracle mode and recorded every change it needed.

Developed against MariaDB 11.8.9 and 12.3.3, compared with Oracle AI Database 26ai Free 23.26.3.

## What we found

The most important differences give a different result **without any error**:

- `''` stays an empty string in MariaDB; Oracle makes it NULL.
- Plain `NUMBER` becomes `DOUBLE`: a 23-digit value keeps about 17 digits.
- A local variable named like a column wins inside a query (`WHERE salary = 999` matched 2 rows, Oracle 0).
- `TO_DATE` fills missing date parts with today's date, and an impossible date gives NULL instead of an error.
- Routine arguments are cut to 2000 / 4000 characters with only a warning, even from a `VARCHAR(5000)` variable.

Some common Oracle syntax is rejected outright: `NUMBER(5,-2)`, `NUMBER(*,2)`, `NVARCHAR2`, `VARCHAR2(n CHAR)`, and variables or constants in a package spec.

**Our most useful lesson: a script that loads with 0 errors can still be wrong,** because MariaDB only checks stored code when it runs, not when it is created. Always run what you migrated.

The HR schema now loads with 0 errors and every row count matches Oracle, but only after changes in every file. Migrating your own Oracle scripts? Start with the [migration checklist](MIGRATION_CHECKLIST.md): every change the HR schema needed, as a table of Oracle construct, what MariaDB does, and the fix.

Full results: [FINDINGS.md](FINDINGS.md) (one table per topic) and [corpus/hr_migration_findings.md](corpus/hr_migration_findings.md) (HR migration diary with the evidence).

**How to read the results:** *Confirmed* = seen in a run. *Not tested* = documentation or reasoning only. **silent** = no error (at most a warning). Jira checks were quick keyword searches, so we write "no ticket found", never "not reported".

## Where Oracle mode falls short, and what we did not cover

`sql_mode=ORACLE` runs a lot of everyday PL/SQL unchanged, but not everything. From our runs, the gaps fall into three groups:

- **Silent differences** (the riskiest, because nothing fails): `''` is not NULL, plain `NUMBER` is `DOUBLE`, `DATE - DATE` gives 81 instead of 11 days, `TO_DATE` turns an impossible date into NULL instead of an error, and routine arguments are cut at 2000 (CHAR) or 4000 (VARCHAR) characters with only a warning.
- **Code that fails only when it runs:** `RAISE_APPLICATION_ERROR` does not exist, yet a procedure that calls it loads cleanly. The error (1305) appears the first time the call is reached.
- **Oracle syntax that is rejected:** `NUMBER(5,-2)`, `NUMBER(*,2)`, `NVARCHAR2`, `VARCHAR2(n CHAR)`, variables and constants in a package spec, and named notation `name => value` (known: MDEV-19915).

**Not covered:** exceptions, cursors, collections and performance were not tested as topics; sequences and triggers only appear inside the HR migration. We ran MariaDB 11.8.9 and 12.3.3 only, each test once, and the HR schema is our only full migration. Where the Oracle side was not run, the notes say so.

## What we migrated and why

- **Real code, not toy examples.** Oracle's HR sample schema (7 tables, 107 employees, sequences, a view, triggers and procedures) is public, well known, and uses the everyday PL/SQL a real application has. The Oracle original stays untouched; every change is made in a copy and explained in the migration diary.
- **The tests MariaDB's developers wrote.** The `compat/oracle` suite shows what MariaDB intends Oracle mode to do. Re-running it, then pushing at the edges with our own variations and checking each case on a real Oracle database, shows where the intent and Oracle's actual behaviour part ways.
- **Why MariaDB:** `sql_mode=ORACLE` is built into the server, so Oracle code can move one procedure at a time onto a database that also runs everything else, with no translation layer in between. Our results show which parts move unchanged and which need a fix first.

## The HR schema

Oracle's HR sample (version 21) models a small company: where its offices are, which departments and jobs it has, and who works where.

| Table | Rows | Holds | Points to |
|---|---|---|---|
| `regions` | 5 | world regions | |
| `countries` | 25 | countries | `regions` |
| `locations` | 23 | office addresses | `countries` |
| `departments` | 27 | departments and their manager | `locations`, `employees` (manager) |
| `jobs` | 19 | job titles and salary ranges | |
| `employees` | 107 | staff | `departments`, `jobs`, `employees` (manager) |
| `job_history` | 10 | earlier jobs of an employee | `employees`, `jobs`, `departments` |

```text
regions <- countries <- locations <- departments <-> employees -> jobs
                                                     employees -> employees   (manager)
job_history -> employees, jobs, departments
```

Besides the tables there are 3 sequences (`locations_seq`, `departments_seq`, `employees_seq`), a view that joins all six main tables (`emp_details_view`), two procedures (`secure_dml`, `add_job_history`) and a trigger that writes a `job_history` row when an employee changes job or department.

**Why it is a good test:** it has the parts that make a real migration hard: a circular foreign key (`departments.manager_id` and `employees.department_id` point at each other), a self-reference (`employees.manager_id`), a composite primary key with a `CHECK (end_date > start_date)`, data loaded in PL/SQL blocks, and stored code.

**Our design choices in the port:**
- The Oracle original is never edited. Every change is made in `sql/mariadb/human_resources_migrated/`, one at a time, and recorded in the [diary](corpus/hr_migration_findings.md).
- Keep Oracle's behaviour, not just its syntax. Example: Oracle ships the office-hours trigger disabled, so the MariaDB port does not create it.
- Change types only where the meaning would change: plain `NUMBER` keys became `NUMBER(10)`, because MariaDB would store them as floating point.
- Runs on MariaDB 11.8, so dates are loaded with `STR_TO_DATE` (`TO_DATE` only exists from 12.3). The circular foreign key is handled with `foreign_key_checks` during the load, followed by a check query.

The [migration checklist](MIGRATION_CHECKLIST.md) lists every change.

## What you need

- [Docker](https://docs.docker.com/get-docker/) with Docker Compose
- Git

Everything else runs inside the containers, so the steps are the same on any system.

## 1. Set up

```
git clone https://github.com/Vrindapvt16/QuerySync.git
cd QuerySync
```

Copy `.env.example` to `.env` and choose your own passwords (8+ characters, a capital letter and a digit).

Set the passwords **before** the first start. They are only applied when a database is created: changing `.env` later does **not** change an existing database user. To start over with new passwords, run `docker compose down -v` (this deletes all database data).

## 2. Start the databases

```
docker compose up -d
docker compose ps
```

| Container | Database | Port |
|---|---|---|
| `mariadb-oracle-mode` | MariaDB 11.8 | 3306 |
| `mariadb-oracle-mode-12` | MariaDB 12.3 | 3307 |
| `oracle-free` | Oracle Database Free (`FREEPDB1`) | 1521 |

Both MariaDB servers start with `--sql-mode=ORACLE`. The first start downloads the images and takes a few minutes.

## 3. Run a topic

Each topic is a folder in `sql/mariadb/t/<topic>/`:

- `<topic>.sql`: the original MariaDB test, made runnable with the `mariadb` client
- `variations.sql`: our own extra cases
- `notes.md`: what we ran, the results, and the source commit of the original test

The folder `sql/mariadb/` is mounted in both MariaDB containers as `/scripts`. Open a client (it asks for `MARIADB_ROOT_PASSWORD` from your `.env`):

```
docker exec -it mariadb-oracle-mode mariadb -uroot -p
```

Then run a topic:

```sql
CREATE DATABASE IF NOT EXISTS sql_practice;
USE sql_practice;
SOURCE /scripts/t/type_number/type_number.sql;
SOURCE /scripts/t/type_number/variations.sql;
```

Many cases are expected to fail; the client shows the error and goes on with the next statement. Use the server each topic was run on:

| Topic | Container | Database |
|---|---|---|
| type_number, type_varchar2, type_date, variables, packages | `mariadb-oracle-mode` (11.8) | sql_practice |
| func_to_date, sp-anonymous | `mariadb-oracle-mode-12` (12.3) | sql_practice |
| sp-param | `mariadb-oracle-mode-12` (12.3) | created by the script |

`TO_DATE` only exists from MariaDB 12.3, so func_to_date fails on 11.8. For packages, run `setup_employees.sql` first.

## Run everything at once

One command per MariaDB version runs every topic file and saves what the client printed:

```
docker exec mariadb-oracle-mode    sh /scripts/run_all.sh
docker exec mariadb-oracle-mode-12 sh /scripts/run_all.sh
```

The output goes to `sql/mariadb/results/<version>/`: one file per script (`<topic>__<file>.txt`, every statement followed by its result, errors and warnings) and a `summary.txt`. For each file it shows the number of errors, the number our own run gave on the same version (`expected`, from `sql/mariadb/results/expected_errors.txt`) and `same` or `DIFFERENT`. The last line counts the differences: **0 means your run reproduces ours.** Many errors are expected, because the tests check what MariaDB rejects; each topic's `notes.md` says which. Every run starts in an empty database, so running it twice gives the same result. On a MariaDB version we did not run, the expected column shows `-`. Comparing the two `summary.txt` files shows what changed between 11.8 and 12.3 (for example `func_to_date`, which only works from 12.3). The results of our own run are committed, so you can compare yours with them.

## 4. Run the HR migration

The Oracle originals are in `sql/oracle/human_resources/` (unchanged, with Oracle's `LICENSE.txt`). Our MariaDB versions are in `sql/mariadb/human_resources_migrated/`. In a client on `mariadb-oracle-mode`:

```sql
DROP DATABASE IF EXISTS hr;
CREATE DATABASE hr;
USE hr;
SOURCE /scripts/human_resources_migrated/hr_create.sql;
SOURCE /scripts/human_resources_migrated/hr_populate.sql;
SOURCE /scripts/human_resources_migrated/hr_code.sql;
```

All three should finish without an error. Then check the row counts. They should match Oracle: regions 5, countries 25, locations 23, departments 27, employees 107, jobs 19, job_history 10.

```sql
SELECT 'regions', COUNT(*) FROM regions UNION ALL SELECT 'countries', COUNT(*) FROM countries
UNION ALL SELECT 'locations', COUNT(*) FROM locations UNION ALL SELECT 'departments', COUNT(*) FROM departments
UNION ALL SELECT 'employees', COUNT(*) FROM employees UNION ALL SELECT 'jobs', COUNT(*) FROM jobs
UNION ALL SELECT 'job_history', COUNT(*) FROM job_history;
```

On Windows, `run.bat` runs the same three scripts and saves the errors to `logs/final/`. It reads the MariaDB root password from the variable `MYPW`, so set it first in the same Command Prompt, then give a name for the log file:

```
set MYPW=your MARIADB_ROOT_PASSWORD from .env
run.bat my_run
```

It prints the number of `ERROR` lines in `logs\final\my_run.err` (0 means the load was clean).

## Repository layout

```text
FINDINGS.md                         results, one section per topic (start here)
MIGRATION_CHECKLIST.md              every change the HR port needed: Oracle construct, MariaDB result, fix
sql/mariadb/t/<topic>/              topic tests: <topic>.sql, variations.sql, notes.md
sql/mariadb/run_all.sh              runs every topic on one server (see Run everything at once)
sql/mariadb/results/<version>/      saved output of run_all.sh for 11.8.9 and 12.3.3
sql/mariadb/human_resources_migrated/   HR schema, ported to MariaDB
sql/oracle/human_resources/         HR schema, Oracle original (Oracle's license)
sql/future_topics/                  Oracle-only notes for exceptions, sequences, triggers (MariaDB not run yet)
corpus/                             HR migration diary and sources
logs/                               error logs of each HR migration step
docker-compose.yml, .env.example    database setup
```

## How it was made

We followed the same loop for every topic: copy the upstream test, make it runnable in the `mariadb` client, run it, compare with the `.result` file and with Oracle, then add variations around the edges. For the HR schema we changed one thing at a time, saved the errors of each run in `logs/`, and committed each step. Anything we did not run is labelled as not tested.

## Team

QuerySync, Area 18: Bereket Gebrehiwot, Nutsa Bobokhidze, Vrinda Kamboj.

## License

Our work is released under the [MIT License](LICENSE). The Oracle HR sample schema in `sql/oracle/human_resources/` is Oracle's and keeps its own license (`LICENSE.txt` in that folder).

## Stopping


```
docker compose down      # stops the containers, keeps the data
docker compose down -v   # also deletes all database data
```
