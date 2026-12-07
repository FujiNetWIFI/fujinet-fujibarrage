-- ringdrive.lua -- the SELECT ring and an item, on every turn of mine (with
-- hw.lua: A26_MORE=ringdrive): SELECT until the HUD's ITEMS stop (MSEL bit
-- $10), the button (the items line opens), right until the item showing is
-- RD_ITEM (default 42, a shield) or 16 tries, the button (used). Prints each
-- step; the server's state then shows the shield (P_SHIELD in my seat).
local sp = manager.machine.devices[":maincpu"].spaces["program"]
local zp = dofile(os.getenv("A26_ZP") or "build/a26/zp.lua")
local function z(k) return sp:read_u8(zp[k]) end
local WANT = tonumber(os.getenv("RD_ITEM") or "42")
local IITEM, IMENU = 0x1800 + 3 * 128 + 126, 0x1800 + 3 * 128 + 127
local FIELDS = { fire = "P1 Button 1", right = "P1 Right" }
local function field(name)
    if name == "select" then return manager.machine.ioport.ports[":SWB"].fields["Select Game"] end
    return manager.machine.ioport.ports[":joyport1:joy:JOY"].fields[FIELDS[name]]
end
local st, hold, wait, tries, n, done = "idle", nil, 0, 0, 0, 0
local function press(name) field(name):set_value(1); hold = {name = name, left = 6}; wait = 20 end
_G._ring = emu.add_machine_frame_notifier(function()
    n = n + 1
    if hold then
        hold.left = hold.left - 1
        if hold.left == 0 then field(hold.name):set_value(0); hold = nil end
        return
    end
    if wait > 0 then wait = wait - 1; return end
    if z("MSCR") == 0x10 and z("PHASE") == 2 and sp:read_u8(IMENU) == 1 then
        -- the defence window's line: on to DONE, then the button
        if sp:read_u8(IITEM) == 0xFE then press("fire") else press("right") end
        return
    end
    local mine = z("MSCR") == 0x10 and z("PHASE") == 3 and z("TURN") == z("MYSEAT")
    if not mine then st = "idle"; return end
    if st == "idle" then st, tries = "ring", 0 end
    if st == "ring" then
        if (z("MSEL") & 0x10) ~= 0 then
            print(string.format("RING f=%d: the ITEMS stop after %d SELECTs", n, tries))
            st = "open"; press("fire"); return
        end
        tries = tries + 1
        if tries > 40 then print("RING: no ITEMS stop in 40 SELECTs"); st = "gave"; return end
        press("select"); return
    end
    if st == "open" then
        if sp:read_u8(IMENU) ~= 1 then print("RING: the line did not open"); st = "gave"; return end
        st, tries = "pick", 0
    end
    if st == "pick" then
        local it = sp:read_u8(IITEM)
        if it == WANT or tries >= 16 then
            print(string.format("RING f=%d: item %d showing, the button", n, it))
            st = "used"; done = done + 1; press("fire"); return
        end
        tries = tries + 1; press("right"); return
    end
    if st == "used" then                -- (back at the weapon) the shot
        if sp:read_u8(IMENU) ~= 0 then press("fire"); return end
        st = "shot"; wait = 40; return
    end
    if st == "shot" then press("fire"); st = "fired"; return end
end)
_G._ringstop = emu.add_machine_stop_notifier(function() print(string.format("RINGDRIVE: %d items used through the ring", done)) end)
