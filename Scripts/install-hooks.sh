#!/usr/bin/env bash
# Point git at Scripts/ for hooks. Run once after cloning.
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"
git config core.hooksPath Scripts
chmod +x Scripts/pre-commit
echo "Git hooks installed (core.hooksPath=Scripts)."
