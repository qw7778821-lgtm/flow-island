#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build
base="$PWD/.build"
if [[ ! -d "$base/converter/.git" ]]; then
  git clone --depth=1 --branch v0.3.0 https://github.com/qw7778821-lgtm/format-firstaid.git "$base/converter"
fi
cd "$base/converter"
test "$(git rev-parse HEAD)" = fcd5ac35b1b64192918b07d29aedb8dd582d9b9a
python3 -m venv "$base/venv"
source "$base/venv/bin/activate"
python -m pip install -r requirements.txt pyinstaller
PYTHON=python bash build_worker.sh
cd ../..
WORKER="$base/converter/dist/worker_bin" bash build.sh
