-- Random access to the reference rankings shipped with Forever.
local addon = BigBiSList
local rating = addon.ForeverGearRating
if not rating then return end

local bundle, source = BigBiSListData.guide_index, BigBiSListData.runtime_indexes
local INDEX_VERSION = 4
if bundle and not (bundle.version == INDEX_VERSION and source and source.guide_signature and bundle.signature == source.guide_signature) then
    BigBiSListData.guide_index = nil
end

local BYTE_OFFSET, RECORD_WIDTH, BLOCK_SIZE, ARCHIVE_CHUNK_SIZE = 48, 82, 420, 32768
local POINT_ZERO = 2147483648
local powers, bitCounts = {}, {[0] = 0}
for index = 0, 12 do powers[index] = 2 ^ index end
for value = 1, 63 do bitCounts[value] = bitCounts[math.floor(value / 2)] + value % 2 end

local function read(text, offset, width)
    local value = 0
    for index = offset, offset + width - 1 do
        value = value * 64 + text:byte(index) - BYTE_OFFSET
    end
    return value
end

local function archiveArray(chunks, offsets)
    if not offsets then return chunks end
    local order, nextEntry = {}, 1
    return setmetatable({}, { __index = function(cache, index)
        local low = read(offsets, (index - 1) * 5 + 1, 5)
        local high = read(offsets, index * 5 + 1, 5)
        local chunkIndex = math.floor(low / ARCHIVE_CHUNK_SIZE) + 1
        local start, length = low % ARCHIVE_CHUNK_SIZE + 1, high - low
        local text
        if length == 0 then text = ""
        else
            local head = chunks[chunkIndex]
            if start + length - 1 <= #head then text = head:sub(start, start + length - 1)
            else
                head = head:sub(start)
                text = head .. chunks[chunkIndex + 1]:sub(1, length - #head)
            end
        end
        local prior = order[nextEntry]
        if prior then rawset(cache, prior, nil) end
        order[nextEntry], nextEntry = index, nextEntry % 256 + 1
        rawset(cache, index, text)
        return text
    end })
end

local function block(archive, id)
    local cache = archive.decoded
    if not cache then
        cache = { data = {}, order = {}, next = 1 }
        archive.decoded = cache
    end
    local text = cache.data[id]
    if text then return text end
    local encoded = archive.blocks[id]
    local start = 1
    local marker = encoded:find("~", start, true)
    if not marker then return encoded end
    local decoded = ""
    repeat
        decoded = decoded .. encoded:sub(start, marker - 1)
        local distance, length = read(encoded, marker + 1, 2), read(encoded, marker + 3, 1) + 4
        local pattern = decoded:sub(#decoded - distance + 1)
        local repeats = math.ceil(length / #pattern)
        decoded = decoded .. pattern:rep(repeats):sub(1, length)
        start = marker + 4
        marker = encoded:find("~", start, true)
    until not marker
    text = decoded .. encoded:sub(start)
    local position = cache.next
    local previous = cache.order[position]
    if previous then cache.data[previous] = nil end
    cache.order[position], cache.data[id] = id, text
    cache.next = position % 256 + 1
    return text
end

local function size(text)
    return text:byte(1) == 126 and read(text, 2, 4) or #text
end

local function packedRead(archive, text, offset, width)
    if text:byte(1) ~= 126 then return read(text, offset, width) end
    local zero = offset - 1
    local index, within = math.floor(zero / BLOCK_SIZE), zero % BLOCK_SIZE + 1
    local chunk = block(archive, read(text, 6 + 4 * index, 4))
    if within + width - 1 <= #chunk then return read(chunk, within, width) end
    local head = chunk:sub(within)
    local tail = block(archive, read(text, 10 + 4 * index, 4))
    return read(head .. tail:sub(1, width - #head), 1, width)
end

local function lowerBound(count, value, at)
    local lo, hi = 1, count + 1
    while lo < hi do
        local mid = math.floor((lo + hi) / 2)
        if at(mid) < value then lo = mid + 1 else hi = mid end
    end
    return lo
end

local function choice(archive, directory, index)
    local position = lowerBound(size(directory) / 7, index, function(position)
        return packedRead(archive, directory, (position - 1) * 7 + 1, 3)
    end)
    local offset = (position - 1) * 7
    local prior = position > 1 and packedRead(archive, directory, offset - 6, 3) or 0
    return archive.strings[packedRead(archive, directory, offset + 4, 4)], index - prior
end

local function profile(context, phase)
    local bundle = BigBiSListData.guide_index
    if not bundle or bundle.version ~= INDEX_VERSION or bundle.data ~= context.catalog.data then return end
    local archive = bundle.classes[context.class]
    if not archive or not context.race or not context.faction then return end
    if not archive.open then
        archive.open = true
        archive.strings = archiveArray(archive.strings, archive.stringsOffsets)
        archive.blocks = archiveArray(archive.blocks, archive.blocksOffsets)
    end
    local key = context.spec .. "/" .. context.race .. "/" .. context.faction .. "/" .. (addon.phaseOrder[context.phaseIndex] or "")
    local spec = archive.profiles[key]
    local pageKey = phase or context.phase
    if pageKey == "PR" and context.endgameBase then pageKey = "PR/" .. context.purpose.id end
    local page = spec and spec[pageKey]
    if page then return bundle, archive, page end
end

local function dataset(context, slot, phase)
    local bundle, archive, spec = profile(context, phase)
    if not spec then return end
    local indices = bundle.slots[slot]
    local slotInfo = spec[slot]
    if not (indices and slotInfo) then return false end
    local fixedRanks = not context.catalog.rollBuildMatches and slotInfo[8]
    return { archive = archive, indices = indices, ranges = archive.strings[fixedRanks or slotInfo[1]],
        verified = archive.strings[slotInfo[2]], states = archive.strings[slotInfo[3]], count = slotInfo[4],
        targets = archive.strings[slotInfo[5]], picks = archive.strings[slotInfo[6]],
        fixed = not context.catalog.rollBuildMatches and archive.strings[slotInfo[7]],
        first = (phase or context.phase) == "LEVELING" and 1 or 60, slot = slot }
end

function rating:GetGuideTargetPage(data, level, selection)
    if data and data.core then
        local list = data.members
        return {count = #list, at = function(i) return list[i] end, visitActivities = function() end}
    end
    if not data or not data.targets then return end
    local offset = (level - data.first) * 8 + 1
    local archive = data.archive
    local members, routes
    if selection then
        local start = (level - data.first) * 24 + (data.fixed and 12 or 0) + 1
        members = archive.strings[packedRead(archive, data.picks, start + (selection == "candidates" and 4 or 0), 4)]
        if selection == "picks" then
            local hints = archive.strings[packedRead(archive, data.picks, start + 8, 4)]
            routes = function(index, accept)
                local ids = archive.strings[packedRead(archive, hints, (index - 1) * 4 + 1, 4)]
                local market
                for pos = 1, size(ids), 3 do
                    local hint = archive.hints[packedRead(archive, ids, pos, 3)]
                    if accept(hint) then
                        if hint[6] == "" then return hint end
                        market = market or hint
                    end
                end
                return market
            end
        end
    else
        members = archive.strings[packedRead(archive, data.targets, offset, 4)]
    end
    return {count = size(members) / 3, route = routes, at = function(index)
        return packedRead(archive, members, (index - 1) * 3 + 1, 3)
    end, visitActivities = function(visit)
        local activities = archive.strings[packedRead(archive, data.targets, offset + 4, 4)]
        for pos = 1, size(activities), 6 do
            local id = packedRead(archive, activities, pos, 2)
            local items = archive.strings[packedRead(archive, activities, pos + 2, 4)]
            visit(archive.activities[id], items, size(items) / 3, function(i)
                return packedRead(archive, items, (i - 1) * 3 + 1, 3)
            end)
        end
    end}
end

-- The postings cover item, slot, source, vendor, cost and reputation text.
local function searchRanges(indices, lower)
    local hits
    for offset = 1, #lower - 2 do
        local token = lower:sub(offset, offset + 2)
        if not token:find("[\128-\255]") then
            local matches = indices.search[token]
            if not matches then return "" end
            if not hits or #matches < #hits then hits = matches end
        end
    end
    return hits
end

function rating:GuideSearchPredicate(indices, search)
    if indices.core then return end
    local hits = searchRanges(indices, search:lower())
    if not hits then return end
    local count = #hits / 6
    return function(ordinal)
        local index = lowerBound(count, ordinal, function(i) return read(hits, (i - 1) * 6 + 4, 3) end)
        return index <= count and read(hits, (index - 1) * 6 + 1, 3) <= ordinal
    end
end

function rating:FindGuideItem(context, indices, search, owned, slot)
    local id = tonumber(search:match("item:(%d+)"))
    if id then
        local key = self:NormalizeLink(id, search)
        return key and indices.lookup[key], key
    end
    if search == "" then return end
    local lower = search:lower()
    for _, worn in pairs(owned and owned.equippedSlots or {}) do
        local key = self:NormalizeLink(worn.item_id, worn.item_link) or tostring(worn.item_id)
        local ordinal = indices.lookup[key]
        local item = ordinal and (context.catalog.observed[key] or context.catalog.items[key])
        if item and item.name:lower() == lower then return ordinal, key, worn.item_link end
    end
    if source and source.guide_core and source.guide_core.items == context.catalog.data.items then
        local names = source.guide_core.names
        local function named(name)
            local i = lowerBound(#names, name, function(pos) return context.catalog.items[names[pos]].name:lower() end)
            local closest, closestLevel, fallback
            while i <= #names do
                local key, item = names[i], context.catalog.items[names[i]]
                if item.name:lower() ~= name then break end
                if indices.lookup[key] or item.has_random_stats and (item.slot == slot or item.slot == "One Hand" and slot == "Main Hand") then
                    fallback = fallback or key
                    if not item.excluded then
                        local record = self:GetPackedLevelingRecord(context, slot, key, true)
                        local range = record and self:LevelingRangeAt(record.verified, context.level)
                        if range and context.level >= range.firstLevel and context.level <= range.lastLevel then return key end
                        if range and range.firstLevel > context.level and (not closestLevel or range.firstLevel < closestLevel) then
                            closest, closestLevel = key, range.firstLevel
                        end
                    end
                end
                i = i + 1
            end
            return closest or fallback
        end
        local key = named(lower)
        if not key then
            for bonus, template in pairs(context.catalog.data.roll_templates or {}) do
                local suffix = " " .. template[1]:lower()
                if lower:sub(-#suffix) == suffix then
                    local base = named(lower:sub(1, -#suffix - 1))
                    local exact = base and (base .. ":0:0:0:1:" .. bonus)
                    if exact and context.catalog.items[exact] then key = exact; break end
                end
            end
        end
        return key and indices.lookup[key], key
    end
    local hits = searchRanges(indices, lower)
    if not hits then return end
    local checkpoint = self:GetWorkCheckpoint()
    local fallbackOrdinal, fallbackKey
    for pos = 1, #hits, 6 do
        for ordinal = read(hits, pos, 3), read(hits, pos + 3, 3) do
            if checkpoint then checkpoint() end
            local key = indices.keys[ordinal]
            local item = context.catalog.items[key]
            if item.name:lower() == lower then
                if not slot or not item.excluded and self:GetPackedGuideEntry(context, slot, key) then return ordinal, key end
                if not fallbackKey then fallbackOrdinal, fallbackKey = ordinal, key end
            end
            if item.variant_id then
                local base = context.catalog.items[tostring(item.id)]
                if base and base.name:lower() == lower and not fallbackKey then fallbackKey = base.key end
            end
        end
    end
    return fallbackOrdinal, fallbackKey
end

local function coreSlots(context)
    local core = source and source.guide_core
    if not core or core.data ~= context.catalog.data or core.items ~= core.data.items then return end
    local profileKey = table.concat({context.class, context.spec, context.race or "", context.faction or ""}, "/")
    local levels = core.profiles[profileKey]
    if not levels then return end
    local slots = {}
    for _, slot in ipairs(addon.slotOrder) do
        local name = slot
        local identities = setmetatable({}, {__index = function(_, key)
            local item = type(key) == "string" and context.catalog.items[key]
            if item and (item.slot == name or item.slot == "One Hand" and (name == "Main Hand" or name == "Off Hand")) then return key end
        end})
        slots[slot] = {core = true, slot = slot, members = {}, ranges = {}, indices = {core = true, keys = identities, lookup = identities}}
    end
    local function add(slot, key, low, high)
        local group = slots[slot]
        if group and not group.ranges[key] then
            group.members[#group.members + 1] = key
            group.count = #group.members
            group.ranges[key] = {firstLevel = low, lastLevel = high}
        end
    end
    if context.leveling then
        local function field(ref, name)
            local col = source.recommendation_columns[name]
            return col[3][read(col[2], (ref - 1) * col[1] + 1, col[1])]
        end
        for _, ref in ipairs(core.pages[levels[context.level]] or {}) do
            add(field(ref, "slot"), tostring(field(ref, "item_id")), field(ref, "level_min"), field(ref, "level_max"))
        end
    else
        local index = addon:GetDataIndex()
        local class = index.useRefsByClassSpecPhase[context.class] or {}
        local refs = (class[context.spec] or {})[context.phase] or {}
        local fields = index.schemaPositions.use
        for _, ref in ipairs(refs) do
            local row = BigBiSListData.uses[ref]
            add(row[fields.slot], tostring(row[fields.item_id]), context.level, context.level)
        end
    end
    context.coreGuide = true
    return slots
end

function rating:GetPackedGuide(context)
    if not context then return end
    local bundle = profile(context)
    if not context.packedGuide then
        context.packedGuide = bundle and setmetatable({}, { __index = function(slots, slot)
            local data = dataset(context, slot)
            rawset(slots, slot, data)
            return data
        end }) or coreSlots(context)
    end
    return context.packedGuide
end

local function state(data, level)
    local archive = data.archive
    local offset = (level - data.first) * RECORD_WIDTH
    local function field(index, width)
        local address = (index - 1) * 4 + (index <= 11 and 1 or 3)
        return packedRead(archive, data.states, offset + address, width or 4)
    end
    local current = {
        order = archive.strings[field(1)], inverse = archive.strings[field(2)], masks = archive.strings[field(3)],
        count = field(4), leader = field(5), unresolved = field(6) == 1, conditional = archive.strings[field(7)],
        groups = archive.strings[field(8)], inverseWidth = field(9), prefixes = archive.strings[field(10)], effects = archive.strings[field(20)],
        best = (field(11, 6) - POINT_ZERO) / 10000, browse = archive.strings[field(12)], featuredCount = field(19),
        low = {masks = archive.strings[field(13)], prefixes = archive.strings[field(14)], count = field(15)},
        unscored = {masks = archive.strings[field(16)], prefixes = archive.strings[field(17)], count = field(18)},
    }
    if data.fixed then
        local base = (level - data.first) * 25
        local function get(at, width) return packedRead(archive, data.fixed, base + at, width) end
        current.masks, current.prefixes = archive.strings[get(1, 4)], archive.strings[get(5, 4)]
        current.count, current.leader = get(9, 3), get(12, 3)
        current.best = (get(15, 6) - POINT_ZERO) / 10000
        current.conditional, current.unresolved = archive.strings[get(21, 4)], get(25, 1) == 1
    end
    return current
end

local function countBits(mask)
    return bitCounts[mask % 64] + bitCounts[math.floor(mask / 64)]
end

local function before(archive, levelState, position)
    local index = position - 1
    local blockNumber, boundary = math.floor(index / 12), index % 12
    local group = math.floor(blockNumber / 5)
    local count = group > 0 and packedRead(archive, levelState.prefixes, (group - 1) * 3 + 1, 3) or 0
    for offset = group * 5, blockNumber - 1 do
        count = count + countBits(packedRead(archive, levelState.masks, offset * 2 + 1, 2))
    end
    if boundary > 0 then
        count = count + countBits(packedRead(archive, levelState.masks, blockNumber * 2 + 1, 2) % powers[boundary])
    end
    return count
end

local function recordText(data, ordinal)
    local ref = packedRead(data.archive, data.ranges, (ordinal - 1) * 4 + 1, 4)
    return ref > 0 and data.archive.strings[ref] or nil
end

local function readRanges(data, ordinal, upto)
    local text = recordText(data, ordinal)
    if not text then return end
    -- A record is small and is kept in one chunk.
    if text:byte(1) == 126 then text = block(data.archive, read(text, 6, 4)) end
    local lists, offset = {}, 1
    for column = 1, upto or 5 do
        local count = text:byte(offset) - BYTE_OFFSET
        offset = offset + 1
        local ranges = {}
        lists[column] = ranges
        for index = 1, count do
            local first, last = text:byte(offset, offset + 1)
            local range = {firstLevel = first - BYTE_OFFSET, lastLevel = last - BYTE_OFFSET}
            offset = offset + 2
            if column == 4 then
                local strength = text:byte(offset) - BYTE_OFFSET
                range.grade, range.estimated = strength % 8, strength >= 8 or nil
                offset = offset + 1
            end
            ranges[index] = range
        end
    end
    return unpack(lists)
end

local function inside(ranges, level)
    local range = rating:LevelingRangeAt(ranges, level)
    return range and range.firstLevel <= level and range.lastLevel >= level
end

local function resolve(data, context, ordinal, level, verified)
    local archive = data.archive
    local levelState
    if level == context.level then
        data.current = data.current or state(data, level)
        levelState = data.current
    else
        levelState = state(data, level)
    end
    local width = levelState.inverseWidth
    local position = packedRead(archive, levelState.inverse, (ordinal - 1) * width + 1, width)
    local key = data.indices.keys[ordinal]
    local item = context.catalog.items[key]
    local entry = { item = item, slot = data.slot, level = level, phase = context.phase, spec = context.spec,
        effectContext = item.effect_rules and context, source_unknown = not verified or nil }
    if position == 0 then
        if context.packagedOnly then
            entry.status = "unavailable"
        else
            local fallback = rating:GetUnfilteredReferenceEntry(context, item, data.slot)
            entry.status, entry.conditional = fallback.status, fallback.conditional
        end
        return entry
    end
    local function endpoint(group) return packedRead(archive, levelState.groups, (group - 1) * 9 + 1, 3) end
    local band = lowerBound(size(levelState.groups) / 9, position, endpoint)
    local first = band == 1 and 1 or endpoint(band - 1) + 1
    local last = endpoint(band)
    local score = packedRead(archive, levelState.groups, (band - 1) * 9 + 4, 6)
    local rank = before(archive, levelState, first) + 1
    local ties = before(archive, levelState, last + 1) - rank + 1
    entry.rank, entry.total, entry.score = rank, levelState.count, (score - POINT_ZERO) / 10000
    if item.effect_rules then
        local effects = levelState.effects
        local count = size(effects) / 9
        local function at(i) return packedRead(archive, effects, (i - 1) * 9 + 1, 3) end
        local i = lowerBound(count, ordinal, at)
        entry.effectPoints = i <= count and at(i) == ordinal and (packedRead(archive, effects, (i - 1) * 9 + 4, 6) - POINT_ZERO) / 10000 or 0
    end
    entry.tied = ties > 1 or nil
    entry.conditional = packedRead(archive, levelState.order, (position - 1) * 3 + 1, 3) >= 131072
    if entry.tied and size(levelState.conditional) > 0 then
        local function at(index) return -packedRead(archive, levelState.conditional, (index - 1) * 6 + 1, 6) end
        local n = size(levelState.conditional) / 6
        local index = lowerBound(n, -score, at)
        entry.conditional_tie = index <= n and at(index) == -score or nil
    end
    entry.provisional = rank == 1 and (levelState.unresolved or entry.source_unknown) or nil
    if levelState.count > 1 and levelState.count <= 12 and levelState.best > 0 and levelState.tiers == nil then
        local rows, n = {}, size(levelState.order) / 3
        for index = 1, levelState.count do
            local ordinalPosition = lowerBound(n, index, function(pos) return before(archive, levelState, pos + 1) end)
            local group = lowerBound(size(levelState.groups) / 9, ordinalPosition, endpoint)
            rows[index] = {score = (packedRead(archive, levelState.groups, (group - 1) * 9 + 4, 6) - POINT_ZERO) / 10000}
        end
        levelState.tiers = rating:GetPackedRankTiers(rows, levelState.count, levelState.best) or false
    end
    rating:ApplyPackedRankTier(entry, levelState.best, levelState.tiers)
    return entry
end

local function baseEntry(data, context, ordinal, level)
    if not ordinal then return end
    if data.fixed and not context.catalog.data.items[data.indices.keys[ordinal]] then return end
    local ranked, verified = readRanges(data, ordinal, 2)
    if inside(ranked, level) then return resolve(data, context, ordinal, level, inside(verified, level)) end
end

local function scoreAt(archive, levelState, position)
    local group = lowerBound(size(levelState.groups) / 9, position, function(index)
        return packedRead(archive, levelState.groups, (index - 1) * 9 + 1, 3)
    end)
    return (packedRead(archive, levelState.groups, (group - 1) * 9 + 4, 6) - POINT_ZERO) / 10000
end

local function liveChanges(data, context, level)
    local catalog = context.catalog
    if not (catalog.changedSlots and catalog.changedSlots[data.slot]) then return end
    data.liveLevels = data.liveLevels or {}
    local current = data.liveLevels[level]
    if current and current.revision == catalog.observedVersion then return current end
    local evaluated = level == context.level and context or rating:GetGuideContext(
        context.class, context.spec, context.phase, level, context.race, context.faction)
    local levelState = state(data, level)
    local changes = {revision = catalog.observedVersion, state = levelState, changes = {}, total = levelState.count,
        best = levelState.best, unresolved = levelState.unresolved}
    for key, item in pairs(catalog.observed) do
        if item.slot == data.slot or item.slot == "One Hand" and (data.slot == "Main Hand" or data.slot == "Off Hand") then
            local old = baseEntry(data, evaluated, data.indices.lookup[key], level)
            local new = rating:GetReferenceCandidate(evaluated, item, data.slot)
            if new then
                local verified, reason = addon:IsStatRankGuideItemAvailable(item.id, evaluated)
                if verified or reason == "unverified_route" or reason == "missing_item_record" then
                    new.source_unknown = not verified or nil
                else
                    new = nil
                end
            end
            if old or new then
                changes.changes[key] = {before = old, after = new}
                if old and old.score ~= nil then changes.total = changes.total - 1 end
                if new and new.score ~= nil then changes.total = changes.total + 1 end
                if new and not new.item.utility then
                    changes.unresolved = changes.unresolved or new.score == nil or new.conditional
                end
            end
        end
    end
    if next(changes.changes) then
        local best
        for index = 1, levelState.count do
            local position = lowerBound(size(levelState.order) / 3, index, function(pos)
                return before(data.archive, levelState, pos + 1)
            end)
            local ordinal = packedRead(data.archive, levelState.order, (position - 1) * 3 + 1, 3) % 131072
            if not changes.changes[data.indices.keys[ordinal]] then
                best = scoreAt(data.archive, levelState, position)
                break
            end
        end
        for _, diff in pairs(changes.changes) do
            local score = diff.after and diff.after.score
            if score and (not best or score > best) then best = score end
        end
        changes.best = best
    end
    data.liveLevels[level] = changes
    return changes
end

local function updatedEntry(data, context, key, level)
    local changes = liveChanges(data, context, level)
    local diff = changes and changes.changes[key]
    local entry
    if diff then
        if not diff.after then return end
        entry = {}
        for field, value in pairs(diff.after) do entry[field] = value end
    else
        entry = baseEntry(data, context, data.indices.lookup[key], level)
    end
    if not entry or entry.score == nil or not changes or not next(changes.changes) then return entry end
    local archive, levelState, score = data.archive, changes.state, entry.score
    local points = math.floor(score * 10000 + 0.5) + POINT_ZERO
    local groupCount = size(levelState.groups) / 9
    local function groupScore(index) return -packedRead(archive, levelState.groups, (index - 1) * 9 + 4, 6) end
    local group = lowerBound(groupCount, -points, groupScore)
    local function endPosition(index) return packedRead(archive, levelState.groups, (index - 1) * 9 + 1, 3) end
    local higher = group == 1 and 0 or before(archive, levelState, endPosition(group - 1) + 1)
    local tied = group <= groupCount and groupScore(group) == -points
        and before(archive, levelState, endPosition(group) + 1) - higher or 0
    local conditional = entry.conditional_tie or entry.conditional
    for _, change in pairs(changes.changes) do
        local old, new = change.before and change.before.score, change.after and change.after.score
        if old then
            if old > score then higher = higher - 1 elseif old == score then tied = tied - 1 end
        end
        if new then
            if new > score then higher = higher + 1
            elseif new == score then tied = tied + 1; conditional = conditional or change.after.conditional end
        end
    end
    entry.rank, entry.total, entry.tied = higher + 1, changes.total, tied > 1 or nil
    entry.provisional = entry.rank == 1 and (entry.source_unknown or changes.unresolved) or nil
    entry.conditional_tie = entry.tied and conditional or nil
    entry.score_percent, entry.tier, entry.placement_color = nil, nil, nil
    if changes.best then rating:ApplyPackedRankTier(entry, changes.best) end
    return entry
end

function rating:PackedLevelEntries(context, slot, level, callback)
    local slots = self:GetPackedGuide(context)
    local data = slots and slots[slot]
    if not data then return end
    if data.core then
        for _, key in ipairs(data.members) do
            local entry = self:GetPackedGuideEntry(context, slot, key, level)
            if entry then callback(entry) end
        end
        return
    end
    local levelState = state(data, level)
    for position = 1, size(levelState.order) / 3 do
        local mask = packedRead(data.archive, levelState.masks, math.floor((position - 1) / 12) * 2 + 1, 2)
        if math.floor(mask / powers[(position - 1) % 12]) % 2 == 1 then
            local ordinal = packedRead(data.archive, levelState.order, (position - 1) * 3 + 1, 3) % 131072
            local _, verified = readRanges(data, ordinal, 2)
            callback(resolve(data, context, ordinal, level, inside(verified, level)))
        end
    end
end

function rating:GetPackedScoredChoices(context, slot)
    local slots = self:GetPackedGuide(context)
    if not slots then return end
    local data = slots[slot]
    if not data then return false end
    if data.core then
        local rows = self:GetBrowsePlacements(context, slot)
        local i = 0
        return function()
            i = i + 1
            local row = rows[i]
            if row and row.score and row.score > 0 then return row end
        end
    end
    local levelState = state(data, context.level)
    local archive = data.archive
    local sizeInOrder = size(levelState.order) / 3
    local index = 0
    return function()
        index = index + 1
        if index > levelState.count then return end
        local position = lowerBound(sizeInOrder, index, function(at) return before(archive, levelState, at + 1) end)
        local score = scoreAt(archive, levelState, position)
        if score <= 0 then return end
        local ordinal = packedRead(archive, levelState.order, (position - 1) * 3 + 1, 3) % 131072
        return {item = context.catalog.items[data.indices.keys[ordinal]], score = score, slot = slot}
    end
end

function rating:GetPackedGuideEntry(context, slot, key, level)
    local slots = self:GetPackedGuide(context)
    if not slots then return nil, false end
    local data = slots[slot]
    if not data then return nil, true end
    if context.packagedOnly then
        if data.core then
            local item = context.catalog.items[key]
            if not item or not data.ranges[key] then return nil, true end
            return {item = item, slot = slot, phase = context.phase, level = level or context.level, spec = context.spec}, true
        end
        return baseEntry(data, context, data.indices.lookup[key], level or context.level), true
    end
    if data.core then
        local item = context.catalog.observed[key] or context.catalog.items[key]
        if not item then return nil, true end
        local entry = self:GetReferenceCandidate(context, item, slot)
        if entry then
            local verified = addon:IsStatRankGuideItemAvailable(item.id, context)
            entry.source_unknown = not verified or nil
        end
        return entry, true
    end
    return updatedEntry(data, context, key, level or context.level), true
end

function rating:GetBrowsePlacements(context, slot, owned, checkpoint)
    local slots = self:GetPackedGuide(context)
    if not slots then
        if context.packagedOnly then return {} end
        return
    end
    local data, rows, seen = slots[slot], {}, {}
    if not data then return rows end
    checkpoint = checkpoint or self:GetWorkCheckpoint()
    local function add(key)
        if checkpoint then checkpoint() end
        if not seen[key] then
            seen[key] = true
            local entry = self:GetPackedGuideEntry(context, slot, key)
            if entry then rows[#rows + 1] = entry end
        end
    end
    local page = self:GetGuideTargetPage(data, context.level, owned and "candidates" or "picks")
    for i = 1, page.count do add(data.indices.keys[page.at(i)]) end
    for key in pairs(owned or {}) do
        if data.indices.lookup[key] or context.catalog.observed[key] then add(key) end
    end
    table.sort(rows, function(a, b)
        if a.score ~= b.score then return (a.score or -math.huge) > (b.score or -math.huge) end
        return a.item.key < b.item.key
    end)
    return rows
end

function rating:GetPackedBrowseOrdinal(data, level, index)
    if data.core then return data.members[index] end
    if index < 1 or index > data.count then return end
    data.current = data.current or state(data, level)
    local current = data.current
    if index > current.featuredCount then
        index = index - current.featuredCount
        local positions = current.low
        if index > positions.count then index, positions = index - positions.count, current.unscored end
        local count = positions == current.low and size(current.order) / 3 or #data.indices.keys
        local position = lowerBound(count, index, function(value) return before(data.archive, positions, value + 1) end)
        if positions == current.unscored then return position end
        return packedRead(data.archive, current.order, (position - 1) * 3 + 1, 3) % 131072
    end
    local directory, position = choice(data.archive, current.browse, index)
    local page, row = choice(data.archive, directory, position)
    return packedRead(data.archive, page, (row - 1) * 3 + 1, 3)
end

function rating:VisitPackedGuideOrdinals(data, level, search, verifiedOnly, visit, checkpoint)
    if data.core then
        for _, key in ipairs(data.members) do if checkpoint then checkpoint() end; visit(key) end
    elseif verifiedOnly then
        for offset = 1, size(data.verified), 3 do
            if checkpoint then checkpoint() end
            visit(packedRead(data.archive, data.verified, offset, 3))
        end
    elseif search and #search >= 3 and not search:sub(1, 3):find("[\128-\255]") then
        local matches = data.indices.search[search:sub(1, 3)] or ""
        for offset = 1, #matches, 6 do
            for ordinal = read(matches, offset, 3), read(matches, offset + 3, 3) do
                if checkpoint then checkpoint() end
                if recordText(data, ordinal) then visit(ordinal) end
            end
        end
    else
        for index = 1, data.count do
            if checkpoint then checkpoint() end
            visit(self:GetPackedBrowseOrdinal(data, level, index))
        end
    end
end

function rating:GetPackedLevelingRecord(context, slot, key, cheap)
    local slots = self:GetPackedGuide(context)
    if not slots then return nil, false end
    local data = slots[slot]
    local ordinal = data and data.indices.lookup[key]
    if not ordinal then return nil, true end
    if data.core then
        local range = data.ranges[key]
        if not range then return nil, true end
        local item = context.catalog.items[key]
        return {ranked = {range}, verified = {range}, recommended = {range}, strength = {}, leading = {},
            item = item, slot = slot, context = context, data = data, ordinal = key,
            note = self:GetReviewedGuideEffect(context, item)}, true
    end
    if data.fixed and not context.catalog.data.items[key] then return nil, true end
    local ranked, verified, recommended, strength, leading = readRanges(data, ordinal)
    if not ranked then return nil, true end
    local item = context.catalog.items[key]
    local record = { ranked = ranked, recommended = recommended, strength = strength, leading = leading,
        item = item, slot = slot, verified = verified, ordinal = ordinal, data = data, context = context,
        note = self:GetReviewedGuideEffect(context, item) }
    if not cheap then
        for _, range in ipairs(ranked) do
            range.firstEntry = resolve(data, context, ordinal, range.firstLevel, inside(verified, range.firstLevel))
            range.lastEntry = range.firstLevel == range.lastLevel and range.firstEntry
                or resolve(data, context, ordinal, range.lastLevel, inside(verified, range.lastLevel))
        end
    end
    return record, true
end

function rating:GetPackedLevelingSuccessor(record, placement)
    local leading = self:LevelingRangeAt(record.leading, placement.level)
    if not leading or leading.firstLevel > placement.level or leading.lastLevel < placement.level then return end
    for level = leading.lastLevel + 1, addon.maxLevelingLevel do
        if inside(record.ranked, level) and not inside(record.leading, level) then
            local data = record.data
            local levelState = state(data, level)
            if levelState.leader > 0 then
                local flagged = packedRead(data.archive, levelState.order, (levelState.leader - 1) * 3 + 1, 3)
                local key = data.indices.keys[flagged % 131072]
                local item = record.context.catalog.items[key]
                return {level = level, name = item.name, conditional = flagged >= 131072 or placement.conditional}
            end
        end
    end
end

function rating:PackedGuideRowInfo(context, slot, ordinal, targetLevel)
    local slots = self:GetPackedGuide(context)
    local data = slots and slots[slot]
    if not data then return end
    local key = data.indices.keys[ordinal]
    local record = self:GetPackedLevelingRecord(context, slot, key, true)
    if not record then return end
    local level = targetLevel or context.level
    local range = self:LevelingRangeAt(record.recommended[1] and record.recommended or record.ranked, level)
    local routeLevel, order = level, record.recommended[1] and 1 or 4
    if range.firstLevel > level then routeLevel, order = range.firstLevel, 2
    elseif range.lastLevel < level then routeLevel, order = range.lastLevel, 3 end
    local eligible = self:LevelingRangeAt(record.ranked, level)
    local evaluation = math.min(eligible.lastLevel, math.max(eligible.firstLevel, level))
    if targetLevel then
        routeLevel, order = evaluation, evaluation > context.level and 2 or evaluation < context.level and 3 or 1
    end
    local placement = self:GetPackedGuideEntry(context, slot, key, evaluation)
    if not placement then return end
    return record, placement, routeLevel, order, evaluation == level
end

-- Publish a saved record only after its graph has been encoded and checked.
-- References are plain records. Runtime contexts and rows are rebuilt on demand.
local CACHE_VERSION = 12

local function stableValue(value)
    local kind = type(value)
    if kind == "string" then return #value .. ":" .. value end
    if kind ~= "table" then return kind .. ":" .. tostring(value) end
    local fields = {}
    for key, field in pairs(value) do
        if key ~= "ownedItems" and type(field) ~= "function" then
            fields[#fields + 1] = stableValue(key) .. "=" .. stableValue(field)
        end
    end
    table.sort(fields)
    return "{" .. table.concat(fields, ";") .. "}"
end

-- The ordinary record doubles as the write journal. Until the last
-- checkpoint it is immediately readable, including after PLAYER_LOGOUT.
local storage = {}
do
    local blockSize = 8192

    -- A bucket selector and corruption check, never a proof of equality.
    local function fingerprint(s, step)
        local hash, byte = #s, string.byte
        for i = 1, #s, 4 do
            local a, b, c, d = byte(s, i, i + 3)
            hash = (hash * 65599 + a + (b or 0) * 256 + (c or 0) * 65536 + (d or 0) * 16777216) % 4294967291
            if step and i % 4096 == 1 then step() end
        end
        return hash
    end

    -- Preserve sparse arrays, embedded separators, false and exact doubles.
    -- Only the flat node graph goes through this codec, never executable Lua.
    local function pack(value, step, advice)
        local parts, numbers = {}, {}
        -- Only advice lacks the comparison encoder's string dictionary.
        -- Define a local symbol once, then refer to the same exact bytes.
        local symbols, count = advice and {}, 0
        local function put(v)
            local kind = type(v)
            if kind == "table" then
                parts[#parts + 1] = "{"
                local n = 0
                for i, child in ipairs(v) do
                    n = i
                    put(child)
                end
                parts[#parts + 1] = "|"
                local keys
                for k in pairs(v) do
                    if type(k) ~= "number" or k < 1 or k > n or k % 1 ~= 0 then
                        keys = keys or {}
                        keys[#keys + 1] = k
                    end
                end
                if keys then
                    table.sort(keys, function(a,b) return stableValue(a) < stableValue(b) end)
                    for _, k in ipairs(keys) do put(k); put(v[k]) end
                end
                parts[#parts + 1] = "}"
            elseif kind == "number" then
                local encoded = numbers[v]
                if not encoded then
                    local short = tostring(v)
                    encoded = "n" .. (tonumber(short) == v and short or ("%.17g"):format(v)) .. ";"
                    numbers[v] = encoded
                end
                parts[#parts + 1] = encoded
            elseif kind == "boolean" then parts[#parts + 1] = v and "t" or "f"
            elseif symbols and #v >= 4 then
                local ref = symbols[v]
                if ref then parts[#parts+1] = ref
                elseif count < 128 then
                    count = count + 1
                    symbols[v] = "@" .. count .. ";"
                    parts[#parts+1] = "!" .. #v .. ":" .. v
                else parts[#parts+1] = #v .. ":" .. v end
            else parts[#parts + 1] = #v .. ":" .. v end
            if #parts % 64 == 0 then step() end
        end
        put(value)
        return table.concat(parts)
    end

    local function unpackData(s)
        local pos, symbols = 1
        local function get()
            local tag = s:sub(pos,pos)
            pos = pos + 1
            if tag == "{" then
                local t = {}
                while s:sub(pos,pos) ~= "|" do t[#t + 1] = get() end
                pos = pos + 1
                while s:sub(pos,pos) ~= "}" do
                    local k = get()
                    t[k] = get()
                end
                pos = pos + 1
                return t
            elseif tag == "t" then return true
            elseif tag == "f" then return false
            elseif tag == "@" then
                local last = assert(s:find(";", pos, true))
                local value = assert(symbols[tonumber(s:sub(pos,last-1))])
                pos = last + 1
                return value
            elseif tag == "n" then
                local last = assert(s:find(";", pos, true))
                local n = assert(tonumber(s:sub(pos,last-1)))
                pos = last + 1
                return n
            end
            local first = tag == "!" and pos or pos-1
            local start = assert(s:find(":",first,true))
            local length = assert(tonumber(s:sub(first,start-1)))
            assert(length >= 0 and start + length <= #s and length % 1 == 0)
            pos = start + length + 1
            local value = s:sub(start+1,pos-1)
            if tag == "!" then
                symbols = symbols or {}
                assert(#symbols < 128)
                symbols[#symbols+1] = value
            end
            return value
        end
        local value = get()
        assert(pos == #s + 1)
        return value
    end

    local function call(fn, ...)
        if type(fn) ~= "function" then return end
        local ok, value = pcall(fn, ...)
        if ok and addon.IsReadableValue(value) and type(value) == "string" then return value end
    end

    local function inflate(data)
        local api = C_EncodingUtil
        local compressed = api and call(api.DecodeBase64, data)
        if compressed then return call(api.DecompressString, compressed) end
    end

    local function compress(s)
        local api = C_EncodingUtil
        local method = Enum and Enum.CompressionMethod and Enum.CompressionMethod.Deflate
        local speed = Enum and Enum.CompressionLevel and Enum.CompressionLevel.OptimizeForSpeed
        if api and method and speed then
            local raw = call(api.CompressString, s, method, speed)
            local encoded = raw and call(api.EncodeBase64, raw)
            if encoded and #encoded < #s and inflate(encoded) == s then return "z" .. encoded end
        end
        return "r" .. s
    end

    -- Grow a small part of the directory at a time. A single hash table
    -- forced a multi-megabyte resize inside one uninterruptible assignment.
    local function bucket(root, id, create)
        local hash = tonumber(id:match("^%d+"))
        if not hash then return end
        local slot = hash % 256
        local blocks = type(root.blocks) == "table" and root.blocks[slot]
        if type(blocks) ~= "table" then
            if not create then return end
            blocks = {}
            root.blocks[slot] = blocks
        end
        local counts = type(root.references) == "table" and root.references[slot]
        if type(counts) ~= "table" then
            if not create then return blocks end
            counts = {}
            root.references[slot] = counts
        end
        return blocks, counts
    end

    local function readBlock(root, id)
        local blocks = bucket(root, id)
        local data = blocks and blocks[id]
        if type(data) ~= "string" or #data > blockSize + 1 then return end
        local tag = data:sub(1,1)
        local s = tag == "r" and data:sub(2) or tag == "z" and inflate(data:sub(2))
        if s and #s <= blockSize and fingerprint(s) == tonumber(id:match("^%d+")) then return s end
    end

    -- Repeated comparison layouts reuse the same small set of blocks.
    -- Limit the hot set, never the persistent history. Verify the actual
    -- stored bytes on every hit, including after a repair or replacement.
    local recent, cursor = {}, 0
    local function prepare(root, s, step)
        local chunks = {}
        for i = 1, #s, blockSize do
            step(.22)
            local raw = s:sub(i,i+blockSize-1)
            local hit = recent[raw]
            local id = hit and hit[1] or tostring(fingerprint(raw, step))
            local blocks = bucket(root, id)
            local existing = blocks and blocks[id]
            if hit and existing == hit[3] then
                chunks[#chunks+1] = hit
            else
                local encoded
                if existing and readBlock(root, id) == raw then encoded = existing
                else step(.16); encoded = compress(raw) end
                local chunk = {id, raw, encoded}
                chunks[#chunks+1] = chunk
                cursor = cursor % 32 + 1
                local old = recent[cursor]
                if old and recent[old[2]] == old then recent[old[2]] = nil end
                recent[cursor], recent[raw] = chunk, chunk
            end
        end
        return chunks
    end

    local function publish(root, chunks)
        local ids = {}
        for i, chunk in ipairs(chunks) do
            local id, collision = chunk[1], 0
            local blocks, counts = bucket(root, id, true)
            while blocks[id] and blocks[id] ~= chunk[3] and readBlock(root, id) ~= chunk[2] do
                collision = collision + 1
                id = chunk[1] .. "." .. collision
            end
            blocks[id] = blocks[id] or chunk[3]
            counts[id] = (tonumber(counts[id]) or 0) + 1
            ids[i] = id
        end
        return table.concat(ids,",")
    end

    local function checksum(record, key)
        return fingerprint(key .. "/" .. record.root .. "/" .. (record.dependencies or "")
            .. "/" .. record.nodes .. "/" .. (record.strings or "")
            .. (record.deltaText and ("/" .. record.deltaText) or ""))
    end

    local function intact(record, key)
        return type(record.nodes) == "string" and (record.strings == nil or type(record.strings) == "string")
            and type(record.root) == "string" and (not record.dependencies or type(record.dependencies) == "string")
            and (record.deltaText == nil or type(record.deltaText) == "string")
            and record.packed == checksum(record, key)
    end

    function storage.release(root, record, key)
        if not record.packed or not intact(record, key) or type(root.references) ~= "table"
            or type(root.blocks) ~= "table" then return end
        for _, ids in ipairs({record.nodes, record.strings}) do
            if type(ids) == "string" then
                for id in ids:gmatch("[^,]+") do
                    local blocks, counts = bucket(root, id)
                    local count = counts and counts[id]
                    if type(count) == "number" then
                        counts[id] = count - 1
                        if count == 1 then blocks[id], counts[id] = nil, nil end
                    end
                end
            end
        end
    end

    local function expand(root, ids, step)
        if type(ids) ~= "string" then return end
        local parts = {}
        for id in ids:gmatch("[^,]+") do
            if step then step(.18) end
            local s = readBlock(root, id)
            if not s then return end
            parts[#parts+1] = s
        end
        local ok, value = pcall(unpackData, table.concat(parts))
        if ok and type(value) == "table" then return value end
    end

    function storage.open(root, record, key, step)
        -- The packer may publish while a consumer yields in the decoder.
        local copy = {}
        for k, v in pairs(record) do copy[k] = v end
        if not record.packed then
            if type(record.nodes) == "table" then return copy end
            return
        end
        if not intact(record, key) then return end
        copy.nodes = expand(root, record.nodes, step)
        if record.strings then copy.strings = expand(root, record.strings, step) end
        if copy.nodes and (not record.strings or copy.strings) then return copy end
    end

    function storage.resume(root)
        local pending = root.pending
        if rating.storageJobRoot == root or type(pending) ~= "table" or not next(pending) then return end
        local function current() return addon:GetCharacterDB().guideComparisons == root end
        local job
        job = rating:QueueWork(6, function(step)
            while current() and next(pending) do
                step()
                local scope, keys = next(pending)
                if not scope then return end
                if type(keys) ~= "table" or not next(keys) then
                    pending[scope] = nil
                    keys = {}
                end
                local key = next(keys)
                local store = key and root.comparisons[scope]
                local record = store and store[key]
                if type(record) == "table" and not record.packed and type(record.nodes) == "table" and type(record.root) == "string" then
                    local nodes = prepare(root, pack(record.nodes, step, not record.strings), step)
                    local strings = record.strings and prepare(root, pack(record.strings, step), step)
                    step(.25)
                    if current() and store == root.comparisons[scope] and record == store[key] and not record.packed then
                        if type(root.blocks) ~= "table" then root.blocks = {} end
                        if type(root.references) ~= "table" then root.references = {} end
                        record.nodes = publish(root, nodes)
                        record.strings = strings and publish(root, strings)
                        record.packed = checksum(record, key)
                    end
                end
                if key and root.comparisons[scope] == store and (not store or store[key] == record) then
                    keys[key] = nil
                    if not next(keys) then pending[scope] = nil end
                end
            end
        end, current, nil, false, function()
            if rating.storageJob == job then rating.storageJob, rating.storageJobRoot = nil, nil end
        end)
        job.adviceBackground, job.stepReserveMs = true, .12
        rating.storageJobRoot = root
        rating.storageJob = rating:TagWork(job, "saved record maintenance", "compact", "completed records")
    end

    -- Resume interrupted writes once at load, independently of passive reads.
    function rating:ResumeSavedRecords()
        local root = addon:GetCharacterDB().guideComparisons
        if type(root) == "table" and root.version == CACHE_VERSION and type(root.comparisons) == "table" then
            storage.resume(root)
        end
    end

    function storage.queue(cache, scope, key)
        local root = cache.root
        root.pending = root.pending or {}
        local keys = root.pending[scope] or {}
        root.pending[scope], keys[key] = keys, true
        storage.resume(root)
    end

    -- Intern large validation fields separately. Numeric slots are probed
    -- against exact bytes, so a hash collision cannot change the scope.
    function storage.shared(values, value, step, lookup)
        local key = stableValue(value)
        local id = fingerprint(key, step)
        while values[id] ~= nil do
            if type(values[id]) == "table" and stableValue(values[id]) == key then return id end
            id = id + 1
        end
        if lookup then return end
        values[id] = value
        return id, #key
    end

    -- Long signatures often share most of their contents across loadouts.
    -- Anchor chunks at the end so a variable-length leading field does not
    -- shift every boundary. A token is accepted only for identical bytes.
    -- The original keys remain readable and take precedence on upgraded saves.
    local fragmentHints, hintSlot = {}, 0
    local function fragments(root, value, lookup, step)
        local pool = root.fragments
        if type(pool) ~= "table" then
            if lookup or pool ~= nil then return end
            pool = {}
            root.fragments = pool
        end
        local parts = {}
        for last = #value, 1, -1024 do
            if step and #parts % 8 == 0 then step() end
            local part = value:sub(math.max(1, last - 1023), last)
            local id = fragmentHints[part]
            if not id then
                id = fingerprint(part)
                hintSlot = hintSlot % 128 + 1
                local old = fragmentHints[hintSlot]
                if old then fragmentHints[old] = nil end
                fragmentHints[part], fragmentHints[hintSlot] = id, part
            end
            local bucket, serial = pool[id]
            if bucket ~= nil then
                if type(bucket) ~= "table" then return end
                for token, bytes in pairs(bucket) do
                    if bytes == part and type(token) == "number" then serial = token; break end
                end
            end
            if not serial then
                if lookup then return end
                -- A missing slot must never give a colliding new fragment
                -- access to the original fragment's comparison history.
                serial = (root.fragmentSerial or 0) + 1
                root.fragmentSerial = serial
                if not bucket then bucket = {}; pool[id] = bucket end
                bucket[serial] = part
            end
            parts[#parts + 1] = id .. ":" .. serial
        end
        return "@" .. table.concat(parts, ",")
    end

    function storage.scope(root, scope, lookup)
        if not root or type(scope) ~= "string" or #scope < 4096 or root.comparisons[scope] then return scope end
        local prefix = scope:match("^advice/") or scope:match("^badge/2/")
        if not prefix then return scope end
        local key = fragments(root, scope, lookup)
        return key and (prefix .. key) or scope
    end

    function storage.field(root, value)
        if type(value) ~= "string" or value:sub(1,1) ~= "@" then return value end
        local pool, parts = root.fragments, {}
        for id, serial in value:gmatch("(%d+):(%d+)") do
            local bucket = type(pool) == "table" and pool[tonumber(id)]
            local part = type(bucket) == "table" and bucket[tonumber(serial)]
            if type(part) ~= "string" then return end
            parts[#parts+1] = part
        end
        for i = 1, math.floor(#parts/2) do
            local j = #parts+1-i
            parts[i], parts[j] = parts[j], parts[i]
        end
        return table.concat(parts)
    end

    function storage.intern(values, value, step, lookup, root)
        -- Native signatures can exceed 64 KiB. Sample only to locate a
        -- bucket, then compare the entire string before accepting its ID.
        local bucket = value
        if #value > 1024 then
            local middle = math.floor(#value / 2)
            bucket = #value .. value:sub(1,256) .. value:sub(middle,middle+255) .. value:sub(-256)
        end
        local id = fingerprint(bucket, step)
        if values[id] == value then return id end
        local compact = #value >= 4096 and fragments(root, value, lookup, step) or value
        while values[id] and values[id] ~= compact do
            if values[id] == value then return id end
            id = id + 1
        end
        if not values[id] then
            if lookup then return end
            values[id] = compact
        end
        return id
    end
end


-- Positional keys keep the same text ordering as stableValue's numeric
-- table keys, including holes and indexes with more than one digit.
local inputFields = {}
function rating:SavedInputKey(...)
    local count = select("#", ...)
    local order = inputFields[count]
    if not order then
        order = {}
        for index = 1, count do
            order[index] = {index = index, prefix = "number:" .. index .. "="}
        end
        table.sort(order, function(a, b) return a.prefix < b.prefix end)
        inputFields[count] = order
    end
    local values, fields = {...}, {}
    for _, field in ipairs(order) do
        local value = values[field.index]
        if value ~= nil and type(value) ~= "function" then
            fields[#fields + 1] = field.prefix .. stableValue(value)
        end
    end
    return "{" .. table.concat(fields, ";") .. "}"
end

function rating:SavedEffectKey(facts, link, temporary)
    local reviewed
    for _, rule in ipairs(facts and facts.effect_rules or {}) do
        if rule.review then
            reviewed = reviewed or {}
            reviewed[#reviewed + 1] = rule.review
        end
    end
    local set = facts and facts.effect_set
    if set and set.review then
        reviewed = reviewed or {}
        reviewed[#reviewed + 1] = set.review
    end
    local model = BigBiSListData.character_scoring
    local id = link and tonumber(link:match("item:%d+:(%d+)"))
    local tableOfRules = model and model.enchant_rules
    local enchant = id and tableOfRules and (tableOfRules[id] or tableOfRules[tostring(id)])
    local scorer = addon.ForeverScoring
    if id and id > 0 and scorer and GetBuildInfo then
        local _, build = GetBuildInfo()
        local adjusted = addon.IsReadableValue(build) and scorer:GetFlatEnchantTuning(id, tonumber(build))
        local catalog = scorer:PermanentEnchantCatalog(build)
        local supplement = catalog and catalog.flat[tostring(id)]
        if supplement and not adjusted and not (model.enchants[id] or model.enchants[tostring(id)]) then
            reviewed = reviewed or {}
            reviewed[#reviewed + 1] = self:SavedInputKey("enchant", id, supplement)
        end
        if adjusted then
            reviewed = reviewed or {}
            reviewed[#reviewed + 1] = adjusted.review
        end
    end
    if enchant and enchant.review and not enchant.temporary_weapon then
        reviewed = reviewed or {}
        reviewed[#reviewed + 1] = enchant.review
    end
    if temporary then
        local rule = addon.ForeverScoring:TemporaryWeaponEnchantRule(temporary.id)
        reviewed = reviewed or {}
        reviewed[#reviewed + 1] = temporary.key .. "/" .. (rule and rule.review or "?")
    end
    if reviewed then return table.concat(reviewed, "/") end
end

function rating:SavedItemEffectKey(id, link, temporary)
    local exact = link and self:NormalizeLink(tonumber(id), link) or not link and id and tostring(id)
    return self:SavedEffectKey(exact and self:GetPublishedFacts(exact), link, temporary)
end

-- At the ordinary Plan 24 inputs, both packages use +12 AP, the worn
-- weapon and 1% with a 2-second cooldown. The new Dwarf rate can change
-- trinket alternatives. Bind this equivalence to the reviewed rule itself.
local justiceReview = "8dbe2d4c398c990f20f8d81cf9409912aa682eb632ff20b9d06f7ba27e84ebb3"
local function ordinaryWornJustice(id, effect)
    return tonumber(id) == 11815 and effect == justiceReview
end

local function ownedEffectKey(owned, checkpoint)
    if owned.savedReviewedEffects ~= nil then return owned.savedReviewedEffects or nil end
    local effects, equivalent = nil, true
    local function inspect(item, worn)
        local key = rating:SavedItemEffectKey(item.item_id, item.item_link, item.temporaryEnchant)
        if key then
            effects = effects or {}
            effects[tostring(item.item_id) .. "/" .. key] = true
            equivalent = equivalent and worn and ordinaryWornJustice(item.item_id, key)
        end
    end
    for _, item in pairs(owned.equippedSlots or {}) do
        if checkpoint then checkpoint() end
        inspect(item, true)
    end
    for _, item in ipairs(owned.gearCopies or {}) do
        if checkpoint then checkpoint() end
        inspect(item, false)
    end
    owned.savedEquivalentJustice = effects and equivalent or false
    owned.savedReviewedEffects = effects and stableValue(effects) or false
    return owned.savedReviewedEffects or nil
end

local function encounterEffectReason()
    local assumptions = addon.GetEncounterAssumptions and addon:GetEncounterAssumptions()
    if assumptions and (assumptions.creature or assumptions.targets or assumptions.duration or assumptions.mana
        or assumptions.areaCasts or assumptions.areaTargets) then
        return "encounter effect inputs"
    end
end

-- These compiler changes left every packed catalog and class byte-for-byte intact.
local compatibleCacheGenerations = {
    -- Ordered stat pricing and comparison evidence preserve both Guide bodies.
    ["29d5b144edf6b4fdb331a43ddf7676c914d11c279fc3a40653ee9a8d06a8cab1"] =
        "e09c7a4aaa94eb43f1adf9482e03a7629fd114af8a9b19cf3b552f4b632f271a",
    -- Reusing fixed slots within an ordered pair search preserves both Guide bodies.
    ["f778792b84b0521deef86c137a854be1d52b19f6c888c79b080d4b19ed9a7291"] =
        "e09c7a4aaa94eb43f1adf9482e03a7629fd114af8a9b19cf3b552f4b632f271a",
    -- The role and permanent Defense optimizations preserve both Guide bodies.
    ["39a72ab438de82452afa9cfb9c84f54b7b5593a15a52e3a1ec0aec766dbdbc46"] =
        "e09c7a4aaa94eb43f1adf9482e03a7629fd114af8a9b19cf3b552f4b632f271a",
    -- Ordered ring scoring changes no Guide rows. Prior numerical and
    -- derived records are checked individually before their first use.
    ["1b0b099dc4f8b5516e9b69c9a486b0644118f4ac3e871db5805f8b1ded41e6c5"] =
        "e09c7a4aaa94eb43f1adf9482e03a7629fd114af8a9b19cf3b552f4b632f271a",
    -- Preparing fixed talent and effect inputs leaves both Guide bodies
    -- identical to b6f02240 and the installed 15b49a4e.
    ["dec12566aa9854f0fce3c1870c0e427426dba8bbfac3094e8138ac7968788859"] =
        "e09c7a4aaa94eb43f1adf9482e03a7629fd114af8a9b19cf3b552f4b632f271a",
    -- Reusing pair contributions preserves every catalog and class byte
    -- from 1b33360d and the installed 15b49a4e Guide.
    ["9582ce79bd5174e864959d9e8f056fb6740a1f3c3ce8087470567f4b5b184fc7"] =
        "e09c7a4aaa94eb43f1adf9482e03a7629fd114af8a9b19cf3b552f4b632f271a",
    -- Skip discarded talent deltas during reference scoring. The catalog and
    -- all nine rebuilt class packs match the 15b49a4e payloads byte for byte.
    ["4b7a76af122cb7bb0d0946e85f1df2c57afb8df645538449b7785c538581d086"] =
        "e09c7a4aaa94eb43f1adf9482e03a7629fd114af8a9b19cf3b552f4b632f271a",
    -- Isolating simultaneous equipment proposals leaves the packed catalog
    -- and nine class sections byte-identical to 67d332a2.
    ["3b63f56d59660cfae2cd634e79bb5a452e3921f033e198967bcbfb066bc0e13c"] =
        "e09c7a4aaa94eb43f1adf9482e03a7629fd114af8a9b19cf3b552f4b632f271a",
    -- Tier 1 purpose selection only. The catalog and nine class sections
    -- match 55126ede byte for byte after the full producer rebuild.
    ["77f9856807b9d56962f3ed1c19eb144aac7e962250921ba5908c160c07a97d4a"] =
        "e09c7a4aaa94eb43f1adf9482e03a7629fd114af8a9b19cf3b552f4b632f271a",
    -- Worn-slot grade selection changed. The catalog and all nine packed
    -- class sections match c3973976, which uses the same cache identity.
    ["9e0251cb406bab0d9ca7ebdbee9763a690ba86301d27dfc3656247995059fd8d"] =
        "e09c7a4aaa94eb43f1adf9482e03a7629fd114af8a9b19cf3b552f4b632f271a",
    -- Plan 39 changes the raid route lookup in DataIndex. Both packed bodies
    -- are byte-identical to 3a8c6f9e after the header and generation guard.
    ["acf1c8d077237cf6afab422a7a164168d11ffadd1b2bfd45aef38121523e5e0e"] =
        "e09c7a4aaa94eb43f1adf9482e03a7629fd114af8a9b19cf3b552f4b632f271a",
    -- Plan 38 changes raid presentation only. Both packed bodies match 0d55704e.
    ["4110593d1c272a4b3cc73ae2e27c0608ed3553961d849d6a3bab5f00923fcfc5"] =
        "2fc9c547d40ff0221d3984e4a97a6abc69be371fbccac4b3424b471383d1a474",
    -- Plan 34 native restriction and variant retries preserve both packed bodies.
    ["0d55704e0337a93ca627e5380f9634c5812718c1aada930fbe40e226a76c6633"] =
        "2fc9c547d40ff0221d3984e4a97a6abc69be371fbccac4b3424b471383d1a474",
    -- Plan 37 regenerated both indexes after changing recommendation history.
    -- Only headers and generation guards differ from 8cd72ff1.
    ["1479de33c10fd0b6a41ba1ab9ebc7d22a54d3340bb56d46b73bcfb2f8aac6706"] =
        "2fc9c547d40ff0221d3984e4a97a6abc69be371fbccac4b3424b471383d1a474",
    -- Guide-only browsing and literal encoding preserve all decoded catalog and rank bytes.
    ["8cd72ff1eba46eec77009b66b376f17f94451e90038ad09dca8eff6f2a773f67"] =
        "2fc9c547d40ff0221d3984e4a97a6abc69be371fbccac4b3424b471383d1a474",
    -- Plan 34 changed only the generated headers and guards. Tooltip
    -- presentation is versioned separately from the numerical records.
    ["00b40fbee31d0dda465e3eb8f57630219e149cbbb17000e22d58a58748d08efc"] =
        "2fc9c547d40ff0221d3984e4a97a6abc69be371fbccac4b3424b471383d1a474",
    ["99bbf262c39705d4bdbf06c87f749fe916cc2662a95677a1c468008fdea784af"] =
        "2fc9c547d40ff0221d3984e4a97a6abc69be371fbccac4b3424b471383d1a474",
    ["b636171e96cc2d28aed69803a74a13281dd4ec0e4c290d31e1664c7adda33cd3"] =
        "e708de0faace6d7627cfc2ad109ed0cbaca4fb18c360b3997f9265e36b1b4760",
    ["5391d248e8a5737d897da70953eebc3bf0a6b875e886a04c1e54dcde44e85b3a"] =
        "e708de0faace6d7627cfc2ad109ed0cbaca4fb18c360b3997f9265e36b1b4760",
    ["3bafdd3c76c9785fe4c656848c413e0bd6281ca12734c1c118b237a5e9453b2f"] =
        "e708de0faace6d7627cfc2ad109ed0cbaca4fb18c360b3997f9265e36b1b4760",
    ["6612236f7f7832770f73414d9419da6d4305a65dde208fc3627e1dccee704c20"] =
        "f02749873e3dd469363b28b80b9074671ba33a1e0479a03e4b6159dac11b9c05",
    ["b6d049c89151e8fbf1c3364e680f31732645d3cdaf99dcd3d5fad28b0564e55d"] =
        "f02749873e3dd469363b28b80b9074671ba33a1e0479a03e4b6159dac11b9c05",
    ["36f9820796fff7d7ba61fb68a808eb921af5d1dafdd3b46aa60d7025383834ab"] =
        "ece6b0eae91c98bc21291586dd83084960f88f4968e67f5586321aa1a7362482",
    ["1f2eaff23fcde2f4397c33fc746823acd67347f151a1ffac8d1dcddd09cceadc"] =
        "ef224fcd746a7702d3ab9a9f4bde9714ec74f6cac5bbebea22acdbdab8230b38",
    ["c89b3f3f53f9ca79f5ab4ef9f2e58cdc5b1c645c0cf09743d73326062a7f664a"] =
        "ef224fcd746a7702d3ab9a9f4bde9714ec74f6cac5bbebea22acdbdab8230b38",
    ["1954e8533feed6499e87ef948b162cc182aa0adb5d179e9c41d3c98d01ac4bd2"] =
        "ef224fcd746a7702d3ab9a9f4bde9714ec74f6cac5bbebea22acdbdab8230b38",
    ["de3fb9356eb63ac1a0854ede5c94d43f3bc27a295a75bc65d33075ddb3aaf3fc"] =
        "ef224fcd746a7702d3ab9a9f4bde9714ec74f6cac5bbebea22acdbdab8230b38",
    ["b9485c43eca9a7a272f35138329a7a0aa1cca20d1163322e979d1e912a3a7e72"] =
        "ef224fcd746a7702d3ab9a9f4bde9714ec74f6cac5bbebea22acdbdab8230b38",
    ["55c4c3dce7b9149d48f85d1402d7e0f091115bb973f0ad212d403d5c1a1bfb7a"] =
        "ef224fcd746a7702d3ab9a9f4bde9714ec74f6cac5bbebea22acdbdab8230b38",
    ["b9443e8c1301ad6c221370f8cf1f4251f2cf40de46c0059acabbb2607b29c400"] =
        "8f0718b9088bf3db2e76fe539de23e15e99f25654d24ed966172017f5ebdad8a",
}

-- Both packed Guides have identical catalog and rank data. The two older
-- clients also keep their original scoring and item-effect facts.
local historicalGuide = {
    source = "3365c4bedb3cbaeeb1dde76c18168d96c2df56081480fb1b855881d09b59fdae",
    compiler = "e708de0faace6d7627cfc2ad109ed0cbaca4fb18c360b3997f9265e36b1b4760",
    previousSource = "b90d5cb7297f49a3b90f484a94c0ba9b7a116b40e5137e7f4a565395b6169c26",
    previousCompiler = "f02749873e3dd469363b28b80b9074671ba33a1e0479a03e4b6159dac11b9c05",
}

-- These packages saved the same graph format. Each consumer still checks
-- its exact item, view and loadout dependencies before restoring an answer.
local effectUpgrade = {
    from = {
        {"1131e39fb032cb6dac06288f183b09c5fbb5fd517a675a117f52d07151912bfc",
            "ef224fcd746a7702d3ab9a9f4bde9714ec74f6cac5bbebea22acdbdab8230b38"},
        {"befd71c3c97b4dc83da0f25cfc55519edca5df7a7f2ccc8c565bf77503070be5",
            "8f0718b9088bf3db2e76fe539de23e15e99f25654d24ed966172017f5ebdad8a"},
        {"6dc683e1074745bc55342fb0fda224950573e65707ebea990060925342168c13",
            "bf941dadbdb5767f837b201591a2473478453ec8313d62cb443b7d64f26f445b", temporaryWeaponsOnly = true},
        {"6dc683e1074745bc55342fb0fda224950573e65707ebea990060925342168c13",
            "868f04ad60d777e15055e96633c8712428715700f57a7dfb6f273c9b227c90d5", temporaryWeaponsOnly = true},
        {"6dc683e1074745bc55342fb0fda224950573e65707ebea990060925342168c13",
            "868851ce0c21c0fcb22f232486ae70ff9d6c7ffd3ca3edaaa6782197c1a5cd86", unchangedEffects = true},
    },
    toSource = "b90d5cb7297f49a3b90f484a94c0ba9b7a116b40e5137e7f4a565395b6169c26",
    toCompiler = "f02749873e3dd469363b28b80b9074671ba33a1e0479a03e4b6159dac11b9c05",
}

local function priorGeneration(key, compatible, saved)
    if compatible and type(saved) == "table" then
        for _, prior in ipairs(compatible) do
            if saved.generation == prior or (saved.generation == key and saved.effectUpgrade == prior) then return prior end
        end
    end
end

local function generation(saved)
    local scoring = BigBiSListData.character_scoring or {}
    local _, build
    if GetBuildInfo then _, build = GetBuildInfo() end
    local guid = UnitGUID and UnitGUID("player")
    -- A temporarily unavailable player identity during login cannot replace
    -- the previous character's validated SavedVariables generation.
    if UnitGUID and (not addon.IsReadableValue(guid) or type(guid) ~= "string" or guid == "") then return end
    if GetBuildInfo and (not addon.IsReadableValue(build) or not tonumber(build)) then return end
    local compilerGeneration = bundle and bundle.generation
    local page = BigBiSListData.published_gear
    local published = page and page.signature
    local previous = type(saved)=="table" and saved.publication
    local numerical = page and page.comparison_signature
    local function fingerprint(value)
        return type(value)=="string" and #value==64 and value:match("^[a-f0-9]+$")
    end
    if not fingerprint(previous) or not fingerprint(published) or not fingerprint(numerical)
        or saved.comparisonSignature~=numerical then
        previous = nil
    end
    local revision = addon.ForeverScoring.adviceModelRevision
    local memo = rating.savedGeneration
    if memo and memo.signature == source.guide_signature and memo.compiler == compilerGeneration
        and memo.version == scoring.version and memo.scoringBuild == scoring.build
        and memo.published == published and memo.previous == previous and memo.revision == revision
        and memo.build == build and memo.guid == guid then
        return memo.key, priorGeneration(memo.key, memo.compatible, saved), memo.effectBaselines, memo.priorPublication
    end
    local function identity(signature, compiler, publication)
        return rating:SavedInputKey(signature, compiler, scoring.version, scoring.build, revision, publication or published,
            addon.IsReadableValue(build) and build or false, addon.IsReadableValue(guid) and guid or false)
    end
    local cacheSource = source.guide_signature
    local cacheCompiler = compatibleCacheGenerations[compilerGeneration] or compilerGeneration
    local buildNumber = tonumber(build)
    -- The 71619 update adds build-specific inputs. Both packed Guide bodies
    -- match 4110593d, and Shahram's fixed modeled outcomes are unchanged.
    -- Never import an older generation into the newly qualified client.
    if (buildNumber == 71139 or buildNumber == 71309 or buildNumber == 71346 or buildNumber == 71427)
        and cacheSource == "a7af5ca2782249929ca2758442741fbf25ba97e75e276023a8cbd1fd1527111d"
        and (cacheCompiler == "e09c7a4aaa94eb43f1adf9482e03a7629fd114af8a9b19cf3b552f4b632f271a"
            or cacheCompiler == "2fc9c547d40ff0221d3984e4a97a6abc69be371fbccac4b3424b471383d1a474") then
        cacheSource = "254a31db4b54cda91e6306688f9cacd871109d015e7991970ad20369f0750b3f"
        cacheCompiler = "2fc9c547d40ff0221d3984e4a97a6abc69be371fbccac4b3424b471383d1a474"
    end
    -- The 71427 rebuild has identical packed catalog and ranks. Only the
    -- three older clients retain the previous profile and effect identities.
    if (buildNumber == 71139 or buildNumber == 71309 or buildNumber == 71346)
        and cacheSource == "254a31db4b54cda91e6306688f9cacd871109d015e7991970ad20369f0750b3f"
        and (cacheCompiler == "2fc9c547d40ff0221d3984e4a97a6abc69be371fbccac4b3424b471383d1a474"
            or cacheCompiler == historicalGuide.compiler) then
        cacheSource, cacheCompiler = historicalGuide.source, historicalGuide.compiler
    end
    if (buildNumber == 71139 or buildNumber == 71309) and cacheSource == historicalGuide.source
        and cacheCompiler == historicalGuide.compiler then
        cacheSource, cacheCompiler = historicalGuide.previousSource, historicalGuide.previousCompiler
    end
    local key = identity(cacheSource, cacheCompiler)
    -- The two Ironfeather route corrections only affect publication data.
    -- Require the same character, scoring revision, client and Guide model.
    local priorPublication
    if previous and previous ~= published then
        -- Only sources changed. Match the complete preceding generation, including
        -- the compiler, scoring version, build and player, before reusing numbers.
        priorPublication = identity(cacheSource, cacheCompiler, previous)
    elseif published == "2855d5a6c399e1d9198193f872e88636ab029cee20bca7f27731275d920cff2d" then
        -- The Plan 38 publication predates comparison_signature. The two packages
        -- have byte-identical profiles, situations, set bonuses and Guide packs.
        priorPublication = identity(cacheSource, cacheCompiler, "b073df148ac415a4ec1c6eaf75b3959e793f9c3c0ef810a8b227512336a0a5ab")
        if buildNumber == 71427 and cacheCompiler == "2fc9c547d40ff0221d3984e4a97a6abc69be371fbccac4b3424b471383d1a474"
            and type(saved)=="table" and saved.generation~=priorPublication then
            priorPublication = identity(cacheSource, cacheCompiler, "e9e4716ca49a1c7fd9e5fbbd55e1e40a92334693f4b5d07658fc28e1983d2b8a")
        end
    end
    local compatible, effectBaselines
    -- A 71309 context changes the scoring inputs used by earlier packages' fallback.
    if buildNumber ~= 71309 and bundle and bundle.signature == source.guide_signature
        and cacheSource == effectUpgrade.toSource
        and cacheCompiler == effectUpgrade.toCompiler then
        compatible, effectBaselines = {}, {}
        for _, prior in ipairs(effectUpgrade.from) do
            local previous = identity(prior[1], prior[2])
            compatible[#compatible + 1] = previous
            if prior.unchangedEffects or prior.temporaryWeaponsOnly then effectBaselines[previous] = prior end
        end
    end
    rating.savedGeneration = {signature = source.guide_signature, compiler = compilerGeneration,
        version = scoring.version, scoringBuild = scoring.build, published = published, previous = previous,
        revision = revision, build = build, guid = guid, key = key, compatible = compatible,
        effectBaselines = effectBaselines, priorPublication = priorPublication}
    return key, priorGeneration(key, compatible, saved), effectBaselines, priorPublication
end

-- An exact singleton can be bound before WoW supplies its copy GUID.
-- Retain the saved GUID as a witness. Ambiguous historical GUIDs never match.
local function badgeCopyAlias(key)
    local guid = key:match(";number:3=%d+:(Item%-[%w%-]+);")
    if guid then return key:gsub(";number:3=%d+:Item%-[%w%-]+;", ";number:3=boolean:false;", 1), guid end
end

-- Share a completed singleton proof across the rows of one saved scope.
-- Any change to the scope makes the next direct read prove it again.
local directBadgeCopies = setmetatable({}, {__mode = "k"})

local function indexBadgeCopy(cache, entry, remove)
    if not entry.scope or entry.scope:sub(1,6) ~= "badge/" then return end
    directBadgeCopies[entry.store] = nil
    local alias, guid = badgeCopyAlias(entry.key)
    if not guid then return end
    cache.badgeCopies = cache.badgeCopies or {}
    local group = cache.badgeCopies[entry.scope] or {}
    local copies = group[alias] or {}
    if remove then
        copies[guid] = nil
        if not next(copies) then group[alias] = nil end
        if not next(group) then cache.badgeCopies[entry.scope] = nil end
    else
        cache.badgeCopies[entry.scope], group[alias], copies[guid] = group, copies, entry
    end
end

local function removeEntry(cache, entry, moving)
    indexBadgeCopy(cache, entry, true)
    if not moving then storage.release(cache.root, entry.record, entry.key) end
    entry.index[entry.key] = nil
    entry.store[entry.key] = nil
    cache.counts[entry.kind] = cache.counts[entry.kind] - 1
    local bytes = entry.record.bytes
    if entry.scope and not next(entry.store) then
        cache.root.comparisons[entry.scope] = nil
        cache.comparisons[entry.scope] = nil
        bytes = bytes + 4 * #entry.scope + 32
    end
    cache.root.bytes = cache.root.bytes - bytes
    cache.bytes[entry.kind] = cache.bytes[entry.kind] - bytes
end

local function usesOldEffects(cache, entry)
    return cache.effectStats and entry.record.effectsRechecked ~= cache.effectEpoch
end

local function previouslyCheckedEffects(cache, entry, owned)
    local epoch = cache.previousTemporaryWeaponEpoch
    return epoch ~= nil and (epoch == false or entry.record.effectsRechecked == epoch)
        and (cache.previousEffectsUnchanged or (owned.temporaryWeaponSignature or "") == "")
end

local function checkEffectEntry(cache, entry, reason, witness, replacementScope, replacementKey)
    if not usesOldEffects(cache, entry) then return true end
    local stats = cache.effectStats
    if reason then
        local invalidated = stats.invalidated[entry.kind]
        invalidated[reason] = (invalidated[reason] or 0) + 1
        local scope = replacementScope or entry.scope or false
        local pending = stats.pendingRebuilds[scope] or {}
        stats.pendingRebuilds[scope] = pending
        pending[replacementKey or entry.key] = reason
        removeEntry(cache, entry)
        return false
    end
    entry.record.effectsRechecked = cache.effectEpoch
    stats.retained[entry.kind] = stats.retained[entry.kind] + 1
    local reasons = stats.retainedReasons[entry.kind]
    witness = witness or "unchanged exact inputs"
    reasons[witness] = (reasons[witness] or 0) + 1
    return true
end

local function validSavedRecord(key, record)
    return type(key) == "string" and type(record) == "table"
        and (type(record.nodes) == "table" or type(record.packed) == "number" and type(record.nodes) == "string")
        and type(record.bytes) == "number" and record.bytes > #key and record.bytes < math.huge
end

local function indexSavedCache(builder, saved, current, priorEffects, effectBaseline, migrated)
    local shared = type(saved.shared) == "table" and saved.shared.inputs
    local cache = {root = saved, views = {}, comparisons = {}, counts = {views = 0, comparisons = 0, badges = 0},
        bytes = {views = 0, comparisons = 256 + 4 * #current, badges = 0}}
    if priorEffects and saved.effectUpgrade == priorEffects then
        cache.effectEpoch = saved.effectEpoch or 1
        if effectBaseline then
            cache.previousTemporaryWeaponEpoch = saved.previousTemporaryWeaponEpoch
            cache.previousEffectsUnchanged = effectBaseline.unchangedEffects
        end
        cache.effectStats = {migrated = migrated, initial = {views = 0, comparisons = 0, badges = 0},
            retained = {views = 0, comparisons = 0, badges = 0}, retainedReasons = {views = {}, comparisons = {}, badges = {}},
            invalidated = {views = {}, comparisons = {}, badges = {}}, rebuilt = {views = 0, comparisons = 0, badges = 0},
            rebuiltReasons = {views = {}, comparisons = {}, badges = {}}, writes = {views = 0, comparisons = 0, badges = 0},
            pendingRebuilds = {}}
    end
    if not cache.effectStats then
        builder.header = cache
        coroutine.yield()
    end
    local function load(kind, store, index, scope)
        for key, record in pairs(store) do
            coroutine.yield()
            if validSavedRecord(key, record) then
                local entry = {kind = kind, key = key, store = store, index = index, record = record, scope = scope}
                index[key], record.used = entry, nil
                cache.bytes[kind] = cache.bytes[kind] + record.bytes
                cache.counts[kind] = cache.counts[kind] + 1
                if usesOldEffects(cache, entry) then
                    cache.effectStats.initial[kind] = cache.effectStats.initial[kind] + 1
                end
                indexBadgeCopy(cache, entry)
            else store[key] = nil end
        end
    end
    load("views", saved.views, cache.views)
    if type(saved.bytes) ~= "number" or not (saved.bytes >= 0 and saved.bytes < math.huge) then
        saved.bytes = cache.bytes.views + cache.bytes.comparisons
    end
    builder.views = cache
    coroutine.yield()
    local function loadScope(kind, scope, store)
        local index = {}
        load(kind, store, index, scope)
        if next(index) then
            if scope:sub(1, 1) == "{" then cache.legacyComparisons = true end
            cache.comparisons[scope] = index
            cache.bytes[kind] = cache.bytes[kind] + 4 * #scope + 32
        else saved.comparisons[scope] = nil end
    end
    -- The saved scope/key tables already form an exact index. Bind only
    -- requested records. Badge aliases need the siblings in that one scope.
    -- Keep the full checkpointed reconciliation for effect migrations.
    local totals = saved.totals
    if not cache.effectStats and type(totals) == "table" and type(totals.comparisons) == "number"
        and type(totals.badges) == "number" then
        cache.counts = totals
        cache.counts.views = 0
        for _ in pairs(cache.views) do cache.counts.views = cache.counts.views + 1 end
        cache.legacyComparisons, cache.oldBadgeScopes = saved.legacyComparisons, saved.oldBadgeScopes
        setmetatable(cache.comparisons, {__index = function(scopes, scope)
            local store = saved.comparisons[scope]
            if type(store) ~= "table" then return end
            local index = {}
            local badge = scope:sub(1,6) == "badge/"
            local function bind(_, key)
                local record = store[key]
                if not validSavedRecord(key, record) then return end
                local entry = {kind = badge and "badges" or "comparisons", key = key,
                    store = store, index = index, record = record, scope = scope}
                index[key] = entry
                if badge then indexBadgeCopy(cache, entry) end
                return entry
            end
            if badge then
                for key in pairs(store) do bind(index, key) end
            else setmetatable(index, {__index = bind}) end
            scopes[scope] = index
            return index
        end})
        builder.badges = cache
        coroutine.yield()
        return cache
    end
    local adviceScopes = {}
    for scope, store in pairs(saved.comparisons) do
        coroutine.yield()
        local input = type(scope) == "string" and tonumber(scope:match("^result/3/(%d+)$"))
        if type(scope) == "string" and type(store) == "table"
            and (not input or type(shared) == "table" and type(shared[input]) == "table") then
            if scope:sub(1, 6) == "badge/" then loadScope("badges", scope, store)
            else adviceScopes[#adviceScopes + 1] = scope end
        else saved.comparisons[scope] = nil end
    end
    -- The first badge draw needs only validated marks and copy witnesses.
    -- Effect migrations reconcile the entire ledger before reusing marks.
    if not cache.effectStats then
        builder.badges = cache
        coroutine.yield()
    end
    for _, scope in ipairs(adviceScopes) do
        loadScope("comparisons", scope, saved.comparisons[scope])
    end
    saved.totals, saved.legacyComparisons = cache.counts, cache.legacyComparisons
    saved.bytes, saved.clock = cache.bytes.views + cache.bytes.comparisons + cache.bytes.badges, nil
    return cache
end

local function savedCache(section)
    if not (source and source.guide_signature) then return end
    local db = addon:GetCharacterDB()
    local saved = db.guideComparisons
    local current, priorEffects, effectBaselines, priorPublication = generation(saved)
    if not current then return nil, "identityPending" end
    local cache = rating.savedResults
    if cache and cache.root == saved and saved.generation == current then return cache end
    local builder = rating.savedResultsBuild
    if not builder or builder.root ~= saved or builder.generation ~= current then
        local effectBaseline = priorEffects and effectBaselines and effectBaselines[priorEffects]
        local migrated
        if type(saved) == "table" and saved.version == CACHE_VERSION and priorEffects and saved.generation == priorEffects then
            if effectBaseline then
                -- A predecessor can itself hold unvisited older records. Only its
                -- own records or ones it revalidated have the same static effects.
                saved.previousTemporaryWeaponEpoch = saved.effectUpgrade and (tonumber(saved.effectEpoch) or 1) or false
            else
                saved.previousTemporaryWeaponEpoch = nil
            end
            saved.generation, saved.effectUpgrade, migrated = current, priorEffects, true
            saved.effectEpoch = (tonumber(saved.effectEpoch) or 0) + 1
        elseif priorPublication and type(saved) == "table" and saved.version == CACHE_VERSION
            and saved.generation == priorPublication and not saved.effectUpgrade and type(saved.comparisons) == "table" then
            -- Rebuild views, badges and advice from current claims. Keep both
            -- numerical formats and their shared input and copy dictionaries.
            for scope in pairs(saved.comparisons) do
                if type(scope) ~= "string" or not (scope:match("^result/3/%d+$") or scope:sub(1, 1) == "{") then
                    saved.comparisons[scope] = nil
                end
            end
            saved.generation, saved.views, saved.totals, saved.bytes = current, {}, nil, nil
        elseif type(saved) ~= "table" or saved.version ~= CACHE_VERSION or saved.generation ~= current then
            saved = {version = CACHE_VERSION, generation = current, views = {}, comparisons = {}}
            db.guideComparisons = saved
        end
        local publication = BigBiSListData.published_gear
        if publication then
            saved.publication = publication.signature
            saved.comparisonSignature = publication.comparison_signature
        end
        if type(saved.views) ~= "table" then saved.views = {} end
        if type(saved.comparisons) ~= "table" then saved.comparisons = {} end
        builder = {root = saved, generation = current}
        builder.thread = coroutine.create(function()
            return indexSavedCache(builder, saved, current, priorEffects, effectBaseline, migrated)
        end)
        rating.savedResultsBuild = builder
    end
    -- Reads can stop at the verified envelope, view index, or badge index.
    local step = rating:GetWorkCheckpoint()
    while rating.savedResultsBuild == builder and db.guideComparisons == saved do
        if section and builder[section] then return builder[section] end
        local ok, result = coroutine.resume(builder.thread)
        if not ok or coroutine.status(builder.thread) == "dead" then
            rating.savedResultsBuild = nil
            if not ok then error(result, 0) end
            rating.savedResults = result
            return result
        end
        if step and not (section and builder[section]) then step() end
    end
    local complete = rating.savedResults
    if complete and complete.root == saved and db.guideComparisons == saved and saved.generation == current then
        return complete
    end
end

function rating:EnhancementRecords()
    local cache = savedCache()
    if not cache then return end
    local root = cache.root
    if type(root.enhancements) ~= "table" then root.enhancements = {} end
    return root.enhancements
end

local function storeRecord(cache, kind, key, record, scope, retained)
    local root = cache.root
    scope = storage.scope(root, scope)
    if scope and scope:sub(1,8) == "badge/1/" then root.oldBadgeScopes = true end
    if scope and scope:sub(1,1) == "{" then root.legacyComparisons = true end
    local stats = cache.effectStats
    if stats then
        record.effectsRechecked = cache.effectEpoch
        if not retained then
            stats.writes[kind] = stats.writes[kind] + 1
            local pendingScope = scope or false
            local pending = stats.pendingRebuilds[pendingScope]
            local reason = pending and pending[key]
            if reason then
                stats.rebuilt[kind] = stats.rebuilt[kind] + 1
                local reasons = stats.rebuiltReasons[kind]
                reasons[reason] = (reasons[reason] or 0) + 1
                pending[key] = nil
                if not next(pending) then stats.pendingRebuilds[pendingScope] = nil end
            end
        end
    end
    local index = scope and cache.comparisons[scope] or not scope and cache.views
    if index and index[key] then removeEntry(cache, index[key]) end
    local store = scope and root.comparisons[scope] or not scope and root.views
    local bytes = record.bytes
    if not store then
        store, index = {}, {}
        root.comparisons[scope], cache.comparisons[scope] = store, index
        bytes = bytes + 4 * #scope + 32
    end
    local entry = {key = key, kind = kind, index = index, store = store, record = record, scope = scope}
    store[key], index[key] = record, entry
    indexBadgeCopy(cache, entry)
    if kind == "comparisons" and not record.packed then storage.queue(cache, scope, key) end
    root.bytes = root.bytes + bytes
    cache.bytes[kind] = cache.bytes[kind] + bytes
    cache.counts[kind] = cache.counts[kind] + 1
end

local reference = "\001"
local rowKeys = {"item_id", "item_link", "stat_identity", "variant_id", "slot", "slotKey"}
local endgameRowKeys = {"item_id", "item_link", "stat_identity", "variant_id", "slot", "slotKey", "name", "published_pick",
    "slot_label", "slots", "for_label", "enhancement_slot", "kind_label", "leveling", "catalogOnly", "exactLookup",
    "entity_type", "entity_id", "spell_id", "slot_key", "copyIdentity", "variant_label", "rank_label",
    "class", "spec", "guide_bis", "slotRank", "slotRankTie", "purposeLabel", "ownership_label", "preparedLoss",
    "gearEffectCondition", "gearEffectDetail", "discoveryOnly", "discoveryPending", "discoveryRoute"}
local endgameOnDemand = {access_options = true, acquisition_display = true, bestUse = true, _access_context = true,
    item = true, guide_source_unknown = true, source = true, published_claims = true, future_phase = true,
    matched_access_option = true}
local endgameProjectionFields = {}
for _, key in ipairs(endgameRowKeys) do endgameProjectionFields[key] = true end

-- Allow for SavedVariables indentation, quoting and array comments.
local function fieldBytes(value)
    if type(value) == "string" then
        local _, escapes = value:gsub('[%z\001-\031\\"]', "")
        return #value + escapes * 3 + 2
    end
    return type(value) == "number" and 25 or 5
end

-- Stable references let a restored comparison bind to the current copy. The
-- bag slot is used only to order otherwise indistinguishable copies.
local function comparisonCopies(inventory, checkpoint)
    if inventory.comparisonCopies then return inventory.comparisonCopies end
    local ids, copies, stored, bySlotGroup = {}, {}, {}, {}
    for slot, instance in pairs(inventory.equipment) do
        ids[instance], copies[slot] = slot, instance
    end
    local byCopy = {}
    for _, instance in ipairs(inventory.copies) do
        if checkpoint then checkpoint() end
        if not ids[instance] then
            local entry = instance.entry
            local exact = rating:GetOwnedCopyKey(entry.item_id, instance.item_link) or entry.item_id
            local key = instance.state .. "/" .. exact
            local bucket = byCopy[key] or {}
            byCopy[key], bucket[#bucket + 1] = bucket, instance
        end
    end
    for key, bucket in pairs(byCopy) do
        table.sort(bucket, function(a, b)
            return tostring(a.entry.guid or a.entry.sourceId) < tostring(b.entry.guid or b.entry.sourceId)
        end)
        for index, instance in ipairs(bucket) do
            local id = key .. "/" .. index
            ids[instance], copies[id], stored[id] = id, instance, instance
            local group = rating:GetComparisonGroup(instance.facts)
            if group then
                local entries = bySlotGroup[group] or {}
                bySlotGroup[group], entries[id] = entries, instance
            end
        end
    end
    local result = {ids = ids, copies = copies, stored = stored, groups = bySlotGroup}
    inventory.comparisonCopies = result
    return result
end

local function sharedValue(cache, kind, value, checkpoint, lookupOnly)
    local root = cache.root
    if type(root.shared) ~= "table" then root.shared = {} end
    local values = root.shared[kind]
    if type(values) ~= "table" then values = {}; root.shared[kind] = values end
    if kind == "inputs" then
        local pool = root.shared.fields or {}
        root.shared.fields = pool
        local compact = {}
        for name, field in pairs(value) do
            if name ~= "purpose" and name ~= "defense" and type(field) == "string" and #field > 32 then
                field = storage.intern(pool, field, checkpoint, lookupOnly, root)
                if not field then return end
            end
            compact[name] = field
        end
        value = compact
    end
    local id, added = storage.shared(values, value, checkpoint, lookupOnly)
    if added then root.bytes = root.bytes + added end
    return id
end

local function readInputs(cache, id)
    local shared = cache.root.shared
    local saved = shared.inputs[id]
    if type(saved) ~= "table" then return end
    local value = {}
    for name, field in pairs(saved) do
        if type(field) == "number" then field = shared.fields and storage.field(cache.root, shared.fields[field]) end
        value[name] = field
    end
    return value
end

local layoutFields = {gear = true, before = true, after = true}

local function encodeRecord(value, owned, key, inputs, checkpoint, compactAdvice, compactView, comparison, browseProjection)
    local rootValue = value
    local nodes, indexes = {}, {}
    local bytes, invalid, hasCopies = fieldBytes(key) + 180, false, false
    local strings, stringIds
    if compactView then
        strings, stringIds = {}, {}
        bytes = bytes + 64
    end
    -- Large endgame views repeat the same keys and scalar values across thousands of rows.
    -- Keep the exact score change outside the reusable result layout.
    -- Numeric keys stay literal even when their value equals the delta.
    local exactList = not compactView and type(value)=="table" and type(value.assessments)=="table"
    local deltaText
    local delta = comparison and addon.IsReadableValue(rootValue.delta) and rootValue.delta
    local function atom(value, isValue)
        if type(value) == "number" then
            if isValue and value == delta then
                if not deltaText then deltaText = ("%.17g"):format(value) end
                return "d"
            end
            return "n" .. ("%.17g"):format(value) .. ";"
        end
        if type(value) == "boolean" then return value and "t" or "f" end
        if value:sub(1, 1) == reference and value:sub(2, 2) ~= reference then return "r" .. value:sub(2) .. ";" end
        local id = stringIds[value]
        if not id then
            id = #strings + 1
            strings[id], stringIds[value] = value, id
            bytes = bytes + 24 + fieldBytes(value)
        end
        return "s" .. id .. ";"
    end
    local encode
    local inventory = comparison and comparison.inventory or rating.snapshot == owned and rating.inventory
    local exactCopies = comparison and inventory and comparisonCopies(inventory, checkpoint)
    local instances = inventory and inventory.savedCopyReferences
    if inventory and not instances then
        instances = {}
        for slot, instance in pairs(inventory.equipment) do instances[instance] = slot end
        for index, instance in ipairs(inventory.copies) do
            if not instances[instance] then instances[instance] = index end
        end
        inventory.savedCopyReferences = instances
    end
    local function external(value, tag, ...)
        local index = #nodes + 1
        local node = {tag, ...}
        nodes[index], indexes[value] = node, reference .. index
        bytes = bytes + 26
        for _, field in ipairs(node) do bytes = bytes + 24 + fieldBytes(field) end
        return indexes[value]
    end
    function encode(value)
        if invalid then return end
        if not addon.IsReadableValue(value) then invalid = true; return end
        local kind = type(value)
        if kind == "string" then
            return value:sub(1, 1) == reference and reference .. value or value
        elseif kind == "number" then
            if value == math.huge then return reference .. "+" end
            if value == -math.huge then return reference .. "-" end
            if value ~= value then invalid = true; return end
            -- The Lua writer shortens numeric literals in ordinary tables.
            -- Preserve the exact noninteger values without having to unpack
            -- every key and flag in a validated list before its first draw.
            if exactList and value~=math.floor(value) then
                return reference.."n"..("%.17g"):format(value)
            end
            return value
        elseif kind == "boolean" or kind == "nil" then return value
        elseif kind ~= "table" then invalid = true; return end
        if indexes[value] then return indexes[value] end
        if checkpoint then checkpoint() end
        if not rating:HydrateSavedRow(value, checkpoint) then invalid = true; return end
        if compactAdvice and (value.method == "AddLine" or value.method == "AddDoubleLine") and type(value.values) == "table" then
            -- A tooltip line is immutable presentation data. Keep its arguments in the node itself.
            local args = {}
            for index, argument in pairs(value.values) do
                if type(index) ~= "number" or index < 1 or index > 16 or index ~= math.floor(index) then invalid = true; return end
                args[index] = encode(argument)
            end
            local style = value.style and encode(value.style) or false
            local code = external(value, "line", value.method, style)
            local node = nodes[#nodes]
            for index, argument in pairs(args) do
                node[index + 3] = argument
                bytes = bytes + 24 + fieldBytes(argument)
            end
            return code
        end
        if value == owned then return external(value, "owned") end
        if comparison and value == comparison.context then return external(value, "comparisonContext") end
        if exactCopies and exactCopies.ids[value] then
            hasCopies = true
            return external(value, "exactCopy", exactCopies.ids[value])
        end
        if instances and instances[value] then
            hasCopies = true
            return external(value, "copy", instances[value])
        end
        local catalog = rating.catalog
        if value.catalog == catalog and catalog and value.referenceScenario and value.equipment then
            return external(value, "context", value.class, value.spec, value.phase, value.level,
                value.guide or false, value.race or false, value.faction or false,
                value.activeBuild ~= nil, value.purpose and value.purpose.id or false, value.endgameBase ~= nil,
                value.publishedBuild or false)
        end
        if type(value.context) == "table" and value.context.packedSummary == value then
            return external(value, "summary", encode(value.context))
        end
        if value.ordinal and value.ranked and value.ranked[1] and not value.ranked[1].firstEntry
            and value.leading and value.recommended and value.item and value.data and value.data.indices
            and type(value.context) == "table" and value.context.guide then
            -- These ranges are immutable in the build-pinned packed index.
            return external(value, "journey", encode(value.context), value.slot, value.item.key)
        end
        if catalog and value.key and value.stats and rawget(catalog.items, value.key) == value then
            return external(value, "item", value.key)
        end
        if comparison and value.key and value.id and value.slot and value.stats then
            return external(value, "facts", sharedValue(comparison.cache, "facts", value, checkpoint))
        end
        local id, code = #nodes + 1, reference .. (#nodes + 1)
        local fields = {}
        local row = value.item_id and value.name
        nodes[id], indexes[value] = {row and "row" or "table", fields}, code
        if not compactView then bytes = bytes + 80 end
        local sourceFields = value
        if value == rootValue and type(value.entries) == "table"
            or comparison and rawget(value,"before") and rawget(value,"after") then
            -- Navigation adds fields on publication. A held Alt tooltip can
            -- also populate a trace while the comparison writer is yielding.
            sourceFields = {}
            for field, data in pairs(value) do sourceFields[field] = data end
        end
        for field, data in pairs(sourceFields) do
            local encodedKey = encode(field)
            local encoded
            if browseProjection and (field == "_path_context" or field == "_source_paths")
                and type(rawget(value, "source")) == "table" then
                -- The selected route and its sources are saved. DataIndex
                -- rebuilds these lookups on demand from the same option.
            elseif (field == "gearAdvisory" or field == "referenceTooltip") and value.item_id then
                -- Row bindings refer to the live player, ownership and revision.
            elseif field == "nextStepRequest" and value.slotKey then
                -- A navigation worker belongs to the session that launched it.
            elseif field == "activate" and value.equippedComparison == true then
                -- The equipped row's action is attached by the list renderer.
            elseif field == "data" and value.ordinal and value.context and value.context.guide and data.indices then
                encoded = indexes[data] or external(data, "ranks", encode(value.context), value.slot)
            elseif field == "active" and value.context and type(data) == "table" and data.profile and data.ranks then
                encoded = encode({weights = data.weights, scenario = data.scenario, ranks = data.ranks,
                    race = data.race, profile = {operations = data.profile.operations}})
            elseif exactCopies and layoutFields[field] and type(data) == "table" then
                local layout = {}
                for slot, instance in pairs(data) do
                    local copyId = exactCopies.ids[instance]
                    if not copyId then layout = nil; break end
                    layout[slot] = copyId
                end
                if layout then
                    encoded = indexes[data] or external(data, "layout", sharedValue(comparison.cache, "layouts", layout, checkpoint))
                else encoded = encode(data) end
            else encoded = encode(data) end
            if invalid then break end
            if encodedKey ~= nil and encoded ~= nil then
                if compactView then
                    fields[#fields + 1], fields[#fields + 2] = atom(encodedKey), atom(encoded, true)
                else
                    fields[encodedKey] = encoded
                    bytes = bytes + 24 + fieldBytes(encodedKey) + fieldBytes(encoded)
                end
            end
        end
        if compactView then
            local packed = (row and "r" or "t") .. table.concat(fields)
            nodes[id] = packed
            bytes = bytes + 26 + #packed -- ASCII tags, numbers and separators
        end
        return code
    end
    local viewportPage = compactView and value.workspaceKey == "endgame/By Slot"
    local root = encode(value)
    local dependencies = not viewportPage and encode(inputs) or nil
    if invalid or not root then return end
    local viewport
    if viewportPage then
        viewport = {}
        local function add(row, phaseRow)
            if checkpoint then checkpoint() end
            local projection = {}
            for _, field in ipairs(endgameRowKeys) do
                local value = row[field]
                if field == "published_pick" and value then
                    value = {id = value.id, source = value.source, kind = value.kind, condition = value.condition,
                        situations = value.situations, grade = value.grade, order = value.order, rank_group = value.rank_group,
                        guide_rank = value.guide_rank, guide_rank_tone = value.guide_rank_tone}
                end
                projection[field] = value
            end
            local ui = addon.UI
            if phaseRow and ui.GetRowAcquisitionDisplay and ui.GetSourceNextStep then
                local source, location = ui:GetRowAcquisitionDisplay(row)
                local nextStep, where = ui:GetSourceNextStep(row)
                projection.quality = row.quality or row.item and row.item.quality
                local placement = row.stat_rank
                if placement then
                    local tier, score = placement.tier, placement.score
                    projection.stat_rank = {tier = tier and {label = tier.label, quality = tier.quality},
                        status = placement.status, rank = placement.rank, total = placement.total, tied = placement.tied,
                        conditional_tie = placement.conditional_tie, phase = placement.phase, future_phase = placement.future_phase,
                        score = type(score) == "number" and math.abs(score) < math.huge and score or nil}
                end
                projection.savedPhasePaint = {source = source, location = location, step = nextStep, where = where,
                    sourceSummary = row.source_summary, futurePhase = row.future_phase or false}
            end
            local id = tonumber(indexes[row]:sub(2))
            viewport[id] = projection
            bytes = bytes + 48 + fieldBytes(stableValue(projection))
        end
        for _, row in ipairs(value.rows) do add(row, true) end
        for _, action in ipairs(value.actions or {}) do
            if action.data then add(action.data) end
        end
    end
    return {nodes = nodes, root = root, dependencies = dependencies, bytes = bytes, nodeCount = #nodes,
        copies = hasCopies or nil, strings = strings, viewport = viewport, deltaText = deltaText,
        viewportInputs = viewportPage and inputs or nil}
end

local function authoredOwnedException(row)
    local claim = row.published_pick
    if claim and (claim.condition or #(claim.situations or {}) > 0) then return true end
    for _, alternative in ipairs(row.published_claims or {}) do
        if alternative.condition or #(alternative.situations or {}) > 0 then return true end
    end
end

function rating:IsWorseThanOwned(row, filters)
    local selected = filters.purposes or {}
    local hasSelection
    for _, enabled in pairs(selected) do if enabled then hasSelection = true; break end end
    local loss = row.preparedLoss
    if loss then
        if not hasSelection and loss.all ~= true then return false end
        for id, enabled in pairs(selected) do
            if enabled and not loss[id] then return false end
        end
        return not authoredOwnedException(row)
    end
    if authoredOwnedException(row) then return false end
    local verdict = row.targetVerdict
    if verdict and (verdict.kind == "situational" or verdict.kind == "utility") then return false end
    local function loses(result)
        if not result or result.forecast or result.blocker or result.pending and next(result.pending)
            or result.status == "loading" or result.status == "unavailable" or result.status == "blocked"
            or result.conditional or result.threatAdvice or result.buildUnavailable or result.status == "best_owned" then
            return false
        end
        if result.buildOutcomes then
            for _, build in ipairs(result.buildOutcomes) do
                if build.conditional or not loses(build.swap or build.result) then return false end
            end
            return #result.buildOutcomes > 0
        end
        if result.purposes then
            local found
            for _, purpose in ipairs(result.purposes) do
                if not hasSelection or selected[purpose.id] then
                    if not loses(purpose.result) then return false end
                    found = true
                end
            end
            return found == true
        end
        return (not hasSelection or not result.purpose or selected[result.purpose.id])
            and (self:RoundedGain(result.delta) or 0) < 0
    end
    return loses(row.ownedComparison or verdict and verdict.swap)
end

function rating:PreparedOwnedLoss(row, verdict)
    local candidate = {targetVerdict = verdict}
    local loss = {all = self:IsWorseThanOwned(candidate, {})}
    for _, id in ipairs({"damage", "survival", "threat", "sustained", "throughput"}) do
        if self:GetEndgamePurpose(row.class, row.spec, id) == id then
            loss[id] = self:IsWorseThanOwned(candidate, {purposes = {[id] = true}})
        end
    end
    return loss
end

function rating:HydrateSavedRow(row, checkpoint)
    local meta = getmetatable(row)
    if meta and meta.hydrate and not meta.hydrate(row, checkpoint) then return end
    return row
end

function rating:ReadSavedRouteFacts(row, checkpoint)
    local meta = getmetatable(row)
    if not (meta and meta.readField and self:GetSavedPhasePresentation(row)) then return end
    local options = rawget(row, "access_options")
    if options == nil then
        local ready
        options, ready = meta.readField(row, "access_options", checkpoint)
        if not ready then return false end
    end
    if type(options) ~= "table" or #options == 0 then return end
    local damaged
    local facts = setmetatable({access_options = options}, {__index = function(proxy, key)
        local value = rawget(row, key)
        if value ~= nil then return value end
        -- Lua 5.1 cannot yield across __index. The access graph is already read.
        local part, ready = meta.readField(row, key)
        if not ready then damaged = true end
        rawset(proxy, key, part)
        return part
    end})
    return facts, function() return not damaged end
end

function rating:SavedRowMayMatchZone(row, zone, zones, phaseIndex, checkpoint)
    local meta = getmetatable(row)
    if not (meta and meta.matchZone) then return true end
    return meta.matchZone(zone, zones, phaseIndex, checkpoint) ~= false
end

function rating:GetSavedPhasePresentation(row)
    local meta = getmetatable(row)
    local projection = meta and meta.phasePresentation
    local paint = projection and projection.savedPhasePaint
    if type(paint) == "table" and type(paint.source) == "string" and type(paint.location) == "string" then
        return projection
    end
end

function rating:RestoreSavedAction(row, restore)
    local meta = getmetatable(row)
    if meta and meta.hydrate then meta.restore = restore
    else restore(row) end
end

local function unpackFields(packed, strings, checkpoint, delta)
    local fields, key, position = {}, nil, 2
    local tokens = 0
    while position <= #packed do
        -- The packed values are short numeric references. Check in batches
        -- so stepping through a saved route does not query the clock per token.
        if checkpoint and tokens % 16 == 0 then checkpoint() end
        tokens = tokens + 1
        local value
        local tag = packed:sub(position, position)
        position = position + 1
        if tag == "d" then
            if not (delta and delta > -math.huge and delta < math.huge) then return end
            value = delta
        elseif tag == "t" or tag == "f" then
            value = tag == "t"
        else
            local last = packed:find(";", position, true)
            if not last then return end
            local token = packed:sub(position, last - 1)
            if tag == "n" then
                value = tonumber(token)
                if not (value and value > -math.huge and value < math.huge) then return end
            elseif tag == "s" then
                value = strings[tonumber(token) or 0]
                if type(value) ~= "string" then return end
            elseif tag == "r" then
                if token ~= "+" and token ~= "-" and not token:match("^%d+$") then return end
                value = reference .. token
            else return end
            position = last + 1
        end
        if key == nil then key = value
        elseif fields[key] == nil then fields[key], key = value, nil
        else return end
    end
    if key == nil then return fields end
end

-- A decimal integer with 309 digits can overflow the client's double.
-- Leave such a token to the full decoder, just like an exponent or sign
-- that cannot be validated by the fast path.
local oversizedInteger = "[nsr]" .. string.rep("%d", 309)

local function decodeRecord(record, owned, onDamagedRow, comparison, endgame, browseProjection)
    if type(record.nodeCount) ~= "number" or #record.nodes ~= record.nodeCount or type(record.root) ~= "string" then return end
    local nodes, decoded, bad = record.nodes, {}, false
    local delta = type(record.deltaText) == "string" and tonumber(record.deltaText)
    -- Older pages have no filter projection. Walk just the references linking
    -- a row to its paths, without decoding seller, item and recipe subtrees.
    -- A match still runs the normal character and single-path filters.
    local tokens,indexed,invalidStrings
    local function fieldToken(field,step)
        if not tokens then
            tokens={access_options=false,_path_context=false,phase=false,paths=false,
                candidate=false,zone=false,zones=false,source=false,side=false,sides=false,
                is_trade_option=false,_source_paths=false}
            indexed=0
        end
        if tokens[field] then return tokens[field] end
        while indexed < #record.strings do
            if step and indexed%32==0 then step() end
            indexed = indexed+1
            local text = record.strings[indexed]
            if type(text)~="string" then invalidStrings=true; return end
            if tokens[text]==false then
                tokens[text]="s"..indexed..";"
                if text==field then return tokens[field] end
            end
        end
    end
    local function validPairs(body)
        if #body >= 309 and body:find(oversizedInteger) then return false end
        -- Keep a one-byte boundary for each complete pair. Removing pairs
        -- could join two fragments of a damaged reference into a valid one.
        local rest, ids = body:gsub("s%d+;[nsr]%d+;", "|")
        if #rest == ids then return true end
        local tail, flags = rest:gsub("s%d+;[tf]", "|")
        if #tail == ids + flags then return true end
        -- Negative and fractional numbers are rare in these path tables.
        local remaining = tail:gsub("s%d+;n([^;]+);", function(token)
            local value = tonumber(token)
            if value and math.abs(value) < math.huge then return "" end
        end)
        return #remaining == ids + flags
    end
    local function fieldValue(node,field,kind,step)
        local token = fieldToken(field,step)
        if not token then return end
        local first,last = node:find(token,2,true)
        if not first or node:find(token,last+1,true) then return end
        local code,after = node:match("^"..kind.."(%d+);()",last+1)
        if not code or not validPairs(node:sub(2,first-1)) or not validPairs(node:sub(after)) then return end
        return tonumber(code)
    end
    local function packedTable(index)
        local node = nodes[index]
        if type(node)=="string" and node:sub(1,1)=="t" then return node end
    end
    local function hasField(node, key, step)
        local token = fieldToken(key,step)
        return token and node:find(token,2,true)
    end
    local function oppositeSide(option, faction, step)
        if not faction or faction == "all" or hasField(option,"_path_context",step) then return false end
        local source = packedTable(fieldValue(option,"source","r",step))
        if not source or hasField(source,"sides",step) then return false end
        local side = fieldValue(source,"side","s",step)
        local other = faction == "Alliance" and "Horde" or faction == "Horde" and "Alliance"
        return other and side and record.strings[side] == other and fieldValue(option,"side","s",step) == side
    end
    local function tradeOnly(option, candidate, step)
        local token = fieldToken("is_trade_option",step)
        if not token or hasField(option,"source",step) or hasField(candidate,"source",step)
            or hasField(option,"zone",step) or hasField(option,"zones",step)
            or packedTable(fieldValue(option,"_source_paths","r",step)) ~= "t" then return false end
        local function trade(node)
            local a,b = node:find(token,2,true)
            return a and node:sub(b+1,b+1)=="t" and not node:find(token,b+1,true)
                and validPairs(node:sub(2,a-1)) and validPairs(node:sub(b+2))
        end
        return trade(option) and trade(candidate)
    end
    local function matchesPreparedZone(node, zone, zones, phase, step, faction)
        -- A string token may also appear as a value. Parse complete key/value
        -- pairs and let the normal matcher handle gaps or damaged references.
        if type(node) ~= "string" or type(record.strings) ~= "table" then return end
        local options = packedTable(fieldValue(node,"access_options","r",step))
        if not options or #options < 2 then return end
        local offset, ordinal = 2, 0
        while offset <= #options do
            ordinal = ordinal + 1
            local n, index, after = options:match("^n(%d+);r(%d+);()", offset)
            local option = index and nodes[tonumber(index)]
            if tonumber(n) ~= ordinal or type(option) ~= "string" or option:sub(1,1)~="t" then return end
            offset = after
            local context = packedTable(fieldValue(option,"_path_context","r",step))
            if not context then
                if not oppositeSide(option,faction,step) then return end
            else
                if fieldValue(context,"phase","n",step) ~= phase then return end
                local paths = packedTable(fieldValue(context,"paths","r",step))
                if not paths or #paths < 2 then return end
                local pos, count = 2, 0
                while pos <= #paths do
                    count = count + 1
                    local j, id, nextPos = paths:match("^n(%d+);r(%d+);()", pos)
                    local path = id and nodes[tonumber(id)]
                    if tonumber(j) ~= count or type(path) ~= "string" or path:sub(1,1)~="t" then return end
                    pos = nextPos
                    local candidate = packedTable(fieldValue(path,"candidate","r",step))
                    if not candidate then return end
                    local zonesToken = fieldToken("zones",step)
                    local zoneToken = fieldToken("zone",step)
                    local areas,name
                    if zonesToken and candidate:find(zonesToken,2,true) then
                        areas = packedTable(fieldValue(candidate,"zones","r",step))
                        if not areas then return end
                    end
                    if zoneToken and candidate:find(zoneToken,2,true) then
                        name = record.strings[fieldValue(candidate,"zone","s",step)]
                        if type(name)~="string" then return end
                    end
                    -- A decoded empty zone array is a definite nonmatch for
                    -- this path. Absent or damaged fields still need the matcher.
                    if not name and not areas and not tradeOnly(option,candidate,step) then return end
                    local single = not zone or name == zone
                    local multiple = not zones or name and zones[name]
                    local cursor, size = 2, 0
                    while areas and cursor <= #areas do
                        size = size + 1
                        local k,value,nextArea = areas:match("^n(%d+);s(%d+);()", cursor)
                        local area = value and record.strings[tonumber(value)]
                        if tonumber(k) ~= size or type(area) ~= "string" then return end
                        cursor = nextArea
                        single = single or area == zone
                        multiple = multiple or zones and zones[area]
                    end
                    if single and multiple then return true end
                end
            end
        end
        -- A failed dictionary walk cannot prove that a field was absent.
        -- Retain this and subsequent rows for ordinary validation.
        if invalidStrings then return end
        return false
    end
    local decode
    local function projectedClaim(code)
        local node = type(code) == "string" and nodes[tonumber(code:sub(2)) or 0]
        local values = type(node) == "string" and unpackFields(node, record.strings)
        if not values then return decode(code) end
        return {source = decode(values.source), id = decode(values.id), kind = decode(values.kind),
            condition = decode(values.condition), situations = decode(values.situations)}
    end
    local function fill(value, fields, checkpoint)
        local count = 0
        for key, field in pairs(fields) do
            -- Nested tables checkpoint on entry. Batch scalar reads inside
            -- one saved row, assessment or display projection. The checked
            -- list uses ordinary tables but the same bounded reader as rows.
            if checkpoint and (not (onDamagedRow or browseProjection) or count % 8 == 0) then checkpoint() end
            count = count + 1
            local resolved = decode(key, checkpoint)
            -- Rebuild the derived path cache from its sources when needed.
            -- It repeats the full option graph, including every recipe path.
            if resolved == nil then bad = true
            elseif not endgame or resolved ~= "_path_context" then
                value[resolved] = decode(field, checkpoint)
            end
        end
    end
    function decode(value, checkpoint)
        local kind = type(value)
        if kind ~= "string" then
            if kind == "nil" or kind == "boolean" or kind == "number" then return value end
            bad = true
            return
        end
        if value:sub(1, 1) ~= reference then return value end
        local code = value:sub(2)
        if code:sub(1, 1) == reference then return code end
        if code == "+" then return math.huge end
        if code == "-" then return -math.huge end
        if code:sub(1,1)=="n" then
            local n=tonumber(code:sub(2))
            if not n or n~=n or math.abs(n)==math.huge then bad=true; return end
            return n
        end
        local index = tonumber(code)
        if not index or index < 1 or index ~= math.floor(index) then bad = true; return end
        if decoded[index] ~= nil then return decoded[index] end
        local node = nodes[index]
        local tag, fields
        local viewport = endgame and type(record.viewport) == "table" and record.viewport[index]
        if type(node) == "table" then
            tag, fields = node[1], node[2]
        elseif type(node) == "string" and type(record.strings) == "table" then
            local kind = node:sub(1, 1)
            if kind == "r" or kind == "t" then
                tag = kind == "r" and "row" or "table"
                if tag ~= "row" or type(viewport) ~= "table" then
                    fields = unpackFields(node, record.strings, (not onDamagedRow or tag ~= "row") and checkpoint or nil, delta)
                end
            end
        end
        if not tag then bad = true; return end
        if tag == "table" or tag == "row" then
            if type(fields) ~= "table" and type(viewport) ~= "table" then bad = true; return end
            local out = {}
            decoded[index] = out
            if onDamagedRow and tag == "row" then
                if type(viewport) == "table" and type(viewport.item_id) == "number" and type(viewport.name) == "string" then
                    for key, value in pairs(viewport) do
                        if key ~= "savedPhasePaint" and key ~= "quality" and key ~= "stat_rank" then out[key] = value end
                    end
                else
                    fields = fields or unpackFields(node, record.strings)
                    if not fields then bad = true; return end
                    for _, key in ipairs(endgame and endgameRowKeys or rowKeys) do
                        if fields[key] ~= nil then
                            out[key] = endgame and key == "published_pick" and projectedClaim(fields[key]) or decode(fields[key])
                        end
                    end
                end
                local meta = {phasePresentation = type(viewport) == "table" and viewport.savedPhasePaint and viewport or nil}
                if endgame then
                    -- The saved path context came from the same access matcher.
                    -- Use it only to reject rows that cannot match the zone.
                    function meta.matchZone(zone, zones, phase, step)
                        return matchesPreparedZone(node, zone, zones, phase, step)
                    end
                end
                local unreadable
                local function hydrate(row, step)
                    if unreadable then return false end
                    setmetatable(row, nil)
                    fields = fields or unpackFields(node, record.strings)
                    local previouslyDamaged = bad
                    bad = false
                    if fields then fill(row, fields, step) else bad = true end
                    local validRow = not bad and type(row.item_id) == "number" and type(row.name) == "string"
                    bad = previouslyDamaged
                    if not validRow then
                        onDamagedRow(row)
                        return false
                    end
                    if meta.restore then meta.restore(row) end
                    return true
                end
                if endgame then
                    function meta.readField(row, key, step)
                        if unreadable then return end
                        fields = fields or unpackFields(node, record.strings)
                        local earlier = bad
                        bad = not fields
                        local part = fields and decode(fields[key], step)
                        unreadable = bad
                        bad = earlier
                        if unreadable then onDamagedRow(row); return end
                        return part, true
                    end
                end
                meta.hydrate, meta.__index = hydrate, function(row, key)
                    if endgame and endgameProjectionFields[key] then return nil end
                    if endgame and endgameOnDemand[key] then
                        -- Lua 5.1 cannot yield from __index. Bulk consumers
                        -- explicitly hydrate with a checkpoint before grouping.
                        local part = meta.readField(row, key)
                        rawset(row, key, part)
                        return part
                    end
                    if hydrate(row) then return rawget(row, key) end
                end
                setmetatable(out, meta)
            elseif endgame and value == record.root and type(fields.actions) == "string" then
                -- By Slot can publish from its validated rows without reading
                -- every Available Now card and its tooltip data on login.
                local actions = fields.actions
                local lazy = {actions = actions, gains = fields.gains}
                fields.actions, fields.gains = nil, nil
                local encodedRows = fields.rows
                if type(encodedRows) == "string" then
                    local rowNode = nodes[tonumber(encodedRows:sub(2)) or 0]
                    local rowFields = type(rowNode) == "string" and unpackFields(rowNode, record.strings, checkpoint)
                    if not rowFields then bad = true; return out end
                    fields.rows = nil
                    function out.readPreparedRow(index, step)
                        return decode(rowFields[index], step)
                    end
                    function out.readZoneRows(zone,zones,phase,step,faction)
                        local matches, ordinals = {}, {}
                        for i=1,#rowFields do
                            if step then step() end
                            local code = rowFields[i]
                            local id = type(code)=="string" and code:match("^" .. reference .. "(%d+)$")
                            local node = id and nodes[tonumber(id)]
                            if not node then return end
                            local view = record.viewport and record.viewport[tonumber(id)]
                            if type(view)~="table" or view.catalogOnly
                                or matchesPreparedZone(node,zone,zones,phase,step,faction) ~= false then
                                local row = decode(code,step)
                                if not row then return end
                                matches[#matches+1], ordinals[#matches+1] = row,i
                            end
                        end
                        return matches,ordinals
                    end
                    lazy.rows = encodedRows
                end
                local actionNode = nodes[tonumber(actions:sub(2)) or 0]
                local actionFields = type(actionNode) == "string" and unpackFields(actionNode, record.strings)
                if not actionFields then bad = true; return out end
                out.hasActions = next(actionFields) ~= nil
                fill(out, fields, checkpoint)
                local function readPreparedField(page, key, step)
                    local value = rawget(page, key)
                    if value ~= nil then return value end
                    if lazy[key] then
                        value = decode(lazy[key], step)
                        rawset(page, key, value)
                        return value
                    end
                end
                out.readPreparedField = readPreparedField
                setmetatable(out, {__index = function(page, key) return readPreparedField(page, key) end})
            else fill(out, fields, checkpoint) end
            return out
        end
        decoded[index] = false
        local out
        if tag == "line" and (node[2] == "AddLine" or node[2] == "AddDoubleLine") then
            out = {method = node[2], values = {}}
            if node[3] then out.style = decode(node[3], checkpoint) end
            for position, argument in pairs(node) do
                if type(position) ~= "number" or position < 1 or position > 19 or position ~= math.floor(position) then
                    bad = true; return
                elseif position > 3 then out.values[position - 3] = decode(argument, checkpoint) end
            end
        elseif tag == "owned" then out = owned
        elseif tag == "facts" and comparison then
            local pool = comparison.cache.root.shared
            out = pool and type(pool.facts) == "table" and pool.facts[node[2]]
            if type(out) ~= "table" or type(out.stats) ~= "table" or type(out.key) ~= "string" then out = nil end
        elseif tag == "comparisonContext" and comparison then out = comparison.context
        elseif (tag == "exactCopy" or tag == "layout") and comparison then
            local inventory = rating.snapshot == owned and rating.inventory
            local copies = inventory and comparisonCopies(inventory, checkpoint).copies
            if copies and tag == "exactCopy" then out = copies[node[2]]
            elseif copies then
                local pool = comparison.cache.root.shared
                local layout = pool and type(pool.layouts) == "table" and pool.layouts[node[2]]
                if type(layout) == "table" then
                    out = {}
                    for slot, id in pairs(layout) do
                        if not copies[id] then out = nil; break end
                        out[slot] = copies[id]
                    end
                end
            end
        elseif tag == "copy" then
            local inventory = rating.snapshot == owned and rating.inventory
            if inventory then
                if type(node[2]) == "number" then out = inventory.copies[node[2]]
                elseif type(node[2]) == "string" then out = inventory.equipment[node[2]] end
            end
        elseif tag == "context" and type(node[2]) == "string" and type(node[3]) == "string"
            and type(node[4]) == "string" and addon.phaseDisplay[node[4]] and type(node[5]) == "number" then
            if node[6] then out = rating:GetGuideContext(node[2], node[3], node[4], node[5], node[7] or nil, node[8] or nil)
            else out = rating:GetContext(node[2], node[3], node[4], node[5], owned) end
            if out and node[9] then
                out = rating:WithCharacterBuild(out, true)
                if not out.activeBuild then out = nil end
            end
            if out and node[11] then
                out = rating:ForPurpose(out, node[10])
            elseif out and node[10] then
                local match
                for _, purpose in ipairs(rating:GetPurposeContexts(out)) do
                    if purpose.purpose.id == node[10] then match = purpose; break end
                end
                out = match
            end
            if out and node[12] then out = rating:GetPublishedBuildContext(out, node[12]) end
        elseif tag == "item" and type(node[2]) == "string" then
            if comparison then out = comparison.inventory.catalog.items[node[2]]
            else out = rating:GetPublishedFacts(node[2]) end
        elseif tag == "journey" and type(node[3]) == "string" and type(node[4]) == "string" then
            local context = decode(node[2], checkpoint)
            if type(context) == "table" and context.guide then
                out = rating:GetPackedLevelingRecord(context, node[3], node[4], true)
            end
        elseif tag == "ranks" or tag == "summary" then
            local context = decode(node[2], checkpoint)
            if type(context) == "table" and context.guide then
                if tag == "summary" then out = rating:GetLevelingSummary(context)
                else local packed = rating:GetPackedGuide(context); out = packed and packed[node[3]] end
            end
        end
        if out then decoded[index] = out else bad = true end
        return out
    end
    return decode, function() return not bad end
end

function rating:RecordSavedInput(kind, key, value)
    local job = self.work
    local inputs = job and job.savedInputs
    if not inputs or not key then return end
    local records = inputs[kind]
    if records then
        if records[key] ~= nil and records[key] ~= value then inputs.changed = true end
        records[key] = value
    end
end

function rating:BeginSavedInputCollection()
    local job = self.work
    if not job then return end
    job.savedInputs = {quests = {}, recipes = {}, standings = {}, native = {}, exactFacts = {}, observed = {},
        progression = addon.UI:GetProgressionCacheKey()}
    job.savedInventory = nil
    return job.savedInputs
end

function rating:GetSavedInputs()
    local job = self.work
    if not job then return end
    if not job.savedInputs then
        self:BeginSavedInputCollection()
        for _, item in pairs(self.catalog and self.catalog.observed or {}) do
            if item.statLink and item.nativeFacts then self:TrackSavedNative({}, item.statLink, item.nativeFacts) end
        end
    end
    return job.savedInputs
end

function rating:MergeSavedInputs(inputs, other, checkpoint)
    if not other then return end
    inputs.changed = inputs.changed or other.changed or inputs.progression ~= other.progression
    for _, kind in ipairs({"quests", "recipes", "standings", "native"}) do
        for key, value in pairs(other[kind]) do
            checkpoint()
            self:RecordSavedInput(kind, key, value)
            if kind == "native" then inputs.exactFacts[key] = other.exactFacts and other.exactFacts[key] end
        end
    end
end

function rating:SavedGearKey(owned)
    if not owned.sessionGearKey then
        local checkpoint = self:GetWorkCheckpoint()
        local links, equipment = {}, {}
        for slot, item in pairs(owned.equippedSlots or {}) do equipment[slot] = item.item_link or false end
        for index, item in ipairs(owned.gearCopies or {}) do
            if checkpoint then checkpoint() end
            links[index] = item.item_link or false
        end
        local snapshot = self:GetGearSnapshotKey(owned)
        if checkpoint then checkpoint(.14) end
        owned.sessionGearKey = owned.sessionGearKey or self:SavedInputKey(snapshot, equipment, links, owned.bankRecordsKey)
    end
    return owned.sessionGearKey
end

local function nativeValue(facts, status)
    if facts then
        rating.nativeFingerprints = rating.nativeFingerprints or setmetatable({}, {__mode = "k"})
        local saved = rating.nativeFingerprints[facts]
        if saved and saved.status == status then return saved.key end
        local key = rating:SavedInputKey(facts, status)
        rating.nativeFingerprints[facts] = {key = key, status = status}
        return key
    end
    return status or "unavailable"
end

-- Recover the exact native keys used before reviewed rules were embedded.
-- These facts locate Plan 24 entries for revalidation and are never scored.
local function plan24Facts(facts)
    if not facts then return end
    rating.plan24Facts = rating.plan24Facts or setmetatable({}, {__mode = "k"})
    local memo = rating.plan24Facts
    local cached = memo[facts]
    if cached ~= nil then return cached or facts end
    local rules, changed
    for _, rule in ipairs(facts.effect_rules or {}) do
        if rule.review then
            changed = true
        else
            rules = rules or {}
            rules[#rules + 1] = rule
        end
    end
    local native = plan24Facts(facts.nativeFacts)
    local set = facts.effect_set
    if changed or native ~= facts.nativeFacts or set and set.review then
        local prior = {}
        for key, value in pairs(facts) do prior[key] = value end
        prior.nativeFacts = native
        if changed then prior.effect_rules = rules end
        if set and set.review then prior.effect_set = nil end
        memo[facts] = prior
        return prior
    end
    memo[facts] = false
    return facts
end

-- A held-copy verdict depends on the worn loadout and the multiset of
-- competing copies. Bag coordinates identify a presentation, not a loadout.
-- Group signatures are shared by all held and offered items in that group.
-- Before ordered ring scoring, a plain pair could inherit the opposite
-- placement's floating-point total. Only inspect old records on a hit.
-- Keep the same scope and history, including unaffected fractional gear.
do
    local function piece(facts, link, temporary)
        if not facts or not facts.stats or facts.stats_unavailable or temporary then return end
        local scorer = addon.ForeverScoring
        local stats, unknown, enchants = scorer:GetExactStats(facts.id, facts.stats, link)
        if not stats or unknown then return end
        local item = scorer:ReferenceItem(facts, stats, enchants)
        if item.procs or item.temporaryEnchant then return end
        return item
    end

    -- Recreate scoringLoadout's sparse keys in insertion order. A vacant
    -- finger can also change traversal of the unaffected slots.
    local function layout(proof, left, right)
        local items = {}
        for _, pos in ipairs(proof.positions) do
            if pos == 11 and left then items[pos] = left
            elseif pos == 12 and right then items[pos] = right
            elseif proof.fixed[pos] then items[pos] = proof.fixed[pos] end
        end
        return items
    end

    local function sums(items)
        local values = {}
        for _, item in pairs(items) do
            for stat, value in pairs(item.normalizedStats) do values[stat] = (values[stat] or 0) + value end
        end
        return values
    end

    local function sameSums(proof, a, b)
        local first, second = sums(layout(proof, a, b)), sums(layout(proof, b, a))
        for stat, sum in pairs(first) do if sum ~= second[stat] then return false end end
        return true
    end

    -- The previous writer never mirrored these pieces.
    local function excluded(item)
        return item.effect_rules and next(item.effect_rules) or item.set_id or item.effect_set
            or item.set_bonuses and next(item.set_bonuses) or item.unreadable_effects or item.missing_effects
    end

    local function checkRing(proof, item, checkpoint)
        if not item then return false end
        if excluded(item) then return true end
        -- Most ordinary rings have exactly representable contributions.
        -- Only revisit a peer if either piece can change rounding.
        local blocked = rating:RingOrderRestrictions({item})
        local risky = not blocked or next(blocked) ~= nil
        for stat in pairs(item.normalizedStats) do
            if proof.fractional[stat] then risky = true; break end
        end
        -- A lone ring changes the sparse traversal of fixed pieces. If
        -- its stats add exactly, only the fixed terms can round. Their
        -- order depends on which finger is vacant, never the ring's ID.
        if risky or not proof.checkedVacancy and next(proof.fractional) then
            if not sameSums(proof, item) then return false end
            if not risky then proof.checkedVacancy = true end
        end
        for _, peer in ipairs(risky and proof.rings or proof.risky) do
            if checkpoint then checkpoint() end
            if not sameSums(proof, item, peer) then return false end
        end
        return true, risky
    end

    local function checkInventory(inventory, proof, checkpoint)
        local worn = inventory.equipment
        local bags = worn.Quiver or worn.Quiver1 or worn.Quiver2 or worn.Quiver3 or worn.Quiver4
        local function include(key, pos)
            local copy = worn[key]
            proof.positions[#proof.positions+1] = pos
            if copy and pos ~= 11 and pos ~= 12 then
                if checkpoint then checkpoint() end
                local item = piece(copy.facts, copy.item_link, copy.entry and copy.entry.temporaryEnchant)
                if not item then return false end
                proof.fixed[pos] = item
            end
            return true
        end
        for _, def in ipairs(addon:GetEquipmentSlotDefinitions(bags)) do
            if not include(def.key, def.inventorySlotId) then return false end
        end
        if bags then
            for i = 1, 4 do if not include("Quiver" .. i, "Quiver" .. i) then return false end end
        end
        proof.fractional = rating:RingOrderRestrictions(proof.fixed)
        if not proof.fractional then return false end
        for _, copy in ipairs(inventory.bySlot.Ring or {}) do
            if checkpoint then checkpoint() end
            local item = piece(copy.facts, copy.item_link)
            local safe, risky = checkRing(proof, item, checkpoint)
            if not safe then return false end
            if not excluded(item) then proof.rings[#proof.rings+1] = item end
            if risky then proof.risky[#proof.risky+1] = item end
            proof.checked[copy.facts] = copy.item_link
        end
        return true
    end

    function rating:LegacyRingSafe(owned, facts, link)
        if facts and facts.slot ~= "Ring" then return facts.slot ~= nil end
        local inventory = owned and self:ResolveOwnedInventory(owned)
        if not inventory then return false end
        local proof, checkpoint = inventory.ringOrderProof, self:GetWorkCheckpoint()
        local revision, observed = addon.ForeverScoring.revision, inventory.catalog.observedVersion
        if not proof or proof.revision ~= revision or proof.observed ~= observed then
            proof = {fixed = {}, positions = {}, rings = {}, risky = {}, checked = {},
                revision = revision, observed = observed}
            proof.safe = checkInventory(inventory, proof, checkpoint)
            inventory.ringOrderProof = proof
        end
        if not proof.safe or inventory ~= self.inventory or observed ~= inventory.catalog.observedVersion
            or revision ~= addon.ForeverScoring.revision then return false end
        if facts and proof.checked[facts] ~= (link or false) then
            if not checkRing(proof, piece(facts, link), checkpoint) then return false end
            proof.checked[facts] = link or false
        end
        return inventory == self.inventory and revision == addon.ForeverScoring.revision
            and observed == inventory.catalog.observedVersion
    end

    local function subjectSafe(owned, subject)
        local id, link = subject.itemId or subject.item_id or subject.id, subject.link or subject.item_link
        local facts = id and rating:GetPublishedFacts(tostring(id))
        if facts and facts.slot ~= "Ring" then return facts.slot ~= nil end
        if link and id then
            local candidate, status = rating:GetTooltipItem(id, link)
            if status or candidate and candidate.status then return false end
            if not candidate then return false end
            facts = candidate.facts
        end
        return facts and rating:LegacyRingSafe(owned, facts, link), facts and facts.slot == "Ring"
    end

    function rating:LegacyAdviceSafe(owned, subject)
        if not subject then return self:LegacyRingSafe(owned) end
        if not subject[1] then return (subjectSafe(owned, subject)) end
        local ring, guaranteed
        for _, entry in ipairs(subject) do
            local safe, isRing = subjectSafe(owned, entry)
            if not safe then return false end
            ring = ring or isRing
            guaranteed = guaranteed or entry.group == "reward"
        end
        -- A guaranteed piece can change the baseline before a choice is
        -- judged. The old record has no witness for that projected outfit.
        return not (ring and guaranteed and #subject > 1)
    end

    function rating:LegacyPageSafe(owned, dependencies, page, checkpoint)
        if type(page) == "table" and page.kind == "bis-list-search" then
            return page.group ~= "Ring" or subjectSafe(owned, page)
        end
        if page == "wishlist" then
            for key, row in pairs(addon:GetCharacterDB().wishlist or {}) do
                if checkpoint then checkpoint() end
                local subject = type(row) == "table" and row or {id = tonumber(tostring(key):match("^(%d+)"))}
                if not subjectSafe(owned, subject) then return false end
            end
        end
        -- A suffix or enchant can differ from the published base item.
        for link, facts in pairs(dependencies.exactFacts or {}) do
            if checkpoint then checkpoint() end
            if type(facts) ~= "table" or not self:LegacyRingSafe(owned, facts, link) then return false end
        end
        if type(dependencies.comparisonItems) == "table" then
            -- Only ring placements need an order proof. Look up the
            -- published slot without expanding every unrelated catalog
            -- entry. Observed, decoded and build-specific facts win.
            local catalog = self.catalog
            local data = catalog and catalog.data
            local build = self.savedGeneration and tonumber(self.savedGeneration.build)
            local updates = data and data.client_item_updates
            local changes = updates and build and (updates[build] or updates[tostring(build)])
            local rows = data and data == BigBiSListData.stat_rank and data.item_fields[3] == "slot"
                and (not updates or build) and data.items
            local observed = catalog and catalog.observedVersion
            for id in pairs(dependencies.comparisonItems) do
                if checkpoint then checkpoint() end
                local key = tostring(id)
                local facts = rows and (catalog.observed[key] or rawget(catalog.items, key))
                local row = rows and not facts and not (changes and changes[key]) and rows[key]
                local slot = facts and facts.slot or row and row[3]
                if not slot or slot == "Ring" then
                    if not subjectSafe(owned, {id = id}) then return false end
                end
            end
            if rows and (catalog ~= self.catalog or catalog.observedVersion ~= observed) then return false end
            if page == "bis-list-rows" then return true end
        end
        -- Earlier pages without the candidate IDs cannot certify an offer.
        if page == "bis-list-rows" then return false end
        return page == "wishlist" or self:LegacyRingSafe(owned)
    end
end

local comparisonSlots
function rating:GetComparisonGroup(item)
    if not item or not item.slot then return end
    if not comparisonSlots then
        comparisonSlots = {["One Hand"] = "Weapons"}
        for _, def in ipairs(addon:GetEquipmentSlotDefinitions()) do
            local group = (def.key == "MainHand" or def.key == "OffHand") and "Weapons"
                or def.key == "Ranged" and "Ranged"
            for _, slot in ipairs(def.slots) do comparisonSlots[slot] = group or slot end
        end
    end
    return comparisonSlots[item.slot] or item.slot
end

function rating:BuildBadgeInputs(owned, player)
    if not owned or not player or not player.spec or owned.equippedOnly then return end
    local inventory = self:ResolveOwnedInventory(owned)
    if not inventory then return end
    local checkpoint = self:GetWorkCheckpoint()
    local observed = inventory.catalog.observedVersion
    local global, wornGroups, groups, waiting, positions = {}, {}, {}, {}, {}
    local ownedGroups, ownedObservations, originalObservations = {}, {}, {}
    local ordinals, copyCounts, equippedCopyKeys = {}, {}, {}
    local missingEffectGroups = {}
    if owned.rangedContainersUnavailable then waiting.Quiver, waiting.Ranged = true, true end
    local sets = (BigBiSListData.character_scoring or {}).item_sets or {}
    local saved = addon:GetCharacterDB().guideComparisons
    local _, priorEffects = generation(saved)
    local rechecking = priorEffects and (saved.generation == priorEffects or saved.effectUpgrade == priorEffects)
        and ownedEffectKey(owned, checkpoint)
    local previousWorn, previousGroups, previousWornFacts = rechecking and {}, rechecking and {}, rechecking and {}
    local function append(group, value, previous)
        groups[group] = groups[group] or {}
        groups[group][#groups[group] + 1] = value
        if rechecking then
            previousGroups[group] = previousGroups[group] or {}
            previousGroups[group][#previousGroups[group] + 1] = previous or value
        end
    end
    local function identity(instance, copyKey)
        local entry = instance.entry
        local exact = copyKey or tostring(entry.item_id)
        local native = inventory.nativeInputs and inventory.nativeInputs[entry.item_link]
        local effects = self:SavedEffectKey(instance.facts, entry.item_link, entry.temporaryEnchant)
        local previous
        if rechecking then
            local raw = native and inventory.exactFacts and inventory.exactFacts[entry.item_link]
            local prior = raw and plan24Facts(raw)
            local previousNative = prior and prior ~= raw and nativeValue(prior) or native
            if effects or previousNative ~= native then
                previous = self:SavedInputKey(exact, instance.state, previousNative, instance.status)
            end
        end
        return self:SavedInputKey(exact, instance.state, native, instance.status, effects), exact, previous
    end
    local function effectGroup(facts)
        local group = self:GetComparisonGroup(facts)
        if group and facts.missing_effects and #facts.missing_effects > 0 then missingEffectGroups[group] = true end
        return group
    end
    for slot, instance in pairs(inventory.equipment) do
        if checkpoint then checkpoint() end
        local copyKey = self:GetOwnedCopyKey(instance.entry.item_id, instance.entry.item_link)
        equippedCopyKeys[instance] = copyKey
        local value, _, previous = identity(instance, copyKey)
        global[slot] = value
        if previousWorn then
            previousWorn[slot] = previous or value
            previousWornFacts[slot] = plan24Facts(instance.facts)
        end
        wornGroups[slot] = effectGroup(instance.facts)
        if instance.status or not instance.facts then
            if slot:match("^Quiver") then waiting.Quiver, waiting.Ranged = true, true
            else waiting.all = true end
        end
    end
    if next(owned.unreadableEquipmentSlots or {}) or owned.equippedOnly then waiting.all = true end
    for _, instance in ipairs(inventory.copies) do
        if checkpoint then checkpoint() end
        local equipped = instance.state == "equipped"
        local group = not equipped and effectGroup(instance.facts)
        local copyKey = equipped and equippedCopyKeys[instance] or self:GetOwnedCopyKey(instance.entry.item_id, instance.entry.item_link)
        if copyKey then copyCounts[copyKey] = (copyCounts[copyKey] or 0) + 1 end
        if group then
            local value, exact, previous = identity(instance, copyKey)
            local entry, facts = instance.entry, instance.facts
            append(group, value, previous)
            ordinals[value] = (ordinals[value] or 0) + 1
            if facts.set_key or facts.unique_group or facts.unique_group_id or sets[entry.item_id] or sets[tostring(entry.item_id)] then
                append("*", value, previous)
            end
            local ordinal = ordinals[value]
            local kind = instance.state == "bank" and "bank" or "bags"
            local key = self:SavedInputKey(kind, exact, entry.guid or false, ordinal, 1)
            positions[entry.sourceId or instance] = {group = group, exact = exact, link = entry.item_link,
                guid = entry.guid, ordinal = ordinal, key = key}
            if instance.status then waiting[group] = true end
        end
    end
    for _, unresolved in ipairs(inventory.unresolvedCopies) do
        if checkpoint then checkpoint() end
        local group = self:GetComparisonGroup(unresolved.item)
        waiting[group or "all"] = true
        append(group or "*", self:SavedInputKey("pending", unresolved.entry.item_id, unresolved.entry.item_link, unresolved.state))
    end
    if owned.bagsIncomplete and #inventory.unresolvedCopies == 0 then waiting.all = true end
    for key, item in pairs(inventory.catalog.observed) do
        if checkpoint then checkpoint() end
        originalObservations[key] = item
        local group = self:GetComparisonGroup(item)
        if group then
            local raw = item.nativeFacts or item
            local observation = self:SavedInputKey(key, nativeValue(raw))
            if type(item.id) ~= "number" or owned[item.id] then
                ownedObservations[#ownedObservations + 1] = self:SavedInputKey(group, item.id, observation)
            end
            if ownedGroups[group] == nil then
                local values = groups[group]
                if values then table.sort(values) end
                ownedGroups[group] = values and table.concat(values, "\030") or false
            end
            local previous = rechecking and self:SavedInputKey(key, nativeValue(plan24Facts(raw)))
            append(group, observation, previous)
        end
    end
    for group, values in pairs(groups) do
        if checkpoint then checkpoint() end
        table.sort(values)
        groups[group] = table.concat(values, "\030")
        if ownedGroups[group] == nil then ownedGroups[group] = groups[group] end
    end
    for group, values in pairs(previousGroups or {}) do
        if checkpoint then checkpoint() end
        table.sort(values)
        previousGroups[group] = table.concat(values, "\030")
    end
    table.sort(ownedObservations)
    local scorer = addon.ForeverScoring
    local encounter = addon:GetEncounterSignature()
    local characterKey = self:SavedInputKey(groups["*"], waiting.all, player.class, player.spec, (player.raidPresentation or player.guidePhase or player.phase), player.level,
        player.specs, scorer.talentSignature, scorer.adviceModelRevision, addon.UI:GetDefenseSignature(), addon:GetPlayerRaceName(),
        addon:GetPlayerFactionName(), addon:GetAvailabilityPhaseIndex(player.phase), owned.equippedTwoHand, encounter)
    -- Keep the exact persisted namespace readable across upgrades. Runtime
    -- reconciliation can also transfer decisions proved invariant in a group.
    local common = self:SavedInputKey(global, groups["*"], waiting.all, player.class, player.spec, (player.raidPresentation or player.guidePhase or player.phase), player.level,
        player.specs, scorer.talentSignature, addon.UI:GetDefenseSignature(), addon:GetPlayerRaceName(),
        addon:GetPlayerFactionName(), addon:GetAvailabilityPhaseIndex(player.phase), owned.equippedTwoHand)
    local inputs = {owned = owned, player = player, legacyCommon = common, characterKey = characterKey, groups = groups, waiting = waiting, positions = positions,
        worn = global, wornGroups = wornGroups, changedGroups = {}, copyCounts = copyCounts, missingEffectGroups = missingEffectGroups,
        originalObservations = originalObservations,
        ownedGroups = ownedGroups, ownedObservationKey = table.concat(ownedObservations, "\030"),
        scopes = {}, inventory = inventory,
        observed = observed, talents = scorer.talentSignature,
        modelRevision = scorer.adviceModelRevision,
        defense = addon.UI.defenseSignature, data = BigBiSListData.stat_rank, encounter = encounter}
    addon.BadgeDependencies:WornProjection(inputs)
    if rechecking then
        local prior = {worn = previousWorn, groups = previousGroups, wornGroups = wornGroups,
            waiting = waiting, player = player, inventory = inventory, scopes = {}}
        prior.characterKey = self:SavedInputKey(previousGroups["*"], waiting.all, player.class, player.spec,
            (player.raidPresentation or player.guidePhase or player.phase), player.level, player.specs, scorer.talentSignature, scorer.adviceModelRevision, addon.UI:GetDefenseSignature(),
            addon:GetPlayerRaceName(), addon:GetPlayerFactionName(), addon:GetAvailabilityPhaseIndex(player.phase),
            owned.equippedTwoHand, encounter)
        addon.BadgeDependencies:WornProjection(prior, previousWornFacts)
        inputs.previousEffects = prior
        inputs.equivalentJustice = owned.savedEquivalentJustice and encounter == "///"
    end
    return inputs
end

function rating:GetBadgeScope(inputs, group)
    if not inputs or not group then return end
    if not inputs.scopes[group] then
        inputs.scopes[group] = "badge/2/" .. self:SavedInputKey(inputs.characterKey, group, inputs.groups[group],
            inputs.localWorn[group], inputs.outside, inputs.waiting[group])
        local prior = inputs.previousEffects
        local cache = prior and self.savedResults
        if cache and cache.effectStats then
            local oldScope = self:GetBadgeScope(prior, group)
            if oldScope ~= inputs.scopes[group] then
                if inputs.equivalentJustice and group ~= "Trinket" then
                    inputs.restorableEffectScopes = inputs.restorableEffectScopes or {}
                    inputs.restorableEffectScopes[group] = oldScope
                else
                    local entries = cache.comparisons[storage.scope(cache.root, oldScope, true)]
                    local checkpoint = self:GetWorkCheckpoint()
                    for _, entry in pairs(entries or {}) do
                        if checkpoint then checkpoint() end
                        checkEffectEntry(cache, entry, "loadout effect", nil, inputs.scopes[group])
                    end
                end
            end
        end
    end
    return inputs.scopes[group]
end

-- Badge marks can be read directly during a draw without decoding their
-- detailed tooltip comparisons.
local markFields = {appearance="table", sellValue="number", result="table", spec="table", bestChoice="boolean",
    situation="string", situationOnly="boolean", currentOwnedComparison="boolean", personalGain="boolean",
    outline="boolean", labels="table"}
local resultFields = {bis="boolean", delta="number", status="string", bank="boolean", equipSwap="table",
    conditional="boolean", defenseWarning="string", placement="table"}
local placementFields = {status="string", rank="number", total="number"}
local swapFields = {status="string", delta="number"}
local specFields = {role="string", name="string", icon="number"}
local appearanceFields = {r="number", g="number", b="number", futureLevel="number"}
local function badgeFields(value, fields)
    if type(value) ~= "table" then return false end
    for key, v in pairs(value) do
        local kind = type(v)
        if kind ~= fields[key] or kind == "number" and not (v > -math.huge and v < math.huge)
            or kind == "string" and #v > 256 then return false end
    end
    return true
end
local function badgeMark(record)
    if not record or record.badgeVersion ~= 1 then return end
    local m = record.mark
    if m == false then return false end
    if not badgeFields(m, markFields) or not badgeFields(m.appearance, appearanceFields) then return end
    if m.situation and (not BigBiSListData.published_gear or not BigBiSListData.published_gear.situations[m.situation]) then return end
    if m.sellValue then
        if type(m.sellValue) ~= "number" or not (m.sellValue > 0 and m.sellValue < math.huge) then return end
    elseif not badgeFields(m.result, resultFields) or not badgeFields(m.result.placement, placementFields)
        or not badgeFields(m.spec, specFields) or not m.spec.name
        or m.result.equipSwap and not badgeFields(m.result.equipSwap, swapFields) then return end
    local entries = 0
    for spec, label in pairs(m.labels or {}) do
        entries = entries + 1
        if entries > 4 or type(spec) ~= "string" or #spec > 64 or type(label) ~= "string" or #label > 256 then return end
    end
    local a = m.appearance
    for _, channel in ipairs({"r", "g", "b"}) do
        if type(a[channel]) ~= "number" or not (a[channel] >= 0 and a[channel] <= 1) then return end
    end
    if a.futureLevel ~= nil and (type(a.futureLevel) ~= "number" or not (a.futureLevel >= 1 and a.futureLevel <= 60)) then return end
    return m
end

function rating:CurrentBadgeStore()
    if not bundle or bundle.data ~= BigBiSListData.stat_rank or not (source and source.guide_signature) then return end
    local saved = addon:GetCharacterDB().guideComparisons
    if type(saved) ~= "table" or saved.version ~= CACHE_VERSION or saved.effectUpgrade
        or type(saved.comparisons) ~= "table" or not next(saved.comparisons) then return end
    local key, previous = generation(saved)
    if key and not previous and saved.generation == key then return saved end
end

function rating:ReadBadgeFromStore(root, scope, key, singleton, checkStorageEffects, subject)
    if not root or root ~= self:CurrentBadgeStore() or scope:sub(1, 8) ~= "badge/2/" then return end
    local store = root.comparisons[storage.scope(root, scope, true)]
    if type(store) ~= "table" then return end
    local record, witness = store[key]
    if not validSavedRecord(key, record) then
        if not singleton then return end
        local aliases = directBadgeCopies[store]
        if not aliases then
            aliases = {}
            -- An incomplete scan cannot prove any singleton witness.
            local searched = 0
            for candidate, saved in pairs(store) do
                searched = searched + 1
                if searched > 16 or not self:HasFrameBudget() then return end
                if validSavedRecord(candidate, saved) then
                    local alias, guid = badgeCopyAlias(candidate)
                    if alias then
                        if aliases[alias] == nil then
                            aliases[alias] = {key = candidate, guid = guid}
                        else
                            aliases[alias] = false
                        end
                    end
                end
            end
            directBadgeCopies[store] = aliases
        end
        local copy = aliases[key]
        if not copy then return end
        key, record, witness = copy.key, store[copy.key], copy.guid
        if not validSavedRecord(copy.key, record) then return end
    end
    if subject and record.ringOrder ~= 1 then
        if not self:LegacyAdviceSafe(self.snapshot, subject) or root ~= self:CurrentBadgeStore()
            or store[key] ~= record then return end
    end
    local mark = badgeMark(record)
    if checkStorageEffects and mark and mark.result and mark.result.conditional and record.storageEffectsChecked ~= true then return end
    if mark ~= nil then
        addon.UI:CountPerformance("badgeRestored")
        return mark, witness
    end
end

function rating:PrepareBadgeCache()
    if not bundle or bundle.data ~= BigBiSListData.stat_rank then return end
    local builder = self.savedResultsBuild
    local cache = self.savedResults or builder and builder.badges
    if not cache or cache.root ~= addon:GetCharacterDB().guideComparisons or cache.badgeGeneration ~= bundle.generation
        or cache.badgeSignature ~= source.guide_signature or cache.adviceModelRevision ~= addon.ForeverScoring.adviceModelRevision then
        local status
        cache, status = savedCache("badges")
        if status then return nil, status end
        if cache then
            cache.badgeGeneration, cache.badgeSignature = bundle.generation, source.guide_signature
            cache.adviceModelRevision = addon.ForeverScoring.adviceModelRevision
            for scope in pairs(cache.comparisons) do
                if scope:sub(1, 8) == "badge/1/" then cache.oldBadgeScopes = true; break end
            end
        end
    end
    return cache
end

function rating:ReadBadge(scope, key, singleton, effectWitness, checkStorageEffects, subject)
    local cache = self:PrepareBadgeCache()
    scope = cache and storage.scope(cache.root, scope, true) or scope
    local entry = cache and cache.comparisons[scope] and cache.comparisons[scope][key]
    local witness
    if not entry and singleton and cache and cache.badgeCopies then
        local group = cache.badgeCopies[scope]
        local copies = group and group[key]
        if copies then
            local guid, saved = next(copies)
            if guid and not next(copies, guid) then entry, witness = saved, guid end
        end
    end
    if entry then
        local reason = usesOldEffects(cache, entry) and encounterEffectReason()
        if reason then checkEffectEntry(cache, entry, reason, nil, scope, key); return end
        if subject and entry.record.ringOrder ~= 1 then
            if not self:LegacyAdviceSafe(self.snapshot, subject) or cache.root ~= addon:GetCharacterDB().guideComparisons
                or entry.store[entry.key] ~= entry.record then return end
        end
        local mark = badgeMark(entry.record)
        -- Older conditional storage marks did not record the action's effect uncertainty.
        if checkStorageEffects and mark and mark.result and mark.result.conditional and entry.record.storageEffectsChecked ~= true then
            removeEntry(cache, entry)
            return
        end
        if mark ~= nil then
            checkEffectEntry(cache, entry, nil, effectWitness)
            addon.UI:CountPerformance("badgeRestored")
            return mark, witness
        end
        removeEntry(cache, entry)
    end
end

function rating:InvalidateMigratedBadge(scope, key, reason, replacementScope, replacementKey)
    local cache = self.savedResults
    scope = cache and storage.scope(cache.root, scope, true) or scope
    local entry = cache and cache.comparisons[scope] and cache.comparisons[scope][key]
    if entry then checkEffectEntry(cache, entry, reason, nil, replacementScope, replacementKey) end
end

function rating:ReadMigratedBadge(inputs, group, scope, key, singleton, oldOffer, checkStorageEffects, subject)
    local oldScope = inputs.restorableEffectScopes and inputs.restorableEffectScopes[group]
    if not oldScope then return end
    if oldOffer then self:InvalidateMigratedBadge(oldScope, oldOffer, "candidate effect", scope, key); return end
    local mark, witness = self:ReadBadge(oldScope, key, singleton, "ordinary worn Hand of Justice", checkStorageEffects, subject)
    if mark == nil then return end
    local cache = self.savedResults
    oldScope = storage.scope(cache.root, oldScope, true)
    local entry = cache.comparisons[oldScope][key]
    if not entry and witness then entry = cache.badgeCopies[oldScope][key][witness] end
    if entry then
        removeEntry(cache, entry)
        storeRecord(cache, "badges", entry.key, entry.record, scope, true)
    end
    return mark, witness
end

function rating:ReadPreviousBadge(inputs, group, key, singleton, checkStorageEffects, subject)
    local cache = self:PrepareBadgeCache()
    if not cache or not cache.oldBadgeScopes then return end
    inputs.oldScopes = inputs.oldScopes or {}
    if not inputs.oldScopes[group] then
        inputs.oldScopes[group] = "badge/1/" .. self:SavedInputKey(inputs.legacyCommon, group, inputs.groups[group], inputs.waiting[group])
    end
    return self:ReadBadge(inputs.oldScopes[group], key, singleton, nil, checkStorageEffects, subject)
end

function rating:SaveBadge(scope, key, mark, storage)
    if not bundle or bundle.data ~= BigBiSListData.stat_rank then return end
    local cache = savedCache()
    if not cache then return end
    local record = {badgeVersion = 1, ringOrder = 1, nodes = {}, mark = mark, storageEffectsChecked = storage and true or nil,
        bytes = 256 + 4 * (#key + #self:SavedInputKey(mark))}
    if badgeMark(record) ~= nil then
        storeRecord(cache, "badges", key, record, scope)
        addon.UI:CountPerformance("badgeSaved")
    end
end

function rating:TrackSavedNative(context, link, facts, status)
    local inputs = self.work and self.work.savedInputs
    if not inputs and not context.equipment then return end
    local value = nativeValue(facts, status)
    if context.equipment then
        context.nativeInputs = context.nativeInputs or {}
        context.nativeInputs[link] = value
        context.exactFacts = context.exactFacts or {}
        context.exactFacts[link] = not status and facts or nil
    end
    self:RecordSavedInput("native", link, value)
    if inputs then inputs.exactFacts[link] = not status and facts or nil end
end

function rating:TrackSavedInventory(inventory)
    local inputs = self.work and self.work.savedInputs
    if not inputs or self.work.savedInventory == inventory then return end
    for link, value in pairs(inventory.nativeInputs or {}) do self:RecordSavedInput("native", link, value) end
    for link, facts in pairs(inventory.exactFacts or {}) do inputs.exactFacts[link] = facts end
    -- The scratch inventory is kept on the job, outside the saved input table.
    self.work.savedInventory = inventory
end

function rating:ValidateSavedNative(dependencies, checkpoint, options)
    local native = dependencies.native
    if type(native) ~= "table" or dependencies.exactFacts ~= nil and type(dependencies.exactFacts) ~= "table" then return false end
    for link, previous in pairs(native) do
        if checkpoint then checkpoint() end
        if options and not options.current() then return false end
        if type(link) ~= "string" or type(previous) ~= "string" then return false end
        local id = tonumber(link:match("item:(%d+)"))
        local key = id and self:NormalizeLink(id, link)
        if not key then return false end
        local base = self.catalog and self.catalog.items[tostring(id)]
        local facts, status = self:ReadNative(id, key, link, base)
        -- A delayed limit can change the legal replacement even when all
        -- of the saved stats match. Do not borrow the old verdict here.
        if self.pendingUniqueness and self.pendingUniqueness[id] then return false end
        if nativeValue(facts, status) ~= previous then
            local prior = dependencies.exactFacts and dependencies.exactFacts[link]
            if status ~= "loading" or type(prior) ~= "table" or prior.id ~= id or prior.key ~= key
                or prior.statLink ~= link or nativeValue(prior) ~= previous then return false end
            local leads = base and base.missing_effects
            if leads and #leads > 0 and self:SavedInputKey(prior.missing_effects) ~= self:SavedInputKey(leads) then
                return false
            end
            dependencies.borrowed = dependencies.borrowed or {}
            dependencies.borrowed[link] = prior
        end
    end
    for key, observed in pairs(self.catalog and self.catalog.observed or {}) do
        local uses = options and options.usesObservation
        if not native[observed.statLink] and (not uses or uses(key, observed, dependencies)) then return false end
    end
    return true
end

function rating:RecheckSavedNative(id)
    local pending = self.borrowedNative and self.borrowedNative[id]
    if not pending then return end
    local changed, signatures = {}, {}
    local base = self.catalog and self.catalog.items[tostring(id)]
    for link, prior in pairs(pending) do
        if self.native[id] then self.native[id][link] = nil end
        local fresh, status = self:ReadNative(id, prior.key, link, base)
        if status == "loading" then
            self.native[id] = self.native[id] or {}
            self.native[id][link] = prior
        else
            pending[link] = nil
            if nativeValue(fresh, status) ~= nativeValue(prior) then
                if self.catalog then
                    local observed = self.catalog.observed[prior.key]
                    if observed and observed.statLink == link then
                        self:SetCatalogObservation(self.catalog, prior.key, nil)
                    end
                end
                changed[prior.key] = true
                signatures[prior.key] = fresh and not status and fresh or "unavailable"
            end
        end
    end
    if not next(pending) then self.borrowedNative[id] = nil end
    if next(changed) then
        local ui = addon.UI
        ui:RememberItemStatFacts(id, signatures)
        ui:PublishItemStatChanges(id, changed, "item stats changed")
        if addon.ScheduleItemTooltipRefresh then addon:ScheduleItemTooltipRefresh(id) end
        if addon.AcquisitionHighlights then addon.AcquisitionHighlights:InvalidateStorage() end
    end
end

local function borrowNative(dependencies)
    local requests = {}
    for link, facts in pairs(dependencies.borrowed or {}) do
        local id = facts.id
        rating.native[id] = rating.native[id] or {}
        rating.native[id][link] = facts
        if rating.inventory and rating.inventory.pending[id] then
            rating.inventory, rating.contexts = nil, nil
        end
        rating.borrowedNative = rating.borrowedNative or {}
        local pending = rating.borrowedNative[id]
        if not pending then pending = {}; rating.borrowedNative[id] = pending end
        local scheduled = next(pending) ~= nil
        pending[link] = facts
        addon.UI:RememberItemStatFacts(id, {[facts.key] = facts}, true)
        if not scheduled then requests[id] = true end
    end
    for id in pairs(requests) do
        local loading = addon.UI.pendingItemLoads and addon.UI.pendingItemLoads[id]
        if not (loading and loading.requested) and Item and Item.CreateFromItemID then
            local item = Item:CreateFromItemID(id)
            if item and item.ContinueOnItemLoad then
                local itemId = id
                item:ContinueOnItemLoad(function() rating:RecheckSavedNative(itemId) end)
            end
        end
    end
end

local function restoreObservations(dependencies)
    local catalog = rating.catalog
    if not catalog then return end
    for key, item in pairs(dependencies.observed) do
        if not catalog.observed[key] then
            rating:SetCatalogObservation(catalog, key, item)
        end
    end
end

local function legacyPageEffectReason(owned, dependencies, page, checkpoint)
    local ownedEffects = ownedEffectKey(owned, checkpoint)
    local exact = type(page) == "table" and page.kind == "bis-list-search" and page.id and page.group
    local invariant = owned.savedEquivalentJustice and (page == "wishlist" or exact and page.group ~= "Trinket")
    if ownedEffects and not invariant then return "owned gear effect" end
    local encounter = encounterEffectReason()
    if encounter then return encounter end
    if page == "bis-list-rows" and type(dependencies.comparisonItems) == "table" then
        -- The published payload is part of the generation and stayed identical.
        -- The By Slot page saved every item used for its personal comparisons.
        for id in pairs(dependencies.comparisonItems) do
            if checkpoint then checkpoint() end
            if rating:SavedItemEffectKey(id) then return "list item effect" end
        end
        return nil
    elseif page == "wishlist" then
        for key, row in pairs(addon:GetCharacterDB().wishlist or {}) do
            if checkpoint then checkpoint() end
            local id = type(row) == "table" and row.item_id or tonumber(tostring(key):match("^(%d+)"))
            local link = type(row) == "table" and row.item_link
            local item = id and rating:GetPublishedFacts(tostring(id))
            local group = rating:GetComparisonGroup(item)
            if rating:SavedItemEffectKey(id, link) or group == "Weapons" or group == "Trinket" then
                return "wishlist item effect"
            end
        end
        return nil
    elseif exact then
        if rating:SavedItemEffectKey(page.id, page.link) then return "search item effect" end
        -- Other choices in these groups can change the exact item's placement.
        if page.group ~= "Weapons" and page.group ~= "Trinket" then return nil end
    end
    return "packed reference choices"
end

function rating:HasSavedViews()
    local saved = addon:GetCharacterDB().guideComparisons
    return type(saved) == "table" and saved.version == CACHE_VERSION and type(saved.views) == "table" and next(saved.views) ~= nil
end

function rating:HasSavedAdvice()
    local saved = addon:GetCharacterDB().guideComparisons
    return type(saved) == "table" and saved.version == CACHE_VERSION
        and type(saved.comparisons) == "table" and next(saved.comparisons) ~= nil
end

function rating:GetSavedPreparedPage(owned, key, checkpoint, options, page)
    local cache = key and savedCache("views")
    local entry = cache and cache.views[key]
    local job = self.work
    if job then job.restoringView = entry ~= nil end
    if not entry then return end
    if job then job.deadline = job.frameDeadline end
    local function damagedRow(row)
        if cache.views[key] == entry then removeEntry(cache, entry) end
        if options and options.damagedRow then options.damagedRow(row)
        else
            addon.UI:Invalidate("query", "saved results unreadable")
            addon.UI:ScheduleRefresh(nil, "saved results unreadable")
        end
    end
    local decode, valid = decodeRecord(entry.record, owned, damagedRow, nil, entry.record.strings ~= nil)
    local dependencies = decode and decode(entry.record.dependencies, checkpoint)
    if decode and type(entry.record.viewportInputs) == "table" then
        dependencies = {}
        for field, value in pairs(entry.record.viewportInputs) do dependencies[field] = value end
    end
    local function leave(damaged)
        if job then job.restoringView = nil end
        if damaged and cache.views[key] == entry then removeEntry(cache, entry) end
    end
    if type(dependencies) ~= "table" or type(dependencies.observed) ~= "table" or not valid() then
        leave(true)
        return
    end
    if usesOldEffects(cache, entry) and not previouslyCheckedEffects(cache, entry, owned) then
        local reason = legacyPageEffectReason(owned, dependencies, page, checkpoint)
        if reason then checkEffectEntry(cache, entry, reason); leave(false); return end
    end
    if addon.UI:ValidatePreparedPageDependencies(dependencies, checkpoint, options) and (not options or options.current()) then
        for key, item in pairs(dependencies.observed) do
            if checkpoint then checkpoint() end
            if type(item) ~= "table" or item.key ~= key or type(item.slot) ~= "string"
                or type(item.statLink) ~= "string" or dependencies.native[item.statLink] ~= nativeValue(item.nativeFacts) then
                leave(true)
                return
            end
        end
        if entry.record.ringOrder ~= 1 and not self:LegacyPageSafe(owned, dependencies, page, checkpoint) then
            leave(false)
            return
        end
        restoreObservations(dependencies)
        borrowNative(dependencies)
        if entry.record.copies then self:ResolveOwnedInventory(owned) end
        local result = decode(entry.record.root, checkpoint)
        if type(result) == "table" and valid() then
            if page == "wishlist" and (type(result.entries) ~= "table" or type(result.cursor) ~= "number"
                or type(result.rowCount) ~= "number" or result.rowCount > #result.entries) then
                leave(true)
                return
            end
            if job then job.restoringView = nil end
            if options and not options.current() or cache.views[key] ~= entry
                or cache.root ~= addon:GetCharacterDB().guideComparisons then return end
            checkEffectEntry(cache, entry)
            if entry.record.browseProjection and entry.record.ringOrder ~= 1 then
                self.validatedProjections = self.validatedProjections or setmetatable({}, {__mode = "kv"})
                self.validatedProjections[entry.record] = owned
            end
            return result, dependencies, entry.record
        end
        leave(true)
        return
    end
    leave(false)
end

function rating:SavePreparedPage(owned, key, value, inputs, current, checkpoint)
    if not key or not inputs or inputs.changed or not current() then return end
    local cache = savedCache("views")
    local compact = value.workspaceKey == "endgame/By Slot" and type(value.rows) == "table"
    local record = cache and encodeRecord(value, owned, key, inputs, checkpoint, false, compact)
    if record and cache == savedCache("views") and current() then
        record.ringOrder = 1
        storeRecord(cache, "views", key, record)
        return record
    end
end

function rating:QueuePreparedPage(owned, key, value, inputs, current, onSaved)
    if not key or not inputs or inputs.changed then return end
    for identity, item in pairs(self.catalog and self.catalog.observed or {}) do
        if item.statLink and inputs.native[item.statLink] == nativeValue(item.nativeFacts) then
            inputs.observed[identity] = item
        end
    end
    local job = self:QueueWork(5, function(checkpoint)
        local record = self:SavePreparedPage(owned, key, value, inputs, current, checkpoint)
        if record and onSaved then onSaved(record) end
    end, current)
    self:TagWork(job, "saved view page", "view completed", value.workspaceKey or value.columnMode)
end

-- One display projection is attached to the prepared page whose dependencies
-- were validated. The projection cannot outlive a replacement of that page.
function rating:GetSavedBrowseProjection(record, key, owned, checkpoint)
    if record and record.ringOrder ~= 1 and not (self.validatedProjections and self.validatedProjections[record] == owned) then return end
    local saved = record and record.browseProjection
    if type(saved) ~= "table" or saved.key ~= key or type(saved.nodes) ~= "table" or type(saved.rows) ~= "number" then return end
    local decode, valid = decodeRecord(saved, owned, nil, nil, nil, true)
    local view = decode and decode(saved.root, checkpoint)
    if type(view) == "table" and #view == saved.rows and valid() then return view end
end

function rating:QueueSavedBrowseProjection(record, pageKey, key, owned, rows, current)
    local cache = savedCache("views")
    local function valid()
        local entry = cache and cache.views[pageKey]
        return cache == savedCache("views") and entry and entry.record == record and current()
    end
    local job = self:QueueWork(5, function(checkpoint)
        local saved = encodeRecord(rows, owned, key, {}, checkpoint, nil, nil, nil, true)
        if not saved or not valid() then return end
        local previous = record.browseProjection
        local bytes = saved.bytes - (type(previous) == "table" and tonumber(previous.bytes) or 0)
        saved.key, saved.rows = key, #rows
        record.browseProjection = saved
        record.bytes = record.bytes + bytes
        cache.root.bytes = cache.root.bytes + bytes
        cache.bytes.views = cache.bytes.views + bytes
    end, valid)
    job.stepReserveMs = .10
    self:TagWork(job, "saved browse projection", "display completed", "By Slot")
end

-- Settled display records use the same graph format as personal comparisons.
rating.adviceFormatVersion = 7
-- Wishlist saves the item view, independently of the external tooltip lines.
rating.wishlistFormatVersion = 5

local function missingWornFacts(instance)
    local facts = instance.facts
    return not facts or not facts.level or not facts.stats or facts.stats_unavailable
end

local function wornFactsIncomplete(inventory)
    if inventory.wornFactsIncomplete == nil then
        for _, instance in pairs(inventory.equipment) do
            -- An optional native lookup can fail while the exact authored
            -- scoring facts remain available for this worn copy.
            if missingWornFacts(instance) or instance.status == "loading" then
                inventory.wornFactsIncomplete = true
                return true
            end
        end
        inventory.wornFactsIncomplete = false
    end
    return inventory.wornFactsIncomplete
end

local function inventoryIncomplete(inventory)
    return next(inventory.pending or {}) or next(inventory.unresolvedCopies or {}) or wornFactsIncomplete(inventory)
end

local function hasCrossSlotConstraint(item)
    local sets = BigBiSListData.character_scoring.item_sets or {}
    return item.set_id or item.set_key or item.effect_set or sets[item.id] or sets[tostring(item.id)]
        or item.unique_group or item.unique_group_id
end

-- Worn gear always contributes to the score. A storage copy with unreadable
-- stats is local to its catalog slot only when its exact identity and lack of
-- cross-slot constraints are known. Unknown copies keep every group provisional.
local function missingStorageGroups(self, inventory)
    if inventory.missingStorageGroups ~= nil then return inventory.missingStorageGroups end
    local blocked, missing, linked = {}, {}, {}
    local checkpoint = self:GetWorkCheckpoint()
    local function add(entry)
        local item = inventory.catalog.items[tostring(entry.item_id)]
        local exact = self:NormalizeLink(entry.item_id, entry.item_link)
        local group = item and self:GetComparisonGroup(item)
        if not group or exact ~= item.key or item.has_random_stats or item.unreadable_effects
            or hasCrossSlotConstraint(item) then return false end
        blocked[group], missing[entry.item_id] = true, true
        return true
    end
    local function classify()
        if wornFactsIncomplete(inventory) then return false end
        for _, copy in ipairs(inventory.unresolvedCopies) do
            if checkpoint then checkpoint() end
            if not add(copy.entry) then return false end
        end
        for _, instance in ipairs(inventory.copies) do
            if checkpoint then checkpoint() end
            if instance.status then
                if not add(instance.entry) then return false end
            elseif hasCrossSlotConstraint(instance.facts) then
                local group = self:GetComparisonGroup(instance.facts)
                if group then linked[group] = true end
            end
        end
        for id in pairs(inventory.pending) do if not missing[id] then return false end end
        return blocked
    end
    inventory.missingStorageGroups, inventory.adviceLinkedGroups = classify(), linked
    return inventory.missingStorageGroups
end

local function scopedInventoryReady(self, inventory, groups)
    if not inventoryIncomplete(inventory) then return true end
    if not groups then return false end
    local blocked = missingStorageGroups(self, inventory)
    if not blocked then return false end
    for group in pairs(groups) do
        if blocked[group] or group == "Ranged" and blocked.Quiver or group == "Quiver" and blocked.Ranged then return false end
    end
    return true
end

function rating:UnresolvedEquippedAdvice(owned)
    local inventory = owned and self.snapshot == owned and self.inventory
    if not inventory then return end
    local pending, unavailable
    local states = addon.UI.statLoadStates
    for _, instance in pairs(inventory.equipment) do
        local id = instance.entry.item_id
        local state = states and states[id]
        if (inventory.pending[id] or instance.status == "unavailable" and missingWornFacts(instance))
            and not (state and state.ready) then
            if instance.status == "unavailable" or state and state.exhausted then
                unavailable = unavailable or {}
                unavailable[id] = true
            else
                pending = pending or {}
                pending[id] = true
            end
        end
    end
    return pending, unavailable
end

function rating:AdviceScope(owned, player, entry, priorFormat)
    if not (owned and player and source and source.guide_signature) or owned.equippedOnly or owned.inventoryIncomplete
        or owned.bagsIncomplete or next(owned.unreadableEquipmentSlots or {}) then return end
    local inventory = self:ResolveOwnedInventory(owned)
    if not inventory then return end
    if inventoryIncomplete(inventory) then
        if not entry then return end
        local instance = inventory.bySource[entry.sourceId] or inventory.equipment[entry.equippedKey]
        local group = instance and not instance.status and self:GetComparisonGroup(instance.facts)
        if not group or not scopedInventoryReady(self, inventory, {[group] = true}) then return end
        -- Display advice covers several purposes and builds. Admit a partial
        -- save only when no alternative in the group can bring in a peer.
        if inventory.adviceLinkedGroups[group] then return end
    end
    local race, faction = addon:GetPlayerRaceName(), addon:GetPlayerFactionName()
    local phase = addon:GetAvailabilityPhaseIndex(player.phase)
    local talents, defense = addon.ForeverScoring.talentSignature, addon.UI:GetDefenseSignature()
    local tooltips, locale = addon:GetAccountDB().profile.tooltips, GetLocale and GetLocale()
    local encounter, version = addon:GetEncounterSignature(), priorFormat or self.adviceFormatVersion
    local inputs = self:SavedInputKey(version, player.class, player.level, player.specs, (player.raidPresentation or player.guidePhase or player.phase),
        race, faction, phase, talents, defense, tooltips, locale, encounter)
    local field = priorFormat and ("previousAdviceScope" .. priorFormat) or "adviceScope"
    local previous = inventory[field]
    if previous and previous.inputs == inputs then return previous.scope end
    if not inventory.adviceSignature then inventory.adviceSignature = self:SavedInputKey(inventory.nativeInputs or {}) end
    local scope = "advice/" .. self:SavedInputKey(version, inventory.adviceSignature, self:SavedGearKey(owned), player.class,
        player.level, player.specs, (player.raidPresentation or player.guidePhase or player.phase), race, faction, phase, talents, defense, tooltips, locale, encounter,
        ownedEffectKey(owned, self:GetWorkCheckpoint()))
    inventory[field] = {inputs = inputs, scope = scope}
    return scope
end

function rating:SavedScopeRecords(root, scope)
    return root.comparisons[storage.scope(root, scope, true)]
end

function rating:HasSavedRewardSet(scope, id)
    local cache = scope and savedCache()
    for _, record in pairs(cache and self:SavedScopeRecords(cache.root, scope) or {}) do
        if type(record) == "table" and record.questId == id then return true end
    end
end

function rating:ReadAdvice(owned, scope, key, current, checkpoint, subject)
    local direct = type(scope) == "string" and scope:sub(1, 7) == "advice/"
    local cache = scope and savedCache(direct and "header" or nil)
    scope = cache and storage.scope(cache.root, scope, true) or scope
    local entry = cache and cache.comparisons[scope] and cache.comparisons[scope][key]
    if not entry and cache and cache ~= self.savedResults then
        local store = cache.root.comparisons[scope]
        local record = type(store) == "table" and store[key]
        if validSavedRecord(key, record) then entry = {store = store, key = key, record = record} end
    end
    if entry then
        local reason = usesOldEffects(cache, entry) and not previouslyCheckedEffects(cache, entry, owned)
            and encounterEffectReason()
        if reason then checkEffectEntry(cache, entry, reason); return end
        local record = storage.open(cache.root, entry.record, entry.key, checkpoint)
        if not record then return end
        local decode, valid = decodeRecord(record, owned)
        local inputs = decode and decode(entry.record.dependencies, checkpoint)
        local options = {current = current, usesObservation = function(_, item)
            local ownedInputs = self.snapshot == owned and self.inventory and self.inventory.nativeInputs
            return not (ownedInputs and ownedInputs[item.statLink]) and inputs.slots and inputs.slots[item.slot]
        end}
        if type(inputs) == "table" and (inputs.slots == nil or type(inputs.slots) == "table") and valid()
            and addon.UI:ValidatePreparedPageDependencies(inputs, checkpoint, options)
            and not next(inputs.borrowed or {}) and current()
            and (entry.record.ringOrder == 1 or self:LegacyAdviceSafe(owned, subject)) then
            local result = decode(entry.record.root, checkpoint)
            if type(result) == "table" and valid() and current() and entry.store[entry.key] == entry.record
                and cache.root == addon:GetCharacterDB().guideComparisons then
                checkEffectEntry(cache, entry)
                addon.UI:CountPerformance("adviceRestored")
                return result, inputs
            end
        end
    end
    addon.UI:CountPerformance("adviceMisses")
end

function rating:SaveAdvice(owned, scope, key, value, inputs, current, checkpoint)
    if not scope or not inputs or inputs.changed or not current() then return end
    local cache = savedCache()
    -- Owned native facts have already been verified as part of the shared scope.
    local native, ownedInputs = {}, self.snapshot == owned and self.inventory and self.inventory.nativeInputs or {}
    for link, fact in pairs(inputs.native) do
        if ownedInputs[link] ~= fact then native[link] = fact end
    end
    local dependencies = {native = native, slots = inputs.slots, progression = inputs.progression,
        quests = inputs.quests, recipes = inputs.recipes, standings = inputs.standings}
    local record = cache and encodeRecord(value, owned, key, dependencies, checkpoint, true)
    -- Do not carry the encoder's final slice into an atomic storage write.
    if record and checkpoint then checkpoint(.18) end
    if record and not inputs.changed and current() and cache == savedCache() then
        record.ringOrder = 1
        record.questId = value.questId
        storeRecord(cache, "comparisons", key, record, scope)
        addon.UI:CountPerformance("adviceSaved")
        return true
    end
end

local function comparisonDefenseSignature(self, context)
    local purpose = context.purpose
    if purpose and (not context.activeBuild or not purpose.defense_reference) then return "" end
    local captured = self.sharedComparisonDefense
    return captured and captured.signature
        or addon.UI and addon.UI.GetDefenseSignature and addon.UI:GetDefenseSignature() or ""
end

local function comparisonScope(context, missing)
    local owned = context.owned
    if not owned or context.guaranteedRewards or owned.equippedOnly or owned.bagsIncomplete or owned.inventoryIncomplete
        or next(context.pending or {}) or next(context.unresolvedCopies or {})
        or not rating.inventory or context.equipmentFacts ~= rating.inventory.equipment then return end
    local defense = comparisonDefenseSignature(rating, context)
    local catalog = context.catalog
    local memo = context.savedComparisonScope
    local purpose = context.purpose and context.purpose.id or ""
    local build = context.publishedBuild or context.activeBuild and context.activeBuild.publishedBuild or ""
    if memo and memo.purpose == purpose and memo.build == build and memo.defense == defense
        and memo.missing == missing and memo.observed == catalog.observedVersion then
        return memo.key
    end
    local liveFacts = {}
    for key, facts in pairs(catalog.observed) do liveFacts[key] = facts.nativeFacts or facts end
    for _, instance in ipairs(context.ownedCopies) do
        if instance.facts.native then liveFacts[instance.item_link] = instance.facts.nativeFacts or instance.facts end
    end
    local key = rating:SavedInputKey(context.class, context.spec, context.phase, context.level,
        context.phaseIndex, context.race, context.faction, missing or "", defense, rating:SavedGearKey(owned),
        context.activeBuild and context.activeBuild.ranks or false, liveFacts, purpose, build)
    context.savedComparisonScope = {key = key, defense = defense, missing = missing, observed = catalog.observedVersion,
        purpose = purpose, build = build}
    return key
end

local function comparisonIdentity(item, key)
    if not item.stats_unavailable and not item.unreadable_effects then
        return key .. (item.native and rating:SavedInputKey(item) or "")
    end
end

function rating:ReadSavedOpportunity(context, item, key, missing, shared, link)
    if shared then
        local cache, scope = shared.cache, shared.scope
        local entry = cache.comparisons[scope] and cache.comparisons[scope][key]
        if not entry then return end
        if entry.record.ringOrder ~= 1 and not self:LegacyRingSafe(context.owned, item, link) then
            return nil, "ringOrder"
        end
        local reason = usesOldEffects(cache, entry) and not previouslyCheckedEffects(cache, entry, context.owned)
            and encounterEffectReason()
        if reason then checkEffectEntry(cache, entry, reason); return nil, true end
        local record = storage.open(cache.root, entry.record, entry.key, self:GetWorkCheckpoint())
        if not record then return nil, true end
        local decode, valid = decodeRecord(record, context.owned, nil, shared)
        local result = decode and decode(entry.record.root, self:GetWorkCheckpoint())
        if type(result) == "table" and valid() then checkEffectEntry(cache, entry, nil, shared.effectWitness); return result end
        if cache.comparisons[scope] and cache.comparisons[scope][key] == entry then removeEntry(cache, entry) end
        return nil, true
    end
    if self.work and self.work.visibleBadge then return end
    local cache = savedCache()
    if not cache or not cache.legacyComparisons then return end
    local checkpoint = self:GetWorkCheckpoint()
    if checkpoint then checkpoint(.14) end
    local scope, identity = comparisonScope(context, missing), comparisonIdentity(item, key)
    local index = identity and scope and cache.comparisons[scope]
    local entry = index and index[identity]
    if not entry then return end
    if entry.record.ringOrder ~= 1 and not self:LegacyRingSafe(context.owned, item, link) then return end
    if usesOldEffects(cache, entry) and not previouslyCheckedEffects(cache, entry, context.owned) then
        local reason = encounterEffectReason() or (self:SavedEffectKey(item) or ownedEffectKey(context.owned, checkpoint)) and "gear effect"
        if reason then checkEffectEntry(cache, entry, reason); return end
    end
    local record = storage.open(cache.root, entry.record, entry.key, checkpoint)
    if not record then return nil, true end
    local decode, valid = decodeRecord(record, context.owned)
    local result = decode and decode(entry.record.root, checkpoint)
    if type(result) == "table" and valid() then checkEffectEntry(cache, entry); return result end
    removeEntry(cache, entry)
end

local function resolvedComparison(result, exact)
    if result.defenseUnconfirmed or result.pending and next(result.pending) or result.status == "loading"
        or not exact and (result.blocker or result.status == "unavailable") then return false end
    if result.placement and not resolvedComparison(result.placement, exact) then return false end
    if result.forecast and not resolvedComparison(result.forecast, exact) then return false end
    if result.equipSwap and not resolvedComparison(result.equipSwap, exact) then return false end
    if result.equippedComparison and not resolvedComparison(result.equippedComparison, exact) then return false end
    for _, build in ipairs(result.buildOutcomes or {}) do
        if build.result and not resolvedComparison(build.result, exact) or not build.result and not exact then return false end
    end
    for _, purpose in ipairs(result.purposes or {}) do
        if not resolvedComparison(purpose.result, exact) then return false end
    end
    return true
end

function rating:SaveOpportunity(context, item, key, result, missing)
    if self.work and self.work.visibleBadge then return end
    if not result or not resolvedComparison(result) then return end
    local checkpoint = self:GetWorkCheckpoint()
    if checkpoint then checkpoint(.14) end
    local scope, identity = comparisonScope(context, missing), comparisonIdentity(item, key)
    local cache = identity and scope and savedCache()
    local record = cache and encodeRecord(result, context.owned, identity, nil, checkpoint)
    if record then
        record.ringOrder = 1
        cache.legacyComparisons = true
        storeRecord(cache, "comparisons", identity, record, scope)
    end
end

local function comparisonInputs(self, context, inventory, copies, groups, checkpoint, rechecking)
    local defense = comparisonDefenseSignature(self, context)
    local encounter = addon:GetEncounterSignature()
    local byGroup = context.comparisonInputs
    if not byGroup or byGroup.context ~= context or byGroup.inventory ~= inventory
        or byGroup.defense ~= defense or byGroup.encounter ~= encounter or byGroup.rechecking ~= rechecking then
        byGroup = {context = context, inventory = inventory, defense = defense, encounter = encounter,
            rechecking = rechecking, values = {}}
        context.comparisonInputs = byGroup
    end
    local groupKey = groups and self:SavedInputKey(groups) or ""
    if byGroup.values[groupKey] then return byGroup.values[groupKey] end
    local build = context.activeBuild
    local equipment, storage, native, effects = {}, {}, {}, {}
    local previousNative = rechecking and {}
    local scenario = build and build.scenario or context.referenceScenario or {}
    local equivalentJustice = encounter == "///" and groups and not groups.Trinket
        and not (scenario.target_family or scenario.gear_effect_events or scenario.extra_attack_power)
    local function trackExactFacts(id, instance, worn)
        local facts = instance.facts
        if not facts or not facts.key or facts ~= inventory.catalog.items[facts.key] then
            native[id] = nativeValue(facts, instance.status)
            if previousNative then previousNative[id] = nativeValue(plan24Facts(facts), instance.status) end
        end
        local temporary = instance.entry and instance.entry.temporaryEnchant
        local effect = self:SavedEffectKey(facts, instance.item_link, temporary)
        effects[id] = effect
        if effect and not (worn and facts and ordinaryWornJustice(facts.id, effect)) then equivalentJustice = false end
    end
    for slot, instance in pairs(context.equipmentFacts) do
        if checkpoint then checkpoint() end
        local id = instance.facts and instance.facts.id or instance.entry.item_id
        equipment[slot] = self:GetOwnedCopyKey(id, instance.item_link) or id
        trackExactFacts(slot, instance, true)
    end
    if context.owned.rangedContainersUnavailable then equipment.rangedContainersUnavailable = true end
    local function useStored(entries)
        for id, instance in pairs(entries) do
            if checkpoint then checkpoint() end
            storage[id] = true
            trackExactFacts(id, instance)
        end
    end
    if groups then
        for group in pairs(groups) do
            local entries = copies.groups[group]
            if entries then useStored(entries) end
        end
    else useStored(copies.stored) end
    local inputs = {
        equipment = self:SavedInputKey(equipment, context.owned.equippedTwoHand),
        inventory = self:SavedInputKey(storage),
        native = self:SavedInputKey(native),
        talents = self:SavedInputKey(build and build.ranks, context.publishedBuild or build and build.publishedBuild),
        purpose = self:SavedInputKey(context.purpose and context.purpose.id, context.soloAtCap, context.weights),
        model = self:SavedInputKey(context.phaseIndex, context.race, context.faction, build ~= nil, context.missingBuild),
        defense = defense, encounter = encounter,
    }
    if next(effects) then inputs.effects = self:SavedInputKey(effects) end
    if checkpoint then checkpoint() end
    local memo = {inputs = inputs, equivalentJustice = equivalentJustice,
        previousNative = previousNative and self:SavedInputKey(previousNative)}
    -- A second consumer may already have published a scope and its
    -- completed comparisons while the first was yielding on native facts.
    local known = byGroup.values[groupKey]
    if known then return known end
    byGroup.values[groupKey] = memo
    return memo
end

local function finishComparisonWrite(writes, key, write, checkpoint)
    while coroutine.status(write.thread) ~= "dead" do
        local ok, failure = coroutine.resume(write.thread)
        if not ok then
            if writes[key] == write then writes[key] = nil end
            error(failure)
        end
        if checkpoint and coroutine.status(write.thread) ~= "dead" then checkpoint() end
    end
    if writes[key] == write then writes[key] = nil end
end

local function switchComparisonPhase(job, phase)
    if job and job.comparisonPhase ~= phase then
        local previous = job.comparisonPhase
        job.comparisonPhase = phase
        job.steps = job.steps + 1
        job.progress = (job.progress or 0) + 1
        -- End an extended slice before ordinary work can resume. Work
        -- advancing under the ordinary cap can keep its current slice.
        if job.extendedComparison or not previous and phase and rating.comparisonFrame
            and rating.comparisonFrame.eligible then coroutine.yield() end
    end
end

function rating:FlushCompletedComparisons()
    local writes = self.comparisonWrites
    if not writes then return end
    while next(writes) do
        local key, write = next(writes)
        finishComparisonWrite(writes, key, write)
    end
end

local function queueComparisonWrite(self, key, inventory, value, save, fresh)
    local writes = self.comparisonWrites or {}
    self.comparisonWrites = writes
    local write = {thread = coroutine.create(function() save(coroutine.yield) end),
        inventory = inventory, value = value, fresh = fresh}
    writes[key] = write
    if not self.comparisonWriter then
        local job = self:QueueWork(5, function(checkpoint)
            while next(writes) do
                local writer = self.work
                -- Hash iteration can leave the first hover behind every
                -- later bag comparison. Consume its next completed record
                -- in the usual background slice, without changing the cap.
                local pendingKey = writer.hoverKey
                writer.hoverKey = nil
                local pending = pendingKey and writes[pendingKey]
                if not pending then pendingKey, pending = next(writes) end
                switchComparisonPhase(writer, pending.fresh and "save" or nil)
                finishComparisonWrite(writes, pendingKey, pending, checkpoint)
            end
            switchComparisonPhase(self.work, nil)
        end, function() return self.comparisonWrites == writes end, nil, false, function()
            self.comparisonWriter = nil
        end)
        job.adviceBackground, job.stepReserveMs = true, .08
        if fresh then job.comparisonPhase = "save" end
        self.comparisonWriter = self:TagWork(job, "saved comparison", "score complete", "exact gear")
    end
    local writer = self.comparisonWriter
    if self.work and self.work.badgePhase == "hover" and not writes[writer.hoverKey] then
        writer.hoverKey = key
    end
    return write, writes
end

local comparisonFields = {"equipment", "inventory", "native", "effects", "talents", "purpose", "model", "defense", "encounter"}

-- Consumers advance the same comparison, even if the worker that first asked
-- for it closes. A reference is published only after the answer is complete.
function rating:CompareOnce(context, item, link, question, held, compare, groups, migrate)
    self:RecordSavedInput("comparisonItems", item.id, true)
    local physical = context.comparisonBase or context
    local owned, inventory = physical.owned, self.inventory
    if not (owned and self.snapshot == owned and inventory and physical.equipmentFacts == inventory.equipment)
        or context.guaranteedRewards or owned.equippedOnly or owned.inventoryIncomplete or owned.bagsIncomplete
        or next(owned.unreadableEquipmentSlots or {}) or not scopedInventoryReady(self, inventory, groups)
        or item.stats_unavailable then
        addon.UI:CountPerformance("comparisonDeferred")
        if compare then return compare() end
        return
    end
    local cache = savedCache()
    if not cache then
        if compare then return compare() end
        return
    end
    local checkpoint = self:GetWorkCheckpoint()
    local copies = comparisonCopies(inventory, checkpoint)
    local heldId = held and copies.ids[held]
    if held and not heldId then
        if compare then return compare() end
        return
    end
    local rechecking = cache.effectStats ~= nil
    local stamp = comparisonInputs(self, context, inventory, copies, groups, checkpoint, rechecking)
    local inputs = stamp.inputs
    local profile = self:SavedInputKey(context.class, context.spec, context.phase, context.level)
    local scope = stamp.scope
    if not scope or stamp.cache ~= cache then
        scope = "result/3/" .. sharedValue(cache, "inputs", inputs, checkpoint)
        if stamp.scope ~= scope or stamp.cache ~= cache then
            stamp.scope, stamp.cache, stamp.completed = scope, cache, {}
        end
    end
    local exact = self:GetOwnedCopyKey(item.id, link) or item.key
    local family = self:SavedInputKey(profile, item.id, question, context.purpose and context.purpose.id, context.publishedBuild)
    local published = item.key and inventory.catalog.items[item.key]
    local native = item ~= published and nativeValue(item)
    local itemEffect = self:SavedEffectKey(item, link)
    local key = self:SavedInputKey(profile, exact, question, heldId, native, itemEffect)
    local memo = stamp.completed
    local prior = memo[key]
    if prior ~= nil then return prior or nil end

    cache.requests = cache.requests or {}
    local recordKey = tostring(cache.root) .. "/" .. scope .. "/" .. key
    local writes = self.comparisonWrites
    local pending = writes and writes[recordKey]
    if pending then
        if pending.inventory == inventory then return pending.value or nil end
        finishComparisonWrite(writes, recordKey, pending, checkpoint)
    end
    local owner, ownerDefense = self.sharedComparisonThread, self.sharedComparisonDefense
    local job = self.work
    if not (debugprofilestop and checkpoint and job and coroutine.running() == job.thread) then job = nil end
    local request = cache.requests[recordKey]
    local state = {cache = cache, context = context, scope = scope, inventory = inventory}
    local function restore()
        local saved, damage = self:ReadSavedOpportunity(context, item, key, nil, state, link)
        if not saved then return nil, damage end
        addon.UI:CountPerformance("comparisonRestored")
        if saved.comparisonEmpty then return false end
        return saved
    end
    -- A missing callback requests only a previously validated result.
    -- A cache miss must not reserve a job or persist an empty comparison.
    if not compare then return (restore()) end
    local function getResult()
        local saved, damage = restore()
        if saved ~= nil then return saved end
        local previous = cache.root.comparisonHistory
        if type(previous) ~= "table" then previous = {}; cache.root.comparisonHistory = previous end
        local witness = previous[family]
        if rechecking and damage ~= "ringOrder" then
            local oldNative = native and nativeValue(plan24Facts(item))
            local oldKey = self:SavedInputKey(profile, exact, question, heldId, oldNative)
            if stamp.priorEffects == nil then
                local oldInputs = {}
                for field, value in pairs(inputs) do if field ~= "effects" then oldInputs[field] = value end end
                oldInputs.native = stamp.previousNative
                local oldId = sharedValue(cache, "inputs", oldInputs, checkpoint, true)
                stamp.priorEffects = oldId and ("result/3/" .. oldId) or false
            end
            local entries = stamp.priorEffects and cache.comparisons[stamp.priorEffects]
            local oldEntry = entries and entries[oldKey]
            if oldEntry and usesOldEffects(cache, oldEntry) then
                if not itemEffect and stamp.equivalentJustice and self:GetComparisonGroup(item) ~= "Trinket" then
                    local prior = {cache = cache, context = context, scope = stamp.priorEffects, inventory = inventory,
                        effectWitness = "ordinary worn Hand of Justice"}
                    local equivalent = self:ReadSavedOpportunity(context, item, oldKey, nil, prior, link)
                    if equivalent then
                        removeEntry(cache, oldEntry, true)
                        storeRecord(cache, "comparisons", key, oldEntry.record, scope, true)
                        previous[family] = {tonumber(scope:match("%d+$")), exact}
                        addon.UI:CountPerformance("comparisonRestored")
                        if equivalent.comparisonEmpty then return false end
                        return equivalent
                    end
                else
                    checkEffectEntry(cache, oldEntry, itemEffect and "candidate effect" or "loadout effect", nil, scope, key)
                end
            elseif type(witness) == "table" and witness[2] == exact then
                -- A new native observation can change the old scope even
                -- after projecting out reviewed rules. Use an exact candidate
                -- and otherwise identical scope to attribute the rebuild.
                local old = readInputs(cache, witness[1])
                if type(old) == "table" and old.effects == nil and old.native ~= stamp.previousNative then
                    local matched = true
                    for _, field in ipairs(comparisonFields) do
                        if field ~= "native" and field ~= "effects" and old[field] ~= inputs[field] then
                            matched = false
                            break
                        end
                    end
                    local prior = matched and cache.comparisons["result/3/" .. witness[1]]
                    local changed = prior and prior[oldKey]
                    if changed then checkEffectEntry(cache, changed, "native item facts", nil, scope, key) end
                end
            end
        end
        local reason = damage == "ringOrder" and damage or damage and "damaged" or "new"
        if not damage and type(witness) == "table" then
            if stamp.witness ~= witness[1] then
                stamp.witness, stamp.previous = witness[1], readInputs(cache, witness[1])
            end
            local old = stamp.previous
            if type(old) == "table" then
                for _, field in ipairs(comparisonFields) do
                    if old[field] ~= inputs[field] then reason = field; break end
                end
                if reason == "new" then reason = witness[2] ~= exact and "variant" or "itemFacts" end
            end
        end
        local result = damage ~= "ringOrder" and migrate and migrate()
        local fresh = not result
        if result then addon.UI:CountPerformance("comparisonMigrated")
        else
            addon.UI:CountPerformance("comparisonMiss_" .. reason)
            if self.onComparisonMiss then self.onComparisonMiss(recordKey, reason) end
            -- An unreadable live Defense total can leave this answer provisional.
            -- Only a verified result qualifies for additional persistence time.
            if job and inputs.defense ~= "unavailable" then
                request.phase = "score"
                coroutine.yield()
            end
            result = compare()
        end
        if not result or resolvedComparison(result, true) then
            local function save(step)
                if addon:GetCharacterDB().guideComparisons ~= cache.root then return end
                local record = encodeRecord(result or {comparisonEmpty = true}, owned, key, nil, step, false, true, state)
                if record and addon:GetCharacterDB().guideComparisons == cache.root then
                    record.ringOrder = 1
                    storeRecord(cache, "comparisons", key, record, scope)
                    previous[family] = {tonumber(scope:match("%d+$")), exact}
                    addon.UI:CountPerformance("comparisonSaved")
                end
            end
            -- Publish the completed answer before encoding so a logout or a
            -- replacement consumer can finish the same write.
            local write, queued = queueComparisonWrite(self, recordKey, inventory, result, save, fresh and debugprofilestop ~= nil)
            if not (self.work and (self.work.visibleBadge or self.work.badgePhase == "hover")) then
                if job and fresh then
                    request.phase = "save"
                    coroutine.yield()
                end
                finishComparisonWrite(queued, recordKey, write, self:GetWorkCheckpoint())
            end
        end
        return result or false
    end
    if not request then
        local defense
        if context.activeBuild and context.purpose and context.purpose.defense_reference then
            -- A shared comparison can resume after a new skill event. Score
            -- against the read used to build its exact persistent scope.
            local skill, modifier = inputs.defense:match("^([^/]+)/([^/]+)$")
            defense = {signature = inputs.defense, skill = tonumber(skill), modifier = tonumber(modifier),
                unavailable = inputs.defense == "unavailable"}
        end
        request = {thread = coroutine.create(getResult), inventory = inventory, defense = defense}
        cache.requests[recordKey] = request
    end
    while not request.finished do
        switchComparisonPhase(job, request.phase)
        if request.finished then break end
        self.sharedComparisonThread, self.sharedComparisonDefense = request.thread, request.defense or ownerDefense
        local ok, result = coroutine.resume(request.thread)
        self.sharedComparisonThread, self.sharedComparisonDefense = owner, ownerDefense
        if not ok or coroutine.status(request.thread) == "dead" then
            request.finished, request.failed, request.result = true, not ok, result
            cache.requests[recordKey] = nil
        elseif checkpoint and (not job or request.phase == job.comparisonPhase) then checkpoint(result) end
    end
    switchComparisonPhase(job, nil)
    if request.failed then error(request.result) end
    local result = request.result
    if request.inventory ~= inventory then
        writes = self.comparisonWrites
        pending = writes and writes[recordKey]
        if pending then finishComparisonWrite(writes, recordKey, pending, checkpoint) end
        result = restore()
        if result == nil then
            addon.UI:CountPerformance("comparisonDeferredRebind")
            return compare()
        end
    end
    memo[key] = result
    return result or nil
end
