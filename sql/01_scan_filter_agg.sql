-- Exercise 1: scan + filter + aggregation. The bread-and-butter Gluten offloads.
CREATE OR REPLACE TEMP VIEW sales
  USING parquet OPTIONS (path '/workspace/data/sales.parquet');

SELECT category,
       COUNT(*)              AS orders,
       ROUND(SUM(amount), 2) AS revenue,
       ROUND(AVG(amount), 2) AS avg_order
FROM sales
WHERE amount > 100
GROUP BY category
ORDER BY revenue DESC;
