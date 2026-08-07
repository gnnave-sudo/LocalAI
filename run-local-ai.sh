#!/usr/bin/env bash
# Run LocalAI in a container with NVIDIA GPU support.
# Supports Docker and Podman; defaults to whichever is installed.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Configuration
IMAGE="${LOCALAI_IMAGE:-localai/localai:latest-gpu-nvidia-cuda-12}"
NAME="${LOCALAI_NAME:-local-ai}"
# Bind to loopback only: the LocalAI API is unauthenticated, publishing on
# 0.0.0.0 would expose it on all interfaces. Override with LOCALAI_BIND if a
# wider bind is ever truly needed.
BIND_ADDR="${LOCALAI_BIND:-127.0.0.1}"
# Default host port 8081 (not 6969): the docker-compose stack already owns
# 127.0.0.1:6969, and this script runs a second, standalone GPU instance.
HOST_PORT="${LOCALAI_PORT:-8081}"
CONTAINER_PORT="${LOCALAI_CONTAINER_PORT:-8080}"
MODELS_DIR="${LOCALAI_MODELS_DIR:-${SCRIPT_DIR}/models}"
DATA_DIR="${LOCALAI_DATA_DIR:-${SCRIPT_DIR}/data}"
BACKENDS_DIR="${LOCALAI_BACKENDS_DIR:-${SCRIPT_DIR}/backends}"
CONFIG_DIR="${LOCALAI_CONFIG_DIR:-${SCRIPT_DIR}/configuration}"
IMAGES_DIR="${LOCALAI_IMAGES_DIR:-${SCRIPT_DIR}/images}"

# Detect runtime
if [[ -n "${LOCALAI_RUNTIME:-}" ]]; then
    RUNTIME="${LOCALAI_RUNTIME}"
elif command -v docker >/dev/null 2>&1; then
    RUNTIME="docker"
elif command -v podman >/dev/null 2>&1; then
    RUNTIME="podman"
else
    echo "Error: neither docker nor podman found in PATH." >&2
    exit 1
fi

# Validate runtime
if ! command -v "${RUNTIME}" >/dev/null 2>&1; then
    echo "Error: requested runtime '${RUNTIME}' not found." >&2
    exit 1
fi

echo "Using container runtime: ${RUNTIME}"
echo "Image: ${IMAGE}"
echo "Container name: ${NAME}"
echo "Port: ${BIND_ADDR}:${HOST_PORT}:${CONTAINER_PORT}"
echo "Models dir: ${MODELS_DIR}"

# Create host directories
mkdir -p "${MODELS_DIR}" "${DATA_DIR}" "${BACKENDS_DIR}" "${CONFIG_DIR}" "${IMAGES_DIR}"

# Remove existing container if present
if "${RUNTIME}" ps -a --format '{{.Names}}' | grep -qx "${NAME}"; then
    echo "Removing existing container '${NAME}'..."
    "${RUNTIME}" rm -f "${NAME}" >/dev/null
fi

# Build runtime-specific args
GPU_ARGS=()
if [[ "${RUNTIME}" == "docker" ]]; then
    GPU_ARGS=("--gpus" "all")
else
    GPU_ARGS=("--device" "nvidia.com/gpu=all")
fi

# Run
exec "${RUNTIME}" run -ti \
    --name "${NAME}" \
    -p "${BIND_ADDR}:${HOST_PORT}:${CONTAINER_PORT}" \
    "${GPU_ARGS[@]}" \
    -e "MODELS_PATH=/models" \
    -e "NVIDIA_DRIVER_CAPABILITIES=compute,utility" \
    -v "${MODELS_DIR}:/models" \
    -v "${DATA_DIR}:/data" \
    -v "${BACKENDS_DIR}:/backends" \
    -v "${CONFIG_DIR}:/configuration" \
    -v "${IMAGES_DIR}:/tmp/generated/images" \
    "${IMAGE}"
