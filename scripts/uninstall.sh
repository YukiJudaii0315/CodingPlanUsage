#!/usr/bin/env bash
set -euo pipefail

pkill -f "kimi_web_widget.py" > /dev/null 2>&1 || true
pkill -f "KimiNativeStatus" > /dev/null 2>&1 || true
pkill -f "KimiCodingPlan" > /dev/null 2>&1 || true

echo "Kimi Coding Plan status item stopped."
