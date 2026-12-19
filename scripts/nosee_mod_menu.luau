-- Nosee Mod Menu 1.2: one panel for all Nosee mods (GTA VI 1.0.2.1, VISE 0.6.2).
--
-- DELETE opens and closes it. Arrows move and change, Enter chooses, Backspace goes back.
-- The header is the picture scripts\nosee_mod_menu\header.png (4:1, 880 x 220); without it the name is written.
--
-- A mod needs no file of this menu. It only talks over the VISE event bus, and works the same when the menu is missing:
--   menu -> mod  "nosee:hello"  { v = 1 }                      answer with your page
--   mod -> menu  "nosee:page"   { id, title, order, items }    order: lower is higher up; parent = the id of the page above it
--   menu -> mod  "nosee:set"    { page, item, value }          something was changed or chosen
--   mod -> menu  "nosee:value"  { page, item, value | label }  something changed by itself
--   menu -> all  "nosee:open"   true / false                   a mod that uses the arrow keys pauses meanwhile
-- An item is { id, type, label, help } and, by type:
--   "toggle" value = true/false      "choice" options = { "A", "B" }, value = 1
--   "slider" value, min, max, step, unit      "info" only a line of text
--   "action" nothing more; confirm = true asks for a second Enter
--   "key"    value = "B", a key name of vise.input. The player chooses the row and presses the key they want.
--            shared = true: it works in a place of its own, so another mod may use the same key
--   "page"   id = the id of a page that has this one as its parent
-- needs = "id" of a toggle on the same page: the row is dimmed while that one is off. A slider with off = true shows "Off" at 0.
-- A page may carry version = "1.2". When the list on GitHub has a newer one for its id, the menu says so. The list is read once per
-- game start by plugins\nosee_mod_menu.asi ("nosee:check" -> "nosee:versions"); without the plugin nothing is looked up.
-- title, label, help and options may be a text, or { en = "...", tr = "..." }.
--
-- Written in the subset shared by Luau and plain Lua, so it can be tested outside the game.

local Draw = require("ui_kit_draw")

local VERSION = "1.2"
local HEADER = "nosee_mod_menu/header.png" -- below scripts\
local MENU_KEY = "DELETE"
local LANGS = { "en", "tr" } -- the first one is the default
local STORE = "settings"
local HOME = "github.com/NoseeMods/nosee-mod-menu"

local X, Y, W = 44, 44, 440 -- UI units: the screen is 1080 high
local HEAD_H, TITLE_H, ROW_H, ROWS = 110, 38, 42, 7 -- few rows: all scripts together may draw 400 pieces a frame, and a letter is one
local PAD = 18
local FADE = 0.12
local REPEAT_AFTER, REPEAT_EVERY = 0.38, 0.085
local LISTEN_FOR = 8.0 -- seconds it waits for a key
local CHECK_AFTER, CHECK_FOR = 10.0, 40.0 -- seconds after the start, and how long an answer is waited for
local SURE_FOR = 3.0 -- seconds for the second Enter

