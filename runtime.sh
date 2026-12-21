#!/bin/bash
set -euo pipefail
# Usage: bash runtime.sh path/to/runtime.tar.gz
src=$(cd "$(dirname "$0")" && pwd)
scratch=$(mktemp -d "${TMPDIR:-/tmp}/Whisprout-runtime.XXXXXXXX")
trap 'rm -rf "$scratch"' EXIT
export MACOSX_DEPLOYMENT_TARGET=15.0
export UV_PYTHON_INSTALL_DIR="$scratch/interpreters"
uv python install 3.12.12 --no-bin
python="$UV_PYTHON_INSTALL_DIR/cpython-3.12.12-macos-aarch64-none/bin/python3.12"
uv pip install --python "$python" --python-platform aarch64-apple-darwin --only-binary :all: --target "$scratch/deps" -r "$src/requirements.txt"
"$python" "$src/Source/pack.py" "$(dirname "$(dirname "$python")")" "$scratch/deps" "$1"
