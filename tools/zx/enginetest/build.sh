#!/bin/sh
# build.sh -- M0's engine test: build/zx/enginetest/et.tap (tools/zx/mktap.py).
# z88dk in the defoogi container unless installed (tools/z80/z88dk); the
# engine is made from src/zxspectrum/nirvana.asm.m4 with m4 first, and
# fujinet-lib (build/fnlib-zx: tools/z80/mkfnlib.sh) must be there.
set -e
cd "$(dirname "$0")/../../.."
B=build/zx/enginetest
mkdir -p "$B" gen/zxspectrum
m4 -I src/zxspectrum src/zxspectrum/nirvana.asm.m4 > gen/zxspectrum/nirvana.asm
INC="-Isrc/zxspectrum -Ibuild/fnlib-zx/include"
CC="zcc +zx -compiler=sdcc -SO2 $INC"
tools/z80/z88dk sh -c "
$CC ${ET_FLAGS:-} -c -o $B/main.o tools/zx/enginetest/main.c &&
$CC -c --codeseg FARA --constseg FARA -o $B/fartest.o tools/zx/enginetest/fartest.c &&
$CC -c -o $B/count.o tools/zx/enginetest/count.asm &&
$CC -c -o $B/stubs.o tools/zx/enginetest/stubs.asm &&
$CC -c -o $B/isr.o src/zxspectrum/isr.asm &&
$CC -c -o $B/slot.o src/zxspectrum/slot.asm &&
$CC -c -o $B/zxboot.o src/zxspectrum/zxboot.asm &&
$CC -c -o $B/nirvana.o gen/zxspectrum/nirvana.asm &&
zcc +zx -compiler=sdcc -m -o $B/et.bin \
  -pragma-define:CRT_ORG_CODE=0x6000 -pragma-define:REGISTER_SP=0xDC03 \
  -pragma-define:CRT_ENABLE_STDIO=0 -pragma-define:CLIB_FOPEN_MAX=0 -pragma-define:CLIB_OPEN_MAX=0 \
  -pragma-define:CRT_ENABLE_EIDI=1 -pragma-define:CRT_INITIALIZE_BSS=1 \
  -pragma-redirect:fputc_cons=l_ret \
  $B/main.o $B/fartest.o $B/count.o $B/stubs.o $B/isr.o $B/slot.o $B/zxboot.o $B/nirvana.o \
  -Lbuild/fnlib-zx -lfujinet-zxspectrum
"
python3 tools/zx/mktap.py "$B" et "$B/et.tap" --name ENGINETEST --pages FARA
