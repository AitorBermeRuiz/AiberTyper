#!/bin/bash
# Temporary performance lab, run by CI.
cd "$(dirname "$0")/../../.."
out=/tmp/lab; mkdir -p $out
sudo xcode-select -s "$(ls -d /Applications/Xcode_26*.app | sort -V | tail -1)"; xcodebuild -version
for t in drive shots compare; do swiftc -O src/mac/lab/$t.swift -o $out/$t || exit 1; done
cp -R src/mac/lab /tmp/labsrc
(cd src/mac; swift build -c release 2>&1 | grep -E "error|warning: var|Build" | sort -u; ./test.sh 2>&1 | tail -3; ./build.sh > /dev/null || echo "LAB build failed")
build() { # <commit or here> <name> [switches]
  rm -rf /tmp/w-$2; if [ $1 = here ]; then cp -R . /tmp/w-$2; else git worktree add -q -f /tmp/w-$2 $1; fi
  python3 /tmp/labsrc/patch.py /tmp/w-$2/src/mac $3 && /tmp/w-$2/src/mac/build.sh > $out/build-$2.txt 2>&1 || { tail -30 $out/build-$2.txt; exit 1; }
}
build 0a7e7a9 old; build here new ink
bin() { echo /tmp/w-$1/build/AiberTyper.app/Contents/MacOS/AiberTyper; }
export LABTEXT=1
$out/shots $(bin old) $out/old; $out/shots $(bin old) $out/old2 > /dev/null
for s in start typed wrong far result ghost; do $out/compare $out/old-$s.png $out/old2-$s.png; done
for ink in u n h r uS nS hS rS uQ hQ; do echo "LAB ink $ink"; LABINK=$ink $out/shots $(bin new) $out/new-$ink > $out/log.txt; [ $ink = u ] && cat $out/log.txt; for s in start typed wrong far result ghost; do $out/compare $out/old-$s.png $out/new-$ink-$s.png; done; done
$out/drive $(bin old) warm > /dev/null; $out/drive $(bin new) warm > /dev/null
for r in 1 2 3; do $out/drive $(bin old) old; $out/drive $(bin new) new; LABDROP=1 $out/drive $(bin new) new-drop; done
mkdir -p $out/dump; $out/drive $(bin new) new $out/dump
f=$out/dump/new-type.txt; echo "=== $f"; sed -n '/Call graph/,/Total number/p' $f | awk '{match($0,/[0-9]+ /); n=substr($0,RSTART,RLENGTH)+0; if (n>=5) print}' | sed 's/^[ +!:|]*//' | cut -c1-130 | head -330
echo "=== footprint"; head -40 $out/dump/new-footprint.txt
for f in old-typed old-result new-u-typed new-u-result new-u-ghost; do sips -Z 1300 $out/$f.png --out /tmp/$f.jpg -s format jpeg -s formatOptions 80 > /dev/null 2>&1; echo "IMG $f $(base64 -i /tmp/$f.jpg | tr -d '\n')"; done
exit 0
