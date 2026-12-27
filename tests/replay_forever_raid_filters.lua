-- Exercise the two Tier 1 switches through the actual Pre-Raid transition.
local runtime, origin, build, fault = unpack(arg)
local H = dofile("tests/lua_ui_harness.lua")
GetBuildInfo = function() return "1.60.1", build, nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN" end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 60 end
local ui = H.loadForeverPackage(runtime)
local addon = BigBiSList
-- The Protection guide has unconditional rankings in both tier scopes.
H.usePaladinReferenceTalents("Protection")
H.fireEvent("ADDON_LOADED", "BigBiSList")
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", "Protection", "PR", "Enhance")
local w = addon:GetAccountDB().profile.window
w.width,w.height,w.inspectorVisible = 1160,740,false
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", false, true)
SlashCmdList.BIGBISLIST("")
H.settle()
assert(ui:GetSelection().tab=="Enhance" and ui.phaseButtons["raid-1"]:IsVisible())
ui.phaseButtons["raid-1"]:Click()
H.settle()

local states = {"00","01","10","11"}
local buttons = {new=ui.upgradesViewButton, top=ui.topThreeButton}
local function read()
    assert(ui:GetSelection().phase=="raid-1" and ui:GetSelection().tab=="By Slot")
    assert(ui.tabButtons.Enhance:IsVisible() and ui.slotPickerButton:IsVisible() and ui.statPriority:IsVisible())
    assert(buttons.new:IsVisible() and buttons.new.label:GetText()=="New this tier")
    assert(buttons.top:IsVisible() and buttons.top:IsEnabled() and buttons.top.label:GetText()=="Top 3")
    return (buttons.new.selected and "1" or "0") .. (buttons.top.selected and "1" or "0")
end
local function paths(source)
    local routes = {}
    for _,target in ipairs(states) do
        local steps = {}
        if source:sub(1,1)~=target:sub(1,1) then steps[#steps+1]="new" end
        if source:sub(2)~=target:sub(2) then steps[#steps+1]="top" end
        routes[target]=steps
    end
    return routes
end
local function play(source,action,token,setup)
    assert(read()==source)
    local x,y=source:match("(.)(.)")
    local goal=action=="new" and (1-x)..y or x..(1-y)
    local function sample(phase)
        local actual=read()
        if not setup and fault=="stale" and phase=="first" then actual=source end
        assert(actual==goal,table.concat({source,action,phase,goal,actual},"/"))
        if phase=="settled" then
            local count=0
            for _,entry in ipairs(assert(ui.renderModel).entries) do
                local item=entry.data
                if item and item.item_id then
                    if buttons.new.selected then assert(item.raidRoute and item.raidRoute.new,"old source leaked") end
                    if buttons.top.selected then assert(item.published_pick,"unranked item leaked") end
                    count=count+1
                end
            end
            assert(count>0,"empty raid projection")
        end
        if not setup then print(table.concat({"publication",source,action,phase,goal,actual,token},"\t")) end
    end
    buttons[action]:Click()
    local tick,first=H.tick,true
    H.tick=function()
        local activity=tick()
        sample(first and "first" or "intervening")
        first=false
        return activity
    end
    H.settle()
    H.tick=tick
    sample("settled")
    return read(),goal
end
for _,action in ipairs(paths(read())[origin]) do play(read(),action,nil,true) end
for index,action in ipairs({"new","top"}) do
    print("direct-start",origin,action,index)
    local actual,goal=play(origin,action)
    print("model","direct",origin,action,goal,actual)
    play(actual,action,nil,true)
end
dofile("tests/forever_transition_walk.lua")(origin,states,paths,play)
