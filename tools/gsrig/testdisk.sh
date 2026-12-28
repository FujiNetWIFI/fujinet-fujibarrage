#!/usr/bin/env bash
# testdisk.sh -- build/test.po: the disk as built (r2r/apple2/barrage.po)
# with the TEST=1 build's BARRGS on it, for refcheck.py and scenes
set -euo pipefail
cd "$(dirname "$0")/../.."
defoogi make -j6 -f tools/apple2gs/build.mk FUJINET_LIB="${FUJINET_LIB:-5.1.0}" TEST=1 all > build/testdisk.log 2>&1 ||
    { grep -i "error\|overflow" build/testdisk.log; exit 1; }
cp r2r/apple2/barrage.po build/test.po
defoogi sh -c 'ac -d build/test.po BARRGS; ac -p build/test.po BARRGS BIN 0x0803 < build/apple2gs-test/barrgs;
    ac -g build/test.po BARRGS | cmp - build/apple2gs-test/barrgs'
