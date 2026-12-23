#!/bin/bash

printf "\n\n=============================== BUILDING JENKINS IMAGE ==============================="

#======================== COLORS =========================================#

SUCCESS='\033[0;32m'
ERROR='\033[0;31m'
WARNING='\033[0;33m'
INFO='\033[0;34m'
NC='\033[0m' # Reset color

#======================== FUNCTIONS ======================================#

step() {
    local message="$1"
    shift

    printf "${INFO}[RUNNING] %s...${NC}" "$message"

    "$@" >/dev/null 2>&1 &
    local pid=$!

    while kill -0 "$pid" 2>/dev/null; do
        printf "${INFO}.${NC}"
        sleep 0.5
    done

    wait "$pid"
    local status=$?

    # Xóa dòng RUNNING trước khi in kết quả
    printf "\r\033[K"

    if [ "$status" -eq 0 ]; then
        printf "${SUCCESS}[SUCCESS] %s${NC}\n" "$message"
    else
        printf "${ERROR}[FAILED] %s${NC}\n" "$message"
        return "$status"
    fi
}

success() {
    printf "${SUCCESS}[SUCCESS]${NC} %s\n" "$1"
}

fail() {
    printf "${ERROR}[FAILED]${NC} %s\n" "$1"
    exit 1
}

log() {
    printf "${WARNING}%b${NC}\n" "$1"
}

check_env() {
    local var_name="$1"

    if [ -n "${!var_name}" ]; then
        success "$var_name=${!var_name}"
    else
        fail "$var_name is not set"
    fi
}

built() {
    local IMAGE="${IMAGE_NAME}:${TAG}"
    local IMAGE_ID

    IMAGE_ID=$(docker image inspect "$IMAGE" --format '{{.Id}}' 2>/dev/null)

    if [ -n "$IMAGE_ID" ]; then
        success "Jenkins image verified successfully"
        printf "Image: %s${NC}\n" "$IMAGE"
        printf "Image ID: %s${NC}\n" "$IMAGE_ID"
    else
        fail "Jenkins image verification failed"
    fi
}

#======================== EXPORT ENVIRONMENT ================================#

log "\n\n1. SETUP ENVIRONMENT"

export IMAGE_NAME="jenkins"
export TAG="nt548-lab02"

check_env IMAGE_NAME
check_env TAG

if docker network inspect jenkins >/dev/null 2>&1; then
    success "Jenkins network already exists"
else
    if docker network create jenkins >/dev/null 2>&1; then
        success "Jenkins network created successfully"
    else
        fail "Failed to create Jenkins network"
    fi
fi

#======================== CREATE CERTIFICATION ================================#
log "\n\n2. CREATE CERTIFICATION"

CERT_FOLDER="certs"

CERT_FILE="${CERT_FOLDER}/jenkins.crt"
KEY_FILE="${CERT_FOLDER}/jenkins.key"

generate_certs () {
    local CERT_FILE="$1"
    local KEY_FILE="$2"
    local CERT_FOLDER="$3"

    mkdir -p "${CERT_FOLDER}" 

    openssl req -x509 -nodes -days 365 \
        -newkey rsa:2048 \
        -keyout ${KEY_FILE} \
        -out ${CERT_FILE} \
        -subj "/C=VN/ST=HCM/L=HoChiMinh/O=NT548/OU=DevOps/CN=localhost" \
        -addext "subjectAltName=DNS:localhost,IP:127.0.0.1"

}

check_cert () {
    local CERT_FILE="$1"
    local KEY_FILE="$2"

    if [ -f "${CERT_FILE}" ] && [ -f "${KEY_FILE}" ]; then 
        return 0;
    else 
        return 1;
    fi
}

if check_cert "${CERT_FILE}" "${KEY_FILE}"; then 
    success "Private key and Certification are already exsited"
else
    if step "Generating Certication" generate_certs "${CERT_FILE}" "${KEY_FILE}" "${CERT_FOLDER}"; then
        if check_cert "${CERT_FILE}" "${KEY_FILE}" ; then
            printf "Private key and Certification are stored in ${CERT_FOLDER}\n"
        else
            fail "Can not find private key and cerfication in ${CERT_FOLDER}"
        fi
    else
        fail "Failed to generate certification"
    fi
fi

# #======================== BUILD JENKINS IMAGE ==============================#
log "\n\n3. BUILD JENKINS IMAGE"

IMAGE="${IMAGE_NAME}:${TAG}"

if docker image inspect "$IMAGE" >/dev/null 2>&1; then
    success "Jenkins image already exists"
    built
else
    if step "Building Jenkins image" docker compose build; then
        built
    else
        fail "Failed to build Jenkins image"
    fi
fi
