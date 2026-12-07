; next.inc -- the overscan's next hop after the screens' logic (MENT is
; ENWORK): the offline scene's step (TEST), the shot player while a segment
; is whole or plays, else the link.
        IF      TEST
        lda     #BKTEST
        jmp     MGOTO
        ENDIF
        lda     LF2
        and     #LF_PLAY|LF_PNEW
        beq     NXH1
        lda     #BKPLYR
        jmp     MGOTO
NXH1:   lda     #BKNET
        jmp     MGOTO
