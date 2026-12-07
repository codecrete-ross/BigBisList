-- Compile every packaged TOC entry without executing the addon.
local packageRoot = assert(arg[1])
for entry in io.lines(packageRoot .. "/BigBiSList_Camelot.toc") do
    local path = entry:match("^%s*(.-%.lua)%s*$")
    if path then assert(loadfile(packageRoot .. "/" .. path:gsub("\\", "/"))) end
end
