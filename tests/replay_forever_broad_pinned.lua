-- Replay the original and the independent positive inventory on each pinned host.
return function(H, addon, fixture, mode, host)
    local highlights, rating, ui = addon.AcquisitionHighlights, addon.ForeverGearRating, addon.UI
    local pinned = assert(os.getenv("BBL_FOREVER_UI_SOURCE"))
    local installedHosts = assert(os.getenv("BBL_HOST_ADDONS"))
    local _, build = GetBuildInfo()
    Enum, NUM_TOTAL_BAG_FRAMES = Enum or {}, 5
    local function read(path)
        local file = assert(io.open(path, "r"))
        local content = file:read("*a"):gsub("\r\n", "\n")
        file:close()
        return content
    end
    assert(read(pinned .. "/version.txt"):match("^1%.60%.1%." .. build .. "[\r\n]"))
    local function noop() end
    local function off() return false end
    local expected = fixture.expectedBadges
    local expectedCount = 0
    for _ in pairs(expected) do expectedCount = expectedCount + 1 end
    fixture.bags[0][21] = fixture.badgeProbe
    local function bagItem(bag, slot) return fixture.bags[bag] and fixture.bags[bag][slot] end
    local storage = C_Container
    function storage.GetContainerItemInfo(bag, slot)
        local item = bagItem(bag, slot)
        if not item then return end
        return {itemID = item.id, hyperlink = item.link, iconFileID = 136243, quality = 3, stackCount = 1, isLocked = false}
    end
    function storage.GetContainerItemQuestInfo() return {} end
    local function guid(location)
        if fixture.guidFor then return fixture.guidFor(location) end
        local item = location.bagID and bagItem(location.bagID, location.slotIndex)
        if item then return ("Item-Broad-%d-%d-%d"):format(location.bagID, location.slotIndex, item.id) end
    end
    GetNumSpecGroups = function() return 2 end
    C_SpecializationInfo = {GetActiveSpecGroup = function() return 1 end}
    addon.DetectPlayerSpec = function()
        return "Retribution", {{displayName="Retribution", icon=135873}, {displayName="Protection", icon=135893}}
    end
    BigBiSListCharDB.forever.tooltipTalentSpecs = {[1] = "Retribution", [2] = "Protection"}
    local colors = {{255,255,255}, {30,255,0}, {0,112,221}, {163,53,238}, {255,128,0}}
    GetItemQualityColor = function(quality)
        local rgb = colors[quality] or {157,157,157}
        return rgb[1]/255, rgb[2]/255, rgb[3]/255
    end
    local open, rows, verifyNativeRefresh, closeFirstBag
    if host == "baganator" then
        dofile("tests/replay_forever_category.lua")(H, highlights, ui, installedHosts, {
            exactButtons = true,
            before = function(scene)
                scene.panel:Hide()
                scene.host.Utilities.LoadItemData = function(_, done) C_Timer.After(0, done) end
                C_Container, C_Item.GetItemGUID = storage, guid
                for i = #scene.cache, 1, -1 do scene.cache[i] = nil end
                for bag = 0, 4 do
                    if bag ~= 0 then scene.bagIDs[#scene.bagIDs + 1] = bag end
                    for slot = 1, storage.GetContainerNumSlots(bag) do
                        local item = bagItem(bag, slot)
                        if item then
                            scene.cache[#scene.cache + 1] = {key = bag .. ":" .. slot, keyLink = item.link, bagID = bag,
                                slotID = slot, itemID = item.id, itemLink = item.link, itemCount = 1, quality = 3, iconTexture = 136243}
                        end
                    end
                end
            end,
            run = function(scene)
                assert(scene.host.Constants.IsForever and not scene.host.Constants.IsClassic)
                open = function()
                    scene.panel:Show()
                    scene.registry:TriggerEvent("RefreshStateChange", {[scene.host.Constants.RefreshReason.ItemWidgets] = true})
                end
                rows = function()
                    local buttons = {}
                    for _, layout in ipairs(scene.panel.activeLayouts or {}) do
                        for _, row in ipairs(layout.buttons) do
                            assert(row.replayTemplate == scene.buttons.live)
                            local pos = row.BGR and row.BGR.itemLocation
                            if pos and pos.slotIndex then buttons[pos.bagID .. ":" .. pos.slotIndex] = row end
                        end
                    end
                    return buttons
                end
            end,
        })
    else
        assert(host == "native")
        function Mixin(target, source)
            for key, value in pairs(source) do target[key] = value end
            return target
        end
        local templates = dofile("tests/forever_bag_buttons.lua")(installedHosts)
        C_Item.GetItemGUID = guid
        local code = read(pinned .. "/Interface/AddOns/Blizzard_UIPanels_Game/Mainline/ContainerFrame.lua")
        BaseContainerFrameMixin, ContainerFrameMixin = {}, {}
        local body = {
            assert(code:match("(local function OpenBag_Individual%b().-\nend)\n")),
            assert(code:match("(function OpenBag%b().-\nend)\n")),
            assert(code:match("(local function CloseBag_Individual%b().-\nend)\n")),
            assert(code:match("(function CloseBag%b().-\nend)\n")),
            assert(code:match("(function ContainerFrame_GenerateFrame%b().-\nend)\n")),
            assert(code:match("(function ContainerFrameMixin:Update%b().-\nend)\n")),
            assert(code:match("(do\n\tlocal function iterator%(container, index%).-\nend)\n")),
            assert(code:match("(function ContainerFrameMixin:UpdateItems%b().-\nend)\n")),
        }
        assert(loadstring(table.concat(body, "\n"), "Pinned native bag frame open and update"))()
        local frames, buttons = {}, {}
        for bag = 0, 4 do
            local bagFrame = CreateFrame("Frame", nil, UIParent)
            bagFrame:Hide()
            bagFrame.Items = {}
            bagFrame.GetID = function() return bag end
            bagFrame.GetBagSize = function() return storage.GetContainerNumSlots(bag) end
            bagFrame.EnumerateValidItems = BaseContainerFrameMixin.EnumerateValidItems
            bagFrame.UpdateItems, bagFrame.Update = ContainerFrameMixin.UpdateItems, ContainerFrameMixin.Update
            bagFrame.SetBagID = function(_, id) assert(id == bag) end
            bagFrame.SetBagSize = function(_, size) assert(size == bagFrame:GetBagSize()) end
            bagFrame.AddItemsForRefresh = function(self) self:UpdateItems() end
            for _, name in ipairs({"UpdateItemSlots", "Raise", "UpdateName", "UpdateBackground", "UpdateMiscellaneousFrames",
                "UpdateFrameSize", "UpdateItemLayout", "CheckUpdateDynamicContents", "UpdateFilterIcon", "UpdateSearchBox",
                "CloseTutorial", "UpdateItemContextMatching"}) do bagFrame[name] = noop end
            frames[#frames + 1] = bagFrame
            for slot = 1, bagFrame:GetBagSize() do
                local row = CreateFrame("ItemButton", nil, bagFrame, templates.native)
                row:SetID(slot)
                row:SetSize(37, 37)
                for _, name in ipairs({"SyncAppearanceWithHasItem", "UpdateExtended", "UpdateNewItem", "UpdateCooldown",
                    "SetItemButtonTexture", "CheckForTutorials", "CheckUpdateTooltip"}) do row[name] = noop end
                bagFrame.Items[slot] = row
                if bagItem(bag, slot) then buttons[bag .. ":" .. slot] = row end
                row:Show()
            end
        end
        ContainerFrame_AllowedToOpenBags = function() return true end
        ContainerFrameSettingsManager = {IsUsingCombinedBags = off, CheckBagSetup = noop, MarkBagsShownDirty = noop}
        UpdateContainerFrameAnchors = noop
        ContainerFrame_GetContainerNumSlots = storage.GetContainerNumSlots
        ContainerFrame_GetOpenFrame = function(id) return frames[id + 1] end
        ContainerFrameUtil_GetShownFrameForID = function(id)
            local frame = frames[id + 1]
            if frame:IsShown() then return frame, true end
        end
        UpdateNewItemList = noop
        function ContainerFrameUtil_EnumerateContainerFrames() return ipairs(frames) end
        ContainerFrame_ShouldDoTutorialChecks = off
        SetItemButtonQuality, SetItemButtonCount, SetItemButtonDesaturated, ClearItemButtonOverlay = noop, noop, noop, noop
        open = function()
            for bag = 0, 4 do OpenBag(bag) end
        end
        rows = function() return buttons end
        closeFirstBag = function()
            assert(CloseBag(0) and not frames[1]:IsShown())
            return function()
                OpenBag(0)
                assert(frames[1]:IsShown())
            end
        end
        verifyNativeRefresh = function(hasBadge)
            local original, calls = storage.GetContainerItemLink, 0
            storage.GetContainerItemLink = function(...)
                calls = calls + 1
                return original(...)
            end
            local item = assert(fixture.bags[0][2])
            local button = assert(buttons["0:2"])
            assert(hasBadge(button), "The native control needs an already-badged slot")
            OpenBag(0)
            local unchanged = calls
            assert(hasBadge(button), "An unchanged native open dropped the settled badge")
            fixture.bags[0][2] = nil
            OpenBag(0, true)
            local refreshed = calls - unchanged
            assert(refreshed > 0 and not hasBadge(button), "The forced native update left the retired badge visible")
            fixture.bags[0][2] = item
            OpenBag(0, true)
            storage.GetContainerItemLink = original
            assert(hasBadge(button), "The forced native update did not restore the exact copy")
            print("pinned-native-open", build, unchanged, refreshed)
            assert(unchanged == 0, "An unchanged OpenBag reread the visible inventory")
        end
    end

    local comparisons, scores = 0, 0
    local resolve, prematureInventory = rating.ResolveOwnedInventory, false
    function rating:ResolveOwnedInventory(owned, ...)
        if self.work and self.work.owner == "workspace warmup" and next(owned.unreadableEquipmentSlots or {}) then
            prematureInventory = true
        end
        return resolve(self, owned, ...)
    end
    local compare, score = rating.GetStorageComparison, addon.ForeverScoring.ScoreLoadout
    function rating:GetStorageComparison(...)
        comparisons = comparisons + 1
        return compare(self, ...)
    end
    function addon.ForeverScoring.ScoreLoadout(...)
        scores = scores + 1
        return score(...)
    end

    local function serialize(value)
        if type(value) == "string" then return ("%q"):format(value) end
        if type(value) ~= "table" then return tostring(value) end
        local fields = {}
        for key, child in pairs(value) do fields[#fields + 1] = "[" .. serialize(key) .. "]=" .. serialize(child) end
        return "{" .. table.concat(fields, ",") .. "}"
    end
    return function(fps, seconds, char, _, savePath)
        local earliest = H.now
        local first, last, missing = nil, nil, expectedCount
        local exposed, visibleBefore = {}, {}
        local missingArt
        local fixtureRows, present, losses = 0, 0, 0
        local function findBadge(row)
            for _, child in ipairs({row:GetChildren()}) do
                if child:IsVisible() and child.visualKey and child.icon
                    and (host == "native" and not child.managed or host == "baganator" and child.managed) then return child end
            end
        end
        local function observe()
            fixtureRows, present = 0, 0
            for source, row in pairs(rows()) do
                fixtureRows = fixtureRows + 1
                local wanted = expected[source]
                if wanted then
                    assert(bagItem(row:GetBagID(), row:GetID()).id == wanted, "The host changed the recorded identity of " .. source)
                    local badge = findBadge(row)
                    if badge then
                        local expectedIcon, color = fixture.art(wanted)
                        if badge.icon:IsVisible() then H.expectBadgeArt(badge, badge.icon, expectedIcon)
                        else missingArt=source end
                        local c=badge.background.colorTexture
                        local actual=("%d/%d/%d"):format(c[1]*255+.5,c[2]*255+.5,c[3]*255+.5)
                        assert(actual==color,"Wrong tier at "..source)
                        present = present + 1
                    elseif visibleBefore[source] then
                        losses = losses + 1
                        print("pinned-bag-visibility-loss", build, host, mode, source, (H.now - earliest) * 1000)
                    end
                    visibleBefore[source] = badge ~= nil
                    if badge and not exposed[source] then
                        local at = 1000 * (H.now - earliest)
                        first, last = first or at, at
                        exposed[source], missing = true, missing - 1
                    end
                else
                    assert(not findBadge(row),"Unexpected badge at "..source)
                end
            end
        end
        local startupRoute = os.getenv("BBL_BROAD_NATIVE_STARTUP_ROUTE")
        local recoveryFrame = startupRoute == "held" and 60 or startupRoute == "1" and 8
        local firstOpen, openingReads, hiddenReads, closed = true, 0, 0, false
        local originalGUID = ui.GetStorageItemGUID
        local equippedID, equippedLink, withheldSlot = GetInventoryItemID, GetInventoryItemLink, 12
        if recoveryFrame then
            assert(host == "native" and mode == "reload")
            assert(equippedLink("player", withheldSlot), "The startup control needs a worn dependency")
            GetInventoryItemID = function(unit, slot)
                if slot == withheldSlot then error("Controlled restriction of the worn item ID") end
                return equippedID(unit, slot)
            end
            GetInventoryItemLink = function(unit, slot)
                if slot ~= withheldSlot then return equippedLink(unit, slot) end
            end
            function ui:GetStorageItemGUID(bag, ...)
                if firstOpen then openingReads = openingReads + 1 end
                if closed and bag == 0 then hiddenReads = hiddenReads + 1 end
                return originalGUID(self, bag, ...)
            end
        end
        local timer = ui:GetPerformanceStats()
        local before = timer.timingFrame == H.now and timer.frameTime or 0
        open()
        print("broad-opening-frame", build, host, mode, timer.frameTime, timer.frameTime - before)
        firstOpen = false
        local reopen = recoveryFrame and closeFirstBag()
        closed = not not reopen
        observe()
        if reopen then assert(present == 0, "The unreadable startup painted a verified badge") end
        local firstDrawScores, firstDrawComparisons = scores, comparisons
        local settled, restrictedComparisons, restrictedScores, prematureBadge
        local lateWeapon, lateAt
        if mode == "seed" and os.getenv("BBL_BROAD_LATE_REFERENCE") == "1" then
            lateWeapon = assert(rating:GetPublishedFacts("12602"))
            assert(not ui:GetOwnedSnapshot()[lateWeapon.id], "The late reference shield must be unowned")
        end
        for frame = 1, fps * seconds do
            H.now = H.now + 1 / fps
            H.tick()
            if reopen and frame == recoveryFrame then
                restrictedComparisons, restrictedScores = comparisons, scores
                closed = false
                GetInventoryItemID, GetInventoryItemLink = equippedID, equippedLink
                H.fireEvent("PLAYER_EQUIPMENT_CHANGED", withheldSlot, true)
                reopen()
                reopen = nil
            end
            observe()
            if lateWeapon and not lateAt and visibleBefore["0:2"] and visibleBefore["0:15"] then
                -- Supply a late exact item observation without changing any owned copy.
                rating:SetCatalogObservation(rating.catalog, lateWeapon.key, lateWeapon)
                H.fireEvent("ITEM_DATA_LOAD_RESULT", lateWeapon.id, true)
                -- The host can ask for corners before the queued input job
                -- sees this observation. Check this draw as well as settlement.
                if host == "baganator" then open(); observe() end
                lateAt = frame
            end
            if reopen and present > 0 then prematureBadge = prematureBadge or frame end
            if (not lateWeapon or lateAt and frame > lateAt) and not rating.workScheduled and #H.timers == 0
                and highlights.warm and highlights.warm.settled and present == expectedCount then
                settled = frame
                break
            end
        end
        print(("broad-pinned build=%s host=%s mode=%s fps=%d rows=%d expected=%d first_ms=%s last_ms=%s missing=%d"
            .. " hidden=%d present=%d losses=%d initial_comparisons=%d initial_scores=%d comparisons=%d scores=%d settled_frame=%s"):format(
            build, host, mode, fps, fixtureRows, expectedCount, tostring(first), tostring(last), missing, missingArt and 1 or 0, present,
            losses, firstDrawComparisons, firstDrawScores, comparisons, scores, tostring(settled)))
        assert(#H.errors == 0, table.concat(H.errors, "\n"))
        assert(settled and present == expectedCount, "The pinned host did not settle all recorded badges")
        assert(not missingArt, "The pinned host hid an earned glyph at "..tostring(missingArt))
        local bindings={}
        for source,row in pairs(rows()) do
            local item=bagItem(row:GetBagID(),row:GetID())
            if item then bindings[source]=item.id end
        end
        fixture.audit(addon,bindings,expected)
        if fixture.historical then
            assert(not first and not last and losses==0)
            fixture.verifyHistory(addon)
            return
        end
        if savePath then
            local save = assert(io.open(savePath, "w"))
            save:write("return ", serialize({character = char, account = BigBiSListDB}), "\n")
            assert(save:close())
        end
        if recoveryFrame then
            ui.GetStorageItemGUID = originalGUID
            print("pinned-native-startup", build, openingReads, hiddenReads)
            print("pinned-native-recovery", build, recoveryFrame, restrictedComparisons, restrictedScores, prematureBadge or 0)
            assert(openingReads == 0, "Native startup bound the entire inventory before its shared inputs")
            assert(hiddenReads == 0, "The pending startup attempted to bind a closed bag")
            assert(restrictedComparisons == 0, "The unreadable worn slot started a storage comparison")
            assert(not prematureInventory, "The unreadable worn slot started workspace inventory preparation")
            assert(restrictedScores == 0, "The unreadable worn slot started scoring")
            assert(not prematureBadge, "A badge appeared before the worn identity was readable")
            assert(scores == 0 and losses == 0, "Native startup rescored or lost saved advice on recovery")
        elseif os.getenv("BBL_BROAD_NATIVE_OPEN_ROUTE") == "1" then
            assert(mode == "reload" and verifyNativeRefresh)
            assert(comparisons == 0 and scores == 0 and losses == 0, "The native control did not settle its saved badges")
            verifyNativeRefresh(findBadge)
        elseif mode == "seed" then
            assert(not lateWeapon or lateAt, "The recorded cold control never received late reference facts")
            assert(losses == 0, "The recorded cold control dropped a current owned badge")
        elseif mode == "reload" then
            assert(firstDrawComparisons == 0 and firstDrawScores == 0, "The pinned host rescored the initial draw")
            assert(scores == 0, "The pinned host repeated scoring through settlement")
            assert(losses == 0, "The unchanged pinned host lost a saved badge")
            assert(last == 0, "The pinned host missed its first eligible saved draw")
        end
    end
end
