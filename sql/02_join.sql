-- Exercise 2: hash join + group-by across two tables.
CREATE OR REPLACE TEMP VIEW sales
  USING parquet OPTIONS (path '/workspace/data/sales.parquet');
CREATE OR REPLACE TEMP VIEW customers
  USING parquet OPTIONS (path '/workspace/data/customers.parquet');

SELECT c.country, c.segment,
       COUNT(*)                AS orders,
       ROUND(SUM(s.amount), 2) AS revenue
FROM sales s
JOIN customers c ON s.customer_id = c.customer_id
GROUP BY c.country, c.segment
ORDER BY revenue DESC;
