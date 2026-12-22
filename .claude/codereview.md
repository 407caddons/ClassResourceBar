# ClassResourceBar -- Comprehensive Code Review

**Date:** 2026-11-27
**Previous review:** 2026-02-14 (committed in `5d3648c`, 2026-08-13). It is used as the baseline here.
**Reviewer:** Claude (automated code review, daily prompt)
**Scope:** All `.lua` and `.toc` files in the **uncommitted working tree** (`main` @ `e02c2f3` plus local edits to `Core.lua` and `MonkStaggerBarConfig.lua`, and the untracked `Forever.lua` and `ClassResourceBar_Camelot.toc`).

**Files Reviewed:**
- `ClassResourceBar.toc` (Retail, Interface 120105), `ClassResourceBar_Camelot.toc` (WoW Forever, Interface 16001) **[new scope]**
- `Core.lua`, `MonkStaggerBarConfig.lua`
- `Monk.lua`, `DeathKnight.lua`, `DemonHunter.lua`, `Druid.lua`, `Evoker.lua`, `Warrior.lua`
- `Paladin.lua`, `Hunter.lua`, `Warlock.lua`, `Mage.lua`, `Priest.lua`, `Rogue.lua`, `Shaman.lua`
- `Forever.lua` **[new scope]**

### Status legend

Baseline item IDs (1.1 to 6.8) are kept stable so daily runs can be diffed. New findings use IDs `N1`, `N2` and so on.

| Tag | Meaning |
|-----|---------|
| **FIXED** | Resolved since the baseline |
| **PARTIAL** | Mitigated but not fully resolved |
| **OPEN** | Still present as described (line refs updated) |
| **CORRECTED** | The baseline claim was wrong or overstated; restated accurately |
| **NEW** | First reported in this review |

---

## Changes Since Last Review (2026-02-14)

**Code changes:**
- `5d3648c` (2026-08-13):
  - Added `addon.OnLayoutUpdate` to Monk and Druid.
  - Fixed the Monk config stagger color keys and added a migration for the legacy keys.
  - Added a centralized 30 Hz update limiter (`limitUpdates`, on by default).
  - Changed the Monk stagger bar to render only the last non-secret sample.
- `e02c2f3` (2026-10-20): Warrior Protection now has a **Shield Block** duration bar, fed by Blizzard's Cooldown Viewer (works with secret values).
- Uncommitted:
  - WoW Forever support (`Forever.lua`, `_Camelot.toc`, `addon.isForever`).
  - Position handling rewritten around `ApplyPosition` and `SavePositionFromFrame` (CENTER-anchored, with `ClearAllPoints` first).
  - Forever config page; on Forever the config only builds General and Resources.

**Review results:**
- **Baseline items:**
  - 3 FIXED: 5.1, 5.4, and 3.2 (merged into 5.1).
  - 5 PARTIAL: 1.1, 1.2, 1.4, 6.3, 6.4.
  - 3 CORRECTED: 4.3 (count), 5.6, 6.5.
  - The rest are OPEN.
- **New findings:** 19 (`N1` to `N19`). The two most important:
  - **N1:** opening the config window silently clamps and overwrites the saved size or position.
  - **N2:** the Balance Druid Astral Power bar gets a second anchor and stretches to full height after a form change.

---

## Table of Contents

