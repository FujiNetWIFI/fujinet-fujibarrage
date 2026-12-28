;
; chain.s -- from the menu to the game and back (src/apple2/chain.s has the
; hi-res pair's): the other program's loader (MENU.SYSTEM, BARRAGE.SYSTEM:
; tools/a2loader) is read to $2000 and jumped to, as ProDOS would run it.
; That is on top of this program's own code, so this and what it reads are
; below there (LOWCODE, and the asserts), and past the read there is no
; way back: what fails starts the machine again.
;
        .setcpu "65816"
        .export _xload, _chain
        .import _gs_off

MLI     := $BF00
OPEN    = $C8
READ    = $CA
CLOSE   = $CC
LOADER  = $2000
IOBUF   = $2400

        .segment "LOWCODE"

; uint8_t xload(void): the menu
_xload:
        lda     #<menu
        ldx     #>menu
        ; (on into chain)

; void __fastcall__ chain(const char *name): the program whose loader is
; the file name, in place of this one
_chain:
        sta     $50
        stx     $51
        ldy     #0              ; the name, length first
:       lda     ($50),y
        beq     :+
        sta     path+1,y
        iny
        cpy     #15
        bne     :-
:       sty     path
        jsr     _gs_off
        jsr     MLI
        .byte   OPEN
        .addr   p_open
        bne     fail
        lda     p_open+5
        sta     p_read+1
        sta     p_close+1
        jsr     MLI             ; the loader, all of it
        .byte   READ
        .addr   p_read
        bne     fail
        jsr     MLI
        .byte   CLOSE
        .addr   p_close
        bit     $C082           ; as ProDOS starts a system program: the ROM
        ldx     #$FF            ; in, the stack empty
        txs
        jmp     LOADER
fail:   bit     $C082           ; a cold start
        dec     $03F4
        jmp     ($FFFC)

menu:   .byte   "MENU.SYSTEM", 0
path:   .res    16
p_open: .byte   3
        .addr   path, IOBUF
        .byte   0
p_read: .byte   4, 0
        .addr   LOADER, IOBUF - LOADER
        .word   0
p_close: .byte  1, 0
chend:
        .assert chend <= LOADER, lderror, "chain.s is where the loader goes"
        .assert _gs_off < LOADER - $80, lderror, "gs_off is where the loader goes"
