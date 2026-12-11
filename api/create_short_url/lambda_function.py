"""POST /urls - store a long URL under a newly generated short id."""

import json
import logging
import os
import random
import string

import boto3
from botocore.exceptions import ClientError

logger = logging.getLogger()
logger.setLevel("INFO")

# Module scope: created once per container and reused across invocations.
dynamodb = boto3.resource("dynamodb")
table = dynamodb.Table(os.environ["TABLE_NAME"])

# 62^6, about 57 billion ids. Fixed length keeps generated ids from colliding
# with literal routes; custom ids would need a reserved-word check.
SHORT_ID_LENGTH = 6
SHORT_ID_ALPHABET = string.ascii_letters + string.digits

def generate_id():
    return "".join(random.choice(SHORT_ID_ALPHABET) for _ in range(SHORT_ID_LENGTH))

def lambda_handler(event, context):
    logger.info("CreateShortUrl invoked (request_id=%s)", context.aws_request_id)

    try:
        body = json.loads(event["body"])
        long_url = body["url"]

        # Identity comes from the token API Gateway's authorizer already
        # verified. Taking it from the request body would let any caller write
        # on behalf of another user.
        claims = event["requestContext"]["authorizer"]["claims"]
        owner = claims["sub"]

        short_id = generate_id()
        logger.info("Generated short_id=%s for owner=%s", short_id, owner)

        try:
            table.put_item(
                Item={
                    "short_id": short_id,
                    "owner": owner,
                    "long_url": long_url,
                },
                # Fail the write rather than overwrite an id already in use.
                ConditionExpression="attribute_not_exists(short_id)",
            )
        except ClientError as e:
            error_code = e.response["Error"]["Code"]

            # Collision on a random id: retryable, so the caller repeats it.
            if error_code == "ConditionalCheckFailedException":
                logger.warning(
                    "short_id=%s already exists; asking caller to retry", short_id
                )
                return {
                    "statusCode": 500,
                    "body": json.dumps(
                        {"message": "ID collision. Please try again."}
                    ),
                }

            raise

        logger.info("Stored short_id=%s", short_id)
        return {
            "statusCode": 200,
            "body": json.dumps(
                {
                    "message": "URL Created",
                    "short_id": short_id,
                    "original_url": long_url,
                }
            ),
        }

    # The traceback goes to CloudWatch; the caller gets a fixed message so no
    # internal detail leaks. "message" matches what API Gateway returns for its
    # own rejections, so the client only ever reads one field.
    except Exception:
        logger.exception("Unhandled error creating short URL")
        return {
            "statusCode": 500,
            "body": json.dumps({"message": "Internal server error."}),
        }
