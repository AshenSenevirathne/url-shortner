variable "aws_region" {
  type        = string
  description = "Region for all resources. Keep us-east-1: CloudFront needs its ACM cert and WAF there."
  default     = "us-east-1"
}

variable "project" {
  type        = string
  description = "Prefix for resource names (Cognito pool, client and domain)."
  default     = "url-shortner"
}

# Database
variable "db_name" {
  type        = string
  description = "DynamoDB table name for the short links."
  default     = "url-shortener"
}

# API Gateway
variable "api_rate_limit" {
  type        = number
  description = "Steady requests per second allowed for the API key."
  default     = 50
}

variable "api_burst_limit" {
  type        = number
  description = "Maximum short burst of requests above the rate limit."
  default     = 100
}

variable "api_daily_quota" {
  type        = number
  description = "Maximum requests per day for the API key."
  default     = 5000
}

# Domain
variable "domain_name" {
  type        = string
  description = "Custom domain with an existing Route 53 hosted zone. Leave empty to use only the CloudFront URL."
  default     = "longtoshorturl.site"
}

# Website (S3)
variable "bucket_prefix" {
  type        = string
  description = "Name prefix for the S3 bucket that holds the frontend build."
  default     = "url-shortner-static-content"
}

# WAF
variable "waf_rate_limit_per_ip" {
  type        = number
  description = "Requests one IP may send in 5 minutes before WAF blocks it."
  default     = 100
}
