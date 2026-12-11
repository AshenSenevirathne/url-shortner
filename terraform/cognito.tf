# User accounts: sign-in with email, verified by a code sent by email.
resource "aws_cognito_user_pool" "users" {
  name = "${var.project}-user-pool"

  username_attributes      = ["email"]
  auto_verified_attributes = ["email"]

  username_configuration {
    case_sensitive = false
  }

  # Cognito's built-in email sender (low daily limit; use SES for production).
  email_configuration {
    email_sending_account = "COGNITO_DEFAULT"
  }

  verification_message_template {
    default_email_option = "CONFIRM_WITH_CODE"
    email_subject        = "URL-Shortner Email Verification"
    email_message        = "Your verification code is {####}"
  }

  deletion_protection = "INACTIVE"
}

# The React app's client: public (no secret), uses authorization code + PKCE.
resource "aws_cognito_user_pool_client" "web_app" {
  name         = "${var.project}-app-client"
  user_pool_id = aws_cognito_user_pool.users.id

  generate_secret = false

  explicit_auth_flows = [
    "ALLOW_USER_SRP_AUTH",
    "ALLOW_REFRESH_TOKEN_AUTH",
  ]

  # Don't reveal whether an email is registered.
  prevent_user_existence_errors = "ENABLED"

  access_token_validity  = 60
  id_token_validity      = 60
  refresh_token_validity = 30
  token_validity_units {
    access_token  = "minutes"
    id_token      = "minutes"
    refresh_token = "days"
  }

  allowed_oauth_flows_user_pool_client = true
  allowed_oauth_flows                  = ["code"]
  allowed_oauth_scopes                 = ["openid", "email", "profile"]
  supported_identity_providers         = ["COGNITO"]

  # Custom domain if set, otherwise the CloudFront URL (see domain.tf).
  callback_urls = [local.site_url]
  logout_urls   = [local.site_url]
}

# Random suffix so the Cognito domain prefix is globally unique.
resource "random_string" "cognito_domain_suffix" {
  length  = 8
  special = false
  upper   = false
}

# Hosted login domain: auth-<project>-<suffix>.auth.<region>.amazoncognito.com
resource "aws_cognito_user_pool_domain" "hosted_login" {
  domain                = "auth-${var.project}-${random_string.cognito_domain_suffix.result}"
  user_pool_id          = aws_cognito_user_pool.users.id
  managed_login_version = 2
}

# Default look for the managed login pages.
resource "aws_cognito_managed_login_branding" "web_app" {
  user_pool_id = aws_cognito_user_pool.users.id
  client_id    = aws_cognito_user_pool_client.web_app.id

  use_cognito_provided_values = true
}
