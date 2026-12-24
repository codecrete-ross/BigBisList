"""Negative controls for the same tooltip and swap assertions used for delivery."""

import unittest
from unittest.mock import patch

from tests import test_forever_plan34 as cases


class EquipmentFaultControls(unittest.TestCase):
    def test_stationary_publication_faults(self):
        for kind, injected, assertion in [
            ("condition", """
local presentation=addon.Widgets.TooltipPresentation
function addon.Widgets:TooltipPresentation(...)
    local tip=presentation(self,...)
    local add=tip.AddLine
    function tip:AddLine(value,...)
        if value:find("Set bonus",1,true) then return end
        return add(self,value,...)
    end
    return tip
end
""", "Expected Set bonus"),
            ("winner", """
local rows=addon.Widgets.PurposeRows
function addon.Widgets:PurposeRows(...)
    local list,qualification,primary,effectTrace=rows(self,...)
    for _,row in ipairs(list) do
        if row.verdict=="Best owned" then row.verdict="Downgrade" end
    end
    return list,qualification,primary,effectTrace
end
""", "Expected Pre-Raid best owned"),
            ("reference", """
local rows=addon.Widgets.PurposeRows
function addon.Widgets:PurposeRows(...)
    local list,qualification,primary,effectTrace=rows(self,...)
    for _,row in ipairs(list) do
        if row.verdict=="Equipped" then row.result.replacements={{name="Wrong comparison"}} end
    end
    return list,qualification,primary,effectTrace
end
""", "Expected Spike Crested Bracers may rate higher"),
            ("threshold", "addon.Widgets.AddSetThresholds=function() end", "Expected 7 to 6 pieces"),
            ("publication", """
local paint=addon.Widgets.PaintTooltipSection
function addon.Widgets:PaintTooltipSection(tip,lines,...)
    for _,line in ipairs(lines) do
        if line.style and line.style.kind=="purpose" then return end
    end
    return paint(self,tip,lines,...)
end
""", "Expected Pre-Raid equipped"),
        ]:
            with self.subTest(kind=kind), patch.object(cases, "GEAR", cases.GEAR+"\n"+injected+"\n"):
                replay = cases.ForeverEquipmentAdviceTests()
                with self.assertRaisesRegex(AssertionError, assertion):
                    replay.test_two_stationary_tooltips_and_set_reversal()

    def test_intermediate_scoring(self):
        injection = """
local queue=ui.QueueOwnershipCheck
function ui:QueueOwnershipCheck(reason,...)
    if self.equipmentSwap and reason=="PLAYER_EQUIPMENT_CHANGED" then
        addon.ForeverScoring:Invalidate()
    end
    return queue(self,reason,...)
end
"""
        with patch.object(cases, "GEAR", cases.GEAR+injection):
            replay = cases.ForeverEquipmentAdviceTests()
            with self.assertRaisesRegex(AssertionError, "intermediate equipment work"):
                replay.test_six_frames_one_reconciliation_and_recovery()
