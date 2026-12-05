#!/bin/sh
# Runs every topic in sql/mariadb/t on this MariaDB server and saves the output.
# Run it inside a MariaDB container, from the repository folder:
#   docker exec mariadb-oracle-mode    sh /scripts/run_all.sh
#   docker exec mariadb-oracle-mode-12 sh /scripts/run_all.sh
# Output: sql/mariadb/results/<version>/<topic>__<file>.txt and summary.txt
# Uses the root password the container already has (MARIADB_ROOT_PASSWORD).

cd /scripts || exit 1

m() { mariadb -uroot -p"$MARIADB_ROOT_PASSWORD" "$@"; }

V=$(m -N -e "SELECT VERSION()" | cut -d- -f1)
[ -n "$V" ] || { echo "Cannot connect to MariaDB"; exit 1; }
OUT=/scripts/results/$V
mkdir -p "$OUT"
m -e "CREATE DATABASE IF NOT EXISTS sql_practice"

SUMMARY=$OUT/summary.txt
echo "MariaDB $V, run $(date -u '+%Y-%m-%d %H:%M') UTC" > "$SUMMARY"
echo "Errors are counted per file. Many are expected: see each topic's notes.md." >> "$SUMMARY"
echo >> "$SUMMARY"

run() {
  f=t/$1/$2
  [ -f "$f" ] || return 0
  name=$1__${2%.sql}.txt
  m sql_practice --force --table --show-warnings --unbuffered -vv < "$f" > "$OUT/$name" 2>&1
  printf '%-14s %-24s %3s errors\n' "$1" "$2" "$(grep -c '^ERROR' "$OUT/$name")" >> "$SUMMARY"
}

for t in type_number type_varchar2 type_date variables func_to_date sp-anonymous sp-param; do
  run "$t" "$t.sql"
  run "$t" variations.sql
done
for f in setup_employees.sql emp_pkg_v1.sql emp_pkg_state.sql emp_pkg_state_test.sql spec_variables.sql pkg_demo.sql; do
  run packages "$f"
done

cat "$SUMMARY"
echo "Output saved in sql/mariadb/results/$V/"
