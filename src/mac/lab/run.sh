#!/bin/bash
# Temporary performance lab, run by CI.
cd "$(dirname "$0")/../../.."
out=/tmp/lab; mkdir -p $out
sudo xcode-select -s "$(ls -d /Applications/Xcode_26*.app | sort -V | tail -1)"; xcodebuild -version
for t in drive shots compare; do swiftc -O src/mac/lab/$t.swift -o $out/$t || exit 1; done
cp -R src/mac/lab /tmp/labsrc
(cd src/mac; swift build -c release 2>&1 | grep -E "error|warning: var|Build" | sort -u; ./test.sh 2>&1 | tail -3; ./build.sh > /dev/null || echo "LAB build failed")
build() { # <commit or here> <name> [switches]
  git worktree add -q -f --detach /tmp/w-$2 $1
  python3 /tmp/labsrc/patch.py /tmp/w-$2/src/mac $3 && /tmp/w-$2/src/mac/build.sh > $out/build-$2.txt 2>&1 || { tail -30 $out/build-$2.txt; exit 1; }
}
build 0a7e7a9 old; build HEAD new ink
bin() { echo /tmp/w-$1/build/AiberTyper.app/Contents/MacOS/AiberTyper; }
export LABTEXT=1
$out/shots $(bin old) $out/old; $out/shots $(bin old) $out/old2 > /dev/null
for s in start typed wrong far result ghost; do $out/compare $out/old-$s.png $out/old2-$s.png; done
shoot() { # <binary> <prefix>
  $out/shots $1 $out/$2 > $out/log.txt 2>&1; grep -E "2x|shot start|LAB ctm" $out/log.txt | sort | uniq -c | head -8; }
cmp() { for s in start typed wrong far result ghost; do $out/compare $out/$1-$s.png $out/$2-$s.png; done; }
echo "LAB at 1x"; shoot $(bin new) new-u; cmp old new-u
echo "LAB at 2x"; export LAB2X=1; shoot $(bin old) old2x; shoot $(bin old) old2xb; cmp old2x old2xb
for ink in u h r p; do echo "LAB ink $ink"; LABINK=$ink shoot $(bin new) new2x-$ink; cmp old2x new2x-$ink; done; unset LAB2X
$out/drive $(bin old) warm > /dev/null; $out/drive $(bin new) warm > /dev/null
for r in 1 2 3 4; do $out/drive $(bin old) old; $out/drive $(bin new) new; done
mkdir -p $out/dump; $out/drive $(bin new) new $out/dump
f=$out/dump/new-type.txt; echo "=== $f"; sed -n '/Call graph/,/Total number/p' $f | awk '{match($0,/[0-9]+ /); n=substr($0,RSTART,RLENGTH)+0; if (n>=5) print}' | sed 's/^[ +!:|]*//' | cut -c1-130 | head -330
echo "=== footprint"; head -40 $out/dump/new-footprint.txt
for f in old-wrong new-u-wrong old2x-wrong new2x-u-wrong old2x-start new2x-u-start; do echo "IMG $f $(base64 -i $out/$f.png | tr -d '\n')"; done
exit 0
