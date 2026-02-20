#!/bin/bash

# Temporal Admin Tools Docker Build and Push to ECR Script
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="${SCRIPT_DIR}"

# Configuration
AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
AWS_REGION="ap-southeast-1"
ECR_REPOSITORY="temporal-admin-tools"

TEMPORAL_VERSION="v1.26.4"
LOCAL_SHA_TAG="sha-b612530"
ECR_BASE="${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com/${ECR_REPOSITORY}"

echo "Logging into AWS ECR..."
aws ecr get-login-password --region ${AWS_REGION} | docker login --username AWS --password-stdin ${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com

echo "Building AMD64 and ARM64 binaries..."
cd "${REPO_DIR}"
GOTOOLCHAIN=go1.25.7 GOFLAGS=-mod=mod make bins

echo "Building and pushing multi-arch Docker image (${TEMPORAL_VERSION})..."
IMAGE_SHA_TAG=${LOCAL_SHA_TAG} \
IMAGE_BRANCH_TAG=$(git rev-parse --abbrev-ref HEAD | tr '/' '-') \
TEMPORAL_SHA=$(git submodule status -- temporal | cut -c2-41) \
TCTL_SHA=$(git submodule status -- tctl | cut -c2-41) \
DOCKER_BUILDX_CACHE_FROM="" \
DOCKER_BUILDX_CACHE_TO="" \
ECR_BASE=${ECR_BASE} \
ECR_VERSION=${TEMPORAL_VERSION} \
docker buildx bake admin-tools \
  -f docker-bake.hcl \
  -f "${SCRIPT_DIR}/bake-admin-tools-ecr-override.hcl" \
  --push

echo "Successfully built and pushed:"
echo "   ${ECR_BASE}:${TEMPORAL_VERSION}"
echo "   ${ECR_BASE}:latest"

echo "Verifying multi-arch manifest..."
docker buildx imagetools inspect ${ECR_BASE}:${TEMPORAL_VERSION}
