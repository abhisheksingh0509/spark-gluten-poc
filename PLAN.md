# Creation plan & design notes

This documents *why* the POC is built the way it is — useful if you want to extend it.

## Goal

A one-command local playground to learn how **Spark → Gluten → Velox** fit together,
plus **Livy** as a REST front door, with every exercise runnable *with and without*
Gluten so the difference is visible.

## Key decisions

1. **Docker Compose, not a single mega-container.** A real (if tiny) standalone Spark
   cluster — separate master / worker / driver — so the moving parts are visible in
   the UIs and behave like production (driver↔executor networking, shuffle, etc.).

2. **One image, five roles.** `docker/Dockerfile` builds Spark base + Gluten bundle jar
   + Livy once; compose runs it as master, worker, history, client, and livy. Simpler
   than maintaining multiple Dockerfiles and guarantees the Gluten jar exists on every
   node (required for `extraClassPath` in standalone mode).

3. **`linux/amd64`, always.** The Gluten project ships a **prebuilt** Velox bundle jar
   (`gluten-velox-bundle-spark3.5_2.12-linux_amd64-1.6.0.jar`) that contains the native
   `.so`. It is **x86_64-only** — no arm64 artifact — so building Velox from source is
   the only native-arm path (hours of compilation). For a learning POC, pinning to
   amd64 and running under emulation on Apple Silicon is the right trade-off.

4. **Gluten is opt-in via a second properties file**, not baked into defaults. This is
   the pedagogical core: `conf/gluten.conf` = `conf/spark-defaults.conf` + a clearly
   marked Gluten block. `make sql-vanilla` vs `make sql-gluten` is a one-word A/B test.

5. **Event logging on + a History Server.** After a run finishes the live 4040 UI is
   gone; the history server (18080) keeps the SQL DAG so you can compare plans and
   stage timings between vanilla and Gluten runs at your leisure.

6. **Run containers as root.** Only to keep the shared `spark_events` volume writable
   across services without uid wrangling. Fine for a local POC; not a production stance.

## Version choices

| Component | Version | Why |
|-----------|---------|-----|
| Spark | 3.5.8 | Latest 3.5.x Apache image; Gluten 1.6 ships a `bin-spark-3.5` bundle. |
| Gluten | 1.6.0 | Latest release with a prebuilt Spark 3.5 Velox bundle on `dist.apache.org`. |
| Velox | (bundled) | Comes inside the Gluten bundle jar — not installed separately. |
| Livy | 0.8.0-incubating | Only release with Spark 3.x support. |
| Scala / Java | 2.12 / 17 | Livy is the `_2.12` build; Java 17 is required because the Gluten 1.6.0 prebuilt bundle jar is compiled for it (class file 61.0). |

## Build steps (what `make build` does)

1. `FROM apache/spark:3.5.8-...` (Ubuntu, Scala 2.12, Java 17).
2. `apt-get install unzip curl procps`.
3. Download `apache-gluten-1.6.0-bin-spark-3.5.tar.gz` from the Apache archive, extract
   the single bundle jar into `/opt/gluten/jars/`.
4. Download + unzip Livy `0.8.0-incubating_2.12` into `/opt/livy/`.

## Runtime wiring

- Standalone master `spark://spark-master:7077`; one worker sized from `.env`.
- Client mode: the **driver** runs in whichever container launched it
  (`spark-client` or `livy`), so each sets `spark.driver.host` to its own name so
  executors on the worker can call back.
- Gluten needs: `spark.plugins=org.apache.gluten.GlutenPlugin`, off-heap memory on,
  `ColumnarShuffleManager`, and the bundle jar on driver+executor classpath.

## Possible extensions (left as follow-ups)

- Swap standalone for a Kubernetes (kind) deployment.
- Add MinIO (S3) and read/write Parquet over `s3a://` to exercise native scan.
- Add Delta Lake or Iceberg and watch Gluten's native reader kick in.
- Add a TPC-H generator for a heavier, more realistic benchmark.
- Wire `spark.gluten.sql.columnar.backend.velox.glogSeverityLevel` to see fallbacks.
