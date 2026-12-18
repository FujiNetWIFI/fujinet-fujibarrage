-- shots.lua -- runs the card's zxtext.lua (the scenario's steps) and, as well:
--   * a MAME snapshot every ZX_SNAP_EVERY emulated seconds (default 2) into the
--     snapshot directory, named in the log with its time (ZX_SNAP_FROM and
--     ZX_SNAP_UNTIL bound them): 5 Card Stud's support/zxspectrum/shots.lua;
--   * the guard: with ZX_GUARD=HEX (the program's zx_frames), each frame checks
--     the engine's interrupt ran exactly once since the last ("GUARD" lines:
--     frames seen, frames where it didn't).
--   * dumps (FujiBarrage): with ZX_DUMP_EVERY=S (seconds, from ZX_DUMP_FROM) and
--     ZX_DUMP_DIR, the CPU's 64K (dump/NNN.mem) and the field's three store
--     pages of card RAM (dump/NNN.store, page D8h-DAh through slot 2: port
--     293Bh, then the page the program had put back, its zx_slot2 at
--     ZX_SLOT2=HEX), for tools/zxrig/blockcheck.py.
-- ZX_TEXT_LUA is zxtext.lua's path. MAME runs an autoboot script again at
-- every soft reset (the card resets the Spectrum into the tape): what is
-- already running goes on.
if SHOTS_FRAME == nil then
    dofile(os.getenv("ZX_TEXT_LUA"))

    local machine = manager.machine
    local every = tonumber(os.getenv("ZX_SNAP_EVERY") or "2")
    local from = tonumber(os.getenv("ZX_SNAP_FROM") or "0")
    local untilsecs = tonumber(os.getenv("ZX_SNAP_UNTIL") or "1e9")
    local guard = os.getenv("ZX_GUARD")
    local gaddr = guard and tonumber(guard, 16)
    local next_at = math.max(every, from)
    local count = 0
    local last, seen, missed, run = nil, 0, 0, 0
    local io_open = io.open
    local dump_dir = os.getenv("ZX_DUMP_DIR")
    local dump_every = tonumber(os.getenv("ZX_DUMP_EVERY") or "5")
    local dump_next = tonumber(os.getenv("ZX_DUMP_FROM") or "0")
    local dump_n = 0
    local slot2 = tonumber(os.getenv("ZX_SLOT2") or "0", 16)

    SHOTS_FRAME = emu.add_machine_frame_notifier(function()
        local now = machine.time:as_double()
        if gaddr then
            local space = machine.devices[":maincpu"].spaces["program"]
            local v = space:read_u8(gaddr)
            -- armed once it has counted one a frame for 3 frames (the program
            -- has started the engine: before, the byte is anything)
            if last ~= nil then
                local step = v == (last + 1) % 256
                if run >= 3 then
                    seen = seen + 1
                    if not step then
                        missed = missed + 1
                        if missed <= 12 and os.getenv("ZX_GUARD_LOG") then
                            print(string.format("MISS at %.3f s: %d after %d", now, v, last))
                        end
                    end
                elseif step then
                    run = run + 1
                else
                    run = 0
                end
            end
            last = v
        end
        if dump_dir and now >= dump_next then
            dump_next = now + dump_every
            dump_n = dump_n + 1
            local space = machine.devices[":maincpu"].spaces["program"]
            local io = machine.devices[":maincpu"].spaces["io"]
            local f = io_open(string.format("%s/%03d.mem", dump_dir, dump_n), "wb")
            local t = {}
            for a = 0, 65535 do t[#t + 1] = string.char(space:read_u8(a)) end
            f:write(table.concat(t))
            f:close()
            f = io_open(string.format("%s/%03d.store", dump_dir, dump_n), "wb")
            for pg = 0xD8, 0xDA do
                io:write_u8(0x293B, pg)
                t = {}
                for a = 0x2000, 0x2FFF do t[#t + 1] = string.char(space:read_u8(a)) end
                f:write(table.concat(t))
            end
            f:close()
            io:write_u8(0x293B, space:read_u8(slot2))
            print(string.format("DUMP %d at %.2f s", dump_n, now))
        end
        if now >= next_at and now <= untilsecs then
            next_at = now + every
            count = count + 1
            machine.video:snapshot()
            print(string.format("SNAP %d at %.2f s", count, now))
            if gaddr then print(string.format("GUARD %d frames, %d missed", seen, missed)) end
        end
    end)
end
