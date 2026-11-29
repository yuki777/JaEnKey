#!/bin/sh
# Support/Info.plist の CFBundleVersion（ビルド番号）を 1 つ上げる。
# tagpr がリリース用の PR を作るたびに、main の内容に対して 1 回呼ぶ（.tagpr の command）。
# Sparkle は、どちらの版が新しいかをこの番号で比べるので、リリースのたびに必ず大きくする。
set -eu

perl -0pi -e '
  s{(<key>CFBundleVersion</key>\s*<string>)(\d+)(</string>)}{$1 . ($2 + 1) . $3}e
    or die "Support/Info.plist に、整数の CFBundleVersion が見つかりません\n"
' Support/Info.plist
