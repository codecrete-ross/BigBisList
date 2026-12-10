-- Drive the pinned chat Enter template with the addon's registered slash command.
return function(pinned)
    local source = (pinned or assert(os.getenv("BBL_FOREVER_UI_SOURCE"))) .. "/Interface/AddOns/Blizzard_ChatFrameBase/"
    local xml = assert(io.open(source .. "Mainline/ChatFrameEditBox.xml"))
    local template = xml:read("*a")
    xml:close()
    assert(template:find('mixin="ChatFrameEditBoxMixin"', 1, true))
    assert(template:find('<OnEnterPressed method="OnEnterPressed"/>', 1, true))

    local client = setmetatable({}, {__index = _G})
    local function noop() end
    client._G = client
    client.CreateFromMixins = function(original)
        local mixin = {}
        for key, value in pairs(original) do mixin[key] = value end
        return mixin
    end
    client.strfind, client.strsub, client.strlen, client.strupper = string.find, string.sub, string.len, string.upper
    client.strtrim = function(value) return value:match("^%s*(.-)%s*$") end
    client.securecallfunction = function(callback, ...) return callback(...) end
    client.secureexecuterange = function(values, callback, ...)
        for key, value in pairs(values) do callback(key, value, ...) end
    end
    client.table = {wipe = function(values) for key in pairs(values) do values[key] = nil end end}
    client.ChatFrameConstants = {MaxRememberedWhisperTargets = 0}
    client.AUTOCOMPLETE_LIST = {}
    client.ChatTypeInfo = setmetatable({}, {__index = {SAY = {sticky = 1}}})
    client.AutoCompleteEditBox_SetAutoCompleteSource = noop
    client.AutoCompleteEditBox_OnEnterPressed = noop
    client.EventRegistry = {TriggerEvent = noop}
    client.IsVoiceTranscription = noop
    client.GetCVar = function() return "classic" end

    local private = {}
    local function load(name)
        setfenv(assert(loadfile(source .. "Shared/" .. name .. ".lua")), client)("Blizzard_ChatFrameBase", private)
    end
    load("SlashCommandsRegistry")
    setmetatable(private.SecureCmdList, {__index = {}})
    setmetatable(client.SlashCmdList, {__index = {}})
    for key, value in pairs(SlashCmdList) do client.SlashCmdList[key] = value end
    load("ChatFrameUtil")
    load("ChatFrameEditBox")

    local attributes = {chatType = "SAY", stickyType = "SAY"}
    local box = setmetatable({}, {__index = client.ChatFrameEditBoxMixin})
    box.GetText = function(self) return self.text end
    box.SetText = function(self, value) self.text = value end
    box.GetAttribute = function(_, name) return attributes[name] end
    box.SetAttribute = function(_, name, value) attributes[name] = value end
    box.GetParent = function() return {} end
    box.AddHistoryLine = function(self, value) self.history = value end
    box.Hide = noop
    return function(command)
        box:SetText(command)
        box:OnEnterPressed()
        assert(box.history == command and box:GetText() == "", "Native chat Enter did not dispatch the addon command")
    end
end
