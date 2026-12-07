-- hw.lua -- the hardware checks together (with live.lua: A26_EXTRA): every
-- frame 262 lines and no store during the picture (frames.lua), no mailbox
-- store while a transaction is out under CARTLAG_US (txlint.lua).
local d = os.getenv("A26_SIM") or "."
dofile(d .. "/frames.lua")
dofile(d .. "/txlint.lua")
