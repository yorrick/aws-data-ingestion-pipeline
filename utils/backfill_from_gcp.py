"""
Steps:
    -> get the table name
    -> find the location in S3
    -> delete everything earlier than some date <- manual
    -> update the parameters for the script
    -> upload the script to S3: s3://aws-glue-assets-211125758992-us-east-1/scripts/
    -> create a new glue job using that script

"""

import boto3
import os
import datetime as dt

TARGET_BUCKET = 'dauntless-prod-prod-phxlabs-telemetry'
GLUE_SCRIPTS_LOCATION = 'scripts'
GLUE_SCRIPTS_BUCKET = 'aws-glue-assets-211125758992-us-east-1'
# DATE_FILTER_OVERRIDE = '2024-04-11'
DATE_FILTER_OVERRIDE = None  # if you've already deleted data in S3, use the override.

TELEMETRY_ROOT = f'events-partitioned'

TARGETS = [
    # "phx_matchmaking_server_shutdown",
    "chat_sent_room",
    "chat_sent_private",
    # "economy_transaction_item_detail",  # this one is very expensive.
    # "slayer_link_opened",
    # "phx_guild_v2_guild_change",
    # "player_bug",
    # "report_a_player",
]

BOTO_SESSION = boto3.Session(
    region_name='us-east-1'
)
S3_CLIENT = BOTO_SESSION.client('s3')
GLUE_CLIENT = BOTO_SESSION.client('glue')

BASE_DIR = os.path.abspath(os.path.dirname(__file__))


def replace_text_in_file(file_path, old_texts, new_texts, out_path):
    # Read the file
    with open(file_path, 'r') as file:
        file_content = file.read()

    # Replace the old_text with new_text
    new_content = file_content
    for old_text, new_text in zip(old_texts, new_texts):
        new_content = new_content.replace(old_text, new_text)

    # Write the new content back to the file
    with open(out_path, 'w') as file:
        file.write(new_content)


def get_common_prefixes(bucket, prefix):
    response = S3_CLIENT.list_objects_v2(
        Bucket=bucket,
        Prefix=prefix,
        Delimiter='/'
    )
    partitions = []
    if 'CommonPrefixes' in response:
        for obj in response['CommonPrefixes']:
            # print(obj['Prefix'])
            partition = obj['Prefix'].split('/')[-2]
            partitions.append(partition)

    if not partitions:
        raise ValueError('No partitions found for the event')

    return partitions


def find_newest_partition(event_name):

    # list partitions available as s3 prefix:
    target_prefix = f'{TELEMETRY_ROOT}/{event_name}/'

    partitions = get_common_prefixes(TARGET_BUCKET, target_prefix)

    # timestamp format is 'v2024-04-10_14-37-43.645751'
    partitions.sort(
        key=lambda x: dt.datetime.strptime(x, 'v%Y-%m-%d_%H-%M-%S.%f'),
        reverse=True
    )

    return partitions[0]


def find_oldest_date_partition(event_name, partition_date):

    target_prefix = f'{TELEMETRY_ROOT}/{event_name}/{partition_date}/'

    partitions = get_common_prefixes(TARGET_BUCKET, target_prefix)

    partitions.sort(
        key=lambda x: dt.datetime.strptime(x, 'day=%Y-%m-%d'),
        reverse=False
    )
    # print(partitions)
    oldest = partitions[0]
    return oldest


def backfill_event(target_event_name):

    print('---> finding partition')
    # get our partition date
    partition_date = find_newest_partition(target_event_name)

    print(f'---> found partition: {partition_date}')

    # print out a manual ls command:
    print(
        (
            f'\t ls command: '
            f'aws s3 ls s3://dauntless-prod-prod-phxlabs-telemetry/events-partitioned/'
            f'{target_event_name}/{partition_date}/'
        )
    )

    print('---> finding date filter')
    oldest = find_oldest_date_partition(target_event_name, partition_date)

    date_filter = (
            dt.datetime.strptime(oldest, 'day=%Y-%m-%d') +
            dt.timedelta(days=1)
    ).strftime(
        '%Y-%m-%d'
    )
    date_filter = DATE_FILTER_OVERRIDE or date_filter

    # our script will only include data in gcp earlier than this date:
    print(f'---> found date filter: {date_filter}')

    # print out a manual rm command:
    if not DATE_FILTER_OVERRIDE:
        print(
            (
                f'\t rm command: '
                f'aws s3 rm --recursive s3://dauntless-prod-prod-phxlabs-telemetry/events-partitioned/'
                f'{target_event_name}/{partition_date}/{oldest}/'
            )
        )

    # replace from the template and write out our script
    source_template_path = os.path.join(BASE_DIR, 'bq_job_phx_template.py')
    target_output_path = os.path.join(BASE_DIR, f'bq_job_{target_event_name}.py')

    replacements = [
        ('PHX_EVENT_TYPE_HERE', target_event_name),
        ('PHX_PARTITION_VERSION_HERE', partition_date),
        ('PHX_DATE_FILTER_HERE', date_filter)
    ]

    print('---> replacing template')
    replace_text_in_file(
        source_template_path,
        [r[0] for r in replacements],
        [r[1] for r in replacements],
        out_path=target_output_path
    )

    # upload the script to S3
    print('---> uploading template')
    script_name = os.path.basename(target_output_path)
    script_s3_path = f'{GLUE_SCRIPTS_LOCATION}/{script_name}'
    S3_CLIENT.upload_file(
        target_output_path,
        GLUE_SCRIPTS_BUCKET,
        script_s3_path
    )

    # create a new glue job using that script
    job_name = f'gcp_backfill_{target_event_name}'

    print('---> creating job')

    create_job_params = {
        'Name': job_name,
        'Role': "arn:aws:iam::211125758992:role/bq_glue_role",
        'GlueVersion': "4.0",
        'Command': {
            'Name': 'glueetl',
            'ScriptLocation': f's3://{GLUE_SCRIPTS_BUCKET}/{script_s3_path}'
        },
        'DefaultArguments': {
            '--extra-py-files': (
                's3://aws-glue-studio-transforms-510798373988-prod-us-east-1/gs_common.py,'
                's3://aws-glue-studio-transforms-510798373988-prod-us-east-1/gs_derived.py'
            ),
            '--enable-metrics': 'true',
            '--enable-observability-metrics': 'true',
            '--enable-spark-ui': 'true',
            '--spark-event-logs-path': f's3://{GLUE_SCRIPTS_BUCKET}/spark_logs/',
            '--TempDir': f's3://{GLUE_SCRIPTS_BUCKET}/temp/'

        },
        'WorkerType': 'G.2X',
        'NumberOfWorkers': 5,
        'Connections': {
            'Connections': [
                'Bigquery connection',
            ]
        }
    }

    try:
        response = GLUE_CLIENT.create_job(**create_job_params)

    except GLUE_CLIENT.exceptions.IdempotentParameterMismatchException as err:
        print(f'Job already exists: {job_name}.  Deleting...')
        # delete the job
        response = GLUE_CLIENT.delete_job(JobName=job_name)
        print(response)

        # create the job again
        response = GLUE_CLIENT.create_job(**create_job_params)

    print(response)


def main():

    for each_target in TARGETS:
        print(f'-> setting up backfill job for: {each_target}')
        backfill_event(each_target)
        # break

    print('-> all done')


if __name__ == "__main__":
    main()






















