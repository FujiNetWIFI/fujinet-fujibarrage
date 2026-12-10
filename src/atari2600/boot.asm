; boot.asm -- bank 0: cold start. Checks the cartridge, closes a socket a
; RESET left open, empties the path buffers, reads the appkeys (the name:
; key 0; the server and room: key 0x13, as the Lobby writes it), then hands
; the first screen to the screens bank. FujiBlast's boot.
        CPU     6502UNDOC
        INCLUDE "vcs.inc"
        INCLUDE "fujinet.inc"
        INCLUDE "bdefs.inc"
        INCLUDE "tail.inc"

; Boot waits on the cartridge (the socket CLOSE, the appkeys) for as long as
; the FujiNet takes; BGO keeps blank 262-line frames going meanwhile. A
; frame: VSYNC (3 lines), T1024T 19 (256 lines exactly), then TIM64T into
; the frame's last line (261; PAL 310).
BPH     EQU     POOL+20         ; 0: the 256 lines; 1: the last stretch
BPLAST  EQU     2+58*PAL
BGTMO   EQU     5               ; ~9 s at ~33 cycles a poll
AKNAMEK EQU     0
AKROOMK EQU     $13
BFLAG   EQU     POOL+21         ; bit 0: a name; bit 1: a room
BRLEN   EQU     POOL+22         ; the URL's length
BRI     EQU     POOL+23         ; the room id's bytes so far
BPORT   EQU     POOL+24         ; the host had a port

        ORG     $1000
COLD:   sei
        cld
        ldx     #$FF
        txs
        lda     #0
        ldx     #0
CLR:    sta     $80,x
        inx
        cpx     #STKLOW-$80     ; the stack is left alone
        bne     CLR
        sta     VSYNC
        lda     #2              ; blank until the first frame
        sta     VBLANK
        lda     #1              ; the first VSYNC when the running timer ends
        sta     BPH
BW0:    bit     TIMINT
        bpl     BW0
        jsr     BPOLL
        jsr     FNARM
        jsr     FNCHK
        beq     COLD0
NOCART: lda     #$44            ; no cartridge answering: a red screen
        sta     COLUBK
        jmp     NOCART
        IF      TEST
COLD0:  lda     #ENCOLD         ; (TEST: the offline scene, no server)
        sta     MENT
        lda     #BKTEST
        jmp     MGOTO
        ELSE
; the socket survives a console RESET too: close it (none open is fine)
COLD0:  lda     #NETDEV
        sta     FNDEV
        lda     #NCCLOSE
        sta     FNCMD
        lda     #0
        sta     FNNPR
        jsr     FNBEG
        jsr     BGO
        ENDIF
; the path buffers survive a console RESET: empty all four
        ldx     #FP_SEL0
COLD2:  txa
        sta     FNRSEL+FH_PATHO
        lda     #FP_RST
        sta     FNRSEL+FH_PATHO
        inx
        cpx     #FP_SEL3+1
        bne     COLD2
; the 36-column kernel off: RESET, or a restart, on a text screen (or CONFIG,
; which is on it too) leaves the cartridge sending text to it, not the planes
        lda     #0
        sta     CBD
        sta     CBD+1
        sta     CBC
        ldx     #$FF            ; (no band)
        ldy     #FB_K36
        jsr     FBLIT
; NAME and ROOM (the planes) empty
        lda     #0
        sta     CBD+1
        ldx     #15
COLD3:  txa
        pha
        cpx     #8
        bcs     COLD3A
        lda     #NAMEB&$FF
        bne     COLD3B
COLD3A: lda     #(ROOMB-8)&$FF
COLD3B: sta     MTMP2
        txa
        clc
        adc     MTMP2
        sta     CBD
        lda     #NAMEB>>8
        cpx     #8
        bcc     COLD3C
        lda     #ROOMB>>8
COLD3C: sta     CBD+1
        lda     #0
        tax
        ldy     #FB_POKE
        jsr     FBLIT
        pla
        tax
        dex
        bpl     COLD3

