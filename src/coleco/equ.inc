; equ.inc -- the stock ColecoVision client's constants.

; ---- the VDP ----------------------------------------------------------------
        defc    VDPD = $BE              ; data
        defc    VDPC = $BF              ; control, status
        defc    VR_NAME = $1800
        defc    VR_SAT = $1B00

; ---- RAM: 7000h-73FFh only (7800h and up would look like the mailbox) --------
        defc    RAMBASE = $7000
        defc    STACK = $7400           ; top (the stack grows down from here)
        defc    STKLOW = $73A8          ; 88 bytes of stack (the peak, shot + NMI + sound, is 46)

; ---- the FujiNet cartridge's mailbox (fuji_mailbox.h, console addresses) -----
        defc    FNRDATA = $F800         ; the whole reply, 1K
        defc    FNACKSQ = $FC00         ; echoes SEQ when the reply is ready
        defc    FNSTATS = $FC01         ; bit0 link up, bit1 busy
        defc    FNERR = $FC02           ; fb_status_t of the last transaction
        defc    FNREPLY = $FC03         ; 06h ACK / 15h NAK
        defc    FNRXLL = $FC04
        defc    FNRXLH = $FC05
        defc    FNMAGF = $FC09          ; 'F'
        defc    FNMAGN = $FC0A          ; 'N'
        defc    FNPVER = $FC0B          ; protocol version
        defc    FNREGSEL = $FD00        ; read +reg: arm a register
        defc    FNREGDAT = $FE00        ; read +val: the armed register = val
        defc    FNDATA = $FF00          ; read +val: append val to the TX stream
        defc    FNRSELP = $FD
        defc    FNRDATP = $FE
        defc    FNDATAP = $FF
        defc    FNBKSEL = $FD80         ; read +n: map image page n at C000h
        defc    FNBKLO = $80
        defc    FRDEVIC = $00
        defc    FRCMD = $01
        defc    FRNPARM = $02
        defc    FRDATRS = $05
        defc    FRSEQ = $10
        defc    FNDFUJI = $70           ; the FujiNet device
        defc    NETDEV = $71            ; N1:
        defc    FCACK = $06
        defc    FCNAK = $15
        defc    FCCKEY = $DB            ; CLOSE_APPKEY
        defc    FCOKEY = $DC            ; OPEN_APPKEY
        defc    FCRKEY = $DD            ; READ_APPKEY
        defc    FCWKEY = $DE            ; WRITE_APPKEY
        defc    AKNAME = 0              ; the name's key
        defc    AKROOM = $13            ; FujiBarrage's server key (0x12 is Folo's)

        INCLUDE "proto.inc"             ; (src/z80: PROTO_VERSION, NAME_LEN, ROOM_LEN, CS_*, SC_*, OFF_*, ...)
        defc    TABLE_LEN = ROOM_LEN

; ---- the Coleco's shape (client.Coleco in the server) ---------------------------
        defc    FIELD_W = 256
        defc    FIELD_H = 168
        defc    PAR = 73
        defc    TANK_W = 7
        defc    TANK_H = 5
        defc    SCRIPT_BUF = 576        ; the script buffer, in VRAM
        defc    MAX_ROOMS = 8           ; the room list's records (src/game.h)
        defc    GBSZ = 48               ; the terrain entries collected for one fld_cols call
        IFNDEF  SCRIPT_VRAM             ; the script is in VRAM (the shared player and vfld read it there)
        defc    SCRIPT_VRAM = 1
        ENDIF

; ---- VRAM scratch: the state and the script live in the VDP's spare RAM ---------
        defc    ST_V = $1CB0            ; the state, STATE_SIZE (378) bytes; before it is live,
                                        ;  the room list (MAX_ROOMS records of ROOM_REC)
        IFNDEF  SCRIPT_V                ; (build.sh also passes it to the player modules with -D)
        defc    SCRIPT_V = $3B00        ; the segment's bytes, SCRIPT_BUF
        ENDIF

; ---- the link's flags and kinds (the Astrocade client's) ------------------------
        defc    FL_ROOM = $01           ; key 0x13 holds our server and table
        defc    FL_TEST = $02           ; an offline test scene: the link is quiet
        defc    NONE = $FF
        defc    NCOPEN = $4F            ; 'O'
        defc    NCCLOSE = $43           ; 'C'
        defc    NCREAD = $52            ; 'R'
        defc    NCWRITE = $57           ; 'W'
        defc    NCSTAT = $53            ; 'S'
        defc    NMRDWR = $0C            ; OPEN's mode: read and write
        defc    NK_READ = 1             ; NKIND: the transaction out
        defc    NK_STATUS = 2
        defc    NK_WRITE = 3
        defc    NK_OTHER = 4
        defc    NL_LINK = 1             ; NLINK: the socket is open
        defc    NL_JOINED = 2           ;   HELLO sent: in a room
        defc    NL_HEARD = 4            ;   a commit came since
        defc    EV_STATE = $01          ; NEVT: what this frame's step brought
        defc    EV_ERROR = $02
        defc    EV_LOST = $04
        defc    EV_NOANS = $08          ;   no state in JOIN_WAIT frames
        defc    EV_SCRIPT = $10         ;   a segment is whole (SEGRDY)
        defc    EV_TERR = $20           ;   terrain came
        defc    TX_HELLO = $01          ; TXF: what the next WRITE carries
        defc    TX_ACT = $02
        defc    TX_DONE = $04
        defc    TX_CREDIT = $08
        defc    TX_PING = $10
        defc    TX_RESYNC = $20
        defc    TX_ROOMS = $40
        defc    TX_BYE = $80
        defc    UI_TICK = $40           ; the cues (src/platform-specific/sound.h)
        defc    UI_SELECT = $41
        defc    UI_GO = $42
        defc    UI_ERROR = $43
        defc    UI_TURN = $44
        defc    S_FIELD = 3             ; SHOWN: the field screen
        defc    JOIN_WAIT = 900         ; frames for the first state before giving up
        defc    PING_EVERY = 300        ; frames between keepalives (each is answered)
        defc    DEAD_AFTER = 900        ; frames without a frame: the link is gone
        defc    ASK_AGAIN = 60          ; HELLO, or our D, unanswered: again
        defc    RESYNC_GAP = 30         ; frames between RESYNCs
        defc    NTIMEOUT = 240          ; frames a transaction may be out
        defc    RD_MAX = 192            ; the most a READ asks for
        defc    DCHUNK = 24             ; encoded bytes decoded a step
        defc    DF_BLK = 1              ; DFLAG: a COBS block began (a zero before the next)
        defc    DF_255 = 2              ;  a 254-byte one (no zero after it)
        defc    FNRPAGE = $F8           ; the reply window's page
