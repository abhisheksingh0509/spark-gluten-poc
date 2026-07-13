"""Session helper so the SAME job runs three ways without edits.

  Local (uv, host JVM, no Gluten):
      POC_SPARK_MASTER=local[*] DATA_DIR=./data  uv run python jobs/sales_report.py

  Spark Connect (local pure-python client -> cluster engine, WITH Gluten):
      SPARK_REMOTE=sc://localhost:15002          uv run python jobs/sales_report.py

  In-cluster (spark-submit, distributed, WITH Gluten):
      spark-submit --properties-file conf/gluten.conf jobs/sales_report.py
      (no env needed — master/plugins come from the submit args)
"""
import os
from pyspark.sql import SparkSession


def get_spark(app: str = "poc") -> SparkSession:
    remote = os.environ.get("SPARK_REMOTE")
    if remote:
        # Pure-python gRPC client — no local JVM required.
        return SparkSession.builder.appName(app).remote(remote).getOrCreate()

    builder = SparkSession.builder.appName(app)
    # POC_SPARK_MASTER is set only for local runs. Under spark-submit it is unset,
    # so we must NOT call .master() (that would override the submit's master).
    master = os.environ.get("POC_SPARK_MASTER")
    if master:
        builder = builder.master(master)
    return builder.getOrCreate()


def data_dir() -> str:
    """Where the parquet lives, from the POV of whoever executes the read/write.

    Defaults to the in-container path; local runs set DATA_DIR=./data.
    """
    return os.environ.get("DATA_DIR", "/workspace/data").rstrip("/")
