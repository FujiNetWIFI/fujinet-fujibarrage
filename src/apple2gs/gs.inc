; gs.inc -- where the IIgs's assembly keeps its own (engine.s, fld.s,
; gslow.s). In native mode as in emulation the direct page is page 0, so
; the engine sees the player's arguments (_fx ...). $50-$7F, which cc65
; leaves alone and no system call of ours needs kept, is everyone's
; scratch: nothing there outlives a call. (gs.h has the same offsets.)

SCREEN  = $2000                 ; bank 1's; its writes go on to bank $E1, which
SCB     = $9D00                 ; shows, unless the shadow is off
PALS    = $9E00
LINE_B  = 160
FW      = 320
FLINES  = 176

PX_TANK = 0
PX_SKY  = 1
PX_DIRT = 2
PX_FX   = 3

; ---- what the C hands over ----
G0      = $50                   ; (words)
G1      = $52
G2      = $54
G3      = $56
G4      = $58
; ---- the engine's ----
T0      = $5A
T1      = $5C
T2      = $5E
LN      = $60                   ; the line's address
PL      = $62                   ; the pattern's on it
BA      = $64                   ; bytes across, the first and the last
BB      = $66
ML      = $68                   ; their masks
MR      = $6A
MK      = $6C
VBASE   = $6E                   ; a value: its pattern, whether a line's start
HMASK   = $70                   ;  counts in it (a constant's doesn't)
MT      = $72                   ; which nibbles a mode changes: a table
YR      = $74
XA      = $76
XB      = $78
E0      = $7A                   ; (the ellipse's, the columns', the cells')
E1      = $7C
E2      = $7E
