#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source ./env.sh
export MAESTRO_CLI_NO_ANALYTICS=1
export JAVA_TOOL_OPTIONS="-Djava.io.tmpdir=$CACHE/tmp"
sim=${1:-$(xcrun simctl list devices booted -j | python3 -c 'import json,sys; print(next(v["udid"] for l in json.load(sys.stdin)["devices"].values() for v in l if v["state"]=="Booted" and "iPhone" in v["name"]))')}
maestro --device "$sim" test --debug-output "$CACHE/maestro" --test-output-dir "$CACHE/maestro" tests/simulator.yaml
