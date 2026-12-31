#!/bin/zsh
# Command Line Tools (no Xcode.app): XCTest is unavailable and Swift Testing's macro plugin
# isn't on the default search path, so point swiftc at it. Usage: scripts/test.sh [--filter X]
cd "$(dirname "$0")/.." && exec swift test -Xswiftc -plugin-path -Xswiftc /Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing "$@"
