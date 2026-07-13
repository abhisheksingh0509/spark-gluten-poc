# Learn: why this stack, and how to get around the project

This is the "why" companion to `README.md` (the "how"). Read it once before the
exercises so the moving parts make sense.

---

## 1. What you are actually running

Four layers, each solving a different problem:

```
          HOW you submit work                      HOW work executes
   ┌─────────────────────────────┐         ┌──────────────────────────────┐
   │ spark-submit / spark-sql     │         │  Apache Spark  (JVM)         │
   │ Livy       (REST / HTTP)     │────────▶│    plans the query           │
   │ Spark Connect (gRPC client)  │         │      │                        │
   └─────────────────────────────┘         │      ▼                        │
                                            │  Gluten plugin rewrites the   │
                                            │  physical plan ──────────────▶│  Velox (native C++)
                                            │      │  (unsupported ops       │  vectorized, off-heap
                                            │      ▼   fall back to JVM)     │  columnar execution
                                            │  results                      │
                                            └──────────────────────────────┘
```

- **Spark** — decides *what* to compute (SQL/DataFrame → logical → physical plan).
- **Gluten** — a plugin that intercepts the physical plan and swaps supported
  operators for native ones, inserting row↔columnar transitions at the boundary.
- **Velox** — Meta's C++ library that actually executes those native operators.
- **Livy / Spark Connect / spark-submit** — three different *front doors* for getting
  work to Spark. This is the part the rest of the doc compares.

The key idea: **the front door and the engine are independent.** You can accelerate
with Gluten regardless of whether you submitted via `spark-submit`, Livy, or Connect.

---

## 2. Why each piece is worth learning

### Apache Spark
The baseline: a distributed engine with a mature optimizer (Catalyst) and adaptive
query execution. Everything else here either *feeds* Spark work or *speeds up* how
Spark runs it.

### Gluten + Velox — the acceleration layer
**Problem it solves:** vanilla Spark executes on the JVM. Even with whole-stage
codegen it processes data row-by-row-ish, pays JVM/GC costs, and can't use modern
CPU SIMD well.

**How it helps:** Velox is a *vectorized*, columnar, off-heap C++ engine. Gluten
offloads scans, filters, projections, aggregations, joins, etc. to it — so the hot
loop runs in native code over columnar batches (Arrow), not JVM objects.

**Why it's remarkable:** it's a **drop-in plugin**. You change *configuration*, not
your query — the exact same SQL/DataFrame code runs faster. In this project that is
literally one file swap: `conf/spark-defaults.conf` → `conf/gluten.conf`.

**The honest caveats (learn these — they matter more than the speedups):**
- **Partial offload / fallback.** Velox doesn't support every Spark expression. When
  it hits one, Gluten falls back that operator to the JVM and inserts a
  `VeloxColumnarToRow` / `RowToVeloxColumnar` transition. Too many transitions can
  make a query *slower* than vanilla. Reading the plan to spot these is the real skill
  (Exercise 4).
- **It needs off-heap memory** (`spark.memory.offHeap.enabled=true`) — Velox lives
  there, not on the JVM heap.
- **Native binaries are platform-specific.** The prebuilt bundle is x86_64 + a specific
  glibc, and compiled for **Java 17**. (This POC hit both: it runs under amd64
  emulation on Apple Silicon, and needed JDK-17 module flags — see `conf/gluten.conf`.)
- **In this POC you will NOT see big speedups** — amd64 emulation on your Mac erases
  them. Focus on the *plan changes* and *ratios*, not wall-clock.

### Apache Livy — REST in front of Spark
A long-running server that accepts jobs over HTTP and manages their lifecycle.

### Spark Connect — a thin decoupled client
Spark 3.4+ feature: the client builds an unresolved logical plan and ships it over
gRPC to a server that runs the real Spark. The client is **pure Python** — no JVM.

### uv — the Python side
Fast, reproducible env management. Because the Spark Connect client is pure Python,
`uv` + `pyspark[connect]` gives you a full local dev experience (autocomplete, lint,
notebooks) that drives the *remote* accelerated engine. That's the combination this
project is built around.

---

## 3. How this is better than conventional `spark-submit`

`spark-submit` is the classic way: package your app, hand it to the cluster, it launches
a driver, runs to completion, exits. It is excellent for **scheduled/production batch**
and it is *not going away*. But it has friction this stack removes:

