# build.mk -- BARRGS and MENUGS, the Apple IIgs's programs on the Apple II's
# disk (cc65 and ca65, in the defoogi container: the Makefile's apple2/
# disk-post runs it). The game, the input and the link to the server are the
# Apple II's; the screen, the clock and the sound are src/apple2gs. Memory:
# src/apple2gs/barrgs.cfg.

B      := build/apple2gs$(if $(TEST),-test)
G      := gen/apple2gs
FNLIB  := _cache/fujinet-lib/$(FUJINET_LIB)-apple2
PYTHON ?= python3

CFLAGS := -t apple2 -Os -Cl --cpu 6502 -DUSING_FUJINET_LIB=1 -DAPPLE2GS \
	-I src -I src/platform-specific -I src/apple2gs -I gen -I $(G) -I $(FNLIB) $(XFLAGS)
ifeq ($(TEST),1)
  CFLAGS += -DTEST_SCENES -DNO_APPKEYS -DTEST_CATALOG
endif
AFLAGS := -t apple2 -I src/apple2gs -I src/6502 -I src

BOTH_C := src/apple2/input.c src/apple2/nstrans.c src/apple2gs/plat.c src/apple2gs/scr.c
BOTH_S := src/apple2gs/engine.s src/apple2gs/gslow.s src/apple2gs/snd.s src/apple2gs/chain.s $(G)/art.s
GAME   := $(wildcard src/*.c) $(BOTH_C) src/apple2gs/field.c $(BOTH_S) src/apple2gs/fld.s src/apple2gs/pt.s \
	src/6502/ply.s src/6502/ops.s src/6502/trk.s $(G)/shapes.s $(G)/snd-game.s
MENU   := src/main.c src/menus.c src/appkey.c src/net.c src/cat.c $(BOTH_C) $(BOTH_S) $(G)/snd-menu.s $(G)/title.s
HDR    := $(wildcard src/*.h src/platform-specific/*.h src/apple2gs/*.h src/apple2gs/test/*.h) gen/config.h
GOBJ   := $(GAME:%=$(B)/game/%.o)
MOBJ   := $(MENU:%=$(B)/menu/%.o)
# what goes in the language card
LC_C   := src/apple2/input.c src/apple2/nstrans.c

all: $(B)/barrgs $(if $(TEST),,$(B)/menugs) $(B)/barrage.icn

$(G)/art.s $(G)/shapes.s $(G)/title.bin &: $(wildcard tools/apple2gs/*.py) tools/mkgfx_coco.py tools/mktitle_coco.py
	$(PYTHON) tools/apple2gs/mkgfx.py $(G)

$(G)/title.s: $(G)/title.bin
	z88dk-zx0 -f $< $(G)/title.zx0 >/dev/null
	printf '        .export title_zx0\n        .rodata\ntitle_zx0: .incbin "$(G)/title.zx0"\n' > $@

$(G)/snd-game.s: tools/apple2gs/mksnd.py tools/mus.py $(wildcard music/*.txt)
	@mkdir -p $(G)
	$(PYTHON) tools/apple2gs/mksnd.py $@ t_win=music/win.txt t_over=music/over.txt t_shop=music/shop.txt
$(G)/snd-menu.s: tools/apple2gs/mksnd.py tools/mus.py $(wildcard music/*.txt)
	@mkdir -p $(G)
	$(PYTHON) tools/apple2gs/mksnd.py $@ t_title=music/title.txt

$(B)/game/%.c.o: %.c $(HDR) tools/apple2gs/build.mk
	@mkdir -p $(dir $@)
	cl65 $(CFLAGS) $(if $(filter $<,$(LC_C)),--code-name LC) -c -o $@ $<
$(B)/menu/%.c.o: %.c $(HDR) tools/apple2gs/build.mk
	@mkdir -p $(dir $@)
	cl65 $(CFLAGS) -DMENU -c -o $@ $<
$(B)/game/%.s.o: %.s src/apple2gs/gs.inc src/6502/proto.inc
	@mkdir -p $(dir $@)
	ca65 $(AFLAGS) -D FLD_WIDE -D FLD_COLS -g -o $@ $<
$(B)/menu/%.s.o: %.s src/apple2gs/gs.inc
	@mkdir -p $(dir $@)
	ca65 $(AFLAGS) -D MENU -g -o $@ $<

LINK = cl65 -t apple2 -C src/apple2gs/barrgs.cfg -vm -Ln $@.lbl -m $@.map -o $@ $(1) \
	--lib-path $(FNLIB) fujinet-apple2-$(FUJINET_LIB).lib
SIZES = @grep -A40 '^Segment list' $@.map | \
	grep -E '^(B1MEN|B1CODE|B1DATA|B1BSS2?|LOWCODE|DATA|CODE|RODATA|ONCE|LC|BSS) ' | \
	awk '{printf "  %-8s %s-%s %s\n", $$1, $$2, $$3, $$4}'

$(B)/game.bin: $(GOBJ) src/apple2gs/barrgs.cfg
	$(call LINK,$(GOBJ))
	$(SIZES)
$(B)/menu.bin: $(MOBJ) src/apple2gs/barrgs.cfg
	$(call LINK,$(MOBJ))
	$(SIZES)

$(B)/barrgs: $(B)/game.bin tools/apple2gs/pack.py
	$(PYTHON) tools/apple2gs/pack.py $@ $< $<.men $<.eng
$(B)/menugs: $(B)/menu.bin tools/apple2gs/pack.py
	$(PYTHON) tools/apple2gs/pack.py $@ $< $<.men $<.eng

# the picture GS/OS's Finder shows for BARRAGE.SYSTEM
$(B)/barrage.icn: gfx/finder-icon.txt tools/apple2gs/mkicon.py
	@mkdir -p $(B)
	$(PYTHON) tools/apple2gs/mkicon.py gfx/finder-icon.txt $@

.PHONY: all
