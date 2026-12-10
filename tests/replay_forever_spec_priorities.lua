-- A clean addon load isolates the comparison work caused by the BiS List controls.
local root, mode, pinned, build, testCase = arg[1] or ".", arg[2] or "endgame", arg[3], arg[4] or "71346", arg[5]
local H = dofile("tests/lua_ui_harness.lua")
local menu, options = dofile("tests/lua_dropdown_client.lua")(pinned)
GetBuildInfo = function() return "1.60.1", build, nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN" end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return mode == "leveling" and 36 or 60 end
UnitGUID = function() return "Player-1-Plan28" end

local unreadable = {}
local defense, openedLink = 125
issecretvalue = function(value) return value == unreadable end
UnitDefenseSkill = function() return 300, defense end
SetItemRef = function(link) openedLink = link end
if testCase == "reload-top-three" then
    BigBiSListCharDB = {forever = dofile(assert(arg[6]))}
end
local ui = H.loadForeverPackage(root)
local addon, rating = BigBiSList, BigBiSList.ForeverGearRating
H.usePaladinReferenceTalents("Protection")
H.fireEvent("ADDON_LOADED", "BigBiSList")
H.fireEvent("PLAYER_LOGIN")
addon:SetContentMode(mode)
addon:SetSelection("Paladin", "Protection", "PR", mode == "leveling" and "Gear Guide" or "By Slot")
local window = addon:GetAccountDB().profile.window
window.width, window.height, window.inspectorVisible = 960, 700, false
local counts = {requests = 0, jobs = 0, scores = 0, writes = 0}
local function count(object, name, bucket)
    local original = assert(object[name], name)
    object[name] = function(...)
        counts[bucket] = counts[bucket] + 1
        return original(...)
    end
end
for _, name in ipairs({"GetGuideTargetVerdict", "CompareTooltipItem", "CompareOnce", "GetLiveLevelingSwap"}) do
    count(rating, name, "requests")
end
count(addon.ForeverScoring, "ScoreLoadout", "scores")
count(rating, "SaveAdvice", "writes")
local tag = rating.TagWork
function rating:TagWork(job, owner, ...)
    if owner == "saved comparison" then counts.writes = counts.writes + 1 end
    if owner:find("comparison", 1, true) or owner == "reference row advice" then counts.jobs = counts.jobs + 1 end
    return tag(self, job, owner, ...)
end

local function noComparisons(action)
    assert(counts.requests == 0 and counts.jobs == 0 and counts.scores == 0 and counts.writes == 0,
        ("%s triggered %d comparison requests, %d jobs, %d scores and %d writes")
        :format(action, counts.requests, counts.jobs, counts.scores, counts.writes))
end
local function line()
    local guide = assert(ui.statPriority, "Missing stat priority control")
    assert(guide:IsVisible() and ui.tabBar:IsVisible(), "The priority line must appear above the list")
    local _, _, _, height = H.rect(guide)
    local _, selectorY = H.rect(ui.specDropdown)
    local _, guideY = H.rect(guide)
    local _, tabY, _, tabHeight = H.rect(ui.tabBar)
    assert(selectorY > guideY + height and guideY > tabY + tabHeight, "The priority line overlaps the selectors or tabs")
    return guide.line:GetText()
end
local first
local publish = ui.PublishGuidePage
function ui:PublishGuidePage(page)
    publish(self, page)
    if not first and self.renderModel and (self.renderModel.rowCount or 0) > 0 and self.statPriority then
        noComparisons("first draw")
        first = line()
    end
