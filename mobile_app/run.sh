#!/usr/bin/env bash
# Jalankan aplikasi mobile memakai kredensial dari mobile_app/.env
#
#   ./run.sh                 # perangkat default
#   ./run.sh -d chrome       # target lain (argumen diteruskan ke flutter run)

set -euo pipefail
cd "$(dirname "$0")"

if [[ ! -f .env ]]; then
  echo "File .env tidak ditemukan. Salin .env.example menjadi .env lalu isi kredensial Supabase." >&2
  exit 1
fi

set -a
# shellcheck disable=SC1091
source .env
set +a

URL="${SUPABASE_URL:-${VITE_SUPABASE_URL:-}}"
KEY="${SUPABASE_PUBLISHABLE_KEY:-${VITE_SUPABASE_PUBLISHABLE_KEY:-${SUPABASE_ANON_KEY:-${VITE_SUPABASE_ANON_KEY:-}}}}"

if [[ -z "$URL" || -z "$KEY" ]]; then
  echo "SUPABASE_URL dan SUPABASE_PUBLISHABLE_KEY (atau awalan VITE_) wajib diisi di .env" >&2
  exit 1
fi

exec flutter run \
  --dart-define=SUPABASE_URL="$URL" \
  --dart-define=SUPABASE_PUBLISHABLE_KEY="$KEY" \
  "$@"
