# REST API behind CloudFront; regional since CloudFront is the edge.
resource "aws_api_gateway_rest_api" "url_shortener" {
  name = "UrlShortenerAPI"

  endpoint_configuration {
    types = ["REGIONAL"]
  }
}

# Validates the Cognito ID token sent in the Authorization header.
resource "aws_api_gateway_authorizer" "cognito" {
  name            = "cognito-authorizer"
  rest_api_id     = aws_api_gateway_rest_api.url_shortener.id
  type            = "COGNITO_USER_POOLS"
  provider_arns   = [aws_cognito_user_pool.users.arn]
  identity_source = "method.request.header.Authorization"
}

# ---------------------------------------------------------------------------
# /urls: create and list the signed-in user's links
# ---------------------------------------------------------------------------

resource "aws_api_gateway_resource" "urls" {
  rest_api_id = aws_api_gateway_rest_api.url_shortener.id
  parent_id   = aws_api_gateway_rest_api.url_shortener.root_resource_id
  path_part   = "urls"
}

# POST /urls -> CreateShortUrl
resource "aws_api_gateway_method" "create_url" {
  rest_api_id      = aws_api_gateway_rest_api.url_shortener.id
  resource_id      = aws_api_gateway_resource.urls.id
  http_method      = "POST"
  authorization    = "COGNITO_USER_POOLS"
  authorizer_id    = aws_api_gateway_authorizer.cognito.id
  api_key_required = true
}

# AWS_PROXY passes the whole request to Lambda; Lambda integrations always use POST.
resource "aws_api_gateway_integration" "create_url" {
  rest_api_id             = aws_api_gateway_rest_api.url_shortener.id
  resource_id             = aws_api_gateway_resource.urls.id
  http_method             = aws_api_gateway_method.create_url.http_method
  type                    = "AWS_PROXY"
  integration_http_method = "POST"
  uri                     = aws_lambda_function.api_handlers["CreateShortUrl"].invoke_arn
}

# GET /urls -> ListUrls
resource "aws_api_gateway_method" "list_urls" {
  rest_api_id      = aws_api_gateway_rest_api.url_shortener.id
  resource_id      = aws_api_gateway_resource.urls.id
  http_method      = "GET"
  authorization    = "COGNITO_USER_POOLS"
  authorizer_id    = aws_api_gateway_authorizer.cognito.id
  api_key_required = true
}

resource "aws_api_gateway_integration" "list_urls" {
  rest_api_id             = aws_api_gateway_rest_api.url_shortener.id
  resource_id             = aws_api_gateway_resource.urls.id
  http_method             = aws_api_gateway_method.list_urls.http_method
  type                    = "AWS_PROXY"
  integration_http_method = "POST"
  uri                     = aws_lambda_function.api_handlers["ListUrls"].invoke_arn
}

# ---------------------------------------------------------------------------
# /r/{short_id}: public redirect
# ---------------------------------------------------------------------------

resource "aws_api_gateway_resource" "redirect_prefix" {
  rest_api_id = aws_api_gateway_rest_api.url_shortener.id
  parent_id   = aws_api_gateway_rest_api.url_shortener.root_resource_id
  path_part   = "r"
}

resource "aws_api_gateway_resource" "short_id" {
  rest_api_id = aws_api_gateway_rest_api.url_shortener.id
  parent_id   = aws_api_gateway_resource.redirect_prefix.id
  path_part   = "{short_id}"
}

# GET /r/{short_id} -> RedirectShortUrl. No login, but still needs the API key.
resource "aws_api_gateway_method" "redirect" {
  rest_api_id      = aws_api_gateway_rest_api.url_shortener.id
  resource_id      = aws_api_gateway_resource.short_id.id
  http_method      = "GET"
  authorization    = "NONE"
  api_key_required = true

  request_parameters = {
    "method.request.path.short_id" = true
  }
}

resource "aws_api_gateway_integration" "redirect" {
  rest_api_id             = aws_api_gateway_rest_api.url_shortener.id
  resource_id             = aws_api_gateway_resource.short_id.id
  http_method             = aws_api_gateway_method.redirect.http_method
  type                    = "AWS_PROXY"
  integration_http_method = "POST"
  uri                     = aws_lambda_function.api_handlers["RedirectShortUrl"].invoke_arn
}

