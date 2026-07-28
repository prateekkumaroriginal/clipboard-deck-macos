#!/bin/bash

set -euo pipefail

project_dir="$(cd "$(dirname "$0")/.." && pwd)"
app_dir="$project_dir/dist/ClipboardDeck.app"
contents_dir="$app_dir/Contents"
macos_dir="$contents_dir/MacOS"

cd "$project_dir"
swift build -c release

mkdir -p "$macos_dir"
cp ".build/release/ClipboardDeck" "$macos_dir/ClipboardDeck"
cp "Resources/Info.plist" "$contents_dir/Info.plist"
chmod 755 "$macos_dir/ClipboardDeck"

codesign --force --deep --sign "${CODE_SIGN_IDENTITY:--}" "$app_dir"
echo "Built $app_dir"
