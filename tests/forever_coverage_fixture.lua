-- Both interpreters must preserve the same results. The coverage runner also
-- reports the short-circuit conditions and the statements after the resume.
local function sample(a, b)
    local choice = a and b or false
    if a then a = false else a = true end; if b then b = false else b = true end
    local sum = 0
    for i = 1, 2 do sum = sum + i end
    for _, value in ipairs({3, 4}) do sum = sum + value end
    if true then sum = sum + 1 else error("constant branch executed") end
    local resumed = coroutine.yield(sum)
    if resumed == a then return choice end
    return b
end
for _, first in ipairs({true, false}) do
    for _, second in ipairs({true, false}) do
        local thread = coroutine.create(sample)
        local ok, initial = coroutine.resume(thread, first, second)
        assert(ok and initial == 11)
        local complete, result = coroutine.resume(thread, true)
        assert(complete and result == (first and not second or false))
        assert(coroutine.status(thread) == "dead")
    end
end

BigBiSList = {isForever = true, supportsLeveling = true}
local function choose(flag)
    return BigBiSList.isForever and flag or BigBiSList.supportsLeveling and 7
end
assert(choose(3) == 3 and choose(false) == 7)

local addon = BigBiSList
local function fromAlias(flag)
    return addon.isForever and flag or 7
end
assert(fromAlias(3) == 3 and fromAlias(false) == 7)

if true then
    assert(true)
else
    local function outer()
        return function()
            error("unreachable nested closure")
        end
    end
    outer()()
end

local function uncalled(flag)
    if flag then return "uncalled but created" end
end
assert(type(uncalled) == "function")

local function unreferenced()
    return "unused fixture closure"
end
assert(true)

if false then
    error("A literal false test took its excluded outcome")
end

local exactTable = {}
if not exactTable then error("A newly created table tested false") end -- table-allocation control
local cleared = "previous value"
cleared = nil
if cleared then error("A cleared register tested true") end
local numericZero = 0
if not numericZero then error("Zero tested false") end
local emptyString = ""
if not emptyString then error("The empty string tested false") end
local function exactClosure() return exactTable end
if not exactClosure then error("A newly created closure tested false") end -- closure-allocation control
assert(exactClosure() == exactTable)

local function chooseLiteral(useTable)
    local value = false
    if useTable then value = {} end
    if value then return true end -- literal bypass control
    return false
end
assert(chooseLiteral(true) and not chooseLiteral(false))

BigBiSList.ForeverGearRating = {score = 12}
local function heldRating()
    local rating = BigBiSList.ForeverGearRating
    if rating then return rating.score end -- retained flag register control
    return -1
end
assert(heldRating() == 12)

local function branchedRating(useRating)
    local rating = false
    if useRating then rating = BigBiSList.ForeverGearRating end
    if rating then return true end -- flag register bypass control
    return false
end
assert(branchedRating(true) and not branchedRating(false))
