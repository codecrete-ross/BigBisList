local function retained(flag)
    if flag then
        local copy = flag
        if not copy then return "impossible" end -- dominated copy
        return "present"
    end
    return "missing"
end

local function alias(flag, shouldChange)
    local function change()
        if shouldChange then flag = false end
    end
    if flag then
        coroutine.wrap(change)()
        if flag then return "retained" end -- captured through coroutine
    end
    return "changed"
end

local function result(flag, producer)
    if flag then
        local replacement = producer()
        if replacement then return "retained" end -- callee result
    end
    return "changed"
end

local function allocation()
    local value = {}
    if not value then return "impossible" end -- allocated table
    return "table"
end

local function enumeration(flag)
    if flag == "available" then
        if flag == "owned" then return "impossible" end -- mutually exclusive labels
        return "available"
    end
    if flag == "available" then return "impossible" end -- rejected label
    return flag
end

local function replaced(flag, nextValue)
    if flag == "available" then
        flag = nextValue
        if flag == "available" then return "kept" end -- unknown replacement
    end
    return "changed"
end

local function nilOrFalse(value)
    if value == nil then
        if value == false then return "impossible" end -- nil differs from false
        return "nil"
    end
    return "present"
end

assert(retained(true) == "present" and retained(false) == "missing")
assert(alias(true, true) == "changed" and alias(true, false) == "retained")
assert(result(true, function() return false end) == "changed")
assert(result(true, function() return true end) == "retained")
assert(allocation() == "table")
assert(enumeration("available") == "available" and enumeration("owned") == "owned")
assert(replaced("available", "available") == "kept" and replaced("available", "owned") == "changed")
assert(nilOrFalse(nil) == "nil" and nilOrFalse(false) == "present")
