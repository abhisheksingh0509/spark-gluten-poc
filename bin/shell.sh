#!/usr/bin/env bash
# Interactive spark-shell (Scala).  bin/shell.sh [vanilla|gluten]
set -euo pipefail
mode="${1:-vanilla}"
props=/workspace/conf/spark-defaults.conf
[[ "$mode" == gluten ]] && props=/workspace/conf/gluten.conf
exec /opt/spark/bin/spark-shell --properties-file "$props" --name "poc-shell-$mode"
