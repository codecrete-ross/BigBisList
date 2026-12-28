-- Pre-Raid guide projection. Permanent effects are keyed by physical slot;
-- supplies are counted by item, then satisfied by interchangeable group.
local addon, catalog = BigBiSList, BigBiSListData.foreverEnhancements
local UI, rating, scorer = addon.UI, addon.ForeverGearRating, addon.ForeverScoring
local readable = addon.IsReadableValue
local categories = {flask="Flasks and elixirs", elixir="Flasks and elixirs", food="Food and drinks",
    drink="Food and drinks", potion="Potions", weapon="Temporary weapon buffs", scroll="Scrolls",
    class="Class supplies", ammo="Ammunition", utility="Situational utility"}
local locations = {HEAD=1, NECK=2, SHOULDER=3, CHEST=5, LEGS=7, FEET=8, WRIST=9, HAND=10,
    WEAPON=13, SHIELD=14, RANGED=15, CLOAK=16, ["2HWEAPON"]=17, ROBE=20, WEAPONMAINHAND=21,
    WEAPONOFFHAND=22, HOLDABLE=23, THROWN=25, RANGEDRIGHT=26}
local labels = UI.enhancementLabels
local function plain(v) return (tostring(v or ""):gsub("_"," ")) end
local function add(t,v)
    if v and v ~= "" and (type(v) == "string" or type(v) == "number") then t[#t+1] = tostring(v) end
end
local function duration(seconds)
    if not seconds or seconds <= 0 then return "" end
    return seconds >= 60 and math.ceil(seconds/60).." min" or math.ceil(seconds).." sec"
end
local function permanentReview()
    if not GetBuildInfo then return end
    local _, client = GetBuildInfo()
    local _, review = scorer:PermanentEnchantCatalog(client)
    return review
end
local function effect(def)
    if def.effect then
        local review = permanentReview()
        local text = review and review.labels[tostring(def.applied)] or def.effect.name_template or ""
        return (text:gsub("%$k(%d)", function(i)
            local part = def.effect.effects[tonumber(i)]
            return part and tostring(part[3]) or "?"
        end))
    end
    local result = {}
    for _, aura in ipairs(def.auras) do
        for _, stat in ipairs(aura.stats or {}) do
            add(result, tostring(stat.amount).." "..plain(stat.stat))
        end
        add(result, duration(aura.seconds))
    end
    for _, direct in ipairs(def.effects) do
        local kind = ({[10]="healing",[30]="resource restored",[2]="damage"})[direct.effect]
        if kind and direct.amount then add(result, "~"..direct.amount.." "..kind) end
    end
    for _, weapon in ipairs(def.weapon_effects) do
        for _, stat in ipairs(weapon.benefits or {}) do
            add(result, tostring(stat.amount).." "..plain(stat.stat))
        end
        if not next(weapon.benefits or {}) then add(result, weapon.label) end
        add(result, duration(weapon.seconds))
    end
    return table.concat(result, " · ")
end

local function sourceLines(def, details)
    local lines, seen = {}, {}
    local function route(source, prefix)
        local label = ({auction_house="Auction House", enchanter="Hire an enchanter",
            enhancement_item="Apply item", recipe="Recipe", craft="Craft"})[source.type] or plain(source.type)
        label = prefix .. (source.name or source.profession or label)
        local id = source.item_id or source.npc_id or source.entity_id
        if id and details then label = label .. " (#"..id..")" end
        if not seen[label] then add(lines,label); seen[label]=true end
        if details then
            for _, step in ipairs(source.routes or {}) do route(step, "  • ") end
            for _, req in ipairs(source.requirements or {}) do add(lines, plain(req)) end
        end
    end
    for _, source in ipairs(def.sources or {}) do route(source, "") end
    return #lines > 0 and table.concat(lines, details and "\n" or " · ") or "Unconfirmed"
end

function UI:EnhancementDetails(row)
    local def, option = row.definition, row.option
    local lines = {row.positionText, row.statusText, row.applicationText, row.benefit}
    add(lines,row.nextStep)
    if row.delta then add(lines, ("Personal change %+.2f"):format(row.delta)) end
    add(lines, option.label); add(lines, option.section); add(lines, def.condition)
    if def.notes then
        add(lines,def.notes.reason)
        if def.notes.does_not_stack_with_talents then
            add(lines,"Does not stack with talent spells "..table.concat(def.notes.does_not_stack_with_talents,", "))
        end
    end
    for _, value in ipairs(option.qualifiers or {}) do add(lines, plain(value)) end
    if def.exclusive then add(lines, "Replaces other "..plain(def.exclusive).." effects") end
    if def.weapon_rules and def.weapon_rules.hands then
        add(lines, "Apply to "..plain(table.concat(def.weapon_rules.hands," or ")))
    end
    for _, bonus in ipairs(def.bonuses or {}) do add(lines, "Highest "..plain(bonus).." bonus applies") end
    if def.requirements and def.requirements.skill then
        add(lines, "Skill #"..def.requirements.skill.." · "..(def.requirements.skill_rank or 0))
    end
    if def.category == "potion" then add(lines, "Shared potion cooldown") end
    if def.requirements and def.requirements.min_level then add(lines, "Level "..def.requirements.min_level) end
    for _, req in ipairs(def.requirements or {}) do add(lines, (req.profession or "Skill").." "..(req.rank or "")) end
    add(lines,sourceLines(def,true))
    for _, recipe in ipairs(def.recipes or {def}) do
        for _, formula in ipairs(recipe.formula_items or {}) do add(lines,"Formula #"..formula) end
        for _, record in ipairs(recipe.reagents or {}) do
            for _, pair in ipairs(record.reagents) do
                add(lines, pair[2].." × "..(catalog.materials[tostring(pair[1])] or ("Item "..pair[1])))
            end
        end
    end
    if row.inventoryOnly then
        add(lines,"Inventory only · No leveling recommendation")
    elseif self:IsRaidTier() then add(lines,"Pre-Raid guide reference") end
    local guide = catalog.guides[option.guide]
    if guide then add(lines, guide.publisher.." · "..(guide.author or "").." · "..(guide.revision or "")) end
    return lines
end

local function inventory(owned, bank)
    local bags, stored = {}, {}
    local function record(t,id,count)
        if not id then return end
        if not count or t[id] == false then t[id] = false else t[id] = (t[id] or 0) + count end
    end
    for _, slots in pairs(owned.carriedSlots or {}) do
        for _, entry in pairs(slots) do record(bags, entry.item_id, entry.quantity) end
    end
    local verified = bank and bank.scanned and bank.quantities and bank.links
    if verified then
        for i, link in ipairs(bank.links) do record(stored, tonumber(link:match("item:(%d+)")), bank.quantities[i]) end
    end
    return function(id)
        local carried, saved = bags[id], stored[id]
        if carried == nil and owned.carriedSlots and not owned.bagsIncomplete then carried = 0 end
        if saved == nil and verified then saved = 0 end
        return carried or nil, saved or nil
    end
end

local function auraState(spell, now)
    local read = C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID
    if not read then return end
    local ok, aura = pcall(read, spell)
    if not ok or not readable(aura) then return end
    if aura == nil then return false end
    if type(aura) ~= "table" or not readable(aura.spellId) or aura.spellId ~= spell
        or not readable(aura.expirationTime) or type(aura.expirationTime) ~= "number" then return end
    if aura.expirationTime == 0 then return true end
    return aura.expirationTime > now, aura.expirationTime - now
end

-- The general gear comparison reads Temporary only. The preparation view
-- also needs Imbue, which has an independent per-hand replacement channel.
local function weaponChannels(owned)
    local slots, kinds = Enum and Enum.WeaponSlot, Enum and Enum.ItemEnchantType
    local reader = C_Item and C_Item.GetWeaponEnchantInfo
    local result = {}
    if not slots or not kinds or not reader then return result end
    for _, key in ipairs({"MainHand","OffHand"}) do
        if owned.equippedSlots[key] and slots[key] then
            local ok, rows = pcall(reader, slots[key])
            if ok and readable(rows) and type(rows) == "table" then
                local channels = {temporary=kinds.Temporary and false, imbue=kinds.Imbue and false}
                for _, row in pairs(rows) do
                    if not readable(row) or type(row) ~= "table" or not readable(row.enchantType) then
                        channels = nil
                        break
                    end
                    local kind = row.enchantType == kinds.Temporary and "temporary"
                        or row.enchantType == kinds.Imbue and "imbue"
                    if kind then
                        if not readable(row.hasEnchant) or type(row.hasEnchant) ~= "boolean"
                            or channels[kind] ~= false then channels[kind] = nil
                        elseif row.hasEnchant then
                            if readable(row.enchantID) and type(row.enchantID) == "number"
                                and readable(row.timeLeft) and type(row.timeLeft) == "number" then
                                if row.timeLeft > 0 then channels[kind] = {id=row.enchantID,remaining=row.timeLeft/1000} end
                            else channels[kind] = nil end
                        end
                    end
                end
                result[key] = channels
            end
        end
    end
    return result
end

local function activeEffect(def, weapons, now)
    local unknown, checked = false, false
    for _, aura in ipairs(def.auras) do
        local active, seconds = auraState(aura.spell, now)
        if active then return true, seconds end
        checked, unknown = true, unknown or active == nil
    end
    for _, effectRow in ipairs(def.weapon_effects) do
        local hands = def.weapon_rules.hands or {"main_hand","off_hand"}
        for _, side in ipairs(hands) do
            local key = side == "main_hand" and "MainHand" or "OffHand"
            local enchant = weapons[key] and weapons[key][effectRow.kind]
            if enchant and enchant.id == effectRow.applied then return true, enchant.remaining, key end
            if weapons[key] then
                checked = true
                if enchant == nil then unknown = true end
            end
        end
    end
    if checked and not unknown then return false end
end

local function maskAllows(mask, value)
    return mask == 0 or value and math.floor(mask / 2^value) % 2 == 1
end
local function equipped(worn)
    if not worn or not worn.item_link then return end
    local id, applied = worn.item_link:match("item:(%d+):(%d*):")
    if tonumber(id) ~= worn.item_id then return end
    local read = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
    if not read then return end
    local ok, item, _, _, loc, _, class, subclass = pcall(read, worn.item_id)
    if not ok or not readable(item) or item ~= worn.item_id or not readable(loc) or type(loc) ~= "string"
        or not readable(class) or not readable(subclass) or type(class) ~= "number" or type(subclass) ~= "number" then return end
    return {applied=tonumber(applied) or 0, class=class, subclass=subclass, location=locations[loc:sub(9)]}
end
local function eligible(def, item)
    if not item or not item.location then return false end
    if #def.equipment == 0 then return true end
    for _, rule in ipairs(def.equipment) do
        if (rule.class == -1 or rule.class == item.class) and maskAllows(rule.subclasses,item.subclass)
            and maskAllows(rule.inventory_types,item.location) then return true end
    end
    return false
end

local function rowFor(option, def, title)
    return {enhancementPlan=true, planner_reference_only=true, option=option, definition=def,
        name=def.name, slot=title, source_summary=sourceLines(def), benefit=effect(def), flags={}}
end
local function scope(option, purpose, build)
    local selected = option.purpose == "all" or option.purpose == purpose
        or option.purpose == "offense" and (purpose == "damage" or purpose == "threat")
    return selected and (not option.build or option.build == build)
end
local function enchantRows(profile, owned, purpose, build, sections, checkpoint)
    for _, slot in ipairs(addon:GetEquipmentSlotDefinitions()) do
        local key, rows, seen = slot.key, {}, {}
        local worn = owned.equippedSlots[key]
        local item = equipped(worn)
        local applied = item and item.applied
        local accepted, current
        for _, option in ipairs(profile.enchants) do
            local def = catalog.enchants[tostring(option.id)]
            local match = option.slot == slot.label or option.slot == "Ranged" and key == "Ranged"
                or option.slot == "Two Hand" and key == "MainHand"
                or option.slot == "Main Hand" and key == "OffHand" and item and item.class == 2 and eligible(def,item)
            local identity = table.concat({option.id,option.purpose,option.build or "",option.slot},"/")
            if match and not seen[identity] then
                seen[identity] = true
                local row = rowFor(option,def,slot.label)
                row.copyIdentity = identity
                row.spell_id, row.entity_type, row.slotKey = option.id, "spell", key
                row.worn, row.position = worn, slot.inventorySlotId
                row.positionText = slot.label.."\n"..(worn and (worn.item_link and worn.item_link:match("%[(.-)%]") or "#"..worn.item_id) or "—")
                row.eligible = eligible(def,item) and (option.slot ~= "Two Hand" or item.location == 17)
                row.preferred = scope(option,purpose,build)
                row.applied = applied
                row.benefit = table.concat({plain(option.rank), option.build or plain(option.purpose), row.benefit}, " · ")
                if row.eligible and applied == def.applied then
                    current = def.name.." · "..effect(def)
                    accepted = row.preferred and option.rank == "recommended" and "Recommended" or accepted or "Alternative"
                end
                rows[#rows+1] = row
            end
        end
        if #rows > 0 then
            if not current and applied and applied ~= 0 then
                for _, spell in ipairs(catalog.indexes.applied[tostring(applied)] or {}) do
                    local def = catalog.enchants[tostring(spell)]
                    if eligible(def,item) then current = def.name.." · "..effect(def); break end
                end
            end
            local function priority(row)
                return (row.preferred and 0 or 4) + ({recommended=1,alternative=2,budget=3})[row.option.rank]
            end
            table.sort(rows,function(a,b)
                if priority(a) == priority(b) then return a.spell_id < b.spell_id end
                return priority(a) < priority(b)
            end)
            for _, row in ipairs(rows) do
                row.applicationText = current or (applied == 0 and "None" or "Unconfirmed")
                row.statusText = row.eligible and (accepted or applied == 0 and "Missing") or "Unconfirmed"
                if not worn and not (owned.unreadableEquipmentSlots or {})[key] and not owned.inventoryIncomplete then
                    row.applicationText, row.statusText = "Empty slot", "Equip an item"
                elseif item and item.location and not row.eligible then
                    row.statusText = "Does not fit"
                end
                row.flags.missingEnchant = row.statusText == "Missing"
                row.flags.alternative = accepted == "Alternative" and row.eligible
                row.flags.unknown = row.statusText == "Unconfirmed"
                if row.flags.unknown then
                    row.nextStep = not item and "Check worn item" or "Check enchant"
                end
            end
            sections[#sections+1] = {title=slot.label,rows=rows,permanent=true}
        end
        checkpoint()
    end
end

local function supplyRows(profile, owned, sections, checkpoint)
    local count = inventory(owned, addon:GetCharacterDB().bankCache)
    local byTitle, groups, soonest = {}, {}, nil
    local weapons = weaponChannels(owned)
    local now = GetTime()
    for _, option in ipairs(profile.consumables) do
        local def = catalog.consumables[tostring(option.id)]
        local title = categories[def.category]
        local section = byTitle[title]
        if not section then
            section = {title=title, rows={}}
            sections[#sections+1], byTitle[title] = section, section
        end
        local row = rowFor(option,def,title)
        section.rows[#section.rows+1] = row
        row.item_id, row.copyIdentity = option.id, option.group
        local bag, bank = count(option.id)
        local active, seconds, hand = activeEffect(def, weapons, now)
        if active and seconds then soonest = math.min(soonest or seconds,seconds) end
        row.bagCount, row.bankCount, row.active = bag, bank, active
        local groupName = option.group:match("^item:") and def.category or option.group:match("([^:]+)$")
        row.positionText = plain(def.use).."\n"..plain(groupName)
        row.applicationText = "Bags "..(bag or "?").." · Bank "..(bank or "?")
        if active then row.applicationText = row.applicationText.."\n"..(hand or "").." "..duration(seconds) end
        local flags = row.flags
        flags.bag, flags.bank = bag and bag > 0, bank and bank > 0
        flags.active, flags.inactive = active, active == false
        local group = groups[option.group] or {rows={}}
        groups[option.group] = group
        group.rows[#group.rows+1] = row
        group.stocked = group.stocked or flags.bag or flags.bank or active
        -- A known empty bag is independent of storage and active effects.
        -- One unknown alternative can hold the entire interchangeable group.
        group.bagsUnknown = group.bagsUnknown or bag == nil
        group.bankUnknown = group.bankUnknown or bank == nil
        group.effectUnknown = group.effectUnknown or (#def.auras > 0 or #def.weapon_effects > 0) and active == nil
        group.incomplete = group.bagsUnknown or group.bankUnknown or group.effectUnknown
        row.statusText = active and "Active" or flags.bag and "In bags" or flags.bank and "In bank" or nil
        if row.benefit == "" then row.benefit = option.label ~= "" and option.label or plain(def.use) end
        checkpoint()
    end
    for _, group in pairs(groups) do
        for _, row in ipairs(group.rows) do
            row.flags.missingSupply = not group.stocked and not group.incomplete
            row.flags.alternative = #group.rows > 1 and (row.flags.bag or row.flags.bank or row.active)
            row.statusText = row.statusText or (group.stocked and "Alternative available"
                or group.incomplete and "Unconfirmed" or "Missing")
            row.flags.unknown = row.statusText == "Unconfirmed"
            if row.flags.unknown then
                row.nextStep = group.bagsUnknown and "Check bags" or group.bankUnknown and "Check bank" or "Check active effect"
            elseif row.flags.missingSupply then
                row.nextStep = "Missing · Refill"
            end
        end
    end
    return soonest
end

-- Inspect actual worn and stored copies without using any guide pick,
-- role, build, target quantity or rank as a leveling recommendation.
local function inventorySections(owned, sections, checkpoint)
    local review = permanentReview()
    for _, slot in ipairs(addon:GetEquipmentSlotDefinitions()) do
        local worn = owned.equippedSlots[slot.key]
        if worn then
            local item = equipped(worn)
            local id = item and item.applied
            local title = slot.label
            local name = worn.item_link and worn.item_link:match("%[(.-)%]") or "#"..worn.item_id
            local current = id and id > 0 and review and review.labels[tostring(id)]
            local known
            for _, key in ipairs(id and catalog.indexes.applied[tostring(id)] or {}) do
                local def = catalog.enchants[tostring(key)]
                if eligible(def,item) then known = def; break end
            end
            local label = known and known.name or current or (id == 0 and "No enchant" or id and ("Enchant #"..id) or "Unknown")
            local row = {enhancementPlan=true, inventoryOnly=true, planner_reference_only=true, name=name,
                position=slot.inventorySlotId, slotKey=slot.key, slot=title, worn=worn, applied=id, item_id=worn.item_id,
                copyIdentity="worn/"..slot.key, item_link=worn.item_link, option={}, definition=known or {},
                benefit=known and effect(known) or "Worn gear · No leveling recommendation",
                positionText=title, applicationText=label, statusText=id and (id==0 and "None applied" or "Applied") or "Unconfirmed",
                source_summary=known and sourceLines(known) or "No verified source", flags={unknown=not id}}
            sections[#sections+1] = {title=title, rows={row}, permanent=true}
        end
        checkpoint()
    end
    local count = inventory(owned, addon:GetCharacterDB().bankCache)
    local options = {}
    for key, def in pairs(catalog.consumables) do
        local id = tonumber(key)
        local bag, bank = count(id)
        if (bag and bag>0) or (bank and bank>0) then
            options[#options+1] = {id=id,group="item:"..key,label=def.name}
        end
        checkpoint()
    end
    table.sort(options,function(a,b) return a.id<b.id end)
    local delay = supplyRows({consumables=options},owned,sections,checkpoint)
    for _, section in ipairs(sections) do
        if not section.permanent then
            for _, row in ipairs(section.rows) do
                row.inventoryOnly = true
                local minimum = row.definition.requirements and row.definition.requirements.min_level
                if minimum and minimum > addon:GetSelectedLevelingLevel() then row.statusText = "Requires level "..minimum end
            end
        end
    end
    return delay
end

local function visible()
    return UI.frame and UI.frame:IsShown() and UI:GetSelection().tab == "Enhance" and not UI.settingsSelection
end
function UI:EnhancementEffectChanged()
    if not visible() then return end
    local previous = self.refreshJob
    self:ScheduleRefresh(nil,"enhancement effects")
    -- An aura event can precede a bank notification in the same frame.
    -- Let the foreground inventory scan publish first. Never demote an
    -- existing refresh requested by another control.
    local job = self.refreshJob
    if self.personalBankOpen and job and job ~= previous and job.priority == 0 then
        job.priority = 1
    end
end
function UI:ScheduleEnhancementExpiry(seconds)
    local previous = self.enhancementExpiry
    if previous and previous.handle and previous.handle.Cancel then previous.handle:Cancel() end
    self.enhancementExpiry = nil
    if not seconds or not C_Timer or not visible() then return end
    local token = {}
    self.enhancementExpiry = token
    local function expire()
        if self.enhancementExpiry == token then
            self.enhancementExpiry = nil
            self:EnhancementEffectChanged()
        end
    end
    if C_Timer.NewTimer then token.handle = C_Timer.NewTimer(seconds+.05,expire)
    elseif C_Timer.After then C_Timer.After(seconds+.05,expire) end
end

-- Recreate the incoming copy from the base item. Changing only field two
-- preserves suffixes, gems and the exact variant. Keep the independent oil.
function scorer:EvaluatePermanentEnchant(state, worn, position, applied)
    local review = permanentReview()
    if review and review.unpriced[tostring(applied)] then return end
    local prior = state.gear[position]
    if not prior or prior.link ~= worn.item_link or prior.id ~= worn.item_id then return end
    local link, changed = worn.item_link:gsub("(item:%d+:)%d*:", "%1"..applied..":", 1)
    if changed ~= 1 then return end
    local facts = rating:GetExactBaseFacts(worn.item_id, worn.item_link)
    if not facts then return end
    return self:PermanentEnchantDelta(state, position, facts, link)
end

local function comparisonKey(selection, owned, purpose)
    local equipment = {}
    for slot, item in pairs(owned.equippedSlots) do
        equipment[slot] = {item.item_link, item.guid, item.temporaryEnchant and item.temporaryEnchant.key}
    end
    local _, version = GetBuildInfo()
    local review = permanentReview()
    return rating:SavedInputKey("enhance-v1",version,review and review.push or catalog.source_hotfix,selection.class,selection.spec,
        purpose,equipment,scorer:GetPlayerTalentSignature(),addon:GetEncounterSignature(),
        addon:GetPlayerRaceName(),UI:GetDefenseSignature(),owned.rangedContainerSignature)
end

local function personalize(sections, results)
    for _, section in ipairs(sections) do
        if section.permanent then
            local best, published, uncertain
            for _, row in ipairs(section.rows) do
                if row.eligible then
                    local delta = results[row.position.."/"..row.definition.applied]
                    if type(delta) == "number" then
                        row.delta = delta
                        if not best or delta > best.delta then best = row end
                        if row.preferred and row.option.rank == "recommended" then
                            published = math.max(published or delta,delta)
                        end
                    else uncertain = true end
                end
            end
            if best and not uncertain and best.delta > .00001 then
                if published and best.delta > published + .00001 then
                    best.personal = true
                    best.benefit = "Personal pick · "..best.benefit
                end
                if best.applied ~= 0 then
                    best.statusText, best.flags.upgrade = "Improvement available", true
                    best.flags.unknown = false
                end
            end
        end
    end
end

function UI:PrepareEnchantScores(sections, owned, selection, purpose, build)
    if not visible() or not GetBuildInfo or next(owned.unreadableEquipmentSlots or {})
        or selection.class ~= addon:DetectPlayerClass() or selection.spec ~= addon:DetectPlayerSpec(selection.class)
        or (selection.phase ~= "PR" and selection.phase ~= "raid-1") or not UnitLevel then return end
    local ok, level = pcall(UnitLevel,"player")
    if not ok or not readable(level) or level ~= 60 then return end
    local _, client = GetBuildInfo()
    if not scorer:PermanentEnchantCatalog(client) then return end
    local candidates = {}
    for _, section in ipairs(sections) do
        if section.permanent then
            for _, row in ipairs(section.rows) do
                if row.eligible then candidates[#candidates+1] = row end
            end
        end
    end
    if #candidates == 0 then return end
    local key = comparisonKey(selection,owned,purpose)
    self.enhancementKey = key
    local record = rating:EnhancementRecords()
    local saved = record and record[key]
    local results = saved or {}
    if self.enhancementSession and self.enhancementSession.key == key then results = self.enhancementSession.values end
    personalize(sections, results)
    if self.enhancementJob and self.enhancementJob.key == key and self.enhancementJob.owned == owned
        and not self.enhancementJob.finished then return end
    local pending = {}
    for _, row in ipairs(candidates) do
        local id = row.position.."/"..row.definition.applied
        if results[id] == nil then pending[id] = row end
    end
    if not next(pending) then return end
    local function current() return visible() and UI.enhancementKey == key and UI.currentOwned == owned end
    local job = rating:QueueWork(1,function(step)
        local context = rating:GetContext(selection.class,selection.spec,"PR",60,owned)
        local derived = context and rating:ForPurpose(context,purpose,true)
        local state = derived and derived.activeBuild
        if not state or state.containersUnavailable then return end
        for _, entry in pairs(owned.equippedSlots) do
            if entry.slotId and entry.slotId <= 18 and entry.slotId ~= 4 then
                local item = state.gear[entry.slotId]
                if not item or item.link ~= entry.item_link then return end
            end
        end
        local values = {}
        for id, delta in pairs(results) do values[id] = delta end
        for id, row in pairs(pending) do
            step(.25)
            local value = scorer:EvaluatePermanentEnchant(state,row.worn,row.position,row.definition.applied)
            values[id] = value or false
            if value and record and current() then
                record[key] = record[key] or {}
                record[key][id] = value
            end
        end
        return values
    end,current,function(values)
        if values and current() then
            UI.enhancementSession = {key=key,values=values}
            UI:ScheduleRefresh(nil,"enchant comparisons")
        end
    end)
    job.key, job.owned, self.enhancementJob = key, owned, job
    rating:TagWork(job,"enchant comparisons","Enhancements",key)
end

local summaryKeys = {"missingEnchant","upgrade","missingSupply"}
local buildOptions = {["Paladin/Retribution"]={"all","deep-ret","spell-shock"}, ["Druid/Feral dps"]={"all","hybrid"}}
local function currentBuild(selection, state)
    local options = buildOptions[selection.class.."/"..selection.spec]
    for _, key in ipairs(options or {}) do
        if state.build == key then return key, options end
    end
    state.build = "all"
    return "all", options
end

function UI:EnhancementControls(optional)
    self.supplyButtons = self.supplyButtons or {}
    local state = self:GetViewState("Enhance")
    if self:IsLevelingMode() then return end
    for _, key in ipairs(summaryKeys) do
        local id = key
        local button = self.supplyButtons[id]
        if not button then
            button = addon.Widgets:CreateTextButton(self.listToolbar,labels[id],id == "upgrade" and 121 or 147,28,function()
                local view = UI:GetViewState("Enhance")
                local value = UI.supplyButtons[id].status or id
                local active = UI.supplyButtons[id].selected
                if view.type ~= "all" or value=="unknown" then view.type = id=="missingSupply" and "consumable" or "enchant" end
                UI:SetViewStateValue("Enhance","appliedState",active and "all" or value)
            end)
            self.supplyButtons[id] = button
        end
        button:SetSelected(state.appliedState == id)
        button:Show()
        optional[#optional+1] = button
    end
    local s = self:GetSelection()
    local _, options = currentBuild(s, state)
    if options then
        local button = self.supplyButtons.build
        if not button then
            button = addon.Widgets:CreateTextButton(self.listToolbar,"All builds",105,28,function()
                local list = UI.supplyButtons.build.options
                local current = UI:GetViewState("Enhance").build or "all"
                local nextBuild = "all"
                for i, id in ipairs(list) do if current == id then nextBuild = list[i+1] or "all" end end
                UI:SetViewStateValue("Enhance","build",nextBuild)
            end)
            self.supplyButtons.build = button
        end
        button.options = options
        button.label:SetText(state.build and state.build ~= "all" and state.build or "All builds")
        button:Show()
        optional[#optional+1] = button
    end
end

function UI:RenderForeverEnhancements()
    local s, state, owned = self:GetSelection(), self:GetViewState("Enhance"), self:GetOwnedSnapshot()
    local checkpoint = rating:GetWorkCheckpoint() or function() end
    local sections, seconds = {}
    local leveling = self:IsLevelingMode()
    if leveling then
        self.enhancementKey = nil
        seconds = inventorySections(owned,sections,checkpoint)
    else
        local profile = catalog.profiles[s.class.."/"..s.spec]
        if not profile then return self:RenderEmpty("No published recommendations for this selection.") end
        local purpose = self:GetBisPurpose(s)
        local build = currentBuild(s, state)
        if state.type == "consumable" then self.enhancementKey = nil end
        enchantRows(profile,owned,purpose,build,sections,checkpoint)
        seconds = supplyRows(profile,owned,sections,checkpoint)
        if state.type ~= "consumable" then self:PrepareEnchantScores(sections,owned,s,purpose,build) end
    end
    self:ScheduleEnhancementExpiry(seconds)
    local query = (self:GetFilters().search or ""):lower()
    local counts, seen = {missingEnchant=0,upgrade=0,missingSupply=0}, {}
    local unknown = {missingEnchant=0, missingSupply=0}
    local model = self:NewListRenderModel()
    -- The recommendations are the reviewed Pre-Raid guide in either endgame
    -- view. Personal deltas use the same exact worn gear and level-60 model.
    if leveling then model.resultText = "Inventory only · No leveling recommendations"
    elseif self:IsRaidTier() then model.resultText = "Pre-Raid enchants and supplies" end
    model.packed = true
    for _, section in ipairs(sections) do
        local shown
        for _, row in ipairs(section.rows) do
            local group = row.option.group or section.title
            for _, key in ipairs(summaryKeys) do
                if row.flags[key] and not seen[key..group] then
                    counts[key], seen[key..group] = counts[key]+1, true
                end
            end
            local kind = section.permanent and "enchant" or "consumable"
            if row.flags.unknown and not seen[kind..group] then
                local key = section.permanent and "missingEnchant" or "missingSupply"
                unknown[key], seen[kind..group] = unknown[key]+1, true
            end
            if (state.type == "all" or state.type == kind)
                and (state.appliedState == "all" or row.flags[state.appliedState])
                and (query == "" or table.concat({row.name,row.benefit,section.title,row.source_summary,row.positionText}," "):lower():find(query,1,true)) then
                if not shown then self:AddListSection(model,section.title,"enhance"); shown=true end
                self:AddListRow(model,row,"enhance",52)
            end
            checkpoint()
        end
    end
    self.enhancementCounts = counts
    for _, key in ipairs(summaryKeys) do
        local button = self.supplyButtons and self.supplyButtons[key]
        if button and not leveling then
            local kind = key=="missingEnchant" and "enchant" or "consumable"
            local held = unknown[key] and unknown[key]>0
            local inspect = held and counts[key]==0
            local caption = inspect and (kind=="enchant" and "Check enchants" or "Check stock") or labels[key]
            button.status = inspect and "unknown" or key
            button:SetSelected(state.appliedState==button.status and (not inspect or state.type==kind))
            button.label:SetText(caption.." "..(inspect and unknown[key] or counts[key]..(held and "+" or "")))
            addon.Widgets:BindTooltip(button, inspect and "Show unresolved groups and what to check next."
                or held and (unknown[key].." more groups need verification. Choose Unconfirmed in Filters.") or nil)
        end
    end
    if model.rowCount == 0 then
        if leveling then return self:RenderEmpty("No matching worn gear or known supplies. No leveling recommendations.") end
        return self:RenderEmpty("No matching enhancements.")
    end
    self:RenderListModel(model)
end
