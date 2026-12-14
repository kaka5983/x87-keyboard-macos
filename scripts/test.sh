#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
swiftc -warnings-as-errors -o .build/keys \
    Sources/{Actions,Device,FileMove,Keyboard,KeyState,Modifiers,Rules,StreamKeys,TapSession}.swift \
    Tests/{Check,Regression}.swift
.build/keys
swiftc -warnings-as-errors -o .build/stream \
    Sources/{KeyState,Rules,StreamKeys}.swift Tests/StreamCheck.swift
.build/stream
