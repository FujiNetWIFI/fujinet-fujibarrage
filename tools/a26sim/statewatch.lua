-- statewatch.lua -- what the screens follow, write by write (with hw.lua:
-- A26_MORE=statewatch): PHASE and MSCR changes, TV set to $FF (a whole field
-- asked for again) and LF_RESYNC raised (an R due), each with MFRAME, the bank
-- and the PC (tools/a26/pcsym.py names them), and the decoder's place: the
-- frame's type, the Q run's offset, RPOS/RLEFT. MSCR leaving the field while
-- PHASE says a round is on is a FLASH.
local sp = manager.machine.devices[":maincpu"].spaces["program"]
local cpu = manager.machine.devices[":maincpu"]
local zp = dofile(os.getenv("A26_ZP") or "build/a26/zp.lua")
local function z(k) return sp:read_u8(zp[k]) end
local bank, cnt = 0, { phase = 0, mscr = 0, tvff = 0, resync = 0, flash = 0 }
local val = { PHASE = 0, MSCR = 0, LFLAGS = 0 }
local SN_FIELD = 0x10
local function where()
    return string.format("f=%d b=%d pc=%04X DTYP=%02X OFF=%02X%02X DST=%02X RPOS=%02X RLEFT=%02X MSCR=%02X PH=%02X",
        z("MFRAME"), bank, cpu.state["PC"].value, z("DTYP"), z("DOFFH"), z("DOFFL"), z("DST"),
        z("RPOS"), z("RLEFT"), val.MSCR, val.PHASE)
end
_G._swb = sp:install_write_tap(0x1D80, 0x1D8F, "swbank", function(off, data, mask) bank = off - 0x1D80 end)
_G._swp = sp:install_write_tap(zp.PHASE, zp.PHASE, "swphase", function(off, data, mask)
    if data ~= val.PHASE then
        cnt.phase = cnt.phase + 1
        print(string.format("SW PHASE %02X->%02X %s", val.PHASE, data, where()))
        val.PHASE = data
    end
end)
_G._swm = sp:install_write_tap(zp.MSCR, zp.MSCR, "swmscr", function(off, data, mask)
    if data ~= val.MSCR then
        cnt.mscr = cnt.mscr + 1
        local fl = (val.MSCR == SN_FIELD and val.PHASE >= 2 and val.PHASE <= 4) and " FLASH" or ""
        if fl ~= "" then cnt.flash = cnt.flash + 1 end
        print(string.format("SW MSCR %02X->%02X%s %s", val.MSCR, data, fl, where()))
        val.MSCR = data
    end
end)
_G._swt = sp:install_write_tap(zp.TV, zp.TV, "swtv", function(off, data, mask)
    if data == 0xFF and z("TV") ~= 0xFF then
        cnt.tvff = cnt.tvff + 1
        print(string.format("SW TV FF %s", where()))
    end
end)
_G._swl = sp:install_write_tap(zp.LFLAGS, zp.LFLAGS, "swlf", function(off, data, mask)
    if (data & 0x04) ~= 0 and (val.LFLAGS & 0x04) == 0 then
        cnt.resync = cnt.resync + 1
        print(string.format("SW RESYNC %s", where()))
    end
    val.LFLAGS = data
end)
_G._swstop = emu.add_machine_stop_notifier(function()
    print(string.format("STATEWATCH: %d phase changes, %d screen changes, %d FLASHES, %d whole fields, %d resyncs",
        cnt.phase, cnt.mscr, cnt.flash, cnt.tvff, cnt.resync))
end)
