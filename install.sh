#!/bin/sh
# Build the buddy, copy everything to its permanent place and add the hooks.
set -e
cd "$(dirname "$0")"
if [ "$(uname)" != Darwin ]; then echo "claude-ping only works on macOS."; exit 1; fi
if ! xcrun --find swiftc >/dev/null 2>&1; then
  echo "Apple's command line tools are missing. Run: xcode-select --install"
  echo "Then run ./install.sh again."
  exit 1
fi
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

echo
echo "Installed. Meet your buddy:  claude-ping buddy"
case ":$PATH:" in
  *":$HOME/.local/bin:"*) ;;
  *) echo "First add claude-ping to your PATH, then open a new terminal:"
     echo "  echo 'export PATH=\"\$HOME/.local/bin:\$PATH\"' >> ~/.zshrc" ;;
esac
