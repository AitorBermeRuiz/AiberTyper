#!/bin/bash
# Temporary performance lab, run by CI.
cd "$(dirname "$0")"
go version
flags='-H windowsgui -s -w'
go build -trimpath -ldflags "$flags" -o /tmp/new.exe ./app || exit 1
git worktree add -q /tmp/old 0a7e7a9 && (cd /tmp/old/src/windows && go build -trimpath -ldflags "$flags" -o /tmp/old.exe ./app)
(sleep 3; echo mem; echo map; echo show; sleep 1; echo presents; echo map; echo "type 300"; sleep 2; echo mem; echo map; echo hide; echo free; echo map; echo "settings historial"; sleep 1; echo settings-close; echo free; echo map) | LAB=1 /tmp/new.exe --bench 2>&1 | sed "s/^/LAB map | /"
for i in 1 2; do for e in old new; do (cd /tmp/old/src/windows && go run ./bench /tmp/$e.exe /tmp/shots-$e) 2>&1 | sed "s/^/LAB $e $i | /"; done; done
mkdir -p /tmp/lab; cp -r /tmp/shots-* /tmp/lab/
for f in /tmp/shots-new/*.png; do cmp "$f" "/tmp/shots-old/$(basename "$f")" >/dev/null && echo "LAB same $(basename "$f")" || echo "LAB differs $(basename "$f")"; done
