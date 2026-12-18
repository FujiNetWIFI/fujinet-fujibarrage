-- refcheck.lua -- shots.lua, and the TEST build's scene 1 driven for
-- tools/zxrig/refcheck.py (what adamrun's load, serve and until do on the
-- Adam): when the program marks test_hook[1] C3h, the fixture
-- (ZX_RC_DIR/fix.bin) goes into fix_ram and the scene starts (1, arg 2: stop
-- after the shot); each segment asked for (test_hook[0] 80h + k) goes into
-- script[] and seg_len from ZX_RC_DIR/segK.bin; when the shot is over
-- (test_hook[0] DDh) the store's three card RAM pages (D8h-DAh, through
-- slot 2: port 293Bh) go to ZX_RC_DIR/zx.store, the played time (test_t1,
-- 60ths) is printed ("RC t1 N"), and MAME stops.
-- ZX_RC_SYMS: test_hook,fix_ram,script,seg_len,test_t1,zx_slot2,zx_slot1 (hex,
-- the map's). ZX_RC_TRACE=FILE (MAME with -debug): the shot traced, from its
-- first segment to its end, each line tagged with slot 1's page (zx_slot1:
-- which FAR page the code at 1000h-1FFFh is), for tools/zxrig/zxprof.py.
dofile(os.getenv("ZX_SHOTS_LUA"))
if RC_FRAME == nil then
    local machine = manager.machine
    local mem = machine.devices[":maincpu"].spaces["program"]
    local iosp = machine.devices[":maincpu"].spaces["io"]
    local dir = os.getenv("ZX_RC_DIR")
    local s = {}
    for v in string.gmatch(os.getenv("ZX_RC_SYMS"), "[^,]+") do s[#s + 1] = tonumber(v, 16) end
    local hook, fix, script, seglen, t1, slot2, slot1 = s[1], s[2], s[3], s[4], s[5], s[6], s[7]
    local state, wait = 0, 0
    local trace = os.getenv("ZX_RC_TRACE")
    local tracing = false

    local function slurp(path)
        local f = io.open(path, "rb")
        local d = f:read("a")
        f:close()
        return d
    end

    RC_FRAME = emu.add_machine_frame_notifier(function()
        if state == 0 then
            if mem:read_u8(hook + 1) == 0xC3 and mem:read_u8(hook) == 0 then
                local d = slurp(dir .. "/fix.bin")
                for i = 1, #d do mem:write_u8(fix + i - 1, d:byte(i)) end
                mem:write_u8(hook + 2, 1)
                mem:write_u8(hook + 3, 2)
                mem:write_u8(hook, 0x5A)
                state = 1
                print("RC fixture in")
            end
        elseif state == 1 then
            local h = mem:read_u8(hook)
            if h >= 0x80 and h < 0xA0 then
                if trace and not tracing then
                    machine.debugger:command(string.format(
                        "trace %s,maincpu,noloop,{tracelog \"%%02X \",b@%X}", trace, slot1))
                    tracing = true
                end
                local d = slurp(string.format("%s/seg%d.bin", dir, h - 0x80))
                for i = 1, #d do mem:write_u8(script + i - 1, d:byte(i)) end
                mem:write_u8(seglen, #d & 255)
                mem:write_u8(seglen + 1, #d >> 8)
                mem:write_u8(hook, 0)
            elseif h == 0xDD then
                if tracing then
                    machine.debugger:command("trace off,maincpu")
                end
                state, wait = 2, 10
            end
        elseif state == 2 then
            wait = wait - 1
            if wait == 0 then
                local t = {}
                for pg = 0xD8, 0xDA do
                    iosp:write_u8(0x293B, pg)
                    for a = 0x2000, 0x2FFF do t[#t + 1] = string.char(mem:read_u8(a)) end
                end
                iosp:write_u8(0x293B, mem:read_u8(slot2))
                local f = io.open(dir .. "/zx.store", "wb")
                f:write(table.concat(t))
                f:close()
                print(string.format("RC t1 %d", mem:read_u8(t1) | mem:read_u8(t1 + 1) << 8))
                state = 3
                machine:exit()
            end
        end
    end)
end
