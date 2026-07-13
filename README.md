# Spark + Gluten/Velox + Livy — a hands-on POC

A small, self-contained Docker stack for playing with four technologies and, most
importantly, seeing how they fit together:

| Tool | What it is | Role here |
|------|-----------|-----------|
| **Apache Spark** | Distributed SQL / dataframe engine (JVM). | The cluster you submit work to. |
| **Velox** | Meta's C++ vectorized execution library. | The native engine that actually crunches the data. |
| **Apache Gluten** | Middle layer that offloads Spark SQL operators to a native backend. | Rewrites Spark's physical plan to run on Velox instead of the JVM. |
| **Apache Livy** | REST server in front of Spark. | Submit/observe jobs over HTTP instead of a shell. |

The mental model:

```
   you ──spark-submit / spark-sql──┐
   you ──HTTP──▶ Livy ─────────────┤
                                   ▼
                            Spark driver ── plans query ──▶ Gluten plugin
                                   │                          rewrites plan
                                   ▼                               │
                            Spark executors  ── run operators ──▶ Velox (native C++)
                                   │                          (falls back to JVM
                                   ▼                           for unsupported ops)
                            results / Parquet
```

Gluten is **opt-in** in this setup (a separate properties file), so every exercise
can be run *twice* — vanilla Spark vs. Gluten+Velox — and compared.

---

## Prerequisites

- Docker Desktop (Compose v2). Give it **≥ 8 GB RAM** (Settings → Resources).
- ~4 GB disk for images + Gluten/Livy downloads.
- **Apple Silicon note:** the Gluten/Velox prebuilt bundle is **x86_64 only**, so the
  whole stack is pinned to `linux/amd64` and runs under emulation. It works, just
  slower — fine for learning. (Everything below already accounts for this.)

## Quickstart

```bash
cd spark-gluten-poc

make build          # first time: pulls Spark base, downloads Gluten + Livy (~5–15 min under emulation)
make up             # start master, worker, history, client, livy
make ps             # everything should be "running" (livy becomes healthy after ~30s)

make data           # generate sample parquet (5M sales rows). ROWS=20000000 for more.
make verify         # prove Gluten is offloading operators to Velox

# A/B the same query:
make sql-vanilla F=sql/01_scan_filter_agg.sql
make sql-gluten  F=sql/01_scan_filter_agg.sql
```

Then read [`learn.md`](learn.md) for the concepts (why this stack beats plain
`spark-submit`), open the UIs, and work through [`EXERCISES.md`](EXERCISES.md).

## PySpark + uv (recommended if you live in Python)

