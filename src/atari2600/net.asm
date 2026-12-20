; net.asm -- bank 3: the link to barraged. FujiBlast's link engine (its rules
; paid for there), with FujiBarrage's frames.
;
; A display bank hops here once a frame, in the overscan, and is sent on to
; the decoder. One hop does ONE thing: completes the transaction in flight
; (and posts the next), or nothing while the reply is still being decoded.
;
;   * Every transaction repaints the reply window: a READ's bytes are all
;     decoded before the next transaction is posted.
;   * SEQ is the cart's ACKSEQ + 1 (FNLNCH), never a RAM counter.
;   * No mailbox store while a transaction is out: Stella drops register
;     commits and TX bytes then, and the real cart runs a blit only after it.
;   * CAP_HOLD: after a segment's last S frame the server sends nothing until
;     D; the link holds (LF_HOLD) while the segment plays.
;   * CAP_EXACT: LCRED counts every byte the stream delivers (a dropped one
;     too), so the server keeps its own count across an R or a D: bytes still
;     on their way when a screen asks for the whole state stay in flight.
        CPU     6502UNDOC
        INCLUDE "vcs.inc"
        INCLUDE "fujinet.inc"
        INCLUDE "bdefs.inc"
        INCLUDE "tail.inc"
        INCLUDE "proto.inc"

RDMAX   EQU     255             ; a READ takes at most this (RLEFT is a byte)
TXPING  EQU     150             ; keepalive: 2-frame units (300 frames)
CREDIT  EQU     48
LTMOMAX EQU     240
WGATE   EQU     14              ; ticks a WRITE post needs besides a tick a byte
HELLOX  EQU     64              ; and a HELLO besides
WDEFER  EQU     8               ; frames one may wait (the HELLO never fits)
PROTOV  EQU     1

        ORG     $1000
NENTRY: jsr     LINK
        lda     #ENWORK         ; on to the decode bank, which hands back
        sta     MENT
        lda     #BKDEC
        jmp     MGOTO

; ---------------------------------------------------------------------------
; LINK -- one hop.
LINK:   lda     LREQ
        cmp     #$FF            ; held: no name or room chosen yet
        bne     LK00
        rts
LK00:   lda     LFLAGS
        and     #LF_LOST|LF_HOLD
        beq     LK0
        rts
LK0:    lda     LREQ
        bne     LKFLY
        jmp     LKIDLE
; ---- a transaction is out ----
LKFLY:  lda     FNACKS
        cmp     FNSEQ
        beq     LKDONE
        inc     LTMO
        lda     LTMO
        cmp     #LTMOMAX
        bcc     LKRET
LKFAIL: lda     LFLAGS
        ora     #LF_LOST
        sta     LFLAGS
        lda     #LQ_NONE
        sta     LREQ
