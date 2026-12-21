#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
runtime=true
for arg in "$@"; do
  case $arg in
    --ci | --fast) runtime=false ;;
    *) exit 2 ;;
  esac
done
node --test tests/model.test.cjs
if "$runtime"; then
  python3 -I tests/runtime.py
else
  echo "SKIP offscreen Quickshell (--ci/--fast)"
fi
