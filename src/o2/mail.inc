; mail.inc -- the cartridge mailbox (fuji_mailbox.h) and the Fuji device.
;
; A transaction is: fn_begin (device, command, parameter count; the TX stream
; rewound), the parameters and payload through FN_W_DATA, then fn_post, which
; writes the sequence number that launches it; fn_go posts and waits. Main
; program, P1 = P1_MAIN (the register file and external RAM both answer
; MOVX). Rules carried from the family's other carts:
;   - the sequence number is the cart's ACKSEQ + 1, never a counter of ours:
;     a console RESET restarts this program, not the cartridge;
;   - nothing else writes the register file while a transaction is out;
;   - the reply is the cart's reply buffer, read through the window (RXWIN):
;     the next transaction replaces it;
;   - waits count frames, never loops: the cart answers in milliseconds on
;     an emulator and in seconds on a real FujiNet.

; fn_reg: register r7 = A. Clobbers r0, r6.
fn_reg:
    mov r6,a
    mov r0,#FN_W_REGSEL
    mov a,r7
    movx @r0,a
    inc r0
    mov a,r6
    movx @r0,a
    ret

; fuji_begin: a Fuji device command r3 with no parameters. fn_begin: device
; r2, r4 parameters to follow. Clobbers A, r0, r6, r7.
fuji_begin:
    mov r2,#FUJI_DEVICEID
    mov r4,#0
fn_begin:
    mov a,r2
    mov r7,#FN_REG_DEVICE
    call fn_reg
    mov a,r3
    mov r7,#FN_REG_CMD
    call fn_reg
    mov a,r4
    mov r7,#FN_REG_NPARAM
    call fn_reg
    mov r7,#FN_REG_DATA_RST
    jmp fn_reg

; fn_tx: A into the TX stream. Clobbers r0.
fn_tx:
    mov r0,#FN_W_DATA
    movx @r0,a
    ret

; fn_par1: a one-byte parameter, A. Clobbers r0, r6.
fn_par1:
    mov r6,a
    mov a,#1
    call fn_tx
    mov a,r6
    jmp fn_tx

; fn_post: launch it -- SEQ = the cart's ACKSEQ + 1 (0 is never used), kept
; in NSEQ. Clobbers A, r0.
fn_post:
    mov a,#FN_R_ACKSEQ&0FFh
    call mb_get
    inc a
    jnz fp_ok
    inc a
fp_ok:
    mov r0,#NSEQ
    movx @r0,a
    mov r0,#FN_W_SEQ
    movx @r0,a
    ret

; fn_done: A = 0 once the cart has echoed NSEQ. Clobbers A, r0, r6.
fn_done:
    mov a,#FN_R_ACKSEQ&0FFh
    call mb_get
    mov r6,a
    mov r0,#NSEQ
    movx a,@r0
    xrl a,r6
    ret

; fn_ack: A = 0 if the transaction worked and was ACKed. Clobbers A, r0.
fn_ack:
    mov a,#FN_R_ERR&0FFh
    call mb_get
    jnz fa_bad
    mov a,#FN_R_REPLY_CMD&0FFh
    call mb_get
    xrl a,#FC_ACK
fa_bad:
    ret

; fn_go: post and wait, at most about 8 seconds (the cart's own deadline is
; 5); fn_go_long: at most r5 x 256 frames. A = 0 if it worked and was ACKed,
; 0FFh if the cart never answered. The cart polled hard for the first few
; milliseconds (a FujiNet answers most in one or two), then once a frame.
; The display runs on; nothing is read. Clobbers A, r0-r2, r5-r7.
fn_go:
    mov r5,#2
fn_go_long:
    call fn_post
    mov r7,#0                   ; 256 polls: about 15 ms
fgs_l:
    call fn_done
    jz fgo_done
    djnz r7,fgs_l
fgo_l:                          ; then r5 x 256 frames
    mov r1,#FRAMES
    mov a,@r1
    mov r2,a
fgo_w:
    mov a,@r1
    xrl a,r2
    jz fgo_w
    call fn_done
    jz fgo_done
    djnz r7,fgo_l
    djnz r5,fgo_l
    mov a,#0FFh
    ret
fgo_done:
    jmp fn_ack
