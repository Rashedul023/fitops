#!/bin/sh
# Restore-if-empty (#660689, DR-32), PROD only.
# PostgreSQL runs the files in /docker-entrypoint-initdb.d ONLY when its volume is empty (first
# start after a rebuild). init-databases.sh (base) runs first and creates the users and the empty
# databases; this file runs second and fills them from the newest backup, which the init container
# "fetch-backup" has already downloaded and checked (SHA256SUMS) into /restore.
# PostgreSQL listens only on its local socket during this step, so no service can write
# (or create its tables) before the restore is finished.
# A failed table is logged, not fatal: stopping here would leave a half-made database that
# PostgreSQL never initialises again. Check the log: kubectl logs postgres-0 -c postgres | grep restore-if-empty
ms() { awk '{ printf "%d", $1 * 1000 }' /proc/uptime; }                      # clock in ms
since() { awk -v a="$1" -v b="$(ms)" 'BEGIN { printf "%.2f", (b - a) / 1000 }'; }  # seconds since $1
# " members=204" for every table of one database (exact counts, for the log)
row_counts() {
  for t in $(psql --username postgres -d "$1" -tAc "SELECT tablename FROM pg_tables WHERE schemaname = 'public' ORDER BY 1"); do
    printf ' %s=%s' "$t" "$(psql --username postgres -d "$1" -tAc "SELECT count(*) FROM public.\"$t\"")"
  done
}
restore_if_empty() {
  if [ ! -f /restore/DAY ]; then
    echo "restore-if-empty: no backup was fetched, the databases start empty"
    return 0
  fi
  day=$(cat /restore/DAY)
  dir=/restore/$day
  t0=$(ms)
  errors=0
  echo "restore-if-empty: $(date -u +%FT%TZ) restoring the backup of $day"

  # 1. roles in the backup that init-databases.sh did not create (e.g. exporter_user), then their
  #    attributes and settings. The backup has no passwords: those come from Parameter Store
  #    (the service users already have theirs; Job exporter-db-user sets exporter_user's).
  for role in $(sed -n 's/^CREATE ROLE \([a-z0-9_]*\);$/\1/p' "$dir/globals.sql"); do
    psql -v ON_ERROR_STOP=1 --username postgres -d postgres -q -c \
      "DO \$\$BEGIN IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = '$role') THEN CREATE ROLE $role; END IF; END\$\$" \
      || errors=$((errors + 1))
  done
  if ! grep '^ALTER ROLE ' "$dir/globals.sql" | grep -v '^ALTER ROLE postgres ' \
       | psql -v ON_ERROR_STOP=1 --username postgres -d postgres -q; then
    errors=$((errors + 1))
  fi

  # 2. each database: tables, rows, sequences, indexes and grants (owners are the service users)
  for db in members_db billing_db classes_db; do
    t1=$(ms)
    if pg_restore --username postgres --dbname "$db" --single-transaction "$dir/$db.dump"; then
      counts=$(row_counts "$db") || counts=" (row count failed)"
      echo "restore-if-empty: $db restored in $(since $t1) s:$counts"
    else
      errors=$((errors + 1))
      echo "restore-if-empty: ERROR $db was NOT restored (see the pg_restore message above); it starts empty"
    fi
  done

  echo "restore-if-empty: finished in $(since $t0) s, backup $day, errors=$errors"
}
restore_if_empty
