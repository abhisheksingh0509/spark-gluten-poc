#!/usr/bin/env bash
export SPARK_HOME=/opt/spark
export SPARK_CONF_DIR=/opt/spark/conf
export LIVY_LOG_DIR=/opt/livy/logs
export LIVY_PID_DIR=/opt/livy/logs

# Livy 0.8.0's own JVM (Jetty/Jackson) needs these module opens on Java 17.
export LIVY_SERVER_JAVA_OPTS="--add-opens=java.base/java.lang=ALL-UNNAMED \
--add-opens=java.base/java.util=ALL-UNNAMED \
--add-opens=java.base/java.nio=ALL-UNNAMED \
--add-opens=java.base/sun.nio.ch=ALL-UNNAMED \
--add-opens=java.base/java.lang.invoke=ALL-UNNAMED"
