;
; loader.s -- BARRAGE.SYSTEM, and with -D MENU=1 MENU.SYSTEM (built by the
; Makefile, put on the disk by apple2/disk-post): ProDOS, or the other
; program (chain.s), runs it at $2000; it picks the program, loads it and
; jumps to it. (In place of cc65's loader.system, whose I/O buffer at $BB00
; would cap the program there.)
;
; Two pairs of programs: BARRGS and MENUGS draw in Super Hi-Res and need a
; IIgs; BARRAGE and MENU draw in hi-res on a 128K //e, a //c, or a IIgs
; with H held at the start. (The hi-res pair's chain.s leaves MARK, so the
; next loader keeps to it.)
;
; They are beside it, wherever that is: ProDOS leaves the path it was
; started by at $0280, and that less the name is the prefix, once. (Booted,
; the prefix is the disk already; from GS/OS's Finder or a folder it need
; not be.)
;
; A hi-res program's file is the memory it runs in, less HGR page 1 (src/
; apple2/barrage.cfg): $0803-$1FFF, then $4000 up to its end. A IIgs's is
; three packed pieces (src/apple2gs/barrgs.cfg, tools/apple2gs/pack.py):
; it is read in at $4000, moved to bank 1 where the screen will be, and
; unpacked from there, the last piece over all this: the code that does it
; runs in the C stack's page. A program may run to $BE00.
;
        .setcpu "65816"         ; (only on a IIgs is any of that used)

.ifdef MENU
        .define PROG "MENU"
        .define GSPROG "MENUGS"
.else
        .define PROG "BARRAGE"
        .define GSPROG "BARRGS"
.endif

MLI     := $BF00
KBD     := $C000
KBDSTRB := $C010
IDROUT  := $FE1F                ; the ROM: called with the carry set, clear is a IIgs
PATH    := $0280                ; a length, then the name
MARK    := $0300                ; 'H', $B7: hi-res it is (chain.s)
PREFIX  = $C6
OPEN    = $C8
READ    = $CA
CLOSE   = $CC
QUIT    = $65
LOW     = $0803
HIGH    = $4000
TOP     = $BE00
PACKED  = $4000                 ; a IIgs's file as it is read,
STAGE   = $2000                 ; and in bank 1
MEN     = $0800                 ; bank 1's pieces
ENGINE  = $A000
IOBUF   = $2400                 ; (this loader is at $2000-$22FF)

; the unpacking's (native mode's direct page is page 0)
ZBITS   = $E0                   ; the bits not used yet, a 1 after the last
ZOFF    = $E2                   ; how far back a copy comes from
ZLEN    = $E4

        .segment "LOADER"

start:  ldx     PATH            ; the prefix, if the path has one (not a bare name)
@look:  beq     @go
        lda     PATH,x
        and     #$7F
        cmp     #'/'
        beq     @set
        dex
        jmp     @look
@set:   stx     PATH
        jsr     MLI
        .byte   PREFIX
        .addr   p_pref
        lda     #0              ; (it is set: not again)
        sta     PATH
@go:    sec
        jsr     IDROUT
        bcs     hires
        lda     MARK
        eor     #'H'
        bne     @key
        lda     MARK+1
        cmp     #$B7
        bne     @key
        dec     MARK
        bne     hires
@key:   lda     KBD             ; H down
        and     #$DF
        cmp     #'H' | $80
        beq     :+
        jmp     super
:       bit     KBDSTRB

hires:  jsr     open
        lda     #<LOW           ; $0803-$1FFF
        ldx     #>LOW
        jsr     to
        lda     #<($2000 - LOW)
        ldx     #>($2000 - LOW)
        jsr     get
        lda     #<HIGH          ; $4000 up (the file ends where it ends)
        ldx     #>HIGH
        jsr     to
        lda     #<(TOP - HIGH)
        ldx     #>(TOP - HIGH)
        jsr     get
        jsr     close
        jmp     LOW

open:   jsr     MLI
        .byte   OPEN
        .addr   p_open
        bne     fail
        lda     p_open+5
        sta     p_read+1
        sta     p_close+1
        rts
close:  jsr     MLI
        .byte   CLOSE
        .addr   p_close
        rts
to:     sta     p_read+2
        stx     p_read+3
        rts
; the next A, X bytes of the file to where `to` said
get:    sta     p_read+4
        stx     p_read+5
        jsr     MLI
        .byte   READ
        .addr   p_read
        beq     :+
        cmp     #$4C            ; (end of file: fine)
        bne     fail
:       rts

