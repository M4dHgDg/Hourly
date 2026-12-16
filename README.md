# Hourly

**A lightweight, sleek 1-line farm & session tracker built for World of Warcraft: Forever (1.60.1 / Interface `16001`).**

Track your real **Gold/hour**, **XP/min & XP/hour (with Time-to-Level & ~Kills)**, **Honor/hour**, **Reputation/hour**, **Instance Lockouts (5/h)**, **Farm Goals**, **Pinned Target Items**, **Big Drop Alerts**, and **Lifetime Class/Profession Stats**—all in a clean, minimal bar.

---

## Features

### Realistic Gold / Hour & Net Profit
- **Smart Pricing Logic:**
  - **White+ tradeable items** (herbs, ores, cloth, fish, BoE greens/blues/epics) are valued at their last known **Auction House** price (with optional **5% AH cut** subtraction and automatic Vendor floor).
  - **Poor (Gray) & Soulbound (BoP) items** always use **Vendor** price.
  - Includes looted coins & quest gold without double-counting vendor sales, mail, bank, or trades.
- **Optional Net Profit Mode:** Tracks and deducts repair bills, vendor purchases, and flight path expenses.
- **Auto-Updating AH Price Cache + Item Tooltip Prices:** Automatically learns AH prices when you visit or browse the Auction House (with **Auctionator** & **TSM** fallback) and shows cached AH & Vendor prices right in item tooltips.
- **Zero Double-Counting or Fake Spikes:**
  - **Openable Containers:** Auto-deducts opened clams, strongboxes, lockboxes, and junkboxes so only their contents count.
  - **Disenchanting:** Auto-deducts disenchanted session items when dust/shards are received and tracks **All-Time Disenchant Net Profit**.
  - **Destroyed Items & Vendor Purchases:** Deleting items deducts them; buying vendor supplies never inflates G/h.

### Modular 1-Line Display & Visual Themes
Toggle any metric independently and pick from **3 Visual Presets** (**Classic Gold**, **Minimal Dark**, **Text-Only / Transparent**):
- **Gold / hour**
- **XP / minute** and/or **XP / hour** with **Time-to-Level** & **~Kills to Level** *(e.g. `48.2k XP/h (1h 15m, ~42 kills)`)*
- **Honor / hour** & **Reputation / hour** *(with per-faction breakdown)*
- **Instance Lockouts** *(e.g. `Inst: 2/5` with next expiry countdown & current run timer)*
- **Farm Goal Progress** *(Gold or Honor target with `%`, ETA, and celebration banner)*
- **Pinned Target Item** *(icon + count + `Items/hour`, e.g. Mithril Ore or Oily Blackmouth)*
- **Low Bag Space Warning** *(`[2 bags]` / `[BAGS FULL!]` when normal bags run low)*
- **All-Time Pick Pocket (Rogue)** & **All-Time Trade Tips**

### Big Drop Alerts & 1-Click Share to Chat
- **Big Drop Toast & Sound:** Configurable Gold threshold with floating toast banner, chat announcement, and coin sound (`Test` button included).
- **Share to Chat:** One-click sharing to Raid / Party / Guild (plain-text formatting) or **Shift + Click** to insert into your chat box—from Settings, Loot Log, or History.

### Target Item Watch, Mob Tooltip Drop Rate & Farm History
- **Target Item Watch:** Pin any material, fish, ore, or mob drop (drag into `Misc`, right-click in Loot Log, or `/hourly pin <item>`).
- **Mob Tooltip Drop Rate:** Hovering hostile/neutral mobs displays your recorded drop rate for the pinned item (e.g., `25.0% (1/4 kills)`).
- **Farm History (`Saved Runs` · `By Zone` · `By Item`):**
  - Save runs manually or automatically on Reset (`>= 2 min`).
  - Compare 2+ runs side-by-side (`#1 Best`, `%` diff), **Combine** runs, **Resume** a saved run, or **Share** a run.
  - **`By Zone (Avg)`:** Ranks spots by average & best G/h.
  - **`By Item (Zones)`:** Pick any farmed item (e.g. *Mithril Ore* or *Oily Blackmouth*) to see which zone yields the highest **Items/hour** and **Est. AH Gold/h**!

### Dedicated `Misc` Tab (Class, Profession & Lifetime Extras)
- **Rogue All-Time Pick Pocket** *(coins + items + opened Junkboxes, persisted across resets)*
- **Service & Trade Tips (All-Time):** Tracks **Service Tips** (Enchanting / Lockpicking via Trade slot 7) and **Direct Tips** (Portals / Conjured Water), ignoring normal item sales & configurable alt gold transfers.
- **All-Time Gathering & Fishing:** Lifetime **Mining**, **Herbalism**, **Skinning**, and **Fishing** counts & AH value.
- **Enchanter Disenchant Net Profit** & **Hall of Fame** *(All-Time Farmed Gold, All-Time Kills, Best Drop Ever, Best G/h Run, Longest Run)*.

---

## Controls

| Action | Effect |
| :--- | :--- |
| **Coin Icon (1-Line Bar)** | Toggle Loot Log |
| **Pause / Play Button** | Pause or Resume tracking |
| **Left-Click + Drag** | Move bar *(when unlocked)* |
| **Right-Click Bar** | Open Settings |
| **Shift + Right-Click Bar** | Reset session |
| **Right-Click Loot Log Row** | Pin / Unpin item as Target Item |
| **Minimap Coin Icon** | Left: Toggle bar · Right: Settings · Shift+Left: Reset · Drag: Move around minimap |

---

## Slash Commands

- `/hourly` *(or `/hr`)* – Open Settings
- `/hourly toggle` – Show / hide the 1-line bar
- `/hourly pause` – Pause / Resume tracking
- `/hourly reset` – Reset current session
- `/hourly log` – Open Loot Log
- `/hourly history` – Open Farm History & Comparison
- `/hourly save [label]` – Save current run to History
- `/hourly share` – Share session summary to Raid / Party / Guild
- `/hourly pin [item/ID]` – Pin a target item (or `/hourly unpin`)
- `/hourly scan` – Update AH prices *(while at the AH)*
- `/hourly lock` – Lock / unlock bar position
- `/hourly resetpp` – Reset All-Time Pick Pocket counter

---

## Installation

1. Install via **CurseForge** *(Project ID: `1875580`)*, **or** copy the `Hourly` folder into:
   `...\World of Warcraft\_forever_\Interface\AddOns\Hourly`
2. Restart the game or run `/reload`.