end
SlashCmdList.BIGBISLIST("")
H.settle()
noComparisons("cold open")
assert(first and first:find("Protection", 1, true), "First visible gear draw lacked the selected spec guidance")
if testCase == "save-top-three" then
    ui.topThreeButton:Click()
    H.settle()
    noComparisons("Saving Top 3")
    local function serialize(value)
        if type(value) == "string" then return ("%q"):format(value) end
        if type(value) ~= "table" then return tostring(value) end
        local fields = {}
        for key, field in pairs(value) do
            fields[#fields + 1] = "[" .. serialize(key) .. "]=" .. serialize(field)
        end
        return "{" .. table.concat(fields, ",") .. "}"
    end
    local char = addon:GetCharacterDB()
    local file = assert(io.open(assert(arg[6]), "w"))
    file:write("return " .. serialize({defaultsVersion = char.defaultsVersion, viewState = char.viewState}))
    assert(file:close())
    return
elseif testCase == "reload-top-three" then
    assert(ui:GetViewState().topThree and ui.topThreeButton:IsVisible(), "Top 3 preference was lost across processes")
    local retained
    ui:VisitListEntries(ui.renderModel, 0, math.huge, function(entry)
        if entry.kind == "section" and entry.title:find("Worn", 1, true) then retained = true end
    end)
    assert(retained, "Restored Top 3 did not draw its worn headings")
    ui.endgameModeButton:Click()
    H.settle()
    assert(not ui:GetViewState().topThree, "The other mode inherited the Top 3 preference")
    noComparisons("Top 3 preference reload")
    print("Plan 28 Top 3 survived a fresh process and stayed specific to its mode")
    return
end
local function selectPurpose(purpose)
    assert(ui.bisPurposeDropdown:IsVisible())
    if not menu:IsVisible() or menu.dropdown ~= ui.bisPurposeDropdown then ui.bisPurposeDropdown.clickCover:Click() end
    local choice = assert(options[purpose], "Purpose missing from the menu")
    choice:Click()
    H.settle()
    noComparisons(purpose)
    return line()
end
local threat = selectPurpose("threat")
assert(threat:find("Threat", 1, true) and threat:find(mode == "leveling" and "Strength" or "Expertise", 1, true))
selectPurpose("__clear")
local survival = selectPurpose("survival")
assert(survival:find("Survivability", 1, true) and survival:find(mode == "leveling" and "Armor" or "440", 1, true))
assert(survival ~= threat and not survival:find("Spell Power", 1, true))
assert(#H.errors == 0, table.concat(H.errors, "\n"))
print("Plan 28 " .. mode .. " priority cold open and purpose changes: 0 requests, 0 jobs, 0 scores, 0 writes")
local function pickOption(control, value)
    if not menu:IsVisible() or menu.dropdown ~= control then control.clickCover:Click() end
    assert(options[value], "Missing menu choice " .. value):Click()
    H.settle()
end

local function setLevel(level)
    local input = ui.levelInput
    assert(input:IsVisible())
    input:SetText(tostring(level))
    input:GetScript("OnEnterPressed")(input)
    H.settle()
end

-- Exercise the source-bound priorities in both modes through the class, spec
-- and level controls. No personal comparison data is installed in this run.
if testCase == "roster" then
    local checked = 0
    for _, class in ipairs(addon:GetClassSpecIndex().classNames) do
        if ui:GetSelection().class ~= class then pickOption(ui.classDropdown, class) end
        for _, entry in ipairs(addon:GetClassSpecIndex().specsByClass[class]) do
            local spec = entry.name
            if ui:GetSelection().spec ~= spec then pickOption(ui.specDropdown, spec) end
            for _, level in ipairs(mode == "leveling" and {5, 15, 30, 52} or {60}) do
                if mode == "leveling" then setLevel(level) end
                local text = line()
                assert(text:find(spec, 1, true), class .. "/" .. spec .. "/" .. level)
                if mode == "leveling" and class == "Shaman" and spec == "Enhancement" then
                    assert(text:find("mana conversions", 1, true), "Canonical Enhancement rule disappeared")
                end
                noComparisons(class .. "/" .. spec .. "/" .. level)
                checked = checked + 1
            end
        end
    end
    assert(checked == (mode == "leveling" and 112 or 28) and #H.errors == 0)
    print("Plan 28 roster", mode, checked)
    return
end

ui.contentScroll:SetVerticalScroll(math.min(140, ui.contentScroll:GetVerticalScrollRange()))
H.settle()
local selected
for _, frame in ipairs(ui.activeRenderFrames) do
    if frame:IsVisible() and frame.boundData and frame:GetScript("OnMouseUp") then selected = frame; break end
end
assert(selected, "Missing visible item row for Spec guide return")
selected:GetScript("OnMouseUp")(selected, "LeftButton")
H.settle()
local position, selectedKey = ui.contentScroll:GetVerticalScroll(), assert(ui.selectedRowKey)
ui.statPriority.button:Click()
H.settle()
noComparisons("Spec guide expansion")
local details = assert(ui.statPriority.details)
assert(details:IsVisible() and details.body:GetText():find("Wowhead", 1, true))
assert(details.links[1] and details.links[1]:IsVisible())
details.links[1]:Click()
assert(openedLink == details.links[1].target.link:match("|H([^|]+)|h") or openedLink == details.links[1].target.link)
if mode == "endgame" then
    assert(details.body:GetText():find("Current 425 Defense", 1, true))
    defense = unreadable
    H.fireEvent("COMBAT_RATING_UPDATE")
    H.settle()
    assert(not details.body:GetText():find("425 Defense", 1, true)
        and details.body:GetText():find("440 Defense", 1, true)
        and details.body:GetText():find("Current unavailable", 1, true))
    defense = 150
    H.fireEvent("SKILL_LINES_CHANGED")
    H.settle()
    assert(details.body:GetText():find("Current 450 Defense", 1, true))
    H.fireEvent("PLAYER_REGEN_DISABLED")
    H.settle()
    H.fireEvent("PLAYER_REGEN_ENABLED")
    H.settle()
end
ui.statPriority.button:Click()
H.settle()
assert(ui.selectedRowKey == selectedKey and math.abs(ui.contentScroll:GetVerticalScroll() - position) < 1)
assert(not details:IsVisible() and not ui.statPriority.watching)
noComparisons("Spec guide return")

if mode == "endgame" then
    pickOption(ui.classDropdown, "Warrior")
    ui.statPriority.button:Click()
    H.settle()
    local reference = ui.statPriority.details.body:GetText()
    assert(reference:find("Wowhead", 1, true) and not reference:find("Current", 1, true))
    ui.statPriority.button:Click()
    H.settle()
    pickOption(ui.classDropdown, "Warlock")
    pickOption(ui.specDropdown, "Demonology")
    ui.statPriority.button:Click()
    H.settle()
    local body = ui.statPriority.details.body:GetText()
    assert(body:find("Felcloth Gloves · Shadow Realistic", 1, true)
        and body:find("Inferno Gloves · Fire Realistic", 1, true), "The published Demonology build split is missing")
    local gloveLinks = {}
    for _, button in ipairs(ui.statPriority.details.links) do
        if button:IsVisible() and button.target.name:find("Gloves", 1, true) then
            button:Click()
            gloveLinks[button.target.name] = openedLink
        end
    end
    assert(gloveLinks["Felcloth Gloves"] == "item:18407" and gloveLinks["Inferno Gloves"] == "item:18408")
    ui.statPriority.button:Click()
    H.settle()
    pickOption(ui.classDropdown, "Paladin")
    if ui:GetSelection().spec ~= "Protection" then pickOption(ui.specDropdown, "Protection") end
end
assert(ui.topThreeButton:IsVisible() and ui:GetViewState().topThree ~= true)
ui.topThreeButton:Click()
H.settle()
noComparisons("Top 3 toggle")
assert(ui:GetViewState().topThree == true)
local function slots()
    local model = assert(ui.renderModel)
    local result = {}
    ui:VisitListEntries(model, 0, math.huge, function(entry)
        if entry.kind == "section" then
            result[entry.sectionKey] = {title = entry.title, entry = entry, picks = {}, seen = {}}
        elseif entry.kind == "row" then
            local slot = assert(result[entry.sectionKey], "Pick lost its slot heading")
            local row = entry.data
            local id = assert(row.stat_identity or row.variant_id or row.item_id)
            assert(not slot.seen[id], "Duplicate pick " .. id)
            slot.seen[id] = true
            slot.picks[#slot.picks + 1] = row
        end
    end)
    return result
end
local top = slots()
local populated
for _, slot in pairs(top) do
    assert(slot.title:find("Worn", 1, true))
    assert(#slot.picks <= 3 and slot.entry.compareSlot)
    if #slot.picks > 0 then populated = true end
end
assert(populated, "Top 3 did not publish any gear")
if mode == "leveling" then
    -- Give the naturally eligible Chest rows a shared packaged rank. The
    -- actual filter, header, tie expansion, and display sort still run.
    local targetPage, placement = rating.GetGuideTargetPage, rating.GetPackedGuideEntry
    function rating:GetGuideTargetPage(data, level, purpose)
        if data and data.slot == "Chest" and purpose == "picks" then purpose = nil end
        return targetPage(self, data, level, purpose)
    end
    function rating:GetPackedGuideEntry(context, slot, ...)
        local entry, indexed = placement(self, context, slot, ...)
        if entry and entry.rank and slot == "Chest" then entry.rank = 1 end
        return entry, indexed
    end
    ui.topThreeButton:Click()
    H.settle()
    ui.topThreeButton:Click()
    H.settle()
    local chest = assert(slots()["leveling:Chest"])
    assert(#chest.picks == 3 and chest.entry.tieCount and chest.entry.tieCount > 0)
    local function toggleTies()
        local section = assert(slots()["leveling:Chest"]).entry
        ui.contentScroll:SetVerticalScroll(section.top)
        H.settle()
        for _, frame in ipairs(ui.activeRenderFrames) do
            if frame:IsVisible() and frame.sectionKey == section.sectionKey and frame.tieButton and frame.tieButton:IsVisible() then
                frame.tieButton:Click()
                H.settle()
                return
            end
        end
        error("Tied picks had no expand control")
    end
    toggleTies()
    local expanded = slots()["leveling:Chest"]
    assert(#expanded.picks == 3 + chest.entry.tieCount and expanded.entry.tiesExpanded)
    pickOption(ui.sortDropdown, "item")
    local alphabetical = slots()["leveling:Chest"].picks
    for index = 2, #alphabetical do
        assert(alphabetical[index - 1].name:lower() <= alphabetical[index].name:lower(), "Expanded ties lost the selected sort")
    end
    toggleTies()
    assert(#slots()["leveling:Chest"].picks == 3)
    rating.GetGuideTargetPage, rating.GetPackedGuideEntry = targetPage, placement
    noComparisons("Top 3 tied cutoff")
end
if mode == "endgame" then
    if not menu:IsVisible() or menu.dropdown ~= ui.specDropdown then ui.specDropdown.clickCover:Click() end
    assert(options.Retribution, "Missing Retribution from spec selector"):Click()
    H.settle()
    noComparisons("Retribution Top 3")
    local libram = assert(slots()["phase:Libram"]).picks
    local shoulder = assert(slots()["phase:Shoulder"]).picks
    local setPick
    for _, row in ipairs(shoulder) do
        if row.name == "Soulforge Spaulders" and row.published_pick and row.published_pick.condition then setPick = row end
    end
    assert(#libram == 3 and libram[1].published_pick and libram[2].published_pick and libram[3].addonAlternative,
        "Retribution's two published librams need one packaged alternative")
    assert(setPick and setPick.published_pick.condition:find("Set", 1, true), "Top 3 lost Soulforge's authored set condition")
    local search = ui.searchBox
    search:SetFocus()
    search:SetText("22093")
    search:GetScript("OnTextChanged")(search, true)
    search:GetScript("OnEnterPressed")(search)
    H.settle()
    local exact
    ui:VisitListEntries(ui.renderModel, 0, math.huge, function(entry)
        if entry.data and entry.data.item_id == 22093 then exact = true end
    end)
    assert(exact, "Top 3 hid the exact legacy Soulforge item from search")
    search.clearButton:Click()
    H.settle()
    assert(#slots()["phase:Libram"].picks == 3, "Top 3 preference was lost when clearing search")
end
assert(#H.errors == 0, table.concat(H.errors, "\n"))
print("Plan 28 " .. mode .. " Top 3 control drew distinct picks, worn headings and Compare with zero comparisons")
if mode == "endgame" then
    ui.groupDropdown.clickCover:Click()
    assert(options.dungeons, "Dungeons missing from Pre-Raid view selector"):Click()
    H.settle()
    noComparisons("Dungeons summary")
    local summaries, first = 0, nil
    local last
    ui:VisitListEntries(ui.renderModel, 0, math.huge, function(entry)
        local dungeon = entry.dungeon
        if dungeon then
            local count = 0
            for _ in pairs(dungeon.slots) do count = count + 1 end
            assert(count == dungeon.count, "Dungeon counted a slot more than once")
            if last then
                assert(last.count > count or last.count == count
                    and (last.best < dungeon.best or last.best == dungeon.best and last.name < dungeon.name), "Dungeon order")
            end
            last, summaries = dungeon, summaries + 1
            if not first and dungeon.count > 0 then first = entry end
        end
    end)
    assert(summaries > 0 and first, "No known dungeon upgrades from an empty loadout")
    local function activate(entry)
        ui.contentScroll:SetVerticalScroll(entry.top)
        H.settle()
        for _, button in ipairs(ui.activeRenderFrames) do
            local bound = button.__bigBisBoundRenderEntry
            if button:IsVisible() and bound and (bound == entry or bound.title == entry.title) then
                button:Click()
                H.settle()
                return
            end
        end
        error("Dungeon control missing: " .. entry.title)
    end
    local dungeon = first.dungeon.name
    activate(first)
    assert(ui:GetDungeonFocus() == dungeon and ui.renderModel.rowCount > 0)
    noComparisons("Dungeons detail")
    activate((ui.renderModel.sourceModel or ui.renderModel).entries[1])
    assert(not ui:GetDungeonFocus())
    noComparisons("Dungeons Back")
    print("Plan 28 Pre-Raid Dungeons", summaries, dungeon)
end
if mode == "endgame" then
    -- Return from a dungeon detail using the real Back control and verify that a
    -- physically banked copy changes a single-slot recommendation even with the
    -- display filtered to missing items.
    local function findDungeonItem()
        local item
        ui:VisitListEntries(ui.renderModel, 0, math.huge, function(entry)
            for _, target in ipairs(entry.dungeon and entry.dungeon.routes or {}) do
                if target.status == "better" and target.row.slot == "Chest" then item = target.row; return false end
            end
        end)
        return item
    end
    assert(ui:IsDungeonView(), "The summary must remain selected after Back")
    local item = findDungeonItem()
    if not item then
        pickOption(ui.groupDropdown, "slot")
        pickOption(ui.specDropdown, "Retribution")
        pickOption(ui.groupDropdown, "dungeons")
        item = assert(findDungeonItem(), "No eligible Chest target for the bank fixture")
    end
    Enum = Enum or {}
    Enum.BankType = Enum.BankType or {Character = 0}
    C_Bank = {FetchPurchasedBankTabIDs = function() return {20} end}
    local bankId, bankLink = item.item_id, item.item_link or ("item:" .. item.item_id)
    C_Container = {
        GetContainerNumSlots = function(bag) return bag == 20 and (bankId and 1 or 0) or 0 end,
        GetContainerItemID = function(bag, slot) if bag == 20 and slot == 1 then return bankId end end,
        GetContainerItemLink = function(bag, slot) if bag == 20 and slot == 1 then return bankLink end end,
    }
    ui.filterToggleButton:Click()
    H.settle()
    pickOption(ui.ownedDropdown, "missing")
    ui.filterToggleButton:Click()
    H.settle()
    H.fireEvent("BANKFRAME_OPENED")
    H.settle()
    local stored
    for _, copy in ipairs(ui.currentOwned.gearCopies or {}) do
        if copy.state == "bank" and copy.item_id == bankId then stored = true end
    end
    assert(stored, "Dungeon ownership fixture did not verify the bank copy")
    local remained
    ui:VisitListEntries(ui.renderModel, 0, math.huge, function(entry)
        for _, result in ipairs(entry.dungeon and entry.dungeon.routes or {}) do
            if result.row.item_id == bankId and result.status == "better" then remained = true end
        end
    end)
    assert(not remained, "Owned equal-ranked chest was still counted")
    ui.filterToggleButton:Click()
    H.settle()
    assert(ui.clearFiltersButton:IsVisible())
    ui.clearFiltersButton:Click()
    H.settle()
    ui:VisitListEntries(ui.renderModel, 0, math.huge, function(entry)
        for _, result in ipairs(entry.dungeon and entry.dungeon.routes or {}) do
            assert(result.row.item_id ~= bankId or result.status ~= "better", "Bank rank was ignored after filter clear")
        end
    end)
    H.fireEvent("BANKFRAME_CLOSED")
    H.settle()
    noComparisons("Dungeon bank update")

    local function trinketStatus(id)
        local found
        ui:VisitListEntries(ui.renderModel, 0, math.huge, function(entry)
            for _, result in ipairs(entry.dungeon and entry.dungeon.routes or {}) do
                if result.row.item_id == id then found = result.status; return false end
            end
        end)
        return found
    end
    local heart = 22321 -- Heart of Wyrmthalak
    assert(trinketStatus(heart) == "better")
    H.equipped[13] = heart
    H.fireEvent("PLAYER_EQUIPMENT_CHANGED", 13, true)
    H.settle()
    assert(trinketStatus(heart) ~= "better", "A unique-equipped trinket was counted in the other position")
    H.equipped[13], H.equipped[14] = 11810, 18815
    H.fireEvent("PLAYER_EQUIPMENT_CHANGED", 13, true)
    H.fireEvent("PLAYER_EQUIPMENT_CHANGED", 14, true)
    H.settle()
    assert(trinketStatus(heart) == "unconfirmed", "Two unranked worn trinkets were treated as weaker")
    H.equipped[14] = nil
    H.fireEvent("PLAYER_EQUIPMENT_CHANGED", 14, false)
    H.settle()
    assert(trinketStatus(heart) == "better", "The empty trinket position was ignored")
    noComparisons("Dungeon paired ownership")
end

if testCase == "idle" then
    ui.statPriority.button:Click()
    H.settle()
    noComparisons("Idle fixture setup")
    local stats = ui:GetPerformanceStats()
    local keys = {"workSlices", "executedRefreshes", "layoutPasses", "ownershipBuilds", "itemLoadRequests"}
    local before = {}
    for _, key in ipairs(keys) do before[key] = stats[key] end
    for _ = 1, 36000 do
        H.now = H.now + 1 / 60
        H.tick()
    end
    for _, key in ipairs(keys) do assert(stats[key] == before[key], "Recurring work while settled: " .. key) end
    noComparisons("Ten settled minutes")
    print("Plan 28 " .. mode .. " settled 600 seconds at 60 FPS with zero recurring work")
end