-- The keys that can be given to a mod. Enter, Backspace, Escape, the arrows and the left mouse button stay out.
-- Right Alt stands before left Ctrl: on many keyboards it presses both.
local CHOICE = {}
do
    for i = 0, 25 do
        CHOICE[#CHOICE + 1] = string.char(65 + i)
    end
    for i = 0, 9 do
        CHOICE[#CHOICE + 1] = tostring(i)
    end
    for i = 1, 12 do
        CHOICE[#CHOICE + 1] = "F" .. i
    end
    for i = 0, 9 do
        CHOICE[#CHOICE + 1] = "NUMPAD" .. i
    end
    for _, k in ipairs({ "INSERT", "DELETE", "HOME", "END", "PAGEUP", "PAGEDOWN", "TAB", "CAPSLOCK", "SPACE", "PAUSE", "LSHIFT", "RSHIFT",
        "RALT", "LALT", "RCTRL", "LCTRL", "MULTIPLY", "ADD", "SUBTRACT", "DECIMAL", "DIVIDE", "SEMICOLON", "EQUALS", "COMMA", "MINUS",
        "PERIOD", "SLASH", "GRAVE", "LBRACKET", "BACKSLASH", "RBRACKET", "APOSTROPHE", "MOUSE2", "MOUSE3", "MOUSE4", "MOUSE5" }) do
        CHOICE[#CHOICE + 1] = k
    end
end
local KEY_NAMES = { CAPSLOCK = "Caps Lock", CAPS = "Caps Lock", PAGEUP = "Page Up", PAGEDOWN = "Page Down", LSHIFT = "Left Shift",
    RSHIFT = "Right Shift", LCTRL = "Left Ctrl", RCTRL = "Right Ctrl", LALT = "Left Alt", RALT = "Right Alt", MULTIPLY = "Num *",
    ADD = "Num +", SUBTRACT = "Num -", DECIMAL = "Num .", DIVIDE = "Num /", MOUSE2 = "Right mouse", MOUSE3 = "Middle mouse",
    MOUSE4 = "Mouse 4", MOUSE5 = "Mouse 5" }

local function key_name(k)
    return KEY_NAMES[k] or string.match(k, "^NUMPAD(%d)$") and "Num " .. string.sub(k, 7) or k
end

-- The colours of the header picture.
local WHITE = { 249, 249, 249, 1 }
local INK = { 38, 16, 58, 1 }
local PINK = { 226, 134, 210, 1 }
local YELLOW = { 255, 205, 60, 1 } -- an update
local PURPLE = { 144, 88, 192, 1 }
local PANEL = { 50, 27, 76, 0.94 }
local BAR = { 33, 16, 52, 0.97 }
local MUTED = { 194, 170, 214, 1 }
local OFF = { 112, 80, 146, 1 }

-- The game's actions on the menu's keys: phone, radar, character wheel, HUD, headlight, wheel menu, jump, enter and
-- leave a vehicle, reload, talk, context, next and previous weapon, interact, radio.
local BLOCK = { 0x4CF871D0, 0x0F39B3D4, 0x972F8D1E, 0xE8342FF2, 0x580C4473, 0xF1301666, 0xAC4BD4F1, 0xD9D0E1C0, 0xCEFD9220,
    0xFEFAB9B4, 0xE30CD707, 0x7DCA9C75, 0xB73BCA77, 0xF19BE385, 0xD0842EDF, 0xF78D7337, 0xF6BB7378, 0x424BD2D2, 0x22E0F7E7,
    0x9785CE13 }

local WORDS = {
    tr = { main = "Modlar", own = "Menü ayarları", lang = "Dil", key = "Menü tuşu", none = "Nosee modu bulunamadı",
        on = "Açık", off = "Kapalı", pick = "Seç", change = "Değiştir", back = "Geri", version = "Sürüm",
        lang_help = "Menünün ve modların dili.", key_help = "Enter'a bas, sonra menüyü açacak tuşa bas.",
        listen = "Bir tuşa bas", listen_help = "İstediğin tuşa bas. Backspace vazgeçer.", taken = "Bu tuş kullanılıyor: ",
        cancel = "Vazgeç", reset = "Varsayılana dön", reset_help = "Yalnız menünün kendi ayarları sıfırlanır.", sure = "Emin misin? Yine Enter",
        new = "Güncelleme var", fresh = "Güncel", new_for = "Yeni sürüm: ", get = "İndir: ", check = "Güncellemeleri denetle",
        check_help = "Oyun açılınca GitHub'daki sürüm listesine bir kez bakar.",
        none_help = "Nosee modlarını scripts klasörüne kur." },
    en = { main = "Mods", own = "Menu settings", lang = "Language", key = "Menu key", none = "No Nosee mod found",
        on = "On", off = "Off", pick = "Select", change = "Change", back = "Back", version = "Version",
        lang_help = "The language of the menu and the mods.", key_help = "Press Enter, then the key that should open the menu.",
        listen = "Press a key", listen_help = "Press the key you want. Backspace cancels.", taken = "This key is already used: ",
        cancel = "Cancel", reset = "Reset to defaults", reset_help = "Only the menu's own settings are reset.", sure = "Sure? Enter again",
        new = "Update available", fresh = "Up to date", new_for = "New version: ", get = "Download: ", check = "Check for updates",
        check_help = "Reads the version list on GitHub once per game start.",
        none_help = "Install Nosee mods into the scripts folder." },
}

local cfg = { key = MENU_KEY, lang = 1, check = true }
local newest = {} -- page id, or "menu" -> { version, address }: what GitHub has
local checked, next_check = false, CHECK_AFTER
local pages = {} -- id -> page
local order = {} -- the pages, sorted
local open, alpha = false, 0
local clock, said_hello = 0, -100
local at = { page = nil, row = 1, top = 1 } -- page nil: the list of mods
local places = {} -- page -> { row, top }: where you were before you went deeper
local listen = nil -- while a key is asked for: { item, page, till, held, note }
local sure = nil -- { page, id, till }: an action that waits for the second Enter
local keys = {} -- key -> seconds until it repeats
local toggle_down, release = false, false
local said = {}
local header, header_tried = nil, false

local function log(s)
    vise.log("[nosee_mod_menu] " .. s)
end

local function once(key, s)
    if not said[key] then
        said[key] = true
        log(s)
    end
end

do
    local ok, v = pcall(vise.storage.get, STORE)
    if ok and type(v) == "table" then
        if type(v.key) == "string" and v.key ~= "" then
            cfg.key = v.key
        end
        if type(v.lang) == "number" and LANGS[v.lang] ~= nil then
            cfg.lang = v.lang
        end
        if type(v.check) == "boolean" then
            cfg.check = v.check
        end
    end
end

local function words()
    return WORDS[LANGS[cfg.lang]]
end

local function down(key)
    local ok, v = pcall(vise.input.is_down, key)
    return ok and v == true
end

-- A text in the menu's language.
local function tell(t)
    if type(t) == "table" then
        t = t[LANGS[cfg.lang]] or t.en or t.tr
    end
    return type(t) == "string" and t or ""
end

local function clamp(v, lo, hi)
    return math.max(lo, math.min(hi, v))
end

---------------------------------------------------------------------------
-- Text. The game's font has no capitals for some letters: the plain letter is drawn and the mark added to it.
---------------------------------------------------------------------------

local MARKED = {
    [0xC7] = { "C", "under" }, [0xE7] = { "C", "under" }, [0x15E] = { "S", "under" }, [0x15F] = { "S", "under" },
    [0x11E] = { "G", "bar" }, [0x11F] = { "G", "bar" }, [0x130] = { "I", "dot" }, [0x131] = { "I" },
    [0xD6] = { "O", "dots" }, [0xF6] = { "O", "dots" }, [0xDC] = { "U", "dots" }, [0xFC] = { "U", "dots" },
    [0xC4] = { "A", "dots" }, [0xE4] = { "A", "dots" },
}

-- Laid out once and kept: the same texts are drawn every frame.
local laid, laid_n = {}, 0

local function lay(text, cap, max)
    local turkish = LANGS[cfg.lang] == "tr"
    local key = text .. "|" .. cap .. "|" .. (max or 0) .. (turkish and "t" or "")
    local l = laid[key]
    if l ~= nil then
        return l
    end
    local size = Draw.cap_size(cap, "condensed")
    local letters, marks = {}, {}
    local i = 1
    while i <= #text do
        local b = string.byte(text, i)
        local n = (b >= 0xF0 and 4) or (b >= 0xE0 and 3) or (b >= 0xC0 and 2) or 1
        local ch = string.sub(text, i, i + n - 1)
        if ch == "i" and turkish then
            ch = "I"
            marks[#marks + 1] = { #letters + 1, "dot" }
        elseif n == 1 then
            ch = string.upper(ch)
        elseif n == 2 and #ch == 2 then
            local m = MARKED[(b - 0xC0) * 64 + string.byte(ch, 2) - 0x80]
            if m ~= nil then
                ch = m[1]
                if m[2] ~= nil then
                    marks[#marks + 1] = { #letters + 1, m[2] }
                end
            end
        end
        letters[#letters + 1] = ch
        i = i + n
    end
    if max ~= nil and Draw.measure(table.concat(letters), size, "condensed") > max then
        while #letters > 1 and Draw.measure(table.concat(letters) .. "...", size, "condensed") > max do
            table.remove(letters)
        end
        letters[#letters + 1] = "..."
    end
    l = { size = size, text = table.concat(letters), marks = {} }
    l.w = Draw.measure(l.text, size, "condensed")
    for _, m in ipairs(marks) do
        if letters[m[1]] ~= nil and letters[m[1]] ~= "..." then
            local before = Draw.measure(table.concat(letters, "", 1, m[1] - 1), size, "condensed")
            l.marks[#l.marks + 1] = { before + Draw.measure(letters[m[1]], size, "condensed") / 2, m[2] }
        end
    end
    if laid_n > 400 then
        laid, laid_n = {}, 0
    end
    laid[key], laid_n = l, laid_n + 1
    return l
end

-- One line of capitals with its middle at `mid`. Returns its width.
local function line(text, x, mid, cap, color, align, max)
    local l = lay(text, cap, max)
    if align == "right" then
        x = x - l.w
    elseif align == "center" then
        x = x - l.w / 2
    end
    local y, t = mid - cap / 2, math.max(2, cap * 0.13)
    Draw.text(l.text, x, y, { size = l.size, face = "condensed", color = color, capline = true })
    for _, m in ipairs(l.marks) do
        local c, top = x + m[1], y - t * 1.9
        if m[2] == "under" then
            Draw.rect(c - t / 2, y + cap, t, t * 1.8, color)
        elseif m[2] == "bar" then
            Draw.rect(c - t * 1.4, top, t * 2.8, t, color)
        elseif m[2] == "dots" then
            Draw.rect(c - t * 1.5, top, t, t, color)
            Draw.rect(c + t * 0.5, top, t, t, color)
        else
            Draw.rect(c - t / 2, top, t, t, color)
        end
    end
    return l.w
end

-- The text in lines no wider than `max`, kept as well.
local wrapped, wrapped_n = {}, 0
local function wrap(text, cap, max)
    local key = cfg.lang .. text
    if wrapped[key] ~= nil then
        return wrapped[key]
    end
    local list, now = {}, ""
    for word in string.gmatch(text, "%S+") do
        local longer = now == "" and word or now .. " " .. word
        if now ~= "" and lay(longer, cap).w > max then
            list[#list + 1] = now
            now = word
        else
            now = longer
        end
    end
    if now ~= "" then
        list[#list + 1] = now
    end
    if wrapped_n > 100 then
        wrapped, wrapped_n = {}, 0
    end
    wrapped[key], wrapped_n = list, wrapped_n + 1
    return list
end

---------------------------------------------------------------------------
-- What is in the menu
---------------------------------------------------------------------------

local TYPES = { toggle = true, choice = true, slider = true, action = true, info = true, key = true, page = true }

local function good(item)
    if type(item) ~= "table" or type(item.id) ~= "string" or not TYPES[item.type] or tell(item.label) == "" then
        return false
    end
    if item.type == "toggle" then
        item.value = item.value == true
    elseif item.type == "choice" then
        if type(item.options) ~= "table" or #item.options == 0 then
            return false
        end
        item.value = clamp(math.floor(tonumber(item.value) or 1), 1, #item.options)
    elseif item.type == "slider" then
        item.min, item.max = tonumber(item.min) or 0, tonumber(item.max) or 100
        item.step = math.abs(tonumber(item.step) or 1)
        if item.max <= item.min or item.step == 0 then
            return false
        end
        item.value = clamp(tonumber(item.value) or item.min, item.min, item.max)
    elseif item.type == "key" and (type(item.value) ~= "string" or item.value == "") then
        return false
    end
    return true
end

local function sort_pages()
    order = {}
    for _, p in pairs(pages) do
        order[#order + 1] = p
    end
    table.sort(order, function(a, b)
        if a.order ~= b.order then
            return a.order < b.order
        end
        return a.id < b.id
    end)
end

-- Is version a newer than b? "1.10" is newer than "1.9".
local function newer(a, b)
    local x, y = string.gmatch(a, "%d+"), string.gmatch(b, "%d+")
    while true do
        local p, q = x(), y()
        if p == nil and q == nil then
            return false
        end
        p, q = tonumber(p or 0), tonumber(q or 0)
        if p ~= q then
            return p > q
        end
    end
end

-- { version, address } of an update, or nil.
local function update_of(id, version)
    local n = cfg.check and newest[id] or nil
    return n ~= nil and type(version) == "string" and newer(n.version, version) and n or nil
end

-- What the bar of a page says about its version: the text, and whether it is an update.
local function version_text(id, version)
    if type(version) ~= "string" then
        return nil, false
    end
    local n = update_of(id, version)
    if n ~= nil then
        return version .. " > " .. n.version, true
    end
    return version .. (cfg.check and newest[id] ~= nil and "  " .. words().fresh or ""), false
end

-- The rows of a page: its items, and an update above them.
local function refresh(p)
    p.update = update_of(p.id, p.version)
    p.list = p.items
    if p.update ~= nil then
        local w = words()
        p.list = { { id = "update", type = "info", hot = true, label = w.new, right = p.version .. " > " .. p.update.version, help = w.get .. p.update.address } }
        for _, item in ipairs(p.items) do
            p.list[#p.list + 1] = item
        end
    end
end

local function refresh_all()
    for _, p in pairs(pages) do
        refresh(p)
    end
end

local function own_items()
    local w = words()
    local update = update_of("menu", VERSION)
    return {
        { id = "lang", type = "choice", label = w.lang, help = w.lang_help, options = { "English", "Türkçe" }, value = cfg.lang },
        { id = "key", type = "key", label = w.key, help = w.key_help, value = cfg.key },
        { id = "check", type = "toggle", label = w.check, help = w.check_help, value = cfg.check },
        { id = "reset", type = "action", label = w.reset, help = w.reset_help, confirm = true },
        { id = "version", type = "info", hot = update ~= nil, label = update ~= nil and w.new or w.version, right = update ~= nil and VERSION .. " > " .. update.version or VERSION,
            help = update ~= nil and w.get .. update.address or HOME },
    }
end

-- The rows on the screen now.
local function rows()
    if at.page == "own" then
        return own_items()
    end
    local p = at.page ~= nil and pages[at.page] or nil
    if p ~= nil then
        return p.list
    end
    at.page = nil
    local w, list = words(), {}
    for _, q in ipairs(order) do
        if q.parent == nil or pages[q.parent] == nil then
            list[#list + 1] = { id = q.id, type = "page", label = q.title, help = q.update ~= nil and words().new_for .. q.update.version or q.help, hot = q.update ~= nil }
        end
    end
    if #list == 0 then
        list[1] = { id = "none", type = "info", label = w.none, help = w.none_help }
    end
    list[#list + 1] = { id = "own", type = "page", label = w.own, hot = update_of("menu", VERSION) ~= nil }
    return list
end

local function title()
    if at.page == "own" then
        return words().own
    end
    local p = at.page ~= nil and pages[at.page] or nil
    return p ~= nil and tell(p.title) or words().main
end

local function changed(item)
    if at.page == "own" then
        if item.id == "reset" then
            cfg.key, cfg.lang, cfg.check = MENU_KEY, 1, true
        else
            cfg[item.id] = item.value
        end
        pcall(vise.storage.set, STORE, { key = cfg.key, lang = cfg.lang, check = cfg.check })
        refresh_all()
        return
    end
    vise.events.emit("nosee:set", { page = at.page, item = item.id, value = item.value })
end

local function go(page)
    places[at.page or "main"] = { at.row, at.top }
    at.page, at.row, at.top = page, 1, 1
end

local function go_back()
    local p = at.page ~= "own" and pages[at.page] or nil
    at.page = p ~= nil and p.parent ~= nil and pages[p.parent] ~= nil and p.parent or nil
    local was = places[at.page or "main"] or { 1, 1 }
    at.row, at.top = was[1], was[2]
end

-- Who uses this key already, or nil.
local function user_of(key, page, id, shared)
    if key == cfg.key and not (page == "own" and id == "key") then
        return words().key
    end
    for _, p in pairs(pages) do
        for _, item in ipairs(p.items) do
            if item.type == "key" and item.value == key and not (p.id == page and item.id == id)
                and (p.id == page or not (shared or item.shared)) then
                return tell(p.title)
            end
        end
    end
    return nil
end

local function choose(item)
    if item.type == "page" then
        if item.id == "own" or pages[item.id] ~= nil then
            go(item.id)
        end
    elseif item.type == "key" then
        listen = { item = item, page = at.page, till = clock + LISTEN_FOR, held = {} }
        for _, k in ipairs(CHOICE) do
            listen.held[k] = down(k) -- down since before: not meant
        end
    elseif item.type == "toggle" then
        item.value = not item.value
        changed(item)
    elseif item.type == "choice" then
        item.value = item.value % #item.options + 1
        changed(item)
    elseif item.type == "action" then
        if item.confirm and not (sure ~= nil and sure.page == at.page and sure.id == item.id and clock < sure.till) then
            sure = { page = at.page, id = item.id, till = clock + SURE_FOR }
            return
        end
        sure = nil
        item.flash = clock + 0.25
        changed(item)
    end
end

local function adjust(item, d)
    if item.type == "toggle" then
        if item.value ~= (d > 0) then
            item.value = d > 0
            changed(item)
        end
    elseif item.type == "choice" then
        item.value = (item.value - 1 + d) % #item.options + 1
        changed(item)
    elseif item.type == "slider" then
        local v = item.min + math.floor((item.value - item.min) / item.step + d + 0.5) * item.step
        v = clamp(math.floor(v * 1000 + 0.5) / 1000, item.min, item.max)
        if v ~= item.value then
            item.value = v
            changed(item)
        end
    end
end

vise.events.on("nosee:page", function(p)
    if type(p) ~= "table" or type(p.id) ~= "string" or p.id == "own" or tell(p.title) == "" or type(p.items) ~= "table" then
        return once("badpage", "a page without id, title or items was left out")
    end
    local items = {}
    for _, item in ipairs(p.items) do
        if good(item) then
            items[#items + 1] = item
        else
            once("bad" .. p.id, "page " .. p.id .. ": an item was left out")
        end
    end
    pages[p.id] = { id = p.id, parent = type(p.parent) == "string" and p.parent ~= p.id and p.parent or nil, title = p.title, help = p.help, order = tonumber(p.order) or 100, items = items, seen = clock,
        version = type(p.version) == "string" and p.version or nil }
    refresh(pages[p.id])
    once("page" .. p.id, "page " .. p.id .. ", " .. #items .. " items")
    sort_pages()
end)

vise.events.on("nosee:value", function(v)
    local p = type(v) == "table" and pages[v.page] or nil
    if p == nil then
        return
    end
    for _, item in ipairs(p.items) do
        if item.id == v.item then
            if v.value ~= nil then
                item.value = v.value
                good(item)
            end
            if tell(v.label) ~= "" then
                item.label = v.label
            end
        end
    end
end)

vise.events.on("nosee:versions", function(v)
    if checked or type(v) ~= "table" then
        return
    end
    checked = true
    if v.s ~= 0 or type(v.t) ~= "string" then
        return log("the version list could not be read")
    end
    for id, version, address in string.gmatch(v.t, "([%w_]+) (%d[%d%.]*) ([%w%./_%-]+);") do
        newest[id] = { version = version, address = address }
    end
    refresh_all()
    for id, p in pairs(pages) do
        if p.update ~= nil then
            log("update: " .. id .. " " .. p.version .. " -> " .. p.update.version)
        end
    end
end)

local function hello()
    said_hello = clock
    vise.events.emit("nosee:hello", { v = 1 })
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------

local function arrow(x, mid, heading, color)
    Draw.shape("arrow", x - 7, mid - 7, 14, 14, color, heading)
end

-- Is the row without effect now, because a toggle that it needs is off?
local function idle(item, list)
    local needs, steps = item.needs, 0
    while needs ~= nil and steps < 4 do
        local above = nil
        for _, other in ipairs(list) do
            if other.id == needs then
                above = other
            end
        end
        if above == nil then
            return false
        elseif above.value == false then
            return true
        end
        needs, steps = above.needs, steps + 1
    end
    return false
end

local function draw_value(item, right, mid, chosen)
    local ink = chosen and INK or WHITE
    if item.type == "toggle" then
        local w, h = 44, 20
        local x = right - w
        Draw.rect(x, mid - h / 2, w, h, item.value and (chosen and INK or PINK) or OFF)
        Draw.rect(item.value and x + w - h + 3 or x + 3, mid - h / 2 + 3, h - 6, h - 6, item.value and not chosen and INK or WHITE)
        return w
    elseif item.type == "choice" then
        local l = lay(tell(item.options[item.value]), 15, 150)
        if chosen then
            arrow(right - 6, mid, 0, ink)
            arrow(right - l.w - 32, mid, 180, ink)
            line(tell(item.options[item.value]), right - 19, mid, 15, ink, "right", 150)
            return l.w + 40
        end
        line(tell(item.options[item.value]), right, mid, 15, PINK, "right", 150)
        return l.w
    elseif item.type == "slider" then
        local w, h = 110, 6
        local share = (item.value - item.min) / (item.max - item.min)
        local form = item.step < 1 and "%.1f" or "%.0f"
        local space = math.max(54, lay(string.format(form, item.max) .. tell(item.unit), 15).w + 14)
        line(item.off and item.value == 0 and words().off or string.format(form, item.value) .. tell(item.unit), right, mid, 15, ink, "right")
        local x = right - space - w
        Draw.rect(x, mid - h / 2, w, h, OFF)
        Draw.rect(x, mid - h / 2, w * share, h, chosen and INK or PINK)
        Draw.rect(x + w * share - 3, mid - 8, 6, 16, ink)
        return w + space
    elseif item.type == "key" then
        if listen ~= nil and chosen then
            return line(words().listen, right, mid, 15, INK, "right")
        end
        local name = key_name(item.value)
        local w = math.max(30, lay(name, 14).w + 18)
        Draw.rect(right - w, mid - 13, w, 26, chosen and INK or OFF)
        line(name, right - w / 2, mid, 14, WHITE, "center")
        return w
    elseif item.type == "action" and chosen and sure ~= nil and sure.page == at.page and sure.id == item.id and clock < sure.till then
        return line(words().sure, right, mid, 13, INK, "right")
    elseif item.type == "page" then
        Draw.shape("chevron_right", right - 16, mid - 9, 18, 18, ink)
        if item.hot then
            Draw.rect(right - 50, mid - 12, 24, 24, chosen and INK or YELLOW)
            Draw.shape("arrow", right - 46, mid - 8, 16, 16, chosen and YELLOW or INK, 90)
            return 60 + line(words().new, right - 58, mid, 11, chosen and INK or YELLOW, "right")
        end
        return 18
    elseif item.right ~= nil then
        return line(item.right, right, mid, 15, chosen and INK or item.hot and YELLOW or MUTED, "right")
    end
    return 0
end

local function key_hint(x, mid, key, what)
    local w = math.max(22, lay(key, 11).w + 12)
    Draw.rect(x, mid - 10, w, 20, WHITE)
    line(key, x + w / 2, mid, 11, INK, "center")
    return x + w + 7 + line(what, x + w + 7, mid, 12, MUTED) + 16
end

local function draw(dt)
    local list, w = rows(), words()
    Draw.begin_frame(dt)
    Draw.set_alpha(alpha)
    local y = Y - (1 - alpha) * 14
    if not header_tried then
        header_tried = true
        header = Draw.picture(HEADER, "nosee_mod_menu_header")
    end
    if header ~= nil then
        Draw.image(header, X, y, W, HEAD_H)
    else
        Draw.rect(X, y, W, HEAD_H, PURPLE)
        Draw.shape("fade_right", X, y, W, HEAD_H, { 226, 134, 210, 0.7 })
        line("Nosee Mod Menu", X + W / 2, y + HEAD_H / 2, 34, WHITE, "center")
    end
    y = y + HEAD_H
    Draw.rect(X, y, W, TITLE_H, BAR)
    Draw.rect(X, y, W, 2, PINK)
    local tw = line(title(), X + PAD, y + TITLE_H / 2 + 1, 15, PINK, nil, W - 220)
    local p = pages[at.page or ""]
    local version, update = version_text(at.page == "own" and "menu" or at.page, at.page == "own" and VERSION or p ~= nil and p.version or nil)
    if version ~= nil then
        line(version, X + PAD + tw + 14, y + TITLE_H / 2 + 1, 12, update and YELLOW or MUTED)
    end
    line(at.row .. " / " .. #list, X + W - PAD, y + TITLE_H / 2 + 1, 13, MUTED, "right")
    y = y + TITLE_H
    local shown = math.min(#list, ROWS)
    Draw.rect(X, y, W, shown * ROW_H, PANEL)
    for i = 0, shown - 1 do
        local n = at.top + i
        local item = list[n]
        if item ~= nil then
            local top, chosen = y + i * ROW_H, n == at.row
            if chosen then
                Draw.rect(X, top, W, ROW_H, item.flash ~= nil and item.flash > clock and WHITE or PINK)
            end
            local used = draw_value(item, X + W - PAD, top + ROW_H / 2, chosen)
            line(tell(item.label), X + PAD, top + ROW_H / 2, 16, chosen and INK or item.hot and item.type == "info" and YELLOW or (item.type == "info" or idle(item, list)) and MUTED or WHITE, nil,
                W - PAD * 2 - used - (used > 0 and 14 or 0))
        end
    end
    if #list > ROWS then
        local h = shown * ROW_H
        Draw.rect(X + W - 4, y + h * (at.top - 1) / #list, 3, h * ROWS / #list, MUTED)
    end
    y = y + shown * ROW_H
    local item = list[at.row]
    local help = item ~= nil and tell(item.help) or ""
    if listen ~= nil then
        help = listen.note or w.listen_help
    end
    if help ~= "" then
        local lines = wrap(help, 13, W - PAD * 2)
        local count = math.min(#lines, 2)
        local h = count * 22 + 18
        Draw.rect(X, y, W, h, BAR)
        for i = 1, count do
            line(lines[i], X + PAD, y + 9 + i * 22 - 11, 13, WHITE)
        end
        y = y + h
    end
    Draw.rect(X, y, W, 36, BAR)
    Draw.rect(X, y, W, 1, OFF)
    if listen ~= nil then
        key_hint(X + PAD, y + 18, "Backspace", w.cancel)
        Draw.set_alpha(1)
        return Draw.end_frame()
    end
    local x = key_hint(X + PAD, y + 18, "Enter", w.pick)
    if item ~= nil and (item.type == "choice" or item.type == "slider" or item.type == "toggle") then
        Draw.rect(x, y + 8, 40, 20, WHITE)
        arrow(x + 11, y + 18, 180, INK)
        arrow(x + 29, y + 18, 0, INK)
        x = x + 47 + line(w.change, x + 47, y + 18, 12, MUTED) + 16
    end
    key_hint(x, y + 18, "Backspace", w.back)
    Draw.set_alpha(1)
    Draw.end_frame()
end

---------------------------------------------------------------------------
-- Keys
---------------------------------------------------------------------------

-- True when the key goes down, and again while it is held when it repeats.
local function pressed(key, dt, repeats)
    if not down(key) then
        keys[key] = nil
        return false
    end
    if keys[key] == nil then
        keys[key] = REPEAT_AFTER
        return true
    end
    keys[key] = keys[key] - dt
    if repeats and keys[key] <= 0 then
        keys[key] = REPEAT_EVERY
        return true
    end
    return false
end

local USED = { "UP", "DOWN", "LEFT", "RIGHT", "RETURN", "BACK" }

local function set_open(on)
    open, listen, sure = on, nil, nil
    vise.events.emit("nosee:open", on)
    if on then
        for _, k in ipairs(USED) do
            keys[k] = down(k) and 1e9 or nil -- held since before: not for the menu
        end
        hello()
    else
        release = true
    end
end

-- A row asked for a key: the first one that goes down is it.
local function listening()
    if down("BACK") or clock > listen.till then
        keys.BACK = 1e9
        listen = nil
        return
    end
    for _, k in ipairs(CHOICE) do
        local now = down(k)
        if now and not listen.held[k] then
            local item, user = listen.item, user_of(k, listen.page, listen.item.id, listen.item.shared)
            if user ~= nil then
                listen.note, listen.till = words().taken .. user, clock + LISTEN_FOR
                listen.held[k] = true
                return
            end
            item.value = k
            listen = nil
            toggle_down = true -- when it is the menu's own key: this press does not close it
            changed(item)
            return
        end
        listen.held[k] = now
    end
end

local function steer(dt)
    local list = rows()
    at.row = clamp(at.row, 1, #list)
    if pressed("UP", dt, true) then
        at.row = (at.row - 2) % #list + 1
    end
    if pressed("DOWN", dt, true) then
        at.row = at.row % #list + 1
    end
    local item = list[at.row]
    if pressed("LEFT", dt, item.type == "slider") then
        adjust(item, -1)
    end
    if pressed("RIGHT", dt, item.type == "slider") then
        adjust(item, 1)
    end
    if pressed("RETURN", dt, false) then
        choose(item)
    elseif pressed("BACK", dt, false) then
        if at.page ~= nil then
            go_back()
        else
            set_open(false)
        end
    end
    at.row = clamp(at.row, 1, #rows())
    at.top = clamp(at.top, math.max(1, at.row - ROWS + 1), at.row)
end

local function block()
    for _, h in ipairs(BLOCK) do
        pcall(vise.native.call, "PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, h, false)
    end
end

vise.on_tick(function(dt)
    clock = clock + dt
    local now = down(cfg.key)
    if now and not toggle_down and listen == nil then
        set_open(not open)
    end
    toggle_down = now
    if said_hello < 0 then
        vise.events.emit("nosee:open", false)
        hello() -- mods that started before the menu
    end
    if cfg.check and not checked and clock > next_check then
        next_check = clock + 1
        checked = clock > CHECK_AFTER + CHECK_FOR -- no plugin
        vise.events.emit("nosee:check", true)
    end
    if release then -- the key that closed it must not reach the game
        local held = false
        for _, k in ipairs(USED) do
            held = held or down(k)
        end
        release = held and not open
    end
    if open or release then
        block()
    end
    if open then
        if clock > said_hello + 1 then -- a mod that was removed does not answer any more
            for id, p in pairs(pages) do
                if p.seen < said_hello then
                    pages[id] = nil
                    sort_pages()
                end
            end
        end
        if listen ~= nil then
            listening()
        else
            steer(dt)
        end
    end
    alpha = clamp(alpha + (open and dt or -dt) / FADE, 0, 1)
    if alpha > 0 then
        local ok, err = pcall(draw, dt)
        if not ok then
            once("draw", "could not be drawn: " .. tostring(err))
        end
    end
end)

log("ready, " .. VERSION .. ", key " .. cfg.key)
