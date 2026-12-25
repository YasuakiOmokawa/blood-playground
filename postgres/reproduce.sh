#!/usr/bin/env bash
set -euo pipefail

container=blood-playground-pg
owner_rows="select id from membership where role = 'OWNER' and company_id = 'c' order by id for update"
company_row="select id from company where id = 'c' for no key update"

query() { docker exec -i "$container" psql -U postgres -d "$1" -v ON_ERROR_STOP=1 -qAt; }

transaction() {
  local db=$1 lock=$2 name=$3 after_lock=$4 writes=$5 before_commit=$6
  query "$db" <<SQL | grep . || true
begin;
select '[$name] ロックできた行: ' || count(*) from ($lock) locked;
select '' from pg_sleep($after_lock);
$writes
select count(*) as owners, count(*) > 0 as keeps_an_owner from membership where company_id = 'c' and role = 'OWNER' \gset
select '' from pg_sleep($before_commit);
\if :keeps_an_owner
commit;
\echo [$name] 数えた OWNER: :owners → commit
\else
rollback;
\echo [$name] 数えた OWNER: :owners → 取り消し
\endif
SQL
}

seed() {
  query postgres <<<"create database $1"
  query "$1" <<'SQL'
create table company (id text primary key);
create table membership (id text primary key, user_id text unique, company_id text references company, role text);
insert into company values ('c');
insert into membership values ('m1', 'x', 'c', 'OWNER'), ('m2', 'c', 'c', 'ADMIN'), ('m3', 'd', 'c', 'ADMIN');
SQL
}

transfer_race() {
  local db=$1 lock=$2
  seed "$db"
  transaction "$db" "$lock" "X から D へ譲渡" 0 "update membership set role='OWNER' where user_id='d'; update membership set role='ADMIN' where user_id='x';" 1 &
  sleep 0.3
  transaction "$db" "$lock" "C を OWNER にする" 0 "update membership set role='OWNER' where user_id='c';" 1 &
  sleep 0.3
  transaction "$db" "$lock" "C の離脱" 0 "delete from membership where user_id='c';" 1 &
  sleep 0.9
  transaction "$db" "$lock" "D の離脱" 0.9 "delete from membership where user_id='d';" 1 &
  wait
  query "$db" <<<"select '=> 残った OWNER: ' || count(*) from membership where role = 'OWNER'"
}

deadlock_race() {
  local db=$1 lock=$2
  seed "$db"
  query "$db" <<<"update membership set role = case user_id when 'd' then 'OWNER' else 'ADMIN' end"
  transaction "$db" "$lock" "C を OWNER にする" 0 "update membership set role='OWNER' where user_id='c';" 1 &
  sleep 0.3
  transaction "$db" "$lock" "C の離脱 (1 回目)" 0.6 "delete from membership where user_id='c';" 0 &
  sleep 1
  transaction "$db" "$lock" "C の離脱 (2 回目)" 0 "delete from membership where user_id='c';" 0 &
  wait
}

docker run -d --rm --name "$container" -e POSTGRES_PASSWORD=pw postgres:16.8-alpine3.21 >/dev/null
trap 'docker rm -f "$container" >/dev/null' EXIT
until docker exec "$container" psql -U postgres -h 127.0.0.1 -c 'select 1' >/dev/null 2>&1; do sleep 0.3; done

results=$(mktemp -d)
transfer_race owner_rows "$owner_rows" >"$results/owner_rows" 2>&1 &
transfer_race company_row "$company_row" >"$results/company_row" 2>&1 &
deadlock_race owner_rows_deadlock "$owner_rows" >"$results/owner_rows_deadlock" 2>&1 &
deadlock_race company_row_deadlock "$company_row" >"$results/company_row_deadlock" 2>&1 &
wait
echo "OWNER の行をロック (今の taimei-auth と同じ)"; cat "$results/owner_rows"
echo; echo "事業所の行をロック"; cat "$results/company_row"
echo; echo "デッドロック: OWNER の行をロック"; cat "$results/owner_rows_deadlock"
echo; echo "デッドロック: 事業所の行をロック"; cat "$results/company_row_deadlock"
