-- Dump the exact measured compiler's bytecode. Only the synthetic control runs.
local root, output = assert(arg[1]), assert(arg[2])
local control = arg[3] == "--control"
for index = control and 4 or 3, #arg do
    local member = arg[index]
    local compiled = assert(loadfile(root .. "/" .. member))
    local file = assert(io.open(output .. "/" .. member .. ".luac", "wb"))
    assert(file:write(string.dump(compiled)))
    assert(file:close())
    if control then compiled() end
end
