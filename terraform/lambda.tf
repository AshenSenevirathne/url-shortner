locals {
  # Function name => source folder under api/ and the IAM role it runs as (iam.tf).
  lambda_functions = {
    CreateShortUrl = {
      dir      = "create_short_url"
      iam_role = "write"
    }
    RedirectShortUrl = {
      dir      = "redirect_short_url"
      iam_role = "read"
    }
    ListUrls = {
      dir      = "list_short_urls"
      iam_role = "list"
    }
  }
}

# Zips each function's source folder for upload.
data "archive_file" "lambda_zip" {
  for_each = local.lambda_functions

  type        = "zip"
  source_dir  = "${path.module}/../api/${each.value.dir}"
  output_path = "${path.module}/build/${each.value.dir}.zip"
}

# Log groups with a 7-day retention.
resource "aws_cloudwatch_log_group" "lambda_logs" {
  for_each = local.lambda_functions

  name              = "/aws/lambda/url-shortener-${each.key}"
  retention_in_days = 7
}

resource "aws_lambda_function" "api_handlers" {
  for_each = local.lambda_functions

  function_name = each.key
  runtime       = "python3.14"
  handler       = "lambda_function.lambda_handler"
  role          = aws_iam_role.lambda_dynamodb[each.value.iam_role].arn
  filename      = data.archive_file.lambda_zip[each.key].output_path

  # Redeploys the function whenever its code changes.
  source_code_hash = data.archive_file.lambda_zip[each.key].output_base64sha256

  environment {
    variables = {
      TABLE_NAME = aws_dynamodb_table.short_urls.name
    }
  }

  # Send logs to the log group above instead of the default /aws/lambda/<name>.
  logging_config {
    log_format = "Text"
    log_group  = aws_cloudwatch_log_group.lambda_logs[each.key].name
  }

  # Permissions and log group must exist before the function first runs.
  depends_on = [
    aws_iam_role_policy.dynamodb_access,
    aws_iam_role_policy_attachment.lambda_logs,
    aws_cloudwatch_log_group.lambda_logs
  ]
}
