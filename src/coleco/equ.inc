; equ.inc -- the stock ColecoVision client's constants.

; ---- the VDP ----------------------------------------------------------------
        defc    VDPD = $BE              ; data
        defc    VDPC = $BF              ; control, status
        defc    VR_NAME = $1800
        defc    VR_SAT = $1B00

; ---- RAM: 7000h-73FFh only (7800h and up would look like the mailbox) --------
        defc    RAMBASE = $7000
        defc    STACK = $7400           ; top (the stack grows down from here)
        defc    STKLOW = $7390          ; 112 bytes of stack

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

        defc    NAME_LEN = 8
        defc    TABLE_LEN = 8
