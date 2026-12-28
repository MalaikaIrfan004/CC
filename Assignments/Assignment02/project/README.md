# Assignment 02: Deploy a Multi-Tier Web Stack with Terraform and Nginx

## 1. Project Overview

This project provisions a multi-tier web infrastructure on AWS using Terraform.

The infrastructure consists of:
- One Nginx reverse proxy server.
- Three Apache backend web servers.
- A custom Virtual Private Cloud (VPC).
- A public subnet and Internet Gateway.
- Separate security groups for Nginx and Apache servers.

Nginx provides HTTPS termination, HTTP-to-HTTPS redirection, load balancing, backup-server failover, response caching, custom error pages, and request rate limiting.

A Bash health-check script monitors the three Apache backends every 30 seconds and records their availability.

### Environment

| Component | Configuration |
|---|---|
| Cloud provider | AWS |
| Region | ap-southeast-1 |
| Availability Zone | ap-southeast-1a |
| Operating system | Amazon Linux 2023 |
| Infrastructure as Code | Terraform |
| Reverse proxy | Nginx |
| Backend web server | Apache HTTP Server |
| Backend count | 3 |
| HTTPS port | 443 |
| HTTP port | 80 |
| SSH port | 22 |

## 2. Architecture

```mermaid
flowchart TD
    U[Client / Internet]
    V[VPC]
    S[Public Subnet]
    I[Internet Gateway]
    N[Nginx Reverse Proxy]
    W1[Apache Backend web-1]
    W2[Apache Backend web-2]
    W3[Apache Backup web-3]
    C[Proxy Cache]
    E[Custom Error Pages]
    H[Backend Health Check Script]

    U --> I
    I --> V
    V --> S
    S --> N

    N -->|Primary upstream| W1
    N -->|Primary upstream| W2
    N -.->|Backup upstream| W3

    N --> C
    N --> E

    H -->|HTTP health checks| W1
    H -->|HTTP health checks| W2
    H -->|HTTP health checks| W3
```

### Request flow

1. Clients access the Nginx server through the public IP address.
2. HTTP requests on port 80 are redirected to HTTPS on port 443.
3. Nginx terminates HTTPS using an SSL certificate.
4. Requests are distributed between web-1 and web-2.
5. web-3 is configured as a backup upstream server.
6. Nginx caches successful responses.
7. Custom error pages handle configured HTTP error responses.
8. Rate limiting restricts excessive requests from an individual client IP.
9. The health-check script monitors all three Apache backends.

## 3. Project Structure

```text
project/
├── .gitignore
├── main.tf
├── variables.tf
├── outputs.tf
├── versions.tf
├── locals.tf
├── terraform.tfvars.example
├── modules/
│   ├── networking/
│   │   ├── main.tf
│   │   ├── variables.tf
│   │   └── outputs.tf
│   ├── security/
│   │   ├── main.tf
│   │   ├── variables.tf
│   │   └── outputs.tf
│   └── webserver/
│       ├── main.tf
│       ├── variables.tf
│       └── outputs.tf
└── scripts/
    ├── nginx-setup.sh
    ├── backend_health_check.sh
    └── [Apache backend setup scripts]
```

Terraform state and provider files are generated during initialization and deployment. They are not part of the reusable module source structure.

## 4. Prerequisites

Install and configure the following:

- An AWS account.
- AWS CLI.
- Terraform version 1.5.0 or later.
- An SSH key pair.
- An Ubuntu/Linux terminal.
- SSH access to the AWS EC2 instances.

Configure AWS credentials before running Terraform:

```bash
aws configure
```

Verify the AWS identity:

```bash
aws sts get-caller-identity
```

Verify Terraform:

```bash
terraform version
```

Verify AWS CLI:

```bash
aws --version
```

## 5. Terraform Configuration

### Root module

The root `main.tf` file:

- Creates the custom VPC.
- Retrieves the VPC's main route table.
- Calls the networking module.
- Calls the security module.
- Deploys one Nginx server.
- Deploys three Apache backend servers using `for_each`.

### Networking module

The networking module creates:

- A public subnet.
- An Internet Gateway.
- A default route providing internet access.

The VPC is created in the root module. Its ID and main route-table ID are passed into the networking module.

The module creates the public subnet and Internet Gateway and associates the default route with the supplied main route table.

### Security module

The security module creates two security groups:

- Nginx security group.
- Backend security group.

### Webserver module

The reusable webserver module creates:

- An EC2 key pair.
- An EC2 instance.
- Public IP association.
- Instance metadata configuration requiring IMDSv2.
- User-data configuration for server setup.
- Common resource tags.

The module is reused for the Nginx proxy and all three Apache backends.

## 6. Terraform Input Variables

| Variable | Description |
|---|---|
| `aws_region` | AWS deployment region |
| `availability_zone` | Availability Zone for the subnet and instances |
| `ami_id` | Amazon Linux 2023 AMI ID |
| `vpc_cidr_block` | VPC network CIDR |
| `subnet_cidr_block` | Public subnet CIDR |
| `env_prefix` | Resource naming prefix |
| `instance_type` | EC2 instance type |
| `public_key` | Path to the SSH public key |
| `backend_servers` | Definitions for web-1, web-2, and web-3 |

