-- Record actual settled prefixes from one origin, ending at every modeled state.
return function(origin, states, paths, play)
    local current, traversed, visited = origin, {}, {}
    local remaining = #states
    local function record()
        if visited[current] then return end
        visited[current] = true
        remaining = remaining - 1
        print(table.concat({"model", "pair", origin, table.concat(traversed, ","), current, current}, "\t"))
    end
    record()
    while remaining > 0 do
        local path
        local reachable = paths(current)
        for _, destination in ipairs(states) do
            if not visited[destination] then
                local candidate = reachable[destination]
                if candidate and (not path or #candidate < #path) then path = candidate end
            end
        end
        assert(path and #path > 0, "No continuation reaches every state from " .. origin)
        for _, action in ipairs(path) do
            local source, step = current, #traversed + 1
            print(table.concat({"walk-start", origin, source, action, step}, "\t"))
            local expected
            current, expected = play(source, action, step)
            assert(expected and expected == current)
            traversed[#traversed + 1] = action
            print(table.concat({"walk", origin, source, action, expected, current}, "\t"))
            record()
        end
    end
end