; identity: the player's name (appkey 0) and the server and room (0x13)
        lda     #0
        sta     BFLAG
        lda     #AKNAMEK
        jsr     AKNAME
        lda     #AKROOMK
        jsr     AKURL
        lda     BFLAG           ; no server from the key: the default
        and     #4
        bne     ID2
        lda     #PB_HOST
        sta     FNRSEL+FH_PATHO
        lda     #FP_RST
        sta     FNRSEL+FH_PATHO
        ldx     #0
ID1:    lda     DEFHOST,x
        beq     ID2
        sta     FNRSEL+FH_PATHC
        inx
        bne     ID1
ID2:    lda     #$FF
        sta     MYSEAT
        sta     TV
        lda     BFLAG           ; no name: the name wheel; no room: the list
        and     #1
        bne     BN1
        lda     #SN_NAME
        sta     MSCR
        lda     #$FF            ; (the link waits until a name is picked)
        sta     LREQ
        bne     BN3
BN1:    lda     BFLAG
        and     #2
        bne     BN2
        lda     #SN_ROOMS
        bne     BN4
BN2:    lda     #SN_CONN
BN4:    sta     MSCR
BN3:    jsr     BPOLL           ; hand over in a frame's last stretch: the
        lda     BPH             ;   screen bank's VSYNC then falls on line 262
        beq     BN3
        lda     #ENENTER
        sta     MENT
        lda     #BKSCR
        jmp     MGOTO

        INCLUDE "blit.inc"

; BGO -- FNGO with the frames kept: launch, then wait for the cart's answer.
BGO:    jsr     FNLNCH
        lda     #BGTMO
        sta     FNCNT
BG2:    ldy     #0
BG3:    ldx     #0
BG4:    lda     FNACKS          ; published last: a match means all is there
        cmp     FNSEQ
        beq     BG5
        jsr     BPOLL
        dex
        bne     BG4
        dey
        bne     BG3
        dec     FNCNT
        bne     BG2
        lda     #FNEWAIT
        rts
BG5:    lda     FNERR
        rts

; BPOLL -- the blank frames' clock (A only).
BPOLL:  bit     TIMINT
        bpl     BPR
        lda     BPH
        bne     BPB
        sta     WSYNC           ; the 256 lines are up: line 260
        lda     #BPLAST
        sta     TIM64T          ; -> line 261 (PAL 310)
        inc     BPH
        rts
BPB:    sta     WSYNC
        lda     #2
        sta     VSYNC
        sta     WSYNC
        sta     WSYNC
        sta     WSYNC
        lda     #0
        sta     VSYNC
        sta     BPH
        lda     #19
        sta     T1024T
BPR:    rts

; ---------------------------------------------------------------- appkeys
; From FujiBlast's appkey.inc (the OPEN payload's sixth, reserved byte is
; mandatory). Soft: a missing key leaves the default.
AKOPEN: sta     MTMP2           ; the key
        lda     #FNDEVF
        sta     FNDEV
        lda     #FCAKOPN
        sta     FNCMD
        lda     #0
        sta     FNNPR
        jsr     FNBEG
        lda     #AKCREAT
        sta     FNTX
        lda     #0
        sta     FNTX
        lda     #AKAPP
        sta     FNTX
        lda     MTMP2
        sta     FNTX
        lda     #AKMRD
        sta     FNTX
        lda     #0
        sta     FNTX
        jmp     AKGO
AKREAD: lda     #FNDEVF
        sta     FNDEV
        lda     #FCAKRD
        sta     FNCMD
        lda     #0
        sta     FNNPR
        jsr     FNBEG
        jmp     AKGO
AKCLOSE: lda    #FNDEVF
        sta     FNDEV
        lda     #FCAKCLS
        sta     FNCMD
        lda     #0
        sta     FNNPR
        jsr     FNBEG
        jsr     AKGO
        lda     #0
        rts
AKGO:   jsr     BGO
        cmp     #FNEOK
        bne     AKG9
        jsr     FNACK
AKG9:   rts

