-- Exercise Blizzard's actual pre-swap handlers. The simulator supplies the
-- mouse events and records native requests. Only the player can test timing.
return function(evidence)
    local H, fps = evidence.harness, evidence.fps
    local addon = BigBiSList
    local highlights = addon.AcquisitionHighlights
    local function noop() end
    local paper = CreateFrame("Frame", nil, UIParent)
    PaperDollFrame = paper
    paper:Hide()
    local pane = CreateFrame("Frame", nil, paper)
    paper.EquipmentManagerPane = pane
    pane.equipmentSetIDs, pane.ScrollBox = {1,2}, {SetDataProvider=noop}
    pane.SaveSet, pane.EquipSet = CreateFrame("Button", nil, pane), CreateFrame("Button", nil, pane)
    local button = {setID=1, SelectedBar=CreateFrame("Frame", nil, paper)}
    local rows, ignored, requests, updates = {}, {}, 0, 0
    local names = {"Head","Neck","Shoulder","Shirt","Chest","Waist","Legs","Feet","Wrist","Hands",
        "Finger0","Finger1","Trinket0","Trinket1","Back","MainHand","SecondaryHand","Ranged","Tabard"}
    for i,name in ipairs(names) do
        local row = CreateFrame("Button", "Character"..name.."Slot", paper)
        row:SetSize(36,36)
        row.GetID = function() return i end
        row.UpdateItemContextMatching = noop
        rows[i], ignored[i] = row, false
    end
    C_EquipmentSet = {GetIgnoredSlots=function() return ignored end,
        GetEquipmentSetInfo=function(id) return "test",0,id,false end,
        IgnoreSlotForSave=noop, UnignoreSlotForSave=noop, ClearIgnoredSlotsForSave=noop}
    PlaySound, SOUNDKIT, StaticPopup_Hide = noop, {}, noop
    GearManagerPopupFrame = CreateFrame("Frame", nil, paper)
    ScrollBoxConstants, CreateDataProvider = {}, function() return {Insert=noop} end
    EquipmentManager_EquipSet = function(id)
        assert(id == button.setID and pane.selectedSetID == id)
        requests = requests + 1
    end
    local path = assert(os.getenv("BBL_FOREVER_UI_SOURCE")) ..
        "/Interface/AddOns/Blizzard_UIPanels_Game/Camelot/PaperDollFrame.lua"
    local file = assert(io.open(path))
    local source = file:read("*a")
    file:close()
    -- Load just the pinned handlers, sharing the native local slot table.
    local code = {"local itemSlotButtons = ..."}
    for _,name in ipairs({"GearSetButton_OnClick","GearSetButton_OnDoubleClick",
        "PaperDollEquipmentManagerPaneEquipSet_OnClick","PaperDollFrame_ClearIgnoredSlots",
        "PaperDollFrame_IgnoreSlotsForSet","PaperDollEquipmentManagerPane_Update",
        "PaperDollEquipmentManagerPane_SetButtonSelected","PaperDollItemSlotButton_Update"}) do
        code[#code+1] = assert(source:match("\n(function "..name.."%b().-\nend)%s"), name)
    end
    assert(loadstring(table.concat(code,"\n"),"@"..path))(rows)
    for _,name in ipairs({"GetInventoryItemTexture","SetItemButtonTexture","SetItemButtonCount",
        "SetItemButtonTextureVertexColor","SetItemButtonNormalTextureVertexColor","GetInventoryItemQuality",
        "SetItemButtonQuality","SetItemCraftingQualityOverlay","PaperDollItemSlotButton_UpdateLock",
        "MerchantFrame_UpdateGuildBankRepair","MerchantFrame_UpdateCanRepairAll"}) do _G[name] = noop end
    local native, inside = PaperDollItemSlotButton_Update, false
    local ids, links, schedules = 0,0,0
    local getID, getLink = GetInventoryItemID, GetInventoryItemLink
    GetInventoryItemID = function(...)
        if not inside then ids = ids+1 end
        return getID(...)
    end
    GetInventoryItemLink = function(...)
        if not inside then links = links+1 end
        return getLink(...)
    end
    local function update(row)
        updates, inside = updates+1, true
        native(row)
        inside = false
    end
    PaperDollItemSlotButton_Update = update
    local schedule = highlights.ScheduleRefresh
    highlights.ScheduleRefresh = function(...)
        schedules = schedules + 1
        return schedule(...)
    end
    H.fireEvent("ADDON_LOADED", "Blizzard_UIPanels_Game")
    assert(PaperDollItemSlotButton_Update ~= update, "Missing working secure posthook")
    evidence.drain(fps)
    paper:Show()
    local settings = addon:GetAccountDB().profile.gearHighlights
    settings.equipment = true
    local function click() GearSetButton_OnClick(button,"LeftButton",false) end
    if os.getenv("BBL_SELECTION_FAULT") == "enumerate" then
        hooksecurefunc("PaperDollItemSlotButton_Update", function()
            for i=1,19 do GetInventoryItemID("player",i) end
        end)
    end
    local function measure(label, fn, count, equips)
        ids,links,updates,requests,schedules = 0,0,0,0,0
        local before, start = evidence.read(), os.clock()
        fn()
        local sync, reads, lookups = (os.clock()-start)*1000, ids, links
        assert(updates==count and requests==equips and pane.selectedSetID==button.setID, label)
        for slot,row in ipairs(rows) do assert(row.ignored==ignored[slot]) end
        start = os.clock()
        evidence.drain(fps)
        local deferred, after = (os.clock()-start)*1000, evidence.read()
        local badges = 0
        for _,frame in ipairs(H.frames) do
            if frame.corner and frame.bis and frame.parent and frame.parent.parent == paper
                and frame:IsVisible() then badges=badges+1 end
        end
        print(("selection=%s host=%s fps=%d updates=%d requests=%d ids=%d links=%d sync_ms=%.3f " ..
            "drain_ms=%.3f deferred_ids=%d deferred_links=%d schedules=%d scores=%d scans=%d badges=%d"):format(
            label,evidence.host,fps,updates,requests,reads,lookups,sync,deferred,ids-reads,links-lookups,
            schedules,after.scores-before.scores,after.scans-before.scans,badges))
        if not evidence.baseline then
            local limit = settings.equipment and count or 0
            assert(reads<=limit and lookups<=limit, "Equipment enumeration during "..label)
            assert(after.scans==before.scans and after.scores==before.scores, "Selection changed ownership or scores")
            assert(schedules==0, "Global refresh during "..label)
            if label~="cold" then assert(ids==reads and links==lookups,"Repeated deferred reads") end
        end
    end
    measure("cold",click,38,0)
    measure("warm",click,38,0)
    for i=1,5 do ignored[i]=true end
    button.setID=2
    measure("switch",click,38,0)
    measure("ignored",click,43,0)
    measure("double",function() click(); GearSetButton_OnDoubleClick(button) end,43,1)
    measure("equip",function() PaperDollEquipmentManagerPaneEquipSet_OnClick(pane.EquipSet) end,0,1)
    local prior = InCombatLockdown
    InCombatLockdown = function() return true end
    measure("combat",click,43,0)
    InCombatLockdown = prior
    settings.equipment=false
    highlights:SettingsChanged("equipment")
    evidence.drain(fps)
    measure("disabled",click,43,0)
    settings.equipment=true
    highlights:SettingsChanged("equipment")
    evidence.drain(fps)
    measure("restored",click,43,0)
    -- Temporarily expose an empty slot and a duplicate copy. A failed
    -- completion and a missing completion must both recover the old binding.
    local first = assert(highlights:GetDisplayOffer(rows[1]))
    local temporary
    GetInventoryItemID = function(unit, slot)
        if slot == 1 and temporary then
            if temporary == "empty" then return end
            return getID(unit, 3)
        end
        return getID(unit,slot)
    end
    GetInventoryItemLink = function(unit, slot)
        if slot == 1 and temporary then
            if temporary == "empty" then return end
            return getLink(unit, 3)
        end
        return getLink(unit,slot)
    end
    for _, mode in ipairs({"failed","interrupted"}) do
        local before = evidence.read()
        H.fireEvent("EQUIPMENT_SWAP_PENDING")
        temporary = "empty"
        PaperDollItemSlotButton_Update(rows[1])
        assert(not highlights:GetDisplayOffer(rows[1]))
        temporary = "duplicate"
        PaperDollItemSlotButton_Update(rows[1])
        temporary = nil
        PaperDollItemSlotButton_Update(rows[1])
        if mode=="failed" then H.fireEvent("EQUIPMENT_SWAP_FINISHED",false,button.setID) end
        evidence.drain(fps)
        assert(not addon.UI.equipmentSwap and not addon.UI.ownershipUpdating)
        assert(highlights:GetDisplayOffer(rows[1],first.itemId,first.link), "Reverted swap lost badge binding")
        local after = evidence.read()
        print(("recovery=%s scans=%d scores=%d"):format(mode,after.scans-before.scans,after.scores-before.scores))
        if not evidence.baseline then assert(after.scans==before.scans and after.scores==before.scores) end
    end
    evidence.idle("stationary-after-selection",1,fps)
    paper:Hide()
    highlights.ScheduleRefresh = schedule
    GetInventoryItemID, GetInventoryItemLink = getID,getLink
    evidence.drain(fps)
end
