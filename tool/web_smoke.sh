#!/usr/bin/env bash
# Uji jalan versi web: menyajikan hasil `flutter build web` lalu membukanya di
# Chrome tanpa layar. Gagal bila aplikasi tidak sampai tampil atau konsol
# menulis galat. Pemakaian: tool/web_smoke.sh build/web [/catatku/]
set -euo pipefail
dir=${1:-build/web}
base=${2:-/}
port=${PORT:-8765}

for f in index.html flutter_bootstrap.js main.dart.js manifest.json; do
  [[ -s "$dir/$f" ]] || { echo "Berkas $f tidak ada di $dir"; exit 1; }
done
grep -q "<base href=\"$base\">" "$dir/index.html" || {
  echo "index.html tidak memakai base href $base"
  exit 1
}

site=$(mktemp -d)
trap 'kill ${server:-0} 2>/dev/null || true; rm -rf "$site"' EXIT
mkdir -p "$site$base"
cp -r "$dir"/. "$site$base"
python3 -m http.server "$port" --bind 127.0.0.1 --directory "$site" >/dev/null 2>&1 &
server=$!
for _ in $(seq 1 50); do
  curl -sf "http://127.0.0.1:$port$base" >/dev/null && break
  sleep 0.2
done

chrome=$(command -v google-chrome || command -v chromium || command -v chromium-browser || true)
[[ -n "$chrome" ]] || { echo "Chrome tidak ditemukan"; exit 1; }
log=$(mktemp)
dom=$("$chrome" --headless=new --no-sandbox --disable-gpu --use-gl=swiftshader \
  --enable-logging=stderr --v=0 --virtual-time-budget=30000 \
  --user-data-dir="$(mktemp -d)" --dump-dom "http://127.0.0.1:$port$base" \
  2>"$log" || true)

if grep -E "CONSOLE.*(Uncaught|Error:|Exception)" "$log"; then
  echo "Konsol versi web menulis galat"
  exit 1
fi
if ! grep -q "flutter-view\|flt-glass-pane" <<<"$dom"; then
  echo "Aplikasi tidak tampil. Potongan halaman:"
  head -c 2000 <<<"$dom"
  echo
  tail -n 40 "$log"
  exit 1
fi
echo "Versi web tampil di $base"
