# ClassResourceBar - Feature Suggestions

**Date:** 2026-11-27
**Previous version:** 2026-02-14 (committed in `5d3648c`). It is used as the baseline.
**Scope:** Retail (Interface 120105) and WoW Forever (Interface 16001, `Forever.lua`)

This document lists possible future features, grouped by category. Each feature has a description, rationale, difficulty estimate and technical notes.

### Status legend

Feature numbers 1 to 38 are kept stable from the baseline. New ideas start at #39.

| Tag | Meaning |
|-----|---------|
| **Not started** | Nothing implemented yet |
| **Partial** | Some of it exists (details in the entry) |
| **Done** | Implemented |
| **NEW** | First suggested in this version |
| **Revised** | Difficulty or approach changed since the baseline (reason given) |

### Difficulty scale

| Rating | Meaning |
|--------|---------|
| **Easy** | Under ~50 lines, one or two files, no new UI patterns |
| **Medium** | Touches several modules or needs new config UI |
| **Hard** | Architectural change, or fights the 12.0 secret-value restrictions |

---

## Changes Since Last Version (2026-02-14)

### Shipped since the baseline (not previously on the list)

- **Warrior Protection Shield Block bar** (`e02c2f3`). It shows the remaining duration by mirroring Blizzard's Cooldown Viewer bar (`Warrior.lua:47-105`), so it works in restricted combat. **This is now the reference pattern for any aura-timer feature** (#23, #24, #45).
- **30/second update limiter** (`5d3648c`): the `limitUpdates` option, on by default.
- **WoW Forever support** (uncommitted): one generic module with a primary power bar, combo points (Rogue, and Druid in Cat Form), druid mana in forms, an energy-tick spark and a five-second-rule spark. Its config page is "Resources".

### New 12.0 secret-value caveat

Several baseline features assumed Lua can freely read aura and power values and do arithmetic on them in combat. In 12.0 (Midnight), restricted values arrive as **secrets**. Lua can't compare, do arithmetic on, or format them. Widgets such as `StatusBar:SetValue` and `SetTimerDuration` can still display them. This repo already works around secrets in `Monk.lua` and `Warrior.lua`.

Each affected feature is marked **⚠ Secret values**, with its difficulty revised.

The local 12.0 API docs (`../ApiDoc/docs`) list secret-safe helpers that make several features *easier* than estimated before:
- `UnitPowerPercent(unit, powerType, unmodified, curve)` and `UnitHealthPercent`
- `C_CurveUtil.CreateColorCurve()` and `CreateCurve()`
- `StatusBar:SetValue(value, interpolation)` and `SetTimerDuration(duration, interpolation, direction)`
- `C_UnitAuras.GetAuraApplicationDisplayCount` and `GetAuraDuration`
- `C_Secrets.*` predicates, to detect up front when a value will be secret

### Other changes in this version

- **Revised:** #8, #10, #12, #18, #20, #22, #23, #24, #34, #37 (reasons in each entry).
- **NEW:** #39 to #48.

---

## Table of Contents