LKRET:  rts
LKDONE: lda     FNERR
        bne     LKFAIL
        jsr     FNACK
        bne     LKFAIL
        sta     LTMO            ; (A = 0) idle: it counts a WRITE's waits now
        ldx     LREQ
        lda     #LQ_NONE
        sta     LREQ
        cpx     #LQ_OPEN
        bne     LKD1
        lda     LFLAGS          ; connected: say HELLO (or, choosing a room, ask
        ora     #LF_CONN        ;   for the list of them)
        ldx     MSCR
        cpx     #SN_ROOMS
        bne     LKD0A
        ora     #LF_LIST
        bne     LKD0B
LKD0A:  ora     #LF_HELLO
LKD0B:  sta     LFLAGS
        jmp     LKIDLE
LKD1:   cpx     #LQ_STAT
        bne     LKD2
        lda     FNRPLY+NSDEVST  ; 1 = SUCCESS: anything else the socket is gone
        cmp     #1
        bne     LKFAIL
        lda     FNRPLY+NSAVHI
        bne     LKD1A
        lda     FNRPLY+NSAVLO
        beq     LKD1Z
        cmp     #RDMAX
        bcc     LKD1B
LKD1A:  lda     #RDMAX
LKD1B:  sta     KT0             ; READ this many
        jmp     POSTREAD
LKD1Z:  lda     #2              ; nothing waiting: look again in 2 frames
        sta     LPOLL
        jmp     LKIDLE
LKD2:   cpx     #LQ_READ
        bne     LKIDLE          ; a WRITE: done
        lda     FNRXHI          ; the bytes the READ returned (we asked for
        bne     LKD2B           ;   255 at most: a high byte would be odd)
        lda     FNRXLO
        bne     LKD2A
LKD2B:  lda     #RDMAX
LKD2A:  sta     RLEFT
        lda     #0
        sta     RPOS
        lda     #1              ; ask again soon: there may be more
        sta     LPOLL
        rts

; ---- idle: decode what is left, else post the next transaction ----
LKIDLE: lda     RLEFT           ; a reply is still being decoded: post nothing
        beq     LKPOST          ;   until it is whole
        rts
LKPOST: inc     LPING           ; the keepalive clock: 2-frame units
        lda     MFRAME
        lsr     a
        bcc     LKP0
        dec     LPING
LKP0:   lda     LFLAGS
        and     #LF_CONN
        bne     LKP1
        jmp     POSTOPEN        ; (first time only)
LKP1:   jsr     WANTW           ; anything to say? Z clear: yes
        beq     LKP2
LKPC:   lda     KT2             ; its cost: a tick a byte and WGATE (the
        clc                     ;   HELLO's generator more: ~85 ticks, past
        adc     #WGATE          ;   PAL's overscan too)
        sta     MTMP
        lda     KT3
        and     #WM_H
        beq     LKPC0
        lda     MTMP
        adc     #HELLOX         ; (carry clear: the sum above is small)
        sta     MTMP
LKPC0:
        bit     TIMINT          ; (the latch before INTIM)
        bmi     LKPD
        lda     INTIM
        cmp     #$F0            ; (a blank frame's timer: plenty)
        bcs     LKPW
        cmp     MTMP
        bcs     LKPW
        lda     #WM_C           ; too big for what is left: the credit waits
        ldx     #6
        jsr     WDROP
        beq     LKPC
        lda     LTMO            ; (idle: it counts the frames a WRITE waited)
        cmp     #WDEFER
        bcc     LKPD
        lda     MRET            ; (from a frame's overscan only: a new screen,
        and     #$0F            ;   the 36 columns going on or off, or a blank
        cmp     #ENFRAME        ;   frame's own hop must come back as it was:
        bne     LKPD            ;   a text frame with the kernel off jumps
                                ;   into banks that are not there)
        lda     MSCR            ; waited long enough (the HELLO never fits an
        cmp     #SN_FIELD       ;   overscan): a blank picture gives it the
        bne     LKPB            ;   picture's time (the field's, or the text
        lda     #(BKFIELD<<4)|ENLINK ; screen's)
        bne     LKPC1
LKPB:   lda     #(BKSCR<<4)|ENLINK
LKPC1:  sta     MRET
        rts
LKPD:   inc     LTMO            ; not in this overscan: next frame
        rts
; WDROP -- take frame A (X bytes) out of the WRITE if it has others too.
; Z set: dropped.
WDROP:  stx     MTMP
        tax
        and     KT3
        beq     WD9             ; not in it
        cmp     KT3
        beq     WD9             ; all of it: keep (Z clear below)
        txa
        eor     KT3
        sta     KT3
        lda     KT2
        sec
        sbc     MTMP
        sta     KT2
        lda     #0
        rts
WD9:    lda     #1
        rts
LKPW:   jmp     POSTWRITE
LKP2:   lda     LPOLL
        beq     LKP3
        dec     LPOLL
        rts
LKP3:   jmp     POSTSTAT

; ---------------------------------------------------------------------------
; POSTOPEN -- N: OPEN "N:TCP://host:port/" (the host is in PB_HOST).
POSTOPEN:
        lda     #NETDEV
        sta     FNDEV
        lda     #NCOPEN
        sta     FNCMD
        lda     #2
        sta     FNNPR
        jsr     FNBEG
        lda     #NMRDWR
        jsr     FNPB
        lda     #NTRNONE
        jsr     FNPB
        ldx     #0
PO1:    lda     OPENPFX,x
        beq     PO2
        sta     FNTX
        inx
        bne     PO1
PO2:    lda     #PB_HOST
        sta     FNRSEL+FH_PATHO
        lda     #FP_TXRAW
        sta     FNRSEL+FH_PATHO
        lda     #LQ_OPEN
        jmp     LAUNCH

OPENPFX: DB     "N:TCP://",0

; LAUNCH -- A = the request kind: commit the transaction set up in the TX.
LAUNCH: sta     LREQ
        lda     #0
        sta     LTMO
        jmp     FNLNCH

; POSTSTAT -- N: STATUS.
POSTSTAT:
        lda     #NETDEV
        sta     FNDEV
        lda     #NCSTAT
        sta     FNCMD
        lda     #2
        sta     FNNPR
        jsr     FNBEG
        lda     #0
        jsr     FNPB
        lda     #0
        jsr     FNPB
        lda     #LQ_STAT
        jmp     LAUNCH

; POSTREAD -- N: READ KT0 bytes.
POSTREAD:
        lda     #NETDEV
        sta     FNDEV
        lda     #NCREAD
        sta     FNCMD
        lda     #1
        sta     FNNPR
        jsr     FNBEG
        lda     KT0
        ldx     #0
        jsr     FNPW
        lda     #LQ_READ
        jmp     LAUNCH

; ---------------------------------------------------------------------------
; WANTW -- Z clear if there is a frame to send: the choice in KT3 (WM_*),
; the encoded size (a frame's raw size + 4) in KT2.
WM_H    EQU     $01
WM_R    EQU     $02
WM_T    EQU     $04
WM_B    EQU     $08
WM_C    EQU     $10
WM_A    EQU     $20
WM_D    EQU     $40
WM_P    EQU     $80

WANTW:  lda     #0
        sta     KT3
        sta     KT2
        lda     LFLAGS          ; connected but no state yet: the HELLO may have
        and     #LF_GOT|LF_LOST ;   been lost, so say it again every 64 frames
        bne     WW0
        lda     MSCR
        cmp     #SN_ROOMS
        beq     WW0
        lda     LPING
        cmp     #32
        bcc     WW0
        lda     LFLAGS
        ora     #LF_HELLO
        sta     LFLAGS
WW0:    lda     LFLAGS
        and     #LF_HELLO
        beq     WW1
        lda     #WM_H
        ldx     #HELLO_LEN+1+4
        jsr     WADD
WW1:    lda     LFLAGS
        and     #LF_RESYNC
        beq     WW2
        lda     #WM_R
        ldx     #10+4
        jsr     WADD
WW2:    lda     LFLAGS
        and     #LF_LIST
        beq     WW3
        lda     #WM_T
        ldx     #2+4
        jsr     WADD
WW3:    lda     LFLAGS
        and     #LF_BYE
        beq     WW4
        lda     #WM_B
        ldx     #1+4
        jsr     WADD
WW4:    lda     LCRED
        sec
        sbc     LCRSNT
        cmp     #CREDIT
        bcc     WW5
        lda     #WM_C
        ldx     #2+4
        jsr     WADD
WW5:    lda     LACT
        beq     WW6
        lda     #WM_A
        ldx     #9+4
        jsr     WADD
WW6:    lda     LF2
        and     #LF_DONE
        beq     WW7
        lda     #WM_D
        ldx     #4+4+1          ; (and a 0 before it: the stream's resync)
        jsr     WADD
WW7:    lda     KT3             ; a keepalive if nothing else is going and
        bne     WW8             ;   the link has been quiet
        lda     LPING
        cmp     #TXPING
        bcc     WW8
        lda     #WM_P
        ldx     #1+4
        jsr     WADD
WW8:    lda     KT3
        rts
WADD:   ora     KT3
        sta     KT3
        txa
        clc
        adc     KT2
        sta     KT2
        rts

; POSTWRITE -- N: WRITE the frames WANTW chose (KT3), total KT2 bytes.
POSTWRITE:
        lda     #NETDEV
        sta     FNDEV
        lda     #NCWRITE
        sta     FNCMD
        lda     #1
        sta     FNNPR
        jsr     FNBEG
        lda     KT2
        ldx     #0
        jsr     FNPW
        lda     KT3
        and     #WM_H
        beq     PW1
        jsr     ENCH            ; the HELLO, from its generator
        lda     LFLAGS
        and     #(~LF_HELLO)&$FF
        sta     LFLAGS
PW1:    lda     KT3
        and     #WM_R
        beq     PW2
        ldx     #RTMPL_E-RTMPL-1 ; R: taken, tv, sid, seg, off16, cat16
PW1A:   lda     RTMPL,x
        sta     RAW,x
        dex
        bpl     PW1A
        lda     LCRED
        sta     RAW+1
        sta     LCRSNT
        lda     TV              ; our version (FF: the whole field again)
        sta     RAW+2
        ldx     #9
        jsr     ENCODE
        lda     LFLAGS
        and     #(~LF_RESYNC)&$FF
        sta     LFLAGS
PW2:    lda     KT3
        and     #WM_T
        beq     PW3
        lda     #SC_ROOMS
        sta     RAW
        lda     #DEVROOMS       ; (the rig lists the dev rooms too)
        sta     RAW+1
        ldx     #2
        jsr     ENCODE
        lda     LFLAGS
        and     #(~LF_LIST)&$FF
        sta     LFLAGS
PW3:    lda     KT3
        and     #WM_B
        beq     PW4
        lda     #SC_BYE
        sta     RAW
        ldx     #1
        jsr     ENCODE
        lda     LFLAGS
        and     #(~LF_BYE)&$FF
        sta     LFLAGS
PW4:    lda     KT3
        and     #WM_C
        beq     PW5
        lda     #SC_CREDIT
        sta     RAW
        lda     LCRED
        sta     RAW+1
        sta     LCRSNT
        ldx     #2
        jsr     ENCODE
PW5:    lda     KT3
        and     #WM_A
        beq     PW6
        jsr     ACTRAW          ; the action into RAW, X its length
        jsr     ENCODE
        lda     #0
        sta     LACT
PW6:    lda     KT3
        and     #WM_D
        beq     PW7
        lda     #0              ; (a 0: whatever the stream had, a frame starts)
        sta     FNTX
        lda     #SC_DONE
        sta     RAW
        lda     DSID
        sta     RAW+1
        lda     DSEG
        sta     RAW+2
        lda     LCRED
        sta     RAW+3
        sta     LCRSNT
        ldx     #4
        jsr     ENCODE
        lda     LF2
        and     #(~LF_DONE)&$FF
        sta     LF2
PW7:    lda     KT3
        and     #WM_P
        beq     PW8
        lda     #SC_PING
        sta     RAW
        ldx     #1
        jsr     ENCODE
PW8:    lda     #0              ; anything sent counts as being heard
        sta     LPING
        lda     #LQ_WRITE
        jmp     LAUNCH

RTMPL:  DB      SC_RESYNC,0,$FF,0,0,0,0,CATLEN&$FF,CATLEN>>8 ; taken, tv FF (all),
                                ;   sid, seg, off16, cat16 (the catalog is in ROM)
RTMPL_E:

; ACTRAW -- the queued action into RAW (A, seq, act, args), X = its length.
ACTRAW: lda     #SC_ACT
        sta     RAW
        ldx     LASEQ           ; the seq: one more than the last, never 0
        inx
        bne     AR1
        inx
AR1:    stx     LASEQ
        stx     RAW+1
        lda     LACT
        sta     RAW+2
        ldx     #3
        cmp     #ACT_AIM        ; AIM: angle, power16
        beq     AR2
        cmp     #ACT_FIRE       ; FIRE: angle, power16, weapon, guide, target
        bne     AR3
        jsr     AR2
        lda     WEAPON
        sta     RAW+6
        lda     IGUIDE          ; (the items line's: I_NONE, FF unless chosen)
        sta     RAW+7
        lda     ITARGET
        sta     RAW+8
        ldx     #9
        rts
AR2:    lda     AIMA
        sta     RAW+3
        lda     AIMP
        sta     RAW+4
        lda     AIMP+1
        sta     RAW+5
        ldx     #6
        rts
AR3:    cmp     #ACT_START      ; no arguments
        beq     AR9
        cmp     #ACT_DONE
        beq     AR9
        cmp     #ACT_LEAVE
        beq     AR9
        lda     LARG            ; one: a weapon, an item; SET: setting, value
        sta     RAW+3
        ldx     #4
        lda     LACT            ; (two: SET's, BUY's and SELL's)
        cmp     #ACT_SET
        beq     AR4
        cmp     #ACT_BUY
        beq     AR4
        cmp     #ACT_SELL
        bne     AR9
AR4:    lda     LARG2
        sta     RAW+4
        ldx     #5
AR9:    rts

; ---------------------------------------------------------------------------
; ENCODE -- the frame in RAW[0..X-1]: append the Fletcher sums, COBS-encode,
; terminate with a zero, into the TX. (FujiBlast's.)
ENCODE: stx     KT0             ; n
        lda     #0
        sta     KT1             ; s1
        sta     KT2             ; s2
        ldy     #0
EN1:    lda     RAW,y
        clc
        adc     KT1
        bcs     EN1S
        cmp     #255
        bcc     EN1A
EN1S:   sbc     #255            ; carry is set on both paths here
EN1A:   sta     KT1
        clc
        adc     KT2
        bcs     EN2S
        cmp     #255
        bcc     EN2A
EN2S:   sbc     #255
EN2A:   sta     KT2
        iny
        cpy     KT0
        bne     EN1
        lda     KT1
        sta     RAW,y
        iny
        lda     KT2
        sta     RAW,y
        iny
        sty     KT0             ; m = n + 2: the encoded length
        ldy     #0
EC1:    sty     KT1             ; the block's start
        ldx     #0              ; its length
EC2:    cpy     KT0
        beq     EC3             ; end of data
        lda     RAW,y
        beq     EC3             ; a zero ends the block
        iny
        inx
        bne     EC2
EC3:    inx
        stx     FNTX            ; the code
        sty     MTMP            ; the block's end
        ldx     KT1
EC4:    cpx     MTMP
        beq     EC5
        lda     RAW,x
        sta     FNTX
        inx
        bne     EC4
EC5:    ldy     MTMP
        cpy     KT0
        beq     ECEND           ; the data ended here, not on a zero
        iny                     ; step over the zero
        jmp     EC1
ECEND:  lda     #0
        sta     FNTX
        rts

; ENCH -- the HELLO, from HGET (it does not fit in RAW): the sums, then COBS
; in two looks a block (scan to its zero, then emit it).
ENCH:   lda     #0
        sta     KT1
        sta     KT2
        tax
EH1:    jsr     HGET
        clc
        adc     KT1
        bcs     EH1S
        cmp     #255
        bcc     EH1A
EH1S:   sbc     #255
EH1A:   sta     KT1
        clc
        adc     KT2
        bcs     EH2S
        cmp     #255
        bcc     EH2A
EH2S:   sbc     #255
EH2A:   sta     KT2
        inx
        cpx     #HELLO_LEN+1
        bne     EH1
        ldx     #0              ; X = pos
EH3:    stx     KT0             ; the block's start
EH4:    cpx     #HELLO_LEN+3
        beq     EH5
        jsr     HGET
        beq     EH5
        inx
        bne     EH4
EH5:    stx     MTMP            ; its end
        txa
        sec
        sbc     KT0
        clc
        adc     #1
        sta     FNTX            ; the code
        ldx     KT0
EH6:    cpx     MTMP
        beq     EH7
        jsr     HGET
        sta     FNTX
        inx
        bne     EH6
EH7:    cpx     #HELLO_LEN+3
        beq     EH8
        inx                     ; step over the zero
        jmp     EH3
EH8:    lda     #0
        sta     FNTX
        rts
; HGET -- A = byte X of the raw HELLO frame (type, payload, sums). X kept.
HGET:   cpx     #3
        bcs     HG1
        lda     HHEAD,x
        rts
HG1:    cpx     #11
        bcs     HG2
        lda     ROOMP-3,x
        rts
HG2:    cpx     #19
        bcs     HG3
        lda     NAMEP-11,x
        rts
HG3:    cpx     #HELLO_LEN+1
        bcs     HG4
        lda     HTAIL-19,x
        rts
HG4:    bne     HG5
        lda     KT1
        rts
HG5:    lda     KT2
        rts

DSTART:
HHEAD:  DB      SC_HELLO,PROTOV,0
; width16, height, par, hz, tank w, h, buf16, bands, caps, platform
HTAIL:  DB      40,0,80,218
        IF      PAL
        DB      50
        ELSE
        DB      60
        ENDIF
        DB      2,3,0,1,0,CAP_HOLD|CAP_EXACT|CAP_SKILL,PLAT_ATARI2600
        IF      (*-HTAIL)+19 <> HELLO_LEN+1
        ERROR   "the HELLO is not HELLO_LEN bytes"
        ENDIF
        END
