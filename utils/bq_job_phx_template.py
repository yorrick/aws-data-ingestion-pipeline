import sys
from awsglue.transforms import *
from awsglue.utils import getResolvedOptions
from pyspark.context import SparkContext
from awsglue.context import GlueContext
from awsglue.job import Job
from awsglue import DynamicFrame
import gs_derived


# TARGET_SOURCE_TABLE = "phx_matchmaking_server_shutdown"
# DESTINATION_PARTITION_VERSION = "v2024-04-10_14-37-43.645751"
# DATE_FILTER = "2024-04-02"

TARGET_SOURCE_TABLE = "PHX_EVENT_TYPE_HERE"
DESTINATION_PARTITION_VERSION = "PHX_PARTITION_VERSION_HERE"
DATE_FILTER = "PHX_DATE_FILTER_HERE"


def sparkSqlQuery(glueContext, query, mapping, transformation_ctx) -> DynamicFrame:
    for alias, frame in mapping.items():
        frame.toDF().createOrReplaceTempView(alias)
    result = spark.sql(query)
    return DynamicFrame.fromDF(result, glueContext, transformation_ctx)


args = getResolvedOptions(sys.argv, ["JOB_NAME"])
sc = SparkContext()
glueContext = GlueContext(sc)
spark = glueContext.spark_session
job = Job(glueContext)
job.init(args["JOB_NAME"], args)

# Script generated for node Google BigQuery
GoogleBigQuery_node1711123364260 = glueContext.create_dynamic_frame.from_options(
    connection_type="bigquery",
    connection_options={
        "connectionName": "Bigquery connection",
        "parentProject": "phx-telemetry",
        "table": f"phx-telemetry.prod.{TARGET_SOURCE_TABLE}",
    },
    transformation_ctx="GoogleBigQuery_node1711123364260",
)

# Script generated for node Filter Date
SqlQuery0 = f"""
select * from myDataSource where timestamp < '{DATE_FILTER}'
"""
FilterDate_node1711123519622 = sparkSqlQuery(
    glueContext,
    query=SqlQuery0,
    mapping={"myDataSource": GoogleBigQuery_node1711123364260},
    transformation_ctx="FilterDate_node1711123519622",
)

# Script generated for node Add Event_ID
AddEvent_ID_node1711123548316 = FilterDate_node1711123519622.gs_derived(
    colName="event_id", expr="eventid"
)

# Script generated for node Add ingest_timestamp
Addingest_timestamp_node1711123551627 = AddEvent_ID_node1711123548316.gs_derived(
    colName="ingest_timestamp", expr="timestamp"
)

# Script generated for node add day
addday_node1711123554181 = Addingest_timestamp_node1711123551627.gs_derived(
    colName="day", expr="date(ingest_timestamp)"
)

# Script generated for node add hour
addhour_node1711123784600 = addday_node1711123554181.gs_derived(
    colName="hour", expr="lpad( hour(ingest_timestamp), 2, '0' )"
)

# Script generated for node Rename Version
RenameVersion_node1712788831230 = RenameField.apply(
    frame=addhour_node1711123784600,
    old_name="version",
    new_name="game_version",
    transformation_ctx="RenameVersion_node1712788831230",
)

# Script generated for node Amazon S3
AmazonS3_node1711123808019 = glueContext.write_dynamic_frame.from_options(
    frame=RenameVersion_node1712788831230,
    connection_type="s3",
    format="json",
    connection_options={
        "path": f"s3://dauntless-prod-prod-phxlabs-telemetry/events-partitioned/{TARGET_SOURCE_TABLE}/{DESTINATION_PARTITION_VERSION}/",
        "compression": "gzip",
        "partitionKeys": ["day", "hour"],
    },
    transformation_ctx="AmazonS3_node1711123808019",
)

job.commit()
