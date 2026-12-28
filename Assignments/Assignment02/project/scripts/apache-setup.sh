#!/bin/bash
set -euo pipefail

dnf update -y
dnf install -y httpd curl

systemctl enable --now httpd

TOKEN=$(curl -sS -X PUT \
  "http://169.254.169.254/latest/api/token" \
  -H "X-aws-ec2-metadata-token-ttl-seconds: 21600")

PRIVATE_IP=$(curl -sS \
  -H "X-aws-ec2-metadata-token: $TOKEN" \
  http://169.254.169.254/latest/meta-data/local-ipv4)

PUBLIC_IP=$(curl -sS \
  -H "X-aws-ec2-metadata-token: $TOKEN" \
  http://169.254.169.254/latest/meta-data/public-ipv4)

PUBLIC_DNS=$(curl -sS \
  -H "X-aws-ec2-metadata-token: $TOKEN" \
  http://169.254.169.254/latest/meta-data/public-hostname)

INSTANCE_ID=$(curl -sS \
  -H "X-aws-ec2-metadata-token: $TOKEN" \
  http://169.254.169.254/latest/meta-data/instance-id)

HOSTNAME=$(hostname)

cat > /var/www/html/index.html <<HTML
<!DOCTYPE html>
<html>
<head>
    <title>${instance_name} - Apache Backend</title>
</head>
<body>
    <h1>Apache Backend Server: ${instance_name}</h1>
    <p><strong>Role:</strong> Apache Backend</p>
    <p><strong>Environment:</strong> ${env_prefix}</p>
    <p><strong>Hostname:</strong> $HOSTNAME</p>
    <p><strong>Instance ID:</strong> $INSTANCE_ID</p>
    <p><strong>Private IP:</strong> $PRIVATE_IP</p>
    <p><strong>Public IP:</strong> $PUBLIC_IP</p>
    <p><strong>Public DNS:</strong> $PUBLIC_DNS</p>
    <p><strong>Deployment Date:</strong> $(date -u)</p>
</body>
</html>
HTML

chown apache:apache /var/www/html/index.html
chmod 644 /var/www/html/index.html

systemctl restart httpd
