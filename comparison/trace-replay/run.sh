#!/usr/bin/env bash
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
quint=${QUINT:-quint}
traces=${1:-1000}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

(cd "$work" && "$quint" run "$here/../two-phase-commit/quint/TwoPhase.qnt" --mbt --n-traces="$traces" --max-samples=10000 --out-itf=out.itf.json > /dev/null)
bun "$here/replay.ts" "$work"
if bun "$here/replay.ts" "$work" wrong-abort; then echo "the wrong implementation was not caught"; exit 1; fi
