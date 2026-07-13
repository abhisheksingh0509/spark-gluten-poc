# Livy interactive sessions (REST)

Livy also exposes long-lived **interactive** sessions you drive with REST calls —
like a remote REPL. Run these from the host (`jq` optional, just for pretty output).

```bash
LIVY=http://localhost:8998

# 1) Start a PySpark session (add Gluten via the "conf" object if you want).
curl -s -X POST $LIVY/sessions -H 'Content-Type: application/json' -d '{
  "kind": "pyspark",
  "conf": {
    "spark.plugins": "org.apache.gluten.GlutenPlugin",
    "spark.gluten.enabled": "true",
    "spark.shuffle.manager": "org.apache.spark.shuffle.sort.ColumnarShuffleManager",
    "spark.memory.offHeap.enabled": "true",
    "spark.memory.offHeap.size": "2g",
    "spark.driver.extraClassPath": "/opt/gluten/jars/*",
    "spark.executor.extraClassPath": "/opt/gluten/jars/*",
    "spark.driver.extraJavaOptions": "-XX:+IgnoreUnrecognizedVMOptions -Dio.netty.tryReflectionSetAccessible=true --add-opens=java.base/java.nio=ALL-UNNAMED --add-opens=java.base/sun.nio.ch=ALL-UNNAMED --add-opens=java.base/java.lang=ALL-UNNAMED --add-opens=java.base/java.util=ALL-UNNAMED",
    "spark.executor.extraJavaOptions": "-XX:+IgnoreUnrecognizedVMOptions -Dio.netty.tryReflectionSetAccessible=true --add-opens=java.base/java.nio=ALL-UNNAMED --add-opens=java.base/sun.nio.ch=ALL-UNNAMED --add-opens=java.base/java.lang=ALL-UNNAMED --add-opens=java.base/java.util=ALL-UNNAMED"
  }
}'
# -> note the "id" in the response (assume 0 below)

# 2) Wait until state = "idle"
curl -s $LIVY/sessions/0 | python3 -c 'import sys,json;print(json.load(sys.stdin)["state"])'

# 3) Submit a statement
curl -s -X POST $LIVY/sessions/0/statements -H 'Content-Type: application/json' -d '{
  "code": "df = spark.read.parquet(\"/workspace/data/sales.parquet\"); df.groupBy(\"category\").count().show()"
}'

# 4) Read the result (poll until state = "available")
curl -s $LIVY/sessions/0/statements/0

# 5) Tear it down
curl -s -X DELETE $LIVY/sessions/0
```

> **Note / caveat.** Livy 0.8.0 was released against Spark 3.3 and its interactive
> REPL touches Spark internals, so an occasional statement may misbehave against
> Spark 3.5. **Batch** submission (`livy/batch.sh`) goes through `spark-submit` and is
> version-robust — prefer it if a session acts up. Watch `docker compose logs -f livy`.
