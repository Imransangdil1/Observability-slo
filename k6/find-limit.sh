#!/usr/bin/env bash
# Raises the checkout rate step by step until the shop misses its limits.
#   ./k6/find-limit.sh 5 10 20 40
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
NS=${NS:-otel-demo}
DURATION=${DURATION:-45s}
P95_MS=${P95_MS:-100}
OUT=${OUT:-/tmp/find-limit}; mkdir -p "$OUT"

restarts() { kubectl get pods -n "$NS" --no-headers -o custom-columns='P:.metadata.name,R:.status.containerStatuses[0].restartCount' | sort; }

for rate in "$@"; do
  restarts > "$OUT/before"
  k6 run --quiet --no-color -e RATE="$rate" -e DURATION="$DURATION" -e P95_MS="$P95_MS" k6/checkout.js > "$OUT/$rate.txt" 2>&1 &
  pid=$!
  sleep 35
  kubectl top pod -n "$NS" --no-headers | sort -k2 -rn > "$OUT/$rate.top"
  kubectl top node --no-headers > "$OUT/$rate.nodes"
  wait "$pid"; code=$?
  restarts > "$OUT/after"
  echo "=== $rate checkouts/s: $([ $code -eq 0 ] && echo PASS || echo "FAIL (exit $code)")"
  grep -E '^ *(checkout_ok|checkout_time|dropped_iterations|vus_max)\.+:' "$OUT/$rate.txt"
  echo "  busiest pods:"; head -4 "$OUT/$rate.top" | sed 's/^/    /'
  echo "  nodes:"; sed 's/^/    /' "$OUT/$rate.nodes"
  diff "$OUT/before" "$OUT/after" | grep '^>' | sed 's/^>/  RESTARTED:/'
  [ "$code" -eq 0 ] || break
  sleep 10
done
echo FINISHED
