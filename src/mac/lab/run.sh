#!/bin/bash
# Temporary performance lab, run by CI.
cd "$(dirname "$0")/../../.."
out=/tmp/lab; mkdir -p $out
sysctl -n hw.model machdep.cpu.brand_string hw.ncpu; sw_vers; system_profiler SPDisplaysDataType | head -30
swiftc -O src/mac/lab/drive.swift -o $out/drive || exit 1
swiftc -O src/mac/lab/poc.swift -o $out/poc
python3 src/mac/lab/patch.py && src/mac/build.sh > $out/build.txt 2>&1 || { cat $out/build.txt; exit 1; }
app=$PWD/build/AiberTyper.app/Contents/MacOS/AiberTyper
$out/drive $app warm > /dev/null
for r in 1 2; do
  for m in bar layers text swiftui; do POC=$m $out/drive $out/poc poc-$m; done
  for v in base noblur nologo nobg noclip noglow noblur,nologo nostats notext nohead,nofoot nohead,nofoot,nostats,notext; do LAB=$v $out/drive $app $v; done
done
LAB=base $out/drive $app base $out
POC=layers $out/drive $out/poc layers $out
for f in $out/*-footprint.txt; do echo "=== $f"; head -60 $f; done
for f in $out/*-vmmap.txt; do echo "=== $f"; tail -70 $f; done
echo "=== heap"; head -60 $out/base-heap.txt
for f in base-open base-type; do echo "=== $f"; sed -n '/Call graph/,/Total number/p' $out/$f.txt | awk '{match($0,/[0-9]+ /); n=substr($0,RSTART,RLENGTH)+0; if (n>=6) print}' | cut -c1-210 | head -420; echo "=== $f top"; sed -n '/Sort by top/,/Binary Images/p' $out/$f.txt | head -50; done
