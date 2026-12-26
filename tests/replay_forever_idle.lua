-- Replay the installed storage host and count addon work between input events.
-- Optional private inputs are SavedVariables captured from the same client.
local suite = os.getenv("BBL_REPLAY_SUITE") or "tests"
local H = dofile(suite .. "/lua_ui_harness.lua")
local hostAddons = assert(os.getenv("BBL_HOST_ADDONS"), "Supply the paired Baganator and Syndicator AddOns")
local baseline = arg[1] == "baseline"
local function optional(value) if value ~= "-" then return value end end
local private, reload, save = optional(arg[2]), optional(arg[3]), optional(arg[4])
local fps = tonumber(arg[5])
local duration = tonumber(arg[6]) or 600
local hoverHost = os.getenv("BBL_HOVER_HOST")
local hoverCache = os.getenv("BBL_HOVER_CACHE") or "cold"
local native = (hoverHost or os.getenv("BBL_NATIVE_REPLAY") == "1")
    and dofile(suite .. "/forever_native_tooltip.lua")(H)
local clock = os.clock
debugprofilestop = function() return clock() * 1000 end
GetTimePreciseSec = function() return H.now end
GetCursorPosition = function() return H.pointerX or 0, H.pointerY or 0 end
IsMouseButtonDown = function() return H.mouseDown == true end
local clientBuild = os.getenv("BBL_REPLAY_BUILD") or "71139"
GetBuildInfo = function() return "1.60.1", clientBuild, nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN" end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 60 end
NUM_TOTAL_BAG_FRAMES = 5

local function saved(name, override)
    local read = dofile(suite .. "/forever_saved_literals.lua")
    return read(override or private .. "/" .. name)
end

