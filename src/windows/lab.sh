#!/bin/bash
# Temporary performance lab, run by CI.
cd "$(dirname "$0")"
go build -ldflags "-H windowsgui -s -w" -o /tmp/new.exe ./app || exit 1
run() { (sleep 3; echo mem; echo stats; echo show; sleep 1; echo mem; echo stats; echo "type 80 100"; echo mem; echo stats; echo "type 300"; sleep 2; echo mem; echo stats; echo "key enter"; echo "type 80 60"; echo mem; echo stats; echo "type 300"; sleep 2; echo mem; echo stats; echo hide; sleep 3; echo mem; echo free; sleep 1; echo stats; echo "settings historial"; sleep 1; echo mem; echo settings-close; echo free) | "$@" --bench 2>&1 | sed "s/^/LAB $L | /"; }
L=default run /tmp/new.exe
L=gogc25 GOGC=25 run /tmp/new.exe
L=procs1 GOMAXPROCS=1 run /tmp/new.exe
L=procs2gc50 GOMAXPROCS=2 GOGC=50 run /tmp/new.exe
time go test ./app -run Partial -v | tail -3
