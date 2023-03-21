#!/usr/bin/env bash

#set -e
TABLE_NAME='client_performance'
TABLE_VERSION='v2022-12-07_19-05-47.458685'

declare -a PARTITIONS=(
  "2022-12-05 07"
  "2022-12-05 08"
  "2022-12-05 09"
  "2022-12-05 10"
)


for partition in "${PARTITIONS[@]}"
do
  echo "=========================== Partition: $partition ==========================="
  partition_array=($partition)
  day="${partition_array[0]}"
  hour="${partition_array[1]}"

  echo "Removing data in s3://$BUCKET_NAME/events-compacted/$TABLE_NAME/$TABLE_VERSION/day=${day}/hour=${hour}"
  aws s3 rm --rec "s3://$BUCKET_NAME/events-compacted/$TABLE_NAME/$TABLE_VERSION/day=${day}/hour=${hour}"

  aws glue delete-table --database-name "${ENVIRONMENT_NAME}_telemetry_compaction" --name "${TABLE_NAME}_${day}__${hour}"

  aws glue delete-partition --database-name "${ENVIRONMENT_NAME}_telemetry" --table-name $TABLE_NAME --partition-values "${day},${hour}"

  aws glue create-partition --database-name "${ENVIRONMENT_NAME}_telemetry" --table-name $TABLE_NAME --partition-input '{"Values": ["'"${day}"'", "'"${hour}"'"], "StorageDescriptor": {"Location": "s3://'"$BUCKET_NAME"'/events-partitioned/'$TABLE_NAME'/'$TABLE_VERSION'/day='"${day}"'/hour='"${hour}"'/", "InputFormat": "org.apache.hadoop.mapred.TextInputFormat", "OutputFormat": "org.apache.hadoop.hive.ql.io.HiveIgnoreKeyTextOutputFormat","SerdeInfo": {"SerializationLibrary": "org.openx.data.jsonserde.JsonSerDe"}}}'
done


#
#aws glue delete-table --database-name "${ENVIRONMENT_NAME}_telemetry_compaction" --name "${TABLE_NAME}_2022-12-05__07"
#aws glue delete-table --database-name "${ENVIRONMENT_NAME}_telemetry_compaction" --name "${TABLE_NAME}_2022-12-05__08"
#aws glue delete-table --database-name "${ENVIRONMENT_NAME}_telemetry_compaction" --name "${TABLE_NAME}_2022-12-05__09"
#aws glue delete-table --database-name "${ENVIRONMENT_NAME}_telemetry_compaction" --name "${TABLE_NAME}_2022-12-05__10"
#
#
#
#aws glue create-partition --database-name "${ENVIRONMENT_NAME}_telemetry" --table-name $TABLE_NAME --partition-input '{"Values": ["2022-12-05", "07"], "StorageDescriptor": {"Location": "s3://'"$BUCKET_NAME"'/events-partitioned/'$TABLE_NAME'/'$TABLE_VERSION'/day=2022-12-05/hour=07/", "InputFormat": "org.apache.hadoop.hive.ql.io.parquet.MapredParquetInputFormat", "OutputFormat": "org.apache.hadoop.hive.ql.io.parquet.MapredParquetOutputFormat"}}'
