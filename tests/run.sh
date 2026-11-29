#!/bin/bash
# Logic tests on the build machine (macOS): the Foundation-only core of the app (library, offline coach, prompts,
# answer reading, chat merging) and the API client against a stand-in server on this machine. No key, no network.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build-tests

python3 tools/lib_check.py

xcrun swiftc -O -parse-as-library -module-name TalkerCore App/Core/*.swift tests/CoreTests.swift -o build-tests/coretests

PORT=18765
python3 tests/mock_api.py "$PORT" > build-tests/mock.log 2>&1 &
MOCK=$!
trap 'kill $MOCK 2>/dev/null || true' EXIT
for _ in $(seq 1 50); do
    curl -s -o /dev/null "http://127.0.0.1:$PORT/health" && break
    sleep 0.1
done
build-tests/coretests App/Resources/library.json "http://127.0.0.1:$PORT"
