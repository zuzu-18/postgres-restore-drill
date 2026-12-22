# PostgreSQL restore drill

[![Restore drill](https://github.com/zuzu-18/postgres-restore-drill/actions/workflows/drill.yml/badge.svg)](https://github.com/zuzu-18/postgres-restore-drill/actions/workflows/drill.yml)

A backup only counts once it has been restored. Every week, GitHub Actions deletes a database on purpose and checks that it comes back exactly as it was.

## What happens

1. Start PostgreSQL 17 with WAL-G and add 50,000 orders.
2. Take a base backup, then add 5,000 more orders. Only the write-ahead log has those.
3. Run `DELETE` without a `WHERE`, then destroy the server and its disk.
4. Build a new server from the backup and replay the log to the moment before the mistake.
5. Compare the row count and a checksum of every order. One different row fails the drill.

## Result on 23 December 2026

| Check | Result |
|---|---|
| Rows before and after | 55,000 and 55,000 |
| Checksums identical | Yes |
| Accepts writes again | Yes |
| Time to restore | 1.7 seconds |

The database is small, so the time says little about a large one. The steps are the same; the download and replay take longer.

## Run it

You need Docker with Compose.

```bash
./drill.sh
```

It only touches its own containers and volumes, all named `restore-drill`.

## Use it with real storage

The drill keeps backups in a Docker volume. For cloud storage, replace `WALG_FILE_PREFIX` with `WALG_GS_PREFIX=gs://bucket/path` or `WALG_S3_PREFIX=s3://bucket/path`, and add credentials as described in the [WAL-G documentation](https://github.com/wal-g/wal-g/blob/master/docs/STORAGES.md). In production, also delete old backups on a schedule and alert when `pg_stat_archiver` shows failures.
