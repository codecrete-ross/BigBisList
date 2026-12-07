-- Baganator cached category buttons omit owner, bag and slot from BGR.
-- Resolve the selected character pane against Syndicator's saved tab slots,
-- then let the ordinary held-copy service verify the surviving bank instance.
local addon = BigBiSList
local bank = {}
addon.BaganatorBank = bank

function bank:Invalidate()
    self.index = nil
end

function bank:Pane(row)
    local frame = row and row:GetParent()
    for _ = 1, 14 do
        if not frame then return end
        local parent = frame:GetParent()
        if parent and parent.Character == frame then
            if parent.currentTab == frame and frame.isLive == false and frame:IsVisible()
                and Syndicator and Syndicator.API and Syndicator.API.GetCurrentCharacter
                and frame.lastCharacter == Syndicator.API.GetCurrentCharacter() and frame.lastCharacter then
                return frame, parent
            end
            return
        end
        frame = parent
    end
end

local function buildIndex(owner, character, indexes)
    local all, byTab, bySource, unreadable = {}, {}, {}, {}
    local function add(index, exact, copy)
        local options = index[exact] or {quantity=0}
        options[#options+1] = copy
        options.quantity = options.quantity + copy.quantity
        index[exact] = options
    end
    for i, tab in ipairs(character.bankTabs or {}) do
        local bag = indexes[i]
        local tabIndex = {}
        byTab[i] = tabIndex
        if bag and type(tab) == "table" and type(tab.slots) == "table" then
            for slot, item in ipairs(tab.slots) do
                if type(item) == "table" and type(item.itemID) == "number" and type(item.itemLink) == "string" then
                    local exact = addon.ForeverGearRating:GetOwnedCopyKey(item.itemID, item.itemLink)
                    if exact then
                        local copy = {bag=bag, slot=slot, tab=i, source=bag..":"..slot, link=item.itemLink, id=item.itemID,
                            quantity=item.itemCount or 1}
                        add(all, exact, copy)
                        add(tabIndex, exact, copy)
                        bySource[copy.source] = copy
                    end
                elseif type(item) == "table" and type(item.itemID) == "number" then
                    unreadable[#unreadable+1] = item.itemID
                end
            end
        end
    end
    return {owner=owner, tabs=character.bankTabs, entries=all, byTab=byTab, bySource=bySource, unreadable=unreadable}
end

function bank:Prepare(inputs)
    self.inputs = inputs or self.inputs
    inputs = self.inputs
    local api = Syndicator and Syndicator.API
    local indexes = Syndicator and Syndicator.Constants and Syndicator.Constants.AllBankIndexes
    if not indexes or not api or not api.GetCurrentCharacter or not api.GetCharacter then return end
    local owner = api.GetCurrentCharacter()
    local character = owner and api.GetCharacter(owner)
    if not character or not character.bankTabs then return end
    local index = self.index
    if not index or index.owner ~= owner or index.tabs ~= character.bankTabs then
        index = buildIndex(owner, character, indexes)
        self.index = index
    end
    if inputs and index.inputs ~= inputs then
        local uncertain = {}
        local rating = addon.ForeverGearRating
        local function unresolved(id, link, group)
            if not rating:IsPotentialGear(id, link) then return end
            local candidate = not group and rating:GetTooltipItem(id, link)
            group = group or candidate and rating:GetComparisonGroup(candidate.facts)
            uncertain[group or "*"] = true
        end
        for source, copy in pairs(index.bySource) do
            local held = inputs.positions[source]
            if not held or not rating:SameExactItemLink(copy.id, held.link, copy.link) then unresolved(copy.id, copy.link) end
        end
        for _, id in ipairs(index.unreadable) do unresolved(id) end
        for _, instance in ipairs(inputs.inventory.copies) do
            if instance.state == "bank" then
                local entry = instance.entry
                local copy = index.bySource[entry.sourceId]
                if not copy or not rating:SameExactItemLink(entry.item_id, entry.item_link, copy.link) then
                    unresolved(entry.item_id, entry.item_link, rating:GetComparisonGroup(instance.facts))
                end
            end
        end
        index.inputs, index.uncertain = inputs, uncertain
    end
    return index
end

function bank:Locate(row, details)
    local pane, panel = self:Pane(row)
    if not pane then return end
    if not details or type(details.itemLink) ~= "string" or type(details.itemID) ~= "number" then
        return nil, panel, "bankFactsPending"
    end
    local constants = Syndicator.Constants
    local index = self:Prepare()
    if not index or index.owner ~= pane.lastCharacter then
        return nil, panel, "bankHistoryUnavailable"
    end
    local selected = not constants.BankTabsAsBags and pane.currentTab or nil
    local exact = addon.ForeverGearRating:GetOwnedCopyKey(details.itemID, details.itemLink)
    local entries = index.entries
    if selected and selected > 0 then entries = index.byTab[selected] end
    local copies = entries and entries[exact]
    if not copies then return nil, panel, "bankHistoryMismatch" end
    for _, copy in ipairs(copies) do
        local tab = index.tabs[copy.tab]
        local live = tab and tab.slots and tab.slots[copy.slot]
        if not live or live.itemLink ~= copy.link or live.itemID ~= details.itemID or (live.itemCount or 1) ~= copy.quantity then
            self:Invalidate()
            return nil, panel, "bankHistoryMismatch"
        end
    end
    if copies.quantity ~= (details.itemCount or 1) then return nil, panel, "ambiguousBankCopy" end
    local held = index.inputs and index.inputs.positions[copies[1].source]
    if held and index.uncertain and (index.uncertain["*"] or index.uncertain[held.group]) then
        return nil, panel, "bankGroupUnconfirmed"
    end
    return copies, panel
end
