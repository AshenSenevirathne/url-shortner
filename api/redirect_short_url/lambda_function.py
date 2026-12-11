"""GET /r/{short_id} - redirect to the stored long URL.

Public route with no authorizer: short links must resolve for anyone.
"""

import logging
import os

import boto3

logger = logging.getLogger()
logger.setLevel("INFO")

# Module scope: created once per container and reused across invocations.
dynamodb = boto3.resource("dynamodb")
table = dynamodb.Table(os.environ["TABLE_NAME"])

def lambda_handler(event, context):
    logger.info("RedirectShortUrl invoked (request_id=%s)", context.aws_request_id)

    try:
        short_id = event["pathParameters"]["short_id"]
        logger.info("Looking up short_id=%s", short_id)

        # short_id is the table's partition key, so no index is involved.
        response = table.get_item(Key={"short_id": short_id})

        if "Item" in response:
            long_url = response["Item"]["long_url"]
            logger.info("Redirecting short_id=%s -> %s", short_id, long_url)

            # 301 is cached by browsers and intermediaries. Use 302 if a
            # short id ever needs to be repointed.
            return {
                "statusCode": 301,
                "headers": {"Location": long_url},
            }

        logger.info("short_id=%s not found", short_id)
        return {"statusCode": 404, "body": "Not Found"}

    # Reached directly by a browser, so the body is plain text rather than
    # JSON. The traceback stays in CloudWatch.
    except Exception:
        logger.exception("Unhandled error redirecting short URL")
        return {"statusCode": 500, "body": "Internal Server Error"}
