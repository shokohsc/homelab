#!/bin/bash
set -euo pipefail

: "${PGHOST:?PGHOST is required}"
: "${PGUSER:?PGUSER is required}"
: "${PGPASSWORD:?PGPASSWORD is required}"
: "${BACKUP_DIR:?BACKUP_DIR is required}"
: "${RETENTION_DAYS:=14}"

stamp="$(date -u +%Y%m%dT%H%M%SZ)"

databases="$(psql -X -qAt -c "SELECT datname FROM pg_database WHERE datistemplate = false ORDER BY datname")"

if [ -z "$databases" ]; then
    echo "No databases found" >&2
    exit 1
fi

while IFS= read -r db; do
    if [[ ! "$db" =~ ^[A-Za-z0-9_-]+$ ]]; then
    echo "Skipping database with unsafe name: $db" >&2
    continue
    fi

    target="$BACKUP_DIR/$db"
    mkdir -p "$target"
    out="$target/${db}-${stamp}.dump"
    echo "Backing up $db to $out"
    pg_dump --format=custom --no-owner --no-acl --file="${out}.tmp" "$db"
    mv "${out}.tmp" "$out"
    find "$target" -maxdepth 1 -type f -name "${db}-*.dump" -mtime "+${RETENTION_DAYS}" -delete
done <<< "$databases"