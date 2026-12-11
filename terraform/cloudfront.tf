locals {
  website_origin_id = "website"
  api_origin_id     = "api"
}

# AWS managed policies, looked up by name.
data "aws_cloudfront_cache_policy" "caching_optimized" {
  name = "Managed-CachingOptimized"
}

data "aws_cloudfront_cache_policy" "caching_disabled" {
  name = "Managed-CachingDisabled"
}

# Forwards headers (incl. Authorization), query strings and cookies, but not Host,
# which API Gateway would reject.
data "aws_cloudfront_origin_request_policy" "all_viewer_except_host" {
  name = "Managed-AllViewerExceptHostHeader"
}

# Single entry point: the frontend from S3, and /urls and /r/* from API Gateway.
resource "aws_cloudfront_distribution" "website" {
  # Private S3 bucket, read through OAC.
  origin {
    origin_id                = local.website_origin_id
    domain_name              = aws_s3_bucket.website.bucket_regional_domain_name
    origin_access_control_id = aws_cloudfront_origin_access_control.website.id
  }

  # API Gateway prod stage. CloudFront adds the API key, so browsers never see it.
  origin {
    origin_id   = local.api_origin_id
    domain_name = "${aws_api_gateway_rest_api.url_shortener.id}.execute-api.${var.aws_region}.amazonaws.com"
    origin_path = "/${aws_api_gateway_stage.prod.stage_name}"

    custom_header {
      name  = "x-api-key"
      value = aws_api_gateway_api_key.cloudfront.value
    }

    custom_origin_config {
      http_port              = 80
      https_port             = 443
      origin_protocol_policy = "https-only"
      origin_ssl_protocols   = ["TLSv1.2"]
    }
  }

  enabled             = true
  is_ipv6_enabled     = true
  default_root_object = "index.html"
  web_acl_id          = aws_wafv2_web_acl.cloudfront.arn

  # Everything else: the React app, cached at the edge.
  default_cache_behavior {
    target_origin_id       = local.website_origin_id
    allowed_methods        = ["GET", "HEAD"]
    cached_methods         = ["GET", "HEAD"]
    viewer_protocol_policy = "redirect-to-https"
    compress               = true
    cache_policy_id        = data.aws_cloudfront_cache_policy.caching_optimized.id
  }

  # Short link redirects; cached at the edge (keyed on path only), since links never change.
  # No origin request policy: the Lambda needs only the path, and CloudFront still adds x-api-key.
  ordered_cache_behavior {
    path_pattern           = "/r/*"
    target_origin_id       = local.api_origin_id
    viewer_protocol_policy = "redirect-to-https"
    allowed_methods        = ["GET", "HEAD"]
    cached_methods         = ["GET", "HEAD"]
    compress               = false
    cache_policy_id        = data.aws_cloudfront_cache_policy.caching_optimized.id
  }

  # Create and list URLs; per-user data, so never cached.
  ordered_cache_behavior {
    path_pattern             = "/urls*"
    target_origin_id         = local.api_origin_id
    viewer_protocol_policy   = "redirect-to-https"
    allowed_methods          = ["DELETE", "GET", "HEAD", "OPTIONS", "PATCH", "POST", "PUT"]
    cached_methods           = ["GET", "HEAD"]
    compress                 = false
    cache_policy_id          = data.aws_cloudfront_cache_policy.caching_disabled.id
    origin_request_policy_id = data.aws_cloudfront_origin_request_policy.all_viewer_except_host.id
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  # Custom domain (apex + www) with the ACM cert, or the default *.cloudfront.net cert.
  aliases = local.domain_aliases

  dynamic "viewer_certificate" {
    for_each = local.custom_domain ? [1] : []

    content {
      acm_certificate_arn = aws_acm_certificate_validation.site[0].certificate_arn
      ssl_support_method  = "sni-only"
    }
  }

  dynamic "viewer_certificate" {
    for_each = local.custom_domain ? [] : [1]

    content {
      cloudfront_default_certificate = true
    }
  }
}

# CloudFront flat-rate Free plan, covering the distribution and its WAF.
resource "aws_pricingplanmanager_subscription" "cloudfront_free" {
  plan_family = "CloudFront"
  plan_tier   = "FREE"

  resource_arns = [
    aws_cloudfront_distribution.website.arn,
    aws_wafv2_web_acl.cloudfront.arn,
  ]
}
