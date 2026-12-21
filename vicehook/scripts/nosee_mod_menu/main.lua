-- Nosee Mod Menu on ViceHook. The menu itself is menu.lua, the same as for VISE: YOUR KEYS are at its top.
-- Here is only what it asks of VISE, answered by ViceHook.

local CODES = { PAUSE = 0x13, CAPSLOCK = 0x14, LSHIFT = 0xA0, RSHIFT = 0xA1, LCTRL = 0xA2, RCTRL = 0xA3,
    LALT = 0xA4, RALT = 0xA5, SEMICOLON = 0xBA, EQUALS = 0xBB, COMMA = 0xBC, MINUS = 0xBD, PERIOD = 0xBE, SLASH = 0xBF, GRAVE = 0xC0,
    LBRACKET = 0xDB, BACKSLASH = 0xDC, RBRACKET = 0xDD, APOSTROPHE = 0xDE }
-- ViceHook may say Shift, Ctrl and Alt without the side.
local EITHER = { LSHIFT = "0x10", LCTRL = "0x11", LALT = "0x12" }
local PAD = { VIEW = "back", DPAD_UP = "up", DPAD_DOWN = "down", DPAD_LEFT = "left", DPAD_RIGHT = "right" }
local names = {} -- VISE's name of a key -> ViceHook's
for k, code in pairs(CODES) do
    names[k] = string.format("0x%02X", code)
end

local input = {}
function input.is_down(key)
    if key == "MOUSE1" then -- any mouse button: the menu asks whether a control was moved by the mouse
        local m = vh.mouse()
        return m ~= nil and (m.left or m.right or m.middle)
    elseif string.sub(key, 1, 5) == "MOUSE" then
        return false -- mods on ViceHook do not see these, so they cannot be chosen
    end
    return vh.key_down(names[key] or key) or EITHER[key] ~= nil and vh.key_down(EITHER[key])
end

function input.pad_is_down(b)
    local p = vh.pad()
    if p == nil then
        return false
    elseif b == "LT" or b == "RT" then
        return p[string.lower(b)] > 0.35
    end
    return p[PAD[b] or string.lower(b)] == true
end

function input.pad_type()
    local p = vh.pad()
    return p ~= nil and (p.kind == "playstation" and "dualsense" or p.kind) or "none"
end

local function on_tick(fn)
    local last = vh.ticks()
    vh.on_frame(function()
        local now = vh.ticks()
        local dt = math.min((now - last) / 1000, 0.25)
        last = now
        fn(dt) -- also when the clock stood still: a drawing shows for one frame only
    end)
end

vise = {
    log = vh.log,
    on_tick = on_tick,
    input = input,
    storage = { get = vh.store.get, set = vh.store.set },
    -- The menu only calls PAD natives. ViceHook knows their types itself.
    native = { call = function(name, _, ...) return vh.native(name, ...) end },
    events = {
        on = function(name, fn) return vh.on(name, function(_, value) fn(value) end) end,
        emit = vh.emit,
    },
}

require("menu")
