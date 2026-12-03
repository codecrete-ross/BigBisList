#include <windows.h>
#include <lua.h>
#include <lauxlib.h>

static LARGE_INTEGER origin;
static LARGE_INTEGER frequency;

static int elapsed(lua_State *state)
{
    LARGE_INTEGER now;
    if (!QueryPerformanceCounter(&now)) {
        return luaL_error(state, "Could not read the Windows performance counter");
    }
    lua_pushnumber(state, (lua_Number)(now.QuadPart - origin.QuadPart) / frequency.QuadPart);
    return 1;
}

__declspec(dllexport) int luaopen_bbl_replay_clock(lua_State *state)
{
    if (!QueryPerformanceFrequency(&frequency) || !QueryPerformanceCounter(&origin)) {
        return luaL_error(state, "Could not initialize the Windows performance counter");
    }
    lua_pushcfunction(state, elapsed);
    return 1;
}
