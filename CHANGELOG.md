# Changelog

## v1.1.0

### New Features
- **Redesigned 4-Tab Settings Window (`Display`, `Pricing & Alerts`, `Session & Goals`, `Misc`)**
  - Clean, compact tabbed layout with a persistent bottom action bar (`Reset`, `Pause`/`Resume`, `Loot Log`, `History`, `Share`) and version badge (`Hourly v1.1.0`).
  - Dedicated scrollable **`Misc`** tab separating Rogue All-Time Pick Pocket and all class, profession, target-item, and farm QoL extras from core settings.
- **Big Drop / Notable Loot Alerts**
  - Floating auto-fading toast banner, chat alert, and optional coin sound whenever a drop meets or exceeds your configurable Gold threshold (default `5g`).
  - Includes a **`Test`** button in Settings (`Pricing & Alerts`) and `/hourly testdrop` command.
- **1-Click Share to Chat**
  - Share your active session or any saved History run to **Raid / Party / Guild** in one click (clean plain-text gold formatting with zero icon escape errors).
  - **Shift + Click** inserts the formatted summary into your chat input box instead. Also available via `/hourly share`.
- **Item Tooltip AH & Vendor Prices**
  - Automatically displays Hourly's cached **AH price** (with relative update age) and **Vendor price** at the bottom of item tooltips (toggleable in `Pricing & Alerts`).
- **Target Item Watch (Material / Fish / Ore Tracker) + History `By Item (Zones)` Tab**
  - Pin any item by dragging it into the `Misc` slot, typing its name/ID, right-clicking any row in the **Loot Log**, or using `/hourly pin <item>`.
  - Displays live count & **Items/hour** on the 1-line bar (optional), plus estimated AH value & session drop rate in the tooltip.
  - **New `By Item (Zones)` tab in Farm History:** compares zones automatically by **Avg Items/h**, **Best Items/h**, **Total Collected**, and **Est. AH Gold/h** for any farmed ore, fish, herb, or mob drop.
- **Mob Tooltip Drop Rate Estimate**
  - Tracks per-mob kills and drops persistently across sessions and displays the **Pinned Item's drop rate estimate** right in hostile/neutral mob tooltips (e.g., `25.0% (1/4 kills)`), with automatic session-rate fallback.
- **Dungeon / Instance Lockout & Run Tracker (`5/hour`)**
  - Persists instance entries over the rolling 1-hour window across reloads/relogs, shows next lockout expiry & current run timer in the tooltip, and optionally displays `Inst: X/5` on the 1-line bar.
- **Farm Goal Tracker**
  - Set a **Gold** or **Honor** session target with live `%` progress, ETA in the tooltip and optionally on the 1-line bar (`Goal: 50% (~15m)`), plus a celebration banner & sound at 100%.
- **Kills / hour & Estimated Kills to Level**
  - Tracks kills/hour from combat XP gains (with GUID-deduped dead-mob loot fallback at max level) and optionally shows `~N kills` next to Time-to-Level on the 1-line bar and in tooltips.
- **Visual Presets (Themes)**
  - One-click bar styling: **Classic Gold**, **Minimal Dark**, and **Text-Only / Transparent** (drop-shadowed text with zero box/border).
- **Net Profit Mode (Deduct Expenses)**
  - Optional Net Profit mode that tracks and deducts repair bills, vendor purchases, and flight path costs from your session profit & G/h.
- **All-Time Gathering & Fishing Stats**
  - Automatically tracks lifetime **Mining**, **Herbalism**, **Skinning**, and **Fishing** item counts & AH value per character in the `Misc` tab.
- **Enchanter Disenchant Tracker**
  - Detects Disenchant casts, automatically deducts disenchanted session drops so they aren't double-counted alongside resulting dusts/shards, and tracks **All-Time Disenchant Net Profit**.
- **Service & Trade Tips Tracker (All-Time)**
  - Tracks trade tips automatically: distinguishes **Service Tips** (Enchanting / Rogue Lockpicking via Trade slot 7 "Will not be traded") and **Direct Tips** (Portals / Conjured Water / Buffs), ignores normal BoE/item sales, and supports a configurable max gold cap (default `50g`) to ignore alt gold transfers.
- **Hall of Fame (Personal Bests)**
  - Lifetime per-character records in the `Misc` tab: **All-Time Farmed Gold**, **All-Time Kills**, **Best Drop Ever**, **Best G/h Run**, and **Longest Run**.
- **Low Bag Space Warning**
  - Monitors normal bags (ignoring quivers & soul bags) and displays a `[X bags]` / `[BAGS FULL!]` warning on the 1-line bar with chat & optional sound alert when free slots fall to or below your threshold (default `3`).

### Fixes & Packaging Improvements
- **Full `LibDataBroker-1.1` & `LibDBIcon-1.0` Minimap Integration:** Bundled via `.pkgmeta` externals so the minimap coin icon works natively with minimap button collectors (including Leatrix Plus's Combine Minimap Buttons) without black/blank boxes.
- **Improved Compatibility (`1.60.1` / `Interface: 16001`):** Modern `TooltipDataProcessor` hooks with legacy fallbacks and full `issecretvalue` safety guards.

---

## v1.0.2
- Switched minimap coin icon to numeric FileDataID (`133785`) and `LibDBIcon`-compatible button layout.

## v1.0.1
- Fixed invisible minimap coin icon on the `16001` client.

## v1.0.0
- Initial public release of **Hourly**: unified Gold/hour with AH cache + Auctionator/TSM fallback, XP/min & XP/h + TTL, Honor/h, Reputation/h, Rogue All-Time Pick Pocket, openable container & deleted item deduction, inline Play/Pause, toggleable Auto-Pause (AFK/idle, major cities, flying), 30-min smart session restore, resizable Loot Log, and Farm History with Run Compare/Combine/Resume & By Zone averages.
