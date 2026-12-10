-- Run the schematic output's pinned hover scripts and the native tooltip
-- dispatcher with one learned recipe whose exact result can go missing.
return function(H, client, read, form, source, fixture)
    local tooltip = dofile("tests/forever_native_tooltip.lua")(H, client)
    local method
    APIDocumentation = {AddDocumentationTable = function(_, documentation)
        for _, entry in ipairs(documentation.Functions or {}) do
            if entry.Name == "GetRecipeResultItem" then method = entry end
        end
    end}
    assert(loadstring(read("Blizzard_APIDocumentationGenerated/TooltipInfoDocumentation.lua")))()
    assert(method.MayReturnNothing and method.Returns[1].Type == "TooltipData"
        and method.Arguments[1].Name == "recipeID" and method.Arguments[2].InnerType == "CraftingReagentInfo"
        and method.Arguments[5].Name == "overrideQualityID")
    assert(read("Blizzard_SharedXMLGame/Tooltip/TooltipDataHandler.lua")
        :find('SetRecipeResultItem = "GetRecipeResultItem"', 1, true))
    form.recipeSchematic.recipeID = fixture.recipe
    form.GetCurrentRecipeLevel = function() end
    form.GetOutputOverrideQualityID = form.GetCurrentRecipeLevel
    local scripts = assert(source:match('(self%.OutputIcon:SetScript%("OnEnter".-)%s+self%.OutputIcon:SetScript%("OnClick"'))
    assert(loadstring("return function(self) " .. scripts .. " end"))()(form)
    GameTooltip_Hide = function() GameTooltip:Hide() end

    local output = form.OutputIcon
    local readable, reads = true, 0
    local data = {type = Enum.TooltipDataType.Item, dataInstanceID = 12, hyperlink = fixture.link,
        id = fixture.item, lines = {{leftText = fixture.title}}}
    tooltip:ConfigureRecipeResult(function(recipe, reagents, guid, level, override)
        assert(recipe == fixture.recipe and type(reagents) == "table" and not guid and not level and not override)
        reads = reads + 1
        if readable then return data end
    end)

    return function()
        output:GetScript("OnEnter")(output)
        local function draw(stage)
            local beforeCalls, beforeReads = tooltip:Postcalls(), reads
            H.now = H.now + 1/60
            H.tick()
            assert(reads == beforeReads + 1 and tooltip:Postcalls() == beforeCalls + (readable and 1 or 0),
                stage .. " did not follow the native recipe polling path")
            local info = assert(GameTooltip:GetPrimaryTooltipInfo())
            assert(info.getterName == "GetRecipeResultItem", "The tooltip lost the native recipe result source")
            if readable then
                local text = H.tooltipText(GameTooltip)
                local _, verdicts = text:gsub("Pre%-Raid upgrade", "")
                assert(GameTooltip:IsVisible() and GameTooltip:GetOwner() == output and info.tooltipData.id == fixture.item
                    and text:match("^[^\n]+") == fixture.title, stage .. " lost the native recipe tooltip or item identity")
                assert(fixture.visibleBadge() == 135873, stage .. " lost the Lionheart Helm crafting badge")
                assert(verdicts == 1, stage .. " omitted the native Lionheart Helm upgrade advice")
            else
                assert(not GameTooltip:IsVisible() and not fixture.visibleBadge(),
                    stage .. " displayed stale recipe result advice")
            end
            print("profession-tooltip", stage, readable, reads, tooltip:Postcalls())
        end
        draw("first")
        for _ = 1, 29 do draw("stationary") end
        readable = false
        fixture.setAvailable(false)
        form:UpdateOutputItem()
        draw("missing-first")
        for _ = 1, 29 do draw("withheld") end
        readable = true
        fixture.setAvailable(true)
        form:UpdateOutputItem()
        draw("restored-first")
        output:GetScript("OnLeave")(output)
        H.settle()
        assert(not GameTooltip:IsVisible() and not output:GetScript("OnUpdate") and #H.errors == 0,
            "Leaving the native result did not settle the hover")
    end
end
