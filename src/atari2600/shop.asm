; shop.asm -- bank 10: the shop's rows, the vblank's hop from the screens
; bank: the live rows, composed by the cart on the 36-column kernel, as
; many as the time allows (a picture's worth of composing would not fit an
; overscan). The input is the play bank's (play.asm SHIN), in the overscan.
;
; DONE, then what the room's arms level sells (the catalog's items but the
; mini missile, by level: a prefix of CSORT). Up/down pick, the button buys
; a bundle (DONE: done), left sells one. Rows: 0 the round and the clock, 1
; my cash, 2-11 the list (an item a row: its name, price and bundle; the
; cursor's row has the cartridge's bar, a '>' in column 0), 12 my stock of
; the pick. The decoder keeps my stock, cash and round in the planes (bytes
; SHCNT up: the values' bytes).
        CPU     6502UNDOC
        INCLUDE "vcs.inc"
        INCLUDE "fujinet.inc"
        INCLUDE "bdefs.inc"
        INCLUDE "tail.inc"
        INCLUDE "proto.inc"
        INCLUDE "snddefs.inc"
        INCLUDE "scrpos.inc"

WI      EQU     POOL+21
NXN     EQU     POOL+22         ; PBCD: a digit shown yet
AC      EQU     POOL+23         ; 4: a number in BCD (AC+0's low nibble the units)
SHBCDB  EQU     4*$80+96        ; the cash in BCD (plane 4: past the round)
SHBCD   EQU     FNTEXT+SHBCDB
SHPICK  EQU     SHOPR0+SHOPN    ; the pick's row (12)
PARTT   EQU     18              ; ticks a list row may take (and the trip home)

        ORG     $1000
; the vblank's hop: rows while the time lasts, then back (MRET)
HENTRY: jsr     SHNEW
        lda     #PARTT          ; (the link's transaction done first)
        jsr     TXWAIT
        bcs     HV9
        jsr     SHDRAW
HV9:    lda     MRET
        and     #$0F
        sta     MENT
        lda     MRET
        lsr     a
        lsr     a
        lsr     a
        lsr     a
        jmp     MGOTO

        INCLUDE "shopcom.inc"

; SHBARS -- the bar to the cursor's row (MSEL - MSHOW): column 0's '>' off
; the row it is on (BARDR) and on the cursor's, then BARDR. Carry set: out
; of time (SH_BAR stays: the next frame does it again, the same way).
SHBARS: lda     MSEL
        sec
        sbc     MSHOW
        sta     NXN             ; (the cursor's row)
        cmp     BARDR
        beq     SB8
        lda     BARDR
        ldx     #' '
        jsr     SBCELL
        bcs     SB9
        lda     NXN
        ldx     #'>'
        jsr     SBCELL
        bcs     SB9
        lda     #BARDRB&$FF
        sta     CBD
        lda     #BARDRB>>8
        sta     CBD+1
        lda     NXN
        ldx     #0
        ldy     #FB_POKE
        jmp     TBLIT
SB8:    clc
SB9:    rts
; SBCELL -- list row A's column 0 = X
SBCELL: tay
        lda     SHBL,y
        sta     CBD
        lda     #0
        cpy     #6              ; (rows 8 up: 288 up)
        rol     a
        sta     CBD+1
        txa
        ldx     #0
        ldy     #FB_TCELL
        jmp     TBLIT

; ---------------------------------------------------------------- rows
; SHDRAW -- the rows due, while a row's time is left
SHDRAW: bit     AIMH            ; the bar first (a move)
        bpl     SD1
        jsr     VTLEFT
        cmp     #BART
        bcc     SD9
        jsr     SHBARS
        bcs     SD9
        lda     #SH_BAR
        bne     SDDONE
SD1:    lda     #SH_R1          ; my cash: BCD
        ldx     #PART1A
        jsr     SDUE
        bcc     SD2
        jsr     SHR1A
        bcs     SD9
        lda     AIMH
        ora     #SH_R1B
        sta     AIMH
        lda     #SH_R1
        bne     SDDONE
SD2:    lda     #SH_R1B         ; its row
        ldx     #PART1B
        jsr     SDUE
        bcc     SD3
        jsr     SHR1B
        lda     #SH_R1B
        bne     SDDONE
SD3:    lda     #SH_RS          ; rows 0 and 12
        ldx     #PARTS
        jsr     SDUE
        bcc     SD4
        jsr     SHR0
        jsr     SHR12
        lda     #SH_RS
        bne     SDDONE
SD4:    lda     AIMH            ; the list
        and     #$0F
        cmp     #SHOPN
        bcs     SD9
        jsr     VTLEFT
        cmp     #PARTT
        bcc     SD9
        inc     AIMH
        jsr     SHROW
        jmp     SHDRAW
SDDONE: eor     #$FF            ; (that part done)
        and     AIMH
        sta     AIMH
        jmp     SHDRAW
; SDUE -- carry set: AIMH has bit(s) A and the timer X ticks
SDUE:   and     AIMH
        beq     SDU9
        stx     NXN
        jsr     VTLEFT
        cmp     NXN
        rts
SDU9:   clc
        rts
SD9:    rts
; SHR0 -- SHOP Rnn and the clock
SHR0:   lda     #0
        jsr     FNROWA
        lda     #2
        jsr     FNSPC
        ldx     #SHTXT-HTXT
        jsr     HSTR
        ldx     SHRND
        inx
        txa
        jsr     DEC2
        ldx     #TIMETXT-HTXT
        jsr     HSTR
        lda     TIMER
        jsr     DEC2
        jmp     ROWEND
; SHR1A -- my cash in BCD, into the planes (SHBCD; SHR1B shows it): doubled
; and a bit added in decimal mode, a bit at a time from its first 1 (its
; digits by trial cost a whole vblank). Carry set: out of time.
SHR1A:  ldx     #0
        stx     AC
        stx     AC+1
        stx     AC+2
        stx     AC+3
        lda     SHCASH+3        ; (16 million and more: 9999999)
        beq     CB00
        lda     #$99
        sta     AC
        sta     AC+1
        sta     AC+2
        lda     #$09
        sta     AC+3
        bne     CB9
CB00:   ldx     #2
CB0:    lda     SHCASH,x
        bne     CB0A
        dex
        bpl     CB0
        bmi     CB9             ; (none: 0)
CB0A:   ldy     #8
CB0B:   asl     a               ; the top byte to its first 1 (in the carry)
        dey
        bcc     CB0B
        sta     MTMP
        iny                     ; (the 1, then the bits left)
        sed
        bne     CB3
CB1:    lda     SHCASH,x
        sta     MTMP
        ldy     #8
CB2:    asl     MTMP
CB3:    lda     AC              ; AC = AC * 2 + the bit
        adc     AC
        sta     AC
        lda     AC+1
        adc     AC+1
        sta     AC+1
        lda     AC+2
        adc     AC+2
        sta     AC+2
        lda     AC+3
        adc     AC+3
        sta     AC+3
        dey
        bne     CB2
        dex
        bpl     CB1
        cld
CB9:    lda     #PB_STAGE       ; into the planes: a path buffer (the
        sta     FNRSEL+FH_PATHO ;   field's; reset as it starts), then
        lda     #FP_RST         ;   one PATHPOKE
        sta     FNRSEL+FH_PATHO
        ldx     #0
CB10:   lda     AC,x
        sta     FNRSEL+FH_PATHC
        inx
        cpx     #4
        bne     CB10
        lda     #SHBCDB&$FF
        sta     CBD
        lda     #SHBCDB>>8
        sta     CBD+1
        stx     CBC
        lda     #0
        tax
        ldy     #FB_PPOKE
        jmp     TBLIT
; SHR1B -- CASH nnnnnnn, from SHBCD
SHR1B:  ldx     #3
R1B1:   lda     SHBCD,x
        sta     AC,x
        dex
        bpl     R1B1
        lda     #1
        jsr     FNROWA
        lda     #2
        jsr     FNSPC
        ldx     #CASHTXT-HTXT
        jsr     HSTR
        ldx     #7
        jsr     PBCD
        jmp     ROWEND
; SHR12 -- YOU OWN n: my stock of the pick (plane k/12, byte SHCNT + k%12);
; done: DONE: WAITING
SHR12:  lda     #SHPICK
        jsr     FNROWA
        lda     #2
        jsr     FNSPC
        lda     MYFL
        and     #PF_DONE
        beq     R12P
        ldx     #WAITTXT-HTXT
        jsr     HSTR
        jmp     ROWEND
R12P:   jsr     SHAT
        cpx     #$FF
        beq     RE1
        txa
        ldy     #0
R12A:   cmp     #12
        bcc     R12B
        sbc     #12
        iny
        bne     R12A
R12B:   adc     #SHCNT
        tax
        lda     SHPLO,y
        sta     BPTR
        lda     SHPHI,y
        sta     BPTR+1
        txa
        tay
        lda     (BPTR),y
        pha
        ldx     #OWNTXT-HTXT
        jsr     HSTR
        pla
        jsr     DEC3
RE1:    jmp     ROWEND
; SHROW -- list row A-1 (AIMH's nibble was A-1): the bar if it is the
; cursor's, its entry's name, price and bundle (DONE first; nothing past
; the end)
SHROW:  lda     AIMH
        and     #$0F
        sec
        sbc     #1
        pha
        clc
        adc     #SHOPR0
        jsr     FNROWA
        pla
        clc
        adc     MSHOW
        pha
        ldx     #' '            ; the bar's column
        cmp     MSEL
        bne     SR2
        ldx     #'>'
SR2:    txa
        jsr     FNCHR
        lda     #' '
        jsr     FNCHR
        pla
        beq     SR0
        jsr     SHATA
        cpx     #$FF
        beq     ROWEND
        stx     WI
        txa
        jsr     CNAME
        ldy     #0
SR1:    lda     (BPTR),y
        sta     FNRSEL+FH_TCHR
        iny
        cpy     #12
        bne     SR1
        ldx     #PRTXT-HTXT     ; "  $"
        jsr     HSTR
        ldx     WI
        lda     CPB0,x
        sta     AC
        lda     CPB1,x
        sta     AC+1
        lda     CPB2,x
        sta     AC+2
        ldx     #5              ; five digits
        jsr     PBCD
        ldx     #XTXT-HTXT
        jsr     HSTR
        ldx     WI
        lda     CBUN,x
        jsr     DEC2
        jmp     ROWEND
SR0:    ldx     #DONETXT-HTXT
        jsr     HSTR
; ROWEND -- the row composed (its ink as set up), then the cart's render
; waited for (vbwait.inc)
ROWEND: lda     #0
        jmp     VENDR

; PBCD -- AC's lowest X digits (BCD, AC+0's low nibble the units), leading
; zeros as spaces (the units always a digit)
PBCD:   lda     #0
        sta     NXN
PB1:    dex                     ; digit X (0: the units)
        txa
        lsr     a
        tay
        lda     AC,y
        bcc     PB2             ; (an even digit: the low nibble)
        lsr     a
        lsr     a
        lsr     a
        lsr     a
PB2:    and     #$0F
        bne     PB3
        cpx     #0
        beq     PB3
        ldy     NXN
        bne     PB3
        lda     #' '
        bne     PB4
PB3:    inc     NXN             ; (a digit is out: zeros count now)
        ora     #'0'
PB4:    sta     FNRSEL+FH_TCHR
        txa
        bne     PB1
        rts

; CNAME -- BPTR = item A's name (CNAMES + 12 A: past a byte)
CNAME:  ldx     #0
        stx     BPTR+1
        sta     BPTR
        asl     a               ; 3 A
        rol     BPTR+1
        adc     BPTR
        sta     BPTR
        lda     BPTR+1
        adc     #0
        sta     BPTR+1
        asl     BPTR            ; 12 A
        rol     BPTR+1
        asl     BPTR
        rol     BPTR+1
        lda     BPTR
        clc
        adc     #CNAMES&$FF
        sta     BPTR
        lda     BPTR+1
        adc     #CNAMES>>8
        sta     BPTR+1
        rts
; HSTR -- HTXT's string at X (0 ends it) into the row
HSTR:   lda     HTXT,x
        beq     HS9
        sta     FNRSEL+FH_TCHR
        inx
        bne     HSTR
HS9:    rts
; FNSPC1 -- X copies of A (the tail's FNSPC appends spaces)
; DEC3 / DEC2 -- A as 3 / 2 digits
DEC3:   ldy     #'0'-1
D3A:    iny
        sec
        sbc     #100
        bcs     D3A
        adc     #100
        pha
        tya
        jsr     FNCHR
        pla
        jmp     DEC2
DEC2:   ldy     #'0'-1
D2A:    iny
        sec
        sbc     #10
        bcs     D2A
        adc     #10
        pha
        tya
        jsr     FNCHR
        pla
        clc
        adc     #'0'
        jmp     FNCHR

        INCLUDE "blit.inc"
        INCLUDE "vbwait.inc"

DSTART:
        INCLUDE "cat.inc"
        INCLUDE "catsort.inc"
        INCLUDE "catshop.inc"
HTXT:
DONETXT: DB     "DONE",0
SHTXT:  DB      "SHOP   ROUND ",0
TIMETXT: DB     "   TIME ",0
CASHTXT: DB     "CASH ",0
WAITTXT: DB     "DONE: WAITING FOR THE OTHERS",0
PRTXT:  DB      "  $",0
XTXT:   DB      "  X ",0
OWNTXT: DB      "YOU OWN ",0
; the list rows' column 0, low (rows SHOPR0.. x 36)
SHBL:   DB      (((SHOPR0+0)*36)&$FF),(((SHOPR0+1)*36)&$FF),(((SHOPR0+2)*36)&$FF),(((SHOPR0+3)*36)&$FF),(((SHOPR0+4)*36)&$FF)
        DB      (((SHOPR0+5)*36)&$FF),(((SHOPR0+6)*36)&$FF),(((SHOPR0+7)*36)&$FF),(((SHOPR0+8)*36)&$FF),(((SHOPR0+9)*36)&$FF)
        IF      ((SHOPR0+5)*36 > 255) || ((SHOPR0+6)*36 < 256)
        ERROR   "SHBAR's high byte is (row index >= 6)"
        ENDIF
; the shop's stock planes 0-3
SHPLO:  DB      (FNTEXT+0*$80)&$FF,(FNTEXT+1*$80)&$FF,(FNTEXT+2*$80)&$FF,(FNTEXT+3*$80)&$FF
SHPHI:  DB      (FNTEXT+0*$80)>>8,(FNTEXT+1*$80)>>8,(FNTEXT+2*$80)>>8,(FNTEXT+3*$80)>>8
        END
