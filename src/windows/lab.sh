#!/bin/bash
# Temporary: the first runs of the test of partial frames on a machine that has just started.
cd "$(dirname "$0")"
case $1 in c*) export LABCOLD=1;; esac
go test -c -o /tmp/app.test.exe ./app || exit 1
cd app
for w in 1 2 3; do (/tmp/app.test.exe -test.run Partial > /tmp/o$w 2>&1; echo "LAB $1 $w $(grep -E "PASS|partial_test" /tmp/o$w | head -1)") & done; wait
