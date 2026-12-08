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


local observedScripts = {
    OnEvent = true, OnClick = true, OnEnter = true, OnLeave = true, OnMouseDown = true, OnMouseUp = true,
    OnDragStart = true, OnDragStop = true, OnMouseWheel = true, OnVerticalScroll = true, OnValueChanged = true,
    OnShow = true, OnHide = true, OnTextChanged = true, OnEnterPressed = true, OnEscapePressed = true,
    OnEditFocusGained = true, OnEditFocusLost = true, OnKeyDown = true, OnKeyUp = true, OnSizeChanged = true,
    OnUpdate = true,
}

local function observeScript(key, callback)
    if not observedScripts[key] or type(callback) ~= "function" then return callback end
    local info = debug.getinfo(callback, "S")
    local source = member(info.source)
    if not source then return callback end
    return function(frame, ...)
        if key == "OnEvent" then note("event-delivered", (...), source, info.linedefined, frame)
        else note("script-invoked", key, source, info.linedefined, frame) end
        return callback(frame, ...)
    end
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
            if method == "SetScript" or method == "HookScript" then
                return original(frame, key, observeScript(key, (...)))
            end
            return original(frame, key, ...)
        end
    end
    local hostFrames = {registry = {kind = "CallbackRegistry"}, corner = {kind = "CornerWidget"}}
    function H.observeHostCallback(event, handler, delivered, channel)
        local info = debug.getinfo(handler, "S")
        local source = member(info.source)
        if source then
            note(delivered and "host-delivered" or "host-registered", event, source, info.linedefined, hostFrames[channel or "registry"])
        end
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
