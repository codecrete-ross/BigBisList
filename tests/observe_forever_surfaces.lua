-- Observe registrations and delivery sites during an ordinary packaged replay.
local script, runtime, receipt = arg[1], arg[2], arg[3]
local originalDofile = dofile
local rows, counts = {}, {}
local prefix = "@" .. runtime .. "/"

local function member(source)
    if source:sub(1, #prefix) == prefix then return source:sub(#prefix + 1) end
end

local function owningFrame()
    local level = 3
    while true do
        local frame = debug.getinfo(level, "Sl")
        if not frame then return end
        local file = member(frame.source)
        if file then return file, frame.currentline end
        level = level + 1
    end
end

local function note(kind, key, file, line, frame)
    local row = table.concat({kind, key, file, line, frame.kind}, "\t")
    if not counts[row] then rows[#rows + 1], counts[row] = row, 0 end
    counts[row] = counts[row] + 1
end

dofile = function(path)
    local result = originalDofile(path)
    if not path:match("/lua_ui_harness%.lua$") then return result end
    local H = result
    local methods = getmetatable(assert(H.frames[1])).__index
    for _, method in ipairs({"RegisterEvent", "RegisterUnitEvent", "UnregisterEvent", "SetScript", "HookScript"}) do
        local original = assert(methods[method])
        methods[method] = function(frame, key, ...)
            local file, line = owningFrame()
            if file then note(method, key, file, line, frame) end
            return original(frame, key, ...)
        end
    end
    local fire = H.fireEvent
    function H.fireEvent(event, ...)
        for _, frame in ipairs(H.frames) do
            local units = frame.eventUnits and frame.eventUnits[event]
            local handler = frame.scripts.OnEvent
            if handler and frame.events and frame.events[event] and (not units or units[(...)]) then
                local info = debug.getinfo(handler, "S")
                local source = member(info.source)
                if source then note("event-delivered", event, source, info.linedefined, frame) end
            end
        end
        return fire(event, ...)
    end
    return H
end

local replayArgs = {}
for index = 4, #arg do replayArgs[index - 3] = arg[index] end
arg = replayArgs
local passed, failure = xpcall(assert(loadfile(script)), debug.traceback)
local file = assert(io.open(receipt, "w"))
file:write("kind\tkey\tmember\tline\tframe\tcount\n")
table.sort(rows)
for _, row in ipairs(rows) do file:write(row, "\t", counts[row], "\n") end
assert(file:close())
if not passed then error(failure) end
