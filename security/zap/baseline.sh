#!/usr/bin/env bash
set -euo pipefail

: "${ZAP_TARGET_URL:?Set ZAP_TARGET_URL to an owned non-production test deployment}"

WORKSPACE_DIR="${WORKSPACE:-$PWD}"
case "$WORKSPACE_DIR" in
  /var/jenkins_home/*) ;;
  *)
    echo "Expected Jenkins workspace under /var/jenkins_home; got: $WORKSPACE_DIR" >&2
    exit 1
    ;;
esac

mkdir -p "$WORKSPACE_DIR/reports/zap"

# Jenkins workspaces live in the named jenkins_home volume. Mount that same
# volume into ZAP instead of asking the Docker daemon to bind-mount a path
# that exists only inside the Jenkins controller container.
docker run --rm --network host \
  -v jenkins_home:/var/jenkins_home \
  -w "$WORKSPACE_DIR" \
  ghcr.io/zaproxy/zaproxy:stable \
  zap-baseline.py \
    -t "$ZAP_TARGET_URL" \
    -m 5 \
    -I \
    -r reports/zap/zap-baseline.html \
    -J reports/zap/zap-baseline.json
