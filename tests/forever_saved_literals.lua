-- Read the literal subset written by the client. Captures never enter
-- the Lua compiler, even in an isolated environment.
local escapes = {n="\n", r="\r", t="\t", a="\a", b="\b", f="\f", v="\v", ["\\"]="\\", ['"']='"', ["'"]="'"}
return function(path)
    local file = assert(io.open(path, "rb"))
    local s = file:read("*a")
    file:close()
    local pos = s:sub(1,3) == "\239\187\191" and 4 or 1
    local function peek()
        while true do
            pos = s:find("%S",pos) or #s+1
            if s:sub(pos,pos+1) ~= "--" then return s:sub(pos,pos) end
            pos = s:find("[\r\n]",pos+2) or #s+1
        end
    end
    local function need(char)
        assert(peek()==char, "Expected " .. char .. " at byte " .. pos)
        pos = pos+1
    end
    local function quoted(quote)
        pos = pos+1
        local pattern = "[" .. quote .. "\\]"
        local pieces = {}
        while true do
            local at = assert(s:find(pattern,pos), "Unterminated literal")
            pieces[#pieces+1] = s:sub(pos,at-1)
            pos = at+1
            if s:sub(at,at)==quote then return table.concat(pieces) end
            local byte = s:match("^%d%d?%d?",pos)
            if byte then
                pieces[#pieces+1] = string.char(tonumber(byte))
                pos = pos+#byte
            else
                local code = s:sub(pos,pos)
                if code=="\r" or code=="\n" then
                    if s:sub(pos,pos+1)=="\r\n" then pos=pos+1 end
                    pieces[#pieces+1] = "\n"
                else pieces[#pieces+1] = assert(escapes[code],"Unsupported string escape") end
                pos = pos+1
            end
        end
    end
    local function value(depth)
        assert(depth < 64, "Excessive nesting")
        local c = peek()
        if c=='"' or c=="'" then return quoted(c) end
        if c=="{" then
            pos = pos+1
            local t, nextIndex = {}, 1
            while peek()~="}" do
                local key
                if peek()=="[" then
                    pos = pos+1
                    key = value(depth+1)
                    need("]")
                    need("=")
                else
                    key, nextIndex = nextIndex, nextIndex+1
                end
                t[key] = value(depth+1)
                local sep = peek()
                if sep=="," or sep==";" then pos=pos+1 else break end
            end
            need("}")
            return t
        end
        local token = assert(s:match("^[%w+%.%-]+",pos),"Expected literal at byte " .. pos)
        pos = pos+#token
        if token=="true" then return true end
        if token=="false" then return false end
        if token=="nil" then return nil end
        return assert(tonumber(token),"Expected literal at byte " .. pos)
    end
    local values = {}
    while peek()~="" do
        local name = assert(s:match("^[%a_][%w_]*",pos),"Expected variable at byte " .. pos)
        pos = pos+#name
        need("=")
        values[name] = value(0)
    end
    return values
end
