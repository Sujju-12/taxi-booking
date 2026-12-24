#!/usr/bin/env bash
set -euo pipefail
: "${ZAP_TARGET_URL:?Set ZAP_TARGET_URL to an owned non-production test deployment}"
mkdir -p reports/zap
docker run --rm --network host -v "$PWD/reports/zap:/zap/wrk/:rw" ghcr.io/zaproxy/zaproxy:stable zap-baseline.py -t "$ZAP_TARGET_URL" -m 5 -I -r zap-baseline.html -J zap-baseline.json
