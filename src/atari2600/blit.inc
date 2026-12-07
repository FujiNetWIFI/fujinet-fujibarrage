; blit.inc -- one blit through the cartridge's single slot, then wait for it.
; In: A = source low, X = source high, Y = transform; CBD/CBD+1 = destination,
; CBC = count.  The cartridge has ONE blit slot and no queue: FNBGEN is bumped
; after the blit landed, so poll it before the next (emulation does the blit
; inside the store and hides a missing poll; hardware does not).
; Out: carry clear = it landed; set = the poll gave up (it may be lost).
FBLIT:  sta     FNRSEL+FH_BSL
        stx     FNRSEL+FH_BSH
        lda     CBD
        sta     FNRSEL+FH_BDL
        lda     CBD+1
        sta     FNRSEL+FH_BDH
        lda     CBC
        sta     FNRSEL+FH_BCNT
        lda     FNBGEN
        sta     MTMP
        tya
        sta     FNRSEL+FH_BGO
        ldx     #0
FBL1:   lda     FNBGEN
        cmp     MTMP
        bne     FBL2
        dex
        bne     FBL1
        sec
        rts
FBL2:   clc
        rts

; TXWAIT -- the cart idle (no transaction out: ACKSEQ is our SEQ), waited
; for while the timer keeps more than A ticks. Carry clear: idle; set: not
; in time (do no mailbox store now). The real cart's core0 runs blits and
; renders rows only when a transaction is done, reading what is latched
; THEN; Stella drops stores made meanwhile (tools/a26sim/txlint.lua).
TXWAIT: sta     MTMP2
TXW1:   lda     FNACKS
        cmp     FNSEQ
        beq     TXW9
        bit     TIMINT
        bmi     TXW8
        lda     INTIM
        cmp     MTMP2
        bcs     TXW1
TXW8:   sec
        rts
TXW9:   clc
        rts
