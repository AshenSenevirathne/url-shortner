# Stores short links: short_id -> long_url, plus the owner's Cognito sub.
resource "aws_dynamodb_table" "short_urls" {
  name = var.db_name

  # On-demand: pay per request, no capacity planning.
  billing_mode = "PAY_PER_REQUEST"

  # Redirects look up a link by its short_id.
  hash_key = "short_id"

  # Only key attributes are declared; long_url needs no declaration.
  attribute {
    name = "short_id"
    type = "S"
  }

  attribute {
    name = "owner"
    type = "S"
  }

  # Lets ListUrls query a user's links by owner instead of scanning the table.
  global_secondary_index {
    name            = "owner-index"
    projection_type = "ALL" # Copy all attributes so long_url comes back too.

    key_schema {
      attribute_name = "owner"
      key_type       = "HASH"
    }

    key_schema {
      attribute_name = "short_id"
      key_type       = "RANGE"
    }
  }
}
