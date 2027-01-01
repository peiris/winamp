#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
swiftc -enable-bare-slash-regex Sources/Model.swift Tests/ModelTests.swift -o .build/model-tests
.build/model-tests
swiftc -enable-bare-slash-regex -parse-as-library Sources/{Model,YouTube,Download,NetEase}.swift Tests/NetEaseTests.swift \
  -o .build/netease-tests
.build/netease-tests
