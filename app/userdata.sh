#!/bin/bash
# ECS EC2 인스턴스 User Data 스크립트
# - ECS 클러스터 등록
# - amazon-efs-utils 설치 (ECS Agent가 EFS 마운트 시 필요)

set -e

### 1. ECS 클러스터 이름 설정 (콘솔에서 생성한 클러스터 이름으로 변경)
ECS_CLUSTER_NAME="efs-demo-cluster"

echo ECS_CLUSTER=$ECS_CLUSTER_NAME >> /etc/ecs/ecs.config

### 2. amazon-efs-utils 설치
# ECS Agent가 Task Definition의 efsVolumeConfiguration을 처리할 때 사용
yum install -y amazon-efs-utils

### 3. (선택) ECS Agent가 EFS IAM 인증을 사용하는 경우 stunnel 활성화
# Task Definition에서 "transitEncryption": "ENABLED" 설정 시 필요
# amazon-efs-utils 설치 시 자동으로 포함됨

echo "User data script completed."
