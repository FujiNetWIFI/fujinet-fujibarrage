; netvars.inc -- the link's RAM (ram.inc of the Astrocade client, trimmed). Inside bss_ram.
dt:     defs    1                       ; frames since the last step (1-8)
flags:  defs    1                       ; FL_*
myname: defs    NAME_LEN+1              ; ASCII, NUL-padded
srvtbl: defs    ROOM_LEN+1              ; the room's id, ASCII, NUL-padded
myseat: defs    1                       ; NONE: watching
shown:  defs    1                       ; S_*: the screen at the room
inscr:  defs    1                       ; a script is under way
joint:  defs    2                       ; frames waiting for the first state
t2:     defs    1                       ; scratch
nkind:  defs    1                       ; NK_*: the transaction out (0 none)
nwait:  defs    1                       ; frames it has been out
nlink:  defs    1                       ; NL_*
nevt:   defs    1                       ; EV_*: what this frame's step brought
nerr:   defs    1                       ; an E frame's code
nbw:    defs    2                       ; bytes a STATUS said are waiting, not yet read
txf:    defs    1                       ; TX_*: frames waiting to be sent
aseq:   defs    1                       ; the action: seq, kind, 6 args (its frame's payload)
ak:     defs    1
aargs:  defs    6
anarg:  defs    1                       ;  and its args' count
taken:  defs    1                       ; bytes taken from the link (mod 256)
credited: defs  1                       ; and told the server
quiet:  defs    2                       ; frames since a good frame
qping:  defs    2                       ; the same, mod PING_EVERY
qask:   defs    1                       ; and mod ASK_AGAIN
rhold:  defs    1                       ; b0-6 frames to the next RESYNC, b7 one owed
dleft:  defs    1                       ; the READ's bytes not yet decoded
drpos:  defs    1                       ; the reply's offset of the next one
dcode:  defs    1                       ; the COBS block's data bytes left
dflag:  defs    1                       ; DF_*
d1:     defs    1                       ; the two decoded bytes held back (the sums at
d2:     defs    1                       ;  a frame's end)
dn:     defs    1                       ; how many are held (0-2)
fidx:   defs    1                       ; the frame's byte: 0 its type, then payload + 1
ftype:  defs    1
s1:     defs    1                       ; the running Fletcher sums
s2:     defs    1
qst:    defs    1                       ; a patch run: 0-1 its offset, 2 its length, 3 its bytes, 4 bad
qoff:   defs    2                       ; the run's offset (E: the code; T: the count)
qlen:   defs    1                       ; its bytes left (T: the index)
gx:     defs    1                       ; a TERRAIN frame: the column, its entry's state,
gst:    defs    1                       ;  the spans left, a span's top; gskip: not ours
gsp:    defs    1
gtop:   defs    1
gskip:  defs    1
gpast:  defs    1                       ; the column went past the field's last
gnew:   defs    1                       ; G: the new version; S: the shot
gflg:   defs    1                       ; G, S: the flags
sseg:   defs    1                       ; S: the segment
soff:   defs    2                       ; an S frame's offset
ntv:    defs    1                       ; the field's version (FF: not to be trusted, FE: coming)
nterr:  defs    1                       ; terrain came since the field looked
seglen: defs    2                       ; the segment so far (bytes)
segsid: defs    1                       ;  its shot, its number, its flags; segrdy: whole
segno:  defs    1
segflg: defs    1
segrdy: defs    1
dowed:  defs    1                       ; our D unanswered: its frames (ASK_AGAIN)
dsid:   defs    1                       ;  and what it said
dseg:   defs    1
roomn:  defs    1                       ; T frames: the count (0FFH: none yet)
roomhave: defs  1                       ;  and the records in (a bit each)
nbad:   defs    1                       ; the rigs': bad frames
rawbuf: defs    36                      ; the frame being built: type, payload (HELLO's 30), sums
rawn:   defs    1                       ; its length
bk:     defs    1                       ; its TXF bit's number
drpos0: defs    1                       ; (decoding) the chunk's start
msgid:  defs    1
txoff:  defs    1                       ; the text style's code offset
fieldon: defs   1                       ; the field screen is up (else a text screen)
sprbuf: defs    4                       ; a sprite attribute entry
su_s:   defs    1                       ; the seat being drawn
hu_c:   defs    1                       ; the HUD cell colour
hu_code: defs   1                       ; the HUD cell character
hu_t:   defs    1                       ; the timer
hu_w:   defs    2                       ; the wind
        defc    hbuf = rawbuf           ; (a HUD row, built where no frame is: the same bytes)
aima:   defs    1                       ; our aim: angle, power, weapon; held frames, frames since sent,
aimp:   defs    2                       ;  changed since sent, and whether the turn is ours
aimw:   defs    1
aimh:   defs    1
aimt:   defs    1
aimd:   defs    1
wasmine: defs   1
spr_dirty: defs 1                      ; the ops moved or killed a tank: redraw the sprites
hud_dirty: defs 1                       ; ... changed our energy: redraw the HUD
flash_n: defs   1                       ; the flash: frames left, and whether it is on
flash_on: defs  1
itph:   defs    1                       ; the items line: 0 closed to us, 1 our turn, 2 the defence window
itmode: defs    1                       ;  its mode (IM_*)
itid:   defs    1                       ;  the item shown
itdrv:  defs    1                       ;  frames driven
guide:  defs    1                       ; guidance chosen (I_NONE) and its target seat (NO_SEAT), for our shot
target: defs    1
talk_left: defs 1                       ; a balloon on the HUD's top row: frames left
scr:    defs    1                       ; the screen the phase wants (0 a note, S_FIELD, FF none yet)
gbp:    defs    2                       ; the terrain entries collected for fld_cols: the next
gcols:  defs    1                       ;  place, how many columns, the first column
gx0:    defs    1
        EXTERN  tracks
        defc    gbuf = tracks           ; (the shot player's tracks: the terrain's groups and a shot never meet)
indir:  defs    1                       ; input: directions held (D_*)
prvdir: defs    1                       ;  last frame's
inbtn:  defs    1                       ;  a fire button held
evbtn:  defs    1                       ;  it went down this frame
evkey:  defs    1                       ;  a key went down (K_*)
kraw:   defs    1                       ;  last frame's key (edges)
t0:     defs    1                       ; scratch for a screen
t1:     defs    1
t3:     defs    1
sel:    defs    1                       ; a menu's choice, and of how many (nsel)
nsel:   defs    1
opbuf:                                  ; (the player's op copy: never with the room list)
rbuf:   defs    24                      ; a room record, copied out of VRAM
opbase: defs    2                       ; the script offset opbuf[0] came from
wind_ram: defs  2                       ; the player's wind (o_wind)
_shake_n: defs  1                       ; a shake to show (frames)
sbuf:   defs    25                      ; a seat record
