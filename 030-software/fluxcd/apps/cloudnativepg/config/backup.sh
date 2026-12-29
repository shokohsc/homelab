#!/bin/bash
set -euo pipefail

: "${PGHOST:?PGHOST is required}"
: "${PGUSER:?PGUSER is required}"
: "${PGPASSWORD:?PGPASSWORD is required}"
: "${BACKUP_DIR:?BACKUP_DIR is required}"
: "${RETENTION_DAYS:=14}"
: "${BACKUP_DATABASES:=}"

stamp="$(date -u +%Y%m%dT%H%M%SZ)"

available="$(psql -X -qAt -c "SELECT datname FROM pg_database WHERE datistemplate = false ORDER BY datname")"

databases=""
if [ -n "$BACKUP_DATABASES" ]; then
    declare -A seen=()
    IFS=',' read -r -a selected <<< "$BACKUP_DATABASES"
    for db in "${selected[@]}"; do
        db="${db//[[:space:]]/}"
        if [[ ! "$db" =~ ^[A-Za-z0-9_-]+$ ]]; then
            echo "Skipping database with unsafe name: $db" >&2
            continue
        fi
        if [[ -n "${seen[$db]:-}" ]]; then
            continue
        fi
        if ! grep -qxF "$db" <<< "$available"; then
            echo "Skipping database not found in cluster: $db" >&2
            continue
        fi
        seen["$db"]=1
        databases+="${db}"$'\n'
    done
    databases="${databases%$'\n'}"
else
    databases="$available"
fi

if [ -z "$databases" ]; then
    echo "No databases selected" >&2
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