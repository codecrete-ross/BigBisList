-- Lua's runtime and luac use the same parser/compiler. This path is useful on
-- hosts where the legacy standalone compiler cannot load its system DLLs.
assert(_VERSION == "Lua 5.1", "Lua 5.1 is required")
assert(arg[1], "Expected at least one Lua source file")
for _, path in ipairs(arg) do
    local chunk, message = loadfile(path)
    if not chunk then io.stderr:write(message, "\n"); os.exit(1) end
    -- Compile only: do not initialize the addon or invoke its game APIs.
end
print("Lua 5.1 compiled " .. #arg .. " source files")
