# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

ClassResourceBar is a World of Warcraft (Retail, Interface 120000 / WoW 12.0) addon that displays class-specific resource bars. It replaces WeakAuras-style resource tracking with a native addon. Distributed via CurseForge (Project ID: 1448507).

Slash commands: `/msb` or `/monkstagger` to open config.

## Build & Development

No build system, linter, or test framework. The addon is pure Lua loaded directly by the WoW client. To test changes, edit `.lua` files and `/reload` in-game. The TOC file (`ClassResourceBar.toc`) defines load order and must be updated when adding/removing files.

SavedVariables are stored under the legacy name `MonkStaggerBarDB` (originally a Monk-only addon).

## Architecture

### Core System (`Core.lua`)

- Creates the master frame `MSBFrame` attached to `UIParent`, exposed as `addon.Frame`
- Manages SavedVariables with automatic default-merging for version upgrades
- Provides module hooks that class files implement:
  - `addon.InitializeModule()` — called at `PLAYER_LOGIN`
  - `addon.ModuleOnUpdate(elapsed)` — per-frame update tick
  - `addon.OnLayoutUpdate()` — called on frame resize/reposition
  - `addon.OnTextureUpdate()` — called when bar texture changes
- Handles frame dragging, resizing, flying-state visibility, minimap button, and slash commands

### Class Modules (`<ClassName>.lua`)

Each class file follows the same pattern:
1. Early-exit guard: `if playerClass ~= "CLASSNAME" then return end` — only the player's class module executes
2. Creates StatusBars and/or block frames as children of `addon.Frame`
3. Implements `addon.InitializeModule()` to build UI elements
4. Implements `addon.OnLayoutUpdate()` and `addon.OnTextureUpdate()` for dynamic updates
5. Registers its own event frame for class-specific WoW events (`UNIT_POWER_UPDATE`, `UNIT_MAXPOWER`, `PLAYER_SPECIALIZATION_CHANGED`, etc.)

Resource display types:
- **Continuous bars** (`StatusBar` frames) — for power resources like Energy, Mana, Rage, Fury, Runic Power, etc.
- **Discrete blocks** (individual frames) — for stacking resources like Chi, Combo Points, Holy Power, Runes, Soul Shards, Arcane Charges, Essence

Classes with dual resources (e.g., Rogue: Combo Points + Energy) use a height ratio stored in SavedVariables (e.g., `rogueEnergyRatio`) to split the frame vertically, with a 2px gap between sections.

### Configuration (`ConfigTheme.lua`, `ConfigDropdown.lua`, `MonkStaggerBarConfig.lua`, `LayoutIntegration.lua`)

Styled to match LunaUITweaks (`ConfigTheme.lua` / `ConfigDropdown.lua` are local copies of the objective tracker's, so standalone looks identical). Controls are built by a stacking `Builder` (Slider/Check/Color/Dropdown/Ratio) and never use global names; each registers in a control list that `addon.RefreshConfig(tag)` re-syncs (tags: `geometry`, `lock`). `addon.ConfigSetup(panel, navBtn, window, {mode})` serves two hosts:
- **standalone window** (`/msb`, minimap button, Settings > AddOns): left nav + one scroll page per entry, every class.
- **LunaUITweaks tab** (`RegisterConfigPanel("classResourceBar", ...)`, pcall-guarded): General + current class only, plus an "Open full config" button. `/msb` always opens the standalone window.

`MonkStaggerBarDB` is the only database and loads at `ADDON_LOADED` (`addon.InitDB`) so panels register with it ready. With LunaUITweaks present the minimap button is not created and `LayoutIntegration.lua` registers `MSBFrame` with Layout Mode (move/nudge only; size stays on sliders; "Unlock Frame" drives Layout Mode). Escape closes the window via `OnKeyDown`, never `UISpecialFrames` (taint). Both TOCs carry `## OptionalDeps: LunaUITweaks`.

### TOC Load Order

```
Core.lua                  -- Foundation (must be first)
ConfigTheme.lua           -- Luna styling
ConfigDropdown.lua        -- Addon-owned dropdown
MonkStaggerBarConfig.lua  -- Settings UI
LayoutIntegration.lua     -- Optional Layout Mode
Monk.lua                  -- Then class modules
DeathKnight.lua
DemonHunter.lua
Druid.lua
Evoker.lua
Warrior.lua
Paladin.lua
Hunter.lua
Warlock.lua
Mage.lua
Priest.lua
Rogue.lua
Shaman.lua
```

### WoW Forever build

`ClassResourceBar_Camelot.toc` (Interface 16001) is the WoW Forever TOC. It loads the same core/config files plus `Forever.lua` — none of the Retail class modules. `Core.lua` sets `addon.isForever` from `GetBuildInfo()` (interface 16000–16999). `Forever.lua` is one generic module for all classes: a primary bar for the current power type, combo point blocks (Rogue, Druid in Cat Form), druid mana in forms, plus energy-tick and five-second-rule sparks. On Forever the config shows only the General and Resources pages. The Forever client's `_forever_/Interface/AddOns/ClassResourceBar` is a symlink to this repo.

## Key Conventions

- All bars use `"Interface\\TargetingFrame\\UI-StatusBar"` as the default texture, overridable via `MonkStaggerBarDB.barTexture`
- Background textures are solid black at 0.5 alpha
- Colors are stored as `{r, g, b}` tables in `MonkStaggerBarDB.colors`
- Monk Stagger uses `issecretvalue()` (WoW API function) to detect combat-protected values that cannot be used in calculations, falling back to `addon.lastStagger` when the value is protected
- Spec-aware classes (Monk, Druid, Priest) check `GetSpecializationInfo(GetSpecialization())` and rebuild UI on `PLAYER_SPECIALIZATION_CHANGED`
- Druid additionally tracks `UPDATE_SHAPESHIFT_FORM` for form-specific resources
- Warlock Destruction spec uses progressive shard fill (partial blocks) vs. solid blocks for other specs

## Daily Prompts (2)

Each of these prompts may have been done already today — use existing files as a baseline and mark changes.

1. In-depth code review: performance, readability, memory leaks. Write to `.claude/codereview.md`.
2. Suggest possible future features with ease estimates. Write to `.claude/features.md`.