# ---------------------------------------------------------------------------
# Let API Gateway invoke each Lambda, only from its own route
# ---------------------------------------------------------------------------

resource "aws_lambda_permission" "create_url" {
  statement_id  = "AllowAPIGatewayInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.api_handlers["CreateShortUrl"].function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_api_gateway_rest_api.url_shortener.execution_arn}/*/POST/urls"
}

resource "aws_lambda_permission" "list_urls" {
  statement_id  = "AllowAPIGatewayInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.api_handlers["ListUrls"].function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_api_gateway_rest_api.url_shortener.execution_arn}/*/GET/urls"
}

resource "aws_lambda_permission" "redirect" {
  statement_id  = "AllowAPIGatewayInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.api_handlers["RedirectShortUrl"].function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_api_gateway_rest_api.url_shortener.execution_arn}/*/GET/r/*"
}

# ---------------------------------------------------------------------------
# Deployment and stage
# ---------------------------------------------------------------------------

# A snapshot of the API; redeploys when any value in triggers changes.
resource "aws_api_gateway_deployment" "current" {
  rest_api_id = aws_api_gateway_rest_api.url_shortener.id

  triggers = {
    redeployment = sha1(jsonencode([
      aws_api_gateway_resource.urls.path,
      aws_api_gateway_resource.short_id.path,

      aws_api_gateway_method.create_url.http_method,
      aws_api_gateway_method.create_url.api_key_required,
      aws_api_gateway_method.list_urls.http_method,
      aws_api_gateway_method.list_urls.api_key_required,
      aws_api_gateway_method.redirect.http_method,
      aws_api_gateway_method.redirect.api_key_required,

      aws_api_gateway_integration.create_url.uri,
      aws_api_gateway_integration.create_url.resource_id,
      aws_api_gateway_integration.list_urls.uri,
      aws_api_gateway_integration.list_urls.resource_id,
      aws_api_gateway_integration.redirect.uri,
      aws_api_gateway_integration.redirect.resource_id,
    ]))
  }

  # Create the new deployment before removing the old one, so the stage never breaks.
  lifecycle {
    create_before_destroy = true
  }

  depends_on = [
    aws_api_gateway_resource.urls,
    aws_api_gateway_resource.short_id,

    aws_api_gateway_method.create_url,
    aws_api_gateway_method.list_urls,
    aws_api_gateway_method.redirect,

    aws_api_gateway_integration.create_url,
    aws_api_gateway_integration.list_urls,
    aws_api_gateway_integration.redirect,
  ]
}

# CloudFront's API origin points at this stage (origin_path = /prod).
resource "aws_api_gateway_stage" "prod" {
  rest_api_id   = aws_api_gateway_rest_api.url_shortener.id
  deployment_id = aws_api_gateway_deployment.current.id
  stage_name    = "prod"
}

# ---------------------------------------------------------------------------
# API key: CloudFront adds it to every request, so the API is reachable only through CloudFront
# ---------------------------------------------------------------------------

# Rate limit and daily quota for the key.
resource "aws_api_gateway_usage_plan" "cloudfront" {
  name = "SafePlan"

  api_stages {
    api_id = aws_api_gateway_rest_api.url_shortener.id
    stage  = aws_api_gateway_stage.prod.stage_name
  }

  throttle_settings {
    rate_limit  = var.api_rate_limit
    burst_limit = var.api_burst_limit
  }

  quota_settings {
    limit  = var.api_daily_quota
    period = "DAY"
  }
}

resource "aws_api_gateway_api_key" "cloudfront" {
  name    = "url-shortner-ui-key"
  enabled = true
}

resource "aws_api_gateway_usage_plan_key" "cloudfront" {
  key_id        = aws_api_gateway_api_key.cloudfront.id
  key_type      = "API_KEY"
  usage_plan_id = aws_api_gateway_usage_plan.cloudfront.id
}