local fixture = dofile(suite .. "/fixtures/forever_ret59_gear.lua")
local equipment, bags, hostConfig = {}, {}
if private then
    BigBiSListDB = saved("0-BigBiSList.lua", os.getenv("BBL_CAPTURE_ACCOUNT")).BigBiSListDB
    BigBiSListCharDB = saved("4-BigBiSList.lua", os.getenv("BBL_CAPTURE_CHARACTER")).BigBiSListCharDB
    local hostProfiles = saved("6-Baganator.lua").BAGANATOR_CONFIG.Profiles
    local profileName = saved("9-Baganator.lua").BAGANATOR_CURRENT_PROFILE or "DEFAULT"
    hostConfig = assert(hostProfiles[profileName], "The saved Baganator profile is unavailable")
    local player
    for _, group in pairs(saved("7-Syndicator.lua", os.getenv("BBL_CAPTURE_SYNDICATOR")).SYNDICATOR_DATA) do
        for _, row in pairs(type(group) == "table" and group or {}) do
            local details = type(row) == "table" and row.details
            if details and details.className == "PALADIN" and details.faction == "Alliance"
                and details.race == "Human" and row.equipped and row.bags then
                assert(not player, "More than one saved inventory matches the replay character")
                player = row
            end
        end
    end
    player = assert(player, "No saved inventory matches the replay character")
    local function item(row)
        if row and row.itemID and row.itemLink then
            return {id = row.itemID, link = row.itemLink, count = row.itemCount or 1, quality = row.quality, isBound = row.isBound}
        end
    end
    -- Syndicator stores equipment at the client inventory slot plus one.
    for slot, row in pairs(player.equipped) do equipment[slot - 1] = item(row) end
    for index, rows in ipairs(player.bags) do
        -- Syndicator records backpack, four worn bags, reagents, then keyring.
        if index <= 6 then
            local bag = {size = #rows}
            for slot, row in ipairs(rows) do bag[slot] = item(row) end
            bags[index - 1] = bag
        end
    end
else
    equipment = fixture.equipment
    for bag, contents in pairs(fixture.bags) do bags[bag] = contents; contents.size = #contents end
end
if os.getenv("BBL_HOVER_CONTROL") == "equipment-manager" then
    -- Keep both loadouts in inventory. Use the same six bag positions in both directions.
    local bag = assert(bags[0])
    local target = {[1]=226976, [3]=226969, [5]=226973, [6]=226971, [7]=226972, [8]=226974}
    for index, slot in ipairs({1,3,5,6,7,8}) do
        assert(equipment[slot] and equipment[slot].id ~= target[slot])
        bag[index] = {id=target[slot], link="item:"..target[slot], count=1, quality=3}
    end
end
if os.getenv("BBL_HOVER_CONDITIONED_PICK") == "1" then
    assert(bags[0] and bags[0][13] and bags[0][13].id == 2901)
    bags[0][13] = nil
end

if not private and (os.getenv("BBL_HOVER_FIRST_SAVED") or os.getenv("BBL_HOVER_CONTROL") == "badge-stability") then
    local bracers = fixture.bags[1][7]
    equipment = {[9] = {id = 16791, link = "item:16791"}}
    bags = {[0] = {size = 2, [1] = bracers, [2] = {id = 22334, link = "item:22334"}}}
end

local originalGUID = BigBiSListCharDB and BigBiSListCharDB.forever.guideComparisons.generation:match("Player%-%d+%-%x+")
UnitGUID = function(unit) if unit == "player" then return originalGUID or "Player-1-Plan21" end end
if reload then
    local values = dofile(reload)
    BigBiSListCharDB, BigBiSListDB = values.character, values.account
elseif BigBiSListCharDB then
    BigBiSListCharDB.forever.guideComparisons = nil
end

local archive = os.getenv("BBL_FOREVER_EXACT_HOST_PACKAGE")
local loading = clock()
local ui = archive and H.loadForeverPackage(archive) or H.load("forever", true)
local loadMs = (clock() - loading) * 1000
if archive then BigBiSList:EnsureDatabase() end
local addon = BigBiSList
local rating, highlights, observer = addon.ForeverGearRating, addon.AcquisitionHighlights, addon.BadgeDiagnostics
local savedViewHits, readPage = 0, rating.GetSavedPreparedPage
function rating:GetSavedPreparedPage(...)
    local page, inputs, record = readPage(self, ...)
    if page then savedViewHits = savedViewHits + 1 end
    return page, inputs, record
end
local control = os.getenv("BBL_HOVER_CONTROL")
if control == "band-workflow" or control == "adaptive-band" then
    -- These are captured histories prepared with packaged alternatives.
    addon:GetCharacterDB().recommendationSources = {PR="combined"}
end
if control == "band-workflow" or control == "band-relevant" or control == "storage-settings"
    or control == "adaptive-band" or control == "band-redraw-reentrant"
    or control == "band-pending-bag-event" or control == "band-pending-data" or control == "band-native-pending-data"
    or control == "stale-callback" then
    H.usePaladinReferenceTalents("Protection")
else
    addon.DetectPlayerSpec = function() return "Retribution" end
end
if not private then
    local chosen = addon:GetCharacterDB().selection
    chosen.class, chosen.spec, chosen.phase, chosen.tab, chosen.mode = "Paladin", "Retribution", "PR", "By Slot", "endgame"
end
local slotIDs = {Head=1, Neck=2, Shoulder=3, Chest=5, Waist=6, Legs=7, Feet=8, Wrist=9,
    Hands=10, Finger0=11, Finger1=12, Trinket0=13, Trinket1=14, Back=15, MainHand=16, OffHand=17, Ranged=18}
GetInventorySlotInfo = function(name) return slotIDs[(name:gsub("Slot$", ""))] end
GetInventoryItemID = function(_, slot) return equipment[slot] and equipment[slot].id end
GetInventoryItemLink = function(_, slot) return equipment[slot] and equipment[slot].link end

local cold, callbacks = {}, {}
local locations = {Head="HEAD", Neck="NECK", Shoulder="SHOULDER", Back="CLOAK", Chest="CHEST",
    Waist="WAIST", Legs="LEGS", Feet="FEET", Wrist="WRIST", Hands="HAND", Ring="FINGER", Trinket="TRINKET",
    ["One Hand"]="WEAPON", ["Main Hand"]="WEAPONMAINHAND", ["Off Hand"]="SHIELD", ["Two Hand"]="2HWEAPON", Ranged="RANGED"}
local catalog = rating:GetCatalog(BigBiSListData.stat_rank)
local relevantRing
if control == "band-relevant" then
    assert(equipment[12] and equipment[12].id == 20505, "The captured Finger1 must hold Chivalrous Signet")
    relevantRing = 20505
    local ring = assert(catalog.items[tostring(relevantRing)])
    assert(ring.slot == "Ring")
    -- Hold the exact equipped ring's native stats at the client boundary.
    -- Keep its published facts and exact worn link for when the client responds.
    ring.stats_unavailable = true
    cold[relevantRing] = true
end
local function facts(link)
    local id = tonumber(link) or tonumber(tostring(link):match("item:(%d+)"))
    local identity = type(link) == "string" and rating:NormalizeLink(id, link) or tostring(id)
    return catalog.items[identity] or catalog.items[tostring(id)], id
end
C_Item = C_Item or {}
C_Item.IsItemDataCachedByID = function(id) return not cold[id] end
C_Item.GetItemInfo = function(link)
    local entry, id = facts(link)
    if not id or cold[id] then return end
    return entry and entry.name or ("Item " .. id), type(link) == "string" and link or "item:" .. id, 3,
        60, entry and entry.level or 1, "Armor", "", 1,
        entry and locations[entry.slot] and "INVTYPE_" .. locations[entry.slot] or "", 136243, 100
end
C_Item.GetItemInfoInstant = function(link)
    local entry, id = facts(link)
    return id, "Armor", "", entry and locations[entry.slot] and "INVTYPE_" .. locations[entry.slot] or "",
        136243, entry and entry.weapon_subtype and 2 or 4, 0
end
C_Item.GetItemStats = function(link)
    local entry, id = facts(link)
    if cold[id] then return end
    local keys = {strength="STRENGTH", agility="AGILITY", stamina="STAMINA", intellect="INTELLECT", spirit="SPIRIT",
        armor="ARMOR", spell_power="SPELL_POWER", attack_power="ATTACK_POWER"}
    local stats = {}
    for stat, value in pairs(entry and entry.stats or {}) do
        if keys[stat] then stats["ITEM_MOD_" .. keys[stat] .. "_SHORT"] = value end
    end
    return stats
end
GetItemInfo, GetItemInfoInstant, GetItemStats = C_Item.GetItemInfo, C_Item.GetItemInfoInstant, C_Item.GetItemStats
local function loadItem(id, done)
    if cold[id] then
        callbacks[id] = callbacks[id] or {}
        callbacks[id][#callbacks[id] + 1] = done
    else C_Timer.After(0, done) end
end
Item = {CreateFromItemID = function(_, id)
    return {ContinueOnItemLoad = function(_, done) loadItem(id, done) end}
end}

local totals, names = {}, {}
for _, key in ipairs({"frames","timers","resumes","scans","checks","reads","scores","redraws","recorder","widgets"}) do
    totals[key], names[#names + 1] = 0, key
end
local addonFile = {UI=true, ForeverBrowse=true, ForeverGuide=true, ForeverGearRating=true, AcquisitionHighlights=true,
    Tooltip=true, BadgeDiagnostics=true, Widgets=true, ComparisonUI=true, DetailsSources=true, Core=true}
local callbackMs = 0
H.onWork = function(kind, work)
    local source = debug.getinfo(work, "S").source:gsub("^@", "")
    local addonWork = archive and source:sub(1, #archive + 1) == archive .. "/"
        or not archive and addonFile[source:match("([^/]+)%.lua$")]
    if addonWork then
        totals[kind] = totals[kind] + 1
        local started = clock()
        return function() callbackMs = callbackMs + (clock() - started) * 1000 end
    end
end
local function count(object, method, key, get)
    local original = assert(object[method], method)
    object[method] = function(...)
        totals[key] = totals[key] + (get and get() or 1)
        return original(...)
    end
end
count(ui, "OwnedLocationsMatch", "checks")
count(ui, "BuildOwnedItems", "scans")
local scorePaths = os.getenv("BBL_SCORE_PATHS") and {}
count(addon.ForeverScoring, "ScoreLoadout", "scores", scorePaths and function()
    local stack = {}
    for depth=3,12 do
        local frame = debug.getinfo(depth,"Sl")
        if not frame then break end
        if frame.currentline > 0 then
            stack[#stack+1] = (frame.source:match("([^/]+)%.lua$") or "?") .. "/" .. frame.currentline
        end
    end
    local key = table.concat(stack, " ")
    scorePaths[key] = (scorePaths[key] or 0) + 1
    return 1
end)
local function reportScores(label)
    if not scorePaths then return end
    for path, count in pairs(scorePaths) do print("score-path",label,count,path) end
    scorePaths = {}
end
count(observer, "RecordFrameCost", "recorder")
totals.pages, names[#names + 1] = 0, "pages"
count(rating, "QueuePreparedPage", "pages")
local dispatch = rating.DispatchWork
function rating:DispatchWork(elapsed)
    local before = ui:GetPerformanceStats().workSlices or 0
    dispatch(self, elapsed)
    totals.resumes = totals.resumes + (ui:GetPerformanceStats().workSlices or 0) - before
end
local completed, enqueue = {}, rating.QueueWork
function rating:QueueWork(priority, build, current, ready, first, finished)
    local caller = debug.getinfo(2, "Sl")
    local callsite = (caller.short_src:match("([^/]+)$") or caller.short_src) .. ":" .. caller.currentline
    return enqueue(self, priority, build, current, ready, first, function(job)
        local key = job.owner or callsite
        local record = completed[key] or {count = 0, cpu = 0, slices = 0, progress = 0, peak = 0, cancelled = 0}
        completed[key] = record
        record.count, record.cpu = record.count + 1, record.cpu + (job.cpuMs or 0)
        record.slices, record.progress = record.slices + (job.slices or 0), record.progress + (job.progress or 0)
        record.peak = math.max(record.peak, job.maxSliceMs or 0)
        if job.cancelled then record.cancelled = record.cancelled + 1 end
        if finished then finished(job) end
    end)
end
local function workSnapshot()
    local values = {}
    for key, row in pairs(completed) do
        values[key] = {count = row.count, cpu = row.cpu, slices = row.slices, progress = row.progress, cancelled = row.cancelled}
        row.peak = 0
    end
    return values
end
local function printWork(label, prior)
    local lines = {}
    for key, row in pairs(completed) do
        local old = prior[key] or {count = 0, cpu = 0, slices = 0, progress = 0, cancelled = 0}
        if row.count > old.count then
            lines[#lines + 1] = ("%s %s jobs=%d slices=%d cpu_ms=%.3f progress=%d peak_slice_ms=%.3f cancelled=%d"):format(label, key,
                row.count - old.count, row.slices - old.slices, row.cpu - old.cpu, row.progress - old.progress,
                row.peak, row.cancelled - old.cancelled)
        end
    end
    table.sort(lines)
    for _, line in ipairs(lines) do print(line) end
end
local function tally()
    local copy = {}
    for key, value in pairs(totals) do copy[key] = value end
    copy.probes = observer.probes or 0
    return copy
end
local function printDelta(label, before, frames, cpu)
    local parts, after = {label}, tally()
    for _, key in ipairs(names) do parts[#parts + 1] = key .. "=" .. (after[key] - before[key]) end
    parts[#parts + 1] = "probes=" .. (after.probes - before.probes)
    if cpu then parts[#parts + 1] = ("addon_callback_cpu_ms_per_frame=%.6f"):format(cpu / frames) end
    print(table.concat(parts, " "))
    return after
end
local function tick(rate, before)
    H.now = H.now + 1 / rate
    if before then before() end
    H.tick()
    if #H.errors > 0 then
        for _, job in ipairs(rating.recentWork or {}) do
            if job.state == "failed" then
                print(("failed-work %s slices=%s progress=%s reason=%s"):format(
                    job.kind or "unknown", job.slices, job.progress, job.reason or "unknown"))
            end
        end
    end
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
end
local function drain(rate, observe)
    for _ = 1, 30000 do
        tick(rate or 60)
        if observe then observe() end
        local work, timers = rating.workScheduled, #H.timers
        if not work and timers == 0 and not observer.scheduled then return end
    end
    error("Work did not settle")
end
local function idle(label, seconds, rate)
    local start, before = callbackMs, tally()
    local lastWork = ui:GetPerformanceStats().timingFrame
    local frames = seconds * rate
    for _ = 1, frames do tick(rate) end
    local after = printDelta(label .. "/" .. rate .. "fps", before, frames, callbackMs - start)
    if not baseline then
        for key, prior in pairs(before) do assert(after[key] == prior, label .. " performed idle " .. key) end
        assert(ui:GetPerformanceStats().timingFrame == lastWork, label .. " recorded addon CPU on a settled frame")
    end
end

local function completeItem(id)
    local waiting = callbacks[id] or {}
    cold[id], callbacks[id] = nil, nil
    H.fireEvent("ITEM_DATA_LOAD_RESULT", id, true)
    for _, done in ipairs(waiting) do C_Timer.After(0, done) end
    return #waiting
end

local function saveSession(path)
    local function lua(value)
        local kind = type(value)
        if kind == "string" then return ("%q"):format(value) end
        if kind == "number" or kind == "boolean" then return tostring(value) end
        if kind ~= "table" then return "nil" end
        local parts = {"{"}
        for key, field in pairs(value) do parts[#parts + 1] = "[" .. lua(key) .. "]=" .. lua(field) .. "," end
        parts[#parts + 1] = "}"
        return table.concat(parts)
    end
    local out = assert(io.open(path, "w"))
    out:write("return ", lua({character = BigBiSListCharDB, account = BigBiSListDB}), "\n")
    out:close()
end

dofile(suite .. "/replay_forever_category.lua")(H, highlights, ui, hostAddons, {
    exactButtons = native ~= nil and native ~= false,
    before = function(scene)
        scene.panel:Hide()
        scene.host.Utilities.LoadItemData = loadItem
        for _, key in ipairs({"icon_top_left_corner_array", "icon_top_right_corner_array",
            "icon_bottom_left_corner_array", "icon_bottom_right_corner_array", "icon_text_font_size"}) do
            if hostConfig and hostConfig[key] ~= nil then scene.settings[key] = hostConfig[key] end
            if os.getenv("BBL_REPLAY_NO_BADGE_CORNER") == "1" and type(scene.settings[key]) == "table" then
                local enabled = {}
                for _, plugin in ipairs(scene.settings[key]) do
                    if plugin ~= "big_bis_list" then enabled[#enabled + 1] = plugin end
                end
                scene.settings[key] = enabled
            end
        end
        if hostConfig and hostConfig.category_item_grouping ~= nil then
            scene.settings.CATEGORY_ITEM_GROUPING = hostConfig.category_item_grouping
            scene.panel.isGrouping = hostConfig.category_item_grouping
        end
        for bag = 0, 6 do
            if bags[bag] and bag ~= 0 then scene.bagIDs[#scene.bagIDs + 1] = bag end
        end
        for i = #scene.cache, 1, -1 do scene.cache[i] = nil end
        scene.sync = function()
            scene.slots = {}
            for i = #scene.cache, 1, -1 do scene.cache[i] = nil end
            for bag = 0, 6 do
                for slot = 1, bags[bag] and bags[bag].size or 0 do
                    local item = bags[bag][slot]
                    if item then
                        local entry = {key = bag .. ":" .. slot, keyLink = item.link, bagID = bag, slotID = slot,
                            itemID = item.id, itemLink = item.link, itemCount = item.count or 1,
                            quality = item.quality, isBound = item.isBound, iconTexture = 136243}
                        scene.cache[#scene.cache + 1], scene.slots[entry.key] = entry, entry
                    end
                end
            end
        end
        scene.sync()
        function scene:EquipFromBackpack(slot, index)
            local bag = bags[0]
            equipment[slot], bag[index] = assert(bag[index]), assert(equipment[slot])
            self.sync()
        end
        function scene:ReplaceSlot(location, replacement)
            bags[location.bagID][location.slotID] = {id = replacement.itemID, link = replacement.itemLink,
                count = replacement.itemCount, quality = replacement.quality, isBound = replacement.isBound}
            self.sync()
            return self.slots[location.key]
        end
        function scene:MoveSlot(location, destination)
            local bag = assert(bags[location.bagID])
            assert(bag[location.slotID] and not bag[destination])
            bag[location.slotID], bag[destination] = nil, bag[location.slotID]
            self.sync()
            return self.slots[location.bagID .. ":" .. destination]
        end
        C_Container.GetContainerNumSlots = function(bag) return bags[bag] and bags[bag].size or 0 end
        C_Container.GetContainerItemID = function(bag, slot)
            totals.reads = totals.reads + 1
            return bags[bag] and bags[bag][slot] and bags[bag][slot].id
        end
        C_Container.GetContainerItemLink = function(bag, slot)
            totals.reads = totals.reads + 1
            local item = bags[bag] and bags[bag][slot]
            return item and not cold[item.id] and item.link or nil
        end
        C_Container.GetContainerItemInfo = function(bag, slot)
            totals.reads = totals.reads + 1
            local item = bags[bag] and bags[bag][slot]
            return item and {itemID = item.id, hyperlink = not cold[item.id] and item.link or nil,
                stackCount = item.count or 1, isLocked = false}
        end
        if native then
            native:Configure(function(bag, slot) return scene.slots[bag .. ":" .. slot] end,
                function(link) return C_Item.GetItemInfo(link) or link end)
        end
        count(Baganator.API, "RequestItemButtonsRefresh", "redraws")
    end,
    run = function(scene)
        local plugin = assert(scene.host.API.IconCornerPlugins.big_bis_list)
        local update = plugin.onUpdate
        plugin.onUpdate = function(...)
            totals.widgets = totals.widgets + 1
            local started = clock()
            local result = update(...)
            callbackMs = callbackMs + (clock() - started) * 1000
            return result
        end
        scene.host.ItemButtonUtil.UpdateSettings()
        if archive then H.fireEvent("ADDON_LOADED", "BigBiSList")
        else
            addon:InitUIEvents()
            addon:RefreshTooltipPlayerContext()
        end
        local function enterWorld()
            H.fireEvent("PLAYER_LOGIN")
            if archive then H.fireEvent("PLAYER_ENTERING_WORLD", reload == nil, reload ~= nil) end
        end
        if hoverHost then
            local function invalidateEquipment()
                equipment[11] = nil
                H.fireEvent("PLAYER_EQUIPMENT_CHANGED", 11)
            end
            return dofile(suite .. "/replay_forever_hover.lua")({loadMs = loadMs, harness = H, scene = scene, host = hoverHost,
                cache = hoverCache, fps = fps or 60, baseline = baseline, tick = tick, drain = drain, count = count,
                read = tally, cpu = function() return callbackMs end, work = workSnapshot, printWork = printWork,
                native = native, idle = idle, reportScores = reportScores, duration = duration, invalidate = invalidateEquipment,
                saveSession = saveSession, reload = reload, enterWorld = enterWorld,
                relevantRing = relevantRing, completeItem = completeItem,
                pendingItemCallbacks = function(id) return #(callbacks[id] or {}) end})
        end
        enterWorld()
        if not archive then ui:PrepareRememberedWorkspace() end
        local warm, warmWork = tally(), workSnapshot()
        drain()
        printDelta("login-warmup", warm)
        printWork("login-work", warmWork)
        local ready = 0
        for _, target in pairs(ui.workspaceTargets or {}) do
            if target.request and (target.request.state == "ready" or target.request.state == "waiting") then ready = ready + 1 end
        end
        print("prepared_views=" .. ready .. " saved_page_hits=" .. savedViewHits)
        assert(ready == #ui.workspacePlan, "The remembered workspace views did not prepare")
        if reload then assert(savedViewHits > 0, "Reload did not use any saved workspace pages") end
        if save then saveSession(save) end
        local rates = fps and {fps} or {20, 60, 144}
        for _, rate in ipairs(rates) do idle("bags-never-opened", duration, rate) end
        local before, probes = tally(), workSnapshot()
        for _ = 1, 10 do
            scene.registry:TriggerEvent("ViewComplete")
            H.fireEvent("BAG_UPDATE", 0)
            H.fireEvent("BAG_UPDATE_DELAYED")
            drain()
        end
        local after = printDelta("closed-unchanged-events", before)
        printWork("closed-unchanged-work", probes)
        assert(after.scans == before.scans)
        if not baseline then assert(after.probes == before.probes and after.scores == before.scores) end
        scene.panel:Show()
        scene.registry:TriggerEvent("RefreshStateChange", {[scene.host.Constants.RefreshReason.ItemWidgets] = true})
        drain()
        for _, rate in ipairs(rates) do idle("static-open-bag", duration, rate) end
        scene.panel:Hide()
        drain()
        for _, rate in ipairs(rates) do idle("bags-closed-after-settling", duration, rate) end

        local items = bags[0]
        local slot = 1
        local id = (items[slot] and items[slot].id == 12587) and 12640 or 12587
        items[slot] = {id = id, link = "item:" .. id}
        cold[id] = true
        scene.sync()
        H.fireEvent("BAG_UPDATE", 0)
        H.fireEvent("BAG_UPDATE_DELAYED")
        scene.panel:Show()
        scene.registry:TriggerEvent("RefreshStateChange", {[scene.host.Constants.RefreshReason.ItemWidgets] = true})
        scene.panel:Hide()
        -- Finish the actual ownership publication before beginning the idle sample.
        drain()
        for _, rate in ipairs(rates) do idle("bags-closed-during-client-wait", duration, rate) end
        cold[id] = nil
        local waiting = callbacks[id] or {}
        callbacks[id] = nil
        for _, done in ipairs(waiting) do done() end
        H.fireEvent("ITEM_DATA_LOAD_RESULT", id, true)
        H.fireEvent("BAG_UPDATE", 0)
        H.fireEvent("BAG_UPDATE_DELAYED")
        drain()
        assert(ui.currentOwned.carriedSlots[0][slot].item_id == id)
        equipment[1] = {id = id, link = "item:" .. id}
        H.fireEvent("PLAYER_EQUIPMENT_CHANGED", 1)
        drain()
        assert(ui.currentOwned.equippedSlots.Head.item_id == id)
        scene.panel:Show()
        scene.registry:TriggerEvent("RefreshStateChange", {[scene.host.Constants.RefreshReason.ItemWidgets] = true})
        drain()
        scene.panel:Hide()
        drain()
        idle("bag-reopen-and-close", duration, fps or 60)

        ui:Open()
        drain()
        assert(ui.renderModel and ui.renderModel.rowCount > 0, "BiS List did not render")
        for _, rate in ipairs(rates) do idle("static-bis-list", duration, rate) end
        local owner = CreateFrame("Frame", nil, UIParent)
        GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
        GameTooltip:SetHyperlink("item:12587")
        GameTooltip:Show()
        addon:AddTooltipInfo(GameTooltip)
        drain()
        -- The harness delivers the size change on the next layout pass.
        -- Charge this one event to tooltip display, then require the entire
        -- stationary sample to remain quiet, including the following frame.
        if GameTooltip.lastWidth ~= GameTooltip:GetWidth() or GameTooltip.lastHeight ~= GameTooltip:GetHeight() then
            local before = tally()
            tick(fps or 60)
            local after = printDelta("stationary-tooltip-layout", before)
            if not baseline then
                for key, prior in pairs(before) do assert(after[key] == prior, "Tooltip layout repeated " .. key) end
            end
        end
        for _, rate in ipairs(rates) do idle("stationary-tooltip", duration, rate) end
        GameTooltip:Hide()
        ui:SetContentMode("leveling")
        ui:SetTab("Gear Guide")
        -- Mode changes also start keepBackground row preparation. Finish
        -- that separate request before interrupting the search itself.
        drain()
        ui:SetFilter("search", "a")
        tick(60)
        tick(60)
        if not baseline then ui:ScheduleLayoutRefresh("Guide geometry changed") end
        local closed, closedWork = tally(), workSnapshot()
        ui:Close()
        drain()
        local afterClose = printDelta("post-close-guide-search", closed)
        printWork("post-close-guide-work", closedWork)
        if not baseline then
            assert(afterClose.resumes == closed.resumes and afterClose.scores == closed.scores,
                "The interrupted Guide search resumed addon work after close")
        end
        idle("closed-after-tooltip", duration, fps or 60)
        if not baseline then
            ui:Open()
            drain()
            local target = ui.currentWorkspaceTarget
            assert(target and target.request and target.request.done
                and target.search and target.search.text == "a" and target.search.rows,
                "Reopening did not resume the interrupted search")
            ui:Close()
            drain()
        end
        local character = addon:GetCharacterDB()
        ui:SavePerformanceDiagnostics()
        local d = character.runtimeDiagnostics
        if not baseline then
            assert(d.queuedJobs == 0 and not highlights:HasVisibleBindings())
            for _, job in ipairs(d.recentWork or {}) do
                print(("job kind=%s trigger=%s slices=%d ms=%.3f progress=%d result=%s"):format(
                    job.kind, job.trigger or "", job.slices, job.cpuMs, job.progress, job.reason or job.waitedFor or job.state))
            end
        end
    end,
})
