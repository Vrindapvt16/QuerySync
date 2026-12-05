# Candidate topics (from the original plan)

Planned order of investigations and the MariaDB test each one would start from
(mysql-test/suite/compat/oracle/t/). Topics 1, 2, 4, 5 and 6 are done (see FINDINGS.md).

| Order | Investigation | MariaDB reference |
|---|---|---|
| 1 | NUMBER and VARCHAR2 | type_number, type_varchar2 (done) |
| 2 | DATE and date operations | type_date, func_to_date (done) |
| 3 | Sequences | sequence.test |
| 4 | Variables and declarations | variables.test (done) |
| 5 | Anonymous PL/SQL blocks | sp-anonymous.test (done) |
| 6 | Procedure parameters | sp-param.test (done) |
| 7 | Stored procedures | sp-code.test |
| 8 | Cursors | sp-cursor.test |
| 9 | Exceptions | exception.test |
| 10 | Triggers | trigger.test |

Packages was added later as our own topic (sql/mariadb/t/packages).
