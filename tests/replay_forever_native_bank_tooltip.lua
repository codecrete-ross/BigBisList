return function(client)
    local H = client.harness
    local tip, row = GameTooltip, client.row
    local function update(...)
        H.fireEvent("TOOLTIP_DATA_UPDATE", ...)
    end
    local function advance(frames, verify)
        for frame = 1, frames do
            H.now = H.now + 1 / 60
            H.tick()
            assert(#H.errors == 0, table.concat(H.errors, "\n"))
            if verify then verify(frame) end
        end
    end
    local function visible(id, label)
        local itemName, link = tip:GetItem()
        assert(tip:IsVisible() and tip:IsOwned(row) and link == "item:" .. id and itemName == label,
            "The native bank tooltip exposed the wrong item")
        assert(tip.lines[1] == label, "The visible native row lost its item")
        return H.tooltipSectionLines(tip), assert(tip:GetPrimaryTooltipData()).dataInstanceID
    end
    local function sample(tag, lines, identity)
        print(table.concat({"native-bank-tooltip", tag, identity, table.concat(lines, " | ")}, "\t"))
    end
    local function authored(lines, value)
        for _, line in ipairs(lines) do
            if line:match("^%s*(.-)%s*$") == value then return true end
        end
        return false
    end
    local function checkBand(lines)
        assert(authored(lines, "Holy") and authored(lines, "Guide BiS") and authored(lines, "Survivability best owned"),
            "The first exact Band draw lost authored or computed advice")
    end
    local function checkHelm(lines)
        assert(authored(lines, "Protection") and authored(lines, "Guide Option")
            and authored(lines, "Survivability stats unavailable") and not authored(lines, "Guide BiS")
            and not authored(lines, "Survivability best owned"), "The recycled bank tooltip kept old item advice")
    end
    client.open()
    H.settle()
    row:GetScript("OnEnter")(row)
    local first, original = visible(22334, "Band of Mending")
    sample("first", first, original)
    checkBand(first)
    advance(120)
    local settled = visible(22334, "Band of Mending")
    sample("settled", settled, original)
    checkBand(settled)
    local posts = client.native:Postcalls()
    client.changeSlot()
    update(original + 10000)
    local verifiedFrame, retiredFrame
    advance(330, function(frame)
        assert(client.native:Postcalls() == posts, "An unrelated native instance update redrew the bank tooltip")
        local lines = visible(22334, "Band of Mending")
        if BigBiSList:GetCharacterDB().bankCache.links[1] == "item:18718" then verifiedFrame = verifiedFrame or frame end
        if #lines == 0 then retiredFrame = retiredFrame or frame end
        if verifiedFrame and frame > verifiedFrame then
            assert(#lines == 0, "A verified recycled bank row kept its previous personal advice")
        end
    end)
    assert(verifiedFrame and retiredFrame, "The withheld native notice did not exercise the verified new copy")
    print("native-bank-tooltip-withheld", 330, verifiedFrame, retiredFrame)
    update(original)
    assert(client.native:Postcalls() == posts, "The matching native notice drew during dispatch")
    advance(1)
    local current, newIdentity = visible(18718, "Grand Crusader's Helm")
    assert(newIdentity ~= original and client.native:Postcalls() == posts + 1,
        "The first eligible native refresh did not publish the new exact bank item")
    sample("recycled-first", current, newIdentity)
    checkHelm(current)
    update(original)
    H.fireEvent("ITEM_DATA_LOAD_RESULT", 22334, true)
    advance(20, function()
        assert(client.native:Postcalls() == posts + 1, "A retired native instance redrew the new bank item")
        checkHelm(visible(18718, "Grand Crusader's Helm"))
    end)
    advance(100)
    local finished = visible(18718, "Grand Crusader's Helm")
    sample("recycled-settled", finished, newIdentity)
    checkHelm(finished)
    row:GetScript("OnLeave")(row)
    assert(not tip:IsVisible() and not row:GetScript("OnUpdate"), "Pinned bank leave kept the tooltip or its cursor timer")
    client.close()
    H.settle()
    print("Native bank stationary refresh passed", original, newIdentity, #settled, #finished)
end
