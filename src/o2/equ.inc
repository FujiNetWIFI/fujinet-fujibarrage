; equ.inc -- constants: the console, the cartridge, the screen.

; ---- P1 (all active low but COPY and LUM) ----
; Main code runs with external RAM and the cart on the bus; the interrupts
; switch to the VDC and put P1 back. COPY low always, or the cart's write
; strobe is gated off. Pages are picked through the mailbox (CODEBANK).
P1_MAIN equ 0AFh                ; XRAM + cart selected, VDC parked
P1_VDC  equ 0B7h                ; VDC selected
P1_JOY  equ 0BBh                ; keyboard scanner (joystick) selected

; ---- the mailbox (fuji_mailbox.h, protocol 2) ----
FN_W_REGSEL     equ 0E0h
FN_W_REGDATA    equ 0E1h
FN_W_DATA       equ 0E2h
FN_W_SEQ        equ 0E3h
FN_REG_DEVICE   equ 000h
FN_REG_CMD      equ 001h
FN_REG_NPARAM   equ 002h
FN_REG_DATA_RST equ 005h
FN_REG_CODEBANK equ 008h
FN_REG_POKE_LO  equ 00Ah
FN_REG_POKE_HI  equ 00Bh
FN_REG_POKE     equ 00Ch
FN_R_ACKSEQ     equ 0F20h
FN_R_ERR        equ 0F22h
FN_R_REPLY_CMD  equ 0F23h
FN_R_RXLEN_LO   equ 0F24h
FN_R_DATA       equ 0F30h       ; the read window: 208 bytes
O2_APP_HDR      equ 0F30h
O2_APP_VERSION  equ 1

; ---- the VDC ----
; The colour register ($A3): bits 5-3 the background, 2-0 the grid, bit 6
; the grid bright. The control register ($A0):
CTL_OFF  equ 0
CTL_FG   equ vdc_ctrl_fore                               ; objects only
CTL_GRID equ vdc_ctrl_fill|vdc_ctrl_grid                 ; filled cells only
CTL_PIC  equ vdc_ctrl_fill|vdc_ctrl_fore|vdc_ctrl_grid   ; both
SPR_OFF  equ 0F8h               ; a sprite's Y below the screen

; ---- the screen (server/internal/o2) ----
Y_PIC   equ 24                  ; the field's row 0; its columns begin at
X_PIC   equ 8                   ; this X register (an object draws 5 right)
L_END   equ Y_PIC+144           ; the field's end,
L_BASE  equ L_END+18            ; ...the solid ground's under it,
L_ROW   equ Y_PIC+164+14        ; ...the first words'
COLS    equ 10                  ; the grid's columns
NPIC    equ 4                   ; changes in the field: 3 loads, the depth
NBANDS  equ NPIC+3              ; ...its end, the ground's, the second words
NLOADS  equ 3                   ; the grid's loads after row 0's
NSING   equ 12                  ; singles: the ground's and the tanks
PALPASS equ 690                 ; pal_check: passes a frame from which a
                                ; console is PAL (NTSC 569, PAL 812: measure
                                ; again when the interrupts change)
BAND_END equ 1                  ; band.inc
BAND_ROW equ 2


; ---- a text screen (text.inc, over.a48) ----
TXROWS  equ 7
TXROW   equ 32                  ; a row's bytes in page $5, and its lines
L_TX    equ TXROW-8+14          ; the first change: after the first row

; ---- pages ----
PG_BOOT equ 0
PG_NET  equ 1
PG_PLAY equ 2
PG_CTL  equ 3
PG_MAIN equ 4
PG_TEXT equ 5
PG_SND  equ 6
N_STEP  equ 0
N_INIT  equ 1
P_STEP  equ 0
P_LATE  equ 1
P_AIM   equ 2
K_LOAD  equ 0
C_OPEN  equ 1
C_CLOSE equ 2
K_KEEP  equ 3
X_MODE  equ 0
X_FIX   equ 1
X_LOCAL equ 2
S_STEP  equ 0
S_HOOK  equ 1
S_ON    equ 2
S_PLAY  equ 3
S_OFF   equ 4
BARRAGE_KEY equ 13h

; ---- the FujiNet's devices and commands ----
FUJI_DEVICEID   equ 070h
NET_DEVICEID    equ 071h
FC_ACK          equ 006h
FC_AKOPEN       equ 0DCh
FC_AKREAD       equ 0DDh
FC_AKWRITE      equ 0DEh
NC_OPEN         equ 04Fh
NC_CLOSE        equ 043h
NC_READ         equ 052h
NC_WRITE        equ 057h
NC_STATUS       equ 053h
NM_RW           equ 00Ch