The backend variable requires exactly three uniquely named servers: `web-1`, `web-2`, and `web-3`.

See `variables.tf` for the complete variable definitions and validation rules.

## 7. Terraform Module Inputs and Outputs

### Networking module

**Inputs:**
- `vpc_id`
- `default_route_table_id`
- `subnet_cidr_block`
- `availability_zone`
- `env_prefix`
- `common_tags`

**Outputs:**
- `subnet_id`
- `igw_id`
- `route_table_id`

### Security module

**Inputs:**
- `vpc_id`
- `ssh_source_cidrs`
- `env_prefix`
- `common_tags`

**Outputs:**
- `nginx_security_group_id`
- `backend_security_group_id`

### Webserver module

**Inputs:**
- `env_prefix`
- `instance_name`
- `instance_suffix`
- `instance_type`
- `ami_id`
- `availability_zone`
- `subnet_id`
- `security_group_id`
- `public_key`
- `script_path`
- `common_tags`

**Outputs:**
- `instance_id`
- `public_ip`
- `private_ip`
- `availability_zone`

### Root outputs

The root module exposes:

- `nginx_public_ip`
- `nginx_instance_id`
- `backend_servers_info`
- `vpc_id`
- `subnet_id`
- `igw_id`
- `route_table_id`

## 8. Security Group Rules

### Nginx security group

| Direction | Protocol | Port | Source/Destination |
|---|---|---:|---|
| Inbound | TCP | 22 | Approved SSH source CIDRs |
| Inbound | TCP | 80 | 0.0.0.0/0 |
| Inbound | TCP | 443 | 0.0.0.0/0 |
| Outbound | All | All | 0.0.0.0/0 |

### Backend security group

| Direction | Protocol | Port | Source/Destination |
|---|---|---:|---|
| Inbound | TCP | 22 | Approved SSH source CIDRs |
| Inbound | TCP | 80 | Nginx security group |
| Outbound | All | All | 0.0.0.0/0 |

Backend HTTP access is restricted to the Nginx security group.

SSH access is restricted using the approved source IP CIDR list defined in `locals.tf`.

## 9. Backend Server Configuration

Three Apache backend instances are deployed:

| Server | Private IP | Role |
|---|---|---|
| web-1 | 10.0.10.78 | Primary backend |
| web-2 | 10.0.10.54 | Primary backend |
| web-3 | 10.0.10.34 | Backup backend |

The Nginx upstream configuration uses web-1 and web-2 as primary servers.

web-3 is configured with the `backup` parameter and receives requests when the primary upstream servers are unavailable.

Each backend serves a webpage identifying its server name, instance ID, and private IP address.

## 10. Nginx Configuration

Nginx is configured as the reverse proxy and load balancer.

### Load balancing and failover

The upstream group contains:

- web-1 as a primary server.
- web-2 as a primary server.
- web-3 as a backup server.

The configuration uses failure detection and retry settings to handle unavailable upstream servers.

### SSL and HTTPS

Nginx listens on port 443 and uses:

- `/etc/nginx/ssl/nginx.crt`
- `/etc/nginx/ssl/nginx.key`

HTTP requests on port 80 are redirected to HTTPS.

The certificate is self-signed and intended for this lab environment.

### Response caching

Nginx uses a proxy cache zone named `my_cache`.

Successful HTTP 200 responses are cached for 60 minutes.

The cache directory is:

```text
/var/cache/nginx
```

The `/backend-check` endpoint disables caching so that backend responses and failures can be tested directly.

### Custom error pages

The following custom pages are configured:

```text
/usr/share/nginx/html/custom_404.html
/usr/share/nginx/html/custom_502.html
/usr/share/nginx/html/custom_503.html
```

Nginx uses `proxy_intercept_errors on` and the corresponding `error_page` directives to serve these pages for configured error responses.

### Rate limiting

The rate-limit zone is configured as:

```nginx
limit_req_zone $binary_remote_addr zone=api_limit:10m rate=2r/s;
```

The proxied locations use:

```nginx
limit_req zone=api_limit burst=2 nodelay;
```

Excessive requests are rejected with:

```nginx
limit_req_status 429;
```

This applies a per-client-IP request limit to the proxied HTTPS locations.

## 11. Deployment Instructions

Run these commands from the Terraform project directory.

### Initialize Terraform

```bash
terraform init
```

### Validate configuration

```bash
terraform validate
```

### Review deployment plan

```bash
terraform plan -no-color
```

### Apply configuration

```bash
terraform apply
```

Review the proposed changes and confirm the deployment when prompted.

### Display Terraform outputs

```bash
terraform output
```

For structured output:

```bash
terraform output -json
```

## 12. Testing and Verification

The following tests were performed during the deployment.

### Infrastructure tests

