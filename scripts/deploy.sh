#!/bin/bash
#
# Builds the React frontend and publishes it to S3 + CloudFront.
#
#   ./scripts/deploy.sh
#
# Needs: terraform, aws CLI (signed in to the same account), npm.

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TF_DIR="$ROOT_DIR/terraform"
FRONTEND_DIR="$ROOT_DIR/frontend"

log() { printf '\n==> %s\n' "$*"; }

# 1. Check the tools are installed.
for tool in terraform aws npm; do
  command -v "$tool" >/dev/null || { echo "Missing required tool: $tool" >&2; exit 1; }
done

# 2. Read the values Terraform created.
log "Reading Terraform outputs"
tf_output() { terraform -chdir="$TF_DIR" output -raw "$1"; }

REGION="$(tf_output aws_region)"
USER_POOL_ID="$(tf_output user_pool_id)"
CLIENT_ID="$(tf_output app_client_id)"
SITE_URL="$(tf_output site_url)"
BUCKET="$(tf_output bucket)"
DISTRIBUTION_ID="$(tf_output distribution_id)"

echo "Site:   $SITE_URL"
echo "Bucket: $BUCKET"

# 3. Build. Vite bakes VITE_* into the bundle at build time; variables set here
#    take priority over frontend/.env, so local dev settings are left untouched.
log "Building frontend"
cd "$FRONTEND_DIR"
npm ci
VITE_COGNITO_REGION="$REGION" \
VITE_COGNITO_USER_POOL_ID="$USER_POOL_ID" \
VITE_COGNITO_CLIENT_ID="$CLIENT_ID" \
VITE_COGNITO_REDIRECT_URI="$SITE_URL" \
VITE_COGNITO_SIGN_OUT_URI="$SITE_URL" \
  npm run build

# 4. Upload. Hashed files in assets/ never change, so browsers may cache them
#    for a year. Everything else (index.html, favicon) must be re-checked on
#    each visit so a new deploy shows up straight away.
#    Assets go first, so the new index.html never points at a missing file.
log "Uploading to s3://$BUCKET"
aws s3 sync dist/assets "s3://$BUCKET/assets" \
  --region "$REGION" \
  --delete \
  --cache-control "public, max-age=31536000, immutable"

aws s3 sync dist "s3://$BUCKET" \
  --region "$REGION" \
  --delete \
  --exclude "assets/*" \
  --cache-control "no-cache"

# 5. Drop the old index.html from CloudFront's edge caches.
log "Invalidating CloudFront cache"
INVALIDATION_ID="$(aws cloudfront create-invalidation \
  --distribution-id "$DISTRIBUTION_ID" \
  --paths "/" "/index.html" \
  --query "Invalidation.Id" \
  --output text)"

log "Waiting for invalidation $INVALIDATION_ID to complete"
aws cloudfront wait invalidation-completed \
  --distribution-id "$DISTRIBUTION_ID" \
  --id "$INVALIDATION_ID"

log "Done: $SITE_URL"
