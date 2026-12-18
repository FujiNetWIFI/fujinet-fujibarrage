# tools/zx/build.mk -- FujiBarrage for the ZX Spectrum (48K, 128K, +2, +2A,
# +3) with the FujiNet card (z88dk: zcc +zx with zsdcc, z80asm). From the
# top: make zxspectrum, which makes the engine (m4) and runs this in the
# defoogi container unless z88dk is installed (tools/z80/z88dk).
#
#   make -f tools/zx/build.mk              r2r/zxspectrum/barrage.tap
#   ... TEST=1                             with the offline test scenes
#   ... STATS=1                            counters for tools/zxgo (build/zxspectrum-stats)
#   ... TEST_SCENE=n TEST_ARG=a            a scene built in
#   ... VIDEO_CARD=1                       a test card on the screen
#   ... XFLAGS=-D...                       more flags
#
# One program (ONE_PROGRAM: the menu and the game, as the SMS's) on a tape:
# a BASIC loader, the program with the NIRVANA+ engine (gen/zxspectrum/
# nirvana.asm, DC03h) in one block, then the FAR pages (tools/zx/mktap.py).
# The FAR code runs from the card's RAM in its window's slot 1 (1000h),
# reached through stubs (tools/zx/mkfar.py; src/zxspectrum/zxboot.asm's
# far_tramp); constants stay resident. The field's store is three more card
# RAM pages, shown one at a time in slot 2 (src/tms9918/fld.asm FLD_PAGED).
# fujinet-lib is upstream's zxspectrum target built with zsdcc -SO2
# (tools/z80/mkfnlib.sh), made by the top Makefile first. -SO2, not -SO3:
# zsdcc's -SO3 peephole has miscompiled code here (the Adam's, FujiBlast's).

ZCC := zcc
# (a TEST build has its own: the release's tape stays; so has a STATS=1
# build: the release with counters for the Go desktop's probe, tools/zxgo)
SFX := $(if $(filter 1,$(TEST)),-test)$(if $(filter 1,$(STATS)),-stats)
B := build/zxspectrum$(SFX)
R := r2r/zxspectrum$(SFX)
G := gen/zxspectrum
FNLIB := build/fnlib-zx

# (a STATS=1 build starts 512 bytes lower: its counters' code and the stack
# keep the release's room; its counters sit at 5D00h, src/zxspectrum/stats.asm)
ORG := $(if $(filter 1,$(STATS)),0x5E00,0x6000)
ENGINE := 0xDC03

TARGET := +zx
CFLAGS := $(TARGET) -compiler=sdcc -SO2 -DUSING_FUJINET_LIB=1 -DONE_PROGRAM \
	-Isrc -Isrc/platform-specific -Isrc/test -Igen -I$(G) -Isrc/zxspectrum -Isrc/z80 \
	-I$(FNLIB)/include
ASFLAGS := -Ca-Isrc/z80 -Ca-Isrc -Ca-DFLD_SH_HI=0x20 -Ca-DFLD_PAGED -Ca-DFLD_PG0=0xD8 \
	-Ca-DFLD_BLOCKS -Ca-DFLD_FASTMARK -Ca-DFLD_FASTROWS -Ca-DPLY_FAR -Ca-DPT_SPRITES -Ca-DPT_LATE \
	-Ca-DPLY_ANY
ifeq ($(TEST),1)
  CFLAGS += -DTEST_SCENES -DNO_APPKEYS $(TESTX)
endif
ifeq ($(STATS),1)
  CFLAGS += -DZX_STATS -DH89_STATS
  ASFLAGS += -Ca-DZX_STATS
endif
ifneq ($(TEST_SCENE),)
  CFLAGS += -DTEST_SCENE=$(TEST_SCENE) -DTEST_ARG=$(or $(TEST_ARG),0)
endif
ifeq ($(VIDEO_CARD),1)
  CFLAGS += -DVIDEO_CARD
endif
CFLAGS += $(XFLAGS)
LDFLAGS := $(TARGET) -compiler=sdcc -m \
	-pragma-define:CRT_ORG_CODE=$(ORG) -pragma-define:REGISTER_SP=$(ENGINE) \
	-pragma-define:CRT_ENABLE_STDIO=0 -pragma-define:CLIB_FOPEN_MAX=0 \
	-pragma-define:CLIB_OPEN_MAX=0 -pragma-define:CRT_ENABLE_EIDI=1 \
	-pragma-define:CRT_INITIALIZE_BSS=1 -pragma-redirect:fputc_cons=l_ret
