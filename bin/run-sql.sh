#!/usr/bin/env bash
# Run a .sql file against the cluster, with or without Gluten.
#   bin/run-sql.sh vanilla /workspace/sql/01_scan_filter_agg.sql
#   bin/run-sql.sh gluten  /workspace/sql/01_scan_filter_agg.sql
set -euo pipefail
mode="${1:-}"; file="${2:-}"
if [[ -z "$mode" || -z "$file" ]]; then
  echo "usage: run-sql.sh <vanilla|gluten> <path-to-sql-file>" >&2; exit 2
fi
case "$mode" in
  vanilla) props=/workspace/conf/spark-defaults.conf ;;
  gluten)  props=/workspace/conf/gluten.conf ;;
  *) echo "mode must be 'vanilla' or 'gluten'" >&2; exit 2 ;;
esac
echo ">>> mode=$mode  props=$props  file=$file"
exec /opt/spark/bin/spark-sql \
  --properties-file "$props" \
  --name "poc-${mode}-$(basename "$file" .sql)" \
  -f "$file"
