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
            local function visible(phase)
                for _, frame in ipairs(H.frames) do
                    if frame.boundMode == "enhance" and frame.boundData and frame:IsVisible() then
                        print("display",phase,frame.boundData.item_id,frame.cells.readiness:GetText(),
                            (frame.cells.application:GetText():gsub("\n"," / ")))
                    end
                end
            end
            H.tick = function()
                H.now = initial + frames/fps
                frames = frames + 1
                local activity = tick()
                visible("frame")
                return activity
            end
            local function notify(event)
                -- BankDocumentation.lua:414 and UnitAuraDocumentation.lua:647, build 71427.
                if event == "PLAYERBANKSLOTS_CHANGED" then fire(event,1)
                elseif event == "UNIT_AURA" then fire(event,"player",{isFullUpdate=true})
                else error("Unexpected supply notification "..event) end
                visible(event)
            end
            local queued
            H.fireEvent = function(event, ...)
                if variant == "reverse" and event == "PLAYERBANKSLOTS_CHANGED" then
                    queued = event
                    return
                end
                notify(event)
                if queued then notify(queued); queued = nil end
                if variant == "burst" then notify(event) end
            end
            print("step",index,state,action,variant)
            local expected = targets[action] or state
            local started = os.clock()
            local ok, result = pcall(play,state,action,index)
            H.tick, H.fireEvent = tick, fire
            if not ok then
                H.now = H.now + 1/fps
                H.settle()
                visible("after-drain")
                error(result,0)
            end
            state = result
            assert(state == expected and not queued, "unsettled transition")
            print("sample",index,frames,#H.timers,#H.frames,collectgarbage("count"),(os.clock()-started)*1000)
            if index % 30 == 0 then
                collectgarbage("collect")
                print("retained",index,collectgarbage("count"),#H.frames,#H.timers)
            end
        end
        print("completed",index,fps)
    end
end
arg[2],arg[3],arg[4],arg[5] = "supply-routes","absent","71427","explore"
original("tests/replay_forever_enhancements.lua")
