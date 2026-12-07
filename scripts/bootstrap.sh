#!/bin/bash
set -Eeuo pipefail

exec > >(tee -a /var/log/erp-bootstrap.log) 2>&1

REGION="ap-south-1"
ACCOUNT_ID="559124823674"
ECR_REGISTRY="${ACCOUNT_ID}.dkr.ecr.${REGION}.amazonaws.com"

LARAVEL_IMAGE="${ECR_REGISTRY}/icloudems-laravel:latest"
NGINX_IMAGE="${ECR_REGISTRY}/icloudems-nginx:latest"

RDS_SECRET="arn:aws:secretsmanager:ap-south-1:559124823674:secret:rds!db-eb26eae0-e67e-4828-bdf5-860f10837c8f-246NXx"
APP_KEY_SECRET="icloudems/laravel/app-key"

echo "Starting ERP EC2 bootstrap..."

# Install required packages
apt-get update -y
apt-get install -y docker.io awscli jq curl

# Start Docker
systemctl enable docker
systemctl start docker

# Authenticate with ECR
aws ecr get-login-password --region "$REGION" \
  | docker login --username AWS --password-stdin "$ECR_REGISTRY"

# Retrieve database credentials
DB_SECRET_JSON=$(aws secretsmanager get-secret-value \
  --secret-id "$RDS_SECRET" \
  --region "$REGION" \
  --query SecretString \
  --output text)

DB_USERNAME=$(echo "$DB_SECRET_JSON" | jq -r '.username')
DB_PASSWORD=$(echo "$DB_SECRET_JSON" | jq -r '.password')

# Retrieve the shared Laravel APP_KEY
APP_KEY=$(aws secretsmanager get-secret-value \
  --secret-id "$APP_KEY_SECRET" \
  --region "$REGION" \
  --query SecretString \
  --output text)

# Create production environment file
mkdir -p /opt/erp
umask 077

escape_env() {
  local value="$1"
  value="${value//\\/\\\\}"
  value="${value//\"/\\\"}"
  printf '%s' "$value"
}

cat > /opt/erp/.env.production <<EOF
APP_NAME="iCloudEMS ERP"
APP_ENV=production
APP_KEY="$(escape_env "$APP_KEY")"
APP_DEBUG=false
APP_URL=http://localhost

DB_CONNECTION=mysql
DB_HOST=icloudems-mysql-db.cvq8iu4gck28.ap-south-1.rds.amazonaws.com
DB_PORT=3306
DB_DATABASE=erp
DB_USERNAME="$(escape_env "$DB_USERNAME")"
DB_PASSWORD="$(escape_env "$DB_PASSWORD")"

SESSION_DRIVER=file
CACHE_STORE=file
QUEUE_CONNECTION=sync
LOG_CHANNEL=stderr
EOF

chmod 600 /opt/erp/.env.production

# Download application images
docker pull "$LARAVEL_IMAGE"
docker pull "$NGINX_IMAGE"

# Create application network
docker network inspect erp-network >/dev/null 2>&1 \
  || docker network create erp-network

# Remove previous containers if present
docker rm -f erp-laravel erp-nginx erp-web 2>/dev/null || true

# Start Laravel application
docker run -d \
  --name erp-laravel \
  --restart unless-stopped \
  --network erp-network \
  --network-alias app \
  --env-file /opt/erp/.env.production \
  "$LARAVEL_IMAGE"

# Start Nginx web server
docker run -d \
  --name erp-nginx \
  --restart unless-stopped \
  --network erp-network \
  -p 80:80 \
  "$NGINX_IMAGE"

echo "ERP bootstrap completed."
