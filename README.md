# Ideal One-Click Purveyor, Evaluator & Net (IOPEN)

**Status:** v1.0.0 — the publish build, stamped and pushed untagged (delivery, not publishing); the store IDs slot into this build at the sitting: the v0.3.8 provider build (prices from Auctionator, AuctionMaster, Auctioneer or TradeSkillMaster, fixed order, every price labelled with its source, vendor floor; the pre-publish anomaly log stripped entirely) with the full family panel basics adopted whole — house-kit buttons and tabs with the selection pair, the house X, a subtitle under the title, the signature footer in its settled form, the About page in spaced blocks, What's New starting at publish — and Titan filing its button under the family's own "Ideal" category. The panel stands at the family's 560-wide floor, and the minimap menu carries no hide entry — the panel's tick is the only hide. The minimap button drags on the left button, the family standard, with the drag guard in the click.

**Holding pen:**
- Scroll tier-result price comparison — waiting on verified per-tier decipher-result data before it can be shown honestly.
- Equipment-set protection — waiting on a verified-safe check; left out rather than half-wired.

Bag tooltips and one At a Glance list for the disenchant items, lockboxes and Comprehension scrolls in your bags — each with its price, labelled with the add-on it came from — and a modifier-click in your bags that processes each in one click, for WoW Forever.

## Installation

1. Download the zip and extract it so the files sit in a folder named `IdealOneClickPurveyorEvaluatorNet` inside your WoW Forever addons folder: `World of Warcraft\_forever_\Interface\AddOns\IdealOneClickPurveyorEvaluatorNet`
2. The folder must contain `IdealOneClickPurveyorEvaluatorNet.toc`, `Data.lua`, `IOPEN.lua` and `IOPEN_Titan.lua` directly inside it (not inside another folder). If you are updating from an older build, delete the old `IOPEN` folder from your AddOns folder — the addon lives under its full name now, and your settings carry across on their own.
3. Restart the game or reload your UI, and enable **Ideal One-Click Purveyor, Evaluator & Net** on the addons screen.

## Features

- **The numbers are on your bag tooltips.** Hover an item in your bags: a disenchantable shows what it should yield and what that is worth, set against its own auction price with the better figure lit gold; a lockbox shows its unopened price and the lockpicking skill it needs; a scroll shows its price and its Comprehension tier. Nothing is added to tooltips outside your bags.
- **One honest basis:** every price comes from ONE price add-on — Auctionator's average, AuctionMaster's median, Auctioneer's market value, or TradeSkillMaster's realm value — tried in that order, never a single last-seen price that one odd listing can bend, and never blended across add-ons. Every price is labelled with the add-on it came from, and every disenchant value is priced by one add-on alone — the same one that priced the item, whenever the item has an add-on price. With no price add-on, or no data, the vendor price is used, labelled as such, so the addon still works.
- **Expected disenchant value** from verified yield tables — including Forever's own rule that uncommon weapons at item level 21–30 yield Greater Magic Essence. Where no verified yield data exists (for example, new Forever rares), no value is shown rather than a guessed one.
- **Lockboxes show only what is knowable:** the unopened box's price and the lockpicking skill it needs. There is no honest way to price a sealed box's contents, so the addon never pretends to.
- **One window, three tabs** — At a Glance (the same items and numbers as a list), What's New, and About. The window opens on At a Glance. In the list, click a row, then click the item in your bags — two clicks; the list is for looking, the bags are for doing.
- **One click in your bags:** hold Alt and click an item in your normal bags to disenchant it, pick its lock (or use a skeleton key / Scroll of Khadgar's Unlocking from your bags), or comprehend its scroll — one click, one item. Nothing loops and nothing fires on its own. The modifier is changeable (see below).
- **Minimap button:** a golden key on the minimap edge with three clicks — left opens the window, right opens a small menu to choose the bag-click modifier, and a middle-drag moves the button around the edge. Rather not have it? Untick "Show the minimap button" at the top of the At a Glance tab; `/iopen` opens the window either way.
- **Safety built in:** clicks are checked against the bag slot at the moment you click, so a moved item is never processed by mistake; enchanter-crafted wands are never offered; nothing arms in combat.
- Works for Horde and Alliance. Auctionator, AuctionMaster, Auctioneer, TradeSkillMaster and Titan Panel are all optional — the addon works fully with none of them installed, on vendor prices.

## Usage

- `/iopen` — show or hide the window (it opens on the At a Glance tab).
- `/iopen alt` / `/iopen ctrl` / `/iopen shift` / `/iopen ctrlalt` — choose the modifier for clicking items in your bags (default: Alt).
- `/iopen help` — list the options in game.

The same modifier choice lives in two more places: the cycle button at the top of the At a Glance tab, and the tick menu on the minimap button's right click. The "Show the minimap button" tick sits beside the cycle button.

Hover any item in your bags to see its numbers on its tooltip; hover a row in At a Glance to see the same numbers with where they come from.

## Known limitations

- Prices are only as fresh as your price add-on's data — your last Auctionator or AuctionMaster scan, Auctioneer's statistics, or TradeSkillMaster's desktop-app feed. With no price add-on at all, disenchant values are not shown (they need material prices) and item prices fall back to vendor.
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
