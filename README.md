<p align="center"><img src="assets/cover.jpg" alt="Nosee Mod Menu" width="100%"></p>

<h1 align="center">Nosee Mod Menu</h1>

<p align="center"><b>The settings menu for all Nosee mods.</b><br>
One key, one menu, every Nosee mod you have installed.</p>

<p align="center">
<img alt="Version 1.6" src="https://img.shields.io/badge/version-1.6-e286d2?style=for-the-badge">
<img alt="GTA VI 1.0.2.1" src="https://img.shields.io/badge/GTA_VI-1.0.2.1-9058c0?style=for-the-badge">
<img alt="VISE 0.6.2" src="https://img.shields.io/badge/VISE-0.6.2-6a3d9a?style=for-the-badge">
<img alt="ViceHook 0.28.1" src="https://img.shields.io/badge/ViceHook-0.28.1-6a3d9a?style=for-the-badge">
<img alt="Single player" src="https://img.shields.io/badge/single_player-only-32194c?style=for-the-badge">
</p>

<p align="center">
<a href="../../releases/latest"><b>Download</b></a> ·
<a href="#features">Features</a> ·
<a href="#installation">Installation</a> ·
<a href="#keys">Keys</a> ·
<a href="#for-mod-makers">For mod makers</a>
</p>

---

**Available for both VISE and ViceHook.** Each has its own zip in [Releases](../../releases/latest).

Press **Delete** (or right stick click + D-pad left on a controller) and the Nosee mods you have installed are there, each with its own page. A change works at once and is kept for the next time you play.

![One menu for all Nosee mods](assets/one-menu.jpg)

## Works with

Every Nosee mod that says so on its page. A mod shows up in the menu by itself as soon as it is installed, there is nothing to set up.

- [Nosee Flash to Pass](https://github.com/NoseeMods/nosee-flash-to-pass) 6.4 or newer (6.7 on ViceHook)

More Nosee mods will follow. The menu finds the mods that run on the same loader as the menu. It changes nothing in the game by itself.

## Features

- **Any key you like.** Go to the key, press Enter, press your key. If another Nosee mod already uses it, the menu tells you.
- **Controller.** Open and use the menu with a controller, and give a mod one button or two together. Xbox and PlayStation controllers work without any setup.
- **Reset to defaults** for every mod and for the menu. It asks once more before it resets.
- **Update notice.** A mod with a newer version gets a yellow mark in the list. The page of each mod shows its version and whether it is up to date.
- **English and Turkish.** Menu settings > Language.
- **Light.** While it is closed it draws nothing.

![Pick any key](assets/keys.jpg)

| | |
|---|---|
| ![Updates](assets/updates.jpg) | ![Reset](assets/reset.jpg) |

<sub>The pictures show example mods.</sub>

## Requirements

Install **one** of these two loaders:

| | Version | |
|---|---|---|
| GTA VI | **1.0.2.1** | The version we use. |
| [VISE](https://github.com/letilav0/VISE) | **0.6.2** | Take the zip that ends in `-VISE`. |
| [ViceHook](https://github.com/0x000NULL/vicehook) | **0.28.1** or newer | Take the zip that ends in `-ViceHook`. |

## Installation

Take the zip for the loader you use from [Releases](../../releases/latest). Do not install both versions at the same time.

### With VISE

1. Install VISE.
2. Close the game.
3. Copy the `scripts` and `plugins` folders of the `-VISE` zip into the folder where VISE is installed.
4. Start the game and press **Delete**.

```text
your VISE folder
├─ plugins
│  └─ nosee_mod_menu.asi
└─ scripts
   ├─ nosee_mod_menu.luau
   └─ nosee_mod_menu
      └─ header.png
```

### With ViceHook

1. Install ViceHook.
2. Close the game.
3. Open the `mods` folder where `ViceHook.dll` is. `ViceLua.asi` must be there too. If it is not, copy it from the `bin` folder of the ViceHook zip.
4. Copy `nosee_mod_menu.asi` and the `scripts` folder of the `-ViceHook` zip into that `mods` folder.
5. Start the game and press **Delete**.

```text
mods
├─ nosee_mod_menu.asi
└─ scripts
   └─ nosee_mod_menu
      └─ (the whole folder)
```

With ViceHook, mouse buttons cannot be used as keys.

**Uninstall:** close the game and delete these files. The mods keep the settings you made.

## Keys

| Keyboard | Controller | |
|---|---|---|
| Delete | Right stick click + D-pad left | Opens and closes the menu. Change it in Menu settings. |
| Up, Down | D-pad up, down | Move |
| Left, Right | D-pad left, right | Change a value |
| Enter | A / Cross | Select, switch on or off, choose a key |
| Backspace | B / Circle | Back |

Xbox and PlayStation controllers work without any setup. The menu reads them itself (DualSense and DualShock 4 by cable or Bluetooth too), so it does not depend on the launcher or the mod loader seeing the controller. Right stick click is R3 on PlayStation.

To choose a controller button, select the row, hold one or two buttons and let go. Delete removes the button.

While you choose a key, the game sees that key too. Stand still or stop the car before you do it.

You can also change the menu's keys in the file: open `scripts/nosee_mod_menu.luau` (ViceHook: `mods/scripts/nosee_mod_menu/menu.lua`) in Notepad, find **YOUR KEYS** at the top, change `MENU_KEY` or `MENU_CONTROLLER`, save and restart the game.

## What the update check does

About ten seconds after the game starts, `nosee_mod_menu.asi` reads [`versions.txt`](versions.txt) from this page, once. It sends no information about you, your PC or your game, and it downloads and installs nothing else. As with any web page, GitHub sees your IP address.

Switch it off in Menu settings > Check for updates, or leave the `.asi` out: the menu works without it.

## For mod makers

A mod talks to the menu with events and needs no file of it. On ViceHook a `.luau` script uses the same code, and a Lua mod uses `vh.emit` and `vh.on`. Without the menu it uses its own defaults.

```lua
local function send_page()
    vise.events.emit("nosee:page", { id = "my_mod", title = "My mod", items = {
        { id = "on", type = "toggle", label = "Enabled", value = true },
        { id = "key", type = "key", label = "Key", value = "B" },
        { id = "pad", type = "pad", label = "Controller button", value = "NONE" },
        { id = "speed", type = "slider", label = "Speed", value = 50, min = 0, max = 100, step = 5, unit = "%" },
    } })
end
vise.events.on("nosee:hello", send_page)
vise.events.on("nosee:set", function(v)
    if v.page == "my_mod" then
        print(v.item, v.value)
    end
end)
send_page()
```

All item types and events are described at the top of [`scripts/nosee_mod_menu.luau`](scripts/nosee_mod_menu.luau). The plugin's source is in [`source`](source/nosee_mod_menu.cpp):

```bat
cl /std:c++20 /O2 /EHsc /MT /LD /I<vise-sdk> nosee_mod_menu.cpp /Fe:nosee_mod_menu.asi /link winhttp.lib user32.lib kernel32.lib
```

---

<p align="center"><sub>A fan-made mod. Not affiliated with or endorsed by Rockstar Games or Take-Two Interactive. You need your own copy of the game.<br>No game files are included.</sub></p>
