# Ideal One-Click Purveyor, Evaluator & Net (IOPEN)

**Status:** v0.3.7 pre-publish build — the rename build: the addon folder, its .toc and the saved-settings global now carry the full name (IdealOneClickPurveyorEvaluatorNet / IdealOneClickPurveyorEvaluatorNetDB, with a one-time copy-over migration for existing settings); the /iopen help line reads its version from the .toc; behaviour otherwise unchanged, not published.

**Holding pen:**
- Scroll tier-result price comparison — waiting on verified per-tier decipher-result data before it can be shown honestly.
- Equipment-set protection — waiting on a verified-safe check; left out rather than half-wired.

Bag tooltips and one At a Glance list for the disenchant items, lockboxes and Comprehension scrolls in your bags — each with its average auction price — and a modifier-click in your bags that processes each in one click, for WoW Forever.

## Installation

1. Download the zip and extract it so the files sit in a folder named `IdealOneClickPurveyorEvaluatorNet` inside your WoW Forever addons folder: `World of Warcraft\_forever_\Interface\AddOns\IdealOneClickPurveyorEvaluatorNet`
2. The folder must contain `IdealOneClickPurveyorEvaluatorNet.toc`, `Data.lua`, `IOPEN.lua` and `IOPEN_Titan.lua` directly inside it (not inside another folder). If you are updating from an older build, delete the old `IOPEN` folder from your AddOns folder — the addon lives under its full name now, and your settings carry across on their own.
3. Restart the game or reload your UI, and enable **Ideal One-Click Purveyor, Evaluator & Net** on the addons screen.

## Features

- **The numbers are on your bag tooltips.** Hover an item in your bags: a disenchantable shows what it should yield and what that is worth on average, set against its own average auction price with the better figure lit gold; a lockbox shows its unopened price and the lockpicking skill it needs; a scroll shows its price and its Comprehension tier. Nothing is added to tooltips outside your bags.
- **One honest basis:** every price is an *average* auction price (from Auctionator, if you run it), not a single last-seen price that one odd listing can bend — IOPEN's labels say "(average)" so its figures never get confused with anyone else's. With no auction data, the vendor price is used quietly so the addon still works.
- **Expected disenchant value** from verified yield tables — including Forever's own rule that uncommon weapons at item level 21–30 yield Greater Magic Essence. Where no verified yield data exists (for example, new Forever rares), no value is shown rather than a guessed one.
- **Lockboxes show only what is knowable:** the unopened box's average price and the lockpicking skill it needs. There is no honest way to price a sealed box's contents, so the addon never pretends to.
- **One window, three tabs** — At a Glance (the same items and numbers as a list), What's New, and About. The window opens on At a Glance. In the list, click a row, then click the item in your bags — two clicks; the list is for looking, the bags are for doing.
- **One click in your bags:** hold Alt and click an item in your normal bags to disenchant it, pick its lock (or use a skeleton key / Scroll of Khadgar's Unlocking from your bags), or comprehend its scroll — one click, one item. Nothing loops and nothing fires on its own. The modifier is changeable (see below).
- **Minimap button:** a golden key on the minimap edge with three clicks — left opens the window, right opens a small menu to choose the bag-click modifier, and a middle-drag moves the button around the edge. Rather not have it? Untick "Show the minimap button" at the top of the At a Glance tab; `/iopen` opens the window either way.
- **Safety built in:** clicks are checked against the bag slot at the moment you click, so a moved item is never processed by mistake; enchanter-crafted wands are never offered; nothing arms in combat.
- Works for Horde and Alliance. Auctionator is optional — the addon works fully without it.

## Usage

- `/iopen` — show or hide the window (it opens on the At a Glance tab).
- `/iopen alt` / `/iopen ctrl` / `/iopen shift` / `/iopen ctrlalt` — choose the modifier for clicking items in your bags (default: Alt).
- `/iopen help` — list the options in game.

The same modifier choice lives in two more places: the cycle button at the top of the At a Glance tab, and the tick menu on the minimap button's right click. The "Show the minimap button" tick sits beside the cycle button.

Hover any item in your bags to see its numbers on its tooltip; hover a row in At a Glance to see the same numbers with where they come from.

## Known limitations

- Prices are only as fresh as your last Auctionator scan; with no Auctionator, disenchant values are not shown (they need material prices) and item prices fall back to vendor.
- Deciphering a Comprehension scroll turns it into a random scroll of its tier, so scrolls are compared on the undecoded scroll's price — there is no per-scroll "after" price to show honestly.
- The addon has been checked against the addons and documentation it is modelled on, and its clicks record-proven in the Add-on Testing Lab's probes; class steps Jason cannot run himself (a rogue's Pick Lock, a mage's Comprehend Scroll) ride on Carol's hands-on runs before anything is published.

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
