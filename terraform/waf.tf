# Firewall in front of CloudFront; CLOUDFRONT scope means it lives in us-east-1.
resource "aws_wafv2_web_acl" "cloudfront" {
  name  = "url-shortner-waf"
  scope = "CLOUDFRONT"

  # Allow anything no rule blocks.
  default_action {
    allow {}
  }

  # Block an IP that sends too many requests in 5 minutes.
  rule {
    name     = "rate-limit-per-ip"
    priority = 0
    action {
      block {}
    }
    statement {
      rate_based_statement {
        limit                 = var.waf_rate_limit_per_ip
        aggregate_key_type    = "IP"
        evaluation_window_sec = 300
      }
    }
    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "rate-limit-per-ip"
      sampled_requests_enabled   = true
    }
  }

  # AWS managed rules below. override_action none = use each group's own actions.

  # Blocks IPs known for bots and attacks.
  rule {
    name     = "aws-ip-reputation"
    priority = 1
    override_action {
      none {}
    }
    statement {
      managed_rule_group_statement {
        vendor_name = "AWS"
        name        = "AWSManagedRulesAmazonIpReputationList"
      }
    }
    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "aws-ip-reputation"
      sampled_requests_enabled   = true
    }
  }

  # Common web exploits (OWASP Top 10 style).
  rule {
    name     = "aws-common"
    priority = 2
    override_action {
      none {}
    }
    statement {
      managed_rule_group_statement {
        vendor_name = "AWS"
        name        = "AWSManagedRulesCommonRuleSet"
      }
    }
    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "aws-common"
      sampled_requests_enabled   = true
    }
  }

  # Request patterns known to be malicious (e.g. Log4j exploits).
  rule {
    name     = "aws-known-bad-inputs"
    priority = 3
    override_action {
      none {}
    }
    statement {
      managed_rule_group_statement {
        vendor_name = "AWS"
        name        = "AWSManagedRulesKnownBadInputsRuleSet"
      }
    }
    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "aws-known-bad-inputs"
      sampled_requests_enabled   = true
    }
  }

  # Metrics for the web ACL as a whole.
  visibility_config {
    cloudwatch_metrics_enabled = true
    metric_name                = "url-shortner-waf-acl"
    sampled_requests_enabled   = true
  }
}
