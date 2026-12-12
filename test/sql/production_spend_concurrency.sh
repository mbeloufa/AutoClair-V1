#!/usr/bin/env bash
# Disposable CI database ONLY. 16 separate SQL transactions, 1 allowed.
set -euo pipefail
u=55555555-5555-4555-8555-555555555555
psql -X -v ON_ERROR_STOP=1 -q <<SQL
insert into auth.users(id) values ('$u');
update public.commercial_settings set other_credits_enabled=true where singleton;
update private.roadmap_spend_settings set enabled=true,daily_micro_eur=500000,monthly_micro_eur=500000,approval_reference='QA ONLY' where singleton;
insert into private.roadmap_spend_costs values ('document',500000,'QA ONLY');
SQL
tmpdir="$(mktemp -d)"
trap 'rm -rf "$tmpdir"' EXIT
pids=()
for i in $(seq 1 16); do
  psql -X -v ON_ERROR_STOP=1 -A -t -q -c "select public.commercial_try_funded_feature('$u','document','funded-parallel-$i')->>'mode';" > "$tmpdir/$i.result" 2> "$tmpdir/$i.error" &
  pids+=("$!")
done
for pid in "${pids[@]}"; do wait "$pid"; done
count="$(grep -hxc funded "$tmpdir"/*.result | awk '{s+=$1} END{print s}')"
test "$count" = 1
test "$(psql -X -Atq -c 'select sum(reserved_micro_eur) from private.roadmap_spend_reservations')" = 500000
echo 'PASS: 16 overlapping monetary authorizations, one reservation of 500000 micro-EUR.'
