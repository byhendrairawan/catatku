#!/usr/bin/env bash
# Menyalakan Postgres + PostgREST lokal untuk integration test sinkronisasi.
#   tool/sync_test_server.sh start   -> server di http://localhost:3000
#   tool/sync_test_server.sh stop
# Lalu: SYNC_TEST_URL=http://localhost:3000 flutter test test/integration
set -euo pipefail
cd "$(dirname "$0")/.."
NET=catatku-sync-test
DB=catatku-sync-db
API=catatku-sync-api
# Image bisa diganti, mis. PG_IMAGE=mirror.gcr.io/library/postgres:16-alpine
# bila Docker Hub membatasi unduhan.
SECRET="${SYNC_TEST_JWT_SECRET:-catatku-uji-rahasia-minimal-32-karakter!!}"

case "${1:-start}" in
  start)
    docker network inspect "$NET" >/dev/null 2>&1 || docker network create "$NET" >/dev/null
    docker rm -f "$DB" "$API" >/dev/null 2>&1 || true
    docker run -d --name "$DB" --network "$NET" \
      -e POSTGRES_PASSWORD=postgres \
      -v "$PWD/test/integration/pg_init.sql:/docker-entrypoint-initdb.d/01-auth.sql:ro" \
      -v "$PWD/supabase/sync.sql:/docker-entrypoint-initdb.d/02-sync.sql:ro" \
      -v "$PWD/supabase/telegram.sql:/docker-entrypoint-initdb.d/03-telegram.sql:ro" \
      -v "$PWD/supabase/shared.sql:/docker-entrypoint-initdb.d/04-shared.sql:ro" \
      "${PG_IMAGE:-postgres:16-alpine}" >/dev/null
    echo "Menunggu Postgres…"
    for i in $(seq 1 60); do
      # Skrip init selesai saat server dimulai ulang dan menerima koneksi TCP.
      if docker exec "$DB" psql -h 127.0.0.1 -U postgres -tAc \
          "select 1 from pg_proc where proname = 'shared_join'" 2>/dev/null | grep -q 1; then
        break
      fi
      sleep 1
      [ "$i" = 60 ] && { docker logs "$DB"; exit 1; }
    done
    docker run -d --name "$API" --network "$NET" -p 3000:3000 \
      -e PGRST_DB_URI="postgres://authenticator:catatku@$DB:5432/postgres" \
      -e PGRST_DB_SCHEMAS=public \
      -e PGRST_DB_ANON_ROLE=anon \
      -e PGRST_JWT_SECRET="$SECRET" \
      "${PGRST_IMAGE:-postgrest/postgrest:latest}" >/dev/null
    echo "Menunggu PostgREST…"
    for i in $(seq 1 60); do
      curl -sf http://localhost:3000/ >/dev/null 2>&1 && break
      sleep 1
      [ "$i" = 60 ] && { docker logs "$API"; exit 1; }
    done
    echo "Siap: http://localhost:3000"
    ;;
  stop)
    docker rm -f "$DB" "$API" >/dev/null 2>&1 || true
    docker network rm "$NET" >/dev/null 2>&1 || true
    ;;
  *)
    echo "Pemakaian: $0 start|stop"; exit 1 ;;
esac
