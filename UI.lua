local addonName = ...

BigBiSList = BigBiSList or {}
BigBiSList.addonName = addonName or BigBiSList.addonName or "BigBiSList"

local UI = {}
BigBiSList.UI = UI

UI.enhancementLabels = {all="All statuses", missingEnchant="Missing enchants", upgrade="Improvements",
    missingSupply="Missing supplies", inactive="Inactive", alternative="Available alternatives",
    bag="In bags", bank="In bank", active="Active", unknown="Unconfirmed"}
UI.enhancementStatuses = {"all","missingEnchant","upgrade","missingSupply","inactive","alternative","bag","bank","active","unknown"}

local function accountDB()
    if BigBiSList.isForever then return BigBiSList:GetAccountDB() end
    return BigBiSListDB
end

local LEVELING_PHASE_KEY = BigBiSList.levelingPhaseKey or "LEVELING"
local MAX_LEVELING_LEVEL = BigBiSList.maxLevelingLevel or 69
local ENDGAME_TAB_NAMES = BigBiSList.isForever and { "By Slot", "Enhance", "Consumables", "Wishlist", "Equipped" }
    or { "Upgrades", "By Slot", "Equipped", "Enhance", "Wishlist" }
local LEVELING_TAB_NAMES = BigBiSList.isForever and { "Gear Guide", "Enhance", "Consumables", "Wishlist", "Equipped" }
    or { "Gear Guide", "Equipped", "Wishlist" }
local TAB_NAMES = BigBiSList.isForever and { "By Slot", "Gear Guide", "Equipped", "Enhance", "Consumables", "Wishlist" }
    or { "Upgrades", "By Slot", "Gear Guide", "Equipped", "Enhance", "Wishlist", "Settings" }
local TAB_NAME_ALIASES = {
    Phase = "By Slot",
    ["BiS List"] = "By Slot",
    Gear = "Equipped",
    ["My Gear"] = "Equipped",
    Planner = "Upgrades",
    Enhancements = "Enhance",
    Leveling = "Gear Guide",
}
local TAB_DISPLAY_LABELS = {
    ["By Slot"] = "BiS List",
    ["Gear Guide"] = BigBiSList.isForever and "BiS List" or "Gear Guide",
    Equipped = "My Gear",
    Enhance = BigBiSList.isForever and "Enchants" or "Enhancements",
}
local MIN_WIDTH = 1020
local MIN_HEIGHT = 560
local DEFAULT_WIDTH = 1160
local DEFAULT_HEIGHT = 660
local DETAILS_WIDTH = 320
local CONTEXT_BAR_HEIGHT = 34
local TOOLBAR_HEIGHT = 34
local FILTER_DRAWER_HEIGHT = 104
local ROW_HEIGHT = 56
local RESIZE_SCREEN_MARGIN = 0
local COLUMN_HEADER_HEIGHT = 22
local COLUMN_GAP = 8
local RANK_COLUMN_WIDTH = 96
local HAVE_COLUMN_WIDTH = 96
local GET_COLUMN_WIDTH = 122
local ROW_HORIZONTAL_PADDING = 8
local ROW_VERTICAL_PADDING = 8
local ROW_ICON_SIZE = 32
local LIST_ROW_HEIGHT = 56
local LIST_ROW_GAP = 0
local LIST_SECTION_GAP = 6
local LIST_OVERSCAN_PIXELS = 120
local SEARCH_DEBOUNCE_SECONDS = 0.12
local LAYOUT_WIDTH_EPSILON = 0.5
local TABLE_WIDE_BREAKPOINT = 960

local OWNERSHIP_LABELS = {
    equipped = "Equipped",
    bag = "Bags",
    bank = "Bank",
    service = "No item",
    missing = "Missing",
}

local OWNERSHIP_COLORS = {
    equipped = { 0.16, 0.38, 0.18, 0.96, 0.46, 0.95, 0.48, 1 },
    bag = { 0.11, 0.23, 0.38, 0.96, 0.45, 0.68, 0.98, 1 },
    bank = { 0.28, 0.21, 0.10, 0.96, 0.96, 0.72, 0.34, 1 },
    service = { 0.23, 0.18, 0.36, 0.96, 0.74, 0.60, 0.98, 1 },
    missing = { 0.22, 0.12, 0.12, 0.96, 0.92, 0.48, 0.48, 1 },
}

local OWNERSHIP_PRIORITY = {
    missing = 0,
    bank = 1,
    bag = 2,
    equipped = 3,
}

local ENHANCEMENT_LOCATION_SORT = {
    equipped = 1,
    bag = 2,
    bank = 3,
}

local EQUIP_LOCATION_ENHANCEMENT_SLOTS = {
    INVTYPE_HEAD = { "Head" },
    INVTYPE_SHOULDER = { "Shoulder" },
    INVTYPE_CLOAK = { "Back" },
    INVTYPE_CHEST = { "Chest" },
    INVTYPE_ROBE = { "Chest" },
    INVTYPE_WRIST = { "Wrist" },
    INVTYPE_HAND = { "Hands" },
    INVTYPE_WAIST = { "Waist" },
    INVTYPE_LEGS = { "Legs" },
    INVTYPE_FEET = { "Feet" },
    INVTYPE_FINGER = { "Ring" },
    INVTYPE_WEAPON = { "Main Hand", "Off Hand", "Dual Wield" },
    INVTYPE_WEAPONMAINHAND = { "Main Hand" },
    INVTYPE_WEAPONOFFHAND = { "Off Hand", "Dual Wield" },
    INVTYPE_2HWEAPON = { "Main Hand", "Two Hand" },
    INVTYPE_SHIELD = { "Off Hand" },
    INVTYPE_HOLDABLE = { "Off Hand" },
    INVTYPE_RANGED = { "Ranged" },
    INVTYPE_RANGEDRIGHT = { "Ranged" },
    INVTYPE_THROWN = { "Ranged" },
}

local EQUIP_LOCATION_SLOT_LABELS = {
    INVTYPE_HEAD = "Head",
    INVTYPE_SHOULDER = "Shoulder",
    INVTYPE_CLOAK = "Back",
    INVTYPE_CHEST = "Chest",
    INVTYPE_ROBE = "Chest",
    INVTYPE_WRIST = "Wrist",
    INVTYPE_HAND = "Hands",
    INVTYPE_WAIST = "Waist",
    INVTYPE_LEGS = "Legs",
    INVTYPE_FEET = "Feet",
    INVTYPE_FINGER = "Ring",
    INVTYPE_WEAPON = "Weapon",
    INVTYPE_WEAPONMAINHAND = "Main Hand",
    INVTYPE_WEAPONOFFHAND = "Off Hand",
    INVTYPE_2HWEAPON = "Two Hand",
    INVTYPE_SHIELD = "Off Hand",
    INVTYPE_HOLDABLE = "Off Hand",
    INVTYPE_RANGED = "Ranged",
    INVTYPE_RANGEDRIGHT = "Ranged",
    INVTYPE_THROWN = "Ranged",
}

local ACCESS_LABELS = {
    ready = "Available now",
    quest_completed = "Quest completed",
    ready_alternate = "Available through another source",
    future = "Future phase",
    needs_rep = "Reputation required",
    needs_profession = "Profession required",
    needs_recipe = "Recipe required",
    check_prereq = "Requirements",
    unknown = "Unknown",
}

local ACCESS_BADGE_LABELS = {
    ready = "Available",
    quest_completed = "Completed",
    ready_alternate = "Available",
    future = "Future",
    needs_rep = "Reputation",
    needs_profession = "Profession",
    needs_recipe = "Recipe",
    check_prereq = "Requirements",
    unknown = "Unknown",
}

local ACCESS_DETAIL_LABELS = {
    ready = "Available now",
    quest_completed = "Quest reward unavailable",
    ready_alternate = "Available through another source",
    future = "Future phase",
    needs_rep = "Reputation required",
    needs_profession = "Profession required",
    needs_recipe = "Recipe required",
    check_prereq = "Check requirements",
    unknown = "Unknown",
}

local ACCESS_SOURCE_BADGE_LABELS = {
    crafted = "Craft",
    quest = "Quest",
    vendor = "Vendor",
    trade = "Trade/AH",
    pvp = "PvP",
    token_turnin = "Turn in",
    taught_by_item = "Formula",
    trainer = "Trainer",
    world_drop = "World drop",
    unknown = "Source",
}

local RAID_DROP_ZONES = {
    ["ahn'qiraj"] = true,
    ["black temple"] = true,
    ["blackwing lair"] = true,
    ["gruul's lair"] = true,
    ["hyjal summit"] = true,
    ["karazhan"] = true,
    ["magtheridon's lair"] = true,
    ["molten core"] = true,
    ["naxxramas"] = true,
    ["onyxia's lair"] = true,
    ["serpentshrine cavern"] = true,
    ["sunwell plateau"] = true,
    ["tempest keep"] = true,
    ["zul'aman"] = true,
    ["zul'gurub"] = true,
}

local DUNGEON_DROP_ZONES = {
    ["auchenai crypts"] = true,
    ["blackrock depths"] = true,
    ["blackrock spire"] = true,
    ["dire maul"] = true,
    ["hellfire ramparts"] = true,
    ["magisters' terrace"] = true,
    ["mana-tombs"] = true,
    ["old hillsbrad foothills"] = true,
    ["sethekk halls"] = true,
    ["shadow labyrinth"] = true,
    ["stratholme"] = true,
    ["the arcatraz"] = true,
    ["the black morass"] = true,
    ["the blood furnace"] = true,
    ["the botanica"] = true,
    ["the mechanar"] = true,
    ["the shattered halls"] = true,
    ["the slave pens"] = true,
    ["the steamvault"] = true,
    ["the underbog"] = true,
}

local ACCESS_COLORS = {
    ready = { 0.12, 0.24, 0.14, 0.96, 0.46, 0.95, 0.48, 1 },
    ready_alternate = { 0.12, 0.24, 0.14, 0.96, 0.46, 0.95, 0.48, 1 },
    future = { 0.10, 0.16, 0.26, 0.96, 0.48, 0.70, 0.96, 1 },
    needs_rep = { 0.30, 0.20, 0.08, 0.96, 0.96, 0.72, 0.34, 1 },
    needs_profession = { 0.26, 0.13, 0.13, 0.96, 0.94, 0.48, 0.48, 1 },
    needs_recipe = { 0.26, 0.13, 0.13, 0.96, 0.94, 0.48, 0.48, 1 },
    check_prereq = { 0.16, 0.18, 0.24, 0.96, 0.66, 0.78, 0.94, 1 },
    unknown = { 0.16, 0.16, 0.18, 0.96, 0.62, 0.62, 0.66, 1 },
}

local REPUTATION_STANDINGS = {
    Hated = 1,
    Hostile = 2,
    Unfriendly = 3,
    Neutral = 4,
    Friendly = 5,
    Honored = 6,
    Revered = 7,
    Exalted = 8,
}

local CLASS_COLORS = {
    Druid = { 1.00, 0.49, 0.04 },
    Hunter = { 0.67, 0.83, 0.45 },
    Mage = { 0.25, 0.78, 0.92 },
    Paladin = { 0.96, 0.55, 0.73 },
    Priest = { 1.00, 1.00, 1.00 },
    Rogue = { 1.00, 0.96, 0.41 },
    Shaman = { 0.00, 0.44, 0.87 },
    Warlock = { 0.53, 0.53, 0.93 },
    Warrior = { 0.78, 0.61, 0.43 },
}

local QUALITY_COLORS = {
    poor = { 0.62, 0.62, 0.62 },
    common = { 1.00, 1.00, 1.00 },
    uncommon = { 0.12, 1.00, 0.00 },
    rare = { 0.00, 0.44, 0.87 },
    epic = { 0.64, 0.21, 0.93 },
    legendary = { 1.00, 0.50, 0.00 },
}

local RANK_FILTER_LABELS = {
    all = "All ranks",
    bis = "BiS only",
    ranked = BigBiSList.isForever and "Guide alternatives" or "Alts only",
    situational = "Sidegrades",
    pvp = "PvP only",
    unrealistic = "Hard to obtain",
    option = "Optional",
}
local RANK_FILTER_ORDER = { "all", "bis", "ranked", "situational", "pvp", "unrealistic", "option" }
local LEVELING_RANK_FILTER_LABELS = {
    all = "All recommendation categories",
    leveling_recommended = "Recommended",
    leveling_tank_pick = "Tank pick",
    leveling_damage_focused = "Damage-focused",
    leveling_healing_focused = "Healing-focused",
}
local LEVELING_RANK_FILTER_ORDER = { "all", "leveling_recommended", "leveling_tank_pick", "leveling_damage_focused", "leveling_healing_focused" }

local OWNED_FILTER_LABELS = {
    all = "All ownership",
    missing = "Missing",
    owned = "Owned",
    equipped = "Equipped",
    bag = "Bags",
    bank = "Bank",
}
local OWNED_FILTER_ORDER = { "all", "missing", "owned", "equipped", "bag", "bank" }

local BOE_FILTER_LABELS = {
    all = "All binding",
    boe = "BoE only",
    not_boe = "Not BoE",
}
local BOE_FILTER_ORDER = { "all", "boe", "not_boe" }

local LONGEVITY_FILTER_LABELS = {
    all = "All usefulness",
    current = "Selected tier",
    future = "Later recommendations",
    long = "Beyond the next tier",
}
local LONGEVITY_FILTER_ORDER = { "all", "current", "future", "long" }

local UPGRADE_MODE_LABELS = {
    actual = "Upgrade candidates",
    candidates = "Upgrade candidates",
    higher_rated = "Higher guide rating",
    all = "All recommendations",
}
local UPGRADE_MODE_ORDER = { "candidates", "higher_rated", "all" }

local COST_FILTER_LABELS = {
    badge_justice = "Badge of Justice",
    arena_points = "Arena Points",
    honor_points = "Honor Points",
    battleground_marks = "Battleground Marks",
    tier_tokens = "Tier Tokens",
    sunmote = "Sunmote",
    other_turnins = "Other turn-ins",
}

local RANK_COLORS = {
    best = { 0.18, 0.15, 0.06, 0.96, 0.92, 0.76, 0.28, 1 },
    ranked = { 0.10, 0.18, 0.30, 0.96, 0.46, 0.68, 0.98, 1 },
    situational = { 0.18, 0.12, 0.28, 0.96, 0.76, 0.56, 0.98, 1 },
    pvp = { 0.12, 0.18, 0.30, 0.96, 0.56, 0.72, 1.00, 1 },
    hard = { 0.28, 0.12, 0.12, 0.96, 0.94, 0.48, 0.48, 1 },
    backup = { 0.14, 0.14, 0.16, 0.96, 0.58, 0.58, 0.64, 1 },
    chase_first = { 0.16, 0.26, 0.14, 0.96, 0.54, 0.92, 0.46, 1 },
    strong_targets = { 0.11, 0.22, 0.34, 0.96, 0.48, 0.72, 0.96, 1 },
    useful_backups = { 0.24, 0.18, 0.08, 0.96, 0.92, 0.72, 0.34, 1 },
    only_if_easy = { 0.14, 0.14, 0.16, 0.96, 0.58, 0.58, 0.64, 1 },
    missing = { 0.12, 0.12, 0.14, 0.92, 0.34, 0.34, 0.38, 1 },
    enhance = { 0.10, 0.18, 0.24, 0.96, 0.54, 0.82, 0.88, 1 },
    leveling = { 0.11, 0.22, 0.20, 0.96, 0.46, 0.86, 0.76, 1 },
}

local PLANNER_TIER_SECTIONS = {
    { key = "chase_first", title = "Best in slot now" },
    { key = "strong_targets", title = "Future best in slot" },
    { key = "useful_backups", title = "Alternatives" },
    { key = "only_if_easy", title = "Optional" },
}
local FOREVER_PLANNER_SECTION_TITLES = {
    ["Best in slot now"] = "Top targets",
    ["Future best in slot"] = "Plan ahead",
}

local function clamp(value, minValue, maxValue)
    if value < minValue then
        return minValue
    elseif value > maxValue then
        return maxValue
    end
    return value
end

local function lower(value)
    return string.lower(tostring(value or ""))
end

local function trim(value)
    return tostring(value or ""):gsub("^%s+", ""):gsub("%s+$", "")
end

local function rankLabelIsGeneric(label)
    local normalized = lower(trim(label))
    return normalized == "" or normalized == "bis" or normalized == "best" or normalized == "best in slot"
end

local function bisVariantLabel(data)
    if not data or data.rank_group ~= "bis" then
        return nil
    end

    local label = lower(data.rank_label)
    if rankLabelIsGeneric(label) then
        return nil
    elseif label:find("personal", 1, true) then
        return "Personal"
    elseif label:find("raid", 1, true) or label:find("group performance", 1, true) then
        return "Raid"
    elseif label:find("threat", 1, true) then
        return "Threat"
    elseif label:find("mitigation", 1, true) or label:find("mit skewed", 1, true) then
        return "Mit"
    elseif label:find("hit", 1, true) or label:find("6%", 1, true) or label:find("9%", 1, true) then
        return "Hit"
    elseif label:find("overall", 1, true) then
        return "Overall"
    elseif label:find("balanced", 1, true) then
        return "Balanced"
    elseif label:find("avoidance", 1, true) then
        return "Avoid"
    elseif label:find("defense", 1, true) or label:find("defensive", 1, true) then
        return "Defense"
    elseif label:find("stamina", 1, true) then
        return "Stam"
    elseif label:find("survivability", 1, true) then
        return "Survival"
    elseif label:find("main hand", 1, true) or string.find(label, "%f[%w]mh%f[%W]") then
        return "MH"
    elseif label:find("off hand", 1, true) or label:find("offhand", 1, true) or string.find(label, "%f[%w]oh%f[%W]") then
        return "OH"
    elseif label:find("dagger", 1, true) then
        return "Dagger"
    elseif label:find("crafted", 1, true) or label:find("crafting", 1, true) then
        return "Crafted"
    elseif label:find("haste", 1, true) then
        return "Haste"
    elseif label:find("set", 1, true) or string.find(label, "%d+p") then
        return "Set"
    elseif label:find("world boss", 1, true) then
        return "World"
    elseif label:find("pve", 1, true) then
        return "PvE"
    elseif label:find("aldor", 1, true) then
        return "Aldor"
    elseif label:find("scryer", 1, true) then
        return "Scryer"
    elseif label:find("alliance", 1, true) then
        return "Alliance"
    elseif label:find("horde", 1, true) then
        return "Horde"
    elseif label:find("demon", 1, true) or label:find("undead", 1, true) then
        return "Demons"
    elseif label:find("brutallus", 1, true) then
        return "Brutallus"
    elseif label:find("block", 1, true) then
        return "Block"
    end

    return nil
end

local function listContains(list, value)
    for _, item in ipairs(list or {}) do
        if item == value then
            return true
        end
    end
    return false
end

local function tableHasAnyEnabled(values)
    if type(values) ~= "table" then
        return false
    end

    for _, selected in pairs(values) do
        if selected then
            return true
        end
    end
    return false
end

local function selectedValuesCount(values)
    local count = 0
    if type(values) ~= "table" then
        return count
    end

    for _, selected in pairs(values) do
        if selected then
            count = count + 1
        end
    end
    return count
end

local function firstSelectedValue(values)
    if type(values) ~= "table" then
        return nil
    end

    for value, selected in pairs(values) do
        if selected then
            return value
        end
    end
    return nil
end

local function normalizeTabName(tabName)
    return TAB_NAME_ALIASES[tabName] or tabName
end

local function safeSetText(fontString, text)
    if fontString then
        fontString:SetText(text or "")
    end
end

local function appendText(parts, text)
    text = trim(text)
    if text ~= "" then
        table.insert(parts, text)
    end
end

local function classColor(className)
    local color = CLASS_COLORS[className]
    if color then
        return color[1], color[2], color[3]
    end
    return 1, 0.82, 0.28
end

local QUALITY_IDS = {poor = 0, common = 1, uncommon = 2, rare = 3, epic = 4, legendary = 5}
local function itemQualityColor(item)
    local quality = item and (tonumber(item.quality) or QUALITY_IDS[item.quality])
    if BigBiSList.isForever and quality and quality >= 0 and quality <= 5 then return BigBiSList.Widgets:GetRankColor(quality) end
    local color = item and QUALITY_COLORS[item.quality]
    if color then
        return color[1], color[2], color[3]
    end
    return 0.9, 0.9, 0.9
end

local function displayRankInfo(data, mode)
    if data and data.display_rank_label then
        local label = BigBiSList.isForever and BigBiSList:GetGuideRatingDisplay(data.display_rank_label) or data.display_rank_label
        return label, data.display_rank_kind or "backup"
    end

    if mode == "leveling" then
        return data and data.level_label or "Recommended", "leveling"
    elseif mode == "enhance" then
        return "Enhancement", "enhance"
    elseif mode == "wishlist" and data and data.priorityTier then
        return data.priorityTier, data.recommendation_tier or "only_if_easy"
    elseif not data then
        return "Optional", "backup"
    end

    local rank = tonumber(data.rank)
    if data.rank_group == "bis" then
        local variant = bisVariantLabel(data)
        return variant and ("BiS: " .. variant) or "BiS", "best"
    elseif data.rank_group == "ranked" then
        return BigBiSList.isForever and "Alternative" or "Alt", "ranked"
    elseif data.rank_group == "situational" then
        return "Sidegrade", "situational"
    elseif data.rank_group == "pvp" then
        return "PvP", "pvp"
    elseif data.rank_group == "unrealistic" then
        return "Hard", "hard"
    elseif rank and rank > 1 then
        return BigBiSList.isForever and "Alternative" or "Alt", "ranked"
    end

    return "Optional", "backup"
end

local function rankMeaning(data, mode)
    local label, kind = displayRankInfo(data, mode)
    if kind == "best" then
        if data and data.rank_label and not rankLabelIsGeneric(data.rank_label) and data.rank_label ~= label then
            return label .. ": " .. data.rank_label .. " source recommendation."
        end
        return label .. ": best-in-slot item for this slot and phase."
    elseif kind == "ranked" then
        return label .. ": ranked alternative below the best-in-slot choice."
    elseif kind == "situational" then
        return label .. ": useful for a specific fight, role, or gearing setup."
    elseif kind == "pvp" then
        return label .. ": PvP-sourced or PvP-focused item."
    elseif kind == "hard" then
        return label .. ": strong item with unusually difficult access."
    elseif kind == "chase_first" then
        return BigBiSList.isForever and (label .. " · Highest upgrade priority") or (label .. ": highest-priority available upgrade.")
    elseif kind == "strong_targets" then
        return BigBiSList.isForever and (label .. " · Priority from current and later guide ratings")
            or (label .. ": available now with later best-in-slot value.")
    elseif kind == "useful_backups" then
        return label .. ": worthwhile alt or sidegrade pickup."
    elseif kind == "enhance" then
        return label .. ": gem, enchant, or consumable recommendation."
    elseif kind == "leveling" then
        return label .. ": guide-backed leveling recommendation."
    elseif kind == "missing" then
        return label .. ": no equipped item or no matching recommendation."
    end

    return label .. ": optional pickup when better targets are not available."
end

local function contentWidth(parent, fallback)
    local width = parent and parent.GetWidth and parent:GetWidth()
    if not width or width <= 1 then
        width = fallback or 560
    end
    return math.max(260, width - 4)
end

function UI:GetTableViewportWidth(parent, fallback)
    local width = self.contentScroll and self.contentScroll.GetWidth and self.contentScroll:GetWidth()
    if not width or width <= 1 then
        width = parent and parent.GetWidth and parent:GetWidth()
    end
    if not width or width <= 1 then
        width = fallback or 560
    end
    return math.max(260, width - 4)
end

local function columnDefinition(key, label, minWidth, preferredWidth, maxWidth, growWeight, options)
    local definition = {
        key = key,
        label = label,
        minWidth = minWidth,
        preferredWidth = preferredWidth,
        maxWidth = maxWidth,
        growWeight = growWeight or 0,
    }
    for optionKey, value in pairs(options or {}) do
        definition[optionKey] = value
    end
    return definition
end

local function fixedColumn(key, label, width, options)
    return columnDefinition(key, label, width, width, width, 0, options)
end

local TABLE_COLUMN_CONFIG = {}
for _, mode in ipairs({ "planner", "phase", "leveling", "enhance", "wishlist" }) do
    local levelingRanks = BigBiSList.isForever and mode == "leveling"
    local valueKey = mode == "phase" and "rank" or (mode == "wishlist" and "expansion" or "value")
    local valueLabel = ({ phase = "Recommendation", planner = "Recommendation", wishlist = "Recommendation", leveling = "Level / benefit" })[mode] or "Benefit"
    if BigBiSList.isForever and (mode == "phase" or mode == "leveling") then
        valueKey, valueLabel = "stat_rank", mode == "leveling" and "At this level" or mode == "phase" and "Guide rank" or "Rating"
    end
    TABLE_COLUMN_CONFIG[mode] = {
        wide = {
            columnDefinition("item", mode == "enhance" and "Enhancement" or "Item", 220, 300, 480, 8),
            columnDefinition(valueKey, valueLabel, levelingRanks and 145 or 115, levelingRanks and 172 or 160, levelingRanks and 230 or 220, 3),
            columnDefinition("acquisition", BigBiSList.isForever and "Where to go" or "Source", 240, 350, 520, 7),
            fixedColumn("owned", mode == "enhance" and "Applied / owned" or "Owned", mode == "enhance" and 112 or 88),
            fixedColumn("action", "", 28),
        },
        compact = {
            columnDefinition("item", mode == "enhance" and "Enhancement" or "Item", 195, 280, 440, 8),
            columnDefinition(valueKey, valueLabel, levelingRanks and 120 or 96, levelingRanks and 148 or 136, levelingRanks and 205 or 190, 3),
            columnDefinition("acquisition", BigBiSList.isForever and "Where to go" or "Source", 152, 220, 320, 5),
            fixedColumn("owned", mode == "enhance" and "Applied / owned" or "Owned", mode == "enhance" and 112 or 88),
            fixedColumn("action", "", 28),
        },
    }
end
if BigBiSList.isForever then
    local columns = {
        columnDefinition("position", "Slot / Use", 85, 135, 200, 2),
        columnDefinition("item", "Recommended", 155, 230, 340, 5),
        columnDefinition("application", "Applied / Supply", 105, 160, 250, 3),
        columnDefinition("readiness", "Status", 92, 130, 175, 2),
        columnDefinition("route", "Source", 90, 160, 270, 3),
    }
    TABLE_COLUMN_CONFIG.enhance = {wide = columns, compact = columns}
    local phase = TABLE_COLUMN_CONFIG.phase
    table.insert(phase.wide, 3, columnDefinition("personal", "For you", 90, 112, 146, 2))
    phase.compact = {
        columnDefinition("item", "Item", 142, 260, 440, 8),
        columnDefinition("stat_rank", "Guide rank", 82, 124, 174, 3),
        columnDefinition("personal", "For you", 72, 98, 134, 2),
        columnDefinition("acquisition", "Where to go", 132, 214, 360, 5),
        fixedColumn("owned", "Owned", 80),
        fixedColumn("action", "", 28),
    }
end

function UI:GetViewColumnDefinitions(mode, compact)
    local config = TABLE_COLUMN_CONFIG[mode] or TABLE_COLUMN_CONFIG.phase
    return compact and config.compact or config.wide
end

local narrowBisColumns = {
    columnDefinition("item", "Item", 80, 230, 400, 7),
    columnDefinition("stat_rank", "Guide rank", 74, 114, 155, 3),
    fixedColumn("owned", "Owned", 54),
    fixedColumn("action", "", 28),
}

local function growColumnWidths(columns, targetKey, remaining)
    while remaining > 0 do
        local active = {}
        local totalWeight = 0
        for _, column in ipairs(columns) do
            local target = tonumber(column[targetKey]) or column.width
            local capacity = math.max(0, target - column.width)
            local weight = math.max(0, tonumber(column.growWeight) or 0)
            if capacity > 0 and weight > 0 then
                local entry = {
                    column = column,
                    capacity = capacity,
                    weight = weight,
                }
                active[#active + 1] = entry
                totalWeight = totalWeight + weight
            end
        end
        if #active == 0 or totalWeight <= 0 then
            break
        end

        local granted = 0
        local cycleRemaining = remaining
        for _, entry in ipairs(active) do
            local exact = (cycleRemaining * entry.weight) / totalWeight
            local whole = math.floor(exact)
            entry.grant = math.min(entry.capacity, whole)
            granted = granted + entry.grant
        end

        local remainderPixels = remaining - granted
        for _, entry in ipairs(active) do
            if remainderPixels <= 0 then
                break
            elseif entry.grant < entry.capacity then
                entry.grant = entry.grant + 1
                granted = granted + 1
                remainderPixels = remainderPixels - 1
            end
        end
        if granted <= 0 then
            break
        end

        for _, entry in ipairs(active) do
            entry.column.width = entry.column.width + entry.grant
        end
        remaining = remaining - granted
    end
    return remaining
end

function UI:GetTableColumnLayout(width, mode, forceCompact)
    width = tonumber(width) or 760
    local usable = math.max(260, math.floor(width - (ROW_HORIZONTAL_PADDING * 2)))
    local compact = forceCompact or usable < TABLE_WIDE_BREAKPOINT
    local normalizedMode = TABLE_COLUMN_CONFIG[mode] and mode or "phase"
    local cacheKey = normalizedMode .. ":" .. (compact and "compact" or "wide")
    self.columnLayoutCache = self.columnLayoutCache or {}
    local cached = self.columnLayoutCache[cacheKey]
    if cached and cached.usableWidth == usable then
        return cached.layout
    end

    local definitions = self:GetViewColumnDefinitions(normalizedMode, compact)
    if BigBiSList.isForever and normalizedMode == "phase" and compact then
        local needed = COLUMN_GAP * (#definitions - 1)
        for _, column in ipairs(definitions) do needed = needed + column.minWidth end
        if usable < needed then definitions = narrowBisColumns end
    end
    local columns = {}
    local minimumWidth = COLUMN_GAP * math.max(0, #definitions - 1)
    for _, definition in ipairs(definitions) do
        local column = {}
        for key, value in pairs(definition) do
            column[key] = value
        end
        column.width = column.minWidth
        columns[#columns + 1] = column
        minimumWidth = minimumWidth + column.width
    end

    local remaining = math.max(0, usable - minimumWidth)
    remaining = growColumnWidths(columns, "preferredWidth", remaining)
    remaining = growColumnWidths(columns, "maxWidth", remaining)

    local x = ROW_HORIZONTAL_PADDING
    local usedWidth = COLUMN_GAP * math.max(0, #columns - 1)
    local layout = {
        columns = columns,
        compact = compact,
        usableWidth = usable,
        signature = cacheKey .. ":" .. tostring(usable),
    }
    for _, column in ipairs(columns) do
        column.x = x
        layout[column.key] = column
        x = x + column.width + COLUMN_GAP
        usedWidth = usedWidth + column.width
    end
    layout.usedWidth = usedWidth
    layout.trailingWidth = math.max(0, usable - usedWidth)

    self.columnLayoutCache[cacheKey] = {
        usableWidth = usable,
        layout = layout,
    }
    return layout
end

function UI:GetLastCarriedBagID()
    local lastBag = NUM_TOTAL_BAG_FRAMES
    if BigBiSList.IsReadableValue(lastBag) and type(lastBag) == "number" then return lastBag end
    lastBag = NUM_BAG_SLOTS
    if BigBiSList.IsReadableValue(lastBag) and type(lastBag) == "number" then return lastBag end
    return 4
end

local function getContainerNumSlotsSafe(bag)
    local ok, result
    if C_Container and C_Container.GetContainerNumSlots then
        ok, result = pcall(C_Container.GetContainerNumSlots, bag)
    elseif GetContainerNumSlots then
        ok, result = pcall(GetContainerNumSlots, bag)
    end
    if ok and BigBiSList.IsReadableValue(result) and type(result) == "number" and result >= 0 then
        return result, true
    end
    return 0, false
end

local function getContainerItemIDSafe(bag, slot)
    local ok, result
    if C_Container and C_Container.GetContainerItemID then
        ok, result = pcall(C_Container.GetContainerItemID, bag, slot)
        if ok and (not issecretvalue or not issecretvalue(result)) then
            return result, true
        end
    elseif GetContainerItemID then
        ok, result = pcall(GetContainerItemID, bag, slot)
        if ok and (not issecretvalue or not issecretvalue(result)) then
            return result, true
        end
    end
    return nil, false
end

local function getContainerItemLinkSafe(bag, slot)
    local ok, result
    if C_Container and C_Container.GetContainerItemLink then
        ok, result = pcall(C_Container.GetContainerItemLink, bag, slot)
        if ok and (not issecretvalue or not issecretvalue(result)) then
            return result, true
        end
    elseif GetContainerItemLink then
        ok, result = pcall(GetContainerItemLink, bag, slot)
        if ok and (not issecretvalue or not issecretvalue(result)) then
            return result, true
        end
    end
    return nil, false
end

function UI.SupplyCount(bag, slot, id, info)
    local catalog = BigBiSListData and BigBiSListData.foreverEnhancements
    if not id or not catalog or not catalog.consumables[tostring(id)] then return end
    if not info and C_Container and C_Container.GetContainerItemInfo then
        local ok, result = pcall(C_Container.GetContainerItemInfo, bag, slot)
        if ok and BigBiSList.IsReadableValue(result) then info = result end
    end
    if type(info) ~= "table" or not BigBiSList.IsReadableValue(info.itemID) or info.itemID ~= id then return end
    local count = info.stackCount
    if BigBiSList.IsReadableValue(count) and type(count) == "number" and count > 0 and count % 1 == 0 then return count end
end

local function containerSlotReader(bag, previous)
    local getter = BigBiSList.isForever and C_Container and C_Container.GetContainerItemInfo
    return function(slot)
        if getter and (not previous or previous[slot]) then
            local ok, info = pcall(getter, bag, slot)
            if ok and BigBiSList.IsReadableValue(info) and type(info) == "table" then
                local id, link = info.itemID, info.hyperlink
                if BigBiSList.IsReadableValue(id) and type(id) == "number"
                    and BigBiSList.IsReadableValue(link) and type(link) == "string"
                    and tonumber(link:match("item:(%d+)")) == id then return id, true, link, true, id, UI.SupplyCount(bag, slot, id, info) end
            end
            -- Use the split readers for the rest of an empty or partially readable batch.
            if (C_Container.GetContainerItemID or GetContainerItemID)
                and (C_Container.GetContainerItemLink or GetContainerItemLink) then getter = nil end
        end
        local id, readable = getContainerItemIDSafe(bag, slot)
        local link, linkReadable = getContainerItemLinkSafe(bag, slot)
        return id, readable, link, linkReadable, nil, UI.SupplyCount(bag, slot, id)
    end
end

local function ownedItemGUID(bag, slot, location)
    local api = C_Item and C_Item.GetItemGUID
    if not api or not ItemLocation then return nil end
    local borrowed = location
    if not location then
        local ok
        if bag ~= nil and ItemLocation.CreateFromBagAndSlot then
            ok, location = pcall(ItemLocation.CreateFromBagAndSlot, ItemLocation, bag, slot)
        elseif bag == nil and ItemLocation.CreateFromEquipmentSlot then
            ok, location = pcall(ItemLocation.CreateFromEquipmentSlot, ItemLocation, slot)
        end
        if not ok then return nil end
    end
    local hasGUID, guid = pcall(api, location)
    if hasGUID and BigBiSList.IsReadableValue(guid) and type(guid) == "string" and guid ~= "" then return guid end
    if borrowed and not hasGUID then return ownedItemGUID(bag, slot) end
end

function UI:GetStorageItemGUID(bag, slot, location)
    return ownedItemGUID(bag, slot, location)
end

local function getInventorySlotInfo(slotDefinition)
    local lookup = C_PaperDollInfo and C_PaperDollInfo.GetInventorySlotInfo or GetInventorySlotInfo
    if lookup and slotDefinition.inventorySlotName then
        local ok, slotId, texture = pcall(lookup, slotDefinition.inventorySlotName)
        if ok and BigBiSList.IsReadableValue(slotId) and type(slotId) == "number" then
            return slotId, BigBiSList.IsReadableValue(texture) and texture or nil
        end
    end
    return slotDefinition.inventorySlotId
end

local function getInventoryItemLinkSafe(slotId)
    if GetInventoryItemLink and slotId then
        local ok, itemLink = pcall(GetInventoryItemLink, "player", slotId)
        if ok and (not issecretvalue or not issecretvalue(itemLink)) then
            return itemLink
        end
    end
    return nil
end

function UI:GetItemInfo(itemId)
    local api = BigBiSList.isForever and C_Item and C_Item.GetItemInfo or GetItemInfo
    if not api then return nil end
    if not BigBiSList.isForever then return api(itemId) end
    local ok, name, link, quality, itemLevel, requiredLevel, className, subclassName, count, equipLocation, icon, sellPrice = pcall(api, itemId)
    if ok and BigBiSList.IsReadableValue(name) and BigBiSList.IsReadableValue(link)
        and BigBiSList.IsReadableValue(quality) and BigBiSList.IsReadableValue(equipLocation)
        and BigBiSList.IsReadableValue(icon) then
        return name, link, quality, itemLevel, requiredLevel, className, subclassName, count, equipLocation, icon,
            BigBiSList.IsReadableValue(sellPrice) and sellPrice or nil
    end
end

local function getItemEquipLocation(itemId)
    local instant = BigBiSList.isForever and C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
    if instant and itemId then
        local ok, _, _, _, equipLocation = pcall(instant, itemId)
        if ok and (not issecretvalue or not issecretvalue(equipLocation)) and equipLocation ~= nil then return equipLocation end
    end
    if itemId then
        local ok, _, _, _, _, _, _, _, _, equipLocation = pcall(UI.GetItemInfo, UI, itemId)
        if ok then return equipLocation end
    end
    return nil
end

local function parseItemLinkEnhancements(itemLink, onlyEnhanced)
    local itemString = itemLink and string.match(itemLink, "item:([^|%]]+)")
    if not itemString then
        return nil
    end

    -- A bare ID or five empty modifier fields cannot contain an applied
    -- enchant or gem. The full reader remains available for bag and bank IDs.
    if onlyEnhanced and (itemString:match("^%d+:0*:0*:0*:0*:0*:") or itemString:match("^%d+$")) then return end
    local nextField = string.gmatch(itemString .. ":", "([^:]*):")
    local itemId, enchantId = nextField(), nextField()
    local parsed = {
        item_id = tonumber(itemId),
        enchant_id = tonumber(enchantId),
        gem_ids = {},
    }
    if not parsed.item_id then
        return nil
    end
    if parsed.enchant_id == 0 then
        parsed.enchant_id = nil
    end
    for _ = 1, 4 do
        local field = nextField()
        local gemId = tonumber(field)
        if gemId and gemId > 0 then
            table.insert(parsed.gem_ids, gemId)
        end
    end
    return parsed
end

local function itemNameFromLink(itemLink)
    return itemLink and string.match(itemLink, "%[([^%]]+)%]") or nil
end

local function enhancementSlotsContain(slots, slotName)
    if not slotName or slotName == "" then
        return true
    end

    for _, candidate in ipairs(slots or {}) do
        if candidate == slotName then
            return true
        end
    end
    return false
end

local function enhancementSlotsForEquipLocation(equipLocation)
    return EQUIP_LOCATION_ENHANCEMENT_SLOTS[equipLocation] or {}
end

local function slotLabelForEquipLocation(equipLocation)
    return EQUIP_LOCATION_SLOT_LABELS[equipLocation]
end

local function ownershipStateLabel(state)
    if state == "unknown" then return "Unknown" end
    if state == "bank" and BigBiSList.isForever then return "In bank · Last visit" end
    return OWNERSHIP_LABELS[state or "missing"] or OWNERSHIP_LABELS.missing
end

local function accessStateLabel(state)
    return ACCESS_LABELS[state or "unknown"] or ACCESS_LABELS.unknown
end

local function accessDetailLabel(state)
    return ACCESS_DETAIL_LABELS[state or "unknown"] or ACCESS_DETAIL_LABELS.unknown
end

local function accessSourceBadgeLabel(option)
    if not option then
        return nil
    end

    local sourceType = option.source_type or "unknown"
    if sourceType == "drop" then
        local zone = lower(option.zone)
        if RAID_DROP_ZONES[zone] then
            return "Raid drop"
        elseif DUNGEON_DROP_ZONES[zone] then
            return "Dungeon drop"
        end
        return "Drop"
    elseif sourceType == "trade" and option.label == "Trade enchant service" then
        return "Enchanter"
    end

    return ACCESS_SOURCE_BADGE_LABELS[sourceType] or ACCESS_SOURCE_BADGE_LABELS.unknown
end

local function ownedFilterLabel(ownedState)
    return OWNED_FILTER_LABELS[ownedState or "all"] or ownershipStateLabel(ownedState)
end

local function boeFilterLabel(boe)
    return BOE_FILTER_LABELS[boe or "all"] or tostring(boe or "All binding")
end

local function longevityFilterLabel(longevity)
    return LONGEVITY_FILTER_LABELS[longevity or "all"] or tostring(longevity or "All usefulness")
end

local function upgradeModeLabel(upgradeMode)
    return UPGRADE_MODE_LABELS[upgradeMode or "candidates"] or tostring(upgradeMode or "Upgrade candidates")
end

local function upgradeComparisonText(data)
    if data and data.comparison and data.comparison.explanation then
        return data.comparison.explanation
    end
    if BigBiSList.isForever or not data or not data.upgrade_state or data.upgrade_state == "not_upgrade" then
        return nil
    end

    local slotText = data.upgrade_compared_slot or data.slot or "slot"
    local comparedText
    if data.upgrade_compared_name then
        comparedText = data.upgrade_compared_name
        if data.upgrade_compared_rank_label and data.upgrade_compared_rank_label ~= "" then
            comparedText = comparedText .. " (" .. data.upgrade_compared_rank_label .. ")"
        end
        if data.upgrade_compared_state then
            comparedText = comparedText .. " in " .. ownershipStateLabel(data.upgrade_compared_state)
        end
    else
        comparedText = "empty " .. slotText
    end

    if data.upgrade_state == "owned_upgrade" then
        return "Owned upgrade over " .. comparedText
    end
    return "Upgrade over " .. comparedText
end

local function requirementSummary(requirement)
    if not requirement then
        return "Unknown prerequisite"
    elseif requirement.type == "reputation" then
        return (requirement.standing or "Required") .. " with " .. (requirement.reputation or "unknown faction")
    elseif requirement.type == "profession" then
        local text = requirement.profession or "Profession"
        if requirement.skill then
            text = text .. " " .. tostring(requirement.skill)
        end
        return text
    elseif requirement.type == "profession_specialization" then
        return requirement.specialization or "Profession specialization"
    elseif requirement.type == "recipe_known" then
        return "Known recipe: " .. (requirement.spell_name or ("Spell " .. tostring(requirement.spell_id or "")))
    elseif requirement.type == "faction_choice" then
        return "Faction choice: " .. table.concat(requirement.choices or {}, " / ")
    elseif requirement.raw_text and requirement.raw_text ~= "" then
        return requirement.raw_text
    end
    return requirement.type or "Prerequisite"
end

local function requirementLineKey(state, requirement)
    return accessStateLabel(state) .. " - " .. requirementSummary(requirement)
end

local function appendRequirementLine(lines, seen, state, requirement)
    local key = requirementLineKey(state, requirement)
    if seen[key] then
        return
    end
    seen[key] = true
    table.insert(lines, key)
end

local function isCheckOnlyRequirement(requirement)
    if not requirement then
        return false
    elseif requirement.type == "unknown_text" or requirement.type == "source_access" then
        return true
    elseif requirement.type == "reputation" then
        return trim(requirement.reputation) == "" or not (tonumber(requirement.standing_rank) or REPUTATION_STANDINGS[requirement.standing or ""])
    elseif requirement.type == "profession" then
        return trim(requirement.profession) == ""
    elseif requirement.type == "recipe_known" then
        return not tonumber(requirement.spell_id)
    elseif requirement.type == "faction_choice" then
        return not requirement.choices or #requirement.choices == 0
    end
    return false
end

local function isBlockingAccessState(state)
    return state == "needs_recipe" or state == "needs_profession" or state == "needs_rep"
end

local FACTION_NAME_ALIASES = {
    ["classic - cenarion circle"] = "Cenarion Circle",
    ["keepers of time"] = "Keepers of Time",
    ["the keepers of time"] = "Keepers of Time",
    ["kurenai"] = "Kurenai",
    ["the kurenai"] = "Kurenai",
    ["scale of the sands"] = "The Scale of the Sands",
    ["the scale of the sands"] = "The Scale of the Sands",
    ["the scales of the sand"] = "The Scale of the Sands",
    ["mag'har"] = "The Mag'har",
    ["the mag'har"] = "The Mag'har",
    ["the maghar"] = "The Mag'har",
    ["the shat'tar"] = "The Sha'tar",
}

local function splitFactionNames(factionName)
    local names = {}
    for part in string.gmatch(tostring(factionName or ""), "[^/]+") do
        local name = trim(part)
        if name ~= "" then
            table.insert(names, name)
        end
    end
    return names
end

local function cacheReputationStanding(accessState, factionName, standing)
    local readable = BigBiSList.IsReadableValue
    if not (accessState and readable(factionName) and type(factionName) == "string" and factionName ~= ""
        and readable(standing)) then return end
    local rank = tonumber(standing)
    if not rank then return end
    accessState.reputations = accessState.reputations or {}
    accessState.reputations[lower(factionName)] = rank
end

local function collectReputationState()
    local accessState = {reputations = {}}
    local readable = BigBiSList.IsReadableValue
    local api = C_Reputation
    if BigBiSList.isForever and api and api.GetNumFactions and api.GetFactionDataByIndex then
        local ok, count = pcall(api.GetNumFactions)
        if ok and readable(count) and type(count) == "number" then
            for index = 1, count do
                local read, faction = pcall(api.GetFactionDataByIndex, index)
                if read and readable(faction) and type(faction) == "table" then
                    cacheReputationStanding(accessState, faction.name, faction.reaction)
                end
            end
            return accessState.reputations
        end
    end
    if GetNumFactions and GetFactionInfo then
        local ok, count = pcall(GetNumFactions)
        if ok and readable(count) and type(count) == "number" then
            for index = 1, count do
                local read, name, _, standing = pcall(GetFactionInfo, index)
                if read then cacheReputationStanding(accessState, name, standing) end
            end
        end
    end
    return accessState.reputations
end

local function getSingleFactionStandingRank(factionName, accessState)
    if not factionName or factionName == "" then return end
    local names = {trim(factionName)}
    local alias = FACTION_NAME_ALIASES[lower(factionName)]
    if alias and alias ~= names[1] then names[#names + 1] = alias end
    local function find(standings)
        for _, name in ipairs(names) do
            if standings[lower(name)] then return standings[lower(name)] end
        end
    end
    if accessState and accessState.reputations then
        local known = find(accessState.reputations)
        if known then return known end
    end
    if C_Reputation and C_Reputation.GetFactionDataByName then
        local readable = BigBiSList.IsReadableValue
        for _, name in ipairs(names) do
            local ok, data = pcall(C_Reputation.GetFactionDataByName, name)
            if ok and readable(data) and type(data) == "table" then
                local standing = readable(data.reaction) and data.reaction or data.standingID
                if readable(standing) and tonumber(standing) then
                    cacheReputationStanding(accessState, name, standing)
                    cacheReputationStanding(accessState, data.name, standing)
                    return tonumber(standing)
                end
            end
        end
    end
    if GetFactionInfoByName then
        for _, name in ipairs(names) do
            local ok, _, _, standing = pcall(GetFactionInfoByName, name)
            if ok and BigBiSList.IsReadableValue(standing) and tonumber(standing) then
                cacheReputationStanding(accessState, name, standing)
                return tonumber(standing)
            end
        end
    end
    if not (accessState and accessState.reputationRosterRead) then
        local standings = collectReputationState()
        if accessState then
            accessState.reputationRosterRead = true
            accessState.reputations = accessState.reputations or {}
            for name, standing in pairs(standings) do accessState.reputations[name] = standing end
        end
        return find(standings)
    end
end

local function getFactionStandingRank(factionName, accessState)
    local bestStanding
    for _, name in ipairs(splitFactionNames(factionName)) do
        local standing = getSingleFactionStandingRank(name, accessState)
        if standing and (not bestStanding or standing > bestStanding) then
            bestStanding = standing
        end
    end
    local rating = BigBiSList.ForeverGearRating
    if rating and rating.RecordSavedInput then rating:RecordSavedInput("standings", factionName, bestStanding or false) end
    return bestStanding
end


local function getPlayerSide()
    if UnitFactionGroup then
        local ok, side = pcall(UnitFactionGroup, "player")
        if ok and (side == "Alliance" or side == "Horde") then
            return side
        end
    end
    return nil
end

local function collectProfessionState()
    local professions = {}
    if not GetProfessions or not GetProfessionInfo then
        return professions
    end

    -- A secondary profession can be present after an empty primary slot.
    local professionSlots = { GetProfessions() }
    for _, professionIndex in pairs(professionSlots) do
        if professionIndex then
            local name, _, rank = GetProfessionInfo(professionIndex)
            if name and name ~= "" then
                professions[lower(name)] = {
                    name = name,
                    skill = rank or 0,
                }
            end
        end
    end
    return professions
end

local function isSpellKnownSafe(spellId)
    if not spellId then
        return false
    end
    if BigBiSList.isForever and C_SpellBook and C_SpellBook.IsSpellKnown then
        local ok, known = pcall(C_SpellBook.IsSpellKnown, spellId)
        if ok and BigBiSList.IsReadableValue(known) and type(known) == "boolean" then return known end
    end
    if IsSpellKnown then
        local ok, known = pcall(IsSpellKnown, spellId)
        if ok and known then
            return true
        end
    end
    if IsPlayerSpell then
        local ok, known = pcall(IsPlayerSpell, spellId)
        if ok and known then
            return true
        end
    end
    return false
end

local function ensureSpecialFrame(frameName)
    if not UISpecialFrames then
        return
    end
    if not listContains(UISpecialFrames, frameName) then
        table.insert(UISpecialFrames, frameName)
    end
end

local function tableCount(values)
    local count = 0
    for _ in pairs(values or {}) do
        count = count + 1
    end
    return count
end

local function firstSpecName(specs)
    if specs and specs[1] then
        return specs[1].name
    end
    return nil
end

local function phaseExists(phaseKey)
    if phaseKey == LEVELING_PHASE_KEY then
        return true
    end
    for _, key in ipairs(BigBiSList:GetPhaseOrder()) do
        if key == phaseKey then
            return true
        end
    end
    return false
end

-- Navigation lists all phases. Forever rankings use only the selected endgame phase.
function UI:GetRankingPhases(phase)
    if BigBiSList.isForever and phase and phase ~= LEVELING_PHASE_KEY and phaseExists(phase) then
        return { phase }
    end
    return BigBiSList:GetPhaseOrder()
end

local function phaseIndex(phaseKey)
    for index, key in ipairs(BigBiSList:GetPhaseOrder()) do
        if key == phaseKey then
            return index
        end
    end
    return 999
end

local function phaseLabelList(phases)
    local labels = {}
    for _, phaseKey in ipairs(BigBiSList:GetPhaseOrder()) do
        if phases and phases[phaseKey] then
            table.insert(labels, BigBiSList:GetPhaseDisplayName(phaseKey))
        end
    end
    return table.concat(labels, ", ")
end

function UI:GetSelection()
    return self.settingsSelection or BigBiSList:GetCharacterDB().selection
end

-- Item presentation can browse a different role without changing character navigation.
function UI:GetItemContext()
    return self.slotComparison or self:GetSelection()
end

function UI:GetBisPurpose(selection)
    local purposes = self:GetViewState("By Slot").purposes or {}
    local rating = BigBiSList.ForeverGearRating
    if not rating then return "damage", "Damage" end
    return rating:GetEndgamePurpose(selection.class, selection.spec,
        purposes[tostring(selection.class) .. "/" .. tostring(selection.spec)])
end

function UI:GetBrowsePurposes(selection)
    local state = self:GetViewState(self:IsRaidTier() and "By Slot" or selection.tab)
    local key = selection.class .. "/" .. selection.spec
    state.comparisonPurposes = state.comparisonPurposes or {}
    state.comparisonPurposes[key] = state.comparisonPurposes[key] or {}
    return state.comparisonPurposes[key]
end

function UI:SetBrowsePurpose(value)
    local selected = self:GetBrowsePurposes(self:GetSelection())
    if value == "__clear" then
        for id in pairs(selected) do selected[id] = nil end
    elseif value ~= "__empty" then
        selected[value] = not selected[value] or nil
    end
    if self:IsRaidTier() then
        local selection = self:GetSelection()
        local state = self:GetViewState("By Slot")
        state.purposes = state.purposes or {}
        local profile = selection.class.."/"..selection.spec
        state.purposes[profile] = selectedValuesCount(selected)==1 and firstSelectedValue(selected) or nil
        BigBiSList:RefreshTooltipPlayerContext()
        if BigBiSList.ScheduleItemTooltipRefresh then BigBiSList:ScheduleItemTooltipRefresh() end
        self:Invalidate("query","raid purposes")
        self:ScheduleRefresh(nil,"raid purposes")
        return
    end
    self:RefreshListChoice("comparison purposes")
end

function UI:SetBisPurpose(id)
    local comparison = self.slotComparison
    local selection = comparison and comparison.compact and comparison or self:GetSelection()
    local state = self:GetViewState("By Slot")
    local purpose, label = BigBiSList.ForeverGearRating:GetEndgamePurpose(selection.class, selection.spec, id)
    if self:GetBisPurpose(selection)==purpose and (not self:IsRaidTier() or self:GetRaidBrowsePurpose(selection)==purpose) then return end
    if self:IsRaidTier() then
        local selected=self:GetBrowsePurposes(selection)
        for key in pairs(selected) do selected[key]=nil end
        selected[purpose]=true
    end
    state.purposes = state.purposes or {}
    state.purposes[selection.class .. "/" .. selection.spec] = purpose
    if self:IsRaidTier() then
        BigBiSList:RefreshTooltipPlayerContext()
        if BigBiSList.ScheduleItemTooltipRefresh then BigBiSList:ScheduleItemTooltipRefresh() end
    end
    self:Invalidate("query", "pre-raid purpose")
    if selection == comparison then
        comparison.purpose, comparison.purposeLabel, comparison.filters.purpose = purpose, label, purpose
        comparison.originNeedsRefresh = true
        self:RenderSlotComparison(true)
        return
    end
    self:ScheduleRefresh(nil, "pre-raid purpose")
end

function UI:GetItemContextFilters()
    local comparison = self.slotComparison
    if comparison then
        if comparison.statRank then
            if comparison.filters then return comparison.filters end
            return { class = comparison.class, level = comparison.level, _leveling = comparison.phase == LEVELING_PHASE_KEY,
                race = BigBiSList:GetPlayerRaceName(), faction = BigBiSList:GetPlayerFactionName() }
        end
        return {}
    end
    return self:GetFilters()
end

local function copyStateValues(values)
    local result = {}
    for key, value in pairs(values or {}) do
        result[key] = type(value) == "table" and copyStateValues(value) or value
    end
    return result
end

function UI:GetFilters(viewName)
    if self:GetViewKey(viewName) == "settings" then
        viewName = self.settingsReturnTab or self.lastWorkspaceTab or (self:IsLevelingMode() and "Gear Guide" or "Upgrades")
    end
    local state = self:GetViewState(viewName)
    if type(state.filters) ~= "table" then
        local defaults = BigBiSList.defaults and BigBiSList.defaults.char and BigBiSList.defaults.char.filters
        state.filters = copyStateValues(defaults or BigBiSList:GetCharacterDB().filters)
        state.filters.includeEarlier = self:GetViewKey(viewName) == "upgrades"
    end
    if state.filters.includeEarlier == nil then state.filters.includeEarlier = self:GetViewKey(viewName) == "upgrades" end
    return state.filters
end

local function sortedKeys(values)
    local keys = {}
    for key in pairs(values or {}) do
        table.insert(keys, key)
    end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    return keys
end

function UI:IsLevelingMode()
    local selection = self:GetSelection() or {}
    return selection.mode == "leveling" or selection.phase == LEVELING_PHASE_KEY
end

function UI:GetEffectivePhaseKey()
    if BigBiSList.GetEffectivePhaseKey then
        return BigBiSList:GetEffectivePhaseKey(self:GetSelection())
    end
    return self:IsLevelingMode() and LEVELING_PHASE_KEY or (self:GetSelection().phase or "PR")
end

function UI:IsRaidTier()
    return BigBiSList.isForever and self:GetEffectivePhaseKey() == "raid-1"
end

function UI:GetActiveTabNames()
    return self:IsLevelingMode() and LEVELING_TAB_NAMES or ENDGAME_TAB_NAMES
end

function UI:GetViewKey(tabName)
    tabName = normalizeTabName(tabName or (self:GetSelection() or {}).tab)
    if BigBiSList.isForever and tabName == "Upgrades" then return "bisList" end
    if tabName == "Upgrades" then
        return "upgrades"
    elseif tabName == "By Slot" then
        return "bisList"
    elseif tabName == "Gear Guide" then
        return "gearGuide"
    elseif tabName == "Equipped" then
        return "myGear"
    elseif tabName == "Enhance" then
        return "enhancements"
    elseif tabName == "Wishlist" then
        return "wishlist"
    end
    return "settings"
end

function UI:GetViewState(tabName)
    local char = BigBiSList:GetCharacterDB()
    char.viewState = char.viewState or {}
    -- Resolve the same selection once for the tab, phase and filters. A
    -- settings preview still takes precedence over the character's tab.
    local selection = self.settingsSelection or char.selection
    local key = self:GetViewKey(tabName or selection.tab)
    local phase = BigBiSList.isForever and BigBiSList:GetEffectivePhaseKey(selection)
    if phase == LEVELING_PHASE_KEY and key == "enhancements" then
        if not char.viewState.levelingEnhancements then
            char.viewState.levelingEnhancements = copyStateValues(BigBiSList.defaults.char.viewState.enhancements)
        end
        return char.viewState.levelingEnhancements
    end
    if phase == "raid-1" then
        local state = BigBiSList:GetViewState(key)
        if state then return state end
    end
    char.viewState[key] = char.viewState[key] or {}
    return char.viewState[key]
end

function UI:ViewSupportsFilters(tabName)
    tabName = normalizeTabName(tabName or (self:GetSelection() or {}).tab)
    return tabName == "Upgrades"
        or tabName == "By Slot"
        or tabName == "Gear Guide"
        or tabName == "Enhance"
        or tabName == "Wishlist"
end

function UI:ViewSupportsInspector(tabName)
    return normalizeTabName(tabName or (self:GetSelection() or {}).tab) ~= "Settings"
end

function UI:ValidateSelection()
    BigBiSList:EnsureDatabase()

    local index = BigBiSList:GetClassSpecIndex()
    local char = BigBiSList:GetCharacterDB()
    local selection = char.selection
    local className = selection.class
    local specName = selection.spec
    local phaseKey = selection.phase
    local tabName = normalizeTabName(selection.tab)
    local detectedPhase = BigBiSList.GetCurrentPhaseKey and BigBiSList:GetCurrentPhaseKey() or nil

    if not index.specsByClass[className] then
        className = index.classNames[1]
    end

    local specs = index.specsByClass[className] or {}
    local specFound = false
    for _, spec in ipairs(specs) do
        if spec.name == specName then
            specFound = true
            break
        end
    end
    if not specFound then
        specName = firstSpecName(specs)
    end

    if not phaseExists(detectedPhase) then
        detectedPhase = "PR"
    end

    if phaseKey == LEVELING_PHASE_KEY and BigBiSList.supportsLeveling then
        selection.mode = "leveling"
        phaseKey = detectedPhase
    elseif not phaseExists(phaseKey) then
        phaseKey = detectedPhase
    end
    char.lastDetectedPhase = detectedPhase
    if BigBiSList.ApplyDetectedPlayerLevel then
        BigBiSList:ApplyDetectedPlayerLevel()
    end

    local activeTabs = self:GetActiveTabNames()
    if tabName ~= "Settings" and not listContains(activeTabs, tabName) then
        tabName = (selection.mode == "leveling") and "Gear Guide" or "Upgrades"
    end

    BigBiSList:SetSelection(className, specName, phaseKey, tabName)
end

function UI:AddOwnedInventoryItem(owned, itemId, itemLink, location, slotDefinition, guid, sourceId)
    itemId = tonumber(itemId) or (itemLink and tonumber(itemLink:match("item:(%d+)")))
    if not itemId then return end
    if BigBiSList.isForever then
        owned.variants = owned.variants or {}
        owned.variantUnknownItems = owned.variantUnknownItems or {}
        local variantId = BigBiSList:GetItemVariantIdFromLink(itemLink)
        if not variantId and itemLink and BigBiSList.ForeverGearRating and not BigBiSList.ForeverGearRating:IsUnresolvedVariant(itemId) then
            variantId = tostring(itemId)
        end
        if variantId then
            local state = location == "bags" and "bag" or location
            if (OWNERSHIP_PRIORITY[state] or 0) > (OWNERSHIP_PRIORITY[owned.variants[variantId]] or 0) then
                owned.variants[variantId] = state
            end
        elseif not itemLink or (BigBiSList.ForeverGearRating and BigBiSList.ForeverGearRating:IsUnresolvedVariant(itemId)) then
            owned.variantUnknownItems[itemId] = true
        end
        if itemLink and BigBiSList.ForeverGearRating then
            owned.gearStatLinks = owned.gearStatLinks or {}
            local existing = owned.gearStatLinks[itemLink]
            if not existing or (location == "equipped" and existing.state ~= "equipped") then
                owned.gearStatLinks[itemLink] = {
                    item_id = itemId, item_link = itemLink, state = location == "bags" and "bag" or location,
                }
            end
        end
        if location == "bags" and owned.gearCopies then
            owned.gearCopies[#owned.gearCopies + 1] = {
                item_id = itemId, item_link = itemLink, state = "bag", guid = guid, sourceId = sourceId,
            }
        end
    end
    local item = BigBiSList.GetItemData and BigBiSList:GetItemData(itemId)
    local entry = owned.inventoryItems[itemId] or { item_id = itemId, locations = {} }
    owned.inventoryItems[itemId] = entry
    entry.item_link = entry.item_link or itemLink
    entry.name = entry.name or itemNameFromLink(itemLink)
    if not entry.item_link or not entry.name then
        local ok, cachedName, cachedLink = pcall(UI.GetItemInfo, UI, itemId)
        local presentation = self.itemPresentationCache and self.itemPresentationCache[itemId]
        entry.item_link = entry.item_link or (ok and cachedLink) or (presentation and presentation.link)
        entry.name = entry.name or (ok and cachedName) or (presentation and presentation.name) or (item and item.name)
    end
    entry.equip_location = entry.equip_location or getItemEquipLocation(itemId)
    entry.inventory_slot = item and item.inventory_slot or entry.inventory_slot
    entry.locations[location] = true
    if slotDefinition then
        entry.slots = entry.slots or {}
        for _, slot in ipairs(slotDefinition.slots or {}) do
            if not listContains(entry.slots, slot) then table.insert(entry.slots, slot) end
        end
    end
    if ((entry.equip_location == nil and not entry.inventory_slot) or not entry.name or not entry.item_link)
        and not (self.ownedItemMetadataResolved and self.ownedItemMetadataResolved[itemId]) then
        self.pendingItemLoads = self.pendingItemLoads or {}
        local pending = self.pendingItemLoads[itemId] or { subscribers = {} }
        self.pendingItemLoads[itemId] = pending
        pending.ownedMetadata = true
        self:RequestItemPresentation(itemId)
    end
end

-- A closed bank describes the last visit. A link identifies an exact roll and
-- enchant, but only an instance ID or a simultaneous count proves a second copy.
function UI:AddForeverBankItems(owned, bank, addEnhancedItem, checkpoint)
    local rating = BigBiSList.ForeverGearRating
    local byGUID, bankItems, counts, entries = {}, {}, {}, {}
    for index, link in ipairs(bank.links or {}) do
        if checkpoint then checkpoint() end
        local id = type(link) == "string" and tonumber(link:match("item:(%d+)"))
        if id then
            bankItems[id] = true
            local key = rating:GetOwnedCopyKey(id, link)
            counts[key] = counts[key] or {total = 0, anonymous = 0, moved = 0}
            entries[#entries + 1] = {item_id = id, item_link = link, state = "bank", key = key,
                guid = bank.guids and bank.guids[index], sourceId = bank.locations and bank.locations[index]}
        end
    end
    local function carried(entry)
        if entry.guid then byGUID[entry.guid] = true end
        local count = bankItems[entry.item_id] and entry.item_link
            and counts[rating:GetOwnedCopyKey(entry.item_id, entry.item_link)]
        if count then
            count.total = count.total + 1
            if not entry.guid then count.anonymous = count.anonymous + 1 end
        end
    end
    for _, entry in pairs(owned.equippedSlots) do
        if checkpoint then checkpoint() end
        carried(entry)
    end
    for _, entry in ipairs(owned.gearCopies) do
        if checkpoint then checkpoint() end
        carried(entry)
    end
    for _, entry in ipairs(entries) do
        if checkpoint then checkpoint() end
        if entry.guid and byGUID[entry.guid] then
            entry.withdrawn = true
            counts[entry.key].moved = counts[entry.key].moved + 1
        end
    end
    if self.freshBankSnapshot == bank and self.personalBankOpen and not owned.inventoryIncomplete then
        bank.carriedAtScan = {}
        for key, count in pairs(counts) do
            if count.total > 0 then bank.carriedAtScan[key] = count.total end
        end
        self.freshBankSnapshot = nil
    end
    for key, count in pairs(counts) do
        count.overlap = count.total - count.moved - (bank.carriedAtScan and bank.carriedAtScan[key] or 0)
    end
    -- Pair unmatched bank IDs with anonymous carried copies first. Anonymous
    -- bank rows can then match either kind of carried copy.
    for _, entry in ipairs(entries) do
        local count = counts[entry.key]
        if entry.guid and not entry.withdrawn and count.overlap > 0 and count.anonymous > 0 then
            entry.withdrawn = true
            count.overlap, count.anonymous = count.overlap - 1, count.anonymous - 1
        end
    end
    for _, entry in ipairs(entries) do
        if checkpoint then checkpoint() end
        local count = counts[entry.key]
        if not entry.guid and count.overlap > 0 then
            count.overlap = count.overlap - 1
        elseif not entry.withdrawn then
            entry.key = nil
            owned.gearCopies[#owned.gearCopies + 1] = entry
            owned[entry.item_id] = owned[entry.item_id] or "bank"
            self:AddOwnedInventoryItem(owned, entry.item_id, entry.item_link, "bank")
            addEnhancedItem(entry.item_link, "bank", "Bank")
        end
    end
end

local function bankRecordsKey(bank)
    local fields = {tostring(bank and bank.scanned)}
    if bank and bank.quantities then
        for i in ipairs(bank.links or {}) do
            if bank.quantities[i] then fields[#fields+1] = i.."="..bank.quantities[i] end
        end
    end
    for _, values in ipairs({bank and bank.links or {}, bank and bank.locations or {}, bank and bank.guids or {}}) do
        for _, value in ipairs(values) do fields[#fields + 1] = tostring(value) end
        fields[#fields + 1] = "/"
    end
    return table.concat(fields, "\031")
end

function UI:BuildOwnedItems(equippedOnly, progress, previous, dirty, checkpoint)
    self:CountPerformance("ownershipBuilds")
    checkpoint = checkpoint or BigBiSList.ForeverGearRating and BigBiSList.ForeverGearRating:GetWorkCheckpoint()
    local char = BigBiSList:GetCharacterDB()
    local bankCache = not BigBiSList.isForever and char.bankCache
    local statBank = not equippedOnly and BigBiSList.isForever and char.bankCache.scanned and char.bankCache
    local snapshot = statBank or bankCache
    if not dirty or dirty.equipment == true or dirty.bags == true or equippedOnly or not previous
        or not previous.carriedSlots or previous.equippedOnly or previous.inventoryIncomplete and not dirty.visibleRecovery then
        previous = nil
    else
        -- A batched event can widen either scope while this worker is suspended.
        dirty = copyStateValues(dirty)
    end
    local lastBag = equippedOnly and -1 or (BigBiSList.isForever and self:GetLastCarriedBagID() or 4)
    if progress then progress.completed, progress.total = 0, lastBag + 2 + (statBank and 1 or 0) end

    local owned = {
        equippedSlots = {},
        locationKeys = {},
        locationReadability = {},
        carriedSlots = BigBiSList.isForever and {} or nil,
        bankRecordsKey = bankRecordsKey(char.bankCache),
        unreadableEquipmentSlots = {},
        enhancementItems = {},
        inventoryItems = {},
        bankScanned = snapshot and snapshot.scanned or false,
        bankUpdatedAt = snapshot and snapshot.updatedAt or "",
        bankLinkCount = snapshot and snapshot.links and #snapshot.links or 0,
        gearCopies = BigBiSList.ForeverGearRating and {} or nil,
        inventoryIncomplete = BigBiSList.isForever and not GetInventoryItemID or false,
    }

    local function addEnhancedItem(itemLink, state, locationLabel, slotDefinition)
        local parsed = parseItemLinkEnhancements(itemLink, true)
        if not parsed or not parsed.enchant_id and #parsed.gem_ids == 0 then return end

        local equipLocation = getItemEquipLocation(parsed.item_id)
        local slots = slotDefinition and slotDefinition.slots or enhancementSlotsForEquipLocation(equipLocation)
        table.insert(owned.enhancementItems, {
            item_id = parsed.item_id,
            item_link = itemLink,
            enchant_id = parsed.enchant_id,
            gem_ids = parsed.gem_ids,
            state = state,
            location_label = locationLabel,
            slot = slotDefinition and slotDefinition.label or slotLabelForEquipLocation(equipLocation),
            slot_key = slotDefinition and slotDefinition.key or nil,
            slots = slots,
            equip_location = equipLocation,
        })
    end

    for _, slotDefinition in ipairs(BigBiSList:GetEquipmentSlotDefinitions()) do
        if checkpoint then checkpoint() end
        local slotId = getInventorySlotInfo(slotDefinition)
        local location = "equipment:" .. (slotId or slotDefinition.key)
        local readable, itemId, itemLink, guid
        if previous and not (dirty.equipment and dirty.equipment[slotId]) then
            local prior = previous.equippedSlots[slotDefinition.key]
            readable = previous.locationReadability[location]
            if prior then itemId, itemLink, guid = prior.item_id, prior.item_link, prior.guid end
        else
            if GetInventoryItemID and slotId then
                local ok, value = pcall(GetInventoryItemID, "player", slotId)
                readable = ok and BigBiSList.IsReadableValue(value)
                if readable and type(value) == "number" and value > 0 then itemId = value end
            end
            if itemId or not readable then itemLink = getInventoryItemLinkSafe(slotId) end
            if not readable and itemLink then itemId = tonumber(itemLink:match("item:(%d+)")) end
            if itemId and owned.gearCopies then guid = ownedItemGUID(nil, slotId) end
        end
        owned.locationKeys[location] = tostring(itemId or "") .. "/" .. tostring(itemLink or "")
        owned.locationReadability[location] = not not (readable or itemId)
        if itemId then
            owned[itemId] = "equipped"
            owned.equippedSlots[slotDefinition.key] = {
                item_id = itemId,
                item_link = itemLink,
                slotId = slotId,
                slot = slotDefinition.label,
                guid = guid,
            }
            self:AddOwnedInventoryItem(owned, itemId, itemLink, "equipped", slotDefinition)
            addEnhancedItem(itemLink, "equipped", "Equipped", slotDefinition)

            if slotDefinition.key == "MainHand" and getItemEquipLocation(itemId) == "INVTYPE_2HWEAPON" then
                owned.equippedTwoHand = true
            end
        elseif not readable then
            owned.unreadableEquipmentSlots[slotDefinition.key] = true
            if BigBiSList.isForever then owned.inventoryIncomplete = true end
        end
    end

    local rating = BigBiSList.ForeverGearRating
    if rating then
        local temporary, signature, delay = rating:ReadTemporaryWeaponEnchants(owned.equippedSlots)
        owned.temporaryWeaponSignature = signature
        if delay and GetTime then owned.temporaryWeaponCheckAt = GetTime() + delay end
        for key, enchant in pairs(temporary) do
            owned.equippedSlots[key].temporaryEnchant = enchant
        end
    end
    if rating and BigBiSList:DetectPlayerClass() == "Hunter" then
        local containers, signature, unavailable = rating:ReadRangedContainers(owned.equippedSlots.Ranged)
        owned.rangedContainerSignature, owned.rangedContainersUnavailable = signature, unavailable
        for key, entry in pairs(containers) do
            owned[entry.item_id], owned.equippedSlots[key] = "equipped", entry
            self:AddOwnedInventoryItem(owned, entry.item_id, entry.item_link, "equipped", {slots = {"Quiver"}})
        end
    end

    if progress then self:AdvanceUpdateProgress(progress) end
    for bag = 0, lastBag do
        local numSlots, bagReadable = getContainerNumSlotsSafe(bag)
        owned.locationKeys["bag:" .. bag] = numSlots
        owned.locationReadability["bag:" .. bag] = not not bagReadable
        if BigBiSList.isForever and not bagReadable then owned.bagsIncomplete = true end

        local priorBag = previous and previous.carriedSlots[bag]
        local dirtyBag = previous and dirty.bags and dirty.bags[bag]
        local reuse = priorBag and not dirtyBag and bagReadable
            and previous.locationKeys["bag:" .. bag] == numSlots
        local readSlot = not reuse and containerSlotReader(bag, priorBag)
        local contents = owned.carriedSlots and (reuse and priorBag or {})
        if contents then owned.carriedSlots[bag] = contents end
        for slot = 1, numSlots do
            if checkpoint then checkpoint() end
            local location = bag .. ":" .. slot
            local itemId, slotReadable, itemLink, guid, linkReadable, linkId, quantity
            local reuseSlot = reuse or priorBag and type(dirtyBag) == "table" and not dirtyBag[slot]
                and previous.locationKeys["bag:" .. bag] == numSlots
            if reuseSlot then
                local prior = priorBag[slot]
                quantity = prior and prior.quantity
                slotReadable = previous.locationReadability[location]
                if prior then itemId, itemLink, guid = prior.item_id, prior.item_link, prior.guid end
            else
                itemId, slotReadable, itemLink, linkReadable, linkId, quantity = readSlot(slot)
                if owned.gearCopies and itemLink then guid = ownedItemGUID(bag, slot) end
            end
            linkId = linkId or itemLink and tonumber(itemLink:match("item:(%d+)"))
            if BigBiSList.isForever and not itemId then itemId = linkId end
            -- A typed carried record already retains the exact link and ID.
            if not contents then
                owned.locationKeys[location] = tostring(itemId or "") .. "/" .. tostring(itemLink or "")
            end
            local complete = reuseSlot and slotReadable or not reuseSlot and
                (itemId and linkId == itemId or not itemId and slotReadable and linkReadable)
            owned.locationReadability[location] = not not complete
            if BigBiSList.isForever and not complete then owned.bagsIncomplete = true end
            if itemId and not owned[itemId] then
                owned[itemId] = "bag"
            end
            if contents and not reuse and (itemId or itemLink) then
                contents[slot] = {item_id = itemId, item_link = itemLink, guid = guid, quantity = quantity}
            end
            if itemId or itemLink then
                self:AddOwnedInventoryItem(owned, itemId, itemLink, "bags", nil, guid, location)
                addEnhancedItem(itemLink, "bag", "Bags")
            end
        end
        if progress then self:AdvanceUpdateProgress(progress) end
    end
    if equippedOnly then owned.bagsIncomplete = true end
    if owned.bagsIncomplete then owned.inventoryIncomplete = true end
    owned.equippedOnly = equippedOnly or nil

    if bankCache and bankCache.items then
        for itemIdText in pairs(bankCache.items) do
            local itemId = tonumber(itemIdText)
            if itemId and not owned[itemId] then
                owned[itemId] = "bank"
            end
            self:AddOwnedInventoryItem(owned, itemId, nil, "bank")
        end
    end
    if bankCache and bankCache.links then
        for _, itemLink in ipairs(bankCache.links) do
            local parsed = parseItemLinkEnhancements(itemLink)
            self:AddOwnedInventoryItem(owned, parsed and parsed.item_id, itemLink, "bank")
            addEnhancedItem(itemLink, "bank", "Bank")
        end
    end

    if statBank and owned.gearCopies then
        self:AddForeverBankItems(owned, statBank, addEnhancedItem, checkpoint)
        if progress then self:AdvanceUpdateProgress(progress) end
    end

    return owned
end

function UI:GetOwnedSnapshot()
    local character = BigBiSList:GetCharacterDB()
    if self.ownedCharacter and self.ownedCharacter ~= character then
        self.currentOwned, self.initialOwnershipScan = nil, nil
    end
    self.ownedCharacter = character
    if self.currentOwned then return self.currentOwned end

    local rating = BigBiSList.ForeverGearRating
    local checkpoint = rating and rating:GetWorkCheckpoint()
    local owned
    if checkpoint then
        local scan = self.initialOwnershipScan
        if not scan then
            scan = coroutine.create(function() return self:BuildOwnedItems(nil, nil, nil, nil, coroutine.yield) end)
            self.initialOwnershipScan = scan
        end
        -- A remembered view and a visible refresh can both need the first scan.
        while self.initialOwnershipScan == scan and not self.currentOwned do
            local ok, result = coroutine.resume(scan)
            if not ok or coroutine.status(scan) == "dead" then
                self.initialOwnershipScan = nil
                if not ok then error(result, 0) end
                owned = result
                break
            end
            if checkpoint then checkpoint() end
        end
        if not owned then
            if self.currentOwned then self.initialOwnershipScan = nil; return self.currentOwned end
            return self:GetOwnedSnapshot()
        end
    else
        -- A synchronous caller cannot finish another consumer's parked scan.
        self.initialOwnershipScan = nil
        owned = self:BuildOwnedItems()
    end
    self.currentOwned = owned
    self:ScheduleWornReference(owned)
    self:ScheduleTemporaryWeaponCheck(owned, owned.temporaryWeaponCheckAt)
    return owned
end

function UI:BuildAccessState()
    self:CountPerformance("accessBuilds")
    return {
        professions = collectProfessionState(),
        reputations = collectReputationState(),
        reputationRosterRead = true,
        playerSide = getPlayerSide(),
        playerRace = BigBiSList.GetPlayerRaceName and BigBiSList:GetPlayerRaceName(),
    }
end

function UI:ValidatePreparedPageDependencies(page, checkpoint, options)
    if page.progression ~= self:GetProgressionCacheKey() then return false end
    if type(page.quests) ~= "table" or type(page.recipes) ~= "table" or type(page.standings) ~= "table" then return false end
    for id, previous in pairs(page.quests or {}) do
        if type(id) ~= "number" or type(previous) ~= "string" then return false end
        if checkpoint then checkpoint() end
        if options and not options.current() then return false end
        local state, ready = self:GetAcquisitionQuestState(id)
        if state .. "/" .. tostring(ready) ~= previous then return false end
    end
    for spell, known in pairs(page.recipes or {}) do
        if type(spell) ~= "number" or type(known) ~= "boolean" then return false end
        if checkpoint then checkpoint() end
        if isSpellKnownSafe(spell) ~= known then return false end
        if self.currentAccess then
            self.currentAccess.checkedRecipes = self.currentAccess.checkedRecipes or {}
            self.currentAccess.checkedRecipes[spell] = known
        end
    end
    local access = {reputations = {}}
    for name, standing in pairs(page.standings) do
        if type(name) ~= "string" then return false end
        if checkpoint then checkpoint() end
        if (getFactionStandingRank(name, access) or false) ~= standing then return false end
    end
    return BigBiSList.ForeverGearRating:ValidateSavedNative(page, checkpoint, options)
end

function UI:GuideAccessChanged(event)
    local previous = self.currentAccess
    if not previous then return true end
    if event == "SPELLS_CHANGED" then
        for spell, known in pairs(previous.checkedRecipes or {}) do
            if isSpellKnownSafe(spell) ~= known then return true end
        end
        return false
    end
    if event == "UPDATE_FACTION" then
        local standings = collectReputationState()
        for name, value in pairs(standings) do if previous.reputations[name] ~= value then return true end end
        local access = {reputations = standings, reputationRosterRead = true}
        for name, value in pairs(previous.reputations) do
            if not standings[name] and getSingleFactionStandingRank(name, access) ~= value then return true end
        end
    else
        local professions = collectProfessionState()
        for name, value in pairs(professions) do
            if not previous.professions[name] or value.skill ~= previous.professions[name].skill then return true end
        end
        for name in pairs(previous.professions) do if not professions[name] then return true end end
    end
    return false
end

function UI:EvaluateRequirement(requirement, accessState)
    if not requirement then
        return "unknown"
    end

    accessState = accessState or self.currentAccess or self:BuildAccessState()

    if isCheckOnlyRequirement(requirement) then
        return "check_prereq"
    end

    if requirement.type == "reputation" then
        local requiredRank = tonumber(requirement.standing_rank) or REPUTATION_STANDINGS[requirement.standing or ""] or 0
        local currentRank = getFactionStandingRank(requirement.reputation, accessState)
        if not currentRank then
            return "unknown"
        elseif currentRank < requiredRank then
            return "needs_rep"
        end
        return "ready"
    elseif requirement.type == "profession" then
        local profession = accessState.professions and accessState.professions[lower(requirement.profession)]
        local requiredSkill = tonumber(requirement.skill) or 0
        if not profession or (profession.skill or 0) < requiredSkill then
            return "needs_profession"
        end
        return "ready"
    elseif requirement.type == "profession_specialization" then
        local profession = accessState.professions and accessState.professions[lower(requirement.profession)]
        if not profession then
            return "needs_profession"
        end
        return "check_prereq"
    elseif requirement.type == "recipe_known" then
        local known = isSpellKnownSafe(requirement.spell_id)
        if requirement.spell_id then
            accessState.checkedRecipes = accessState.checkedRecipes or {}
            accessState.checkedRecipes[requirement.spell_id] = known
            local rating = BigBiSList.ForeverGearRating
            if rating and rating.RecordSavedInput then rating:RecordSavedInput("recipes", requirement.spell_id, known) end
        end
        if not known then
            return "needs_recipe"
        end
        return "ready"
    elseif requirement.type == "faction_choice" then
        for _, faction in ipairs(requirement.choices or {}) do
            local standing = getFactionStandingRank(faction, accessState)
            if standing and standing > 4 then
                return "ready"
            end
        end
        return "needs_rep"
    elseif requirement.type == "source_access" then
        return "check_prereq"
    end

    return "unknown"
end

function UI:GetAccessStatus(data)
    return self:GetAccessEvaluation(data).status
end

function UI:EvaluateRequirementList(requirements, accessState)
    accessState = accessState or self.currentAccess or self:BuildAccessState()

    if not requirements or #requirements == 0 then
        return { status = "ready" }
    end

    local firstBlockerState
    local firstBlockerRequirement
    local firstCheckRequirement
    local firstUnknownRequirement

    for _, requirement in ipairs(requirements) do
        local state = self:EvaluateRequirement(requirement, accessState)
        if isBlockingAccessState(state) and not firstBlockerState then
            firstBlockerState = state
            firstBlockerRequirement = requirement
        elseif state == "check_prereq" then
            firstCheckRequirement = firstCheckRequirement or requirement
        elseif state == "unknown" then
            firstUnknownRequirement = firstUnknownRequirement or requirement
        end
    end

    if firstBlockerState then
        return {
            status = firstBlockerState,
            blockingRequirement = firstBlockerRequirement,
        }
    elseif firstCheckRequirement then
        return {
            status = "check_prereq",
            checkRequirement = firstCheckRequirement,
        }
    elseif firstUnknownRequirement then
        return {
            status = "unknown",
            unknownRequirement = firstUnknownRequirement,
        }
    end

    return { status = "ready" }
end

local function optionMatchesPlayerSide(option, accessState)
    local playerSide = accessState and accessState.playerSide
    local optionSide = option and option.side
    return not playerSide or not optionSide or optionSide == "Both" or optionSide == playerSide
end

local function optionHasZone(option, zone)
    if not option or not zone or zone == "" then
        return false
    end

    if option.zone == zone then
        return true
    end

    for _, optionZone in ipairs(option.zones or {}) do
        if optionZone == zone then
            return true
        end
    end

    return false
end

local function optionMatchesSourceFilter(option, sourceType)
    if not sourceType or sourceType == "all" then
        return true
    end

    return option
        and (option.source_filter_key == sourceType or option.source_type == sourceType)
end

local function optionMatchesAnySelectedSourceType(option, selectedSourceTypes)
    if not tableHasAnyEnabled(selectedSourceTypes) then
        return true
    end

    for sourceType, selected in pairs(selectedSourceTypes or {}) do
        if selected and optionMatchesSourceFilter(option, sourceType) then
            return true
        end
    end
    return false
end

local function optionMatchesZoneFilter(option, zone)
    if not zone or zone == "all" then
        return true
    end

    return optionHasZone(option, zone)
end

local function optionMatchesAnySelectedZone(option, selectedZones)
    if not tableHasAnyEnabled(selectedZones) then
        return true
    end

    for zone, selected in pairs(selectedZones or {}) do
        if selected and optionHasZone(option, zone) then
            return true
        end
    end
    return false
end

local function optionHasCost(option, costKey)
    if not option or not costKey or costKey == "" then
        return false
    end

    for _, optionCostKey in ipairs(option.cost_keys or {}) do
        if optionCostKey == costKey then
            return true
        end
    end
    return false
end

local function optionMatchesCostFilter(option, costKey)
    if not costKey or costKey == "all" then
        return true
    end
    return optionHasCost(option, costKey)
end

local function optionMatchesAnySelectedCost(option, selectedCosts)
    if not tableHasAnyEnabled(selectedCosts) then
        return true
    end

    for costKey, selected in pairs(selectedCosts or {}) do
        if selected and optionHasCost(option, costKey) then
            return true
        end
    end
    return false
end

local function optionHasVendor(option, vendorKey)
    if not option or not vendorKey or vendorKey == "" then
        return false
    end
    return option.vendor_key == vendorKey
end

local function optionMatchesVendorFilter(option, vendorKey)
    if not vendorKey or vendorKey == "all" then
        return true
    end
    return optionHasVendor(option, vendorKey)
end

local function optionMatchesAnySelectedVendor(option, selectedVendors)
    if not tableHasAnyEnabled(selectedVendors) then
        return true
    end

    for vendorKey, selected in pairs(selectedVendors or {}) do
        if selected and optionHasVendor(option, vendorKey) then
            return true
        end
    end
    return false
end

local function optionHasReputation(option, reputation)
    if not option or not reputation or reputation == "" then
        return false
    end

    for _, optionReputation in ipairs(option.reputations or {}) do
        if optionReputation == reputation then
            return true
        end
    end
    return false
end

local function optionMatchesReputationFilter(option, reputation)
    if not reputation or reputation == "all" then
        return true
    end
    return optionHasReputation(option, reputation)
end

local function optionMatchesAnySelectedReputation(option, selectedReputations)
    if not tableHasAnyEnabled(selectedReputations) then
        return true
    end

    for reputation, selected in pairs(selectedReputations or {}) do
        if selected and optionHasReputation(option, reputation) then
            return true
        end
    end
    return false
end

local function isReportedOnlyAccessOption(option)
    return type(option) == "table" and option.vendor_details_status == "reported_only"
end

local function optionIsPhaseAvailable(option, selectedPhaseIndex)
    if not selectedPhaseIndex then
        return true
    end
    if BigBiSList.IsAccessOptionPhaseAvailable then
        return BigBiSList:IsAccessOptionPhaseAvailable(option, selectedPhaseIndex)
    end
    return option and (option.acquisitionPhaseIndex or phaseIndex(option.acquisition_phase or "PR")) <= selectedPhaseIndex
end

local function optionMatchesActiveSourceContext(option, filters, selectedPhaseIndex, phaseKey)
    if not filters or isReportedOnlyAccessOption(option) then
        return false
    end

    local hasSourceFilter = filters.sourceType and filters.sourceType ~= "all"
        or tableHasAnyEnabled(filters.sourceTypes)
    local hasZoneFilter = filters.zone and filters.zone ~= "all"
        or tableHasAnyEnabled(filters.zones)
    local hasCostFilter = filters.cost and filters.cost ~= "all"
        or tableHasAnyEnabled(filters.costs)
    local hasVendorFilter = filters.vendor and filters.vendor ~= "all"
        or tableHasAnyEnabled(filters.vendors)
    local hasReputationFilter = filters.reputation and filters.reputation ~= "all"
        or tableHasAnyEnabled(filters.reputations)
    if not hasSourceFilter and not hasZoneFilter and not hasCostFilter and not hasVendorFilter and not hasReputationFilter then
        return false
    end

    if BigBiSList.GetAccessOptionFilterMatch then
        local phase = phaseKey or (BigBiSList:GetPhaseOrder() or {})[selectedPhaseIndex]
        return BigBiSList:GetAccessOptionFilterMatch(option, filters, phase) ~= nil
    end

    return optionIsPhaseAvailable(option, selectedPhaseIndex)
        and optionMatchesSourceFilter(option, filters.sourceType)
        and optionMatchesAnySelectedSourceType(option, filters.sourceTypes)
        and optionMatchesZoneFilter(option, filters.zone)
        and optionMatchesAnySelectedZone(option, filters.zones)
        and optionMatchesCostFilter(option, filters.cost)
        and optionMatchesAnySelectedCost(option, filters.costs)
        and optionMatchesVendorFilter(option, filters.vendor)
        and optionMatchesAnySelectedVendor(option, filters.vendors)
        and optionMatchesReputationFilter(option, filters.reputation)
        and optionMatchesAnySelectedReputation(option, filters.reputations)
end

function UI:EvaluateAccessOption(option, accessState)
    if BigBiSList.isForever and BigBiSList.AccessOptionMatchesCharacter then
        local selection = self:GetItemContext() or {}
        local leveling = self:IsLevelingMode()
        if not BigBiSList:AccessOptionMatchesCharacter(option, {
            faction = accessState.playerSide, race = accessState.playerRace, class = selection.class,
            level = leveling and (selection.level or BigBiSList:GetSelectedLevelingLevel()) or nil, _leveling = leveling,
        }) then return {status = "unavailable", option = option} end
        local source = option and option.source
        local quest = source and (source.quest_id or (source.entity_type == "quest" and source.entity_id))
        if quest and source.type == "quest" and not source.guide_quest_reference and source.repeatable ~= true and self.GetAcquisitionQuestState
            and self:GetAcquisitionQuestState(quest) == "Completed" then
            return {status = "quest_completed", option = option}
        end
    end
    local evaluation = self:EvaluateRequirementList(option and option.requirements, accessState)
    evaluation.option = option
    return evaluation
end

function UI:GetAccessEvaluation(data, target)
    local phaseKey = target and target.phase or self.slotComparison and self.slotComparison.phase
        or (data and data.expansion_summary and data.content_phase) or self:GetEffectivePhaseKey()
    local selectedPhaseIndex = BigBiSList.GetAvailabilityPhaseIndex
        and BigBiSList:GetAvailabilityPhaseIndex(phaseKey) or phaseIndex(phaseKey)
    local progressionKey = tostring((BigBiSListData or {}).active_schedule) .. ":" .. tostring(phaseKey) .. ":" .. tostring(selectedPhaseIndex)
        .. ":" .. (self.slotComparison and "comparison" or "workspace")
    local cache
    if target then
        target.accessEvaluations = target.accessEvaluations or {}
        cache = target.accessEvaluations
    else
        if self.currentAccessEvaluationContext ~= progressionKey then
            self.currentAccessEvaluationCache = nil
            self.currentAccessEvaluationContext = progressionKey
        end
        self.currentAccessEvaluationCache = self.currentAccessEvaluationCache or {}
        cache = self.currentAccessEvaluationCache
    end
    if data and cache[data] then return cache[data] end
    self.currentAccess = self.currentAccess or self:BuildAccessState()
    local accessState = target and target.access or self.currentAccess
    local filters = target and target.filters or self:GetItemContextFilters()
    local options = data and BigBiSList:GetRowAccessOptions(data)
    local preferredOption = data and (data.matched_access_option or (data.acquisition_display and data.acquisition_display.option))
    local sourceLevel = data and data.leveling and BigBiSList:GetLevelingSourceGate(data.acquisition_display)
    local liveLevel = sourceLevel and BigBiSList:GetDetectedPlayerLevel()
    local published = BigBiSList.isForever and data and data.published_pick

    if options and #options > 0 then
        local optionEvaluations = {}
        local primaryEvaluation
        local firstEvaluation
        local firstReadyEvaluation
        local reportedEvaluation
        local contextEvaluation
        local preferredEvaluation
        local market = data.targetVerdict and BigBiSList:GetGuideMarket(accessState.playerSide)

        for _, option in ipairs(options) do
            local allowedMarket = not data.targetVerdict or option.source_type ~= "trade"
                or BigBiSList:IsGuideMarketRoute(option, market) or data.exactLookup and option == preferredOption
            if allowedMarket and optionMatchesPlayerSide(option, accessState) then
                local evaluation = self:EvaluateAccessOption(option, accessState)
                if option == preferredOption and liveLevel and sourceLevel > liveLevel then
                    evaluation.status = "future"
                    evaluation.level = sourceLevel
                end
                if not optionIsPhaseAvailable(option, selectedPhaseIndex) then
                    local nextPhase
                    if BigBiSList.GetAccessOptionNextAvailablePhase then
                        nextPhase = BigBiSList:GetAccessOptionNextAvailablePhase(option, selectedPhaseIndex)
                    elseif (option.acquisitionPhaseIndex or phaseIndex(option.acquisition_phase or "PR")) > selectedPhaseIndex then
                        nextPhase = option.acquisitionPhaseIndex or phaseIndex(option.acquisition_phase)
                    end
                    evaluation.status = nextPhase and "future" or "unavailable"
                end
                local preRaidEligible = phaseKey ~= "PR" or not BigBiSList.IsPreRaidAccessOption
                    or BigBiSList:IsPreRaidAccessOption(option, selectedPhaseIndex)
                local guideMatch, applicable
                if published and evaluation.status ~= "unavailable" then
                    guideMatch = BigBiSList:GetAccessOptionFilterMatch(option, filters, phaseKey, true, data.class)
                    applicable = guideMatch or BigBiSList:GetAccessOptionFilterMatch(option,
                        {faction = accessState.playerSide, race = accessState.playerRace}, phaseKey, true, data.class)
                end
                if not published or applicable then table.insert(optionEvaluations, evaluation) end

                local partial = isReportedOnlyAccessOption(option) or option.is_inferred_trade_option
                    or option.source and option.source.guide_reported
                if published and partial and evaluation.status == "ready" then
                    evaluation.status = "unknown"
                elseif not published and preferredOption == option and evaluation.status == "ready"
                    and data.acquisition_display and data.acquisition_display.status == "unknown" then
                    evaluation.status = "unknown"
                    preferredEvaluation = evaluation
                end
                if published and guideMatch and partial then
                    reportedEvaluation = reportedEvaluation or evaluation
                    if preferredOption == option then preferredEvaluation = evaluation end
                end
                if (published and guideMatch and not partial
                    or not published and not isReportedOnlyAccessOption(option) and preRaidEligible)
                    and evaluation.status ~= "unavailable" then
                    firstEvaluation = firstEvaluation or evaluation
                    if option.is_primary and not primaryEvaluation then
                        primaryEvaluation = evaluation
                    end
                    if evaluation.status == "ready" and not firstReadyEvaluation then
                        firstReadyEvaluation = evaluation
                    end
                    if preferredOption and option == preferredOption then
                        preferredEvaluation = evaluation
                    end
                    if optionMatchesActiveSourceContext(option, filters, selectedPhaseIndex, phaseKey) then
                        if not contextEvaluation
                            or (evaluation.status == "ready" and contextEvaluation.status ~= "ready") then
                            contextEvaluation = evaluation
                        end
                    end
                end
            end
        end

        local selectedEvaluation = primaryEvaluation or firstEvaluation or reportedEvaluation
        local status = selectedEvaluation and selectedEvaluation.status or "unknown"
        local contextMatched = false

        if preferredEvaluation and (not published or not firstReadyEvaluation or preferredEvaluation.status == "ready"
            or data.acquisition_display and data.acquisition_display.search_match) then
            selectedEvaluation = preferredEvaluation
            status = preferredEvaluation.status
            contextMatched = true
        elseif contextEvaluation then
            selectedEvaluation = contextEvaluation
            status = contextEvaluation.status
            if status == "ready" and contextEvaluation.option and not contextEvaluation.option.is_primary then
                status = "ready_alternate"
            end
            contextMatched = true
        elseif primaryEvaluation and primaryEvaluation.status == "ready" then
            selectedEvaluation = primaryEvaluation
            status = "ready"
        elseif firstReadyEvaluation then
            selectedEvaluation = firstReadyEvaluation
            status = (firstReadyEvaluation.option and firstReadyEvaluation.option.is_primary) and "ready" or "ready_alternate"
        end
        if status == "quest_completed" then
            if firstReadyEvaluation then
                selectedEvaluation, status, contextMatched = firstReadyEvaluation, "ready_alternate", false
            elseif reportedEvaluation then
                selectedEvaluation, status, contextMatched = reportedEvaluation, reportedEvaluation.status, false
            end
        end

        local future = preferredEvaluation and selectedEvaluation == preferredEvaluation
            and data.acquisition_display
            and data.acquisition_display.future == true
        if future then
            status = "future"
        elseif status == "ready" and selectedEvaluation and selectedEvaluation.option and not selectedEvaluation.option.is_primary then
            status = "ready_alternate"
        end

        local result = {
            status = status,
            optionEvaluation = selectedEvaluation,
            options = optionEvaluations,
            context_matched = contextMatched,
            future = future and true or false,
        }
        if data then cache[data] = result end
        return result
    end

    local flatEvaluation = self:EvaluateRequirementList(data and data.requirements, accessState)
    local result = {
        status = flatEvaluation.status,
        optionEvaluation = flatEvaluation,
    }
    if data then cache[data] = result end
    return result
end

function UI:GetAccessBadgeLabel(state, data)
    if state == "ready" or state == "ready_alternate" then
        if data and data.ready_access_label and data.ready_access_label ~= "" then
            return data.ready_access_label
        end

        local evaluation = self:GetAccessEvaluation(data)
        local optionEvaluation = evaluation and evaluation.optionEvaluation
        local option = optionEvaluation and optionEvaluation.option
        return accessSourceBadgeLabel(option) or ACCESS_BADGE_LABELS[state] or ACCESS_BADGE_LABELS.unknown
    end

    return ACCESS_BADGE_LABELS[state] or ACCESS_BADGE_LABELS.unknown
end

function UI:GetAccessHelpText(evaluation, data)
    if evaluation and evaluation.status == "ready" and data and data.ready_access_detail and data.ready_access_detail ~= "" then
        return data.ready_access_detail
    end

    return self:GetAccessBlockingReason(evaluation)
end

function UI:GetAccessOptionDisplayText(option)
    if not option then
        return nil
    end

    if option.source_summary and option.source_summary ~= "" then
        return option.source_summary
    end
    return option.label
end

local SELLER_SOURCE_TYPES = {
    vendor = true,
    pvp = true,
    token_turnin = true,
}

local function isSellerAccessOption(option)
    if type(option) ~= "table" then
        return false
    end
    return option.is_vendor_purchase == true
        or SELLER_SOURCE_TYPES[option.source_type] == true
        or trim(option.vendor_label) ~= ""
end

local function sellerDetailKey(option)
    if not isSellerAccessOption(option) then
        return nil
    end

    local vendor = trim(option.vendor_key or option.vendor_label)
    local area = trim(option.location_area or option.zone)
    local cost = trim(option.cost_summary)
    return lower(vendor) .. "\031" .. lower(area) .. "\031" .. lower(cost)
end

function UI:GetSellerDetailLines(option, omitSourceItems)
    if BigBiSList.GetAccessOptionDetailFields then
        local fields = BigBiSList:GetAccessOptionDetailFields(option)
        if type(fields) == "table" and #fields > 0 then
            local lines = {}
            for _, field in ipairs(fields) do
                local value = trim(field.value)
                local note = trim(field.note)
                if note ~= "" and lower(note) ~= lower(value) then
                    value = value .. " - " .. note
                end
                if not omitSourceItems or (field.key ~= "token_source" and field.key ~= "quest_starter_source") then
                    table.insert(lines, tostring(field.label or field.key or "Detail") .. ": " .. value)
                end
            end
            return lines, option.vendor_details_status
        end
    end
    if not isSellerAccessOption(option) then
        return nil
    end

    local vendor = trim(option.vendor_label)
    local area = trim(option.location_area or option.zone)
    local locationNote = trim(option.location_note)
    local cost = trim(option.cost_summary)

    if locationNote ~= "" and lower(locationNote) ~= lower(area) then
        area = area ~= "" and (area .. " - " .. locationNote) or locationNote
    end

    -- A visible fallback is more honest than silently omitting an incomplete
    -- imported detail. Canonical validation should keep purchase routes complete.
    local missing = "Unavailable in committed source data"
    return {
        "Vendor: " .. (vendor ~= "" and vendor or missing),
        "Area: " .. (area ~= "" and area or missing),
        "Cost: " .. (cost ~= "" and cost or missing),
    }, option.vendor_details_status
end

local function dedupeSellerOptions(options, seen)
    local deduped = {}
    seen = seen or {}
    for _, option in ipairs(options or {}) do
        local key = sellerDetailKey(option)
        if key and not seen[key] then
            seen[key] = true
            table.insert(deduped, option)
        end
    end
    return deduped, seen
end

function UI:GetRowSellerDisplayGroups(data, selectedOption, target)
    local groups
    if BigBiSList.GetRowSellerGroups then
        local phaseKey = target and target.phase or data and data.expansion_summary and data.content_phase or self:GetEffectivePhaseKey()
        local applicable
        if data and data.published_pick then
            applicable = {}
            for _, entry in ipairs(self:GetAccessEvaluation(data, target).options or {}) do
                applicable[entry.option] = true
            end
        end
        groups = BigBiSList:GetRowSellerGroups(data, selectedOption, phaseKey, applicable)
    end
    groups = groups or {}

    local selected = groups.selected
    if not isSellerAccessOption(selected) then
        selected = isSellerAccessOption(selectedOption)
            and not isReportedOnlyAccessOption(selectedOption)
            and selectedOption
            or nil
    end

    local seen = {}
    local selectedKey = sellerDetailKey(selected or selectedOption)
    if selectedKey then
        seen[selectedKey] = true
    end
    local alternatives
    alternatives, seen = dedupeSellerOptions(groups.alternatives, seen)
    local reported
    reported = dedupeSellerOptions(groups.reported, seen)

    return {
        selected = selected,
        alternatives = alternatives,
        reported = reported,
    }
end

function UI:GetSelectedAcquisitionRoute(data, target)
    local access = self:GetAccessEvaluation(data, target)
    local option = access.optionEvaluation and access.optionEvaluation.option
    local sellerGroups = self:GetRowSellerDisplayGroups(data, option, target)
    return sellerGroups.selected or option, access, sellerGroups
end

function UI:FormatSellerOptions(options)
    local blocks = {}
    for _, option in ipairs(options or {}) do
        local lines = self:GetSellerDetailLines(option)
        if lines then
            table.insert(blocks, table.concat(lines, "\n"))
        end
    end
    return table.concat(blocks, "\n\n")
end

function UI:AddSelectedRouteTooltipLines(tooltip, data, evaluation)
    evaluation = evaluation or self:GetAccessEvaluation(data or {})
    local optionEvaluation = evaluation and evaluation.optionEvaluation
    local selectedOption = optionEvaluation and optionEvaluation.option
    local sellerGroups = self:GetRowSellerDisplayGroups(data, selectedOption)
    local displayOption = sellerGroups.selected or selectedOption

    tooltip:AddLine("Selected route", 1, 0.82, 0.28)
    local action, location
    if BigBiSList.isForever and self.DescribeAcquisitionRoute then
        action, location = self:DescribeAcquisitionRoute(data or {}, displayOption, evaluation)
    end
    local sellerLines = self:GetSellerDetailLines(displayOption)
    if action then
        tooltip:AddLine(action, 0.62, 0.78, 0.94, true)
        if location and location ~= "" then tooltip:AddLine(location, 0.62, 0.78, 0.94, true) end
        if displayOption.source and displayOption.source.guide_reported then
            for _, field in ipairs(self:GetAcquisitionRouteFields(data or {}, displayOption, evaluation)) do
                if field.key == "evidence" or field.key == "roll" then
                    tooltip:AddLine(field.value, 0.62, 0.62, 0.66, true)
                end
            end
        end
    elseif sellerLines then
        for _, line in ipairs(sellerLines) do
            tooltip:AddLine(line, 0.62, 0.78, 0.94, true)
        end
    elseif displayOption then
        tooltip:AddLine("Source: " .. (self:GetAccessOptionDisplayText(displayOption) or displayOption.label or "Source"), 0.62, 0.78, 0.94, true)
    else
        tooltip:AddLine("Source details are not recorded.", 0.62, 0.62, 0.66, true)
    end

    if #sellerGroups.alternatives > 0 then
        tooltip:AddLine("Other sellers (" .. tostring(#sellerGroups.alternatives) .. ") - open the inspector to compare.", 0.62, 0.62, 0.66, true)
    end
    if #sellerGroups.reported > 0 then
        tooltip:AddLine("Additional reported sellers (" .. tostring(#sellerGroups.reported) .. ") - open the inspector to review.", 0.62, 0.62, 0.66, true)
    end

    return optionEvaluation, displayOption, sellerGroups
end

function UI:ShowAcquisitionTooltip(owner, data)
    local evaluation = self:GetAccessEvaluation(data or {})
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Acquisition", 1, 0.82, 0.28)
    GameTooltip:AddLine("Access: " .. accessStateLabel(evaluation.status), 0.86, 0.86, 0.86, true)

    local optionEvaluation = self:AddSelectedRouteTooltipLines(GameTooltip, data, evaluation)
    if optionEvaluation and optionEvaluation.status == "ready" and data and data.ready_access_detail and data.ready_access_detail ~= "" then
        GameTooltip:AddLine("Route note: " .. self:GetAccessHelpText(optionEvaluation, data), 0.62, 0.62, 0.66, true)
    end
    if evaluation.future and data and data.acquisition_display and data.acquisition_display.acquisition_phase then
        GameTooltip:AddLine("Available in " .. BigBiSList:GetPhaseDisplayName(data.acquisition_display.acquisition_phase), 0.48, 0.70, 0.96, true)
    end

    local requirementsText
    if optionEvaluation then
        requirementsText = self:FormatAccessOptionRequirements(optionEvaluation)
    elseif evaluation.options and #evaluation.options > 0 then
        requirementsText = self:FormatAccessOptions(evaluation)
    elseif data and data.requirements and #data.requirements > 0 then
        requirementsText = self:FormatRequirements(data)
    else
        requirementsText = "No known character requirements."
    end
    GameTooltip:AddLine("Requirements", 1, 0.82, 0.28)
    GameTooltip:AddLine(requirementsText, 0.62, 0.62, 0.66, true)
    GameTooltip:Show()
end

function UI:GetContextSourceSummary(data)
    local evaluation = self:GetAccessEvaluation(data)
    if evaluation then
        local optionEvaluation = evaluation.optionEvaluation
        local option = optionEvaluation and optionEvaluation.option
        local summary = self:GetAccessOptionDisplayText(option)
        if summary and summary ~= "" then
            return summary
        end
    end

    return data and data.source_summary
end

function UI:GetAccessBlockingReason(evaluation)
    if not evaluation then
        return "No access data available."
    end

    if evaluation.status == "ready" then
        return "Available now. Drops, vendors, auctions, groups, and services are not guaranteed."
    elseif evaluation.blockingRequirement then
        if BigBiSList.isForever and evaluation.blockingRequirement.type == "reputation" then
            return "Requires " .. requirementSummary(evaluation.blockingRequirement)
        end
        return accessDetailLabel(evaluation.status) .. " - " .. requirementSummary(evaluation.blockingRequirement)
    elseif evaluation.checkRequirement then
        return "Check requirements - " .. requirementSummary(evaluation.checkRequirement)
    elseif evaluation.unknownRequirement then
        return "Unknown - " .. requirementSummary(evaluation.unknownRequirement)
    end

    return accessDetailLabel(evaluation.status)
end

function UI:FormatRequirements(data)
    local requirements = data and data.requirements
    if not requirements or #requirements == 0 then
        return "No known character requirements."
    end

    local lines = {}
    local seen = {}
    local accessState = self.currentAccess or self:BuildAccessState()
    for _, requirement in ipairs(requirements) do
        local state = self:EvaluateRequirement(requirement, accessState)
        appendRequirementLine(lines, seen, state, requirement)
    end
    return table.concat(lines, "\n")
end

function UI:FormatAccessOptionRequirements(optionEvaluation)
    local option = optionEvaluation and optionEvaluation.option
    local requirements = option and option.requirements
    if not requirements or #requirements == 0 then
        return "No known character requirements."
    end

    local lines = {}
    local seen = {}
    local accessState = self.currentAccess or self:BuildAccessState()
    for _, requirement in ipairs(requirements) do
        local state = self:EvaluateRequirement(requirement, accessState)
        appendRequirementLine(lines, seen, state, requirement)
    end
    return table.concat(lines, "\n")
end

function UI:FormatAccessOptions(accessEvaluation)
    local lines = {}
    local seen = {}
    for _, optionEvaluation in ipairs(accessEvaluation and accessEvaluation.options or {}) do
        local text = trim(self:FormatAccessOptionRequirements(optionEvaluation))
        if text ~= "" and not seen[text] then
            seen[text] = true
            table.insert(lines, text)
        end
    end

    if #lines == 0 then
        return "No known character requirements."
    end

    return table.concat(lines, "\n")
end

function UI:ScanBankItems()
    local char = BigBiSList:GetCharacterDB()
    local strict, tabs = BigBiSList.isForever, {}
    local revision = self.ownershipCheckRevision
    if strict then
        local characterBank = Enum and Enum.BankType and Enum.BankType.Character
        local fetch = C_Bank and C_Bank.FetchPurchasedBankTabIDs
        if not self.personalBankOpen or characterBank == nil or not fetch then return false end
        local ok, bankTabs = pcall(fetch, characterBank)
        if not ok or not BigBiSList.IsReadableValue(bankTabs) or type(bankTabs) ~= "table" then return false end
        tabs = bankTabs
    else
        tabs[1] = BANK_CONTAINER or -1
        local firstBankBag = (NUM_BAG_SLOTS or 4) + 1
        for bag = firstBankBag, firstBankBag + (NUM_BANKBAGSLOTS or 7) - 1 do
            tabs[#tabs + 1] = bag
        end
    end

    local cache = { items = {}, links = {} }
    local checkpoint = BigBiSList.ForeverGearRating and BigBiSList.ForeverGearRating:GetWorkCheckpoint()
    if strict then cache.guids, cache.locations, cache.quantities = {}, {}, {} end
    for _, bag in ipairs(tabs) do
        if strict and (not BigBiSList.IsReadableValue(bag) or type(bag) ~= "number") then return false end
        local numSlots, slotsReadable = getContainerNumSlotsSafe(bag)
        if strict and not slotsReadable then return false end
        local readSlot = containerSlotReader(bag)
        for slot = 1, numSlots do
            if checkpoint then checkpoint() end
            local itemId, idReadable, itemLink, linkReadable, _, quantity = readSlot(slot)
            if strict then
                local linkId = type(itemLink) == "string" and tonumber(itemLink:match("item:(%d+)"))
                if not idReadable or not linkReadable or (itemLink and not linkId) or (itemId and itemId ~= linkId) then
                    return false
                end
                itemId = linkId
            end
            if itemId then
                cache.items[tostring(itemId)] = true
            end
            if itemLink then
                table.insert(cache.links, itemLink)
                if strict then
                    cache.quantities[#cache.links] = quantity
                    cache.guids[#cache.links] = ownedItemGUID(bag, slot)
                    cache.locations[#cache.links] = bag .. ":" .. slot
                end
            end
        end
    end

    cache.scanned = true
    cache.updatedAt = date and date("%Y-%m-%d %H:%M") or "this session"
    if checkpoint then checkpoint() end
    if strict and (not self.personalBankOpen or self.ownershipCheckRevision ~= revision) then return false end
    char.bankCache = cache
    if strict then self.freshBankSnapshot = cache end
    return true
end

local INVALIDATION_EXPANSION = {
    all = { "ownership", "access", "query", "availability", "layout", "details", "controls", "presentation" },
    ownership = { "ownership", "query", "availability", "details", "controls" },
    inventory = { "availability", "controls" },
    access = { "access", "query", "availability", "details", "controls" },
    query = { "query", "availability", "details", "controls" },
    availability = { "availability", "controls" },
    layout = { "layout" },
    details = { "details" },
    controls = { "controls" },
    presentation = { "presentation", "controls" },
}

function UI:GetPerformanceStats()
    self.performanceStats = self.performanceStats or {
        scheduledRefreshes = 0,
        executedRefreshes = 0,
        layoutPasses = 0,
        sizeEvents = 0,
        ownershipBuilds = 0,
        accessBuilds = 0,
        availabilityBuilds = 0,
        queryBuilds = 0,
        modelRows = 0,
        realizedEntries = 0,
        widgetsCreated = 0,
        itemLoadRequests = 0,
        itemLoadCallbacks = 0,
        detailsBuilds = 0,
        reasons = {},
    }
    return self.performanceStats
end

function UI:ResetPerformanceStats()
    self.performanceStats = nil
    self:GetPerformanceStats()
end

function UI:RecordAddonTime(kind, duration)
    local stats = self:GetPerformanceStats()
    local frame = GetTime and GetTime() or 0
    if stats.timingFrame ~= frame then stats.timingFrame, stats.frameTime = frame, 0 end
    -- The dispatcher records the enclosing duration once, including callbacks.
    local rating = BigBiSList.ForeverGearRating
    if not self.addonTimingStarted and not (rating and rating.dispatching) then
        stats.frameTime = (stats.frameTime or 0) + duration
        local comparison = rating and rating.comparisonFrame
        if comparison and comparison.frame == frame then comparison.whole = stats.frameTime end
        local observer = BigBiSList.BadgeDiagnostics
        if observer and next(observer.panels) then observer:RecordFrameCost(frame, duration) end
    end
    if not stats.worstFrame or stats.frameTime > stats.worstFrame then
        stats.worstFrame, stats.worstFrameWork = stats.frameTime, kind
    end
    stats.timings = stats.timings or {}
    stats.timings[kind] = math.max(stats.timings[kind] or 0, duration)
    stats.totalTimes = stats.totalTimes or {}
    stats.totalTimes[kind] = (stats.totalTimes[kind] or 0) + duration
    local gear = self.gearTransition
    if gear and (not gear.endedFrame or gear.endedFrame == frame) then
        gear.worstFrame = math.max(gear.worstFrame or 0, stats.frameTime)
    end
end

function UI:RecordRuntimeEvent(event, duration)
    local stats = self:GetPerformanceStats()
    stats.events = stats.events or {}
    local entry = stats.events[event] or {count = 0, totalMs = 0, maxMs = 0}
    stats.events[event] = entry
    entry.count, entry.totalMs = entry.count + 1, entry.totalMs + (duration or 0)
    entry.maxMs = math.max(entry.maxMs, duration or 0)
end

local function finishTimedCall(self, kind, event, start, outer, comparison, ok, ...)
    local elapsed = debugprofilestop() - start
    if outer then self.addonTimingStarted = nil end
    if comparison then
        comparison.timingCallback = nil
        comparison.comparisonCallbackMs = comparison.comparisonCallbackMs + elapsed
    end
    if event then self:RecordRuntimeEvent(kind, elapsed) end
    self:RecordAddonTime(kind, elapsed)
    if not ok then error((...), 0) end
    return ...
end

-- Use at native callback boundaries. Resumable jobs are accounted for by their
-- dispatcher and must remain free to yield in Lua 5.1.
local function runTimed(self, kind, event, callback, ...)
    if not debugprofilestop then
        if event then self:RecordRuntimeEvent(kind) end
        return callback(...)
    end
    local start = debugprofilestop()
    local rating = BigBiSList.ForeverGearRating
    local outer = not self.addonTimingStarted and not (rating and rating.dispatching)
    local job = rating and rating.work
    local comparison = job and job.comparisonCallbackMs and not job.timingCallback
    if outer then self.addonTimingStarted = start end
    if comparison then job.timingCallback = true end
    return finishTimedCall(self, kind, event, start, outer, comparison and job, pcall(callback, ...))
end

function UI:RunTimed(kind, callback, ...)
    return runTimed(self, kind, false, callback, ...)
end

function UI:RunTimedEvent(domain, callback, frame, event, ...)
    return runTimed(self, domain .. "/" .. event, true, callback, frame, event, ...)
end

-- Save a bounded diagnostic snapshot on logout/reload, including silent stalls.
-- No periodic sampling, item links, names, or growing event log is retained.
function UI:SavePerformanceDiagnostics()
    if BigBiSList.BadgeDiagnostics then BigBiSList.BadgeDiagnostics:Save(BigBiSList:GetCharacterDB()) end
    local function bounded(value, depth)
        if type(value) == "number" or type(value) == "boolean" then return value end
        if type(value) == "string" then return value:sub(1, 160) end
        if type(value) ~= "table" or depth == 0 then return nil end
        local keys, result = {}, {}
        for key in pairs(value) do
            if type(key) == "string" or type(key) == "number" then keys[#keys + 1] = key end
        end
        table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
        for index = 1, math.min(64, #keys) do
            local key = keys[index]
            result[key] = bounded(value[key], depth - 1)
        end
        return result
    end
    local rating = BigBiSList.ForeverGearRating or {}
    local queue, jobs = rating.workQueue or {}, {}
    local labels = {}
    for key, query in pairs(self.currentViewQueryCache or {}) do
        if type(query) == "table" and query.job then
            labels[query.job] = "query/" .. (tostring(key):match("^[^/]+") or "unknown"):sub(1, 40)
        end
    end
    if self.packedReach and self.packedReach.job then labels[self.packedReach.job] = "within reach" end
    if self.facetPreparation and self.facetPreparation.job then labels[self.facetPreparation.job] = "filters" end
    for index = 1, math.min(12, #queue) do
        local job = queue[index]
        local kind = job == self.ownershipCheck and "ownership"
            or BigBiSList.AcquisitionHighlights and job == BigBiSList.AcquisitionHighlights.packedWork and "highlights"
            or labels[job] or "view or tooltip"
        local detail = rating.DescribeWork and rating:DescribeWork(job) or {}
        detail.kind = detail.kind or kind
        jobs[index] = detail
    end
    local build
    if GetBuildInfo then local _, clientBuild = GetBuildInfo(); build = clientBuild end
    local stage, model = self.guideStage, self.renderModel
    local query = model and model.targetQuery
    local itemStates = {ready = 0, unavailable = 0, waiting = 0, requested = 0}
    for _, state in pairs(self.statLoadStates or {}) do
        local key = state.ready and "ready" or state.exhausted and "unavailable" or "waiting"
        itemStates[key] = itemStates[key] + 1
    end
    for _, request in pairs(self.pendingItemLoads or {}) do
        if request.requested then itemStates.requested = itemStates.requested + 1 end
    end
    local profiler, menuPercent = {}, nil
    local api = C_AddOnProfiler
    local metrics = Enum and Enum.AddOnProfilerMetric
    local function readMetric(getter, ...)
        if type(getter) ~= "function" then return end
        local ok, value = pcall(getter, ...)
        if ok and BigBiSList.IsReadableValue(value) and type(value) == "number"
            and value >= 0 and value < math.huge then return value end
    end
    if api and api.GetAddOnMetric and metrics then
        for _, name in ipairs({"SessionAverageTime", "RecentAverageTime", "EncounterAverageTime", "LastTime", "PeakTime"}) do
            local metric = metrics[name]
            if metric then profiler[name] = readMetric(api.GetAddOnMetric, BigBiSList.addonName or "BigBiSList", metric) end
        end
        local recent = profiler.RecentAverageTime
        if recent then
            local application = readMetric(api.GetApplicationMetric, metrics.RecentAverageTime)
            local allAddOns = readMetric(api.GetOverallMetric, metrics.RecentAverageTime)
            local total = application and allAddOns and (application - allAddOns + recent)
            if total and total > 0 then menuPercent = 100 * recent / total end
        end
    end
    BigBiSList:GetCharacterDB().runtimeDiagnostics = {
        version = 3, profilerMs = profiler, menuRecentCPUPercent = menuPercent,
        build = build, guideGeneration = (BigBiSListData.guide_index or {}).generation,
        stats = bounded(self:GetPerformanceStats(), 3), view = self:GetViewKey(),
        shown = self.frame and self.frame:IsShown() or false, opening = self.openingGuide ~= nil,
        rendered = self.hasRenderedContent == true, queryDone = query and query.done or false,
        paintIndex = stage and stage.index, paintEntries = stage and #stage.entries,
        queuedJobs = #queue, jobs = jobs, recentWork = bounded(rating.recentWork, 3), itemStates = itemStates,
        storageVisibility = BigBiSList.AcquisitionHighlights and BigBiSList.AcquisitionHighlights.GetStorageVisibility
            and BigBiSList.AcquisitionHighlights:GetStorageVisibility(),
        advice = bounded(BigBiSList.AcquisitionHighlights and BigBiSList.AcquisitionHighlights.adviceProgress, 2),
        rewards = bounded(BigBiSList.AcquisitionHighlights and BigBiSList.AcquisitionHighlights.questProgress, 2),
        lastInvalidation = self.lastInvalidationReason, observedVersion = rating.catalog and rating.catalog.observedVersion,
    }
end

function UI:CountPerformance(key, amount, reason)
    local stats = self:GetPerformanceStats()
    stats[key] = (stats[key] or 0) + (amount or 1)
    if reason and reason ~= "" then
        stats.reasons[reason] = (stats.reasons[reason] or 0) + 1
    end
end

function UI:Invalidate(domains, reason)
    self.failedRefresh = nil
    self.dirtyDomains = self.dirtyDomains or {}
    self.domainVersions = self.domainVersions or {}
    local requested = type(domains) == "table" and domains or { domains or "query" }
    local expanded = {}

    for _, domain in ipairs(requested) do
        for _, target in ipairs(INVALIDATION_EXPANSION[domain] or { domain }) do
            expanded[target] = true
        end
    end

    for domain in pairs(expanded) do
        self.dirtyDomains[domain] = true
        self.domainVersions[domain] = (self.domainVersions[domain] or 0) + 1
    end

    if self.gearWorkError and not (self.frameConstruction or self.ownershipError)
        and (expanded.query or expanded.ownership) then self:ClearGearWorkFailure() end

    if expanded.ownership then
        self.currentOwned, self.initialOwnershipScan = nil, nil
        self.currentEnhancementAppliedCache = nil
        if BigBiSList.AcquisitionHighlights then BigBiSList.AcquisitionHighlights:OwnershipChanged() end
    end
    if expanded.access then
        self.currentAccess = nil
    end
    if expanded.query or expanded.ownership or expanded.access or domains == "inventory" then
        if expanded.query and self.currentWorkspaceTarget and reason ~= "tab" and reason ~= "content-mode"
            and reason ~= "refresh-error" then
            self.currentWorkspaceTarget.stale = true
        end
        self.currentFilterPayload, self.currentWorkspaceTarget = nil, nil
        self.currentAccessEvaluationCache = nil
        self.currentViewQueryCache = nil
        if self.openingGuide then
            self.openingGuide.useCached = nil
            self:CancelGuideStage()
            self.lastGuideRender = nil
        end
        if self.statusRequest then self:UpdateStatusBar() end
    end
    if expanded.presentation and self.HasIndexedGear and self:HasIndexedGear() then
        self.currentFilterPayload, self.currentWorkspaceTarget = nil, nil
    end
    if expanded.availability then
        self.currentAvailabilitySnapshot = nil
    end
    if reason ~= "refresh-error" and (expanded.query or expanded.ownership or expanded.access
        or expanded.presentation or domains == "inventory") then self:ScheduleWorkspacePreparation() end
    if reason then
        self.lastInvalidationReason = reason
    end
end

function UI:ClearTransientCaches(releaseRender)
    self:Invalidate("all", "legacy-cache-clear")
    if releaseRender and self.ReleaseRenderFrames then
        self:ReleaseRenderFrames()
        self.renderModel = nil
    end
end

function UI:GetAvailabilityFilters()
    local filters = {}
    for key, value in pairs(self:GetFilters() or {}) do
        filters[key] = value
    end
    local char = BigBiSList:GetCharacterDB()
    self.currentCharacterDB = char
    self.currentAccess = self.currentAccess or self:BuildAccessState()
    self:GetOwnedSnapshot()
    local accessState = self.currentAccess
    filters.faction = accessState and accessState.playerSide or "all"
    filters.race = accessState and accessState.playerRace
    filters.class = (self:GetSelection() or {}).class
    filters._leveling = self:IsLevelingMode()
    filters.level = BigBiSList.GetSelectedLevelingLevel and BigBiSList:GetSelectedLevelingLevel() or MAX_LEVELING_LEVEL
    filters.ownedItems = self.currentOwned
    filters.ignoredItems = char.ignoredItems
    filters.hideIgnored = true
    filters.wishlistItems = char.wishlist
    filters.endgamePhase = (self:GetSelection() or {}).phase
    local enhancementState = self:GetViewState("Enhance")
    local gearGuideState = self:GetViewState("Gear Guide")
    local wishlistState = self:GetViewState("Wishlist")
    filters.enhancementType = enhancementState.type or "all"
    filters.appliedState = enhancementState.appliedState or "all"
    filters.recommendationCategory = gearGuideState.recommendationCategory or "all"
    filters.wishlistRelevance = wishlistState.relevance or "all"
    filters.getEnhancementAppliedState = function(row)
        local summary = self:GetEnhancementAppliedSummary(row)
        return summary and summary.state ~= "missing" and summary.state ~= "not_applicable"
    end
    return self:SanitizeFilterPayloadForView(filters)
end

function UI:GetFilterAvailabilitySnapshot()
    if self.currentAvailabilitySnapshot then
        return self.currentAvailabilitySnapshot
    end

    local selection = self:GetSelection()
    if self:IsRaidTier() and selection.tab == "By Slot" then
        local sources, zones, reputations = {}, {}, {}
        local tier = BigBiSListData.runtime_indexes.raid
        for _, routes in pairs(tier.guides and tier.guides.routes or {}) do
            for _, route in ipairs(routes) do
                if route.method then sources[route.method] = true end
                if route.activity and (not route.wowhead or route.activity:lower()~=route.method) then zones[route.activity] = true end
                if route.reputation then reputations[route.reputation] = true end
            end
        end
        for _, routes in pairs(tier.routes) do
            for _, route in ipairs(routes) do
                if route.method then sources[route.method] = true end
                if route.activity then zones[route.activity] = true end
                if route.reputation then reputations[route.reputation] = true end
            end
        end
        self.currentAvailabilitySnapshot = {sourceTypes = sortedKeys(sources), zones = sortedKeys(zones),
            reputations = sortedKeys(reputations), costs = {}, vendors = {}}
        return self.currentAvailabilitySnapshot
    end
    local filters = self:GetAvailabilityFilters()
    local phaseKey = normalizeTabName(selection.tab) == "Wishlist" and selection.phase or self:GetEffectivePhaseKey()
    if self.GetPackedFilterAvailability and selection.tab == "Gear Guide" and self:HasIndexedGear() then
        return self:GetPackedFilterAvailability(selection, phaseKey, filters)
    end
    self:CountPerformance("availabilityBuilds")
    self.currentAvailabilitySnapshot = BigBiSList:GetFilterAvailabilitySnapshot(selection.class, selection.spec, phaseKey, selection.tab, filters)
    self.filterFacetLabelCache = self.filterFacetLabelCache or { costLabels = {}, vendorLabels = {} }
    for key, label in pairs(self.currentAvailabilitySnapshot.costLabels or {}) do
        self.filterFacetLabelCache.costLabels[key] = label
    end
    for key, label in pairs(self.currentAvailabilitySnapshot.vendorLabels or {}) do
        self.filterFacetLabelCache.vendorLabels[key] = label
    end
    return self.currentAvailabilitySnapshot
end

function UI:GetAvailableSourceTypeValues()
    return self:GetFilterAvailabilitySnapshot().sourceTypes or {}
end

function UI:GetAvailableZoneValues()
    return self:GetFilterAvailabilitySnapshot().zones or {}
end

function UI:GetAvailableCostValues()
    return self:GetFilterAvailabilitySnapshot().costs or {}
end

function UI:GetAvailableCostLabels()
    local labels = {}
    for key, label in pairs(COST_FILTER_LABELS) do
        labels[key] = label
    end
    for key, label in pairs(self:GetFilterAvailabilitySnapshot().costLabels or {}) do
        labels[key] = label
    end
    return labels
end

function UI:GetAvailableVendorValues()
    return self:GetFilterAvailabilitySnapshot().vendors or {}
end

function UI:GetAvailableVendorLabels()
    return self:GetFilterAvailabilitySnapshot().vendorLabels or {}
end

function UI:GetRememberedCostLabels(selectedValues)
    local labels = {}
    for key, label in pairs(COST_FILTER_LABELS) do
        labels[key] = label
    end
    for key, label in pairs(self.filterFacetLabelCache and self.filterFacetLabelCache.costLabels or {}) do
        labels[key] = label
    end
    for value, selected in pairs(selectedValues or {}) do
        if selected and not labels[value] then
            for key, label in pairs(self:GetAvailableCostLabels()) do
                labels[key] = label
            end
            break
        end
    end
    return labels
end

function UI:GetRememberedVendorLabels(selectedValues)
    local labels = {}
    for key, label in pairs(self.filterFacetLabelCache and self.filterFacetLabelCache.vendorLabels or {}) do
        labels[key] = label
    end
    for value, selected in pairs(selectedValues or {}) do
        if selected and not labels[value] then
            for key, label in pairs(self:GetAvailableVendorLabels()) do
                labels[key] = label
            end
            break
        end
    end
    return labels
end

function UI:GetAvailableReputationValues()
    return self:GetFilterAvailabilitySnapshot().reputations or {}
end

function UI:IsSourceTypeValueAvailable(sourceType)
    if not sourceType or sourceType == "all" then
        return true
    end

    for _, availableSourceType in ipairs(self:GetAvailableSourceTypeValues()) do
        if availableSourceType == sourceType then
            return true
        end
    end
    return false
end

function UI:ValidateSourceTypeFilter()
    local filters = self:GetFilters()
    if filters.sourceType and filters.sourceType ~= "all" and not self:IsSourceTypeValueAvailable(filters.sourceType) then
        filters.sourceType = "all"
        self.currentAvailabilitySnapshot = nil
        return true
    end
    return false
end

function UI:IsZoneValueAvailable(zone)
    if not zone or zone == "all" then
        return true
    end

    for _, availableZone in ipairs(self:GetAvailableZoneValues()) do
        if availableZone == zone then
            return true
        end
    end
    return false
end

function UI:ValidateZoneFilter()
    local filters = self:GetFilters()
    if filters.zone and filters.zone ~= "all" and not self:IsZoneValueAvailable(filters.zone) then
        filters.zone = "all"
        self.currentAvailabilitySnapshot = nil
        return true
    end
    return false
end

function UI:IsReputationValueAvailable(reputation)
    if not reputation or reputation == "all" then
        return true
    end

    for _, availableReputation in ipairs(self:GetAvailableReputationValues()) do
        if availableReputation == reputation then
            return true
        end
    end
    return false
end

function UI:ValidateReputationFilter()
    local filters = self:GetFilters()
    if filters.reputation and filters.reputation ~= "all" and not self:IsReputationValueAvailable(filters.reputation) then
        filters.reputation = "all"
        self.currentAvailabilitySnapshot = nil
        return true
    end
    return false
end

function UI:GetRaidOutfit(selection)
    local char = BigBiSList:GetCharacterDB()
    local publisher = BigBiSList:GetRaidPublisher()
    local key = selection.class .. "/" .. selection.spec .. "/" .. publisher
    local page = BigBiSList:GetRaidPage(selection.class, selection.spec, publisher)
    local saved = type(char.raidOutfits) == "table" and char.raidOutfits[key]
    for _, outfit in ipairs(page and page.outfits or {}) do
        if saved == outfit.name then return outfit, key end
    end
    return nil, key
end

function UI:ChooseRaidGuide(publisher, outfit, build)
    if not self:IsRaidTier() then return end
    local char = BigBiSList:GetCharacterDB()
    local selection = self:GetSelection()
    if publisher and not BigBiSList:GetRaidPage(selection.class, selection.spec, publisher) then return end
    self:BeginNavigationChange("phase")
    if publisher then
        char.raidPublishers = type(char.raidPublishers) == "table" and char.raidPublishers or {}
        char.raidPublishers["raid-1"] = publisher
    else
        local _, key = self:GetRaidOutfit(selection)
        char.raidOutfits = type(char.raidOutfits) == "table" and char.raidOutfits or {}
        char.raidOutfits[key] = outfit ~= "slots" and outfit or nil
        if build then
            char.raidBuilds = type(char.raidBuilds) == "table" and char.raidBuilds or {}
            char.raidBuilds[key] = build
        end
    end
    self:MarkBrowseDisplayChanged()
    BigBiSList:RefreshTooltipPlayerContext()
    if BigBiSList.ScheduleItemTooltipRefresh then BigBiSList:ScheduleItemTooltipRefresh() end
    self:Invalidate("presentation", "raid guide")
    self:ScheduleRefresh(nil, "raid guide")
end

function UI:GetRecommendationSource(phase)
    local preferences = BigBiSList:GetCharacterDB().recommendationSources
    if type(preferences) ~= "table" then return "guide" end
    return preferences and preferences[phase] == "combined" and "combined" or "guide"
end

function UI:GetRaidBrowsePurpose(selection)
    if self:IsRaidTier() then return BigBiSList:GetRaidPurpose(selection.class, selection.spec) end
    return self:GetBisPurpose(selection)
end

function UI:GetExpandedRecommendationSlots(selection)
    local scope = self.expandedRecommendationScope
    if scope and scope.class == selection.class and scope.spec == selection.spec
        and scope.phase == selection.phase and scope.purpose == self:GetRaidBrowsePurpose(selection) then
        return self.expandedAlternativeSlots
    end
end

function UI:ChooseRecommendationSource(source, slot)
    local phase = self:GetEffectivePhaseKey()
    if (phase ~= "PR" and phase ~= "raid-1") or not self:IsPublishedBisList() then return end
    local character = BigBiSList:GetCharacterDB()
    self:BeginNavigationChange("filter")
    if slot then
        local selection = self:GetSelection()
        local slots = {}
        -- A request may still own the previous filter table while its replacement loads.
        for key in pairs(self:GetExpandedRecommendationSlots(selection) or {}) do slots[key] = true end
        self.expandedRecommendationScope = {class=selection.class, spec=selection.spec,
            phase=selection.phase, purpose=self:GetRaidBrowsePurpose(selection)}
        self.expandedAlternativeSlots = slots
        slots[slot] = not slots[slot] or nil
        if not next(slots) then self.expandedAlternativeSlots=nil end
    else
        if type(character.recommendationSources) ~= "table" then character.recommendationSources = {} end
        character.recommendationSources[phase] = source == "combined" and "combined" or "guide"
        self.expandedAlternativeSlots = nil
    end
    if self.contentListLayer then self.contentListLayer:Hide() end
    self:Invalidate("query", "recommendation source")
    self:ScheduleRefresh(nil, "recommendation source")
end

function UI:CreateFilterPayload(tab, selection, mode, owned, snapshot)
    local filters = self:GetFilters(tab)
    local char = BigBiSList:GetCharacterDB()
    local payload = {
        search = filters.search,
        sourceType = filters.sourceType,
        sourceTypes = filters.sourceTypes,
        zone = filters.zone,
        zones = filters.zones,
        cost = filters.cost,
        costs = filters.costs,
        vendor = filters.vendor,
        vendors = filters.vendors,
        reputation = filters.reputation,
        reputations = filters.reputations,
        rankGroup = filters.rankGroup,
        rankGroups = filters.rankGroups,
        ownedState = filters.ownedState,
        hideWorseThanOwned = filters.hideWorseThanOwned,
        upgradeMode = filters.upgradeMode,
        includeEarlier = filters.includeEarlier,
        binding = filters.binding,
        boe = filters.boe,
        faction = self.currentAccess and self.currentAccess.playerSide or "all",
        race = self.currentAccess and self.currentAccess.playerRace,
        class = selection.class,
        _leveling = mode == "leveling",
        longevity = filters.longevity,
        level = BigBiSList.GetSelectedLevelingLevel and BigBiSList:GetSelectedLevelingLevel() or MAX_LEVELING_LEVEL,
        slots = filters.slots,
        ignoredItems = char.ignoredItems,
        hideIgnored = true,
        wishlistItems = char.wishlist,
        endgamePhase = selection.phase,
    }
    if BigBiSList.isForever and (tab == "By Slot" or tab == "Gear Guide") then
        payload.purposes = self:GetBrowsePurposes(selection)
    end
    if BigBiSList.isForever and mode ~= "leveling" and tab == "By Slot" then
        payload.shortlist = true
        if selection.phase == "PR" or selection.phase == "raid-1" then
            payload.guideOnly = self:GetRecommendationSource(selection.phase) == "guide" or nil
            payload.alternativeSlots = payload.guideOnly and self:GetExpandedRecommendationSlots(selection) or nil
        end
        payload.purpose = self:GetBisPurpose(selection)
        if selection.phase=="raid-1" then payload.purpose=self:GetRaidBrowsePurpose(selection) end
        if filters.situation and filters.situation ~= "all" then
            local _, labels = self:GetSituationChoices(selection)
            payload.situation = labels[filters.situation] and filters.situation or nil
        end
    end
    if snapshot then payload = copyStateValues(payload) end
    payload.ownedItems = owned
    local enhancementState = self:GetViewState("Enhance")
    local gearGuideState = self:GetViewState("Gear Guide")
    local wishlistState = self:GetViewState("Wishlist")
    if tab == "Enhance" then
        payload.enhancementType = enhancementState.type or "all"
        payload.appliedState = enhancementState.appliedState or "all"
        payload.getEnhancementAppliedState = function(row)
            local summary = self:GetEnhancementAppliedSummary(row)
            return summary and summary.state ~= "missing" and summary.state ~= "not_applicable"
        end
    elseif tab == "Gear Guide" then payload.recommendationCategory = gearGuideState.recommendationCategory or "all"
    elseif tab == "Wishlist" then payload.wishlistRelevance = wishlistState.relevance or "all" end
    return self:SanitizeFilterPayloadForView(payload, tab)
end

function UI:IsPreparedBisList(tab)
    tab = tab or self:GetSelection().tab
    return BigBiSList.isForever and (tab == "By Slot" or tab == "Gear Guide")
        and self.HasIndexedGear and self:HasIndexedGear()
end

function UI:IsPassiveGearList(mode)
    return (mode == "leveling" or mode == "phase") and not self.slotComparison and self:IsPreparedBisList()
        and (self:IsLevelingMode() or self:GetEffectivePhaseKey() == "PR" or self:IsRaidTier())
end

function UI:HasAvailableNowFilter(tab)
    tab = tab or self:GetSelection().tab
    return tab == "By Slot" and not self:IsLevelingMode() and self:GetEffectivePhaseKey() == "PR"
        and self:IsPreparedBisList(tab)
end

function UI:MarkBrowseDisplayChanged()
    local check = self.upgradeCheck
    if check and check.job then check.job:Cancel("filters changed") end
    self.browseDisplayRevision = (self.browseDisplayRevision or 0) + 1
end

function UI:ScheduleBrowseDisplay(reason)
    if not self:IsPreparedBisList() then return false end
    if self:IsRaidTier() then
        self:MarkBrowseDisplayChanged()
        self:Invalidate("presentation", reason)
        self:ScheduleRefresh(nil, reason)
        return true
    end
    local target = self.currentWorkspaceTarget
    if target and self:IsWorkspaceTargetActive(target) then
        self.currentFilterPayload = self:CreateFilterPayload(target.tab, target.selection, target.mode, target.owned)
    else
        self.currentFilterPayload = nil
    end
    self:MarkBrowseDisplayChanged()
    self:CountPerformance("browseDisplayChanges", 1, reason)
    if self.browseDisplayPending or not self:IsWindowRequested() then return true end
    self.browseDisplayPending = true
    local function redraw()
        if not (self:IsWindowRequested() and self:IsPreparedBisList() and self.currentFilterPayload) then return end
        local active, revision = self.currentWorkspaceTarget, self.browseDisplayRevision
        if not active or not self:IsWorkspaceTargetActive(active) then return end
        local count = self:GetActiveFilterCount()
        if self.filterToggleButton then
            self.filterToggleButton.label:SetText(count > 0 and ("Filters (" .. count .. ")") or "Filters")
            self.filterToggleButton:SetSelected(count > 0)
        end
        if self.sortDropdown then self.sortDropdown:Refresh() end
        self:LayoutContextControls()
        self:ApplyBodyLayout()
        if revision ~= self.browseDisplayRevision or active ~= self.currentWorkspaceTarget
            or not self:IsWorkspaceTargetActive(active) then return end
        self.preparedControls = self.currentFilterPayload
        self.drawingBrowseDisplay = true
        if active.request then
            if active.mode == "leveling" then self:RenderLevelingTab() else self:RenderPhaseTab() end
        end
        self.drawingBrowseDisplay = nil
    end
    local rating = BigBiSList.ForeverGearRating
    if rating then
        local job
        job = rating:QueueWork(0, function(checkpoint)
            local revision
            repeat
                checkpoint(math.min(.34, rating:GetFrameBudget() * .45))
                revision = self.browseDisplayRevision
                redraw()
            until revision == self.browseDisplayRevision
        end, function() return self.browseDisplayJob == job and self:IsWindowRequested() end,
            nil, false, function(finished)
                if self.browseDisplayJob == job then
                    self.browseDisplayJob, self.browseDisplayPending, self.drawingBrowseDisplay = nil, false, nil
                end
                if finished.state == "failed" then self:ReportGearWorkFailure(finished.error) end
            end)
        self.browseDisplayJob = job
        job.stepReserveMs = .16
        rating:TagWork(job, "list display", reason, target and target.key)
    else
        local function finishRedraw()
            self.browseDisplayPending = false
            local ok, err = pcall(redraw)
            self.drawingBrowseDisplay = nil
            if not ok then self:ReportGearWorkFailure(err) end
        end
        if C_Timer and C_Timer.After then C_Timer.After(0, finishRedraw) else finishRedraw() end
    end
    return true
end

function UI:RefreshListChoice(reason, domains)
    -- Chips and facet clearing must retire an inspected copy as reliably
    -- as the paper doll. Re-adding a family must not resurrect the copy.
    if BigBiSList.isForever and self.browseReferences and not self:CompactReference() then
        self.browseReferences[self:GetNavigationContextKey()] = nil
    end
    local rating = BigBiSList.ForeverGearRating
    if rating then
        rating:NotePlayerInput()
        rating.inputAt = GetTime()
    end
    local wishlistFacet = reason == "filter-facet" or reason == "filter-facet-clear"
        or reason == "filter-chip" or reason == "clear-filters"
    if wishlistFacet and BigBiSList.isForever and self:GetViewKey() == "wishlist"
        and self.contentPanel and self.contentPanel:IsVisible() then
        -- The facet controls already show the new choice while rows are being prepared.
        self.contentListLayer:Hide()
        if self.emptyLabel:IsShown() then
            self.emptyLabel:Hide()
            for _, button in ipairs(self.emptyActions or {}) do button:Hide() end
        end
        if self.stickyHeaderMode ~= "wishlist" then self:SetStickyHeaderMode("wishlist") end
        self.resultCountText:SetText("Finishing display")
    end
    if self:ScheduleBrowseDisplay(reason) then return end
    self:Invalidate(domains or "query", reason)
    self:ScheduleRefresh(nil, reason)
end

function UI:BuildFilterPayload()
    local selection = self:GetSelection()
    self.currentCharacterDB = BigBiSList:GetCharacterDB()
    self.currentAccess = self.currentAccess or self:BuildAccessState()
    local owned = self:GetOwnedSnapshot()
    local mode = self:IsLevelingMode() and "leveling" or "endgame"
    local tab = normalizeTabName(selection.tab)
    -- Keep the editable controls payload separate from the request snapshot.
    self.currentFilterPayload = self:CreateFilterPayload(tab, selection, mode, owned)
    self.currentWorkspaceTarget = self.HasIndexedGear and self:HasIndexedGear() and self:GetWorkspaceTarget(tab, mode)
    return self.currentFilterPayload
end

function UI:GetWorkspaceTarget(tab, mode)
    if tab ~= "Gear Guide" and tab ~= "Equipped" and tab ~= "Wishlist" and tab ~= "By Slot" then return end
    local char, service = BigBiSList:GetCharacterDB(), BigBiSList.ForeverGearRating
    local current = self:GetSelection()
    local owned = self:GetOwnedSnapshot()
    self.currentAccess = self.currentAccess or self:BuildAccessState()
    local access = self.currentAccess
    local state = self:GetViewState(tab)
    local selection = {class = current.class, spec = current.spec, phase = current.phase, mode = mode, tab = tab}
    local phase = mode == "leveling" and LEVELING_PHASE_KEY or current.phase
    local filters = self:CreateFilterPayload(tab, selection, mode, owned, true)
    local level = mode == "leveling" and filters.level or 60
    local key = mode .. "/" .. tab
    local density = self:GetDensityMetrics()
    local presentation = {groupBy = state.groupBy, sort = state.sort, sortDirection = state.sortDirection, activitySort = state.activitySort}
    local scorer = BigBiSList.ForeverScoring
    self.defenseSignature = self.defenseSignature or self:GetDefenseSignature()
    local talents, defense = scorer.talentSignature, self.defenseSignature
    local player = BigBiSList:GetTooltipPlayerContext()
    local unified = self:IsPreparedBisList(tab)
    local questRevision = tab == "By Slot" and (self.questRevision or 0) or nil
    if unified then
        filters = {ownedItems = owned, faction = filters.faction, race = filters.race, class = filters.class,
            level = filters.level, _leveling = filters._leveling, endgamePhase = filters.endgamePhase,
            shortlist = filters.shortlist, purpose = filters.purpose, guideOnly = filters.guideOnly,
            alternativeSlots = filters.alternativeSlots}
        presentation = {groupBy = "slot", sort = "stat_rank", sortDirection = "asc"}
    end
    local target = {key = key, tab = tab, mode = mode, selection = selection, phase = phase, level = level, owned = owned,
        filters = filters, access = access, state = presentation, density = density, unified = unified}
    target.referenceSlot = not unified and tab == "Gear Guide" and self:GetLevelingReferenceSlot(target) or nil
    target.activity = tab == "Gear Guide" and (unified or presentation.groupBy == "activity")
    if phase == "raid-1" and tab == "Equipped" then
        presentation.raidPurpose, presentation.publisher = self:GetRaidBrowsePurpose(selection), BigBiSList:GetRaidPublisher()
        local outfit = self:GetRaidOutfit(selection)
        presentation.outfit = outfit and outfit.name
        presentation.raidBuild = BigBiSList:GetRaidBuild(selection.class, selection.spec)
    end
    local encounter = tab == "Equipped" and BigBiSList:GetEncounterSignature()
    local reference = BigBiSList:GetGearReferenceKey(player, selection.spec)
    local signature = service:SavedInputKey(selection, level, filters, presentation, density, target.upgradesView,
        target.referenceSlot, self:GetProgressionCacheKey(), defense, talents, questRevision,
        player and player.spec, player and player.level, encounter, reference)
    self.workspaceTargets = self.workspaceTargets or {}
    local prior = self.workspaceTargets[key]
    if prior and not prior.stale and prior.signature == signature and prior.owned == owned
        and prior.access == access and prior.character == char then return prior end
    target.character, target.signature, target.talentSignature = char, signature, talents
    target.state = copyStateValues(presentation)
    target.current = function()
        return not target.stale and self.workspaceTargets[key] == target and self.currentOwned == owned
            and BigBiSList:GetGearReferenceKey(BigBiSList:GetTooltipPlayerContext(),selection.spec) == reference
            and self.currentAccess == access and scorer.talentSignature == talents and self.defenseSignature == defense
            and (not questRevision or questRevision == (self.questRevision or 0))
            and (not encounter or BigBiSList:GetEncounterSignature() == encounter)
    end
    self.workspaceTargets[key] = target
    return target
end

function UI:IsWorkspaceTargetActive(target)
    return not self.settingsSelection and not self.slotComparison
        and normalizeTabName(self:GetSelection().tab) == target.tab and self:IsLevelingMode() == (target.mode == "leveling")
        and target.current()
end

function UI:CanPrepareWorkspaceTarget(target)
    return target.current() and (not self.workspaceSettled
        or target.request and target.request.keepBackground
        or self:IsPreparationRequested() and self:IsWorkspaceTargetActive(target))
end

function UI:PromoteWorkspaceRequest(request)
    if request and request.job and self:IsWindowRequested() then request.job.priority = 0 end
    return request
end

function UI:WorkspaceRequestFinished(target, reason)
    local request = target.request
    if request and request.state == "ready" and not request.validatedRestore and self:CanPrepareWorkspaceTarget(target) then
        local function current() return self:CanPrepareWorkspaceTarget(target) and target.request == request end
        if target.tab == "Equipped" then
            for _, row in ipairs(request.rows or {}) do self:PrepareRowTooltip(row, "gear", current, true, target) end
        elseif target.tab ~= "Gear Guide" and target.tab ~= "By Slot" then
            -- BiS List prepares personal advice when the actual viewport is bound.
            local model = request.model or request.result
            if model and model.entries then
                local state = self:GetViewState(target.tab)
                local offset = self.contentScroll and self:GetNavigationOffset(model, state) or state.scroll or 0
                local height = self.contentScroll and self.contentScroll:GetHeight() or 0
                self:VisitListEntries(model, math.max(0, offset - LIST_OVERSCAN_PIXELS),
                    offset + height + LIST_OVERSCAN_PIXELS, function(entry)
                    self:PrepareRowTooltip(entry.data, entry.mode, current, true, target)
                end)
            end
        end
    end
    if self:IsWorkspaceTargetActive(target) then
        self:ScheduleRefresh(nil, reason)
        local navigation, refresh = self.pendingNavigation, self.refreshJob
        if target.tab == "Wishlist" and request and request.result
            and (request.state == "ready" or request.state == "waiting")
            and self:IsWindowRequested() and self.currentWorkspaceTarget == target
            and navigation and navigation.restore and refresh and refresh.notBeforeFrame == self.lastRefreshFrame then
            -- The controls can finish before Wishlist preparation in the
            -- same dispatch. Let its normal refresh use any remaining budget.
            refresh.notBeforeFrame = nil
        end
    elseif self.slotComparison then
        local origin = self.slotComparison.origin.model
        -- Compare holds the original table. Refresh its presentation on return.
        if origin and origin.workspaceKey == target.key and target.current() then
            self.slotComparison.originNeedsRefresh = true
        end
    end
    self:ScheduleWorkspacePreparation()
end

function UI:RefreshPreparedItem(itemId, exactKeys, catalogItem)
    local rating = BigBiSList.ForeverGearRating
    local group = catalogItem and rating:GetComparisonGroup(catalogItem)
    local activeEndgame
    for _, target in pairs(self.workspaceTargets or {}) do
        local request = target.request
        local check = request and request.upgradeScope
        if check and check.waiting and check.waiting[itemId] then
            for key in pairs(check.waiting[itemId]) do
                if check.attempted and check.attempted[key] == "Pending" then check.attempted[key] = nil end
            end
            check.waiting[itemId] = nil
            if target.current() and self.currentWorkspaceTarget == target then
                self:ScheduleBrowseDisplay("comparison facts arrived")
            end
        end
        if request and request.itemChanged and target.current() then
            activeEndgame = activeEndgame or self:IsWorkspaceTargetActive(target)
            if not catalogItem or not rating.work or request.job ~= rating.work then
                request.itemChanged(itemId, exactKeys, catalogItem)
            end
        elseif target.tab ~= "Gear Guide" and target.current() and request
            and (not catalogItem or not rating.work or request.job ~= rating.work) then
            local inputs = request.job and request.job.savedInputs or request.savedInputs
            local affected = request.waitingFor and request.waitingFor[itemId]
                or target.owned[itemId] or request.items and request.items[itemId]
                -- My Gear benchmarks its worn score against the full outfit.
                or catalogItem and target.tab == "Equipped"
                or group and inputs and inputs.wishlistGroups and inputs.wishlistGroups[group]
            if not affected then
                for link in pairs(inputs and inputs.native or {}) do
                    if tonumber(link:match("item:(%d+)")) == itemId
                        and (not exactKeys or exactKeys[rating:NormalizeLink(itemId, link)]) then affected = true; break end
                end
            end
            if affected then
                local active = self:IsWorkspaceTargetActive(target)
                target.stale = true
                if active then
                    self.currentFilterPayload, self.currentWorkspaceTarget = nil, nil
                    self:ScheduleRefresh(nil, "item stats ready")
                end
                self:ScheduleWorkspacePreparation()
            end
        end
    end
    return activeEndgame
end

function UI:GetProgressionCacheKey()
    local livePhase = BigBiSList.GetCurrentPhaseKey and BigBiSList:GetCurrentPhaseKey() or "PR"
    local selectedPhase = BigBiSList.GetCharacterDB and (self:GetSelection() or {}).phase or nil
    return tostring((BigBiSListData or {}).active_schedule) .. ":" .. tostring(livePhase) .. ":" .. tostring(selectedPhase)
end

function UI:PreparedViewKey(kind, selection, phase, level, filters, owned, scope, target)
    local rating = BigBiSList.ForeverGearRating
    if not self.HasIndexedGear or not self:HasIndexedGear() or not owned or owned.equippedOnly
        or owned.inventoryIncomplete or owned.bagsIncomplete then return end
    local scorer = BigBiSList.ForeverScoring
    local player = BigBiSList:GetTooltipPlayerContext()
    local char = BigBiSList:GetCharacterDB()
    local access = target and target.access or self.currentAccess or self:BuildAccessState()
    local items = {}
    for id, state in pairs(owned) do if type(id) == "number" then items[id] = state end end
    local density = target and target.density or self:GetDensityMetrics()
    local state = target and target.state or self:GetViewState()
    local encounter = BigBiSList:GetEncounterSignature()
    local published = BigBiSListData.published_gear
    local variants = (kind == "bis-list-rows" or kind == "endgame-phase") and published and published.variant_signature
    if kind == "checked-upgrades" then
        -- An exact item keeps its verdict when the player narrows the
        -- table, changes sort order or opts into additional candidates.
        return rating:SavedInputKey(kind, scope, selection.class, selection.spec, phase, level,
            filters.purpose, published and published.variant_signature, self:GetProgressionCacheKey(),
            self:GetDefenseSignature(), scorer and scorer:GetPlayerTalentSignature(),
            player and player.spec, player and player.level, access.playerRace, access.playerSide,
            access.professions, BigBiSList:GetGuideMarket(access.playerSide), encounter,
            rating:SavedGearKey(owned), items, BigBiSList:GetGearReferenceKey(player, selection.spec))
    end
    if kind == "bis-list-rows" and phase == "PR" and filters and filters.guideOnly and not filters.alternativeSlots then
        -- This page contains only the published rows. The live display
        -- supplies ownership and applies character filters after restore.
        return rating:SavedInputKey(kind, "published/1", selection.class, selection.spec, phase,
            filters.purpose, filters.race, filters.faction, variants, self:GetProgressionCacheKey())
    end
    return rating:SavedInputKey(kind, "complete-sections", selection.class, selection.spec, phase, level, filters, scope,
        state.groupBy, state.sort, state.sortDirection, state.activitySort,
        target and target.upgradesView or (not target and self.upgradesView), density, target and target.mode or selection.mode, self:GetProgressionCacheKey(), self:GetDefenseSignature(),
        scorer and scorer:GetPlayerTalentSignature(), player and player.spec, player and player.level,
        access.playerRace, access.playerSide, access.professions, BigBiSList:GetGuideMarket(access.playerSide),
        char.ignoredItems, char.wishlist,
        char.leveling and char.leveling.manualLevel, rating:SavedGearKey(owned), items,
        kind == "wishlist" and rating.wishlistFormatVersion or nil, encounter ~= "///" and encounter or nil,
        variants or kind == "bis-list-search" and BigBiSListData.runtime_indexes.discovery_revision or nil,
        BigBiSList:GetGearReferenceKey(player, selection.spec))
end

function UI:RequestViewQuery(key, build)
    local rating = BigBiSList.ForeverGearRating
    if not rating then return self:GetCachedViewQuery(key, build) end
    local cache = self:GetCachedViewQuery("prepared/" .. key, function() return {} end)
    local filters = self.currentFilterPayload
    local selection, owned, phase = self:GetSelection(), self.currentOwned, self:GetEffectivePhaseKey()
    local function current() return self.currentFilterPayload == filters and self:IsPreparationRequested() end
    local request = rating:RequestPreparation(cache, key, function(checkpoint, progress)
        if key == "enhance" then return build(checkpoint, progress) end
        local identity = self:PreparedViewKey(key, selection, phase, filters.level, filters, owned)
        local restored = rating:GetSavedPreparedPage(owned, identity, checkpoint, nil, key)
        if restored and current() and self:CanPublishOwned(owned) then return restored end
        local inputs = rating:GetSavedInputs()
        local result = build(checkpoint, progress)
        if not result.statsPending or not next(result.statsPending) then
            rating:QueuePreparedPage(owned, identity, result, inputs, current)
        end
        return result
    end, current,
        function() self:ScheduleRefresh(nil, "view ready") end, 1)
    if request.job then rating:TagWork(request.job, "view query", "visible request", key) end
    if request.state == "ready" then return request.result end
    if self:IsWindowRequested() and not self.hasRenderedContent then
        self:RenderEmpty(request.state == "failed" and "Unavailable" or "Loading")
    end
end

function UI:GetCachedViewQuery(cacheKey, builder)
    local progressionKey = self:GetProgressionCacheKey()
    if self.currentViewQueryContext ~= progressionKey then
        self.currentViewQueryCache = {}
        self.currentViewQueryContext = progressionKey
    end
    self.currentViewQueryCache = self.currentViewQueryCache or {}
    if self.currentViewQueryCache[cacheKey] ~= nil then
        return self.currentViewQueryCache[cacheKey]
    end
    self:CountPerformance("queryBuilds")
    local result = builder()
    self.currentViewQueryCache[cacheKey] = result
    return result
end

function UI:SanitizeFilterPayloadForView(payload, tabName)
    tabName = tabName or normalizeTabName((self:GetSelection() or {}).tab)
    if tabName == "Enhance" then
        payload.rankGroup = "all"
        payload.rankGroups = {}
        payload.ownedState = "all"
        payload.upgradeMode = "all"
        payload.longevity = "all"
        payload.binding = "all"
        payload.boe = "all"
        payload.slots = {}
    elseif tabName == "Wishlist" then
        payload.upgradeMode = "all"
        payload.longevity = "all"
    elseif tabName == "Gear Guide" then
        payload.upgradeMode = "all"
        payload.longevity = "all"
        payload.rankGroup = payload.recommendationCategory or "all"
        payload.rankGroups = {}
    end
    return payload
end

function UI:SaveWindow()
    if not self.frame or not accountDB() then
        return
    end

    local window = accountDB().profile.window
    local point, _, relativePoint, x, y = self.frame:GetPoint(1)
    window.point = point or "CENTER"
    window.relativePoint = relativePoint or "CENTER"
    window.x = x or 0
    window.y = y or 0
    window.width = self.frame:GetWidth()
    window.height = self.frame:GetHeight()
    window.scale = self.frame:GetScale()
end

function UI:GetResizeBounds()
    local parent = self.frame and self.frame.GetParent and self.frame:GetParent() or UIParent
    local parentWidth = parent and parent.GetWidth and parent:GetWidth()
    local parentHeight = parent and parent.GetHeight and parent:GetHeight()

    if (not parentWidth or parentWidth <= 0) and GetScreenWidth then
        parentWidth = GetScreenWidth()
    end
    if (not parentHeight or parentHeight <= 0) and GetScreenHeight then
        parentHeight = GetScreenHeight()
    end

    local scale = self.frame and self.frame:GetScale() or 1
    if scale <= 0 then scale = 1 end
    local maxWidth = math.floor((parentWidth or DEFAULT_WIDTH) / scale - RESIZE_SCREEN_MARGIN)
    local maxHeight = math.floor((parentHeight or DEFAULT_HEIGHT) / scale - RESIZE_SCREEN_MARGIN)
    maxWidth = math.max(1, maxWidth)
    maxHeight = math.max(1, maxHeight)

    local minWidth = math.min(MIN_WIDTH, maxWidth)
    local minHeight = math.min(MIN_HEIGHT, maxHeight)
    return minWidth, minHeight, maxWidth, maxHeight
end

function UI:ApplyResizeBounds()
    if not self.frame then
        return
    end

    local minWidth, minHeight, maxWidth, maxHeight = self:GetResizeBounds()
    if self.frame.SetResizeBounds then
        self.frame:SetResizeBounds(minWidth, minHeight, maxWidth, maxHeight)
    else
        if self.frame.SetMinResize then
            self.frame:SetMinResize(minWidth, minHeight)
        end
        if self.frame.SetMaxResize then
            self.frame:SetMaxResize(maxWidth, maxHeight)
        end
    end
end

function UI:RestoreWindow()
    local window = accountDB().profile.window
    self.frame:SetScale(window.scale or 1)
    self:ApplyResizeBounds()
    local minWidth, minHeight, maxWidth, maxHeight = self:GetResizeBounds()
    local width = clamp(window.width or DEFAULT_WIDTH, minWidth, maxWidth)
    local height = clamp(window.height or DEFAULT_HEIGHT, minHeight, maxHeight)

    self.frame:SetSize(width, height)
    self.frame:ClearAllPoints()
    self.frame:SetPoint(window.point or "CENTER", UIParent, window.relativePoint or "CENTER", window.x or 0, window.y or 0)
end

function UI:ResetWindowLayout()
    local window = accountDB().profile.window
    window.point = "CENTER"
    window.relativePoint = "CENTER"
    window.x = 0
    window.y = 0
    window.width = DEFAULT_WIDTH
    window.height = DEFAULT_HEIGHT
    window.scale = 1
    window.inspectorVisible = false
    self:RestoreWindow()
    self:ApplyResizeBounds()
    self:SetStatusMessage("Window layout reset")
    self.bodyLayoutSignature = nil
    self:Invalidate("layout", "window-reset")
    self:ScheduleLayoutRefresh("window-reset")
end

function UI:GetClassDropdownItems()
    local selection = self:GetSelection()
    local items = {}
    for _, className in ipairs(BigBiSList:GetClassSpecIndex().classNames) do
        table.insert(items, {
            value = className,
            text = className,
            checked = className == selection.class,
        })
    end
    return items
end

function UI:GetSpecDropdownItems()
    local selection = self:GetSelection()
    if BigBiSList.isForever then
        local index, items = BigBiSList:GetClassSpecIndex(), {}
        for _, class in ipairs(index.classNames) do
            for _, spec in ipairs(index.specsByClass[class]) do
                items[#items+1]={value=class.."/"..spec.name,text=class.." · "..spec.name,
                    checked=selection.class==class and selection.spec==spec.name}
            end
        end
        return items
    end
    local specs = BigBiSList:GetClassSpecIndex().specsByClass[selection.class] or {}
    local items = {}
    for _, spec in ipairs(specs) do
        table.insert(items, {
            value = spec.name,
            text = spec.name,
            checked = spec.name == selection.spec,
        })
    end
    return items
end

function UI:GetFacetDropdownItems(values, labels, selectedValues, clearText, emptyText)
    local items = {}
    if BigBiSList.isForever or tableHasAnyEnabled(selectedValues) then
        table.insert(items, {
            value = "__clear",
            text = clearText or "Clear",
            notCheckable = true,
            keepShownOnClick = BigBiSList.isForever,
        })
    end

    if #(values or {}) == 0 then
        table.insert(items, {
            value = "__empty",
            text = emptyText or "No options",
            disabled = true,
            notCheckable = true,
        })
        return items
    end

    for _, value in ipairs(values or {}) do
        table.insert(items, {
            value = value,
            text = labels[value] or value,
            checked = type(selectedValues) == "table" and selectedValues[value] == true,
            isChecked = BigBiSList.isForever and function() return selectedValues and selectedValues[value] == true end,
            isNotRadio = true,
            keepShownOnClick = true,
        })
    end
    return items
end

function UI:GetFacetDropdownText(allLabel, prefix, selectedValues, labels)
    local count = selectedValuesCount(selectedValues)
    if count == 0 then
        return allLabel
    elseif count == 1 then
        local value = firstSelectedValue(selectedValues)
        return prefix .. ": " .. (labels[value] or value)
    end
    return prefix .. ": " .. tostring(count)
end

function UI:GetSourceDropdownItems()
    local filters = self:GetFilters()
    return self:GetFacetDropdownItems(self:GetAvailableSourceTypeValues(), BigBiSList:GetSourceTypeLabels(), filters.sourceTypes, "Clear sources", "No source options")
end

function UI:GetSourceDropdownText()
    return self:GetFacetDropdownText("All sources", "Sources", self:GetFilters().sourceTypes, BigBiSList:GetSourceTypeLabels())
end

function UI:GetZoneDropdownItems()
    local filters = self:GetFilters()
    return self:GetFacetDropdownItems(self:GetAvailableZoneValues(), {}, filters.zones, "Clear zones", "No zone options")
end

function UI:GetZoneDropdownText()
    return self:GetFacetDropdownText("All zones", "Zones", self:GetFilters().zones, {})
end

function UI:GetCostDropdownItems()
    local filters = self:GetFilters()
    return self:GetFacetDropdownItems(self:GetAvailableCostValues(), self:GetAvailableCostLabels(), filters.costs, "Clear costs", "No cost options")
end

function UI:GetCostDropdownText()
    local selected = self:GetFilters().costs
    local labels = tableHasAnyEnabled(selected) and self:GetAvailableCostLabels() or COST_FILTER_LABELS
    return self:GetFacetDropdownText("All costs", "Costs", selected, labels)
end

function UI:GetVendorDropdownItems()
    local filters = self:GetFilters()
    return self:GetFacetDropdownItems(self:GetAvailableVendorValues(), self:GetAvailableVendorLabels(), filters.vendors, "Clear vendors", "No vendor options")
end

function UI:GetVendorDropdownText()
    local selected = self:GetFilters().vendors
    local labels = tableHasAnyEnabled(selected) and self:GetAvailableVendorLabels() or {}
    return self:GetFacetDropdownText("All vendors", "Vendors", selected, labels)
end

function UI:GetReputationDropdownItems()
    local filters = self:GetFilters()
    return self:GetFacetDropdownItems(self:GetAvailableReputationValues(), {}, filters.reputations, "Clear reps", "No rep options")
end

function UI:GetReputationDropdownText()
    return self:GetFacetDropdownText("All reps", "Reps", self:GetFilters().reputations, {})
end

function UI:GetRankFilterValuesAndLabels()
    if self:IsLevelingMode() then
        return LEVELING_RANK_FILTER_ORDER, LEVELING_RANK_FILTER_LABELS
    end
    return RANK_FILTER_ORDER, RANK_FILTER_LABELS
end

local selectedFacetKeys

local function filterDropdownItems(values, labels, selectedValue)
    local items = {}
    for _, value in ipairs(values) do
        table.insert(items, {
            value = value,
            text = labels[value] or value,
            checked = selectedValue == value,
        })
    end
    return items
end

function UI:GetRankDropdownItems()
    local filters = self:GetFilters()
    local order, labels = self:GetRankFilterValuesAndLabels()
    local values = {}
    for _, value in ipairs(order) do
        if value ~= "all" then
            table.insert(values, value)
        end
    end
    return self:GetFacetDropdownItems(values, labels, filters.rankGroups, "Clear ranks", "No rank options")
end

function UI:GetRankDropdownText()
    local _, labels = self:GetRankFilterValuesAndLabels()
    if self:IsLevelingMode() then
        local selectedLabels = {}
        for _, value in ipairs(selectedFacetKeys(self:GetFilters().rankGroups, labels)) do
            if labels[value] then
                table.insert(selectedLabels, labels[value])
            end
        end
        if #selectedLabels == 0 then
            return "All categories"
        elseif #selectedLabels == 1 then
            return "Category: " .. selectedLabels[1]
        end
        return "Categories: " .. tostring(#selectedLabels)
    end
    return self:GetFacetDropdownText("All ranks", "Ranks", self:GetFilters().rankGroups, labels)
end

function UI:GetRecommendationCategoryDropdownItems()
    local state = self:GetViewState("Gear Guide")
    local labels = { all = "All recommendation categories" }
    for key, label in pairs(LEVELING_RANK_FILTER_LABELS) do
        labels[key] = label
    end
    return filterDropdownItems(LEVELING_RANK_FILTER_ORDER, labels, state.recommendationCategory or "all")
end

function UI:GetRecommendationCategoryDropdownText()
    local value = self:GetViewState("Gear Guide").recommendationCategory or "all"
    return value == "all" and "All recommendation categories"
        or ("Category: " .. (LEVELING_RANK_FILTER_LABELS[value] or value))
end

function UI:GetOwnedDropdownItems()
    local filters = self:GetFilters()
    return filterDropdownItems(OWNED_FILTER_ORDER, OWNED_FILTER_LABELS, filters.ownedState or "all")
end

function UI:GetUpgradeModeDropdownItems()
    local filters = self:GetFilters()
    return filterDropdownItems(UPGRADE_MODE_ORDER, UPGRADE_MODE_LABELS, filters.upgradeMode == "actual" and "candidates" or (filters.upgradeMode or "candidates"))
end

function UI:GetBoeDropdownItems()
    local filters = self:GetFilters()
    return filterDropdownItems(BOE_FILTER_ORDER, BOE_FILTER_LABELS, filters.boe or "all")
end

function UI:GetLongevityDropdownItems()
    local filters = self:GetFilters()
    return filterDropdownItems(LONGEVITY_FILTER_ORDER, LONGEVITY_FILTER_LABELS, filters.longevity or "all")
end

function UI:GetSituationChoices(selection)
    selection = selection or self:GetSelection()
    local definitions = BigBiSListData.published_gear and BigBiSListData.published_gear.situations
    local slots = definitions and BigBiSList:GetPublishedGear(selection.class, selection.spec, selection.phase)
    local choices, labels = {"all"}, {all = "All situations"}
    for _, claims in pairs(slots or {}) do
        for _, claim in ipairs(claims) do
            for _, key in ipairs(claim.situations or {}) do
                if not labels[key] then
                    choices[#choices + 1], labels[key] = key, definitions[key].label
                end
            end
        end
    end
    table.sort(choices, function(a, b) return a == "all" and b ~= "all" or b ~= "all" and labels[a] < labels[b] end)
    return choices, labels
end

function UI:GetSlotDropdownItems()
    local values = {}
    local labels = {}
    for _, slotFilter in ipairs(BigBiSList:GetDisplaySlotFilters()) do
        table.insert(values, slotFilter.key)
        labels[slotFilter.key] = slotFilter.label
    end
    return self:GetFacetDropdownItems(values, labels, self:GetFilters().slots, "Clear slots", "No slot options")
end

function UI:GetSlotDropdownText()
    return self:GetFacetDropdownText("All slots", "Slots", self:GetFilters().slots, self:GetSlotFilterLabels())
end

local SORT_LABELS = {
    most_loot = "Most loot", best_upgrade = "Best upgrade", most_upgrades = "Most upgrades",
    stat_rank = "Stat rank",
    priority = "Pursuit priority",
    rank = "Guide rating",
    item = "Item name",
    slot = "Slot",
    value = "Value",
    source = "Source",
    location = "Location",
    owned = "Owned",
    expansion = "Expansion value",
    recommendation = "Recommendation",
}

function UI:IsPublishedBisList()
    return BigBiSList.isForever and BigBiSListData.published_gear ~= nil
        and self:GetViewKey() == "bisList" and not self:IsLevelingMode()
end

function UI:IsPublishedGuideRow(data, mode)
    if not (BigBiSList.isForever and BigBiSListData.published_gear and data and data.item_id) then return false end
    return data.published_pick ~= nil or mode == "phase" and self:IsPublishedBisList() and not data.catalogOnly
        or mode == "comparison" and self.slotComparison and self.slotComparison.compact
end

function UI:GetSortOptions()
    local viewKey = self:GetViewKey()
    if self:IsPublishedBisList() then return { "stat_rank", "best_upgrade", "slot", "item", "source", "location", "owned" } end
    if self:IsLevelingActivityView() and not self.levelingActivity then return { "most_loot", "best_upgrade", "most_upgrades" } end
    if viewKey == "upgrades" then
        if BigBiSList.isForever then return { "priority", "best_upgrade", "slot", "item", "source", "location", "owned" } end
        return { "priority", "slot", "item", "source", "location", "owned" }
    elseif viewKey == "bisList" then
        if BigBiSList.isForever then return { "stat_rank", "best_upgrade", "item", "source", "location", "owned" } end
        return { "rank", "item", "source", "location", "owned" }
    elseif viewKey == "gearGuide" then
        if BigBiSList.isForever then return { "stat_rank", "best_upgrade", "slot", "item", "source", "location", "owned" } end
        return { "priority", "slot", "item", "source", "location", "owned" }
    elseif viewKey == "enhancements" then
        return { "recommendation", "item", "slot", "source", "owned" }
    elseif viewKey == "wishlist" then
        if BigBiSList.isForever then return { "priority", "best_upgrade", "item", "slot", "source", "location", "owned" } end
        return { "priority", "item", "slot", "source", "location", "owned" }
    end
    return { "slot", "item" }
end

function UI:GetSortDropdownItems()
    local overview = self:IsLevelingActivityView() and not self.levelingActivity
    local selected = overview and (self:GetViewState().activitySort or "most_loot") or self:GetViewState().sort or self:GetSortOptions()[1]
    local items = {}
    for _, value in ipairs(self:GetSortOptions()) do
        table.insert(items, {
            text = self:GetSortLabel(value),
            value = value,
            checked = selected == value,
        })
    end
    local state = self:GetViewState()
    if overview then return items end
    local direction = state.sortDirection or self:GetDefaultSortDirection(selected)
    items[#items+1] = {text="Ascending", value="__asc", checked=direction=="asc"}
    items[#items+1] = {text="Descending", value="__desc", checked=direction=="desc"}
    if self:IsPublishedBisList() then items[#items+1]={text="Reset sort", value="__reset"} end
    return items
end

function UI:GetSortLabel(key)
    if key=="best_upgrade" and self:IsRaidTier() and self:GetViewKey()=="bisList" then
        local selection=self:GetSelection()
        if self:GetRaidBrowsePurpose(selection)=="both" then
            local first=BigBiSList.ForeverGearRating:GetEndgamePurpose(selection.class,selection.spec)
            return first=="survival" and "Best Survival" or "Best Sustain"
        end
    end
    if key == "stat_rank" and self:IsPublishedBisList() then return "Guide order" end
    return SORT_LABELS[key] or key
end

function UI:GetSortDropdownText()
    local state = self:GetViewState()
    if self:IsLevelingActivityView() and not self.levelingActivity then return SORT_LABELS[state.activitySort] or "Most loot" end
    local sortKey = state.sort or self:GetSortOptions()[1]
    return self:GetSortLabel(sortKey)
end

function UI:GetDefaultSortDirection(sortKey)
    local view = self:GetViewKey()
    if sortKey == "priority" and (view == "gearGuide" or view == "wishlist") then return "asc" end
    return (sortKey == "item" or sortKey == "slot" or sortKey == "source" or sortKey == "location"
        or sortKey == "rank" or sortKey == "recommendation" or sortKey == "stat_rank") and "asc" or "desc"
end

function UI:SelectSort(sortKey)
    if self.ResetGuidePublication then self:ResetGuidePublication() end
    local state = self:GetViewState()
    if self:IsLevelingActivityView() and not self.levelingActivity then
        state.activitySort = sortKey
        self:RefreshListChoice("activity-sort", "presentation"); return
    end
    if sortKey == "__reset" then
        state.sort, state.sortDirection=nil,nil
        self:RefreshListChoice("sort","presentation")
        return
    end
    if sortKey == "__asc" or sortKey == "__desc" then
        state.sortDirection = sortKey:sub(3)
        self:RefreshListChoice("sort", "presentation"); return
    end
    if state.sort ~= sortKey then
        state.sort = sortKey
        state.sortDirection = self:GetDefaultSortDirection(sortKey)
    end
    self:RefreshListChoice("sort", "presentation")
end

function UI:IsLevelingActivityView()
    return BigBiSList.isForever and self:GetViewKey() == "gearGuide"
        and self:IsLevelingMode() and self:GetViewState().groupBy == "activity"
end

function UI:GetListGrouping(tab, state, referenceOnly)
    if tab == "By Slot" and self:IsRaidTier() and (state.groupBy or "slot") == "slot"
        and not state.outfitBySlot and self:GetRaidOutfit(self:GetSelection()) then return "outfit" end
    if tab == "Upgrades" then
        if referenceOnly and (state.groupBy == nil or state.groupBy == "priority") then return "slot" end
        return state.groupBy or "priority"
    end
    if state.groupBy == "dungeons" and not self:IsRaidTier() and not (self.IsDungeonView and self:IsDungeonView()) then return "slot" end
    return state.groupBy or (tab == "Wishlist" and "none" or "slot")
end

function UI:GetGroupingDropdownItems()
    local tab = self:GetSelection().tab
    local state = self:GetViewState()
    local referenceOnly = self.renderModel and self.renderModel.referenceOnly
    local values = (tab == "Upgrades") and { "priority", "activity", "none" }
        or ((tab == "Wishlist") and { "activity", "none" } or { "slot", "activity", "none" })
    if tab == "Upgrades" and BigBiSList.isForever then
        values = referenceOnly and { "slot", "activity", "none" } or { "priority", "slot", "activity", "none" }
    end
    if tab == "By Slot" and BigBiSList.isForever then values = { "slot", "priority", "activity", "none" } end
    if tab == "By Slot" and BigBiSList.isForever and self:GetEffectivePhaseKey() == "PR" then
        values[#values + 1] = "dungeons"
    end
    if tab == "By Slot" and self:IsRaidTier() then
        values = { "slot", "dungeons", "raids", "sets" }
        if self:GetRaidOutfit(self:GetSelection()) then table.insert(values, 1, "outfit") end
    end
    local items = filterDropdownItems(values, { priority = "By priority", activity = "By activity", slot = "By slot", outfit = "Outfit",
        dungeons = "Dungeons", raids = "Raids", sets = "Tier Sets", none = "Ungrouped" },
        self:GetListGrouping(tab, state, referenceOnly))
    if self:IsLevelingActivityView() and not self.levelingActivity then return items end
    local model = self.renderModel
    local source = model and (model.sourceModel or model)
    if BigBiSList.isForever and model and model.disclosures and model.disclosures.total > 0 then
        items[#items+1] = {text="Expand all",value="expand",notCheckable=true}
        items[#items+1] = {text="Collapse all",value="collapse",notCheckable=true}
    end
    local labels = {}
    local selected
    for _, entry in ipairs(source and source.entries or {}) do
        if self.selectedRowKey and entry.kind == "row" and entry.sectionKey
            and model.hiddenSections and model.hiddenSections[entry.sectionKey]
            and self:GetRowKey(entry.data, entry.mode) == self.selectedRowKey then
            selected = entry.sectionKey
        end
        if entry.kind == "section" and entry.disclosable then
            local parent = labels[entry.parentSection]
            local title = parent and (parent .. " / " .. entry.title) or entry.title
            labels[entry.sectionKey] = title
            items[#items+1] = { text = "Jump to " .. title, value = "jump:" .. entry.sectionKey, notCheckable = true }
        end
    end
    if selected then
        table.insert(items, #values + 1, {text="Reveal selected item", value="reveal:"..selected, notCheckable=true})
    end
    return items
end

function UI:LayoutResultStatus()
    local status, total = self.resultCountText, self.resultTotal
    if not total then return end
    status:ClearAllPoints()
    local long = BigBiSList.isForever and status:GetStringWidth() > total:GetWidth() and not self.raidInline
    if long then
        status:SetPoint("RIGHT", self.settingsButton, "LEFT", -8, 0)
        if self.tabBar.inHeader and self.lastDestination then
            status:SetPoint("LEFT", self.lastDestination, "RIGHT", 10, 0)
        else
            status:SetWidth(math.max(120, self.titleBar:GetWidth() - 420))
        end
        total:Show()
    else
        status:SetPoint("LEFT", total, "LEFT", 0, 0)
        status:SetWidth(total:GetWidth())
        total:Hide()
    end
    status:Show()
end

function UI:UpdateDisclosureControls(layoutOnly)
    if not self.expandSections or not self.groupDropdown then return end
    local model = self.renderModel
    local active = model and model.viewKey == self:GetViewKey() and model.disclosures
    local visible = active and active.total > 0 and self.groupDropdown:IsShown() and not self.slotComparison
        and self:GetListGrouping(self:GetSelection().tab, self:GetViewState(), model.referenceOnly) ~= "none"
    local canCollapse = visible and active.closed < active.total
    self.expandSections:SetShown(visible and (not BigBiSList.isForever or not canCollapse) or false)
    self.collapseSections:SetShown(visible and (not BigBiSList.isForever or canCollapse) or false)
    if visible then
        self.expandSections:SetEnabled(active.closed > 0)
        self.collapseSections:SetEnabled(active.closed < active.total)
    end
    if not layoutOnly and model and model.viewKey == self:GetViewKey() and self.resultTotal then
        local count = model.rowCount or 0
        local text = visible and active.visible < count and (active.visible .. " of " .. count)
            or count .. (count == 1 and " result" or " results")
        if model.raid and self.raidInline and visible and active.visible<count then
            text=active.visible.." of "..count.." shown"
        end
        self.resultTotal:SetText(text)
        self.resultCountText:SetText(model.resultText or text)
        self:LayoutResultStatus()
    end
end

function UI:SelectGrouping(value)
    local reveal = value:match("^reveal:(.+)$")
    if reveal or value == "expand" or value == "collapse" or value:sub(1,5) == "jump:" then
        local active = self.renderModel
        if not active or active.viewKey ~= self:GetViewKey() then return end
        local state = self:GetViewState()
        local groups = copyStateValues(state.collapsedGroups)
        local jump = reveal or value:match("^jump:(.+)$")
        local entries = active.disclosures and active.disclosures.entries or {}
        if jump then
            if not entries[jump] then return end
            local key = jump
            while key and entries[key] do
                groups[key] = false
                key = entries[key].parentSection
            end
        else
            for key in pairs(entries) do groups[key] = value == "collapse" end
        end
        state.collapsedGroups = groups
        self:RefreshListSections()
        local target = jump and self.renderModel.visibleSections[jump]
        if reveal then
            for _, entry in ipairs(self.renderModel.entries) do
                if entry.sectionKey == reveal and entry.kind=="row" and self:GetRowKey(entry.data, entry.mode) == self.selectedRowKey then
                    target = entry
                    break
                end
            end
        end
        if target then self.contentScroll:SetVerticalScroll(math.min(target.top, self.contentScroll:GetVerticalScrollRange())) end
    else
        if value == "dungeons" or self.IsDungeonView and self:IsDungeonView() then
            self:BeginNavigationChange("activity-overview")
            self.dungeonFocus = nil
        end
        if self:IsRaidTier() and self:GetSelection().tab=="By Slot" and self:GetRaidOutfit(self:GetSelection())
            and (value=="slot" or value=="outfit") then
            local state = self:GetViewState()
            state.outfitBySlot = value=="slot"
            if state.groupBy=="slot" then self:RefreshListChoice("outfit grouping", "presentation"); return end
            value = "slot"
        end
        self:SetViewStateValue(nil, "groupBy", value)
    end
end

function UI:GetEnhancementTypeDropdownItems()
    if BigBiSList.isForever then
        return filterDropdownItems({"all","enchant","consumable"},
            {all="All", enchant="Enchants", consumable="Consumables"}, self:GetViewState("Enhance").type)
    end
    local state = self:GetViewState("Enhance")
    return filterDropdownItems(
        { "all", "gem", "enchant", "consumable" },
        { all = "All enhancements", gem = "Gems", enchant = "Enchants", consumable = "Consumables" },
        state.type or "all"
    )
end

function UI:GetEnhancementAppliedDropdownItems()
    if BigBiSList.isForever then
        return filterDropdownItems(self.enhancementStatuses,
            self.enhancementLabels, self:GetViewState("Enhance").appliedState)
    end
    local state = self:GetViewState("Enhance")
    return filterDropdownItems(
        { "all", "missing", "applied" },
        { all = "All applied states", missing = "Missing", applied = "Applied / owned" },
        state.appliedState or "all"
    )
end

function UI:GetWishlistRelevanceDropdownItems()
    local state = self:GetViewState("Wishlist")
    local className = (self:GetSelection() or {}).class or "class"
    return filterDropdownItems(
        { "all", "selected", "class" },
        { all = "All saved items", selected = "Selected spec", class = "Any " .. className .. " spec" },
        state.relevance or "all"
    )
end

function UI:GetRowKey(data, mode)
    if not data then return nil end
    if data.phase == "raid-1" and data.stat_identity then
        return table.concat({"raid", data.stat_identity, data.outfitPosition or "", data.slotKey or "", data.copyIdentity or ""}, "\031")
    end
    if data.published_pick then
        local key = "published\031" .. data.published_pick.source .. "\031" .. data.published_pick.id
        if mode == "comparison" then return table.concat({key, data.slotKey or "", data.copyIdentity or ""}, "\031") end
        return key
    end
    local entityType = data.entity_type or (data.spell_id and "spell") or "item"
    local entityId = data.entity_id or data.spell_id or data.item_id
    if not entityId then return nil end
    return table.concat({ entityType, tostring(entityId), tostring(data.slot or data.slot_key or ""),
        tostring(data.copyIdentity or data.stat_identity or data.variant_id or data.variant_label or data.rank_label or "") }, "\031")
end

function UI:GetNavigationContextKey()
    local selection = self:GetSelection() or {}
    local progression = self:IsLevelingMode()
        and (BigBiSList.GetSelectedLevelingLevel and BigBiSList:GetSelectedLevelingLevel() or MAX_LEVELING_LEVEL)
        or selection.phase
    local key = { self:GetViewKey(), tostring(selection.mode), tostring(selection.class), tostring(selection.spec), tostring(progression) }
    if BigBiSList.isForever and key[1] == "enhancements" then key[#key+1] = self:GetViewState().type or "all" end
    if self:IsRaidTier() then
        if key[1] == "bisList" then key[#key + 1] = self:GetViewState().groupBy or "slot" end
        local outfit = self:GetRaidOutfit(selection)
        key[#key + 1] = BigBiSList:GetRaidPublisher()
        key[#key + 1] = outfit and outfit.name or "slots"
        key[#key + 1] = self:GetRaidBrowsePurpose(selection)
    end
    if key[1] == "bisList" and BigBiSList.ForeverGearRating and selection.phase == "PR" then
        key[#key + 1] = self:GetBisPurpose(selection)
    end
    if self:IsLevelingActivityView() then
        key[#key + 1] = "activity"
        key[#key + 1] = self.levelingActivity or ""
    elseif self.IsDungeonView and self:IsDungeonView() then
        key[#key + 1] = "dungeons"
        key[#key + 1] = self:GetDungeonFocus() or ""
    end
    return table.concat(key, "\031")
end

function UI:ClearSelectedRow()
    self.pendingDetailsRequest, self.detailsDestination = nil, nil
    self.selectedItemId = nil
    self.selectedItemData = nil
    self.selectedItemMode = nil
    self.selectedEntityType = nil
    self.selectedRowKey = nil
    if self.detailsScroll and self.detailsScroll.SetVerticalScroll then self.detailsScroll:SetVerticalScroll(0) end
end

function UI:CaptureNavigationState()
    local scroll = self.contentScroll
    local contextKey = self.renderedContextKey or self:GetNavigationContextKey()
    local deferred = self.deferredEndgameSelection
    local waiting = deferred and deferred.contextKey == contextKey and not self.selectedRowKey and deferred or nil
    local state = {
        scroll = scroll and scroll.GetVerticalScroll and scroll:GetVerticalScroll() or 0,
        selectedRowKey = self.selectedRowKey or (waiting and waiting.selectedRowKey),
        detailsScroll = waiting and waiting.detailsScroll
            or self.detailsScroll and self.detailsScroll.GetVerticalScroll and self.detailsScroll:GetVerticalScroll() or 0,
    }
    local function anchor(entry)
        state.anchorKey = self:GetRowKey(entry.data, entry.mode)
        if not state.anchorKey and entry.activityName then state.anchorKey = "activity/" .. entry.activityName end
        state.anchorOffset = state.scroll - entry.top
        state.anchorSpan, state.anchorIndex = entry.span, entry.spanIndex
        state.anchorSection = entry.sectionKey
    end
    local reading, viewport = nil, scroll and scroll:GetHeight() or 0
    for _, frame in ipairs(self.activeRenderFrames or {}) do
        local hovered = frame.hovered or self.renderModel and self.renderModel.packed and frame.IsMouseOver and frame:IsMouseOver()
        if (hovered or frame.selected) and self:IsCurrentRenderFrame(frame) then
            local entry = frame.__bigBisBoundRenderEntry
            if (entry.kind == "row" or entry.activityName) and entry.bottom > state.scroll and entry.top < state.scroll + viewport then
                reading = entry
                if hovered then break end
            end
        end
    end
    if reading then
        anchor(reading)
    else
        self:VisitListEntries(self.renderModel, state.scroll, math.huge, function(entry)
            if (entry.kind == "row" or entry.activityName) and entry.bottom > state.scroll then
                anchor(entry)
                return false
            end
        end)
    end
    self.navigationStates = self.navigationStates or {}
    self.navigationStates[contextKey] = state
    if self.renderModel and self.renderModel.raid and self.renderModel.contextKey == contextKey then
        BigBiSList:GetCharacterDB().raidViewport = {context = contextKey, scroll = state.scroll}
    end
    return state
end

function UI:SavePreparedViewport()
    local model, scroll = self.renderModel, self.contentScroll
    if not BigBiSList.isForever or not model or not (model.packed or model.raid) or self.pendingNavigation
        or not scroll or not scroll:IsShown() then return end
    local context = self:GetNavigationContextKey()
    if model.contextKey ~= context then return end
    if model.raid then
        BigBiSList:GetCharacterDB().raidViewport = {context = context, scroll = scroll:GetVerticalScroll()}
        return
    end
    BigBiSList:GetCharacterDB().preparedViewport = {context = context, scroll = scroll:GetVerticalScroll()}
    self.savedViewportApplied = true
end

function UI:GetSavedPreparedViewport(context)
    if self.savedViewportApplied then return end
    local saved = BigBiSList:GetCharacterDB().preparedViewport
    if type(saved) == "table" and saved.context == context and type(saved.scroll) == "number"
        and saved.scroll > 0 and saved.scroll < math.huge then return saved end
end

function UI:BeginNavigationChange(reason, leavingComparison)
    local rating = BigBiSList.ForeverGearRating
    if rating then rating:NotePlayerInput() end
    if self.ResetGuidePublication then self:ResetGuidePublication() end
    if reason ~= "filter" then self:SetSlotPickerOpen(false) end
    local comparisonClosed = self.IsSlotComparisonOpen and self:IsSlotComparisonOpen()
        and self:CloseSlotComparison(leavingComparison)
    -- Compare already saved the departed workspace when it opened. A tab
    -- change can use that history without painting its hidden inspector again.
    if not self.pendingNavigation and not (leavingComparison and comparisonClosed) then self:CaptureNavigationState() end
    self.deferredEndgameSelection = nil
    local restore = BigBiSList.isForever and reason == "phase" or reason == "tab" or reason == "content-mode" or reason == "activity-overview"
    self.pendingNavigation = { restore = restore, reset = not restore }
    if reason ~= "filter" then self:ClearSelectedRow() end
end

function UI:GetNavigationOffset(model, state, viewport)
    local offset = state and state.scroll or 0
    -- At the start of a list, restoring a hidden first item must reveal it.
    if model and (model.packed or model.raid) and offset == 0 then return 0 end
    local hidden = model and model.hiddenSections and state and model.hiddenSections[state.anchorSection]
    local anchor = not hidden and model and model.locate and state and model.locate(state, model)
    if hidden then
        offset = model.visibleSections[hidden].top
    elseif anchor then
        offset = anchor.top + (state.anchorOffset or 0)
    elseif state and state.anchorKey and not (model and model.locate) then
        for _, entry in ipairs(model and model.entries or {}) do
            if (entry.kind == "row" and self:GetRowKey(entry.data, entry.mode) == state.anchorKey)
                or (entry.activityName and "activity/" .. entry.activityName == state.anchorKey) then
                offset = entry.top + (state.anchorOffset or 0)
                break
            end
        end
    end
    viewport = viewport or self.contentScroll:GetHeight() or 0
    local height = model and (model.cursor or 0) + 62 or self.contentChild and self.contentChild:GetHeight() or 62
    return clamp(offset, 0, math.max(0, height - viewport))
end

function UI:ApplyNavigationState(model, state)
    local scroll = self.contentScroll
    if scroll and scroll.SetVerticalScroll then
        local offset = self:GetNavigationOffset(model, state)
        if scroll:GetVerticalScroll() ~= offset then scroll:SetVerticalScroll(offset) end
    end
end

function UI:ApplySettingsNavigation()
    if self.pendingNavigation or self.renderedContextKey ~= self:GetNavigationContextKey() then
        self:ApplyNavigationState(nil, { scroll = 0 })
        self.renderedContextKey = self:GetNavigationContextKey()
        self.pendingNavigation = nil
        self.deferredEndgameSelection = nil
    end
end

function UI:ApplyEmptyNavigation()
    self:ClearSelectedRow()
    self.deferredEndgameSelection = nil
    self:ApplyNavigationState(nil, { scroll = 0 })
    self.renderedContextKey = self:GetNavigationContextKey()
    self.pendingNavigation = nil
end

function UI:GetWorkspaceLabel()
    local tab = BigBiSList:GetCharacterDB().selection.tab
    if tab == "Gear Guide" and self:IsLevelingActivityView() then return self.levelingActivity or "Activities" end
    if BigBiSList.isForever and tab == "Enhance" then
        local kind = self:GetViewState("Enhance").type
        return kind == "consumable" and "Consumables" or kind == "enchant" and "Enchants" or "Enhancements"
    end
    return TAB_DISPLAY_LABELS[tab] or tab
end

function UI:OpenSettings(section)
    self.settingsSection = lower(section or self.settingsSection or "appearance")
    if not BigBiSList.isForever then self:SetTab("Settings"); return end
    if not self.settingsSelection then
        local selection = self:GetSelection()
        self.settingsReturnTab = selection.tab
        self.settingsReturnLabel = self.slotComparison and (self.slotComparison.detailsOpen and "Details" or "comparison")
            or self.selectedItemId and self:IsInspectorVisible() and "Details" or self:GetWorkspaceLabel()
        self.settingsSelection = setmetatable({tab = "Settings"}, {__index = selection})
        self:SyncSearchBox()
        self:SetSlotPickerOpen(false)
        BigBiSList.Widgets:CloseDropdownMenus()
        if self.settingsScroll then self.settingsScroll:SetVerticalScroll(0) end
    end
    self:Invalidate("presentation", "settings")
    self:ScheduleRefresh(nil, "settings")
end

function UI:ShowPublishedWorkspace()
    if self.contentPanel and not self.contentPanel:IsShown() then self.contentPanel:Show() end
end

function UI:ReturnFromSettings()
    if not self.settingsSelection then
        self:SetTab(self.settingsReturnTab or (self:IsLevelingMode() and "Gear Guide" or "Upgrades"))
        return
    end
    self.settingsSelection = nil
    if BigBiSList.isForever and not self:IsSlotComparisonOpen() then
        local navigationChanged = self.renderedContextKey and self.renderedContextKey ~= self:GetNavigationContextKey()
        local model = self.renderModel
        local request = model and (model.endgameRequest or model.targetQuery)
            or self:GetViewKey() == "myGear" and self.gearFrame and self.gearFrame.ratingRequest
        local published = request and request.workspaceTarget
        local talentsChanged = published and published.talentSignature ~= BigBiSList.ForeverScoring.talentSignature
        local wishlistOwnershipChanged = model and model.viewKey == "wishlist" and model.preparedOwned ~= self.currentOwned
        if navigationChanged then self:BeginNavigationChange("character-context") end
        if navigationChanged or talentsChanged or wishlistOwnershipChanged then
            self.contentPanel:Hide()
            self.resultCountText:SetText("")
        end
    end
    self:SyncSearchBox()
    if self.settingsPanel then self.settingsPanel:Hide() end
    self.bodyLayoutSignature = nil
    self:Invalidate("presentation", "settings-return")
    self:ScheduleRefresh(nil, "settings-return")
end

function UI:SetViewStateValue(viewName, key, value)
    if key == "groupBy" and self.ResetGuidePublication then self:ResetGuidePublication() end
    if key ~= "groupBy" then self:BeginNavigationChange("filter") end
    if key == "upgradeMode" or key == "usefulness" then
        self:GetFilters(viewName)[key == "usefulness" and "longevity" or key] = value
    else
        self:GetViewState(viewName)[key] = value
    end
    self:RefreshListChoice("view-state", key == "groupBy" and "presentation" or "query")
end

function UI:SetContentMode(mode)
    self:BeginNavigationChange("content-mode")
    if BigBiSList.SetContentMode then
        BigBiSList:SetContentMode(mode)
    else
        self:GetSelection().mode = mode
    end
    if BigBiSList.isForever then self:SyncSearchBox() end
    if BigBiSList.Widgets.CloseDropdownMenus then
        BigBiSList.Widgets:CloseDropdownMenus()
    end
    self:Invalidate("query", "content-mode")
    self:ScheduleRefresh(nil, "content-mode")
end

function UI:UseMyCharacter()
    self:BeginNavigationChange("character-context")
    if BigBiSList.ResetClassSpecAutoSelection then
        BigBiSList:ResetClassSpecAutoSelection()
    end
    if BigBiSList.ApplyDetectedPlayerSelection then
        BigBiSList:ApplyDetectedPlayerSelection()
    end
    if BigBiSList.ResetLevelAutoSelection then BigBiSList:ResetLevelAutoSelection() end
    self:SetStatusMessage("Now viewing your current character")
    self:Invalidate("query", "character-context")
    self:ScheduleRefresh(nil, "character-context")
end

-- Only an explicit Tab from search acquires keyboard input. Keep logical keys,
-- never row frames, across a rebind, a group collapse or a trip through Compare.
function UI:StartBrowseFocus()
    if self.settingsSelection or not self.body:IsVisible() then return false end
    local focus = self.browseFocus
    if not focus then
        focus = CreateFrame("EditBox",nil,self.body)
        self.browseFocus = focus
        focus:SetSize(1,1)
        focus:SetPoint("TOPLEFT")
        focus:SetAutoFocus(false)
        focus:EnableMouse(false)
        focus:SetMaxLetters(1)
        focus:SetFontObject(GameFontNormalSmall)
        local mark = CreateFrame("Frame",nil,self.body)
        mark:EnableMouse(false)
        mark:Hide()
        focus.mark = mark
        for _,side in ipairs({"TOP","BOTTOM","LEFT","RIGHT"}) do
            local edge = mark:CreateTexture(nil,"OVERLAY")
            edge:SetColorTexture(.46,.88,1,1)
            if side=="TOP" or side=="BOTTOM" then
                edge:SetPoint(side.."LEFT"); edge:SetPoint(side.."RIGHT"); edge:SetHeight(2)
            else
                edge:SetPoint("TOP"..side); edge:SetPoint("BOTTOM"..side); edge:SetWidth(2)
            end
        end
        function focus:Leave()
            self.key,self.group,self.section,self.returnKey,self.context = nil,nil,nil,nil,nil
            self.compareKey,self.pageMove = nil,nil
            mark:Hide()
            mark:ClearAllPoints()
            UI.keyboardCaption = nil
            UI:UpdateStatusBar()
            if self:HasFocus() then self:ClearFocus() end
        end
        local function choices(group)
            local list = {}
            local function add(frame,key,caption,section)
                local retain=key=="checkUpgradesButton" and focus.key==key and group=="gear"
                    or key=="topThreeButton" and frame and frame.pauseReason
                if frame and key and frame:IsVisible() and (retain or not frame.IsEnabled or frame:IsEnabled()) then
                    list[#list+1]={frame=frame,key=key,caption=caption,section=section}
                end
            end
            if group=="gear" then
                local gear = UI.compactGear
                if gear and gear:IsVisible() then
                    add(gear.all,"all","All slots")
                    for _,slot in ipairs(BigBiSList:GetEquipmentSlotDefinitions()) do
                        local button=gear.buttons[slot.key]
                        add(button,slot.key,UI:WornSlotLabel(slot) .. " · " .. gear.publisher .. " · " .. button.gradeText
                            .. (button.condition and " · "..button.condition or ""))
                    end
                end
                add(UI.tabButtons.Equipped,"full",UI.tabButtons.Equipped.label:GetText())
                local preview = UI.gearFrame and UI.gearFrame.preview
                if preview then
                    add(preview.saveReference,"saveReference","Save worn set for "..UI:GetSelection().spec)
                    add(preview.clearReference,"clearReference","Clear reference for "..UI:GetSelection().spec)
                end
                add(UI.tabButtons[UI:IsLevelingMode() and "Gear Guide" or "By Slot"],"gearList","BiS List")
                add(UI.tabButtons.Enhance,"enhancements","Enchants")
                add(UI.tabButtons.Consumables,"consumables","Consumables")
                add(UI.tabButtons.Wishlist,"wishlist","Wishlist")
                if UI:GetSelection().tab=="Enhance" then
                    for _,id in ipairs({"missingEnchant","upgrade","missingSupply","build"}) do
                        local control=UI.supplyButtons and UI.supplyButtons[id]
                        add(control,"prep/"..id,control and control.label:GetText())
                    end
                    add(UI.enhancementSwitchButtons and UI.enhancementSwitchButtons[1],"both","Show enchants and consumables")
                end
                for _, name in ipairs({"slotPickerButton","filterToggleButton","checkUpgradesButton","raidAvailable","showAlternatives",
                    "expandSections","collapseSections","topThreeButton","upgradesViewButton"}) do
                    local control=UI[name]
                    add(control,name,control and (control.pauseReason or control.label:GetText()))
                end
                local header=UI.stickyColumnHeader
                if header and header:IsVisible() and UI:IsPublishedBisList() then
                    for _,column in ipairs(header.columnButtons) do
                        if column.sortable then
                            add(column,"sort/"..column.columnKey,"Sort by "..column.label:GetText().." · Enter to sort or reverse")
                        end
                    end
                    add(UI.sortDropdown.clickCover,"resetOrder","Reset sort to guide order")
                end
                local bar=UI.fixedActiveFilterBar
                if bar and bar:IsVisible() then
                    for i=1,bar.chipCount do
                        local chip=bar.chipButtons[i]
                        if chip and chip.clear.chip then
                            add(chip.clear,"remove/"..chip.chipLabel,"Remove "..chip.chipLabel)
                        end
                    end
                    add(bar.overflow,"overflow","Show all filters")
                    add(bar.clearButton,"clearFilters","Clear all filters")
                end
            elseif group=="slots" then
                local popup = UI.slotPickerOverlay.popup
                add(popup.allButton,"allSlots","All slots")
                for _,slot in ipairs(BigBiSList:GetEquipmentSlotDefinitions()) do
                    local button=popup.slots[slot.key]
                    if button then add(button,slot.key,button.filterKey .. (button.selected and " · Selected" or "")) end
                end
            elseif group=="filters" then
                for _, button in ipairs(UI.filterMatches or {}) do
                    local choice=button.choice
                    if choice then add(button,choice.key.."/"..tostring(choice.item.value),button.label:GetText()) end
                end
                add(UI.filterNext,"next","Next filter page")
                add(UI.filterPrevious,"previous","Previous filter page")
                add(UI.filterToggleButton,"close","Close filters")
            elseif group=="details" then
                for _,action in ipairs({"Back","Compare","Save","Hide"}) do
                    local button = UI["details"..action.."Button"]
                    add(button,action,button and button.label:GetText())
                end
            elseif group=="compare" then
                add(UI.comparisonBackButton,"return","Back to Details")
                add(UI.comparisonPrev,"earlier","Earlier phase columns")
                add(UI.comparisonNext,"later","Later phase columns")
                local function comparison(rows,pinned)
                    local scroll = UI.comparisonScroll
                    for _,row in ipairs(rows or {}) do
                        local data = row.comparisonData
                        if data and row.comparisonGeneration==UI.slotComparison.generation and row:IsVisible()
                            and (pinned or row:GetTop() and row:GetTop()<=scroll:GetTop()+.5
                                and row:GetBottom()>=scroll:GetBottom()-.5) then
                            local context = data.reference_context
                            if context and context.slotKey then
                                add(row.referenceButton,"reference/"..context.slotKey,UI:GetComparisonReferenceLabel(context))
                            end
                            local id = data.item_id and UI:GetRowKey(data,"comparison")
                            if id then
                                local prefix=context and "pinned/"..(context.slotKey or "").."/" or "candidate/"
                                add(row,prefix..id,data.name)
                            end
                        end
                    end
                end
                comparison(UI.comparisonPinnedRows,true)
                comparison(UI.comparisonActiveRows,false)
            else
                local top,bottom = UI.contentScroll:GetTop(),UI.contentScroll:GetBottom()
                for _,frame in ipairs(UI.activeRenderFrames or {}) do
                    local entry = frame.__bigBisBoundRenderEntry
                    if entry and UI:IsCurrentRenderFrame(frame) and frame:IsVisible() and top and bottom
                        and frame:GetTop() and frame:GetTop()<=top+0.5 and frame:GetBottom()>=bottom-0.5 then
                        local section = entry.sectionKey or ""
                        if entry.kind=="row" and frame.identity and frame.boundData then
                            local row = UI:GetRowKey(frame.boundData,frame.boundMode)
                            if row then add(frame,"row/"..section.."/"..row,frame.boundData.name,section) end
                        elseif frame.disclosable and entry.kind=="section" then
                            add(frame,"section/"..section,entry.title,section)
                        end
                    end
                end
            end
            return list
        end
        -- Compare recycles rows, including the ones at both viewport edges.
        -- Move to the adjacent model entry before looking up the rebound frame.
        local function scrollComparison(current, move)
            local entries = UI.slotComparison.entries
            local scroll = UI.comparisonScroll
            local height = scroll:GetHeight()
            for i,entry in ipairs(entries) do
                if entry.data == current then
                    for j=i+move,move>0 and #entries or 1,move do
                        local nextEntry = entries[j]
                        local data = nextEntry.data
                        if nextEntry.kind=="row" and data and data.item_id then
                            local id = UI:GetRowKey(data,"comparison")
                            if not id or height < nextEntry.height then return end
                            local offset = scroll:GetVerticalScroll()
                            local target = math.max(nextEntry.top+nextEntry.height-height,math.min(offset,nextEntry.top))
                            target = math.max(0,math.min(target,scroll:GetVerticalScrollRange()))
                            if math.abs(target-offset)<.5 then return end
                            focus.key = "candidate/"..id
                            -- OnVerticalScroll binds the rows and restores focus.
                            scroll:SetVerticalScroll(target)
                            return true
                        end
                    end
                    return
                end
            end
        end
        function focus:Resolve(move)
            if not self:HasFocus() or not self.group then return end
            if self.context~=UI:GetNavigationContextKey() or UI.settingsSelection then self:Leave(); return end
            if self.group=="slots" and not UI.slotPickerOverlay:IsVisible() then
                self.group,self.key="gear","slotPickerButton"
            end
            if UI.slotComparison and not UI.slotComparison.detailsOpen then
                if self.group~="compare" then self.key=self.compareKey end
                self.group="compare"
            elseif UI:IsInspectorVisible() then
                if self.group~="details" then self.key="Back" end
                self.group="details"
            elseif self.group=="compare" or self.group=="details" then
                self.group,self.key="list",self.returnKey
            end
            local list = choices(self.group)
            local index,ancestor,first
            local hidden = UI.renderModel and UI.renderModel.hiddenSections
            local parent = hidden and hidden[self.section] or self.section
            for i,choice in ipairs(list) do
                if choice.key==self.key then index=i end
                if choice.key=="section/"..(parent or "") then ancestor=i end
                if not first and choice.key:sub(1,4)=="row/" then first=i end
            end
            if #list==0 then
                self:Leave()
                if UI.searchBox:IsVisible() then UI.searchBox:SetFocus() end
                return
            end
            if self.group=="compare" and move and move~=0 and index and self.key:match("^candidate/") then
                local adjacent = list[index+move]
                if (not adjacent or not adjacent.key:match("^candidate/"))
                    and scrollComparison(list[index].frame.comparisonData, move) then return end
            end
            index=index or ancestor or first or 1
            if self.pageMove then
                index=self.pageMove>0 and 1 or #list
                self.pageMove=nil
            elseif move and move~=0 and self.group=="list" and (index+move<1 or index+move>#list) then
                local scroll = UI.contentScroll
                local edge = list[index].frame
                local offset = scroll:GetVerticalScroll()
                local step = move>0 and scroll:GetTop()-edge:GetBottom() or edge:GetTop()-scroll:GetBottom()
                local nextOffset=math.max(0,math.min(scroll:GetVerticalScrollRange(),offset+move*math.max(1,step)))
                if math.abs(nextOffset-offset)>.5 then
                    self.pageMove=move
                    scroll:SetVerticalScroll(nextOffset)
                    if self.pageMove and not UI.guideStage then UI:UpdateVirtualList(true) end
                    return
                end
            elseif move then index=(index-1+move)%#list+1 end
            local choice=list[index]
            self.key=choice.key
            if self.group=="filters" and choice.frame.choice then
                local scroll=UI.filterDrawerScroll
                local shift=math.max(0,choice.frame:GetTop()-scroll:GetTop())+math.min(0,choice.frame:GetBottom()-scroll:GetBottom())
                if shift~=0 then scroll:SetVerticalScroll(math.max(0,scroll:GetVerticalScroll()-shift)) end
            end
            if self.group=="list" then self.section=choice.section end
            mark:ClearAllPoints()
            mark:SetAllPoints(choice.frame)
            mark:SetFrameLevel(choice.frame:GetFrameLevel()+8)
            mark:Show()
            UI.keyboardCaption = choice.caption
            UI:UpdateStatusBar()
            return choice
        end
        local function activate()
            local key=focus.key
            local choice=focus:Resolve()
            if not choice or choice.key~=key or choice.frame.IsEnabled and not choice.frame:IsEnabled() then return end
            if focus.group=="list" then
                focus.returnKey=key
                if key:sub(1,4)=="row/" then
                    UI:ShowInspectorFor(choice.frame.boundEntityId,choice.frame.boundData,choice.frame.boundMode)
                else
                    local click = choice.frame:GetScript("OnClick")
                    if click then click(choice.frame,"LeftButton") end
                end
            elseif focus.group=="gear" and (key=="clearFilters" or key:match("^remove/")) then
                -- Do not leave focus on a recycled chip, which can now remove a different filter.
                focus.key="filterToggleButton"
                choice.frame:GetScript("OnClick")(choice.frame,"LeftButton")
                -- Clear all and purpose chips intentionally change the navigation context.
                if UI:GetViewKey()=="bisList" and UI.body:IsVisible() and not UI.settingsSelection then
                    focus.context=UI:GetNavigationContextKey()
                    focus.group,focus.key="gear","filterToggleButton"
                    if not focus:HasFocus() then focus:SetFocus() end
                end
            elseif key=="resetOrder" then
                UI:SelectSort("__reset")
            elseif key=="slotPickerButton" then
                UI:SetSlotPickerOpen(true)
                if UI.slotPickerOverlay and UI.slotPickerOverlay:IsVisible() then focus.group,focus.key="slots","allSlots" end
            elseif key=="filterToggleButton" or key=="overflow" or focus.group=="filters" and key=="close" then
                local open=key=="overflow" or not UI.filterDrawerOpen
                UI:SetFilterDrawerOpen(open)
                if open then
                    focus:Leave()
                    UI.filterSearch:SetFocus()
                    return
                end
                focus.group,focus.key="gear","filterToggleButton"
            elseif focus.group=="compare" and choice.frame.comparisonData then
                focus.compareKey=key
                UI:ShowComparisonDetails(choice.frame.comparisonData)
            else
                local click = choice.frame:GetScript("OnClick")
                if click then click(choice.frame,"LeftButton") end
            end
            focus:Resolve()
        end
        focus:SetScript("OnKeyDown",function(_,key)
            if focus.group=="details" and UI:IsInspectorVisible() and (key=="PAGEUP" or key=="PAGEDOWN") then
                local scroll=UI.detailsScroll
                local step=math.max(1,scroll:GetHeight()-20)*(key=="PAGEUP" and -1 or 1)
                scroll:SetVerticalScroll(math.max(0,math.min(scroll:GetVerticalScrollRange(),scroll:GetVerticalScroll()+step)))
            elseif key=="LEFT" or key=="UP" then focus:Resolve(-1)
            elseif key=="RIGHT" or key=="DOWN" then focus:Resolve(1) end
        end)
        focus:SetScript("OnEnterPressed",activate)
        focus:SetScript("OnChar",function(edit,char)
            edit:SetText("")
            if char==" " then activate() end
        end)
        focus:SetScript("OnTabPressed",function()
            local reverse=IsShiftKeyDown and IsShiftKeyDown()
            if focus.group=="slots" then
                UI:SetSlotPickerOpen(false)
                focus:Resolve()
            elseif focus.group=="filters" then
                focus:Leave()
                if UI.filterSearch:IsVisible() then UI.filterSearch:SetFocus() end
            elseif focus.group=="gear" and not reverse then
                focus.group,focus.key="list",nil
                focus:Resolve(0)
            elseif focus.group=="list" and reverse then
                local slot=UI:CompactReference()
                focus.group,focus.key="gear",slot and slot.key
                focus:Resolve(0)
            elseif focus.group=="details" or focus.group=="compare" then focus:Resolve(reverse and -1 or 1)
            else
                focus:Leave()
                if UI.searchBox:IsVisible() then UI.searchBox:SetFocus() end
            end
        end)
        focus:SetScript("OnEscapePressed",function()
            if focus.group=="slots" then
                UI:SetSlotPickerOpen(false)
            elseif focus.group=="filters" then
                UI:SetFilterDrawerOpen(false)
                focus.group,focus.key="gear","filterToggleButton"
            elseif UI.slotComparison and UI.slotComparison.detailsOpen then UI:BackToSlotComparison()
            elseif UI.slotComparison then focus.compareKey=nil; UI:CloseSlotComparison()
            elseif UI:IsInspectorVisible() then UI:SetInspectorVisible(false)
            else focus:Leave(); return end
            focus:Resolve()
        end)
        focus:SetScript("OnEditFocusLost",function() if focus.group then focus:Leave() end end)
        focus:SetScript("OnHide",function() if focus.group then focus:Leave() end end)
    end
    local slot = self:CompactReference()
    focus.context = self:GetNavigationContextKey()
    focus.group = "gear"
    focus.key = slot and slot.key
    focus:SetFocus()
    focus:Resolve(0)
    return focus:HasFocus()
end

function UI:SetInspectorVisible(visible)
    if visible and BigBiSList.isForever and self.filterDrawerOpen then self:SetFilterDrawerOpen(false) end
    if not visible and self.slotComparison and self.slotComparison.detailsOpen then
        self:BackToSlotComparison()
        return
    end
    if BigBiSList.SetInspectorVisible then
        BigBiSList:SetInspectorVisible(visible)
    elseif accountDB() and accountDB().profile and accountDB().profile.window then
        accountDB().profile.window.inspectorVisible = visible and true or false
    end
    self:Invalidate({ "layout", "details" }, "inspector")
    if not visible and self.dirtyDomains then
        self.dirtyDomains.details = nil
    end
    -- Bind cached item presentation only after the inspector is actually visible.
    self.applyingInspectorLayout = true
    self:ApplyBodyLayout()
    self.applyingInspectorLayout = nil
    self:ScheduleLayoutRefresh("inspector")
    if visible and self.selectedItemId then
        self:RefreshDetails(self.selectedItemId, self.selectedItemData, self.selectedItemMode)
    end
end

function UI:IsInspectorVisible()
    if self.settingsSelection then return false end
    if self.IsSlotComparisonOpen and self:IsSlotComparisonOpen() then
        return self.slotComparison and self.slotComparison.detailsOpen == true
    end
    if not self:ViewSupportsInspector() then
        return false
    elseif BigBiSList.IsInspectorVisible then
        return BigBiSList:IsInspectorVisible()
    end
    local window = accountDB() and accountDB().profile and accountDB().profile.window
    return window and window.inspectorVisible == true
end

function UI:ShowInspectorFor(entityId, data, mode)
    if data and data.guidePreview then
        data = self:ResolveGuidePreview(data)
    end
    if self.IsSlotComparisonOpen and self:IsSlotComparisonOpen() and not self.slotComparison.detailsOpen then
        self:ShowComparisonDetails(data)
        return
    end
    if not self:ViewSupportsInspector() then
        return
    end
    self.deferredEndgameSelection = nil
    local rowKey = self:GetRowKey(data or { item_id = entityId }, mode)
    self.routeFirstKey = self.detailsDestination=="route" and rowKey or nil
    if rowKey ~= self.selectedRowKey and self.detailsScroll and self.detailsScroll.SetVerticalScroll then
        self.detailsScroll:SetVerticalScroll(0)
    end
    self.selectedRowKey = rowKey
    self.selectedItemId = entityId
    self.selectedItemData = data
    self.selectedItemMode = mode
    self.selectedEntityType = data and (data.entity_type or (data.spell_id and "spell")) or "item"
    if self.UpdateVirtualList then self:UpdateVirtualList(true) end
    if not self:IsInspectorVisible() then
        self:SetInspectorVisible(true)
    else
        self:RefreshDetails(entityId, data, mode)
    end
end

function UI:SetClass(className)
    self:BeginNavigationChange("class")
    BigBiSList:MarkClassSpecSelectionManual()
    local index = BigBiSList:GetDataIndex()
    local specs = index.specsByClass[className] or {}
    BigBiSList:SetSelection(className, firstSpecName(specs), nil, nil)
    self:Invalidate("query", "class")
    self:ScheduleRefresh(nil, "class")
end

function UI:SetSpec(specName)
    self:BeginNavigationChange("spec")
    BigBiSList:MarkClassSpecSelectionManual()
    local class, spec = specName:match("^([^/]+)/(.+)$")
    BigBiSList:SetSelection(class, spec or specName, nil, nil)
    self:Invalidate("query", "spec")
    self:ScheduleRefresh(nil, "spec")
end

-- Carry the task and the two shared gear filters. Local choices such as an
-- outfit, a dungeon or a seller keep their own view state and scroll anchor.
function UI:ChangeGearPhase(phaseKey)
    if self:GetEffectivePhaseKey() == phaseKey then return end
    local source = self:GetSelection()
    local tab = source.tab
    local from = self:IsLevelingMode() and "Gear Guide" or "By Slot"
    local gear = self:GetFilters(from)
    local selection = self:GetViewState("Enhance").type
    local active = self:GetFilters(tab)
    local function finishDraft(filters)
        if filters.searchText ~= nil then filters.search = self:GetSearchQuery(filters.searchText) end
    end
    self:BeginNavigationChange("phase")
    self.searchSerial = (self.searchSerial or 0) + 1
    finishDraft(gear)
    finishDraft(active)
    local leveling = phaseKey == LEVELING_PHASE_KEY
    local mode = leveling and "leveling" or "endgame"
    if source.mode ~= mode then BigBiSList:SetContentMode(mode) end
    local task = BigBiSList:NormalizeWorkspaceTab(tab, mode)
    BigBiSList:SetSelection(nil, nil, phaseKey, task)
    local target = self:GetFilters(leveling and "Gear Guide" or "By Slot")
    target.slots = copyStateValues(gear.slots or {})
    target.search, target.searchText = gear.search, gear.searchText
    if task == "Enhance" then self:GetViewState(task).type = selection end
    if task ~= "Equipped" then
        local filters = self:GetFilters(task)
        filters.search, filters.searchText = active.search, active.searchText
    end
    self:SyncSearchBox()
    self.currentAvailabilitySnapshot = nil
    self.workspacePlan, self.workspaceSettled = nil, nil
    self.currentWorkspaceTarget, self.preparedControls = nil, nil
    self:Invalidate("query", "phase")
    self:ScheduleRefresh(nil, "phase")
end

function UI:SetPhase(phaseKey)
    if BigBiSList.isForever then return self:ChangeGearPhase(phaseKey) end
    if phaseKey==self:GetSelection().phase then return end
    self:BeginNavigationChange("phase")
    BigBiSList:SetSelection(nil, nil, phaseKey, nil)
    self:Invalidate("query", "phase")
    self:ScheduleRefresh(nil, "phase")
end

function UI:OpenPreparation(kind)
    local state = self:GetViewState("Enhance")
    if state.type ~= kind then
        if self:GetSelection().tab == "Enhance" then self:BeginNavigationChange("tab") end
        state.type = kind
        if kind == "consumable" and (state.appliedState=="missingEnchant" or state.appliedState=="upgrade")
            or kind == "enchant" and (state.appliedState=="missingSupply" or state.appliedState=="active"
            or state.appliedState=="inactive" or state.appliedState=="bag" or state.appliedState=="bank") then
            state.appliedState = "all"
        end
        if self:GetSelection().tab == "Enhance" then
            self:RefreshListChoice("preparation")
            return
        end
    end
    self:SetTab("Enhance")
end

function UI:SetLevelingLevel(level)
    self:BeginNavigationChange("level")
    if BigBiSList.SetSelectedLevelingLevel then
        BigBiSList:SetSelectedLevelingLevel(level, true)
    end
    self:Invalidate("query", "level")
    self:ScheduleRefresh(nil, "level")
end

function UI:SetTab(tabName, reason)
    if BigBiSList.isForever and tabName == "Settings" then self:OpenSettings(); return end
    if self.settingsSelection then self:ReturnFromSettings() end
    local requested = tabName
    if BigBiSList.isForever then
        tabName = BigBiSList:NormalizeWorkspaceTab(tabName, self:IsLevelingMode() and "leveling" or "endgame")
    end
    if normalizeTabName(tabName) == normalizeTabName(self:GetSelection().tab) then
        if BigBiSList.isForever then
            if self.slotComparison then self:CloseSlotComparison() end
            if self.selectedItemId and self:IsInspectorVisible() then self:SetInspectorVisible(false) end
            if self:IsLevelingActivityView() and self.levelingActivity then self:SetLevelingActivity(nil) end
            if tabName == "By Slot" and requested ~= "BiS List" then
                local state = self:GetViewState()
                local available = normalizeTabName(requested) == "Upgrades"
                if (state.availableNow == true) ~= available then
                    state.availableNow = available
                    self:RefreshListChoice("available-now")
                end
            end
        end
        return
    end
    if BigBiSList.ForeverGearRating and debugprofilestop then
        if normalizeTabName(tabName) == "Equipped" then
            self.gearTransition = {started = debugprofilestop()}
        elseif self.gearTransition and not self.gearTransition.endedFrame then
            self.gearTransition.endedFrame = GetTime and GetTime() or 0
        end
    end
    if normalizeTabName(self:GetSelection().tab) ~= "Settings" then
        self.lastWorkspaceTab = self:GetSelection().tab
        if normalizeTabName(tabName) == "Settings" then self.settingsReturnTab = self.lastWorkspaceTab end
    end
    local leavingComparison = BigBiSList.isForever and self.slotComparison and (tabName == "By Slot" or tabName == "Wishlist")
    self:BeginNavigationChange(reason or "tab", leavingComparison)
    BigBiSList:SetSelection(nil, nil, nil, BigBiSList.isForever and requested or normalizeTabName(tabName))
    if BigBiSList.isForever then
        self:SyncSearchBox()
        local model = self.renderModel
        local changingList = self.lastWorkspaceTab == "By Slot" and tabName == "Wishlist"
            or model and model.viewKey == "wishlist"
                and (tabName == "By Slot" or (tabName == "Wishlist" and not self.contentListLayer:IsShown()))
        if model and (leavingComparison or changingList and self.contentPanel:IsVisible()) then
            -- The target table can yield after the controls have selected its tab.
            -- Draw that table's header and progress without the outgoing rows.
            self.contentListLayer:Hide()
            self:SetStickyHeaderMode(tabName == "By Slot" and "phase" or "wishlist")
            self.resultCountText:SetText("Finishing display")
            local previous = self.tabButtons[self.lastWorkspaceTab]
            local current = self.tabButtons[tabName]
            previous:SetSelected(false)
            current:SetSelected(true)
            if previous.tabUnderline then previous.tabUnderline:Hide() end
            if current.tabUnderline then current.tabUnderline:Show() end
        end
    end
    if BigBiSList.Widgets.CloseDropdownMenus then
        BigBiSList.Widgets:CloseDropdownMenus()
    end
    self:Invalidate("query", "tab")
    self:ScheduleRefresh(nil, "tab")
end

function UI:SetFilter(key, value)
    if key == "search" then
        local filters = self:GetFilters()
        filters.searchText = value ~= "" and value or nil
        self:ApplySearchDraft(filters)
        self:SyncSearchBox(true)
        if self.searchBox and not filters.searchText then self.searchBox:ClearFocus() end
        return
    end
    self:BeginNavigationChange("filter")
    if key=="slots" and self.browseReferences then self.browseReferences[self:GetNavigationContextKey()] = nil end
    if key == "slots" and self:GetViewKey() == "gearGuide" then self.levelingSlotReference = nil end
    local filters = self:GetFilters()
    filters[key] = value
    self:RefreshListChoice("filter")
end

function UI:ToggleFacetFilter(tableKey, value, scalarKey)
    if value == "__empty" then
        return
    elseif value == "__clear" then
        self:ClearFacetFilter(tableKey, scalarKey)
        return
    end

    self:BeginNavigationChange("filter")
    local filters = self:GetFilters()
    filters[tableKey] = type(filters[tableKey]) == "table" and filters[tableKey] or {}
    filters[tableKey][value] = not filters[tableKey][value] or nil
    if scalarKey then
        filters[scalarKey] = "all"
    end
    self:RefreshListChoice("filter-facet")
end

function UI:ClearFacetFilter(tableKey, scalarKey)
    local filters = self:GetFilters()
    if BigBiSList.isForever and self:GetViewKey() == "wishlist" and not tableHasAnyEnabled(filters[tableKey])
        and (not scalarKey or not filters[scalarKey] or filters[scalarKey] == "all") then return end
    self:BeginNavigationChange("filter")
    for key in pairs(filters[tableKey] or {}) do filters[tableKey][key] = nil end
    if scalarKey then
        filters[scalarKey] = "all"
    end
    self:RefreshListChoice("filter-facet-clear")
end

function UI:ClearFacetValue(tableKey, value, scalarKey)
    self:BeginNavigationChange("filter")
    local filters = self:GetFilters()
    if type(filters[tableKey]) == "table" then
        filters[tableKey][value] = nil
    end
    if scalarKey then
        filters[scalarKey] = "all"
    end
    self:RefreshListChoice("filter-chip")
end

function UI:ToggleSlot(slotName)
    if self.browseReferences then self.browseReferences[self:GetNavigationContextKey()] = nil end
    self:BeginNavigationChange("filter")
    if self:GetViewKey() == "gearGuide" then self.levelingSlotReference = nil end
    local filters = self:GetFilters()
    filters.slots = filters.slots or {}
    filters.slots[slotName] = not filters.slots[slotName] or nil
    self:RefreshListChoice("slot-filter")
end

function UI:ClearFilters()
    if self:IsRaidTier() then self:GetViewState().newOnly = nil end
    local context = self:GetNavigationContextKey()
    self:BeginNavigationChange("filter")
    self.searchSerial = (self.searchSerial or 0) + 1
    local filters = self:GetFilters()
    if (filters.search or "") ~= "" and self.beforeCatalogSearch and self.beforeCatalogSearch[context] then
        self.navigationStates[context] = self.beforeCatalogSearch[context].navigation
        self.beforeCatalogSearch[context] = nil
        self.pendingNavigation = {restore=true}
    end
    filters.search, filters.searchText = "", nil
    filters.sourceType = "all"
    filters.sourceTypes = {}
    filters.zone = "all"
    filters.zones = {}
    filters.cost = "all"
    filters.costs = {}
    filters.vendor = "all"
    filters.vendors = {}
    filters.reputation = "all"
    filters.reputations = {}
    filters.rankGroup = "all"
    filters.rankGroups = {}
    filters.ownedState = "all"
    filters.hideWorseThanOwned = false
    filters.upgradeMode = "candidates"
    filters.includeEarlier = self:GetViewKey() == "upgrades"
    filters.binding = "all"
    filters.boe = "all"
    filters.faction = "all"
    filters.longevity = "all"
    filters.slots = {}
    filters.situation = "all"

    local tabName = normalizeTabName((self:GetSelection() or {}).tab)
    if self:IsPreparedBisList() then
        self:GetViewState(tabName).topThree = false
        local purposes = self:GetBrowsePurposes(self:GetSelection())
        for id in pairs(purposes) do purposes[id] = nil end
    end
    if tabName == "By Slot" and self:IsRaidTier() then
        local state, selection = self:GetViewState(tabName), self:GetSelection()
        state.newOnly, state.availableNow = false, false
        if state.purposes then state.purposes[selection.class .. "/" .. selection.spec] = nil end
        BigBiSList:RefreshTooltipPlayerContext()
        if BigBiSList.ScheduleItemTooltipRefresh then BigBiSList:ScheduleItemTooltipRefresh() end
    end
    if self:HasAvailableNowFilter(tabName) then self:GetViewState(tabName).availableNow = false end
    if tabName == "Gear Guide" then
        self.levelingSlotReference = nil
        self:GetViewState("Gear Guide").recommendationCategory = "all"
    elseif tabName == "Enhance" then
        local state = self:GetViewState("Enhance")
        if not BigBiSList.isForever then state.type = "all" end
        state.build = "all"
        state.appliedState = "all"
    elseif tabName == "Wishlist" then
        self:GetViewState("Wishlist").relevance = "all"
    end

    if self.searchBox then
        self:SyncSearchBox(true)
        self.searchBox:ClearFocus()
    end

    if self.browseReferences then self.browseReferences[context] = nil end
    self:SetFilterDrawerOpen(false)
    self:RefreshListChoice("clear-filters")
end

function UI:SetItemCollectionState(collectionName, itemId, value, message, reason, key, displayName)
    if not itemId then return end
    local char = BigBiSList:GetCharacterDB()
    key = key or tostring(itemId)
    local previous = char[collectionName][key]
    if previous == value then return end
    local item = BigBiSList.GetItemData and BigBiSList:GetItemData(itemId)
    local name = displayName or (item and item.name) or ("Item " .. key)
    char[collectionName][key] = value
    local changesBrowseDisplay = BigBiSList.isForever and collectionName == "ignoredItems"
    local wishlistItemId = BigBiSList.isForever and collectionName == "wishlist" and itemId or nil
    if wishlistItemId then self:RefreshVisibleWishlistItem(wishlistItemId) end
    self:SetStatusMessage(message .. name, {
        label = "Undo: " .. message .. name,
        callback = function() char[collectionName][key] = previous end,
        changesBrowseDisplay = changesBrowseDisplay,
        wishlistItemId = wishlistItemId,
    })
    if changesBrowseDisplay and self:IsPreparedBisList() then
        self:RefreshListChoice(reason)
        return
    end
    if changesBrowseDisplay then self:MarkBrowseDisplayChanged() end
    self:Invalidate("query", reason)
    self:ScheduleRefresh(nil, reason)
end

function UI:UndoLastAction()
    local action = self.undoAction
    if not action then return false end
    if GetTime and GetTime() >= action.expiresAt then
        self.undoAction = nil
        if self.undoButton then self.undoButton:Hide() end
        return false
    end
    self.undoAction = nil
    action.callback()
    if action.wishlistItemId then self:RefreshVisibleWishlistItem(action.wishlistItemId) end
    self:SetStatusMessage("Undone: " .. (action.message or "last action"))
    if action.changesBrowseDisplay and self:IsPreparedBisList() then
        self:RefreshListChoice("undo")
        return true
    end
    if action.changesBrowseDisplay then self:MarkBrowseDisplayChanged() end
    self:Invalidate("query", "undo")
    self:ScheduleRefresh(nil, "undo")
    return true
end

local function wishlistStorageKey(itemId, row)
    local key = BigBiSList.GetWishlistKey and BigBiSList:GetWishlistKey(itemId, row) or tostring(itemId)
    local saved = BigBiSList:GetCharacterDB().wishlist
    if BigBiSList.NormalizeWishlistVariants then BigBiSList:NormalizeWishlistVariants(saved) end
    if key ~= tostring(itemId) or saved[key] then return key end
    if saved[itemId] == true then return itemId end
    for legacyKey, value in pairs(saved) do
        if tonumber(value) == tonumber(itemId) then return legacyKey end
    end
    return key
end

function UI:IsWishlisted(row)
    return row and row.item_id and not not BigBiSList:GetCharacterDB().wishlist[wishlistStorageKey(row.item_id, row)]
end

function UI:AddWishlist(itemId, row)
    local key = wishlistStorageKey(itemId, row)
    if BigBiSList:GetCharacterDB().wishlist[key] then return end
    local value = true
    if key ~= tostring(itemId) then
        local _, baseLink = BigBiSList.ForeverGearRating:NormalizeLink(itemId, row.item_link)
        local name = row.item_link and row.item_link:match("|h%[(.-)%]|h") or row.name
        value = {item_id = itemId, variant_id = key, name = name, item_link = baseLink, slot = row.slot}
    end
    self:SetItemCollectionState("wishlist", itemId, value, "Saved to Wishlist: ", "wishlist-add", key, row and row.name)
end

function UI:RemoveWishlist(itemId, row)
    self:SetItemCollectionState("wishlist", itemId, nil, "Removed from Wishlist: ", "wishlist-remove",
        wishlistStorageKey(itemId, row), row and row.name)
end

function UI:ToggleWishlist(row)
    if self:IsWishlisted(row) then self:RemoveWishlist(row.item_id, row) else self:AddWishlist(row.item_id, row) end
end

function UI:IgnoreItem(itemId)
    self:SetItemCollectionState("ignoredItems", itemId, true, "Hidden: ", "hide-item")
end

function UI:UnignoreItem(itemId)
    self:SetItemCollectionState("ignoredItems", itemId, nil, "Restored: ", "restore-item")
end

function UI:RestoreAllHiddenItems()
    local char = BigBiSList:GetCharacterDB()
    local previous = copyStateValues(char.ignoredItems)
    char.ignoredItems = {}
    if BigBiSList.isForever then self:MarkBrowseDisplayChanged() end
    self:SetStatusMessage("All hidden items restored", {
        label = "Undo restoring hidden items",
        callback = function() char.ignoredItems = previous end,
        changesBrowseDisplay = BigBiSList.isForever,
    })
    self:Invalidate("query", "restore-items")
    self:ScheduleRefresh(nil, "restore-items")
end

local function exactItemName(data, mode)
    if not data or (not data.variant_id and mode ~= "gear") then return nil end
    local name = data.item_link and data.item_link:match("|h%[(.-)%]|h")
    return name or (data.variant_id and data.name)
end

local function applyItemPresentation(button, itemId, bindToken, presentation)
    if not button or button.itemId ~= itemId or button.itemBindToken ~= bindToken then
        return
    end
    if button.IsVisible and not button:IsVisible() and not (UI.guideStagingLayer and button:GetParent()
        and button:GetParent():GetParent() == UI.guideStagingLayer) then
        return
    elseif not button.IsVisible and button.IsShown and not button:IsShown() then
        return
    end
    if presentation.texture then
        button.icon:SetTexture(presentation.texture)
    end
    if presentation.name and button.boundNameText then
        local label = button.boundNameText
        local name = exactItemName(button.detailData, button.detailMode) or presentation.name
        local data = button.detailData
        if button.detailMode == "gear" and data and data.usesGearRating and not data.gearRated then
            label:SetText(name)
            label.fullText = name
        else
            BigBiSList.Widgets:SetCellText(label, name, label.maxLines or 1, label.lineHeight or 14, label.cellWidth or label:GetWidth())
        end
    end
    if presentation.link and not (button.detailData and button.detailData.item_link) then
        button.itemLink = presentation.link
    end
    if presentation.quality and button.boundNameText then
        local r, g, b = BigBiSList.Widgets:GetRankColor(presentation.quality)
        button.boundNameText:SetTextColor(r, g, b, 1)
    end
    if presentation.name and button.OnItemNameChanged then button:OnItemNameChanged() end
end

local function ensureEntityButtonScripts(button)
    if button.__bigBisEntityScripts then
        return
    end
    button.__bigBisEntityScripts = true
    BigBiSList.Widgets:BindTooltip(button, function(selfButton)
        GameTooltip:SetOwner(selfButton, "ANCHOR_RIGHT", 4, 0)
        if selfButton.entityType == "spell" then
            if selfButton.spellLink then
                GameTooltip:SetHyperlink(selfButton.spellLink)
            elseif GameTooltip.SetSpellByID then
                GameTooltip:SetSpellByID(selfButton.spellId)
            else
                GameTooltip:SetText(selfButton.boundFallbackName or ("Spell " .. tostring(selfButton.spellId)))
            end
        elseif selfButton.itemLink then
            GameTooltip:SetHyperlink(selfButton.itemLink)
            UI:AddLevelingGearTooltip(GameTooltip, selfButton.detailData, selfButton.detailMode, true)
        else
            GameTooltip:SetText(selfButton.boundFallbackName or ("Item " .. tostring(selfButton.itemId)))
            UI:AddLevelingGearTooltip(GameTooltip, selfButton.detailData, selfButton.detailMode)
        end
        GameTooltip:Show()
    end)
    button:SetScript("OnClick", function(selfButton, buttonName)
        UI:HandleEntityGesture(selfButton.detailData, selfButton.detailMode, buttonName, selfButton)
    end)
end

local function detachItemPresentation(button)
    button.__bigBisNeedsPresentation = nil
    local pending = button.__bigBisItemLoad
    if not pending then return end
    pending.subscribers[button] = nil
    button.__bigBisItemLoad = nil
end

local function subscribeItemPresentation(button, pending)
    pending.subscribers[button] = button.itemBindToken
    button.__bigBisItemLoad = pending
end

local function loadItemPresentation(ui, button, presentationOnly)
    local itemId, bindToken = button.itemId, button.itemBindToken
    local pending = ui.pendingItemLoads[itemId]
    if pending and (presentationOnly or BigBiSList.isForever) then
        subscribeItemPresentation(button, pending)
        return
    end
    local cached = ui.itemPresentationCache[itemId]
    if not (cached and cached.loaded) then
        local name, link, quality, _, _, _, _, _, _, texture, price = ui:GetItemInfo(itemId)
        if name and texture then
            cached = {name = name, link = link, quality = quality, texture = texture, price = price, loaded = true}
            ui.itemPresentationCache[itemId] = cached
        end
    end
    if cached and cached.loaded then
        applyItemPresentation(button, itemId, bindToken, cached)
        return
    end
    if not pending then
        pending = {subscribers = {}, presentationOnly = presentationOnly}
        ui.pendingItemLoads[itemId] = pending
    end
    subscribeItemPresentation(button, pending)
    ui:RequestItemPresentation(itemId)
end

-- A prepared list draws from its current model immediately. Only committed,
-- visible rows may ask for the piece of presentation the cache did not have.
function UI:QueueVisibleItemPresentation(frame)
    local button = frame.iconButton
    if not (button and button.__bigBisNeedsPresentation) then return end
    local queue = self.visibleItemPresentation
    if queue then
        queue[frame] = button.itemBindToken
        return
    end
    queue = {[frame] = button.itemBindToken}
    self.visibleItemPresentation = queue
    local rating = BigBiSList.ForeverGearRating
    local job = rating:QueueWork(0, function(checkpoint)
        while next(queue) do
            checkpoint(.12)
            local row, token = next(queue)
            queue[row] = nil
            local icon = row.iconButton
            local scroll, entry = self.contentScroll, row.__bigBisBoundRenderEntry
            if icon.itemBindToken == token and icon.__bigBisNeedsPresentation and icon:IsVisible()
                and entry and self.renderActiveMembership[row] and row.__bigBisBoundRenderModel == self.renderModel then
                local offset = scroll:GetVerticalScroll()
                if entry.bottom > offset and entry.top < offset + scroll:GetHeight() then
                    icon.__bigBisNeedsPresentation = nil
                    loadItemPresentation(self, icon, true)
                end
            end
        end
    end, function() return self.visibleItemPresentation == queue end, nil, false, function(work)
        if self.visibleItemPresentation == queue then self.visibleItemPresentation = nil end
        if work.state == "failed" then self:ReportGearWorkFailure(work.error) end
    end)
    rating:TagWork(job, "item artwork and rarity", "visible list rows", self:GetViewKey())
end

function UI:ResetEntityButton(button, nameText, fallbackName)
    detachItemPresentation(button)
    button.itemBindToken = (button.itemBindToken or 0) + 1
    button.entityType = nil
    button.entityId = nil
    button.itemId = nil
    button.spellId = nil
    button.itemLink = nil
    button.spellLink = nil
    button.detailData = nil
    button.detailMode = nil
    button.boundNameText = nameText
    button.boundFallbackName = fallbackName or "Empty"
    button.icon:SetDesaturated(true)
    button.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
    safeSetText(nameText, button.boundFallbackName)
    if nameText then nameText.fullText = button.boundFallbackName end
end

function UI:SetItemButton(button, itemId, nameText, fallbackName, fallbackQuality, detailData, detailMode, cachedOnly)
    detachItemPresentation(button)
    button.itemBindToken = (button.itemBindToken or 0) + 1
    local bindToken = button.itemBindToken
    button.entityType = "item"
    button.entityId = itemId
    button.itemId = itemId
    button.spellId = nil
    button.itemLink = detailData and detailData.item_link or nil
    button.spellLink = nil
    button.detailData = detailData
    button.detailMode = detailMode
    button.boundNameText = nameText
    button.boundFallbackName = exactItemName(detailData, detailMode) or fallbackName or ("Item " .. tostring(itemId))
    button.icon:SetDesaturated(false)
    button.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")

    safeSetText(nameText, button.boundFallbackName)
    if nameText then nameText.fullText = button.boundFallbackName end
    if nameText then
        local r, g, b = itemQualityColor({ quality = fallbackQuality })
        nameText:SetTextColor(r, g, b, 1)
    end

    -- The paper-doll tile owns the interaction for its decorative icon.
    if detailMode ~= "gear" or not (detailData and detailData.usesGearRating) then
        ensureEntityButtonScripts(button)
    end

    self.itemPresentationCache = self.itemPresentationCache or {}
    self.pendingItemLoads = self.pendingItemLoads or {}
    local cached = self.itemPresentationCache[itemId]
    if cached and cached.loaded then
        applyItemPresentation(button, itemId, bindToken, cached)
        return
    end

    if cachedOnly then
        if BigBiSList.isForever then
            local widgets = BigBiSList.Widgets
            local texture, quality = widgets:GetStaticItemAppearance(button.itemLink or itemId, nameText ~= nil)
            if texture and texture > 0 then button.icon:SetTexture(texture) end
            if quality and quality >= 0 then
                local r, g, b = widgets:GetRankColor(quality)
                nameText:SetTextColor(r, g, b, 1)
            end
        end
        local pending = self.pendingItemLoads[itemId]
        if pending then
            subscribeItemPresentation(button, pending)
        elseif BigBiSList.isForever then
            button.__bigBisNeedsPresentation = true
        end
        return
    end

    loadItemPresentation(self, button)
end

local function currentItemRequest(ui, itemId, pending, sequence)
    return ui.pendingItemLoads and ui.pendingItemLoads[itemId] == pending
        and (sequence == nil or pending.sequence == sequence)
end

local function settleItemRequest(pending, cancel)
    local callback, timer = pending.cancelCallback, pending.timeout
    pending.requested, pending.cancelCallback, pending.timeout = nil, nil, nil
    if timer and timer.Cancel then pcall(timer.Cancel, timer) end
    if cancel and callback then pcall(callback) end
end

function UI:RequestItemPresentation(itemId)
    local pending = self.pendingItemLoads and self.pendingItemLoads[itemId]
    if not pending then return end
    if pending.requested or pending.failed then return end
    if not (Item and Item.CreateFromItemID) then self:FailItemPresentation(itemId, pending); return end

    pending.requested = true
    pending.requestedAt = GetTime and GetTime()
    pending.sequence = (pending.sequence or 0) + 1
    local sequence = pending.sequence
    if pending.statRating then
        self.statLoadStates = self.statLoadStates or {}
        local state = self.statLoadStates[itemId] or { attempts = 0 }
        self.statLoadStates[itemId] = state
        state.attempts = state.attempts + 1
    end
    self:CountPerformance("itemLoadRequests")
    local ok, itemObject = pcall(Item.CreateFromItemID, Item, itemId)
    local register = ok and itemObject and (itemObject.ContinueWithCancelOnItemLoad or itemObject.ContinueOnItemLoad)
    if type(register) ~= "function" then
        self:FailItemPresentation(itemId, pending, ok and "Item data could not be requested" or itemObject)
        return
    end
    local function loaded(loadedId, success)
        if not currentItemRequest(self, itemId, pending, sequence) or not pending.requested then return end
        if not BigBiSList.IsReadableValue(loadedId) or not BigBiSList.IsReadableValue(success)
            or (loadedId ~= nil and loadedId ~= itemId) then return end
        if success == false then self:FailItemPresentation(itemId, pending); return end
        local completed, problem = pcall(self.CompleteItemPresentation, self, itemId, pending, sequence, itemObject)
        if not completed then
            if currentItemRequest(self, itemId, pending, sequence) then
                self:FailItemPresentation(itemId, pending, problem)
            elseif geterrorhandler then pcall(geterrorhandler(), problem) end
        end
    end
    local registered, cancelOrError = pcall(register, itemObject, function(...)
        if self.RunTimed then return self:RunTimed("item callback", loaded, ...) end
        return loaded(...)
    end)
    -- WoW calls back synchronously for data it already has. Never attach the
    -- returned cancel handle or timeout to a generation that already settled.
    if not currentItemRequest(self, itemId, pending, sequence) or not pending.requested then return end
    if not registered then self:FailItemPresentation(itemId, pending, cancelOrError); return end
    if type(cancelOrError) == "function" then pending.cancelCallback = cancelOrError end
    if C_Timer and (C_Timer.NewTimer or C_Timer.After) then
        local function timedOut()
            if not currentItemRequest(self, itemId, pending, sequence) or not pending.requested then return end
            if self.RunTimed then self:RunTimed("item timeout", self.FailItemPresentation, self, itemId, pending)
            else self:FailItemPresentation(itemId, pending) end
        end
        if C_Timer.NewTimer then pending.timeout = C_Timer.NewTimer(5, timedOut)
        else C_Timer.After(5, timedOut) end
    end
end

function UI:CompleteItemPresentation(itemId, pending, sequence, itemObject, recovered)
    if not currentItemRequest(self, itemId, pending, sequence)
        or not (pending.requested or recovered and pending.failed) then return end
    UI:CountPerformance("itemLoadCallbacks")
    if pending.requestedAt and GetTime then
        UI:CountPerformance("itemRequestWaitMs", (GetTime() - pending.requestedAt) * 1000)
    end
    local name, link, loadedQuality, _, _, _, _, _, _, icon, price = UI:GetItemInfo(itemId)
    local function itemValue(method, fallback)
        if not method then return fallback end
        local value = method(itemObject)
        if BigBiSList.IsReadableValue(value) and value ~= nil then return value end
        return fallback
    end
    local loadedName, loadedLink, loadedIcon = itemValue(itemObject.GetItemName, name),
        itemValue(itemObject.GetItemLink, link), itemValue(itemObject.GetItemIcon, icon)
    if type(loadedName) ~= "string" or loadedIcon == nil then
        self:FailItemPresentation(itemId, pending)
        return
    end
    local presentation = {
        name = loadedName,
        link = loadedLink,
        quality = loadedQuality,
        texture = loadedIcon,
        price = price,
        loaded = true,
    }
    UI.itemPresentationCache = UI.itemPresentationCache or {}
    local prior, metadataChanged = UI.itemPresentationCache[itemId], false
    for _, key in ipairs({"name", "link", "quality", "texture", "price"}) do
        if presentation[key] ~= (prior and prior[key]) then metadataChanged = true; break end
    end
    UI.itemPresentationCache[itemId] = presentation
    local completed = pending
    settleItemRequest(completed)
    UI.pendingItemLoads[itemId] = nil
    local subscribers = completed.subscribers
    completed.subscribers = {}
    for subscriber, token in pairs(subscribers) do
        if subscriber.__bigBisItemLoad == completed then subscriber.__bigBisItemLoad = nil end
        applyItemPresentation(subscriber, itemId, token, presentation)
    end
    if completed.presentationOnly and not (completed.statRating or completed.ownedMetadata) then return end
    local rating, owned = BigBiSList.ForeverGearRating, UI.currentOwned
    local unrelatedToGear = rating and owned and UI:GetViewKey() == "myGear"
        and (not owned[itemId] or not rating:IsPotentialGear(itemId, loadedLink))
    local statsChanged, observed
    local priorState = self.statLoadStates and self.statLoadStates[itemId]
    local wasPending = completed.statRating and priorState and not priorState.ready and not priorState.exhausted
    if rating and rating.RecheckSavedNative then rating:RecheckSavedNative(itemId) end
    if completed.statRating then statsChanged, observed = self:CheckItemStats(itemId, loadedLink) end
    local resolved = wasPending and priorState.ready
    if statsChanged and (not unrelatedToGear or self.HasIndexedGear and self:HasIndexedGear()) then
        self:PublishItemStatChanges(itemId, statsChanged, "gear-stats", observed)
    end
    if completed and completed.ownedMetadata then
        UI.ownedItemMetadataResolved = UI.ownedItemMetadataResolved or {}
        UI.ownedItemMetadataResolved[itemId] = true
        if not unrelatedToGear then
            local query = self.activePackedGuide
            if query and query.matches and query.matches() then
                local entry = owned and owned.inventoryItems and owned.inventoryItems[itemId]
                if entry then
                    entry.name, entry.item_link = entry.name or loadedName, entry.item_link or loadedLink
                    entry.equip_location = entry.equip_location or getItemEquipLocation(itemId)
                end
                self:QueueOwnershipCheck("owned-item-info")
            else
                UI:Invalidate("ownership", "owned-item-info")
                UI:ScheduleRefresh(nil, "owned-item-info")
            end
        end
    end
    if completed and (statsChanged or resolved or metadataChanged or completed.ownedMetadata) and BigBiSList.isForever
        and BigBiSList.ScheduleItemTooltipRefresh then
        BigBiSList:ScheduleItemTooltipRefresh(itemId)
    end
    local highlights = BigBiSList.AcquisitionHighlights
    if highlights then
        if statsChanged or resolved or metadataChanged or completed.ownedMetadata then highlights:InvalidateStorage(itemId, statsChanged, observed)
        else
            if highlights.ResumeOwnedAdvice then highlights:ResumeOwnedAdvice(itemId) end
            highlights:QuestItemReady(itemId)
        end
    end
end

local function itemFactsKey(value)
    if type(value) ~= "table" then return tostring(value) end
    local keys, parts = {}, {}
    for key in pairs(value) do keys[#keys + 1] = key end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    for _, key in ipairs(keys) do parts[#parts + 1] = tostring(key) .. "=" .. itemFactsKey(value[key]) end
    return "{" .. table.concat(parts, "\031") .. "}"
end

function UI:RememberItemStatFacts(itemId, observations, seedOnly)
    self.statFactSignatures = self.statFactSignatures or {}
    local previous, changed = self.statFactSignatures[itemId] or {}, {}
    self.statFactSignatures[itemId] = previous
    for key, value in pairs(observations) do
        local signature = itemFactsKey(value)
        if previous[key] ~= signature and (not seedOnly or previous[key] == nil) then
            previous[key], changed[key] = signature, true
        end
    end
    return next(changed) and changed or nil
end

function UI:PublishItemStatChanges(itemId, exactKeys, reason, observed)
    local rating = BigBiSList.ForeverGearRating
    if rating then
        local catalog = rating.catalog
        if catalog and observed then
            for key in pairs(exactKeys) do
                local prior, fresh = catalog.observed[key], observed[key]
                if prior and type(fresh) == "table" and itemFactsKey(prior.nativeFacts) ~= itemFactsKey(fresh) then
                    rating:SetCatalogObservation(catalog, key, nil)
                end
            end
        end
        rating:InvalidateItem(itemId, true)
    end
    if self.HasIndexedGear and self:HasIndexedGear() then
        local handled = self:RefreshPreparedItem(itemId, exactKeys)
        if self:GetViewKey() == "myGear" then return end
        if handled then
            if self.RefreshPackedRows then self:RefreshPackedRows(itemId, nil, exactKeys) end
            return
        end
    end
    if not (self.RefreshPackedRows and self:RefreshPackedRows(itemId, nil, exactKeys)) then
        self:Invalidate("query", reason)
        self:ScheduleRefresh(nil, reason)
    end
end

function UI:FailItemPresentation(itemId, pending, failure)
    if not currentItemRequest(self, itemId, pending) then return end
    pending.failed = true
    settleItemRequest(pending, true)
    if failure and not pending.failureLogged and geterrorhandler then pcall(geterrorhandler(), failure) end
    pending.failureLogged = true
    if pending.statRating then
        self.statLoadStates = self.statLoadStates or {}
        local state = self.statLoadStates[itemId] or {attempts = 0}
        self.statLoadStates[itemId] = state
        state.ready, state.scheduled, state.exhausted = nil, nil, true
        local rating = BigBiSList.ForeverGearRating
        local links = rating and rating.pendingStatLinks and rating.pendingStatLinks[itemId] or {}
        local unavailable = {}
        for key in pairs(links) do unavailable[key] = "unavailable" end
        if not next(unavailable) then unavailable[tostring(itemId)] = "unavailable" end
        local changed = self:RememberItemStatFacts(itemId, unavailable)
        if changed then
            self:PublishItemStatChanges(itemId, changed, "item-stats-unavailable")
            if BigBiSList.ScheduleItemTooltipRefresh then BigBiSList:ScheduleItemTooltipRefresh(itemId) end
        end
    end
    local highlights = BigBiSList.AcquisitionHighlights
    if highlights and highlights.ResumeOwnedAdvice then highlights:ResumeOwnedAdvice(itemId) end
end

-- Item:ContinueOnItemLoad only promises metadata. Tooltip stats can still be
-- unavailable, including when that callback runs synchronously on every call.
local statRetryDelays = { 0.1, 0.5, 2 }

function UI:CheckItemStats(itemId, link, observeOnly)
    local state = self.statLoadStates and self.statLoadStates[itemId]
    local rating = BigBiSList.ForeverGearRating
    if not state or not rating then return false end
    local links = rating.pendingStatLinks and rating.pendingStatLinks[itemId] or {}
    if not next(links) then
        local key, exact = rating:NormalizeLink(itemId, link or ("item:" .. itemId))
        if key then links[key] = exact end
    end
    local ready, observed, unavailable = next(links) ~= nil, {}, {}
    local base = rating.catalog and rating.catalog.items[tostring(itemId)]
    for key, exact in pairs(links) do
        local facts, status = rating:ReadNative(itemId, key, exact, base)
        if not facts or status or not next(facts.stats or {}) then
            ready, unavailable[key] = false, "unavailable"
        else observed[key] = facts end
    end
    if ready then state.ready, state.exhausted, state.scheduled = true, nil, nil
    elseif not observeOnly then
        state.ready = nil
        local delay = statRetryDelays[state.attempts]
        if delay and C_Timer and C_Timer.After then
            state.scheduled = true
            C_Timer.After(delay, function()
                if self.statLoadStates[itemId] ~= state or state.ready then return end
                state.scheduled = nil
                self:QueueStatLoads({[itemId] = true})
            end)
        else
            state.exhausted = true
            for key, signature in pairs(unavailable) do observed[key] = signature end
        end
    end
    return self:RememberItemStatFacts(itemId, observed), observed
end

function UI:ObserveItemStats(itemId)
    local rating = BigBiSList.ForeverGearRating
    if rating and rating.RecheckSavedNative then rating:RecheckSavedNative(itemId) end
    local pending = self.pendingItemLoads and self.pendingItemLoads[itemId]
    if pending and pending.requested then return end
    local legality = rating and rating.pendingUniqueness and rating.pendingUniqueness[itemId]
    if pending and pending.failed then
        -- A completed native load can repair the prior metadata request directly.
        self:CompleteItemPresentation(itemId, pending, pending.sequence, {}, true)
        if not legality or not rating.pendingUniqueness[itemId] then return end
    end
    local state = self.statLoadStates and self.statLoadStates[itemId]
    if not rating then return end
    if not state then
        -- A native restriction may become readable after the metadata request
        -- exhausted its retries, even while only the tooltip is visible.
        if not legality then
            local mode = self:IsLevelingMode() and "leveling" or "phase"
            if not self:IsWindowRequested() or not self:IsPassiveGearList(mode) then return end
            local inventory = rating.inventory
            if not (inventory and inventory.pending and inventory.pending[itemId]) then return end
        end
        -- The passive Guide can share a pending owned snapshot built by a storage host.
        -- A later item event still needs to retire that snapshot after reading its facts.
        self.statLoadStates = self.statLoadStates or {}
        state = {attempts = 0}
        self.statLoadStates[itemId] = state
    end
    if rating.native then rating.native[itemId] = nil end
    -- ContinueOnItemLoad itself fires ITEM_DATA_LOAD_RESULT, including for
    -- cached items. Consume that evidence without requesting the item again.
    local changed, observed = self:CheckItemStats(itemId, nil, true)
    if not changed then
        local highlights = BigBiSList.AcquisitionHighlights
        if highlights and highlights.ResumeOwnedAdvice then highlights:ResumeOwnedAdvice(itemId) end
        return
    end
    self:PublishItemStatChanges(itemId, changed, "gear-stats", observed)
    if BigBiSList.ScheduleItemTooltipRefresh then BigBiSList:ScheduleItemTooltipRefresh(itemId) end
    if BigBiSList.AcquisitionHighlights then BigBiSList.AcquisitionHighlights:InvalidateStorage(itemId, true, observed) end
end

function UI:RetryItemStats(itemId)
    local state = self.statLoadStates and self.statLoadStates[itemId]
    local pending = self.pendingItemLoads and self.pendingItemLoads[itemId]
    if pending and pending.requested or state and state.scheduled or not (state or pending and pending.failed) then return end
    if pending then pending.failed, pending.failureLogged = nil, nil end
    if not state then self:RequestItemPresentation(itemId); return end
    self.statLoadStates[itemId] = nil
    local rating = BigBiSList.ForeverGearRating
    if rating and rating.loadedItems then rating.loadedItems[itemId] = nil end
    if rating and rating.native then rating.native[itemId] = nil end
    self:QueueStatLoads({[itemId] = true})
end

function UI:QueueStatLoads(pending)
    for itemId in pairs(pending or {}) do
        local state = self.statLoadStates and self.statLoadStates[itemId]
        if not state or not (state.ready or state.exhausted or state.scheduled) then
            self.pendingItemLoads = self.pendingItemLoads or {}
            local request = self.pendingItemLoads[itemId] or { subscribers = {} }
            self.pendingItemLoads[itemId] = request
            request.statRating = true
            -- A row may have requested its name/icon before scoring discovered
            -- that it also needs stats. Join that request with a stat lifecycle.
            if request.requested and not state then
                self.statLoadStates = self.statLoadStates or {}
                self.statLoadStates[itemId] = {attempts = 1}
            end
            if request.failed then self:FailItemPresentation(itemId, request)
            else self:RequestItemPresentation(itemId) end
        end
    end
end

function UI:SetSpellButton(button, spellId, nameText, fallbackName, detailData, detailMode)
    detachItemPresentation(button)
    button.itemBindToken = (button.itemBindToken or 0) + 1
    button.entityType = "spell"
    button.entityId = spellId
    button.itemId = nil
    button.spellId = spellId
    button.itemLink = nil
    button.spellLink = nil
    button.detailData = detailData
    button.detailMode = detailMode
    button.boundFallbackName = fallbackName or ("Spell " .. tostring(spellId))
    button.boundNameText = nameText
    button.icon:SetDesaturated(false)
    button.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")

    safeSetText(nameText, button.boundFallbackName)
    if nameText then nameText.fullText = button.boundFallbackName end
    if nameText then
        nameText:SetTextColor(1, 0.82, 0.28, 1)
    end

    local function applySpellInfo(spellName, spellLink, spellTexture)
        if button.spellId ~= spellId then
            return
        end

        if spellTexture then
            button.icon:SetTexture(spellTexture)
        end
        if spellName and nameText then
            nameText:SetText(spellName)
            nameText.fullText = spellName
        end
        if spellLink then
            button.spellLink = spellLink
        end
    end

    local spellName, spellTexture
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, spellId)
        if ok and type(info) == "table" then
            spellName = info.name
            spellTexture = info.iconID
        elseif ok and type(info) == "string" then
            spellName = info
        end
    end
    if GetSpellInfo and (not spellName or not spellTexture) then
        local ok, name, _, icon = pcall(GetSpellInfo, spellId)
        if ok then
            spellName = spellName or name
            spellTexture = spellTexture or icon
        end
    end
    if C_Spell and C_Spell.GetSpellTexture and not spellTexture then
        local ok, icon = pcall(C_Spell.GetSpellTexture, spellId)
        if ok then
            spellTexture = icon
        end
    end
    if GetSpellTexture and not spellTexture then
        local ok, icon = pcall(GetSpellTexture, spellId)
        if ok then
            spellTexture = icon
        end
    end

    local spellLink
    if C_Spell and C_Spell.GetSpellLink then
        local ok, link = pcall(C_Spell.GetSpellLink, spellId)
        if ok then
            spellLink = link
        end
    end
    if GetSpellLink and not spellLink then
        local ok, link = pcall(GetSpellLink, spellId)
        if ok then
            spellLink = link
        end
    end
    applySpellInfo(spellName, spellLink, spellTexture)

    ensureEntityButtonScripts(button)
end

local function enhancementEffectIdsContain(effectIds, effectId)
    local numericEffectId = tonumber(effectId)
    if not numericEffectId then
        return false
    end

    for _, candidate in ipairs(effectIds or {}) do
        if tonumber(candidate) == numericEffectId then
            return true
        end
    end
    return false
end

local function gemIdsContain(gemIds, gemId)
    local numericGemId = tonumber(gemId)
    if not numericGemId then
        return false
    end

    for _, candidate in ipairs(gemIds or {}) do
        if tonumber(candidate) == numericGemId then
            return true
        end
    end
    return false
end

local function slotMatchesEnhancement(instance, data)
    local matchSlot = data and data.match_slot
    if not matchSlot or matchSlot == "" then
        return true
    end

    if enhancementSlotsContain(instance and instance.slots, matchSlot) then
        return true
    end

    local equipLocation = instance and (instance.equip_location or getItemEquipLocation(instance.item_id))
    return enhancementSlotsContain(enhancementSlotsForEquipLocation(equipLocation), matchSlot)
end

local function enhancementInstanceItemName(instance)
    local itemName = itemNameFromLink(instance and instance.item_link)
    if itemName and itemName ~= "" then
        return itemName
    end

    if instance and instance.item_id then
        itemName = UI:GetItemInfo(instance.item_id)
        if itemName and itemName ~= "" then
            return itemName
        end
    end

    local item = instance and instance.item_id and BigBiSList.GetItemData and BigBiSList:GetItemData(instance.item_id)
    return (item and item.name) or ("Item " .. tostring(instance and instance.item_id or ""))
end

local function enhancementInstanceLine(instance)
    local location = instance and (instance.location_label or ownershipStateLabel(instance.state)) or "Item"
    local slot = instance and instance.slot
    if slot and slot ~= "" then
        return location .. " " .. slot .. ": " .. enhancementInstanceItemName(instance)
    end
    return location .. ": " .. enhancementInstanceItemName(instance)
end

local function sortEnhancementMatches(a, b)
    local aSort = ENHANCEMENT_LOCATION_SORT[a.state or "missing"] or 99
    local bSort = ENHANCEMENT_LOCATION_SORT[b.state or "missing"] or 99
    if aSort ~= bSort then
        return aSort < bSort
    end
    return enhancementInstanceItemName(a) < enhancementInstanceItemName(b)
end

local function enhancementAppliedLabel(state, stateCount, totalCount)
    local label = ownershipStateLabel(state)
    if stateCount and stateCount > 1 then
        return label .. " x" .. tostring(stateCount)
    elseif totalCount and totalCount > 1 then
        return label .. " +" .. tostring(totalCount - 1)
    end
    return label
end

function UI:GetEnhancementAppliedMatches(data)
    if not data or (data.enhancement_kind ~= "gem" and data.enhancement_kind ~= "enchant") then
        return {}
    end

    local owned = self:GetOwnedSnapshot()
    local matches = {}
    for _, instance in ipairs(owned.enhancementItems or {}) do
        if data.enhancement_kind == "gem" then
            if gemIdsContain(instance.gem_ids, data.gem_item_id or data.item_id) then
                table.insert(matches, instance)
            end
        elseif data.enhancement_kind == "enchant"
            and instance.enchant_id
            and enhancementEffectIdsContain(data.enchant_effect_ids, instance.enchant_id)
            and slotMatchesEnhancement(instance, data) then
            table.insert(matches, instance)
        end
    end

    table.sort(matches, sortEnhancementMatches)
    return matches
end

function UI:GetEnhancementAppliedSummary(data)
    local cacheKey = data and (data.enhancement_key
        or table.concat({ tostring(data.enhancement_kind or ""), tostring(data.item_id or data.spell_id or ""), tostring(data.enhancement_slot or data.slot or "") }, ":"))
    self.currentEnhancementAppliedCache = self.currentEnhancementAppliedCache or {}
    if cacheKey and self.currentEnhancementAppliedCache[cacheKey] then
        return self.currentEnhancementAppliedCache[cacheKey]
    end
    local matches = self:GetEnhancementAppliedMatches(data)
    local owned = self.currentOwned
    if #matches == 0 then
        local enhancementType = data and data.enhancement_kind == "gem" and "gem" or "enchant"
        local detail = "No matching applied " .. enhancementType .. " found on equipped gear or bags."
        if owned and (not owned.bankScanned or (owned.bankLinkCount or 0) == 0) then
            detail = detail .. " Open your bank once to include banked gear."
        end
        local summary = {
            state = "missing",
            label = "Not applied",
            title = "Applied",
            detail = detail,
        }
        if cacheKey then self.currentEnhancementAppliedCache[cacheKey] = summary end
        return summary
    end

    local bestState = matches[1].state or "missing"
    local stateCounts = {}
    for _, match in ipairs(matches) do
        local state = match.state or "missing"
        stateCounts[state] = (stateCounts[state] or 0) + 1
        if (OWNERSHIP_PRIORITY[state] or 0) > (OWNERSHIP_PRIORITY[bestState] or 0) then
            bestState = state
        end
    end

    local lines = {}
    for index, match in ipairs(matches) do
        if index > 5 then
            table.insert(lines, "+" .. tostring(#matches - 5) .. " more")
            break
        end
        table.insert(lines, enhancementInstanceLine(match))
    end

    local summary = {
        state = bestState,
        label = enhancementAppliedLabel(bestState, stateCounts[bestState], #matches),
        title = "Applied",
        detail = "Detected from equipped gear, bags, and your latest bank scan.",
        lines = lines,
    }
    if cacheKey then self.currentEnhancementAppliedCache[cacheKey] = summary end
    return summary
end

function UI:GetOwnershipState(itemId, itemIds)
    local bestState = itemId and self.currentOwned and self.currentOwned[itemId] or nil

    for _, candidateItemId in ipairs(itemIds or {}) do
        local candidateState = self.currentOwned and self.currentOwned[candidateItemId]
        if candidateState == "equipped" then
            return "equipped"
        elseif candidateState and (OWNERSHIP_PRIORITY[candidateState] or 0) > (OWNERSHIP_PRIORITY[bestState or "missing"] or 0) then
            bestState = candidateState
        end
    end

    return bestState or (self.currentOwned and self.currentOwned.inventoryIncomplete and "unknown") or "missing"
end

function UI:GetRowOwnershipState(data)
    if not data then
        return nil
    end
    if BigBiSList.isForever and data.variant_id then
        local owned = self.currentOwned or {}
        return (owned.variants and owned.variants[data.variant_id])
            or ((owned.inventoryIncomplete or (owned.variantUnknownItems and owned.variantUnknownItems[data.item_id])) and "unknown")
            or "missing"
    end
    if data.enhancement_kind == "gem" or data.enhancement_kind == "enchant" then
        local summary = self:GetEnhancementAppliedSummary(data)
        data.ownership_label = summary.label
        data.ownership_title = summary.title
        data.ownership_detail = summary.detail
        data.ownership_lines = summary.lines
        return summary.state
    end
    if data.ownership_state == "missing" and self.currentOwned and self.currentOwned.inventoryIncomplete then
        return "unknown"
    end
    if data.ownership_state then
        return data.ownership_state
    end
    if data.item_id or data.item_ids then
        return self:GetOwnershipState(data.item_id, data.item_ids)
    end
    return nil
end

function UI:CreateOwnershipBadge(parent, state, data, badge)
    local widgets = BigBiSList.Widgets
    local color = OWNERSHIP_COLORS[state] or OWNERSHIP_COLORS.missing
    local label = data and data.ownership_label or ownershipStateLabel(state)
    local title = data and data.ownership_title or "Owned"
    if not badge then
        badge = widgets:CreateStatusBadge(parent, label, HAVE_COLUMN_WIDTH, 18, { color[1], color[2], color[3], color[4] }, { color[5], color[6], color[7], color[8] })
        badge:EnableMouse(true)
        self:CountPerformance("widgetsCreated")
    end
    badge:SetParent(parent)
    badge.boundState = state
    badge.boundData = data
    badge.boundTitle = title
    badge.label:SetText(label)
    widgets:SetBackdrop(badge, { color[1], color[2], color[3], color[4] }, { color[5], color[6], color[7], color[8] })

    if not badge.__bigBisOwnershipScripts then
        badge.__bigBisOwnershipScripts = true
        badge:SetScript("OnEnter", function(selfBadge)
        local boundData = selfBadge.boundData
        local boundState = selfBadge.boundState
        GameTooltip:SetOwner(selfBadge, "ANCHOR_RIGHT")
        GameTooltip:AddLine(selfBadge.boundTitle or "Owned", 1, 0.82, 0.28)
        GameTooltip:AddLine(selfBadge.label:GetText() or "", 0.86, 0.86, 0.86)
        for _, line in ipairs(boundData and boundData.ownership_lines or {}) do
            GameTooltip:AddLine(line, 0.62, 0.78, 0.94, true)
        end
        if boundData and boundData.ownership_detail and boundData.ownership_detail ~= "" then
            GameTooltip:AddLine(boundData.ownership_detail, 0.62, 0.62, 0.66, true)
        end
        if boundState == "bank" and UI.currentOwned and UI.currentOwned.bankUpdatedAt and UI.currentOwned.bankUpdatedAt ~= "" then
            GameTooltip:AddLine("Bank cache: " .. UI.currentOwned.bankUpdatedAt, 0.62, 0.62, 0.66)
        end
        GameTooltip:Show()
        end)
        badge:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end

    return badge
end

function UI:CreateAccessBadge(parent, state, data, badge)
    local widgets = BigBiSList.Widgets
    local color = ACCESS_COLORS[state] or ACCESS_COLORS.unknown
    if not badge then
        badge = widgets:CreateStatusBadge(parent, "", GET_COLUMN_WIDTH, 18, { color[1], color[2], color[3], color[4] }, { color[5], color[6], color[7], color[8] })
        badge:EnableMouse(true)
        self:CountPerformance("widgetsCreated")
    end
    badge:SetParent(parent)
    badge.boundState = state
    badge.boundData = data
    badge.label:SetText(self:GetAccessBadgeLabel(state, data))
    widgets:SetBackdrop(badge, { color[1], color[2], color[3], color[4] }, { color[5], color[6], color[7], color[8] })

    if not badge.__bigBisAccessScripts then
        badge.__bigBisAccessScripts = true
        badge:SetScript("OnEnter", function(selfBadge)
            UI:ShowAcquisitionTooltip(selfBadge, selfBadge.boundData)
        end)
        badge:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end

    return badge
end

function UI:CreateRankBadge(parent, labelText, kind, data, mode, badge)
    local widgets = BigBiSList.Widgets
    local color = RANK_COLORS[kind] or RANK_COLORS.backup
    if not badge then
        badge = widgets:CreateStatusBadge(parent, "", RANK_COLUMN_WIDTH, 18, { color[1], color[2], color[3], color[4] }, { color[5], color[6], color[7], color[8] })
        badge:EnableMouse(true)
        self:CountPerformance("widgetsCreated")
    end
    badge:SetParent(parent)
    badge.boundData = data
    badge.boundMode = mode
    badge.label:SetText(labelText or "")
    widgets:SetBackdrop(badge, { color[1], color[2], color[3], color[4] }, { color[5], color[6], color[7], color[8] })

    if not badge.__bigBisRankScripts then
        badge.__bigBisRankScripts = true
        badge:SetScript("OnEnter", function(selfBadge)
        local data = selfBadge.boundData
        GameTooltip:SetOwner(selfBadge, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Rank", 1, 0.82, 0.28)
        GameTooltip:AddLine(rankMeaning(data, selfBadge.boundMode), 0.86, 0.86, 0.86, true)
        local upgradeText = upgradeComparisonText(data)
        if upgradeText then
            GameTooltip:AddLine(upgradeText, 0.62, 0.78, 0.94, true)
        end
        GameTooltip:Show()
        end)
        badge:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end

    return badge
end

function UI:GetRowRecommendationHistory(data, target)
    if not data or not data.item_id or data.leveling or (target and target.mode == "leveling" or not target and self:IsLevelingMode())
        or not BigBiSList.GetRecommendationHistory then return nil end
    local selection = target and target.selection or self:GetItemContext()
    return BigBiSList:GetRecommendationHistory(data.item_id, selection.class, selection.spec, selection.phase, data.slot,
        data.variant_id or data.stat_identity, data.published_pick, data.inventorySlotId)
end

function UI:GetHistoryRecommendationText(data)
    local history = self:GetRowRecommendationHistory(data)
    if not history then return BigBiSList:GetGuideRatingDisplay(data and data.rank_label) or "No guide data" end
    local cell = history.selected and history.selected.matched and history.selected or history.latest_earlier
    local label = cell and ((cell.phase_label or BigBiSList:GetPhaseDisplayName(cell.phase)) .. ": " .. cell.label)
        or (history.selected and history.selected.label) or "No guide data"
    if BigBiSList.isForever then label = BigBiSList:GetGuideRatingDisplay(label) end
    local future = history.future_summary
    return label .. (future and future.has_future and ("\n" .. future.text) or "")
end

function UI:GetRowRecommendationText(data, mode)
    if data and data.item_id and not data.leveling and not self:IsLevelingMode() and mode ~= "leveling" and mode ~= "enhance" and BigBiSList.GetRecommendationHistory then
        return self:GetHistoryRecommendationText(data)
    end
    if data and data.recommendation_summary and data.recommendation_summary ~= "" then
        return data.recommendation_summary
    end

    if mode == "planner" then
        return table.concat(data and data.reasons or {}, ", ")
    elseif mode == "leveling" then
        return data and (data.level_label or data.level_value_text) or "Leveling recommendation"
    elseif mode == "enhance" then
        return data and data.detail or "Enhancement"
    elseif mode == "wishlist" then
        return data and data.detail or "Saved item"
    elseif data and data.rank_label then
        return displayRankInfo(data, mode)
    end

    return "Optional"
end

function UI:SetViewSort(sortKey)
    local rating = BigBiSList.ForeverGearRating
    if rating then rating:NotePlayerInput() end
    if self.ResetGuidePublication then self:ResetGuidePublication() end
    local state = self:GetViewState()
    if (state.sort or self:GetSortOptions()[1]) == sortKey then
        state.sort = sortKey
        local direction = state.sortDirection or self:GetDefaultSortDirection(sortKey)
        state.sortDirection = direction == "desc" and "asc" or "desc"
    else
        state.sort = sortKey
        state.sortDirection = self:GetDefaultSortDirection(sortKey)
    end
    self:Invalidate("presentation", "sort")
    self:ScheduleRefresh(nil, "sort")
end

-- Probe only the local marker. Missing keys hydrate compact Guide rows and discard their saved presentation.
function UI:GetRowAcquisitionDisplay(data)
    if data and rawget(data, "enhancementPlan") then return data.source_summary end
    if data and data.acquisition_display then
        local display = data.acquisition_display
        local source = display.source_label or display.source or data.source_filter_label or data.source_type_label or "Unknown"
        local location = display.location_label or display.location or display.summary or data.source_summary or "—"
        if BigBiSList.isForever and (source == "Unknown" or source == "Unconfirmed" or source == "Unknown loot") then
            local tier = BigBiSListData.runtime_indexes.raid
            local key = rawget(data,"stat_identity") or rawget(data,"variant_id") or tostring(data.item_id)
            local facts = self:AcquisitionLines(tier, key)
            if facts then source = facts[1] end
        end
        if display.future and display.acquisition_phase then
            location = location .. "\nAvailable in " .. BigBiSList:GetPhaseDisplayName(display.acquisition_phase)
        elseif data.source_live_future and display.acquisition_phase then
            location = location .. "\nFuture content: " .. BigBiSList:GetPhaseDisplayName(display.acquisition_phase)
        end
        return source, location, display.status or (display.available and "ready" or "unknown")
    end
    local evaluation = self:GetAccessEvaluation(data or {})
    local optionEvaluation = evaluation and evaluation.optionEvaluation
    local option = optionEvaluation and optionEvaluation.option
    local source = accessSourceBadgeLabel(option)
        or (data and (data.source_filter_label or data.source_type_label))
        or "Unknown"
    local location = option and (option.source_summary or option.label)
        or (data and data.source_summary)
        or ""
    if option and option.cost_summary and option.cost_summary ~= "" and not string.find(location, option.cost_summary, 1, true) then
        location = location ~= "" and (location .. "\n" .. option.cost_summary) or option.cost_summary
    end
    if location == "" then
        location = "—"
    end
    return source, location, evaluation and evaluation.status or "unknown"
end

function UI:GetRowSlotDisplay(data)
    if data and rawget(data, "enhancementPlan") then return data.benefit end
    if data and data.slot_label and data.slot_label ~= "" then
        return data.slot_label
    end
    if data and type(data.slots) == "table" and #data.slots > 0 then
        return table.concat(data.slots, ", ")
    end
    return data and (data.for_label or data.slot or data.enhancement_slot or data.kind_label) or "—"
end

function UI:GetGearUsefulThrough(data)
    if not data or not data.item_id then
        return "—"
    end
    if data.leveling then
        if data.level_max then
            return "Level " .. tostring(data.level_max)
        end
        return data.level_label or "Leveling"
    end

    local selection = self:GetSelection()
    local latestPhase
    local latestIndex = 0
    for _, use in ipairs(BigBiSList:GetItemUses(data.item_id, selection.phase) or {}) do
        if use.class == selection.class and use.spec == selection.spec then
            local index = phaseOrderIndex(use.phase)
            if index > latestIndex and index < 999 then
                latestIndex = index
                latestPhase = use.phase
            end
        end
    end
    return latestPhase and BigBiSList:GetPhaseDisplayName(latestPhase) or "Not ranked"
end

function UI:GetWishlistExpansionText(data)
    if data and data.item_id and BigBiSList.GetRecommendationHistory and not self:IsLevelingMode() then
        return self:GetHistoryRecommendationText(data)
    end
    local rankings = data and (data.relevant_spec_rankings or data.spec_rankings) or {}
    local selected
    for _, ranking in ipairs(rankings) do if ranking.selected then selected = ranking; break end end
    if not selected then return data and data.not_ranked_label or "Not ranked for selected spec" end
    local matrix = selected.phases or selected.phase_rankings or selected.ranks_by_phase or {}
    local phase = data.selected_phase or self:GetSelection().phase
    local current = matrix[phase]
    local label = type(current) == "table" and (current.display_rank_label or current.short_label or current.label or current.rank_label) or current
    return label or "Not listed in selected tier"
end

local function createGridText(parent, column, text, color, template, label)
    label = label or parent:CreateFontString(nil, "OVERLAY", template or "GameFontNormalSmall")
    label:ClearAllPoints()
    label:SetPoint("TOPLEFT", parent, "TOPLEFT", column.x, -ROW_VERTICAL_PADDING)
    label:SetWidth(column.width)
    label:SetJustifyH(column.align or "LEFT")
    label:SetWordWrap(true)
    label:SetTextColor((color and color[1]) or 0.76, (color and color[2]) or 0.76, (color and color[3]) or 0.80, 1)
    label:SetText(text or "")
    label:Show()
    return label
end

function UI:CreateListColumnHeader(parent, yOffset, mode, header)
    local width = self:GetTableViewportWidth(parent, self.contentScroll and self.contentScroll:GetWidth() or 760)
    local layout = self:GetTableColumnLayout(width, mode)
    if not header then
        header = CreateFrame("Frame", nil, parent)
        header.columnButtons = {}
        header.__bigBisManaged = true
        self:CountPerformance("widgetsCreated")
    end
    header:SetParent(parent)
    header:Show()
    header:ClearAllPoints()
    header:SetHeight(COLUMN_HEADER_HEIGHT)
    header:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, yOffset)
    header:SetPoint("RIGHT", parent, "RIGHT", -4, 0)
    header.columnLayout = layout

    header.columnButtons = header.columnButtons or {}
    for _, button in ipairs(header.columnButtons) do
        button:Hide()
    end

    local viewState = self:GetViewState()
    local guideRanks = mode == "phase" and self:IsPublishedBisList()
    for index, column in ipairs(layout.columns) do
        local button = header.columnButtons[index]
        if not button then
            button = CreateFrame("Button", nil, header)
            local label = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            label:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
            label:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -16, 0)
            label:SetWordWrap(false)
            button.label = label
            button.sortIcon = button:CreateTexture(nil, "ARTWORK")
            button.sortIcon:SetSize(12,12)
            button.sortIcon:SetPoint("RIGHT", button, "RIGHT", -1, 0)
            button:SetScript("OnClick", function(selfButton)
                if selfButton.sortable and selfButton.columnKey then
                    UI:SetViewSort(selfButton.columnKey)
                end
            end)
            button:SetScript("OnEnter", function(selfButton)
                if selfButton.sortable then
                    selfButton.label:SetTextColor(1, 0.82, 0.28, 1)
                end
            end)
            button:SetScript("OnLeave", function(selfButton)
                selfButton.label:SetTextColor(0.68, 0.68, 0.72, 1)
            end)
            header.columnButtons[index] = button
            self:CountPerformance("widgetsCreated")
        end
        button:Show()
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", header, "TOPLEFT", column.x, 0)
        local headingWidth = column.width
        if parent==self.contentHeaderHost and guideRanks and column.key=="item" and self.sortDropdown then
            -- The heading sorts on click. The menu beside it also reaches
            -- secondary keys like location, explicit direction and reset.
            local menu=self.sortDropdown
            menu:SetParent(header)
            menu:ClearAllPoints()
            UIDropDownMenu_SetWidth(menu,math.max(72,math.min(108,column.width-110)),50)
            menu:SetPoint("RIGHT",header,"LEFT",column.x+column.width-2,0)
            headingWidth=math.max(40,column.width-menu:GetWidth()-4)
        end
        button:SetSize(headingWidth, COLUMN_HEADER_HEIGHT)
        local label = button.label
        label:SetJustifyH(column.align or "LEFT")
        label:SetTextColor(0.68, 0.68, 0.72, 1)
        local sortKey = ({item="item", rank="rank", source="source", acquisition="source", location="location", owned="owned",
            expansion="priority"})[column.key]
        if column.key == "value" then sortKey = mode == "planner" and "priority" or (mode == "enhance" and "recommendation" or nil) end
        if guideRanks then
            if column.key == "stat_rank" then sortKey = "stat_rank" end
            if column.key == "personal" then sortKey = "best_upgrade" end
            if not listContains(self:GetSortOptions(), sortKey) then sortKey = nil end
        end
        if guideRanks and sortKey or button.__bigBisTooltipBound then
            local tip
            if guideRanks and sortKey then
                local name=column.key=="stat_rank" and (self:IsRaidTier() and BigBiSList:GetRaidPublisher() or "Wowhead")
                    .. " published grade" or self:GetSortLabel(sortKey)
                tip="Sort by "..name..". Click again to reverse. Reset sort in the menu beside Item."
            end
            BigBiSList.Widgets:BindTooltip(button,tip)
        end
        button.sortable = sortKey ~= nil
        button.columnKey = sortKey
        local selectedSort = viewState.sort or self:GetSortOptions()[1]
        button.sortIcon:SetShown(sortKey ~= nil and selectedSort == sortKey)
        if sortKey and selectedSort == sortKey then
            local direction = viewState.sortDirection or self:GetDefaultSortDirection(sortKey)
            BigBiSList.Widgets:SetIcon(button.sortIcon, direction == "asc" and "sortAscending" or "sortDescending")
        end
        local heading = guideRanks and column.key == "stat_rank" and (self:IsRaidTier() and BigBiSList:GetRaidPublisher() or "Wowhead")
        label:SetText(heading or column.label)
    end

    return header, COLUMN_HEADER_HEIGHT
end

function UI:GetDensityMetrics()
    local compact = accountDB() and accountDB().profile.window.density == "compact"
    return compact and 40 or 56, compact and 24 or 32, compact and 1 or 2
end

function UI:HandleEntityGesture(data, mode, buttonName, owner, destination)
    if BigBiSList.isForever then
        return self:RunTimed("item gesture", self.ApplyEntityGesture, self, data, mode, buttonName, owner, destination)
    end
    return self:ApplyEntityGesture(data, mode, buttonName, owner, destination)
end

function UI:ApplyEntityGesture(data, mode, buttonName, owner, destination)
    if not data then return end
    local id = data.entity_id or data.spell_id or data.item_id
    local link = data.item_link
    if data.item_id and not link then local _, itemLink = UI:GetItemInfo(data.item_id); link = itemLink end
    if data.spell_id and GetSpellLink then link = GetSpellLink(data.spell_id) end
    if buttonName == "RightButton" then self:ShowItemActionMenu(data, mode, owner); return end
    if buttonName ~= "LeftButton" then return end
    if IsShiftKeyDown and IsShiftKeyDown() and link and ChatEdit_InsertLink then ChatEdit_InsertLink(link)
    elseif IsControlKeyDown and IsControlKeyDown() and data.item_id and link and DressUpItemLink then DressUpItemLink(link)
    elseif id then
        self.detailsDestination = destination
        self:ShowInspectorFor(id, data, mode)
    end
end

function UI:ShowItemActionMenu(data, mode, owner, returnTo)
    if not data or not UIDropDownMenu_Initialize or not ToggleDropDownMenu then return end
    self.itemActionMenu = self.itemActionMenu or CreateFrame("Frame", "BigBiSListItemActionMenu", UIParent, "UIDropDownMenuTemplate")
    local itemId = data.item_id
    local items = {}
    local function add(text, callback) items[#items+1] = { text = text, callback = callback } end
    add("Open item reference", function()
        local link
        if data.spell_id and GetSpellLink then link = GetSpellLink(data.spell_id)
        elseif itemId then link = data.item_link or ("item:" .. tostring(itemId)) end
        if link and SetItemRef then SetItemRef(link:match("|H([^|]+)|h") or link, link, "LeftButton") end
    end)
    if itemId then
        local comparison = self.slotComparison
        if comparison and (comparison.compact and data.baselineEligible or not comparison.statRank or data.reference_context) then
            local target = BigBiSList.isForever and (data.reference_context or ((comparison.statRank or comparison.phase == "raid-1") and data)) or itemId
            add(BigBiSList.isForever and "Compare to this" or "Use as reference", function() self:SetComparisonReference(target) end)
        end
        if not self.slotComparison and self.OpenSlotComparison and data.slot and mode ~= "enhance"
            and (mode ~= "leveling" or BigBiSList.ForeverGearRating) then
            add("Compare slot", function() self:OpenSlotComparison(data, mode, nil, returnTo) end)
        end
        local char = BigBiSList:GetCharacterDB()
        local saved = self:IsWishlisted(data)
        add(saved and "Remove from Wishlist" or "Add to Wishlist", function()
            self:ToggleWishlist(data)
        end)
        local hidden = char.ignoredItems[tostring(itemId)]
        add(hidden and "Restore item" or "Hide item", function()
            if hidden then self:UnignoreItem(itemId) else self:IgnoreItem(itemId) end
        end)
    end
    UIDropDownMenu_Initialize(self.itemActionMenu, function()
        for _, entry in ipairs(items) do
            local info = UIDropDownMenu_CreateInfo()
            info.text = entry.text; info.notCheckable = true
            info.func = function() entry.callback(); BigBiSList.Widgets:CloseDropdownMenus() end
            UIDropDownMenu_AddButton(info)
        end
    end, "MENU")
    ToggleDropDownMenu(1, nil, self.itemActionMenu, owner or "cursor", 0, 0)
end

function UI:RequestLevelingGuideSummary(class, spec, level, filters)
    local owner = self.frame
    if not owner then return nil end
    local phase = self:GetEffectivePhaseKey()
    local function isCurrent()
        if self.frame ~= owner or not owner:IsShown() or not self:IsLevelingMode() then return false end
        local context = self:GetItemContext()
        return context.class == class and context.spec == spec and self:GetEffectivePhaseKey() == phase
    end
    return BigBiSList:GetLevelingGuideSummary(class, spec, level, filters, {
        owner = owner,
        isCurrent = isCurrent,
        onReady = function()
            self:Invalidate("query", "leveling gear ranges")
            self:ScheduleRefresh(nil, "leveling gear ranges")
        end,
    })
end

function UI:GetLevelingGearView(data, mode, nativeRequirement, referenceOnly, includeSummary, workspace, pendingItems)
    if data and (rawget(data, "enhancementPlan")
        or rawget(data, "phase") == "raid-1" and not rawget(data, "stat_swap")) then return end
    local service = BigBiSList.ForeverGearRating
    if not service or not data then return end
    local evaluated = data.gearAction or data.gearSwap or data.stat_swap or data.targetVerdict and data.targetVerdict.swap
    evaluated = evaluated and (evaluated.forecast or evaluated)
    local trace = evaluated and evaluated.comparisonTrace
    local snapshot = data.preparedOwned or trace and trace.context and trace.context.owned
    if not workspace and self.ownershipUpdating or data.guideFreshness and data.guideFreshness.stale or snapshot and self.currentOwned
        and service:GetGearSnapshotKey(snapshot) ~= service:GetGearSnapshotKey(self.currentOwned) then
        return {today = "Updating", tileAction = "Updating", updating = true}
    end
    local prepared = data.preparedGearView
    if prepared and prepared.mode == mode and not referenceOnly and not includeSummary and nativeRequirement == nil then
        return prepared.view, prepared.summary, prepared.record, prepared.placement
    end
    if data.guidePreview and not includeSummary then return {today = "Guide pick", strength = data.slot} end
    local comparison = mode == "comparison" and self.slotComparison
    if comparison and not comparison.statRank then return nil end
    local gear = mode == "gear" and data.usesGearRating
    if gear and not includeSummary then
        -- Every tile already has its Guide placement. Historical level ranges
        -- belong to the expanded calculation, off the equipment paint path.
        local view = data.gearAdvice or BigBiSList.Widgets:EquippedAdvice(data, {}, self:GetItemContext().spec,
            BigBiSList:GetTooltipPlayerContext())
        return view, nil, nil, data.stat_rank
    end
    local target = not comparison and data.targetVerdict
    local item, pending
    if gear then item, pending = data.stat_rank and data.stat_rank.item, data.stat_rank and data.stat_rank.status
    elseif referenceOnly then item = data.stat_rank and data.stat_rank.item
    else item, pending = service:GetRowItem(data) end
    if not item then
        if gear then
            local label = data.stat_rank and service:Label(data.stat_rank, "compact")
            return BigBiSList.Widgets:EquippedAdvice(data, {today = label}, self:GetItemContext().spec,
                BigBiSList:GetTooltipPlayerContext()), nil, nil, data.stat_rank
        end
        if target and target.detail then return {today = target.detail, tone = "unknown"} end
        if pending == "loading" then
            if pendingItems then pendingItems[data.item_id] = true
            elseif not gear then self:QueueStatLoads({[data.item_id] = true}) end
            return {today = "Waiting for item stats", tone = "unknown"}
        end
        return nil
    end
    local placement = data.stat_rank
    local context = workspace and workspace.selection or self:GetItemContext()
    local leveling = workspace and workspace.mode == "leveling"
        or not workspace and (placement and placement.phase == LEVELING_PHASE_KEY or not placement and self:IsLevelingMode())
    local level = workspace and workspace.level or leveling and (context.level or BigBiSList:GetSelectedLevelingLevel()) or 60
    local filters = workspace and workspace.filters or mode == "comparison" and self:GetItemContextFilters()
        or self.currentFilterPayload or self:GetItemContextFilters()
    local slot = placement and placement.slot or data.slot or item.slot
    if slot == "One Hand" then slot = "Main Hand" end
    local summary = leveling and not workspace and (not referenceOnly or includeSummary)
        and (not data.guide_record or includeSummary)
        and self:RequestLevelingGuideSummary(context.class, context.spec, level, filters)
    local record = data.guide_record or service:GetLevelingRecord(summary, slot, item.key)
    if workspace and leveling and not record and service.GetPackedLevelingRecord then
        local guide = service:GetGuideContext(context.class, context.spec, LEVELING_PHASE_KEY, level, filters.race, filters.faction)
        if guide then record = service:GetPackedLevelingRecord(guide, slot, item.key, true) end
    end
    if not placement then
        local guide = service:GetGuideContext(context.class, context.spec, leveling and LEVELING_PHASE_KEY or "PR", level,
            filters.race or BigBiSList:GetPlayerRaceName(), filters.faction or BigBiSList:GetPlayerFactionName())
        if referenceOnly then guide = service:PackagedGuideContext(guide) end
        local reference = guide and service:GetGuideEntry(guide, slot, item.key)
        placement = service:LevelingPlacementAt(record, level, reference)
    elseif leveling and not data.targetVerdict and (placement.setup_rank or placement.level ~= level or placement.spec ~= context.spec) then
        local guide = service:GetGuideContext(context.class, context.spec, LEVELING_PHASE_KEY, level,
            filters.race or BigBiSList:GetPlayerRaceName(), filters.faction or BigBiSList:GetPlayerFactionName())
        if referenceOnly then guide = service:PackagedGuideContext(guide) end
        local reference = guide and service:GetGuideEntry(guide, placement.slot, item.key)
        placement = service:LevelingPlacementAt(record, level, reference) or placement
    end
    local player = BigBiSList:GetTooltipPlayerContext()
    local ownership = self:GetRowOwnershipState(data)
    local basis = comparison and (comparison.selectedBaseline and "selected" or "equipped")
        or data.bagEquipSwap and "equipped" or "owned"
    local swap
    if comparison then
        swap = data.stat_swap
        local reference = comparison.reference
        local pinned = reference and not comparison.selectedBaseline and data.context and data.context.slotKey == reference.slotKey
        if reference and (data.is_reference or pinned) then
            swap = {status = "equipped", definition = reference.slot and {label = reference.slot}}
        end
    elseif data.bagEquipSwap then
        swap = data.bagEquipSwap
    elseif target then
        swap = target.swap
    elseif gear then
        swap = data.gearSwap
    elseif data.slotRank and not referenceOnly and player and player.class == context.class then
        local owned = workspace and workspace.owned or self.currentOwned
        local live = player.level == 60
        local selected = service:ForPurpose(service:GetContext(context.class, context.spec, "PR", 60, owned), filters.purpose, live)
        if selected then
            self.shortlistComparisons = self.shortlistComparisons or setmetatable({}, {__mode = "k"})
            local cached = self.shortlistComparisons[data]
            local reference = BigBiSList:GetGearReferenceKey(player, context.spec)
            if not cached or cached.context ~= selected or cached.item ~= item or cached.link ~= data.item_link
                or cached.reference ~= reference or cached.live ~= live then
                local candidate = {facts = item, key = item.key, item_link = data.item_link, entry = {item_id = item.id}}
                cached = {context = selected, item = item, link = data.item_link, reference=reference, live=live,
                    swap = service:CompareTooltipItem(selected, candidate, false, nil, false,
                        {live = live, lookahead = true, skipPlacement = true})}
                self.shortlistComparisons[data] = cached
            end
            swap = cached.swap
        end
    elseif not referenceOnly and player and player.class == context.class then
        local spec = { class = player.class, spec = context.spec, phase = player.phase, level = player.level }
        swap = data.planner_swap or service:GetLiveLevelingSwap(item, data.item_link,
            workspace and workspace.owned or self.currentOwned, data.slotKey, spec, mode == "gear")
    end
    if pendingItems and swap then
        for id in pairs(swap.pending or swap.forecast and swap.forecast.pending or {}) do pendingItems[id] = true end
    end
    local sourceLevel, sourceType = BigBiSList:GetLevelingSourceGate(data.acquisition_display)
    local playerLevel = player and player.level or BigBiSList:GetDetectedPlayerLevel()
    local view = service:LevelingPresentation({ item = item, placement = placement, record = record, swap = swap,
        ownership = swap and swap.ownership or ownership, comparisonBasis = basis, guideForecast = target ~= nil,
        proficiencyLevel = target and target.proficiencyLevel, playerLevel = playerLevel, viewedLevel = level,
        activeSpec = player and player.spec == context.spec,
        explicitPreview = playerLevel and playerLevel ~= level,
        sourceLevel = sourceLevel, sourceType = sourceType, nativeRequirement = nativeRequirement })
    if target then
        if target.kind == "utility" or target.kind == "situational" then
            if target.kind == "utility" then
                view.today = service:GetGearPurpose(context, item) or target.purpose or "Special use"
                view.comparisonDetail, view.utility = target.detail, true
            end
            view.tone = target.kind == "situational" and "uncertain" or nil
        elseif target.kind == "loading" or target.kind == "unavailable" then
            view.today, view.tone = target.detail, "unknown"
        elseif target.reference then view.today, view.tone = "Guide pick for " .. context.spec, nil end
        if data.exactLookup and target.kind == "hidden" then view.comparisonDetail = target.detail end
        if data.targetRoll and (not data.matched_access_option or data.matched_access_option.source_type ~= "trade") then
            view.today = (view.today or "Upgrade") .. " · Required roll · " .. data.targetRoll
        end
        if target.level and playerLevel and target.level > playerLevel and view.evidence then
            view.evidence = "Estimated at Level " .. target.level .. " · " .. view.evidence:gsub("^Estimated ", ""):gsub(" at Level %d+$", "")
        end
        if data.lookupReason ~= view.acquisition then view.lookupReason = data.lookupReason end
    elseif gear then
        BigBiSList.Widgets:EquippedAdvice(data, view, context.spec, player)
    end
    if swap and swap.referenceMissing then
        view.today, view.tone = "Need "..swap.referenceMissing.." gear", "unknown"
        view.comparisonDetail = table.concat(BigBiSList.Widgets:PreviewLines(swap), "\n")
    end
    return view, summary, record, placement
end

-- Store text and style only. Group offsets are relative to the purpose section.
local function appendPurposeLines(tooltip, lines)
    local offset = #tooltip.lines
    for _, line in ipairs(lines) do
        tooltip:AddLine(unpack(line.values))
        if line.style then
            local style = line.style
            if style.group then
                style = {kind = style.kind, indent = style.indent, group = offset + style.group,
                    color = style.color, purpose = style.purpose}
            end
            tooltip:StyleLast(style)
        end
    end
end

function UI:QueueGearAdvisory(data, mode, swap, expanded, isCurrent, onReady, tooltipView, background, preparedKey)
    if data and (data.slotRank or data.bagEquipSwap or mode == "gear" and data.gearAction == swap
        or mode == "comparison" and self.slotComparison and self.slotComparison.compact) then return end
    local rating = BigBiSList.ForeverGearRating
    local compared = swap and (swap.forecast or swap)
    local trace = compared and compared.comparisonTrace
    local player = trace and trace.context and BigBiSList:GetTooltipPlayerContext()
    if not player or trace.context.class ~= player.class or not data or not data.item_id then return end
    if not rating:CanCompareAdvisory(trace.context) and not (player.level == 60 and trace.context.purpose) then return end
    local revision = BigBiSList.ForeverScoring.revision
    local inventory = self.domainVersions and self.domainVersions.ownership
    local matchesPlayer = BigBiSList.AcquisitionHighlights and BigBiSList.AcquisitionHighlights.SamePlayerContext
    local function samePlayer(other) return player == other or matchesPlayer and matchesPlayer(player, other) end
    local cached = data.gearAdvisory
    if not cached or cached.swap ~= swap or cached.mode ~= mode or not samePlayer(cached.player)
        or cached.revision ~= revision or cached.inventory ~= inventory then cached = nil end
    if cached and tooltipView and cached.display then return cached.advisory, cached.display end
    local prior = cached and cached.advisory
    local pending = not prior
    if expanded and not (cached and cached.preparedExpanded) then
        for _, projection in ipairs(prior or {}) do pending = pending or rating:SwapExplanationPending(projection.result) end
    end
    if not pending then return prior end
    local owned = self.currentOwned or trace.context.owned
    if not owned or owned.equippedOnly then return end
    local function current()
        return isCurrent() and revision == BigBiSList.ForeverScoring.revision and not self.ownershipUpdating
            and inventory == (self.domainVersions and self.domainVersions.ownership) and samePlayer(BigBiSList:GetTooltipPlayerContext())
    end
    if cached and cached.pending and not cached.pending.finished then
        if not background then cached.pending.priority = 0 end
        if onReady then cached.notify = function() if isCurrent() then onReady() end end end
        return prior
    end
    local request = cached or {swap = swap, mode = mode, player = player, revision = revision, inventory = inventory}
    data.gearAdvisory = request
    local function work(checkpoint)
        local scope, key, inputs
        if tooltipView and self.workspacePlan then
            scope = rating:AdviceScope(owned, player)
            if scope then
                local baseline = {}
                for slot, piece in pairs(trace.before or {}) do
                    baseline[slot] = piece.item_link or piece.facts and piece.facts.key or piece.key
                end
                key = preparedKey or rating:SavedInputKey("row", mode, data.item_id, data.item_link,
                    data.stat_rank and data.stat_rank.item and data.stat_rank.item.key,
                    data.slotKey, trace.context.spec, trace.context.phase, trace.context.level, compared.delta,
                    compared.roleDelta, compared.status, compared.ownership, compared.slot, trace.reference, baseline,
                    rating:SavedItemEffectKey(data.item_id, data.item_link))
                local saved = not preparedKey and rating:ReadAdvice(owned, scope, key, current, checkpoint, data)
                if saved and type(saved.normal) == "table" and type(saved.expanded) == "table" then
                    return {display = saved}
                end
                inputs = rating:BeginSavedInputCollection()
                inputs.slots = {}
                for _, piece in pairs(trace.after or {}) do
                    local item = piece.facts
                    if item and item.slot then inputs.slots[item.slot] = true end
                    if item and item.nativeFacts and item.statLink then rating:TrackSavedNative({}, item.statLink, item.nativeFacts) end
                end
                for _, item in pairs(rating.catalog.observed or {}) do
                    if inputs.slots[item.slot] and item.statLink and item.nativeFacts then
                        rating:TrackSavedNative({}, item.statLink, item.nativeFacts)
                    end
                end
            end
        end
        local advisory = prior
        if not advisory then
            local context = rating:GetContext(player.class, trace.context.spec, player.phase, player.level, owned)
            if context and rating:CanCompareAdvisory(context) then
                local piece = compared.definition and trace.after and trace.after[compared.definition.key]
                local facts = piece and piece.facts
                local item = facts and facts.id == data.item_id and facts or data.stat_rank and data.stat_rank.item
                local link = data.item_link
                    or item and (item.variant_link or not item.roll_group and "item:" .. item.id)
                local candidate = item and link and {facts = item, item_link = link, key = item.key, entry = {item_id = item.id}}
                local held = mode == "gear" and context.equipmentFacts[data.slotKey]
                if held and not rating:SameExactItemLink(item and item.id, link, held.item_link) then held = nil end
                local worn = mode == "comparison" and trace.reference == "equipped"
                advisory = rating:GetAdvisoryComparisons(context, candidate, {
                    live = true, ownedCopy = held, extraCopy = not compared.ownership,
                    worn = worn, wornGear = worn and trace.before, slot = compared.slot,
                    physical = worn and compared.definition and compared.definition.key,
                })
            end
        end
        if expanded then
            for _, projection in ipairs(advisory or {}) do rating:GetSwapExplanation(projection.result) end
        end
        local result = {advisory = advisory or {}}
        if inputs then
            rating:GetSwapExplanation(swap)
            local widgets = BigBiSList.Widgets
            local normal, details = widgets:TooltipPresentation(), widgets:TooltipPresentation()
            widgets:AddPurposeRows(normal, swap, tooltipView, false, advisory)
            widgets:AddPurposeRows(details, swap, tooltipView, true, advisory)
            result.display = {normal = normal.lines, expanded = details.lines}
            local defenseUnconfirmed = compared.defenseUnconfirmed
            for _, projection in ipairs(advisory or {}) do
                local decision = projection.result.forecast or projection.result
                defenseUnconfirmed = defenseUnconfirmed or decision.defenseUnconfirmed
            end
            if not defenseUnconfirmed and not next(trace.context.pending or {}) then
                rating:SaveAdvice(owned, scope, key, result.display, inputs, current, checkpoint)
            end
        end
        return result
    end
    request.pending = rating:QueueWork(background and 2 or 0, work, current, function(result)
        if not current() then return end
        request.advisory, request.display, request.pending = result.advisory, result.display or request.display, nil
        request.preparedExpanded = request.preparedExpanded or expanded
        if result.display or #(result.advisory or {}) > 0 then
            if onReady then onReady() end
            if request.notify then request.notify(); request.notify = nil end
        end
    end)
    rating:TagWork(request.pending, "row comparison explanation", background and "initial page preparation" or "hover", data.slot)
    if background then request.pending.adviceBackground = true end
    return prior
end

function UI:AddLevelingGearTooltip(tooltip, data, mode, nativeRequirement, background)
    local guideRow = self:IsPublishedGuideRow(data, mode)
    local nativeState = tooltip.__bigBisListState
    if not guideRow and nativeRequirement and nativeState and nativeState.stats and data and nativeState.itemId == data.item_id then return true end
    local item = BigBiSList.ForeverGearRating and BigBiSList.ForeverGearRating:GetRowItem(data)
    local native = nativeRequirement and item and BigBiSList:TooltipHasLevelRequirement(tooltip, item.level)
    local reference = mode == "phase" and data and data.referenceTooltip
    if reference and not reference.current() then reference = nil end
    local readOnly = self:IsPassiveGearList(mode)
    local view = reference and reference.view
    if not view then
        view = reference and not readOnly and {} or self:GetLevelingGearView(data, mode, native, readOnly)
    end
    if not view and not guideRow then return end
    local widgets, rating = BigBiSList.Widgets, BigBiSList.ForeverGearRating
    local settings = BigBiSList:GetAccountDB().profile.tooltips
    if settings.enabled == false then widgets:ClearTooltipSection(tooltip); tooltip.__bigBisGearAdvice = nil; return true end
    local expanded = settings.compact == false or settings.showAllOnAlt and IsAltKeyDown and IsAltKeyDown()
    local nativeTooltip = tooltip
    local ok, owner = pcall(tooltip.GetOwner, tooltip)
    if not ok or not BigBiSList.IsReadableValue(owner) then return end
    if not reference and readOnly and mode == "phase" and data and widgets:TooltipOwnerData(owner) == data then
        reference = self:PrepareRowTooltip(data, mode, function()
            return widgets:TooltipOwnerData(owner) == data
        end, nil, self.currentWorkspaceTarget)
        if reference then view = reference.view or view or {} end
    end
    local token = {owner = owner, expanded = not not expanded, binding = owner and owner.bindToken,
        generation = owner and owner.__bigBisTooltipGeneration}
    token.itemKey = widgets:TooltipItemKey(data)
    token.refresh = function(immediate)
        self:AddLevelingGearTooltip(nativeTooltip, widgets:TooltipOwnerData(owner) or data, mode, nativeRequirement, not immediate)
    end
    nativeTooltip.__bigBisGearAdvice = token
    local function current()
        return nativeTooltip.__bigBisGearAdvice == token and widgets:IsTooltipAdviceCurrent(nativeTooltip, token)
    end
    tooltip = widgets:TooltipPresentation()
    local function publish()
        local identity = tostring(owner) .. "/" .. tostring(token.itemKey) .. "/" .. tostring(token.generation)
        if background then
            widgets:QueueTooltipSection(nativeTooltip, tooltip.lines, tooltip:Signature(), not not expanded, identity,
                current)
        else widgets:SetTooltipSection(nativeTooltip, tooltip.lines, tooltip:Signature(), not not expanded, identity) end
    end
    tooltip:AddLine("Big BiS List", 1, .82, .28, false)
    local selection = self:GetSelection()
    local class, spec = data.class or selection.class, data.spec or selection.spec
    local phase = data.phase or self:GetEffectivePhaseKey()
    widgets:AddTooltipSpec(tooltip, class, spec)
    local evidence
    if not guideRow or data.published_pick then
        local compared = mode == "comparison" and self.slotComparison and self.slotComparison.reference
        evidence = rating:GetPublishedSituations(class, spec, phase, data.item_id, data.item_link, view and view.swap,
            data.published_pick, guideRow and data.slot or nil, compared and compared.inventorySlotId or data.inventorySlotId)
    end
    if guideRow or phase ~= LEVELING_PHASE_KEY then
        widgets:AddGuideRecommendation(tooltip, evidence, not not expanded, guideRow)
    else
        widgets:AddSituationRows(tooltip, evidence, expanded)
    end
    local _, effectDetail = widgets:GearEffectCondition(data.stat_swap)
    effectDetail = data.gearEffectDetail or effectDetail
    if effectDetail then tooltip:AddLine(effectDetail, 0.92, 0.82, 0.57, true) end
    if not view then
        publish()
        return true
    end
    if view.updating then tooltip:AddLine("Updating", 0.83, 0.85, 0.88, false); publish(); return true end
    if data.bagEquipSwap then
        tooltip:AddLine(data.equipReason, 0.94, 0.94, 0.9, true)
        if expanded then
            for _, line in ipairs(data.equipExplanation) do tooltip:AddLine(line, 0.86, 0.87, 0.90, true) end
        elseif settings.showAllOnAlt then tooltip:AddLine("Alt for details", 0.62, 0.66, 0.72, false) end
        publish()
        return true
    end
    if mode == "comparison" and view.comparisonBasis == "selected" then
        tooltip:AddLine("  Selected reference", .86, .89, .95, false)
    elseif evidence and evidence.recommendation and view.swap then
        tooltip:AddLine("  Your gear", .86, .89, .95, false)
    end
    if reference and reference.display then
        appendPurposeLines(tooltip, expanded and reference.display.expanded or reference.display.normal)
    elseif reference and not reference.view and (not readOnly or reference.job) then
        if reference.job then reference.job.priority = 0 end
        reference.notify = function() if current() then widgets:RefreshTooltipSection(nativeTooltip, true) end end
    elseif readOnly then
        local target = data.targetVerdict
        if mode == "leveling" and not view.swap and view.today and target and target.reference
            and not (data.exactLookup or data.catalogOnly) then
            tooltip:AddLine(widgets:GearAdviceText(view), 0.83, 0.85, 0.88, false)
            tooltip:AddLine("Saved upgrade advice is unavailable.", 0.76, 0.80, 0.86, false)
        else
            widgets:AddPurposeRows(tooltip, view.swap, view, expanded)
        end
    elseif mode == "comparison" and view.swap and view.swap.status == "equipped" then
        tooltip:AddLine("Selected comparison", 0.83, 0.85, 0.88, false)
    else
        local advisory, display = self:QueueGearAdvisory(data, mode, view.swap, expanded, current, function()
            widgets:RefreshTooltipSection(nativeTooltip, true)
        end, view)
        if display then appendPurposeLines(tooltip, expanded and display.expanded or display.normal)
        else widgets:AddPurposeRows(tooltip, view.swap, view, expanded, advisory) end
    end
    if expanded then
        if not readOnly and rating:SwapExplanationPending(view.swap) then
            rating:QueueSwapExplanation(view.swap, 0, current, function()
                widgets:RefreshTooltipSection(nativeTooltip)
            end)
        end
        local reference = data and (data.context or data)
        local gear = self.gearPreparation and self.gearPreparation.preparations.gear
        if data and data.context and gear then
            for _, row in ipairs(gear.rows or {}) do
                if row.slotKey == reference.slotKey and row.item_link == reference.item_link then reference = row; break end
            end
        end
        if reference and reference.bestUse then
            local use = reference.bestUse
            local levels = (reference.leveling or data.leveling or use.leveling) and use.level_min and use.level_max
            if levels then
                tooltip:AddLine("Guide levels " .. use.level_min .. "-" .. use.level_max, 0.68, 0.72, 0.78, false)
            elseif not guideRow and reference.guide_badge then
                tooltip:AddLine("Guide: " .. reference.guide_badge, 0.68, 0.72, 0.78, false)
            end
            if not guideRow and reference.guide_note and not levels then tooltip:AddLine(reference.guide_note, 1, 0.8, 0.38, false) end
        end
    elseif settings.showAllOnAlt then tooltip:AddLine("Alt for details", 0.62, 0.66, 0.72, false) end
    publish()
    return true
end

function UI:GearRowText(view, data, width)
    local widgets = BigBiSList.Widgets
    if not view.swap then return view.today end
    local _, _, primary = widgets:PurposeRows(view.swap, view)
    return widgets:FitGearVerdict(primary, width)
end

local function paintWishlistAction(row, saved)
    row.boundWishlistSaved = saved
    row.actionButton:SetIcon(saved and "starFilled" or "starOutline")
    row.actionButton:SetSelected(saved)
end

local function bindWishlistAction(ui, row, data)
    local action = row.columnLayout.action
    if not data.item_id or not action then return end
    row.actionButton:ClearAllPoints()
    row.actionButton:SetPoint("LEFT", row, "LEFT", action.x, 0)
    paintWishlistAction(row, ui:IsWishlisted(data))
    row.actionButton:Show()
end

function UI:RefreshVisibleWishlistItem(itemId)
    self:RefreshItemActions()
    local retained = self.settingsSelection ~= nil
    if retained and self.settingsReturnTab == "Wishlist" then self.contentPanel:Hide() end
    for _, frame in ipairs(self.activeRenderFrames or {}) do
        local data, button = frame.boundData, frame.actionButton
        if data and data.item_id == itemId and button and button:IsShown() and self:IsCurrentRenderFrame(frame, retained) then
            local saved = self:IsWishlisted(data)
            if frame.boundWishlistSaved ~= saved then paintWishlistAction(frame, saved) end
        end
    end
end

-- Read only a completed result bound to this view and the current equipment.
-- Painting, scrolling and opening the compact gear pane never request a score.
function UI:PersonalColumn(data, ownership)
    if self.ownershipUpdating then return "Updating" end
    if ownership == "equipped" then return "Equipped" end
    if data.slot == "Acquisition" then
        local tier = BigBiSListData.runtime_indexes.raid
        if tier and tier.tokens[data.stat_identity] then return "Token" end
        return data.discoveryPending and "Unconfirmed" or "Not gear"
    end
    local target = self.currentWorkspaceTarget
    local request = target and target.request
    local scope = request and request.upgradeScope
    if scope and scope.target == target and target.owned == self.currentOwned and not request.repairing
        and scope.revision == self.browseDisplayRevision and scope.facts == request.factsRevision
        and scope.scoring == BigBiSList.ForeverScoring.revision then
        if target.current and not target.current() then return "Checking" end
        local key = data.stat_identity or data.variant_id or tostring(data.item_id)
        local result = scope.results[key]
        if scope.states and scope.states[key] and scope.states[key] ~= "compared"
            and not (result and result.setNote and not result.delta) then
            if scope.states[key]=="remaining" then return scope.job and "Checking" or "Not checked" end
            local reason=scope.reasons[key]
            if reason=="Pre-Raid stat weights uncertain" then return "Stat tradeoff" end
            if reason=="Crit weighting varies" then return "Crit tradeoff" end
            if reason=="Agility weighting varies" then return "Agility tradeoff" end
            if reason=="The better choice depends on the fight." then return "Fight specific" end
            return reason or "Not checked"
        end
        local service = BigBiSList.ForeverGearRating
        if result and result.purposes then
            return self:RaidPurposeText(result)
        end
        if scope.raid and result and result.setNote and not result.delta then return "Set change" end
        local delta = result and (result.delta or result.gain)
        if type(delta) == "number" then
            local points=service:EstimateSwapPoints(delta)
            local old=result.replaces
            if scope.raid and old==nil and not result.setNote then return points.."\nPrior check" end
            if old and (old:find("^Ring ") or old:find("^Trinket ")) then
                return points.."\nSwap "..old
            end
            return points
        end
        if scope.raid then
            local id=data.stat_identity or data.variant_id or tostring(data.item_id)
            if scope.states and scope.states[id]=="remaining" then return scope.job and "Checking" or "Not checked" end
            if scope.reasons and scope.reasons[id] then return scope.reasons[id] end
        elseif scope.job then return "Checking" end
    end
    return data.raidReason or "Not checked"
end

function UI:UpdateRowOwnership(row, data, state, measurements)
    local layout, widgets = row.columnLayout, BigBiSList.Widgets
    state = state or self:GetRowOwnershipState(data)
    if layout.personal and row.cells.personal then
        widgets:SetCellText(row.cells.personal, self:PersonalColumn(data,state), 2, 13, layout.personal.width, measurements)
    end
    if layout.owned and row.cells.owned then
        widgets:SetIcon(row.statusIcon, ({equipped="equipped", bag="bag", bank="bank", applied="check", service="info"})[state] or "minus")
        row.statusIcon:ClearAllPoints()
        row.statusIcon:SetPoint("LEFT", row, "LEFT", layout.owned.x, 0)
        row.statusIcon:SetVertexColor(0.64,0.70,0.68); row.statusIcon:Show()
        local label = row.cells.owned
        label:ClearAllPoints(); label:SetPoint("LEFT", row, "LEFT", layout.owned.x+17, 0)
        if state == "missing" then label:SetTextColor(0.58,0.60,0.64) else label:SetTextColor(0.66,0.79,0.70) end
        widgets:SetCellText(label, data.ownership_label or ownershipStateLabel(state), label.maxLines or 1, 13, layout.owned.width-17,
            measurements)
    end
    bindWishlistAction(self, row, data)
end

local function layoutDataRowName(row, iconSize, maxLines, hasSubText, measurements)
    local name = row.nameText
    local nameLines = hasSubText and 1 or maxLines
    local identityHeight = nameLines * 14 + (hasSubText and 14 or 0)
    name:ClearAllPoints()
    name:SetPoint("TOPLEFT", row, "LEFT", row.columnLayout.item.x + iconSize + 8, identityHeight / 2)
    name.maxLines, name.lineHeight = nameLines, 14
    BigBiSList.Widgets:SetCellText(name, name.fullText or "", nameLines, 14, name.cellWidth, measurements)
end

function UI:CreateDataRow(parent, yOffset, data, mode, row, fixedHeight, retainIdentity, preparedLayout, identityOnly, cachedOnly, availableAction)
    local widgets = BigBiSList.Widgets
    local densityHeight, iconSize, maxLines = self:GetDensityMetrics()
    local rowHeight = fixedHeight or densityHeight
    local entityType = data.entity_type or (data.spell_id and "spell") or "item"
    local entityId = data.entity_id or data.spell_id or data.item_id
    local layout = preparedLayout or self:GetTableColumnLayout(self:GetTableViewportWidth(parent, 760), mode)
    local keepCells = retainIdentity and row and row.columnLayout and row.columnLayout.signature == layout.signature
    if not row then
        row = widgets:CreateItemRow(parent, rowHeight)
        row.cells = {}; row.cellHovers = {}
        row.iconButton = widgets:CreateIconButton(row, iconSize)
        row.nameText = widgets:CreateWrappedLabel(row, "", "GameFontNormal")
        row.identity = CreateFrame("Frame", nil, row)
        row.identity:EnableMouse(true)
        row.identity:SetScript("OnMouseUp", function(_, button)
            if UI:IsCurrentRenderFrame(row) then UI:HandleEntityGesture(row.boundData, row.boundMode, button, row) end
        end)
        row.identity:SetScript("OnEnter", function()
            if not UI:IsCurrentRenderFrame(row) then return end
            row:SetHovered(true)
            if row.boundEntityId then widgets:ShowBoundTooltip(row.iconButton) end
        end)
        row.identity:SetScript("OnLeave", function()
            row:SetHovered(false)
            widgets:HideTooltipFor(row.iconButton)
        end)
        row.subText = widgets:CreateLabel(row, "", "GameFontNormalSmall")
        if BigBiSList.isForever then row.subText:SetTextColor(unpack(widgets.Theme.muted))
        else row.subText:SetTextColor(0.62, 0.62, 0.67) end
        row.actionButton = widgets:CreateUtilityButton(row, "starOutline", 28, function(button)
            local bound = button.boundRow
            if bound and UI:IsCurrentRenderFrame(bound) and bound.boundData and bound.boundData.item_id then
                UI:ToggleWishlist(bound.boundData)
            end
        end, function(button, tooltip)
            local bound = button.boundRow
            local saved = bound and UI:IsWishlisted(bound.boundData)
            tooltip:AddLine(saved and "Remove from Wishlist" or "Add to Wishlist")
        end, true)
        row.actionButton.boundRow = row
        row.iconButton:HookScript("OnEnter", function() row:SetHovered(true) end)
        row.iconButton:HookScript("OnLeave", function() row:SetHovered(false) end)
        row.actionButton:HookScript("OnEnter", function() row:SetHovered(true) end)
        row.actionButton:HookScript("OnLeave", function() row:SetHovered(false) end)
        row.statusIcon = row:CreateTexture(nil, "ARTWORK")
        row.statusIcon:SetSize(12,12)
        row:SetScript("OnMouseUp", function(bound, button)
            if UI:IsCurrentRenderFrame(bound) then UI:HandleEntityGesture(bound.boundData, bound.boundMode, button, bound) end
        end)
        row.__bigBisManaged = true
        self:CountPerformance("widgetsCreated", 5)
    end
    row:SetParent(parent); row:Show(); row:ClearAllPoints()
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, yOffset)
    row:SetPoint("RIGHT", parent, "RIGHT", -4, 0)
    row:SetHeight(rowHeight)
    if not retainIdentity then widgets:HideTooltipFor(row.iconButton); row.bindToken = (row.bindToken or 0) + 1 end
    row.boundData = data; row.boundMode = mode; row.boundEntityId = entityId
    row.itemId = data.item_id; row.entityType = entityType; row.entityId = entityId
    row.detailData = data; row.detailMode = mode; row.columnLayout = layout
    row.availableAction = availableAction
    if not retainIdentity then
        row:SetHovered(false)
        row.iconButton:SetHovered(false)
        row.actionButton:ResetFeedback()
    end
    row:SetSelected(self.selectedRowKey ~= nil and self.selectedRowKey == self:GetRowKey(data, mode))
    if not keepCells then
        for _, cell in pairs(row.cells) do cell:Hide() end
        for _, hover in pairs(row.cellHovers) do hover:Hide() end
        row.actionButton:Hide()
        row.statusIcon:Hide()
    end
    local icon = row.iconButton
    icon:SetSize(iconSize, iconSize); icon:ClearAllPoints()
    icon:SetPoint("LEFT", row, "LEFT", layout.item.x, 0)
    local name = row.nameText
    local nameWidth = math.max(60, layout.item.width - iconSize - 8)
    row.identity:ClearAllPoints()
    row.identity:SetPoint("LEFT", row, "LEFT", layout.item.x + iconSize + 8, 0)
    row.identity:SetSize(nameWidth, rowHeight)
    name.cellWidth = nameWidth
    name:SetWidth(nameWidth)
    name.guideBounds, row.subText.guideBounds = identityOnly or data.guidePreview, data.guidePreview
    row.subText:ClearAllPoints()
    row.subText:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -2)
    row.subText:SetWidth(nameWidth)
    name.maxLines, name.lineHeight = maxLines, 14
    if not entityId then
        self:ResetEntityButton(icon, name, data.disabledReason or data.name or "Empty")
    elseif entityType == "spell" then
        self:SetSpellButton(icon, data.spell_id or entityId, name, data.name, data, mode)
    elseif retainIdentity and icon.itemId == data.item_id and icon.itemLink == data.item_link then
        icon.detailData, icon.detailMode = data, mode
    else
        self:SetItemButton(icon, data.item_id, name, data.name, data.quality or (data.item and data.item.quality), data, mode, cachedOnly)
    end
    row.guideIdentityOnly = identityOnly or nil
    if identityOnly then
        row.gearAdvice = nil
        row.subText:Hide()
        layoutDataRowName(row, iconSize, maxLines, false)
        bindWishlistAction(self, row, data)
    else
        local page, measurements = self.guideStage
        if page and page.restored and cachedOnly and mode == "phase" and data.savedPhasePaint then
            -- Comparable font strings share measurements during this staged viewport.
            local scale = parent.GetEffectiveScale and parent:GetEffectiveScale()
            if not page.textMeasurements or page.textMeasurements.scale ~= scale then
                page.textMeasurements = {scale = scale, normal = {}, small = {}}
            end
            measurements = page.textMeasurements
        end
        self:FillDataRow(row, cachedOnly, measurements, measurements and rowHeight)
    end
    return row, rowHeight
end

function UI:FillDataRow(row, preparedOnly, measurements, fixedHeight)
    local widgets = BigBiSList.Widgets
    local _, iconSize, maxLines = self:GetDensityMetrics()
    local data, mode, layout = row.boundData, row.boundMode, row.columnLayout
    local rowHeight, nameWidth = fixedHeight or row:GetHeight(), row.nameText.cellWidth
    local deferPersonal = not data.targetVerdict and data.guide_record ~= nil and self.renderModel and self.renderModel.packed
    local readOnly = self:IsPassiveGearList(mode)
    local referenceOnly = deferPersonal or readOnly
    if preparedOnly and not readOnly then
        local prepared = data.preparedGearView
        referenceOnly = not (prepared and prepared.mode == mode or data.targetVerdict or data.planner_swap or data.bagEquipSwap)
    end
    -- BiS List ranks a reference outfit. Its rows can use their published
    -- ranking without calculating a personal swap during frame binding.
    local gearView
    if mode ~= "phase" and not data.planner_reference_only then
        gearView = self:GetLevelingGearView(data, mode, nil, referenceOnly)
    end
    row.gearAdvice = gearView and gearView.today and gearView or nil
    if not preparedOnly and self.workspacePlan and mode == "phase" then
        local generation = row.bindToken
        self:PrepareRowTooltip(data, mode, function() return row.bindToken == generation and row.boundData == data end, nil, self.currentWorkspaceTarget)
    elseif not readOnly and not preparedOnly and self.workspacePlan and gearView and gearView.swap then
        local generation = row.bindToken
        self:QueueGearAdvisory(data, mode, gearView.swap, true, function()
            return row.bindToken == generation and row.boundData == data
        end, nil, gearView)
    end
    local slot = (mode == "phase" and (self:GetViewState().groupBy or "slot") == "slot") and "" or self:GetRowSlotDisplay(data)
    if mode == "leveling" and data.guide_note then slot = slot .. " · " .. data.guide_note end
    local savedPaint = data.savedPhasePaint
    if mode == "phase" and not layout.acquisition and self.GetSourceNextStep then
        if savedPaint then slot = savedPaint.step or savedPaint.sourceSummary or slot
        else slot = self:GetSourceNextStep(data) or data.source_summary or slot end
    end
    local guideRow = self:IsPublishedGuideRow(data, mode)
    if mode == "phase" and guideRow then
        slot = data.published_pick and data.published_pick.condition or ""
        local variants = BigBiSListData.published_gear.variant_reviews
        local version = variants and variants[tostring(data.item_id)]
        if version and version.level then
            local label = "Level " .. version.level
            if version.faction ~= "Both" then label = label .. " · " .. version.faction end
            slot = slot ~= "" and label .. " · " .. slot or label
        end
    elseif gearView and gearView.today then
        slot = self:GearRowText(gearView, data, nameWidth)
    end
    if data.showIdentity then
        slot = "#" .. data.stat_identity
    elseif data.outfitPosition then
        slot = data.slot .. (data.raidClaim.choice and " · Alternative" or "")
    elseif data.raidClaim and data.raidClaim.build then
        slot = data.raidClaim.condition or data.raidClaim.build
    elseif data.raidGuideText and not data.published_pick then
        local claim=data.raidClaim
        if claim and claim.conditional then
            -- Show the author's qualifier, without claiming the character meets it.
            slot = claim.condition == "BiS Non-Set" and "Outside a tier set" or claim.condition or "Check requirements"
        else
            slot = claim and claim.kind=="ranked" and "" or "Guide reference"
        end
    elseif data.discoveryPending then slot = "Provisional" .. (slot ~= "" and " · " .. slot or "") end
    if data.addonAlternative then slot = slot ~= "" and ("Addon alternative · " .. slot) or "Addon alternative" end
    if data.wishlist_any then slot = slot ~= "" and (slot .. " · Any version") or "Any version" end
    -- The secondary slot line has a reserved budget; item names never overlap it.
    row.nameText.guideBounds = data.guidePreview
    local smallText = measurements and measurements.small
    local nameLines = data.phase=="raid-1" and rowHeight>=36 and 2 or maxLines
    layoutDataRowName(row, iconSize, nameLines, slot ~= "", measurements and measurements.normal)
    row.subText:SetTextColor(widgets:RecommendationColor(gearView, gearView and gearView.swap))
    widgets:SetCellText(row.subText, slot, 1, 12, nameWidth, smallText)
    row.subText:SetShown(slot ~= "")
    local source, location
    if savedPaint then source, location = savedPaint.source, savedPaint.location
    else source, location = self:GetRowAcquisitionDisplay(data) end
    local function bindCell(key, text, color, lineLimit)
        local column = layout[key]
        if not column then return end
        local label = row.cells[key] or widgets:CreateWrappedLabel(row, "", "GameFontNormalSmall")
        label.guideBounds = data.guidePreview
        row.cells[key] = label
        label:Show()
        label:SetJustifyH(column.align or "LEFT")
        if key == "owned" then
            -- UpdateRowOwnership positions this label beside its icon and measures the final width.
            label.maxLines = lineLimit or maxLines
        else
            label:ClearAllPoints()
            label:SetPoint("LEFT", row, "LEFT", column.x, 0)
            label:SetTextColor(unpack(color or {0.78, 0.79, 0.82}))
            -- UpdateRowOwnership writes the personal verdict in this bind.
            if key ~= "personal" then
                widgets:SetCellText(label, text or "", lineLimit or maxLines, 13, column.width, smallText)
            end
        end
        local hover = row.cellHovers[key]
        if not hover then
            hover = CreateFrame("Frame", nil, row); hover:EnableMouse(true)
            hover.tooltipRow = row
            hover:SetScript("OnMouseUp", function(frame, button)
                if not UI:IsCurrentRenderFrame(row) then return end
                local target = ({rank="guide", stat_rank="guide", personal="assessment", value="assessment", expansion="guide", priority="assessment", position="guide",
                    owned="ownership", source="route", acquisition="route", location="route", route="route",
                    readiness="ownership", application="guide"})[frame.cellKey]
                UI:HandleEntityGesture(row.boundData, row.boundMode, button, row, target)
            end)
            hover:SetScript("OnEnter", function() row:SetHovered(true) end)
            hover:SetScript("OnLeave", function() row:SetHovered(false) end)
            widgets:BindTooltip(hover, function(frame, tooltip)
                if frame.cellKey == "source" or frame.cellKey == "location" or frame.cellKey == "acquisition" then
                    if not BigBiSList.isForever then tooltip:AddLine(frame.label.fullText or "", 0.88, 0.88, 0.90, true) end
                    if row.availableAction then
                        tooltip:AddLine(row.availableAction.reason, 0.91, 0.87, 0.76, true)
                        tooltip:AddLine(row.availableAction.source, 0.70, 0.77, 0.84, true)
                    end
                    UI:AddSelectedRouteTooltipLines(tooltip, row.boundData, UI:GetAccessEvaluation(row.boundData))
                elseif frame.cellKey == "rank" then
                    tooltip:AddLine(frame.label.fullText or "", 0.88,0.88,0.90,true)
                    tooltip:AddLine("Guide ratings describe their named tier and setup. Compare slot shows the supporting evidence.", 0.66,0.68,0.72,true)
                elseif frame.cellKey == "stat_rank"
                    and (row.boundData.stat_rank or UI:IsPublishedGuideRow(row.boundData, row.boundMode)) then
                    UI:AddLevelingGearTooltip(tooltip, row.boundData, row.boundMode)
                elseif frame.cellKey == "owned" then
                    tooltip:AddLine(frame.label.fullText or "", 0.88,0.88,0.90,true)
                    tooltip:AddLine(UI:GetBankStatusText(), 0.66,0.68,0.72,true)
                    for _, line in ipairs(row.boundData.ownership_lines or {}) do tooltip:AddLine(line, 0.82,0.84,0.88,true) end
                else
                    tooltip:AddLine(frame.label.fullText or "", 0.88, 0.88, 0.9, true)
                end
            end)
            row.cellHovers[key] = hover
        end
        hover.label = label; hover.cellKey = key
        hover:ClearAllPoints(); hover:SetPoint("TOPLEFT", row, "TOPLEFT", column.x, 0)
        hover:SetSize(column.width, rowHeight); hover:Show()
    end
    if rawget(data, "enhancementPlan") then
        -- These rows are always 52 pixels high, even at compact density.
        bindCell("position", data.positionText, nil, 3)
        bindCell("application", data.applicationText, nil, 3)
        bindCell("readiness", data.nextStep or data.statusText, data.personal and {0.35, 1, 0.55} or nil, 3)
        bindCell("route", data.source_summary, nil, 3)
        return
    end
    if layout.rank then bindCell("rank", self:GetRowRecommendationText(data, mode)) end
    if layout.value then bindCell("value", self:GetRowRecommendationText(data, mode)) end
    if layout.stat_rank then
        local placement = data.stat_rank
        local tier = placement and placement.tier
        if mode == "phase" and data.phase == "raid-1" and data.raidClaim and not data.published_pick then
            local claim = data.raidClaim
            local label = claim.choice and "Alternative" or widgets:GuideGradeLabel(claim.grade)
            if claim.kind=="ranked" and claim.order then label="#"..claim.order.." · "..label end
            local _,r,g,b = widgets:PublishedGuideRank(claim)
            bindCell("stat_rank",label,{r,g,b},2)
        elseif mode == "phase" and guideRow then
            local rank, r, g, b = widgets:PublishedGuideRank(data.published_pick)
            if data.raidClaim and data.raidClaim.order and not data.outfitPosition then rank = "#" .. data.raidClaim.order .. " · " .. rank end
            if data.gearEffectCondition then rank = rank .. "\n" .. data.gearEffectCondition end
            bindCell("stat_rank", rank, {r, g, b}, 2)
        elseif mode == "phase" and data.slotRank and tier then
            local rank = (data.slotRankTie or "") .. "#" .. data.slotRank .. " · " .. data.purposeLabel
            bindCell("stat_rank", (data.guide_bis and "BiS · " or "") .. tier.label .. "\n" .. rank,
                data.guide_bis and widgets.Theme.bisRank or {widgets:GetRankColor(tier.quality)}, 2)
        elseif gearView then
            local strength = gearView.strength or self:GetRowRecommendationText(data, mode) or "Gear comparison unavailable"
            local range = gearView.range ~= strength and gearView.range
            local position = mode == "phase" and placement and placement.rank and ((placement.tied and "Tied #" or "#") .. placement.rank .. " · ") or ""
            strength = position .. strength
            if data.guide_bis then strength = "BiS · " .. strength end
            if range then strength = strength .. "\n" .. range end
            local color = data.guide_bis and widgets.Theme.bisRank or gearView.grade and gearView.grade > 0
                and { widgets:GetRankColor(gearView.grade) } or tier and { widgets:GetRankColor(tier.quality) }
            bindCell("stat_rank", strength, color, 2)
            if row.cells.stat_rank.isTruncated and gearView.compact then
                local compact = position .. gearView.compact
                if data.guide_bis then compact = "BiS · " .. compact end
                if gearView.compactRange and gearView.compactRange ~= gearView.compact then
                    compact = compact .. "\n" .. gearView.compactRange
                end
                bindCell("stat_rank", compact, color, 2)
            end
        else
            local text = placement and BigBiSList.ForeverGearRating:Label(placement, "compact")
            text = text or self:GetRowRecommendationText(data, mode)
            bindCell("stat_rank", data.guide_bis and ("BiS · " .. text) or text,
                data.guide_bis and widgets.Theme.bisRank or tier and { widgets:GetRankColor(tier.quality) })
        end
    end
    if layout.expansion then bindCell("expansion", self:GetWishlistExpansionText(data)) end
    bindCell("source", source, {0.70,0.77,0.84})
    bindCell("location", location, {0.65,0.67,0.72})
    local nextStep, where
    if layout.acquisition and BigBiSList.isForever and self.GetSourceNextStep then
        if savedPaint then nextStep, where = savedPaint.step, savedPaint.where
        else nextStep, where = self:GetSourceNextStep(data) end
    end
    local availableAction = row.availableAction
    if availableAction and (availableAction.priority == 1 or not nextStep) then
        nextStep, where = availableAction.reason, availableAction.source
    end
    local path=data.phase=="raid-1" and data.raidRoute
    if path and path.price then
        -- Display the current assertion even when its seller is only
        -- historical. Never borrow a seller from a different option.
        local seller=path.reportedSeller and (path.reportedSeller.." (reported)")
            or path.verified and path.encounter or "Seller unconfirmed"
        local price=path.price
        if #price>32 then price=price:gsub(" %+ ","\n")
        else price=seller.."\n"..price end
        bindCell("acquisition",price,path.verified and {0.91,0.87,0.76} or {1,.75,.39},2)
    elseif path and path.standing and path.reputation then
        bindCell("acquisition",path.encounter.."\n"..path.reputation.." · "..path.standing,{0.91,0.87,0.76},2)
    elseif nextStep then
        local who, cost=nextStep:match("^Buy from (.-) · (.+)$")
        if data.phase=="raid-1" and who and cost then
            local locationText = where and where~="" and (who.." · "..where)
            nextStep=(locationText and #locationText<=32 and locationText or who).."\n"..cost
        elseif where and where ~= "" and where~=data.name and where~=nextStep then
            nextStep = nextStep .. "\n" .. where
        end
        bindCell("acquisition", nextStep, {0.91,0.87,0.76}, 2)
    elseif data.phase=="raid-1" and source:find("Conflicting token or direct drop",1,true) then
        bindCell("acquisition","Drop or token disputed",{1,.75,.39},2)
    elseif data.phase=="raid-1" then
        source=source:gsub("^Conflicting encounter · Check source$", "Encounter disputed")
        local route=source
        if data.discoveryPending and source=="Unconfirmed" and (location=="" or location==source) then
            route="Source unconfirmed"
        elseif location~="" and source~=location then
            route=source.."\n"..location
            if data.discoveryPending and not source:find("disputed") then
                route=source.."\nUnconfirmed · "..location
            end
        elseif data.discoveryPending then route=source .. "\nSource unconfirmed" end
        bindCell("acquisition",route,data.discoveryPending and {1,.75,.39} or {0.84,0.86,0.9},2)
    elseif gearView and gearView.acquisition then
        bindCell("acquisition", source .. "\n" .. gearView.acquisition, {0.70,0.77,0.84}, 2)
    else
        bindCell("acquisition", source .. (location ~= "" and ((maxLines == 1 and " · " or "\n") .. location) or ""), {0.70,0.77,0.84})
    end
    if layout.personal then bindCell("personal", "", nil, 2) end
    bindCell("owned")
    self:UpdateRowOwnership(row, data, nil, smallText)
    if not readOnly and not preparedOnly and mode ~= "phase" and deferPersonal then
        local token, model = row.bindToken, self.renderModel
        local rating = BigBiSList.ForeverGearRating
        local function current()
            return row.bindToken == token and self.renderModel == model and self:IsCurrentRenderFrame(row)
                and self.frame and self.frame:IsShown() and row:IsShown()
        end
        rating:QueueWork(0, function() return self:GetLevelingGearView(data, mode) end, current, function(view)
            if not view or not current() then return end
            if self.workspacePlan and self:IsWindowRequested() and view.swap then
                self:QueueGearAdvisory(data, mode, view.swap, true, current, nil, view)
            end
            if not view.today then return end
            row.gearAdvice = view
            local text = self:GearRowText(view, data, nameWidth)
            row.subText:SetTextColor(widgets:RecommendationColor(view, view.swap))
            widgets:SetCellText(row.subText, text, 1, 12, nameWidth)
            row.subText:Show()
        end)
    end
    row.guideIdentityOnly = nil
end

function UI:CreateVirtualSectionHeader(parent, yOffset, text, header, entry)
    local widgets = BigBiSList.Widgets
    if not header then
        header = CreateFrame("Button", nil, parent)
        header:SetHeight(28)
        header.chevron = header:CreateTexture(nil, "ARTWORK")
        header.chevron:SetSize(12, 12); header.chevron:SetPoint("LEFT", header, "LEFT", 8, 0)
        header.label = widgets:CreateLabel(header, "", "GameFontNormalSmall")
        header.label:SetPoint("LEFT", header, "LEFT", 28, 0)
        header.label:SetPoint("RIGHT", header, "RIGHT", -8, 0)
        local function toggleGroup(button)
            if not button.disclosable or not UI:IsCurrentRenderFrame(button) or UI.renderModel.viewKey ~= UI:GetViewKey() then return end
            local state = UI:GetViewState()
            state.collapsedGroups = copyStateValues(state.collapsedGroups)
            state.collapsedGroups[button.sectionKey] = not button.__bigBisBoundRenderEntry.collapsed
            local top = UI.contentScroll:GetVerticalScroll()
            UI:RefreshListSections()
            UI.contentScroll:SetVerticalScroll(top)
        end
        header:SetScript("OnClick", toggleGroup)
        header.highlight = header:CreateTexture(nil, "BACKGROUND")
        header.highlight:SetAllPoints()
        header.highlight:SetColorTexture(1,.82,.28,.09)
        header.highlight:Hide()
        header:SetScript("OnEnter", function(button)
            if button.disclosable then button.highlight:Show() end
        end)
        header:SetScript("OnLeave", function(button) button.highlight:Hide() end)
        header.compareButton = widgets:CreateTextButton(header, "Compare slot", 98, 28, function(button)
            local owner = button:GetParent()
            if UI:IsCurrentRenderFrame(owner) and owner.compareSlot and UI.OpenSlotComparison then
                UI:OpenSlotComparison({ slot = owner.compareSlot }, owner.__bigBisBoundRenderEntry.compareMode or "phase")
            end
        end, true)
        header.compareButton:SetPoint("RIGHT", header, "RIGHT", -4, 0)
        header.__bigBisManaged = true
        self:CountPerformance("widgetsCreated")
    end
    header:SetParent(parent); header:Show(); header:ClearAllPoints()
    header:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, yOffset)
    header:SetPoint("RIGHT", parent, "RIGHT", -4, 0)
    header.sectionKey = entry and entry.sectionKey or text
    header.compareSlot = entry and entry.compareSlot
    header.disclosable = entry and entry.disclosable
    header.highlight:Hide()
    header.chevron:SetShown(not not header.disclosable)
    header:SetEnabled(not not header.disclosable)
    -- The disclosure chevron already describes this action. A tooltip on
    -- this full-width button obscures the adjacent gear and Details panes.
    widgets:HideTooltipFor(header)
    header.compareButton:SetShown(header.compareSlot ~= nil and self.OpenSlotComparison ~= nil)
    header.label:ClearAllPoints()
    header.label:SetPoint("LEFT", header, "LEFT", 28, 0)
    local raid=entry and entry.compareSlot and self:IsRaidTier()
    if BigBiSList.isForever then
        widgets:BindTooltip(header.compareButton,header.compareSlot and
            ("Compare "..header.compareSlot.." choices side by side. Choose the item to compare against."))
    end
    local controlsWidth = header.compareSlot and 110 or 8
    local sourceSlot = entry and entry.alternativeSlot
    if sourceSlot and not header.alternativeButton then
        header.alternativeButton = widgets:CreateTextButton(header, "Addon picks", 104, 26, function(button)
            local owner = button:GetParent()
            if UI:IsCurrentRenderFrame(owner) then
                UI:ChooseRecommendationSource(nil, owner.__bigBisBoundRenderEntry.alternativeSlot)
            end
        end, true)
        header.alternativeButton:SetPoint("RIGHT", header.compareButton, "LEFT", -4, 0)
    end
    if header.alternativeButton then
        header.alternativeButton:SetShown(sourceSlot ~= nil)
        if sourceSlot then
            header.alternativeButton.label:SetText(raid and (entry.alternativesShown and "Hide alternatives" or "Alternatives")
                or entry.alternativesShown and "Hide picks" or "Addon picks")
            header.alternativeButton:SetWidth(raid and (entry.alternativesShown and 124 or 94) or 104)
            widgets:BindTooltip(header.alternativeButton,raid and ((entry.alternativesShown and "Hide" or "Show")
                .." addon alternatives for "..sourceSlot) or nil)
            controlsWidth = controlsWidth + header.alternativeButton:GetWidth() + 4
        end
    end
    local ties = entry and entry.tieCount
    if ties and not header.tieButton then
        header.tieButton = widgets:CreateTextButton(header, "", 92, 26, function(button)
            local owner = button:GetParent()
            if UI:IsCurrentRenderFrame(owner) then UI:ToggleTopThreeTies(owner.__bigBisBoundRenderEntry.tieSlot) end
        end)
    end
    if header.tieButton then
        header.tieButton:SetShown(ties ~= nil)
        if ties then
            header.tieButton:ClearAllPoints()
            header.tieButton:SetPoint("RIGHT", header, "RIGHT", -controlsWidth, 0)
            header.tieButton.label:SetText(entry.tiesExpanded and ("Hide " .. ties .. " tied") or ("+" .. ties .. " tied"))
            controlsWidth = controlsWidth + 96
        end
    end
    header.label:SetPoint("RIGHT", header, "RIGHT", -controlsWidth, 0)
    header.__bigBisListRenderKind = "section"
    header.label:SetText(text .. "  (" .. tostring(entry and entry.count or 0) .. ")")
    widgets:SetIcon(header.chevron, entry and entry.collapsed and "chevronRight" or "chevronDown")
    return header, 28
end

function UI:GetRenderPool(kind)
    self.renderPools = self.renderPools or {}
    self.renderPools[kind] = self.renderPools[kind] or {}
    return self.renderPools[kind]
end

function UI:RunRenderTransaction(callback, deferUpdate)
    self.renderTransactionDepth = (self.renderTransactionDepth or 0) + 1
    local ok, result = xpcall(callback, function(message) return tostring(message) end)
    self.renderTransactionDepth = self.renderTransactionDepth - 1
    if not ok then
        self.virtualListUpdatePending = nil
        self.virtualListForcePending = nil
        error(result, 0)
    end
    if not deferUpdate and self.renderTransactionDepth == 0 and self.virtualListUpdatePending then
        -- Native scroll callbacks can run while a frame is being hidden or anchored.
        -- Drain once against the completed model, never against partially bound rows.
        local force = self.virtualListForcePending
        self.virtualListUpdatePending = nil
        self.virtualListForcePending = nil
        self:UpdateVirtualList(force)
    end
    return result
end

function UI:PoolRenderFrame(kind, frame)
    self.renderPoolMembership = self.renderPoolMembership or {}
    if self.renderPoolMembership[frame] then return end
    BigBiSList.Widgets:HideTooltipFor(frame)
    if frame.iconButton then detachItemPresentation(frame.iconButton) end
    frame.__bigBisBoundRenderModel = nil
    frame.__bigBisBoundRenderEntry = nil
    frame.__bigBisBoundRenderSerial = nil
    frame.__bigBisListRenderKind = kind
    self.renderPoolMembership[frame] = kind
    table.insert(self:GetRenderPool(kind), frame)
end

function UI:AcquireRenderFrame(kind)
    local pool = self:GetRenderPool(kind)
    local frame = table.remove(pool)
    while frame and self.renderActiveMembership and self.renderActiveMembership[frame] do
        frame = table.remove(pool)
    end
    if frame and self.renderPoolMembership then self.renderPoolMembership[frame] = nil end
    return frame
end

function UI:TrackRenderFrame(kind, frame)
    if not frame then
        return
    end
    self.activeRenderFrames = self.activeRenderFrames or {}
    self.renderActiveMembership = self.renderActiveMembership or {}
    if self.renderActiveMembership[frame] then return end
    self.renderActiveMembership[frame] = true
    frame.__bigBisListRenderKind = kind
    frame.__bigBisBoundRenderModel = nil
    frame.__bigBisBoundRenderEntry = nil
    frame.__bigBisBoundRenderSerial = nil
    table.insert(self.activeRenderFrames, frame)
end

function UI:IsCurrentRenderFrame(frame, retainedThroughSettings)
    local model = self.renderModel
    return model and self.renderActiveMembership and self.renderActiveMembership[frame]
        and frame.__bigBisBoundRenderModel == model
        and frame.__bigBisBoundRenderSerial == self.renderModelSerial
        and (retainedThroughSettings and self.settingsSelection or not model.contextKey
            or model.packed and self:GetViewKey() == "gearGuide" or model.contextKey == self:GetNavigationContextKey())
end

function UI:ReleaseRenderFrames()
    if self.CancelGuideStage then self:CancelGuideStage() end
    self.guideDisplay = nil
    self:RunRenderTransaction(function()
        local releasing = self.activeRenderFrames or {}
        self.activeRenderFrames = {}
        self.renderActiveMembership = {}
        self.renderRangeKey = nil
        for _, frame in ipairs(releasing) do
            frame.__bigBisBoundRenderModel = nil
            frame.__bigBisBoundRenderEntry = nil
            frame.__bigBisBoundRenderSerial = nil
            frame:Hide()
            frame:ClearAllPoints()
            self:PoolRenderFrame(frame.__bigBisListRenderKind or "row", frame)
        end
    end, true)
end

selectedFacetKeys = function(values, labels)
    local result = {}
    for value, selected in pairs(values or {}) do
        if selected then
            table.insert(result, value)
        end
    end
    table.sort(result, function(a, b)
        local aLabel = labels and labels[a] or a
        local bLabel = labels and labels[b] or b
        if aLabel ~= bLabel then
            return aLabel < bLabel
        end
        return tostring(a) < tostring(b)
    end)
    return result
end

local function estimatedChipWidth(label)
    return clamp((string.len(tostring(label or "")) * 6) + 24, 72, 178)
end

function UI:AddFacetChips(chips, tableKey, scalarKey, prefix, labels, strictLabels)
    for _, value in ipairs(selectedFacetKeys(self:GetFilters()[tableKey], labels)) do
        if strictLabels and not labels[value] then
            -- Skip rank selections that are not meaningful in this mode.
        else
            local label = labels[value] or value
            table.insert(chips, {
                label = prefix .. ": " .. label,
                clear = function()
                    self:ClearFacetValue(tableKey, value, scalarKey)
                end,
            })
        end
    end
end

function UI:GetSlotFilterLabels()
    local labels = {}
    for _, slotFilter in ipairs(BigBiSList:GetDisplaySlotFilters()) do
        labels[slotFilter.key] = slotFilter.label
    end
    return labels
end

function UI:GetActiveFilterChips()
    local filters = self:GetFilters()
    local chips = {}

    if filters.search and filters.search ~= "" then
        table.insert(chips, {
            label = "Search: " .. (filters.search:match("|h%[(.-)%]|h") or filters.search),
            clear = function() self:SetFilter("search", "") end,
        })
    end

    local tabName = normalizeTabName((self:GetSelection() or {}).tab)
    local supportsItems = tabName == "Upgrades" or tabName == "By Slot" or tabName == "Wishlist"
    local supportsOwned = supportsItems or tabName == "Gear Guide"
    local supportsAcquisition = self:ViewSupportsFilters(tabName)
    if supportsOwned and filters.hideWorseThanOwned then
        chips[#chips + 1] = {label = "Hide worse than owned", clear = function() self:SetFilter("hideWorseThanOwned", false) end}
    end

    if supportsOwned and filters.ownedState and filters.ownedState ~= "all" then
        table.insert(chips, { label = "Owned: " .. ownedFilterLabel(filters.ownedState), clear = function() self:SetFilter("ownedState", "all") end })
    end
    if self.OffersTopThree and self:TopThreeActive(filters) then
        chips[#chips+1] = {label="Top 3", clear=function() self:SetViewStateValue(nil, "topThree", false) end}
    end
    if self:IsPreparedBisList() then
        local selected = self:GetBrowsePurposes(self:GetSelection())
        if next(selected) then
            for _, choice in ipairs(self:GetPurposeMenuItems(self:GetSelection())) do
                local id = choice.value
                if selected[id] then
                    chips[#chips+1] = {label=choice.text, clear=function() self:SetBrowsePurpose(id) end}
                end
            end
        end
    end
    if tabName == "By Slot" and self:IsRaidTier() and self:GetViewState(tabName).newOnly then
        chips[#chips+1] = {label="New this tier", clear=function() self:SetViewStateValue(nil, "newOnly", false) end}
    end
    if (tabName == "By Slot" and self:IsRaidTier() or self:HasAvailableNowFilter(tabName) and (filters.search or "") == "")
        and self:GetViewState(tabName).availableNow then
        chips[#chips + 1] = {label = "Available now", clear = function() self:ToggleUpgradesView() end}
    end
    if tabName == "Upgrades" and filters.upgradeMode and filters.upgradeMode ~= "actual" and filters.upgradeMode ~= "candidates" then
        table.insert(chips, { label = "Targets: " .. upgradeModeLabel(filters.upgradeMode), clear = function() self:SetFilter("upgradeMode", "candidates") end })
    end
    if (tabName == "Upgrades" or tabName == "By Slot") and filters.includeEarlier ~= (tabName == "Upgrades") then
        table.insert(chips, { label = filters.includeEarlier and "Include earlier recommendations" or "Selected tier recommendations", clear = function() self:SetFilter("includeEarlier", tabName == "Upgrades") end })
    end
    if (supportsItems or tabName == "Gear Guide") and filters.boe and filters.boe ~= "all" then
        table.insert(chips, { label = "BoE: " .. boeFilterLabel(filters.boe), clear = function() self:SetFilter("boe", "all") end })
    end
    if tabName == "Upgrades" and filters.longevity and filters.longevity ~= "all" then
        table.insert(chips, { label = "Usefulness: " .. longevityFilterLabel(filters.longevity), clear = function() self:SetFilter("longevity", "all") end })
    end
    if (supportsItems or tabName == "Gear Guide") and filters.binding and filters.binding ~= "all" then
        table.insert(chips, { label = "Binding: " .. tostring(filters.binding), clear = function() self:SetFilter("binding", "all") end })
    end

    if supportsItems then
        self:AddFacetChips(chips, "rankGroups", "rankGroup", "Rank", RANK_FILTER_LABELS)
        self:AddFacetChips(chips, "slots", nil, "Slot", self:GetSlotFilterLabels())
        if BigBiSList.isForever and tabName == "By Slot" and filters.situation and filters.situation ~= "all" then
            local _, labels = self:GetSituationChoices()
            if labels[filters.situation] then
                chips[#chips + 1] = {label = labels[filters.situation], clear = function() self:SetFilter("situation", "all") end}
            end
        end
    elseif tabName == "Gear Guide" then
        local category = self:GetViewState("Gear Guide").recommendationCategory or "all"
        if category ~= "all" then
            table.insert(chips, {
                label = "Category: " .. (LEVELING_RANK_FILTER_LABELS[category] or category),
                clear = function() self:SetViewStateValue("Gear Guide", "recommendationCategory", "all") end,
            })
        end
        self:AddFacetChips(chips, "slots", nil, "Slot", self:GetSlotFilterLabels())
    elseif tabName == "Enhance" then
        local state = self:GetViewState("Enhance")
        if not BigBiSList.isForever and state.type and state.type ~= "all" then
            table.insert(chips, { label = "Type: " .. tostring(state.type), clear = function() self:SetViewStateValue("Enhance", "type", "all") end })
        end
        if state.build and state.build ~= "all" then
            chips[#chips+1] = {label=state.build, clear=function() self:SetViewStateValue("Enhance","build","all") end}
        end
        if state.appliedState and state.appliedState ~= "all" then
            table.insert(chips, { label = self.enhancementLabels[state.appliedState] or tostring(state.appliedState), clear = function() self:SetViewStateValue("Enhance", "appliedState", "all") end })
        end
    end
    if tabName == "Wishlist" then
        local relevance = self:GetViewState("Wishlist").relevance or "all"
        if relevance ~= "all" then
            table.insert(chips, { label = relevance == "class" and ("Any " .. self:GetSelection().class .. " spec") or self:GetSelection().spec, clear = function() self:SetViewStateValue("Wishlist", "relevance", "all") end })
        end
    end
    if supportsAcquisition then
        self:AddFacetChips(chips, "sourceTypes", "sourceType", "Source", BigBiSList:GetSourceTypeLabels())
        if tableHasAnyEnabled(filters.costs) then
            self:AddFacetChips(chips, "costs", "cost", "Cost", self:GetRememberedCostLabels(filters.costs))
        end
        if tableHasAnyEnabled(filters.vendors) then
            self:AddFacetChips(chips, "vendors", "vendor", "Vendor", self:GetRememberedVendorLabels(filters.vendors))
        end
        self:AddFacetChips(chips, "zones", "zone", "Zone", {})
        self:AddFacetChips(chips, "reputations", "reputation", "Reputation", {})
    end

    return chips
end

function UI:GetActiveFilterChipLayout(parent, chips)
    local layout = { height = 0, rows = 0, positions = {}, hidden = 0 }
    if #(chips or {}) == 0 then return layout end
    local width = contentWidth(parent, self.contentScroll and self.contentScroll:GetWidth() or 560)
    local x, limit = 4, math.max(80, width - 190)
    for index, chip in ipairs(chips) do
        local chipWidth = estimatedChipWidth(chip.label) + 28
        if x + chipWidth <= limit then
            layout.positions[index] = { x = x, y = 0, width = chipWidth, row = 1 }
            x = x + chipWidth + 6
        else layout.hidden = layout.hidden + 1 end
    end
    layout.rows = 1; layout.height = 28; layout.overflowX = x
    return layout
end

function UI:NewListRenderModel()
    return {
        entries = {},
        cursor = 2,
        rowCount = 0,
    }
end

function UI:AddListRenderEntry(model, entry)
    entry.top = model.cursor
    entry.height = entry.height or 1
    entry.bottom = entry.top + entry.height
    table.insert(model.entries, entry)
    model.cursor = entry.bottom
end

function UI:AddListSection(model, title, mode, defaultCollapsed, savedTitle, parent)
    model.columnMode = model.columnMode or mode
    local key = (mode or "list") .. ":" .. (savedTitle or title)
    local entry = { kind = "section", title = title, sectionKey = key, count = 0, height = 28,
        defaultCollapsed = defaultCollapsed, parentSection = parent and parent.sectionKey }
    model.hasSections = true
    model.activeSection = entry
    self:AddListRenderEntry(model, entry)
    return entry
end

function UI:AddListRow(model, data, mode, rowHeight, availableAction)
    rowHeight = rowHeight or self:GetDensityMetrics()
    model.rowCount = (model.rowCount or 0) + 1
    if model.activeSection then
        model.activeSection.count = model.activeSection.count + 1
    end
    model.columnMode = model.columnMode or mode
    self:AddListRenderEntry(model, {
        kind = "row", data = data, mode = mode, height = rowHeight,
        rowHeight = rowHeight, sectionKey = model.activeSection and model.activeSection.sectionKey, availableAction = availableAction,
    })
end

function UI:AddListSpan(model, span, count)
    if count == 0 then return end
    model.rowCount = model.rowCount + count
    if model.activeSection then
        model.activeSection.count = model.activeSection.count + count
    end
    local height = self:GetDensityMetrics()
    span.kind, span.count, span.rowHeight, span.height = "span", count, height, count * height
    span.sectionKey = model.activeSection and model.activeSection.sectionKey
    model.columnMode = model.columnMode or "leveling"
    self:AddListRenderEntry(model, span)
end

function UI:ProjectListSections(model)
    local source = model.sourceModel or model
    if not source.hasSections then return source end
    local groups = self:GetViewState().collapsedGroups
    self.sectionProjections = self.sectionProjections or setmetatable({}, {__mode = "kv"})
    local previous = self.sectionProjections[source]
    if previous and previous.sectionState == groups then return previous end
    local display = {}
    for key, value in pairs(source) do display[key] = value end
    display.sourceModel, display.sectionState = source, groups
    display.entries, display.cursor = {}, 2
    display.hiddenSections, display.visibleSections, display.visibleSpans = {}, {}, {}
    local info = {total=0, closed=0, visible=0, entries={}}
    display.disclosures = info
    for i,entry in ipairs(source.entries) do
        if entry.kind == "section" then
            local child = source.entries[i+1]
            entry.disclosable = child and (child.sectionKey == entry.sectionKey or child.parentSection == entry.sectionKey)
            if entry.disclosable then
                info.entries[entry.sectionKey] = entry
                info.total = info.total + 1
                local closed = groups and groups[entry.sectionKey]
                if closed == nil then closed = entry.defaultCollapsed end
                if closed then info.closed = info.closed + 1 end
            end
        end
    end
    for _, entry in ipairs(source.entries) do
        local header = entry.kind == "section"
        local key = entry.sectionKey
        local hidden = display.hiddenSections[header and entry.parentSection or not header and key or nil]
        if header and hidden then display.hiddenSections[key] = hidden end
        if not hidden then
            if entry.kind == "row" then info.visible = info.visible + 1
            elseif entry.kind == "span" then info.visible = info.visible + entry.count end
            local collapsed = header and groups and groups[key]
            if header and (not groups or groups[key] == nil) then collapsed = entry.defaultCollapsed end
            local visible = entry
            if display.cursor ~= entry.top or header then
                visible = {}
                for name, value in pairs(entry) do visible[name] = value end
                if header then visible.collapsed = collapsed == true end
            end
            if visible == entry then
                display.entries[#display.entries + 1], display.cursor = visible, visible.bottom
            else self:AddListRenderEntry(display, visible) end
            if header then
                display.visibleSections[key] = visible
                if collapsed then display.hiddenSections[key] = key end
            elseif visible.kind == "span" then display.visibleSpans[visible.key] = visible end
        end
    end
    self.sectionProjections[source] = display
    return display
end

function UI:RefreshListSections()
    local active = self.renderModel
    if not active or not active.hasSections then return end
    local model = self:ProjectListSections(active)
    if model == active then return end
    local navigation = self:CaptureNavigationState()
    self:RunRenderTransaction(function()
        self.renderModel, model.contextKey, model.viewKey = model, active.contextKey, active.viewKey
        self.renderModelSerial = (self.renderModelSerial or 0) + 1
        if self.guideDisplay and self.guideDisplay.model == active then
            self.guideDisplay.model = model
            self.guideDisplay.buffered = nil
        end
        self:SetContentHeight(-(model.cursor + 30))
        self:ApplyNavigationState(model, navigation)
    end, true)
    self:UpdateVirtualList(true, true)
    self:UpdateDisclosureControls()
end

function UI:VisitListEntries(model, low, high, visit, lazy)
    local entries = model and model.entries or {}
    local first, last = 1, #entries + 1
    while first < last do
        local middle = math.floor((first + last) / 2)
        if entries[middle].bottom < low then first = middle + 1 else last = middle end
    end
    for index = first, #entries do
        local entry = entries[index]
        if entry.top > high then return end
        if entry.kind == "span" then
            local height = entry.rowHeight
            local start = math.max(1, math.floor((low - entry.top) / height) + 1)
            local stop = math.min(entry.count, math.floor((high - entry.top) / height) + 1)
            for position = start, stop do
                local data = not lazy and entry.get(position)
                local top = entry.top + (position - 1) * height
                if (lazy or data) and visit({kind = "row", data = data, mode = "leveling", top = top, bottom = top + height,
                    rowHeight = height, height = height, sectionKey = entry.sectionKey,
                    span = entry, spanIndex = position}) == false then return end
            end
        elseif entry.kind ~= "gap" and visit(entry) == false then return end
    end
end

function UI:AddGuideEquippedRows(model, slot, target)
    local owned = target and target.owned or self.currentOwned
    if self:GetFocusedBrowseSlot(target) or not owned then return end
    local selection = target and target.selection or self:GetSelection()
    local equipped = BigBiSList:GetEquipmentComparisonContexts(selection.class, selection.spec,
        target and target.phase or self:GetEffectivePhaseKey(), owned, slot)
    for _, data in ipairs(equipped) do
        if data.item_id then
            self:AddListRenderEntry(model, { kind = "item-action", item = data, title = data.name,
                sectionKey = model.activeSection and model.activeSection.sectionKey,
                detail = "Equipped · " .. data.slot, height = 36, equippedComparison = true,
                activate = function() self:OpenSlotComparison(data, "gear", true) end })
        end
    end
end

function UI:RestorePreparedListActions(model)
    for _, entry in ipairs(model.entries) do
        if entry.equippedComparison then
            entry.activate = function() self:OpenSlotComparison(entry.item, "gear", true) end
        end
    end
end

function UI:AddGearGuideRows(model, rows, scope)
    if rows[1] and rows[1].guide_order then
        for _, row in ipairs(rows) do self:AddListRow(model, row, "leveling") end
        return
    end
    local parent = model.activeSection
    local filters = self.currentFilterPayload or self:GetFilters()
    local alternates = {}
    for _, row in ipairs(rows) do
        if row.guide_alternate then alternates[#alternates + 1] = row end
    end
    if #alternates == 0 or #alternates == #rows or (filters.search or "") ~= "" then
        for _, row in ipairs(rows) do self:AddListRow(model, row, "leveling") end
        return
    end
    for _, row in ipairs(rows) do
        if not row.guide_alternate then self:AddListRow(model, row, "leveling") end
    end
    if parent then parent.count = parent.count + #alternates end
    self:AddListSection(model, "More options", "leveling", true, "more:" .. scope, parent)
    for _, row in ipairs(alternates) do self:AddListRow(model, row, "leveling") end
    model.activeSection = parent
end

function UI:RenderGroupedRows(rows, mode, groupBy, defaultTitle, notes)
    self:RenderListModel(self:BuildGroupedModel(rows, mode, groupBy, defaultTitle, notes))
end

function UI:BuildGroupedModel(rows, mode, groupBy, defaultTitle, notes, target, previewCheckpoint, visitedSlots)
    local filter = target and target.filters or self.currentFilterPayload
    local guideBacked = BigBiSList.isForever and mode == "phase" and filter and filter.shortlist
        and BigBiSListData.published_gear ~= nil
    if guideBacked and not (target and target.displayOnly) then groupBy = "slot" end
    local checkpoint = previewCheckpoint or BigBiSList.ForeverGearRating and BigBiSList.ForeverGearRating:GetWorkCheckpoint()
    local model = self:NewListRenderModel()
    local guide = BigBiSList.isForever and mode == "leveling"
    local state = target and target.state or self:GetViewState()
    local opportunities = target and target.opportunities
    local actions = target and target.availableActions
    if state.sort == "best_upgrade" and not previewCheckpoint and not (target and target.displayOnly) then
        local level = target and target.level or self:IsLevelingMode() and BigBiSList:GetSelectedLevelingLevel() or 60
        opportunities = self:RequestGearOpportunities(rows, target and target.selection or self:GetSelection(),
            level, mode, nil, checkpoint, target)
    end
    if guide then
        self:AddListRenderEntry(model, { kind = "note", text = defaultTitle, height = 22 })
        self:AddWithinReach(model, rows, "guide")
    end
    for _, text in ipairs(notes or {}) do
        local width = math.max(200, ((self.contentChild and self.contentChild:GetWidth()) or 640) - 24)
        local height = 12 + 14 * math.ceil(#text / math.max(1, math.floor(width / 7)))
        self:AddListRenderEntry(model, { kind = "note", text = text, height = math.max(28, height) })
    end
    if groupBy == "catalog" then
        local groups = {{}, {}, {}}
        for _, row in ipairs(rows) do
            if checkpoint then checkpoint() end
            local group = groups[row.discoveryPending and 3 or row.published_pick and 1 or 2]
            group[#group+1] = row
        end
        for index, title in ipairs({"Guide recommendations", "Other equipment", "Provisional discoveries"}) do
            if #groups[index] > 0 then
                local section = self:AddListSection(model, title, mode, false, "catalog/"..index)
                local slot = groups[index][1].slot
                for _, row in ipairs(groups[index]) do
                    if row.slot ~= slot then slot = nil; break end
                end
                if slot then section.compareSlot, section.openComparison = slot, true end
                for _, row in ipairs(self:SortDisplayRows(groups[index], mode, target, opportunities)) do
                    if checkpoint then checkpoint() end
                    self:AddListRow(model, row, mode, target.density)
                end
                self:AddListGap(model)
            end
        end
    elseif groupBy == "none" then
        local sorted = self:SortDisplayRows(rows, mode, target, opportunities)
        if guide then self:AddGearGuideRows(model, sorted, "all")
        else
            for _, row in ipairs(sorted) do
                if checkpoint then checkpoint() end
                self:AddListRow(model, row, mode, target and target.density,
                    actions and actions[row.stat_identity or row.variant_id or tostring(row.item_id)])
            end
        end
    else
        local groups, order = {}, {}
        for _, row in ipairs(rows) do
            if checkpoint then checkpoint() end
            local title = defaultTitle
            if groupBy == "activity" or groupBy == "source" then
                if mode == "phase" and BigBiSList.isForever then
                    BigBiSList.ForeverGearRating:HydrateSavedRow(row, checkpoint)
                end
                title = BigBiSList:GetActivityGroup(row)
            elseif groupBy == "slot" then title = self:GetRowSlotDisplay(row)
            elseif groupBy == "priority" then
                for _, tier in ipairs(PLANNER_TIER_SECTIONS) do
                    if tier.key == (row.recommendation_tier or "only_if_easy") then title = tier.title; break end
                end
            end
            title = title or defaultTitle or "Items"
            if not groups[title] then groups[title] = {}; order[#order+1] = title end
            groups[title][#groups[title]+1] = row
        end
        local filters = target and target.filters or self.currentFilterPayload or self:GetFilters()
        local shortlist = BigBiSList.isForever and mode == "phase" and groupBy == "slot" and filters.shortlist
        if shortlist and (trim(filters.search) == "" or #rows == 0 and next(filters.slots or {})) then
            -- Keep Compare for each selected legal slot, including a slot
            -- whose shortlist has no matches for the active search.
            local selection = target and target.selection or self:GetSelection()
            local guideContext = BigBiSList.ForeverGearRating:GetGuideContext(selection.class, selection.spec, "PR", 60,
                filters.race, filters.faction)
            local slots = {}
            for _, slot in ipairs(guideContext and guideContext.policy.slots or {}) do slots[slot] = true end
            local ordered, included = {}, {}
            for _, slot in ipairs(BigBiSList.slotOrder) do
                local selected = not next(filters.slots or {}) or filters.slots[slot]
                if not selected then
                    for _, group in ipairs(BigBiSList:GetDisplaySlotFilters()) do
                        if filters.slots[group.key] then
                            for _, member in ipairs(group.slots) do if member == slot then selected = true; break end end
                        end
                    end
                end
                if selected and (not visitedSlots or visitedSlots[slot]) and (groups[slot] or slots[slot]) then
                    ordered[#ordered+1], included[slot] = slot, true
                end
            end
            for _, slot in ipairs(order) do if not included[slot] then ordered[#ordered+1] = slot end end
            order = ordered
        end
        if groupBy == "activity" or groupBy == "source" then table.sort(order) end
        for _, title in ipairs(order) do
            if checkpoint then checkpoint() end
            local displayed = groupBy == "priority" and BigBiSList.isForever and FOREVER_PLANNER_SECTION_TITLES[title] or title
            local heading = groupBy == "slot" and target and target.slotHeadings and target.slotHeadings[title]
            local section = self:AddListSection(model, heading and heading.tied and heading.title or displayed, mode, nil, title)
            if heading then section.displayTitle = heading.title end
            if heading then section.tieSlot, section.tieCount, section.tiesExpanded = title, heading.tied, heading.expanded end
            if shortlist and filters.guideOnly and trim(filters.search) == "" then
                section.alternativeSlot = title
                section.alternativesShown = filters.alternativeSlots and filters.alternativeSlots[title]
                if not groups[title] or #groups[title] == 0 then
                    self:AddListRenderEntry(model, {kind="note", text="No guide picks match this slot.", height=24})
                end
            end
            if groupBy == "slot" and mode ~= "leveling" then
                groups[title] = groups[title] or {}
                model.activeSection.compareSlot = groups[title][1] and groups[title][1].slot or title
                model.activeSection.openComparison = shortlist
            end
            if BigBiSList.isForever and groupBy == "slot" and mode == "leveling" then
                self:AddGuideEquippedRows(model, groups[title][1].slot, target)
            end
            local reviewedSlotOrder = guideBacked and not (target and target.displayOnly) or BigBiSList.isForever and groupBy == "slot" and mode == "phase"
                and (state.sort == "rank" or state.sort == "stat_rank") and state.sortDirection ~= "desc"
            local sorted = reviewedSlotOrder and groups[title] or self:SortDisplayRows(groups[title], mode, target, opportunities)
            if guide then self:AddGearGuideRows(model, sorted, "slot:" .. title)
            else
                for _, row in ipairs(sorted) do
                    if checkpoint then checkpoint() end
                    self:AddListRow(model, row, mode, target and target.density,
                        actions and actions[row.stat_identity or row.variant_id or tostring(row.item_id)])
                end
            end
            self:AddListGap(model)
        end
    end
    return model
end

function UI:AddListGap(model, height)
    self:AddListRenderEntry(model, {
        kind = "gap",
        height = height or LIST_SECTION_GAP,
    })
end

function UI:CreateActiveFilterBar(parent, chips, layout, frame)
    local widgets = BigBiSList.Widgets
    if not frame then
        frame = CreateFrame("Frame", nil, parent); frame.chipButtons = {}
        frame.clearButton = widgets:CreateTextButton(frame, "Clear all", 76, 28, function() UI:ClearFilters() end)
        frame.clearButton:SetPoint("RIGHT", frame, "RIGHT", -4, 0)
        frame.overflow = widgets:CreateTextButton(frame, "", 104, 28, function() UI:SetFilterDrawerOpen(true) end)
        widgets:BindTooltip(frame.overflow, function(_, tooltip)
            for _, chip in ipairs(UI:GetActiveFilterChips()) do tooltip:AddLine(chip.label, 0.86, 0.86, 0.90, true) end
        end)
        frame.__bigBisManaged = true
    end
    if frame:GetParent() ~= parent then frame:SetParent(parent) end
    frame:Show()
    if frame:GetHeight() ~= layout.height then frame:SetHeight(layout.height) end
    frame.chipCount = #chips
    -- Narrow layouts can skip an earlier chip and still fit a shorter one.
    for index, chipFrame in pairs(frame.chipButtons) do
        if not layout.positions[index] then
            chipFrame:Hide()
            chipFrame.clear.chip = nil
        end
    end
    for index, chip in ipairs(chips) do
        local position = layout.positions[index]
        if position then
            local chipFrame = frame.chipButtons[index]
            if not chipFrame then
                chipFrame = widgets:CreatePanel(nil, frame)
                chipFrame.label = widgets:CreateLabel(chipFrame, "")
                chipFrame.label:SetPoint("LEFT", chipFrame, "LEFT", 6, 0)
                chipFrame.clear = widgets:CreateUtilityButton(chipFrame, "clear", 28, function(button)
                    if button.chip and button.chip.clear then button.chip.clear() end
                end, "Remove filter")
                chipFrame.clear:SetPoint("RIGHT", chipFrame, "RIGHT", 0, 0)
                frame.chipButtons[index] = chipFrame
            end
            local resized = chipFrame.chipWidth ~= position.width
            if chipFrame.chipX ~= position.x then
                chipFrame:ClearAllPoints()
                chipFrame:SetPoint("TOPLEFT", frame, "TOPLEFT", position.x, 0)
                chipFrame.chipX = position.x
            end
            if resized then
                chipFrame:SetSize(position.width, 28)
                chipFrame.chipWidth = position.width
            end
            if resized or chipFrame.chipLabel ~= chip.label then
                widgets:SetCellText(chipFrame.label, chip.label, 1, 13, position.width - 38)
                chipFrame.chipLabel = chip.label
            end
            chipFrame.clear.chip = chip
            chipFrame:Show()
        end
    end
    frame.overflow:ClearAllPoints(); frame.overflow:SetPoint("LEFT", frame, "LEFT", layout.overflowX or 4, 0)
    frame.overflow.label:SetText("+" .. layout.hidden .. " filters"); frame.overflow:SetShown(layout.hidden > 0)
    return frame
end

function UI:RefreshFixedActiveFilterBar()
    if not self.contentRegion or not self:ViewSupportsFilters() then
        if self.fixedActiveFilterBar then
            self.fixedActiveFilterBar:Hide()
        end
        self.fixedActiveFilterHeight = 0
        return 0
    end

    local chips = self:GetActiveFilterChips()
    local layout = self:GetActiveFilterChipLayout(self.contentRegion, chips)
    if layout.height <= 0 then
        if self.fixedActiveFilterBar then
            self.fixedActiveFilterBar:Hide()
        end
        self.fixedActiveFilterHeight = 0
        return 0
    end

    self.fixedActiveFilterBar = self:CreateActiveFilterBar(self.contentRegion, chips, layout, self.fixedActiveFilterBar)
    if self.fixedActiveFilterBar.SetFrameLevel then
        local parentLevel = self.contentRegion.GetFrameLevel and self.contentRegion:GetFrameLevel() or 0
        self.fixedActiveFilterBar:SetFrameLevel(parentLevel + 3)
    end
    self.fixedActiveFilterHeight = layout.height
    return layout.height
end

function UI:RebindSelectedRowFromModel(model)
    if not self.selectedRowKey and self.selectedItemData then
        self.selectedRowKey = self:GetRowKey(self.selectedItemData, self.selectedItemMode)
    end
    if not self.selectedRowKey then
        if self.selectedItemId then self:ClearSelectedRow() end
        return
    end
    if model and model.rebind then
        local data = model.rebind(self.selectedRowKey)
        if data then
            self.selectedItemId, self.selectedItemData, self.selectedItemMode = data.item_id, data, "leveling"
            self.selectedEntityType = "item"
            return
        end
    end
    local source = model and (model.sourceModel or model)
    for _, entry in ipairs((source and source.entries) or {}) do
        local data = entry.kind == "row" and entry.data or entry.item and entry.item.bagEquipSwap and entry.item
        local mode = entry.mode or self.selectedItemMode
        if data and self:GetRowKey(data, mode) == self.selectedRowKey then
            self.selectedItemId = data.entity_id or data.spell_id or data.item_id
            self.selectedItemData = data
            self.selectedItemMode = mode
            self.selectedEntityType = data.entity_type or (data.spell_id and "spell") or "item"
            return
        end
    end
    self:ClearSelectedRow()
    if BigBiSList.isForever and self:IsInspectorVisible() then
        self:RefreshDetails()
    end
end

function UI:RenderListModel(model)
    local prepared = self.publishingGuide
    if model.packed and self.QueueGuidePage and not prepared then return self:QueueGuidePage(model) end
    model = self:ProjectListSections(model)
    self:RunRenderTransaction(function()
        for _, button in ipairs(self.emptyActions or {}) do button:Hide() end
        local contextKey = self:GetNavigationContextKey()
        local pending = self.pendingNavigation
        local deferred = self.deferredEndgameSelection
        local navigation
        if prepared then
            navigation = prepared.navigation
        elseif pending then
            navigation = pending.restore and self.navigationStates and self.navigationStates[contextKey] or { scroll = 0 }
        elseif not self.renderedContextKey or self.renderedContextKey == contextKey then
            navigation = self:CaptureNavigationState()
        else
            navigation = { scroll = 0 }
            self:ClearSelectedRow()
        end
        if model.raid and not self.raidViewportApplied and (not pending or pending.restore) then
            local saved = BigBiSList:GetCharacterDB().raidViewport
            if type(saved) == "table" and saved.context == contextKey and type(saved.scroll) == "number"
                and saved.scroll >= 0 and saved.scroll < math.huge then navigation = saved end
            self.raidViewportApplied = true
        end
        local restore = pending and pending.restore or not pending and deferred and deferred.contextKey == contextKey
        if restore then
            self:ClearSelectedRow()
            self.selectedRowKey = navigation and navigation.selectedRowKey
        end
        self.pendingNavigation = nil
        self.deferredEndgameSelection = nil
        self.renderedContextKey = contextKey
        if not model.packed then self:ReleaseRenderFrames() end
        self.renderModel = model
        model.contextKey, model.viewKey = contextKey, self:GetViewKey()
        if model.endgame and self:GetViewKey() == "upgrades" and self.groupDropdown then self.groupDropdown:Refresh() end
        self.hasRenderedContent = true
        self:RebindSelectedRowFromModel(model.sourceModel or model)
        self.renderModelSerial = (self.renderModelSerial or 0) + 1
        if self.contentStaticLayer then self.contentStaticLayer:Hide() end
        if self.emptyLabel then self.emptyLabel:Hide() end
        if self.contentListLayer then self.contentListLayer:Show() end
        if self.resultCountText then
            local count = model.rowCount or 0
            self.resultCountText:SetText(model.resultText or (tostring(count) .. (count == 1 and " result" or " results")))
            self:UpdateDisclosureControls()
        end
        self:CountPerformance("modelRows", model.rowCount or 0)
        self:SetStickyHeaderMode(model.columnMode)
        self:SetContentHeight(-(model.cursor + 30))
        if prepared then
            if self.contentScroll:GetVerticalScroll() ~= prepared.offset then self.contentScroll:SetVerticalScroll(prepared.offset) end
        else self:ApplyNavigationState(model, navigation) end
        if restore and self.selectedRowKey and self.detailsScroll and self.detailsScroll.SetVerticalScroll then
            if prepared and self.selectedItemId and self:IsInspectorVisible() then
                -- A staged list can publish after the workspace refresh has finished.
                self:RefreshDetails(self.selectedItemId, self.selectedItemData, self.selectedItemMode)
            end
            self.detailsScroll:SetVerticalScroll(navigation and navigation.detailsScroll or 0)
        elseif restore and not self.selectedRowKey and navigation and navigation.selectedRowKey
            and model.endgameDisplay and not model.endgameDisplay.error
            and (model.complete == false or model.endgameDisplay.searchState) then
            -- An incomplete table can publish before the selected row arrives.
            self.deferredEndgameSelection = { contextKey = contextKey,
                selectedRowKey = navigation.selectedRowKey, detailsScroll = navigation.detailsScroll }
        end
        if not prepared then self:UpdateVirtualList(true) end
    end)
    self:ShowPublishedWorkspace()
end

function UI:BindListEntry(parent, entry, frame, layout, identityOnly, cachedOnly)
    local rating = BigBiSList.ForeverGearRating
    local data = entry.data
    local presentation = cachedOnly and data and entry.kind == "row" and entry.mode == "phase" and not entry.nextAction
        and rating and rating.GetSavedPhasePresentation and rating:GetSavedPhasePresentation(data)
    if presentation then
        local row, height = self:CreateDataRow(parent, -entry.top, presentation, entry.mode, frame,
            entry.rowHeight, false, layout, identityOnly, true, entry.availableAction)
        row.boundData, row.detailData, row.iconButton.detailData = data, data, data
        return row, height
    end
    if rating and rating.HydrateSavedRow and (entry.data or entry.item)
        and not rating:HydrateSavedRow(entry.data or entry.item) then return end
    if entry.nextAction then return self:CreateNextUpgradeCard(parent, -entry.top, entry.nextAction, frame, entry.rowHeight, identityOnly)
    elseif entry.kind == "row" then
        return self:CreateDataRow(parent, -entry.top, entry.data, entry.mode, frame, entry.rowHeight,
            false, layout, identityOnly, cachedOnly, entry.availableAction)
    elseif entry.kind == "section" then return self:CreateVirtualSectionHeader(parent, -entry.top, entry.displayTitle or entry.title, frame, entry)
    elseif entry.kind == "note" then return self:CreateVirtualNote(parent, -entry.top, entry.text, frame, entry.height, entry.tooltip)
    elseif entry.kind == "action" or entry.kind == "item-action" then return self:CreateVirtualListAction(parent, -entry.top, entry, frame, cachedOnly) end
end

function UI:UpdateVirtualList(force, cachedOnly)
    if self.publishingGuide then return end
    if (self.renderTransactionDepth or 0) > 0 then
        self.virtualListUpdatePending = true
        self.virtualListForcePending = self.virtualListForcePending or force
        return
    end
    force = force or self.virtualListForcePending
    self.virtualListUpdatePending = nil
    self.virtualListForcePending = nil
    local model = self.renderModel
    if self.UpdateGuideViewport and (self.guideStage or model and model.packed) then
        self:UpdateGuideViewport(cachedOnly)
        return
    end
    local scroll = self.contentScroll
    local child = self.contentListLayer or self.contentChild
    if not model or not scroll or not child then
        return
    end
    local scrollTop = scroll:GetVerticalScroll() or 0
    local viewportHeight = math.max(1, scroll:GetHeight() or 1)
    local minTop = math.max(0, scrollTop - LIST_OVERSCAN_PIXELS)
    local maxBottom = scrollTop + viewportHeight + LIST_OVERSCAN_PIXELS
    local width = self:GetTableViewportWidth(child, scroll:GetWidth() or 760)
    local columnLayout = self:GetTableColumnLayout(width, self.stickyHeaderMode or "phase")
    local compact = columnLayout.compact
    local rangeKey = table.concat({
        tostring(self.renderModelSerial or 0),
        tostring(math.floor(minTop / 20)),
        tostring(math.floor(maxBottom / 20)),
        columnLayout.signature,
    }, ":")
    if not force and self.renderRangeKey == rangeKey then
        return
    end

    local started = debugprofilestop and debugprofilestop()
    self:RunRenderTransaction(function()
        self:ReleaseRenderFrames()
        self.renderRangeKey = rangeKey
        local realized = 0
        local childrenBefore = {}
        if child.GetChildren then
            for _, existingChild in ipairs({ child:GetChildren() }) do
                childrenBefore[existingChild] = true
            end
        end
        local bindingPoolKind
        local ok, bindError = xpcall(function()
            self:VisitListEntries(model, minTop, maxBottom, function(entry)
                if entry.bottom >= minTop and entry.top <= maxBottom then
                    local poolKind = entry.nextAction and "planner-action" or entry.kind
                    if entry.kind == "row" and not entry.nextAction then
                        poolKind = entry.kind .. ":" .. tostring(entry.mode or "phase") .. ":" .. (compact and "compact" or "wide")
                    end
                    bindingPoolKind = poolKind
                    local firstUsefulRow = self.firstRowsStarted and (entry.kind == "row" or entry.activityName
                        or entry.nextAction or (entry.kind == "action" or entry.kind == "item-action") and entry.activate)
                    local frame = self:AcquireRenderFrame(poolKind)
                    local alreadyTracked = frame ~= nil
                    if alreadyTracked then
                        self:TrackRenderFrame(poolKind, frame)
                    end
                    frame = self:BindListEntry(child, entry, frame, nil, nil, cachedOnly)
                    if frame then
                        if not alreadyTracked then
                            self:TrackRenderFrame(poolKind, frame)
                        end
                        frame.__bigBisBoundRenderModel = model
                        frame.__bigBisBoundRenderEntry = entry
                        frame.__bigBisBoundRenderSerial = self.renderModelSerial
                        frame.__bigBisColumnSignature = columnLayout.signature
                        if cachedOnly and BigBiSList.isForever and entry.bottom > scrollTop
                            and entry.top < scrollTop + viewportHeight then self:QueueVisibleItemPresentation(frame) end
                        realized = realized + 1
                        if firstUsefulRow then
                            self:GetPerformanceStats().firstRowsMs = debugprofilestop() - self.firstRowsStarted
                            self.firstRowsStarted = nil
                        end
                    end
                    bindingPoolKind = nil
                end
            end)
        end, function(message)
            return tostring(message)
        end)
        if not ok then
            self.renderRangeKey = nil
            local active = {}
            for _, frame in ipairs(self.activeRenderFrames or {}) do
                active[frame] = true
            end
            if child.GetChildren then
                for _, newChild in ipairs({ child:GetChildren() }) do
                    if not childrenBefore[newChild] and not active[newChild] then
                        if newChild.Hide then newChild:Hide() end
                        if newChild.ClearAllPoints then newChild:ClearAllPoints() end
                        if newChild.__bigBisManaged then
                            self:PoolRenderFrame(bindingPoolKind or newChild.__bigBisListRenderKind or "row", newChild)
                        end
                    end
                end
            end
            self:ReleaseRenderFrames()
            error(bindError, 0)
        end
        -- Recover any previously stranded managed child while preserving unrelated UI.
        if child.GetChildren then
            for _, frame in ipairs({ child:GetChildren() }) do
                if frame.__bigBisManaged and not (self.renderActiveMembership and self.renderActiveMembership[frame]) then
                    frame:Hide()
                    frame:ClearAllPoints()
                    self:PoolRenderFrame(frame.__bigBisListRenderKind or "row", frame)
                end
            end
        end
        self:CountPerformance("realizedEntries", realized)
    end)
    if self.browseFocus then self.browseFocus:Resolve() end
    if started and not self.refreshInProgress then self:RecordAddonTime("visible rows", debugprofilestop() - started) end
    if self.viewportStarted and (model.rowCount or 0) > 0 and not self.firstRowsStarted then
        self:GetPerformanceStats().firstViewportMs = debugprofilestop() - self.viewportStarted
        self.viewportStarted = nil
    end
end

function UI:RenderEmpty(message)
    self:ReleaseRenderFrames()
    self.renderModel = nil
    self:UpdateDisclosureControls()
    self.hasRenderedContent = true
    self:RebindSelectedRowFromModel(nil)
    self:SetStickyHeaderMode(nil)
    if self.contentListLayer then self.contentListLayer:Hide() end
    if self.contentStaticLayer then self.contentStaticLayer:Hide() end
    if self.emptyLabel then
        self.emptyLabel:SetText(message)
        self.emptyLabel:Show()
    end
    self:SetContentHeight(-48)
    self:ApplyEmptyNavigation()
    self.emptyActions = self.emptyActions or {}
    for _, button in ipairs(self.emptyActions) do button:Hide() end
    local actions = {}
    if #self:GetActiveFilterChips() > 0 then actions[#actions+1] = { "Clear filters", function() self:ClearFilters() end } end
    local tab = self:GetSelection().tab
    if tab == "Wishlist" then actions[#actions+1] = { "Browse items", function() self:SetTab(self:IsLevelingMode() and "Gear Guide" or "By Slot") end } end
    if tab == "Upgrades" and self:GetFilters().upgradeMode ~= "all" then
        actions[#actions+1] = { "Show all candidates", function() self:SetFilter("upgradeMode", "all") end }
    end
    if tableCount(BigBiSList:GetCharacterDB().ignoredItems or {}) > 0 then
        actions[#actions+1] = { "Hidden items", function() self.settingsSection = "hidden"; self:OpenSettings() end }
    end
    for index, action in ipairs(actions) do
        local button = self.emptyActions[index]
        if not button then
            button = BigBiSList.Widgets:CreateTextButton(self.contentChild, "", 156, 28, function(owner) owner.callback() end)
            self.emptyActions[index] = button
        end
        button.callback = action[2]; button.label:SetText(action[1]); button:ClearAllPoints()
        button:SetPoint("TOPLEFT", self.emptyLabel, "BOTTOMLEFT", (index-1)*164, -14); button:Show()
    end
    if self.resultCountText then
        self.resultCountText:SetText("0 results")
        self:LayoutResultStatus()
    end
    self:ShowPublishedWorkspace()
    if self.browseFocus then self.browseFocus:Resolve() end
    if self.openingGuide then self:FinishGuideOpen() end
end

function UI:SetStickyHeaderMode(mode)
    if not self.contentHeaderHost or not self.contentScroll then
        return
    end

    local geometryChanged = not self.stickyHeaderLayoutInitialized or self.stickyHeaderMode ~= mode
    self.stickyHeaderLayoutInitialized = true
    self.stickyHeaderMode = mode

    if mode then
        self.contentHeaderHost:Show()
        self.stickyColumnHeader = self:CreateListColumnHeader(self.contentHeaderHost, 0, mode, self.stickyColumnHeader)
    else
        self.contentHeaderHost:Hide()
    end

    if geometryChanged then
        self.contentScroll:ClearAllPoints()
        if mode then
            self.contentScroll:SetPoint("TOPLEFT", self.contentHeaderHost, "BOTTOMLEFT", 0, -4)
        else
            self.contentScroll:SetPoint("TOPLEFT", self.contentPanel, "TOPLEFT", 8, -8)
        end
        self.contentScroll:SetPoint("BOTTOMRIGHT", self.contentPanel, "BOTTOMRIGHT", -28, 8)
    end
end

function UI:SetContentHeight(yOffset)
    local height = math.abs(yOffset) + 32
    if not BigBiSList.isForever then
        local minimum = self.contentScroll and self.contentScroll:GetHeight() or 1
        height = math.max(height, minimum + 1)
    end
    self.contentChild:SetHeight(height)
    if self.contentListLayer then self.contentListLayer:SetHeight(height) end
    if self.contentStaticLayer then self.contentStaticLayer:SetHeight(height) end
    if BigBiSList.isForever then self:UpdateContentScrollRange() end
end

function UI:UpdateContentScrollRange()
    local scroll = self.contentScroll
    if scroll.UpdateScrollChildRect then scroll:UpdateScrollChildRect() end
    local offset = scroll:GetVerticalScroll() or 0
    local range = math.max(0, self.contentChild:GetHeight() - scroll:GetHeight())
    local clamped = clamp(offset, 0, range)
    if offset ~= clamped then scroll:SetVerticalScroll(clamped) end
end

function UI:GetDisplaySortValue(row, sortKey, mode, target)
    if sortKey == "priority" then
        local defaultSort = row.default_sort or {}
        local base = row.priority or (defaultSort.relevance and (1000000 - (defaultSort.relevance * 100000 + (defaultSort.rank or 0)))) or 0
        return base + (mode == "planner" and row.reference_upgrade and 2000000 or 0)
    elseif sortKey == "rank" then
        local history = self:GetRowRecommendationHistory(row, target)
        local cell = history and (history.selected.matched and history.selected or history.latest_earlier)
        local evidence = cell and (cell.rating_evidence or cell.evidence) or row.guide_evidence or {}
        local basis, grade
        for _, entry in ipairs(evidence) do
            if not entry.grade or #(entry.conditions or {}) > 0 or (basis and basis ~= entry.table_id) then
                return "~unresolved"
            end
            basis, grade = entry.table_id, entry.grade
        end
        return basis and (tostring(cell and cell.phase or row.phase or "") .. ":" .. basis .. ":" .. tostring(grade)) or "~unresolved"
    elseif sortKey == "item" then
        return lower(row.name)
    elseif sortKey == "slot" then
        for index, slot in ipairs(BigBiSList:GetEquipmentSlotDefinitions()) do
            if row.slotKey == slot.key or row.slot == slot.label then return index end
            for _, name in ipairs(slot.slots or {}) do if name == row.slot then return index end end
        end
        return 999
    elseif sortKey == "value" or sortKey == "recommendation" then
        local order = row.default_sort or {}
        return tonumber(row.recommendation_order) or tonumber(order.rank) or tonumber(row.rank) or (row.context == "budget" and 2 or 1)
    elseif sortKey == "source" then
        local source = self:GetRowAcquisitionDisplay(row)
        return lower(source)
    elseif sortKey == "location" then
        local _, location = self:GetRowAcquisitionDisplay(row)
        return lower(location)
    elseif sortKey == "owned" then
        local order = { missing = 0, bank = 1, bag = 2, equipped = 3, applied = 3 }
        return order[self:GetRowOwnershipState(row) or "missing"] or 0
    elseif sortKey == "expansion" then
        return row.wishlist_rank_sort or 999999
    end
    return lower(row.name)
end

function UI:SortDisplayRows(rows, mode, target, opportunities)
    -- Query results are cached across presentation-only changes. Sort a
    -- shallow presentation copy so choosing the default order can always
    -- return to the immutable DataIndex order without rebuilding the corpus.
    local sortedRows = {}
    local originalOrder = {}
    for index, row in ipairs(rows or {}) do
        sortedRows[index] = row
        originalOrder[row] = index
    end
    local state = target and target.state or self:GetViewState()
    opportunities = opportunities or (not target and self.itemOpportunities)
    local sortKey = state.sort
    if not sortKey then
        return sortedRows
    end
    local direction = state.sortDirection or "asc"
    local rankSort
    if BigBiSList.isForever and mode == "phase" and sortKey == "stat_rank" and target and target.displayOnly then
        rankSort = {}
        local rating = BigBiSList.ForeverGearRating
        for _, row in ipairs(sortedRows) do
            local projection = rating:GetSavedPhasePresentation(row)
            local placement = (projection or row).stat_rank
            rankSort[row] = placement and placement.rank or false
        end
    end
    if sortKey == "priority" and (mode == "leveling" or mode == "wishlist") then
        if direction == "desc" then
            for index = 1, math.floor(#sortedRows/2) do
                local other = #sortedRows-index+1
                sortedRows[index], sortedRows[other] = sortedRows[other], sortedRows[index]
            end
        end
        return sortedRows
    end
    local function less(a, b)
        if mode == "phase" and target and target.guideOrder and (not not a.published_pick) ~= (not not b.published_pick) then
            return a.published_pick ~= nil
        end
        if sortKey == "best_upgrade" then
            local gains = opportunities and opportunities.gains
            local av = gains and gains[a.variant_id or tostring(a.item_id)]
            local bv = gains and gains[b.variant_id or tostring(b.item_id)]
            if (av == nil) ~= (bv == nil) then return av ~= nil end
            local purposes = opportunities and opportunities.purposes or {}
            local ap, bp = purposes[a.variant_id or tostring(a.item_id)] or "", purposes[b.variant_id or tostring(b.item_id)] or ""
            if ap ~= bp then return ap < bp end
            if av ~= bv then
                if not av or not bv then return av ~= nil end
                if direction == "asc" then return av < bv end
                return av > bv
            end
            return originalOrder[a] < originalOrder[b]
        end
        if sortKey == "stat_rank" then
            local aOrder, bOrder = a.guide_order or 1, b.guide_order or 1
            if aOrder ~= bOrder then return aOrder < bOrder end
            if aOrder ~= 1 and a.guide_route_level ~= b.guide_route_level then
                if aOrder == 3 then return a.guide_route_level > b.guide_route_level end
                return a.guide_route_level < b.guide_route_level
            end
            if a.slot ~= b.slot then
                local aSlot = self:GetDisplaySortValue(a, "slot", mode)
                local bSlot = self:GetDisplaySortValue(b, "slot", mode)
                if aSlot ~= bSlot then return aSlot < bSlot end
                return (a.slot or "") < (b.slot or "")
            end
            if mode == "phase" and target and target.guideOrder and a.published_pick and b.published_pick then
                local left = a.published_pick.order or a.slotRank
                local right = b.published_pick.order or b.slotRank
                if left ~= right then
                    if direction == "desc" then return left > right end
                    return left < right
                end
                return originalOrder[a] < originalOrder[b]
            end
            local aRank, bRank
            if rankSort then aRank, bRank = rankSort[a] or nil, rankSort[b] or nil
            else aRank, bRank = a.stat_rank and a.stat_rank.rank, b.stat_rank and b.stat_rank.rank end
            if aRank ~= bRank then
                if not aRank or not bRank then return aRank ~= nil end
                if direction == "desc" then return aRank > bRank end
                return aRank < bRank
            end
            if lower(a.name) ~= lower(b.name) then return lower(a.name) < lower(b.name) end
            return originalOrder[a] < originalOrder[b]
        end
        if mode == "phase" and (a.historical_only == true) ~= (b.historical_only == true) then
            return b.historical_only == true
        end
        local aValue = self:GetDisplaySortValue(a, sortKey, mode, target)
        local bValue = self:GetDisplaySortValue(b, sortKey, mode, target)
        if aValue ~= bValue then
            if direction == "desc" then
                return aValue > bValue
            end
            return aValue < bValue
        end
        if lower(a.name) ~= lower(b.name) then
            return lower(a.name) < lower(b.name)
        end
        return (originalOrder[a] or 0) < (originalOrder[b] or 0)
    end
    local rating = BigBiSList.ForeverGearRating
    if rating then return rating:SortInWork(sortedRows, less, rating:GetWorkCheckpoint()) end
    table.sort(sortedRows, less)
    return sortedRows
end

local function hasVerifiedLevelingRoute(row)
    local display = row.acquisition_display
    local option = display and display.option
    return option and option.source_type and option.source_type ~= "unknown"
        and not option.is_inferred_trade_option and display.status == "ready" and display.source_match ~= nil
end

function UI:GetActiveGuideQuest(row, target)
    if not hasVerifiedLevelingRoute(row) then return end
    local route, access = self:GetSelectedAcquisitionRoute(row, target)
    local source = route == row.acquisition_display.option and route.source
    local questId = source and (source.quest_id or source.entity_type == "quest" and source.entity_id)
    if not questId or (access.status ~= "ready" and access.status ~= "ready_alternate" and access.status ~= "check_prereq") then return end
    local quest, progress = self:GetAcquisitionQuestProgress(source)
    if #progress == 0 then
        local state, turnIn = self:GetAcquisitionQuestState(questId)
        quest = {step = {quest_id = questId, name = source.entity_name}, state = state, turnIn = turnIn}
    end
    if quest and quest.step.quest_id == questId and quest.state == "In progress" then
        return quest, source.reward_type == "choice"
    end
end

function UI:GetWithinReach(rows, target, purpose)
    local selection, addon = target and target.selection or self:GetSelection(), BigBiSList
    local rating = addon.ForeverGearRating
    local level = target and target.level or self:IsLevelingMode() and addon:GetSelectedLevelingLevel() or 60
    local owned = target and target.owned or self.currentOwned
    local player = rating and addon:GetTooltipPlayerContext()
    if not rating or not owned or not self.GetAcquisitionQuestProgress
        or not player or player.class ~= selection.class or player.level ~= level then return nil end
    local context = rating:GetContext(selection.class, selection.spec, level == 60 and "PR" or "LEVELING", level, owned)
    if purpose and level == 60 then context = rating:ForPurpose(context, purpose, true) end
    if not context then return nil end
    local bags, groups, seen, questChoices = {}, { {}, {}, {} }, {}, {}
    local checkpoint = rating:GetWorkCheckpoint()
    local physical = target and target.referenceSlot or not target and self:GetLevelingReferenceSlot()
    for _, copy in ipairs(context.ownedCopies) do
        if copy.state == "bag" and player.spec == selection.spec then
            local key = copy.facts.key
            bags[key] = bags[key] or {}
            bags[key][#bags[key] + 1] = copy
        end
    end
    for _, row in ipairs(rows) do
        if checkpoint then checkpoint() end
        local facts = (row.guide_available_now or not row.guide_order or row.guide_order == 1) and row.stat_rank and row.stat_rank.item
        if facts and (bags[facts.key] or hasVerifiedLevelingRoute(row)) and not seen[facts.key] then
            local actionable
            for _, copy in ipairs(bags[facts.key] or {}) do
                local advised = rating:GetHeldComparison(context, copy)
                local swap = advised.equipNow and advised.equipSwap
                if swap and rating:ReliableGain(swap) and (not physical or physical == swap.definition.key) then
                    local exact = {}
                    for key, value in pairs(row) do exact[key] = value end
                    local record = copy.entry or {}
                    exact.copyIdentity = table.concat({copy.item_link or "", record.guid or "", record.sourceId or ""}, "\031")
                    exact.item_link, exact.name = copy.item_link, copy.item_link and copy.item_link:match("|h%[(.-)%]|h") or row.name
                    exact.bagEquipSwap, exact.preparedOwned = swap, owned
                    local scoredPurpose = swap.purpose or advised.purpose or swap.comparisonTrace and swap.comparisonTrace.context.purpose
                    local _, playstyle = rating:GetEndgamePurpose(selection.class, selection.spec, scoredPurpose and scoredPurpose.id)
                    if scoredPurpose and scoredPurpose.id == "damage" then playstyle = "Damage"
                    elseif level < 60 and scoredPurpose and scoredPurpose.label then playstyle = scoredPurpose.label end
                    local gain = rating:EstimateSwapPoints(swap.delta)
                    local combined = #(swap.incoming or {}) > 1
                    local parts = {playstyle, combined and (gain .. " together") or gain, swap.definition.label}
                    for _, incoming in ipairs(swap.incoming or {}) do
                        if incoming.slot ~= swap.definition.label then parts[#parts + 1] = "with " .. incoming.name end
                    end
                    exact.equipReason = table.concat(parts, " · ")
                    rating:GetSwapExplanation(swap)
                    exact.equipExplanation = BigBiSList.Widgets:SwapExplanationLines(swap, "equipped", true)
                    if combined then
                        for _, incoming in ipairs(swap.incoming) do
                            local label = incoming.slot
                            for _, definition in ipairs(addon:GetEquipmentSlotDefinitions()) do
                                if definition.label == incoming.slot then
                                    if not owned.equippedSlots[definition.key] and not (definition.key == "OffHand" and owned.equippedTwoHand) then
                                        label = label .. " (empty)"
                                    end
                                    break
                                end
                            end
                            exact.equipExplanation[#exact.equipExplanation + 1] = label .. " · " .. incoming.name
                        end
                    end
                    groups[1][#groups[1] + 1] = {row = exact, swap = swap, link = copy.item_link}
                    actionable = true
                end
            end
            if actionable then
                seen[facts.key] = true
            else
                local nextQuest, choiceReward = self:GetActiveGuideQuest(row, target)
                if nextQuest then
                    local swap = rating:GetOwnedOpportunity(context, facts, row.item_link, true)
                    if rating:ReliableGain(swap) then
                        local group = groups[nextQuest.turnIn == true and 2 or 3]
                        local action = {row = row, quest = nextQuest, swap = swap, choiceReward = choiceReward}
                        if choiceReward then
                            local questId = nextQuest.step.quest_id
                            local choices = questChoices[questId] or {}
                            questChoices[questId] = choices
                            choices[#choices + 1] = {result = swap, action = action}
                        end
                        group[#group + 1] = action
                        seen[facts.key] = true
                    end
                end
            end
        end
    end
    local retained = {}
    for _, choices in pairs(questChoices) do
        if rating:RankPurposeRewards(choices) then
            for _, choice in ipairs(choices) do
                if choice.bestPurposes then retained[choice.action] = true; choice.action.bestPurposes = choice.bestPurposes end
            end
        else
            local best
            for _, choice in ipairs(choices) do
                if not best or choice.result.delta > best.result.delta
                    or choice.result.delta == best.result.delta and choice.action.row.name < best.action.row.name then best = choice end
            end
            if best then retained[best.action] = true end
        end
    end
    for index, actions in ipairs(groups) do
        local keep = {}
        for _, action in ipairs(actions) do
            if not action.choiceReward or retained[action] then keep[#keep + 1] = action end
        end
        groups[index] = keep
    end
    return groups
end

function UI:AddWithinReach(model, rows, scope, prepared)
    local groups = prepared or self:GetWithinReach(rows)
    if not groups then return end
    local titles = { "Equip from bags", "Ready to turn in", "Reward quest in progress" }
    local added
    for index, items in ipairs(groups) do
        if #items > 0 then
            if not added then self:AddListRenderEntry(model, { kind = "note", text = "Within reach", height = 24 }) end
            local section = self:AddListSection(model, titles[index], nil, added == true, "reach:" .. scope .. ":" .. index)
            section.count = #items
            added = true
            table.sort(items, function(a, b)
                local left, right = a.swap and a.swap.delta, b.swap and b.swap.delta
                if left ~= right then return (left or -math.huge) > (right or -math.huge) end
                if a.row.name ~= b.row.name then return a.row.name < b.row.name end
                return (a.row.copyIdentity or a.row.stat_identity) < (b.row.copyIdentity or b.row.stat_identity)
            end)
            for _, item in ipairs(items) do
                local row, swap, quest = item.row, item.swap, item.quest
                local detail = quest and self:GetQuestStepText(quest) or row.equipReason
                    or swap and swap.definition and swap.definition.label or row.slot
                if item.choiceReward then
                    detail = (detail or row.slot) .. " · Choice reward"
                        .. (item.bestPurposes and (" for " .. table.concat(item.bestPurposes, " and "):lower()) or "")
                end
                if quest and swap then
                    detail = (detail or row.slot) .. " · " .. BigBiSList.ForeverGearRating:EstimateSwapPoints(swap.delta)
                end
                self:AddListRenderEntry(model, { kind = "item-action", item = row, title = row.name, sectionKey = section.sectionKey, height = row.equipReason and 46 or 36, detail = detail,
                    activate = function()
                        self:ShowInspectorFor(row.item_id, row, self:IsLevelingMode() and "leveling" or "phase")
                    end })
            end
        end
    end
    model.activeSection = nil
    if added then self:AddListGap(model, 8) end
end

-- Publish the full set together so the overview never sorts on half a dungeon.
function UI:AddActivityPurposeGain(total, row, gain, purpose)
    purpose = purpose or "Overall"
    total.purposeGains = total.purposeGains or {}
    local prior = total.purposeGains[purpose]
    if not prior or gain > prior.gain or gain == prior.gain and row.name < prior.name then
        total.purposeGains[purpose] = {gain = gain, name = row.name}
    end
    if not total.bestPurpose or purpose < total.bestPurpose then total.bestPurpose = purpose end
    local best = total.purposeGains[total.bestPurpose]
    total.bestGain, total.bestName = best.gain, best.name
end

function UI:RequestGearOpportunities(rows, selection, level, scope, activities, prepare, target)
    local service = BigBiSList.ForeverGearRating
    local player = service and BigBiSList:GetTooltipPlayerContext()
    if not player or player.class ~= selection.class or not selection.spec or not self.currentOwned then return nil end
    local evaluated = math.max(player.level, level)
    local owned = self.currentOwned
    local key = table.concat({"opportunities", scope, selection.class, selection.spec, player.spec or "", level, player.level,
        tostring(BigBiSList.ForeverScoring and BigBiSList.ForeverScoring.revision)}, ":")
    local function newBatch() return {level = evaluated, playerLevel = player.level, spec = selection.spec} end
    local batch = target and newBatch() or self:GetCachedViewQuery(key, newBatch)
    if batch.worker and batch.worker.cancelled then batch.worker, batch.running = nil, nil end
    if batch.gains or batch.running then return batch end
    local cache = self.currentViewQueryCache
    local function build(checkpoint)
        local context = service:GetContext(selection.class, selection.spec, evaluated == 60 and "PR" or "LEVELING", evaluated, owned)
        local gains, purposes, unknown, seen = {}, {}, {}, {}
        for _, row in ipairs(rows) do
            checkpoint()
            local id = row.variant_id or tostring(row.item_id)
            if not seen[id] then
                seen[id] = true
                local item = service:GetRowItem(row)
                local result, status
                if not activities and evaluated == player.level then
                    result = row.planner_swap or service:GetLiveLevelingSwap(item, row.item_link, owned, row.slotKey, context)
                    status = result and result.status
                else
                    result, status = service:GetOwnedOpportunity(context, item, row.item_link, evaluated == player.level)
                end
                local gain = service:ReliableGain(result)
                if gain then gains[id] = gain; purposes[id] = result.purpose and result.purpose.label
                elseif not context or not item or status == "loading" or status == "unavailable" or (result and result.conditional) then
                    unknown[id] = true
                end
            end
        end
        local totals = {}
        for _, destination in ipairs(activities or {}) do
            local counted, total = {}, {upgrades = 0, bestGain = 0}
            for _, row in ipairs(destination.rows) do
                checkpoint()
                local id = row.variant_id or tostring(row.item_id)
                if not counted[id] and (row.guide_available_now or not row.guide_order or row.guide_order == 1) and hasVerifiedLevelingRoute(row) then
                    counted[id] = true
                    total.unknown = total.unknown or unknown[id]
                    local gain = gains[id]
                    if gain then
                        total.upgrades = total.upgrades + 1
                        self:AddActivityPurposeGain(total, row, gain, purposes[id])
                    end
                end
            end
            totals[destination] = total
        end
        return {gains = gains, purposes = purposes, totals = totals}
    end
    local function publish(result)
        batch.gains, batch.purposes, batch.totals = result.gains, result.purposes, result.totals
        batch.worker, batch.running = nil, nil
    end
    if prepare then
        publish(build(prepare))
        return batch
    end
    batch.running = true
    batch.worker = service:QueueWork(3, build, function()
        return self.currentViewQueryCache == cache and self.currentOwned == owned and self.frame and self.frame:IsShown()
    end, function(result)
        publish(result)
        self:Invalidate("presentation", "activity-upgrades")
        self:ScheduleRefresh(nil, "activity-upgrades")
    end, false, function(job)
        if batch.worker == job then batch.worker, batch.running = nil, nil end
        if job.state == "failed" then self:ReportGearWorkFailure(job.error) end
    end)
    return batch
end

function UI:GetLevelingActivities(groups, selection, level, filters, journeyReady)
    return self:GetCachedViewQuery("leveling-activities:" .. level, function()
        return self:BuildLevelingActivities(groups, selection, level, filters, journeyReady)
    end)
end

function UI:BuildLevelingActivities(groups, selection, level, filters, journeyReady, checkpoint)
        local ordered, byName, counted, seen = {}, {}, {}, {}
        local aliases = {Deadmines = "The Deadmines", ["Trade/AH"] = "Trade / Auction House"}
        local function activityFor(row)
            local name = BigBiSList:GetActivityGroup(row)
            name = aliases[name] or name
            local activity = byName[name]
            if not activity then
                activity = {name = name, rows = {}, upcoming = {}, itemCount = 0}
                byName[name] = activity
                ordered[#ordered + 1] = activity
                counted[activity] = {}
            end
            return activity
        end

        local function addCurrent(row)
            local activity = activityFor(row)
            local identity = row.variant_id or tostring(row.item_id)
            activity.rows[#activity.rows + 1] = row
            if row.guide_order == 2 and not row.guide_available_now then
                activity.nextLevel = math.min(activity.nextLevel or math.huge, row.guide_route_level)
            elseif row.guide_order == 3 and not row.guide_available_now then
                activity.lastLevel = math.max(activity.lastLevel or 0, row.guide_route_level)
            elseif not counted[activity][identity] then
                activity.itemCount = activity.itemCount + 1
                counted[activity][identity] = true
            end
            seen[identity] = true
        end
        for _, group in ipairs(groups) do
            for _, item in ipairs(group.items) do
                if checkpoint then checkpoint() end
                for _, row in ipairs(BigBiSList:GetLevelingActivityRows(item, filters, level)) do addCurrent(row) end
            end
        end

        for nextLevel = level + 1, journeyReady and level or math.min(level + 3, MAX_LEVELING_LEVEL) do
            local nextGroups = BigBiSList:GetLevelingRows(selection.class, selection.spec, nextLevel, filters)
            for _, group in ipairs(nextGroups) do
                for _, row in ipairs(group.items) do
                    local identity = row.variant_id or tostring(row.item_id)
                    if not seen[identity] then
                        for _, routed in ipairs(BigBiSList:GetLevelingActivityRows(row, filters, nextLevel)) do
                            local upcoming = activityFor(routed).upcoming
                            upcoming[#upcoming + 1] = {row = routed, level = nextLevel}
                        end
                        seen[identity] = true
                    end
                end
            end
        end

        table.sort(ordered, function(a, b)
            local currentA, currentB = a.itemCount > 0, b.itemCount > 0
            if currentA ~= currentB then return currentA end
            if a.itemCount ~= b.itemCount then return a.itemCount > b.itemCount end
            return lower(a.name) < lower(b.name)
        end)
        return {ordered = ordered, byName = byName}
end

function UI:GetLevelingQuestActions(rows, selection, level)
    local actions = {}
    local player = BigBiSList:GetTooltipPlayerContext()
    if not self.GetAcquisitionQuestProgress or not player or player.class ~= selection.class or player.level ~= level then return actions end

    local seen = {}
    for index, row in ipairs(rows) do
        local display = row.acquisition_display
        local source = (row.guide_available_now or not row.guide_order or row.guide_order == 1) and display and display.option and display.option.source
        if source and (source.quest_id or source.entity_type == "quest" or source.quest_steps and #source.quest_steps > 0)
            and hasVerifiedLevelingRoute(row) and self:GetRowOwnershipState(row) == "missing" then
            local route, access = self:GetSelectedAcquisitionRoute(row)
            if route == display.option
                and (access.status == "ready" or access.status == "ready_alternate" or access.status == "check_prereq") then
                local quest = self:GetAcquisitionQuestProgress(source)
                if quest and (quest.turnIn or quest.state == "Not started") and not seen[quest.step.quest_id] then
                    actions[#actions + 1] = {quest = quest, row = row, order = index}
                    seen[quest.step.quest_id] = true
                end
            end
        end
    end
    table.sort(actions, function(a, b)
        local turnInA, turnInB = a.quest.turnIn == true, b.quest.turnIn == true
        if turnInA ~= turnInB then return turnInA end
        return a.order < b.order
    end)
    return actions
end

function UI:SetLevelingActivity(name)
    if not self:IsLevelingActivityView() or self.levelingActivity == name then return end
    self:BeginNavigationChange(name and "activity" or "activity-overview")
    self.levelingActivity = name
    self:RefreshListChoice("leveling-activity", "presentation")
end

function UI:RenderLevelingActivities(groups, selection, level, filters, emptyText, title, journeyReady, packedActivities, reach, query, factRevision)
    local activities = packedActivities or self:GetLevelingActivities(groups, selection, level, filters, journeyReady)
    local activity = activities.byName[self.levelingActivity]
    if self.levelingActivity and not activity then
        self.levelingActivity = nil
        self:ApplyBodyLayout()
    end
    if #activities.ordered == 0 then self:RenderEmpty(emptyText); return end

    local model = self:NewListRenderModel()
    if packedActivities and packedActivities.context then
        model.packed, model.guideContext, model.guideFilters, model.targetQuery = true, packedActivities.context, filters, query
        model.guideActivities = packedActivities
        model.cachedOnly = self.drawingBrowseDisplay == true or query and query.validatedRestore == true
        if query then
            model.guideFactRevision, model.guideComplete = factRevision, query.done
            model.guideSlots = query.slots
        end
    end
    if title then self:AddListRenderEntry(model, { kind = "note", text = title, height = 22,
        tooltip = activities.targets and "Compares equipped gear, bags, and your last readable bank scan." or nil }) end
    if not activity then
        local rows = {}
        for _, group in ipairs(groups) do for _, row in ipairs(group.items) do rows[#rows + 1] = row end end
        if reach or not packedActivities then self:AddWithinReach(model, rows, "activities", reach) end
        local batch = activities.batch
        if not activities.targets then batch = self:RequestGearOpportunities(rows, selection, level, "activities", activities.ordered) end
        local order = self:GetViewState().activitySort or "most_loot"
        local ordered = {}
        for index, destination in ipairs(activities.ordered) do ordered[index] = destination end
        table.sort(ordered, function(a, b)
            if batch and batch.totals and order ~= "most_loot" then
                local left, right = batch.totals[a], batch.totals[b]
                if left.unconfirmed ~= right.unconfirmed then return not left.unconfirmed end
                if order == "best_upgrade" and left.bestPurpose ~= right.bestPurpose then
                    return (left.bestPurpose or "~") < (right.bestPurpose or "~")
                end
                if order == "best_upgrade" and left.bestGain ~= right.bestGain then return left.bestGain > right.bestGain end
                if left.upgrades ~= right.upgrades then return left.upgrades > right.upgrades end
                if left.bestPurpose == right.bestPurpose and left.bestGain ~= right.bestGain then return left.bestGain > right.bestGain end
            end
            if a.itemCount ~= b.itemCount then return a.itemCount > b.itemCount end
            local al, bl = a.nextLevel or math.huge, b.nextLevel or math.huge
            if a.itemCount == 0 and al ~= bl then return al < bl end
            if a.itemCount == 0 and a.lastLevel ~= b.lastLevel then return (a.lastLevel or 0) > (b.lastLevel or 0) end
            return lower(a.name) < lower(b.name)
        end)
        local playerLevel = batch and batch.playerLevel
        if batch and playerLevel and not activities.reference and (level ~= playerLevel or batch.spec ~= selection.spec) then
            local label = level > playerLevel and ("Estimated at Level " .. level) or ("Upgrades for you at Level " .. playerLevel)
            if batch.spec ~= selection.spec then label = label .. " · " .. batch.spec end
            self:AddListRenderEntry(model, {kind = "note", height = 22, text = label})
        end
        for _, destination in ipairs(ordered) do
            local name, count = destination.name, destination.itemCount
            local nextLevel = destination.nextLevel or (destination.upcoming[1] and destination.upcoming[1].level)
            local detail
            if count > 0 then
                detail = count .. (count == 1 and " guide item" or " guide items")
                if activities.reference then detail = detail .. " · Reference gear for " .. selection.spec
                elseif batch and batch.totals then
                    local total = batch.totals[destination]
                    local n = total.upgrades
                    if n > 0 then
                        detail = detail .. " · " .. n .. (n == 1 and " upgrade option" or " upgrade options")
                    end
                    local situations = total.situational or 0
                    if situations > 0 then detail = detail .. " · " .. situations .. " situational" end
                    if n == 0 and situations == 0 and total.comparisonDetail then
                        detail = detail .. " · " .. total.comparisonDetail
                    end
                    if order == "best_upgrade" and total.bestName then
                        detail = detail .. " · " .. total.bestName .. " (" .. (total.bestPurpose and total.bestPurpose ~= "Overall" and total.bestPurpose .. " · " or "")
                            .. BigBiSList.ForeverGearRating:EstimateSwapPoints(total.bestGain) .. ")"
                    end
                elseif batch or activities.pending then detail = detail .. " · Comparing upgrades…"
                else detail = detail .. " · Personal comparison unavailable" end
            elseif nextLevel then
                detail = "Recommended at Level " .. nextLevel
            elseif destination.lastLevel then
                detail = "Recommended through Level " .. destination.lastLevel
            end
            self:AddListRenderEntry(model, {kind = "action", title = name, detail = detail, height = 30, activityName = name,
                activate = function() self:SetLevelingActivity(name) end})
            self:AddListGap(model, 4)
        end
        model.rowCount = #activities.ordered
        model.resultText = model.rowCount .. (model.rowCount == 1 and " activity" or " activities")
        self:RenderListModel(model)
        return
    end

    if self:GetViewState().sort == "best_upgrade" then
        if activities.targets then
            local gains, purposes = {}, {}
            for _, row in ipairs(activity.rows) do
                local key = row.variant_id or tostring(row.item_id)
                gains[key], purposes[key] = row.targetVerdict.gain, row.targetVerdict.purpose
            end
            self.itemOpportunities = {gains = gains, purposes = purposes}
        else self.itemOpportunities = self:RequestGearOpportunities(activity.rows, selection, level, "activity:" .. activity.name) end
    end
    local rows = self:SortDisplayRows(activity.rows, "leveling")
    if not activities.pending then
        if packedActivities then
            if reach then
                local visible, actions = {}, {}
                for _, row in ipairs(rows) do visible[row.stat_identity] = true end
                for index, group in ipairs(reach) do
                    actions[index] = {}
                    for _, action in ipairs(group) do
                        if visible[action.row.stat_identity] then actions[index][#actions[index] + 1] = action end
                    end
                end
                self:AddWithinReach(model, nil, "activity:" .. activity.name, actions)
            end
        else self:AddWithinReach(model, rows, "activity:" .. activity.name) end
    end
    if activities.pending or activity.comparisonDetail then
        self:AddListRenderEntry(model, {kind = "note", height = 22,
            text = activities.pending and "Comparing gear…" or activity.comparisonDetail})
    end
    local actions = self:GetLevelingQuestActions(rows, selection, level)
    if #actions > 0 then
        self:AddListRenderEntry(model, {kind = "note", text = "Next quest steps", height = 22})
        for index = 1, math.min(3, #actions) do
            local quest, row = actions[index].quest, actions[index].row
            self:AddListRenderEntry(model, {kind = "action", title = self:GetQuestStepText(quest),
                detail = quest.destination and quest.destination.name or row.name, height = 30,
                activate = function() self:ShowInspectorFor(row.item_id, row, "leveling") end})
            self:AddListGap(model, 4)
        end
        self:AddListGap(model, 6)
    end
    self:AddGearGuideRows(model, rows, "activity:" .. activity.name)
    if #activity.upcoming > 0 then
        if #rows == 0 then model.resultText = #activity.upcoming .. " upcoming" end
        self:AddListGap(model)
        local section = self:AddListSection(model, "Next levels", nil, true, "Coming up")
        section.count = #activity.upcoming
        for _, preview in ipairs(activity.upcoming) do
            local row = preview.row
            self:AddListRenderEntry(model, {kind = "note", height = 32, sectionKey = section.sectionKey,
                text = "Level " .. preview.level .. " · " .. row.name .. " · " .. self:GetRowSlotDisplay(row)})
        end
    end
    self:RenderListModel(model)
end

function UI:BuildGearRowsInSlices(job, build, isCurrent, onReady)
    job.worker = BigBiSList.ForeverGearRating:QueueWork(2, build, isCurrent, function(rows)
        job.rows, job.worker = rows, nil
        onReady()
    end, false, function(work)
        if job.worker == work then job.worker = nil end
        if work.state == "failed" then self:ReportGearWorkFailure(work.error) end
    end)
    BigBiSList.ForeverGearRating:TagWork(job.worker, "leveling rows", "Gear Guide query", "filtered slots")
end

function UI:GetLevelingBrowseGroups(selection, level, filters, summary)
    local service = BigBiSList.ForeverGearRating
    local key = "leveling:" .. level
    local function build()
        local current = BigBiSList:GetLevelingRows(selection.class, selection.spec, level, filters)
        return BigBiSList:GetLevelingJourneyRows(selection.class, selection.spec, level, filters, summary, current)
    end
    if not (service and BigBiSListData.stat_rank and BigBiSListData.stat_rank.roll_groups and C_Timer and C_Timer.After) then
        return self:GetCachedViewQuery(key, build)
    end
    local job = self:GetCachedViewQuery(key, function() return {} end)
    if job.rows or job.worker then return job.rows or {}, not job.rows end
    self:BuildGearRowsInSlices(job, build, function()
        return self.currentViewQueryCache and self.currentViewQueryCache[key] == job
    end, function() self:ScheduleRefresh(nil, "leveling gear ready") end)
    return {}, true
end

function UI:GetLevelingGuideContext(selection, level, filters)
    local rating = BigBiSList.ForeverGearRating
    local guide = rating and rating.GetPackedGuide and rating:GetGuideContext(selection.class, selection.spec,
        LEVELING_PHASE_KEY, level, filters.race, filters.faction)
    if guide and (BigBiSListData.guide_index or (BigBiSListData.runtime_indexes or {}).guide_core) and not rating:GetPackedGuide(guide) then
        local fallback
        for _, persona in ipairs(BigBiSListData.leveling_availability_rules.races) do
            if listContains(persona.classes, selection.class) then
                fallback = fallback or persona
                if persona.faction == filters.faction then fallback = persona; break end
            end
        end
        if fallback then guide = rating:GetGuideContext(selection.class, selection.spec, LEVELING_PHASE_KEY, level,
            fallback.name, fallback.faction) end
    end
    return guide
end

function UI:RenderLevelingTab(prepare)
    local selection = prepare and prepare.selection or self:GetSelection()
    local filters = prepare and prepare.filters or self.currentFilterPayload or self:BuildFilterPayload()
    local target = prepare or self.currentWorkspaceTarget
    if target then filters = target.filters end
    local level = target and target.level or BigBiSList:GetSelectedLevelingLevel()
    local player = BigBiSList:GetTooltipPlayerContext()
    local liveLevel = player and player.level or BigBiSList:GetDetectedPlayerLevel()
    local title = "Gear for Level " .. level .. (liveLevel and level ~= liveLevel and (" · You’re Level " .. liveLevel) or "")
    local rating = BigBiSList.ForeverGearRating
    local guide = self:GetLevelingGuideContext(selection, level, filters)
    if guide and rating:GetPackedGuide(guide) and self.RenderPackedGuide then
        if target and target.unified then guide = rating:PackagedGuideContext(guide) end
        self:RenderPackedGuide(guide, filters, title, prepare, target)
        return
    end
    if prepare then return end
    if self.HasIndexedGear and self:HasIndexedGear() then
        self:RenderEmpty("No Guide picks for this spec and level.")
        return
    end
    local summary = self:RequestLevelingGuideSummary(selection.class, selection.spec, level, filters)
    local groups, pending = self:GetLevelingBrowseGroups(selection, level, filters, summary)
    local journeyReady = summary and next(summary.slots) ~= nil
    if journeyReady and groups[1] and not groups[1].slot then journeyReady = false end
    local notes = {}
    if BigBiSList.isForever then
        local rules = (BigBiSListData or {}).leveling_availability_rules or {}
        local policy = (rules.spec_policies or {})[selection.class .. "/" .. selection.spec] or {}
        local seen = {}
        for _, slots in ipairs({rules.common_slots or {}, policy.slots or {}}) do
            for _, slot in ipairs(slots) do
                if not seen[slot] and (not filters.slots or next(filters.slots) == nil or filters.slots[slot]) then
                    seen[slot] = true
                    local availability = BigBiSList:GetLevelingSlotStatus(selection.class, selection.spec, level, slot, filters)
                    if availability.state == "no_useful_item" then notes[#notes+1] = slot .. ": " .. availability.reason end
                end
            end
        end
    end
    local emptyText = #notes > 0 and table.concat(notes, "\n\n") or "No gear matches this level and filters."
    if summary and summary.queued and not journeyReady then emptyText = "Finding gear across levels…" end
    if pending then
        if not self.renderModel or self.renderModel.contextKey ~= self:GetNavigationContextKey() then
            self:RenderEmpty(title .. "\n\nFinding gear for this level…")
        end
        return
    end
    if self:IsLevelingActivityView() then
        self:RenderLevelingActivities(groups, selection, level, filters, emptyText, title, journeyReady)
        return
    end
    if not groups then return end
    local rows = {}
    for _, group in ipairs(groups) do for _, row in ipairs(group.items) do rows[#rows+1] = row end end
    if #rows == 0 then
        self:RenderEmpty(BigBiSList.isForever and (title .. "\n\n" .. emptyText) or emptyText)
        return
    end
    self:RenderGroupedRows(rows, "leveling", self:GetViewState().groupBy or "slot", title, notes)
end

function UI:RenderPhaseTab()
    local selection = self:GetSelection()
    local filters = self.currentFilterPayload or self:BuildFilterPayload()
    self.currentOwned = filters.ownedItems
    if self:IsRaidTier() then return self:RenderRaidTier(selection, filters) end
    if self.RenderEndgamePage and self:RenderEndgamePage("phase", selection, filters) then return end
    local groups = self:RequestViewQuery("phase", function() return BigBiSList:GetPhaseRows(selection.class, selection.spec, selection.phase, filters) end)
    if not groups then return end
    local rows = {}
    for _, group in ipairs(groups) do
        for _, row in ipairs(group.items) do
            if not self.IsForeverBisCandidate or self:IsForeverBisCandidate(row, filters.faction or BigBiSList:GetPlayerFactionName()) then
                rows[#rows + 1] = row
            end
        end
    end
    if #rows == 0 then self:RenderEmpty("No recommendations match this phase and filters."); return end
    self:RenderGroupedRows(rows, "phase", self:GetListGrouping("By Slot", self:GetViewState()), "BiS List")
end

function UI:GetNextUpgradeActions(rows, target)
    if BigBiSList.isForever then
        local service = BigBiSList.ForeverGearRating
        local actions, seen = {}, {}
        local checkpoint = service:GetWorkCheckpoint()
        local live = BigBiSList:GetAvailabilityPhaseIndex(BigBiSList:GetCurrentPhaseKey())
        for _, row in ipairs(rows) do
            if checkpoint then checkpoint() end
            local swap = row.planner_swap
            local equipNow = swap and swap.equipNow and row.spec and BigBiSList:DetectPlayerSpec(row.class) == row.spec
            local gain = service and service:ReliableGain(equipNow and swap.equipSwap or swap)
            local key = row.variant_id or tostring(row.item_id)
            if gain and row.hasCurrent and not seen[key] then
                local priority, source, reason
                if equipNow then
                    priority, source, reason = 1, "In your bags", "Equip now"
                else
                    local route, access = self:GetSelectedAcquisitionRoute(row, target)
                    if route and route.source_type ~= "unknown" and not isReportedOnlyAccessOption(route)
                        and (access.status == "ready" or access.status == "ready_alternate") and optionIsPhaseAvailable(route, live) then
                        local quest = route.source and route.source.type == "quest" and self:GetAcquisitionQuestProgress(route.source)
                        if not quest or quest.state ~= "Prerequisite" then priority = quest and quest.turnIn and 2 or 3 end
                        reason = quest and self:GetQuestStepText(quest) or service:UpgradeSize(swap)
                        source = self:GetAccessOptionDisplayText(route) or accessSourceBadgeLabel(route)
                        local zone = trim(route.location_area or route.zone)
                        if zone ~= "" and not lower(source):find(lower(zone), 1, true) then source = (source or "") .. " · " .. zone end
                    end
                end
                if priority and (priority < 3 or service:RoundedGain(gain) > 0) then
                    seen[key] = true
                    if not equipNow then reason = reason .. " · " .. service:EstimateSwapPoints(gain) end
                    actions[#actions + 1] = {data = row, reason = BigBiSList.Widgets:GearIconText("upgradeArrow", reason),
                        source = source, priority = priority, gain = gain, key = key}
                end
            end
        end
        return service:SortInWork(actions, function(a, b)
            if a.priority ~= b.priority then return a.priority < b.priority end
            if a.gain ~= b.gain then return a.gain > b.gain end
            return a.key < b.key
        end, checkpoint)
    end
    local actions, shown = {}, {}
    for _, row in ipairs(rows) do
        if row.higher_rated and self:GetRowOwnershipState(row) == "bag" and not shown[row.item_id] then
            actions[#actions + 1] = { data = row, reason = UPGRADE_MODE_LABELS.higher_rated,
                source = OWNERSHIP_LABELS.bag }
            shown[row.item_id] = true
            if #actions == 3 then return actions end
        end
    end
    local livePhase = BigBiSList:GetCurrentPhaseKey()
    local liveIndex = BigBiSList:GetAvailabilityPhaseIndex(livePhase)
    for _, row in ipairs(rows) do
        if row.upgrade_candidate and row.hasCurrent and not shown[row.item_id] and self:GetRowOwnershipState(row) == "missing" then
            local route, access = self:GetSelectedAcquisitionRoute(row)
            if route and route.source_type ~= "unknown" and (access.status == "ready" or access.status == "ready_alternate")
                and not isReportedOnlyAccessOption(route) and optionIsPhaseAvailable(route, liveIndex) then
                local source = self:GetAccessOptionDisplayText(route) or accessSourceBadgeLabel(route) or ""
                local location = trim(route.location_area or route.zone)
                if location ~= "" and not lower(source):find(lower(location), 1, true) then
                    source = source ~= "" and (source .. " · " .. location) or location
                end
                actions[#actions + 1] = { data = row,
                    reason = row.reference_upgrade and UPGRADE_MODE_LABELS.higher_rated
                        or (row.reasons or {})[1] or row.rank_label, source = source }
                shown[row.item_id] = true
                if #actions == 3 then break end
            end
        end
    end
    return actions
end

function UI:PrepareRowTooltip(data, mode, current, background, target)
    if not background and self.PrioritizeGearRow then self:PrioritizeGearRow(data) end
    local readOnly = self:IsPassiveGearList(mode)
    if not (self.workspacePlan or readOnly and target) or not data or not data.item_id then return end
    if mode ~= "phase" then
        local swap = mode == "gear" and (data.gearAction or data.gearSwap) or data.planner_swap
        if swap then self:QueueGearAdvisory(data, mode, swap, true, current, nil, {swap = swap}, background) end
        return
    end
    local rating = BigBiSList.ForeverGearRating
    if readOnly and not rating:HasSavedAdvice() then return end
    local player = BigBiSList:GetTooltipPlayerContext()
    local owned = target and target.owned or self.currentOwned
    local selection = target and target.selection or self:GetSelection()
    if not owned or not player or player.class ~= selection.class then return end
    local recommendation = data.published_pick
    local prior = data.referenceTooltip
    if prior and prior.spec == selection.spec and prior.purpose == data.purposeLabel
        and prior.recommendation == recommendation and prior.current() then
        if prior.job and not background then prior.job.priority = 0 end
        return prior
    end
    local revision = BigBiSList.ForeverScoring.revision
    local state = {spec = selection.spec, purpose = data.purposeLabel, recommendation = recommendation}
    data.referenceTooltip = state
    state.current = function()
        return self:IsPreparationRequested() and current() and (not target or target.current())
            and self.currentOwned == owned and not self.ownershipUpdating and data.referenceTooltip == state
            and data.published_pick == recommendation and revision == BigBiSList.ForeverScoring.revision
    end
    state.job = rating:QueueWork(background and 2 or 0, function(step)
        local scope = rating:AdviceScope(owned, player)
        -- The tooltip adds authored evidence from the bound recommendation. The
        -- saved purpose lines describe only the personal swap in this slot.
        local key = rating:SavedInputKey("reference row", selection.class, selection.spec, selection.phase, data.purposeLabel, data.slot,
            data.item_id, data.item_link, data.variant_id or data.stat_rank and data.stat_rank.item and data.stat_rank.item.key
                or tostring(data.item_id), rating:SavedItemEffectKey(data.item_id, data.item_link))
        local saved = rating:ReadAdvice(owned, scope, key, state.current, step, data)
        if saved and saved.normal and saved.expanded then state.display = saved; return end
        if readOnly then return end
        local inputs = rating:BeginSavedInputCollection()
        local pending = {}
        state.view = self:GetLevelingGearView(data, mode, nil, nil, nil, target, pending)
        if not state.current() then return end
        local swap = state.view and state.view.swap
        local compared = swap and (swap.forecast or swap)
        local trace = compared and compared.comparisonTrace
        if trace and not data.slotRank and (rating:CanCompareAdvisory(trace.context) or player.level == 60 and trace.context.purpose) then
            self:QueueGearAdvisory(data, mode, swap, true, state.current, function()
                state.display = data.gearAdvisory and data.gearAdvisory.display
                if state.notify then state.notify() end
            end, state.view, background, key)
        elseif state.view and not state.view.updating and not next(pending) and not (compared and compared.status == "loading") then
            local widgets = BigBiSList.Widgets
            local normal, details = widgets:TooltipPresentation(), widgets:TooltipPresentation()
            if swap then rating:GetSwapExplanation(swap) end
            widgets:AddPurposeRows(normal, swap, state.view, false)
            widgets:AddPurposeRows(details, swap, state.view, true)
            state.display = {normal = normal.lines, expanded = details.lines}
            inputs.slots = data.slot and {[data.slot] = true} or {}
            for _, item in pairs(rating.catalog.observed or {}) do
                if inputs.slots[item.slot] and item.nativeFacts and item.statLink then
                    rating:TrackSavedNative({}, item.statLink, item.nativeFacts)
                end
            end
            if not (compared and compared.defenseUnconfirmed) then
                rating:SaveAdvice(owned, scope, key, state.display, inputs, state.current, step)
            end
        end
    end, state.current, function()
        if state.notify then state.notify() end
    end, false, function() state.job = nil end)
    rating:TagWork(state.job, readOnly and "saved list advice" or "reference row advice",
        background and "initial page preparation" or "hover", data.slot)
    if background then state.job.adviceBackground = true end
    return state
end

function UI:CreateNextUpgradeCard(parent, yOffset, action, row, height, skipTooltipPreparation)
    local widgets = BigBiSList.Widgets
    if not row then
        row = widgets:CreateItemRow(parent, height)
        row.iconButton = widgets:CreateIconButton(row, 34)
        row.nameText = widgets:CreateWrappedLabel(row, "", "GameFontNormal")
        row.identity = CreateFrame("Frame", nil, row)
        row.identity:EnableMouse(true)
        row.identity:SetScript("OnMouseUp", function(_, button)
            if UI:IsCurrentRenderFrame(row) then UI:HandleEntityGesture(row.boundData, row.boundMode, button, row) end
        end)
        row.identity:SetScript("OnEnter", function()
            if not UI:IsCurrentRenderFrame(row) then return end
            row:SetHovered(true)
            if row.boundEntityId then widgets:ShowBoundTooltip(row.iconButton) end
        end)
        row.identity:SetScript("OnLeave", function()
            row:SetHovered(false)
            widgets:HideTooltipFor(row.iconButton)
        end)
        row.reasonText = widgets:CreateLabel(row, "", "GameFontHighlightSmall")
        row.sourceText = widgets:CreateLabel(row, "", "GameFontHighlightSmall")
        row.sourceText:SetTextColor(0.66, 0.79, 0.86)
        row:SetScript("OnMouseUp", function(owner, mouse)
            if self:IsCurrentRenderFrame(owner) then self:HandleEntityGesture(owner.boundData, "planner", mouse, owner) end
        end)
        row.__bigBisManaged = true
    end
    local data = action.data
    local width = self:GetTableViewportWidth(parent, 760)
    row:SetParent(parent)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, yOffset)
    row:SetSize(width, height)
    row:Show()
    row.boundData, row.boundMode, row.boundEntityId = data, "planner", data.item_id
    row.identity:ClearAllPoints()
    row.identity:SetPoint("LEFT", row, "LEFT", 54, 14)
    row.identity:SetSize(math.max(1, width - 64), 16)
    row:SetSelected(self.selectedRowKey == self:GetRowKey(data, "planner") and self.selectedRowKey ~= nil)
    row:SetHovered(false)
    row.iconButton:SetPoint("LEFT", row, "LEFT", 10, 0)
    row.nameText:SetPoint("LEFT", row, "LEFT", 54, 14)
    row.reasonText:SetPoint("LEFT", row, "LEFT", 54, 0)
    row.sourceText:SetPoint("LEFT", row, "LEFT", 54, -14)
    local textWidth = math.max(1, width - 64)
    row.nameText:SetWidth(textWidth)
    self:SetItemButton(row.iconButton, data.item_id, row.nameText, data.name, data.item and data.item.quality, data, "planner")
    if not skipTooltipPreparation then
        self:PrepareRowTooltip(data, "planner", function()
            return row.boundData == data and row.iconButton.detailData == data and row:IsShown()
        end)
    end
    widgets:SetCellText(row.nameText, row.nameText.fullText or data.name, 1, 14, textWidth)
    local reason = action.reason and (data.slot .. " · " .. action.reason) or data.slot
    widgets:SetCellText(row.reasonText, reason, 1, 13, textWidth)
    widgets:SetCellText(row.sourceText, action.source, 1, 13, textWidth)
    return row
end

function UI:ToggleUpgradesView()
    self:BeginNavigationChange("filter")
    if self:IsPreparedBisList() then
        local state = self:GetViewState()
        state.availableNow = not state.availableNow
        self:RefreshListChoice("available-now", "presentation")
        return
    end
    self.upgradesView = self.upgradesView == "list" and "actions" or "list"
    self:Invalidate("presentation", "upgrade-view")
    self:ScheduleRefresh(nil, "upgrade-view")
end

function UI:RenderPlannerTab()
    local selection = self:GetSelection()
    local filters = self.currentFilterPayload or self:BuildFilterPayload()
    self.currentOwned = filters.ownedItems
    if self.RenderEndgamePage and self:RenderEndgamePage("planner", selection, filters) then return end
    local rows = self:RequestViewQuery("planner", function() return BigBiSList:GetPlannerRows(selection.class, selection.spec, selection.phase, filters) end)
    if not rows then return end
    if rows.statsPending then self:QueueStatLoads(rows.statsPending) end
    local actions = self:RequestViewQuery("planner-actions", function() return self:GetNextUpgradeActions(rows) end)
    if not actions then return end
    self:SetUpgradeActionsAvailable(#actions > 0)
    if #rows == 0 then self:RenderEmpty("No upgrade candidates match your gear and filters."); return end
    self:RenderListModel(self:BuildPlannerModel(rows, actions))
end

function UI:SetUpgradeActionsAvailable(hasActions)
    if self.hasNextUpgradeActions ~= hasActions then
        self.hasNextUpgradeActions = hasActions
        self:LayoutPrimaryControls()
    end
end

function UI:BuildPlannerModel(rows, actions, target)
    local upgradesView = target and target.upgradesView or not target and self.upgradesView
    if #actions > 0 and upgradesView ~= "list" then
        local model = self:NewListRenderModel()
        local height = (target and target.density or self:GetDensityMetrics()) == 40 and 54 or 64
        local checkpoint = BigBiSList.ForeverGearRating and BigBiSList.ForeverGearRating:GetWorkCheckpoint()
        for _, action in ipairs(actions) do
            if checkpoint then checkpoint() end
            self:AddListRenderEntry(model, { kind = "row", data = action.data, mode = "planner", nextAction = action,
                height = height, rowHeight = height })
            self:AddListGap(model)
        end
        model.rowCount = #actions
        return model
    end
    local state = target and target.state or self:GetViewState()
    local model = self:BuildGroupedModel(rows, "planner", self:GetListGrouping("Upgrades", state, rows.referenceOnly), "Upgrades", nil, target)
    model.referenceOnly = rows.referenceOnly
    return model
end

local PAPER_DOLL = {
    left = { "Head", "Neck", "Shoulder", "Back", "Chest", "Wrist" },
    right = { "Hands", "Waist", "Legs", "Feet", "Finger0", "Finger1", "Trinket0", "Trinket1" },
    weapons = { "MainHand", "OffHand", "Ranged" },
    filters = { Finger0 = "Rings", Finger1 = "Rings", Trinket0 = "Trinkets", Trinket1 = "Trinkets",
        MainHand = "Main Hand", OffHand = "Off Hand", Ranged = "Ranged/Relic" },
}

local function createPaperDollButton(parent, definition, label)
    local widgets = BigBiSList.Widgets
    local button = widgets:CreateTextButton(parent, label, 124, 30)
    if BigBiSList.isForever then widgets:UseSelectionUnderline(button) end
    local _, texture = getInventorySlotInfo(definition)
    button.slotTexture = texture
    button.slotKey = definition.key
    button.iconButton = widgets:CreateIconButton(button, 26)
    button.iconButton:EnableMouse(false)
    button.iconButton:SetPoint("LEFT", button, "LEFT", 5, 0)
    button.iconButton.icon:SetTexture(texture)
    button.label:ClearAllPoints()
    button.label:SetJustifyH("LEFT")
    button.label:SetPoint("LEFT", button.iconButton, "RIGHT", 6, 0)
    button.label:SetPoint("RIGHT", button, "RIGHT", -4, 0)
    return button
end

local function layoutPaperDoll(host, buttons, sideWidth, weaponWidth, size, gap, top, bottom)
    for index, keys in ipairs({ PAPER_DOLL.left, PAPER_DOLL.right }) do
        local point = index == 1 and "TOPLEFT" or "TOPRIGHT"
        local row = 0
        for _, key in ipairs(keys) do
            local button = buttons[key]
            if button then
                button:ClearAllPoints()
                button:SetPoint(point, host, point, 0, -top - row * (size + gap))
                button:SetSize(sideWidth, size)
                button.iconButton:SetSize(size - 6, size - 6)
                button.tileWidth, button.tileHeight = sideWidth, size
                row = row + 1
            end
        end
    end
    for index, key in ipairs(PAPER_DOLL.weapons) do
        local button = buttons[key]
        button:ClearAllPoints()
        button:SetPoint("BOTTOM", host, "BOTTOM", (index - 2) * (weaponWidth + gap), bottom or top)
        button:SetSize(weaponWidth, size)
        button.iconButton:SetSize(size - 6, size - 6)
        button.tileWidth, button.tileHeight = weaponWidth, size
    end
end

-- Slot filters describe families. A physical reference is separate and must
-- never change the legal pair selected by the comparison service.
function UI:ChooseCompactSlot(definition)
    self:BeginNavigationChange("filter")
    local slot = definition and (PAPER_DOLL.filters[definition.key] or definition.key)
    local filters = self:GetFilters()
    if slot and tableHasAnyEnabled(filters.slots) and not self:GetFocusedBrowseSlot() then
        filters.slots[slot] = true
    else
        filters.slots = slot and {[slot]=true} or {}
    end
    self.browseReferences = self.browseReferences or {}
    self.browseReferences[self:GetNavigationContextKey()] = definition
    if self:IsLevelingMode() then
        self.levelingSlotReference = definition and self:GetFocusedBrowseSlot() and
            {slotKey=definition.key, character=BigBiSList:GetCharacterDB()} or nil
    end
    self:RefreshListChoice("slot-filter")
end

function UI:CompactReference()
    local definition = self.browseReferences and self.browseReferences[self:GetNavigationContextKey()]
    local family = definition and (PAPER_DOLL.filters[definition.key] or definition.key)
    if family and self:GetFilters().slots and self:GetFilters().slots[family] then
        return definition
    end
end

function UI:WornSlotLabel(definition, reference)
    local label = definition.label:gsub("Finger", "Ring")
    if self.ownershipUpdating or not self.currentOwned then return label .. " · Checking gear" end
    local owned = reference or self.currentOwned
    local copy = owned.equippedSlots and owned.equippedSlots[definition.key]
    if not copy then
        local unread = owned.unreadableEquipmentSlots and owned.unreadableEquipmentSlots[definition.key]
        return label .. (unread and " · Unknown" or " · Empty")
    end
    local name = copy.item_link and copy.item_link:match("|h%[(.-)%]|h")
    local item = not name and BigBiSList:GetItemData(copy.item_id)
    local key = not (name or item) and BigBiSList.ForeverGearRating:NormalizeLink(copy.item_id,copy.item_link)
    local facts = key and BigBiSList.ForeverGearRating:GetPublishedFacts(key)
    return label .. " · " .. (name or item and item.name or facts and facts.name or "Item " .. copy.item_id)
end

function UI:CreateCompactGear()
    local widgets = BigBiSList.Widgets
    local gear = widgets:CreatePanel(nil, self.contentRegion, nil, nil, "InsetFrameTemplate")
    gear:Hide()
    gear.buttons = {}
    gear.all = widgets:CreateTextButton(gear,"All slots",84,26,function() self:ChooseCompactSlot(nil) end)
    local fallback = CreateFrame("Frame",nil,gear)
    fallback:SetPoint("TOPLEFT",gear,"TOPLEFT",97,-38)
    fallback:SetPoint("BOTTOMRIGHT",gear,"BOTTOMRIGHT",-97,66)
    fallback.portrait = fallback:CreateTexture(nil,"ARTWORK")
    fallback.portrait:SetSize(76,76)
    fallback.portrait:SetPoint("BOTTOM",fallback,"CENTER",0,2)
    fallback.label = widgets:CreateWrappedLabel(fallback,"","GameFontHighlightSmall")
    fallback.label:SetJustifyH("CENTER")
    fallback.label:SetPoint("TOP",fallback,"CENTER",0,-4)
    fallback.label:SetWidth(122)
    gear.fallback = fallback
    local ok, model = pcall(CreateFrame, "PlayerModel", nil, gear)
    if ok and model and model.SetUnit then
        model:EnableMouse(false)
        model:SetPoint("TOPLEFT",gear,"TOPLEFT",95,-34)
        model:SetPoint("BOTTOMRIGHT",gear,"BOTTOMRIGHT",-95,62)
        model:Hide()
        gear.model = model
    end
    gear:SetScript("OnShow",function() self:RefreshCompactModel(gear) end)
    gear:SetScript("OnHide",function()
        gear.binding = nil
        gear:UnregisterEvent("UNIT_MODEL_CHANGED")
        if gear.model then gear.model:Hide() end
    end)
    gear:SetScript("OnEvent",function(_,event,unit)
        if event~="UNIT_MODEL_CHANGED" or not BigBiSList.IsReadableValue(unit) or unit~="player" then return end
        local prior = gear.binding
        if not prior or prior.pending or not gear:IsVisible() then return end
        prior.pending=true
        local service=BigBiSList.ForeverGearRating
        local function active() return prior==gear.binding and gear:IsVisible() end
        local job=service:QueueWork(1,function()
            if active() then
                gear.binding=nil
                if not self.ownershipUpdating then self:RefreshCompactModel(gear) end
            end
        end,active)
        service:TagWork(job,"view layout","player appearance","bisList")
    end)
    gear.caption = widgets:CreateWrappedLabel(gear,"","GameFontNormalSmall")
    for _, definition in ipairs(BigBiSList:GetEquipmentSlotDefinitions()) do
        local slot = definition
        local button = widgets:CreateTextButton(gear,"",32,32,function() self:ChooseCompactSlot(slot) end)
        local _, texture = getInventorySlotInfo(slot)
        button.slotTexture = texture or "Interface\\Icons\\INV_Misc_QuestionMark"
        button.art = button:CreateTexture(nil,"ARTWORK")
        button.art:SetPoint("TOPLEFT",button,"TOPLEFT",3,-3)
        button.art:SetPoint("BOTTOMRIGHT",button,"BOTTOMRIGHT",-3,3)
        if slot.key:find("Finger") or slot.key:find("Trinket") then
            button.label:SetText(slot.label:sub(-1))
            button.label:SetJustifyH("RIGHT")
            button.label:SetJustifyV("BOTTOM")
        end
        widgets:UseSelectionUnderline(button)
        button.grade = widgets:CreateWrappedLabel(button,"","GameFontHighlightSmall")
        widgets:BindTooltip(button,function(_, tip)
            tip:SetText(self:WornSlotLabel(slot))
            tip:AddLine(gear.publisher .. " · " .. button.gradeText,1,.82,.28,true)
            if button.condition then tip:AddLine(button.condition,1,.94,.82,true) end
        end)
        gear.buttons[slot.key] = button
    end
    self.compactGear = gear
    return gear
end

-- Like the Camelot paper doll, invalidate on effective hide and bind on
-- show. Keep the static equipment and portrait until a model actually loads.
function UI:RefreshCompactModel(gear)
    local model, fallback = gear.model, gear.fallback
    if not gear:IsVisible() then return end
    if gear.strip or gear:GetHeight()<212 then
        gear.binding=nil
        gear:UnregisterEvent("UNIT_MODEL_CHANGED")
        if model then model:Hide() end
        fallback:Hide()
        return
    end
    local prior=gear.binding
    local slots=not self.ownershipUpdating and self.currentOwned and self.currentOwned.equippedSlots
    if slots and prior and prior.appearance==gear.appearance then return end
    local binding={appearance=gear.appearance}
    gear.binding=binding
    fallback:Show()
    fallback.portrait:SetShown(SetPortraitTexture and pcall(SetPortraitTexture,fallback.portrait,"player") or false)
    if not model or not slots then
        gear.binding=nil
        gear:UnregisterEvent("UNIT_MODEL_CHANGED")
        if model then model:Hide() end
        return
    end
    gear:RegisterUnitEvent("UNIT_MODEL_CHANGED","player")
    local function ready()
        if gear.binding~=binding or not model:IsVisible() then return end
        binding.loaded=true
        if binding.bound then
            if model.RefreshCamera then pcall(model.RefreshCamera,model) end
            fallback:Hide()
        end
    end
    model:Show()
    if not model:IsVisible() or model:GetWidth()<=0 or model:GetHeight()<=0 then
        gear.binding=nil
        model:Hide()
        return
    end
    pcall(model.SetScript,model,"OnModelLoaded",ready)
    local ok, result=pcall(model.SetUnit,model,"player",false)
    binding.bound=ok and BigBiSList.IsReadableValue(result) and result==true
    if not binding.bound then model:Hide(); return end
    if binding.loaded then ready()
    elseif model.GetModelFileID then
        local valid,file=pcall(model.GetModelFileID,model)
        if valid and BigBiSList.IsReadableValue(file) and type(file)=="number" and file>0 then ready() end
    end
end

function UI:LayoutCompactGear(top, strip)
    local gear = self.compactGear or self:CreateCompactGear()
    local reference = self:CompactReference()
    local owned = not self.ownershipUpdating and self.currentOwned
    local slots = owned and owned.equippedSlots or {}
    local definitions = BigBiSList:GetEquipmentSlotDefinitions()
    gear.strip = strip
    gear:ClearAllPoints()
    gear:SetPoint("TOPRIGHT",top,"BOTTOMRIGHT",0,-4)
    local height = (top:GetBottom() or 0) - (self.contentRegion:GetBottom() or 0) - 4
    if strip then
        gear:SetPoint("TOPLEFT",top,"BOTTOMLEFT",0,-4)
        gear:SetHeight(54)
    else
        gear:SetWidth(DETAILS_WIDTH)
        gear:SetPoint("BOTTOMRIGHT",self.contentRegion,"BOTTOMRIGHT")
    end
    local selection=self:GetSelection()
    local outfit=self:IsRaidTier() and self:GetRaidOutfit(selection)
    local leveling=self:IsLevelingMode()
    gear.publisher=leveling and ("Level "..BigBiSList:GetSelectedLevelingLevel().." preview")
        or self:IsRaidTier() and BigBiSList:GetRaidPublisher() or "Wowhead"
    local purpose,faction=self:GetBisPurpose(selection),BigBiSList:GetPlayerFactionName()
    if self:IsRaidTier() then purpose=self:GetRaidBrowsePurpose(selection) end
    local filtered=tableHasAnyEnabled(self:GetFilters().slots)
    gear.all:SetShown(not not filtered)
    gear.all:ClearAllPoints()
    gear.all:SetPoint("TOPLEFT",gear,"TOPLEFT",5,strip and -9 or -4)
    gear.caption:ClearAllPoints()
    gear.caption:SetPoint("TOPLEFT",gear,"TOPLEFT",filtered and 94 or 8,-4)
    gear.caption:SetPoint("TOPRIGHT",gear,"TOPRIGHT",strip and -5 or -97,-4)
    gear.caption:SetHeight(27)
    gear.caption:SetText("Equipped · " .. gear.publisher .. (outfit and " outfit" or ""))
    gear.caption:Show()
    local offset=filtered and 94 or 4
    if strip then
        gear.caption:ClearAllPoints()
        gear.caption:SetPoint("LEFT",gear,"LEFT",offset,0)
        gear.caption:SetWidth(74)
        local inspected = reference and reference.label:gsub("^Finger","Ring")
        gear.caption:SetText(inspected and ("Inspecting\n"..inspected)
            or leveling and ("Equipped\nLevel "..BigBiSList:GetSelectedLevelingLevel())
            or "Equipped\n"..gear.publisher)
        offset=offset+76
    end
    local pitch=(self.body:GetWidth()-offset-4)/#definitions
    local size=strip and 24 or math.max(19,math.min(36,math.floor((height-58)/8)-2))
    local worn,ranked,unknown,links=0,0,0,{}
    for index, slot in ipairs(definitions) do
        local button = gear.buttons[slot.key]
        local copy = slots[slot.key]
        local texture = copy and BigBiSList.Widgets:GetStaticItemAppearance(copy.item_id)
        button.art:SetTexture(texture or button.slotTexture)
        button:SetSelected(reference==slot)
        button:ClearAllPoints()
        button:SetSize(size,size)
        local label,claim,ordinal=self:WornGuideGrade(slot,copy,selection,purpose,outfit,faction)
        links[index]=copy and copy.item_link or "-"
        local published=claim and (label==claim.guide_rank or label==claim.grade)
        local order=ordinal
        local rank=order and ("#"..order.." ") or ""
        if published then label=BigBiSList.Widgets:GuideGradeLabel(label) end
        local warning=claim and (label=="Conditional" or label=="Unverified")
        local gradeName=warning and BigBiSList.Widgets:GuideGradeLabel(claim.guide_rank or claim.grade or "Depends")
        button.gradeText=published and rank..label or warning and rank..gradeName.." · "..label or label
        button.condition=claim and claim.condition
        if label=="Unknown" then unknown=unknown+1 end
        if button:IsVisible() and GameTooltip and GameTooltip:IsShown() and GameTooltip:IsOwned(button) then
            BigBiSList.Widgets:ShowBoundTooltip(button)
        end
        if copy then worn=worn+1 end
        local grade=button.grade
        grade:ClearAllPoints()
        grade:SetJustifyH("CENTER")
        local width=strip and pitch-2 or 54
        if strip then
            button:SetPoint("TOPLEFT",gear,"TOPLEFT",offset+(index-.5)*pitch-size/2,-2)
            grade:SetPoint("TOP",button,"BOTTOM",0,-1)
        elseif index<=14 then
            local left=index<=7
            local side=left and "TOPLEFT" or "TOPRIGHT"
            button:SetPoint(side,gear,side,left and 5 or -5,-34-((index-1)%7)*(size+2))
            grade:SetPoint(left and "LEFT" or "RIGHT",button,left and "RIGHT" or "LEFT",left and 1 or -1,0)
        else
            button:SetPoint("BOTTOM",gear,"BOTTOM",(index-16)*68,18)
            grade:SetPoint("TOP",button,"BOTTOM",0,-1)
        end
        grade:SetWidth(width)
        if published then ranked=ranked+1 end
        if published or warning then
            local _,r,g,b=BigBiSList.Widgets:PublishedGuideRank(claim)
            grade:SetTextColor(r,g,b)
        else grade:SetTextColor(.84,.82,.76) end
        local display=warning and gradeName or label
        if warning then display=display:match("^(.-) %- ") or display end
        if display=="Unranked" then display="No rank" end
        if display=="BiS Defensive" then display="BiS\nDefense"
        elseif display=="BiS Offensive" then display="BiS\nOffense"
        elseif display=="Alternative BiS" then display="Near BiS" end
        local prefix=(published or warning) and rank or ""
        local qualifier=warning and display~="Alternative" and "*" or ""
        grade:SetText(prefix..display..qualifier)
        if grade:GetStringWidth()>width and order and not display:find("\n") then
            grade:SetText("#"..order..qualifier.."\n"..display)
        end
    end
    if not gear.reference then
        gear.reference=BigBiSList.Widgets:CreateWrappedLabel(gear,"","GameFontHighlightSmall")
        gear.reference:SetJustifyH("CENTER")
        gear.reference:SetPoint("BOTTOM",gear,"BOTTOM",0,60)
    end
    gear.reference:SetShown(not strip and reference~=nil)
    if reference and not strip then
        gear.reference:SetWidth(218)
        local button=gear.buttons[reference.key]
        BigBiSList.Widgets:SetCellText(gear.reference,self:WornSlotLabel(reference).." · "..button.gradeText,2,13,218)
    end
    if gear.model then gear.model:SetPoint("BOTTOMRIGHT",gear,"BOTTOMRIGHT",-95,reference and 89 or 62) end
    gear.appearance=owned and table.concat(links,"/") or nil
    if self.browseFocus and self.browseFocus.group=="gear" then self.browseFocus:Resolve() end
    local portraitSize=math.min(76,math.max(28,math.floor((height-100)/2)-4))
    gear.fallback.portrait:SetSize(portraitSize,portraitSize)
    local summary=not owned and "Checking gear" or unknown>0 and unknown.." unknown slots"
        or worn.." equipped\n"..(leveling and "Leveling" or outfit and "Outfit view" or ranked.." ranked")
    gear.fallback.label:SetText(summary)
    gear:Show()
    self:RefreshCompactModel(gear)
    return gear
end

function UI:GetFocusedBrowseSlot(target)
    local view = self:GetViewKey(target and target.tab)
    if view ~= "bisList" and view ~= "gearGuide" then return nil end
    local slot
    local filters = target and target.filters or self:GetFilters()
    for key, enabled in pairs(filters.slots or {}) do
        if enabled then
            if slot then return nil end
            slot = key
        end
    end
    return slot == "Ring" and "Rings" or (slot == "Trinket" and "Trinkets" or slot)
end

function UI:CreateSlotPicker()
    local widgets = BigBiSList.Widgets
    local overlay = CreateFrame("Frame", nil, self.body)
    overlay:SetAllPoints()
    overlay:SetFrameLevel(self.body:GetFrameLevel() + 12)
    local popup = widgets:CreatePanel(nil, overlay, { 0.055, 0.055, 0.068, 1 })
    popup:EnableMouse(true)
    popup.slots = {}
    popup.host = CreateFrame("Frame", nil, popup)
    popup.host:SetPoint("TOPLEFT", popup, "TOPLEFT", 10, -42)
    popup.host:SetPoint("BOTTOMRIGHT", popup, "BOTTOMRIGHT", -10, 10)
    popup.allButton = widgets:CreateTextButton(popup, "All slots", 94, 26, function()
        self:SetFilter("slots", {})
    end)
    if BigBiSList.isForever then widgets:UseSelectionUnderline(popup.allButton) end
    popup.allButton:SetPoint("TOPLEFT", popup, "TOPLEFT", 10, -8)
    local labels, added = self:GetSlotFilterLabels(), {}
    for _, definition in ipairs(BigBiSList:GetEquipmentSlotDefinitions()) do
        local key = PAPER_DOLL.filters[definition.key] or definition.key
        if not added[key] then
            local button = createPaperDollButton(popup.host, definition, labels[key] or definition.label)
            button.filterKey = key
            if BigBiSList.isForever then
                button.check = button.iconButton:CreateTexture(nil,"OVERLAY")
                button.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
                button.check:SetAllPoints(button.iconButton)
                button.check:Hide()
            end
            button:SetScript("OnClick", function(owner)
                if owner:IsVisible() then self:ToggleSlot(owner.filterKey) end
            end)
            popup.slots[definition.key] = button
            added[key] = true
        end
    end
    overlay.popup = popup
    if BigBiSList.isForever then
        if Menu and Menu.GetManager and MenuUtil and MenuUtil.CreateRootMenuDescription
            and MenuStyleMixin and CreateFromMixins and CreateAnchor then
            -- WoW's menu manager can dismiss the picker without adding a handler
            -- to the shared Escape dispatcher, which also stops protected casts.
            overlay.menuStyle = CreateFromMixins(MenuStyleMixin)
            overlay.menuStyle.Generate = function() end
            self.slotPickerButton.HandlesGlobalMouseEvent = function(_, button, event)
                return event == "GLOBAL_MOUSE_DOWN" and (button == "LeftButton" or button == "RightButton")
            end
        end
        overlay:SetScript("OnShow", function(frame)
            if not frame.menuStyle then frame:RegisterEvent("GLOBAL_MOUSE_DOWN") end
        end)
        overlay:SetScript("OnHide", function(frame)
            if not frame.menuStyle then frame:UnregisterEvent("GLOBAL_MOUSE_DOWN") end
            self.slotPickerButton:SetSelected(false)
        end)
        overlay:SetScript("OnEvent", function(_, _, button)
            local opener = self.slotPickerButton
            if (button == "LeftButton" or button == "RightButton")
                and not (opener.IsMouseOver and opener:IsMouseOver())
                and not (popup.IsMouseOver and popup:IsMouseOver()) then self:SetSlotPickerOpen(false) end
        end)
    end
    overlay:Hide()
    self.slotPickerOverlay = overlay
end

function UI:OpenSlotPickerMenu(overlay)
    local popup = overlay.popup
    if not popup.layoutWidth then return false end
    local description = MenuUtil.CreateRootMenuDescription(overlay.menuStyle)
    description:CreateFrame():AddInitializer(function(frame)
        popup:SetParent(frame)
        popup:ClearAllPoints()
        popup:SetAllPoints(frame)
        popup:SetFrameLevel(frame:GetFrameLevel() + 1)
        return popup.layoutWidth, popup.layoutHeight
    end)
    local menu = Menu.GetManager():OpenMenu(self.slotPickerButton, description, CreateAnchor(popup:GetPoint()))
    if not menu then return false end
    overlay.menu = menu
    menu:SetClosedCallback(function()
        overlay.menu = nil
        overlay:Hide()
        popup:ClearAllPoints()
        popup:SetParent(overlay)
        popup:SetFrameLevel(overlay:GetFrameLevel() + 1)
    end)
    return true
end

function UI:LayoutSlotPicker()
    local overlay = self.slotPickerOverlay
    if not overlay or not overlay:IsShown() then return end
    local popup, button = overlay.popup, self.slotPickerButton
    local width, height = overlay:GetWidth(), overlay:GetHeight()
    if width < 180 or height < 128 then return end
    local popupWidth = math.min(366, width)
    local popupHeight = math.min(276, height)
    local left = clamp((button:GetLeft() or 0) - (overlay:GetLeft() or 0), 0, width - popupWidth)
    local top = clamp((overlay:GetTop() or 0) - (button:GetBottom() or 0) + 4, 0, height - popupHeight)
    local sizeChanged = popup.layoutWidth ~= popupWidth or popup.layoutHeight ~= popupHeight
    popup.layoutWidth, popup.layoutHeight = popupWidth, popupHeight
    if overlay.menu then
        overlay.menu:ClearAllPoints()
        overlay.menu:SetPoint("TOPLEFT", overlay, "TOPLEFT", left, -top)
        if sizeChanged then overlay.menu:ReinitializeAll() end
    else
        popup:ClearAllPoints()
        popup:SetPoint("TOPLEFT", overlay, "TOPLEFT", left, -top)
        popup:SetSize(popupWidth, popupHeight)
    end
    local slotHeight = math.min(28, math.floor((popupHeight - 52 - 6 * 4) / 7))
    local sideWidth = math.min(126, math.floor((popupWidth - 24) / 2))
    local weaponWidth = math.floor((popupWidth - 28) / 3)
    layoutPaperDoll(popup.host, popup.slots, sideWidth, weaponWidth, slotHeight, 4, 0)
end

function UI:RefreshSlotPickerSelection()
    local overlay = self.slotPickerOverlay
    if not overlay or not overlay:IsShown() then return end
    local filters = self:GetFilters()
    local popup = overlay.popup
    popup.allButton:SetSelected(not tableHasAnyEnabled(filters.slots))
    for _, button in pairs(popup.slots) do
        button:SetSelected(filters.slots and filters.slots[button.filterKey])
        if button.check then button.check:SetShown(button.selected) end
    end
end

function UI:SetSlotPickerOpen(open)
    if not open then
        local overlay = self.slotPickerOverlay
        if overlay then
            if overlay.menu then overlay.menu:Close() end
            overlay:Hide()
        end
        if self.slotPickerButton then self.slotPickerButton:SetSelected(false) end
        return
    end
    if not self.slotPickerButton or not self.slotPickerButton:IsVisible() then return end
    if self.filterDrawerOpen then self:SetFilterDrawerOpen(false) end
    BigBiSList.Widgets:CloseDropdownMenus()
    if not self.slotPickerOverlay then self:CreateSlotPicker() end
    local overlay = self.slotPickerOverlay
    overlay:Show()
    self:LayoutSlotPicker()
    if overlay.menuStyle and not overlay.menu and not self:OpenSlotPickerMenu(overlay) then
        overlay:Hide()
        return
    end
    self.slotPickerButton:SetSelected(true)
    self:RefreshSlotPickerSelection()
end

local function populateSlotContext(self, frame)
    local widgets = BigBiSList.Widgets
    frame.label = widgets:CreateLabel(frame, "Equipped")
    frame.label:SetPoint("LEFT", frame, "LEFT", 8, 0)
    frame.compareButton = widgets:CreateTextButton(frame, "Compare slot", 100, 26, function(button)
        if not button:IsVisible() then return end
        local data = frame.reference or frame.items[1].data
        if BigBiSList.isForever and data and data.slotKey then
            self:OpenSlotComparison(data, "gear", true)
        else
            self:OpenSlotComparison(frame.slot, "phase")
        end
    end)
    frame.compareButton:SetPoint("RIGHT", frame, "RIGHT", -4, 0)
    frame.items = {}
    for index = 1, 2 do
        local item = CreateFrame("Frame", nil, frame)
        item:SetHeight(28)
        item:EnableMouse(true)
        item.iconButton = widgets:CreateIconButton(item, 22)
        item.iconButton:EnableMouse(false)
        item.iconButton:SetPoint("LEFT")
        item.name = widgets:CreateLabel(item, "", "GameFontHighlightSmall")
        item.name:SetPoint("LEFT", item.iconButton, "RIGHT", 5, 0)
        widgets:BindTooltip(item, function(owner, tooltip)
            if owner.iconButton.itemLink then tooltip:SetHyperlink(owner.iconButton.itemLink)
            elseif owner.data then tooltip:SetText(owner.data.name) end
        end)
        frame.items[index] = item
    end
end

function UI:GetLevelingReferenceSlot(target)
    local reference = self.levelingSlotReference
    if not reference or (not target and (self:GetViewKey() ~= "gearGuide" or not self:IsLevelingMode())) then return nil end
    local slot = reference.slotKey
    if reference.character == BigBiSList:GetCharacterDB() and (PAPER_DOLL.filters[slot] or slot) == self:GetFocusedBrowseSlot(target) then
        return slot
    end
    if not target then self.levelingSlotReference = nil end
end

function UI:RefreshSlotContext()
    local frame, slot = self.slotContextFrame, self:GetFocusedBrowseSlot()
    if BigBiSList.isForever and self:GetViewKey() == "bisList" and self:GetEffectivePhaseKey() == "PR" then slot = nil end
    if not slot then
        frame.reference, frame.slot = nil, nil
        frame:Hide()
        return false
    end
    local referenceSlot = self:GetLevelingReferenceSlot()
    local selection = self:GetSelection()
    local contexts = self.currentOwned
        and BigBiSList:GetEquipmentComparisonContexts(selection.class, selection.spec, self:GetEffectivePhaseKey(), self.currentOwned, referenceSlot or slot)
        or {}
    frame.reference = referenceSlot and contexts[1] or nil
    frame:SetShown(#contexts > 0)
    if #contexts == 0 then return false end
    if not frame.compareButton then populateSlotContext(self, frame) end
    frame.slot = slot
    frame.label:SetText(frame.reference and frame.reference.slot or "Equipped")
    local paired = self:IsRaidTier() and #contexts==2 and self:CompactReference()
    local compare = (BigBiSList.isForever or not self:IsLevelingMode()) and self.OpenSlotComparison ~= nil
    if self:IsRaidTier() and self:GetViewState().groupBy=="slot" and self:CompactReference()
        and not self:GetRaidOutfit(selection) then compare=false end
    frame.compareButton:SetShown(compare)
    local width = self.contentRegion:GetWidth()
    local labelWidth = math.max(68, math.ceil(frame.label:GetStringWidth()) + 17)
    local itemWidth = math.max(28, math.floor((width - labelWidth - 5 - (compare and 109 or 0)) / #contexts))
    for index, item in ipairs(frame.items) do
        local data = contexts[index]
        item.data = data
        item:SetShown(data ~= nil)
        if data then
            item:SetWidth(itemWidth)
            item:SetPoint("LEFT", frame, "LEFT", labelWidth + (index - 1) * itemWidth, 0)
            item.iconButton:SetShown(data.item_id ~= nil)
            if data.item_id then
                self:SetItemButton(item.iconButton, data.item_id, item.name, data.name, nil, data, "gear", self.drawingBrowseDisplay)
            else
                self:ResetEntityButton(item.iconButton, item.name, data.name)
                item.name:SetTextColor(0.76, 0.76, 0.80)
            end
            item.name:SetPoint("LEFT", item, "LEFT", data.item_id and 27 or 0, 0)
            local title=item.name.fullText or data.name
            if paired then title=data.slot:gsub("^Finger","Ring").." · "..title end
            BigBiSList.Widgets:SetCellText(item.name, title, 1, 13, math.max(1, itemWidth - (data.item_id and 33 or 6)))
        end
    end
    return true
end

function UI:FindGearSlotUpgrades(data)
    if not data or data.disabledReason then return end
    local target = self:IsLevelingMode() and "Gear Guide" or "Upgrades"
    local slot = PAPER_DOLL.filters[data.slotKey] or data.slotKey
    if target == "Upgrades" then
        self.upgradesView = "list"
        if BigBiSList.isForever then
            target = "By Slot"
            self:GetViewState(target).availableNow = false
        end
    elseif BigBiSList.isForever then
        self.levelingActivity = nil
        self:GetViewState(target).availableNow = false
        self.levelingSlotReference = {slotKey = data.slotKey, character = BigBiSList:GetCharacterDB()}
    end
    if BigBiSList.isForever then
        local filters, state = self:GetFilters(target), self:GetViewState(target)
        self.searchSerial = (self.searchSerial or 0) + 1
        filters.search, filters.searchText = "", nil
        state.newOnly = false
        if not self:IsLevelingMode() then state.groupBy = "slot" end
        self.dungeonFocus = nil
    end
    self:GetFilters(target).slots = { [slot] = true }
    self:SetTab(target, "equipment-upgrades")
end

local function gearLabelWidth(label, text)
    label:SetWidth(0)
    label:SetWordWrap(false)
    label:SetText(text)
    return math.ceil(label:GetStringWidth()) + 2
end

local function layoutGearSlotText(button)
    local data = button.gearData
    if not data then return end
    local widgets = BigBiSList.Widgets
    local occupied = data.item_id ~= nil
    local height = button.tileHeight or button:GetHeight()
    local iconWidth = button.tileHeight and height - 6 or button.iconButton:GetWidth()
    local width = math.max(1, (button.tileWidth or button:GetWidth()) - iconWidth - 15)
    local twoLines = height >= 27 and width >= 24
    local nameHeight = math.min(14, height)
    local nameY = twoLines and 6.5 or 0
    local service, placement = BigBiSList.ForeverGearRating, data.stat_rank
    local rankColor = RANK_COLORS[data.display_rank_kind]
    local badge = button.guideBadge
    if BigBiSList.isForever then
        local name = button.itemName
        name:SetPoint("LEFT", button.iconButton, "RIGHT", 6, nameY)
        name.guideBounds = true
        local nameWidth = width
        if badge then
            badge:SetShown(data.equipped_bis == true)
            if data.equipped_bis then
                badge:SetPoint("RIGHT", button, "RIGHT", -4, nameY)
                widgets:SetCellText(badge, "BiS", 1, 12, 22)
                badge:SetTextColor(unpack(widgets.Theme.bisRank))
                nameWidth = math.max(1, width - 28)
            end
        end
        widgets:SetCellText(name, name.fullText or data.name, 1, nameHeight, nameWidth)
        local advice = data.gearAdvice
        if twoLines and advice then
            button.label:ClearAllPoints()
            button.label:SetPoint("LEFT", button.iconButton, "RIGHT", 6, -(nameHeight + 1) / 2)
            widgets:SetCellText(button.label, advice.tileAction or advice.today, 1, 12, width)
            button.label:SetTextColor(widgets:RecommendationColor(advice, advice.swap))
        end
        button.label:SetShown(twoLines and advice ~= nil)
        button.rating:Hide()
        button.stateIcon:SetShown(data.disabledReason ~= nil)
        return
    end
    local nameWidth = width
    if badge then
        badge:SetShown(occupied and data.guide_badge ~= nil)
        if badge:IsShown() then
            local text = data.guide_badge
            local badgeWidth = gearLabelWidth(badge, text)
            local nameReserve = math.min(72, math.floor(width * 0.45))
            if not data.equipped_bis and not data.leveling and not data.historical_only and badgeWidth > width - nameReserve - 6 then
                text = "Guide note"
                badgeWidth = gearLabelWidth(badge, text)
            end
            badge:SetPoint("RIGHT", button, "RIGHT", -4, nameY)
            widgets:SetCellText(badge, text, 1, 12, math.min(badgeWidth, width))
            local color = widgets.Theme.bisRank
            if not data.equipped_bis and rankColor then
                badge:SetTextColor(rankColor[5], rankColor[6], rankColor[7])
            else
                badge:SetTextColor(unpack(color))
            end
            nameWidth = math.max(1, width - badgeWidth - 6)
        end
    end
    local name = button.itemName
    name:SetPoint("LEFT", button.iconButton, "RIGHT", 6, nameY)
    widgets:SetCellText(name, name.fullText or data.slot, 1, nameHeight, nameWidth)
    button.label:SetShown(twoLines and occupied)
    button.rating:SetShown(twoLines)
    button.stateIcon:SetShown(data.disabledReason ~= nil)
    local tier = twoLines and placement and placement.tier
    if not twoLines then return end

    local rating = data.overlay
    local view = (occupied or data.gearAction) and UI:GetLevelingGearView(data, "gear")
    if view then
        rating = view.tone == "loss" and widgets:GearAdviceText(view) or view.strength or widgets:GearAdviceText(view) or "Gear comparison unavailable"
        if view.grade then tier = view.grade > 0 and {quality = view.grade} or nil end
    elseif occupied and badge then
        rating = service:Label(placement, nil, true)
    elseif occupied and data.bestUse then
        rating = data.display_rank_label or rating
    end
    if tier then
        button.rating:SetTextColor(widgets:GetRankColor(tier.quality))
    elseif not badge and occupied and rankColor and data.display_rank_kind ~= "missing" then
        button.rating:SetTextColor(rankColor[5], rankColor[6], rankColor[7])
    else
        button.rating:SetTextColor(unpack(placement and placement.rank and placement.total > 1 and widgets.Theme.text or widgets.Theme.muted))
    end
    local metaY = -(nameHeight + 1) / 2
    button.rating:ClearAllPoints()
    if view and view.tileAction then
        button.label:Show()
        local action = view.today
        if gearLabelWidth(button.label, action) > width then action = view.tileAction end
        if gearLabelWidth(button.label, action) > width then action = action:match("^%S+") end
        local actionWidth = gearLabelWidth(button.label, action)
        local room = width - actionWidth - 8
        local standing = view.strength
        if not standing or gearLabelWidth(button.rating, standing) > room then standing = view.compact end
        local showRank = standing and gearLabelWidth(button.rating, standing) <= room
        button.label:ClearAllPoints()
        button.label:SetPoint("LEFT", button.iconButton, "RIGHT", 6, metaY)
        widgets:SetCellText(button.label, action, 1, 12, showRank and actionWidth or width)
        button.label:SetTextColor(widgets:RecommendationColor(view, view.swap))
        button.rating:SetShown(showRank and true or false)
        if showRank then
            button.rating:SetJustifyH("RIGHT")
            button.rating:SetPoint("RIGHT", button, "RIGHT", -4, metaY)
            widgets:SetCellText(button.rating, standing, 1, 12, room)
        end
        return
    end
    if occupied then
        local ratingWidth = gearLabelWidth(button.rating, rating)
        local ratingLimit = math.floor(width * 0.65)
        if badge then
            local slotWidth = gearLabelWidth(button.label, data.slot)
            local available = width - 6
            if not view and placement and placement.rank and placement.total > 1 and ratingWidth > available - slotWidth then
                rating = service:Label(placement, "compact", true)
                ratingWidth = gearLabelWidth(button.rating, rating)
            end
            ratingLimit = available - math.min(slotWidth, 24)
            if not view and placement and placement.score_percent and ratingWidth < available - slotWidth then
                local label = rating .. " · " .. placement.score_percent .. "%"
                local labelWidth = gearLabelWidth(button.rating, label)
                if labelWidth <= available - slotWidth then rating, ratingWidth = label, labelWidth end
            end
        end
        if view and view.compact and ratingWidth > ratingLimit then
            rating = view.compact
            ratingWidth = gearLabelWidth(button.rating, rating)
        end
        ratingWidth = math.max(1, math.min(ratingWidth, ratingLimit))
        button.rating:SetJustifyH("RIGHT")
        button.rating:SetPoint("RIGHT", button, "RIGHT", -4, metaY)
        widgets:SetCellText(button.rating, rating, 1, 12, ratingWidth)
        button.label:SetPoint("LEFT", button.iconButton, "RIGHT", 6, metaY)
        widgets:SetCellText(button.label, data.slot, 1, 12, width - ratingWidth - 6)
    else
        button.rating:SetJustifyH("LEFT")
        button.rating:SetPoint("LEFT", button.iconButton, "RIGHT", 6, metaY)
        widgets:SetCellText(button.rating, rating, 1, 12, width)
    end
end

local function layoutGearSummaryText(summary)
    local name, rating = summary.itemName, summary.rating
    name:SetHeight(0)
    name:SetText(name.fullText or "")
    name:SetHeight(math.max(14, name:GetStringHeight() or 0))
    local height = 8 + summary.slot:GetHeight() + 3 + name:GetHeight() + 8 + summary.findButton:GetHeight() + 8
    if summary.statCompare and summary.statCompare:IsShown() then height = height + 34 end
    if rating:IsShown() then
        rating:SetHeight(0)
        rating:SetHeight(math.max(13, rating:GetStringHeight() or 0))
        height = height + 3 + rating:GetHeight()
    end
    if height ~= summary:GetHeight() then
        summary:SetHeight(height)
        UI:RefreshGearPreview()
    end
end

-- Store identities, never computed stats or conclusions. Revalidation belongs
-- to the consumer and always uses the current complete inventory.
function UI:CaptureGearReference(owned, player, spec)
    if not owned or not player or not spec or self.ownershipUpdating or self.equipmentSwap
        or owned.equippedOnly or owned.inventoryIncomplete or owned.bagsIncomplete then return end
    local ok, observed = pcall(GetServerTime)
    if not ok or not BigBiSList.IsReadableValue(observed) or type(observed) ~= "number" or not (observed > 0) then return end
    local slots = {}
    for _, definition in ipairs(BigBiSList:GetEquipmentSlotDefinitions()) do
        local key = definition.key
        local entry = owned.equippedSlots[key]
        if key == "OffHand" and owned.equippedTwoHand then
            if entry then return end
        else
            if not entry or not entry.guid or entry.guid == "" or not entry.item_link
                or tonumber(entry.item_link:match("item:(%d+)")) ~= entry.item_id then return end
            slots[key] = {id=entry.item_id, guid=entry.guid,
                link=BigBiSList.ForeverGearRating:GetOwnedCopyKey(entry.item_id, entry.item_link)}
        end
    end
    return {spec=spec, class=player.class, observed=observed, slots=slots}
end

function UI:ChangeGearReference(player, spec, record, auto)
    local char = player.character
    if type(char.gearReferences) ~= "table" then char.gearReferences = {} end
    local records = char.gearReferences[spec]
    if type(records) ~= "table" then records = {} end
    if record then
        if auto then records.lastWorn = record else records.explicit = record end
        char.gearReferences[spec] = records
    else
        char.gearReferences[spec] = nil
    end
    -- Remembering the active set cannot affect current answers. A manual
    -- rebind must retire even in-flight storage and held-copy projections.
    if auto then
        self:RefreshReferenceButtons()
        return
    end
    BigBiSList:RefreshTooltipPlayerContext()
    self:RefreshReferenceButtons()
    if player.spec ~= spec then
        for _, context in pairs(BigBiSList.ForeverGearRating.contexts or {}) do
            if context.class == player.class and context.spec == spec then
                context.heldComparisons, context.displayComparisons = nil, nil
                context.lastTooltip, context.referenceContext = nil, nil
            end
        end
        self:Invalidate("query", "gear reference")
        self:ScheduleRefresh(nil, "gear reference")
    end
    if BigBiSList.ScheduleItemTooltipRefresh then BigBiSList:ScheduleItemTooltipRefresh() end
end

function UI:ScheduleWornReference(owned)
    if not BigBiSList.isForever or not owned or owned.inventoryIncomplete or not C_Timer or not C_Timer.After
        or not owned.equippedSlots or not owned.equippedSlots.Head or not owned.equippedSlots.Head.guid then return end
    local player = BigBiSList:GetTooltipPlayerContext()
    if not player or not player.spec or player.spec ~= BigBiSList:DetectPlayerSpec(player.class) then return end
    local spec, char = player.spec, player.character
    local pending = {}
    self.pendingWornReference = pending
    C_Timer.After(2, function()
        if self.pendingWornReference ~= pending then return end
        self.pendingWornReference = nil
        local current = BigBiSList:GetTooltipPlayerContext()
        if self.currentOwned ~= owned or self.ownershipCheck or not current or current.spec ~= spec
            or current.character ~= char or BigBiSList:DetectPlayerSpec(player.class) ~= spec then return end
        local record = self:CaptureGearReference(owned, current, spec)
        if not record then return end
        local rating = BigBiSList.ForeverGearRating
        local signature = rating:SavedInputKey(record.slots)
        -- A talent switch alone does not turn the same gear into a second set.
        for _, records in pairs(type(char.gearReferences) == "table" and char.gearReferences or {}) do
            local worn = type(records) == "table" and records.lastWorn
            if type(worn) == "table" and rating:SavedInputKey(worn.slots) == signature then return end
        end
        self:ChangeGearReference(current, spec, record, true)
    end)
end

function UI:ManageGearReference(clear)
    local player, selection = BigBiSList:GetTooltipPlayerContext(), self:GetSelection()
    if not player or player.class ~= selection.class then return end
    local record = not clear and self:CaptureGearReference(self.currentOwned,player,selection.spec)
    if not clear then
        if not record then return end
        local rating = BigBiSList.ForeverGearRating
        local context = rating:GetContext(player.class,selection.spec,player.phase,player.level,self.currentOwned)
        if not context or not rating:ResolveGearReference(context,record) then
            self.gearFrame.preview.referenceStatus:SetText("Check gear and requirements")
            return
        end
    end
    self:ChangeGearReference(player,selection.spec,record or nil)
end

function UI:RefreshReferenceButtons()
    local preview = self.gearFrame and self.gearFrame.preview
    if not preview or not preview.saveReference then return end
    local player, selection = BigBiSList:GetTooltipPlayerContext(), self:GetSelection()
    local same = player and player.class == selection.class
    local references = same and player.character.gearReferences
    local records = type(references) == "table" and references[selection.spec]
    local record = type(records) == "table" and (records.explicit or records.lastWorn)
    if type(record) ~= "table" or type(record.slots) ~= "table" then record = nil end
    preview.referenceStatus:SetText(record and BigBiSList:GetGearReferenceLabel(record)
        or same and "No saved gear" or "Another class")
    preview.saveReference:SetEnabled(not not (same and self:CaptureGearReference(self.currentOwned,player,selection.spec)))
    preview.clearReference:SetEnabled(not not record)
    BigBiSList.Widgets:BindTooltip(preview.saveReference,function(_,tip)
        tip:SetText("Save worn gear for "..selection.spec)
        tip:AddLine("Uses these exact items for off-spec comparisons while they remain usable and accessible. Nothing is equipped.",1,1,1,true)
        if not preview.saveReference:IsEnabled() then
            tip:AddLine("Requires a complete readable outfit for your class.",1,.8,.3,true)
        end
        if not record then return end
        tip:AddLine(BigBiSList:GetGearReferenceLabel(record))
        for _, definition in ipairs(BigBiSList:GetEquipmentSlotDefinitions()) do
            local item = record.slots[definition.key]
            if type(item) == "table" then
                local facts = BigBiSList.ForeverGearRating:GetPublishedFacts(tostring(item.id))
                tip:AddLine(definition.label.." · "..(facts and facts.name or tostring(item.id)),.85,.9,1,true)
            end
        end
    end)
end

function UI:CreateGearWorkspace(parent)
    local checkpoint = BigBiSList.ForeverGearRating and BigBiSList.ForeverGearRating:GetWorkCheckpoint() or function() end
    local widgets = BigBiSList.Widgets
    local gear = CreateFrame("Frame", nil, parent)
    gear:SetPoint("TOPLEFT", parent, "TOPLEFT", 14, -12)
    gear:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -14, 12)
    gear.slots = {}
    for _, definition in ipairs(BigBiSList:GetEquipmentSlotDefinitions()) do
        checkpoint()
        local button = createPaperDollButton(gear, definition, definition.label)
        if BigBiSList.isForever then
            -- The native font string belongs to the template's hover/press states.
            button.label:SetText("")
            button.label:Hide()
            button.label = widgets:CreateLabel(button, "", "GameFontHighlightSmall")
            button.ownsLabelColor = true
        else button.label:ClearAllPoints() end
        button.itemName = widgets:CreateWrappedLabel(button, "", "GameFontHighlight")
        button.rating = widgets:CreateLabel(button, "", "GameFontHighlightSmall")
        if BigBiSList.ForeverGearRating then
            button.guideBadge = widgets:CreateLabel(button, "", "GameFontHighlightSmall")
            button.guideBadge:SetJustifyH("RIGHT")
            button.guideBadge:Hide()
        end
        local stateIcon = button.iconButton:CreateTexture(nil, "OVERLAY")
        widgets:SetIcon(stateIcon, "warning")
        stateIcon:SetVertexColor(1, 0.76, 0.35)
        stateIcon:SetSize(14, 14)
        stateIcon:SetPoint("BOTTOMRIGHT", button.iconButton)
        stateIcon:Hide()
        button.stateIcon = stateIcon
        button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        button:SetScript("OnClick", function(owner, mouse)
            local data = owner.gearData
            if not data or not owner:IsVisible() then return end
            if data.item_id and (mouse == "RightButton" or (IsShiftKeyDown and IsShiftKeyDown())
                or (IsControlKeyDown and IsControlKeyDown())) then
                self:HandleEntityGesture(data, "gear", mouse, owner)
            elseif mouse == "LeftButton" then
                self.gearSlotKey = data.slotKey
                self:RefreshGearSelection()
            end
        end)
        widgets:BindTooltip(button, function(owner, tooltip)
            local data = owner.gearData
            if not data then return end
            local link = owner.iconButton.itemLink
            if link then
                tooltip:SetHyperlink(link)
                if UI:AddLevelingGearTooltip(tooltip, owner.gearData, "gear", true) then return end
            else
                tooltip:SetText(data.slot, 1, 0.82, 0.28)
                if data.item_id then tooltip:AddLine(owner.itemName.fullText or data.name, 0.88, 0.88, 0.92, true) end
            end
            if data.stat_rank then
                local service = BigBiSList.ForeverGearRating
                for _, line in ipairs(service:DescriptionLines(data.stat_rank)) do
                    tooltip:AddLine(line, 0.88, 0.88, 0.92, true)
                end
            end
            if not data.stat_rank or data.bestUse then
                tooltip:AddLine(data.guide_note or data.recommendation_summary, 0.88, 0.88, 0.92, true)
            end
        end)
        gear.slots[definition.key] = button
    end

    checkpoint()
    local preview = CreateFrame("Frame", nil, gear)
    preview.name = widgets:CreateLabel(preview, "", "GameFontNormal")
    preview.name:SetPoint("TOP", preview)
    if BigBiSList.ForeverGearRating then
        preview.referenceStatus = widgets:CreateLabel(preview, "", "GameFontHighlightSmall")
        preview.referenceStatus:SetPoint("TOP",preview,"TOP",0,-16)
        preview.saveReference = widgets:CreateTextButton(preview, "Save worn set", 104, 22, function() self:ManageGearReference(false) end)
        preview.saveReference:SetPoint("TOPRIGHT",preview,"TOP",20,-31)
        preview.clearReference = widgets:CreateTextButton(preview, "Clear set", 68, 22, function() self:ManageGearReference(true) end)
        preview.clearReference:SetPoint("LEFT",preview.saveReference,"RIGHT",3,0)
        widgets:BindTooltip(preview.clearReference,"Forget the saved and last worn gear for this spec. Nothing is unequipped.")
        preview.score = widgets:CreateLabel(preview, "", "GameFontHighlight")
        preview.score:SetPoint("BOTTOM", preview)
        preview.scoreTooltip = CreateFrame("Frame", nil, preview)
        preview.scoreTooltip:SetAllPoints(preview.score)
        preview.scoreTooltip:EnableMouse(true)
        widgets:BindTooltip(preview.scoreTooltip, function(_, tooltip)
            local data = gear.score
            tooltip:SetText("Guide reference score")
            local request = gear.ratingRequest
            local scope = request and (request.phase == LEVELING_PHASE_KEY and ("level " .. request.level)
                or BigBiSList:GetPhaseDisplayName(request.phase))
            tooltip:AddLine("Your equipped score as a share of the best known legal outfit for "
                .. (request and (request.spec .. " at " .. scope) or "this spec")
                .. ", using the same weapon setup and default spec weights.", 1, 1, 1, true)
            tooltip:AddLine("This is a catalog reference. Item advice compares your owned options separately for each purpose.", 1, 1, 1, true)
            if data then
                tooltip:AddLine(string.format("%.1f / %.1f points", data.score, data.best))
                if data.partial > 0 then
                    tooltip:AddLine(string.format("%d slots scored · %d unavailable", data.covered, data.partial))
                end
            end
        end)
    end
    preview.portrait = preview:CreateTexture(nil, "ARTWORK")
    preview.portrait:SetSize(68, 68)
    preview.portrait:SetPoint("CENTER", preview, "CENTER", 0, -5)
    preview.portrait:Hide()
    local ok, model = pcall(CreateFrame, "PlayerModel", nil, preview)
    if ok and model then
        model:SetPoint("TOPLEFT", preview, "TOPLEFT", 0, preview.referenceStatus and -55 or -20)
        model:SetPoint("BOTTOMRIGHT", preview, "BOTTOMRIGHT", 0, preview.score and 19 or 0)
        model:Hide()
        if model.SetUnit then
            model:EnableMouse(false)
            preview.model = model
        end
    end
    gear.preview = preview

    checkpoint()
    local summary = widgets:CreatePanel(nil, gear, { 0.075, 0.075, 0.088, 0.95 }, { 0.22, 0.22, 0.25, 1 })
    summary:SetHeight(92)
    summary.itemButton = widgets:CreateIconButton(summary, 16)
    summary.itemButton:EnableMouse(false)
    summary.itemButton:SetPoint("TOPRIGHT", summary, "TOPRIGHT", -8, -4)
    summary.itemButton.OnItemNameChanged = function()
        layoutGearSummaryText(summary)
    end
    summary.slot = widgets:CreateLabel(summary, "")
    summary.slot:SetTextColor(0.80, 0.75, 0.63)
    summary.slot:SetPoint("TOPLEFT", summary, "TOPLEFT", 10, -8)
    summary.itemName = widgets:CreateWrappedLabel(summary, "", "GameFontNormal")
    summary.itemName:SetPoint("TOPLEFT", summary.slot, "BOTTOMLEFT", 0, -3)
    summary.rating = widgets:CreateWrappedLabel(summary, "", "GameFontHighlightSmall")
    summary.rating:SetPoint("TOPLEFT", summary.itemName, "BOTTOMLEFT", 0, -3)
    if BigBiSList.ForeverGearRating then
        local compare = widgets:CreateTextButton(summary, "Compare slot", 104, 28, function(button)
            if button:IsVisible() and summary.gearData then self:OpenSlotComparison(summary.gearData, "gear", true) end
        end)
        compare:SetPoint("BOTTOMLEFT", summary, "BOTTOMLEFT", 10, 38)
        compare:SetPoint("BOTTOMRIGHT", summary, "BOTTOMRIGHT", -10, 38)
        widgets:BindTooltip(compare, function(_, tooltip)
            tooltip:SetText("Compare slot")
            self:AddLevelingGearTooltip(tooltip, summary.gearData, "gear")
        end)
        compare:Hide()
        summary.statCompare = compare
    end
    summary.findButton = widgets:CreateTextButton(summary, "Browse slot", 110, 24, function(button)
        if button:IsVisible() then self:FindGearSlotUpgrades(summary.gearData) end
    end)
    summary.findButton:SetPoint("BOTTOMLEFT", summary, "BOTTOMLEFT", 10, 8)
    summary.detailsButton = widgets:CreateTextButton(summary, "Details", 68, 24, function(button)
        local data = summary.gearData
        if button:IsVisible() and data and data.item_id then self:ShowInspectorFor(data.item_id, data, "gear") end
    end)
    summary.detailsButton:SetPoint("LEFT", summary.findButton, "RIGHT", 6, 0)
    summary:Hide()
    gear.summary = summary
    gear:Hide()
    return gear
end

function UI:RefreshGearScore()
    local gear = self.gearFrame
    local label = gear.preview.score
    if not label then return end
    local score = gear.score
    local text = "Can't compare this outfit yet"
    if score and score.percent then
        text = "Guide reference · " .. score.percent .. "%" .. (score.partial > 0 and (" · " .. score.partial .. " slots need stats") or "")
    end
    label:SetText(text)
    if score and score.tier then
        label:SetTextColor(BigBiSList.Widgets:GetRankColor(score.tier.quality))
    else
        label:SetTextColor(unpack(BigBiSList.Widgets.Theme.muted))
    end
end

function UI:RefreshGearPreview()
    local gear = self.gearFrame
    local preview = gear.preview
    self:RefreshReferenceButtons()
    local useModel = preview.model and preview:GetHeight() >= 158 and preview:GetWidth() >= 150
    local request = gear.ratingRequest
    if request and not request.ready and preview.appearance ~= gear.appearance then useModel = false end
    local hasModel = false
    if useModel then
        preview.model:Show()
        if not preview.modelBound or preview.appearance ~= gear.appearance then
            local ok, result = pcall(preview.model.SetUnit, preview.model, "player")
            preview.modelBound = ok and result ~= false
            preview.appearance = gear.appearance
        end
        hasModel = preview.modelBound
    end
    if preview.model then preview.model:SetShown(hasModel) end
    local ok = false
    if not hasModel and SetPortraitTexture and preview:GetHeight() >= 84 then
        ok = pcall(SetPortraitTexture, preview.portrait, "player")
    end
    preview.portrait:SetShown(ok)
    preview.name:SetText(UnitName and UnitName("player") or "")
    self:RefreshGearScore()
end

function UI:UpdateGearCounts(rows, owned)
    local gear = self.gearFrame
    if not BigBiSList.isForever then return end
    local active = not self:IsLevelingMode()
    local buckets = {bags={}, bank={}, best={}, pending={}}
    if active then
        for _, row in ipairs(rows) do
            local category = row.gearAdvice and row.gearAdvice.assessment or "pending"
            if not row.disabledReason then
                local bucket = buckets[category]
                bucket[#bucket+1] = row.slotKey
            end
        end
    end
    gear.counts = buckets
    gear.countButtons = gear.countButtons or {}
    for i, entry in ipairs({{"bags","Bags"},{"bank","Bank"},{"best","Best owned"},{"pending","Check"}}) do
        local key, label = entry[1], entry[2]
        local button = gear.countButtons[i]
        if not button and active then
            button = BigBiSList.Widgets:CreateTextButton(gear, label, 100, 24, function()
                local slots = gear.counts[key]
                if #slots == 0 or self.ownershipUpdating then return end
                local nextIndex = 1
                for index, slot in ipairs(slots) do
                    if slot == self.gearSlotKey then nextIndex = index % #slots + 1 end
                end
                self.gearSlotKey = slots[nextIndex]
                self:RefreshGearSelection()
            end)
            gear.countButtons[i] = button
        end
        if button then
            button:SetShown(active)
            if active then
                button.label:SetText(label .. " " .. (key=="bank" and not owned.bankScanned and "?" or #buckets[key]))
                button:SetEnabled(#buckets[key]>0)
            end
        end
    end
    gear.countHeight = active and 28 or 0
end

function UI:LayoutGearWorkspace()
    local gear = self.gearFrame
    if not gear or not gear:IsShown() then return end
    local width, height = gear:GetWidth(), gear:GetHeight()
    if width <= 0 or height <= 0 then return end
    local density = self:GetDensityMetrics()
    local inset = gear.countHeight or 0
    if inset > 0 then
        local span = math.max(1, math.floor((width - 12) / 4))
        for index, button in ipairs(gear.countButtons) do
            button:SetWidth(span)
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", gear, "TOPLEFT", (index-1)*(span+4), 0)
        end
    end
    height = height - inset
    local signature = table.concat({ width, height, density, inset }, ":")
    if gear.layoutSignature == signature then return end
    gear.layoutSignature = signature
    local gap = height >= 350 and 5 or 3
    local rows = #PAPER_DOLL.right + 1
    -- Keep both text lines visible before spending spare height on spacing.
    if inset > 0 then gap = math.max(1, math.min(gap, math.floor(height / rows) - 27)) end
    local size = math.max(8, math.min(density == 40 and 32 or 42, math.floor((height - rows * gap) / rows)))
    local top = math.max(0, math.floor((height - rows * size - rows * gap) / 2))
    local centerWidth = math.min(clamp(math.floor(width * 0.30), 204, 326), math.floor(width / 2))
    local sideWidth = math.max(1, math.floor((width - centerWidth - 24) / 2))
    local weaponWidth = math.max(1, math.floor((width - 2 * gap) / 3))
    layoutPaperDoll(gear, gear.slots, sideWidth, weaponWidth, size, gap, top + inset, top)
    for _, button in pairs(gear.slots) do layoutGearSlotText(button) end
    local summary, preview = gear.summary, gear.preview
    summary:SetWidth(centerWidth)
    summary:SetPoint("BOTTOM", gear, "BOTTOM", 0, top + size + 10)
    summary.itemName:SetWidth(math.max(1, centerWidth - 20))
    summary.rating:SetWidth(math.max(1, centerWidth - 20))
    local actionsWidth = math.max(2, centerWidth - 26)
    local findWidth = math.min(110, math.floor(actionsWidth * 0.62))
    summary.findButton:SetWidth(findWidth)
    summary.detailsButton:SetWidth(math.min(68, actionsWidth - findWidth))
    preview:SetWidth(math.min(292, centerWidth))
    preview:SetPoint("TOP", gear, "TOP", 0, -top-inset)
    preview:SetPoint("BOTTOM", summary, "TOP", 0, 8)
    self:RefreshGearPreview()
    return true
end

function UI:RefreshGearSelection()
    local gear = self.gearFrame
    local summary = gear.summary
    local selected = gear.slots[self.gearSlotKey]
    local data = selected and selected.gearData
    local same = summary.gearData == data and summary.advice == (data and data.gearAdvice)
        and summary.nextStep == (data and data.gearNextStep)
    summary.gearData, summary.advice, summary.nextStep = data, data and data.gearAdvice, data and data.gearNextStep
    if data and data.gearRated and not data.gearAction then self:RequestGearNextStep(data) end
    summary:SetShown(data ~= nil)
    if summary.statCompare then summary.statCompare:SetShown(data ~= nil and data.stat_rank ~= nil) end
    if not same then
        for _, button in pairs(gear.slots) do button:SetSelected(button == selected) end
    end
    if data and not same then
        local nextStep = data.gearNextStep
        summary.slot:SetText(data.slot)
        summary.itemButton:SetShown(data.item_id ~= nil)
        if data.usesGearRating then
            local placement = data.stat_rank
            local view = self:GetLevelingGearView(data, "gear")
            local lines = {}
            for _, purpose in ipairs(view.purposeRows or {}) do lines[#lines + 1] = purpose.purpose .. " " .. purpose.verdict:lower() end
            local assessment = data.gearAdvice
            if assessment and assessment.assessment then
                if assessment.assessment == "pending" then lines = {} end
                table.insert(lines, 1, assessment.today)
                if assessment.ownedChoice then lines[#lines+1] = assessment.ownedChoice end
                if assessment.basis then lines[#lines+1] = assessment.basis end
            end
            if #lines == 0 then lines[1] = view.today end
            if data.gearAction then
                if not (assessment and assessment.assessment) then lines[#lines + 1] = view.tileAction end
                for _, piece in ipairs(data.gearAction.incoming or {}) do
                    lines[#lines + 1] = piece.name .. (piece.state == "bank" and " · Bank" or piece.state == "bag" and " · Bags" or "")
                end
            end
            -- A saved page can predate the current wording. Reuse its
            -- validated swap and format only the selected slot's reason.
            local reason = view.comparisonDetail
            if reason and view.swap then
                local _, current = BigBiSList.Widgets:PurposeRows(view.swap, view)
                reason = current or reason
            end
            appendText(lines, reason)
            appendText(lines, view.personalScope)
            if placement and placement.rank then appendText(lines, view.strength) end
            summary.rating:SetText(table.concat(lines, "\n"))
            summary.rating:SetTextColor(BigBiSList.Widgets:RecommendationColor(view, view.swap))
        else
            summary.rating:SetText(data.recommendation_summary)
            summary.rating:SetTextColor(1, 1, 1)
        end
        if nextStep then
            local rating = data.item_id and summary.rating:GetText()
            summary.rating:SetText((rating and rating ~= "" and (rating .. "\n") or "") .. "Next · " .. nextStep)
        end
        summary.rating:SetShown(data.item_id ~= nil or data.gearAction ~= nil or nextStep ~= nil
            or data.gearAdvice and data.gearAdvice.assessment ~= nil)
        if data.item_id then
            self:SetItemButton(summary.itemButton, data.item_id, summary.itemName, data.name, data.item and data.item.quality, data, "gear")
        else
            self:ResetEntityButton(summary.itemButton, summary.itemName, data.recommendation_summary)
            summary.itemName:SetTextColor(0.88, 0.88, 0.92)
        end
        layoutGearSummaryText(summary)
        summary.findButton:SetEnabled(not data.disabledReason)
        summary.detailsButton:SetShown(data.item_id ~= nil)
    elseif data then layoutGearSummaryText(summary) end
    if not self.applyingInspectorLayout and self:IsInspectorVisible() and not self.slotComparison then
        if data and data.item_id then
            if self.selectedItemData ~= data then self:ShowInspectorFor(data.item_id, data, "gear")
            else self:RefreshDetails(data.item_id, data, "gear") end
        elseif self.selectedItemId then
            self:ClearSelectedRow()
            self:RefreshDetails()
        end
    end
end

function UI:RequestGearNextStep(data)
    if data.disabledReason or data.gearNextStepReady or data.nextStepRequest and data.nextStepRequest.state ~= "cancelled" then return end
    local service, owned = BigBiSList.ForeverGearRating, self.currentOwned
    local player = BigBiSList:GetTooltipPlayerContext()
    local selection = self:GetSelection()
    if not service or not player or player.class ~= selection.class then return end
    local phase, level = self:GetEffectivePhaseKey(), BigBiSList:GetSelectedLevelingLevel()
    local guide = service:GetGuideContext(selection.class, selection.spec, phase, level,
        BigBiSList:GetPlayerRaceName(), BigBiSList:GetPlayerFactionName())
    if not guide then return end
    local navigation = self:GetNavigationContextKey()
    data.nextStepRequest = service:RequestPreparation(data, "next-step", function(checkpoint)
        local target = self:FindBestGearGuideTarget(guide, data.dataSlots, player, owned, checkpoint, true)
        local source = target and self:GetSourceNextStep(target)
        return source and source ~= "" and (target.name .. "\n" .. source) or nil
    end, function() return self:IsWindowRequested() and self.currentOwned == owned and self:GetNavigationContextKey() == navigation end, function(value)
        data.gearNextStep, data.gearNextStepReady = value, true
        if self:GetViewKey() == "myGear" then self:ScheduleRefresh(nil, "gear next step") end
    end, 3)
    if data.nextStepRequest.job then service:TagWork(data.nextStepRequest.job, "gear next step", "visible equipment slot", data.slot) end
end

function UI:RequestGearAdvice(selection, phase, level, owned, priority, target)
    local service = BigBiSList.ForeverGearRating
    if not service then return end
    owned = owned or self:GetOwnedSnapshot()
    level = phase == LEVELING_PHASE_KEY and level or 60
    local encounter = BigBiSList:GetEncounterSignature()
    local resolved, owner
    if target then
        owner = target
        resolved = owner.request
        if self:IsWorkspaceTargetActive(target) then self.gearPreparation = owner end
    else
        local signature = table.concat({selection.class, selection.spec, phase, level, encounter,
            self:GetDefenseSignature(), BigBiSList.ForeverScoring.revision or 0,
            service.catalog and service.catalog.observedVersion or 0, self.questRevision or 0,
            self.domainVersions and self.domainVersions.query or 0}, "/")
        if phase == "raid-1" then signature = signature .. "/" .. self:GetRaidBrowsePurpose(selection) end
        owner = self.gearPreparation
        if not owner or owner.signature ~= signature or owner.owned ~= owned then
            owner = {signature = signature, owned = owned, preparations = {}}
            self.gearPreparation = owner
        end
        resolved = owner.preparations.gear
    end
    if resolved and resolved.state ~= "cancelled" then
        if resolved.state == "failed" and not resolved.failureShown then
            resolved.failureShown = true
            resolved.contentVersion = (resolved.contentVersion or 0) + 1
            for _, row in ipairs(resolved.rows or {}) do
                if row.item_id and not row.gearRated then
                    row.gearAdvice = {today = "Unavailable", tileAction = "Unavailable", tone = "uncertain"}
                end
            end
        end
        return resolved
    end
    owner.preparations = owner.preparations or {}
    local request = {workspaceTarget = target, owner = "equipped advice"}
    owner.preparations.gear, owner.request = request, request
    local selected = {class = selection.class, spec = selection.spec}
    local function current()
        if target then return self:CanPrepareWorkspaceTarget(target) end
        return self:IsWindowRequested() and self.gearPreparation == owner and self.currentOwned == owned
            and BigBiSList:GetEncounterSignature() == encounter
    end
    service:StartPreparation(request, owner.signature, function(checkpoint, progress)
        -- Older My Gear pages could store a score under a different encounter.
        -- Version only this presentation, preserving the comparison records.
        local scope = phase == LEVELING_PHASE_KEY and "advisor/2/leveling"
            or (owned.bankScanned and "advisor/2/bank" or "advisor/2/unknown")
        if phase == "raid-1" then scope = scope .. "/" .. self:GetRaidBrowsePurpose(selected) .. "/" .. self:GetNavigationContextKey() end
        local key = self:PreparedViewKey("gear", selected, phase, level, nil, owned, scope, target)
        local saved, savedInputs = service:GetSavedPreparedPage(owned, key, checkpoint, nil, "gear")
        if saved and type(saved.rows) == "table" and saved.scoreResolved and self:CanPublishOwned(owned) then
            for _, row in ipairs(saved.rows) do row.usesGearRating = true end
            request.savedInputs, request.validatedRestore = savedInputs, true
            return saved
        end
        local inputs = service:GetSavedInputs()
        request.savedInputs = inputs
        local result = self:PrepareGearAdvice(selected, phase, level, owned, progress, target)
        progress.waitingFor = result.context and result.context.pending
        if not next(progress.waitingFor or {}) then
            if result.context then
                result.score = service:GetGearScore(result.context, BigBiSList:GetEquipmentSlotDefinitions())
            end
            result.scoreResolved = true
            service:QueuePreparedPage(owned, key, result, inputs, target and target.current or current)
        end
        return result
    end, current, function(result, progress)
        progress.rows, progress.score, progress.context, progress.ready = result.rows, result.score, result.context, true
        progress.scoreResolved = result.scoreResolved
        progress.contentVersion = (progress.contentVersion or 0) + 1
        if not target and self:GetViewKey() == "myGear" then self:ScheduleRefresh(nil, "gear advice ready") end
    end, priority or 1)
    request.rows = BigBiSList:GetEquippedGearRows(selection.class, selection.spec, phase, owned, level, true)
    request.updateProgress = self:NewUpdateProgress("slots", #request.rows)
    for _, row in ipairs(request.rows) do
        if row.item_id then row.gearAdvice = {today = "Loading", tileAction = "Loading"} end
    end
    return request
end

function UI:PrepareGearAdvice(selection, phase, level, owned, progress, target)
    local service = BigBiSList.ForeverGearRating
    if not service then return end
    if phase ~= LEVELING_PHASE_KEY then level = 60 end
    owned = owned or self:GetOwnedSnapshot()
    local revision = BigBiSList.ForeverScoring and BigBiSList.ForeverScoring.revision or 0
    local observed = service.catalog and service.catalog.observedVersion or 0
    local fingerprint = service:GetGearSnapshotKey(owned)
    local versions = self.domainVersions or {}
    local ignored = {}
    for id in pairs(BigBiSList:GetCharacterDB().ignoredItems or {}) do ignored[#ignored + 1] = tostring(id) end
    table.sort(ignored)
    local key = table.concat({selection.class, selection.spec, phase, level, self:GetProgressionCacheKey(),
        versions.access or 0, table.concat(ignored, ","), self.questRevision or 0, BigBiSList:GetEncounterSignature()}, "/")
    -- A first verified empty bank changes confidence without changing any
    -- physical gear. Only the assessment needs a different cache entry.
    if phase ~= LEVELING_PHASE_KEY then
        key = key .. (owned.bankScanned and "/bank" or "/unknown")
            .. (owned.inventoryIncomplete and "/incomplete" or "/readable")
    end
    if phase == "raid-1" then key = key .. "/" .. self:GetRaidBrowsePurpose(selection) .. "/" .. self:GetNavigationContextKey() end
    local cache = self.gearRatingCache
    if not cache or cache.fingerprint ~= fingerprint or cache.revision ~= revision or cache.observed ~= observed then
        cache = {fingerprint = fingerprint, revision = revision, observed = observed, requests = {}, order = {}}
        self.gearRatingCache = cache
    end
    local prepared = cache.requests[key]
    if prepared then return prepared end

    local context = service:GetContext(selection.class, selection.spec, phase, level, owned)
    local rows = BigBiSList:GetEquippedGearRows(selection.class, selection.spec, phase, owned, level)
    local update = progress and progress.updateProgress
    if progress then progress.rows, progress.state = rows, "partial" end
    if update then update.total = #rows end
    local player = BigBiSList:GetTooltipPlayerContext()
    local live = player and player.class == selection.class and {
        class = player.class, spec = selection.spec, phase = player.phase, level = player.level,
    }
    local liveContext = live and service:GetContext(live.class, live.spec, live.phase, live.level, owned)
    local dual
    if phase == "raid-1" then
        local purpose = self:GetRaidBrowsePurpose(selection)
        if not live or live.level ~= 60 then liveContext = nil end
        dual = purpose == "both"
        if liveContext and not dual then
            liveContext = service:ForPurpose(liveContext, purpose, player)
            if liveContext and liveContext.missingBuild then liveContext = nil end
        end
        context = liveContext
    end
    local guide = liveContext and context and phase ~= "raid-1" and service:GetGuideContext(context.class, context.spec, phase, level, context.race, context.faction)
    local checkpoint = service:GetWorkCheckpoint() or function() end
    if update then update.estimateFrom = GetTime and GetTime() end
    for _, row in ipairs(rows) do
        checkpoint()
        row.preparedOwned = owned
        if row.item_id or not row.disabledReason then
            local placement = phase ~= "raid-1" and row.item_id and context and service:GetEquippedPlacement(context, row.slotKey, row.dataSlots) or nil
            local item = placement and placement.item
            local swap = item and live and service:GetLiveLevelingSwap(item, row.item_link, owned, row.slotKey, live, true)
            if phase == "raid-1" and row.item_id then
                local held = liveContext and liveContext.equipmentFacts[row.slotKey]
                if held then swap = service:GetHeldComparison(liveContext, held) end
                row.stat_identity = service:NormalizeLink(row.item_id, row.item_link)
                local outfit = self:GetRaidOutfit(selection)
                local pick = BigBiSList:RaidGuidePick(selection.class, selection.spec, row.stat_identity, nil, outfit and outfit.number,
                    self:GetRaidBrowsePurpose(selection), BigBiSList:GetPlayerFactionName(), row.inventorySlotId)
                if pick then row.raidGuideText = BigBiSList:RaidGuideLabel(pick, BigBiSList:RaidConfirmed(row.stat_identity)) end
            end
            local action
            row.stat_rank, row.gearSwap, row.gearRated = placement, swap, true
            -- A combined held comparison already carries its per-purpose actions.
            -- The unscoped action helper would return only the first winner.
            if liveContext and not dual and (not swap or swap.status ~= "best_owned" or swap.purposes) and row.overlayKind ~= "unknown" then
                action = service:GetOwnedGearAction(liveContext, row.slotKey, row.dataSlots)
                if action and action.purpose and action.purpose.id == "short_fight" then action = nil end
            end
            row.gearAction = action
        end
        row.gearAdvice = BigBiSList.Widgets:EquippedAdvice(row, {}, selection.spec, player)
        if phase ~= LEVELING_PHASE_KEY then
            BigBiSList.Widgets:AssessGearSlot(row, row.gearAdvice, owned, liveContext)
        end
        if progress then
            if update then self:AdvanceUpdateProgress(update) end
            progress.contentVersion = (progress.contentVersion or 0) + 1
            if target and self:IsWorkspaceTargetActive(target) and self:IsWindowRequested()
                or not target and self:GetViewKey() == "myGear" then self:ScheduleRefresh(nil, "gear slot ready") end
        end
    end
    prepared = {rows = rows, owned = owned, context = context, ready = true, scoreResolved = not context}
    if progress then progress.waitingFor = context and context.pending end
    cache.requests[key], cache.order[#cache.order + 1] = prepared, key
    cache.observed = service.catalog and service.catalog.observedVersion or 0
    cache.revision = BigBiSList.ForeverScoring.revision or 0
    if #cache.order > 4 then cache.requests[table.remove(cache.order, 1)] = nil end
    if context then self:QueueStatLoads(context.pending) end
    return prepared
end

function UI:RenderGearTab()
    local selection = self:GetSelection()
    local filters = self.currentFilterPayload or self:BuildFilterPayload()
    self.currentOwned = filters.ownedItems
    local gear = self.gearFrame
    if not self:CanPublishOwned(self.currentOwned) then return end
    local request = self:RequestGearAdvice(selection, self:GetEffectivePhaseKey(), filters.level,
        self.currentOwned, nil, self.currentWorkspaceTarget)
    if request then
        self:PromoteWorkspaceRequest(request)
        self:TrackViewUpdate(request, filters)
    end
    local rows = request and request.rows or self:GetCachedViewQuery("gear", function()
        return BigBiSList:GetEquippedGearRows(selection.class, selection.spec, self:GetEffectivePhaseKey(), self.currentOwned, filters.level)
    end)
    gear.ratingRequest, gear.score = request, request and request.score
    self:RunRenderTransaction(function()
        self.renderModel = nil
        self:ReleaseRenderFrames()
        self.renderedContextKey = self:GetNavigationContextKey()
        self.pendingNavigation = nil
        self.hasRenderedContent = true
        self:SetStickyHeaderMode(nil)
        self.contentScroll:SetVerticalScroll(0)
        self.contentChild:SetHeight(math.max(1, self.contentScroll:GetHeight()))
        self.contentListLayer:Hide()
        self.contentStaticLayer:Hide()
        self.emptyLabel:Hide()
        for _, button in ipairs(self.emptyActions or {}) do button:Hide() end
        gear:SetShown(not self.inspectorExclusive)
        self:UpdateGearCounts(rows, self.currentOwned)
        self.contentScroll:Hide()
        if gear.renderedRows ~= rows or gear.renderedVersion ~= (request and request.contentVersion) then
            gear.renderedVersion = request and request.contentVersion
            local appearance = {}
            for _, data in ipairs(rows) do
                local button = gear.slots[data.slotKey]
                local previous = button.gearData
                if not previous or previous.item_id ~= data.item_id or previous.item_link ~= data.item_link then
                    BigBiSList.Widgets:HideTooltipFor(button)
                    button:ResetFeedback()
                end
                button.gearData = data
                BigBiSList.Widgets:SetEquippedBiS(button, data.equipped_bis)
                if data.item_id then
                    self:SetItemButton(button.iconButton, data.item_id, button.itemName, data.name, data.item and data.item.quality, data, "gear")
                    if not request or not request.validatedRestore then
                        self:PrepareRowTooltip(data, "gear", function() return button.gearData == data end)
                    end
                    appearance[#appearance + 1] = data.slotKey .. "/" .. (data.item_link or data.item_id)
                else
                    self:ResetEntityButton(button.iconButton, button.itemName, data.slot)
                    button.itemName:SetTextColor(0.75, 0.76, 0.81)
                    if data.overlayKind ~= "unknown" then button.iconButton.icon:SetTexture(button.slotTexture) end
                end
            end
            gear.appearance = table.concat(appearance, "|")
            gear.renderedRows = rows
            if not self:LayoutGearWorkspace() then
                for _, data in ipairs(rows) do layoutGearSlotText(gear.slots[data.slotKey]) end
            end
        else
            self:LayoutGearWorkspace()
        end
        self:RefreshGearSelection()
        self:ShowPublishedWorkspace()
        if gear:IsVisible() then self:RefreshGearPreview() end
    end)
    if request then
        local transition = self.gearTransition
        if transition and not transition.firstPaint and gear:IsVisible() then
            transition.firstPaint = debugprofilestop() - transition.started
            if request.ready then transition.endedFrame = GetTime and GetTime() or 0 end
        end
    end
end

function UI:RenderEnhanceTab()
    if BigBiSList.isForever then return self:RenderForeverEnhancements() end
    if self:IsLevelingMode() then
        self:RenderEmpty("Enhancements are endgame-focused. Switch to an endgame phase to view gems, enchants, and consumables.")
        return
    end

    local selection = self:GetSelection()
    local filters = self.currentFilterPayload or self:BuildFilterPayload()
    local model = self:RequestViewQuery("enhance", function(checkpoint)
        local sections = BigBiSList:GetEnhancementRows(selection.class, selection.spec, selection.phase, filters)
        local prepared = self:NewListRenderModel()
        for _, section in ipairs(sections) do
            if #section.rows > 0 then
                self:AddListSection(prepared, section.title, "enhance")
                for _, row in ipairs(self:SortDisplayRows(section.rows, "enhance")) do
                    if checkpoint then checkpoint() end
                    self:AddListRow(prepared, row, "enhance")
                end
                self:AddListGap(prepared)
            end
        end
        prepared.packed = BigBiSList.isForever
        return prepared
    end)
    if not model then return end
    self.currentOwned = filters.ownedItems
    if model.rowCount == 0 then self:RenderEmpty("No gems, enchants, or consumables found for this class, spec, and phase."); return end
    self:RenderListModel(model)
end

function UI:BuildWishlistModel(selection, filters, target, request)
    local owned = filters.ownedItems
    local wishlist = filters.wishlistItems or {}
    local rows = BigBiSList:GetWishlistRows(wishlist, selection.class, selection.spec, selection.phase, filters)
    local pending = {}
    if BigBiSList.isForever and selection.phase == "raid-1" and selection.mode ~= "leveling" then
        self:ApplyRaidWishlist(rows, selection)
    end
    if BigBiSList.isForever then
        local checkpoint = BigBiSList.ForeverGearRating:GetWorkCheckpoint()
        for _, row in ipairs(rows) do
            if checkpoint then checkpoint() end
            if request then
                request.items[row.item_id] = true
                local group = BigBiSList.ForeverGearRating:GetComparisonGroup(row)
                if group then request.savedInputs.wishlistGroups[group] = true end
            end
            local view, summary, record, placement = self:GetLevelingGearView(row, "wishlist", nil, nil, nil, target, pending)
            row.preparedOwned = owned
            row.preparedGearView = {mode = "wishlist", view = view, summary = summary, record = record, placement = placement}
            row.planner_swap = view and view.swap
        end
        self:QueueStatLoads(pending)
    end
    local state = target and target.state or self:GetViewState()
    local prepared = self:BuildGroupedModel(rows, "wishlist", state.groupBy or "none", "Wishlist", nil, target)
    prepared.packed = BigBiSList.isForever
    prepared.workspaceKey = target and target.key
    prepared.preparedOwned = BigBiSList.isForever and owned or nil
    prepared.statsPending = next(pending) and pending or nil
    return prepared
end

function UI:RequestWishlist(target)
    if target.request and target.request.state ~= "cancelled" then return target.request end
    local service = BigBiSList.ForeverGearRating
    local request = {workspaceTarget = target, items = {}, owner = "wishlist"}
    target.request = request
    local function current() return self:CanPrepareWorkspaceTarget(target) end
    service:StartPreparation(request, target.signature, function(checkpoint)
        local filters, owned = target.filters, target.owned
        local key = self:PreparedViewKey("wishlist", target.selection, target.phase, target.level, filters, owned, nil, target)
        local saved, savedInputs = service:GetSavedPreparedPage(owned, key, checkpoint, {
            current = current,
            usesObservation = function(exactKey, item, inputs)
                local group = service:GetComparisonGroup(item)
                return owned[item.id] or self:IsWishlisted({item_id = item.id})
                    or self:IsWishlisted({item_id = item.id, variant_id = exactKey})
                    or not inputs.wishlistGroups or group and inputs.wishlistGroups[group]
            end,
        }, "wishlist")
        if saved and self:CanPublishOwned(owned) then
            request.savedInputs = savedInputs
            request.validatedRestore, saved.cachedOnly = true, true
            for _, entry in ipairs(saved.entries) do
                if entry.data and entry.data.item_id then request.items[entry.data.item_id] = true end
            end
            return saved
        end
        request.savedInputs = service:GetSavedInputs()
        request.savedInputs.wishlistGroups = {}
        local result = self:BuildWishlistModel(target.selection, filters, target, request)
        request.waitingFor = result.statsPending
        if not request.waitingFor then service:QueuePreparedPage(owned, key, result, request.savedInputs, target.current) end
        return result
    end, current, nil, 2)
    return request
end

function UI:RenderWishlistTab()
    local selection = self:GetSelection()
    local wishlist = BigBiSList:GetCharacterDB().wishlist or {}
    local filters = self.currentFilterPayload or self:BuildFilterPayload()
    if not next(wishlist) then
        self:RenderEmpty("No saved items yet. Select a star beside an item to save it here.")
        return
    end
    local target = self.currentWorkspaceTarget
    local model
    if target then
        local request = self:PromoteWorkspaceRequest(self:RequestWishlist(target))
        self:TrackViewUpdate(request, filters)
        model = request.result
        if not model and (not self.hasRenderedContent or request.state == "failed" and not self.contentListLayer:IsShown()) then
            self:RenderEmpty(request.state == "failed" and "Unavailable" or "Loading")
        end
    else
        model = self:RequestViewQuery("wishlist", function() return self:BuildWishlistModel(selection, filters) end)
    end
    if not model then return end
    if model.rowCount == 0 then
        self:RenderEmpty("No saved items match the current filters.")
        return
    end
    if not self.renderModel or (self.renderModel.sourceModel or self.renderModel) ~= model or not self.contentListLayer:IsShown() then
        self:RenderListModel(model)
    else
        self:ShowPublishedWorkspace()
    end
end

function UI:BeginSettingsRender()
    self.settingsWidgetPools = self.settingsWidgetPools or {}
    self.settingsWidgetUse = {}
    for _, pool in pairs(self.settingsWidgetPools) do
        for _, frame in ipairs(pool) do
            frame:Hide()
        end
    end
end

function UI:AcquireSettingsWidget(kind, parent, createWidget)
    self.settingsWidgetPools = self.settingsWidgetPools or {}
    self.settingsWidgetUse = self.settingsWidgetUse or {}
    local pool = self.settingsWidgetPools[kind] or {}
    self.settingsWidgetPools[kind] = pool
    local index = (self.settingsWidgetUse[kind] or 0) + 1
    self.settingsWidgetUse[kind] = index
    local frame = pool[index]
    if not frame then
        frame = createWidget(parent)
        frame.__bigBisManaged = true
        pool[index] = frame
        self:CountPerformance("widgetsCreated")
    elseif frame.GetParent and frame:GetParent() ~= parent then
        frame:SetParent(parent)
    end
    frame:Show()
    frame:ClearAllPoints()
    return frame
end

function UI:CreateSettingsSectionHeader(parent, text, yOffset)
    local header = self:AcquireSettingsWidget("section", parent, function(widgetParent)
        local created = CreateFrame("Frame", nil, widgetParent)
        created:SetHeight(34)
        local line = created:CreateTexture(nil, "ARTWORK")
        line:SetColorTexture(0.55, 0.55, 0.58, 0.45)
        line:SetHeight(1)
        line:SetPoint("BOTTOMLEFT", created, "BOTTOMLEFT", 0, 6)
        line:SetPoint("BOTTOMRIGHT", created, "BOTTOMRIGHT", 0, 6)
        local label = created:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        label:SetPoint("TOPLEFT", created, "TOPLEFT", 8, -2)
        label:SetTextColor(1, 0.82, 0.28, 1)
        created.label = label
        return created
    end)
    header:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, yOffset)
    header:SetPoint("RIGHT", parent, "RIGHT", -4, 0)
    header.label:SetText(text)
    return header, 34
end

function UI:CreateVirtualNote(parent, yOffset, text, frame, height, tooltip)
    if not frame then
        frame = CreateFrame("Frame", nil, parent)
        local label = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        label:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, -4)
        label:SetPoint("RIGHT", frame, "RIGHT", -8, 0)
        label:SetJustifyH("LEFT")
        label:SetWordWrap(true)
        label:SetTextColor(0.62, 0.62, 0.66, 1)
        frame.label = label
        frame.__bigBisManaged = true
        self:CountPerformance("widgetsCreated")
    end
    frame:SetParent(parent)
    frame:Show()
    frame:ClearAllPoints()
    height = height or 28
    frame:SetHeight(height)
    frame:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, yOffset)
    frame:SetPoint("RIGHT", parent, "RIGHT", -4, 0)
    frame.label:SetText(text or "")
    frame:EnableMouse(tooltip ~= nil)
    if tooltip or frame.__bigBisTooltipBound then BigBiSList.Widgets:BindTooltip(frame, tooltip) end
    return frame, height
end

function UI:CreateVirtualListAction(parent, yOffset, entry, button, cachedOnly)
    local widgets = BigBiSList.Widgets
    if not button then
        local function activate(owner)
            if owner:IsVisible() and self:IsCurrentRenderFrame(owner) then owner.__bigBisBoundRenderEntry.activate() end
        end
        if entry.kind == "item-action" then
            button = widgets:CreateItemRow(parent, entry.height)
            button:SetScript("OnMouseUp", function(owner, mouse) if mouse == "LeftButton" then activate(owner) end end)
            button.iconButton = CreateFrame("Button", nil, button)
            button.iconButton:SetSize(28, 28)
            button.iconButton:SetPoint("LEFT", 6, 0)
            button.iconButton.icon = button.iconButton:CreateTexture(nil, "ARTWORK")
            button.iconButton.icon:SetAllPoints()
            button.label = button:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        else button = widgets:CreateTextButton(parent, "", 1, entry.height, activate) end
        button.label:ClearAllPoints()
        button.label:SetPoint("LEFT", button, "LEFT", entry.item and 42 or 10, 0)
        button.label:SetJustifyH("LEFT")
        button.detail = widgets:CreateLabel(button, "", "GameFontHighlightSmall")
        button.detail:SetJustifyH("RIGHT")
        button.detail:SetPoint("RIGHT", button, "RIGHT", -25, 0)
        button.detail:SetTextColor(0.70, 0.77, 0.84)
        local chevron = button:CreateTexture(nil, "ARTWORK")
        chevron:SetSize(12, 12)
        chevron:SetPoint("RIGHT", button, "RIGHT", -8, 0)
        widgets:SetIcon(chevron, "chevronRight")
        widgets:BindTooltip(button, function(owner, tooltip)
            local bound = owner.__bigBisBoundRenderEntry
            if bound then
                tooltip:AddLine(bound.title, 1, 0.82, 0.28, true)
                if bound.detail then tooltip:AddLine(bound.detail, 0.70, 0.77, 0.84, true) end
                for _, line in ipairs(bound.item and bound.item.equipExplanation or {}) do
                    tooltip:AddLine(line, 0.86, 0.87, 0.90, true)
                end
            end
        end)
        button.__bigBisManaged = true
        self:CountPerformance("widgetsCreated")
    end
    button:SetParent(parent)
    button:ClearAllPoints()
    button:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, yOffset)
    local width = self:GetTableViewportWidth(parent, 560)
    button:SetSize(width, entry.height)
    button.detail:SetText(entry.detail or "")
    if entry.item then
        self:SetItemButton(button.iconButton, entry.item.item_id, button.label, entry.title,
            entry.item.quality, entry.item, self:IsLevelingMode() and "leveling" or "phase", cachedOnly)
    elseif entry.itemQuality then button.label:SetTextColor(itemQualityColor({quality = entry.itemQuality}))
    else button.label:SetTextColor(1, 0.87, 0.48) end
    if entry.dungeon then
        button.label:ClearAllPoints()
        button.label:SetPoint("TOPLEFT", button, "TOPLEFT", 10, -5)
        button.detail:ClearAllPoints()
        button.detail:SetPoint("TOPLEFT", button, "TOPLEFT", 10, -22)
        button.detail:SetJustifyH("LEFT")
        button.dungeonLayout = true
        widgets:SetCellText(button.label, entry.title, 1, 14, width - 35)
        widgets:SetCellText(button.detail, entry.detail, 2, 14, width - 35)
        button:Show()
        return button
    elseif button.dungeonLayout then
        button.label:ClearAllPoints()
        button.label:SetPoint("LEFT", button, "LEFT", 10, 0)
        button.detail:ClearAllPoints()
        button.detail:SetPoint("RIGHT", button, "RIGHT", -25, 0)
        button.detail:SetJustifyH("RIGHT")
        button.dungeonLayout = nil
    end
    local detailWidth = entry.detail and math.min(width * 0.48, math.ceil(button.detail:GetStringWidth()) + 4) or 0
    widgets:SetCellText(button.detail, entry.detail, entry.item and entry.item.equipReason and 2 or 1, 14, detailWidth)
    widgets:SetCellText(button.label, entry.title, 1, 14, width - (entry.item and 70 or 45) - detailWidth)
    button:Show()
    return button
end

function UI:CreateSettingToggle(parent, yOffset, labelText, getValue, setValue, leftInset)
    local widgets = BigBiSList.Widgets
    local row = self:AcquireSettingsWidget("toggle", parent, function(widgetParent)
        local created = widgets:CreateItemRow(widgetParent, 34)
        local check = CreateFrame("CheckButton", nil, created, "UICheckButtonTemplate")
        check:SetSize(28, 28); check:SetPoint("LEFT", created, "LEFT", 8, 0)
        check:SetScript("OnClick", function(button)
            local owner = button.settingRow
            owner.setValue(button:GetChecked() == true or button:GetChecked() == 1)
            button:SetChecked(owner.getValue())
        end)
        check.settingRow = created
        created.label = widgets:CreateLabel(created, "", "GameFontNormal")
        created.label:SetPoint("LEFT", check, "RIGHT", 6, 0)
        created.label:SetPoint("RIGHT", created, "RIGHT", -12, 0)
        created:SetScript("OnMouseUp", function(owner, button)
            if button == "LeftButton" then owner.setValue(not owner.getValue()); owner.button:SetChecked(owner.getValue()) end
        end)
        created.button = check
        return created
    end)
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", leftInset or 0, yOffset)
    row:SetPoint("RIGHT", parent, "RIGHT", -4, 0)
    row.label:SetText(labelText); row.getValue = getValue; row.setValue = setValue
    row.button:SetChecked(getValue())
    return row, 34
end

function UI:RenderSituationSettings(parent, y)
    local addon, widgets = BigBiSList, BigBiSList.Widgets
    local assumptions = addon:GetEncounterAssumptions()
    local controls = {
        {"targets", "Targets", {{nil, "Any"}, {"single", "One"}, {"multiple", "Several"}}},
        {"creature", "Creature type", {{nil, "Any"}, {"undead", "Undead"}, {"humanoid", "Humanoid"},
            {"dragonkin", "Dragonkin"}, {"furbolg", "Furbolg"}, {"naga or satyr", "Naga or satyr"}, {"other", "Other"},
            {"dwarf", "Dwarf"}, {"orc", "Orc"}, {"aquatic", "Aquatic"},
            {"stone construct", "Earth Elemental, Golem, or Titan-forged"}}},
        {"duration", "Fight length", {{nil, "Any"}, {"short", "Short"}, {"long", "Long"}}},
        {"mana", "Mana demands", {{nil, "Any"}, {"limited", "Mana limited"}, {"ample", "Ample mana"}}},
    }
    if addon:DetectPlayerClass() == "Paladin" then
        controls[#controls + 1] = {"areaCasts", "Consecration casts per minute", {{nil, "Any"}, {2, "2"}, {4, "4"}, {6, "6"}}}
        controls[#controls + 1] = {"areaTargets", "Enemies in Consecration", {{nil, "Use encounter targets"},
            {1, "1"}, {2, "2"}, {3, "3"}, {4, "4"}, {5, "5"}}}
    end
    for _, control in ipairs(controls) do
        local key, choices = control[1], control[3]
        local index = 1
        for position, option in ipairs(choices) do if option[1] == assumptions[key] then index = position end end
        local _, height = self:CreateSettingAction(parent, y, control[2], choices[index][2], function()
            addon:SetEncounterAssumption(key, choices[index % #choices + 1][1])
        end)
        y = y - height - 4
    end
    local definitions = BigBiSListData.published_gear.situations
    local keys = {}
    for id in pairs(definitions) do keys[#keys + 1] = id end
    table.sort(keys, function(a, b) return definitions[a].label < definitions[b].label end)
    for _, id in ipairs(keys) do
        local row = self:AcquireSettingsWidget("situation-key", parent, function(host)
            local frame = widgets:CreateItemRow(host, 44)
            frame:EnableMouse(true)
            frame.small = frame:CreateTexture(nil, "ARTWORK")
            frame.small:SetSize(12, 12); frame.small:SetPoint("LEFT", 10, 0)
            frame.large = frame:CreateTexture(nil, "ARTWORK")
            frame.large:SetSize(32, 32); frame.large:SetPoint("LEFT", 33, 0)
            frame.label = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            frame.label:SetPoint("LEFT", 78, 0); frame.label:SetPoint("RIGHT", -8, 0)
            frame.label:SetJustifyH("LEFT")
            frame:SetScript("OnEnter", function(current)
                local situation = current.situation
                GameTooltip:SetOwner(current, "ANCHOR_RIGHT")
                GameTooltip:AddLine(situation.label, 1, .82, .28)
                local sample = widgets:TooltipPresentation()
                if situation.id == "multiple-targets" or situation.id == "single-target" then
                    widgets:AddTooltipSpec(sample, "Hunter", "Beast mastery", "Beast Mastery")
                end
                widgets:AddSituationRows(sample, {rows = {situation}}, true)
                widgets:SetTooltipSection(GameTooltip, sample.lines, sample:Signature(), true, "situation-key")
                GameTooltip:Show()
            end)
            frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
            return frame
        end)
        local definition = definitions[id]
        row.situation = {id = id, label = definition.label, icon = definition.icon,
            reason = definition.example, publisher = "Sample"}
        row.small:SetTexture(definition.icon); row.large:SetTexture(definition.icon)
        row.label:SetText(definition.label .. "\n" .. definition.meaning)
        row:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
        row:SetPoint("RIGHT", parent, "RIGHT", -4, 0)
        y = y - row:GetHeight() - 4
    end
    return y
end

function UI:CreateSettingAction(parent, yOffset, labelText, buttonText, onClick, leftInset)
    local widgets = BigBiSList.Widgets
    local row = self:AcquireSettingsWidget("action", parent, function(widgetParent)
        local created = widgets:CreateItemRow(widgetParent, 34)
        local label = created:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        label:SetPoint("LEFT", created, "LEFT", 10, 0)
        label:SetPoint("RIGHT", created, "RIGHT", -144, 0)
        label:SetJustifyH("LEFT")
        label:SetWordWrap(false)
        local button = widgets:CreateTextButton(created, "", 118, 22, function(selfButton)
            local settingRow = selfButton.settingRow
            if settingRow and settingRow.onClick then
                settingRow.onClick()
            end
        end)
        button:SetPoint("RIGHT", created, "RIGHT", -10, 0)
        button.settingRow = created
        created.label = label
        created.button = button
        return created
    end)
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", leftInset or 0, yOffset)
    row:SetPoint("RIGHT", parent, "RIGHT", -4, 0)
    row.label:SetText(labelText or "")
    row.button.label:SetText(buttonText or "")
    row.onClick = onClick
    return row, 34
end

function UI:SetTooltipSpecFilter(className, specName, enabled)
    local filters = BigBiSList:EnsureTooltipSpecFilters()
    if not filters or not className or not specName then
        return
    end

    filters[className] = filters[className] or {}
    filters[className][specName] = enabled and true or false
    if BigBiSList.ScheduleItemTooltipRefresh then BigBiSList:ScheduleItemTooltipRefresh() end
end

function UI:SetTooltipClassSpecFilters(className, enabled)
    local filters = BigBiSList:EnsureTooltipSpecFilters()
    local specs = BigBiSList:GetClassSpecIndex().specsByClass[className] or {}
    if not filters or not className then
        return
    end

    filters[className] = filters[className] or {}
    for _, spec in ipairs(specs) do
        if spec.name then
            filters[className][spec.name] = enabled and true or false
        end
    end
    if BigBiSList.ScheduleItemTooltipRefresh then BigBiSList:ScheduleItemTooltipRefresh() end
end

function UI:SetAllTooltipSpecFilters(enabled)
    local filters = BigBiSList:EnsureTooltipSpecFilters()
    if not filters then
        return
    end

    for _, classData in ipairs(BigBiSList:GetClassSpecIndex().classes or {}) do
        if classData.name then
            self:SetTooltipClassSpecFilters(classData.name, enabled)
        end
    end
end

function UI:GetTooltipSpecSelectionCount(className)
    local filters = BigBiSList:EnsureTooltipSpecFilters() or {}
    local selected = 0
    local total = 0

    local function countSpec(specName, classFilters)
        total = total + 1
        if type(classFilters) == "table" and classFilters[specName] == true then
            selected = selected + 1
        end
    end

    if className then
        local classFilters = filters[className]
        for _, spec in ipairs(BigBiSList:GetClassSpecIndex().specsByClass[className] or {}) do
            if spec.name then
                countSpec(spec.name, classFilters)
            end
        end
    else
        for _, classData in ipairs(BigBiSList:GetClassSpecIndex().classes or {}) do
            local currentClassName = classData.name
            local classFilters = currentClassName and filters[currentClassName] or nil
            for _, spec in ipairs(classData.specs or {}) do
                if spec.name then
                    countSpec(spec.name, classFilters)
                end
            end
        end
    end

    return selected, total
end

function UI:CreateSettingsActionHeader(parent, yOffset, titleText, countText, onAll, onNone)
    local widgets = BigBiSList.Widgets
    local headerHeight = 34
    local header = self:AcquireSettingsWidget("action-header", parent, function(widgetParent)
        local created = CreateFrame("Frame", nil, widgetParent)
        created:SetHeight(headerHeight)
        local line = created:CreateTexture(nil, "ARTWORK")
        line:SetColorTexture(0.55, 0.55, 0.58, 0.45)
        line:SetHeight(1)
        line:SetPoint("BOTTOMLEFT", created, "BOTTOMLEFT", 0, 6)
        line:SetPoint("BOTTOMRIGHT", created, "BOTTOMRIGHT", 0, 6)

        local noneButton = widgets:CreateTextButton(created, "None", 54, 22, function(selfButton)
            local owner = selfButton.settingsHeader
            if owner and owner.onNone then owner.onNone() end
        end)
        noneButton:SetPoint("RIGHT", created, "RIGHT", -8, 4)
        noneButton.settingsHeader = created

        local allButton = widgets:CreateTextButton(created, "All", 54, 22, function(selfButton)
            local owner = selfButton.settingsHeader
            if owner and owner.onAll then owner.onAll() end
        end)
        allButton:SetPoint("RIGHT", noneButton, "LEFT", -6, 0)
        allButton.settingsHeader = created

        local countLabel = created:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        countLabel:SetPoint("RIGHT", allButton, "LEFT", -10, 0)
        countLabel:SetWidth(96)
        countLabel:SetJustifyH("RIGHT")
        countLabel:SetWordWrap(false)
        countLabel:SetTextColor(0.62, 0.62, 0.66, 1)

        local label = created:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        label:SetPoint("LEFT", created, "LEFT", 8, 4)
        label:SetPoint("RIGHT", countLabel, "LEFT", -8, 0)
        label:SetJustifyH("LEFT")
        label:SetWordWrap(false)
        label:SetTextColor(1, 0.82, 0.28, 1)

        created.label = label
        created.countLabel = countLabel
        created.allButton = allButton
        created.noneButton = noneButton
        return created
    end)
    header:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, yOffset)
    header:SetPoint("RIGHT", parent, "RIGHT", -4, 0)
    header.label:SetText(titleText)
    header.countLabel:SetText(countText or "")
    header.onAll = onAll
    header.onNone = onNone

    return header, headerHeight
end

function UI:CreateSettingsClassHeader(parent, yOffset, className)
    local selected, total = self:GetTooltipSpecSelectionCount(className)
    local profile = accountDB().profile.tooltips
    profile.collapsedClasses = profile.collapsedClasses or {}
    local collapsed = profile.collapsedClasses[className] ~= false
    local header, height = self:CreateSettingsActionHeader(parent, yOffset, className, tostring(selected) .. "/" .. tostring(total), function()
        self:SetTooltipClassSpecFilters(className, true)
        self:Invalidate("presentation", "tooltip-specs")
        self:ScheduleRefresh(nil, "tooltip-specs")
    end, function()
        self:SetTooltipClassSpecFilters(className, false)
        self:Invalidate("presentation", "tooltip-specs")
        self:ScheduleRefresh(nil, "tooltip-specs")
    end)
    if not header.classToggle then
        local toggle = CreateFrame("Button", nil, header)
        toggle:SetPoint("TOPLEFT", header, "TOPLEFT", 0, 0)
        toggle:SetPoint("BOTTOMRIGHT", header.countLabel, "BOTTOMLEFT", -8, 0)
        toggle:SetScript("OnClick", function(selfButton)
            local owner = selfButton.settingsHeader
            local activeProfile = accountDB().profile.tooltips
            activeProfile.collapsedClasses = activeProfile.collapsedClasses or {}
            activeProfile.collapsedClasses[owner.className] = not owner.classCollapsed
            UI:Invalidate("presentation", "tooltip-specs-collapse")
            UI:ScheduleRefresh(nil, "tooltip-specs-collapse")
        end)
        toggle.settingsHeader = header
        header.classToggle = toggle
    end
    header.className = className
    header.classCollapsed = collapsed
    header.disclosure = header.disclosure or header:CreateTexture(nil, "OVERLAY")
    header.disclosure:SetSize(12,12)
    header.disclosure:SetPoint("LEFT", header, "LEFT", 0, 0)
    BigBiSList.Widgets:SetIcon(header.disclosure, collapsed and "chevronRight" or "chevronDown")
    header.label:SetPoint("LEFT", header, "LEFT", 20, 0)
    return header, height, collapsed
end

function UI:CreateTooltipSpecsHeader(parent, yOffset)
    local selected, total = self:GetTooltipSpecSelectionCount()
    return self:CreateSettingsActionHeader(parent, yOffset, "Tooltip Specs", tostring(selected) .. "/" .. tostring(total) .. " selected", function()
        self:SetAllTooltipSpecFilters(true)
        self:Invalidate("presentation", "tooltip-specs-all")
        self:ScheduleRefresh(nil, "tooltip-specs-all")
    end, function()
        self:SetAllTooltipSpecFilters(false)
        self:Invalidate("presentation", "tooltip-specs-none")
        self:ScheduleRefresh(nil, "tooltip-specs-none")
    end)
end

function UI:LayoutSettingsSections(nav)
    local width = math.max(1, nav:GetWidth())
    local buttonWidth = math.min(128, width)
    local x, y = 0, 0
    for _, button in ipairs(nav.orderedButtons) do
        if x > 0 and x + buttonWidth > width then x, y = 0, y - 34 end
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", nav, "TOPLEFT", x, y)
        button:SetWidth(buttonWidth)
        x = x + buttonWidth + 6
    end
    local navHeight = 32 - y
    nav:SetHeight(navHeight)
    local contentHeight = 48 + navHeight - 32 + nav.section:GetHeight()
    if self.settingsSelection then
        self.settingsContent:SetHeight(contentHeight + 8)
        BigBiSList.Widgets:UpdateScrollOverflow(self.settingsScroll)
    else
        self:SetContentHeight(-contentHeight)
    end
end

function UI:RenderSettingsTab()
    local parent = self.contentStaticLayer or self.contentChild
    if self.settingsSelection then
        if not self.settingsPanel then
            self.settingsPanel = BigBiSList.Widgets:CreatePanel(nil, self.body, nil, nil, "InsetFrameTemplate")
            self.settingsPanel:SetAllPoints(self.body)
            self.settingsScroll, self.settingsContent = BigBiSList.Widgets:CreateScrollFrame("BigBiSListSettingsScroll", self.settingsPanel)
            self.settingsScroll:SetPoint("TOPLEFT", self.settingsPanel, "TOPLEFT", 8, -8)
            self.settingsScroll:SetPoint("BOTTOMRIGHT", self.settingsPanel, "BOTTOMRIGHT", -28, 8)
            self.settingsScroll:SetScript("OnSizeChanged", function(_, width)
                self.settingsContent:SetWidth(width)
                local nav = self.settingsWidgetPools and self.settingsWidgetPools.navigation
                    and self.settingsWidgetPools.navigation[1]
                if self.settingsSelection and nav then self:LayoutSettingsSections(nav) end
            end)
        end
        self.settingsPanel:Show()
        parent = self.settingsContent
    else
        self:ReleaseRenderFrames(); self.renderModel = nil
        self:SetStickyHeaderMode(nil)
        if self.contentListLayer then self.contentListLayer:Hide() end
        if self.emptyLabel then self.emptyLabel:Hide() end
        for _, button in ipairs(self.emptyActions or {}) do button:Hide() end
    end
    self.hasRenderedContent = true
    parent:Show(); self:BeginSettingsRender()
    self.settingsSection = self.settingsSection or "appearance"
    local nav = self:AcquireSettingsWidget("navigation", parent, function(host)
        local frame = CreateFrame("Frame", nil, host)
        frame.buttons, frame.orderedButtons = {}, {}
        frame.section = CreateFrame("Frame", nil, frame)
        frame.section:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", -8, -12)
        frame.section:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", 8, -12)
        local sections = {{"appearance","Appearance"},{"tooltips","Tooltips"},{"hidden","Hidden Items"}}
        if BigBiSList.AcquisitionHighlights then sections[#sections + 1] = {"gearhighlights", "Gear Highlights"} end
        for index, option in ipairs(sections) do
            local key = option[1]
            local button = BigBiSList.Widgets:CreateTextButton(frame, option[2], 128, 28, function()
                self.settingsSection = key
                local scroll = self.settingsScroll or self.contentScroll
                scroll:SetVerticalScroll(0)
                self:Invalidate("presentation", "settings-section"); self:ScheduleRefresh(nil, "settings-section")
            end)
            if BigBiSList.isForever then BigBiSList.Widgets:UseSelectionUnderline(button) end
            frame.buttons[key] = button
            frame.orderedButtons[index] = button
        end
        return frame
    end)
    nav:SetPoint("TOPLEFT", parent, "TOPLEFT", 8, -4)
    nav:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -8, -4)
    for key, button in pairs(nav.buttons) do button:SetSelected(key == self.settingsSection) end
    parent = nav.section
    local y = 0
    local profile = accountDB().profile
    local function toggle(label, getter, setter, inset)
        local _, height = self:CreateSettingToggle(parent, y, label, getter, setter, inset)
        y = y - height - 4
    end
    local function action(label, text, callback)
        local _, height = self:CreateSettingAction(parent, y, label, text, callback)
        y = y - height - 4
    end
    if self.settingsSection == "appearance" then
        toggle("Show minimap button", function() return not profile.minimap.hide end, function(value)
            profile.minimap.hide = not value; if BigBiSList.RefreshMinimapButton then BigBiSList:RefreshMinimapButton() end
        end)
        toggle("Lock window position", function() return profile.window.locked end, function(value) profile.window.locked = value end)
        action("List density", profile.window.density == "compact" and "Compact" or "Comfortable", function()
            profile.window.density = profile.window.density == "compact" and "comfortable" or "compact"
            self:Invalidate("presentation", "density"); self:ScheduleRefresh(nil, "density")
        end)
        action("Restore default window size, position, scale, and details", "Reset layout", function() self:ResetWindowLayout() end)
    elseif self.settingsSection == "tooltips" then
        BigBiSList:EnsureTooltipSpecFilters()
        local tooltipSettings = {
            {"Show Big BiS List info in item tooltips", "enabled"},
            {"Show selected spec first in tooltips", "selectedSpecFirst"},
        }
        table.insert(tooltipSettings, 2, {BigBiSList.isForever and "One decision per spec" or "Compact tooltip rows by default", "compact"})
        tooltipSettings[#tooltipSettings + 1] = {"Hold Alt for detailed rankings", "showAllOnAlt"}
        for _, option in ipairs(tooltipSettings) do
            local key = option[2]
            toggle(option[1], function() return profile.tooltips[key] end, function(value)
                profile.tooltips[key] = value
                if BigBiSList.ScheduleItemTooltipRefresh then
                    BigBiSList:ScheduleItemTooltipRefresh(nil, key == "enabled" and value)
                end
            end)
        end
        local _, height = self:CreateTooltipSpecsHeader(parent, y); y = y - height - 8
        for _, classData in ipairs(BigBiSList:GetClassSpecIndex().classes or {}) do
            local className = classData.name
            local _, h, collapsed = self:CreateSettingsClassHeader(parent, y, className); y = y - h
            if not collapsed then
                for _, spec in ipairs(classData.specs or {}) do
                    local specName = spec.name
                    toggle(specName, function() return profile.tooltips.specFilters[className][specName] end,
                        function(value) self:SetTooltipSpecFilter(className, specName, value) end, 16)
                end
            end
        end
    elseif self.settingsSection == "gearhighlights" and BigBiSList.AcquisitionHighlights then
        local highlights = BigBiSList.AcquisitionHighlights
        for _, setting in ipairs(highlights.settings) do
            local key = setting[1]
            toggle(setting[2], function() return profile.gearHighlights[key] end, function(value)
                profile.gearHighlights[key] = value
                highlights:SettingsChanged(key)
            end)
        end
        if BigBiSListData.published_gear then
            y = self:RenderSituationSettings(parent, y)
        end
    else
        local hidden = {}
        for key, value in pairs(BigBiSList:GetCharacterDB().ignoredItems or {}) do
            if value then
                local id = tonumber(key)
                local item = id and BigBiSList:GetItemData(id)
                hidden[#hidden+1] = {id=id, name=item and item.name or ("Item " .. key)}
            end
        end
        table.sort(hidden, function(a,b) return lower(a.name) < lower(b.name) end)
        if #hidden == 0 then
            local note = self:AcquireSettingsWidget("hidden-empty", parent, function(host)
                local frame = CreateFrame("Frame", nil, host)
                frame.label = BigBiSList.Widgets:CreateLabel(frame, "No hidden items.")
                frame.label:SetAllPoints(); return frame
            end)
            note:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, y); note:SetSize(300, 28); y = y - 36
        else
            action(tostring(#hidden) .. " hidden items", "Restore All", function() self:RestoreAllHiddenItems() end)
            for _, item in ipairs(hidden) do
                local id = item.id
                action(item.name, "Restore", function() self:UnignoreItem(id) end)
            end
        end
    end
    parent:SetHeight(-y)
    self:LayoutSettingsSections(nav)
    if not self.settingsSelection then self:ApplySettingsNavigation() end
end

function UI:FindPlannerContext(itemId, detailData)
    local selection = self:GetSelection()
    local wantedSlot = detailData and detailData.slot
    local fallback
    for _, entry in ipairs((self.renderModel and self.renderModel.entries) or {}) do
        local row = entry.kind == "row" and entry.data or nil
        if row and row.item_id == itemId and (not detailData or detailData.variant_id == row.variant_id) then
            if not fallback then
                fallback = row
            end
            if not wantedSlot or row.slot == wantedSlot then
                return row
            end
        end
    end
    if fallback then
        return fallback
    end

    if detailData and detailData.variant_id then return detailData end
    if self:IsLevelingMode() and BigBiSList.GetItemBestLevelingUseForSpec then
        local level = BigBiSList.GetSelectedLevelingLevel and BigBiSList:GetSelectedLevelingLevel() or MAX_LEVELING_LEVEL
        return BigBiSList:GetItemBestLevelingUseForSpec(itemId, selection.class, selection.spec, level)
    end
    if BigBiSList.GetItemBestUseForSpec then
        return BigBiSList:GetItemBestUseForSpec(itemId, selection.class, selection.spec, selection.phase)
    end
    return detailData
end

function UI:BeginDetailsRender()
    self.raidAdviceBlock = nil
    self.detailsWidgetPools = self.detailsWidgetPools or {}
    self.detailsWidgetUse = {}
    for _, pool in pairs(self.detailsWidgetPools) do
        for _, frame in ipairs(pool) do
            frame:Hide()
        end
    end
end

function UI:AcquireDetailsWidget(kind, parent, createWidget)
    self.detailsWidgetPools = self.detailsWidgetPools or {}
    self.detailsWidgetUse = self.detailsWidgetUse or {}
    local pool = self.detailsWidgetPools[kind] or {}
    self.detailsWidgetPools[kind] = pool
    local index = (self.detailsWidgetUse[kind] or 0) + 1
    self.detailsWidgetUse[kind] = index
    local frame = pool[index]
    if not frame then
        frame = createWidget(parent)
        frame.__bigBisManaged = true
        pool[index] = frame
        self:CountPerformance("widgetsCreated")
    elseif frame:GetParent() ~= parent then
        frame:SetParent(parent)
    end
    frame:Show()
    frame:ClearAllPoints()
    return frame
end

function UI:GetDetailsBodyWidth(parent)
    -- RefreshDetails sets this exact width on the scroll child. Reuse it
    -- only within that render. A new request measures the viewport again.
    local request = parent == self.detailsContent and self.pendingDetailsRequest
    return request and request.width or parent:GetWidth() or DETAILS_WIDTH
end

function UI:CreateDetailsTitle(parent, text, r, g, b)
    local frame = self:AcquireDetailsWidget("title", parent, function(widgetParent)
        local created = CreateFrame("Frame", nil, widgetParent)
        local label = created:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        label:SetPoint("TOPLEFT", created, "TOPLEFT", 0, 0)
        label:SetJustifyH("LEFT")
        label:SetWordWrap(true)
        created.label = label
        return created
    end)
    frame:SetPoint("TOPLEFT", parent, "TOPLEFT", 8, -8)
    frame:SetPoint("RIGHT", parent, "RIGHT", -8, 0)

    local label = frame.label
    label:SetWidth(math.max(120, self:GetDetailsBodyWidth(parent) - 16))
    label:SetText(text or "")
    label:SetTextColor(r or 0.9, g or 0.9, b or 0.9, 1)

    local height = math.max(24, label:GetStringHeight() or 16)
    frame:SetHeight(height)
    frame.contentHeight = height + 8
    return frame
end

function UI:CreateDetailsText(parent, anchor, titleText, bodyText, bodyR, bodyG, bodyB)
    local block = self:AcquireDetailsWidget("text", parent, function(widgetParent)
        local created = CreateFrame("Frame", nil, widgetParent)
        local title = created:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        title:SetPoint("TOPLEFT", created, "TOPLEFT", 0, 0)
        title:SetJustifyH("LEFT")
        title:SetWordWrap(false)
        title:SetTextColor(1, 0.82, 0.28, 1)
        local body = created:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        body:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -3)
        body:SetJustifyH("LEFT")
        body:SetWordWrap(true)
        created.title = title
        created.body = body
        return created
    end)
    block:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -12)
    block:SetPoint("RIGHT", parent, "RIGHT", -8, 0)

    local width = math.max(120, self:GetDetailsBodyWidth(parent) - 16)
    local title = block.title
    title:SetWidth(width)
    title:SetText(titleText)

    local body = block.body
    body:SetWidth(width)
    body:SetTextColor(bodyR or 0.76, bodyG or 0.76, bodyB or 0.80, 1)
    body:SetText(bodyText or "")

    local titleHeight = math.max(13, title:GetStringHeight() or 13)
    local bodyHeight = math.max(13, body:GetStringHeight() or 13)
    local height = titleHeight + 5 + bodyHeight
    block:SetHeight(height)
    block.contentHeight = height + 12
    return block
end

function UI:IsDetailsSectionExpanded(sectionKey, defaultExpanded)
    local saved = self.expandedSellerSections and self.expandedSellerSections[sectionKey]
    if saved ~= nil then return saved end
    return defaultExpanded ~= false
end

function UI:CreateDetailsCollapsibleText(parent, anchor, sectionKey, titleText, bodyText, entryCount, defaultExpanded)
    local block = self:AcquireDetailsWidget("collapsible", parent, function(widgetParent)
        local created = CreateFrame("Frame", nil, widgetParent)
        local header = CreateFrame("Button", nil, created)
        created.header = header
        header:SetPoint("TOPLEFT")
        header:SetPoint("TOPRIGHT")
        header:SetHeight(28)
        local disclosure = created:CreateTexture(nil, "ARTWORK")
        disclosure:SetSize(12, 12)
        disclosure:SetPoint("TOPLEFT", created, "TOPLEFT", 0, -7)
        local title = created:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        title:SetPoint("TOPLEFT", created, "TOPLEFT", 18, -7)
        title:SetJustifyH("LEFT")
        title:SetWordWrap(false)
        title:SetTextColor(1, 0.82, 0.28, 1)
        local body = created:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        body:SetPoint("TOPLEFT", created, "TOPLEFT", 18, -30)
        body:SetJustifyH("LEFT")
        body:SetWordWrap(true)
        body:SetTextColor(0.76, 0.76, 0.80, 1)
        created.title = title
        created.body = body
        created.disclosure = disclosure
        header:SetScript("OnEnter", function(selfBlock)
            created.title:SetTextColor(1, 0.9, 0.48, 1)
        end)
        header:SetScript("OnLeave", function(selfBlock)
            created.title:SetTextColor(1, 0.82, 0.28, 1)
        end)
        header:SetScript("OnClick", function(selfBlock)
            selfBlock = selfBlock:GetParent()
            if not selfBlock.sectionKey then
                return
            end
            UI.expandedSellerSections = UI.expandedSellerSections or {}
            UI.expandedSellerSections[selfBlock.sectionKey] = not UI:IsDetailsSectionExpanded(selfBlock.sectionKey, selfBlock.defaultExpanded)
            UI.detailsRenderSignature = nil
            UI:RefreshDetails(UI.selectedItemId, UI.selectedItemData, UI.selectedItemMode)
        end)
        return created
    end)
    block:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -12)
    block:SetPoint("RIGHT", parent, "RIGHT", -8, 0)

    local width = math.max(120, self:GetDetailsBodyWidth(parent) - 16)
    local count = tonumber(entryCount) or 0
    for _, label in ipairs(block.matrixLabels or {}) do label:Hide() end
    for _, mark in pairs(block.matrixMarks or {}) do mark:Hide() end
    for _, target in pairs(block.matrixTargets or {}) do target:Hide() end
    local expanded = self:IsDetailsSectionExpanded(sectionKey, defaultExpanded)
    block.sectionKey, block.defaultExpanded = sectionKey, defaultExpanded
    block.title:SetWidth(width - 18)
    block.title:SetText(titleText .. (count > 0 and (" (" .. tostring(count) .. ")") or ""))
    BigBiSList.Widgets:SetIcon(block.disclosure, expanded and "chevronDown" or "chevronRight")
    block.body:SetWidth(width - 18)
    block.body:SetText(bodyText or "")

    local height = math.max(28, block.title:GetStringHeight() or 13)
    if expanded then
        block.body:Show()
        height = height + 7 + math.max(13, block.body:GetStringHeight() or 13)
    else
        block.body:Hide()
    end
    block:SetHeight(height)
    block.contentHeight = height + 12
    return block
end

function UI:RefreshDetailsHeader(entityId, entityType, itemId, data, mode, titleText, r, g, b)
    if not self.detailsHeader then return end
    local widgets = BigBiSList.Widgets
    local header = self:AcquireDetailsWidget("identity", self.detailsHeader, function(parent)
        local created = CreateFrame("Frame", nil, parent)
        local iconButton = CreateFrame("Button", nil, created)
        iconButton:SetSize(40, 40)
        iconButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        iconButton:SetPoint("LEFT", created, "LEFT", 0, 0)
        iconButton.icon = iconButton:CreateTexture(nil, "ARTWORK")
        iconButton.icon:SetAllPoints()
        iconButton.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        local name = created:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        name:SetJustifyH("LEFT")
        name:SetJustifyV("TOP")
        name:SetWordWrap(true)
        name.maxLines = 2
        name.lineHeight = 14
        local meta = created:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        meta:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -2)
        meta:SetJustifyH("LEFT")
        meta:SetWordWrap(false)
        meta:SetTextColor(0.68, 0.72, 0.78, 1)
        local menu = widgets:CreateUtilityButton(created, "menu", 28, function(button)
            if button.itemId then UI:ShowItemActionMenu(button.data, button.mode, button, "Details") end
        end, "Item actions")
        menu:SetPoint("RIGHT", created, "RIGHT", -30, 0)
        local star = widgets:CreateUtilityButton(created, "starOutline", 28, function(button)
            if not button.itemId then return end
            UI:ToggleWishlist(button.data)
        end, "Add to wishlist")
        star:SetPoint("RIGHT", menu, "LEFT", -2, 0)
        created.iconButton, created.name, created.meta = iconButton, name, meta
        created.star, created.menu = star, menu
        return created
    end)
    header:SetPoint("TOPLEFT", self.detailsHeader, "TOPLEFT", 8, -8)
    header:SetPoint("BOTTOMRIGHT", self.detailsHeader, "BOTTOMRIGHT", -8, 8)
    local width = math.max(160, (self.detailsHeader:GetWidth() or DETAILS_WIDTH) - 16)
    local metadata = trim(data and self:GetRowSlotDisplay(data))
    if metadata == "—" then metadata = "" end
    local hasMetadata = metadata ~= ""
    local textWidth = math.max(1, width - 48 - (itemId and 88 or 30) - 8)
    header.name:ClearAllPoints()
    header.name:SetPoint("TOPLEFT", header, "LEFT", 48, hasMetadata and 21 or 14)
    header.name:SetWidth(textWidth)
    header.name:SetHeight(28)
    header.name:SetTextColor(r or 0.9, g or 0.9, b or 0.9, 1)
    header.name:SetText(titleText or "Details")
    widgets:SetCellText(header.meta, metadata, 1, 12, textWidth)
    header.meta:SetShown(hasMetadata)
    if entityType == "spell" then
        self:SetSpellButton(header.iconButton, entityId, header.name, titleText, data, mode)
    elseif itemId then
        self:SetItemButton(header.iconButton, itemId, header.name, titleText, data and data.quality, data, mode)
    end
    widgets:SetCellText(header.name, header.name.fullText or titleText or "Details", 2, 14, textWidth)
    for _, button in ipairs({ header.star, header.menu }) do
        button.itemId, button.data, button.mode = itemId, data or { item_id = itemId }, mode
        if itemId then button:Show() else button:Hide() end
    end
    if itemId then
        local wishlisted = self:IsWishlisted(header.star.data)
        widgets:SetIcon(header.star.icon, wishlisted and "starFilled" or "starOutline")
        if header.star.SetSelected then header.star:SetSelected(wishlisted) end
        widgets:BindTooltip(header.star, wishlisted and "Remove from wishlist" or "Add to wishlist")
    end
    self.detailsIdentity = header
end

function UI:CreateDetailsFields(parent, anchor, titleText, fields)
    local block = self:AcquireDetailsWidget("fields", parent, function(widgetParent)
        local created = CreateFrame("Frame", nil, widgetParent)
        created.title = created:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        created.title:SetPoint("TOPLEFT", created, "TOPLEFT", 0, 0)
        created.title:SetTextColor(1, 0.82, 0.28, 1)
        created.fields = {}
        return created
    end)
    block:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -12)
    block:SetPoint("RIGHT", parent, "RIGHT", -8, 0)
    block.title:SetText(titleText)
    local width = math.max(120, self:GetDetailsBodyWidth(parent) - 16)
    local labelWidth = math.min(82, width * 0.3)
    local y = 23
    for _, pair in ipairs(block.fields) do pair.label:Hide(); pair.value:Hide() end
    for index, field in ipairs(fields or {}) do
        local pair = block.fields[index]
        if not pair then
            pair = { label = block:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"), value = block:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall") }
            block.fields[index] = pair
        end
        for _, label in ipairs({ pair.label, pair.value }) do
            label:ClearAllPoints()
            label:SetJustifyH("LEFT")
            label:SetWordWrap(true)
            label:Show()
        end
        pair.label:SetPoint("TOPLEFT", block, "TOPLEFT", 0, -y)
        pair.label:SetWidth(labelWidth)
        pair.label:SetTextColor(0.62, 0.66, 0.72, 1)
        pair.label:SetText(field.label)
        pair.value:SetPoint("TOPLEFT", block, "TOPLEFT", labelWidth + 8, -y)
        pair.value:SetWidth(width - labelWidth - 8)
        pair.value:SetTextColor(0.82, 0.85, 0.9, 1)
        pair.value:SetText(field.value)
        y = y + math.max(14, pair.label:GetStringHeight() or 14, pair.value:GetStringHeight() or 14) + 4
    end
    block:SetHeight(y)
    block.contentHeight = y + 12
    return block
end

function UI:GetDetailsPhaseRankings(itemId, data)
    local selection = self:GetItemContext()
    local summary = BigBiSList.GetWishlistExpansionSummary
        and BigBiSList:GetWishlistExpansionSummary(itemId, selection.class, selection.spec, selection.phase, data and data.variant_id)
    if BigBiSList.isForever and summary and summary.class_relevant then return summary.spec_rankings end
    return (summary and summary.relevant_spec_rankings) or (data and (data.relevant_spec_rankings or data.spec_rankings)) or {}
end

function UI:GetDetailsEquipmentComparison(data)
    if not data or not data.item_id or not data.slot or data.leveling or self:IsLevelingMode() or not BigBiSList.GetEquipmentComparisonContexts then return {} end
    local selection = self:GetItemContext()
    local lines = {}
    if self.slotComparison and data.comparison then
        local prefix = BigBiSList.isForever and "Compare with " or "Compared with "
        appendText(lines, prefix .. self:GetComparisonReferenceLabel(self.slotComparison.reference))
        appendText(lines, data.comparison.explanation)
        for _, pair in ipairs(data.comparison.evidence or {}) do
            local candidate, reference = pair.candidate or {}, pair.reference or {}
            local candidateRating = BigBiSList:GetGuideRatingDisplay(candidate.original_rating) or "Unrated"
            local comparedRating = BigBiSList:GetGuideRatingDisplay(reference.original_rating) or "Unrated"
            appendText(lines, candidateRating .. " / " .. comparedRating)
            appendText(lines, type(candidate.conditions) == "table" and table.concat(candidate.conditions, ", ") or candidate.conditions)
            appendText(lines, candidate.source_url)
        end
        return lines
    end
    if BigBiSList.isForever then return lines end
    local contexts = BigBiSList:GetEquipmentComparisonContexts(selection.class, selection.spec, selection.phase, self.currentOwned, data.slot)
    for _, context in ipairs(contexts) do
        local position = context.slot or data.slot
        if context.occupancy == "blocked" then
            appendText(lines, position .. ": occupied by a two-handed weapon; compare the full weapon setup.")
        elseif context.occupancy == "empty" then
            appendText(lines, position .. ": Empty")
        elseif context.item_id then
            local comparison = BigBiSList:CompareRecommendationItems(data.item_id, context.item_id, selection.class, selection.spec, selection.phase, data.slot, context, data)
            appendText(lines, position .. ": " .. (context.name or ("Item " .. context.item_id)))
            appendText(lines, comparison.explanation)
        else
            appendText(lines, position .. ": equipment information is not available.")
        end
    end
    for _, alternative in ipairs(data.owned_alternatives or {}) do
        local item = BigBiSList.GetItemData and BigBiSList:GetItemData(alternative.item_id)
        local name = (UI:GetItemInfo(alternative.item_id)) or (item and item.name) or ("Item " .. alternative.item_id)
        appendText(lines, "Already owned: " .. name .. " (" .. ownershipStateLabel(alternative.state) .. ")")
        appendText(lines, alternative.comparison and alternative.comparison.explanation)
    end
    return lines
end

function UI:CreateDetailsHistory(parent, anchor, data, mode)
    local history = self:GetRowRecommendationHistory(data)
    if not history then return nil end
    local selection = self:GetItemContext()
    local live = BigBiSList:GetLivePhaseKey()
    local lines = {}
    for _, cell in ipairs(history.phase_cells or {}) do
        local prefix = cell.phase_label or BigBiSList:GetPhaseDisplayName(cell.phase)
        if cell.phase == selection.phase then prefix = prefix .. " (Target)" end
        if cell.phase == live then prefix = prefix .. " (Live)" end
        appendText(lines, prefix .. ": " .. cell.label)
    end
    appendText(lines, "Not listed means no recommendation is recorded; it does not mean the item becomes obsolete.")
    local key = "item:" .. data.item_id .. ":history:" .. selection.class .. ":" .. selection.spec .. ":" .. tostring(data.slot or "")
    return self:CreateDetailsCollapsibleText(parent, anchor, key, selection.spec .. " recommendations", table.concat(lines, "\n"), nil, false)
end

function UI:RefreshItemActions()
    local row = self.detailsCompareButton and self.detailsCompareButton.boundData
    if not row or not self.detailsSaveButton then return end
    self.detailsSaveButton.label:SetText(self:IsWishlisted(row) and "Remove" or "Save")
    local hidden = BigBiSList:GetCharacterDB().ignoredItems[tostring(row.item_id)]
    self.detailsHideButton.label:SetText(hidden and "Restore" or "Hide")
end

function UI:RefreshDetailsActions(data, mode)
    if not self.detailsActionStrip then return end
    local statRank = BigBiSList.ForeverGearRating and data and (mode == "gear" and data.stat_rank ~= nil
        or (mode == "wishlist" or mode == "leveling") and BigBiSList.ForeverGearRating:GetRowItem(data) ~= nil)
    local visible = not self.slotComparison and self.OpenSlotComparison and data and data.item_id and data.slot
        and not data.spell_id and (statRank or (not self:IsLevelingMode() and mode ~= "leveling" and mode ~= "enhance"))
        and not data.enhancement_kind
    visible = visible and true or false
    local button = self.detailsCompareButton
    button.boundData, button.boundMode = visible and data or nil, visible and mode or nil
    button.statRank = statRank
    self:RefreshItemActions()
    self.detailsActionStrip:SetShown(visible)
    if self.detailsActionsVisible ~= visible then
        self.detailsActionsVisible = visible
        self.detailsScroll:ClearAllPoints()
        self.detailsScroll:SetPoint("TOPLEFT", visible and self.detailsActionStrip or self.detailsHeader, "BOTTOMLEFT", 8, -4)
        self.detailsScroll:SetPoint("BOTTOMRIGHT", self.details, "BOTTOMRIGHT", -28, 8)
        self.detailsRenderSignature = nil
    end
end

function UI:CreateDetailsPhaseMatrix(parent, anchor, itemId, data, defaultExpanded)
    local rankings = self:GetDetailsPhaseRankings(itemId, data)
    if #rankings == 0 then return nil end
    local sectionKey = "item:" .. tostring(itemId) .. ":phase-matrix"
    local block = self:CreateDetailsCollapsibleText(parent, anchor, sectionKey, "Phase rankings", "", #rankings, defaultExpanded)
    block.matrixLabels = block.matrixLabels or {}
    block.matrixMarks = block.matrixMarks or {}
    block.matrixTargets = block.matrixTargets or {}
    for _, label in ipairs(block.matrixLabels) do label:Hide() end
    for _, mark in pairs(block.matrixMarks) do mark:Hide() end
    if not self:IsDetailsSectionExpanded(sectionKey, defaultExpanded) then return block end
    block.body:Hide()
    local selection = self:GetItemContext()
    local livePhase = BigBiSList:GetLivePhaseKey()
    local phases = self:GetRankingPhases(selection.phase)

    local width = math.max(180, self:GetDetailsBodyWidth(parent) - 16)
    local specWidth = math.min(92, width * 0.3)
    local cellWidth = (width - specWidth) / math.max(1, #phases)
    local labelIndex = 0
    local function cell(text, x, y, cellSize, selected, tooltipText)
        labelIndex = labelIndex + 1
        local label = block.matrixLabels[labelIndex]
        if not label then label = block:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); block.matrixLabels[labelIndex] = label end
        label:ClearAllPoints()
        label:SetPoint("TOPLEFT", block, "TOPLEFT", x, -y)
        label:SetWidth(cellSize)
        label:SetJustifyH(x == 0 and "LEFT" or "CENTER")
        label:SetWordWrap(false)
        label:SetTextColor(selected and 1 or 0.76, selected and 0.84 or 0.8, selected and 0.4 or 0.88, 1)
        label:SetText(text)
        BigBiSList.Widgets:SetCellText(label, text, 1, 13, cellSize)
        label:Show()
        if tooltipText and tooltipText ~= "" then
            local target = block.matrixTargets[labelIndex]
            if not target then target = CreateFrame("Button", nil, block); block.matrixTargets[labelIndex] = target end
            target:ClearAllPoints()
            target:SetPoint("TOPLEFT", block, "TOPLEFT", x, -y + 2)
            target:SetSize(cellSize, 20)
            BigBiSList.Widgets:BindTooltip(target, tooltipText)
            target:Show()
        end
    end
    local phaseLabels = { PR = "Pre", T4 = "T4", T5 = "T5", T6 = "T6", ZA = "ZA", SWP = "SWP" }
    local matrixHeight = 32 + (#rankings + 1) * 22
    cell("Spec", 0, 32, specWidth, false)
    for index, phase in ipairs(phases) do
        local x = specWidth + (index - 1) * cellWidth
        cell(phaseLabels[phase] or phase, x, 32, cellWidth, phase == selection.phase)
        if phase == selection.phase or phase == livePhase then
            local mark = block.matrixMarks[index]
            if not mark then mark = block:CreateTexture(nil, "BACKGROUND"); block.matrixMarks[index] = mark end
            mark:ClearAllPoints()
            mark:SetPoint("TOPLEFT", block, "TOPLEFT", x + 1, -30)
            mark:SetSize(cellWidth - 2, phase == selection.phase and (matrixHeight - 30) or 2)
            mark:SetColorTexture(phase == selection.phase and 1 or 0.3, phase == selection.phase and 0.72 or 0.75, phase == selection.phase and 0.22 or 1, phase == selection.phase and 0.12 or 0.9)
            mark:Show()
        end
        if phase == livePhase and phase == selection.phase then
            local mark = block.matrixMarks[#phases + 1]
            if not mark then mark = block:CreateTexture(nil, "BACKGROUND"); block.matrixMarks[#phases + 1] = mark end
            mark:ClearAllPoints(); mark:SetPoint("TOPLEFT", block, "TOPLEFT", x + 1, -30)
            mark:SetSize(cellWidth - 2, 2); mark:SetColorTexture(0.3, 0.75, 1, 0.9); mark:Show()
        end
    end
    for rowIndex, ranking in ipairs(rankings) do
        cell(ranking.spec or ranking.spec_name or "Spec", 0, 32 + rowIndex * 22, specWidth, ranking.spec == selection.spec, ranking.spec or ranking.spec_name)
        local history = BigBiSList.GetRecommendationHistory and BigBiSList:GetRecommendationHistory(itemId, selection.class, ranking.spec, selection.phase, data and data.slot,
            data and (data.variant_id or data.stat_identity), data and ranking.spec == selection.spec and data.published_pick or nil,
            data and data.inventorySlotId)
        for phaseIndex, phase in ipairs(phases) do
            local phaseCell = (ranking.phases or ranking.phase_rankings or {})[phase]
            local label = type(phaseCell) == "table" and (phaseCell.short_label or phaseCell.label) or phaseCell
            if history then label = history.phases[phase].label end
            local shortLabels = { ["Best in slot"] = "BiS", Alternative = "Alt", Optional = "Opt", ["Best (Alt)"] = "Alt" }
            local useLines, seen = {}, {}
            for _, use in ipairs(history and history.phases[phase].uses or {}) do
                if use.class == selection.class and use.spec == ranking.spec and use.phase == phase then
                    local useLabel = use.published_pick and BigBiSList:GetGuideRatingDisplay(use.rank_label) or displayRankInfo(use)
                    local line = useLabel .. (use.slot and (" · " .. use.slot) or "")
                    if trim(use.context) ~= "" then line = line .. "\n" .. use.context end
                    if trim(use.source_note) ~= "" then line = line .. "\n" .. use.source_note end
                    if not seen[line] then table.insert(useLines, line); seen[line] = true end
                end
            end
            local tooltipText = (ranking.spec or "Spec") .. " · " .. BigBiSList:GetPhaseDisplayName(phase)
                .. "\n" .. (#useLines > 0 and table.concat(useLines, "\n\n") or (label or "Not ranked"))
            local display = shortLabels[label] or label or "—"
            if BigBiSList.isForever and label then
                display = label == "Best in slot" and "BiS" or BigBiSList:GetGuideRatingDisplay(label)
            end
            cell(display, specWidth + (phaseIndex - 1) * cellWidth, 32 + rowIndex * 22, cellWidth, false, tooltipText)
        end
    end
    cell("Selected: " .. BigBiSList:GetPhaseDisplayName(selection.phase) .. "   Live: "
        .. (livePhase and BigBiSList:GetPhaseDisplayName(livePhase) or "Unknown"), 0, matrixHeight + 5, width, false)
    cell("Guide ratings depend on their tier and setup.", 0, matrixHeight + 21, width, false)
    local height = matrixHeight + 38
    block:SetHeight(height)
    block.contentHeight = height + 12
    return block
end

function UI:FormatDetailsRoutes(options, context)
    local blocks = {}
    for _, option in ipairs(options or {}) do
        local hasCards = context and self.GetDetailsSourceItems and #self:GetDetailsSourceItems(option, context) > 0
        local lines = self:GetSellerDetailLines(option, hasCards) or {}
        if #lines == 0 then appendText(lines, self:GetAccessOptionDisplayText(option)) end
        if #(option.requirements or {}) > 0 then appendText(lines, self:FormatRequirements(option)) end
        if #lines > 0 then table.insert(blocks, table.concat(lines, "\n")) end
    end
    return table.concat(blocks, "\n\n")
end

function UI:BuildPhaseUseText(itemId)
    local selection = self:GetSelection()
    local uses = BigBiSList:GetItemUses(itemId, selection.phase)
    local parts = {}

    for _, phaseKey in ipairs(BigBiSList:GetPhaseOrder()) do
        local bestUse
        for _, use in ipairs(uses) do
            if use.class == selection.class and use.spec == selection.spec and use.phase == phaseKey then
                if not bestUse or (use.rank_group == "bis" and bestUse.rank_group ~= "bis") then
                    bestUse = use
                end
            end
        end

        if bestUse then
            local tagLabel = displayRankInfo(bestUse)
            table.insert(parts, BigBiSList:GetPhaseDisplayName(phaseKey) .. " " .. tagLabel .. " " .. bestUse.slot)
        end
    end

    if #parts == 0 then
        return "No expansion ranking for this setup."
    end

    return table.concat(parts, "\n")
end

function UI:ApplyDetailsScrollGeometry(contentHeight, viewportHeight)
    local scroll = self.detailsScroll
    local height = math.max(contentHeight or 0, viewportHeight)
    self.detailsContent:SetHeight(height)
    if scroll.UpdateScrollChildRect then scroll:UpdateScrollChildRect() end
    if scroll.GetVerticalScroll and scroll.SetVerticalScroll then
        local offset = tonumber((scroll:GetVerticalScroll())) or 0
        local clamped = math.max(0, math.min(offset, height - viewportHeight))
        if offset ~= clamped then scroll:SetVerticalScroll(clamped) end
    end
end

function UI:RefreshDetailsLayout()
    local request = self.pendingDetailsRequest
    if request then
        return self:RefreshDetails(request.itemId, request.data, request.mode)
    end
    return self:RefreshDetails(self.selectedItemId, self.selectedItemData, self.selectedItemMode)
end

function UI:RefreshDetails(itemId, detailData, detailMode)
    if not self:IsInspectorVisible() or not self.detailsContent then
        return
    end
    self:RefreshDetailsActions(detailData, detailMode)

    local content = self.detailsContent
    self.pendingDetailsRequest = { itemId = itemId, data = detailData, mode = detailMode }
    local detailsWidth = self.detailsScroll and self.detailsScroll:GetWidth() or 0
    local detailsHeight = self.detailsScroll and self.detailsScroll:GetHeight() or 0
    -- Native frame geometry can settle after Show(), before its size event arrives.
    -- Keep the request pending rather than measuring and caching a zero-size body.
    if not detailsWidth or detailsWidth <= 0 or not detailsHeight or detailsHeight <= 0 then
        if BigBiSList.isForever and not itemId and self.detailsWidgetUse and self.detailsWidgetUse.identity then
            self:BeginDetailsRender()
        end
        return
    end
    self.pendingDetailsRequest.width = detailsWidth
    content:SetWidth(detailsWidth)
    local versions = self.domainVersions or {}
    local calculationKey = "calculation:" .. tostring(detailData and detailData.stat_identity or itemId)
    local calculationOpen = self:IsDetailsSectionExpanded(calculationKey, false)
    local readOnly = self:IsPassiveGearList(detailMode)
    local gearView, summary, record, rated = self:GetLevelingGearView(detailData, detailMode, nil, readOnly,
        not readOnly and (detailMode ~= "gear" or calculationOpen))
    local stronger = gearView and calculationOpen and BigBiSList.ForeverGearRating:GetLevelingSuccessor(summary, rated)
    local swap = gearView and gearView.swap
    local gearSlot = detailMode == "gear" and detailData and detailData.usesGearRating
    local detailContext = self:GetItemContext()
    local contextPhase = self.slotComparison and detailContext.phase or self:GetEffectivePhaseKey()
    local selectedReference = detailMode == "comparison" and self.slotComparison and self.slotComparison.reference
    local rating, widgets = BigBiSList.ForeverGearRating, BigBiSList.Widgets
    local heldSwap = gearSlot and detailData.gearSwap
    local whySwap = heldSwap or swap
    local function matchesSelection()
        local reference = detailMode == "comparison" and self.slotComparison and self.slotComparison.reference
        return self.selectedItemData == detailData and self.selectedItemId == itemId and self.selectedItemMode == detailMode
            and reference == selectedReference and self:IsInspectorVisible()
    end
    local function refreshEvidence()
        self.detailsRenderSignature = nil
        self:RefreshDetails(itemId, detailData, detailMode)
    end
    local advisory = not readOnly and whySwap
        and self:QueueGearAdvisory(detailData, detailMode, whySwap, true, matchesSelection, refreshEvidence)
    local raidAdvice
    if detailData and detailData.phase == "raid-1" and detailData.stat_identity then
        if detailData.raidDelta or detailData.raidPurposes or detailData.raidSetNote or detailData.comparison then
            raidAdvice = self:CheckedRaidAdvice(detailData, detailData.item_link)
        else
            raidAdvice = self:RaidSwapText(detailData)
        end
    end
    local routeFirst = self.routeFirstKey and self.routeFirstKey==self.selectedRowKey
    local signature = table.concat({
        raidAdvice or "", routeFirst and "route" or "",
        tostring(itemId or "none"),
        tostring(detailMode or ""),
        tostring(detailData or ""),
        tostring(detailContext.class), tostring(detailContext.spec), tostring(contextPhase),
        tostring(versions.details or 0), tostring(self.questRevision or 0),
        tostring(math.floor((detailsWidth or 0) + 0.5)),
        summary and tostring(summary.revision) or "",
        stronger and tostring(stronger.level) or "",
        tostring(swap), tostring(selectedReference), tostring(rated), tostring(advisory),
        gearSlot and tostring(detailData.gearRated) or "", gearSlot and (detailData.gearNextStep or "") or "",
    }, ":")
    local function reveal()
        local destination = self.detailsDestination
        if not destination then return end
        self.detailsDestination = nil
        local at = self.detailsOffsets and self.detailsOffsets[destination] or 0
        self.detailsScroll:SetVerticalScroll(math.min(at, self.detailsScroll:GetVerticalScrollRange()))
    end
    if self.detailsRenderSignature == signature then
        reveal()
        self:ApplyDetailsScrollGeometry(self.detailsContentHeight, detailsHeight)
        self.pendingDetailsRequest = nil
        return
    end
    if not readOnly and swap and rating:SwapExplanationPending(swap, calculationOpen) then
        local request = self.detailsExplanationRequest
        if not request or (request.job and request.job.state == "cancelled") or request.swap ~= swap
            or request.data ~= detailData or request.calculation ~= calculationOpen
            or request.reference ~= selectedReference then
            request = {swap = swap, data = detailData, calculation = calculationOpen, reference = selectedReference}
            self.detailsExplanationRequest = request
            local function current() return self.detailsExplanationRequest == request and matchesSelection() end
            request.job = rating:QueueSwapExplanation(swap, 0, current, refreshEvidence, calculationOpen)
            if request.job then
                request.job.onFinished = function(job)
                    if job.state ~= "failed" or not matchesSelection() then return end
                    if self.detailsExplanationRequest and self.detailsExplanationRequest ~= request then return end
                    self.detailsExplanationRequest = request
                    self:ReportGearWorkFailure(job.error)
                end
            end
        end
    else self.detailsExplanationRequest = nil end
    -- Only completed renders may be reused. A failure after the fixed header has
    -- been bound must leave the next layout pass free to rebuild the body.
    self.detailsRenderSignature = nil
    self:CountPerformance("detailsBuilds")
    if self.dirtyDomains then
        self.dirtyDomains.details = true
    end
    self:BeginDetailsRender()
    self.detailsOffsets = {}
    local function finish(contentHeight)
        self:ApplyDetailsScrollGeometry(contentHeight, detailsHeight)
        self.detailsContentHeight = contentHeight
        reveal()
        self.detailsRenderSignature = signature
        self.pendingDetailsRequest = nil
        if self.dirtyDomains then self.dirtyDomains.details = nil end
    end

    if not itemId then
        local emptyFrame = self:AcquireDetailsWidget("empty", content, function(widgetParent)
            local created = CreateFrame("Frame", nil, widgetParent)
            local label = created:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            label:SetPoint("TOPLEFT", created, "TOPLEFT", 0, 0)
            label:SetPoint("RIGHT", created, "RIGHT", 0, 0)
            label:SetJustifyH("LEFT")
            label:SetWordWrap(true)
            label:SetTextColor(0.72, 0.72, 0.76, 1)
            created.label = label
            return created
        end)
        emptyFrame:SetPoint("TOPLEFT", content, "TOPLEFT", 8, -8)
        emptyFrame:SetPoint("RIGHT", content, "RIGHT", -8, 0)
        emptyFrame:SetHeight(72)
        local label = emptyFrame.label
        label:SetText("Select an item to see why it’s a pick and where to get it.")
        finish(80)
        return
    end

    local entityType = detailData and (detailData.entity_type or (detailData.spell_id and "spell")) or self.selectedEntityType or "item"
    local entityId = detailData and (detailData.entity_id or detailData.spell_id or detailData.item_id) or itemId
    local detailItemId = entityType == "item" and ((detailData and detailData.item_id) or entityId) or nil

    self.selectedItemId = entityId
    self.selectedItemData = detailData
    self.selectedItemMode = detailMode
    self.selectedEntityType = entityType
    local index = BigBiSList:GetDataIndex()
    local item = detailItemId and index.itemsById[detailItemId] or nil
    local plannerContext = not readOnly and not gearView and not self.slotComparison and detailItemId and not (detailData and detailData.stat_rank)
        and (detailData and detailData.priority and detailData or self:FindPlannerContext(detailItemId, detailData)) or nil

    local titleQualityItem = item or (detailData and detailData.quality and { quality = detailData.quality }) or nil
    local r, g, b = itemQualityColor(titleQualityItem)
    if entityType == "spell" then
        r, g, b = 1, 0.82, 0.28
    end
    local titleText = (detailData and detailData.name) or (item and item.name) or ((entityType == "spell" and "Spell " or "Item ") .. tostring(entityId))
    self:RefreshDetailsHeader(entityId, entityType, detailItemId, detailData or item, detailMode, titleText, r, g, b)
    local anchor = self:AcquireDetailsWidget("start", content, function(parent) return CreateFrame("Frame", nil, parent) end)
    anchor:SetPoint("TOPLEFT", content, "TOPLEFT", 8, 4)
    anchor:SetSize(1, 1)
    local contentHeight = 5

    local accessData = detailData or item or {}
    local displayOption, accessEvaluation, sellerGroups = self:GetSelectedAcquisitionRoute(accessData)
    local brief, general
    if detailItemId and self.AcquisitionBrief then
        brief, general = self:AcquisitionBrief(detailItemId, detailData and detailData.item_link)
    end
    local function showAdvice()
        anchor = self:CreateDetailsText(content, anchor, detailMode == "comparison" and "Comparison" or "For you", raidAdvice)
        self.raidAdviceBlock = anchor
        contentHeight = contentHeight + anchor.contentHeight
    end
    -- Lead with a real swap. With no comparison yet, put the route before
    -- the explanation of which item facts are still missing.
    local compared = raidAdvice and not routeFirst and (detailData.raidDelta or detailData.raidPurposes or detailData.raidSetNote or detailData.comparison)
    if compared then showAdvice() end
    local routeText = detailData and detailData.discoveryRoute
    -- A named route already carries its requirements. Keep extra source
    -- evidence below those controls, without delaying a live quest step.
    local primary = routeText or brief and not (general and displayOption and not (detailData and detailData.discoveryOnly))
        and brief:match("^[^\n]+")
    local price, sellerStep
    if routeText and self.ReportedVendorStep then price, sellerStep = self:ReportedVendorStep(detailData) end
    if primary then
        anchor = self:CreateDetailsText(content, anchor, "Acquisition", price or primary)
        contentHeight = contentHeight + anchor.contentHeight
    end
    if raidAdvice and not compared then showAdvice() end
    local function evidence()
        if brief then
            local other = {}
            for line in brief:gmatch("[^\n]+") do
                if not primary or not primary:find(line, 1, true) then other[#other+1] = line end
            end
            if #other > 0 then
                anchor = self:CreateDetailsText(content, anchor, "Source details", table.concat(other, "\n"))
                contentHeight = contentHeight + anchor.contentHeight
            end
        end
        if detailData and detailData.phase == "raid-1" and detailData.stat_identity then
            local lines = self:RaidGuideDetails(detailData, true)
            if #lines > 0 then
                anchor = self:CreateDetailsText(content, anchor, "Raid guides", table.concat(lines, "\n"))
                contentHeight = contentHeight + anchor.contentHeight
            end
        end
    end
    if detailData and detailData.discoveryPending then
        anchor = self:CreateDetailsText(content, anchor, sellerStep and "Next step" or "Provisional",
            sellerStep or BigBiSList:DiscoveryExplanation(detailData.slot, raidAdvice ~= nil))
        contentHeight = contentHeight + anchor.contentHeight
        if detailData.discoveryOnly then
            evidence()
            finish(contentHeight + 16)
            return
        end
    end
    local guideRow = self:IsPublishedGuideRow(detailData, detailMode)
    local claim = guideRow and detailData.published_pick
    local guidePhase = detailData and detailData.phase or contextPhase
    if not guideRow and rating and detailData and detailItemId and guidePhase ~= LEVELING_PHASE_KEY then
        local evidence = rating:GetPublishedSituations(detailData.class or detailContext.class, detailData.spec or detailContext.spec,
            guidePhase, detailItemId, detailData.item_link, nil, nil, nil, detailData.inventorySlotId)
        claim = evidence and evidence.recommendation
        guideRow = claim ~= nil
    end
    local recommendationLines = {}
    if detailData and detailData.wishlist_any then appendText(recommendationLines, "Saved · Any version") end
    if detailData and detailData.guideSpecialty then appendText(recommendationLines, detailData.guideSpecialty) end
    if gearView and not rated and not guideRow then appendText(recommendationLines, gearView.today or gearView.strength) end
    if not gearView and not guideRow then
        if not detailData or not detailData.stat_rank or detailData.bestUse or detailData.guide_note then
            appendText(recommendationLines, self:GetRowRecommendationText(detailData or plannerContext, detailMode))
        end
        if detailData and detailData.slot then
            local detailPhase = detailData.phase or (detailData.bestUse and detailData.bestUse.phase)
            local selectedPhase = BigBiSList:GetPhaseDisplayName(detailPhase or contextPhase)
            appendText(recommendationLines, selectedPhase .. " - " .. detailData.slot)
        end
    end

    local ownershipState, ownershipText
    if detailData and rawget(detailData, "enhancementPlan") then
        for _, line in ipairs(self:EnhancementDetails(detailData)) do appendText(recommendationLines, line) end
    elseif detailData and (detailData.enhancement_kind == "gem" or detailData.enhancement_kind == "enchant") then
        local appliedSummary = self:GetEnhancementAppliedSummary(detailData)
        appendText(recommendationLines, "Applied: " .. appliedSummary.label)
        for _, line in ipairs(appliedSummary.lines or {}) do
            appendText(recommendationLines, line)
        end
        if appliedSummary.state == "missing" and appliedSummary.detail and appliedSummary.detail ~= "" then
            appendText(recommendationLines, appliedSummary.detail)
        end
    elseif detailItemId then
        ownershipState = detailData and detailData.stat_identity and detailData.owned_state
            or BigBiSList.isForever and detailData and detailData.variant_id and self:GetRowOwnershipState(detailData)
            or self:GetOwnershipState(detailItemId, detailData and detailData.item_ids)
        ownershipText = ownershipStateLabel(ownershipState)
        if ownershipState == "bank" and self.currentOwned and self.currentOwned.bankUpdatedAt and self.currentOwned.bankUpdatedAt ~= "" then
            ownershipText = ownershipText .. " - bank cache " .. self.currentOwned.bankUpdatedAt
        elseif ownershipState == "missing" and not BigBiSList.isForever and self.currentOwned and not self.currentOwned.bankScanned then
            ownershipText = ownershipText .. " - open your bank once to include banked items"
        end
        if not detailItemId then appendText(recommendationLines, ownershipText) end
    elseif detailData and detailData.ownership_state then
        ownershipText = detailData.ownership_label or ownershipStateLabel(detailData.ownership_state)
        if detailData.ownership_detail and detailData.ownership_detail ~= "" then
            ownershipText = ownershipText .. " - " .. detailData.ownership_detail
        end
        if not detailItemId then appendText(recommendationLines, ownershipText) end
    end
    if not gearView and not guideRow then appendText(recommendationLines, upgradeComparisonText(detailData or plannerContext)) end
    local scoringLabel = detailData and detailData.scoring_label
    if scoringLabel then
        appendText(recommendationLines, scoringLabel)
        if detailData.scoring_basis == "active_build" then
            appendText(recommendationLines, "Talent evidence from Blizzard client data via Wago Tools and EG Link (CC BY 4.0).")
        end
    end
    if not gearView and not guideRow and detailItemId and detailMode ~= "leveling" and detailMode ~= "enhance"
        and not (detailData and detailData.stat_rank) then
        for _, line in ipairs(self:GetDetailsEquipmentComparison(detailData)) do appendText(recommendationLines, line) end
    end

    local requirementData = (accessData and accessData.requirements and #accessData.requirements > 0) and accessData or item
    local optionEvaluation = accessEvaluation.optionEvaluation
    local option = optionEvaluation and optionEvaluation.option
    if not gearView and (detailMode == "leveling" or (detailData and detailData.leveling)) and detailData then
        appendText(recommendationLines, detailData.level_value_text)
        appendText(recommendationLines, detailData.guide_note)
        appendText(recommendationLines, detailData.section)
    end
    local function appendRecommendation()
        if guideRow then return end
        local placement = rated or (detailData and detailData.stat_rank)
        if placement then
            local service = BigBiSList.ForeverGearRating
            local lines = {}
            if calculationOpen then
                local breakdown = widgets:SwapExplanationLines(swap, gearView and gearView.comparisonBasis, true)
                lines = breakdown or (gearView and service:LevelingPresentationLines(gearView, true)) or {}
                for _, line in ipairs(service:EffectComparisonLines(swap, true) or {}) do appendText(lines, line) end
                local exact = service:DescriptionLines(placement)
                exact[2] = "Default spec weights · " .. exact[2]
                for _, line in ipairs(exact) do appendText(lines, line) end
                if gearSlot then
                    appendText(lines, detailData.recommendation_summary)
                    appendText(lines, detailData.guide_note)
                    if placement.status == "utility" then
                        for _, effect in ipairs(placement.item and placement.item.effects or {}) do appendText(lines, effect) end
                    end
                end
                for _, range in ipairs(record and record.strength or {}) do
                    local text = service:LevelingRangeText(range)
                    if text ~= gearView.range and text ~= gearView.strength then appendText(lines, text) end
                end
                if stronger then
                    local label = stronger.conditional and "Estimated stronger at Level " or "Stronger at Level "
                    appendText(lines, label .. stronger.level .. " · " .. stronger.name)
                end
                if placement.rank and placement.total > 1 then appendText(lines, string.format("%.1f points", placement.score)) end
            end
            anchor = self:CreateDetailsCollapsibleText(content, anchor, calculationKey, "Rank and calculation", table.concat(lines, "\n"), nil, false)
            contentHeight = contentHeight + anchor.contentHeight
        end
    end
    if gearView then
        local why = {}
        local purposes, qualification = widgets:PurposeRows(whySwap, heldSwap and {comparisonBasis = "owned"} or gearView, advisory, true)
        for _, purpose in ipairs(purposes) do
            why[#why + 1] = purpose.purpose .. " " .. purpose.verdict:lower()
            for _, line in ipairs(widgets:PurposeExplanationLines(purpose, guideRow)) do appendText(why, line) end
            appendText(why, purpose.qualification)
        end
        appendText(why, qualification)
        if gearSlot then
            appendText(why, gearView.comparisonDetail)
            appendText(why, gearView.personalScope)
            if not guideRow and rated and rated.rank then
                appendText(why, gearView.strength .. " of " .. rated.total .. " ranked options"
                    .. (rated.score_percent and (" · " .. rated.score_percent .. "% of the top item's score") or ""))
                appendText(why, gearView.rankNote)
            end
            if detailData.gearNextStep then appendText(why, "Next · " .. detailData.gearNextStep) end
        end
        if gearSlot and detailData.gearAction and swap then
            appendText(why, gearView.tileAction)
            for _, incoming in ipairs(detailData.gearAction.incoming or {}) do appendText(why, incoming.name) end
            for _, line in ipairs(widgets:SwapExplanationLines(swap, "equipped", true) or {}) do appendText(why, line) end
        end
        if not gearSlot and not qualification then appendText(why, gearView.comparisonDetail) end
        appendText(why, detailData and detailData.lookupReason)
        if not gearSlot then appendText(why, ownershipText) end
        if #why > 0 then recommendationLines = why end
    end
    if detailData and detailData.equipReason then
        recommendationLines = {detailData.equipReason}
        for _, line in ipairs(detailData.equipExplanation or {}) do appendText(recommendationLines, line) end
    end
    if guideRow then
        local grade, gradeR, gradeG, gradeB = widgets:PublishedGuideRank(claim)
        local guide = {widgets:ColorText(grade, gradeR, gradeG, gradeB)}
        if claim then
            appendText(guide, claim.condition)
            if claim.tabs and (claim.kind == "outfit" or claim.kind == "planner") then
                appendText(guide, table.concat(claim.tabs, " / "))
            end
        end
        for _, line in ipairs(recommendationLines) do guide[#guide + 1] = line end
        recommendationLines = guide
    end
    self.detailsOffsets.guide = contentHeight
    self.detailsOffsets.assessment = contentHeight
    local seenLines, unique = {}, {}
    for _, line in ipairs(recommendationLines) do
        if not seenLines[line] then unique[#unique+1], seenLines[line] = line, true end
    end
    recommendationLines = unique
    anchor = self:CreateDetailsText(content, anchor, BigBiSList.isForever and "Why this item" or "Recommendation",
        table.concat(recommendationLines, "\n"), 0.94, 0.94, 0.9)
    contentHeight = contentHeight + anchor.contentHeight

    if claim and detailData.published_claims then
        local lines, seen = {}, {}
        local paired = {[11] = "Ring 1", [12] = "Ring 2", [13] = "Trinket 1", [14] = "Trinket 2"}
        for _, entry in ipairs(detailData.published_claims) do
            if entry.id ~= claim.id or entry.source ~= claim.source then
                local label, r, g, b = widgets:PublishedGuideRank(entry)
                local outfit = (entry.kind == "outfit" or entry.kind == "planner") and table.concat(entry.tabs or {}, " / ")
                local reason = outfit or entry.condition
                local note = widgets:ColorText(label, r, g, b) .. (reason and reason ~= "" and (" · " .. reason) or "")
                if entry.positions and #entry.positions == 1 then
                    local position = paired[entry.positions[1]]
                    if position then note = note .. " · " .. position end
                end
                if not seen[note] then lines[#lines + 1], seen[note] = note, true end
            end
        end
        if #lines > 0 then
            local key = "guide-entries:" .. tostring(detailData.stat_identity) .. ":" .. claim.source
            anchor = self:CreateDetailsCollapsibleText(content, anchor, key, "Other guide recommendations",
                table.concat(lines, "\n"), #lines, true)
            contentHeight = contentHeight + anchor.contentHeight
        end
    end

    local sourceContext = { phase = self.slotComparison and self.slotComparison.phase or self:GetEffectivePhaseKey(), filters = self:GetItemContextFilters() }
    if BigBiSList.isForever and detailMode == "leveling" and self.currentFilterPayload then
        sourceContext.filters = self.currentFilterPayload
    end
    local sourceItems = self.CreateDetailsSourceItems and BigBiSList.GetAccessOptionSourceItems
        and BigBiSList:GetAccessOptionSourceItems(displayOption, sourceContext) or {}
    local selectedRoute = routeText and detailData.raidRoute
    self.detailsOffsets.route = selectedRoute and 0 or contentHeight
    local routeFields = {}
    -- Keep the recipe vendor, price, standing and clickable recipe together.
    -- Learning and crafting requirements can be longer than the whole pane.
    local recipeFields = BigBiSList.isForever and #sourceItems > 0 and displayOption and displayOption.source
        and displayOption.source.type == "crafted" and {} or nil
    local fields = BigBiSList.isForever and self.GetAcquisitionRouteFields
        and self:GetAcquisitionRouteFields(accessData, displayOption, accessEvaluation)
        or BigBiSList.GetAccessOptionDetailFields and BigBiSList:GetAccessOptionDetailFields(displayOption) or {}
    for _, field in ipairs(fields or {}) do
        local value = trim(field.value)
        if value ~= "" and not (#sourceItems > 0 and (field.key == "token_source" or field.key == "quest_starter_source")) then
            local note = trim(field.note)
            if note ~= "" and lower(note) ~= lower(value) then value = value .. "\n" .. note end
            local target = field.key == "location" and recipeFields or routeFields
            table.insert(target, { label = field.label or field.key or "Source", value = value })
        end
    end
    if #routeFields == 0 and displayOption then
        local source = trim(self:GetAccessOptionDisplayText(displayOption) or displayOption.label)
        if source ~= "" and source ~= "Source" and (not gearSlot or source ~= "Source unknown") then
            table.insert(routeFields, { label = "Source", value = source })
        end
        if trim(displayOption.zone) ~= "" then table.insert(routeFields, { label = "Location", value = displayOption.zone }) end
        if trim(displayOption.cost_summary) ~= "" then table.insert(routeFields, { label = "Cost", value = displayOption.cost_summary }) end
    elseif #routeFields == 0 then
        local source = selectedRoute and selectedRoute.verified and "Access for this character is unknown."
            or accessData.published_pick and "Acquisition route unverified for this character and phase." or trim(accessData.source_summary)
        if source ~= "" or not gearSlot then
            table.insert(routeFields, { label = "Source", value = source ~= "" and source or "Source details are not recorded." })
        end
    end
    if optionEvaluation and optionEvaluation.status == "ready" and accessData.ready_access_detail and accessData.ready_access_detail ~= "" then
        table.insert(routeFields, { label = "Route note", value = self:GetAccessHelpText(optionEvaluation, accessData) })
    end
    if accessEvaluation.future and accessData.acquisition_display and accessData.acquisition_display.acquisition_phase then
        table.insert(routeFields, { label = "Available", value = BigBiSList:GetPhaseDisplayName(accessData.acquisition_display.acquisition_phase) })
    end
    local prerequisitesText
    if optionEvaluation and optionEvaluation.option and #(optionEvaluation.option.requirements or {}) > 0 then
        prerequisitesText = self:FormatAccessOptionRequirements(optionEvaluation)
    elseif not option and requirementData and #(requirementData.requirements or {}) > 0 then
        prerequisitesText = self:FormatRequirements(requirementData)
    end
    if prerequisitesText and prerequisitesText ~= "" then
        table.insert(recipeFields or routeFields, { label = "Requires", value = prerequisitesText })
    end
    local reported = displayOption and displayOption.source and displayOption.source.guide_reported
    if (not gearSlot or #routeFields > 0) and accessEvaluation.status ~= "ready" and accessEvaluation.status ~= "ready_alternate"
        and not (reported and accessEvaluation.status == "unknown") then
        table.insert(recipeFields or routeFields, { label = "Access", value = self:GetAccessBadgeLabel(accessEvaluation.status, accessData) })
    end
    if #routeFields > 0 then
        anchor = self:CreateDetailsFields(content, anchor, BigBiSList.isForever and "How to get it" or "Selected route", routeFields)
        contentHeight = contentHeight + anchor.contentHeight
    end
    if self.CreateAcquisitionSteps then
        local acquisitionHeight
        anchor, acquisitionHeight = self:CreateAcquisitionSteps(content, anchor, displayOption, accessEvaluation.status)
        contentHeight = contentHeight + acquisitionHeight
    end
    if self.CreateDetailsSourceItems then
        local cards = self:CreateDetailsSourceItems(content, anchor, displayOption,
            tostring(entityType) .. ":" .. tostring(entityId) .. ":selected-source", sourceContext)
        if cards then anchor = cards; contentHeight = contentHeight + cards.contentHeight end
    end

    if recipeFields and #recipeFields > 0 then
        anchor = self:CreateDetailsFields(content, anchor, "Crafting requirements", recipeFields)
        contentHeight = contentHeight + anchor.contentHeight
    end
    evidence()
    if ownershipText and detailItemId then
        self.detailsOffsets.ownership = contentHeight
        local lines = {ownershipText}
        local owned = self.currentOwned and self.currentOwned.inventoryItems
        local item = owned and owned[detailItemId]
        if item and not (detailData and detailData.variant_id) then
            for _,place in ipairs({"equipped","bags","bank"}) do
                if item.locations and item.locations[place] then
                    local label = ownershipStateLabel(place == "bags" and "bag" or place)
                    if label ~= ownershipText then lines[#lines+1] = label end
                end
            end
        end
        anchor = self:CreateDetailsText(content, anchor, "Ownership", table.concat(lines, "\n"))
        contentHeight = contentHeight + anchor.contentHeight
    end
    appendRecommendation()
    if detailItemId and detailMode ~= "leveling" and detailMode ~= "enhance" then
        local history = self:CreateDetailsHistory(content, anchor, detailData, detailMode)
        if history then anchor = history; contentHeight = contentHeight + history.contentHeight end
    end

    local sellerSectionPrefix = tostring(entityType) .. ":" .. tostring(entityId) .. ":"
    if #sellerGroups.alternatives > 0 then
        if self.CreateDetailsSourceRoutes then
            local routes = {}
            for _, seller in ipairs(sellerGroups.alternatives) do
                routes[#routes + 1] = { option = seller, text = self:FormatDetailsRoutes({ seller }, sourceContext) }
            end
            anchor = self:CreateDetailsSourceRoutes(content, anchor, sellerSectionPrefix .. "other-sellers", "Other sellers", routes, sourceContext, false)
        else
            anchor = self:CreateDetailsCollapsibleText(content, anchor, sellerSectionPrefix .. "other-sellers", "Other sellers",
                self:FormatDetailsRoutes(sellerGroups.alternatives), #sellerGroups.alternatives, false)
        end
        contentHeight = contentHeight + anchor.contentHeight
    end
    if #sellerGroups.reported > 0 then
        if self.CreateDetailsSourceRoutes then
            local routes = {}
            for _, seller in ipairs(sellerGroups.reported) do
                routes[#routes + 1] = { option = seller, text = self:FormatDetailsRoutes({ seller }, sourceContext) }
            end
            anchor = self:CreateDetailsSourceRoutes(content, anchor, sellerSectionPrefix .. "reported-sellers", "Additional reported sellers", routes, sourceContext, false)
        else
            anchor = self:CreateDetailsCollapsibleText(content, anchor, sellerSectionPrefix .. "reported-sellers", "Additional reported sellers",
                self:FormatDetailsRoutes(sellerGroups.reported), #sellerGroups.reported, false)
        end
        contentHeight = contentHeight + anchor.contentHeight
    end

    local alternativeLines = {}
    local alternativeEntries = {}
    for _, alternative in ipairs(accessEvaluation.options or {}) do
        if alternative.option ~= option and not isSellerAccessOption(alternative.option) then
            local hasCards = self.GetDetailsSourceItems and #self:GetDetailsSourceItems(alternative.option, sourceContext) > 0
            local lines = self:GetSellerDetailLines(alternative.option, hasCards)
            local route = lines and table.concat(lines, "\n") or self:GetAccessOptionDisplayText(alternative.option)
            if BigBiSList.isForever and self.DescribeAcquisitionRoute then
                local action, location = self:DescribeAcquisitionRoute(accessData, alternative.option, alternative)
                if action then route = action .. (location and location ~= "" and ("\n" .. location) or "") end
            end
            if route and route ~= "" then
                if #(alternative.option.requirements or {}) > 0 then
                    route = route .. "\n" .. self:FormatAccessOptionRequirements(alternative)
                end
                table.insert(alternativeLines, route)
                table.insert(alternativeEntries, { option = alternative.option, text = route })
            end
        end
    end
    if #alternativeLines > 0 then
        if self.CreateDetailsSourceRoutes then
            anchor = self:CreateDetailsSourceRoutes(content, anchor, sellerSectionPrefix .. "other-routes", "Other routes", alternativeEntries, sourceContext, false)
        else
            anchor = self:CreateDetailsCollapsibleText(content, anchor, sellerSectionPrefix .. "other-routes", "Other routes", table.concat(alternativeLines, "\n\n"), #alternativeLines, false)
        end
        contentHeight = contentHeight + anchor.contentHeight
    end

    local timelineLines = {}
    if plannerContext and plannerContext.priority then
        local score = tostring(plannerContext.priority or 0) .. "/100"
        appendText(timelineLines, "Pursuit priority: " .. score .. " (not item strength)")
        appendText(timelineLines, plannerContext.reasons and table.concat(plannerContext.reasons, "\n") or "No planner explanation available.")
    end

    if detailMode ~= "leveling" then
        local availabilityPhase = (detailData and detailData.acquisition_phase)
            or (plannerContext and plannerContext.acquisition_phase)
            or (item and item.acquisition_phase)
        if availabilityPhase then
            appendText(timelineLines, "Available in " .. BigBiSList:GetPhaseDisplayName(availabilityPhase))
        end

    end
    if #timelineLines > 0 then
        anchor = self:CreateDetailsCollapsibleText(content, anchor, sellerSectionPrefix .. "expansion-value", "Expansion value", table.concat(timelineLines, "\n"), nil, false)
        contentHeight = contentHeight + anchor.contentHeight
    end
    if detailItemId and detailMode ~= "leveling" then
        local matrix = self:CreateDetailsPhaseMatrix(content, anchor, detailItemId, detailData, false)
        if matrix then anchor = matrix; contentHeight = contentHeight + matrix.contentHeight end
    end

    local noteLines = {}
    appendText(noteLines, detailData and detailData.source_note)
    appendText(noteLines, detailData and (detailData.notes or detailData.note))
    appendText(noteLines, item and (item.notes or item.note))
    appendText(noteLines, detailData and detailData.source_url)
    if BigBiSList.GetSourceAttributionLines then
        for _, credit in ipairs(BigBiSList:GetSourceAttributionLines(displayOption and displayOption.source)) do appendText(noteLines, credit) end
    end
    if displayOption and displayOption.source_url ~= (detailData and detailData.source_url) then
        appendText(noteLines, displayOption.source_url)
    end
    if #noteLines > 0 then
        anchor = self:CreateDetailsCollapsibleText(content, anchor, sellerSectionPrefix .. "provenance", "Notes & provenance", table.concat(noteLines, "\n"), nil, false)
        contentHeight = contentHeight + anchor.contentHeight
    end

    contentHeight = contentHeight + 16
    finish(contentHeight)
end

function UI:GetSearchQuery(text)
    if BigBiSList.isForever and not self:IsPreparedBisList() then
        local itemName = text and text:match("|Hitem:%d+[^|]*|h%[(.-)%]|h")
        if itemName then return trim(itemName) end
    end
    return trim(text)
end

function UI:ApplySearchDraft(filters)
    self.searchSerial = (self.searchSerial or 0) + 1
    local query = self:GetSearchQuery(filters.searchText)
    if query == (filters.search or "") then return end
    local restore = self:IsPublishedBisList() and self:GetNavigationContextKey()
    local starting = (filters.search or "") == ""
    self:BeginNavigationChange("filter")
    if restore and starting then
        self.beforeCatalogSearch = self.beforeCatalogSearch or {}
        self.beforeCatalogSearch[restore] = {navigation=self.navigationStates and self.navigationStates[restore]}
    elseif restore and query == "" and self.beforeCatalogSearch and self.beforeCatalogSearch[restore] then
        self.navigationStates[restore] = self.beforeCatalogSearch[restore].navigation
        self.pendingNavigation = {restore=true}
        self.beforeCatalogSearch[restore] = nil
    end
    filters.search = query
    self:RefreshListChoice("search")
end

function UI:ScheduleSearch(filters)
    local serial, view = (self.searchSerial or 0) + 1, self:GetViewKey()
    self.searchSerial = serial
    local function apply()
        if serial == self.searchSerial and view == self:GetViewKey() and filters == self:GetFilters() then
            self:ApplySearchDraft(filters)
        end
    end
    if C_Timer and C_Timer.After then C_Timer.After(SEARCH_DEBOUNCE_SECONDS, apply) else apply() end
end

function UI:SyncSearchBox(force)
    local input = self.searchBox
    if not input then return end
    local filters, view = self:GetFilters(), self:GetViewKey()
    local switched = self.searchFilters ~= filters or self.searchView ~= view
    if switched then
        self.searchFilters, self.searchView = filters, view
        self.searchSerial = (self.searchSerial or 0) + 1
        if input:HasFocus() then input:ClearFocus() end
    end
    local draft = filters.searchText or filters.search or ""
    if force or switched or not input:HasFocus() then
        if input:GetText() ~= draft then input:SetText(draft) end
    end
    if switched and view ~= "settings" and self:GetSearchQuery(draft) ~= (filters.search or "") then
        self:ScheduleSearch(filters)
    end
end

function UI:RefreshControls()
    local checkpoint = BigBiSList.ForeverGearRating and BigBiSList.ForeverGearRating:GetWorkCheckpoint() or function() end
    local selection = self:GetSelection()
    local leveling = self:IsLevelingMode()
    local settings = selection.tab == "Settings"
    for _, control in ipairs({ self.specDropdown, self.phaseSelector, self.sortDropdown, self.groupDropdown, self.classDropdown }) do
        checkpoint()
        if control and control.Refresh then control:Refresh() end
    end
    self:SyncSearchBox()
    local r, g, b = classColor(selection.class)
    if self.accentBar then self.accentBar:SetColorTexture(r, g, b, 0.8) end
    self.summaryText:SetText(settings and "Settings" or "")
    if self.settingsSelection then
        self.settingsBackButton.label:SetText("Back to " .. self.settingsReturnLabel)
        self.settingsBackButton:SetWidth(math.min(240, self.settingsBackButton.label:GetStringWidth() + 24))
    end
    self.settingsBackButton:SetShown(settings)
    self.settingsButton:SetSelected(settings)
    self.contextBar:SetShown(not settings)
    checkpoint()
    self.tabBar:SetShown(not settings)
    self.tabBar:SetHeight(settings and 1 or 30)
    if self.endgameModeButton then
        self.endgameModeButton:SetSelected(not leveling)
        self.endgameModeButton:SetShown(BigBiSList.supportsLeveling)
    end
    self.levelingModeButton:SetSelected(leveling)
    self.levelingModeButton:SetShown(BigBiSList.supportsLeveling)
    self.phaseSelector:SetShown(BigBiSList.isForever or not leveling)
    if self.targetTierLabel then self.targetTierLabel:SetShown(not leveling) end
    self.levelControlContainer:SetShown(leveling)
    local level = leveling and BigBiSList:GetSelectedLevelingLevel() or nil
    local character = BigBiSList:GetCharacterDB()
    local manualLevel = character.leveling and character.leveling.manualLevel
    if leveling then
        self.levelControlLabel:SetText("Level")
        if not self.levelInput:HasFocus() then self.levelInput:SetText(tostring(level)) end
        self.levelDownButton:SetEnabled(level > 1)
        self.levelUpButton:SetEnabled(level < MAX_LEVELING_LEVEL)
        self.levelCurrentButton:SetShown(not BigBiSList.isForever and manualLevel == true)
    end
    local detected = BigBiSList:GetDetectedPlayerSelection()
    local differs = detected and (detected.class ~= selection.class or detected.spec ~= selection.spec)
    local manual=BigBiSList.classSpecAutoSelectionActive == false or differs == true or (leveling and manualLevel == true)
    self.useCharacterButton:SetShown(not BigBiSList.isForever or manual)
    self.useCharacterButton:SetEnabled(manual)
    self:LayoutContextControls()
    if settings then self.contextBar:SetHeight(1) end
    self:LayoutDestinations(false)
    if self.filterToggleButton then
        local count = self:GetActiveFilterCount()
        self.filterToggleButton.label:SetText(count > 0 and ("Filters (" .. count .. ")") or "Filters")
        self.filterToggleButton:SetSelected(count > 0)
    end
    self:UpdateStatusBar()
    if self.undoButton then self.undoButton:SetShown(self.undoAction ~= nil) end
    checkpoint()
    self:ApplyBodyLayout()
end

function UI:LayoutDestinations(gear)
    if not self.tabButtons then return end
    local selection, previous = self:GetSelection()
    local active={}
    for _,name in ipairs(self:GetActiveTabNames()) do active[name]=true end
    for name,button in pairs(self.tabButtons) do if not active[name] then button:Hide() end end
    for _, name in ipairs(self:GetActiveTabNames()) do
        local button=self.tabButtons[name]
        if button then
            local dock=gear and name=="Equipped"
            local parent=dock and gear or self.tabBar
            if button:GetParent()~=parent then button:SetParent(parent) end
            button:ClearAllPoints()
            if name=="Equipped" and BigBiSList.isForever then button.label:SetText("My Gear") end
            if dock then
                button:SetPoint("TOPRIGHT",gear,"TOPRIGHT",-5,-3)
                button:SetWidth(88)
            else
                button:SetPoint("LEFT",previous or self.tabBar,previous and "RIGHT" or "LEFT",previous and 6 or 0,0)
                if name=="Equipped" then button:SetWidth(104) end
                previous=button
            end
            local selected = name==selection.tab
            if BigBiSList.isForever and selection.tab=="Enhance" then
                local kind = self:GetViewState("Enhance").type
                selected = name=="Enhance" and kind~="consumable" or name=="Consumables" and kind~="enchant"
            end
            button:SetSelected(selected)
            if button.tabUnderline then button.tabUnderline:SetShown(selected) end
            button:Show()
        end
    end
    self.lastDestination = previous
    if self.outfitTitle then
        self.outfitTitle:ClearAllPoints()
        self.outfitTitle:SetPoint("LEFT",previous or self.tabBar,previous and "RIGHT" or "LEFT",10,0)
        self.outfitTitle:SetPoint("RIGHT",self.tabBar,"RIGHT",self.raidInline and -146 or -4,0)
    end
end

function UI:SetStatusMessage(message, undoAction)
    self.transientStatusMessage = message
    self.undoAction = undoAction
    if undoAction then
        undoAction.expiresAt = (GetTime and GetTime() or 0) + 8
        undoAction.message = message
    end
    if self.undoButton then
        if undoAction then self.undoButton:Show() else self.undoButton:Hide() end
    end
    if self.statusText then
        self.statusText:SetTextColor(0.72, 0.88, 0.76, 1)
        self:UpdateStatusBar()
    end
    self.statusMessageSerial = (self.statusMessageSerial or 0) + 1
    local serial = self.statusMessageSerial
    if C_Timer and C_Timer.After then
        C_Timer.After(undoAction and 8 or 3, function()
            if self.statusMessageSerial == serial then
                self.transientStatusMessage = nil
                self.undoAction = nil
                if self.undoButton then self.undoButton:Hide() end
                if self.statusText then
                    self.statusText:SetTextColor(unpack(BigBiSList.Widgets.Theme.status))
                    self:UpdateStatusBar()
                end
            end
        end)
    end
end

function UI:IsPreparationRequested()
    return self.workspaceRequested or self:IsWindowRequested()
end

function UI:IsWindowRequested()
    return self.frame and (self.frame:IsShown() or self.openingGuide ~= nil)
end

function UI:ScheduleRefresh(delay, reason)
    if self.framePreparing then return end
    if not self.frame then
        return
    end
    if BigBiSList.isForever and not self:IsPreparationRequested() then return end
    delay = tonumber(delay) or 0

    if delay > 0 then
        self.refreshDebounceSerial = (self.refreshDebounceSerial or 0) + 1
        local serial = self.refreshDebounceSerial
        local function finishDebounce()
            if serial == self.refreshDebounceSerial then
                self:ScheduleRefresh(0, reason or "debounced")
            end
        end
        if C_Timer and C_Timer.After then
            C_Timer.After(delay, finishDebounce)
        else
            finishDebounce()
        end
        return
    end

    -- Any immediate state change supersedes a pending trailing search refresh.
    self.refreshDebounceSerial = (self.refreshDebounceSerial or 0) + 1

    if self.refreshInProgress then
        self.refreshPending = true
        self.pendingRefreshReason = reason or self.pendingRefreshReason
        return
    end
    if self.refreshScheduled then
        return
    end

    self.refreshScheduled = true
    self:CountPerformance("scheduledRefreshes", 1, reason or "unspecified")
    local function refreshNow()
        if not self.currentFilterPayload then self:BuildFilterPayload() end
        if self:GetViewKey() == "myGear" and not self.gearFrame then
            self.gearFrame = self:CreateGearWorkspace(self.contentPanel)
        end
        local payload = self.currentFilterPayload
        local dirty = self.dirtyDomains or {}
        local redraw = self.preparedControls ~= payload or dirty.controls or dirty.layout or dirty.presentation
        if redraw then self:RefreshControls() end
        local checkpoint = BigBiSList.ForeverGearRating and BigBiSList.ForeverGearRating:GetWorkCheckpoint()
        if checkpoint then checkpoint() end
        self.refreshScheduled = false
        if not self:IsPreparationRequested() then return end
        -- A tab or Settings click can replace the inputs while the controls yield.
        if self.currentFilterPayload ~= payload then
            self:ScheduleRefresh(nil, reason)
            return
        end
        if redraw then self.preparedControls = payload end
        self.lastRefreshFrame = GetTime and GetTime()
        self:Refresh(reason)
    end

    local service = BigBiSList.ForeverGearRating
    if service then
        self.refreshJob = service:QueueWork(0, refreshNow, function() return self:IsPreparationRequested() end, nil, false, function(job)
            if self.refreshJob == job then self.refreshJob, self.refreshScheduled = nil, false end
            if job.state == "failed" then self:ReportGearWorkFailure(job.error) end
        end)
        local view = self:GetViewKey()
        service:TagWork(self.refreshJob, "view refresh", reason or "display changed", view)
        self.refreshJob.notBeforeFrame = self.lastRefreshFrame
        -- First open can use the remaining frame for the saved viewport's controls.
        if not self.hasRenderedContent and self:IsWindowRequested()
            and (view == "bisList" or view == "gearGuide") and service:HasSavedViews() then
            self.refreshJob.restoringView, self.refreshJob.viewportBuild = true, true
            self.refreshJob.stepReserveMs = .20
        end
    elseif C_Timer and C_Timer.After then C_Timer.After(0, refreshNow)
    else refreshNow() end
end

function UI:ScheduleLayoutRefresh(reason)
    if self.framePreparing then return end
    if not self.frame or self.layoutScheduled or BigBiSList.isForever and not self:IsPreparationRequested() then
        return
    end
    if self.refreshInProgress or self.refreshScheduled then
        self.layoutPending = true
        return
    end

    self.layoutScheduled = true
    local function layoutNow()
        self.layoutScheduled = false
        if self.frame and self.frame:IsShown() then
            self:RefreshLayout(reason)
        end
    end
    local service = BigBiSList.ForeverGearRating
    if service then
        -- The initial controls refresh already arranged the body. Give the
        -- saved table priority over the geometry callback it generated.
        local priority = reason == "post-refresh" and not self.hasRenderedContent and self:IsWindowRequested()
            and service:HasSavedViews() and 1 or 0
        local job = service:QueueWork(priority, layoutNow, function() return self.frame and self.frame:IsShown() end, nil, false,
            function() self.layoutScheduled = false end)
        service:TagWork(job, "view layout", reason or "geometry changed", self:GetViewKey())
    elseif C_Timer and C_Timer.After then C_Timer.After(0, layoutNow)
    else layoutNow() end
end

function UI:RefreshLayout(reason)
    if not self.frame or not self.frame:IsShown() then
        return
    end
    self:CountPerformance("layoutPasses", 1, reason or "layout")
    self:LayoutContextControls()
    self:ApplyBodyLayout()
    if self.settingsSelection then return end
    if self.IsSlotComparisonOpen and self:IsSlotComparisonOpen() then
        self:RenderSlotComparison()
    elseif self.renderModel then
        self:SetStickyHeaderMode(self.stickyHeaderMode)
        self:UpdateVirtualList(true)
    end
    self:RefreshDetailsLayout()
    if self.dirtyDomains then
        self.dirtyDomains.layout = nil
    end
end

function UI:Refresh(reason)
    if not self.frame or self.failedRefresh then return end
    local service = BigBiSList.ForeverGearRating
    if BigBiSList.isForever and service and not service.work and not self.refreshInProgress then
        self:ScheduleRefresh(nil, reason or "direct refresh")
        return
    end
    if self.refreshInProgress then
        self.refreshPending = true
        return
    end

    local start = debugprofilestop and debugprofilestop()
    self.refreshInProgress = true
    self.refreshStartedAt = start
    self:CountPerformance("executedRefreshes", 1, reason or self.lastInvalidationReason or "refresh")
    local ok, refreshError = xpcall(function()
        local dirtyAtStart = self.dirtyDomains or {}
        self.dirtyDomains = {}
        self:ValidateSelection()
        local tabName = normalizeTabName(self:GetSelection().tab)
        if tabName ~= "Enhance" and self.enhancementExpiry then self:ScheduleEnhancementExpiry() end
        if tabName ~= "Settings" and not self.currentFilterPayload then
            self:BuildFilterPayload()
        end
        local opening = self.openingGuide and tabName == "Gear Guide" and not self.renderModel
        local controlsReady = opening and self.firstGuideControls == self.currentFilterPayload and not dirtyAtStart.controls
        local rowsReady = not next(dirtyAtStart) and (
            ((reason == "endgame rows ready" or reason == "endgame preview")
                and (tabName == "Upgrades" or tabName == "By Slot"))
            or ((reason == "gear targets ready" or reason == "gear within reach") and tabName == "Gear Guide"))
        if not controlsReady and not rowsReady and self.preparedControls ~= self.currentFilterPayload then self:RefreshControls() end
        self.firstGuideControls = opening and self.currentFilterPayload or nil

        if self.settingsSelection then
            self:RenderSettingsTab()
        elseif self.IsSlotComparisonOpen and self:IsSlotComparisonOpen() then
            self:RenderSlotComparison()
        elseif tabName == "Equipped" then
            self:RenderGearTab()
        elseif tabName == "Upgrades" then
            self:RenderPlannerTab()
        elseif tabName == "Enhance" then
            self:RenderEnhanceTab()
        elseif tabName == "Wishlist" then
            self:RenderWishlistTab()
        elseif tabName == "Settings" then
            self:RenderSettingsTab()
        elseif tabName == "Gear Guide" then
            self:RenderLevelingTab()
        elseif tabName == "By Slot" then
            self:RenderPhaseTab()
        else
            self:RenderPlannerTab()
        end

        if self:IsInspectorVisible() and (dirtyAtStart.details or self.selectedItemId) then
            self:RefreshDetails(self.selectedItemId, self.selectedItemData, self.selectedItemMode)
        end
    end, function(message)
        return tostring(message)
    end)
    self.refreshInProgress = false
    self.refreshStartedAt = nil
    if start then self:RecordAddonTime("refresh", debugprofilestop() - start) end
    if not ok then
        self.refreshPending = false
        self.layoutPending = false
        self.pendingRefreshReason = nil
        self:Invalidate("query", "refresh-error")
        self.failedRefresh = refreshError
        if self.openingGuide then self:GuideOpenFailed(refreshError); return end
        error(refreshError, 0)
    end
    if self.openingGuide and self:GetViewKey() ~= "gearGuide" then self:FinishGuideOpen() end
    self:UpdateStatusBar()

    local dirtyAfterRefresh = self.dirtyDomains or {}
    local needsLayout = self.layoutPending or dirtyAfterRefresh.layout
    local needsDataRefresh = self.refreshPending
        or dirtyAfterRefresh.ownership
        or dirtyAfterRefresh.access
        or dirtyAfterRefresh.query
        or dirtyAfterRefresh.availability
        or dirtyAfterRefresh.details
        or dirtyAfterRefresh.controls
        or dirtyAfterRefresh.presentation
    if needsLayout then
        self.layoutPending = false
        self:ScheduleLayoutRefresh("post-refresh")
    end
    if needsDataRefresh then
        local pendingReason = self.pendingRefreshReason or "post-refresh"
        self.refreshPending = false
        self.pendingRefreshReason = nil
        self:ScheduleRefresh(0, pendingReason)
    end
end

function UI:RunPerformanceSmoke()
    self.performanceSmokeSerial = (self.performanceSmokeSerial or 0) + 1
    local serial = self.performanceSmokeSerial
    local previous = self:GetPerformanceStats()
    self:ResetPerformanceStats()
    local sample = self:GetPerformanceStats()
    sample.firstRowsMs, sample.firstViewportMs, sample.warmOpenMs = previous.firstRowsMs, previous.firstViewportMs, previous.warmOpenMs
    sample.worstFrame, sample.worstFrameWork = previous.worstFrame, previous.worstFrameWork
    local startMemory = collectgarbage and collectgarbage("count") or 0
    local startTime = debugprofilestop and debugprofilestop() or 0

    if not self.frame or not self.frame:IsShown() then
        self:Open()
    end

    local function write(message)
        local text = "Big BiS List perf: " .. tostring(message)
        if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
            DEFAULT_CHAT_FRAME:AddMessage(text)
        elseif print then
            print(text)
        end
    end

    if not (C_Timer and C_Timer.After) then
        local stats = self:GetPerformanceStats()
        write("timers unavailable; refreshes=" .. tostring(stats.executedRefreshes) .. ", realized=" .. tostring(stats.realizedEntries))
        return
    end

    write("warming for 0.5s, then sampling 10s idle")
    C_Timer.After(0.5, function()
        if serial ~= UI.performanceSmokeSerial then
            return
        end
        local warm = UI:GetPerformanceStats()
        local baseline = {
            refreshes = warm.executedRefreshes,
            layouts = warm.layoutPasses,
            ownership = warm.ownershipBuilds,
            access = warm.accessBuilds,
            availability = warm.availabilityBuilds,
            queries = warm.queryBuilds,
        }
        C_Timer.After(10, function()
            if serial ~= UI.performanceSmokeSerial then
                return
            end
            local stats = UI:GetPerformanceStats()
            local gear = UI.gearTransition
            local endMemory = collectgarbage and collectgarbage("count") or startMemory
            local elapsed = debugprofilestop and (debugprofilestop() - startTime) or 10500
            write(table.concat({
                "first rows=" .. (stats.firstRowsMs and string.format("%.1f ms", stats.firstRowsMs) or "already open"),
                "first viewport=" .. (stats.firstViewportMs and string.format("%.1f ms", stats.firstViewportMs) or "not sampled"),
                "warm reopen=" .. (stats.warmOpenMs and string.format("%.1f ms", stats.warmOpenMs) or "not sampled"),
                "addon load=" .. (BigBiSList.loadTimeMs and string.format("%.1f ms", BigBiSList.loadTimeMs) or "not sampled"),
                "load heap delta=" .. (BigBiSList.loadHeapKB and string.format("%.1f MiB", BigBiSList.loadHeapKB / 1024) or "not sampled"),
                "full ranking requests=" .. tostring((BigBiSList.ForeverGearRating or {}).fullPoolRequests or 0),
                "unindexed level summaries=" .. tostring((BigBiSList.ForeverGearRating or {}).unindexedSummaryRequests or 0),
                "worst addon frame=" .. string.format("%.1f ms", stats.worstFrame or 0) .. (stats.worstFrameWork and (" · " .. stats.worstFrameWork) or ""),
                "My Gear first paint=" .. (gear and gear.firstPaint and string.format("%.1f ms", gear.firstPaint) or "not sampled"),
                "My Gear worst frame=" .. (gear and gear.worstFrame and string.format("%.1f ms", gear.worstFrame) or "not sampled"),
                "idle refreshes=" .. tostring(stats.executedRefreshes - baseline.refreshes),
                "layouts=" .. tostring(stats.layoutPasses - baseline.layouts),
                "data builds=" .. tostring((stats.ownershipBuilds - baseline.ownership) + (stats.accessBuilds - baseline.access) + (stats.availabilityBuilds - baseline.availability) + (stats.queryBuilds - baseline.queries)),
                "model rows=" .. tostring(stats.modelRows),
                "realized=" .. tostring(stats.realizedEntries),
                "widgets=" .. tostring(stats.widgetsCreated),
                "item loads=" .. tostring(stats.itemLoadRequests),
                "memory delta=" .. string.format("%.1f KB", endMemory - startMemory),
                "elapsed=" .. string.format("%.0f ms", elapsed),
            }, ", "))
            local why = {}
            for reason, count in pairs(stats.reasons) do why[#why + 1] = reason .. " (" .. count .. ")" end
            table.sort(why)
            if #why > 0 then write("Refresh reasons · " .. table.concat(why, ", ")) end
        end)
    end)
end

function UI:CreateHeader(frame)
    local widgets = BigBiSList.Widgets
    local bar = CreateFrame("Frame", nil, frame)
    local nativeTitle = frame.nativePanel and frame.TitleContainer
    local drag = nativeTitle or bar
    drag:EnableMouse(true)
    drag:RegisterForDrag("LeftButton")
    drag:SetScript("OnDragStart", function()
        if not accountDB().profile.window.locked then frame:StartMoving() end
    end)
    drag:SetScript("OnDragStop", function() frame:StopMovingOrSizing(); self:SaveWindow() end)
    bar:SetHeight(nativeTitle and 30 or 32)
    bar:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, nativeTitle and -26 or -2)
    bar:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, nativeTitle and -26 or -2)
    self.summaryText = widgets:CreateLabel(bar, "", "GameFontNormalSmall")
    if nativeTitle then
        if frame.SetTitle then frame:SetTitle(BigBiSList.displayName)
        elseif nativeTitle.TitleText then nativeTitle.TitleText:SetText(BigBiSList.displayName) end
        self.summaryText:SetPoint("LEFT", bar, "LEFT", 66, 0)
    else
        self.accentBar = frame:CreateTexture(nil, "ARTWORK")
        self.accentBar:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
        self.accentBar:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, -1)
        self.accentBar:SetHeight(2)
        local title = widgets:CreateLabel(bar, BigBiSList.displayName, "GameFontNormal")
        title:SetPoint("LEFT", bar, "LEFT", 14, 0)
        self.summaryText:SetPoint("LEFT", title, "RIGHT", 18, 0)
    end
    self.settingsButton = widgets:CreateUtilityButton(bar, "settings", 28, function() self:OpenSettings() end, "Settings")
    self.settingsButton:SetPoint("RIGHT", bar, "RIGHT", nativeTitle and -8 or -36, 0)
    self.settingsBackButton = widgets:CreateTextButton(bar, "Back to gear", 110, 28, function() self:ReturnFromSettings() end)
    self.settingsBackButton:SetPoint("RIGHT", self.settingsButton, "LEFT", -8, 0)
    self.settingsBackButton:Hide()
    if not frame.CloseButton then
        local close = widgets:CreateUtilityButton(bar, "clear", 28, function() BigBiSList:CloseMainFrame() end, "Close")
        close:SetPoint("RIGHT", bar, "RIGHT", -5, 0)
    end
    self.titleBar = bar
end

function UI:CreateContextBar(frame)
    local widgets = BigBiSList.Widgets
    local bar = CreateFrame("Frame", nil, frame)
    bar:SetHeight(CONTEXT_BAR_HEIGHT)
    bar:SetPoint("TOPLEFT", self.titleBar, "BOTTOMLEFT", 12, -2)
    bar:SetPoint("TOPRIGHT", self.titleBar, "BOTTOMRIGHT", -12, -2)
    if not BigBiSList.isForever then
        self.classDropdown = widgets:CreateDropdown("BigBiSListClassDropdown", bar, 112,
            function() return self:GetSelection().class or "Class" end,
            function() return self:GetClassDropdownItems() end, function(value) self:SetClass(value) end)
        self.endgameModeButton = widgets:CreateTextButton(bar,"Endgame",78,28,function() self:SetContentMode("endgame") end)
        self.levelingModeButton = widgets:CreateTextButton(bar,"Leveling",78,28,function() self:SetContentMode("leveling") end)
    end
    self.specDropdown = widgets:CreateDropdown("BigBiSListSpecDropdown", bar, BigBiSList.isForever and 196 or 130,
        function()
            local selection = self:GetSelection()
            if BigBiSList.isForever then return selection.class .. " · " .. selection.spec end
            return selection.spec or "Spec"
        end, function() return self:GetSpecDropdownItems() end, function(value) self:SetSpec(value) end)
    self.useCharacterButton = widgets:CreateTextButton(bar, "Current Spec", 108, 28, function() self:UseMyCharacter() end)
    widgets:BindTooltip(self.useCharacterButton, "Return to your character's current class, specialization, and level.")
    self.contextBar = bar
    if self.CreateStatPriorityLine then self:CreateStatPriorityLine(bar) end
end

function UI:CreatePhaseBar(frame)
    local widgets = BigBiSList.Widgets
    local host = CreateFrame("Frame", nil, self.contextBar)
    host:SetPoint("LEFT", self.contextBar, "LEFT")
    host:SetSize(280, 28)
    self.phaseBar = host
    self.phaseButtons = {}
    local widths = { ["raid-1"] = 108, PR = BigBiSList.isForever and 108 or 68, T4 = 54, T5 = 54, T6 = 54, ZA = 68, SWP = 60 }
    local options = {}
    if BigBiSList.isForever then
        options[1]={value=LEVELING_PHASE_KEY,text="Leveling",width=80,tooltip="Browse gear by level."}
    end
    for _, phaseKey in ipairs(BigBiSList:GetPhaseOrder()) do
        local phase = phaseKey
        options[#options + 1] = {
            value = phase,
            text = phase == "SWP" and "Sunwell" or phase=="raid-1" and "Tier 1" or BigBiSList:GetPhaseDisplayName(phase),
            width = BigBiSList.isForever and (phase=="PR" and 104 or 78) or widths[phase] or 68,
            tooltip = function()
                local lines = { BigBiSList:GetPhaseDisplayName(phase) }
                if phase == "PR" then lines[#lines + 1] = "Pre-Raid recommendations follow live content." end
                if not self:IsLevelingMode() and phase == self:GetSelection().phase then lines[#lines + 1] = "Selected for browsing." end
                if phase == BigBiSList:GetLivePhaseKey() then lines[#lines + 1] = "Live content." end
                return table.concat(lines, "\n")
            end,
        }
    end
    self.phaseSelector = widgets:CreateSegmentedControl(host, options, function(value) self:SetPhase(value) end)
    self.phaseSelector:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
    if not BigBiSList.isForever then
        self.targetTierLabel = widgets:CreateLabel(host, "Target tier", "GameFontNormalSmall")
        self.targetTierLabel:SetPoint("BOTTOMLEFT", self.phaseSelector, "TOPLEFT", 0, 2)
        self.targetTierLabel:SetHeight(12)
        self.targetTierLabel:SetTextColor(0.62, 0.62, 0.66)
    else
        self.phaseSelector:SetHeight(28)
    end
    for _, button in ipairs(self.phaseSelector.buttons) do
        if BigBiSList.isForever then widgets:StylePhaseButton(button) end
        button.liveCaption, button.phaseName = button.caption,button.label:GetText()
        self.phaseButtons[button.value] = button
    end
    self.phaseSelector.Refresh = function(control)
        control = control or self.phaseSelector
        local current = BigBiSList.isForever and self:IsLevelingMode() and LEVELING_PHASE_KEY or self:GetSelection().phase
        control:SetSelectedValue(current)
        local livePhase, remaining = BigBiSList:GetLivePhaseKey()
        if control.unlockTimer then control.unlockTimer:Cancel(); control.unlockTimer = nil end
        if remaining and C_Timer and C_Timer.NewTimer then
            control.unlockTimer = C_Timer.NewTimer(remaining, function()
                control.unlockTimer = nil
                control:Refresh()
                self:Invalidate("query", "progression-changed")
                if self.frame and self.frame:IsShown() then self:ScheduleRefresh(nil, "phase") end
            end)
        end
        for _, button in ipairs(control.buttons) do
            if BigBiSList.isForever then
                local suffix=button.value==livePhase and " · Live" or ""
                button.label:SetText(button.phaseName .. suffix)
            else control:SetCaption(button.value, button.value==livePhase and "Live" or nil) end
        end
    end
    if BigBiSList.isForever then self.levelingModeButton=self.phaseButtons[LEVELING_PHASE_KEY] end
    self.phaseSelector:Refresh()
    if BigBiSList.isForever then
        -- A local Tab stop owns input only while explicitly focused from search.
        -- Never install a keyboard listener on UIParent or change Escape bindings.
        local focus = CreateFrame("EditBox", nil, self.phaseSelector)
        self.phaseFocus = focus
        focus:SetSize(1,1)
        focus:SetPoint("TOPLEFT")
        focus:SetAutoFocus(false)
        focus:SetFontObject(GameFontNormalSmall)
        focus:SetMaxLetters(1)
        focus:EnableMouse(false)
        local function choose(button)
            if focus.choice then focus.choice:SetFocused(false) end
            focus.choice = button
            if button then button:SetFocused(true) end
        end
        local function leave()
            choose(nil)
            focus:ClearFocus()
        end
        function focus:Start()
            local button = UI.phaseButtons[UI:IsLevelingMode() and LEVELING_PHASE_KEY or UI:GetSelection().phase]
            if button and button:IsVisible() and button:IsEnabled() then
                self:SetFocus()
                choose(button)
            end
        end
        local function activate()
            local button = focus.choice
            leave()
            if button and button:IsVisible() and button:IsEnabled() then UI:SetPhase(button.value) end
        end
        focus:SetScript("OnEditFocusLost", function() choose(nil) end)
        focus:SetScript("OnHide", leave)
        focus:SetScript("OnEscapePressed", leave)
        focus:SetScript("OnTabPressed", function()
            leave()
            if not self:StartBrowseFocus() and self.searchBox:IsVisible() then self.searchBox:SetFocus() end
        end)
        focus:SetScript("OnEnterPressed", activate)
        focus:SetScript("OnChar", function(edit, char)
            edit:SetText("")
            if char == " " then activate() end
        end)
        focus:SetScript("OnKeyDown", function(_, key)
            if key ~= "LEFT" and key ~= "RIGHT" then return end
            local buttons = self.phaseSelector.buttons
            for index, button in ipairs(buttons) do
                if button == focus.choice then
                    for step = 1, #buttons do
                        local nextButton = buttons[(index - 1 + (key=="LEFT" and -step or step)) % #buttons + 1]
                        if nextButton:IsVisible() and nextButton:IsEnabled() then choose(nextButton); return end
                    end
                    leave()
                    return
                end
            end
        end)
    end
    local level = CreateFrame("Frame", nil, host)
    level:SetAllPoints()
    self.levelControlContainer = level
    self.levelControlLabel = widgets:CreateLabel(level, "Level", "GameFontNormalSmall")
    self.levelControlLabel:SetPoint("LEFT", level, "LEFT", 0, 0)
    self.levelDownButton = widgets:CreateUtilityButton(level, "chevronLeft", 28, function()
        self:SetLevelingLevel(BigBiSList:GetSelectedLevelingLevel() - 1)
    end, "Previous level")
    self.levelDownButton:SetPoint("LEFT", self.levelControlLabel, "RIGHT", 8, 0)
    self.levelInput = CreateFrame("EditBox", nil, level, "InputBoxTemplate")
    self.levelInput:SetSize(32, 24)
    self.levelInput:SetPoint("LEFT", self.levelDownButton, "RIGHT", 8, 0)
    self.levelInput:SetAutoFocus(false)
    self.levelInput:SetNumeric(true)
    self.levelInput:SetMaxLetters(2)
    local function commitLevel(input)
        local value = tonumber(input:GetText())
        if value and value ~= BigBiSList:GetSelectedLevelingLevel() then self:SetLevelingLevel(value) end
        input:SetText(tostring(BigBiSList:GetSelectedLevelingLevel()))
    end
    self.levelInput:SetScript("OnEnterPressed", function(input)
        commitLevel(input)
        input:ClearFocus()
    end)
    self.levelInput:SetScript("OnEscapePressed", function(input)
        input:SetText(tostring(BigBiSList:GetSelectedLevelingLevel())); input:ClearFocus()
    end)
    self.levelInput:SetScript("OnEditFocusLost", commitLevel)
    self.levelInput:SetScript("OnTabPressed", function(input)
        if self.phaseFocus and self.phaseSelector:IsVisible() then
            input:ClearFocus()
            self.phaseFocus:Start()
        elseif self.searchBox and self.searchBox:IsVisible() then
            input:ClearFocus()
            self.searchBox:SetFocus()
        end
    end)
    self.levelUpButton = widgets:CreateUtilityButton(level, "chevronRight", 28, function()
        self:SetLevelingLevel(BigBiSList:GetSelectedLevelingLevel() + 1)
    end, "Next level")
    self.levelUpButton:SetPoint("LEFT", self.levelInput, "RIGHT", 6, 0)
    self.levelCurrentButton = widgets:CreateTextButton(level, "Current Level", 100, 28, function() self:UseMyCharacter() end)
    self.levelCurrentButton:SetPoint("LEFT", self.levelUpButton, "RIGHT", 6, 0)
end

function UI:LayoutContextControls()
    local checkpoint = BigBiSList.ForeverGearRating and BigBiSList.ForeverGearRating:GetWorkCheckpoint() or function() end
    if not self.contextBar or not self.phaseBar then return end
    local bar = self.contextBar
    local leveling = self:IsLevelingMode()
    local phaseWidth = self.phaseSelector:Layout()
    if BigBiSList.isForever then
        self.phaseBar:SetSize(phaseWidth,28)
        local x, y, width = 0,0,bar:GetWidth()
        local function fit(control)
            if x>0 and x+control:GetWidth()>width then x,y=0,y+34 end
            control:ClearAllPoints()
            control:SetPoint("TOPLEFT",bar,"TOPLEFT",x,-y-(34-control:GetHeight())/2)
            x=x+control:GetWidth()+5
        end
        fit(self.specDropdown)
        if self.useCharacterButton:IsShown() then fit(self.useCharacterButton) end
        local purpose=self.bisPurposeDropdown
        local tab=self:GetSelection().tab
        if purpose then
            local show=not self.slotComparison and (tab=="By Slot" or tab=="Gear Guide" and self:IsPreparedBisList()
                or tab=="Enhance" and not leveling)
            purpose:SetParent(bar)
            purpose:SetShown(show)
            if show then
                UIDropDownMenu_SetWidth(purpose,120,50)
                purpose:Refresh()
                fit(purpose)
            end
        end
        fit(self.phaseBar)
        if leveling then
            self.levelControlContainer:SetSize(146,28)
            fit(self.levelControlContainer)
        end
        -- Queued resize and paint events can relayout the hidden context after Settings opens.
        local height = y + 34
        if self.settingsSelection then height = 1
        elseif self.LayoutStatPriorityLine then height = self:LayoutStatPriorityLine(height) end
        bar:SetHeight(height)
        return
    end
    self.phaseBar:SetSize(leveling and 280 or phaseWidth, leveling and 28 or 40)
    local controls = { self.classDropdown, self.specDropdown, self.useCharacterButton }
    local x = 0
    for _, control in ipairs(controls) do
        checkpoint()
        control:ClearAllPoints()
        control:SetPoint("TOPLEFT", bar, "TOPLEFT", x, -(CONTEXT_BAR_HEIGHT - control:GetHeight()) / 2)
        x = x + control:GetWidth() + 8
    end
    local modeWidth = BigBiSList.supportsLeveling and (self.endgameModeButton:GetWidth() + self.levelingModeButton:GetWidth()) or 0
    local remainingWidth = modeWidth + 10 + self.phaseBar:GetWidth()
    local wrapped = x + 4 + remainingWidth > (bar:GetWidth() or MIN_WIDTH - 24)
    local headingHeight = leveling and 0 or 14
    if not wrapped and headingHeight > 0 then
        x = 0
        for _, control in ipairs(controls) do
        checkpoint()
            control:ClearAllPoints()
            control:SetPoint("TOPLEFT", bar, "TOPLEFT", x, -headingHeight - (CONTEXT_BAR_HEIGHT - control:GetHeight()) / 2)
            x = x + control:GetWidth() + 8
        end
    end
    local rowTop = (wrapped and CONTEXT_BAR_HEIGHT + 2 or 0) + headingHeight
    local modeX = wrapped and 0 or x + 4
    self.endgameModeButton:ClearAllPoints()
    self.endgameModeButton:SetPoint("TOPLEFT", bar, "TOPLEFT", modeX, -rowTop - 3)
    self.levelingModeButton:ClearAllPoints()
    self.levelingModeButton:SetPoint("LEFT", self.endgameModeButton, "RIGHT", 0, 0)
    self.phaseBar:ClearAllPoints()
    if not BigBiSList.supportsLeveling then
        self.phaseBar:SetPoint("TOPLEFT", bar, "TOPLEFT", modeX, -rowTop - 3)
    else
        self.phaseBar:SetPoint("TOPLEFT", self.levelingModeButton, "TOPRIGHT", 10, 0)
    end
    local height = wrapped and CONTEXT_BAR_HEIGHT * 2 + 2 or CONTEXT_BAR_HEIGHT
    height = height + (leveling and 0 or 12) + headingHeight
    if self.LayoutStatPriorityLine then height = self:LayoutStatPriorityLine(height) end
    bar:SetHeight(self:GetSelection().tab == "Settings" and 1 or height)
end

function UI:CreateTabBar(frame)
    local widgets = BigBiSList.Widgets
    local bar = CreateFrame("Frame", nil, frame)
    if BigBiSList.isForever and frame.nativePanel and frame.TitleContainer then
        bar.inHeader=true
        bar:SetPoint("TOPLEFT",self.titleBar,"TOPLEFT",66,0)
        bar:SetPoint("TOPRIGHT",self.settingsButton,"TOPLEFT",-8,0)
    else
        bar:SetPoint("TOPLEFT", self.contextBar, "BOTTOMLEFT", 0, -4)
        bar:SetPoint("TOPRIGHT", self.contextBar, "BOTTOMRIGHT", 0, -4)
    end
    bar:SetHeight(30)
    self.tabBar = bar
    self.tabButtons = {}
    for _, tabName in ipairs(TAB_NAMES) do
        if tabName ~= "Settings" then
            local name = tabName
            local label = TAB_DISPLAY_LABELS[name] or name
            local kind = BigBiSList.isForever and (name=="Enhance" and "enchant" or name=="Consumables" and "consumable")
            local width = kind and (kind == "enchant" and 90 or 122) or name=="Enhance" and 124 or 104
            local button = widgets:CreateTextButton(bar, label, width, 28, function()
                if kind then self:OpenPreparation(kind)
                else self:SetTab(label == "BiS List" and label or name) end
            end, name=="Equipped")
            if BigBiSList.isForever then widgets:UseSelectionUnderline(button)
            else button.tabUnderline = widgets:CreateSelectionUnderline(button) end
            if BigBiSList.isForever and name=="Enhance" then
                widgets:BindTooltip(button,"Inspect your worn enchants, requirements and sources.")
            elseif kind=="consumable" then
                widgets:BindTooltip(button,"Check supplies in bags and the bank, active effects and where to restock.")
            elseif BigBiSList.isForever and name=="Equipped" then
                widgets:BindTooltip(button,"Inspect your equipped items and review each slot.")
            end
            self.tabButtons[name] = button
        end
    end
end

function UI:SetFilterDrawerOpen(open)
    if open and BigBiSList.isForever and self:IsInspectorVisible() then self:SetInspectorVisible(false) end
    self.filterDrawerOpen = open and true or false
    if self.filterDrawerOpen and not self.filterDrawer and self.contentRegion then
        self:CreateFilterDrawer(self.contentRegion)
    end
    if self.filterDrawerOpen and self.HasIndexedGear and self:HasIndexedGear() and self:GetViewKey() == "gearGuide" then
        self:GetFilterAvailabilitySnapshot()
    end
    if self.filterToggleButton then
        self.filterToggleButton:SetSelected(self:GetActiveFilterCount() > 0)
    end
    if not self.filterDrawerOpen and self.filterDrawer then
        self.filterDrawer:Hide()
        if self.filterSearch then self.filterSearch:ClearFocus(); self.filterSearch:SetText("") end
    end
    self.bodyLayoutSignature = nil
    if not self.filterDrawerOpen and BigBiSList.Widgets.CloseDropdownMenus then
        BigBiSList.Widgets:CloseDropdownMenus()
    end
    self:Invalidate("layout", "filter-drawer")
    self:ScheduleLayoutRefresh("filter-drawer")
end

function UI:GetActiveFilterCount()
    return #self:GetActiveFilterChips()
end

function UI:CreateListToolbar(parent)
    local widgets = BigBiSList.Widgets
    local toolbar = CreateFrame("Frame", nil, parent)
    toolbar:SetHeight(TOOLBAR_HEIGHT)
    toolbar:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
    toolbar:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, 0)
    local input = CreateFrame("EditBox", "BigBiSListSearchBox", toolbar, "SearchBoxTemplate")
    input:SetSize(172, 22)
    input:SetPoint("LEFT", toolbar, "LEFT", 4, 0)
    input:SetAutoFocus(false)
    input:SetMaxLetters(BigBiSList.isForever and 512 or 96)
    self.searchFrame, self.searchBox = input, input
    local function clearSearch() self:SetFilter("search", "") end
    input.clearButton:HookScript("OnClick", clearSearch)
    input:HookScript("OnTextChanged", function(edit, user)
        if user and not (edit.IsInIMECompositionMode and edit:IsInIMECompositionMode()) then
            local rating = BigBiSList.ForeverGearRating
            if rating then rating:NotePlayerInput() end
            local filters = self:GetFilters()
            filters.searchText = edit:GetText()
            self:ScheduleSearch(filters)
        end
    end)
    input:HookScript("OnEscapePressed", clearSearch)
    input:HookScript("OnTabPressed", function(edit)
        if self.levelInput and self.levelInput:IsVisible() then
            self:ApplySearchDraft(self:GetFilters())
            edit:ClearFocus()
            self.levelInput:SetFocus()
        elseif self.phaseFocus and self.phaseSelector:IsVisible() then
            self:ApplySearchDraft(self:GetFilters())
            edit:ClearFocus()
            self.phaseFocus:Start()
        end
    end)
    input:HookScript("OnEnterPressed", function(edit)
        self:ApplySearchDraft(self:GetFilters())
        edit:ClearFocus()
    end)
    self.filterToggleButton = widgets:CreateTextButton(toolbar, "Filters", 86, 28, function() self:SetFilterDrawerOpen(not self.filterDrawerOpen) end)
    self.filterToggleButton:SetPoint("LEFT", input, "RIGHT", 6, 0)
    self.sortDropdown = widgets:CreateDropdown("BigBiSListSortDropdown", toolbar, 104,
        function() return self:GetSortDropdownText() end, function() return self:GetSortDropdownItems() end,
        function(value) self:SelectSort(value) end)
    self.sortDropdown:SetPoint("LEFT", self.filterToggleButton, "RIGHT", -12, -2)
    self.inspectorToggleButton = widgets:CreateUtilityButton(toolbar, "details", 28,
        function() self:SetInspectorVisible(not self:IsInspectorVisible()) end, "Show or hide item details")
    self.inspectorToggleButton:SetPoint("RIGHT", toolbar, "RIGHT", -4, 0)
    self.resultCountText = widgets:CreateLabel(toolbar, "0 results")
    self.resultCountText:SetPoint("RIGHT", self.inspectorToggleButton, "LEFT", -8, 0)
    self.resultCountText:SetWidth(72)
    -- Keep long progress and failure messages separate from the numeric total.
    self.resultTotal = widgets:CreateLabel(toolbar, "", "GameFontNormalSmall")
    self.resultTotal:Hide()
    self.listToolbar = toolbar
    if BigBiSList.isForever then
        self.bisPurposeDropdown = widgets:CreateDropdown("BigBiSListPurposeDropdown", toolbar, 126,
            function()
                local selection = self:GetSelection()
                if self:IsPreparedBisList() then
                    local selected = self:GetBrowsePurposes(selection)
                    local labels = {}
                    for _, item in ipairs(self:GetPurposeMenuItems(selection)) do labels[item.value] = item.text end
                    local count=selectedValuesCount(selected)
                    if count==1 then return labels[firstSelectedValue(selected)] end
                    if count==0 and self:IsLevelingMode() then return "Leveling priorities" end
                    if count==0 and self:IsRaidTier() then
                        local _, name=self:GetBisPurpose(selection)
                        return name
                    end
                    return self:GetFacetDropdownText("All purposes","Purposes",selected,labels)
                end
                local _, label = self:GetBisPurpose(selection)
                return label
            end,
            function()
                local selection = self:GetSelection()
                local items = self:GetPurposeMenuItems(selection, self:GetBisPurpose(selection))
                if not self:IsPreparedBisList() then return items end
                local values, labels = {}, {}
                for _, item in ipairs(items) do
                    values[#values + 1], labels[item.value] = item.value, item.text
                end
                local selected=self:GetBrowsePurposes(selection)
                local raid=self:IsRaidTier()
                local choices=self:GetFacetDropdownItems(values,labels,selected,raid and "Default purpose" or "All purposes","No purposes")
                if raid then
                    for _,item in ipairs(choices) do
                        local id=item.value
                        if labels[id] then
                            item.isChecked=function()
                                return selected[id] or not next(selected) and self:GetBisPurpose(selection)==id or false
                            end
                        end
                    end
                end
                return choices
            end,
            function(value)
                if self:IsPreparedBisList() then self:SetBrowsePurpose(value) else self:SetBisPurpose(value) end
            end)
        self.bisPurposeDropdown:Hide()
        self.showAlternatives = widgets:CreateTextButton(toolbar,"Show alternatives",142,28,function()
            local combined = self:GetRecommendationSource(self:GetEffectivePhaseKey())=="combined"
            self:ChooseRecommendationSource(combined and "guide" or "combined")
        end, true)
        widgets:UseSelectionUnderline(self.showAlternatives)
        self.showAlternatives:Hide()
        self.raidPublisher = widgets:CreateDropdown("BigBiSListRaidPublisher", toolbar, 102,
            function() return BigBiSList:GetRaidPublisher() end,
            function()
                local list = {}
                for _, name in ipairs({"Wowhead", "Method", "Icy Veins"}) do
                    list[#list+1] = {text=name, value=name, checked=name==BigBiSList:GetRaidPublisher()}
                end
                return list
            end, function(value) self:ChooseRaidGuide(value) end)
        self.outfitTitle = widgets:CreateWrappedLabel(self.tabBar, "", "GameFontNormalSmall")
        self.outfitTitle:SetPoint("LEFT",self.tabBar,"LEFT",340,0)
        self.outfitTitle:SetPoint("RIGHT",self.tabBar,"RIGHT",self.raidInline and -146 or -4,0)
        self.outfitTitle:SetHeight(28)
        self.outfitTitle:Hide()
        self.raidOutfit = widgets:CreateDropdown("BigBiSListRaidOutfit", toolbar, 158,
            function()
                local selection = self:GetSelection()
                local chosen = self:GetRaidOutfit(selection)
                local build = BigBiSList:GetRaidBuild(selection.class, selection.spec)
                return chosen and (#chosen.name > 22 and "Named outfit" or chosen.name)
                    or build == "all" and "All builds" or build or "Slot rankings"
            end, function()
                local selection = self:GetSelection()
                local page = BigBiSList:GetRaidPage(selection.class, selection.spec)
                local chosen = self:GetRaidOutfit(selection)
                local build = BigBiSList:GetRaidBuild(selection.class, selection.spec)
                local list = {}
                if build then
                    for _, label in ipairs(page.builds) do
                        list[#list+1] = {text=label.." · Rankings",value="slots",build=label,checked=not chosen and build==label}
                    end
                    list[#list+1] = {text="All builds",value="slots",build="all",checked=not chosen and build=="all"}
                else
                    list[1] = {text="Slot rankings",value="slots",checked=not chosen}
                end
                for _, outfit in ipairs(page and page.outfits or {}) do
                    list[#list+1] = {text=outfit.name, value=outfit.name, checked=chosen==outfit}
                end
                return list
            end, function(value, item) self:ChooseRaidGuide(nil, value, item and item.build) end)
        self.raidAvailable = widgets:CreateTextButton(toolbar, "Available now", 110, 28,
            function() self:ToggleUpgradesView() end, true)
        self.adviceHint = widgets:CreateWrappedLabel(toolbar, "", "GameFontHighlightSmall")
        self.adviceHint:SetSize(116,28)
        self.adviceHint:SetJustifyH("CENTER")
        self.adviceHint:Hide()
        self.raidPublisher:Hide()
        self.raidOutfit:Hide()
        self.raidAvailable:Hide()
        self.checkUpgradesButton = widgets:CreateTextButton(toolbar, "Compare remaining", 134, 28, function()
            self:CheckEndgameUpgrades()
        end)
        self.checkUpgradesButton:Hide()
        self.adviceHint:SetPoint("LEFT",self.checkUpgradesButton,"RIGHT",4,0)
        self.topThreeButton = widgets:CreateTextButton(toolbar, "Top 3", 64, 28, function()
            local active = self:GetViewState().topThree == true
            self:SetViewStateValue(nil, "topThree", not active)
        end, true)
        self.topThreeButton:Hide()
    end
    self.upgradeModeDropdown = widgets:CreateDropdown("BigBiSListUpgradeModeDropdown", toolbar, 132,
        function() return upgradeModeLabel(self:GetFilters("Upgrades").upgradeMode) end,
        function() return self:GetUpgradeModeDropdownItems() end,
        function(value)
            self:SetFilter("upgradeMode", value)
        end)
    self.groupDropdown = widgets:CreateDropdown("BigBiSListGroupDropdown", toolbar, 132,
        function()
            local tab = self:GetSelection().tab
            local value = self:GetListGrouping(tab, self:GetViewState(), self.renderModel and self.renderModel.referenceOnly)
            return ({ slot = BigBiSList.isForever and "Group by slot" or "By slot", outfit = "Outfit", source = "By activity", activity = "By activity", priority = "By priority",
                dungeons = "Dungeons", raids = "Raids", sets = "Tier Sets", none = "Ungrouped" })[value]
        end,
        function() return self:GetGroupingDropdownItems() end,
        function(value) self:SelectGrouping(value) end)
    self.wishlistRelevanceDropdown = widgets:CreateDropdown("BigBiSListWishlistRelevanceDropdown", toolbar, 132,
        function()
            local value = self:GetViewState("Wishlist").relevance or "all"
            return ({ all = "All saved items", selected = "Selected spec", class = "Any " .. self:GetSelection().class .. " spec" })[value]
        end,
        function() return self:GetWishlistRelevanceDropdownItems() end,
        function(value) self:SetViewStateValue("Wishlist", "relevance", value) end)
    self.expandSections = widgets:CreateTextButton(toolbar, "Expand all", 84, 28, function() self:SelectGrouping("expand") end, true)
    self.collapseSections = widgets:CreateTextButton(toolbar, "Collapse all", 88, 28, function() self:SelectGrouping("collapse") end, true)
    self.expandSections:Hide()
    self.collapseSections:Hide()
    self.slotPickerButton = widgets:CreateTextButton(toolbar, "All slots", 112, 28, function()
        self:SetSlotPickerOpen(not (self.slotPickerOverlay and self.slotPickerOverlay:IsShown()))
    end)
    self.slotPickerButton:Hide()
    if BigBiSList.isForever then
        widgets:BindTooltip(self.raidAvailable,"Show verified upgrades with a confirmed acquisition route.")
        widgets:BindTooltip(self.slotPickerButton,"Filter by equipment slot. Select any combination on the paper doll. All slots clears only this filter.")
        widgets:BindTooltip(self.groupDropdown.clickCover or self.groupDropdown,"Group the list without changing which slots are included.")
    end
    self.upgradesViewButton = widgets:CreateTextButton(toolbar, "Browse items", 116, 28, function()
        if self:IsRaidTier() then
            self:SetViewStateValue(nil, "newOnly", not self:GetViewState().newOnly)
        else self:ToggleUpgradesView() end
    end, true)
    if BigBiSList.isForever then
        for _,control in ipairs({self.topThreeButton,self.upgradesViewButton,self.raidAvailable}) do
            widgets:StyleListToggle(control)
        end
    end
    self.upgradesViewButton:Hide()
    self.earlierCheckbox = widgets:CreateCheckbox(toolbar, "Include earlier recommendations", 224, function(value)
        self:SetFilter("includeEarlier", value)
    end)
    widgets:BindTooltip(self.earlierCheckbox, "Include recommendations from earlier guides that are obtainable through the target tier. Their ratings always identify the guide tier.")
    self.earlierCheckbox:Hide()
end

function UI:LayoutPrimaryControls()
    local checkpoint = BigBiSList.ForeverGearRating and BigBiSList.ForeverGearRating:GetWorkCheckpoint() or function() end
    if not self.listToolbar or not self.groupDropdown then return end
    local tab = self:GetSelection().tab
    local controls = { self.upgradeModeDropdown, self.groupDropdown, self.wishlistRelevanceDropdown }
    for _, control in ipairs(controls) do control:Hide() end
    if self.earlierCheckbox then self.earlierCheckbox:Hide() end
    for _, button in ipairs(self.enhancementSwitchButtons or {}) do button:Hide() end
    for _, button in pairs(self.supplyButtons or {}) do button:Hide() end
    local browse = self:IsPreparedBisList(tab)
    local search = self:GetFilters().search
    local dungeons = self.IsDungeonView and self:IsDungeonView()
    local availabilityFilter = not dungeons and self:HasAvailableNowFilter(tab)
    local switchUpgradesView = not dungeons and not availabilityFilter and (tab == "Upgrades" or browse and (not search or search == ""))
        and self.hasNextUpgradeActions
    local showingActions = switchUpgradesView and (browse and self:GetViewState().availableNow == true
        or not browse and self.upgradesView ~= "list")
    local sortVisible = not showingActions and not dungeons and not (BigBiSList.isForever and tab == "Enhance")
    local groupVisible = not showingActions and (tab == "Upgrades" or tab == "By Slot" or tab == "Wishlist" or tab == "Gear Guide")
    local primary = tab == "Upgrades" and self.upgradeModeDropdown or (tab == "Wishlist" and self.wishlistRelevanceDropdown)
    local rowHeight, rowGap, gap = TOOLBAR_HEIGHT, 2, 4
    local width = self.contentRegion:GetWidth() or 720
    local function place(control, x, row)
        local height = control:GetHeight()
        control:ClearAllPoints()
        control:SetPoint("TOPLEFT", self.listToolbar, "TOPLEFT", x, -(row or 0) * (rowHeight + rowGap) - (rowHeight - height) / 2)
    end
    local compact = width < 1000
    local tight = BigBiSList.isForever and width < 808 and tab=="By Slot" and not self:IsRaidTier()
    self.searchFrame:SetWidth(tight and 102 or compact and 132 or 172)
    self.filterToggleButton:SetWidth(tight and 54 or compact and 64 or 86)
    self.slotPickerButton:SetWidth(tight and 84 or compact and 98 or 112)
    self.upgradesViewButton:SetWidth(tight and 94 or compact and 106 or 116)
    local tierFilter = self:IsRaidTier() and tab == "By Slot"
    local function fitLabel(button,minWidth)
        button:SetWidth(math.max(minWidth,math.ceil(button.label:GetStringWidth())+18))
    end
    fitLabel(self.expandSections,88)
    fitLabel(self.collapseSections,96)
    fitLabel(self.filterToggleButton,compact and 68 or 88)
    if BigBiSList.isForever then
        self.topThreeButton:SetWidth(64)
        self.checkUpgradesButton:SetWidth(compact and 124 or 138)
        UIDropDownMenu_SetWidth(self.groupDropdown, compact and 80 or 106, 50)
        UIDropDownMenu_SetWidth(self.sortDropdown, compact and 94 or 108, 50)
        UIDropDownMenu_SetWidth(self.raidPublisher, compact and 64 or 98, 50)
        UIDropDownMenu_SetWidth(self.raidOutfit, compact and 96 or 152, 50)
        if tierFilter then
            self.searchFrame:SetWidth(compact and 112 or 140)
            self.upgradesViewButton:SetWidth(102)
        end
        self.inspectorToggleButton:SetShown(tab~="By Slot")
    end
    -- Keep the publisher beside the phase whenever the measured context
    -- controls leave enough room. Manual browsing can expose Current Spec.
    local inline, inlineTop
    if self.raidPublisher then
        local bar=self.contextBar
        local origin=(self.phaseBar:GetRight() or 0)-(bar:GetLeft() or 0)+5
        inline=tierFilter and origin>5 and origin+365<=math.min(width,bar:GetWidth())
        inlineTop=inline and origin+427<=math.min(width,bar:GetWidth())
        local function context(control, show)
            local host=show and bar or self.listToolbar
            if control:GetParent()~=host then control:SetParent(host) end
            if show then
                control:ClearAllPoints()
                control:SetPoint("LEFT",self.phaseBar,"RIGHT",origin-(self.phaseBar:GetRight()-bar:GetLeft()),0)
                origin=origin+control:GetWidth()+4
            end
        end
        if inline then
            UIDropDownMenu_SetWidth(self.raidPublisher,62,50)
            UIDropDownMenu_SetWidth(self.raidOutfit,88,50)
            UIDropDownMenu_SetWidth(self.groupDropdown,80,50)
            UIDropDownMenu_SetWidth(self.sortDropdown,88,50)
            self.topThreeButton:SetWidth(58)
            self.checkUpgradesButton:SetWidth(126)
            self.showAlternatives:SetWidth(130)
        else self.showAlternatives:SetWidth(142) end
        context(self.upgradesViewButton,inline)
        context(self.raidPublisher,inline)
        context(self.raidOutfit,inline)
        context(self.topThreeButton,inlineTop)
    end
    local x, row = 4, 0
    local function fit(control)
        -- Toolbar buttons have explicit dimensions and a single anchor. Measure
        -- before moving each one to avoid a second layout read after SetPoint.
        local controlWidth = control:GetWidth()
        if x > 4 and x + controlWidth > width - (row == 0 and self.inspectorToggleButton:IsShown() and 36 or 4) then
            x, row = 4, row + 1
        end
        place(control, x, row)
        x = x + controlWidth + gap
    end
    local browseSlots = tab == "By Slot" or tab == "Gear Guide"
    self.slotPickerButton:SetShown(browseSlots)
    if browseSlots then
        local text = self:GetFocusedBrowseSlot() or self:GetSlotDropdownText()
        if BigBiSList.isForever then
            local count=0
            for _, enabled in pairs(self:GetFilters().slots or {}) do
                if enabled then count=count+1 end
            end
            text=count>0 and ("Slots ("..count..")") or "Slots"
        end
        self.slotPickerButton.label:SetText(text)
        self:RefreshSlotPickerSelection()
    end
    if self.outfitTitle then
        local chosen = tierFilter and self:GetRaidOutfit(self:GetSelection())
        local text = chosen and chosen.name or ""
        if chosen and chosen.partial then
            text = text .. " · Partial · No verified piece for " .. self:RaidMissingSlots(chosen)
        elseif tierFilter and not chosen then
            text = self.raidSummary or self.raidStatus or ""
        end
        self.outfitTitle:SetShown(tierFilter and text~="")
        self.outfitTitle:SetText(text)
    end
    self.upgradesViewButton:SetShown(tierFilter or availabilityFilter or switchUpgradesView)
    if self.upgradesViewButton.toggleMark then
        self.upgradesViewButton.toggleMark:SetShown(tierFilter or availabilityFilter)
        self.upgradesViewButton.label:SetPoint("LEFT",self.upgradesViewButton,"LEFT",(tierFilter or availabilityFilter) and 18 or 6,0)
    end
    local suspended = availabilityFilter and (search or "") ~= ""
    self.upgradesViewButton:SetEnabled(not suspended)
    self.upgradesViewButton:SetSelected(not suspended and availabilityFilter and self:GetViewState().availableNow == true)
    BigBiSList.Widgets:BindTooltip(self.upgradesViewButton, suspended and "Clear search to use Available now." or nil)
    if tierFilter or availabilityFilter or switchUpgradesView then
        if tierFilter then self.upgradesViewButton:SetSelected(self:GetViewState().newOnly == true) end
        self.upgradesViewButton.label:SetText(tierFilter and "New this tier" or showingActions and "Browse items" or "Available now")
    end
    self.sortDropdown:SetShown(sortVisible)
    place(self.inspectorToggleButton, width - 32, 0)
    local optional = {}
    local checkVisible = browse and self:IsPublishedBisList() and (tierFilter or self:GetEffectivePhaseKey()=="PR")
        and not dungeons and (search or "")=="" and (not tierFilter or self:GetViewState().groupBy~="sets")
    if self.showAlternatives then
        self.raidPublisher:SetShown(tierFilter)
        self.raidOutfit:SetShown(tierFilter)
        self.raidAvailable:Hide()
        self.adviceHint:Hide()
        self.checkUpgradesButton:SetShown(checkVisible)
        local shown = browse and self:IsPublishedBisList() and not dungeons
            and (tierFilter and not self:GetRaidOutfit(self:GetSelection()) and self:GetViewState().groupBy~="sets"
                or self:GetEffectivePhaseKey()=="PR")
        self.showAlternatives:SetShown(shown)
        if shown then
            local combined = self:GetRecommendationSource(self:GetEffectivePhaseKey())=="combined"
            self.showAlternatives:SetSelected(combined)
            self.showAlternatives.label:SetText(tierFilter and (combined and "Useful gear" or "All loot")
                or (combined and "Hide alternatives" or "Show alternatives"))
            BigBiSList.Widgets:BindTooltip(self.showAlternatives, tierFilter and (combined
                and "Return to gear for this spec. Keep your search and slot choices."
                or "Find every drop, token and excluded item. Other filters still apply.")
                or "Show or hide alternatives for every slot.")
        end
        if browseSlots then
            fit(self.searchFrame)
            fit(self.slotPickerButton)
            fit(self.filterToggleButton)
        end
        if tierFilter then
            self.raidPublisher:Refresh()
            self.raidOutfit:Refresh()
            if not inline then
                fit(self.raidPublisher)
                fit(self.raidOutfit)
                fit(self.upgradesViewButton)
            end
        end
        self.adviceHint:SetShown(checkVisible)
        if checkVisible or tierFilter then self:UpdateUpgradeCheck() end
    end
    if groupVisible then
        self.groupDropdown:SetParent(self.listToolbar)
        self.groupDropdown:Show(); self.groupDropdown:Refresh()
        fit(self.groupDropdown)
        if self:GetListGrouping(tab, self:GetViewState()) ~= "none" then
            if BigBiSList.isForever then
                fit(self.collapseSections)
                self.expandSections:ClearAllPoints()
                self.expandSections:SetPoint("CENTER",self.collapseSections,"CENTER")
            else
                fit(self.expandSections)
                fit(self.collapseSections)
            end
        end
    end
    if primary then
        primary:SetParent(self.listToolbar)
        primary:Show(); primary:Refresh()
        fit(primary)
    end
    if tight and self:OffersTopThree() then fit(self.topThreeButton) end
    if not tierFilter then
        if not (BigBiSList.isForever and browseSlots) then
            fit(self.searchFrame)
            if browseSlots then fit(self.slotPickerButton) end
            fit(self.filterToggleButton)
        end
        if self.upgradesViewButton:IsShown() then fit(self.upgradesViewButton) end
    end
    if not self:IsPublishedBisList() then
        if self.sortDropdown:GetParent()~=self.listToolbar then self.sortDropdown:SetParent(self.listToolbar) end
        if sortVisible then fit(self.sortDropdown) end
    end
    if self.topThreeButton then
        local showTopThree = not showingActions and self.OffersTopThree ~= nil and self:OffersTopThree()
        self.topThreeButton:SetShown(showTopThree)
        if showTopThree then
            local enabled = (search or "") == "" and (not tierFilter or not self:GetRaidOutfit(self:GetSelection()))
            self.topThreeButton:SetEnabled(enabled)
            local selected=self:GetViewState().topThree == true
            self.topThreeButton.pauseReason=not enabled and selected and
                ((search or "")~="" and "Top 3 paused during search" or "Top 3 paused for outfit") or nil
            self.topThreeButton:SetSelected(selected)
            BigBiSList.Widgets:BindTooltip(self.topThreeButton, not enabled and (tierFilter and self:GetRaidOutfit(self:GetSelection()) and "Choose Slot rankings to use Top 3." or "Clear search to use Top 3.") or nil)
            if not tight and not inlineTop then optional[#optional + 1] = self.topThreeButton end
        end
    end
    if self.showAlternatives and self.showAlternatives:IsShown() then optional[#optional+1]=self.showAlternatives end
    -- Pre-Raid is the first Forever tier, so it has no earlier recommendations.
    local firstTier = BigBiSList.isForever and self:GetEffectivePhaseKey() == "PR"
    if self.earlierCheckbox and not tierFilter and not firstTier and ((tab == "Upgrades" and not showingActions) or tab == "By Slot") then
        self.earlierCheckbox:SetChecked(self:GetFilters().includeEarlier == true)
        self.earlierCheckbox:Show()
        optional[#optional + 1] = self.earlierCheckbox
    end
    if tab == "Enhance" then
        self.enhancementSwitchButtons = self.enhancementSwitchButtons or {}
        local options = { {"all", "All", 34}, {"gem", "Gems", 45}, {"enchant", "Enchants", 65}, {"consumable", "Consumables", 88} }
        if BigBiSList.isForever then
            options = { {"all", "Show both", 88} }
            self:EnhancementControls(optional)
        end
        for index, option in ipairs(options) do
        checkpoint()
            local button = self.enhancementSwitchButtons[index]
            if not button then
                local key = option[1]
                button = BigBiSList.Widgets:CreateTextButton(self.listToolbar, option[2], option[3], 28,
                    function() self:SetViewStateValue("Enhance", "type", key) end)
                self.enhancementSwitchButtons[index] = button
            end
            button:SetSelected(self:GetViewState("Enhance").type == option[1]); button:Show()
            optional[#optional + 1] = button
        end
    end
    self:UpdateDisclosureControls(true)
    for _, control in ipairs(optional) do
        checkpoint()
        fit(control)
    end
    if tierFilter or checkVisible then
        -- Keep the hint and cancel action together even when context
        -- controls move onto the first toolbar line at a smaller width.
        local hintWidth = self.adviceHint:GetWidth()+gap
        local pairWidth = (tierFilter and self.raidAvailable:GetWidth() or 0)
            + (checkVisible and self.checkUpgradesButton:GetWidth()+gap+hintWidth or 0)
        if x+pairWidth > width-4 then x,row=4,row+1 end
        if checkVisible then
            fit(self.checkUpgradesButton)
            x=x+hintWidth
        end
        if tierFilter then fit(self.raidAvailable) end
    end
    self.raidInline=tierFilter
    self.resultTotal:SetWidth(tierFilter and 134 or tight and 74 or compact and 100 or 120)
    if tierFilter then
        self.resultTotal:ClearAllPoints()
        self.resultTotal:SetPoint("RIGHT",self.tabBar,"RIGHT",-6,0)
    else fit(self.resultTotal) end
    self:LayoutResultStatus()
    self.listToolbar:SetHeight(rowHeight * (row + 1) + rowGap * row)

end

-- Search inside the panel, independently of the item query. Reuse the same
-- option builders and selection handlers as the native controls.
function UI:ShowFilterMatches(keys,primary)
    local input = self.filterSearch
    if not input then return end
    local query = trim(input:GetText() or ""):lower()
    local host, pool = self.filterDrawerContent,self.filterMatches
    for _,button in ipairs(pool) do button.choice=nil; button:Hide() end
    self.filterMatchCount:Hide()
    self.filterPrevious:Hide()
    self.filterNext:Hide()
    if query=="" then return end
    local labels = {owned="Ownership",rank="Rank",usefulness="Useful",boe="Binding",slot="Slot",
        situation="Situation",source="Source",cost="Cost",vendor="Vendor",zone="Zone",
        reputation="Reputation",recommendationCategory="Category",enhancementApplied="Applied"}
    local list = {}
    for _,key in ipairs(keys) do
        local control = self.filterDrawerControls[key]
        if not primary[key] then
            control:Hide()
            if labels[key] and control.inlineChoices then
                for _,item in ipairs(control.inlineChoices() or {}) do
                    local text = labels[key] .. " · " .. item.text
                    if item.value~="__empty" and not item.disabled and text:lower():find(query,1,true) then
                        list[#list+1]={text=text,item=item,key=key,choose=control.chooseInline}
                    end
                end
            end
        end
    end
    self.filterItemHeader:Hide()
    self.filterAcquisitionHeader:Hide()
    local limit = 8
    local page = math.min(self.filterMatchPage or 1,math.max(1,math.ceil(#list/limit)))
    self.filterMatchPage = page
    self.filterMatchCount:SetText(#list==0 and "No filter choices" or #list.." choices")
    self.filterMatchCount:Show()
    if #list>limit then
        self.filterNext:SetEnabled(page*limit<#list)
        self.filterPrevious:SetEnabled(page>1)
        self.filterNext:Show(); self.filterPrevious:Show()
    end
    local context = self:GetNavigationContextKey()
    for i=1,limit do
        local value = list[(page-1)*limit+i]
        if not value then break end
        local button = pool[i]
        if not button then
            button = BigBiSList.Widgets:CreateTextButton(host,"",292,28,function(b)
                local selection = b.choice
                if not selection or not self.filterDrawerOpen or not b:IsVisible()
                    or b.context~=self:GetNavigationContextKey() then return end
                selection.choose(selection.item.value,selection.item)
                self:RefreshFilterDrawer()
            end)
            button.label:SetJustifyH("LEFT")
            button:SetPoint("TOPLEFT",host,"TOPLEFT",8,-36-(i-1)*30)
            BigBiSList.Widgets:BindTooltip(button,function(b,tip) if b.choice then tip:SetText(b.choice.text) end end)
            pool[i]=button
        end
        local checked=value.item.checked or value.item.isChecked and value.item.isChecked()
        button.choice,button.context=value,context
        button.label:SetText((checked and "On · " or "")..value.text)
        button:SetSelected(checked and true or false)
        button:Show()
    end
    host:SetHeight(44+math.min(limit,#list-(page-1)*limit)*30)
    BigBiSList.Widgets:UpdateScrollOverflow(self.filterDrawerScroll)
    return true
end

function UI:CreateFilterSearch(overlay,host)
    local widgets = BigBiSList.Widgets
    local edit = CreateFrame("EditBox",nil,overlay,"SearchBoxTemplate")
    self.filterSearch,self.filterMatches=edit,{}
    edit:SetSize(180,22)
    edit:SetPoint("TOPLEFT",overlay,"TOPLEFT",123,-7)
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(96)
    if edit.Instructions then edit.Instructions:SetText("Find a filter") end
    self.filterMatchCount=widgets:CreateLabel(host,"","GameFontNormalSmall")
    self.filterMatchCount:SetPoint("TOPLEFT",host,"TOPLEFT",8,-10)
    self.filterPrevious=widgets:CreateTextButton(host,"Previous",82,26,function()
        self.filterMatchPage=math.max(1,self.filterMatchPage-1)
        self:RefreshFilterDrawer()
    end)
    self.filterNext=widgets:CreateTextButton(host,"Next",63,26,function()
        self.filterMatchPage=self.filterMatchPage+1
        self:RefreshFilterDrawer()
    end)
    self.filterPrevious:SetPoint("TOPLEFT",host,"TOPLEFT",148,-4)
    self.filterNext:SetPoint("LEFT",self.filterPrevious,"RIGHT",4,0)
    edit:HookScript("OnTextChanged",function()
        if not self.filterDrawerOpen then return end
        self.filterMatchPage=1
        self.filterDrawerScroll:SetVerticalScroll(0)
        self:RefreshFilterDrawer()
    end)
    edit:HookScript("OnEscapePressed",function()
        edit:ClearFocus()
        self:SetFilterDrawerOpen(false)
        if self:StartBrowseFocus() then
            self.browseFocus.key="filterToggleButton"
            self.browseFocus:Resolve()
        elseif self.searchBox:IsVisible() then self.searchBox:SetFocus() end
    end)
    edit:HookScript("OnTabPressed",function()
        if self:StartBrowseFocus() then
            self.browseFocus.group,self.browseFocus.key="filters",nil
            self.browseFocus:Resolve(0)
        end
    end)
    edit:HookScript("OnEnterPressed",function()
        local first,second = self.filterMatches[1],self.filterMatches[2]
        if first and first.choice and not (second and second.choice) and first:IsVisible() then
            local select = first:GetScript("OnClick")
            if select then select(first,"LeftButton") end
        end
    end)
end

function UI:CreateFilterDrawer(parent)
    local widgets = BigBiSList.Widgets
    local overlay = widgets:CreatePanel(nil, parent, { 0.045, 0.045, 0.052, 1 }, { 0.30, 0.30, 0.34, 1 })
    overlay:SetFrameLevel((parent:GetFrameLevel() or 0) + 45)
    overlay:EnableMouse(true)
    overlay:SetPoint("TOPRIGHT", self.listToolbar, "BOTTOMRIGHT", -4, -4)
    overlay:SetSize(354, 300)
    local close = widgets:CreateUtilityButton(overlay, "clear", 28, function() self:SetFilterDrawerOpen(false) end, "Close filters")
    close:SetPoint("TOPRIGHT", overlay, "TOPRIGHT", -4, -4)
    local scroll, drawer = widgets:CreateScrollFrame("BigBiSListFilterScroll", overlay)
    scroll:SetPoint("TOPLEFT", overlay, "TOPLEFT", 6, -38)
    scroll:SetPoint("BOTTOMRIGHT", overlay, "BOTTOMRIGHT", -28, 8)
    self.filterDrawer = overlay
    self.filterDrawerContent = drawer
    self.filterDrawerScroll = scroll
    local function updateOverflow()
        widgets:UpdateScrollOverflow(scroll)
    end
    scroll:HookScript("OnSizeChanged", updateOverflow)
    scroll:HookScript("OnScrollRangeChanged", updateOverflow)
    scroll:HookScript("OnVerticalScroll", updateOverflow)

    self.filterItemHeader = drawer:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    self.filterItemHeader:SetTextColor(1, 0.82, 0.28, 1)
    self.filterItemHeader:SetText("Item")
    self.filterAcquisitionHeader = drawer:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    self.filterAcquisitionHeader:SetTextColor(1, 0.82, 0.28, 1)
    self.filterAcquisitionHeader:SetText("Acquisition")

    local function dropdown(name, getText, getItems, onSelect)
        local control = widgets:CreateDropdown(name, drawer, 132, getText, getItems, onSelect)
        control.inlineChoices,control.chooseInline=getItems,onSelect
        return control
    end

    self.ownedDropdown = dropdown("BigBiSListOwnedDropdown",
        function() return "Owned: " .. ownedFilterLabel(self:GetFilters().ownedState) end,
        function() return self:GetOwnedDropdownItems() end,
        function(value) self:SetFilter("ownedState", value) end)
    self.rankDropdown = dropdown("BigBiSListRankDropdown",
        function() return self:GetRankDropdownText() end,
        function() return self:GetRankDropdownItems() end,
        function(value) self:ToggleFacetFilter("rankGroups", value, "rankGroup") end)
    self.longevityDropdown = dropdown("BigBiSListLongevityDropdown",
        function() return "When useful: " .. longevityFilterLabel(self:GetFilters().longevity) end,
        function() return self:GetLongevityDropdownItems() end,
        function(value)
            self:SetFilter("longevity", value)
        end)
    self.boeDropdown = dropdown("BigBiSListBoeDropdown",
        function() return "Binding: " .. boeFilterLabel(self:GetFilters().boe) end,
        function() return self:GetBoeDropdownItems() end,
        function(value) self:SetFilter("boe", value) end)
    self.slotDropdown = dropdown("BigBiSListSlotDropdown",
        function() return self:GetSlotDropdownText() end,
        function() return self:GetSlotDropdownItems() end,
        function(value) self:ToggleFacetFilter("slots", value) end)
    self.situationDropdown = dropdown("BigBiSListSituationDropdown",
        function()
            local _, labels = self:GetSituationChoices()
            return labels[self:GetFilters().situation] or labels.all
        end,
        function()
            local values, labels = self:GetSituationChoices()
            return filterDropdownItems(values, labels, self:GetFilters().situation or "all")
        end,
        function(value) self:SetFilter("situation", value) end)

    self.sourceDropdown = dropdown("BigBiSListSourceDropdown",
        function() return self:GetSourceDropdownText() end,
        function() return self:GetSourceDropdownItems() end,
        function(value) self:ToggleFacetFilter("sourceTypes", value, "sourceType") end)
    self.costDropdown = dropdown("BigBiSListCostDropdown",
        function() return self:GetCostDropdownText() end,
        function() return self:GetCostDropdownItems() end,
        function(value) self:ToggleFacetFilter("costs", value, "cost") end)
    self.vendorDropdown = dropdown("BigBiSListVendorDropdown",
        function() return self:GetVendorDropdownText() end,
        function() return self:GetVendorDropdownItems() end,
        function(value) self:ToggleFacetFilter("vendors", value, "vendor") end)
    self.zoneDropdown = dropdown("BigBiSListZoneDropdown",
        function() return self:GetZoneDropdownText() end,
        function() return self:GetZoneDropdownItems() end,
        function(value) self:ToggleFacetFilter("zones", value, "zone") end)
    self.reputationDropdown = dropdown("BigBiSListReputationDropdown",
        function() return self:GetReputationDropdownText() end,
        function() return self:GetReputationDropdownItems() end,
        function(value) self:ToggleFacetFilter("reputations", value, "reputation") end)

    self.recommendationCategoryDropdown = dropdown("BigBiSListRecommendationCategoryDropdown",
        function() return self:GetRecommendationCategoryDropdownText() end,
        function() return self:GetRecommendationCategoryDropdownItems() end,
        function(value) self:SetViewStateValue("Gear Guide", "recommendationCategory", value) end)
    self.enhancementTypeDropdown = dropdown("BigBiSListEnhancementTypeDropdown",
        function()
            local value = self:GetViewState("Enhance").type or "all"
            return ({ all = "All enhancements", gem = "Gems", enchant = "Enchants", consumable = "Consumables" })[value]
        end,
        function() return self:GetEnhancementTypeDropdownItems() end,
        function(value) self:SetViewStateValue("Enhance", "type", value) end)
    self.enhancementAppliedDropdown = dropdown("BigBiSListEnhancementAppliedDropdown",
        function()
            local value = self:GetViewState("Enhance").appliedState or "all"
            if BigBiSList.isForever then return self.enhancementLabels[value] or "All statuses" end
            return ({ all = "All applied states", missing = "Not applied", applied = "Applied / owned" })[value]
        end,
        function() return self:GetEnhancementAppliedDropdownItems() end,
        function(value) self:SetViewStateValue("Enhance", "appliedState", value) end)

    if BigBiSList.isForever then
        self.hideWorseCheckbox = widgets:CreateCheckbox(drawer, "Hide worse than owned", 270, function(value)
            self:SetFilter("hideWorseThanOwned", value)
        end)
        function self.hideWorseCheckbox:Refresh()
            self:SetChecked(UI:GetFilters().hideWorseThanOwned == true)
        end
    end

    self.filterDrawerControls = {
        upgrade = self.upgradeModeDropdown,
        owned = self.ownedDropdown,
        hideWorse = self.hideWorseCheckbox,
        rank = self.rankDropdown,
        usefulness = self.longevityDropdown,
        boe = self.boeDropdown,
        slot = self.slotDropdown,
        situation = self.situationDropdown,
        source = self.sourceDropdown,
        cost = self.costDropdown,
        vendor = self.vendorDropdown,
        zone = self.zoneDropdown,
        reputation = self.reputationDropdown,
        group = self.groupDropdown,
        recommendationCategory = self.recommendationCategoryDropdown,
        enhancementType = self.enhancementTypeDropdown,
        enhancementApplied = self.enhancementAppliedDropdown,
        wishlistRelevance = self.wishlistRelevanceDropdown,
    }

    self.clearFiltersButton = widgets:CreateTextButton(overlay, "Clear filters", 104, 28, function()
        self:ClearFilters()
    end)
    self.clearFiltersButton:SetPoint("TOPLEFT", overlay, "TOPLEFT", 8, -4)
    if BigBiSList.isForever then self:CreateFilterSearch(overlay,drawer) end
end

function UI:GetVisibleFilterControlKeys()
    local tabName = normalizeTabName((self:GetSelection() or {}).tab)
    if tabName == "By Slot" and self:IsRaidTier() then
        local controls = {"owned", "hideWorse", "slot", "source", "zone"}
        if #(self:GetFilterAvailabilitySnapshot().reputations or {}) > 0 then controls[#controls + 1] = "reputation" end
        return controls
    end
    if tabName == "Upgrades" then
        return { "upgrade", "owned", "rank", "usefulness", "boe", "slot", "source", "cost", "vendor", "zone", "reputation" }
    elseif tabName == "By Slot" then
        if BigBiSList.isForever and BigBiSListData.published_gear then
            return { "situation", "owned", "hideWorse", "rank", "boe", "slot", "source", "cost", "vendor", "zone", "reputation" }
        end
        return { "owned", "rank", "boe", "slot", "source", "cost", "vendor", "zone", "reputation" }
    elseif tabName == "Gear Guide" then
        if BigBiSList.isForever then
            return { "group", "recommendationCategory", "owned", "hideWorse", "boe", "slot", "source", "cost", "vendor", "zone", "reputation" }
        end
        return { "group", "recommendationCategory", "owned", "boe", "slot", "source", "cost", "vendor", "zone", "reputation" }
    elseif tabName == "Enhance" then
        if BigBiSList.isForever then return {"enhancementType", "enhancementApplied"} end
        return { "enhancementType", "enhancementApplied", "source", "cost", "vendor", "zone", "reputation" }
    elseif tabName == "Wishlist" then
        return { "wishlistRelevance", "owned", "rank", "boe", "slot", "source", "cost", "vendor", "zone", "reputation" }
    end
    return {}
end

function UI:RefreshFilterDrawer(forceLayout)
    local checkpoint = BigBiSList.ForeverGearRating and BigBiSList.ForeverGearRating:GetWorkCheckpoint() or function() end
    if not self.filterDrawer or BigBiSList.isForever and not self.filterDrawerOpen and not forceLayout then
        self:LayoutPrimaryControls()
        return
    end
    local keys = self:GetVisibleFilterControlKeys()
    local desired = {}
    for _, key in ipairs(keys) do desired[key] = true end
    local primary = { upgrade = true, group = true, wishlistRelevance = true, enhancementType = true }
    local removedControl = false
    for key, control in pairs(self.filterDrawerControls or {}) do
        checkpoint()
        if not desired[key] and not primary[key] and control:IsShown() then
            control:Hide(); removedControl = true
        end
    end
    if removedControl then BigBiSList.Widgets:CloseDropdownMenus() end
    self.enhancementTypeDropdown:Hide()
    self.visibleFilterControlKeys = desired
    if self.filterSearch and self.filterSearch.context~=self:GetNavigationContextKey() then
        self.filterSearch.context=self:GetNavigationContextKey()
        if self.filterSearch:GetText()~="" then self.filterSearch:SetText("") end
    end
    if self:ShowFilterMatches(keys,primary) then
        self:LayoutPrimaryControls()
        return
    end
    local host = self.filterDrawerContent
    local acquisitionKeys = { source = true, cost = true, vendor = true, zone = true, reputation = true }
    local itemKeys, acquisition = {}, {}
    for _, key in ipairs(keys) do
        checkpoint()
        if not primary[key] then table.insert(acquisitionKeys[key] and acquisition or itemKeys, key) end
    end
    local y = 8
    local function layoutGroup(group, header)
        header:SetParent(host); header:ClearAllPoints()
        header:SetPoint("TOPLEFT", host, "TOPLEFT", 10, -y)
        header:SetShown(#group > 0)
        if #group == 0 then return end
        y = y + 24
        for index, key in ipairs(group) do
        checkpoint()
            local control = self.filterDrawerControls[key]
            control:SetParent(host); control:ClearAllPoints()
            control:SetPoint("TOPLEFT", host, "TOPLEFT", -6, -y - (index-1)*36)
            if control.__bigBisListDropdown and UIDropDownMenu_SetWidth then UIDropDownMenu_SetWidth(control, 270) end
            control:Show(); control:Refresh()
        end
        y = y + #group*36 + 12
    end
    layoutGroup(itemKeys, self.filterItemHeader)
    layoutGroup(acquisition, self.filterAcquisitionHeader)
    host:SetHeight(y + 8)
    self:LayoutPrimaryControls()
    -- The scroll viewport consumes 38px above and 8px below its content.
    self.filterDrawer:SetHeight(math.min(host:GetHeight() + 46, math.max(160, (self.body:GetHeight() or 400) - (self.listToolbar:GetHeight() or TOOLBAR_HEIGHT) - 8)))
    BigBiSList.Widgets:UpdateScrollOverflow(self.filterDrawerScroll)
end

function UI:CreateBody(frame)
    local checkpoint = BigBiSList.ForeverGearRating and BigBiSList.ForeverGearRating:GetWorkCheckpoint() or function() end
    local widgets = BigBiSList.Widgets
    local body = CreateFrame("Frame", nil, frame)
    body:SetPoint("TOPLEFT", self.tabBar.inHeader and self.contextBar or self.tabBar, "BOTTOMLEFT", 0, -4)
    body:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -12, 34)
    body:SetScript("OnSizeChanged", function()
        if self.frame and self.frame:IsShown() then self:ScheduleLayoutRefresh("body-size") end
    end)

    local details = widgets:CreatePanel(nil, body, { 0.055, 0.055, 0.065, 0.94 }, { 0.18, 0.18, 0.20, 1 }, "InsetFrameTemplate")
    details:SetWidth(DETAILS_WIDTH)
    details:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, 0)
    details:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 0)

    local detailsTitle = details:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    detailsTitle:SetPoint("TOPLEFT", details, "TOPLEFT", 10, -10)
    detailsTitle:SetText("Details")

    self.detailsHeader = CreateFrame("Frame", nil, details)
    self.detailsHeader:SetPoint("TOPLEFT", details, "TOPLEFT", 0, 0)
    self.detailsHeader:SetPoint("TOPRIGHT", details, "TOPRIGHT", 0, 0)
    self.detailsHeader:SetHeight(76)
    detailsTitle:Hide()
    local closeDetails = widgets:CreateUtilityButton(details, "clear", 28, function()
        self:SetInspectorVisible(false)
    end, "Close details")
    closeDetails:SetPoint("RIGHT", self.detailsHeader, "RIGHT", -6, 0)
    self.detailsCloseButton = closeDetails
    self.detailsBackButton = widgets:CreateTextButton(details, "Back to list", 110, 28, function()
        self:SetInspectorVisible(false)
    end)
    self.detailsBackButton:SetPoint("TOPLEFT", details, "TOPLEFT", 8, -4)
    self.detailsBackButton:Hide()
    if BigBiSList.isForever then
        self.detailsReference = widgets:CreateWrappedLabel(details,"","GameFontNormalSmall")
        self.detailsReference:SetPoint("LEFT",self.detailsBackButton,"RIGHT",4,0)
        self.detailsReference:SetPoint("RIGHT",details,"RIGHT",-38,0)
        self.detailsReference:SetHeight(30)
        self.detailsReference:Hide()
    end

    local detailsScroll, detailsContent = widgets:CreateScrollFrame("BigBiSListDetailsScroll", details)
    detailsScroll:SetPoint("TOPLEFT", self.detailsHeader, "BOTTOMLEFT", 8, -4)
    detailsScroll:SetPoint("BOTTOMRIGHT", details, "BOTTOMRIGHT", -28, 8)
    self.details = details
    self.detailsScroll = detailsScroll
    self.detailsContent = detailsContent
    self.detailsActionStrip = CreateFrame("Frame", nil, details)
    self.detailsActionStrip:SetPoint("TOPLEFT", self.detailsHeader, "BOTTOMLEFT", 0, 0)
    self.detailsActionStrip:SetPoint("TOPRIGHT", self.detailsHeader, "BOTTOMRIGHT", 0, 0)
    self.detailsActionStrip:SetHeight(36)
    self.detailsCompareButton = widgets:CreateTextButton(self.detailsActionStrip, "Compare slot", 112, 28, function(button)
        if button.boundData then self:OpenSlotComparison(button.boundData, button.boundMode, button.statRank, "Details") end
    end)
    self.detailsCompareButton:SetPoint("TOPLEFT", self.detailsActionStrip, "TOPLEFT", 8, -4)
    if BigBiSList.isForever then
        self.detailsSaveButton = widgets:CreateTextButton(self.detailsActionStrip, "Save", 80, 28, function()
            local row = self.detailsCompareButton.boundData
            if row then self:ToggleWishlist(row) end
        end)
        self.detailsSaveButton:SetPoint("LEFT", self.detailsCompareButton, "RIGHT", 4, 0)
        self.detailsHideButton = widgets:CreateTextButton(self.detailsActionStrip, "Hide", 80, 28, function()
            local row = self.detailsCompareButton.boundData
            if not row then return end
            if BigBiSList:GetCharacterDB().ignoredItems[tostring(row.item_id)] then
                self:UnignoreItem(row.item_id)
            else
                -- Hidden items leave the list. Return to the same viewport with Undo
                -- available instead of displaying a detached, obsolete comparison.
                self:IgnoreItem(row.item_id)
                if self:IsPreparedBisList() then self:SetInspectorVisible(false) end
            end
            self:RefreshItemActions()
        end)
        self.detailsHideButton:SetPoint("LEFT", self.detailsSaveButton, "RIGHT", 4, 0)
    end
    self.detailsActionStrip:Hide()
    detailsScroll:HookScript("OnSizeChanged", function()
        if self.frame and self.frame:IsShown() then self:RefreshDetailsLayout() end
    end)

    checkpoint()
    local contentRegion = CreateFrame("Frame", nil, body)
    contentRegion:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
    contentRegion:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", 0, 0)
    contentRegion:SetPoint("RIGHT", details, "LEFT", -8, 0)

    checkpoint()
    self:CreateListToolbar(contentRegion)
    if not (self.HasIndexedGear and self:HasIndexedGear()) then self:CreateFilterDrawer(contentRegion) end

    local contentPanel = widgets:CreatePanel(nil, body, { 0.035, 0.035, 0.042, 0.94 }, { 0.15, 0.15, 0.17, 1 }, "InsetFrameTemplate")
    contentPanel:SetParent(contentRegion)
    contentPanel:SetFrameLevel((contentRegion:GetFrameLevel() or 0) + 1)
    contentPanel:SetPoint("TOPLEFT", self.listToolbar, "BOTTOMLEFT", 0, -4)
    contentPanel:SetPoint("BOTTOMRIGHT", contentRegion, "BOTTOMRIGHT", 0, 0)

    local contentHeaderHost = CreateFrame("Frame", nil, contentPanel)
    contentHeaderHost:SetHeight(COLUMN_HEADER_HEIGHT)
    contentHeaderHost:SetPoint("TOPLEFT", contentPanel, "TOPLEFT", 8, -8)
    contentHeaderHost:SetPoint("TOPRIGHT", contentPanel, "TOPRIGHT", -28, -8)
    contentHeaderHost:Hide()
    self.contentHeaderHost = contentHeaderHost

    self.contentScroll, self.contentChild = widgets:CreateScrollFrame("BigBiSListContentScroll", contentPanel)
    self.contentScroll:SetPoint("TOPLEFT", contentPanel, "TOPLEFT", 8, -8)
    self.contentScroll:SetPoint("BOTTOMRIGHT", contentPanel, "BOTTOMRIGHT", -28, 8)
    self.contentScroll:HookScript("OnVerticalScroll", function()
        self:RunTimed("scroll", self.UpdateVirtualList, self)
    end)
    self.contentScroll:SetScript("OnSizeChanged", function(scroll, width, height)
        self:CountPerformance("sizeEvents")
        self.contentChild:SetWidth(width)
        local previousWidth = self.lastContentWidth
        local previousHeight = self.lastContentHeight
        self.lastContentWidth = width
        self.lastContentHeight = height
        if BigBiSList.isForever then self:UpdateContentScrollRange() end
        local widthChanged = not previousWidth or math.abs(width - previousWidth) > LAYOUT_WIDTH_EPSILON
        local heightChanged = height and previousHeight and math.abs(height - previousHeight) > LAYOUT_WIDTH_EPSILON
        if self.frame and self.frame:IsShown() and widthChanged then
            self:Invalidate("layout", "content-width")
            self:ScheduleLayoutRefresh("content-width")
        elseif self.frame and self.frame:IsShown() and heightChanged then
            -- Height-only changes affect only which pooled rows are visible.
            -- Realize the newly exposed viewport without touching data state.
            self:UpdateVirtualList()
        end
    end)

    checkpoint()
    self.contentListLayer = CreateFrame("Frame", nil, self.contentChild)
    self.contentListLayer:SetPoint("TOPLEFT", self.contentChild, "TOPLEFT", 0, 0)
    self.contentListLayer:SetPoint("TOPRIGHT", self.contentChild, "TOPRIGHT", 0, 0)
    self.contentListLayer:SetHeight(1)

    self.contentStaticLayer = CreateFrame("Frame", nil, self.contentChild)
    self.contentStaticLayer:SetPoint("TOPLEFT", self.contentChild, "TOPLEFT", 0, 0)
    self.contentStaticLayer:SetPoint("TOPRIGHT", self.contentChild, "TOPRIGHT", 0, 0)
    self.contentStaticLayer:SetHeight(1)
    self.contentStaticLayer:Hide()
    if not BigBiSList.isForever then self.gearFrame = self:CreateGearWorkspace(contentPanel) end
    self.slotContextFrame = widgets:CreatePanel(nil, contentRegion)
    self.slotContextFrame:SetHeight(34)
    self.slotContextFrame:Hide()
    if BigBiSList.isForever then
        local activityBar = CreateFrame("Frame", nil, contentRegion)
        activityBar:SetHeight(28)
        activityBar.back = widgets:CreateTextButton(activityBar, "All activities", 106, 28, function()
            self:SetLevelingActivity(nil)
        end)
        activityBar.back:SetPoint("LEFT")
        activityBar.title = widgets:CreateLabel(activityBar, "", "GameFontNormal")
        activityBar.title:SetPoint("LEFT", activityBar.back, "RIGHT", 12, 0)
        activityBar:Hide()
        self.levelingActivityBar = activityBar
    end

    self.emptyLabel = self.contentChild:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    self.emptyLabel:SetPoint("TOPLEFT", self.contentChild, "TOPLEFT", 8, -12)
    self.emptyLabel:SetPoint("RIGHT", self.contentChild, "RIGHT", -8, 0)
    self.emptyLabel:SetJustifyH("LEFT")
    self.emptyLabel:SetWordWrap(true)
    self.emptyLabel:SetTextColor(0.72, 0.72, 0.76, 1)
    self.emptyLabel:Hide()

    self.body = body
    self.contentRegion = contentRegion
    self.contentPanel = contentPanel
    self.filterDrawerOpen = false
    -- Deferred construction always prepares the selected controls and their
    -- geometry before painting. Lay out the new body once on that path.
    if not self.framePreparing then self:ApplyBodyLayout() end
    self:SetStickyHeaderMode(nil)
end

function UI:GetBodyGeometry(width, inspectorVisible, chipHeight, supportsFilters)
    local docked = inspectorVisible and width >= MIN_WIDTH - 24
    local exclusive = inspectorVisible and not docked
    return { docked = docked, exclusive = exclusive, detailsWidth = exclusive and width or DETAILS_WIDTH,
        listWidth = width - (docked and DETAILS_WIDTH + 8 or 0),
        top = (supportsFilters and TOOLBAR_HEIGHT + 4 or 0) + (chipHeight > 0 and chipHeight + 4 or 0) }
end

function UI:ApplyBodyLayout()
    local checkpoint = BigBiSList.ForeverGearRating and BigBiSList.ForeverGearRating:GetWorkCheckpoint() or function() end
    if not self.body or not self.contentRegion or not self.contentPanel then return end
    if self.settingsSelection then
        self.contentRegion:Hide()
        self.details:Hide()
        if self.comparisonFrame then self.comparisonFrame:Hide() end
        return
    end
    if self.ApplySlotComparisonLayout and self:ApplySlotComparisonLayout() then return end
    local supportsFilters = self:ViewSupportsFilters()
    local showInspector = self:IsInspectorVisible()
    -- A reduced catalog can load the base list without the Forever grade provider.
    local view = self:GetViewKey()
    local beside = BigBiSList.isForever and self.WornGuideGrade ~= nil and supportsFilters
        and (view=="bisList" or view=="gearGuide" and not self:IsLevelingActivityView())
    local strip = beside and self.body:GetWidth() < 1090
    local geometry = self:GetBodyGeometry(self.body:GetWidth() or DEFAULT_WIDTH - 24, showInspector, 0, supportsFilters)
    if strip and showInspector and view=="bisList" then
        geometry.docked, geometry.exclusive, geometry.detailsWidth = false, true, self.body:GetWidth()
    end
    self.inspectorDocked = geometry.docked
    self.inspectorExclusive = geometry.exclusive
    self.details:SetShown(showInspector)
    self.details:SetWidth(geometry.detailsWidth)
    self.details:SetFrameLevel((self.body:GetFrameLevel() or 0) + 4)
    self.details:EnableMouse(true)
    local back = geometry.exclusive or beside or BigBiSList.isForever and self:GetViewKey() == "enhancements"
    self.detailsBackButton:SetShown(back)
    self.contentRegion:SetShown(not geometry.exclusive)
    local signature = tostring(back) .. ":" .. tostring(geometry.docked) .. ":" .. tostring(geometry.exclusive) .. ":" .. tostring(showInspector) .. ":" .. tostring(supportsFilters)
    signature = signature .. "/" .. tostring(beside)
    if self.bodyLayoutSignature ~= signature then
        self.bodyLayoutSignature = signature
        self.detailsHeader:ClearAllPoints()
        self.detailsHeader:SetPoint("TOPLEFT", self.details, "TOPLEFT", 0, back and -36 or 0)
        self.detailsHeader:SetPoint("TOPRIGHT", self.details, "TOPRIGHT", 0, back and -36 or 0)
        self.contentRegion:ClearAllPoints()
        self.contentRegion:SetPoint("TOPLEFT", self.body, "TOPLEFT", 0, 0)
        self.contentRegion:SetPoint("BOTTOMLEFT", self.body, "BOTTOMLEFT", 0, 0)
        local aside = geometry.docked and not beside
        self.contentRegion:SetPoint("RIGHT", aside and self.details or self.body, aside and "LEFT" or "RIGHT", aside and -8 or 0, 0)
    end
    self.listToolbar:SetShown(supportsFilters)
    if self.filterDrawer then self.filterDrawer:SetShown(supportsFilters and self.filterDrawerOpen == true) end
    checkpoint()
    self:RefreshFilterDrawer()
    checkpoint()
    local activeHeight = supportsFilters and self:RefreshFixedActiveFilterBar() or 0
    if self.fixedActiveFilterBar then
        self.fixedActiveFilterBar:SetShown(activeHeight > 0)
        self.fixedActiveFilterBar:ClearAllPoints()
        self.fixedActiveFilterBar:SetPoint("TOPLEFT", self.listToolbar, "BOTTOMLEFT", 0, -2)
        self.fixedActiveFilterBar:SetPoint("TOPRIGHT", self.listToolbar, "BOTTOMRIGHT", 0, -2)
    end
    local top = supportsFilters and (activeHeight > 0 and self.fixedActiveFilterBar or self.listToolbar) or self.contentRegion
    if self:RefreshSlotContext() then
        self.slotContextFrame:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -4)
        self.slotContextFrame:SetPoint("TOPRIGHT", top, "BOTTOMRIGHT", 0, -4)
        top = self.slotContextFrame
    end
    if self.levelingActivityBar then
        local bar = self.levelingActivityBar
        local activity = self:IsLevelingActivityView() and self.levelingActivity or nil
        bar:SetShown(activity ~= nil)
        if activity then
            bar:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -4)
            bar:SetPoint("TOPRIGHT", top, "BOTTOMRIGHT", 0, -4)
            BigBiSList.Widgets:SetCellText(bar.title, activity, 1, 15, self.contentRegion:GetWidth() - bar.back:GetWidth() - 16)
            top = bar
        end
    end
    local inset = 0
    local drawer = supportsFilters and self.filterDrawerOpen and self.filterDrawer
    if beside and not showInspector and not drawer then
        local gear = self:LayoutCompactGear(top,strip)
        if strip then top = gear else inset = DETAILS_WIDTH + 8 end
    elseif self.compactGear then self.compactGear:Hide() end
    if BigBiSList.isForever then
        self:LayoutDestinations(beside and not strip and not showInspector and not drawer and self.compactGear)
    end
    if beside and geometry.docked then inset = geometry.detailsWidth + 8 end
    if BigBiSList.isForever and drawer and not showInspector then
        drawer:ClearAllPoints()
        drawer:SetPoint("TOPRIGHT",top,"BOTTOMRIGHT",0,-4)
        drawer:SetHeight(math.max(80,(top:GetBottom() or 0)-(self.body:GetBottom() or 0)-4))
        inset = drawer:GetWidth()+8
    end
    self.details:ClearAllPoints()
    self.details:SetPoint("BOTTOMRIGHT", self.body, "BOTTOMRIGHT", 0, 0)
    if beside and geometry.docked then
        self.details:SetPoint("TOPRIGHT", top, "BOTTOMRIGHT", 0, -4)
    else
        self.details:SetPoint("TOPRIGHT", self.body, "TOPRIGHT", 0, 0)
    end
    local reference = beside and showInspector and self:CompactReference()
    if self.detailsReference then
        self.detailsReference:SetShown(not not reference)
        self.detailsReference:SetText(reference and ("Selected "..self:WornSlotLabel(reference)) or "")
    end
    if self.contentTopAnchor ~= top or self.contentInset ~= inset then
        self.contentTopAnchor, self.contentInset = top, inset
        self.contentPanel:ClearAllPoints()
        self.contentPanel:SetPoint("TOPLEFT", top, supportsFilters and "BOTTOMLEFT" or "TOPLEFT", 0, supportsFilters and -4 or 0)
        self.contentPanel:SetPoint("BOTTOMRIGHT", self.contentRegion, "BOTTOMRIGHT", -inset, 0)
    end
    local showGear = self:GetViewKey() == "myGear"
    local backLabel = BigBiSList.isForever and ("Back to " .. self:GetWorkspaceLabel()) or (showGear and TAB_DISPLAY_LABELS.Equipped or "Back to list")
    self.detailsBackButton.label:SetText(backLabel)
    self.detailsBackButton:SetWidth(math.min(240, self.detailsBackButton.label:GetStringWidth() + 24))
    if showGear and not self.gearFrame then self.gearFrame = self:CreateGearWorkspace(self.contentPanel) end
    local gearWasShown = self.gearFrame and self.gearFrame:IsShown()
    if self.gearFrame then self.gearFrame:SetShown(showGear and not geometry.exclusive) end
    self.contentScroll:SetShown(not showGear)
    if showGear then
        self.contentChild:SetHeight(math.max(1, self.contentScroll:GetHeight()))
        if not gearWasShown and self.gearFrame:IsShown() and not self.refreshInProgress and not self.gearFrame.renderedRows then
            self:Invalidate("presentation", "gear-show")
            self:ScheduleRefresh(nil, "gear-show")
        end
        if not self.refreshInProgress and self:LayoutGearWorkspace() then self:RefreshGearSelection() end
    end
    checkpoint()
    self:LayoutSlotPicker()
    self.inspectorToggleButton:SetSelected(showInspector)
end

function UI:GetBankStatusText()
    if BigBiSList.isForever then
        local bank = BigBiSList:GetCharacterDB().bankCache
        if bank and bank.scanned then return "Comparisons include your last bank visit" .. (bank.updatedAt and bank.updatedAt ~= "" and (" · " .. bank.updatedAt) or "") end
        return "Equipped gear and bags included · Visit your bank to include stored gear"
    end
    local owned = self.currentOwned
    if not owned or not owned.bankScanned then return "Bank not checked · Open your bank to include stored gear" end
    return "Bank cache · " .. ((owned.bankUpdatedAt and owned.bankUpdatedAt ~= "") and owned.bankUpdatedAt or "Scanned")
end

function UI:NewUpdateProgress(unit, total, stage)
    return { unit = unit, total = total, stage = stage, completed = 0, startedAt = GetTime and GetTime() or 0 }
end

function UI:AdvanceUpdateProgress(progress)
    progress.completed = progress.completed + 1
    if progress.estimateFrom then progress.completedAt = GetTime() end
end

function UI:TrackViewUpdate(request, filters)
    self.statusRequest, self.statusFilters, self.statusView = request, filters, self:GetViewKey()
    self:UpdateStatusBar()
end

function UI:GetUpdateProgress()
    local scan = self.ownershipCheck
    if scan and not scan.finished and (self.ownershipUpdating or not self.currentOwned) then
        return scan.updateProgress
    end
    if self.settingsSelection or self.slotComparison then return end
    local request = self.statusRequest
    if request then
        local matches = not request.matches and self.currentFilterPayload == self.statusFilters
            or request.matches and request.matches()
        if matches and self:GetViewKey() == self.statusView then
            local repairing = not request.error and next(request.dirtySlots or {})
            if request.awaitingPaint then return request.updateProgress, "Finishing display" end
            if request.job and not request.job.finished or request.previewThread or repairing then
                return request.updateProgress, repairing and request.updateProgress.completed == request.updateProgress.total
                    and "Rechecking slots" or nil
            end
            if request.itemChanged and request.state == "waiting" then
                return request.updateProgress, "Waiting for item data"
            end
        end
        self.statusRequest, self.statusFilters, self.statusView = nil, nil, nil
    end
    local page = self.guideStage
    if page and page.updateProgress and page.intent == (self.guideRequestSerial or 0) then
        page.updateProgress.completed = page.index - 1
        return page.updateProgress
    end
end

local function updatingDuration(seconds)
    seconds = math.max(0, math.floor(seconds))
    if seconds < 60 then return ("%ds"):format(seconds) end
    return ("%dm %02ds"):format(math.floor(seconds / 60), seconds % 60)
end

local function updatingText(progress, tail)
    local now = GetTime and GetTime() or progress.startedAt
    local done, total = progress.completed, progress.total
    local title = progress.title or "Updating"
    local unit = total == 1 and progress.unit == "slots" and "slot" or progress.unit
    local text = total and total > 0 and ("%s · %d/%d %s"):format(title, done, total, unit)
        or (title .. (progress.stage and (" · " .. progress.stage) or ""))
    if progress.itemTotal and progress.itemTotal > 0 then
        text = text .. (" · %s %d/%d"):format(progress.itemSlot, progress.itemsDone, progress.itemTotal)
    end
    text = text .. " · " .. updatingDuration(now - progress.startedAt) .. " elapsed"
    if progress.completedAt and done >= 2 and total and done < total then
        local sample = progress.completedAt - progress.estimateFrom
        local remaining = sample * (total - done) / done - math.max(0, now - progress.completedAt)
        if sample >= 1 and remaining > 0 then text = text .. " · ~" .. updatingDuration(math.ceil(remaining)) .. " left" end
    end
    if tail then text = text .. " · " .. tail end
    return text
end

local function tickStatusBar(frame, elapsed)
    frame.statusElapsed = frame.statusElapsed + elapsed
    if frame.statusElapsed < 0.25 then return end
    frame.statusElapsed = 0
    UI:RunTimed("status text", UI.UpdateStatusBar, UI)
end

function UI:UpdateStatusBar()
    local label, bar = self.statusText, self.statusBar
    if not label then return end
    local message = self.transientStatusMessage or (self.gearWorkError and "Gear could not be refreshed.")
    local progress, tail
    if not message and BigBiSList.isForever then progress, tail = self:GetUpdateProgress() end
    local text = message or self.keyboardCaption or (progress and updatingText(progress, tail)) or self:GetBankStatusText()
    local top=self.topThreeButton
    if not message and not self.keyboardCaption and top and top.pauseReason and top:IsVisible() then
        text=top.pauseReason.." · "..text
    end
    if label:GetText() ~= text then label:SetText(text) end
    if not bar then return end
    local rating = BigBiSList.ForeverGearRating
    local tick = progress and rating and rating.workScheduled and GetTime and bar:IsVisible() and tickStatusBar or nil
    if bar:GetScript("OnUpdate") ~= tick then
        bar.statusElapsed = 0
        bar:SetScript("OnUpdate", tick)
    end
end

function UI:CreateStatusBar(frame)
    local widgets = BigBiSList.Widgets
    local status = widgets:CreatePanel(nil, frame, { 0.060, 0.060, 0.068, 0.95 }, { 0.18, 0.18, 0.20, 1 })
    status:SetHeight(26)
    status:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 1, 1)
    status:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
    self.statusBar = status

    self.statusText = status:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    self.statusText:SetPoint("LEFT", status, "LEFT", 10, 0)
    self.statusText:SetPoint("RIGHT", status, "RIGHT", -34, 0)
    self.statusText:SetJustifyH("LEFT")
    self.statusText:SetTextColor(unpack(widgets.Theme.status))

    self.undoButton = widgets:CreateTextButton(status, "Undo", 60, 24, function() self:UndoLastAction() end)
    self.undoButton:SetPoint("RIGHT", status, "RIGHT", -32, 0)
    self.undoButton:Hide()
    if BigBiSList.isForever then
        self.statusText:SetWordWrap(false)
        self.updateGuideButton = widgets:CreateTextButton(status, "Update list", 96, 24, function()
            local model = self.pendingGuideModel
            if model then self:QueueGuidePage(model, true) end
        end)
        self.updateGuideButton:SetPoint("RIGHT", self.undoButton, "LEFT", -4, 0)
        self.retryGearWorkButton = widgets:CreateTextButton(status, "Retry", 60, 24, function()
            self:RetryGuideOpen()
        end)
        local function fitStatusText()
            self.statusText:ClearAllPoints()
            self.statusText:SetPoint("LEFT", status, "LEFT", 10, 0)
            local button = self.updateGuideButton:IsShown() and self.updateGuideButton or self.undoButton
            self.retryGearWorkButton:ClearAllPoints()
            self.retryGearWorkButton:SetPoint("RIGHT", button, "LEFT", -4, 0)
            if self.retryGearWorkButton:IsShown() then button = self.retryGearWorkButton end
            self.statusText:SetPoint("RIGHT", button, "LEFT", -8, 0)
        end
        self.updateGuideButton:HookScript("OnShow", fitStatusText)
        self.updateGuideButton:HookScript("OnHide", fitStatusText)
        self.retryGearWorkButton:HookScript("OnShow", fitStatusText)
        self.retryGearWorkButton:HookScript("OnHide", fitStatusText)
        self.updateGuideButton:Hide()
        self.retryGearWorkButton:Hide()
    end
    self.statusText:SetPoint("RIGHT", status, "RIGHT", -104, 0)

    local resize = CreateFrame("Button", nil, status)
    resize:SetSize(16, 16)
    resize:SetPoint("RIGHT", status, "RIGHT", -7, 0)
    resize:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    resize:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    resize:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    BigBiSList.Widgets:BindTooltip(resize, function()
        return accountDB().profile.window.locked and "Unlock the window in Settings to resize." or "Drag to resize."
    end)
    local resizing
    resize:SetScript("OnMouseDown", function(_, buttonName)
        if buttonName == "LeftButton" and not accountDB().profile.window.locked then
            self:ApplyResizeBounds()
            resizing = true
            frame:StartSizing("BOTTOMRIGHT")
        end
    end)
    resize:SetScript("OnMouseUp", function()
        if not resizing then return end
        resizing = false
        frame:StopMovingOrSizing()
        self:SaveWindow()
        self.bodyLayoutSignature = nil
        self:Invalidate("layout", "resize-finished")
        self:ScheduleLayoutRefresh("resize-finished")
    end)
end

function UI:CreateMainFrame(hidden, deferred)
    BigBiSList:EnsureDatabase()
    self:ValidateSelection()

    local widgets = BigBiSList.Widgets
    local frame = widgets:CreatePanel("BigBiSListMainFrame", UIParent, { 0.035, 0.035, 0.042, 0.98 }, { 0.20, 0.20, 0.22, 1 }, "PortraitFrameTemplate")
    if frame.SetPortraitToAsset then frame:SetPortraitToAsset("Interface\\AddOns\\BigBiSList\\assets\\icon.tga") end
    frame:SetFrameStrata("DIALOG")
    frame:SetToplevel(true)
    frame:SetMovable(true)
    frame:SetResizable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)

    ensureSpecialFrame("BigBiSListMainFrame")

    self.frame = frame
    if hidden then frame:Hide() end
    self:ApplyResizeBounds()
    self:RestoreWindow()
    local steps = {"CreateHeader", "CreateContextBar", "CreatePhaseBar", "CreateTabBar", "CreateBody", "CreateStatusBar"}
    local step = 1
    local function construct(checkpoint)
        while steps[step] do
            self[steps[step]](self, frame)
            step = step + 1
            checkpoint()
        end
        self:Invalidate({"layout", "controls", "details"}, "frame-create")
    end
    if deferred and BigBiSList.ForeverGearRating then
        local loading = widgets:CreateLabel(frame, "Loading", "GameFontNormal")
        loading:SetPoint("CENTER", frame, "CENTER")
        self.frameConstruction = {frame = frame, loading = loading, build = construct}
        self:StartFrameConstruction()
    else construct(function() end) end

    frame:HookScript("OnHide", function()
        if self.ScheduleEnhancementExpiry then self:ScheduleEnhancementExpiry() end
        self:SavePreparedViewport()
        self.workspaceRequested = nil
        if self.workspacePlan then
            self.workspaceSettled = true
            if self.workspacePreparation then self.workspacePreparation:Cancel("window closed") end
        end
        if self.openingGuide then self.viewportStarted, self.firstRowsStarted = nil, nil end
        self:ClearGuideOpen()
        self.refreshDebounceSerial = (self.refreshDebounceSerial or 0) + 1
        self:UpdateStatusBar()
        -- The base page may be complete while its search is still running.
        -- A hidden search cancels itself, so request it again on reopen.
        local search = BigBiSList.isForever and self.currentWorkspaceTarget and self.currentWorkspaceTarget.search
        self.resumeGuideRefresh = search and search.job ~= nil or self.pendingGuideModel or self.guideStage or self.renderModel
            and (self.renderModel.targetQuery and not self.renderModel.targetQuery.done
                or self.renderModel.endgame and not self.renderModel.complete)
        self:SaveWindow()
        self:SetSlotPickerOpen(false)
        if not BigBiSList.isForever or not (self.renderModel and self.renderModel.packed) then self:ReleaseRenderFrames() end
        if BigBiSList.Widgets.CloseDropdownMenus then
            BigBiSList.Widgets:CloseDropdownMenus()
        end
    end)
    frame:HookScript("OnShow", function()
        self:ApplyResizeBounds()
        self:UpdateStatusBar()
    end)

    return frame
end

function UI:StartFrameConstruction()
    local request = self.frameConstruction
    if not request or self.framePreparation then return end
    self:ClearGearWorkFailure()
    self.framePreparing = true
    request.loading:SetText("Loading")
    local rating = BigBiSList.ForeverGearRating
    self.framePreparation = rating:QueueWork(0, request.build,
        function() return self.frameConstruction == request end, function()
            self.framePreparing = nil
            request.loading:Hide()
            if request.frame:IsShown() then
                self.finishingFrame = true
                local ok, failure = pcall(self.Open, self)
                self.finishingFrame = nil
                if not ok then error(failure, 0) end
            end
            self.frameConstruction = nil
            self:ScheduleRefresh(nil, "window prepared")
        end, false, function(job)
            if self.framePreparation ~= job then return end
            self.framePreparation, self.framePreparing = nil, nil
            if job.state == "failed" and self.frameConstruction == request then
                request.loading:SetText("Unavailable")
                request.loading:Show()
                self:ReportGearWorkFailure(job.error)
            end
        end)
    self.framePreparation.restoringView = rating:HasSavedViews()
    self.framePreparation.viewportBuild = true
end

function UI:PrepareRememberedWorkspace()
    if self.workspacePlan then return true end
    self.workspaceRequested = true
    self.workspaceStartedAt = self.workspaceStartedAt or GetTime()
    self:ValidateSelection()
    -- A remembered tab is a navigation preference. Its request is created
    -- by the visible tab after the player opens the window.
    self.workspacePlan = {}
    local bundle, selection = BigBiSListData.guide_index, self:GetSelection()
    if self:IsLevelingMode() and normalizeTabName(selection.tab) == "Gear Guide"
        and not (bundle and bundle.classes and bundle.classes[selection.class]) then
        -- Without a usable packaged page, resolve only the active class's
        -- Leveling fallback routes so the first click has a destination.
        self.workspacePlan[1] = {"Gear Guide", "leveling"}
    end
    self:ScheduleWorkspacePreparation()
    return true
end

function UI:ScheduleWorkspacePreparation()
    if not self.workspacePlan or self.workspacePreparation or self.workspaceSettled then return end
    local service = BigBiSList.ForeverGearRating
    local preparing
    self.workspacePreparation = service:QueueWork(2, function(checkpoint)
        self.currentAccess = self.currentAccess or self:BuildAccessState()
        local owned = self:GetOwnedSnapshot()
        -- Hidden personal views can restart on the equipment ownership publication.
        if not self:IsWindowRequested() and next(owned.unreadableEquipmentSlots or {}) then return end
        if not self:CanPublishOwned(owned) then return end
        if self.questLogSignature == nil and self.QuestStateChanged then self:QuestStateChanged() end
        -- Resolve exact owned facts before a saved page starts validating the same snapshot.
        service:ResolveOwnedInventory(owned)
        -- An immediate open can race the first inventory scan. Start just
        -- the requested list while the frame is being built.
        if not next(self.workspacePlan) and self:IsWindowRequested() and service:HasSavedViews() then
            local view = self:GetViewKey()
            if view == "bisList" or view == "gearGuide" then
                local tab = view == "bisList" and "By Slot" or "Gear Guide"
                local target = self:GetWorkspaceTarget(tab, self:IsLevelingMode() and "leveling" or "endgame")
                if not target.request then self:PrepareWorkspaceTarget(target) end
            end
        end
        local settled = true
        for _, location in ipairs(self.workspacePlan) do
            checkpoint()
            local target = self:GetWorkspaceTarget(location[1], location[2])
            local request = target.request
            if request and request.job and not request.job.finished then settled = false; break end
            if not request or request.state == "cancelled" or request.repairing and not request.done then
                settled = false
                preparing = target
                self:PrepareWorkspaceTarget(target)
                preparing = nil
                break
            end
            if request.state == "waiting" then settled = false end
        end
        if settled then
            self.workspaceSettled = true
            if not self:IsWindowRequested() then self.workspaceRequested = nil end
        end
        -- The shared owned-item producer also restores first-draw advice
        -- for external hosts. It yields to foreground work and combat.
        local highlights = BigBiSList.AcquisitionHighlights
        if highlights and highlights.WarmOwnedAdvice then highlights:WarmOwnedAdvice(owned) end
    end, function() return self.workspacePlan ~= nil end, nil, false, function(job)
        self.workspacePreparation = nil
        if job.state == "failed" then
            if preparing and not (preparing.request and preparing.request.job) then
                preparing.request = {state = "failed", error = job.error}
            end
            self:ReportGearWorkFailure(job.error)
        end
    end)
    self.workspacePreparation.workspaceBackground = true
    service:TagWork(self.workspacePreparation, "workspace warmup", "login or qualified input changed", "remembered views")
end

function UI:PrepareWorkspaceTarget(target)
    local tab, selection, filters = target.tab, target.selection, target.filters
    if tab == "Gear Guide" then
        self:RenderLevelingTab(target)
    elseif tab == "Equipped" then
        self:RequestGearAdvice(selection, target.phase, target.level, target.owned, 2, target)
    elseif tab == "Wishlist" then
        self:RequestWishlist(target)
    else
        self:RenderEndgamePage(tab == "Upgrades" and "planner" or "phase", selection, filters, target)
    end
    if not target.request then
        target.request = {state = "ready"}
        local service = BigBiSList.ForeverGearRating
        service:TagWork(service:QueueWork(2, function() self:ScheduleWorkspacePreparation() end, target.current),
            "workspace warmup", "next view", target.tab)
    end
end

function UI:ClearGuideOpen()
    self.openingGuide, self.firstGuideControls = nil, nil
    if self.guideOpenNotice then self.guideOpenNotice:Hide() end
end

function UI:FinishGuideOpen()
    self:ClearGuideOpen()
    self.frame:Show()
    if self.viewportStarted then
        local stats = self:GetPerformanceStats()
        stats.firstViewportMs = debugprofilestop() - self.viewportStarted
        stats.firstRowsMs = stats.firstViewportMs
        self.viewportStarted, self.firstRowsStarted = nil, nil
    end
end

function UI:ShowGuideOpenNotice(message, retry)
    if self:GetViewKey() ~= "gearGuide" then return end
    if not self.contentPanel then
        if self.frameConstruction then self.frameConstruction.loading:SetText(message) end
        return
    end
    local notice = self.guideOpenNotice
    if not notice then
        local widgets = BigBiSList.Widgets
        notice = widgets:CreatePanel(nil, self.contentPanel, {0.05, 0.05, 0.06, 1})
        notice:SetAllPoints(self.contentPanel)
        notice:SetFrameLevel(self.contentPanel:GetFrameLevel() + 20)
        notice:EnableMouse(true)
        notice.label = notice:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        notice.label:SetPoint("TOPLEFT", 16, -18)
        notice.label:SetPoint("RIGHT", -16, 0)
        notice.label:SetJustifyH("LEFT")
        notice.retry = widgets:CreateTextButton(notice, "Retry Gear Guide", 152, 28, function()
            if not self.openingGuide then return end
            self:RetryGuideOpen()
        end)
        notice.retry:SetPoint("TOPLEFT", notice.label, "BOTTOMLEFT", 0, -12)
        self.guideOpenNotice = notice
    end
    notice.label:SetText(message)
    notice.retry:SetShown(retry == true)
    notice:Show()
    self.frame:Show()
end

function UI:ClearGearWorkFailure()
    self.gearWorkError = nil
    if self.retryGearWorkButton then self.retryGearWorkButton:Hide() end
    if self.frameConstruction and self.frameConstruction.retry then self.frameConstruction.retry:Hide() end
    if self.guideOpenNotice and self.guideOpenNotice.retry then self.guideOpenNotice.retry:Hide() end
    self:UpdateStatusBar()
end

function UI:ReportGearWorkFailure(message, openingMessage)
    self.gearWorkError = message
    if self.frameConstruction then
        local construction = self.frameConstruction
        if not construction.retry then
            construction.retry = BigBiSList.Widgets:CreateTextButton(construction.frame, "Retry", 76, 26, function()
                self:RetryGuideOpen()
            end)
            construction.retry:SetPoint("TOP", construction.loading, "BOTTOM", 0, -8)
        end
        construction.retry:Show()
        return
    end
    self:UpdateStatusBar()
    if self.openingGuide then
        if self.hasRenderedContent then self:FinishGuideOpen()
        else
            self:ShowGuideOpenNotice(openingMessage or "Gear could not be refreshed. Try again.", true)
            return
        end
    end
    if self.retryGearWorkButton then self.retryGearWorkButton:Show() end
end

function UI:RetryGuideOpen()
    if not self.gearWorkError then return end
    self:ClearGearWorkFailure()
    if self.frameConstruction then self:StartFrameConstruction(); return end
    self.gearPreparation = nil
    for _, target in pairs(self.workspaceTargets or {}) do
        if target.request and target.request.state == "failed" then target.stale = true end
        if target.search and target.search.error then target.search = nil end
    end
    if self.ownershipError then self:QueueOwnershipCheck("retry guide") end
    if self.facetPreparation and self.facetPreparation.state == "failed" then self.facetPreparation = nil end
    local details = self.detailsExplanationRequest
    if details and details.job and details.job.state == "failed" then
        self.detailsExplanationRequest, self.detailsRenderSignature = nil, nil
    end
    local gear = self.gearFrame and self.gearFrame.summary and self.gearFrame.summary.gearData
    if gear and gear.nextStepRequest and gear.nextStepRequest.state == "failed" then
        gear.nextStepRequest, gear.preparations["next-step"] = nil, nil
    end
    self:Invalidate("query", "retry guide")
    self:ResetGuidePublication()
    if self.openingGuide then self:ShowGuideOpenNotice("Preparing Gear Guide…") end
    self:ScheduleRefresh(nil, "retry guide")
end

function UI:GuideOpenFailed(message)
    self:ResetGuidePublication()
    self:ReportGearWorkFailure(message, "Couldn't open Gear Guide.")
    if geterrorhandler then geterrorhandler()(message) end
end

local function openWindow(self)
    self.workspaceRequested = true
    local rating = BigBiSList.ForeverGearRating
    if rating then rating:ResumeWork() end
    if rating and self.workspacePreparation and not self.hasRenderedContent and rating:HasSavedViews() then
        self.workspacePreparation.priority = 0
        local view = self:GetViewKey()
        if view == "bisList" or view == "gearGuide" then
            self.workspacePreparation.restoringView = true
            self.workspacePreparation.viewportBuild = true
        end
    end
    if self.frameConstruction and not self.framePreparing then self:StartFrameConstruction() end
    local guide = self.HasIndexedGear and self:HasIndexedGear() and self:GetViewKey() == "gearGuide"
    if BigBiSList.isForever and self.gearWorkError and self.frame then self:RetryGuideOpen() end
    if self.openingGuide and not self.framePreparing and not self.finishingFrame then
        if guide then return end
        self:ClearGuideOpen()
    end
    local start = debugprofilestop and debugprofilestop()
    local prepared = self.preparedLoginPage
    self.preparedLoginPage = nil
    local warm = not prepared and self.hasRenderedContent and self.frame and not self.frame:IsShown()
    if start and not self.hasRenderedContent then self.firstRowsStarted, self.viewportStarted, self.attemptedFirstGuidePaint = start, start, nil end
    if start and BigBiSList.ForeverGearRating and self:GetViewKey() == "myGear"
        and (not self.frame or not self.frame:IsShown()) then
        self.gearTransition = {started = start}
    end
    if not self.frame then self:CreateMainFrame(true, BigBiSList.isForever) else self:ApplyResizeBounds() end
    if self.framePreparing then
        if guide then self.openingGuide = self.openingGuide or {} end
        self.frame:Show()
        return
    end
    self:PromoteWorkspaceRequest(self.currentWorkspaceTarget and self.currentWorkspaceTarget.request)
    if self.currentViewQueryContext and self.currentViewQueryContext ~= self:GetProgressionCacheKey() then
        self:Invalidate("query", "progression-changed")
    end
    local dirty = self.dirtyDomains or {}
    local dataDirty = dirty.ownership or dirty.access or dirty.query or dirty.availability or dirty.details or dirty.controls or dirty.presentation
    local waitingForGear = guide and self.ownershipCheck and self.ownershipCheckReason ~= "PLAYER_ENTERING_WORLD"
    local activeRequest = self.currentWorkspaceTarget and self.currentWorkspaceTarget.request
    local needsRefresh = not self.hasRenderedContent or dataDirty or self.resumeGuideRefresh
        or activeRequest and (activeRequest.job ~= nil or activeRequest.state == "cancelled")
    if warm and needsRefresh and self:IsPreparedBisList() then self:ResetGuidePublication() end
    if guide and (not self.hasRenderedContent or not self.frame:IsShown()) and (needsRefresh or waitingForGear) then
        local request = self.openingGuide or {}
        request.useCached = not needsRefresh
        self.openingGuide = request
        self.viewportStarted = self.viewportStarted or start
        if self.hasRenderedContent then self.frame:Show()
        else self:ShowGuideOpenNotice("Loading") end
    else self.frame:Show() end
    if needsRefresh then
        self.resumeGuideRefresh = nil
        self:ScheduleRefresh(nil, "open")
    elseif self.openingGuide then
        -- The ownership check will either confirm this page or schedule a replacement.
    elseif prepared then
        if self:GetViewKey() == "myGear" then self:RefreshGearPreview() end
        if start then
            local stats = self:GetPerformanceStats()
            stats.firstViewportMs = debugprofilestop() - start
            stats.firstRowsMs = stats.firstViewportMs
        end
    else
        if not (self.guideDisplay and self.renderModel and self.renderModel.packed) then self:RefreshControls() end
        if dirty.layout then
            self:RefreshLayout("open")
        elseif self:GetViewKey() == "myGear" then
            self:RenderGearTab()
        else
            self:UpdateVirtualList(true)
        end
    end
    if start then
        local elapsed = debugprofilestop() - start
        if self.hasRenderedContent and not dataDirty then self:GetPerformanceStats().firstViewportMs = elapsed end
        if warm and not dataDirty then self:GetPerformanceStats().warmOpenMs = elapsed end
    end
end

function UI:Open()
    local rating = BigBiSList.ForeverGearRating
    if rating then rating:NotePlayerInput() end
    return self:RunTimed("open", openWindow, self)
end

function UI:Close()
    local rating = BigBiSList.ForeverGearRating
    if rating then rating:NotePlayerInput() end
    if self.frame then
        self.workspaceRequested = nil
        if self.openingGuide and not self.frame:IsShown() then
            self:ClearGuideOpen()
            self:ResetGuidePublication()
            self.viewportStarted, self.firstRowsStarted = nil, nil
        end
        self:SaveWindow()
        self.frame:Hide()
    end
end

function BigBiSList:OpenMainFrame()
    self.UI:Open()
end

function BigBiSList:CloseMainFrame()
    self.UI:Close()
end

function BigBiSList:ToggleMainFrame()
    if self.UI.frame and self.UI.frame:IsShown() then
        self:CloseMainFrame()
    else
        self:OpenMainFrame()
    end
end

function BigBiSList:RefreshUI(domains, reason)
    if self.UI then
        self.UI:Invalidate(domains or "query", reason or "external")
    end
    if self.UI and self.UI:IsPreparationRequested() then
        self.UI:ScheduleRefresh(nil, reason or "external")
    end
end

local function ownershipKey(rating, owned)
    if owned.uiOwnershipKey then return owned.uiOwnershipKey end
    local tokens = {rating:GetGearSnapshotKey(owned), tostring(owned.bankScanned), tostring(owned.inventoryIncomplete),
        tostring(owned.equippedOnly), owned.bankRecordsKey or ""}
    local items = {}
    for id, value in pairs(owned) do
        if type(id) == "number" then items[#items + 1] = id .. "/" .. tostring(value) end
    end
    table.sort(items)
    tokens[#tokens + 1] = table.concat(items, "/")
    owned.uiOwnershipKey = table.concat(tokens, "\031")
    return owned.uiOwnershipKey
end

-- Verify only the affected physical locations. Event counts are not facts.
function UI:OwnedLocationsMatch(owned, all)
    if not owned or not owned.locationKeys then return true end
    if owned.bankRecordsKey ~= bankRecordsKey(BigBiSList:GetCharacterDB().bankCache) then return false end
    local dirty = self.ownershipDirty or {}
    if owned.temporaryWeaponSignature and (all or dirty.temporaryWeapons or dirty.equipment) then
        local _, signature = BigBiSList.ForeverGearRating:ReadTemporaryWeaponEnchants(owned.equippedSlots)
        if signature ~= owned.temporaryWeaponSignature then return false end
    end
    if (all or dirty.equipment or dirty.bags) and owned.rangedContainerSignature then
        local _, signature = BigBiSList.ForeverGearRating:ReadRangedContainers(owned.equippedSlots.Ranged)
        if signature ~= owned.rangedContainerSignature then return false end
    end
    if all or dirty.equipment then
        for _, definition in ipairs(BigBiSList:GetEquipmentSlotDefinitions()) do
            local slot = getInventorySlotInfo(definition)
            if all or dirty.equipment == true or dirty.equipment[slot] then
                local readable, id
                if GetInventoryItemID and slot then
                    local ok, value = pcall(GetInventoryItemID, "player", slot)
                    readable = ok and BigBiSList.IsReadableValue(value)
                    if readable and type(value) == "number" and value > 0 then id = value end
                end
                local link = (id or not readable) and slot and getInventoryItemLinkSafe(slot) or nil
                if not readable and link then id = tonumber(link:match("item:(%d+)")) end
                local location = "equipment:" .. (slot or definition.key)
                local prior = owned.equippedSlots and owned.equippedSlots[definition.key]
                if prior and prior.guid and ownedItemGUID(nil, slot) ~= prior.guid then return false end
                if owned.locationKeys[location] ~= tostring(id or "") .. "/" .. tostring(link or "")
                    or owned.locationReadability and owned.locationReadability[location] ~= not not (readable or id) then return false end
            end
        end
    end
    if all or dirty.bags then
        for bag = 0, self:GetLastCarriedBagID() do
            local count, readable = getContainerNumSlotsSafe(bag)
            if owned.locationKeys["bag:" .. bag] ~= count or owned.locationReadability
                and owned.locationReadability["bag:" .. bag] ~= not not readable then return false end
            if all or dirty.bags == true or dirty.bags[bag] then
                local contents = owned.carriedSlots and owned.carriedSlots[bag]
                local readSlot = containerSlotReader(bag, contents)
                local function matches(slot)
                    local prior = contents and contents[slot]
                    local id, slotReadable, link, linkReadable, linkId, quantity = readSlot(slot)
                    if prior and prior.quantity ~= quantity then return false end
                    if prior and (prior.guid or dirty.visibleRecovery and prior.item_link)
                        and ownedItemGUID(bag, slot) ~= prior.guid then return false end
                    linkId = linkId or link and tonumber(link:match("item:(%d+)"))
                    id = id or linkId
                    local complete = id and linkId == id or not id and slotReadable and linkReadable
                    local location = bag .. ":" .. slot
                    if owned.locationReadability and owned.locationReadability[location] ~= not not complete then return false end
                    if contents then return (prior and prior.item_id) == id and (prior and prior.item_link) == link end
                    return owned.locationKeys[location] == tostring(id or "") .. "/" .. tostring(link or "")
                end
                local slots = not all and dirty.bags ~= true and dirty.bags[bag]
                if type(slots) == "table" then
                    for slot in pairs(slots) do if not matches(slot) then return false end end
                else
                    for slot = 1, count do if not matches(slot) then return false end end
                end
            end
        end
    end
    return true
end

function UI:CanPublishOwned(owned)
    if not owned then return true end
    local service = BigBiSList.ForeverGearRating
    local job = service and service.work
    local frame = job and GetTime and GetTime()
    local revision, bank = self.ownershipCheckRevision, BigBiSList:GetCharacterDB().bankCache
    if owned == self.currentOwned then
        if frame and job.verifiedOwned == owned and job.verifiedFrame == frame
            and job.verifiedRevision == revision and job.verifiedBank == bank then return true end
        if self:OwnedLocationsMatch(owned, true) then
            if frame then
                job.verifiedOwned, job.verifiedFrame, job.verifiedRevision, job.verifiedBank = owned, frame, revision, bank
            end
            return true
        end
    end
    if owned ~= self.currentOwned then
        -- The new snapshot may already match every live location. A scan can
        -- then finish without invalidating this completed but obsolete query.
        self:Invalidate("query", "ownership snapshot replaced")
        self:ScheduleRefresh(nil, "ownership snapshot replaced")
    else
        self:QueueOwnershipCheck("publication")
    end
    self:UpdateStatusBar()
    return false
end

function UI:MarkOwnershipUpdating()
    if self.ownershipUpdating then return end
    self.ownershipUpdating = true
    local gear=self.compactGear
    if gear and gear:IsVisible() then
        gear.fallback.label:SetText("Checking gear")
        if gear.reference and gear.reference:IsShown() then gear.reference:SetText("Checking gear") end
        for _,button in pairs(gear.buttons) do
            button.gradeText,button.condition="Checking",nil
            button.grade:SetText("…")
            if GameTooltip and GameTooltip:IsShown() and GameTooltip:IsOwned(button) then
                BigBiSList.Widgets:ShowBoundTooltip(button)
            end
        end
    end
    if self.detailsReference and self.detailsReference:IsShown() then self.detailsReference:SetText("Checking gear") end
    if self.raidAdviceBlock and self.raidAdviceBlock:IsVisible() then
        self.detailsRenderSignature = nil
        self.raidAdviceBlock.body:SetText("Checking gear")
    end
    if self.browseFocus and self.browseFocus.group=="gear" then self.keyboardCaption="Checking gear" end
    self:UpdateStatusBar()
    for _, tile in pairs(self.gearFrame and self.gearFrame.slots or {}) do
        if tile.gearData and tile.gearData.item_id then
            BigBiSList.Widgets:SetCellText(tile.label, "Updating", 1, 12, tile.label:GetWidth())
        end
    end
    for _, row in ipairs(self.activeRenderFrames or {}) do
        if row.gearAdvice and row.subText then row.subText:SetText("Updating") end
        if row.cells and row.cells.personal then row.cells.personal:SetText("Updating") end
    end
    BigBiSList.Widgets:RefreshTooltipSection(GameTooltip)
    BigBiSList.Widgets:RefreshTooltipSection(ItemRefTooltip)
    if BigBiSList.ScheduleItemTooltipRefresh then BigBiSList:ScheduleItemTooltipRefresh() end
end

function UI:RestoreOwnershipAdvice()
    if self.raidAdviceBlock and self.raidAdviceBlock:IsVisible() then
        self:RefreshDetails(self.selectedItemId, self.selectedItemData, self.selectedItemMode)
    end
    if self.compactGear and self.compactGear:IsVisible() or self.detailsReference and self.detailsReference:IsVisible() then
        self.bodyLayoutSignature=nil
        self:Invalidate("controls","gear confirmed")
    end
    for _, tile in pairs(self.gearFrame and self.gearFrame.slots or {}) do
        local advice = tile.gearData and tile.gearData.gearAdvice
        if advice then BigBiSList.Widgets:SetCellText(tile.label, advice.tileAction or advice.today or "", 1, 12, tile.label:GetWidth()) end
    end
    for _, row in ipairs(self.activeRenderFrames or {}) do
        if row.gearAdvice and row.boundData and row.subText then self:UpdateGuideRowAdvice(row, row.boundData) end
        if row.boundData and row.columnLayout and row.columnLayout.personal then
            self:UpdateRowOwnership(row, row.boundData)
        end
    end
    self:UpdateStatusBar()
    BigBiSList.Widgets:RefreshTooltipSection(GameTooltip)
    BigBiSList.Widgets:RefreshTooltipSection(ItemRefTooltip)
    if BigBiSList.ScheduleItemTooltipRefresh then BigBiSList:ScheduleItemTooltipRefresh() end
end

function UI:ScheduleTemporaryWeaponCheck(owned, at)
    local current = self.temporaryWeaponTimer
    if not (at and C_Timer and (C_Timer.NewTimer or C_Timer.After) and GetTime) then
        if current and current.handle and current.handle.Cancel then current.handle:Cancel() end
        self.temporaryWeaponTimer = nil
        return
    end
    if current and current.owned == owned and current.at <= at + 0.02 then return end
    if current and current.handle and current.handle.Cancel then current.handle:Cancel() end
    local timer = {owned = owned, at = at}
    self.temporaryWeaponTimer = timer
    local function changed()
        if self.temporaryWeaponTimer ~= timer then return end
        self.temporaryWeaponTimer = nil
        if self.currentOwned == owned then self:CheckTemporaryWeaponEnchants() end
    end
    local delay = math.max(0.02, at - GetTime())
    if C_Timer.NewTimer then timer.handle = C_Timer.NewTimer(delay, changed)
    else C_Timer.After(delay, changed) end
end

function UI:CheckTemporaryWeaponEnchants()
    local owned = self.currentOwned
    if not (owned and owned.temporaryWeaponSignature) then return end
    local _, signature, delay = BigBiSList.ForeverGearRating:ReadTemporaryWeaponEnchants(owned.equippedSlots)
    if signature ~= owned.temporaryWeaponSignature then
        if self.ownershipCheck and self.ownershipDirty and self.ownershipDirty.temporaryWeapons == signature then return end
        self:QueueOwnershipCheck("temporary weapon enchant", signature)
    else
        self:ScheduleTemporaryWeaponCheck(owned, delay and GetTime and (GetTime() + delay))
    end
end

-- EquipmentManagerDocumentation.lua (71427): pending has no payload and
-- finished can report failure after some slots have already changed. Always
-- reconcile physical facts, including when a completion never arrives.
function UI:BeginEquipmentSwap(finished)
    local swap = self.equipmentSwap
    if not swap then
        swap = {}
        self.equipmentSwap = swap
        if self.ownershipCheck then self.ownershipCheck:Cancel("equipment swap") end
        if BigBiSList.RetireEquipmentTooltips then BigBiSList:RetireEquipmentTooltips() end
        if self.currentOwned then self:MarkOwnershipUpdating() end
    end
    swap.lastChange = not finished and GetTime and GetTime() or nil
    swap.retries = nil
    local function reconcile()
        if self.equipmentSwap ~= swap or swap.reconcile ~= reconcile then return end
        -- Only infer a lost completion after a quiet interval. Keep one
        -- watchdog even if the client delivers many changes per frame.
        if swap.lastChange then
            local remaining = swap.lastChange + 1 - GetTime()
            if remaining > 0 then
                C_Timer.After(remaining, reconcile)
                return
            end
            swap.lastChange = nil
        end
        local dirty = self.ownershipDirty
        local slots = dirty and dirty.equipment
        -- A missing link for a known item is not an empty slot. Wait for
        -- the client briefly, then let the ordinary incomplete scan recover.
        if GetInventoryItemID and GetInventoryItemLink and (swap.retries or 0) < 10 then
            for _, definition in ipairs(BigBiSList:GetEquipmentSlotDefinitions()) do
                local slot = getInventorySlotInfo(definition)
                if slot and (not slots or slots == true or slots[slot]) then
                    local ok, id = pcall(GetInventoryItemID, "player", slot)
                    if not ok or not BigBiSList.IsReadableValue(id)
                        or type(id) == "number" and id > 0 and not getInventoryItemLinkSafe(slot) then
                        swap.retries = (swap.retries or 0) + 1
                        C_Timer.After(.05, reconcile)
                        return
                    end
                end
            end
        end
        self.equipmentSwap = nil
        self:QueueOwnershipCheck("equipment swap")
    end
    swap.reconcile = reconcile
    C_Timer.After(finished and 0 or 1, reconcile)
end

function UI:QueueOwnershipCheck(reason, slot, bag)
    local rating = BigBiSList.ForeverGearRating
    if not rating or not (C_Timer and C_Timer.After) then
        BigBiSList:RefreshUI("ownership", reason)
        return
    end
    self.ownershipDirty = self.ownershipDirty or {}
    if reason == "PLAYER_EQUIPMENT_CHANGED" then
        -- A host may redraw before the ownership worker has published. Mark
        -- actual worn changes once at the event, including removal and enchants.
        local prior = self.currentOwned
        if prior and prior.locationKeys and type(slot) == "number" then
            for _, def in ipairs(BigBiSList:GetEquipmentSlotDefinitions()) do
                if getInventorySlotInfo(def) == slot then
                    local link = getInventoryItemLinkSafe(slot)
                    local old = prior.equippedSlots and prior.equippedSlots[def.key]
                    if (old and old.item_link) ~= link then
                        local groups = self.ownershipDirty.badgeGroups or {}
                        local group = (def.key == "MainHand" or def.key == "OffHand") and "Weapons" or def.slots[1]
                        groups[group] = true
                        self.ownershipDirty.badgeGroups = groups
                    end
                    break
                end
            end
        end
        local equipment = self.ownershipDirty.equipment
        if equipment ~= true and type(slot) == "number" then
            equipment = equipment or {}
            equipment[slot] = true
            self.ownershipDirty.equipment = equipment
        else self.ownershipDirty.equipment = true end
    elseif reason == "visible bag slot" then
        self.ownershipDirty.visibleRecovery = true
        local bags = self.ownershipDirty.bags
        if self.ownershipCheck and (bags == true or bags and bags[bag] == true) then return end
        if bags ~= true then
            bags = bags or {}
            if bags[bag] ~= true then
                bags[bag] = bags[bag] or {}
                if bags[bag][slot] and self.ownershipCheck then return end
                bags[bag][slot] = true
            end
            self.ownershipDirty.bags = bags
        end
    elseif reason == "temporary weapon enchant" then
        self.ownershipDirty.temporaryWeapons = slot
        local groups = self.ownershipDirty.badgeGroups or {}
        groups.Weapons = true
        self.ownershipDirty.badgeGroups = groups
    elseif reason == "BAG_UPDATE_DELAYED" then self.ownershipDirty.bags = self.ownershipDirty.bags or true
    elseif reason == "equipment swap" then
        self.ownershipDirty.setSwitch = true
        self.ownershipDirty.equipment = self.ownershipDirty.equipment or true
        self.ownershipDirty.bags = self.ownershipDirty.bags or true
    else self.ownershipDirty.equipment, self.ownershipDirty.bags = true, true end
    self.ownershipCheckRevision = (self.ownershipCheckRevision or 0) + 1
    self.ownershipCheckReason = reason
    if self.equipmentSwap then
        if self.equipmentSwap.lastChange and reason == "PLAYER_EQUIPMENT_CHANGED" then
            self.equipmentSwap.lastChange = GetTime()
        end
        return
    end
    local highlights = BigBiSList.AcquisitionHighlights
    local presentedChange = reason == "equipment swap" or reason == "visible bag slot" or reason == "PLAYER_EQUIPMENT_CHANGED"
        or reason == "temporary weapon enchant"
        or self.pendingPersonalBankScan and self.personalBankOpen
    local priority = presentedChange and highlights and highlights.HasVisibleBindings and highlights:HasVisibleBindings() and -5
        or self:IsWindowRequested() and 0 or 1
    if self.ownershipCheck then
        self.ownershipCheck.priority = math.min(self.ownershipCheck.priority, priority)
        return
    end
    self.ownershipError = nil
    local progress = self:NewUpdateProgress("inventory areas", nil, "Checking inventory")
    local started
    self.ownershipCheck = rating:QueueWork(priority, function()
        started = self.ownershipCheckRevision
        self:CountPerformance("ownershipChecks")
        if self.pendingPersonalBankScan and self.personalBankOpen then
            self.pendingPersonalBankScan = nil
            self:ScanBankItems()
        end
        if self.currentOwned and self:OwnedLocationsMatch(self.currentOwned) then
            self:CountPerformance("ownershipUnchanged")
            return
        end
        if self.currentOwned then self:MarkOwnershipUpdating() end
        local previous = self.currentOwned
        local owned = self:BuildOwnedItems(false, progress, previous, self.ownershipDirty)
        -- Confirm facts, not silence. Continuous identical events must not
        -- discard a complete snapshot or prevent publication.
        while started ~= self.ownershipCheckRevision do
            started = self.ownershipCheckRevision
            if self:OwnedLocationsMatch(owned) then break end
            self:CountPerformance("ownershipConfirmations")
            local confirmed = self:BuildOwnedItems(false, progress, owned, self.ownershipDirty)
            local unchanged = ownershipKey(rating, owned) == ownershipKey(rating, confirmed)
            owned = confirmed
            if unchanged then break end
        end
        if previous and ownershipKey(rating, previous) == ownershipKey(rating, owned) then
            return {owned = owned, sameFacts = true, previous = previous}
        end
        local retry = previous and self.GetGuideStorageChanges and self:GetGuideStorageChanges(previous, owned)
        local gearChanged = not previous or rating:GetGearSnapshotKey(previous) ~= rating:GetGearSnapshotKey(owned)
            or previous.inventoryIncomplete ~= owned.inventoryIncomplete
        return {owned = owned, retry = retry, gearChanged = gearChanged}
    end, function() return true end, function(result)
        self.ownershipCheck = nil
        local dirty = self.ownershipDirty
        local targeted = dirty and dirty.visibleRecovery and not dirty.equipment and type(dirty.bags) == "table"
            and self.currentOwned and not self.currentOwned.equippedOnly
        if result and (result.sameFacts and self.currentOwned ~= result.previous or not self:OwnedLocationsMatch(result.owned, not targeted)) then
            self:QueueOwnershipCheck("publication")
            return
        end
        local updating = self.ownershipUpdating
        self.ownershipUpdating = nil
        self.ownershipDirty = nil
        if result and result.sameFacts then
            self.currentOwned.locationKeys = result.owned.locationKeys
            self.currentOwned.locationReadability = result.owned.locationReadability
            self.currentOwned.carriedSlots = result.owned.carriedSlots
            self:ScheduleTemporaryWeaponCheck(self.currentOwned, result.owned.temporaryWeaponCheckAt)
            result = nil
        end
        if updating and (not result or not result.gearChanged) then self:RestoreOwnershipAdvice() end
        -- Interrupted swaps can restore the original inventory without
        -- triggering OwnershipChanged. Revisit only displaced buttons.
        if highlights and highlights.pendingEquipment then highlights:FlushEquipmentRows() end
        if not result then
            if updating then self:ScheduleRefresh(nil, "inventory confirmed") end
            if self.openingGuide then
                if self.guideStage then self:ScheduleGuidePaint()
                elseif self.openingGuide.useCached then self:FinishGuideOpen() end
            end
            return
        end
        local owned = result.owned
        if dirty and dirty.setSwitch and result.gearChanged then owned.fromSetSwitch = true end
        if result.gearChanged then
            for id, state in pairs(self.statLoadStates or {}) do
                if state.exhausted and (owned[id] or self.currentOwned and self.currentOwned[id]) then self:RetryItemStats(id) end
            end
        end
        if result.gearChanged then BigBiSList.ForeverScoring:Invalidate() end
        if result.gearChanged and highlights then highlights.reconcilingOwned = self.currentOwned end
        self:Invalidate(result.gearChanged and "ownership" or "inventory", self.ownershipCheckReason)
        self.currentOwned = owned
        self:ScheduleWornReference(owned)
        self:ScheduleTemporaryWeaponCheck(owned, owned.temporaryWeaponCheckAt)
        -- Reuse advice when the complete physical facts return to a settled workspace.
        if highlights and highlights.WarmOwnedAdvice and not owned.inventoryIncomplete then
            highlights:WarmOwnedAdvice(owned)
        end
        self.targetRetry = result.retry
        if not result.gearChanged and self:GetViewKey() == "myGear" then
            return
        end
        if self:IsPreparationRequested() then
            self:ScheduleRefresh(nil, self.ownershipCheckReason)
        end
        if BigBiSList.ScheduleItemTooltipRefresh then BigBiSList:ScheduleItemTooltipRefresh() end
    end, false, function(job)
        if self.ownershipCheck == job then self.ownershipCheck = nil end
        if job.state == "failed" then
            if not self.ownershipCheck and started and started ~= self.ownershipCheckRevision then
                -- An event received while the failed scan was running still
                -- needs its own scan. Do not require another inventory change.
                self:QueueOwnershipCheck(self.ownershipCheckReason)
            elseif not self.ownershipCheck then
                -- onReady clears its handle before publication, and publication
                -- itself can fail. That path still needs a recoverable notice.
                self.ownershipError = "Gear could not be refreshed. Reopen the Guide to try again."
                self:ReportGearWorkFailure(job.error)
            end
        end
        self:UpdateStatusBar()
    end)
    self.ownershipCheck.stepReserveMs = .08
    rating:TagWork(self.ownershipCheck, "ownership", reason,
        reason == "PLAYER_EQUIPMENT_CHANGED" and "equipment slot" or type(self.ownershipDirty.bags) == "table" and "reported bags" or "carried inventory")
    self.ownershipCheck.updateProgress = progress
    if highlights and highlights.ConfigureBadgeJob then
        highlights:ConfigureBadgeJob(self.ownershipCheck, "ownership")
    end
    if not self.currentOwned then self:UpdateStatusBar() end
end

function UI:GetDefenseSignature()
    local rating = BigBiSList.ForeverGearRating
    if not rating or not rating:UsesLiveDefenseReference(BigBiSList:GetTooltipPlayerContext()) then return "" end
    local base, modifier, unavailable = rating:ReadPlayerDefense()
    if base then return tostring(base) .. "/" .. tostring(modifier) end
    return unavailable and "unavailable" or ""
end

function BigBiSList:InitUIEvents()
    if self.uiEventFrame then
        return
    end

    local frame = CreateFrame("Frame")
    local function registerEventSafe(eventName)
        pcall(frame.RegisterEvent, frame, eventName)
    end
    registerEventSafe("PLAYER_EQUIPMENT_CHANGED")
    registerEventSafe("BAG_UPDATE_DELAYED")
    registerEventSafe("PLAYER_ENTERING_WORLD")
    if self.isForever then registerEventSafe("BAG_UPDATE") end
    registerEventSafe("BANKFRAME_OPENED")
    registerEventSafe("PLAYERBANKSLOTS_CHANGED")
    registerEventSafe("UPDATE_FACTION")
    registerEventSafe("SKILL_LINES_CHANGED")
    registerEventSafe("SPELLS_CHANGED")
    if self.isForever then
        registerEventSafe("EQUIPMENT_SWAP_PENDING")
        registerEventSafe("EQUIPMENT_SWAP_FINISHED")
        registerEventSafe("GLOBAL_MOUSE_DOWN")
        registerEventSafe("ITEM_DATA_LOAD_RESULT")
        registerEventSafe("GET_ITEM_INFO_RECEIVED")
        registerEventSafe("QUEST_LOG_UPDATE")
        registerEventSafe("BANKFRAME_CLOSED")
        registerEventSafe("BANK_TABS_CHANGED")
        registerEventSafe("PLAYER_INTERACTION_MANAGER_FRAME_SHOW")
        registerEventSafe("PLAYER_INTERACTION_MANAGER_FRAME_HIDE")
        if (C_UnitAuras or C_Item and C_Item.GetWeaponEnchantInfo) and frame.RegisterUnitEvent then
            pcall(frame.RegisterUnitEvent, frame, "UNIT_INVENTORY_CHANGED", "player")
            pcall(frame.RegisterUnitEvent, frame, "UNIT_AURA", "player")
        end
    end
    self.UI.defenseSignature = self.UI:GetDefenseSignature()
    local function onEvent(_, event, interaction, success)
        if event == "EQUIPMENT_SWAP_PENDING" or event == "EQUIPMENT_SWAP_FINISHED" then
            if self.isForever and self.UI:HasIndexedGear() and C_Timer and C_Timer.After then
                self.UI:BeginEquipmentSwap(event == "EQUIPMENT_SWAP_FINISHED")
            end
            return
        end
        if event == "GLOBAL_MOUSE_DOWN" then
            if self.ForeverGearRating then self.ForeverGearRating:NotePlayerInput() end
            return
        end
        if event == "UNIT_INVENTORY_CHANGED" or event == "UNIT_AURA" then
            if interaction == "player" then
                self.UI:CheckTemporaryWeaponEnchants()
                if self.UI.EnhancementEffectChanged then self.UI:EnhancementEffectChanged() end
            end
            return
        end
        if event == "BAG_UPDATE" then
            if self.UI.personalBankOpen and type(interaction) == "number"
                and interaction > self.UI:GetLastCarriedBagID() then
                self.UI.pendingPersonalBankScan = true
            end
            self.UI.ownershipCheckRevision = (self.UI.ownershipCheckRevision or 0) + 1
            self.UI.ownershipDirty = self.UI.ownershipDirty or {}
            local dirty = self.UI.ownershipDirty
            if dirty.bags ~= true then
                dirty.bags = dirty.bags or {}
                if type(interaction) == "number" then dirty.bags[interaction] = true else dirty.bags = true end
            end
            return
        end
        if event == "ITEM_DATA_LOAD_RESULT" or event == "GET_ITEM_INFO_RECEIVED" then
            -- An event has no request generation. Failures are authoritative
            -- only in the registered callback (or after its bounded timeout).
            if self.IsReadableValue(interaction) and type(interaction) == "number"
                and self.IsReadableValue(success) and success == true then self.UI:ObserveItemStats(interaction) end
            return
        end
        if event == "QUEST_LOG_UPDATE" then
            if self.UI.QuestStateChanged and not self.UI:QuestStateChanged() then return end
            self.UI.questRevision = (self.UI.questRevision or 0) + 1
            if self.UI:GetViewKey() == "bisList" then
                self.UI.currentFilterPayload, self.UI.currentWorkspaceTarget = nil, nil
            end
            self.UI:ScheduleWorkspacePreparation()
            self.UI.currentAccessEvaluationCache = nil
            if self.UI.RefreshPackedRows and self.UI:RefreshPackedRows(nil, true) then return end
            self:RefreshUI("details", event)
            return
        end
        if self.isForever and event == "SKILL_LINES_CHANGED" then
            local defense = self.UI:GetDefenseSignature()
            if defense ~= self.UI.defenseSignature then
                self.UI.defenseSignature = defense
                self.ForeverScoring:Invalidate()
                if self.AcquisitionHighlights then self.AcquisitionHighlights:DefenseChanged() end
                self:ScheduleItemTooltipRefresh()
                self:RefreshUI("query", "defense-skill")
            end
        end
        if self.ForeverScoring and event == "SPELLS_CHANGED" and self.ForeverScoring:PlayerTalentsChanged() then
            self.ForeverScoring:Invalidate()
            self:RefreshTooltipPlayerContext()
            -- Later talent events see the signature already consumed here.
            self:ApplyDetectedPlayerSelection()
            self:ScheduleItemTooltipRefresh()
            if self.AcquisitionHighlights then self.AcquisitionHighlights:InvalidateStorage() end
            self:RefreshUI("query", event)
        end
        if self.isForever then
            if event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" or event == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" then
                local interactions = Enum and Enum.PlayerInteractionType
                if not interactions or not self.IsReadableValue(interaction) or type(interaction) ~= "number"
                    or (interaction ~= interactions.Banker and interaction ~= interactions.CharacterBanker) then return end
                event = event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" and "BANKFRAME_OPENED" or "BANKFRAME_CLOSED"
            end
            if event == "BANKFRAME_OPENED" then
                self.UI.personalBankOpen = true
            elseif event == "BANKFRAME_CLOSED" or event == "PLAYER_ENTERING_WORLD" then
                self.UI.personalBankOpen = false
                self.UI.freshBankSnapshot, self.UI.pendingPersonalBankScan = nil, nil
            end
            if self.UI.personalBankOpen and (event == "BANKFRAME_OPENED" or event == "PLAYERBANKSLOTS_CHANGED"
                or event == "BANK_TABS_CHANGED") then
                if self.UI.HasIndexedGear and self.UI:HasIndexedGear() or self.AcquisitionHighlights and self.AcquisitionHighlights.eventFrame then
                    self.UI.pendingPersonalBankScan = true
                else
                    self.UI:ScanBankItems()
                end
            end
        elseif event == "BANKFRAME_OPENED" or event == "PLAYERBANKSLOTS_CHANGED"
            or (event == "BAG_UPDATE_DELAYED" and BankFrame and BankFrame:IsShown()) then
            self.UI:ScanBankItems()
        end
        if event == "PLAYER_ENTERING_WORLD" and self.UI.HasIndexedGear and self.UI:HasIndexedGear() then
            if self.UI.currentOwned then self.UI:QueueOwnershipCheck(event) end
            return
        elseif event == "PLAYER_ENTERING_WORLD" then
            self:RefreshUI("all", event)
        elseif event == "UPDATE_FACTION" or event == "SKILL_LINES_CHANGED" or event == "SPELLS_CHANGED" then
            if self.isForever and self.UI:HasIndexedGear() and not self.UI:GuideAccessChanged(event) then return end
            self:RefreshUI("access", event)
        elseif self.isForever and self.UI.HasIndexedGear and self.UI:HasIndexedGear() then
            self.UI:QueueOwnershipCheck(event, interaction)
            return
        else
            self:RefreshUI("ownership", event)
        end
        if self.isForever and self.ScheduleItemTooltipRefresh then self:ScheduleItemTooltipRefresh() end
    end
    frame:SetScript("OnEvent", function(...) self.UI:RunTimedEvent("ui", onEvent, ...) end)
    self.uiEventFrame = frame
end
