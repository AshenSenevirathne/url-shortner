# Holds the built React app; AWS adds a random suffix to the prefix.
resource "aws_s3_bucket" "website" {
  bucket_prefix = var.bucket_prefix
}

# Private bucket: only CloudFront reads it (see policy below).
resource "aws_s3_bucket_public_access_block" "website" {
  bucket = aws_s3_bucket.website.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Lets CloudFront sign its requests to the private bucket.
resource "aws_cloudfront_origin_access_control" "website" {
  name                              = "oac-${var.bucket_prefix}"
  description                       = "OAC for static website"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

# Allows reads only from this CloudFront distribution.
resource "aws_s3_bucket_policy" "cloudfront_read" {
  bucket = aws_s3_bucket.website.id

  # Apply after public access is blocked, so the bucket is never briefly open.
  depends_on = [aws_s3_bucket_public_access_block.website]

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "AllowCloudFrontServicePrincipal"
        Effect = "Allow"
        Principal = {
          Service = "cloudfront.amazonaws.com"
        }
        Action   = "s3:GetObject"
        Resource = "${aws_s3_bucket.website.arn}/*"
        Condition = {
          StringEquals = {
            "AWS:SourceArn" = aws_cloudfront_distribution.website.arn
          }
        }
      }
    ]
  })
}
