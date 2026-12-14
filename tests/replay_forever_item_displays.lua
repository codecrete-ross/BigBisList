-- Exercises the source changes delivered by the Camelot panel controls.
local file = arg[1] or "ForeverItemDisplays.lua"
local ring = "|cff0070dd|Hitem:272409:0:0:0:0:0:0:0:0|h[Ring of Awareness]|h|r"
local enchanted = ring:gsub("272409:0", "272409:41")
local function frame(parent)
    return {visible = true, GetParent = function() return parent end}
end
local function button(parent, index)
    local row = frame(parent)
    row.GetID = function() return index end
    return row
end
local function list(parent)
    local box = frame(parent)
    box.rows = {}
    function box:ForEachFrame(visit)
        for _, row in ipairs(self.rows) do visit(row) end
    end
    return {ScrollBox = box, visible = true}
end
local function pool(rows)
    local indexed = {}
    for _, row in ipairs(rows) do indexed[row] = true end
    return {EnumerateActive = function() return next, indexed, nil end}
end
local function shown(row) return row and row.visible end

BigBiSList = {
    IsReadableValue = function(value) return value ~= "SECRET" end,
    GetEquipmentSlotDefinitions = function() return {{inventorySlotId = 11, key = "Finger1"}} end,
    UI = {GetStorageItemGUID = function(_, bag, slot) return bag .. "x" .. slot end},
    ForeverGearRating = {IsPotentialGear = function(_, id) return id == 272409 end,
        IsUnresolvedVariant = function() return false end},
}
dofile(file)
local displays = BigBiSList.ForeverItemDisplays
local api = {shown = shown, watch = function() end, watchList = function() end, present = function() end,
    hover = function() end, add = function(rows, entry, link, id)
        if id or link then entry.itemId, entry.link = id, link; rows[#rows + 1] = entry end
    end}
local collectors = displays:CreateCollectors(api)
local function expect(kind, row, copy, link, only)
    local items = {}
    collectors[kind](items, only)
    assert(#items == 1, kind .. " must have one visible ring")
    local entry = items[1]
    assert(entry.row == row, kind .. " must retain the actual button")
    assert(entry.link == link and entry.copy == copy, kind .. " comparison identity or ownership")
    return entry
end

AuctionHouseFrame = {BrowseResultsFrame = frame(), AuctionsFrame = frame(), ItemSellFrame = frame()}
local browse, auctions, sell = AuctionHouseFrame.BrowseResultsFrame, AuctionHouseFrame.AuctionsFrame, AuctionHouseFrame.ItemSellFrame
browse.ItemList = list(browse)
local browseRow = button(browse, 1)
local hiddenRow = frame(browse)
hiddenRow.visible = false
hiddenRow.rowData = {itemKey = {itemID = 272409, itemSuffix = 0}}
browseRow.rowData = {itemKey = {itemID = 272409, itemSuffix = 0}, totalQuantity = 80}
browse.ItemList.ScrollBox.rows = {browseRow, hiddenRow}
local sampleReads = 0
C_AuctionHouse = {GetItemKeySampleLink = function(key)
    assert(key.itemID == 272409)
    sampleReads = sampleReads + 1
    return ring
end}
local sample = expect("auctionBrowse", browseRow, "preview", ring)
assert(not sample.quantity and sampleReads == 1, "aggregate volume and offscreen rows must not enter a comparison")

auctions.BidsList, auctions.AllAuctionsList = list(auctions), list(auctions)
local bid, owned = button(auctions, 1), button(auctions, 2)
bid.rowData = {itemLink = enchanted, auctionID = 15, quantity = 1}
owned.rowData = {itemLink = ring, auctionID = 22, quantity = 1}
auctions.BidsList.ScrollBox.rows = {bid}
auctions.AllAuctionsList.ScrollBox.rows = {owned}
expect("auctionBids", bid, "incoming", enchanted)
expect("auctionOwned", owned, "listed", ring)
owned.rowData = {itemLink = enchanted, auctionID = 25, quantity = 1}
assert(expect("auctionOwned", owned, "listed", enchanted).sourceId == 25, "recycled auction identity")
bid.rowData.itemLink, bid.rowData.itemKey = nil, {itemID = 272409}
local incomplete = expect("auctionBids", bid, "incoming", nil)
assert(incomplete.itemId == 272409 and sampleReads == 1, "a sample link cannot identify an individual bid")

local location = {IsValid = function() return true end, IsBagAndSlot = function() return true end,
    GetBagAndSlot = function() return 2, 5 end}
C_Container = {GetContainerItemInfo = function(bag, slot)
    assert(bag == 2 and slot == 5)
    return {hyperlink = enchanted, itemID = 272409, stackCount = 1}
end}
sell.ItemDisplay = {ItemButton = button(sell, 1), GetItemLocation = function() return location end}
local selling = expect("auctionSell", sell.ItemDisplay.ItemButton, "held", enchanted)
assert(selling.copySource == "2:5" and selling.copyGUID == "2x5", "selling must use the exact inventory copy")

TradeFrame, TRADE_ENCHANT_SLOT = frame(), 7
TradePlayerItem1ItemButton, TradeRecipientItem7ItemButton = button(TradeFrame, 1), button(TradeFrame, 7)
GetTradePlayerItemLink = function(index) if index == 1 then return enchanted end end
GetTradePlayerItemInfo = function(index) if index == 1 then return "Ring", 1, 1, 3, nil, nil, true, 272409 end end
GetTradeTargetItemLink = function(index) if index == 7 then return ring end end
GetTradeTargetItemInfo = function(index) if index == 7 then return "Ring", 1, 1, 3, true, nil, false, 272409 end end
expect("tradeOutgoing", TradePlayerItem1ItemButton, "trade", enchanted)
expect("tradeEnchant", TradeRecipientItem7ItemButton, "preview", ring)

InboxFrame, INBOXITEMS_TO_DISPLAY = frame(), 7
MailItem1Button = button(InboxFrame, 1)
MailItem1Button.index, MailItem1Button.itemCount = 12, 1
GetInboxItem = function(message, slot) assert(message == 12 and slot == 1); return "Ring", 272409, 1, 1 end
GetInboxItemLink = function(message, slot) assert(message == 12 and slot == 1); return ring end
expect("mailPreview", MailItem1Button, "incoming", ring)
MailItem1Button.itemCount = 2
local ambiguous = {}
collectors.mailPreview(ambiguous)
assert(#ambiguous == 0, "a multiple-attachment envelope has no individual equipment preview")
SendMailFrame = frame()
SendMailFrame.SendMailAttachments = {button(SendMailFrame, 1)}
HasSendMailItem = function(index) return index == 1 end
GetSendMailItem = function() return "Ring", 272409, 1, 1 end
GetSendMailItemLink = function() return enchanted end
expect("mailOutgoing", SendMailFrame.SendMailAttachments[1], "mail", enchanted)

local recipes = list()
ProfessionsFrame = {CraftingPage = {RecipeList = recipes}}
local recipeRow = frame(recipes)
local info = {recipeID = 37, learned = false, unlockedRecipeLevel = 1}
recipeRow.GetElementData = function() return {GetData = function() return {recipeInfo = info} end} end
recipes.ScrollBox.rows = {recipeRow}
C_TradeSkillUI = {
    GetRecipeOutputItemData = function(id) assert(id == 37); return {hyperlink = ring} end,
    GetRecipeSchematic = function(id) assert(id == 37); return {outputItemID = 272409, quantityMin = 1, quantityMax = 1} end,
}
expect("recipes", recipeRow, "preview", ring)
info.learned = true
expect("recipes", recipeRow, "preview", ring)

PaperDollFrame, InspectPaperDollFrame, EquipmentFlyoutFrame = frame(), frame(), frame()
InspectFrame, INSPECTPAPERDOLLFRAME_SLOTS = {unit = "target"}, {"InspectFinger0Slot"}
UnitGUID = function(unit) return unit == "target" and "Player-1" end
CharacterFinger0Slot, InspectFinger0Slot = button(PaperDollFrame, 11), button(InspectPaperDollFrame, 11)
GetInventoryItemID = function(_, slot) if slot == 11 then return 272409 end end
GetInventoryItemLink = function(unit) return unit == "player" and enchanted or ring end
assert(expect("equipment", CharacterFinger0Slot, "held", enchanted).equippedKey == "Finger1")
assert(expect("inspect", InspectFinger0Slot, "preview", ring).sourceId == "Player-1:11")
EquipmentFlyoutFrame.buttons = {button(EquipmentFlyoutFrame, 1)}
EquipmentFlyoutFrame.buttons[1].GetItemLocation = function() return location end
assert(expect("flyouts", EquipmentFlyoutFrame.buttons[1], "held", enchanted).copySource == "2:5")

GuildBankFrame = frame()
local guild = button(GuildBankFrame, 9)
GuildBankFrame.Columns = {{Buttons = {guild}}}
GetCurrentGuildBankTab = function() return 2 end
GetGuildBankItemInfo = function(tab, slot) assert(tab == 2 and slot == 9); return 1, 1 end
GetGuildBankItemLink = function(tab, slot) assert(tab == 2 and slot == 9); return enchanted end
assert(expect("guildBank", guild, "preview", enchanted).sourceId == "2:9")

local loot = frame()
loot.hyperlink = enchanted
LootAlertSystem = {alertFramePool = pool({loot})}
expect("notifications", loot, "received", enchanted)
local bar = frame()
ActionButton1 = button(bar, 1)
ActionButton1.action = 25
GetActionInfo = function(index) assert(index == 25); return "item", 272409 end
C_TooltipInfo = {GetAction = function(slot) assert(slot == 25); return {id = 272409, hyperlink = ring} end}
expect("actions", ActionButton1, "preview", ring)

local dressing = frame()
local appearance = frame(dressing)
appearance.item = {GetItemLink = function() return ring end}
dressing.slotPool = pool({appearance})
DressUpFrame = {CustomSetDetailsPanel = dressing}
expect("dressing", appearance, "preview", ring)

local update, hooks = nil, {}
displays:AttachHooks(function(name, callback) hooks[name] = callback end,
    function(owner, name, ...) if owner then hooks[owner] = {name, ...} end end,
    function(kind) return function() update = kind end end)
hooks.EquipmentFlyout_UpdateItems()
assert(update == "flyouts" and hooks[LootAlertSystem][1] == "ShowAlert")
assert(hooks[InboxFrame][2] == "mailPreview" and hooks[dressing][2] == "dressing")
local id, link = displays:ReadTooltip("GetSendMailItem", {1})
assert(id == 272409 and link == enchanted)
assert(displays:ReadTooltip("GetSendMailItem", {"SECRET"}) == nil)
print("Passed 16 native equipment adapters, missing exact links, recycling, copy identities and control hooks")

