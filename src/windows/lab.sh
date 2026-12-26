#!/bin/bash
# Temporary: looks for a partial frame that differs once in a while.
cd "$(dirname "$0")"
sed -i 's/{1, 1.25, 2}/{2}/' app/partial_test.go
go test -c -o /tmp/app.test.exe ./app || exit 1
cd app
for w in 1 2 3 4; do (n=0; for i in $(seq 70); do /tmp/app.test.exe -test.run Partial > /tmp/o$w 2>&1 && n=$((n+1)) || sed "s/^/LAB $w $i | /" /tmp/o$w; done; echo "LAB worker $w: $n passed") & done
wait