| | `spark-submit` (conventional) | **Livy** | **Spark Connect** |
|---|---|---|---|
| Interface | CLI, one shot | REST / HTTP | gRPC client library |
| Client needs full Spark + JVM install | **Yes** | No (just an HTTP client) | No (thin, pure-Python) |
| Interactive / iterative | Painful (relaunch each time) | Sessions (REPL over REST) | **Yes — like a local SparkSession** |
| Submit from anywhere (app, CI, notebook, another service) | Hard | **Easy** (curl) | **Easy** (library) |
| Multiple users / apps share the cluster | Each spins its own driver | Managed sessions/batches | Multiple clients per server |
| Job status / logs | Scrape stdout / cluster UI | **REST endpoints** (`/batches/{id}`) | Client streams results |
| Decouple client & cluster lifecycle | Coupled | Decoupled | **Decoupled** |
| Best for | Production batch pipelines | Remote submission, multi-tenant gateways, web backends | Interactive dev, notebooks, embedding Spark in apps |

**In plain terms:**
- With **spark-submit** you must *be on* (or ship to) a machine that has Spark, and each
  run is a cold start. Great for a nightly job, clumsy for exploration.
- **Livy** turns "run a Spark job" into an HTTP call — so a web app, a scheduler, or a
  laptop with only `curl` can submit and poll jobs. You saw this in `livy/batch.sh`:
  Gluten was toggled purely through a JSON `conf` field, no repackaging.
- **Spark Connect** makes a *remote* cluster feel like a *local* `SparkSession`. You
  write normal PySpark in your editor, hit run, and it executes on the accelerated
  cluster — no jar to build, no JVM locally, no redeploy between iterations. This is the
  `make connect-report` / `sc://localhost:15002` path.

None of these replace the *engine* — they replace the *ergonomics of talking to it*.
And all three sit on top of the same Gluten/Velox acceleration.

**When to reach for which (rule of thumb):**
- Production batch on a schedule → **spark-submit** (or Livy batch if you need REST).
- A service/app/UI that submits Spark jobs on demand → **Livy**.
- Interactive analysis, notebooks, or embedding Spark in a Python app → **Spark Connect**.
- Any of the above, want it faster with no code change → turn on **Gluten**.

---

## 4. How to navigate this project

Read/run in this order:

1. **`README.md`** — setup, the `make` commands, web-UI ports, the vanilla-vs-Gluten
   mechanism. Start here to get the stack running (`make build && make up && make data`).
2. **`learn.md`** (this file) — the concepts above.
3. **`EXERCISES.md`** — 9 hands-on exercises. Do them in order; each says "run vanilla,
   run Gluten, compare the plan." This is where the learning actually happens.
4. **`PLAN.md`** — design decisions and *why* (why amd64, why Java 17, version choices).
   Read when you want to extend the project.

### File map

```
docker-compose.yml   The 5 core services + opt-in spark-connect. Read this to see how
                     master/worker/history/client/livy/connect are wired together.
.env                 Versions + worker sizing knobs.
docker/Dockerfile    One image = Spark base + Gluten bundle jar + Livy.

conf/spark-defaults.conf   VANILLA Spark properties.
conf/gluten.conf           SAME + the Gluten block.  ← diff these two files: that diff
                           IS "what turning on Gluten means." Note the JDK-17 java flags.
conf/livy/                 Livy server config (incl. the Java-17 --add-opens).

jobs/_spark.py       Session helper: one script, three run modes (local / connect / submit).
jobs/generate_data.py, sales_report.py   The example PySpark jobs.
sql/01..04           Example queries; 04 is the EXPLAIN one — start plan-reading there.

bin/run-sql.sh       vanilla|gluten wrapper around spark-sql (used by make sql-*).
bin/verify-gluten.sh Proves Gluten offloads (prints the native operators).
bin/shell.sh, pyspark.sh   Interactive Scala / Python shells.

livy/batch.sh        Submit a job over Livy's REST API (Gluten via a JSON conf field).
livy/session.md      Interactive Livy sessions over REST.

pyproject.toml       The uv project (pyspark[connect] + tooling).
```

### The three things to actually *look at* while running

1. **The plan.** `EXPLAIN FORMATTED` (SQL) or `df.explain()` (PySpark). Native run =
   `Columnar*` / `Velox*` nodes. Fallbacks = `*ToRow` / `RowTo*` transitions.
2. **The Spark SQL UI.** Live at http://localhost:4040 (*SQL* tab) during a job, or
   http://localhost:18080 (history server) afterwards — the DAG shows the same thing
   visually, and stage timings let you compare vanilla vs Gluten.
3. **The front door.** Run the identical logic via `spark-sql`, via `make connect-report`,
   and via `make livy-batch-gluten`. Same engine, same acceleration, three ergonomics.

### Fastest path to a "click" moment

```bash
make up                                   # stack running
make data                                 # sample parquet
make sql-vanilla F=sql/04_explain.sql     # ordinary HashAggregate / FileScan
make sql-gluten  F=sql/04_explain.sql     # Velox / Columnar nodes  ← the diff is the point
make connect-up && make connect-report    # now drive that engine from local PySpark
```

Everything after that is variations on the theme — go work through `EXERCISES.md`.
