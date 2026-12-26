#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
swiftc -enable-bare-slash-regex Sources/Model.swift Tests/ModelTests.swift -o .build/model-tests
.build/model-tests
