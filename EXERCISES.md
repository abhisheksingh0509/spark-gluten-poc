# Exercises

Work through these in order. Each builds intuition about how the four tools interact.
Assumes `make up` and `make data` have run.

Golden rule for every exercise: **run it vanilla, run it with Gluten, then compare**
(the plan in the 4040/18080 *SQL* tab, and the wall-clock time).

> **Prefer PySpark?** Every SQL exercise has a DataFrame equivalent. Start
> `make connect-up`, then in `make ipython` do
> `spark = SparkSession.builder.remote("sc://localhost:15002").getOrCreate()` and run
> the same logic — it executes on the cluster **with Gluten**, and you can call
> `df.explain()` to read the plan exactly like the SQL `EXPLAIN`. See the README's
> *PySpark + uv* section.

---

## 0. Warm-up: is Gluten actually on?

```bash
make verify
```

**Look for:** native/columnar/Velox operator names in the printed plan.
**Then:** open `conf/gluten.conf` and `conf/spark-defaults.conf` side by side and make
sure you can explain every line in the Gluten block. Why does Velox need
`spark.memory.offHeap.enabled=true`?

---

## 1. Read a physical plan (the single most useful skill)

```bash
make sql-vanilla F=sql/04_explain.sql   # note the node names
make sql-gluten  F=sql/04_explain.sql   # note what changed
```

**Do:** Diff the two plans. Identify a `RowToVeloxColumnar` / `VeloxColumnarToRow`
transition in the Gluten plan.
**Explain:** Those transitions are the JVM↔native boundary. Why is a plan with *fewer*
of them generally faster?

---

## 2. Your first A/B benchmark

```bash
time make sql-vanilla F=sql/01_scan_filter_agg.sql
time make sql-gluten  F=sql/01_scan_filter_agg.sql
```

**Do:** Regenerate a bigger dataset (`make data ROWS=30000000`) and repeat.
**Question:** Does Gluten's advantage grow with data size? Why would a
scan+filter+aggregate be a *best case* for a vectorized native engine?
(Under emulation absolute numbers are noisy — focus on the *ratio* and the plan.)

---

## 3. Joins

```bash
make sql-vanilla F=sql/02_join.sql
make sql-gluten  F=sql/02_join.sql
```

**Do:** In the SQL tab, find the join operator. Is it a native (Velox) hash join under
Gluten? Look at the shuffle: with Gluten the shuffle should use the
`ColumnarShuffleManager`.
**Stretch:** Broadcast the small `customers` table — add
`--conf spark.sql.autoBroadcastJoinThreshold=10485760` — and see how the plan changes.

---

## 4. Find a fallback (where Velox gives up)

Gluten silently falls back to the JVM for operators/expressions Velox doesn't support.

```bash
make sql-gluten F=sql/03_window.sql
```

**Do:** In the plan, spot any `Column?ToRow` transition wrapping the window/rank —
that's a fallback. **Challenge:** write a query using a function you suspect is
unsupported (try some regex, some date functions, `format_number`, a UDF…) and confirm
in the plan whether it ran native or fell back. Keep a personal list of what falls back.

> Tip: a Python UDF *always* forces a fallback — the row has to cross into the JVM/Python.
> That contrast makes the boundary very visible.

---

## 5. Submit a real job with spark-submit

```bash
make report-vanilla
make report-gluten     # note the "spark.plugins = ..." line it prints
```

**Do:** Open `jobs/sales_report.py`. Add a second aggregation (e.g. p95 of `amount`
via `F.expr("percentile(amount, 0.95)")`) and check whether it stays native.

---

## 6. Drive Spark over HTTP with Livy (batch)

```bash
curl -s localhost:8998/version           # Livy is up?
make livy-batch                          # vanilla, over REST
make livy-batch-gluten                    # Gluten, over REST
```

**Do:** Read `livy/batch.sh` — see how Gluten is enabled purely through the JSON
`conf` object, no rebuild. Watch the app appear on the master UI (8080) and, after it
finishes, on the history server (18080).
**Question:** What does Livy add over plain `spark-submit`? (Think: remote clients,
multi-tenant, no local Spark install, session reuse.)

---

## 7. Livy interactive sessions

Follow `livy/session.md`: start a `pyspark` session, run a couple of statements against
`/workspace/data/sales.parquet`, read results, delete the session.
**Do:** Start one session with the Gluten `conf` and one without; run the same
statement in each and compare. (If a statement misbehaves, that's the Spark-3.5-vs-Livy
caveat — note it and switch to batch.)

---

## 8. Tune it / break it (open-ended)

- Shrink `spark.memory.offHeap.size` to `128m` in `conf/gluten.conf` and rerun a big
  aggregation. What error do you get? What does that teach you about where Velox works?
- Give the worker more cores (`WORKER_CORES` in `.env`, `make restart`) and watch task
  parallelism on the 8080 UI.
- Turn AQE off (`spark.sql.adaptive.enabled=false`) and compare the plan/shuffle
  partitions.
- Add a `spark.gluten.sql.columnar.batchSize` override and see if throughput moves.

---

## What to take away

- **Spark** decides *what* to compute (logical → physical plan).
- **Gluten** intercepts the physical plan and swaps supported operators for native ones,
  inserting row↔columnar transitions at the boundary, and **falls back** to the JVM for
  the rest.
- **Velox** is the C++ engine that executes those native operators over columnar batches.
- **Livy** is orthogonal — a REST way to submit/observe any of the above, Gluten or not.

Keep notes on: which operators went native, which fell back, and how the plan (not just
the clock) changed. That plan-reading habit is the real prize.
