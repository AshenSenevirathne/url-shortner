locals {
  # Set domain_name to "" to skip the custom domain and use only CloudFront's URL.
  custom_domain = var.domain_name != ""

  # Hostnames CloudFront answers on: the apex and www.
  domain_aliases = local.custom_domain ? [
    var.domain_name,
    "www.${var.domain_name}",
  ] : []

  # Public URL of the app: custom domain if set, otherwise CloudFront.
  site_url = local.custom_domain ? "https://${var.domain_name}/" : "https://${aws_cloudfront_distribution.website.domain_name}/"
}

# Existing public hosted zone for the domain (not created here).
data "aws_route53_zone" "site" {
  count = local.custom_domain ? 1 : 0

  name         = var.domain_name
  private_zone = false
}

# TLS certificate for CloudFront; must be in us-east-1.
resource "aws_acm_certificate" "site" {
  count = local.custom_domain ? 1 : 0

  domain_name               = var.domain_name
  subject_alternative_names = ["www.${var.domain_name}"]
  validation_method         = "DNS"

  # Issue the replacement before deleting the old one, so CloudFront always has a cert.
  lifecycle {
    create_before_destroy = true
  }
}

# DNS records ACM checks to prove we own the domain.
resource "aws_route53_record" "cert_validation" {
  for_each = local.custom_domain ? {
    for option in aws_acm_certificate.site[0].domain_validation_options :
    option.domain_name => {
      name   = option.resource_record_name
      type   = option.resource_record_type
      record = option.resource_record_value
    }
  } : {}

  zone_id = data.aws_route53_zone.site[0].zone_id
  name    = each.value.name
  type    = each.value.type
  records = [each.value.record]
  ttl     = 60

  allow_overwrite = true
}

# Waits until the certificate is issued.
resource "aws_acm_certificate_validation" "site" {
  count = local.custom_domain ? 1 : 0

  certificate_arn         = aws_acm_certificate.site[0].arn
  validation_record_fqdns = [for record in aws_route53_record.cert_validation : record.fqdn]
}

# Alias records pointing the apex and www at CloudFront (IPv4 and IPv6).
resource "aws_route53_record" "site_ipv4" {
  for_each = toset(local.domain_aliases)

  zone_id = data.aws_route53_zone.site[0].zone_id
  name    = each.value
  type    = "A"

  alias {
    name                   = aws_cloudfront_distribution.website.domain_name
    zone_id                = aws_cloudfront_distribution.website.hosted_zone_id
    evaluate_target_health = false
  }
}

resource "aws_route53_record" "site_ipv6" {
  for_each = toset(local.domain_aliases)

  zone_id = data.aws_route53_zone.site[0].zone_id
  name    = each.value
  type    = "AAAA"

  alias {
    name                   = aws_cloudfront_distribution.website.domain_name
    zone_id                = aws_cloudfront_distribution.website.hosted_zone_id
    evaluate_target_health = false
  }
}
