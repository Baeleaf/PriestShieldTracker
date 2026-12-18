# Changelog

## 0.3.7

- **Customize the minimap and Shield Ready icon.** Choose Power Word: Shield, Weakened Soul, or the custom PST shield under **Customize addon icon** at the bottom of `/pst settings`.
- Your selection applies to all characters on your account and updates the minimap button, Shield Ready indicator, and previews.

## 0.3.6

- **New absorb gauges.** Choose Split Arcs, Halo, or Crescent under **Appearance → Shield display**. Preview them in Settings or with `/pst test`. Move and resize the gauges in Edit Mode. Gauge and bar positions are saved separately.
- **Minimap button visibility.** Middle-click the shield icon to hide it, or use **Show minimap button** at the top of Settings to hide or restore it. Use `/pst settings` to open Settings while the button is hidden.
- **Simpler minimap tooltip.** Hover over the shield icon to see what left-, right-, and middle-click do.
- **Minimap icon fix.** The shield icon fits inside its circular border without its corners sticking out.

## 0.3.5 - November 28, 2026

- Add a Shadowform reminder when fighting green-level enemies or harder without Shadowform. It clears when entering Shadowform or leaving combat. Its Edit Mode group appears only while Shadowform is learned and preserves your saved layout when respeccing.
- Improve Liquid with a smoother animated edge, swirling layers, and more white sparkles near the tip.
- Add Potion (Simple) and Potion (Ornate), with sloshing liquid, bubbles, and clear glass. The ornate style adds original bronze fittings, engraved end caps, and violet gems.
- Start fresh shields with a full absorb bar and keep their starting scale through damage. Add optional maximum-health scaling in the Absorb display Edit Mode window.
- Add separate Hide display text and Keep numbers controls for each shield group. Shadowform has its own text and icon switches.
- Add Show icon, plain or crossed shield artwork, and Invert countdown to the Shield Ready Edit Mode window. Fix clipped countdown digits while preserving one-decimal formatting.
- Center the Shield Ready settings preview, include its icon and selected layout, and animate the countdown from 15.0 to 0.0 on a repeating cycle.
- Improve settings separation with larger headings and dividers, simplify group tooltips, and translate the new controls into all supported languages.
- Keep Reset appearance limited to style and palette; Reset group restores only the selected group's layout and display options. Preserve existing character settings when updating.

## 0.3.4 - November 19, 2026

- Add Shadow Word: Death execute-estimate glows on action buttons and matching cooldown manager icons, using the highest learned rank. Glows stay visible through the global cooldown and respect SWD's own cooldown.
- Add an Enabled checkbox for the SWD indicator. The estimate ignores resistances, absorbs, and damage reduction.
- Automatically use the game client's language, with nine translated languages and English fallback. Non-English settings include a short note inviting wording corrections.
- Add a Random color palette that changes on login/reload and every 15–30 minutes, waiting for combat and editing to finish. Fix rotations getting stuck on locked timer regions.
- Show the installed version at the bottom of settings.
- Improve execute/absorb display stability and add `/pst glowtest`, `/pst execute`, and `/pst glowdebug` for previews and troubleshooting.

## 0.3.3 - November 16, 2026

- Improve preview text readability so it matches the live display, including bright Holy bars.
- Add hover explanations and clarify why tracking other priests is off by default.
- Add sample raid frames that preview icon position, size, borders, cooldown swipes, and countdown colors.
- Move each personal display's Enabled checkbox into its Edit Mode window. Disabled groups remain selectable so you can turn them back on.
- Move Show crossed-out shield icon into the Shield Ready Edit Mode window.
- Left-click the minimap shield to open or close settings.

## 0.3.2 - November 16, 2026

- Fix forbidden-object errors after dungeon combat by deferring layout and color changes while Blizzard's aura objects remain locked.
- Add Weakened Soul icons to Blizzard party and raid frames, with countdowns, cooldown swipes, and colored borders.
- Reuse the indicator implementation from Weakened Soul Tracker, with its MIT license included; that addon is no longer needed.
- Choose icon size, corner, countdown format, and the green countdown threshold in PriestShieldTracker's settings.
- Independently enable or disable party/raid icons, Shield Ready, and the absorb/expiration bars in settings.
- Add a live gameplay GIF showing the party-frame indicators, with names covered and the cursor cropped out.

## 0.3.1 - November 15, 2026

- Renamed the addon to PriestShieldTracker.
- Updated the addon folder, commands, settings page, minimap tooltip, artwork captions, and project links.
- Use `/pst` or `/priestshieldtracker`; the existing short command still works.
- Preserve existing character layouts and colors with the included settings importer.

## 0.3.0 - November 15, 2026

- Choose Classic, Smooth, or Liquid absorb bars, with swirling light and bubbles in Liquid mode.
- Pick from six color palettes or adjust bar and text colors in Options > AddOns > PriestShieldTracker, with a live preview.
- Use the new minimap shield: left-click for settings, right-click to open or close Edit Mode.
- Move and resize your display with simpler Edit Mode menus.
- Save appearance settings and minimap position for each character.

## 0.2.4 - November 14, 2026

First public release for WoW Forever 1.60.1.

- Track your remaining shield protection, Power Word: Shield duration, and Weakened Soul countdown together.
- Move and resize the bars and countdown in Edit Mode, with separate text and icon controls.
- Save your layout for each character.
- Preview the animated display with `/pst test`.

The protection amount includes all active shields. Weakened Soul tracking is designed for self-shielding; see the detailed guide for tracking limitations.
