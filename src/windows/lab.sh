#!/bin/bash
# Temporary: looks for a partial frame that differs once in a while.
cd "$(dirname "$0")"
go test -c -o /tmp/app.test.exe ./app || exit 1
cd app
for i in $(seq 40); do /tmp/app.test.exe -test.run Partial 2>&1 | grep -v "^FAIL\|^PASS" | sed "s/^/LAB $i | /"; done
exit 0
