#!/usr/bin/env bash
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
jar=${TLA2TOOLS:-$here/../../../tla/tla2tools.jar}
violated=12
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cp "$here/TwoPhase.tla" "$work"
cd "$work"

failed=0
check() {
  local without=$1 expected=$2 status=0
  printf 'INIT TPInit\nNEXT TPNext\nINVARIANT TCConsistent\nCONSTANTS\n  RM = {r1, r2, r3}\n  Without = "%s"\n' "$without" > "$without.cfg"
  java -XX:+UseParallelGC -cp "$jar" tlc2.TLC -workers 1 -deadlock -metadir "states-$without" -config "$without.cfg" TwoPhase > "$without.log" 2>&1 || status=$?
  if [ "$status" -ne "$expected" ]; then echo "$without: exit $status, expected $expected"; failed=1; fi
  if [ "$expected" -eq "$violated" ] && ! grep -q 'Invariant TCConsistent is violated' "$without.log"; then echo "$without: stopped for another reason"; failed=1; fi
}

check Nothing 0
check AllPreparedBeforeCommit "$violated"
check WorkingBeforeAbort "$violated"
check InitBeforeAbortDecision "$violated"
if [ "$failed" -eq 0 ]; then echo "all three guards break when removed"; fi
exit "$failed"
