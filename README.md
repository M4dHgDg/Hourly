# Hourly

**A lightweight, sleek 1-line farm & session tracker built for World of Warcraft: Forever (1.60.1 / Interface `16001`).**

Track your real **Gold/hour**, **XP/min & XP/hour (with Time-to-Level)**, **Honor/hour**, **Reputation/hour**, and **Rogue All-Time Pick Pocket** in a clean, minimal bar—without cluttering your screen.

---

## Features

### Realistic Gold / Hour
- **Smart Pricing Logic:**
  - **White+ tradeable items** (herbs, ores, cloth, BoE greens/blues/epics) are valued at their last known **Auction House** price (with optional **5% AH cut** subtraction and automatic Vendor floor).
  - **Poor (Gray) & Soulbound (BoP) items** always use **Vendor** price.
  - Includes looted coins & quest gold without double-counting vendor sales, mail, bank, or trades.
- **Auto-Updating AH Price Cache:** Automatically learns and updates AH prices whenever you visit or browse the Auction House, with automatic fallback to **Auctionator** and **TSM** (including full `itemLink` support for gear).
- **Zero Double-Counting or Fake Spikes:**
  - **Openable Containers:** Automatically detects clams, strongboxes, lockboxes, and junkboxes—if you open them, the container's value is deducted so only the contents count; if you sell them unopened, their value is kept.
  - **Destroyed Items:** Deleting an item from your bags automatically deducts it from your current session G/h and Loot Log.
  - **Vendor Purchases Ignored:** Buying food, water, or reagents will never inflate your G/h.

### Modular 1-Line Display (Show Only What You Want)
Every metric can be toggled independently in Settings:
- **Gold / hour**
- **XP / minute** and/or **XP / hour** with **Time-to-Level** in parentheses *(e.g. `48.2k XP/h (1h 15m)`)*
- **Honor / hour**
- **Reputation / hour** *(with per-faction breakdown in the tooltip)*
- **All-Time Pick Pocket (Rogue):** Lifetime Pick Pocket gold tracker (coins + items + opened Junkbox contents) persisted across sessions and resets.

### Smart Auto-Pause & Relog Protection
- **Inline Play / Pause Button** right at the front of the 1-line bar.
- **Toggleable Auto-Pause Rules:**
  - AFK or custom idle timeout *(enter any number of minutes, or turn off completely)*
  - Major cities *(Stormwind City, Ironforge, Darnassus)*
  - Flying / on a flight path
- **30-Minute Smart Session Restore:** Survives `/reload`, relogs, and disconnects without counting offline time. Sessions older than 30 minutes are automatically archived to Farm History.

### Resizable Loot Log & Farm History
- **Aggregated & Sortable Loot Log:** Identical drops are grouped into a single row (`Runecloth x34`) and sortable by **Value**, **Recent**, or **Qty**. Resizable via the bottom-right corner grip and independently scalable.
- **Farm History & Spot Comparison:**
  - Save runs manually or automatically on Reset (`>= 2 min`).
  - **Saved Runs:** Compare 2+ runs side-by-side (`#1 Best`, `%` difference), **Combine** multiple runs into one total, or **Resume** a saved run.
  - **By Zone (Avg):** Ranks your farming spots automatically by average G/h and best G/h.

---

## Controls

| Action | Effect |
| :--- | :--- |
| **Coin Icon (1-Line Bar)** | Toggle Loot Log |
| **Pause / Play Button** | Pause or Resume tracking |
| **Left-Click + Drag** | Move bar *(when unlocked)* |
| **Right-Click Bar** | Open Settings |
| **Shift + Right-Click Bar** | Reset session |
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
- `/hourly scan` – Update AH prices *(while at the AH)*
- `/hourly lock` – Lock / unlock bar position
- `/hourly resetpp` – Reset All-Time Pick Pocket counter

---

## Installation

1. Install via **CurseForge** *(Project ID: `1875580`)*, **or** copy the `Hourly` folder into:
   `...\World of Warcraft\_forever_\Interface\AddOns\Hourly`
2. Restart the game or run `/reload`.
