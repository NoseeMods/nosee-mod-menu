-- The few drawing functions menu.lua uses, on ViceHook's overlay. Sizes are in units: the screen is 1080 high.
local L = require("letters")
local Draw = {}
local sheet = vh.texture("letters.png")
local alpha, wide, asked = 1, 1920, -10000
local floor = math.floor

local function box(x, y, w, h, c)
    if w > 0 and h > 0 then
        local a = floor((c[4] or 1) * alpha * 255 + 0.5)
        vh.draw.rect(x / wide, y / 1080, w / wide, h / 1080, floor(c[1]) << 24 | floor(c[2]) << 16 | floor(c[3]) << 8 | a)
    end
end
Draw.rect = box

function Draw.begin_frame()
    local now = vh.ticks()
    if now - asked > 1000 then -- the window's shape, once a second
        asked = now
        local w, h = vh.screen()
        if w ~= nil and w > 0 and h > 0 then
            wide = 1080 * w / h
        end
    end
end

function Draw.end_frame() end

function Draw.set_alpha(a)
    alpha = a
end

-- The smallest letters that are big enough on a 1080 screen.
local function font_for(size)
    for _, f in ipairs(L.fonts) do
        if f.size >= size * 0.95 then
            return f
        end
    end
    return L.fonts[#L.fonts]
end

function Draw.cap_size(cap)
    local f = font_for(cap / 0.7)
    f = font_for(cap * f.size / f.cap)
    return cap * f.size / f.cap
end

function Draw.measure(text, size)
    local f = font_for(size)
    local w = 0
    for i = 1, #text do
        w = w + (f.glyphs[string.byte(text, i)] or f.glyphs[63])[6]
    end
    return w * size / f.size
end

local function part(p, top, x, y, w, h, a)
    vh.draw.image_part(sheet, p[1], top + p[2], p[3], p[4], x / wide, y / 1080, w / wide, h / 1080, a)
end

local function block(c)
    return L.colors[floor(c[1]) .. "," .. floor(c[2]) .. "," .. floor(c[3])] or 0
end

-- y is the top of the capitals.
function Draw.text(text, x, y, o)
    if sheet == nil then
        return
    end
    local f = font_for(o.size)
    local k, top, a = o.size / f.size, block(o.color), (o.color[4] or 1) * alpha
    y = y - f.cap_top * k
    for i = 1, #text do
        local code = string.byte(text, i)
        local g = f.glyphs[code] or f.glyphs[63]
        if code ~= 32 then
            part(g, top, x + g[5] * k, y, g[3] * k, g[4] * k, a)
        end
        x = x + g[6] * k
    end
end

function Draw.shape(name, x, y, w, h, c, heading)
    local p = L.shapes[name .. floor(heading or 0)]
    if p ~= nil and sheet ~= nil then
        part(p, block(c), x, y, w, h, (c[4] or 1) * alpha)
    end
end

function Draw.picture()
    return vh.texture("header.png")
end

function Draw.image(p, x, y, w, h)
    vh.draw.image(p, x / wide, y / 1080, w / wide, h / 1080, alpha)
end

return Draw
