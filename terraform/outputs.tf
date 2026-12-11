output "aws_region" {
  description = "Region the stack is deployed in (VITE_COGNITO_REGION)."
  value       = var.aws_region
}

# IAM
output "lambda_role_arns" {
  description = "Lambda execution role ARNs, keyed by access level (read, write, list)."
  value       = { for k, r in aws_iam_role.lambda_dynamodb : k => r.arn }
}

# Cognito
output "user_pool_id" {
  description = "Cognito user pool ID (VITE_COGNITO_USER_POOL_ID)."
  value       = aws_cognito_user_pool.users.id
}

output "user_pool_arn" {
  description = "Cognito user pool ARN."
  value       = aws_cognito_user_pool.users.arn
}

output "app_client_id" {
  description = "Cognito app client ID for the frontend (VITE_COGNITO_CLIENT_ID)."
  value       = aws_cognito_user_pool_client.web_app.id
}

output "hosted_ui_url" {
  description = "Cognito managed login base URL."
  value       = "https://${aws_cognito_user_pool_domain.hosted_login.domain}.auth.${var.aws_region}.amazoncognito.com"
}

# Website (S3 + CloudFront)
output "bucket" {
  description = "S3 bucket to upload the frontend build to."
  value       = aws_s3_bucket.website.id
}

output "distribution_id" {
  description = "CloudFront distribution ID, for cache invalidation after a frontend deploy."
  value       = aws_cloudfront_distribution.website.id
}

output "cloudfront_url" {
  description = "Default CloudFront URL."
  value       = "https://${aws_cloudfront_distribution.website.domain_name}/"
}

output "site_url" {
  description = "Public URL of the app (VITE_COGNITO_REDIRECT_URI and VITE_COGNITO_SIGN_OUT_URI)."
  value       = local.site_url
}
