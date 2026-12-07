-- pfdump.lua -- the field's planes, with the client's terrain version, every
-- PFDUMP_EVERY seconds while the field shows (MSCR = SN_FIELD and RF_LOAD
-- clear), into $PFDUMP_DIR/NNNN.bin (byte 0 the version, then $1800-$1AFF).
local zp = dofile(os.getenv("A26_ZP"))
local sp = manager.machine.devices[":maincpu"].spaces["program"]
local every = math.floor(tonumber(os.getenv("PFDUMP_EVERY") or "2") * 60)
local dir = os.getenv("PFDUMP_DIR") or "."
local n, k = 0, 0
_G._pfd = emu.add_machine_frame_notifier(function()
    n = n + 1
    if n % every ~= 0 then return end
    if sp:read_u8(zp["MSCR"]) ~= 0x10 or (sp:read_u8(zp["RFLAGS"]) & 0x60) ~= 0 then return end
    -- (a shot's settles land before its version does: not mid-shot, nor
    -- while the jobs' second half is due)
    if sp:read_u8(zp["PHASE"]) == 4 or (sp:read_u8(zp["LF2"]) & 0x8C) ~= 0 then return end
    local f = io.open(string.format("%s/%04d.bin", dir, k), "wb")
    k = k + 1
    f:write(string.char(sp:read_u8(zp["TV"])))
    for a = 0x1800, 0x1AFF do f:write(string.char(sp:read_u8(a))) end
    f:close()
end)
