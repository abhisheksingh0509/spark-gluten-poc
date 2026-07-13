"""Join + group-by report. Runs local (uv), via Spark Connect, or via spark-submit.
See jobs/_spark.py for the three ways to launch it.
"""
from pyspark.sql import functions as F
from _spark import get_spark, data_dir

spark = get_spark("sales-report")
d = data_dir()

sales = spark.read.parquet(f"{d}/sales.parquet")
cust = spark.read.parquet(f"{d}/customers.parquet")

report = (
    sales.join(cust, "customer_id")
    .groupBy("country", "category")
    .agg(F.count("*").alias("orders"),
         F.round(F.sum("amount"), 2).alias("revenue"),
         F.round(F.avg("amount"), 2).alias("avg_order"))
    .orderBy(F.desc("revenue"))
)

report.show(30, truncate=False)
try:
    print("spark.plugins =", spark.conf.get("spark.plugins"))
except Exception:
    print("spark.plugins = <none>")
spark.stop()
