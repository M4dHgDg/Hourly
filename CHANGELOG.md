# Changelog

## v1.2.0

### New Features
- **Loot Log Category Filters (`All | Loot | Mine | Herb | Skin | Fish | PP | DE`)**
  - Filter your session drops by source with color-coded category badges (`[Mine]`, `[Herb]`, `[Skin]`, `[Fish]`, `[PP]`, `[DE]`) and per-category subtotal counts & gold values in the footer.
- **Loot Log Right-Click Context Menu (`Pin` / `Vendor-Only` / `Exclude 0g` / `Remove`)**
  - Taint-free context menu on every Loot Log row to pin/unpin a target item, force **Always Vendor Price**, **Exclude (0g)**, or **Remove** a single row from the active session without resetting.
  - Per-item overrides are saved account-wide, trigger instant live session recalculation, display `[Vendor-Only]` / `Excluded (0g)` in item tooltips, and can be cleared from `Pricing & Alerts`.
- **World Map Farm Stats Overlay (`MapStats.lua`)**
  - Hovering any zone on the World Map with saved History runs displays a sleek card with **Runs**, **Total Time**, **Avg G/h**, **Best G/h**, **Avg XP/h**, and **Pinned Item/h**—with an on-map **`Hourly`** toggle button and `Misc` setting.
- **3-Tier Big Drop Alerts (Nice / Great / Huge) + Hover Pause + AoE Sound Coalescing**
  - Configurable 3-tier gold thresholds (default `5g` / `25g` / `100g`) with distinct border colors (Gold / Epic Purple / Legendary Orange), hold durations, and tiered sounds.
  - Hovering the toast banner pauses the fade timer so you can read drops calmly; AoE multi-drops coalesce to a single highest-tier sound per frame.
- **Pricing & Accuracy Upgrades**
  - **Steady Early G/h (`~`):** Optional 10-minute baseline smoothing during the first 10 minutes of a session so an early drop doesn't spike the bar to unrealistic numbers (History saves exact rates).
  - **Vendor Floor:** Tooltip displays the guaranteed minimum value if all looted items were vendored.
  - **Stale AH Price Protection:** Automatically falls back to Vendor price if an AH price (Hourly cache or Auctionator) is older than 7 days.
  - **BoE Weapons/Armor = Vendor:** Optional checkbox in `Pricing & Alerts` to value BoE gear at Vendor price.
- **Solo-Only Mob Drop Rate & Rested-Aware Kills to Level**
  - Mob tooltip drop rate stats now record strictly while solo so party/raid loot sharing never skews drop percentages.
  - `Kills to Level` parses rested XP bonuses and uses `GetXPExhaustion()` for accurate rested + normal kill estimates.
- **Dungeon / Micro-Map Zone Normalization, Keybindings, Colorblind Mode & TSV Export**
  - Dungeons/raids save under their instance name (e.g. *The Stockade* instead of *Stormwind City*), and cave/building micro-maps roll up to their parent zone.
  - Native WoW **Keybindings** (`Bindings.xml`) for **Pause/Resume**, **Reset Session**, and **Show/Hide Bar**.
  - **Text-Only / Colorblind Money** option (`12g 34s` letters instead of coin icons).
  - **1-Click TSV Export** dialog in both **Loot Log** and **Farm History** for Excel / Google Sheets.

### Bug Fixes & Improvements
- **Fixed Fishing Tracking (`UNIT_SPELLCAST_CHANNEL_START` / `STOP`):** Properly tracks channeled Fishing casts across 20+ second bobber waits and works reliably with Leatrix Plus instant auto-loot.
- **Fixed Vendor / Mailbox Gold Double-Counting:** Added a 3-second post-close guard across Merchant/Mail/Trade/Bank/AH windows plus a strict loot/Pick Pocket/Quest whitelist on positive `PLAYER_MONEY` deltas so selling loot or collecting AH payouts never inflates G/h.
- **Fixed AH Full-Scan `itemID` Index & Inflated Price Overwrites:** Fixed `C_AuctionHouse.GetReplicateItemInfo` reading index `17` (`itemID`) instead of index `15` (`ownerFullName`), skipped `count <= 0` and sold (`saleStatus == 1`) rows, divided search results by `quantity`, prevented partial AH browsing from overwriting fresher cheaper prices, and prioritized fresh **Auctionator / TSM** prices over Hourly's fallback cache.
- **Fixed Midnight / `16001` Secret Boolean Error (`UnitIsAFK`):** Reordered `IsSecret(...)` guards across all modules so secret booleans/values inside instances never throw Lua errors.
- **Fixed Tooltip Top Loot Sorting:** Main tooltip **`Top Loot (by Value)`** now always displays your top 5 most valuable drops regardless of the Loot Log's `Qty` / `Recent` sort.
- **Fixed Level-Up XP Race & Group Roll Spam:** Handles `PLAYER_XP_UPDATE` firing before `UnitLevel` increments and filters `|HlootHistory:` roll chatter.
- **Clean Dev TOC Packaging:** Wrapped `Libs\` entries in `#@non-debug@` for zero local `LUA_WARNING`s while still bundling libraries automatically in CurseForge releases.
- **Removed Low Bag Space Warning:** Kept Hourly focused strictly on farm & session tracking.

---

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
