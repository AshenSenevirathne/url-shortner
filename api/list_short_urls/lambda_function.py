"""GET /urls - list the short URLs belonging to the caller."""

import json
import logging
import os

import boto3
from boto3.dynamodb.conditions import Key

logger = logging.getLogger()
logger.setLevel("INFO")

# Module scope: created once per container and reused across invocations.
dynamodb = boto3.resource("dynamodb")
table = dynamodb.Table(os.environ["TABLE_NAME"])

# The base table is keyed by short_id, so owner lookups need this GSI.
OWNER_INDEX = "owner-index"

def lambda_handler(event, context):
    logger.info("ListUrls invoked (request_id=%s)", context.aws_request_id)

    try:
        # Scoped to the verified token, so a caller cannot read another
        # user's links by changing a parameter.
        claims = event["requestContext"]["authorizer"]["claims"]
        owner = claims["sub"]
        logger.info("Querying %s for owner=%s", OWNER_INDEX, owner)

        items = []
        query_kwargs = {
            "IndexName": OWNER_INDEX,
            "KeyConditionExpression": Key("owner").eq(owner),
        }

        # DynamoDB caps a query response at 1 MB, so follow LastEvaluatedKey
        # until the last page.
        pages = 0
        while True:
            response = table.query(**query_kwargs)
            items.extend(response.get("Items", []))
            pages += 1

            if "LastEvaluatedKey" not in response:
                break

            query_kwargs["ExclusiveStartKey"] = response["LastEvaluatedKey"]

        logger.info(
            "Found %d url(s) for owner=%s across %d page(s)", len(items), owner, pages
        )

        # The index projects ALL; return only what the UI renders.
        urls = [
            {"short_id": item["short_id"], "long_url": item["long_url"]}
            for item in items
        ]

        return {"statusCode": 200, "body": json.dumps({"urls": urls})}

    # The traceback goes to CloudWatch; the caller gets a fixed message so no
    # internal detail leaks. "message" matches what API Gateway returns for its
    # own rejections, so the client only ever reads one field.
    except Exception:
        logger.exception("Unhandled error listing short URLs")
        return {
            "statusCode": 500,
            "body": json.dumps({"message": "Internal server error."}),
        }
