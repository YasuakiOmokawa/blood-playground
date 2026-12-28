#!/usr/bin/env bash
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
quint=${QUINT:-quint}
backend=${1:-tlc}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cp "$here/gate.qnt" "$work"
cd "$work"

failed=0
check() {
  local main=$1 expected=$2 status=0
  "$quint" verify gate.qnt --main="$main" --backend "$backend" --max-steps=11 > "$main.log" 2>&1 || status=$?
  if [ "$expected" = holds ] && [ "$status" -ne 0 ]; then echo "$main: exit $status, expected no violation"; failed=1; fi
  if [ "$expected" = breaks ] && ! grep -q '^\[violation\]' "$main.log"; then echo "$main: survived"; failed=1; fi
}

check Intact holds
check NoAllPreparedBeforeCommit breaks
check NoWorkingBeforeAbort breaks
check NoInitBeforeAbortDecision breaks
if [ "$failed" -eq 0 ]; then echo "all three guards break when removed"; fi
exit "$failed"
