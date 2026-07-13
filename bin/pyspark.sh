#!/usr/bin/env bash
# Interactive PySpark.  bin/pyspark.sh [vanilla|gluten]
set -euo pipefail
mode="${1:-vanilla}"
props=/workspace/conf/spark-defaults.conf
[[ "$mode" == gluten ]] && props=/workspace/conf/gluten.conf
exec /opt/spark/bin/pyspark --properties-file "$props" --name "poc-pyspark-$mode"
