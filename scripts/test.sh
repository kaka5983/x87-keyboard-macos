#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
swiftc -warnings-as-errors -o .build/keys \
    Sources/{Actions,Device,Keyboard,Modifiers,Rules,StreamKeys}.swift Tests/Check.swift
.build/keys
swiftc -warnings-as-errors -o .build/stream \
    Sources/{Rules,StreamKeys}.swift Tests/StreamCheck.swift
.build/stream
