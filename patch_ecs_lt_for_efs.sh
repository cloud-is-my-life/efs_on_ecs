#!/bin/bash
# ECS 클러스터의 EC2 Capacity Provider LT에 amazon-efs-utils를 추가하고
# ASG Instance Refresh를 실행합니다.
#
# Usage: ./patch_ecs_lt_for_efs.sh <ecs-cluster-name>

set -euo pipefail

CLUSTER="${1:?Usage: $0 <ecs-cluster-name>}"

echo "==> Cluster: $CLUSTER"

# 1. 클러스터에 연결된 Capacity Provider 이름 수집 (Fargate 제외)
echo ""
echo "[1/6] Finding EC2 capacity providers..."
CP_NAMES=$(aws ecs describe-clusters \
  --clusters "$CLUSTER" \
  --query "clusters[0].capacityProviders" \
  --output json | \
  jq -r '.[] | select(. != "FARGATE" and . != "FARGATE_SPOT")')

if [ -z "$CP_NAMES" ]; then
  echo "ERROR: No EC2 capacity provider found on cluster '$CLUSTER'."
  exit 1
fi

echo "  Found: $(echo "$CP_NAMES" | tr '\n' ' ')"

# 여러 캐파 프로바이더가 있을 경우 첫 번째 사용
CP_NAME=$(echo "$CP_NAMES" | head -1)

# 2. Capacity Provider → ASG 이름
echo ""
echo "[2/6] Resolving ASG from capacity provider '$CP_NAME'..."
ASG_NAME=$(aws ecs describe-capacity-providers \
  --capacity-providers "$CP_NAME" \
  --query "capacityProviders[0].autoScalingGroupProvider.autoScalingGroupArn" \
  --output text | awk -F/ '{print $NF}')

echo "  ASG: $ASG_NAME"

# 3. ASG → Launch Template ID & 현재 버전
echo ""
echo "[3/6] Getting Launch Template from ASG..."
LT_JSON=$(aws autoscaling describe-auto-scaling-groups \
  --auto-scaling-group-names "$ASG_NAME" \
  --query "AutoScalingGroups[0].LaunchTemplate" \
  --output json)

LT_ID=$(echo "$LT_JSON" | jq -r '.LaunchTemplateId')
LT_NAME=$(echo "$LT_JSON" | jq -r '.LaunchTemplateName')
LT_VERSION=$(echo "$LT_JSON" | jq -r '.Version')

echo "  LT ID  : $LT_ID"
echo "  LT Name: $LT_NAME"
echo "  Version: $LT_VERSION"

# 4. 현재 UserData 디코딩 및 amazon-efs-utils 추가
echo ""
echo "[4/6] Patching UserData..."
CURRENT_UD=$(aws ec2 describe-launch-template-versions \
  --launch-template-id "$LT_ID" \
  --versions "$LT_VERSION" \
  --query "LaunchTemplateVersions[0].LaunchTemplateData.UserData" \
  --output text)

DECODED_UD=$(echo "$CURRENT_UD" | base64 --decode)

# 이미 적용된 경우 스킵
if echo "$DECODED_UD" | grep -q "amazon-efs-utils"; then
  echo "  amazon-efs-utils already present in UserData. Skipping patch."
  PATCHED_UD="$DECODED_UD"
else
  # EFS_CLUSTER 라인 뒤에 amazon-efs-utils 설치 추가
  PATCHED_UD=$(echo "$DECODED_UD"; echo "yum install -y amazon-efs-utils")
  echo "  Added: yum install -y amazon-efs-utils"
fi

echo "  --- Resulting UserData ---"
echo "$PATCHED_UD" | sed 's/^/  /'
echo "  --------------------------"

ENCODED_UD=$(echo "$PATCHED_UD" | base64 | tr -d '\n')

# 5. 새 LT 버전 생성
echo ""
echo "[5/6] Creating new Launch Template version..."
NEW_VERSION=$(aws ec2 create-launch-template-version \
  --launch-template-id "$LT_ID" \
  --source-version "$LT_VERSION" \
  --launch-template-data "{\"UserData\":\"$ENCODED_UD\"}" \
  --query "LaunchTemplateVersion.VersionNumber" \
  --output text)

echo "  New LT version: $NEW_VERSION"

# ASG가 $Latest を使うように更新
aws autoscaling update-auto-scaling-group \
  --auto-scaling-group-name "$ASG_NAME" \
  --launch-template "LaunchTemplateId=$LT_ID,Version=\$Latest"

echo "  ASG updated to use \$Latest LT version."

# 6. Instance Refresh 시작
echo ""
echo "[6/6] Starting instance refresh..."
REFRESH_ID=$(aws autoscaling start-instance-refresh \
  --auto-scaling-group-name "$ASG_NAME" \
  --preferences '{"MinHealthyPercentage":0,"InstanceWarmup":60}' \
  --query "InstanceRefreshId" \
  --output text)

echo "  Instance Refresh ID: $REFRESH_ID"
echo ""
echo "Done. Instances will be replaced with the patched Launch Template."
echo "Monitor progress:"
echo "  aws autoscaling describe-instance-refreshes \\"
echo "    --auto-scaling-group-name \"$ASG_NAME\" \\"
echo "    --instance-refresh-ids \"$REFRESH_ID\""
