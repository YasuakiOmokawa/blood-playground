#!/usr/bin/env bash
set -euo pipefail

usage="usage: bench.sh <blood|typed|fold|ts|tlc1|tlcauto|tlcsym|quint-typecheck|quint-sim|quint-tlc|quint-veil|quint-apalache> <participants> [limit seconds] [bug]"
tool=${1:?$usage}
n=${2:?$usage}
limit=${3:-600}
bug=${4:-}
here=$(cd "$(dirname "$0")" && pwd)
jar=${TLA2TOOLS:-$here/../../tla/tla2tools.jar}
quint=${QUINT:-quint}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

built() {
  [ -x "$here/$1/$2" ] || (cd "$here/$1" && blood pkg fetch >/dev/null && blood build --release -o "$2" >/dev/null)
  echo "$here/$1/$2"
}

tlc() {
  local members=r1 i
  for i in $(seq 2 "$n"); do members="$members, r$i"; done
  cp "$here/tla/TwoPhase.tla" "$work"
  {
    printf 'INIT TPInit\nNEXT TPNext\nINVARIANT TCConsistent\nCONSTANTS\n  RM = {%s}\n' "$members"
    printf '  CommitWithoutAllPrepared = %s\n' "$([ -n "$bug" ] && echo TRUE || echo FALSE)"
    if [ "$2" = symmetric ]; then echo 'SYMMETRY Perms'; fi
  } > "$work/TwoPhase.cfg"
  dir=$work
  cmd=(java -XX:+UseParallelGC -cp "$jar" tlc2.TLC -workers "$1" -deadlock -metadir "$work/states" -config TwoPhase.cfg TwoPhase)
}

quint_spec() {
  sed -e "s/pure val N = 3/pure val N = $n/" "$here/quint/TwoPhase.qnt" > "$work/TwoPhase.qnt"
  [ -z "$bug" ] || sed -i.bak 's/pure val commitWithoutAllPrepared = false/pure val commitWithoutAllPrepared = true/' "$work/TwoPhase.qnt"
  dir=$work
  cmd=("$quint" "$@")
}

dir=$here
case $tool in
  blood) cmd=("$(built blood twophase)" "$n" $bug) ;;
  typed) cmd=("$(built blood-typed twophase_typed)" "$n" $bug) ;;
  fold) cmd=("$(built blood-fold twophase_fold)" "$n" $bug) ;;
  ts) cmd=(bun "$here/ts/twophase.ts" "$n" $bug) ;;
  tlc1) tlc 1 plain ;;
  tlcauto) tlc auto plain ;;
  tlcsym) tlc auto symmetric ;;
  quint-typecheck) quint_spec typecheck TwoPhase.qnt ;;
  quint-sim) quint_spec run TwoPhase.qnt ;;
  quint-tlc) quint_spec verify TwoPhase.qnt --backend=tlc ;;
  quint-veil) quint_spec verify TwoPhase.qnt --backend veil ;;
  quint-apalache) quint_spec verify TwoPhase.qnt --max-steps=$((3 * n + 1)) ;;
  *) echo "$usage" >&2; exit 2 ;;
esac

python3 "$here/measure.py" "$tool-N$n" "$dir" "$limit" "${cmd[@]}"
