#!/usr/bin/env bash
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
seeds=${1:-100}
python=${PYTHON:-python3}
out=$here/../out
subjects="reverse lengthlist distinct nestedlists diff_zero diff_small coupling deletion large_union"
mkdir -p "$out"

[ -x "$here/blood/shrinkbench" ] || (cd "$here/blood" && blood pkg fetch >/dev/null && blood build --release -o shrinkbench >/dev/null)
for replays in 256 4096; do
  for subject in $subjects; do "$here/blood/shrinkbench" "$subject" "$seeds" "$replays"; done > "$out/shrinking-blood-$replays.tsv"
done
(cd "$here/ts" && for subject in $subjects; do bun shrinkbench.ts "$subject" "$seeds"; done) > "$out/shrinking-fast-check.tsv"
for subject in $subjects; do "$python" "$here/py/shrinkbench.py" "$subject" "$seeds"; done > "$out/shrinking-hypothesis.tsv"
"$python" "$here/score.py" "$out" "$seeds"
