-- Follow both Ring Compare entry points through a remembered or unvisited By Slot inspector.
return function(environment, build, scenario, referenceChoice, purposeChoice, scopeChoice, searchControl)
    local H, ui, addon, band = environment.H, environment.ui, environment.addon, environment.band
    local workspace, remembered, scrollOffset = environment.workspace, environment.remembered, environment.scrollOffset
    local nativeMenu, dismissMenu, menuChoice = environment.nativeMenu, environment.dismissMenu, environment.menuChoice
    local enabled, click, chat = environment.enabled, environment.click, environment.chat
    local play, assertDisplay = environment.play, environment.assertDisplay
    local selectBand, countScores = environment.selectBand, environment.countScores
    local rating = addon.ForeverGearRating

    local searchStarted, allowedAt, releaseSearch, armedSearch
    if searchControl then
        assert(searchControl == 'delay-search' or searchControl == 'fail-search' or searchControl == 'leave-search')
        local saved = rating.GetSavedPreparedPage
        function rating:GetSavedPreparedPage(owned, key, checkpoint, options, page)
            if armedSearch and page and page.kind == 'bis-list-search' and page.id == band then
                armedSearch, searchStarted, allowedAt = false, H.now, H.now + .125
                while not releaseSearch and (searchControl == 'leave-search' or H.now < allowedAt) do
                    assert(self.work and self.work.owner == 'equipment catalog search')
                    self.work.notBeforeFrame = H.now
                    coroutine.yield()
                end
                print('bridge-search-input', searchControl, H.now - searchStarted)
                if searchControl == 'fail-search' then error('Controlled Band catalog search failure') end
            end
            return saved(self, owned, key, checkpoint, options, page)
        end
    end

    local copies = {
        Finger0 = {id = 12548, name = "Magni's Will"},
        Finger1 = {id = 22255, name = "Magma Forged Band"},
    }
    local purposes = {survival = 'Survivability', threat = 'Threat'}
    local scopes = {recommended = 'Recommended', owned = 'Owned gear', all = 'All candidates'}
    assert(copies[referenceChoice] and purposes[purposeChoice] and scopes[scopeChoice])
    local function selectFrom(field, predicate)
        local button = assert(ui[field])
        click(button.clickCover)
        assert(nativeMenu:IsVisible() and nativeMenu.dropdown == button, 'The pinned menu did not open on the visible control')
        click(assert(menuChoice(button, predicate), 'The requested native menu choice is missing'))
        if nativeMenu:IsVisible() then dismissMenu() end
    end

    local function compareFrom(tab, reference, purpose, scope, withSettings)
        local ready
        return function(name, frame)
            local where = name .. '/' .. frame
            local wanted = workspace[tab]
            local state = assert(ui.slotComparison, where .. ' lost Ring Compare')
            local memory = addon:GetCharacterDB().selection
            assert(memory.tab == wanted.tab and memory.spec == 'Protection' and memory.phase == 'PR'
                and ui:GetFilters('By Slot').search == '22334' and ui:GetFilters('By Slot').slots.Ring,
                where .. ' changed the saved return context')
            assert(state.compact and state.origin.label == 'Details' and state.slot == 'Ring'
                and state.focusKey == tostring(band) and state.reference.slotKey == reference
                and (state.reference.item_id == copies[reference].id or state.poolJob and state.reference.item_id == nil)
                and state.purpose == purpose
                and state.filters.purpose == purpose and state.ownership == scope,
                (where .. ' used the wrong exact comparison inputs: %s/%s/%s/%s/%s/%s/%s'):format(
                    tostring(state.compact), tostring(state.origin.label), tostring(state.slot), tostring(state.focusKey),
                    state.reference.slotKey, tostring(state.reference.item_id), state.purpose .. '/' .. state.filters.purpose .. '/' .. state.ownership))
            assert(not ui.details:IsVisible() and not ui.contentRegion:IsVisible() and not nativeMenu:IsVisible())
            local status
            if withSettings then
                assert(ui.settingsPanel:IsVisible() and enabled(ui.settingsBackButton)
                    and ui.settingsBackButton.label:GetText() == 'Back to comparison' and not enabled(ui.comparisonBackButton),
                    where .. ' displayed the wrong Settings anchor')
                status = 'settings'
            else
                local referenceLabel = ui.comparisonReference.dropdownText
                local referenceMatches = referenceLabel:find(copies[reference].name, 1, true)
                    or state.poolJob and referenceLabel == 'Baseline · Checking equipped gear…'
                assert(ui.comparisonFrame:IsVisible() and ui.comparisonTitle:GetText() == 'Compare Ring'
                    and ui.comparisonBackButton.label:GetText() == 'Back to Details' and not enabled(ui.settingsBackButton)
                    and referenceMatches
                    and ui.comparisonPurpose.dropdownText == purposes[purpose]
                    and ui.comparisonOwnership.dropdownText == scopes[scope], where .. ' displayed the wrong Compare header')
                local pending, rows, membership = false, 0, {}
                for _, row in ipairs(ui.comparisonActiveRows or {}) do
                    if row:IsVisible() and row.comparisonKind == 'row' then
                        local data = row.comparisonData
                        assert(data.slot == 'Ring' and data.item_id and row.nameText:IsVisible())
                        rows = rows + 1
                    elseif row:IsVisible() and row.sectionText:IsVisible() then
                        pending = pending or row.sectionText:GetText() == 'Comparing gear for this slot…'
                    end
                end
                if state.poolJob then
                    assert(not ready and frame ~= 'settled' and pending and rows == 0, where .. ' showed a stale or stranded comparison')
                    status = 'pending'
                else
                    for _, entry in ipairs(state.entries) do
                        if entry.kind == 'row' then
                            local id = entry.data.item_id
                            assert(entry.data.slot == 'Ring' and not entry.data.is_reference)
                            if scope == 'owned' then
                                assert(not membership[id] and (id == band or id == copies[reference == 'Finger0' and 'Finger1' or 'Finger0'].id),
                                    where .. ' admitted an unrelated or duplicate owned item')
                            end
                            membership[id] = true
                        end
                    end
                    assert(rows > 0 and (scope == 'recommended' or membership[band]), where .. ' otherwise lost the comparison content')
                    ready, status = true, 'ready'
                end
            end
            print('bridge-display', name, frame, wanted.tab, status, reference, purpose, scope)
        end
    end

    local function compareStep(action, change, tab, reference, purpose, scope, settings)
        play(action, change, nil, nil, nil, nil, compareFrom(tab, reference, purpose, scope, settings))
    end
    local function choosePurpose()
        selectFrom('comparisonPurpose', function(value) return value == purposeChoice end)
    end
    local function chooseReference()
        selectFrom('comparisonReference', function(value)
            return type(value) == 'table' and value.dataSlots and value.slotKey == referenceChoice
        end)
    end
    local function chooseScope()
        selectFrom('comparisonOwnership', function(value) return value == scopeChoice end)
    end

    compareStep('open Wishlist Compare', function() click(ui.detailsCompareButton) end,
        'wishlist', 'Finger0', 'survival', 'recommended')
    compareStep('choose comparison purpose', choosePurpose, 'wishlist', 'Finger0', purposeChoice, 'recommended')
    compareStep('choose comparison reference', chooseReference, 'wishlist', referenceChoice, purposeChoice, 'recommended')
    compareStep('choose scope then open Settings', function()
        chooseScope()
        print('bridge-queued', tostring(not not ui.slotComparison.poolJob), scopeChoice)
        if scopeChoice ~= 'recommended' then assert(ui.slotComparison.poolJob, 'The changed scope must have pending work') end
        chat('/bbl settings')
    end, 'wishlist', referenceChoice, purposeChoice, scopeChoice, true)
    compareStep('return to the exact Wishlist comparison', function() click(ui.settingsBackButton) end,
        'wishlist', referenceChoice, purposeChoice, scopeChoice)

    local function switchWorkspace(action, field, target, hasSelection, offset)
        local before = countScores()
        local ready
        play(action, function() click(ui.tabButtons[field]) end, nil, nil, nil, nil, function(name, frame)
            assert(not ui.slotComparison and not enabled(ui.comparisonBackButton), 'The retired comparison remained actionable')
            ready = assertDisplay(name, frame, target, hasSelection, offset, nil, not ready)
        end)
        local newScores = countScores() - before
        if action == 'restore remembered Survival Details' or hasSelection and action == 'switch from Wishlist Compare to By Slot' then
            assert(newScores == 0, 'Unchanged remembered By Slot inputs repeated scoring')
        end
        print('bridge-navigation-scores', action, newScores)
    end
    -- The original By Slot selection was made for Survivability. Threat has
    -- its own history, while the Wishlist Details context is shared.
    local sameHistory = remembered and purposeChoice == 'survival'
    switchWorkspace('switch from Wishlist Compare to By Slot', 'By Slot', 'list', sameHistory, sameHistory and scrollOffset or 0)
    if not sameHistory then play('open unremembered By Slot Details', selectBand, 'list', true, 0) end
    compareStep('open independent By Slot Compare', function() click(ui.detailsCompareButton) end,
        'list', 'Finger0', purposeChoice, purposeChoice == 'survival' and 'all' or 'recommended')
    switchWorkspace('switch from By Slot Compare to Wishlist', 'Wishlist', 'wishlist', true, 0)
    compareStep('reopen Wishlist Compare', function() click(ui.detailsCompareButton) end,
        'wishlist', 'Finger0', purposeChoice, 'recommended')
    play('return to original Wishlist Details', function() click(ui.comparisonBackButton) end, 'wishlist', true, 0)
    if remembered and purposeChoice == 'threat' then
        compareStep('open Wishlist Compare for earlier purpose', function() click(ui.detailsCompareButton) end,
            'wishlist', 'Finger0', 'threat', 'recommended')
        compareStep('restore the prior purpose', function()
            selectFrom('comparisonPurpose', function(value) return value == 'survival' end)
        end, 'wishlist', 'Finger0', 'survival', 'recommended')
        if not searchControl or searchControl == 'delay-search' then
            armedSearch = searchControl ~= nil
            switchWorkspace('restore remembered Survival Details', 'By Slot', 'list', true, scrollOffset)
            if searchControl then assert(searchStarted and H.now >= allowedAt, 'The targeted exact search did not run') end
        elseif searchControl == 'leave-search' then
            armedSearch = true
            click(ui.tabButtons['By Slot'])
            for frame = 1, 9 do
                H.now = H.now + 1 / 60
                H.tick()
                assert(not assertDisplay('hold remembered Survival Details', frame, 'list', true, scrollOffset, nil, true),
                    'A withheld catalog exposed the wrong selected result')
            end
            assert(searchStarted, 'The targeted exact search did not run')
            play('leave pending search', function() click(ui.tabButtons.Wishlist); releaseSearch = true end, 'wishlist', true, 0)
            switchWorkspace('revisit held Survival Details', 'By Slot', 'list', true, scrollOffset)
        else
            armedSearch = true
            local reportedFailure = false
            play('failed catalog search', function() click(ui.tabButtons['By Slot']) end, nil, nil, nil, nil, function(name, frame)
                if #H.errors > 0 then
                    assert(not reportedFailure and #H.errors == 1
                        and H.errors[1]:find('Controlled Band catalog search failure', 1, true),
                        table.concat(H.errors, '\n'))
                    reportedFailure = true
                    table.remove(H.errors)
                end
                if ui.resultCountText:GetText() ~= 'Gear could not be refreshed.' then
                    assert(not assertDisplay(name, frame, 'list', true, scrollOffset, nil, true))
                    return
                end
                local activeRows = 0
                for _, row in ipairs(ui.activeRenderFrames or {}) do
                    if row:IsVisible() and row.boundData then activeRows = activeRows + 1 end
                end
                assert(ui.stickyHeaderMode == 'phase' and ui.details:IsVisible() and not ui.selectedItemId
                    and not enabled(ui.detailsCompareButton) and enabled(ui.retryGearWorkButton) and activeRows == 0,
                    'The known search failure did not settle visibly with Retry')
                print('bridge-search-failed', frame, ui.resultCountText:GetText(), ui.retryGearWorkButton.label:GetText())
            end)
            assert(searchStarted and reportedFailure and enabled(ui.retryGearWorkButton))
            play('retry failed catalog search', function() click(ui.retryGearWorkButton) end, nil, nil, nil, nil, function(name, frame)
                if frame ~= 'settled' and ui.resultCountText:GetText() == 'Gear could not be refreshed.' then return end
                assertDisplay(name, frame, 'list', true, scrollOffset, nil, true)
            end)
        end
    end
    assert(#H.errors == 0, table.concat(H.errors, '\n'))
    print('bridge-pass', scenario, build, referenceChoice, purposeChoice, scopeChoice, searchControl or 'natural', countScores())
end
