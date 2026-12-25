#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

version=v1.7.4
sha256=936a262061c914694dfd669a543be24573c45d5aa0ff20a8b96b23d01e050e88
violated=12
deadlocked=11

[ -f tla2tools.jar ] || curl -fsSL -o tla2tools.jar "https://github.com/tlaplus/tlaplus/releases/download/$version/tla2tools.jar"
echo "$sha256  tla2tools.jar" | shasum -a 256 -c - >/dev/null

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cp ./*.tla ./*.cfg story.awk tla2tools.jar "$work"
cd "$work"
java -cp tla2tools.jar pcal.trans -nocfg Owners.tla >translate.log || { cat translate.log; exit 1; }

failed=0
check() {
  local title=$1 config=$2 expected=$3 status=0
  shift 3
  java -XX:+UseParallelGC -cp tla2tools.jar tlc2.TLC "$@" -metadir "states-$config" -config "$config.cfg" Owners >"$config.log" 2>&1 || status=$?
  echo "== $title"
  awk -f story.awk "$config.log"
  if [ "$status" -ne "$expected" ]; then
    echo "想定と違う終了コード: $status (想定 $expected)"
    tail -n 20 "$config.log"
    failed=1
  fi
}

check "OWNER の行をロック: OWNER が 0 人になる" OwnerRows "$violated" -deadlock
check "事業所の行をロック: OWNER が残る" CompanyRow 0 -deadlock
check "OWNER の行をロック: デッドロックする" OwnerRowsDeadlock "$deadlocked"
check "事業所の行をロック: デッドロックしない" CompanyRowDeadlock 0
exit "$failed"
