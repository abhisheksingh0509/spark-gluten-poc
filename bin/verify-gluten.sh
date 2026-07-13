#!/usr/bin/env bash
# Sanity check: confirm the Gluten plugin loads and offloads operators to Velox.
set -euo pipefail
tmp="$(mktemp /tmp/gluten-check.XXXXXX.sql)"
cat > "$tmp" <<'SQL'
SET spark.sql.adaptive.enabled=false;
EXPLAIN FORMATTED
SELECT k, COUNT(*) AS c, SUM(v) AS s
FROM (SELECT id % 100 AS k, id AS v FROM range(0, 1000000))
GROUP BY k;
SQL

echo "=== EXPLAIN FORMATTED with Gluten enabled ==="
out="$(/opt/spark/bin/spark-sql --properties-file /workspace/conf/gluten.conf -f "$tmp" 2>/dev/null)"
echo "$out"
rm -f "$tmp"

echo
if echo "$out" | grep -qiE 'velox|gluten|native|columnar'; then
  echo "PASS: native / columnar (Velox) operators found in the plan."
else
  echo "FAIL: no native operators in the plan — Gluten did not offload."
  echo "      Check the plugin registration and jar classpath in conf/gluten.conf."
  exit 1
fi
