-- prof.lua -- shots.lua, and a trace of the Z80 from ZX_PROF_FROM to ZX_PROF_UNTIL
-- emulated seconds into ZX_PROF_FILE (tools/zxrig/prof.py turns it into time per
-- function). Needs MAME_EXTRA="-debug -debugger none". ZX_PROF_CYC=1 tags each
-- line with the CPU's total cycles (the frame interrupt's timing: hookslack.py).
dofile(os.getenv("ZX_SHOTS_LUA"))
if PROF_FRAME == nil then
    local machine = manager.machine
    local from = tonumber(os.getenv("ZX_PROF_FROM") or "20")
    local untilsecs = tonumber(os.getenv("ZX_PROF_UNTIL") or "22")
    local file = os.getenv("ZX_PROF_FILE")
    local on = false
    PROF_FRAME = emu.add_machine_frame_notifier(function()
        local now = machine.time:as_double()
        if not on and now >= from and now < untilsecs then
            if os.getenv("ZX_PROF_CYC") then        -- each line tagged with the CPU's cycle count
                machine.debugger:command("trace " .. file .. ",maincpu,,{tracelog \"%d \",totalcycles}")
            else
                machine.debugger:command("trace " .. file .. ",maincpu")
            end
            on = true
            print(string.format("PROF on at %.2f", now))
        elseif on and now >= untilsecs then
            machine.debugger:command("trace off,maincpu")
            on = false
            print(string.format("PROF off at %.2f", now))
        end
    end)
end