- Terraform initialization.
- Terraform validation.
- Terraform plan review.
- Terraform apply.
- Verification of AWS VPC, subnet, security groups, and EC2 instances.

### Nginx and backend tests

- SSH connectivity to the Nginx server.
- Nginx configuration syntax validation.
- Nginx service status.
- Backend HTTP response checks.
- Load-balancing verification.
- Backup backend failover.
- Backend service restoration.

### HTTPS and security tests

- HTTPS health endpoint.
- SSL certificate inspection.
- Security response headers.
- HTTP-to-HTTPS redirection.

### Cache tests

- Cache MISS response.
- Cache HIT response.
- Cache directory inspection.
- Cache status in Nginx access logs.

### Custom error-page tests

- Fresh missing URL to verify the custom 404 page.
- Uncached backend request with all backend services stopped to verify the custom 502 page.
- Backend services restored after the test.

### Rate-limit test

A controlled burst of ten concurrent requests was sent to the uncached backend endpoint.

The test produced HTTP 200 responses and an HTTP 429 response, demonstrating that rate limiting was active.

### Health-check test

The health-check script was run against all three backend private IP addresses.

The script recorded successful backend checks and a simulated backend failure alert.

## 13. Backend Health Monitoring

The health-check script is stored at:

```text
scripts/backend_health_check.sh
```

It checks the three backend servers using HTTP requests.

The checks use:
- A connection timeout of 3 seconds.
- A maximum request duration of 5 seconds.
- A 30-second interval between monitoring cycles.

Successful checks are recorded as `UP`.

Unavailable backends are recorded as `DOWN` with an `ALERT` message.

### Run one health check

```bash
./scripts/backend_health_check.sh --once
```

### Run continuous monitoring

```bash
./scripts/backend_health_check.sh
```

The script is deployed to the Nginx EC2 instance and uses its local home directory for the health log.

The log location on the Nginx instance is:

```text
/home/ec2-user/backend-health.log
```

View the log:

```bash
cat ~/backend-health.log
```

The monitoring script must be running for continuous checks. It is not configured as a persistent system service.

## 14. Log Locations

| Log | Location |
|---|---|
| Nginx access log | `/var/log/nginx/access.log` |
| Nginx error log | `/var/log/nginx/error.log` |
| Backend health log | `/home/ec2-user/backend-health.log` |
| Nginx cache | `/var/cache/nginx` |

Useful commands:

```bash
sudo tail -f /var/log/nginx/access.log
```

```bash
sudo tail -f /var/log/nginx/error.log
```

```bash
cat ~/backend-health.log
```

## 15. Troubleshooting

### Nginx configuration test fails

Run:

```bash
sudo nginx -t
```

Inspect the configuration:

```bash
sudo cat /etc/nginx/nginx.conf
```

Correct configuration errors before reloading Nginx.

### Nginx service is unavailable

Check service status:

```bash
sudo systemctl status nginx
```

Restart if necessary:

```bash
sudo systemctl restart nginx
```

### Backend server is unavailable

Check Apache:

```bash
sudo systemctl status httpd
```

Start Apache if required:

```bash
sudo systemctl start httpd
```

### HTTPS certificate verification fails

For this lab, use the trusted copy of the self-signed certificate with curl:

```bash
curl --cacert "$HOME/.ssh/assignment02-nginx.crt" \
  https://NGINX_PUBLIC_IP/health
```

Replace `NGINX_PUBLIC_IP` with the actual Nginx public IP.

### Rate limiting returns HTTP 429

HTTP 429 indicates that the configured per-client-IP request limit has been exceeded.

Wait before sending more requests.

### Backend health check reports DOWN

Verify:
- The backend EC2 instance is running.
- Apache is active.
- The backend private IP is correct.
- The backend security group allows HTTP from Nginx.

## 16. Infrastructure Limitations

- The deployment uses one Nginx reverse proxy instance.
- The proxy and backend instances are deployed in one Availability Zone.
- The architecture does not provide high availability for the Nginx proxy itself.
- The SSL certificate is self-signed and intended for lab testing.
- Backend health monitoring uses a Bash script and is not configured as a persistent system service.
- The backup backend provides upstream failover, but it does not eliminate the single-proxy or single-AZ limitations.

## 17. Resource Cleanup

After completing verification and evidence collection, destroy the Terraform-managed infrastructure.

From the project directory:

```bash
terraform destroy
```

Review the proposed resource deletions and confirm when prompted.

Verify that Terraform no longer manages deployed resources:

```bash
terraform state list
```

An empty state confirms that no Terraform-managed resources remain in the state.

Verify the AWS infrastructure has been removed using the AWS Console or AWS CLI.

**Important:** Destroying the infrastructure removes the EC2 instances and networking resources created by this project.

## 18. Submission Contents

The assignment submission includes:

- Terraform root configuration files.
- Networking, security, and webserver modules.
- Server setup scripts.
- Backend health-check script.
- Project README.
- Required screenshots documenting implementation, testing, and cleanup.
