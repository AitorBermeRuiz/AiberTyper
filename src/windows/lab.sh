#!/bin/bash
# Temporary: looks for a partial frame that differs once in a while.
cd "$(dirname "$0")"
powershell -c "(Get-CimInstance Win32_Processor).Name" | sed 's/^/LAB cpu /'
go vet ./app > /dev/null 2>&1
go test -c -o /tmp/app.test.exe ./app || exit 1
cd app
run() { # <label> <times>
  n=0; for i in $(seq $2); do if /tmp/app.test.exe -test.run Partial > /tmp/o$1 2>&1; then n=$((n+1)); else grep -E "LAB|partial_test" /tmp/o$1 | head -45 | sed "s/^/$1 $i | /"; fi; done; echo "LAB $1: $n of $2 passed"; }
export LABLOCK=1; for w in 4 5 6; do run lock$w 14 & done; wait
export LABLOCK=1
for w in 1 2 3; do run lock$w 14 & done; wait