fail:   ldx     #0              ; say so, wait for a key, back to ProDOS
:       lda     msg,x
        beq     :+
        ora     #$80
        sta     $0400,x
        inx
        bne     :-
:       sta     $C051
:       lda     KBD
        bpl     :-
        sta     KBDSTRB
        jsr     MLI
        .byte   QUIT
        .addr   p_quit
        brk

; ---- the IIgs's ----
super:  lda     #<gsname
        ldx     #>gsname
        sta     p_open+1
        stx     p_open+2
        jsr     open
        lda     #<PACKED
        ldx     #>PACKED
        jsr     to
        lda     #<(TOP - PACKED)
        ldx     #>(TOP - PACKED)
        jsr     get
        jsr     close
        ldx     #0
:       lda     unpack,x
        sta     TOP,x
        inx
        cpx     #UNPACK_SIZE
        bne     :-
        sei
        clc
        xce
        rep     #$30
        .a16
        .i16
        lda     #TOP - PACKED - 1
        ldx     #PACKED
        ldy     #STAGE
        .byte   $54, $01, $00   ; mvn: bank 0 to bank 1 (which is the data bank after)
        jmp     TOP

unpack: .org    TOP             ; (runs there)
        lda     f:$010000 + STAGE
        clc
        adc     #STAGE
        tax
        ldy     #MEN
        jsr     zx0
        lda     f:$010000 + STAGE + 2
        clc
        adc     #STAGE
        tax
        ldy     #ENGINE
        jsr     zx0
        pea     $0000           ; bank 0: the program
        plb
        plb
        lda     f:$010000 + STAGE + 4
        clc
        adc     #STAGE
        tax
        ldy     #LOW
        jsr     zx0
        sep     #$30
        .a8
        .i8
        sec
        xce
        jmp     LOW
        .a16
        .i16

; ZX0 (version 1): what is at X in bank 1 to Y in the data bank
zx0:    lda     #1
        sta     ZOFF
        lda     #$80
        sta     ZBITS
@lits:  jsr     gamma           ; bytes as they are
        sep     #$20
        .a8
:       lda     f:$010000,x
        inx
        sta     a:0,y
        iny
        rep     #$20            ; (keeps the flags dec sets)
        .a16
        dec     ZLEN
        sep     #$20
        .a8
        bne     :-
        rep     #$20
        .a16
        jsr     bit1
        bcs     @far
        jsr     gamma           ; from as far back as the last
@copy:  phx
        tya
        sec
        sbc     ZOFF
        tax
        sep     #$20
        .a8
:       lda     a:0,x
        inx
        sta     a:0,y
        iny
        rep     #$20
        .a16
        dec     ZLEN
        sep     #$20
        .a8
        bne     :-
        rep     #$20
        .a16
        plx
        jsr     bit1
        bcc     @lits
@far:   jsr     gamma           ; from somewhere new
        lda     ZLEN
        cmp     #256
        beq     @end
        xba                     ; * 128
        lsr
        sta     ZOFF
        lda     f:$010000,x
        inx
        and     #$FF
        lsr                     ; its last bit is the length's first
        php
        eor     #$FFFF
        sec
        adc     ZOFF
        sta     ZOFF
        lda     #1
        sta     ZLEN
        plp
        jsr     more
        inc     ZLEN
        bra     @copy
@end:   rts

; a number into ZLEN: (0, a bit) again and again, then 1
gamma:  lda     #1
        sta     ZLEN
again:  jsr     bit1
more:   bcs     done
        jsr     bit1
        rol     ZLEN
        bra     again
done:   rts

; the next bit in the carry
bit1:   sep     #$20
        .a8
        asl     ZBITS
        bne     :+
        lda     f:$010000,x
        inx
        rol                     ; (the 1 that was after the last goes in)
        sta     ZBITS
:       rep     #$20
        .a16
        rts
UNPACK_SIZE = * - TOP
        .reloc
        .assert UNPACK_SIZE <= $FF, error, "the unpacker is over its page"
        .a8
        .i8

msg:    .byte   "CAN'T LOAD FUJIBARRAGE", 0
name:   .byte   .strlen(PROG), PROG
gsname: .byte   .strlen(GSPROG), GSPROG
p_pref: .byte   1
        .addr   PATH
p_open: .byte   3
        .addr   name, IOBUF
        .byte   0
p_read: .byte   4, 0
        .addr   0
        .word   0, 0
p_close: .byte  1, 0
p_quit: .byte   4, 0
        .word   0
        .byte   0
        .word   0
