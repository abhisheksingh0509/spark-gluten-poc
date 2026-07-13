"""Generate synthetic Parquet datasets. Runs local (uv), via Connect, or spark-submit.

    # in-cluster (writes to the shared ./data volume):
    spark-submit /workspace/jobs/generate_data.py [num_sales_rows]

    # local (writes ./data on the host):
    POC_SPARK_MASTER=local[*] DATA_DIR=./data uv run python jobs/generate_data.py 200000
"""
import sys
from pyspark.sql import functions as F
from _spark import get_spark, data_dir

rows = int(sys.argv[1]) if len(sys.argv) > 1 else 5_000_000

spark = get_spark("gen-data")
d = data_dir()

countries = ["SE", "US", "DE", "IN", "BR", "JP", "FR", "GB"]
categories = ["books", "toys", "food", "tech", "home", "garden"]

customers = (
    spark.range(0, 50_000)
    .withColumnRenamed("id", "customer_id")
    .withColumn("country",
                F.element_at(F.array(*[F.lit(c) for c in countries]),
                             (F.col("customer_id") % len(countries) + 1).cast("int")))
    .withColumn("segment",
                F.when(F.col("customer_id") % 3 == 0, "enterprise")
                 .when(F.col("customer_id") % 3 == 1, "smb")
                 .otherwise("consumer"))
)
customers.write.mode("overwrite").parquet(f"{d}/customers.parquet")

sales = (
    spark.range(0, rows)
    .withColumnRenamed("id", "order_id")
    .withColumn("customer_id", (F.rand(seed=1) * 50_000).cast("long"))
    .withColumn("amount", F.round(F.rand(seed=2) * 1000, 2))
    .withColumn("quantity", (F.rand(seed=3) * 10 + 1).cast("int"))
    .withColumn("ts", (F.lit(1_700_000_000) + (F.rand(seed=4) * 31_536_000).cast("long")).cast("timestamp"))
    .withColumn("category",
                F.element_at(F.array(*[F.lit(c) for c in categories]),
                             (F.col("order_id") % len(categories) + 1).cast("int")))
)
sales.write.mode("overwrite").parquet(f"{d}/sales.parquet")

print(f"Wrote {rows:,} sales rows and 50,000 customers to {d}/")
spark.stop()
