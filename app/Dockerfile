FROM alpine:3.19

RUN apk add --no-cache coreutils

WORKDIR /app

COPY entrypoint.sh .
RUN chmod +x entrypoint.sh

# EFS 마운트 포인트 디렉토리 생성
RUN mkdir -p /mnt/efs

ENTRYPOINT ["/app/entrypoint.sh"]
