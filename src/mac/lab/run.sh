#!/bin/bash
# Temporary: the README renders of the build before this work against the ones of now.
cd "$(dirname "$0")/../../.."
out=/tmp/lab; mkdir -p $out
sudo xcode-select -s "$(ls -d /Applications/Xcode_26*.app | sort -V | tail -1)"
swiftc -O src/mac/lab/compare.swift -o $out/compare || exit 1
git worktree add -q -f --detach /tmp/w-old 0a7e7a9
src/mac/readme-assets.sh > $out/new.txt 2>&1 & (/tmp/w-old/src/mac/readme-assets.sh > $out/old.txt 2>&1); wait
echo "LAB new"; tail -5 $out/new.txt; echo "LAB old"; tail -5 $out/old.txt
for f in docs/assets/*.png docs/assets/*.gif; do $out/compare /tmp/w-old/$f $f; done; git status --short docs
for f in typing-es results; do sips -Z 700 -s format jpeg docs/assets/$f.png --out $out/$f.jpg > /dev/null; echo "IMG $f $(base64 -i $out/$f.jpg | tr -d '\n')"; done
exit 0
