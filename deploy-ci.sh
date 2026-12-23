#!/usr/bin/env bash
set -Eeuo pipefail

# --- Cấu hình đường dẫn & biến mặc định ---
ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
TF_DIR="$ROOT_DIR/lab2/03/terraform"
COMPOSE_DIR="$ROOT_DIR/lab2/03/pipeline"
DEPLOY_DIR="lab2/03/pipeline"
CERT_FILE="$ROOT_DIR/certs/jenkins.crt"

EC2_USER="${EC2_USER:-ubuntu}"
AWS_REGION="${AWS_REGION:-ap-southeast-1}"
SSH_KEY_PATH="${SSH_KEY_PATH:-}"

usage() {
  echo "Usage: SSH_KEY_PATH=/path/to/key $0 {deploy|destroy}"
}

die() {
  echo "ERROR: $*" >&2
  exit 1
}

# --- Kiểm tra tham số & môi trường local ---
[[ $# -eq 1 ]] || { usage; exit 2; }
ACTION="$1"
[[ "$ACTION" == "deploy" || "$ACTION" == "destroy" ]] || { usage; exit 2; }

[[ -n "$SSH_KEY_PATH" ]] || die "Set SSH_KEY_PATH to your EC2 private key."
[[ -r "$SSH_KEY_PATH" ]] || die "Cannot read SSH key: $SSH_KEY_PATH"
[[ -s "$CERT_FILE" ]] || die "Certificate not found: $CERT_FILE"
[[ -d "$TF_DIR" ]] || die "Terraform directory not found: $TF_DIR"
[[ -d "$COMPOSE_DIR" ]] || die "Compose directory not found: $COMPOSE_DIR"

for cmd in aws terraform ssh rsync; do
  command -v "$cmd" >/dev/null || die "Required command not found: $cmd"
done

export AWS_REGION AWS_DEFAULT_REGION="$AWS_REGION"
aws sts get-caller-identity >/dev/null ||
  die "AWS credentials are unavailable. Configure AWS CLI/profile first."

# --- Lấy thông tin EC2 từ Terraform state ---
init_args=(-input=false)
[[ -n "${TF_STATE_BUCKET:-}" ]] && init_args+=(-backend-config="bucket=$TF_STATE_BUCKET")
terraform -chdir="$TF_DIR" init "${init_args[@]}"

EC2_ID="$(terraform -chdir="$TF_DIR" output -raw public_ec2_id)"
EC2_HOST="$(terraform -chdir="$TF_DIR" output -raw public_ec2_public_ip)"
[[ -n "$EC2_ID" && -n "$EC2_HOST" ]] ||
  die "Terraform did not return the public EC2 ID and IP."

echo "Target: $EC2_ID ($EC2_HOST)"
aws ec2 wait instance-running --instance-ids "$EC2_ID"

# --- Chuẩn bị kết nối SSH ---
SSH_OPTS=(
  -i "$SSH_KEY_PATH"
  -o BatchMode=yes
  -o ConnectTimeout=5
  -o StrictHostKeyChecking=accept-new
)
REMOTE="$EC2_USER@$EC2_HOST"
REMOTE_DIR="/home/$EC2_USER/$DEPLOY_DIR"

wait_for_ssh() {
  echo "Waiting for SSH..."
  for attempt in $(seq 1 30); do
    if ssh "${SSH_OPTS[@]}" "$REMOTE" "true" 2>/dev/null; then
      return 0
    fi
    echo "SSH not ready ($attempt/30); retrying..."
    sleep 10
  done
  die "Could not connect to EC2 over SSH."
}

# --- Chế độ destroy: chỉ dừng stack, giữ volume & EC2 ---
destroy_stack() {
  echo "Stopping Compose services; volumes and EC2 are preserved."
  ssh "${SSH_OPTS[@]}" "$REMOTE" "cd '$REMOTE_DIR' && docker compose down"
}

# --- Chế độ deploy: cài nền tảng, đồng bộ file, bật stack & kiểm tra ---
prepare_remote_host() {
  echo "Installing/checking Docker and configuring SonarQube kernel settings..."
  ssh "${SSH_OPTS[@]}" "$REMOTE" 'bash -s' <<'REMOTE_SETUP'
set -Eeuo pipefail

if ! command -v docker >/dev/null 2>&1; then
  curl -fsSL https://get.docker.com | sudo sh
fi

sudo systemctl enable --now docker
sudo usermod -aG docker ubuntu
sudo sysctl -w vm.max_map_count=524288
echo "vm.max_map_count=524288" | sudo tee /etc/sysctl.d/99-sonarqube.conf >/dev/null
sudo sysctl --system >/dev/null
REMOTE_SETUP
}

sync_files() {
  local rsync_ssh
  printf -v rsync_ssh 'ssh -i %q -o BatchMode=yes -o StrictHostKeyChecking=accept-new' "$SSH_KEY_PATH"

  echo "Copying Compose files to $REMOTE_DIR..."
  ssh "${SSH_OPTS[@]}" "$REMOTE" "mkdir -p '$REMOTE_DIR' '$REMOTE_DIR/custom-certs'"

  rsync -avz --delete --exclude='.env' \
    -e "$rsync_ssh" \
    "$COMPOSE_DIR/" \
    "$REMOTE:$REMOTE_DIR/"

  scp "${SSH_OPTS[@]}" "$CERT_FILE" "$REMOTE:$REMOTE_DIR/custom-certs/jenkins.crt"
}

start_compose_stack() {
  echo "Validating Compose configuration, building Jenkins and agent images..."
  ssh "${SSH_OPTS[@]}" "$REMOTE" 'bash -s' <<'REMOTE_DEPLOY'
set -Eeuo pipefail
cd "$HOME/lab2/03/pipeline"

DOCKER_GID="$(stat -c '%g' /var/run/docker.sock)"
export DOCKER_GID

[[ -e .env ]] || install -m 600 /dev/null .env
chmod 600 .env

docker compose config -q
docker compose build jenkins
docker compose --profile fixed-agent up -d --build --force-recreate jenkins-agent
docker compose up -d --remove-orphans

if grep -qE '^JENKINS_AGENT_SECRET=.+$' .env; then
  docker compose --profile fixed-agent up -d jenkins-agent
fi

docker compose ps
REMOTE_DEPLOY
}

verify_services() {
  echo "Waiting for Jenkins, SonarQube, and PostgreSQL..."
  ssh "${SSH_OPTS[@]}" "$REMOTE" 'bash -s' <<'REMOTE_VERIFY'
set -Eeuo pipefail
cd "$HOME/lab2/03/pipeline"

for attempt in $(seq 1 60); do
  jenkins_status="$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:8080/login || true)"
  sonar_status="$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:9000/api/system/status || true)"

  postgres_ready=false
  if docker compose exec -T sonar-db pg_isready -U sonar -d sonarqube >/dev/null 2>&1; then
    postgres_ready=true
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
}

wait_for_ssh

case "$ACTION" in
  destroy) destroy_stack ;;
  deploy)
    prepare_remote_host
    sync_files
    start_compose_stack
    verify_services
    echo "Deployment verified."
    ;;
esac