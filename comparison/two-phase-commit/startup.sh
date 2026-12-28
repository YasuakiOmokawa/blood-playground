#!/usr/bin/env bash
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
runs=${1:-5}

for tool in blood typed ts tlc1 quint-typecheck quint-sim quint-veil quint-tlc quint-apalache; do
  for _ in $(seq "$runs"); do bash "$here/bench.sh" "$tool" 3; done
done
