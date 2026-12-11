# URL Shortener

A serverless URL shortener on AWS. Signed-in users create short links and see a list of their own links. Anyone who opens a short link (`/r/<id>`) is redirected to the original URL.

![Architecture](architecture/architecture.gif)

## How it works

Everything is served from one CloudFront distribution:

| Path      | Goes to                  | Cached                 |
| --------- | ------------------------ | ---------------------- |
| `/`       | React app in S3          | Yes                    |
| `/r/*`    | API Gateway → Lambda     | Yes (links never change) |
| `/urls*`  | API Gateway → Lambda     | No (per-user data)     |

- **Frontend:** React and Vite, in a private S3 bucket that only CloudFront can read.
- **Sign-in:** Cognito managed login. Users sign in with the authorization code flow.
- **API:** API Gateway (REST) with three Python Lambdas:
  - `POST /urls` creates a short link (signed-in users only).
  - `GET /urls` lists the signed-in user's links.
  - `GET /r/{id}` returns a 301 redirect to the original URL.
- **Database:** a DynamoDB table keyed on `short_id`, plus an `owner-index` for listing a user's links.
- **Protection:** WAF on CloudFront (a per-IP rate limit and AWS managed rules). API Gateway accepts only requests that carry CloudFront's API key, and a usage plan limits them.
- **Domain (optional):** a custom domain with an ACM certificate and Route 53 records. Without one, the app runs on the CloudFront URL.

## Project layout

```
api/          Lambda source, one folder per function
frontend/     React app (Vite + Tailwind)
terraform/    All AWS infrastructure
scripts/      deploy.sh builds the frontend and uploads it
architecture/ Architecture diagram
```

## Prerequisites

- An AWS account, with the AWS CLI signed in to it
- Terraform
- Node.js and npm
- An S3 bucket named `url-shortner-tf-backend` in `us-east-1` for the Terraform state. Create it by hand before the first `terraform init`, or change the name in `terraform/provider.tf`.
- (Optional) A Route 53 public hosted zone for your domain

## Deploy

### 1. Create the infrastructure

```bash
cd terraform
terraform init
terraform apply
```

The Lambda code in `api/` is zipped and deployed as part of `terraform apply`.

To use your own domain, set `domain_name` to it. To use only the CloudFront URL, set it to `""`. For example, in `terraform.tfvars`:

```hcl
domain_name = ""
```

The first apply can take a while. CloudFront and the ACM certificate validation are the slow parts.

### 2. Deploy the frontend

```bash
./scripts/deploy.sh
```

The script:

1. Reads the Cognito, S3 and CloudFront values from the Terraform outputs.
2. Builds the React app with those values set as `VITE_*` variables.
3. Uploads the build to S3. Hashed assets are cached for a year, and `index.html` must be checked again on every visit.
4. Invalidates `index.html` in CloudFront and waits for the invalidation to finish.

Run it again after any frontend change. After an API or infrastructure change, run `terraform apply` instead.

> On Windows, run the script in WSL or Git Bash. It does not run in PowerShell or Command Prompt.

## Configuration

These are the main variables in `terraform/variables.tf`. Every one has a default.

| Variable                | Default                  | Purpose                                      |
| ----------------------- | ------------------------ | -------------------------------------------- |
| `aws_region`            | `us-east-1`              | Keep it: CloudFront needs its certificate and WAF there |
| `domain_name`           | `longtoshorturl.site`    | Custom domain; `""` to use only CloudFront   |
| `db_name`               | `url-shortener`          | DynamoDB table name                          |
| `api_rate_limit`        | `50`                     | API requests per second                      |
| `api_burst_limit`       | `100`                    | API burst limit                              |
| `api_daily_quota`       | `5000`                   | API requests per day                         |
| `waf_rate_limit_per_ip` | `100`                    | Requests per IP per 5 minutes before WAF blocks it |

## Tear down

Empty the website bucket first, because Terraform can't delete a bucket that still has files in it:

```bash
aws s3 rm "s3://$(terraform -chdir=terraform output -raw bucket)" --recursive
terraform -chdir=terraform destroy
```
 The Terraform state bucket is not managed by this project, so delete it by hand if you no longer need it.
