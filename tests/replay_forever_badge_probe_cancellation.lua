-- Diagnostic contract. The packaged job yields while a host exposure is recycled.
local H = dofile("tests/lua_ui_harness.lua")
GetTimePreciseSec = GetTime
debugprofilestop = function() return 0 end
H.loadForeverPackage(assert(arg[1]))

local addon = BigBiSList
local observer = addon.BadgeDiagnostics
local panel = CreateFrame("Frame", nil, UIParent)
local buttons = {CreateFrame("Button", nil, panel), CreateFrame("Button", nil, panel)}
for index, button in ipairs(buttons) do
    observer:Present(panel, "bags", button, "0:" .. index, "item:" .. (16000 + index))
    observer:RequestProbe(button)
end
local recycled, old = next(observer.pendingProbes)
local survivor = buttons[1] == recycled and buttons[2] or buttons[1]
local survivorExposure = assert(observer.rows[survivor])
observer:Schedule()
local job = assert(observer.scheduled)
local checkpoint, paused = job.checkpoint, false
job.checkpoint = function(...)
    if not paused then
        paused = true
        job.notBeforeFrame = GetTime()
        coroutine.yield()
    end
    return checkpoint(...)
end
H.tick()
assert(paused and observer.activeProbes[recycled] == old, "The visibility job did not park on its first row")

local replacement = observer:Present(panel, "bags", recycled, old.source, "item:16003")
observer:RequestProbe(recycled)
-- Untracked host rows can be released in the same layout while this batch sleeps.
for index = 1, 64 do observer:ClearProbe(CreateFrame("Button", nil, panel)) end
H.now = H.now + 1/60
H.settle()

assert(#H.errors == 0, "The visibility probe failed after a recycled row: " .. table.concat(H.errors, "\n"))
assert(observer.rows[recycled] == replacement and old.data.endedBy == "rebound",
    "The parked probe replaced the new exposure")
assert(replacement.data.item == 16003 and replacement.data.outcome == "missingWidget"
    and survivorExposure.data.outcome == "missingWidget", "A current exposure missed its diagnostic probe")
assert(not observer.activeProbes and not observer.scheduled and not next(observer.pendingProbes),
    "The visibility probe kept recurring work after settlement")
print("badge-probe-cancellation\trecycled-and-two-current-exposures-verified")
