import boto3
import logging

# Set up logging
logger = logging.getLogger()
logger.setLevel(logging.INFO)

# Set up the QuickSight client
QS_CLIENT = boto3.client('quicksight')

# The name of the QuickSight group to add new users to
GROUP_NAME = 'all_staff'
ACCT_MAP = {
    'analytics': '699244842232'
}


def add_users_to_group(user_list, target_account, group_name):
    total_users = len(user_list)

    for i, each_user in enumerate(user_list, start=1):
        # add each user to the group
        print(f"adding {each_user['UserName']} to {group_name}... [{i}/{total_users}]")
        QS_CLIENT.create_group_membership(
            MemberName=each_user['UserName'],
            GroupName=group_name,
            AwsAccountId=ACCT_MAP[target_account],
            Namespace='default'
        )

    # done


def add_all_to_group(target_account='analytics', group_name='all_staff'):
    """
    Function to add all members of a QS account to a specified group
    :return:
    """

    # get all users
    response = QS_CLIENT.list_users(
        AwsAccountId=ACCT_MAP[target_account],
        Namespace='default'
    )

    # print(json.dumps(response, default=datetime.isoformat))

    user_list = response['UserList']
    print(f"found {len(user_list)} users in QS")

    # how many users are in the group?
    response = QS_CLIENT.list_group_memberships(
        GroupName=group_name,
        AwsAccountId=ACCT_MAP[target_account],
        Namespace='default'
    )
    group_members = response['GroupMemberList']
    print(f"found {len(group_members)} users in group {group_name}")

    filtered_user_list = [
        u for u in user_list if u['UserName'] not in [g['MemberName'] for g in group_members]
    ]

    if len(filtered_user_list) == 0:
        print("no users to add to group")
        return

    print(f"adding {len(filtered_user_list)} users to group {group_name}")

    add_users_to_group(filtered_user_list, target_account, group_name)


def lambda_handler(event, context):
    add_all_to_group(
        target_account='analytics',
        group_name=GROUP_NAME
    )

    # Return a success response to EventBridge
    return {
        'statusCode': 200,
        'body': 'Success'
    }

