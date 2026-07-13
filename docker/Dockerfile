# syntax=docker/dockerfile:1
#
# One image, three roles: Spark (master/worker/history/client) + Livy REST server.
# Pinned to linux/amd64 because the prebuilt Gluten/Velox bundle jar is x86_64-only.
#
ARG SPARK_IMAGE_TAG=3.5.8-scala2.12-java11-python3-ubuntu
FROM --platform=linux/amd64 apache/spark:${SPARK_IMAGE_TAG}

ARG GLUTEN_VERSION=1.6.0
ARG LIVY_VERSION=0.8.0-incubating

USER root

RUN apt-get update \
 && apt-get install -y --no-install-recommends unzip curl procps \
 && rm -rf /var/lib/apt/lists/*

# ---------------------------------------------------------------------------
# Apache Gluten (Velox backend) — prebuilt "bundle" jar (native libs + JVM glue)
# ---------------------------------------------------------------------------
RUN set -eux; \
    mkdir -p /opt/gluten/jars; \
    curl -fSL -o /tmp/gluten.tar.gz \
      "https://archive.apache.org/dist/gluten/${GLUTEN_VERSION}/apache-gluten-${GLUTEN_VERSION}-bin-spark-3.5.tar.gz"; \
    tar -xzf /tmp/gluten.tar.gz -C /tmp; \
    cp /tmp/gluten-velox-bundle-*.jar /opt/gluten/jars/; \
    rm -f /tmp/gluten.tar.gz /tmp/gluten-velox-bundle-*.jar /tmp/DISCLAIMER; \
    ls -lh /opt/gluten/jars

# ---------------------------------------------------------------------------
# Apache Livy — REST interface for Spark
# ---------------------------------------------------------------------------
RUN set -eux; \
    curl -fSL -o /tmp/livy.zip \
      "https://archive.apache.org/dist/incubator/livy/${LIVY_VERSION}/apache-livy-${LIVY_VERSION}_2.12-bin.zip"; \
    unzip -q /tmp/livy.zip -d /opt; \
    mv "/opt/apache-livy-${LIVY_VERSION}_2.12-bin" /opt/livy; \
    mkdir -p /opt/livy/logs; \
    rm -f /tmp/livy.zip

ENV SPARK_HOME=/opt/spark \
    LIVY_HOME=/opt/livy \
    PATH=/opt/spark/bin:/opt/spark/sbin:/opt/livy/bin:$PATH

WORKDIR /workspace