1. [Performance Issues](#1-performance-issues)
2. [Memory Leaks and Memory Optimization](#2-memory-leaks-and-memory-optimization)
3. [Code Readability and Organization](#3-code-readability-and-organization)
4. [DRY Violations and Repeated Patterns](#4-dry-violations-and-repeated-patterns)
5. [Potential Bugs and Error Handling](#5-potential-bugs-and-error-handling)
6. [Suggested Improvements](#6-suggested-improvements)
7. [New Findings (this review)](#7-new-findings-this-review)
8. [Summary of Priority](#summary-of-priority)

---

## 1. Performance Issues

### 1.1. PARTIAL: Monk `UpdateStagger()` runs on every update tick (Monk.lua:116-118)

**Was CRITICAL; now MODERATE.** Core now throttles `addon.ModuleOnUpdate` to 30 Hz when `MonkStaggerBarDB.limitUpdates` is true. That is the default (`Core.lua:20`), and the throttle lives at `Core.lua:190-211`. What remains:
- Unticking "Limit Updates to 30/Second" (`MonkStaggerBarConfig.lua:289-293`) restores per-frame execution.
- Each tick still runs the full routine unconditionally: `UnitStagger`, `UnitHealthMax`, `string.format`, the color branch and `SetStatusBarColor`. It does this even when nothing has changed.
- `UNIT_HEALTH` (Monk.lua:107-108) also calls `UpdateStagger()`, so health changes trigger extra updates on top of the ticks.

**Recommended fix:**
- Skip the update when `safeStagger` and `safeMaxHealth` match the previous tick: return before `SetText` and `SetStatusBarColor`.
- Consider 10 to 15 Hz for stagger specifically. It decays over 10 seconds, so 30 Hz text updates gain nothing.

### 1.2. PARTIAL: Death Knight `UpdateRunes()` runs on every update tick (DeathKnight.lua:54-56, 119-138)

**Was CRITICAL; now MODERATE.** Same story: the work now runs at 30 Hz by default and per-frame if the limiter is off. Additional points:
- `RUNE_POWER_UPDATE` is registered (DeathKnight.lua:61), but the handler ignores it (DeathKnight.lua:62-66). The event was clearly meant to drive updates. See `N14`.
- Ready runes are re-set to `SetMinMaxValues(0,1)`, `SetValue(1)` and the ready color on every tick.

**Recommended fix:**
- Use `RUNE_POWER_UPDATE` to snapshot the rune state.
- Keep a tick only while at least one rune is recharging, and only call `SetValue(GetTime())` on recharging runes.
- Simpler alternative: give each rune a `Cooldown` frame, or use `StatusBar:SetTimerDuration` (already used in Warrior.lua:85). The client then animates the fill, and no Lua tick is needed at all.

### 1.3. OPEN: Color tables re-read on every update

This is unchanged in every class module. For example:
- `DeathKnight.lua:120-121`, now at 30 Hz
- `Monk.lua:167-185` and `Monk.lua:200`
- `Druid.lua:112-145`
- `Warrior.lua:178` and `Warrior.lua:223`
- `Forever.lua:168`, `177` and `185-191`. Forever runs at 30 Hz, so this includes per-block `SetColorTexture` calls on every tick.

**Recommended fix:** unchanged.
- Apply colors once, at init and from the config color setters.
- Have the config call a per-module `addon.OnColorUpdate()` hook instead of the value-update function.

### 1.4. PARTIAL: `string.format()` per tick in Monk stagger (Monk.lua:164)

Now runs at 30 Hz instead of every frame. It is fully resolved by the change-detection fix in 1.1.

### 1.5. OPEN: Redundant `SetStatusBarColor` on every power event

Examples:
- `Warrior.lua:178-179` and `Warrior.lua:223-224`
- `DemonHunter.lua:71-72`
- `Hunter.lua:61-62`
- `Rogue.lua:87-88`
- every mana update in Evoker, Paladin, Warlock, Mage, Priest and Shaman

It is cheap but wasteful, and the fix is the same as 1.3.

### 1.6. OPEN: Evoker redundant branch (Evoker.lua:63-68)

Both branches still call `addon.UpdateEvokerResources()`. Collapse it to a single call. Either filter by token or don't, but don't keep both.

### 1.7. OPEN: `OnSizeChanged` global lookups (Core.lua:171-180)

This is unchanged and minor. `SavePositionFromFrame` (Core.lua:242-243) adds the same `_G["MSBX"]`/`_G["MSBY"]` pattern.
- Have `MonkStaggerBarConfig.lua` register its sliders in a table, for example `addon.configSliders.width`.
- Core can then call that table without going through `_G`.

---

## 2. Memory Leaks and Memory Optimization

### 2.1. OPEN (LOW in practice): Fallback color tables allocated in hot paths

The inline fallback table literals are still present:
- `DeathKnight.lua:115`
- `DeathKnight.lua:120-121`, which runs at 30 Hz

These only allocate when the saved key is nil. With the current defaults these keys always exist, so the real cost is low. Still, `RP_COLOR` is defined at `DeathKnight.lua:9` and never used here. Use file-level constants, as Forever.lua does with `POWER_COLORS` (Forever.lua:31-37), which allocates nothing.

### 2.2. OPEN: Minimap drag closure per drag (Core.lua:377-388)

This is unchanged and minor. Hoist the `OnUpdate` function to a local.

### 2.3. OPEN: All config pages built eagerly (MonkStaggerBarConfig.lua:878-895)

On Retail, all 14 pages are still built on the first `/msb`. Forever builds only 2, so the split by client is already there.
- Building pages lazily inside `SwitchTo` would cut this down.
- Defaulting to the player's class page would make it cheaper still (see 6.4).

### 2.4. OPEN: Excess block frames

These counts are unchanged:
- Evoker: 10 blocks (Evoker.lua:37)
- Mage: 10 blocks (Mage.lua:43)
- Rogue: 10 blocks (Rogue.lua:37)
- Forever: 10 blocks (Forever.lua:23, 282)

This costs little memory. Creating blocks lazily up to `UnitPowerMax` would be cleaner. Note that **Monk and Paladin have the opposite problem**: they hard-code too few blocks (see `N15`).

### 2.5. OPEN: Event frames are anonymous locals

This is unchanged in every module, for example `Warrior.lua:128` and `Forever.lua:296`. Fine for now. It becomes a real problem if per-module enable or disable is ever added (see 6.7).

---

## 3. Code Readability and Organization

### 3.1. OPEN: Legacy "Monk Stagger Bar" naming

The user-facing strings are still legacy:
- Minimap tooltip: `"Monk Stagger Bar"` (Core.lua:403)
- Config title: `"Monk Stagger Bar Config"` (MonkStaggerBarConfig.lua:196)

These are two one-line changes. The SavedVariables name must stay as it is (see features #17).

### 3.2. FIXED: merged into 5.1

The baseline entry contained contradictory "Wait -- actually" reasoning. The substance (Monk and Druid not defining `OnLayoutUpdate`) is tracked and now fixed as 5.1.

### 3.3. OPEN: Inconsistent function naming

This is unchanged. Warrior now adds `addon.UpdateShieldBlock`, which follows the un-prefixed style of `UpdateRage` and `UpdateFury`. Forever uses `UpdateForeverResources`.

### 3.4. OPEN: Conversational comments

Still present:
- `Monk.lua:112-115`, `170-175`, `256-259` and `296-302`
- `Druid.lua:163-170` and `198-212`
- `MonkStaggerBarConfig.lua:297` and `303-304`, the "Smooth" texture placeholder notes
- `MonkStaggerBarConfig.lua:959-960`, a stale `PLACEHOLDER FOR NEW CONFIG FUNCTIONS` trailer
- `Core.lua:120-121`

By contrast, the new code in `Forever.lua` and `Warrior.lua` is well commented. Use its style as the model.

### 3.5. OPEN: Indentation (Monk.lua:183)

The extra indent in the `else` branch is still there.

---

## 4. DRY Violations and Repeated Patterns

### 4.1. OPEN: StatusBar + background + text pattern, now about 22 copies

The count has grown: Warrior has 2 copies (Warrior.lua:111-126) and Forever has a local `CreateBar`. **`Forever.lua:66-86` is already the factory the baseline asked for.** Move it into Core as `addon.CreateBar(parent)`, without the spark (or with the spark optional), and the Retail modules can adopt it one file at a time.

### 4.2. OPEN: Block creation pattern, now 7 copies

The copies are in Monk, Evoker, Paladin, Mage, Rogue, Forever (Forever.lua:282-294), and a StatusBar variant in Warlock. Same fix as 4.1: one `addon.CreateBlocks(parent, n)` in Core.

### 4.3. CORRECTED/OPEN: Texture fallback string repeated

The actual count is **30** occurrences across 16 files, not "~40" as the baseline said. Forever already has `DEFAULT_TEXTURE` and `GetTexture()` (Forever.lua:27, 51-53). Promote them to `addon.DEFAULT_TEXTURE` and `addon.GetBarTexture()` in Core.

### 4.4. OPEN: Event frame boilerplate repeated in 14 modules

Unchanged. See also `N5`: most of these copies also register unit events unfiltered.

### 4.5. OPEN: Mana bar update repeated about 8 times

Unchanged.

### 4.6. OPEN: Block update loop repeated

Unchanged. Forever.lua:182-200 adds another copy.

---

## 5. Potential Bugs and Error Handling

### 5.1. FIXED: Monk and Druid now define `addon.OnLayoutUpdate`

Both are now defined, at `Monk.lua:309-311` and `Druid.lua:234-236` (commit `5d3648c`). Resizing with the grip now relayouts both classes.

### 5.2. OPEN: Duplicate `energy` key in defaults (Core.lua:34 and Core.lua:52)

This is still present. It is harmless today because both values are identical, but see `N16`: the key is now **shared by three consumers**.

### 5.3. OPEN: Druid reads a color key that nothing writes (Druid.lua:123)

`Druid.lua:123` still reads `colors.druidEnergy`. Nothing writes that key, and there is no default for it. Meanwhile the Druid config "Energy Color" picker (MonkStaggerBarConfig.lua:480-488) writes `colors.energy`. As a result:
- The Druid energy color still cannot be changed.
- Changing it on the Druid page silently recolors the **Rogue** energy bar (Rogue.lua:87) and the **Forever** energy bar, because SavedVariables are account-wide.

**Fix:** decide between a dedicated `druidEnergy` key (add a default and point the picker at it) and the shared `energy` key (change Druid.lua:123).

### 5.4. FIXED: Monk config stagger color keys

The config now reads and writes `staggerLight`, `staggerModerate` and `staggerHeavy` (MonkStaggerBarConfig.lua:322-350). `Core.lua:100-113` migrates any legacy `light`, `moderate` and `heavy` values.

### 5.5. OPEN: Warlock uses the spec index, not the spec ID (Warlock.lua:91-92)

`local isDestro = (spec == 3)` is unchanged. `SPEC_DESTRUCTION = 267` (Warlock.lua:14) is still unused.

### 5.6. CORRECTED: "Anchor point accumulation" is real in exactly one place

The baseline overstated this. `SetPoint` with the **same anchor point** (for example `"TOPLEFT"` again) *replaces* that point; it does not add a second one. Anchors only accumulate when the same region receives **different** point names over its lifetime.

Every Retail module was audited:
- Monk, Evoker, Paladin, Warlock, Mage, Priest, Rogue, Shaman and DK each always use one point name per region.
- Warrior and Forever call `ClearAllPoints()` explicitly.

The one real case is the **Druid Astral Power bar**, which is now tracked as `N2`.

### 5.7. OPEN: No nil guard on the `GetSpecialization()` result (Warlock.lua:91-92)

Unchanged, and resolved together with 5.5.

### 5.8. OPEN: Unhiding the Blizzard bar forces `ReloadUI()` (MonkStaggerBarConfig.lua:283-286)

Unchanged. Clicking the checkbox triggers an immediate, unconfirmed reload.
- Keep the `OnShow` hook guarded by the option (it already is, at Core.lua:332).
- When the option is turned off, call `f:Show()` on frames the class actually uses.
- Fallback: show a `StaticPopup` confirmation before reloading.

---

## 6. Suggested Improvements

| ID | Status | Note |
|----|--------|------|
| 6.1 Centralized bar/block factory | OPEN | `Forever.lua:66-86` is a ready template (see 4.1) |
| 6.2 Shared split-layout helper | OPEN | Forever's `OnLayoutUpdate` (Forever.lua:203-266) is a 3-section generalization worth extracting |
| 6.3 Avoid OnUpdate when not needed | PARTIAL | A limiter now exists, but Core's `OnUpdate` still runs every frame for every class, and `CheckFlyingState` calls `SetAlpha(1)` every frame (`N7`). Warrior and Forever now also install `ModuleOnUpdate` (`N8`, `N9`) |
| 6.4 Only show relevant class page | PARTIAL | Done for Forever (General + Resources only). Retail still shows 13 class pages and opens on General |
| 6.5 `ClearAllPoints` pattern | CORRECTED | Only needed where point names differ (see 5.6 and `N2`). Still good hygiene for new code |
| 6.6 Legacy strings | OPEN | See 3.1 |
| 6.7 Module teardown | OPEN | Unchanged |
| 6.8 Deep-merge colors on upgrade | OPEN | `Core.lua:93-97` is still shallow, so new color keys (for example `shieldBlock`) never reach existing users' `colors` table. Modules mask this with local fallbacks. The merge also assigns default sub-tables **by reference** (`MonkStaggerBarDB[k] = v`), so if a top-level table key were missing, the DB would alias `defaults` |

---

## 7. New Findings (this review)

### N1. FIXED (2026-11-27, uncommitted) / was HIGH: Opening the config silently clamps and overwrites saved size and position

**Fix applied:** `addon.SIZE_LIMITS` in Core (50-1000 × 5-200) is shared by `SetResizeBounds` (falling back to `SetMinResize`/`SetMaxResize`) and the width/height sliders. The X/Y slider range now covers `UIParent` (at least ±1000). `CreateSlider`'s initial `SetValue` and `UpdateLayout`'s slider sync are both wrapped in `isUpdating`, so a slider never writes a clamped value back.

**Where:**
- `MonkStaggerBarConfig.lua:56-58` (`slider:SetValue(getFunc())` during creation)
- `MonkStaggerBarConfig.lua:220-246` (slider ranges: width 50-500, height 5-100, x and y -1000 to 1000)
- `Core.lua:130` (`SetResizable(true)` with no `SetResizeBounds`)

**Mechanism:**
1. `CreateSlider` sets the initial value with no `isUpdating` guard.
2. `Slider:SetValue` clamps to the slider's range and fires `OnValueChanged`.
3. That calls `setFunc(clampedValue)`, which writes to `MonkStaggerBarDB` and calls `UpdateLayout()`.

The values outside those ranges are reachable through normal use:
- The resize grip has no bounds, so width above 500 or height above 100 can be dragged directly.
- With pixel-perfect UI scale on an ultrawide monitor, UIParent is wider than 2000 units, so dragging the frame near a screen edge produces |x| > 1000.

**Failure scenario:** grip-resize the bar to 650×24, `/reload`, then type `/msb`. The bar snaps to 500 wide and the new width is saved. The same happens to an x of 1400, which jumps to 1000.

**Secondary effects:**
- Building the config calls every page's `setFunc` once, which triggers about 20 redundant `UpdateLayout`/`OnLayoutUpdate` calls.
- Without resize bounds, the frame can be shrunk to near zero. Block widths such as `(w - GAP*(n-1))/n` (Forever.lua:233, Warlock.lua:158) then go negative.

**Fix:**
- Wrap the initial `SetValue` in `slider.isUpdating = true … false`.
- Call `frame:SetResizeBounds(50, 5, 1000, 200)` (or similar) in `Core.lua`.
- Widen the slider ranges, or derive them from `UIParent:GetWidth()` and `UIParent:GetHeight()`.

### N2. NEW / HIGH: Balance Druid Astral Power bar stretches to full height after a form change

**Where:** `Druid.lua:181-194`, together with the calls at `Druid.lua:201`, `204` and `213`.

- In Moonkin or caster form, `SetSplit(astralBar, manaBar)` anchors `astralBar` by **TOPLEFT**.
- In Bear or Cat form, `SetSplit(rageBar, astralBar)` and `SetSplit(energyBar, astralBar)` anchor it by **BOTTOMLEFT**.
- `ClearAllPoints()` is never called, so after one shift the bar holds both anchors.
- With TOPLEFT and BOTTOMLEFT both set to the frame, the height comes from the anchors and `SetSize` is ignored.

**Failure scenario:**
1. A Balance druid logs in, in Moonkin. Astral Power is on top and correct.
2. They shift to Bear. Astral Power now covers the whole frame, overlapping the Rage bar.
3. The overlap persists across later shifts until `/reload`.

**Fix:** call `bar:ClearAllPoints()` at the top of `SetSplit` for `top` and `bottom`, and in the caster branch for `manaBar` (Druid.lua:228-230).

### N3. NEW / MEDIUM: Monk config: a dead slider, a hard-coded ratio and a missing color picker

- **Dead slider:** "Mana Bar Height %" (`MonkStaggerBarConfig.lua:353-358`, `monkManaRatio`) does nothing. Mistweaver always uses full height, and the ratio is read and then discarded (`Monk.lua:298-305`).
- **Hard-coded ratio:** the Brewmaster energy and stagger split reads `MonkStaggerBarDB.monkEnergyRatio or 0.3` (`Monk.lua:260`). That key has no default and no slider, so BM users can't change it.
- **Missing picker:** `colors.monkEnergy` (`Core.lua:25`, read at `Monk.lua:200`) can't be changed in the config.

**Fix:**
- Repurpose the dead slider as "BM Energy Height %" (`monkEnergyRatio`, add a default of 0.3), or remove it.
- Add a "Energy Color" picker for `monkEnergy`.

### N4. NEW / MEDIUM: Stagger bar freezes while Stagger or max health is secret

**Where:** `Monk.lua:150-164`.

Since `5d3648c`, the bar *only* renders `addon.lastStagger` and `addon.lastMaxHealth`. Whenever the client marks those values secret (restricted combat), the bar, the text and the color all freeze at the last non-secret sample. That is exactly when a Brewmaster needs the bar most.

**Inconsistency in the codebase:**
- `Monk.lua:157-158` says rendering APIs "cannot safely consume secret values".
- `Warrior.lua:94-104` deliberately passes secret min/max/value straight into `StatusBar:SetMinMaxValues` and `SetValue`, calling a StatusBar a valid "secret-value sink".

The git history shows the raw-value version was removed on purpose ("Fix stagger for real", "Fixed secret value again"). **Don't simply revert it.**

**Suggested test:**
- Pass the raw `stagger` and `maxHealth` to `SetMinMaxValues` and `SetValue` (the sink).
- Use the cached safe values only for the text, the percentage and the color thresholds, which need Lua arithmetic and comparisons.
- If the client accepts this, the fill stays live in combat and only the number goes stale.
- `C_Secrets.ShouldUnitHealthMaxBeSecret` and `C_Secrets.GetPowerTypeSecrecy` (12.0 `SecretUtil`) can tell the code ahead of time which path to take.

### N5. FIXED (2026-11-27, uncommitted) / was MEDIUM: Unit events registered for every unit instead of the player

**Fix applied:** all 27 `RegisterEvent("UNIT_…")` calls in the 13 Retail modules are now `RegisterUnitEvent("UNIT_…", "player")`, which also fixes the DH `UNIT_MAXPOWER` case. The now-redundant `arg1 == "player"` checks were left in place (harmless).

There are 27 `RegisterEvent("UNIT_…")` calls across the Retail modules and only 3 `RegisterUnitEvent` calls, all in Forever (Forever.lua:300-302).
- In a 20 to 40 player raid, `UNIT_POWER_UPDATE`, `UNIT_MAXPOWER`, `UNIT_HEALTH` (Monk.lua:90) and especially `UNIT_AURA` (Warrior.lua:131) fire for every group member and nameplate unit.
- Each event calls the Lua handler, which then discards it with `arg1 == "player"`.

**Real bug inside this finding:** `DemonHunter.lua:47` has no `arg1 == "player"` check. Every unit's `UNIT_MAXPOWER` calls `UpdateFury()`.

**Fix:** `eventFrame:RegisterUnitEvent("UNIT_POWER_UPDATE", "player")` and so on. Forever.lua already shows the pattern. The `arg1` checks can then be dropped.

### N6. NEW / LOW: `PLAYER_SPECIALIZATION_CHANGED` fires for group members too

12.0's API docs list `PLAYER_SPECIALIZATION_CHANGED -> unitTarget` (ApiDoc `Unit.md`). It fires when a **party or raid member** changes spec, and none of these handlers check `arg1`:
- Monk.lua:104
- Druid.lua:89
- Evoker.lua:72
- Warrior.lua:143, which also schedules `FindShieldBlockViewerFrame`
- Paladin, Warlock, Mage, Priest, Rogue, Shaman and DH

So the player's whole layout is rebuilt whenever a groupmate respecs.

**Fix:** register `ACTIVE_PLAYER_SPECIALIZATION_CHANGED` (player only, also listed in `Unit.md`), or use `RegisterUnitEvent("PLAYER_SPECIALIZATION_CHANGED", "player")`.

### N7. NEW / LOW: `CheckFlyingState` calls `SetAlpha(1)` every frame when the option is off

**Where:** `Core.lua:282-286`, called from the per-frame `OnUpdate` at `Core.lua:194-196`.

When `hideWhileFlying` is false, which is the default, every frame resets the frame's alpha to 1. The cost is small, but it also **stomps on any other alpha logic**. It blocks features such as an opacity slider or combat fade (features #1, #4).

**Fix:**
- Apply alpha only when the computed state changes.
- When the option is unticked, restore alpha once, from the config setter.

### N8. NEW / MEDIUM: Warrior polling overhead

- **Spec lookups every tick:** `ModuleOnUpdate` calls `IsProtection()` on every tick (`Warrior.lua:164-168`). That is `GetSpecialization` plus `GetSpecializationInfo`, 30 times a second, for **every** Warrior spec, including Arms and Fury, which never show the bar.
  - `UpdateShieldBlock()` and `OnLayoutUpdate()` repeat the same lookup.
  - Fix: cache `isProt` on spec and talent events, and only install `ModuleOnUpdate` while Protection.
- **Pool scans on aura events:** `UpdateShieldBlock()` calls `FindShieldBlockViewerFrame()` on every player `UNIT_AURA` while Shield Block is inactive and you're out of combat. In combat it does the same whenever no source has been found yet (`Warrior.lua:199-202`).
  - Each call enumerates two Cooldown Viewer pools, with a `pcall` per child.
  - It also allocates a new `viewerNames` table on every call (`Warrior.lua:65`). Hoist that table to file scope.
- **Duplicate timer calls:** init schedules `C_Timer.After(1)` and `After(3)` (`Warrior.lua:159-160`). `PLAYER_LOGIN` and `PLAYER_ENTERING_WORLD` schedule another (`Warrior.lua:152`). This is harmless but redundant.

The Shield Block approach itself (mirroring Blizzard's Cooldown Viewer instead of reading restricted auras) is good. It is the right template for other aura-driven features (see features.md).

### N9. NEW / MEDIUM: Forever polls the full resource update at 30 Hz

**Where:** `Forever.lua:313-315`.

`ModuleOnUpdate` runs all of `UpdateForeverResources()` on every tick, even when only the spark needs to move. Each tick does:
- 3 to 5 `UnitPower`/`UnitPowerMax` calls
- `SetMinMaxValues`, `SetValue`, `SetText` and `SetStatusBarColor` on 1 or 2 bars
- `SetColorTexture` on every filled combo block, and `GetComboPoints`

**Fix:**
- On each tick, sample only `UnitPower(ENERGY)` and `UnitPower(MANA)`, which the tick and five-second-rule tracking need, then reposition the spark.
- Refresh bar values, text and blocks from `UNIT_POWER_UPDATE` (or `UNIT_POWER_FREQUENT`) and from layout events.

### N10. FIXED (2026-11-27, uncommitted) / was LOW: Forever five-second rule restarts on any mana loss

**Fix applied:**
- The five-second rule now restarts on `UNIT_SPELLCAST_SUCCEEDED` (player only) when `GetSpellPowerCost` (or `C_Spell.GetSpellPowerCost`) shows a mana cost.
- If the cost can't be read, a cast and a mana drop within 1 second of each other count as a spend.
- A mana drop on its own, such as an enemy drain, no longer restarts the rule.

**Where:** `Forever.lua:126-133`.

Any drop in mana restarts the five-second timer. That includes mana drained by enemies (Mana Burn, Viper Sting, Drain Mana), which doesn't actually interrupt spirit regen. The spark will then show a five-second window that isn't real.

**Fix:** gate it on `UNIT_SPELLCAST_SUCCEEDED` for the player, together with a mana drop seen in the same frame.

The energy-tick heuristic (`Forever.lua:116-124`, re-anchor on a gain at least 1.8 seconds after the last tick) is reasonable. Out-of-band gains landing more than 1.8 seconds after a tick can shift the anchor; document that this is an approximation.

### N11. NEW / LOW: Forever combo point values skip the secret guard

**Where:** `Forever.lua:100-106` and `190`.

`GetComboPointCount()` compares `cp == 0`, and the block loop uses `i <= cp`, without the `IsSecret` guard used everywhere else in the file. This is harmless if Forever never marks combo points secret. For consistency, wrap it the way `GetMaxComboPoints` does.

### N12. NEW / MEDIUM (verify in game): Blizzard resource frame list may be stale, and it hides totems

**Where:** `Core.lua:303-313`.

- **Possibly stale name:** `ComboPointPlayerFrame` is the Legion-to-Shadowlands name. Since Dragonflight, Retail uses per-class frames (`RogueComboPointBarFrame` and `DruidComboPointBarFrame`). If that's right, "Hide Blizzard Resource Bar" no longer hides Rogue and Feral combo points.
  - Check with `/dump RogueComboPointBarFrame, ComboPointPlayerFrame` on a Rogue.
  - Also check `PaladinPowerBarFrame`, `PriestBarFrame` and `EssencePlayerFrame` the same way.
- **Totem timers hidden:** `TotemFrame` is not a class resource bar. It shows totem and guardian timers for Shaman, and also DK ghouls, Monk statues and Paladin Consecration. Hiding it removes those timers. Make it a separate option, or drop it from the list.

### N13. NEW / LOW (plausible, verify): Mage Arcane Charge blocks may show on Fire or Frost

**Where:** `Mage.lua:103-115` compared with `Mage.lua:132-162`.

- `OnLayoutUpdate` hides the charge blocks when the spec isn't Arcane.
- `UpdateMageResources()` (which runs on every `MANA` power update) then calls `:Show()` on any block where `i <= UnitPowerMax("player", ArcaneCharges)`, with no spec check.

If that API returns more than 0 for Fire or Frost, the blocks reappear on top of the full-height mana bar. Even if it returns 0 today, the update function shouldn't override the layout.

**Fix:** store `isArcane` in the layout function, and skip the charge loop when it's false.

### N14. NEW / LOW: Death Knight small issues

- **Dead event:** `RUNE_POWER_UPDATE` is registered but never handled (`DeathKnight.lua:61-66`). See 1.2.
- **Initial color ignores the saved color:**
  - The Runic Power bar's first color is the hard-coded `RP_COLOR` (`DeathKnight.lua:21`). Init never calls `UpdateRunicPower()`, so a custom color doesn't apply until the first RP change.
  - Rune bars likewise start with a literal color (`DeathKnight.lua:40`).
- **No refresh on max power:** there is no `UNIT_MAXPOWER` or `PLAYER_ENTERING_WORLD` refresh, so after a talent swap the Runic Power max can be stale until RP changes.
- **No rune sorting:** runes display in slot order, while Blizzard's default frame sorts them with ready runes first. See features.md.

### N15. NEW / LOW: Hard-coded block counts can index past the array

- **Monk Chi:** 6 blocks are created (`Monk.lua:73`). Layout loops `for i = 1, maxChi` and indexes `chiBlocks[i]` (`Monk.lua:286-290`). If max Chi ever goes above 6, this errors with "attempt to index a nil value". Clamp with `math.min(maxChi, #chiBlocks)`.
- **Paladin Holy Power:** the layout always divides the width by 5 (`Paladin.lua:134-138`). If max Holy Power changes, the blocks keep the wrong widths: the hidden 5th block leaves a gap, and a 6th would never show. Use `UnitPowerMax`, as Warlock does (`Warlock.lua:154-158`).

### N16. NEW / LOW: One `colors.energy` key shared by Rogue, Druid's picker and Forever

`colors.energy` is written by the Druid page (`MonkStaggerBarConfig.lua:486`), the Rogue page (`:771`) and the Forever page (`:872`). Because `MonkStaggerBarDB` is **account-wide** (the `## SavedVariables` line, not `SavedVariablesPerCharacter`), one picker recolors every character's energy bar.
- This may be intended for Rogue and Forever.
- Combined with 5.3, it means the Druid picker affects Rogues but not Druids.
- Account-wide storage also means position and size are shared by all characters. That is worth surfacing to users; see features #39.

### N17. NEW / LOW: Config UI rough edges

- **No close button:** the default close button is deliberately hidden as "Broken/Unclickable" (`MonkStaggerBarConfig.lua:198-200`), and nothing replaces it. Only ESC (`UISpecialFrames`) or re-running `/msb` closes the window. Add a `UIPanelCloseButton` anchored at TOPRIGHT.
- **Wrong texture:** the "Smooth" texture is `Interface\\Buttons\\UI-Listbox-Highlight` (`:297-304`). That is a highlight texture, not a status bar texture, and it renders as a faint glow.
- **Dead code:**
  - `activePage` (`:4`, `:909`) is written but never read.
  - The trailing placeholder comment (`:959-960`) is stale.
- **Lock state not restored:** the "Unlock Frame" checkbox always initializes unchecked (`:249`). If the user closes the config while unlocked, the frame stays mouse-enabled and the next session's checkbox state is wrong only until `/reload`.

### N18. NEW / LOW (future-proofing): Deprecated dropdown API

`CreateDropdown` (`MonkStaggerBarConfig.lua:141-176`) uses the legacy `UIDropDownMenu_*` API. Blizzard replaced it with the `Menu`/`WowStyle1DropdownTemplate` system in 11.0. The legacy API still works, but it is what breaks first in major patches. Low priority, but worth doing while the config is being touched.

### N19. NEW / DOC: `CLAUDE.md` describes the config incorrectly

The project `CLAUDE.md` says the config is "registered with WoW's `Settings.RegisterAddOnCategory`". In fact it is a standalone `BasicFrameTemplateWithInset` frame (`MonkStaggerBarConfig.lua:185`) opened by `/msb` or the minimap button; there is no Settings panel entry. Either update the doc, or add a small Settings canvas category that opens `/msb` (see features #40).

---

## Summary of Priority

| Priority | ID | Issue | File(s) | Status |
|----------|----|-------|---------|--------|
| -- | N1 | Opening config clamps and overwrites size and position; no resize bounds | MonkStaggerBarConfig.lua, Core.lua | FIXED (uncommitted) |
| HIGH | N2 | Balance Druid astral bar double-anchored, stretches after a form shift | Druid.lua | NEW |
| HIGH | 5.3 | Druid energy color can't be changed; the picker recolors Rogue/Forever instead | Druid.lua, Config | OPEN |
| HIGH | 6.8 | Shallow defaults merge; new color keys never reach existing users | Core.lua | OPEN |
| HIGH | 4.1 / 4.2 | Bar and block creation duplicated about 22 and 7 times (Forever.lua has the factory) | All modules | OPEN |
| MEDIUM | N4 | Stagger bar freezes while values are secret (inconsistent with the Warrior approach) | Monk.lua | NEW |
| MEDIUM | N3 | Monk: dead mana slider, hard-coded BM ratio, no energy color picker | Monk.lua, Config | NEW |
| -- | N5 | Unit events not unit-filtered; DH `UNIT_MAXPOWER` has no player check | All Retail modules | FIXED (uncommitted) |
| MEDIUM | N12 | Blizzard frame list may be stale (`ComboPointPlayerFrame`); `TotemFrame` side effect | Core.lua | NEW (verify) |
| MEDIUM | N8 | Warrior: spec lookups at 30 Hz, pool scans on aura events | Warrior.lua | NEW |
| MEDIUM | N9 | Forever: full resource refresh at 30 Hz for a spark | Forever.lua | NEW |
| MEDIUM | 1.1 / 1.2 | Stagger and runes recomputed every tick (now 30 Hz by default) | Monk.lua, DeathKnight.lua | PARTIAL |
| MEDIUM | 5.5 | Warlock uses spec index 3 instead of spec ID 267 | Warlock.lua | OPEN |
| MEDIUM | 2.3 | Config builds all 14 Retail pages eagerly | Config | OPEN |
| MEDIUM | 5.8 | Unchecking "Hide Blizzard bar" force-reloads without confirmation | Config | OPEN |
| LOW | N13 | Mage charge blocks may show for Fire/Frost | Mage.lua | NEW (verify) |
| LOW | N15 | Monk Chi and Paladin Holy Power hard-coded block counts | Monk.lua, Paladin.lua | NEW |
| LOW | N6 | Spec-change event fires for group members | Most modules | NEW |
| LOW | N7 | `SetAlpha(1)` every frame when hide-while-flying is off | Core.lua | NEW |
| LOW | N14 | DK: dead `RUNE_POWER_UPDATE`, initial colors ignore settings | DeathKnight.lua | NEW |
| LOW | N16 | Account-wide shared `energy` color key | Core.lua, Config | NEW |
| LOW | N17 | No close button, bad "Smooth" texture, dead code | Config | NEW |
| LOW | N11 | Forever unguarded combo values (N10 FIXED, uncommitted) | Forever.lua | NEW |
| LOW | N18 | Legacy `UIDropDownMenu` API | Config | NEW |
| LOW | 1.3 / 1.5 / 2.1 | Colors re-read and re-applied on every update | All modules | OPEN |
| LOW | 5.2 | Duplicate `energy` key in defaults | Core.lua | OPEN |
| LOW | 3.1 / 6.6 | Legacy "Monk Stagger Bar" strings | Core.lua, Config | OPEN |
| LOW | 3.4 / 3.5 | Conversational comments, indentation | Monk, Druid, Config | OPEN |
| LOW | 1.6 | Evoker redundant branch | Evoker.lua | OPEN |
| LOW | 2.4 | 10 pre-allocated blocks where 4-7 are needed | Evoker, Mage, Rogue, Forever | OPEN |
| DOC | N19 | `CLAUDE.md` says the config uses `Settings.RegisterAddOnCategory` (it doesn't) | .claude/CLAUDE.md | NEW |
| -- | 5.1 | Monk/Druid `OnLayoutUpdate` | Monk.lua, Druid.lua | FIXED |
| -- | 5.4 | Monk stagger color keys | Config, Core.lua | FIXED |
| -- | 5.6 / 6.5 | Anchor accumulation (only Druid astral bar is real; see N2) | -- | CORRECTED |

### Suggested next steps (smallest effort, biggest win)

1. **N1:** add an `isUpdating` guard around the initial `SetValue` in `CreateSlider` and a `SetResizeBounds` call. About 5 lines.
2. **N2:** add `ClearAllPoints()` in Druid `SetSplit`. About 3 lines.
3. **5.3:** change `Druid.lua:123` to `colors.energy`, or add a `druidEnergy` default and point the picker at it. 1 to 3 lines.
4. **5.5:** use `GetSpecializationInfo(spec) == SPEC_DESTRUCTION`. 1 line.
5. **N5:** switch to `RegisterUnitEvent(..., "player")` everywhere. Mechanical, about 30 lines.
6. **6.8:** deep-merge `defaults.colors`. About 6 lines.
7. **3.1:** rename the two "Monk Stagger Bar" strings. 2 lines.
