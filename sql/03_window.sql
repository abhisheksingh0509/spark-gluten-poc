-- Exercise 3: window function (top-5 orders per category).
-- Window/rank support is a good place to watch for partial fallback to the JVM.
CREATE OR REPLACE TEMP VIEW sales
  USING parquet OPTIONS (path '/workspace/data/sales.parquet');

SELECT *
FROM (
  SELECT category, order_id, amount,
         RANK() OVER (PARTITION BY category ORDER BY amount DESC) AS rnk
  FROM sales
) ranked
WHERE rnk <= 5
ORDER BY category, rnk;
