-- Test-only observation of the cold captured bag row. Sample the actual
-- storage policy and committed decision separately from the host's paint.
local function read(fn, key)
    for i = 1, 100 do
        local name, value = debug.getupvalue(fn, i)
        if not name then break end
        if name == key then return value, i end
    end
    error("Missing storage probe input " .. key)
end

return function(addon, item, owner, H, start)
    local highlights, rating = addon.AcquisitionHighlights, addon.ForeverGearRating
    local publish = highlights.PublishStorageComparison
    local apply = read(publish, "applyTooltipEvidence")
    local consider = read(apply, "considerStorage")
    local gain = read(consider, "strongestGain")
    local ready = read(consider, "assessmentReady")
    local current = read(apply, "inputsCurrent")
    local commit, position = read(apply, "publishDecision")
    local probe = {}
    local expectedGUID = item.nativeGUID or item.guid
    local function matches(entry)
        return entry and entry.sourceId == item.key and entry.itemId == item.itemID
            and (not expectedGUID or not entry.guid or expectedGUID == entry.guid)
            and rating:SameExactItemLink(item.itemID, entry.link, item.itemLink)
    end
    local function sample()
        local revision, owned = addon.ForeverScoring.revision, addon.UI.currentOwned
        if probe.revision ~= revision or probe.owned ~= owned then
            probe = {revision = revision, owned = owned}
        end
        return probe
    end
    local function now() return (H.now - start) * 1000 end
    local function waiting()
        local inputs = read(apply, "badgeInputs")
        if not inputs then return "no-inputs" end
        if not current(inputs) then return "changed-inputs" end
        if inputs.cachePending then return "cache-pending" end
        if inputs.directBadgeStore then return "direct-store" end
        return "inputs-ready"
    end
    local compare = rating.GetStorageComparison
    function rating:GetStorageComparison(context, candidate, source, guid, badgeOnly)
        local revision = addon.ForeverScoring.revision
        local began = now()
        local state = GameTooltip.__bigBisListState
        if state and state.player and state.player.spec == context.spec and state.player.class == context.class
            and source == item.key and context.owned == addon.UI.currentOwned and candidate.facts.id == item.itemID
            and (not expectedGUID or not guid or expectedGUID == guid)
            and rating:SameExactItemLink(item.itemID, candidate.item_link, item.itemLink) then
            local p = sample()
            local key = badgeOnly and "verdictStart" or "fullStart"
            p[key] = p[key] or began
        end
        local result = compare(self, context, candidate, source, guid, badgeOnly)
        if source == item.key and result and context.owned == addon.UI.currentOwned
            and revision == addon.ForeverScoring.revision and candidate.facts.id == item.itemID
            and (not expectedGUID or not guid or expectedGUID == guid)
            and rating:SameExactItemLink(item.itemID, candidate.item_link, item.itemLink) then
            local active = addon:GetTooltipPlayerContext()
            local p = sample()
            if active.spec == context.spec and active.class == context.class and ready(result) and gain(result, true) then
                if badgeOnly then
                    p.verdictStart, p.verdict = p.verdictStart or began, p.verdict or now()
                else
                    p.fullStart, p.full = p.fullStart or began, p.full or now()
                end
                p.gain = p.gain or now()
                p.atGain = p.atGain or waiting()
            end
        end
        return result
    end
    function highlights:PublishStorageComparison(source, context, spec, result, offer, player, revision)
        if source == item.key and context.owned == addon.UI.currentOwned and revision == addon.ForeverScoring.revision
            and player.spec == spec.name and ready(result) then
            local copy = context.storageCopies[source]
            if copy and rating:SameExactItemLink(item.itemID, copy.item_link, item.itemLink) then
                local p = sample()
                p.offered = p.offered or now()
                p.atOffer = p.atOffer or waiting()
            end
        end
        return publish(self, source, context, spec, result, offer, player, revision)
    end
    debug.setupvalue(apply, position, function(record, entry, mark, origin)
        if mark and record.mark == nil and matches(entry) and current(record.inputs) then
            local p = sample()
            if not p.decision then
                p.icon = mark.spec.icon
                p.bound = next(record.bindings) ~= nil
                p.decision = now()
            end
            p.origin = p.origin or origin or "comparison"
            p.spec = p.spec or mark.spec.name
        end
        return commit(record, entry, mark, origin)
    end)
    local observer = addon.BadgeDiagnostics
    local stage = observer.Stage
    function observer:Stage(button, event, value)
        if button == owner and event == "requested" then
            local row = self.rows[button]
            if row and tostring(row.source) == tostring(item.key) and rating:SameExactItemLink(item.itemID, row.link, item.itemLink) then
                local p = sample()
                p.request = p.request or now()
            end
        end
        return stage(self, button, event, value)
    end
    local draw = observer.RecordHostDraw
    function observer:RecordHostDraw(button, art, mark)
        if button == owner and mark and matches(mark.entry) and art and art.visualKey == mark.visualKey then
            local p = sample()
            p.draw = p.draw or now()
            p.glyph = p.glyph or mark.glyph
        end
        return draw(self, button, art, mark)
    end
    return function(visible, glyph)
        local p = sample()
        assert(p.gain and p.offered and p.decision and p.draw and visible and p.glyph == glyph and p.icon == glyph,
            "The captured Band lacks a complete same-revision badge trace")
        assert(p.decision <= p.draw and p.draw <= visible and p.spec == addon:GetTooltipPlayerContext().spec,
            "The captured Band appeared before its matching active-spec badge decision")
        print(("badge-clock revision=%s gain_ms=%.2f gain_inputs=%s offered_ms=%.2f offer_inputs=%s "
            .. "decision_ms=%.2f origin=%s spec=%s bound=%s requested_ms=%s draw_ms=%.2f visible_ms=%.2f glyph=%s"):format(
            tostring(p.revision), p.gain, p.atGain, p.offered, p.atOffer, p.decision, p.origin, p.spec,
            tostring(p.bound), p.request and ("%.2f"):format(p.request) or "-", p.draw, visible, tostring(glyph)))
        local function at(value) return value and ("%.2f"):format(value) or "-" end
        print(("band-producer verdict_start=%s verdict_ready=%s full_start=%s full_ready=%s"):format(
            at(p.verdictStart), at(p.verdict), at(p.fullStart), at(p.full)))
    end, sample
end
