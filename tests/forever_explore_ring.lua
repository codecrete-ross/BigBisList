-- Substitute a seeded walk only after the existing direct origin controls.
local route = assert(arg[8])
arg[8] = nil
local original = dofile
function dofile(path)
    if path ~= "tests/forever_transition_walk.lua" then return original(path) end
    return function(origin, states, paths, play)
        local state, step = origin, 0
        for line in io.lines(route) do
            local start, action, target = line:match("^(%w+) (%w+) (%w+)$")
            assert(start == state and target, "Invalid generated walk")
            step = step + 1
            print("walk-start",origin,state,action,step)
            local actual, expected = play(state,action,step)
            assert(actual == target and expected == target, "Unexpected Ring destination")
            print("walk",origin,state,action,target,actual)
            state = actual
        end
        print("ring-complete",step,state)
    end
end
original("tests/replay_forever_wishlist_ring.lua")
