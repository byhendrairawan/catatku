#!/usr/bin/env bash
# Memeriksa ambang coverage dari coverage/lcov.info (hasil `flutter test --coverage`).
# Pemakaian: tool/coverage_check.sh [ambang_total] [ambang_logika]
#   ambang_total  : persen minimum seluruh lib/ (bawaan 22)
#   ambang_logika : persen minimum lib/domain + lib/data (bawaan 80)
# UI sebagian besar belum diuji otomatis, jadi ambang utama ada di lapisan logika.
set -euo pipefail
total_min="${1:-22}"
logic_min="${2:-80}"
file="${LCOV_FILE:-coverage/lcov.info}"
[ -f "$file" ] || { echo "Tidak ada $file. Jalankan: flutter test --coverage"; exit 1; }

awk -F: -v tmin="$total_min" -v lmin="$logic_min" '
  /^SF:/ { logic = ($2 ~ /lib\/(domain|data)\//) }
  /^LF:/ { lf += $2; if (logic) llf += $2 }
  /^LH:/ { lh += $2; if (logic) llh += $2 }
  END {
    t = lf ? lh * 100 / lf : 0
    l = llf ? llh * 100 / llf : 0
    printf "Coverage total : %.1f%% (%d/%d baris), ambang %s%%\n", t, lh, lf, tmin
    printf "Coverage logika: %.1f%% (%d/%d baris, lib/domain + lib/data), ambang %s%%\n", l, llh, llf, lmin
    bad = 0
    if (t + 0.0001 < tmin) { print "::error::Coverage total di bawah ambang"; bad = 1 }
    if (l + 0.0001 < lmin) { print "::error::Coverage logika di bawah ambang"; bad = 1 }
    exit bad
  }' "$file"
