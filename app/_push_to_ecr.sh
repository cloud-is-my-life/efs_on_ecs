#!/bin/bash
set -euo pipefail

# Usage: ./_push_to_ecr.sh <ecr-repo-name> [image-tag]

REPO_NAME="${1:?Usage: $0 <ecr-repo-name> [image-tag]}"
IMAGE_TAG="${2:-latest}"

ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
REGION=$(aws configure get region)
REGISTRY="$ACCOUNT_ID.dkr.ecr.$REGION.amazonaws.com"
FULL_IMAGE="$REGISTRY/$REPO_NAME:$IMAGE_TAG"

echo "Account : $ACCOUNT_ID"
echo "Region  : $REGION"
echo "Image   : $FULL_IMAGE"
echo ""

# ECR 로그인
echo ">> Logging in to ECR..."
aws ecr get-login-password --region "$REGION" \
  | docker login --username AWS --password-stdin "$REGISTRY"

# ECR 레포지토리 없으면 생성
if ! aws ecr describe-repositories --repository-names "$REPO_NAME" --region "$REGION" \
     > /dev/null 2>&1; then
  echo ">> Repository '$REPO_NAME' not found. Creating..."
  aws ecr create-repository --repository-name "$REPO_NAME" --region "$REGION" \
    --image-scanning-configuration scanOnPush=true \
    --query 'repository.repositoryUri' --output text
fi

# 빌드 (EC2 x86_64 대상으로 amd64 고정)
echo ">> Building image..."
docker buildx build --platform linux/amd64 -t "$FULL_IMAGE" "$(dirname "$0")"

# 푸시
echo ">> Pushing image..."
docker push "$FULL_IMAGE"

echo ""
echo "Done: $FULL_IMAGE"
