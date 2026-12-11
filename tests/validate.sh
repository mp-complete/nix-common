#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
python3 tests/check-boundary.py
# Explicit path overrides also avoid Nix 2.26's Git-subdirectory relative-input
# ambiguity. Only synthetic data is used; no credentials/private repo required.
consumer_args=(--override-input nix-common "path:$PWD"
  --override-input consumer-data "path:$PWD/example/fixture-data" --no-write-lock-file)
nix eval --json ./example#consumerContract "${consumer_args[@]}"
node --test modules/ai/extensions/_local/pi-scan-guard/test/*.test.mjs
if [[ ${1:-} == --build ]]; then
  nix build ./example#checks.x86_64-linux.consumer "${consumer_args[@]}" --no-link
  nix flake check --no-write-lock-file
else
  nix flake check --no-build --no-write-lock-file
fi
