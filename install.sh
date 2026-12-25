#!/bin/sh
# Build the buddy, copy everything to its permanent place and add the hooks.
set -e
cd "$(dirname "$0")"
mkdir -p build "$HOME/.claude-ping" "$HOME/.local/bin"
xcrun swiftc -O -swift-version 5 buddy/main.swift -o build/claude-buddy
build/claude-buddy --selftest >/dev/null
rm -rf "$HOME/.claude-ping/frames.new"
cp -R assets/frames "$HOME/.claude-ping/frames.new"
rm -rf "$HOME/.claude-ping/frames" && mv "$HOME/.claude-ping/frames.new" "$HOME/.claude-ping/frames"
cp assets/question.mp3 assets/done.mp3 "$HOME/.claude-ping/"
cp build/claude-buddy "$HOME/.claude-ping/claude-buddy.new" && mv "$HOME/.claude-ping/claude-buddy.new" "$HOME/.claude-ping/claude-buddy"
cp claude-ping "$HOME/.local/bin/claude-ping.new" && chmod 755 "$HOME/.local/bin/claude-ping.new"
mv "$HOME/.local/bin/claude-ping.new" "$HOME/.local/bin/claude-ping"
"$HOME/.local/bin/claude-ping" install
