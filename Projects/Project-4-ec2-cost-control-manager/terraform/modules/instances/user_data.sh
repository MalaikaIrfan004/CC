#!/bin/bash
set -euo pipefail

if ! command -v python3 >/dev/null 2>&1; then
    dnf install -y python3
fi
