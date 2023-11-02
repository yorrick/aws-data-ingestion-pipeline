import json
import boto3
from botocore.auth import SigV4Auth
from botocore.awsrequest import AWSRequest
import urllib
import base64

session = boto3.Session()
X_FORWARDED_FOR_HEADER = "X-Forwarded-For"


def sign_request(request, credentials):
    """Sign AWS API request headers. Designed for origin-request Cloudfront events."""
    method = request["method"]

    headers = request["headers"]
    url = f"https://{headers['host'][0]['value']}{request['uri']}?{request['querystring']}"

    # Next line flattens the AWS headers format to python 'requests' one
    headers = {v[0]["key"]: v[0]["value"] for k, v in headers.items()}

    # We need to sign the body too
    data = base64.b64decode(request["body"]["data"])

    # This header should not be signed as it changes hop to hop
    if X_FORWARDED_FOR_HEADER in headers:
        headers.pop(X_FORWARDED_FOR_HEADER)

    # Grab the region from the lambda function URL, ex: kjh123kjhbrkj.lambda-url.eu-west-2.on.aws
    url_segments = urllib.parse.urlparse(url).netloc.split(".")
    region = url_segments[2]

    aws_request = AWSRequest(
        method=method,
        url=url,
        # query_string / params are part of the url
        params=None,
        headers=headers,
        data=data,
    )
    SigV4Auth(credentials, "lambda", region).add_auth(aws_request)
    prepped_aws_request = aws_request.prepare()

    return prepped_aws_request


def lambda_handler(event, context):
    print(event)
    cloudfront_request = event["Records"][0]["cf"]["request"]
    credentials = session.get_credentials().get_frozen_credentials()

    signed_request = sign_request(cloudfront_request, credentials)
    # cloudfront_request["headers"] = signed_request.headers
    cloudfront_request["headers"] = {
        k.lower(): [{"key": k, "value": v}] for k, v in signed_request.headers.items()
    }

    return cloudfront_request


def main():
    """
    cat cf_request_test.json | python test-braze-api-cloudfront-request-signer.py
    :return:
    """
    import requests
    import sys

    # reads a CF query origin payload from stdin
    event = json.load(sys.stdin)
    request = event["Records"][0]["cf"]["request"]

    signed_request = sign_request(
        request, session.get_credentials().get_frozen_credentials()
    )

    print(f"signed_request: {signed_request}")

    response = requests.request(
        method=signed_request.method,
        url=signed_request.url,
        data=signed_request.body,
        headers=signed_request.headers,
    )

    print(response, response.text)


if __name__ == "__main__":
    main()
