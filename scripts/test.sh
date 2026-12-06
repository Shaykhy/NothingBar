#!/bin/zsh
# Unit tests + fuzzer for the protocol layer. Optional arg: fuzz iterations.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
# Built without -O so array bounds and integer overflow checks stay at their strictest.
swiftc -swift-version 5 Sources/NothingBar/Protocol.swift Tests/main.swift -o build/protocol-tests
build/protocol-tests "${1:-200000}"
