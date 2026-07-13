-- Exercise 4: read the plan. Run this with both vanilla and gluten and diff.
-- With Gluten you should see Velox / native / columnar operators; without it,
-- ordinary HashAggregate / FileScan nodes.
SET spark.sql.adaptive.enabled=false;

CREATE OR REPLACE TEMP VIEW sales
  USING parquet OPTIONS (path '/workspace/data/sales.parquet');

EXPLAIN FORMATTED
SELECT category, COUNT(*) AS orders, SUM(amount) AS revenue
FROM sales
GROUP BY category;
