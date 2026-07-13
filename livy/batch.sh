#!/usr/bin/env bash
# Submit jobs/sales_report.py to Spark THROUGH Livy's REST API (batch mode).
# Run from the host:   livy/batch.sh        (vanilla)
#                      livy/batch.sh on     (Gluten enabled)
set -euo pipefail
LIVY="${LIVY_URL:-http://localhost:8998}"
GLUTEN="${1:-off}"

conf='{}'
if [[ "$GLUTEN" == "on" ]]; then
  conf='{
    "spark.plugins":"org.apache.gluten.GlutenPlugin",
    "spark.gluten.enabled":"true",
    "spark.shuffle.manager":"org.apache.spark.shuffle.sort.ColumnarShuffleManager",
    "spark.memory.offHeap.enabled":"true",
    "spark.memory.offHeap.size":"2g",
    "spark.driver.extraClassPath":"/opt/gluten/jars/*",
    "spark.executor.extraClassPath":"/opt/gluten/jars/*",
    "spark.driver.extraJavaOptions":"-XX:+IgnoreUnrecognizedVMOptions -Dio.netty.tryReflectionSetAccessible=true --add-opens=java.base/java.nio=ALL-UNNAMED --add-opens=java.base/sun.nio.ch=ALL-UNNAMED --add-opens=java.base/java.lang=ALL-UNNAMED --add-opens=java.base/java.util=ALL-UNNAMED",
    "spark.executor.extraJavaOptions":"-XX:+IgnoreUnrecognizedVMOptions -Dio.netty.tryReflectionSetAccessible=true --add-opens=java.base/java.nio=ALL-UNNAMED --add-opens=java.base/sun.nio.ch=ALL-UNNAMED --add-opens=java.base/java.lang=ALL-UNNAMED --add-opens=java.base/java.util=ALL-UNNAMED"
  }'
fi

echo ">>> POST $LIVY/batches   (gluten=$GLUTEN)"
id="$(curl -sf -X POST "$LIVY/batches" \
  -H 'Content-Type: application/json' \
  -d "{\"file\":\"local:/workspace/jobs/sales_report.py\",\"name\":\"livy-sales-$GLUTEN\",\"conf\":$conf}" \
  | python3 -c 'import sys,json;print(json.load(sys.stdin)["id"])')"

echo ">>> batch id=$id — polling (Ctrl-C to stop watching; the job keeps running)"
while true; do
  state="$(curl -sf "$LIVY/batches/$id" | python3 -c 'import sys,json;print(json.load(sys.stdin)["state"])')"
  echo "    state=$state"
  case "$state" in success|dead|error) break ;; esac
  sleep 3
done

echo ">>> tail of driver log:"
curl -sf "$LIVY/batches/$id/log?from=0&size=250" \
  | python3 -c 'import sys,json;print("\n".join(json.load(sys.stdin)["log"]))'
