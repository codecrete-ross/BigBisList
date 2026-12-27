"""Old-writer compatibility for physical ring placement and dependent surfaces."""

import subprocess
import unittest

from tests.test_addon_runtime_lua import find_lua51
from tests.test_forever_preparation import SERIALIZE
from tests.test_forever_tooltips import FIXTURE
from tools.project import ADDON_DIR


WRITER = 'dofile("tests/fixtures/forever_ordered_ring_writer.lua")'

# Publication and comparison fingerprints from the vintage writer and the
# Dec 27 recommendation refresh. Never relabel the saved record itself.
VINTAGE = (
    "2855d5a6c399e1d9198193f872e88636ab029cee20bca7f27731275d920cff2d",
    "52db78698cb63a714074ae9f55bc9ddf6629bac880c8bb93860c6ddb8ed418e2",
)
REFRESH = (
    "6a72014b208b6486337a9f4f552d97a8332fc72fa019dee45d4920b2a75c2405",
    "8c062645ac657846bdc410d0ca88917c9b2ab62c6d11ecf380949b7cf6bc7b0f",
)

# Keep the synthetic one-stat fixture but load the real persistence codec.
PROFILE = FIXTURE.replace('H.load("forever", fullCatalog)', 'H.load("forever", true)') + r'''
if publication then
    local page = BigBiSListData.published_gear
    -- Leave the matching package untouched. Only the other side of the
    -- historical transition needs a simulated publication identity.
    if page.signature == publication then
        assert(page.comparison_signature == numerical)
    else
        page.signature, page.comparison_signature = publication, numerical
    end
end
GetBuildInfo = function() return "1.60.1", "71619" end
gear(900014, "Fixed", "Head", 0)
weights.stamina, weights.haste_percent = nil, 1
for id, amount in pairs({[900014]=1, [900001]=1, [900002]=2, [900003]=4}) do
    if mode == "rating" then rows[tostring(id)][5] = {haste_rating = amount}
    else rows[tostring(id)][5] = {haste_percent = mode == "fixed" and id == 900014 and .1 or amount} end
end
H.equipped[1], H.equipped[11], H.equipped[12] = 900014, 900001, 900002
if vacant then H.equipped[12] = nil end
if heldCopy then
    C_Container = {GetContainerNumSlots = function(bag) return bag == 0 and 1 or 0 end,
        GetContainerItemID = function() return 900003 end, GetContainerItemLink = function() return "item:900003" end}
end
if correctedSlot then
    gear(900201, "Corrected", "Trinket", 0)
    rows["900201"][5] = {haste_rating=4}
    BigBiSListData.stat_rank.client_item_updates = {["71619"]={["900201"]={slot="Ring"}}}
end
local owned = ui:GetOwnedSnapshot()
local context = rating:GetContext("Paladin", "Protection", "LEVELING", level, owned)
local item = rating:GetTooltipItem(900003, "item:900003")
local scorer = addon.ForeverScoring
local original, calls, reason = scorer.ScoreLoadout, 0
function scorer.ScoreLoadout(...)
    calls = calls + 1
    return original(...)
end
function rating.onComparisonMiss(_, why) reason = why end
local function compare()
    return rating:CompareTooltipItem(context, item, false, nil, true, {skipPlacement=true})
end
local function current() return true end
local offer = {itemId=900003, link="item:900003", kind="merchant"}
local other = {itemId=900012, link="item:900012"}
local quest = {other, offer}
local function inputs(id)
    return {quests={}, recipes={}, standings={}, native={}, observed={}, comparisonItems={[id]=true},
        progression=ui:GetProgressionCacheKey()}
end
local function stripVersion()
    local root = addon:GetCharacterDB().guideComparisons
    for _, bucket in pairs(root.comparisons) do
        for _, record in pairs(bucket) do record.ringOrder = nil end
    end
    for _, record in pairs(root.views) do record.ringOrder = nil end
end
'''

WRITE = r'''
local result = compare()
rating:FlushCompletedComparisons()
assert(result.definition.key == "Finger0" and calls > 0)
stripVersion()
'''

