locals {
  table_arn = aws_dynamodb_table.short_urls.arn

  # One role per Lambda, each allowed only the DynamoDB action it needs.
  lambda_roles = {
    read  = { actions = ["dynamodb:GetItem"], resources = [local.table_arn] }
    write = { actions = ["dynamodb:PutItem"], resources = [local.table_arn] }
    list  = { actions = ["dynamodb:Query"], resources = ["${local.table_arn}/index/owner-index"] }
  }
}

# Trust policy: lets the Lambda service assume these roles.
data "aws_iam_policy_document" "lambda_assume_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "lambda_dynamodb" {
  for_each = local.lambda_roles

  name               = "url-shortener-dynamodb-${each.key}-lambda-role"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume_role.json
}

# DynamoDB permissions for each role, from local.lambda_roles.
data "aws_iam_policy_document" "dynamodb_access" {
  for_each = local.lambda_roles

  statement {
    sid       = "DynamoDB${title(each.key)}"
    effect    = "Allow"
    actions   = each.value.actions
    resources = each.value.resources
  }
}

resource "aws_iam_role_policy" "dynamodb_access" {
  for_each = local.lambda_roles

  name   = "dynamodb-${each.key}"
  role   = aws_iam_role.lambda_dynamodb[each.key].id
  policy = data.aws_iam_policy_document.dynamodb_access[each.key].json
}

# Lets every Lambda write its logs to CloudWatch.
resource "aws_iam_role_policy_attachment" "lambda_logs" {
  for_each = local.lambda_roles

  role       = aws_iam_role.lambda_dynamodb[each.key].name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}
