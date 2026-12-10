; screens.asm -- bank 5: the text screens (the name keyboard, the room list,
; connecting, the waiting room, link lost, the shop, the results, the
; settings), on the cartridge's 36-column kernel: 14 rows of 36, an ink a row.
;
; The kernel is Omegamatrix's "36 Character Kernel (redux)" (AtariAge, 2021),
; used with his permission. Its glyphs are the immediate operands of unrolled
; code, so the CARTRIDGE writes that code from the text it is sent (firmware
; vcs_k36.c) and serves it as banks K36BK0 up; this bank does his bank 0's
; set-up, jumps in through KGO, and gets the frame back at $17FD (the last
; thing in this bank). FujiBlast's screens bank (M.U.L.E.'s frame layer) on
; this client's hops: a frame draws, then hops to PLAY, NET and DEC, which
; hand back here.
;
; The field keeps its own kernel, which draws the planes. The cartridge
; renders text for one or the other, so a text screen turns the 36 columns on
; as it is set up, and ENLEAVE turns them off before the field. Both happen in
; a BLANK frame, and only while no transaction is out: the cartridge holds
; text rows and blits until a transaction is back, and it has one row buffer
; and one blit slot.
;
; Names, wins and the room list's names are written by the decoder as they
; arrive (netdec.asm, at scrpos.inc's places); the shop's, the settings' and
; the keyboard's rows by their banks in this frame's vblank hop; the rest
; that changes -- the waiting room's marks, the room list's bar, the
; results' lines and the winner's row -- here, in the vblank, a little a
; frame.
        CPU     6502UNDOC
        INCLUDE "vcs.inc"
        INCLUDE "fujinet.inc"
        INCLUDE "bdefs.inc"
        INCLUDE "tail.inc"
        INCLUDE "coldefs.inc"
        INCLUDE "scrpos.inc"
        INCLUDE "proto.inc"

K36P1X  EQU     64              ; his P1_POSITION
K36MX   EQU     143             ; his M0_POS; the odd frame's missiles are 4 on
; A frame: 3 vsync + K36VB + K36KP (the set-up) + the kernel's picture + the
; overscan, whose timer (OSTIM) is the field's and the old screens', so the
; link's and the decoder's budgets are what they were. Tuned in Stella: 262
; (PAL 311). The banks the vblank hops to (shop, settings, keys) draw while
; the timer has their PARTT left.
        IF      PAL
K36VB   EQU     58
        ELSE
K36VB   EQU     27
        ENDIF
K36KP   EQU     9               ; (the missiles' far divides spill a line each:
                                ;   6 made every frame 263)
SBMINV  EQU     4               ; ticks a wait for the cartridge leaves: the
                                ;   vblank (its set-up waits the timer out)
SBMINB  EQU     40              ;   a blank frame (the link's hop follows: an OPEN)
ROWMIN  EQU     14              ; ticks a row (36 stores and its wait) wants

; pool cells (this bank's own time: no hop is running)
LSTP    EQU     POOL+18         ; 2: the screen's row list
KRW     EQU     POOL+20         ; a wanted seat or row
KINK    EQU     POOL+21         ; a row's ink; a mark's kind
KMIN    EQU     POOL+22         ; the ticks a wait leaves (SBMINV, SBMINB)
KTRK    EQU     POOL+23         ; a mark's tracker (0: MSEL, 1: MSHOW)
KPL     EQU     POOL+24         ; a plane

        IF      SEATRW <> ROOMR0
        ERROR   "WMARK draws the seats' and the rooms' marks from one row"
        ENDIF

        ORG     $1000
SENTRY: lda     MENT
        cmp     #ENFRAME
        bne     SE0
        jmp     SFR
SE0:    cmp     #ENVB
        bne     SE1
        jmp     SFV
SE1:    cmp     #ENENTER
        beq     SEN
        cmp     #ENLEAVE
        beq     SLV
        cmp     #ENLINK
        beq     SLK
        jmp     SRST            ; the rest of a blank frame

; ---------------------------------------------------------------- blank frames
; A new screen: its first frame is blank, its rows are composed while the
; picture's time goes by (every frame stays 262 lines), and the link has a
; turn there too. If the cartridge was busy, the next frame tries again.
SEN:    jsr     SBLANK
        jsr     SETUP
        lda     #(BKSCR<<4)|ENBLANK
        bcc     SHOP
        lda     #(BKSCR<<4)|ENREDO
        bne     SHOP
; Off to the field: the 36 columns off, then the field's own blank first frame.
SLV:    jsr     SBLANK
        jsr     SLEAVE
        lda     #(BKSCR<<4)|ENGONE
        bcc     SHOP
        lda     #(BKSCR<<4)|ENRELV
        bne     SHOP
; A blank frame for a WRITE too big for an overscan (the HELLO): the screen is
; kept, only its picture's time is the link's.
SLK:    jsr     SBLANK
        lda     #(BKSCR<<4)|ENBLANK
SHOP:   sta     MRET
        lda     #ENWORK
        sta     MENT
        lda     #BKNET
        jmp     MGOTO

; SBLANK -- VSYNC, the vblank, then the picture's time with VBLANK still on.
SBLANK: lda     #VBTIM
        jsr     SVSYNC
SBL1:   bit     TIMINT
        bpl     SBL1
        sta     WSYNC
        lda     #VITIM
        sta     TIM64T
        rts

; SRST -- the rest of a blank frame: the picture's time out, the overscan's
; hop, then what MENT says comes next.
SRST:   bit     TIMINT
        bpl     SRST
        sta     WSYNC
        lda     #OSTIM
        sta     TIM64T
        ldx     MENT
        cpx     #ENGONE         ; the field next, in this overscan's hops: it
        bne     SRST0           ;   needs the whole state, asked for now (the
        jsr     RESYNC          ;   answer comes after its set-up, as when the
SRST0:  lda     #(BKSCR<<4)|ENFRAME ; director went there itself)
        cpx     #ENBLANK
        beq     SRST1
        lda     NEXTAB-ENREDO,x
SRST1:  jmp     SOS2

; SVSYNC -- the overscan's end, VSYNC, then the vblank's timer: A ticks.
SVSYNC: bit     TIMINT
        bpl     SVSYNC
        sta     WSYNC
        ldx     #2
        stx     VSYNC
        sta     WSYNC
        sta     WSYNC
        sta     WSYNC
        ldx     #0
        stx     VSYNC
        ldx     #2
        stx     VBLANK
        sta     TIM64T
        inc     MFRAME
        rts

; ---------------------------------------------------------------- one frame
; VSYNC; the shop's, the settings' and the keyboard's rows are composed in
; the vblank's hop to their banks, which hand back to SFV; the other screens'
; redraws are this bank's.
SFR:    lda     #K36VB
        jsr     SVSYNC
        lda     #(BKSCR<<4)|ENVB
        sta     MRET
        lda     #ENVB
        sta     MENT
        ldx     #BKSET
        lda     MSCR
        cmp     #SN_SET
        beq     SFH
        ldx     #BKSHOP
        cmp     #SN_SHOP
        beq     SFH
        ldx     #BKKEYS
        cmp     #SN_NAME
        beq     SFH
        jsr     SVBL
        jmp     SFV
SFH:    txa
        jmp     MGOTO

; His VBLANK set-up, in the time the mark keeps: P1, then the missiles by
; parity (the frame counter's bit 0), then the motions every kernel line's
; HMOVE applies. Four lines.
SFV:
SF1:    bit     TIMINT
        bpl     SF1
        lda     #K36KP
        sta     TIM64T
        lda     #K36P1X
        ldx     #1
        jsr     KPOS
        lda     MFRAME
        and     #1
        asl     a
        asl     a               ; 0 or 4 (carry clear)
        adc     #K36MX
        tay
        inx
        jsr     KPOS            ; M0
        tya
        inx
        jsr     KPOS            ; M1
        sta     WSYNC
        sta     HMOVE
        lda     #$60            ; HMP0: LEFT74_14
        sta     HMP0
        lda     #$C0            ; HMM0, HMM1: LEFT74_4
        sta     HMM0
        sta     HMM1
        asl     a               ; HMP1: RIGHT_8
        sta     HMP1
SF2:    bit     TIMINT
        bpl     SF2
        sta     WSYNC
        lda     #0
        sta     VBLANK

; The picture. S is the kernel's: its PHA/PHP clear the missiles through it,
; and both frames' first push is ENAM1's. Nothing here returns through the
; stack: DLBACK starts it again, as a bank switch does.
        sta     WSYNC
        ldx     #ENAM1
        txs
        lda     MFRAME
        lsr     a
        lda     #K36BK0
        bcc     SF3
        lda     #K36BK0+K36NBK
SF3:    jmp     KGO             ; the kernel comes back at $17FD

; DLBACK -- the bottom edge, into the overscan, and its hop. The timer is
; armed first (FujiBlast: armed later, boot's restart BPOLL fell a line late).
DLBACK: sta     WSYNC
        lda     #2
        sta     VBLANK
        lda     #OSTIM
        sta     TIM64T
        lda     #0
        sta     COLUBK
        ldx     #$FF
        txs
SOS:    lda     #(BKSCR<<4)|ENFRAME
SOS2:   sta     MRET
        lda     #ENWORK
        sta     MENT
        lda     #BKPLAY
        jmp     MGOTO

; ---------------- KPOS: put object X (1 P1, 2 M0, 3 M1) at pixel A ----------------
; His Positioning. The divide loop must not cross a page, and the HMxx store
; must be the absolute,X form for its fifth cycle.
        IF      ((*+3)&$FF)>=$FC
        DS      4
        ENDIF
KPOS:   sec
        sta     WSYNC
KPOS1:  sbc     #15
        bcs     KPOS1
        IF      (KPOS1>>8)<>((KPOS1+3)>>8)
        ERROR   "KPOS's divide loop crosses a page"
        ENDIF
        eor     #7
        asl     a
        asl     a
        asl     a
        asl     a
        DB      $9D,HMP0,$00    ; sta HMP0,x, absolute
        sta     RESP0,x
        rts

; ---------------------------------------------------------------- set-up
; SETUP -- MSCR is the new screen: the kernel on and blank, its strip's and
; bar's colours, the values' bytes zeroed, then its rows. Carry set: the
; cartridge was busy (the next frame tries again).
SETUP:  lda     #SBMINB
        sta     KMIN
        lda     #130            ; the link idle, with time left for the rest
        jsr     TXWAIT
        bcs     SU0
        jsr     DINIT
        lda     #0              ; off and on again: on starts it blank, whatever
        jsr     K36SET          ;   screen (or console RESET) came before
        bcs     SU0
        lda     #1
        jsr     K36SET
        bcs     SU0
        ldx     #0              ; the title strip (PAL maps the colour)
        lda     #C_STRIP
        jsr     KBG
        bcs     SU0
        ldx     #K36BAR         ; the bar: the cursor's (my seat's in the room)
        lda     #C_BAR
        ldy     MSCR
        cpy     #SN_WAIT
        bne     SUB
        lda     #C_BARME
SUB:    jsr     KBG
        bcs     SU0
        jsr     ZVALS
        bcc     SU0A
SU0:    rts
SU0A:   ldx     MSCR
        lda     SCRL-1,x
        sta     LSTP
        lda     SCRH-1,x
        sta     LSTP+1
SU1:    ldy     #0
        lda     (LSTP),y        ; the row ($FF: no more)
        bmi     SU8
        pha
        jsr     TLEFT
        cmp     #ROWMIN+SBMINB
        pla
        bcc     SU9             ; (carry clear: not enough time is a failure)
        jsr     FNROWA
        iny
        lda     (LSTP),y        ; its column
        beq     SU2
        jsr     FNSPC
SU2:    iny
        lda     (LSTP),y        ; its ink (bit 7: a seat's)
        bpl     SU3
        and     #15
        tax
        lda     SEATCOL,x
SU3:    sta     KINK
SU4:    iny
        lda     (LSTP),y
        beq     SU5
        sta     FNRSEL+FH_TCHR
        bne     SU4
SU5:    iny                     ; the next row's entry
        tya
        clc
        adc     LSTP
        sta     LSTP
        bcc     SU6
        inc     LSTP+1
SU6:    lda     KINK
        jsr     ENDROW
        bcc     SU1
        rts
SU8:    lda     #$FF            ; nothing drawn yet (the shop's, the settings'
        sta     MSHOW           ;   and the keyboard's banks: a new screen)
        ldx     MSCR
        cpx     #SN_WAIT        ; the waiting room's marks, the results'
        beq     SU8A            ;   winner: none drawn (the room list's cursor
        cpx     #SN_RESULT      ;   and link lost's clock stay)
        bne     SU8B
SU8A:   sta     MSEL
SU8B:   jsr     RESYNC          ; the screen is ready for the names: ask for
        clc                     ;   the whole state again (what came before
        rts                     ;   it went to the last screen)
; RESYNC -- ask for the whole state (once there is one). Keeps X.
RESYNC: lda     LFLAGS
        and     #LF_GOT
        beq     RS9
        lda     LFLAGS
        ora     #LF_RESYNC
        sta     LFLAGS
RS9:    rts
SU9:    sec
        rts

; ZVALS -- the shop's and the settings' values (planes 0-4, bytes SHCNT
; up: the HUD's last rows on the field) to zeros until the state says, as
; the old text rows left them. Carry set: the cartridge was busy.
ZVALS:  lda     #PB_STAGE       ; (the field's: it is reset on the field's entry)
        sta     FNRSEL+FH_PATHO
        lda     #FP_RST
        sta     FNRSEL+FH_PATHO
        ldx     #12
        lda     #0
ZV1:    sta     FNRSEL+FH_PATHC
        dex
        bne     ZV1
        lda     #4
        sta     KPL
ZV2:    lda     KPL             ; plane * 128 + SHCNT
        lsr     a
        sta     CBD+1
        lda     #0
        ror     a
        ora     #SHCNT
        sta     CBD
        lda     #12
        sta     CBC
        lda     #0
        tax
        ldy     #FB_PPOKE
        jsr     SBLIT
        bcs     ZV9
        dec     KPL
        bpl     ZV2
        clc
ZV9:    rts

; SLEAVE -- the 36 columns off, and the TIA as the field's kernel and the
; planes' text rows want it. Carry set: the cartridge was busy.
SLEAVE: lda     #SBMINB
        sta     KMIN
        lda     #40
        jsr     TXWAIT
        bcs     SL9
        lda     #0
        jsr     K36SET
        bcs     SL9
        lda     #0
        sta     ENAM0
        sta     ENAM1
        sta     PF0
        sta     PF1
        sta     PF2
        sta     COLUBK
        sta     GRP0
        sta     GRP1
        sta     HMCLR
        clc
SL9:    rts

; DINIT -- the TIA set-up every frame of the kernel shares: three close
; copies of each player, no vertical delay, and PF0 as a black border down
; both edges -- over the left one, where the kernel's HMOVE on every line
; combs. The field's kernel leaves its own registers set, so everything it
; touches is put back here.
DINIT:  lda     #0
        sta     VDELP0
        sta     VDELP1
        sta     GRP0
        sta     GRP1
        sta     PF1
        sta     PF2
        sta     COLUPF
        sta     COLUBK
        sta     ENAM0
        sta     ENAM1
        sta     ENABL
        sta     RESMP0
        sta     RESMP1
        sta     REFP0
        sta     REFP1
        sta     HMCLR
        lda     #$30
        sta     PF0
        lda     #$03
        sta     NUSIZ0
        sta     NUSIZ1
        lda     #$05            ; ball 1 clock, playfield in front, reflected
        sta     CTRLPF
        rts

; ---------------------------------------------------------------- the cart
; TLEFT -- A = the timer's ticks left; 0 once it has run out. The latch is
; tested first: INTIM read after the underflow clears it.
TLEFT:  bit     TIMINT
        bmi     TL0
        lda     INTIM
        cmp     #$F0            ; underflowed between the BIT and the read:
        bcc     TL9             ;   put the latch back
        lda     #1
        sta     TIM64T
TL0:    lda     #0
TL9:    rts

; ENDROW -- render the row being composed in ink A (0: as it was), then wait
; for the cartridge to take it (FNBTXG's bit 7 flips): it has one row
; buffer. Carry clear: taken.
ENDROW: ldx     FNBTXG
        stx     MTMP
        sta     FNRSEL+FH_TEND
ER1:    lda     FNBTXG
        eor     MTMP
        bmi     ER8
        jsr     TLEFT
        cmp     KMIN
        bcs     ER1
        sec                     ; not in time
        rts
ER8:    clc
        rts

; SBLIT -- one blit: A = source low, X = source high, Y = the transform,
; CBD/CBD+1 the destination, CBC the count (FBLIT's); then wait for it to
; land (FNBGEN moves: one slot, no queue) while the timer has more than KMIN
; ticks. Carry clear: it landed.
SBLIT:  sta     FNRSEL+FH_BSL
        stx     FNRSEL+FH_BSH
        lda     CBD
        sta     FNRSEL+FH_BDL
        lda     CBD+1
        sta     FNRSEL+FH_BDH
        lda     CBC
        sta     FNRSEL+FH_BCNT
        lda     FNBGEN
        sta     MTMP
        sty     FNRSEL+FH_BGO
SB1:    lda     FNBGEN
        cmp     MTMP
        bne     SB8
        jsr     TLEFT
        cmp     KMIN
        bcs     SB1
        sec                     ; not in time
        rts
SB8:    clc
        rts

; K36SET -- FB_K36 with source low A: 1 on, 0 off; no band.
K36SET: ldx     #0
        stx     CBD
        stx     CBD+1
        stx     CBC
        ldx     #$FF            ; no band row
        ldy     #FB_K36
        jmp     SBLIT

; KBG -- row X's background = A (X = K36BAR: the bar's).
KBG:    sta     CBC
        stx     CBD
        lda     #0
        sta     CBD+1
        tax
        ldy     #FB_K36BG
        jmp     SBLIT

; SCELL -- character A at row X, column Y.
SCELL:  pha
        tya
        clc
        adc     T36L,x
        sta     CBD
        lda     T36H,x
        adc     #0
        sta     CBD+1
        lda     #0
        sta     CBC
        pla
        ldx     #0
        ldy     #FB_TCELL
        jmp     SBLIT

; ---------------------------------------------------------------- the vblank
; SVBL -- the screen's own redraws, while no transaction is out (a cell sent
; then would wait in the cartridge's one slot). Each does a little and marks
; what it finished, so one the time ran out on is done again next frame.
SVBL:   lda     #SBMINV
        sta     KMIN
        lda     FNACKS
        cmp     FNSEQ
        bne     SV9
        lda     MSCR
        cmp     #SN_WAIT
        beq     WVBL
        cmp     #SN_ROOMS
        beq     RVBL
        cmp     #SN_RESULT
        bne     SV9
        jmp     VVBL
SV9:    rts

; WVBL -- the waiting room's marks: '>' on my seat's row (the cartridge's
; bar), '*' on the host's; MSEL / MSHOW: the seat each is drawn on ($FF none)
WVBL:   lda     MYSEAT
        ldx     #0
        ldy     #0
        jsr     WMARK
        bcs     SV9
        lda     HOST
        ldx     #1
        ldy     #1
        jmp     WMARK
; RVBL -- the room list: the bar on the cursor's row (MSHOW: the row it is
; drawn on)
RVBL:   lda     MSEL
        ldx     #1
        ldy     #0
; WMARK -- mark Y (0 '>' in column 0, 1 '*' in column 1) on seat or room A's
; row (10 and up: none), drawn where MSEL+X says; off the old row first.
; Carry set: out of time (the next frame goes on).
WMARK:  stx     KTRK
        sty     KINK
        cmp     #10
        bcc     WM1
        lda     #$FF
WM1:    cmp     MSEL,x
        beq     WM8
        sta     KRW
        lda     MSEL,x
        cmp     #10
        bcs     WM2
        adc     #SEATRW         ; (carry clear)
        tax
        ldy     KINK
        lda     MKCOL,y
        tay
        lda     #' '
        jsr     SCELL
        bcs     WM9
        ldx     KTRK
        lda     #$FF
        sta     MSEL,x
WM2:    lda     KRW
        cmp     #10
        bcs     WM3
        adc     #SEATRW
        tax
        ldy     KINK
        lda     MKCH,y
        pha
        lda     MKCOL,y
        tay
        pla
        jsr     SCELL
        bcs     WM9
WM3:    ldx     KTRK
        lda     KRW
        sta     MSEL,x
WM8:    clc
WM9:    rts

; VVBL -- the results: rows RESR1 (ROUND OVER / GAME OVER) and RESR2 (the
; winner) when the state says (MSHOW bits 0 and 1, all set by SETUP), a row a
; frame; then the winner's seat row lit (MSEL: the seat lit, $FF none).
VVBL:   lda     RFLAGS
        and     #RF_STATE|RF_PHASE
        beq     VV1
        eor     RFLAGS
        sta     RFLAGS
        lda     MSHOW
        ora     #3
        sta     MSHOW
VV1:    lda     MSHOW
        lsr     a
        bcc     VV2
        jsr     VROW1
        bcs     VV9
        lda     MSHOW
        and     #$FE
        sta     MSHOW
        rts
VV2:    lsr     a
        bcc     VV3
        jsr     VROW2
        bcs     VV9
        lda     MSHOW
        and     #$FD
        sta     MSHOW
        rts
VV3:    lda     RESULT          ; the winner's row
        cmp     #10
        bcc     VV4
        lda     #$FF
VV4:    cmp     MSEL
        beq     VV8
        sta     KRW
        lda     MSEL            ; off the old one first
        cmp     #10
        bcs     VV5
        adc     #SEATRR
        tax
        lda     #0
        jsr     KBG
        bcs     VV9
        lda     #$FF
        sta     MSEL
VV5:    lda     KRW
        cmp     #10
        bcs     VV6
        adc     #SEATRR
        tax
        lda     #C_WIN
        jsr     KBG
        bcs     VV9
VV6:    lda     KRW
        sta     MSEL
VV8:    clc
VV9:    rts
; VROW1 -- ROUND OVER / GAME OVER
VROW1:  jsr     TLEFT
        cmp     #ROWMIN
        bcc     VR9
        lda     #RESR1
        jsr     FNROWA
        lda     #13
        jsr     FNSPC
        ldx     #ROVTXT-VTXT
        lda     PHASE
        cmp     #PH_GAMEOVER
        bne     VR1
        ldx     #GOVTXT-VTXT
VR1:    jsr     VSTR
        lda     #0
        jmp     ENDROW
VR9:    sec
        rts
; VROW2 -- NAME WINS! (NOBODY WINS!): the name through the plane window
VROW2:  jsr     TLEFT
        cmp     #ROWMIN+4
        bcc     VR9
        lda     RESULT
        cmp     #10
        bcs     VW3
        asl     a               ; PB_NAMES[seat * 8], 8 bytes, into the window
        asl     a
        asl     a
        pha
        lda     #PB_NAMES
        sta     FNRSEL+FH_PATHO
        lda     #WINB
        sta     CBD
        lda     #0
        sta     CBD+1
        lda     #8
        sta     CBC
        pla
        ldx     #0
        ldy     #FB_PPOKE
        jsr     SBLIT
        bcs     VR9
        lda     #$FF            ; (the window is not the terrain's now)
        sta     TWIN
        lda     #RESR2
        jsr     FNROWA
        lda     #12
        jsr     FNSPC
        ldx     #0
VW1:    lda     WIN,x
        beq     VW2
        sta     FNRSEL+FH_TCHR
        inx
        cpx     #8
        bne     VW1
VW2:    ldx     #WINSTXT-VTXT
        bne     VW4
VW3:    lda     #RESR2
        jsr     FNROWA
        lda     #12
        jsr     FNSPC
        ldx     #NOBTXT-VTXT
VW4:    jsr     VSTR
        lda     #0
        jmp     ENDROW
; VSTR -- VTXT's string at X (0 ends it) into the row
VSTR:   lda     VTXT,x
        beq     VS9
        sta     FNRSEL+FH_TCHR
        inx
        bne     VSTR
VS9:    rts

        INCLUDE "blit.inc"

DSTART:
NEXTAB: DB      (BKSCR<<4)|ENENTER,(BKSCR<<4)|ENLEAVE,(BKFIELD<<4)|ENENTER
MKCOL:  DB      MEC,HOSTMC
MKCH:   DB      ">*"
T36L:   DB      0,36,72,108,144,180,216,252,288&$FF,324&$FF,360&$FF,396&$FF,432&$FF,468&$FF
T36H:   DB      0,0,0,0,0,0,0,0,1,1,1,1,1,1
VTXT:
ROVTXT: DB      "ROUND OVER",0
GOVTXT: DB      "GAME OVER",0
NOBTXT: DB      "NOBODY"
WINSTXT: DB     " WINS!",0
        INCLUDE "colors.inc"
        INCLUDE "scr.inc"

; the kernel's way back into this bank: its last bank selects this one back
; from $17FA, so the next fetch is $17FD of this bank
        IF      * > K36BACK
        ERROR   "the bank runs into $17FD, where the kernel comes back"
        ENDIF
        ORG     K36BACK
        jmp     DLBACK
        END