.DEFAULT_GOAL := all
HDRS := $(wildcard src/*.h src/platform-specific/*.h src/zxspectrum/*.h) gen/config.h

# FAR code: each page's files, its entry points (reached from elsewhere
# through stubs), its section (zxboot.asm orgs them all at 1000h) and card
# RAM page. The player (src/z80, PLY_FAR) is assembler: its callers (play.c)
# are compiled to call stubs named zNAME.
FAR_A_SRC := src/menus.c
FAR_A_FNS := message name_entry pressed room_list title scr_picture
FAR_B_SRC := src/room.c
FAR_B_FNS := results_enter results_frame shop_enter shop_frame shop_state wait_enter wait_frame wait_state
FAR_C_SRC := src/cat.c src/appkey.c
FAR_C_FNS := cat_check cat_item cat_setting cat_tier cat_page cat_name numstr num32 cat_count cat_value \
	appkey_clear_room appkey_load appkey_save_name appkey_save_room
PLY_FNS := ply_reset ply_step ply_steps ply_draw ply_end trk_fall trk_stop ops_beams_off field_sparks
FAR_D_SRC := src/test.c
FAR_D_FNS := test_check
FAR_F_FNS := field_init field_loading field_open field_off field_column field_columns field_plot \
	field_get field_swap field_span field_ellipse field_tank field_colours zx_frame_body \
	field_name field_status field_status_hi field_status_clear field_balloon field_flash field_fire
FAR_PAGES := FARA,FARB,FARC,FARP,FARD,FARF,FART,FARS
farstub = $(foreach f,$(2),-D$(f)=$(f)_far) --codeseg=$(1)
$(B)/src/menus.o: FARFLAGS = $(call farstub,FARA,$(FAR_A_FNS))
$(B)/src/room.o: FARFLAGS = $(call farstub,FARB,$(FAR_B_FNS))
$(B)/src/cat.o $(B)/src/appkey.o: FARFLAGS = $(call farstub,FARC,$(FAR_C_FNS))
$(B)/src/test.o: FARFLAGS = $(call farstub,FARD,$(FAR_D_FNS))
$(B)/src/play.o: FARFLAGS = $(foreach f,$(PLY_FNS),-D$(f)=z$(f))

SRC := src/main.c src/net.c src/play.c $(FAR_A_SRC) $(FAR_B_SRC) $(FAR_C_SRC) $(FAR_D_SRC) \
	$(G)/farstub.asm $(G)/nirvana.asm \
	src/zxspectrum/isr.asm src/zxspectrum/zxboot.asm src/zxspectrum/ay.asm src/zxspectrum/slot.asm \
	src/zxspectrum/plat.c src/zxspectrum/input.c src/zxspectrum/nstrans.c src/zxspectrum/nsta.asm \
	src/zxspectrum/keys.asm src/zxspectrum/scr.asm $(G)/font.asm \
	src/zxspectrum/render.asm src/zxspectrum/field.asm $(G)/look.asm src/zxspectrum/title.asm \
	src/tms9918/fld.asm src/z80/ply.asm src/z80/trk.asm src/z80/ops.asm src/z80/pt.asm \
	src/sound/snd.asm $(G)/sfx.asm $(G)/tunes.asm $(if $(filter 1,$(STATS)),src/zxspectrum/stats.asm)
OBJ := $(patsubst %,$(B)/%.o,$(basename $(SRC)))

# the flags in build/zxspectrum/barrage.flags, rewritten when they change
# (TEST=1 and back), so the objects build again
$(B)/barrage.flags: FORCE
	@mkdir -p $(B)
	@echo '$(CFLAGS) $(ASFLAGS)' | cmp -s - $@ || echo '$(CFLAGS) $(ASFLAGS)' > $@
$(B)/%.o: %.c $(HDRS) $(B)/barrage.flags tools/zx/build.mk
	@mkdir -p $(dir $@)
	$(ZCC) $(CFLAGS) $(FARFLAGS) -c -o $@ $<
$(B)/%.o: %.asm $(B)/barrage.flags $(wildcard src/z80/*.inc src/zxspectrum/*.inc)
	@mkdir -p $(dir $@)
	$(ZCC) $(CFLAGS) $(ASFLAGS) -c -o $@ $<

# the sound (tools/mksfx_z80.py): the effects; the tunes, pitched for the
# 128's AY (1.7734 MHz); both in a FAR page (D7), shown by ay.asm's snd_frame
SNDDEP := tools/mksfx_z80.py tools/mksfx_coco.py tools/mus.py tools/mkmus_intv.py src/intv/sfx.asm $(wildcard music/*.txt)
$(G)/sfx.asm: $(SNDDEP)
	@mkdir -p $(G)
	python3 tools/mksfx_z80.py sfx $@ --section FARS
$(G)/tunes.asm: $(SNDDEP)
	@mkdir -p $(G)
	python3 tools/mksfx_z80.py tunes $@ --section FARS --clock 110838 title=music/title.txt \
		win=music/win.txt over=music/over.txt shop=music/shop.txt

# the art
$(B)/src/zxspectrum/title.o: $(G)/title.bin
$(G)/title.bin: tools/zx/mktitle_zx.py tools/zx/mklook_zx.py tools/mktitle_coco.py
	@mkdir -p $(G)
	python3 tools/zx/mktitle_zx.py $@
$(G)/look.asm: tools/zx/mklook_zx.py
	@mkdir -p $(G)
	python3 tools/zx/mklook_zx.py tables $@
$(G)/font.asm: tools/mkgfx_tms.py
	@mkdir -p $(G)
	python3 tools/mkgfx_tms.py font $@

$(G)/farstub.asm: tools/zx/mkfar.py tools/zx/build.mk
	@mkdir -p $(G)
	python3 tools/zx/mkfar.py $@ --count 8 --page 0xD0 $(FAR_A_FNS) --page 0xD1 $(FAR_B_FNS) \
		--page 0xD2 $(FAR_C_FNS) --page 0xD3 $(foreach f,$(PLY_FNS),z$(f)=$(f)) \
		--page 0xD4 $(FAR_D_FNS) --page 0xD5 $(FAR_F_FNS)

$(B)/barrage.bin: $(OBJ) $(FNLIB)/fujinet-zxspectrum.lib
	$(ZCC) $(LDFLAGS) -o $@ $(OBJ) -L$(FNLIB) -lfujinet-zxspectrum

all: $(R)/barrage.tap

$(R)/barrage.tap: $(B)/barrage.bin tools/zx/mktap.py
	@mkdir -p $(R)
	python3 tools/zx/mktap.py $(B) barrage $@ --start $(ORG) --pages $(FAR_PAGES)
	cp $(B)/barrage.map $(R)/barrage.map

.PHONY: all FORCE
FORCE:
