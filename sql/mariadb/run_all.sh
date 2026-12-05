#!/bin/sh
# Runs every topic in sql/mariadb/t on this MariaDB server and saves the output.
# Run it inside a MariaDB container, from the repository folder:
#   docker exec mariadb-oracle-mode    sh /scripts/run_all.sh
#   docker exec mariadb-oracle-mode-12 sh /scripts/run_all.sh
# Output: sql/mariadb/results/<version>/<topic>__<file>.txt and summary.txt
# summary.txt compares each error count with results/expected_errors.txt (our own run).
# Uses the root password the container already has (MARIADB_ROOT_PASSWORD).

cd /scripts || exit 1

m() { mariadb -uroot -p"$MARIADB_ROOT_PASSWORD" "$@"; }

V=$(m -N -e "SELECT VERSION()" | cut -d- -f1)
[ -n "$V" ] || { echo "Cannot connect to MariaDB"; exit 1; }
OUT=/scripts/results/$V
mkdir -p "$OUT"
# Start every run in an empty database, so leftover tables from an earlier run
# (for example t1) cannot change the results.
m -e "DROP DATABASE IF EXISTS run_all; CREATE DATABASE run_all; CREATE DATABASE IF NOT EXISTS sql_practice"

SUMMARY=$OUT/summary.txt
EXP=/scripts/results/expected_errors.txt
DIFF=0
echo "MariaDB $V, run $(date -u '+%Y-%m-%d %H:%M') UTC" > "$SUMMARY"
echo "Errors are counted per file. Many are expected: see each topic's notes.md." >> "$SUMMARY"
echo "'expected' is what our own run gave on this version (results/expected_errors.txt)." >> "$SUMMARY"
echo >> "$SUMMARY"
printf '%-14s %-24s %6s %8s  %s\n' topic file errors expected result >> "$SUMMARY"

run() {
  f=t/$1/$2
  [ -f "$f" ] || return 0
  name=$1__${2%.sql}.txt
  m "$DB" --force --table --show-warnings --unbuffered -vv < "$f" > "$OUT/$name" 2>&1
  n=$(grep -c '^ERROR' "$OUT/$name")
  e=$(awk -v v="$V" -v t="$1" -v f="$2" '{sub(/\r$/,"")} $1==v && $2==t && $3==f {print $4}' "$EXP" 2>/dev/null)
  if [ -z "$e" ]; then e=-; r="no baseline for this version"
  elif [ "$n" = "$e" ]; then r=same
  else r=DIFFERENT; DIFF=$((DIFF+1)); fi
  printf '%-14s %-24s %6s %8s  %s\n' "$1" "$2" "$n" "$e" "$r" >> "$SUMMARY"
}

DB=run_all
for t in type_number type_varchar2 type_date variables func_to_date sp-anonymous sp-param; do
  run "$t" "$t.sql"
  run "$t" variations.sql
done
# The packages scripts work in sql_practice (setup_employees.sql starts with USE sql_practice).
DB=sql_practice
for f in setup_employees.sql emp_pkg_v1.sql emp_pkg_state.sql emp_pkg_state_test.sql spec_variables.sql pkg_demo.sql; do
  run packages "$f"
done

echo >> "$SUMMARY"
echo "Files with a different error count: $DIFF" >> "$SUMMARY"
cat "$SUMMARY"
echo "Output saved in sql/mariadb/results/$V/"