The jobs are **PySpark** (`jobs/*.py`); `bin/shell.sh` is just an optional Scala
`spark-shell`. A local [uv](https://docs.astral.sh/uv/) project gives you editor
support and lets you run the **same** script three ways:

```bash
make uv-sync        # create .venv with pyspark 3.5.8 + tooling (one time)
```

| Way | Command | Engine | Gluten? | Needs host Java? |
|-----|---------|--------|---------|------------------|
| **Local** | `make local-report` | `local[*]` in your venv | ❌ (native lib is amd64) | ✅ |
| **Spark Connect** | `make connect-up` then `make connect-report` | containerized cluster | ✅ **yes** | ❌ (pure-python gRPC client) |
| **In-cluster** | `make report-gluten` | distributed cluster | ✅ yes | ❌ (runs in container) |

The magic is `jobs/_spark.py`: it reads `SPARK_REMOTE` / `POC_SPARK_MASTER` / `DATA_DIR`
env vars so one script adapts to all three. Typical loop:

```bash
make local-data                    # small ./data locally (fast, no Docker)
make local-report                  # iterate on logic in pure PySpark
make connect-up                    # start the Gluten Spark Connect server (once)
make connect-report                # now the SAME code runs on Velox
```

From a REPL / notebook, connect with a one-liner (no local JVM needed):

```python
from pyspark.sql import SparkSession
spark = SparkSession.builder.remote("sc://localhost:15002").getOrCreate()
spark.read.parquet("/workspace/data/sales.parquet").groupBy("category").count().show()
```

> `local[*]` reads `./data` on your Mac; **Spark Connect and in-cluster read
> `/workspace/data` inside the container** — but that's the *same* `./data` folder
> (it's bind-mounted), so `make data` / `make local-data` populate both.

## Web UIs

| URL | What |
|-----|------|
| http://localhost:8080  | Spark **master** (workers, running apps) |
| http://localhost:8081  | Spark **worker** |
| http://localhost:4040  | **Live driver UI** (only while a job runs) — the *SQL* tab shows the DAG |
| http://localhost:18080 | **History server** — same SQL DAGs for *finished* apps (best for A/B) |
| http://localhost:8998  | **Livy** REST (`/version`, `/batches`, `/sessions`) |

## How "vanilla vs. Gluten" works

Two self-contained Spark properties files — diff them to see exactly what changes:

- `conf/spark-defaults.conf` — plain Spark.
- `conf/gluten.conf` — same, **plus** the Gluten block (plugin, off-heap memory,
  columnar shuffle manager, and the bundle jar on the classpath).

Everything picks a side by choosing a file:
`spark-sql --properties-file conf/gluten.conf ...`, and the `make sql-gluten` /
`make sql-vanilla` targets just wrap that.

## Common commands

```bash
make help            # list every target
make shell MODE=gluten     # interactive spark-shell (Scala)
make pyspark MODE=gluten   # interactive PySpark
make report-gluten         # spark-submit jobs/sales_report.py with Velox
make livy-batch-gluten     # same job, but submitted over HTTP via Livy
make logs                  # tail all container logs
make down                  # stop      |   make clean = stop + delete volumes/data
```

Or skip `make` and drive it directly:

```bash
docker compose exec spark-client spark-sql --properties-file /workspace/conf/gluten.conf \
  -e "SELECT count(*) FROM parquet.\`/workspace/data/sales.parquet\`"
```

## Layout

```
docker/Dockerfile        one image: Spark base + Gluten bundle jar + Livy
docker-compose.yml       5 services (master, worker, history, client, livy)
.env                     versions + worker sizing
conf/spark-defaults.conf vanilla Spark properties
conf/gluten.conf         Gluten+Velox properties (diff against the above)
conf/livy/               livy.conf, livy-env.sh, log4j.properties
bin/                     run-sql.sh, shell.sh, pyspark.sh, verify-gluten.sh
jobs/                    generate_data.py, sales_report.py
sql/                     01..04 example queries
livy/                    batch.sh (REST batch) + session.md (REST sessions)
data/                    generated parquet (gitignored)
```

## Troubleshooting

- **`make verify` fails / no native operators.** Check `docker compose logs spark-worker`
  for a Gluten classloading error and confirm `spark.memory.offHeap.enabled=true`
  (Velox needs off-heap memory). Confirm the jar exists:
  `docker compose exec spark-client ls -lh /opt/gluten/jars`.
- **Executor "lost" / OOM.** Lower `spark.executor.memory` / `spark.memory.offHeap.size`
  in the conf files, or raise `WORKER_MEMORY` in `.env` and Docker Desktop's RAM.
- **Job hangs in "WAITING".** No worker registered — check `make ps` and the master
  UI (8080). Restart with `make restart`.
- **Everything is slow.** Expected: amd64 emulation on Apple Silicon. Use smaller
  `ROWS` when generating data.
- **Livy session errors.** Prefer batch mode; see the caveat in `livy/session.md`.

## Versions

Spark `3.5.8` · Gluten `1.6.0` (Velox) · Livy `0.8.0-incubating` · Scala 2.12 · Java 17.
(Java 17 is required — the Gluten 1.6.0 bundle jar is compiled for it.)
Bump them in `.env` (Gluten/Spark must stay compatible — Gluten builds a bundle per
Spark minor, e.g. `bin-spark-3.5`).
