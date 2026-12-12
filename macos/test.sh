#!/bin/bash
# Compiles and runs the calculator logic tests (macOS, Xcode or Command Line Tools).
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build
xcrun --sdk macosx swiftc -parse-as-library Sources/Engine.swift Sources/Models.swift Tests/CalculatorTests.swift -o build/calc-tests
./build/calc-tests
