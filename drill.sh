#!/usr/bin/env bash
# Backs up a database, deletes its data, destroys the server, and restores it
# to the moment before the mistake. Fails if one row is different.
set -euo pipefail
cd "$(dirname "$0")"
dc() { docker compose --profile restore "$@"; }
sql() { dc exec -T -u postgres "$1" psql -v ON_ERROR_STOP=1 -qAtc "$2"; }
state() { sql "$1" "SELECT count(*) || ' rows, checksum ' || md5(string_agg(id || customer || amount, ',' ORDER BY id)) FROM orders"; }
add() { sql live "INSERT INTO orders (customer, amount) SELECT 'customer ' || i, (random() * 1000)::int FROM generate_series(1, $1) i"; }

dc down -v --remove-orphans 2> /dev/null
dc build -q
dc up -d --wait live

echo "== Normal day"
sql live "CREATE TABLE orders (id serial PRIMARY KEY, customer text NOT NULL, amount int NOT NULL, created timestamptz DEFAULT now())"
add 50000
dc exec -T -u postgres live bash -c 'wal-g backup-push "$PGDATA"' 2>&1 | tail -1
add 5000 # written after the base backup, so only the log has these
BEFORE=$(state live)
TARGET=$(sql live "SELECT now()")
echo "$BEFORE at $TARGET"
sleep 2

echo "== The mistake: DELETE without WHERE, then the server is lost"
sql live "DELETE FROM orders"
add 10
sql live "SELECT pg_switch_wal()" > /dev/null
for _ in $(seq 30); do
  [ "$(sql live "SELECT last_archived_wal >= pg_walfile_name(pg_switch_wal() - 1) FROM pg_stat_archiver")" = t ] && break; sleep 1
done
echo "$(state live)"
dc rm -sf live > /dev/null
docker volume rm restore-drill_live > /dev/null

echo "== Restore"
START=$(date +%s%N)
export TARGET
dc up -d --wait restored || { dc logs restored | tail -30; exit 1; }
SECONDS_TAKEN=$(awk -v a="$START" -v b="$(date +%s%N)" 'BEGIN { printf "%.1f", (b - a) / 1e9 }')
AFTER=$(state restored)
sql restored "INSERT INTO orders (customer, amount) VALUES ('writable again', 1)"
echo "$AFTER"

cat <<MD | tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}"
## Restore drill

| Check | Result |
|---|---|
| Before the mistake | $BEFORE |
| After the restore | $AFTER |
| Identical | $([ "$BEFORE" = "$AFTER" ] && echo Yes || echo NO) |
| Accepts writes again | Yes |
| Time to restore | $SECONDS_TAKEN seconds |
MD
[ "$BEFORE" = "$AFTER" ]
dc down -v 2> /dev/null
