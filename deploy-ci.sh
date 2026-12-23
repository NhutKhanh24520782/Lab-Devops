#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
TF_DIR="$ROOT_DIR/lab2/03/terraform"
COMPOSE_DIR="$ROOT_DIR/lab2/03/pipeline"
DEPLOY_DIR="lab2/03/pipeline"
EC2_USER="${EC2_USER:-ubuntu}"
AWS_REGION="${AWS_REGION:-ap-southeast-1}"
SSH_KEY_PATH="${SSH_KEY_PATH:-}"
CERT_FILE="$ROOT_DIR/certs/jenkins.crt"
[[ -s "$CERT_FILE" ]] || die "Certificate not found: $CERT_FILE"


usage() {
  echo "Usage: SSH_KEY_PATH=/path/to/key $0 {deploy|destroy}"
}

die() {
  echo "ERROR: $*" >&2
  exit 1
}

[[ $# -eq 1 ]] || { usage; exit 2; }
ACTION="$1"
[[ "$ACTION" == "deploy" || "$ACTION" == "destroy" ]] ||
  { usage; exit 2; }

[[ -n "$SSH_KEY_PATH" ]] || die "Set SSH_KEY_PATH to your EC2 private key."
[[ -r "$SSH_KEY_PATH" ]] || die "Cannot read SSH key: $SSH_KEY_PATH"
[[ -d "$TF_DIR" ]] || die "Terraform directory not found: $TF_DIR"
[[ -d "$COMPOSE_DIR" ]] || die "Compose directory not found: $COMPOSE_DIR"

for cmd in aws terraform ssh rsync; do
  command -v "$cmd" >/dev/null || die "Required command not found: $cmd"
done

export AWS_REGION
export AWS_DEFAULT_REGION="$AWS_REGION"

aws sts get-caller-identity >/dev/null ||
  die "AWS credentials are unavailable. Configure AWS CLI/profile first."

if [[ -n "${TF_STATE_BUCKET:-}" ]]; then
  terraform -chdir="$TF_DIR" init -input=false \
    -backend-config="bucket=$TF_STATE_BUCKET"
else
  terraform -chdir="$TF_DIR" init -input=false
fi

EC2_ID="$(terraform -chdir="$TF_DIR" output -raw public_ec2_id)"
EC2_HOST="$(terraform -chdir="$TF_DIR" output -raw public_ec2_public_ip)"
[[ -n "$EC2_ID" && -n "$EC2_HOST" ]] ||
  die "Terraform did not return the public EC2 ID and IP."

echo "Target: $EC2_ID ($EC2_HOST)"
aws ec2 wait instance-running --instance-ids "$EC2_ID"

SSH_OPTS=(
  -i "$SSH_KEY_PATH"
  -o BatchMode=yes
  -o ConnectTimeout=5
  -o StrictHostKeyChecking=accept-new
)
REMOTE="$EC2_USER@$EC2_HOST"

echo "Waiting for SSH..."
ready=false
for attempt in $(seq 1 30); do
  if ssh "${SSH_OPTS[@]}" "$REMOTE" "true" 2>/dev/null; then
    ready=true
    break
  fi
  echo "SSH not ready ($attempt/30); retrying..."
  sleep 10
done
[[ "$ready" == true ]] || die "Could not connect to EC2 over SSH."

REMOTE_DIR="/home/$EC2_USER/$DEPLOY_DIR"

if [[ "$ACTION" == "destroy" ]]; then
  echo "Stopping Compose services; volumes and EC2 are preserved."
  ssh "${SSH_OPTS[@]}" "$REMOTE" \
    "cd '$REMOTE_DIR' && docker compose down"
  exit 0
fi

echo "Installing/checking Docker and configuring SonarQube kernel settings..."
ssh "${SSH_OPTS[@]}" "$REMOTE" 'bash -s' <<'REMOTE_SETUP'
set -Eeuo pipefail

if ! command -v docker >/dev/null 2>&1; then
  curl -fsSL https://get.docker.com | sudo sh
fi

sudo systemctl enable --now docker
sudo usermod -aG docker ubuntu
sudo sysctl -w vm.max_map_count=524288
echo "vm.max_map_count=524288" |
  sudo tee /etc/sysctl.d/99-sonarqube.conf >/dev/null
sudo sysctl --system >/dev/null
REMOTE_SETUP

echo "Copying Compose files to $REMOTE_DIR..."
ssh "${SSH_OPTS[@]}" "$REMOTE" "mkdir -p '$REMOTE_DIR'"

rsync -avz --delete --exclude='.env' \
  -e "ssh -i $(printf '%q' "$SSH_KEY_PATH") -o BatchMode=yes -o StrictHostKeyChecking=accept-new" \
  "$COMPOSE_DIR/" \
  "$REMOTE:$REMOTE_DIR/"

ssh "${SSH_OPTS[@]}" "$REMOTE" \
  "mkdir -p '$REMOTE_DIR/custom-certs'"

scp "${SSH_OPTS[@]}" "$CERT_FILE" \
  "$REMOTE:$REMOTE_DIR/custom-certs/jenkins.crt"


echo "Validating Compose configuration, building Jenkins and agent images..."
ssh "${SSH_OPTS[@]}" "$REMOTE" 'bash -s' <<'REMOTE_DEPLOY'
set -Eeuo pipefail
cd "$HOME/lab2/03/pipeline"
DOCKER_GID="$(stat -c '%g' /var/run/docker.sock)"
export DOCKER_GID

if [[ ! -e .env ]]; then
  install -m 600 /dev/null .env
fi
chmod 600 .env

docker compose config -q
docker compose build jenkins
# DOCKER_GID="$(stat -c '%g' /var/run/docker.sock)" \
docker compose --profile fixed-agent up -d --build --force-recreate jenkins-agent
docker compose up -d --remove-orphans

if grep -qE '^JENKINS_AGENT_SECRET=.+$' .env; then
  docker compose --profile fixed-agent up -d jenkins-agent
fi

docker compose ps
REMOTE_DEPLOY

echo "Waiting for Jenkins, SonarQube, and PostgreSQL..."
ssh "${SSH_OPTS[@]}" "$REMOTE" 'bash -s' <<'REMOTE_VERIFY'
set -Eeuo pipefail
cd "$HOME/lab2/03/pipeline"

for attempt in $(seq 1 60); do
  jenkins_status="$(curl -s -o /dev/null -w '%{http_code}' \
    http://127.0.0.1:8080/login || true)"
  sonar_status="$(curl -s -o /dev/null -w '%{http_code}' \
    http://127.0.0.1:9000/api/system/status || true)"

  if docker compose exec -T sonar-db \
      pg_isready -U sonar -d sonarqube >/dev/null 2>&1; then
    postgres_ready=true
  else
    postgres_ready=false
  fi

  if [[ "$jenkins_status" =~ ^(200|403)$ ]] &&
     [[ "$sonar_status" == "200" ]] &&
     [[ "$postgres_ready" == true ]]; then
    echo "Jenkins, SonarQube, and PostgreSQL are ready."
    exit 0
  fi

  echo "Waiting ($attempt/60): Jenkins=$jenkins_status SonarQube=$sonar_status PostgreSQL=$postgres_ready"
  sleep 10
done

docker compose ps
docker compose logs --tail=100
exit 1
REMOTE_VERIFY

echo "Deployment verified."