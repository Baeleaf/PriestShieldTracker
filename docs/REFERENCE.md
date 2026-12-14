# PriestShieldTracker detailed reference

For the short player guide, see [README](../README.md). This page contains detailed behavior, troubleshooting notes, development information, and testing steps.

## Compatibility

| WoW client | Support |
| --- | --- |
| WoW Forever 1.60.1 | Supported target; interface `16001`, game type `camelot`. Tested interactively during development. |
| Retail | Not supported or advertised. |
| Classic Era, Hardcore, Anniversary, or progression Classic | Not supported or advertised. |

This matches [WeakenedSoulTracker's published version coverage](https://www.curseforge.com/wow/addons/weakenedsoultracker/files/all), which lists Forever 1.60.1. PriestShieldTracker is a separate addon and does not require WeakenedSoulTracker. Additional client support would need a separate compatibility implementation and in-game validation, not just a different interface number.

## Install

Extract the **PriestShieldTracker** folder into your WoW `_forever_/Interface/AddOns` folder. Restart the client if the addon is new, then enable PriestShieldTracker on your priest. Earlier builds have been tested in game; each new update still needs an in-game check.

The manifest restricts loading to Forever. Install only this repository's PriestShieldTracker folder; WeakenedSoulTracker is optional and is not modified by PriestShieldTracker.

## Use

Open **Esc > Edit Mode** to show PriestShieldTracker's Shield Ready and absorb bars groups, plus the Shadowform reminder when Shadowform is learned. Click an element to edit its settings or drag it to move it. **Move entire display** moves both shield groups together; the reminder moves independently.

The menu starts hidden and follows the selected group. Clicking outside both the element groups and the menu clears the selection and hides the menu, while leaving Edit Mode open. Clicking or dragging controls inside the menu keeps it open. The selected group is highlighted until you click elsewhere.

Drag the **PriestShieldTracker** title bar to move the settings panel. It stays within the screen and remembers its position across reloads. Moving the menu does not move either display group.

Each group has independent **Enabled**, **Group size**, **Text size**, and **Hide display text** controls in its Edit Mode window. The shield groups also have a **Keep numbers** sub-option. Shield Ready has **Icon size**, **Show icon**, **With cross / Without cross** radios, and **Invert countdown**. The absorb group has **Bar width**, **Bar height**, and **Scale absorb bar to maximum health**. Shadowform has **Icon size** and **Show icon**. Turning **Enabled** off hides that group during play, while its selection area remains available in Edit Mode. **Reset group** restores only the selected group, including its display choices and layout. **Reset appearance** changes only the bar style and palette. **Save** finishes editing and closes Edit Mode.

Left-click the minimap shield to open settings; left-click again to close them. Right-click toggles Edit Mode. Middle-click hides the button. To restore it, type `/pst settings` and enable **Show minimap button** at the top of the page. The visibility and drag position are saved per character. Hover over the button for its shortcuts.

![PriestShieldTracker Edit Mode showing movable priest shield groups and text, icon, and group size settings](images/priestshieldtracker-edit-mode.png)

*Move and resize your display in Edit Mode, with separate text and icon controls.*

PriestShieldTracker settings save automatically per character as they change. They currently apply across Blizzard layout presets; Blizzard's Save/Discard actions do not revert these separate addon settings. Editing closes on combat entry, and does not automatically reopen afterward when entered through Blizzard Edit Mode.

`/pst` or `/priestshieldtracker` opens the same Edit Mode workflow. If Blizzard Edit Mode is unavailable, it opens PriestShieldTracker's standalone editor.

| Command | Effect |
| --- | --- |
| `/pst test` | Toggle a looping demonstration; automatically ends on entering combat. |
| `/pst edit` | Open Edit Mode and PriestShieldTracker's settings. |
| `/pst calibrate` | Treat current absorbs as full; use immediately after a fresh shield outside combat. |
| `/pst reset` | Restore the default position, size, and lock. |
| `/pst status` | Show whether native timer setup succeeded. |

Position, group offsets, group appearance, and the last readable absorb reference are saved separately for each character. The Shield Ready label, countdown, and icon always move together. The absorb bar, label, number, duration strip, and shield-expiration text move together as the shield group. Existing individual layouts are regrouped around the old label and absorb-bar positions, restoring consistent spacing inside each group. The old `/pst unlock`, `/pst lock`, `/pst width`, and `/pst scale` commands remain compatibility aliases; they are no longer needed to edit the display.

Every login or reload starts locked; editing previews are never restored from a previous session. `/pst reset` also restores both groups' appearance and positions. Samples use separate widgets from the live display, so preview values cannot remain on the live bar when editing ends.

## What the display means

### Animated bar styles (0.3.5)

Choose **Liquid**, **Potion (Simple)**, or **Potion (Ornate)** from **Bar style** in `/pst settings`. Liquid uses an antialiased curved edge, swirling layers, and bright drifting sparkles. The Potion styles share a tilting waterline, bubbles below its surface, native absorb-fill anchoring, and rounded interior masks. Simple retains the clear glass chamber; Ornate adds original bronze rails, engraved leaf motifs, and violet-gem end caps. Movement transitions and absorb changes stir the liquid, and the motion settles while idle; previews stir it automatically. All support every palette and keep labels above the artwork. Earlier `vial` and `potion` selections retain the simple look; the ornate choice saves as `potion_ornate`. Classic and Smooth remain available.

The fluid textures and simple chamber are original procedural artwork. The ornate frame uses original generated artwork in `assets/ornate-potion-shell.png`; no Lucid Vials graphics are included. To regenerate the media, install Pillow in a development environment and run `python scripts/build-fluid-media.py` and `python scripts/build-ornate-media.py`. Runtime and packaging use the checked-in TGA files and do not require Pillow. Liquid uses 128 padded atlas cells; Potion uses four motion levels of 128 cells each. Potion bodies and waterline masks anchor directly to the native fill texture. Animation does not allocate frames, read a protected health/absorb value, or measure the native fill texture.

### Shadowform reminder (0.3.5)

With the Shadowform talent selected, fighting an attackable NPC with a green difficulty level or higher shows **Not In Shadowform!** when the Shadowform buff is missing. The talent's learned spell identifies it when talent APIs are unavailable, including Forever's custom spell IDs. No stance bar or action-bar placement is required. Defaults are a static 24 px icon and 16 px localized text, with no background, border, or pulsing. Gray mobs, players, pets, friendly units, and enemies outside combat do not trigger it.

The reminder checks your target, focus, visible nameplates, and boss units. After a qualifying fight is detected, switching targets or losing your target does not dismiss it. Entering Shadowform or leaving combat hides it immediately. Dropping Shadowform again during that fight brings it back.

The active check uses the game's native current-form category, independently of any stance-bar entry, and checks player buffs by localized name and learned spell ID as fallbacks. A missing name match cannot override a positive ID match. `/pst shadowstatus` includes the active-state source and a readable native form category, or the word `protected` when that value cannot be read.

With Shadowform learned, open Edit Mode and click **Shadowform reminder**. Adjust **Enabled**, **Group size**, **Text size**, and **Icon size**, or drag its handle to move it. **Reset group** restores only the reminder's default sizes, position, and enabled state. The group automatically hides when Shadowform is not learned, including after a respec, without changing your saved preference or layout. Learning Shadowform again restores those settings. A manually disabled group retains a selectable handle in Edit Mode while talented. Position, sizes, and enabled state save per character, and an existing layout is preserved when updating. The live reminder does not capture mouse clicks or alter the shield displays.

Local in-game checks: preview the popup; fight a green-or-harder mob without Shadowform and enter Shadowform to clear it; leave combat without entering Shadowform to clear it; confirm a gray mob produces no reminder. Check the Enabled switch if you prefer to disable it.

If no reminder appears, target the mob during combat and run `/pst shadowstatus`. It reports whether Shadowform was learned from the talent rank or spellbook, whether its player buff is active, which difficulty API the client exposes, and why the target is excluded. It never prints protected values. The reminder uses the native unit difficulty API on current Forever clients, with the older level-color helper retained only as a fallback.

**Absorb** is the client's total remaining absorption, including other shields if present. It does not report damage already absorbed, nor isolate Power Word: Shield. The absorb bar disappears when total absorption reaches zero. The lower timer specifically follows Power Word: Shield and disappears when that aura breaks, expires, or is removed. Weakened Soul's countdown remains independent, so it can continue after your shield breaks. With no absorption or tracked auras, the display is hidden unless you are editing or previewing it.

The white edge marks remaining absorption, not a prediction of the next hit. The thin lower strip tracks time separately from shield strength.

Shield Ready's countdown is the remaining Weakened Soul duration, not a separate spell cooldown. The normal order is countdown, Shield Ready text, then shield icon. **Invert countdown** moves the countdown after the text-and-icon block. Hiding the wording closes that gap. **Show icon** toggles the icon, and the radio choices select plain or crossed artwork. All parts move as one group. The row disappears when the debuff ends. Both the HUD and settings preview share the same layout. The settings row is centered horizontally for the chosen text/icon combination, including icon-only layouts. Its sample countdown loops from 15.0 to 0.0, holds zero for 0.8 seconds, and starts again; reopening it resets the sample. This preview never modifies the live native duration binding. Countdown width includes padding for wide decimal digits at the configured font size, using a static sample rather than reading or measuring the live native countdown; wrapping is disabled.

Both countdowns use Blizzard's duration text bindings with a numeric formatter that rounds to the nearest 0.1 second and refreshes every 0.05 seconds. Whole seconds retain the decimal, such as `5.0`. Preview countdowns use the same one-decimal presentation.

Absorption refreshes immediately on player absorb, aura, health, and maximum-health events, and independently every 0.1 seconds. This catches missed events and unit values that settle after the initial event. The numeric amount is passed directly from `UnitGetTotalAbsorbs("player")`; it is not estimated by subtracting damage.

By default, the bar starts full for a fresh shield and keeps its starting absorb reference through damage. Readable absorb increases update this reference. An identified successful Power Word: Shield cast on yourself captures the new total, including an opaque native snapshot during combat. The cast target and spell must be readable; casts on others and failed casts do not reset the reference. Absorb events and a short cache-settling delay handle either spell/absorb event order. Restricted values remain in memory for native rendering and are never saved or compared in Lua.

If reloading with restricted absorption and no saved reference, the first observed amount becomes the scale; it may be a partially consumed shield. A new identified self-shield refreshes it. When the game withholds the cast identity or recipient, the previous reference remains until a readable increase or an identified self-shield. The bar continues to show total absorption, including other shields. No estimated shield formula is used.

Enable **Scale absorb bar to maximum health** in the **Absorb display** Edit Mode window to use maximum health as the full-bar scale. Turning it off restores the learned shield reference immediately. Both previews demonstrate the selected scaling. The numeric absorb always remains the game's reported amount.

Each Edit Mode group has its own **Hide display text** choice with no hover tooltip. In the two shield groups, its indented **Keep numbers** option retains the relevant amount and countdowns; turn it off to hide those numbers too. Shadowform supports icon-only or text-only reminders. These controls leave native duration bindings intact and defer changes to inaccessible native regions. Previous global text and number preferences migrate once into both shield groups, preserving explicit group choices; the old global values are then removed. Party/raid frame countdowns keep their separate settings. The main settings sections use larger headings and dividers, and the Shield Ready preview includes the selected icon, cross, countdown order, and text visibility.

## Forever restrictions

Layout and color changes check each native region's current access, rather than relying only on combat lockdown. In dungeons, aura objects can remain locked between pulls. Changes to locked regions wait until the game allows access again; Blizzard continues drawing the live timers. Pending changes retry once per second outside combat and on world transitions.

## Party and raid indicators

PriestShieldTracker includes the icon renderer and frame discovery from Weakened Soul Tracker 2.6.0 by nocktambule (MIT; see `licenses/WeakenedSoulTracker.txt`), adapted for access checks and deferred configuration. No files, saved variables, or running code from that addon are required. Disable WeakenedSoulTracker before testing to avoid duplicate indicators, then restart WoW once to load the new files.

The default is a 16-pixel icon in the top-right corner of Blizzard party and raid frames, with the game-drawn icon, cooldown swipe, remaining seconds, and a red border for your applications. The countdown turns green in the last three seconds. Icons do not intercept targeting or click-casting. Classic party frames, compact party frames, and both grouped and ungrouped compact raid frames are supported. Nameplates, pets, target frames, and third-party unit-frame addons are excluded.

The **Party and raid frames** section in AddOns options controls visibility, corner, size, countdown format, and green countdown threshold. Other priests' applications retain the upstream purple border. With exact spell filtering available, all priests are shown. Otherwise only your own applications are shown by default; **Include other priests** enables property matching for theirs, which can also match some monster debuffs. The personal HUD's existing self-shield filter is unchanged.

Hover over settings and Edit Mode controls for explanations. AddOns options includes sample party/raid frames with animated Weakened Soul icons and timers. The samples follow the icon visibility, other-priest option, corner, size, countdown format, and green threshold immediately; the other-priest sample icon is hidden while that option is off. These are fictional players and timers, independent of real group activity.

## Shadow Word: Death indicator

The **Shadow Word: Death > Enabled** checkbox in AddOns settings controls glows
on matching action buttons and Essential/Utility cooldown manager icons. The
highest learned rank supplies the minimum damage estimate. The indicator ignores
resistances, absorbs, and damage reduction. It stays visible through the GCD;
the spell's own cooldown, mana, range, and valid-target requirements still apply.
There is no separate popup or Edit Mode element for this indicator.

`/pst glowtest` previews the matching icons for five seconds outside combat.
`/pst execute` reports the learned rank, threshold, and icon counts.
`/pst glowdebug` prints recent public diagnostic transitions after a problem.

The addon uses your game client's language, with English fallback. Random palette
mode chooses a different named palette on login/reload and every 15–30 minutes,
waiting through combat, Edit Mode, and color picking. The installed version stays
visible at the bottom of settings.

## Aura and absorb data

Native AuraContainer slots draw the actual aura timers without Lua inspecting restricted combat aura values. Helpful shield filtering includes the ten Classic Power Word: Shield ranks. Harmful aura identity filters are restricted on friendly units unless the spell is marked NeverSecret. When necessary, the Weakened Soul slot instead selects your own short, non-dispellable, non-boss debuff. This targets solo self-shielding; another priest's Weakened Soul may not be shown under that fallback, and another debuff with identical properties may appear. The custom label reads Shield Ready; the game supplies the countdown.

The absorb StatusBar and FontStrings belong to an ordinary addon-owned frame outside the protected aura subtree. Combat absorb numbers are passed directly to those native widget methods. A transparent 0..1 StatusBar clips the absorb display to its native fill, rendering nothing at zero and the full display for positive whole-point absorption. The addon does not query the fill's size, shown state, or value. No curve evaluation receives a secret number: that API permits secrets only in untainted execution, while StatusBar:SetValue explicitly permits them in addon execution. Restricted values are never compared, formatted in Lua, or saved. The addon does not read the combat log or infer private aura state from UI widgets. The aura buttons remain responsible for drawing their own timers; the absorb refresher never writes to them.

## In-game acceptance check

1. Open Esc → Edit Mode. Confirm the icon is to the right of Shield Ready and no settings menu opens until you click an element. Click each group and try group size, text size, icon options, and absorb bar dimensions. Drag both groups, then use Save. With no active auras, closing Edit Mode should leave the screen empty. Try `/pst test` separately and toggle it off.
2. Cast Power Word: Shield on yourself outside combat. Check that the bar fills and both timers appear.
3. Take hits. Verify that absorption and the white edge decrease; the duration strip should continue with time. Check both countdowns show tenths and that repeated damage does not generate forbidden-object errors, including after a reload without an absorb reference.
4. Let the shield break while Weakened Soul remains. The absorb bar should disappear immediately and the debuff countdown should continue independently. With neither aura active, nothing should remain visible; also try this out of combat.
5. Shield again in combat, then try expiration, dispel/removal, death, zoning, and `/reload` with an active shield. Watch BugSack for errors.
6. Cast on another player; confirm their shield does not reset your current absorb reference. Try a lower/higher rank and overlapping absorbs.
7. Confirm positions and appearance persist after reload, including dragging after changing group size. Reload while editing: the saved layout should return locked with no sample. Enter combat while editing; the sample and settings should close, live timers should return, and editing should stay closed afterward. Test Reset group without changing the other group.

## Development

The repository root is the addon folder. For local development, clone it into `_forever_/Interface/AddOns/PriestShieldTracker`.

Run the Lua 5.1 boundary-model checks with Python and the development dependency:

```sh
python -m pip install -r requirements-dev.txt
python tests/check.py
```

The current suite contains 34 logic checks. It models forbidden aura widgets and rejects secret curve evaluation from addon code. Passing it does not replace in-game combat, rendering, or Edit Mode verification. Keep those checks in the acceptance list above when changing the UI or client integration.

## API references

Implementation follows Blizzard's Forever UI interfaces:

- https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_AuraContainer/Blizzard_CustomAuraContainer.lua
- https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_AuraContainer/Blizzard_CustomAuraButton.lua
- https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_AuraContainer/Blizzard_AuraContainerUtil.lua

No code or artwork from the reference addons is bundled.

## License

Copyright (c) 2026 Baeleaf. **All Rights Reserved.** Personal installation and use are permitted. See [LICENSE](../LICENSE) for the full notice.
