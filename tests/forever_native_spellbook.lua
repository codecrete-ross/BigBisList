return function(pin, build)
    local function read(path)
        local file = assert(io.open(path, "r"))
        local text = file:read("*a"):gsub("\r\n", "\n")
        file:close()
        return text
    end
    assert(read(pin .. "/version.txt"):match("^[^\n]+") == "1.60.1." .. build)
    local root = pin .. "/Interface/AddOns/"
    local module = root .. "Blizzard_PlayerSpells/"
    local bookPath = "SpellBook/Blizzard_SpellBookFrame"
    local common, camelot = read(module .. bookPath .. ".lua"), read(module .. "Camelot/" .. bookPath .. ".lua")
    local xml = read(module .. bookPath .. ".xml")
    assert(xml:find('mixin="SpellBookFrameMixin"', 1, true) and xml:find('<OnShow method="OnShow"/>', 1, true)
        and xml:find('<OnHide method="OnHide"/>', 1, true) and xml:find('<OnEvent method="OnEvent"/>', 1, true))
    local layout = read(module .. "Camelot/Blizzard_PlayerSpellsFrame.xml")
    assert(layout:find('parentKey="SpellBookFrame" inherits="SpellBookFrameTemplate"', 1, true))
    local toc = read(module .. "Blizzard_PlayerSpells.toc")
    assert(toc:find(bookPath .. '.lua\n', 1, true) and toc:match('%[Game%]/' .. bookPath:gsub("%.", "%%.")
        .. '%.lua%s+%[AllowLoadGameType camelot%]'))

    local info, nodeRead, nodeFields, rankFields
    local api = {APIDocumentation = {AddDocumentationTable = function(_, doc)
        for _, event in ipairs(doc.Events or {}) do
            if event.LiteralName == "SPELLS_CHANGED" then info = event end
        end
        for _, fn in ipairs(doc.Functions or {}) do
            if fn.Name == "GetNodeInfo" then nodeRead = fn end
        end
        for _, entry in ipairs(doc.Tables or {}) do
            if entry.Name == "TraitNodeInfo" then nodeFields = entry.Fields end
            if entry.Name == "TraitEntryRankInfo" then rankFields = entry.Fields end
        end
    end}}
    setfenv(assert(loadfile(root .. "Blizzard_APIDocumentationGenerated/SpellBookDocumentation.lua")), api)()
    setfenv(assert(loadfile(root .. "Blizzard_APIDocumentationGenerated/SharedTraitsDocumentation.lua")), api)()
    assert(info and info.UniqueEvent and not info.Payload, "The native book event contract changed")
    local function field(fields, name, kind)
        for _, value in ipairs(fields or {}) do if value.Name == name and value.Type == kind then return value end end
    end
    assert(nodeRead and nodeRead.MayReturnNothing and field(nodeRead.Arguments, "nodeID", "number")
        and field(nodeRead.Returns, "nodeInfo", "TraitNodeInfo")
        and field(nodeFields, "activeEntry", "TraitEntryRankInfo").Nilable and field(rankFields, "rank", "number"))

    local function noop() end
    local function eachEvent(method)
        return function(frame, events, unit)
            for _, event in ipairs(events) do frame[method](frame, event, unit) end
        end
    end
    local parent, native = CreateFrame("Frame", nil, UIParent), {updates = 0}
    parent:Hide()
    local book = CreateFrame("Frame", nil, parent)
    book:Hide()
    local env = setmetatable({PlayerSpellsFrame = parent, SpellBookFrameMixin = {},
        EventRegistry = {TriggerEvent = noop}, InClickBindingMode = function() return false end,
        SpellBookFrameTutorialsMixin = {OnShow = noop, OnHide = noop},
        FrameUtil = {RegisterFrameForEvents = eachEvent("RegisterEvent"), RegisterFrameForUnitEvents = eachEvent("RegisterUnitEvent"),
            UnregisterFrameForEvents = eachEvent("UnregisterEvent")}}, {__index = _G})
    local function method(source, name)
        return assert(source:match("(function SpellBookFrameMixin:" .. name .. "%b()[^\n]*\n.-\nend)\n"), name)
    end
    local chunks = {}
    for _, name in ipairs({"SpellBookInWorldEvents", "SpellBookWhileVisibleEvents", "SpellBookWhileVisibleUnitEvents"}) do
        chunks[#chunks + 1] = assert(common:match("(local " .. name .. " = %b{};)"))
    end
    for _, name in ipairs({"OnShowBase", "OnHide", "OnEvent", "MarkSpellDataDirty"}) do
        chunks[#chunks + 1] = method(common, name)
    end
    chunks[#chunks + 1] = method(camelot, "OnShow")
    chunks[#chunks + 1] = method(camelot, "HandleSpellsChanged")
    setfenv(assert(loadstring(table.concat(chunks, "\n"), "Pinned Camelot SpellBook lifecycle")), env)()
    for key, value in pairs(env.SpellBookFrameMixin) do book[key] = value end
    book.UpdateAttic, book.ApplyInputModeSizing = noop, noop
    book.UpdateAllSpellData = function(self)
        if self.spellDataDirty then native.updates = native.updates + 1 end
        self.spellDataDirty = nil
    end
    book.GetTab = function() return 1 end
    book.BookCornerFlipbook = {Hide = noop}
    book:SetScript("OnShow", book.OnShow)
    book:SetScript("OnHide", book.OnHide)
    book:SetScript("OnEvent", book.OnEvent)

    parent.SpellBookFrame, parent.UpdateSize = book, noop
    parent.IsInspecting = function() return false end
    parent.TrySetTab = function(self, tab) self.selected = tab; return true end
    parent.IsFrameTabActive = function(self, tab) return self.selected == tab end
    env.ShowUIPanel = function(frame) assert(frame == parent); frame:Show(); book:Show() end
    env.HideUIPanel = function(frame) assert(frame == parent); book:Hide(); frame:Hide() end
    setfenv(assert(loadfile(root .. "Blizzard_FrameXMLUtil/Mainline/PlayerSpellsUtil.lua")), env)()
    local bindings = read(root .. "Blizzard_FrameXML/Bindings_Camelot.xml")
    local entry = assert(bindings:match('<Binding name="TOGGLESPELLBOOK"[^>]*>(.-)</Binding>'))
    native.toggle = setfenv(assert(loadstring(entry, "Pinned TOGGLESPELLBOOK binding")), env)
    native.frame, native.parent = book, parent
    return native
end
