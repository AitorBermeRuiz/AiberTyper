#!/bin/bash
# Temporary performance lab, run by CI.
cd "$(dirname "$0")"
go version
flags='-H windowsgui -s -w'
go build -trimpath -ldflags "$flags" -o /tmp/new.exe ./app || exit 1
git worktree add -q /tmp/old 0a7e7a9 && (cd /tmp/old/src/windows && go build -trimpath -ldflags "$flags" -o /tmp/old.exe ./app)
for i in 1 2 3; do go test ./app -count=1 -run 'Partial' -v 2>&1 | grep -v FAIL; done | sed "s/^/LAB test | /"
for i in 1 2; do for e in old new; do (cd /tmp/old/src/windows && go run ./bench /tmp/$e.exe /tmp/shots-$e) 2>&1 | sed "s/^/LAB $e $i | /"; done; done
