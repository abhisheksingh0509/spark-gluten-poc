# Convenience wrapper around docker compose. Run `make help` for the list.
ROWS ?= 5000000

.PHONY: help build up down restart ps logs data verify \
        sql-vanilla sql-gluten report-vanilla report-gluten \
        shell pyspark livy-batch livy-batch-gluten clean \
        uv-sync local-report local-data connect-up connect-down connect-report ipython

help:  ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | \
	  awk 'BEGIN{FS=":.*?## "}{printf "  \033[36m%-18s\033[0m %s\n", $$1, $$2}'

build:            ## Build the image (downloads Spark base + Gluten + Livy)
	docker compose build

up:               ## Start the whole stack in the background
	docker compose up -d

down:             ## Stop the stack (keeps the event-log volume)
	docker compose down

restart: down up  ## Restart the stack

ps:               ## Show container status
	docker compose ps

logs:             ## Follow logs from all services
	docker compose logs -f

data:             ## Generate sample parquet (make data ROWS=20000000 for more)
	docker compose exec spark-client spark-submit /workspace/jobs/generate_data.py $(ROWS)

verify:           ## Confirm Gluten offloads operators to Velox
	docker compose exec spark-client bash /workspace/bin/verify-gluten.sh

sql-vanilla:      ## Run a query without Gluten:  make sql-vanilla F=sql/02_join.sql
	docker compose exec spark-client bash /workspace/bin/run-sql.sh vanilla /workspace/$(F)

sql-gluten:       ## Run a query with Gluten:     make sql-gluten  F=sql/02_join.sql
	docker compose exec spark-client bash /workspace/bin/run-sql.sh gluten /workspace/$(F)

report-vanilla:   ## spark-submit the report job (vanilla)
	docker compose exec spark-client spark-submit --properties-file /workspace/conf/spark-defaults.conf /workspace/jobs/sales_report.py

report-gluten:    ## spark-submit the report job (Gluten)
	docker compose exec spark-client spark-submit --properties-file /workspace/conf/gluten.conf /workspace/jobs/sales_report.py

shell:            ## Interactive spark-shell:  make shell MODE=gluten
	docker compose exec -it spark-client bash /workspace/bin/shell.sh $(or $(MODE),vanilla)

pyspark:          ## Interactive pyspark:      make pyspark MODE=gluten
	docker compose exec -it spark-client bash /workspace/bin/pyspark.sh $(or $(MODE),vanilla)

livy-batch:       ## Submit the report job via Livy REST (vanilla)
	bash livy/batch.sh off

livy-batch-gluten:## Submit the report job via Livy REST (Gluten)
	bash livy/batch.sh on

clean:            ## Stop and DELETE volumes (event logs) + generated data
	docker compose down -v
	rm -rf data/*.parquet

# ----------------------- PySpark via uv (host) -----------------------
uv-sync:          ## Create the local .venv (editor support + local runs)
	uv sync

local-data:       ## Generate a small dataset locally with uv (host Java, ./data)
	POC_SPARK_MASTER=local[*] DATA_DIR=./data uv run python jobs/generate_data.py $(or $(ROWS),200000)

local-report:     ## Run the report locally with uv (vanilla, no Gluten)
	POC_SPARK_MASTER=local[*] DATA_DIR=./data uv run python jobs/sales_report.py

ipython:          ## Local IPython with uv (import pyspark, or connect via sc://)
	uv run ipython

connect-up:       ## Start the Gluten-enabled Spark Connect server (profile: connect)
	docker compose --profile connect up -d spark-connect
	@echo "Spark Connect on sc://localhost:15002 (first start downloads packages; see 'make logs')"

connect-down:     ## Stop the Spark Connect server
	docker compose --profile connect stop spark-connect

connect-report:   ## Run the report from the host, executed on the cluster WITH Gluten
	SPARK_REMOTE=sc://localhost:15002 uv run python jobs/sales_report.py