CORRECT = r'''
local result = compare()
assert(result.definition.key == "Finger1")
assert(string.format("%.17g", result.delta) == "0.30000000000000004")
assert(#result.replacements == 1 and result.replacements[1].facts.id == 900001)
rating:FlushCompletedComparisons()
'''

DERIVED = r'''
BigBiSListData.guide_index.data = BigBiSListData.stat_rank
for _, key in ipairs({"offer", "quest", "other"}) do
    assert(rating:SaveAdvice(owned, "advice/test", key, {normal={"old slot"}}, inputs(900003), current))
    rating:SaveBadge("badge/2/test", key, false, true)
    rating:SaveBadge("badge/2/test", key .. "-positive", {spec={name="Protection", icon=135873, role="active"},
        appearance={r=0, g=.4, b=.8}, result={status="best_owned", delta=2, placement={}}}, true)
end
local record = assert(rating:SavePreparedPage(owned, "rings", {slot="Finger0"}, inputs(900003), current))
assert(rating:SavePreparedPage(owned, "other", {slot="Trinket"}, inputs(900012), current))
local queue = rating.QueueWork
function rating:QueueWork(_, build) build(function() end); return {} end
rating:QueueSavedBrowseProjection(record, "rings", "display", owned, {{slot="Finger0"}}, current)
rating.QueueWork = queue
assert(record.browseProjection)
stripVersion()
'''

READ = r'''
BigBiSListData.guide_index.data = BigBiSListData.stat_rank
local root = addon:GetCharacterDB().guideComparisons
local old = root.views.rings
local function read(subject, key, allow)
    local advice = rating:ReadAdvice(owned, "advice/test", key, current, nil, subject)
    local badge = rating:ReadBadge("badge/2/test", key, nil, nil, nil, subject)
    local direct = rating:ReadBadgeFromStore(root, "badge/2/test", key, nil, nil, subject)
    assert((advice ~= nil) == allow and (badge == false) == allow and (direct == false) == allow, key)
    local positive = rating:ReadBadge("badge/2/test", key .. "-positive", nil, nil, nil, subject)
    local early = rating:ReadBadgeFromStore(root, "badge/2/test", key .. "-positive", nil, nil, subject)
    assert((positive ~= nil) == allow and (early ~= nil) == allow, key)
end
read(other, "other", true)
read(offer, "offer", mode ~= "rating")
read(quest, "quest", mode ~= "rating")
other.group, offer.group = "reward", "choice"
read(quest, "quest", false)
read(other, "other", true)
local held = {itemId=900001, link="item:900001", owned=true}
-- Without the offer, the two equipped rings have identical sums in either order.
assert(rating:LegacyAdviceSafe(owned, held) == (not heldCopy or mode ~= "rating"))
assert(rating:GetSavedPreparedPage(owned, "other", nil, nil, "bis-list-rows"))
local page = rating:GetSavedPreparedPage(owned, "rings", nil, nil, "bis-list-rows")
local projection = rating:GetSavedBrowseProjection(old, "display", owned)
assert((page ~= nil) == (mode ~= "rating") and (projection ~= nil) == (mode ~= "rating"))
assert(old == root.views.rings and calls == 0)
'''


class OrderedRingTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.lua = find_lua51()
        if not cls.lua:
            raise RuntimeError("Lua 5.1 is required")

    def session(self, mode, body, save=None, held=False, vacant=False, corrected_slot=False, publication=None):
        restore = 'addon:GetCharacterDB().guideComparisons=' + save + '\n' if save else ''
        flags = f'local heldCopy, vacant = {str(held).lower()}, {str(vacant).lower()}\n'
        if publication:
            flags += 'local publication, numerical = "%s", "%s"\n' % publication
        if publication == REFRESH:
            body = 'function rating:LegacyRingSafe() error("stale generation reached ring repair") end\n' + body
            if save == WRITER:
                body = "local stale = addon:GetCharacterDB().guideComparisons\n" + body + """
local fresh = addon:GetCharacterDB().guideComparisons
assert(fresh and fresh ~= stale and fresh.publication == publication and fresh.comparisonSignature == numerical)
"""
        if corrected_slot:
            flags += "local correctedSlot = true\n"
        script = flags + f'local mode="{mode}"\n' + PROFILE + restore + body + '\nassert(#H.errors == 0)\n' + SERIALIZE
        process = subprocess.run([self.lua, '-'], cwd=ADDON_DIR, input=script, text=True,
                                 capture_output=True, timeout=90)
        self.assertEqual(process.returncode, 0, process.stderr or process.stdout)
        return process.stdout

    def test_old_result_is_repaired_before_first_return_and_reused_after_relog(self):
        self.session('rating', CORRECT + 'assert(calls > 0 and reason == "new")')
        interrupted = self.session('rating', r'''
local originalProof = rating.LegacyRingSafe
local worker = coroutine.create(function() compare() end)
function rating:GetWorkCheckpoint()
    return function(step) if step == "checking" then coroutine.yield(step) end end
end
function rating:LegacyRingSafe(...) coroutine.yield("checking"); return originalProof(self, ...) end
local ok, state = coroutine.resume(worker)
assert(ok and state == "checking" and calls == 0, tostring(state))
''', WRITER, publication=VINTAGE)
        for pair, save, miss in ((VINTAGE, interrupted, "ringOrder"), (REFRESH, WRITER, "new")):
            with self.subTest(miss=miss):
                repaired = self.session('rating', CORRECT + f'assert(calls > 0 and reason == "{miss}", tostring(reason))',
                                        save, publication=pair)
                self.session('rating', CORRECT + 'assert(calls == 0 and not reason)', repaired, publication=pair)

    def test_unaffected_numeric_histories_retain_their_original_answer(self):
        for mode in ('integer', 'fixed'):
            with self.subTest(mode=mode):
                old = self.session(mode, WRITE)
                for _ in range(2):
                    old = self.session(mode, r'''
local result = compare()
assert(result.definition.key == "Finger0" and calls == 0 and not reason)
''', old)

    def test_old_swap_is_rejected_before_first_native_paint(self):
        paint_check = r'''
addon:SetContentMode("leveling")
addon:SetSelection("Paladin", "Protection", "LEVELING", "By Slot")
addon:RefreshTooltipPlayerContext()
local compareItem, widgets = rating.CompareTooltipItem, addon.Widgets
local paint, render = widgets.SetTooltipSection, widgets.AddPurposeRows
local compared, sections, count = {}, {}, 0
local once, reads = rating.CompareOnce, 0
function rating:CompareOnce(profile, candidate, link, question, held, compute, ...)
    if profile.spec == "Protection" and candidate.id == 900003 then
        reads = reads + 1
        if not expectedMiss then compute = function() error("recomputed the saved ring swap") end end
    end
    return once(self, profile, candidate, link, question, held, compute, ...)
end
function rating:CompareTooltipItem(profile, ...)
    local result = compareItem(self, profile, ...)
    if profile.spec == "Protection" then
        assert(result.definition.key == "Finger1" and result.replacements[1].facts.id == 900001)
        assert(string.format("%.17g", result.delta) == "0.30000000000000004")
        compared[result] = {miss=reason}
    end
    return result
end
function widgets:AddPurposeRows(presentation, swap, ...)
    -- Bind the swap to this specific section, not the most recent calculation.
    if compared[swap] then
        -- Fault controls corrupt only the presentation after a correct return.
        -- Both deltas round to the same visible +0.3.
        if fault and count == 0 then
            local stale = setmetatable({}, {__index=swap})
            if fault == "placement" then stale.definition = {key="Finger0"}
            else stale.delta = 0.29999999999999993 end
            compared[stale], swap = compared[swap], stale
        end
        sections[presentation.lines] = swap
    end
    return render(self, presentation, swap, ...)
end
function widgets:SetTooltipSection(tooltip, lines, ...)
    local result = paint(self, tooltip, lines, ...)
    if tooltip ~= GameTooltip then return result end
    local swap = sections[lines]
    local visible = text(tooltip)
    if swap or visible:find("Damage upgrade", 1, true) or visible:find(" points", 1, true) then
        assert(swap and compared[swap], "unbound ring paint")
        assert(swap.definition.key == "Finger1" and #swap.replacements == 1
            and swap.replacements[1].facts.id == 900001, "stale ring placement at paint")
        assert(string.format("%.17g", swap.delta) == "0.30000000000000004", "stale ring delta at paint")
        local check = compared[swap]
        assert(check.miss == expectedMiss, tostring(check.miss))
        includes(tooltip, "Damage upgrade")
        includes(tooltip, "Native enchant")
        includes(tooltip, "+0.3 points")
        count = count + 1
    end
    return result
end
showNative(GameTooltip, "item:900003")
H.settle()
assert(#H.errors == 0, table.concat(H.errors, " "))
assert(count > 0 and reads > 0)
rating:FlushCompletedComparisons()
'''
        for pair, miss in ((VINTAGE, "ringOrder"), (REFRESH, "new")):
            with self.subTest(miss=miss):
                first = f'local expectedMiss = "{miss}"\n' + paint_check
                repaired = self.session('rating', first, WRITER, publication=pair)
                self.session('rating', 'local expectedMiss = nil\n' + paint_check, repaired, publication=pair)
                for fault in ("placement", "delta"):
                    with self.subTest(fault=fault), self.assertRaisesRegex(AssertionError, f"stale ring {fault} at paint"):
                        self.session('rating', f'local fault = "{fault}"\n' + first, WRITER, publication=pair)

    def test_derived_pages_advice_and_confirmed_absences(self):
        for mode, held, vacant in (('rating', False, False), ('rating', True, False),
                                   ('rating', False, True), ('fixed', True, False)):
            with self.subTest(mode=mode, held=held, vacant=vacant):
                old = self.session(mode, DERIVED, held=held, vacant=vacant)
                self.session(mode, READ, old, held=held, vacant=vacant)

    def test_legacy_page_checks_ring_overrides_and_leaves_unrelated_rows_packed(self):
        self.session("rating", r'''
local catalog = rating.catalog
local data = BigBiSListData.stat_rank
assert(catalog.data == data)
-- These old pages refer to many published items but only the rings
-- could have inherited a reversed placement. Leave other rows packed.
rating.savedGeneration = {build="71619"}
local deps = inputs(900100)
for id = 900100, 900155 do
    gear(id, "Other", "Trinket", 1)
    deps.comparisonItems[id] = true
end
local function valid(page, checkpoint)
    return rating:LegacyPageSafe(owned, page, "bis-list-rows", checkpoint)
end
local checks = 0
assert(valid(deps, function() checks = checks + 1 end))
assert(checks > 0)
for id in pairs(deps.comparisonItems) do assert(not rawget(catalog.items, tostring(id))) end
assert(not valid(inputs(999999)))
-- A client-specific slot correction must override the packed row.
assert(not valid(inputs(900201)))
assert(catalog.items["900201"].slot == "Ring")
-- A plain ring can share the empty-slot proof. A later offer with
-- fractional conversions must still be evaluated in both orders.
assert(valid(inputs(900013)))
assert(rating.inventory.ringOrderProof.checkedVacancy)
assert(not valid(inputs(900003)))
-- The packed row is insufficient when a newer fact changes its slot.
catalog.observed["900101"] = item.facts
assert(not valid(inputs(900101)))
catalog.observed["900101"] = nil
catalog.items["900102"] = item.facts
assert(not valid(inputs(900102)))
catalog.items["900102"] = nil
-- A change while the old page is being checked invalidates the proof.
local changed = false
assert(not valid(deps, function()
    if not changed then
        changed = true
        rating:SetCatalogObservation(catalog, "900200", item.facts)
    end
end))
assert(changed and calls == 0)
''', corrected_slot=True)
