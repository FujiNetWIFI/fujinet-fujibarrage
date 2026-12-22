; ovl.s -- the overlays: two halves of the game take turns in one window
; of RAM, read from the program's own disk through the 610 (as the boot
; track reads the program: tools/osi/boot.s). The C1P has 32K, the game
; needs about 40: ROOM holds the screens between the games and rounds
; (menus.c, room.c, appkey.c, scr.c), FIELD the field's (play.c, field.c's
; drawing, the store's drawing, the 6502 player). Nothing in one calls the
; other; the resident code (main.c, net.c, the link, the clock, the store's
; columns) calls into either through a stub (tools/osi/mkovl.py):
;
;       _wait_enter:  jsr ovl_tramp
;                     .byte OVL_ROOM
;                     .word _ovr_wait_enter - 1
;
; ovl_tramp loads the overlay if the window holds the other, calls the
; function with A and X as they came (a fastcall argument), and returns
; what it returns in A and X (the call is an RTS to the address less one: no
; JMP (ind) and its page wrap). A call from inside the window to the other
; overlay would come back to code that is gone: then the caller's overlay
; is read in again on the way back, and ovl_cross counts it (a rig's
; check: it should stay 0).
;
; Where each overlay lies on the disk is the table at ovl_table, which
; tools/osi/mkdisk.py fills in ("OVLT": the track the boot left the head
; on, then each overlay's first track and pages). A load steps the head
; there and reads track after track, a page at a time into the window.
; A byte comes every 88 us: between two there is room for a look at the
; card's clock (TICK, 8 bits of ms, which laps every 256), not for the C
; clock's work; so the load counts TICK's ms itself (tsample) and hands the
; game's clock the total at the end (plat.c's osi_advance). The link's
; request in flight finishes first (nstrans.c's ovl_quiesce) and the 630's
; tone stops.

        .export ovl_tramp, _ovl_now, _ovl_loads, _ovl_ms, _ovl_cross, ovl_table, _ovl_load
        .import _ovl_quiesce, _osi_ms, _osi_advance, _tick_last, _snd_stop
        .import __OVLWIN_START__, __OVLWIN_LAST__

TICK    = $C202                 ; the card's free-running ms
FLOPIN  = $C000                 ; the 610's PIA port A: bit 7 the index (0: the hole)
FLOPOT  = $C002                 ; port B: bit 7 head up, 3 step (1 -> 0), 2 out
ACIA    = $C010
ACIADAT = $C011
TONE    = $F7E0                 ; the 630's tone control

OVL_ROOM  = 1
OVL_FIELD = 2

.segment "ZEROPAGE"
optr:   .res 2                  ; the stub's bytes; then where a page goes
ovl_a:  .res 1
ovl_x:  .res 1

.segment "BSS"
_ovl_now:   .res 1              ; the overlay in the window, 0 none
_ovl_loads: .res 2
_ovl_ms:    .res 2              ; their time, ms (with the seeks)
_ovl_cross: .res 1
want:   .res 1
target: .res 2
pages:  .res 1
count:  .res 1
tacc:   .res 2                  ; ms since the load began
tlast:  .res 1
goal:   .res 1                  ; the track the head goes to

.segment "BSSEND"
_bss_end:                               ; (plat_init clears up to here)
        .export _bss_end

.segment "DATA"

; filled in by mkdisk.py: the head's track after the boot, then for
; OVL_ROOM and OVL_FIELD their first track and their length in pages
ovl_table:
        .byte "OVLT"
head:   .byte 0
ovl_at: .byte 0, 0              ; ROOM: track, pages
        .byte 0, 0              ; FIELD

.segment "CODE"

; ---- the tramp -----------------------------------------------------------

ovl_tramp:
        sta ovl_a
        stx ovl_x
        pla                     ; the stub's return address: its bytes
        sta optr
        pla
        sta optr+1
        ldy #1
        lda (optr),y
        sta want
        iny
        lda (optr),y
        sta target
        iny
        lda (optr),y
        sta target+1
        ; the caller (the stub's caller): in the window? its overlay comes
        ; back after the call; resident: none needed (0)
        tsx
        lda $0102,x             ; the caller's return address, high byte
        cmp #>__OVLWIN_START__
        bcc @resident
        cmp #>__OVLWIN_LAST__ + 1
        bcs @resident
        lda _ovl_now
        cmp want
        beq @keep
        inc _ovl_cross
@keep:  lda _ovl_now
        .byte $2C               ; (BIT abs: skips the lda #0)
@resident:
        lda #0
        pha                     ; the overlay the caller needs back, 0 none
        lda want
        jsr ovl_want
        lda ovl_a
        ldx ovl_x
        jsr @call
        sta ovl_a
        stx ovl_x
        pla
        jsr ovl_want
        lda ovl_a
        ldx ovl_x
        rts
@call:  lda target+1             ; (its address less one: RTS goes there)
        pha
        lda target
        pha
        lda ovl_a
        ldx ovl_x
        rts

; ---- the loader -----------------------------------------------------------

; void ovl_load(uint8_t ovl): overlay ovl in the window (the test scenes')
_ovl_load:
; Overlay A in the window (0: nothing wanted).
ovl_want:
        beq @done
        cmp _ovl_now
        bne load
@done:  rts

load:   sta want
        lda #0
        sta _ovl_now            ; (a failed load leaves none)
        jsr _snd_stop           ; (the sound's data may be the other's)
        jsr _ovl_quiesce
        jsr _osi_ms                     ; (the clock up to now)
        lda _tick_last
        sta tlast
        lda #0
        sta tacc
        sta tacc+1
        lda want
        asl a                   ; the overlay's two table bytes
        tax
        lda ovl_at-2,x          ; its first track
        pha
        lda ovl_at-1,x
        sta pages
        lda #<__OVLWIN_START__
        sta optr
        lda #>__OVLWIN_START__
        sta optr+1
        lda #$7F                ; the head down
        sta FLOPOT
        pla
        sta goal
        ; step to the track: out (toward 0) or in
@seek:  jsr tsample
        lda goal
        cmp head
        beq @there
        bcc @out
        inc head
        ldx #$7B                ; in
        bne @step
@out:   dec head
        ldx #$7F                ; out
@step:  stx FLOPOT
        txa
        and #$F7                ; the pulse
        sta FLOPOT
        stx FLOPOT
        ldx #10
        jsr delay
        jmp @seek
@there: ldx #20                 ; the head settles
        jsr delay

@track: jsr tsample             ; the index, then its end (the card holds
        lda FLOPIN              ; it off till the track is in its cache)
        bmi @track
@after: jsr tsample
        lda FLOPIN
        bpl @after
        lda #$03
        sta ACIA
        lda #$58
        sta ACIA
@mark:  jsr getb                ; 43 57 track 58
        cmp #$43
        bne @mark
        jsr getb
        cmp #$57
        bne @mark
        jsr getb
        jsr getb
@sector: jsr getb               ; 76 number pages
        cmp #$76
        bne @sector
        jsr getb
        jsr getb
        sta count
@page:  ldy #0
@byte:  jsr getb
        sta (optr),y
        iny
        bne @byte
        inc optr+1
        jsr tsample             ; (~40 cycles: the ACIA holds a byte meanwhile)
        dec pages
        beq @loaded
        dec count
        bne @page
        ; the next track
        inc head
        lda #$7B
        sta FLOPOT
        lda #$73
        sta FLOPOT
        lda #$7B
        sta FLOPOT
        ldx #10
        jsr delay
        jmp @track

@loaded:
        lda #$FF                ; the head up
        sta FLOPOT
        lda want
        sta _ovl_now
        inc _ovl_loads
        bne :+
        inc _ovl_loads+1
:       jsr tsample
        lda tlast               ; the clock: on from this TICK, the load's ms on
        sta _tick_last
        lda tacc
        clc
        adc _ovl_ms
        sta _ovl_ms
        lda tacc+1
        adc _ovl_ms+1
        sta _ovl_ms+1
        lda tacc
        ldx tacc+1
        jmp _osi_advance

; TICK's ms since the last look, into tacc.
tsample:
        lda TICK
        tax
        sec
        sbc tlast
        stx tlast
        clc
        adc tacc
        sta tacc
        bcc :+
        inc tacc+1
:       rts

getb:   lda ACIA
        lsr a
        bcc getb
        lda ACIADAT
        rts

; X times about 1.3 ms at 1 MHz.
delay:  ldy #$F8
@inner: dey
        bne @inner
        dex
        bne delay
        rts
