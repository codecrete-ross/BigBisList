-- Run the existing supply fixture with a longer walk after its direct controls.
local file, fps, span = assert(arg[2]), assert(tonumber(arg[3])), assert(tonumber(arg[4]))
io.stdout:setvbuf("line")
local original = dofile
local harness
function dofile(path)
    if path == "tests/lua_ui_harness.lua" then
        harness = original(path)
        return harness
    end
    if path ~= "tests/forever_transition_walk.lua" then return original(path) end
    return function(state, _, _, play)
        local H = harness
        local targets = {apply="active", remove="absent", restrict="restricted", deposit="bank"}
        local index = 0
        for line in io.lines(file) do
            local action, variant = line:match("^(%w+) (%w+)$")
            assert(targets[action] or action == "duplicate")
            index = index + 1
            H.now = H.now + span
            local tick, fire = H.tick, H.fireEvent
            local initial, frames = H.now, 0
            H.tick = function()
                H.now = initial + frames/fps
                frames = frames + 1
                return tick()
            end
            local function visible(phase)
                for _, frame in ipairs(H.frames) do
                    if frame.boundMode == "enhance" and frame.boundData and frame:IsVisible() then
                        print("display",phase,frame.boundData.item_id,frame.cells.readiness:GetText(),
                            (frame.cells.application:GetText():gsub("\n"," / ")))
                    end
                end
            end
            local queued
            H.fireEvent = function(event, ...)
                if variant == "reverse" and event == "PLAYERBANKSLOTS_CHANGED" then
                    queued = event
                    return
                end
                fire(event, ...)
                visible(event)
                if queued then fire(queued); visible(queued); queued = nil end
                if variant == "burst" then fire(event, ...) end
            end
            print("step",index,state,action,variant)
            local expected = targets[action] or state
            local started = os.clock()
            state = play(state,action,index)
            assert(state == expected and not queued, "unsettled transition")
            H.tick, H.fireEvent = tick, fire
            print("sample",index,frames,#H.timers,#H.frames,collectgarbage("count"),(os.clock()-started)*1000)
            if index % 30 == 0 then
                collectgarbage("collect")
                print("retained",index,collectgarbage("count"),#H.frames,#H.timers)
            end
        end
        print("completed",index,fps)
    end
end
arg[2],arg[3],arg[4] = "supply-routes","absent","71427"
original("tests/replay_forever_enhancements.lua")