1. [Visibility and Display](#visibility-and-display)
2. [Text and Overlays](#text-and-overlays)
3. [Animations and Visual Effects](#animations-and-visual-effects)
4. [Configuration and Profiles](#configuration-and-profiles)
5. [Class-Specific Enhancements](#class-specific-enhancements)
6. [Quality of Life](#quality-of-life)
7. [Advanced Features](#advanced-features)
8. [Accessibility](#accessibility)
9. [New Suggestions (2026-11-27)](#new-suggestions-2026-11-27)
10. [Summary Table](#summary-table)

---

## Visibility and Display

### 1. Combat Visibility Toggle

**Status:** Not started · **Difficulty:** Easy

**Description:** Show or hide the bar based on combat state, with an optional fade-out delay after combat ends.

**Why it would be useful:** Many players want a clean UI outside combat.

**Justification:** `PLAYER_REGEN_DISABLED` and `PLAYER_REGEN_ENABLED`, plus a SavedVariable, following the same pattern as `hideWhileFlying`.

**Technical considerations:**
- **Prerequisite (update 2026-11-27):** `CheckFlyingState` currently forces `SetAlpha(1)` every frame when hide-while-flying is off (codereview `N7`). That would immediately override any combat fade. Centralize alpha into a single `addon.UpdateAlpha()` that combines all the visibility rules: flying, combat, the opacity slider (#4) and target (#3).
- Use a fade delay via `C_Timer.After()`, or `UIFrameFadeOut`.
- Flying should take priority over combat.

---

### 2. Instance/Zone-Based Visibility

**Status:** Not started · **Difficulty:** Medium

Auto-show or hide by zone type (dungeon, raid, arena, battleground, world).
- Uses `IsInInstance()` and `GetInstanceInfo()` on `ZONE_CHANGED_NEW_AREA` and `PLAYER_ENTERING_WORLD`.
- The work is mostly the config UI (a checkbox per zone type).
- It feeds the same `addon.UpdateAlpha()` described in #1.

---

### 3. Conditional Visibility Based on Target

**Status:** Not started · **Difficulty:** Easy

Show the bar only when you have an attackable target.
- Uses `PLAYER_TARGET_CHANGED` with `UnitExists("target")` and `UnitCanAttack("player","target")`.
- Feeds `addon.UpdateAlpha()`.
- Forever already registers `PLAYER_TARGET_CHANGED` (Forever.lua:299).

---

### 4. Opacity / Alpha Slider

**Status:** Not started · **Difficulty:** Easy

A global opacity slider. Store it as `MonkStaggerBarDB.globalAlpha` (default 1.0).
- **Blocked by codereview `N7`:** `Core.lua:282-286` resets alpha to 1 every frame. Fix that first, then make the "shown" alpha read `globalAlpha` instead of the literal 1 (`Core.lua:285`, `297`).

---

### 5. Bar Orientation Option (Vertical Bars)

**Status:** Not started · **Difficulty:** Hard

`StatusBar:SetOrientation("VERTICAL")` is native, but every module's layout code assumes a horizontal frame.
- Do this **after** the shared bar, block and layout factories (codereview 4.1, 4.2, 6.2). Orientation then only has to be handled in one place.
- Forever's generalized 3-section layout (`Forever.lua:203-266`) is a good base for that shared helper.

---

### 6. Per-Bar Background Color and Alpha

**Status:** Not started · **Difficulty:** Easy

Make the background (black at 0.5 alpha) and the block background (0.1 grey at 0.8) configurable.
- Start with one global `bgColor`.
- Much easier once bar creation is centralized (codereview 4.1), because there would be one `SetColorTexture` call to change instead of about 22.

---

## Text and Overlays

### 7. Text Display Options

**Status:** Not started · **Difficulty:** Medium

Configure text visibility, format (value, percent, both, abbreviated, hidden), font, size and position.
- **⚠ Secret values (update):** formatting must not do Lua arithmetic on possibly-secret values.
  - Use `UnitPowerPercent()` for the percent.
  - Use `AbbreviateNumbers` or `AbbreviatedNumberFormatter` (12.0 API) for compact numbers.
  - Pass the results straight to `FontString:SetText`.
- A centralized bar factory (codereview 4.1) makes per-bar fonts a single code path.

---

### 8. Mana as Percentage Display

**Status:** Not started · **Difficulty:** Easy · **Revised** (approach)

Show mana and other continuous resources as a percentage.
- **Update:** don't compute `mana / maxMana * 100` in Lua. That breaks if either value is secret, and needs a divide-by-zero guard.
- Use `UnitPowerPercent("player", Enum.PowerType.Mana)` from the 12.0 `Unit` API. It is engine-computed and secret-safe.
- The change touches the 8 mana update sites listed in codereview 4.5. Ideally do this together with the shared `addon.UpdateManaBar()` helper.

---

### 9. Tick Marks / Threshold Indicators

**Status:** Not started · **Difficulty:** Medium

Draw configurable marker lines on continuous bars, for example at 50 energy or 40 rage.
- Position by `threshold / UnitPowerMax`. Max power is normally not secret, but guard with `issecretvalue` and fall back to hiding the marks.
- Markers only need repositioning on `UNIT_MAXPOWER` and layout changes, so there is no per-frame cost.
- Stagger thresholds (30% and 60% of max health) could reuse the same mechanism, so the color change becomes visible.

---

## Animations and Visual Effects

### 10. Smooth Bar Fill Animation

**Status:** Not started · **Difficulty:** Easy · **Revised** (was Medium)

Animate value changes instead of snapping to the new value.
- **Update:** 12.0's `StatusBar:SetValue(value, interpolation)` and `SetMinMaxValues(min, max, interpolation)` take an optional interpolation argument (`SimpleStatusBarAPI`).
  - The engine animates the fill, so no Lua `OnUpdate` interpolation is needed.
  - It works with secret values.
- Implementation: one toggle, plus passing the interpolation enum (verify the exact name in-game, for example `/dump Enum.StatusBarInterpolation`) at every `SetValue` site.
- This is trivial once codereview 4.1 is done.

---

### 11. Flash on Max Resource

**Status:** Not started · **Difficulty:** Medium

Flash or glow when a discrete resource is capped.
- **⚠ Secret values:** `current == max` is a Lua comparison. Discrete class resources (Chi, Holy Power, Combo Points) are not currently treated as secret by this addon, but check with `C_Secrets.GetPowerTypeSecrecy`.
- Use an `AnimationGroup` with alpha animations on an overlay texture.

---

### 12. Color Gradient on Continuous Bars

**Status:** Not started · **Difficulty:** Easy-Medium · **Revised** (approach)

Shift the bar color by fill level.
- **Update:** instead of a Lua `lerp` (which breaks on secrets), build a `C_CurveUtil.CreateColorCurve()` with 2 or 3 stops. Then evaluate it through `UnitPowerPercent(unit, type, false, curve)`, which takes an optional curve argument, or through `UnitHealthPercent` for stagger.
- This would also let the **Monk stagger color** keep working in combat, which today freezes (codereview `N4`).
- Verify the curve evaluation returns a color usable by `SetStatusBarColor`.

---

### 13. Border Customization

**Status:** Not started · **Difficulty:** Easy

The frame already has `BackdropTemplate` with a border at alpha 0 (`Core.lua:122-126`). Expose the edge file, size and color in the config.

---

## Configuration and Profiles

### 14. Per-Spec Color Profiles

**Status:** Not started · **Difficulty:** Medium

Store colors per spec ID, falling back to the global colors.
- **Prerequisite:** fix the color-key mess first (codereview 5.2, 5.3, `N16`). Today `colors.energy` is shared by Rogue, the Druid picker and Forever, and Druid reads a key nothing writes.

---

### 15. Full Profile System (Import/Export)

**Status:** Not started · **Difficulty:** Hard

Named profiles, plus export and import strings.
- `C_EncodingUtil` (Retail 11.1+) provides serialization, compression and Base64 natively, which removes the need for LibDeflate or AceSerializer. Verify availability on Forever.
- Pairs naturally with #39 (per-character settings).

---

### 16. Reset to Defaults Button

**Status:** Not started · **Difficulty:** Easy

A global and per-page reset with a confirmation `StaticPopup`.
- Note: `defaults` is a file-local in `Core.lua`. Expose it as `addon.defaults`, or add `addon.ResetToDefaults(keys)`.
- After resetting, refresh the config sliders and pickers.

---

### 17. Rename SavedVariables from Legacy Name

**Status:** Not started · **Difficulty:** Medium

Migrate `MonkStaggerBarDB` to `ClassResourceBarDB`.
- Now affects **two** TOCs (`ClassResourceBar.toc` and `ClassResourceBar_Camelot.toc`).
- Forever and Retail keep separate SavedVariables files per client anyway.

---

## Class-Specific Enhancements

### 18. Druid Combo Points Display (Feral)

**Status:** Partial · **Difficulty:** Easy-Medium · **Revised** (was Medium)

Add combo point blocks to the Retail Druid module.
- **Update:** done on **Forever** (`Forever.lua:182-200`, `208-247`: combo blocks on top in Cat Form, with a 3-section layout including druid mana). The Retail `Druid.lua` still shows only energy and mana in Cat Form.
- Port the Forever layout logic.
- While in `Druid.lua`, fix codereview `N2` (double-anchored astral bar) and 5.3 (energy color key).

---

### 19. Death Knight Rune Cooldown Gradient

**Status:** Not started · **Difficulty:** Easy

Interpolate the rune color by recharge progress.
- **⚠ Secret values:** `(GetTime() - start) / duration` is Lua arithmetic. If rune cooldowns become secret in restricted combat, use `SetTimerDuration` with a duration object instead. Combine with #43.

---

### 20. Monk Stagger Decay Timer

**Status:** Not started · **Difficulty:** Hard · **Revised** (was Medium)

Show the decay rate or time-to-zero.
- **⚠ Secret values (update):** this needs Lua arithmetic on `UnitStagger` deltas. In restricted combat, stagger is secret. That is why the current bar falls back to the last non-secret sample (codereview `N4`). It is achievable out of combat or when unrestricted, but unreliable exactly when it matters.
- Do `N4` first, to keep the fill live in combat. Treat this feature as best-effort.

---

### 21. Warlock Destruction Shard Fragment Count

**Status:** Not started · **Difficulty:** Easy

Show a numeric fragment count on each shard block.
- The current code already does `bits % 10` (`Warlock.lua:100-111`) without problems, so fragments are not secret today.
- Fix codereview 5.5 (spec index vs spec ID) at the same time.

---

### 22. Enhancement Shaman Maelstrom Weapon Stacks

**Status:** Not started · **Difficulty:** Medium · **Revised** (approach)

Show Maelstrom Weapon stacks as blocks for Enhancement.
- **Update:** `Shaman.lua:112-113` now explicitly shows mana only for Enhancement, with a comment pointing at Maelstrom Weapon, so this is the obvious next step.
- **⚠ Secret values:** reading `applications` from aura data and comparing it per block may be restricted in combat.
- Options:
  - (a) `C_UnitAuras.GetAuraApplicationDisplayCount(unit, auraInstanceID, min, max)` to drive text.
  - (b) Mirror the Cooldown Viewer icon's stack count, like the Shield Block pattern (`Warrior.lua:47-105`).
- Filling blocks per stack needs a comparison, so prototype with `C_Secrets.ShouldSpellAuraBeSecret` to see whether the plain path works.

---

### 23. Paladin Protection Shield of the Righteous Tracking

**Status:** Not started · **Difficulty:** Easy-Medium · **Revised** (was Medium)

Show the Shield of the Righteous buff duration.
- **Update:** the Warrior Shield Block implementation is a direct template: Cooldown Viewer lookup, a hook on `SetCooldownFromDurationObject`, `SetTimerDuration`, and mirroring the viewer StatusBar.
- Best done as the generic #45, rather than a third copy.

---

### 24. Demon Hunter Havoc Meta Timer

**Status:** Not started · **Difficulty:** Easy-Medium · **Revised** (was Medium)

Same template as #23 and #45: add a split section under Fury. Today `DemonHunter.lua` fills the whole frame with `SetAllPoints` and has an empty `OnLayoutUpdate`, so it needs a real layout function first.

---

## Quality of Life

### 25. Minimap Button Toggle

**Status:** Not started · **Difficulty:** Easy

A `showMinimapButton` setting, plus a checkbox. Optionally use LibDBIcon or the Addon Compartment instead (see #47).

---

### 26. Frame Strata and Level Controls

**Status:** Not started · **Difficulty:** Easy

A dropdown that calls `frame:SetFrameStrata()`.

---

### 27. Bar Scale Option

**Status:** Not started · **Difficulty:** Easy

A slider that calls `frame:SetScale()`.
- **Update:** `SavePositionFromFrame` (`Core.lua:235-244`) already accounts for effective scale, so drag and save keep working.

---

### 28. Additional Slash Commands

**Status:** Not started · **Difficulty:** Easy

Commands: `/msb lock|unlock|reset|toggle|help`. The handler at `Core.lua:419-423` ignores `msg` today.
- `reset` is a valuable recovery tool. Combined with codereview `N1`, a user can currently lose the bar off-screen.

---

### 29. Update Tooltip and Minimap Button Text

**Status:** Not started · **Difficulty:** Easy

Change the two strings: `Core.lua:403` and `MonkStaggerBarConfig.lua:196`. Optionally add `/crb` as an alias.

---

### 30. Config Page Auto-Detection

**Status:** Not started · **Difficulty:** Easy

Open the config on the player's class page.
- Forever has only one resource page, so this is Retail-only.
- Combine with lazy page creation (codereview 2.3), so other classes' pages are only built when clicked.

---

## Advanced Features

### 31. LibSharedMedia Integration

**Status:** Not started · **Difficulty:** Medium

Fill the texture and font lists from LSM, as an optional dependency.
- This also fixes the current "Smooth" entry, which points at a highlight texture (codereview `N17`).
- Add `## OptionalDeps` to **both** TOCs.

---

### 32. DataBroker / LDB Support

**Status:** Not started · **Difficulty:** Medium

An LDB data object with the current resource text.
- **⚠ Secret values:** the text may need to pass through secret-safe formatting (#7).

---

### 33. Multi-Frame Mode (Separate Bars)

**Status:** Not started · **Difficulty:** Hard

Position each resource independently. This is an architectural change; do it after the codereview 4.x and 6.1/6.2 factories.

---

### 34. Power Cost Prediction

**Status:** Not started · **Difficulty:** Hard · **Revised** (feasibility)

Overlay the cost of the next spell.
- **⚠ Secret values:** computing "current minus cost" and positioning an overlay needs arithmetic on power values that may be secret in combat. `UNIT_SPELLCAST_*` details for the player may also be restricted (`C_Secrets.ShouldUnitSpellCastBeSecret`).
- Consider it low priority until it's clear which values stay readable.

---

### 35. WeakAura-Style Conditional Display Rules

**Status:** Not started · **Difficulty:** Hard

A mini rules engine.
- **⚠ Secret values:** threshold rules are exactly what 12.0 restricts. This only works with engine-side evaluation, such as curves (#12) and boolean color evaluation (`C_CurveUtil.EvaluateColorFromBoolean`).
- Scope it down to visibility rules (#1 to #3).

---

## Accessibility

### 36. Color Blind Mode / Preset Color Schemes

**Status:** Not started · **Difficulty:** Medium

Preset palettes such as Okabe-Ito or Wong. Stagger green, yellow and red is the top priority. `GetCVarBool("colorblindMode")` can pick the default.

---

### 37. Screen Reader / Accessibility Text Announcements

**Status:** Not started · **Difficulty:** Medium · **Revised** (was Easy)

Announce threshold crossings.
- **⚠ Secret values:** detecting a crossing needs comparisons, which fail on secrets in restricted combat. It works for discrete class resources if they stay non-secret. Verify with `C_Secrets.GetPowerTypeSecrecy`.
- Retail 12.0 has `C_CombatAudioAlert.SpeakText(text, category, allowOverlap)` (TTS, per the local `CombatAudioAlert.md`) as an output option besides chat.

---

### 38. Large Mode / Simplified Display

**Status:** Not started · **Difficulty:** Easy

A preset for size, contrast and outlined font.
- Note: the height slider caps at 100 (codereview `N1`). Raise the caps first.

---

## New Suggestions (2026-11-27)

### 39. Per-Character Position and Size (NEW)

**Status:** NEW · **Difficulty:** Easy-Medium

**Description:** Store position and size per character, optionally per spec, while keeping colors account-wide.

**Why:** `## SavedVariables: MonkStaggerBarDB` is account-wide. Every character shares one position and size, but a healer and a tank often want the bar in different places. Rogue and Druid also share the `energy` color today (codereview `N16`).

**Technical considerations:**
- Add `## SavedVariablesPerCharacter: ClassResourceBarCharDB` to both TOCs.
- Add a "Use character-specific layout" checkbox.
- Make `ApplyPosition`, `SavePositionFromFrame` and `UpdateLayout` read from the active table.

---

### 40. Settings Panel Entry (NEW)

**Status:** NEW · **Difficulty:** Easy

**Description:** Register a category in the game's Settings → AddOns list that opens (or embeds) the config.

**Why:** Users expect to find addon options there. The project `CLAUDE.md` already *claims* this exists (codereview `N19`).

**Technical considerations:**
- Minimal version: `Settings.RegisterCanvasLayoutCategory(panel, "Class Resource Bar")` with a button that calls `addon.OpenConfig()`.
- Fuller version: reparent the content frame into the canvas.
- Check whether the Forever client has the `Settings` API before calling it.

---

### 41. Charged / Empowered Combo Points (NEW)

**Status:** NEW · **Difficulty:** Easy

**Description:** Highlight combo points that are "charged" (Rogue talents such as Supercharger, and similar mechanics) with a distinct color or border.

**Why:** Blizzard's default combo point bar shows charged points, and it is the main thing users lose by hiding it.

**Technical considerations:**
- `GetUnitChargedPowerPoints("player")` returns the charged indices, and `UNIT_POWER_POINT_CHARGE` fires on change (both in 12.0 `Unit.md`). oUF's `classpower.lua` in this AddOns folder uses the same API as a reference.
- Add to `Rogue.lua`, and to the Druid combo points from #18.

---

### 42. Evoker Essence Recharge Progress (NEW)

**Status:** NEW · **Difficulty:** Medium

**Description:** Partially fill the next essence block while it regenerates, like Destruction shard progress.

**Why:** Essence regen timing is central to Evoker play, and Blizzard's frame shows it.

**Technical considerations:**
- Use `GetPowerRegenForPowerType(Enum.PowerType.Essence)` for the rate, plus a timestamp taken when essence changes.
- Convert the essence blocks to StatusBars, as Warlock does.
- **⚠ Secret values:** the rate times elapsed time is Lua arithmetic. If restricted, fall back to solid blocks.

---

### 43. Rune Sorting and Engine-Driven Rune Fill (NEW)

**Status:** NEW · **Difficulty:** Easy

**Description:** Sort runes with ready runes first, then by soonest-ready, matching Blizzard's frame. Drive each rune's fill with `StatusBar:SetTimerDuration` or a `Cooldown` frame, so `UpdateRunes()` no longer needs a 30 Hz tick.

**Why:** It fixes codereview 1.2 (per-tick work) and `N14` (dead `RUNE_POWER_UPDATE`), and matches what DKs expect.

**Technical considerations:**
- On `RUNE_POWER_UPDATE`, read all 6 runes with `GetRuneCooldown`, sort them, assign to bars, and set the timers.
- Remove `addon.ModuleOnUpdate` from `DeathKnight.lua`.

---

### 44. Monk Chi and Paladin Holy Power from `UnitPowerMax` (NEW)

**Status:** NEW · **Difficulty:** Easy

**Description:** Create and lay out blocks dynamically from `UnitPowerMax` instead of the hard-coded 6 (Monk) and 5 (Paladin).

**Why:** It prevents nil-index errors and wrong block widths when talents or patches change the max (codereview `N15`). It is a stepping stone to the shared block factory (codereview 4.2).

---

### 45. Generic "Tracked Buff" Duration Bar (NEW)

**Status:** NEW · **Difficulty:** Medium

**Description:** Generalize the Warrior Shield Block bar. The user picks any spell shown in Blizzard's Cooldown Viewer (Buff Bar or Buff Icon viewer), and the addon shows its duration as a split section under the main resource.

**Why:** It covers #23 (Shield of the Righteous), #24 (Metamorphosis), Ironfur, Ignore Pain and others in one piece of code, and it works in restricted combat because the engine supplies the duration.

**Technical considerations:**
- Move `ResolveViewerSpellID`, `HookShieldBlockSource`, `FindShieldBlockViewerFrame`, `SetShieldBlockTimer` and `MirrorShieldBlockProgress` (`Warrior.lua:20-105`) into Core as a reusable `addon.CreateViewerMirror(spellID, bar)`.
- Requires the user to have the spell enabled in Blizzard's Cooldown Viewer. Detect that and show a hint in the config.
- Store the setting per spec: `trackedBuff[specID] = spellID`.
- Fix codereview `N8` (polling cost) while extracting.

---

### 46. Forever: Mana Regen Tick Spark (NEW)

**Status:** NEW · **Difficulty:** Easy

**Description:** After the five-second rule expires, keep a spark cycling on the 2-second spirit regen tick, as the energy spark does.

**Why:** Classic-era healers time casts around mana ticks. Forever already detects the five-second window (`Forever.lua:126-149`), so this is a small extension.

**Technical considerations:**
- Reuse `TrackEnergy`-style gain detection on mana, applied only outside the five-second window.
- While there, fix codereview `N10` (enemy mana drains restarting the window).

---

### 47. Addon Compartment Entry (NEW)

**Status:** NEW · **Difficulty:** Easy

**Description:** Add `## AddonCompartmentFunc: ClassResourceBar_OnCompartmentClick` to the Retail TOC, so the addon appears in the minimap's addon compartment menu.

**Why:** It is the modern alternative to a free-floating minimap button, and pairs with #25 (hide the minimap button).

**Technical considerations:** a global function that calls `addon.OpenConfig()`. Add it only to the Retail TOC unless Forever supports compartments.

---

### 48. Edit Mode–Style Snapping and Nudge (NEW)

**Status:** NEW · **Difficulty:** Medium

**Description:** While unlocked:
- show a grid or center guide
- snap to screen center and to other frames
- allow arrow-key nudging by 1 pixel

**Why:** Precise placement today needs the X/Y sliders, which are clamped to ±1000 (codereview `N1`). The CENTER-based position code (`Core.lua:224-244`) makes snapping maths simple.

**Technical considerations:**
- Use `EnableKeyboard` while unlocked and `SetPropagateKeyboardInput` for keys that aren't arrows.
- Snap inside `OnDragStop` before `SavePositionFromFrame`.
- Integrating with Blizzard Edit Mode via LibEditMode is the Hard alternative.

---

## Summary Table

| # | Feature | Category | Difficulty | Status |
|---|---------|----------|------------|--------|
| 1 | Combat Visibility Toggle | Visibility | Easy | Not started (fix N7 first) |
| 2 | Instance/Zone-Based Visibility | Visibility | Medium | Not started |
| 3 | Conditional Visibility (Target) | Visibility | Easy | Not started |
| 4 | Opacity / Alpha Slider | Visibility | Easy | Not started (blocked by N7) |
| 5 | Vertical Bar Orientation | Visibility | Hard | Not started |
| 6 | Per-Bar Background Color/Alpha | Visibility | Easy | Not started |
| 7 | Text Display Options | Text | Medium | Not started (⚠ secrets) |
| 8 | Mana as Percentage | Text | Easy | Not started · Revised (`UnitPowerPercent`) |
| 9 | Tick Marks / Threshold Indicators | Text | Medium | Not started |
| 10 | Smooth Bar Fill Animation | Animation | **Easy** (was Medium) | Not started · Revised (native interpolation) |
| 11 | Flash on Max Resource | Animation | Medium | Not started (⚠ secrets) |
| 12 | Color Gradient on Continuous Bars | Animation | Easy-Medium | Not started · Revised (color curves) |
| 13 | Border Customization | Animation | Easy | Not started |
| 14 | Per-Spec Color Profiles | Config | Medium | Not started |
| 15 | Full Profile System (Import/Export) | Config | Hard | Not started |
| 16 | Reset to Defaults Button | Config | Easy | Not started |
| 17 | Rename SavedVariables | Config | Medium | Not started |
| 18 | Druid Combo Points (Feral) | Class | **Easy-Medium** (was Medium) | **Partial** (Forever only) |
| 19 | DK Rune Cooldown Gradient | Class | Easy | Not started |
| 20 | Monk Stagger Decay Timer | Class | **Hard** (was Medium) | Not started · Revised (⚠ secrets) |
| 21 | Warlock Destruction Fragment Count | Class | Easy | Not started |
| 22 | Enhancement Maelstrom Weapon Stacks | Class | Medium | Not started · Revised (⚠ secrets) |
| 23 | Paladin SotR Duration Tracking | Class | **Easy-Medium** (was Medium) | Not started · Revised (Shield Block template) |
| 24 | DH Havoc Meta Timer | Class | **Easy-Medium** (was Medium) | Not started · Revised (Shield Block template) |
| 25 | Minimap Button Toggle | QoL | Easy | Not started |
| 26 | Frame Strata / Level Controls | QoL | Easy | Not started |
| 27 | Bar Scale Option | QoL | Easy | Not started |
| 28 | Additional Slash Commands | QoL | Easy | Not started |
| 29 | Update Tooltip / Title Text | QoL | Easy | Not started |
| 30 | Config Auto-Detect Class | QoL | Easy | Not started |
| 31 | LibSharedMedia Integration | Advanced | Medium | Not started |
| 32 | DataBroker / LDB Support | Advanced | Medium | Not started |
| 33 | Multi-Frame Mode | Advanced | Hard | Not started |
| 34 | Power Cost Prediction | Advanced | Hard | Not started · Revised (⚠ secrets, feasibility doubtful) |
| 35 | Conditional Display Rules | Advanced | Hard | Not started (⚠ secrets) |
| 36 | Color Blind Presets | Accessibility | Medium | Not started |
| 37 | Screen Reader Announcements | Accessibility | **Medium** (was Easy) | Not started · Revised (⚠ secrets) |
| 38 | Large Mode / Simplified Display | Accessibility | Easy | Not started |
| 39 | Per-Character Position/Size | Config | Easy-Medium | NEW |
| 40 | Settings Panel Entry | QoL | Easy | NEW |
| 41 | Charged Combo Points | Class | Easy | NEW |
| 42 | Evoker Essence Recharge Progress | Class | Medium | NEW |
| 43 | Rune Sorting + Engine-Driven Fill | Class | Easy | NEW |
| 44 | Dynamic Chi / Holy Power Block Counts | Class | Easy | NEW |
| 45 | Generic Tracked-Buff Duration Bar | Class | Medium | NEW |
| 46 | Forever Mana Regen Tick Spark | Forever | Easy | NEW |
| 47 | Addon Compartment Entry | QoL | Easy | NEW |
| 48 | Snapping / Arrow-Key Nudge | QoL | Medium | NEW |
| -- | Warrior Shield Block bar | Class | -- | **Done** (`e02c2f3`) |
| -- | 30/s update limiter | Performance | -- | **Done** (`5d3648c`) |
| -- | WoW Forever support (energy tick, five-second rule, druid mana, combo points) | Platform | -- | **Done** (uncommitted) |

### Recommended next picks (value ÷ effort)

1. **#29 + #28 (`reset`) + #47.** About 20 lines in total, and gives users a way to recover after codereview `N1`.
2. **#10 Smooth fill.** One argument per `SetValue` call, now that interpolation is native.
3. **#43 Rune sorting and engine-driven fill.** A feature and a performance fix (codereview 1.2) in one.
4. **#18 Retail Feral combo points.** Port the Forever code; fixes the biggest class gap.
5. **#45 Generic tracked-buff bar.** One extraction of the Warrior code delivers #23, #24 and more.
