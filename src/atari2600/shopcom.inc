; shopcom.inc -- what the shop's two halves share: the input (play.asm,
; the overscan's) and the rows (shop.asm, the vblank's): AIMH's bits, a new
; screen's set-up, the list.
; AIMH (on this screen): the rows due -- SH_RS (rows 0 and 12: the round and
; the clock, my stock of the pick), SH_R1 (my cash: made BCD, kept in the
; planes), SH_R1B (then its row), SH_BAR (the bar's column: the cursor moved
; in the list), and the low nibble the next list row (SHOPN: none). Each
; part starts only with its measured worst (Stella, kprobe PROF) and the
; trip home left (the vblank has ~24 ticks once the hop is in): a cash row
; made in one go took up to 24, and grows with the cash.
SH_RS   EQU     $10
SH_R1   EQU     $20
SH_R1B  EQU     $40
SH_BAR  EQU     $80
BART    EQU     9               ; ticks the bar may take (3 blits),
PARTS   EQU     19              ;   rows 0 and 12,
PART1A  EQU     19              ;   the cash made BCD (17.2 measured),
PART1B  EQU     12              ;   its row (10.2)
; the bar's row as drawn (0-9: the list's; plane 4, zeroed with the values
; by SETUP, as the first paint draws it on row 0): a move redraws two cells
BARDRB  EQU     4*$80+100
BARDR   EQU     FNTEXT+BARDRB
; SHNEW -- a new screen (MSHOW $FF: the screens bank's SETUP): the cursor
; at the top, every row due
SHNEW:  lda     MSHOW
        cmp     #$FF
        bne     SN9
        lda     #0
        sta     MSEL
        sta     MSHOW
        lda     #SH_RS|SH_R1
        sta     AIMH
SN9:    rts

; SHLEN -- WI = the list's length (DONE and what is on sale)
SHLEN:  ldx     ARMS
        cpx     #5
        bcc     SL1
        ldx     #4
SL1:    lda     CSN,x
        sta     WI
        inc     WI
        rts
; SHAT -- X = list entry MSEL's item (or A's: SHATA), $FF past the end
SHAT:   lda     MSEL
SHATA:  cmp     #0              ; (DONE: no item)
        beq     SA9
        pha
        jsr     SHLEN
        pla
        cmp     WI
        bcs     SA9
        tax
        lda     CSORT-1,x
        tax
        rts
SA9:    ldx     #$FF
        rts

