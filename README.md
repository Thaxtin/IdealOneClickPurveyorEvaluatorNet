**Status:** v0.1.6 built — in first-build testing, not published.

**Holding pen:**
- Scroll tier-result price comparison — waiting on verified per-tier decipher-result data before it can be shown honestly.
- Equipment-set protection — waiting on a verified-safe check; left out rather than half-wired.

# Ideal One-Click Purveyor, Evaluator & Net (IOPEN)

One window that gathers the disenchant items, lockboxes and Comprehension scrolls in your bags and processes each with a single click, showing its average auction price for WoW Forever.

## Installation

1. Download the zip and extract it so the files sit in a folder named `IOPEN` inside your WoW Forever addons folder: `World of Warcraft\_forever_\Interface\AddOns\IOPEN`
2. The folder must contain `IOPEN.toc`, `Data.lua` and `IOPEN.lua` directly inside it (not inside another folder).
3. Restart the game or reload your UI, and enable **Ideal One-Click Purveyor, Evaluator & Net** on the addons screen.

## Features

- **One window, three sections** — Disenchant, Lockboxes, and Comprehension scrolls — listing what is in your bags right now.
- **One click, one item.** A plain left click on a row disenchants the item, picks the lock (or uses a skeleton key / Scroll of Khadgar's Unlocking from your bags), or comprehends the scroll. Nothing loops and nothing fires on its own.
- **One honest number per item:** its *average* auction price (from Auctionator, if you run it), not a single last-seen price that one odd listing can bend. With no auction data, the vendor price is used quietly so the window still works.
- **Expected disenchant value** beside disenchantable items, worked out from verified yield tables — including Forever's own rule that uncommon weapons at item level 21–30 yield Greater Magic Essence. Where no verified yield data exists (for example, new Forever rares), no value is shown rather than a guessed one.
- **Lockboxes show only what is knowable:** the unopened box's average price and the lockpicking skill it needs. There is no honest way to price a sealed box's contents, so the addon never pretends to.
- **Minimap button:** a golden key on the minimap edge — click it to open or close the window, drag it around the edge to move it. Middle-click or right-click it to open a small What's New & About window (what changed in each build, and what the addon is). Rather not have it? Untick "Show the minimap button" in the options at the bottom of the window; `/iopen` opens the window either way.
- **Bag clicks too:** hold Alt and click an item in your normal bags to do the same thing without opening the window (the modifier is changeable — see below).
- **Safety built in:** clicks are checked against the bag slot at the moment you click, so a moved item is never processed by mistake; enchanter-crafted wands are never offered; the window never arms in combat.
- Works for Horde and Alliance. Auctionator is optional — the addon works fully without it.

## Usage

- `/iopen` — show or hide the window.
- `/iopen alt` / `/iopen ctrl` / `/iopen shift` / `/iopen ctrlalt` — choose the modifier for clicking items in your bags (default: Alt).
- `/iopen help` — list the options in game.

The options strip at the bottom of the window holds the same two settings without typing: the "Show the minimap button" tick, and a button that steps the bag-click modifier through Alt, Ctrl, Shift and Ctrl+Alt.

In the window, hover any row to see the item and where its numbers come from.

## Known limitations

- Prices are only as fresh as your last Auctionator scan; with no Auctionator, disenchant values are not shown (they need material prices) and item prices fall back to vendor.
- Deciphering a Comprehension scroll turns it into a random scroll of its tier, so scrolls are compared on the undecoded scroll's price — there is no per-scroll "after" price to show honestly.
- The first version has been checked against the addons and documentation it is modelled on, and needs one in-game pass (disenchant, pick a lock, open with a key, comprehend a scroll, and a combat cycle) before it is published anywhere.

## Changes

See the changelog (CHANGELOG.md in this folder / the release notes) — changes are listed there, not repeated here.

## Credits

By Thaxtin, part of the Ideal addon family. Design and data checked against the shipped code of Molinari, Disenchantry, Disenchant Helper, Breakables and ShatterBar, and the Warcraft Wiki's SecureActionButtonTemplate documentation.

Bug reports and comments go to this addon's CurseForge page.

Reporting a problem? Copy this and fill it in — and post it in CurseForge Comments:
Version:
What happened:
What you expected instead:
Screenshot or error text, if you have it:
Item:
Materials you actually received (if you disenchanted it):
Enchanting or Lockpicking skill (only if it wouldn't disenchant or open):
