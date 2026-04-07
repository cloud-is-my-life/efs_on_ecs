#!/bin/sh
set -e

EFS_MOUNT="/mnt/efs"
LOG_FILE="$EFS_MOUNT/demo.log"
HOSTNAME=$(hostname)

echo "============================================"
echo " ECS on EFS Demo"
echo "============================================"
echo ""

# EFS 마운트 여부 확인
if mountpoint -q "$EFS_MOUNT"; then
    echo "[OK] EFS is mounted at $EFS_MOUNT"
else
    echo "[WARN] $EFS_MOUNT is not a mountpoint. Proceeding anyway..."
fi

# EFS에 타임스탬프 기록
echo "Writing to EFS..."
echo "[$(date -u +"%Y-%m-%dT%H:%M:%SZ")] Container $HOSTNAME started" >> "$LOG_FILE"

# 누적 로그 출력
echo ""
echo "--- Contents of $LOG_FILE ---"
cat "$LOG_FILE"
echo "--- End of log ($(wc -l < "$LOG_FILE") lines total) ---"
echo ""
echo "This file persists on EFS across container restarts."
echo "============================================"