; AKNAME -- key A is the player's name: its first 8 bytes into NAME (a RAW
; blit from the reply; past the value the reply reads 0: the padding).
AKNAME: jsr     AKOPEN
        bne     AKN9
        jsr     AKREAD
        bne     AKN8
        lda     FNRPLY+1
        bne     AKN8
        lda     FNRPLY
        beq     AKN8
        lda     FNRPLY+2
        beq     AKN8
        cmp     #' '+1
        bcc     AKN8
        lda     #NAMEB&$FF
        sta     CBD
        lda     #NAMEB>>8
        sta     CBD+1
        lda     #8
        sta     CBC
        lda     #2
        ldx     #0
        ldy     #FB_RAW
        jsr     FBLIT
        lda     BFLAG
        ora     #1
        sta     BFLAG
AKN8:   jsr     AKCLOSE
AKN9:   rts

; AKURL -- key A is "tcp://host[:port]/?table=id" (the scheme optional): the
; host into PB_HOST (":9913" when it names no port, "/" after it), the id
; into ROOM.
AKURL:  jsr     AKOPEN
        beq     AKUR
        rts
AKUR:   jsr     AKREAD
        bne     AKU8J
        lda     FNRPLY+1
        bne     AKU8J
        lda     FNRPLY
        bne     AKU0
AKU8J:  jmp     AKU8
AKU0:   sta     BRLEN
        lda     #PB_HOST
        sta     FNRSEL+FH_PATHO
        lda     #FP_RST
        sta     FNRSEL+FH_PATHO
        lda     #0
        sta     BPORT
        ldx     #0
AKU1:   cpx     BRLEN           ; find "://"
        bcs     AKU2
        lda     FNRPLY+2,x
        cmp     #':'
        bne     AKU1N
        lda     FNRPLY+3,x
        cmp     #'/'
        bne     AKU1N
        lda     FNRPLY+4,x
        cmp     #'/'
        bne     AKU1N
        inx
        inx
        inx
        jmp     AKU3
AKU1N:  inx
        bne     AKU1
AKU2:   ldx     #0              ; no scheme: the value starts with the host
AKU3:   cpx     BRLEN
        bcs     AKU4
        lda     FNRPLY+2,x
        beq     AKU4
        cmp     #'/'
        beq     AKU4
        cmp     #'?'
        beq     AKU4
        cmp     #':'
        bne     AKU3A
        inc     BPORT
AKU3A:  sta     FNRSEL+FH_PATHC
        inx
        bne     AKU3
AKU4:   txa                     ; the host ended (X there): a port, then "/"
        pha
        lda     BPORT
        bne     AKU4B
        ldy     #0
AKU4A:  lda     DEFPORT,y
        beq     AKU4B
        sta     FNRSEL+FH_PATHC
        iny
        bne     AKU4A
AKU4B:  lda     #'/'
        sta     FNRSEL+FH_PATHC
        lda     BFLAG
        ora     #4
        sta     BFLAG
        pla
        tax
AKU5:   cpx     BRLEN           ; the query: its first '=' starts the room id
        bcs     AKU8
        lda     FNRPLY+2,x
        inx
        cmp     #'='
        bne     AKU5
        lda     #0
        sta     BRI
AKU6:   cpx     BRLEN
        bcs     AKU7
        lda     BRI
        cmp     #8
        bcs     AKU7
        lda     FNRPLY+2,x
        beq     AKU7
        cmp     #'&'
        beq     AKU7
        pha                     ; ROOM + BRI = the byte (a POKE)
        lda     #ROOMB&$FF
        clc
        adc     BRI
        sta     CBD
        lda     #ROOMB>>8
        sta     CBD+1
        stx     MTMP2           ; (FBLIT keeps MTMP2)
        pla
        ldx     #0
        ldy     #FB_POKE
        jsr     FBLIT
        ldx     MTMP2
        inc     BRI
        inx
        bne     AKU6
AKU7:   lda     BRI
        beq     AKU8
        lda     BFLAG
        ora     #2
        sta     BFLAG
AKU8:   jsr     AKCLOSE
AKU9:   rts

DSTART:
DEFPORT: DB     ":9913",0
        INCLUDE "endpoint.inc"
        END
