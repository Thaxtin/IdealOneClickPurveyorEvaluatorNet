# Ideal One-Click Purveyor, Evaluator & Net

**Status:** 1.0.1 — current version, for WoW Forever 1.60.1. Live on [CurseForge](https://www.curseforge.com/wow/addons/ideal-one-click-purveyor-evaluator-net) · [Wago](https://addons.wago.io/addons/ideal-one-click-purveyor-evaluator-net) · [WoWInterface](https://www.wowinterface.com/downloads/info27405-IdealOne-ClickPurveyorEvaluatorampNet.html).

Every disenchant, lockbox and scroll in your bags, priced in one click.

Lightweight, designed specifically for WoW Forever — not a port — and working out of the box on sensible defaults. If you want it, one choice is yours: the modifier key your bag clicks use.

## Description

### What it does

Every profession item that lands in your bags asks the same question: disenchant it, open it, sell it — or send it to someone who can use it? IOPEN answers on the item's own tooltip and in one list, with every price labelled by the add-on it came from. You stop guessing, stop vendoring gold, and stop disenchanting things that were worth more sold.

### Features

- **Labelled prices on every bag tooltip.** A disenchantable shows what it should yield and what that is worth, set against its own price, the better figure lit gold. A lockbox shows its unopened price and the lockpicking skill it needs. A Comprehension scroll shows its price and its tier.
- **Values for everyone.** You do not need to be an enchanter to see the numbers — they show on every character, on any item that isn't soulbound, so a find can be judged by whoever picked it up. Only the click belongs to the character who can do the deed.
- **One honest basis.** Every figure comes from ONE price add-on — Auctionator's average, AuctionMaster's median, Auctioneer's market value, or TradeSkillMaster's realm value, tried in that order — never blended, never a single last-seen price one odd listing can bend, and always labelled with its source. With no price data for an item, its vendor price is used and labelled "Vendor".
- **Expected disenchant values from verified yield tables** — including Forever's own rule that uncommon weapons at item level 21–30 yield Greater Magic Essence. Where no verified yield data exists, no value is shown rather than a guessed one.
- **Lockboxes priced as what they are:** the unopened box and the skill to open it. A sealed box's contents can't be priced honestly, so the addon never pretends to.
- **One click in your bags.** Hold your chosen modifier and click to disenchant, pick a lock — or open a box with a skeleton key or a Scroll of Khadgar's Unlocking from your bags — or comprehend a scroll. Clicks are checked against the bag slot at the moment you click, enchanter-crafted wands are never offered, and nothing arms in combat.

### How it works

Hover an item in your bags to read its numbers. The At a Glance window (`/iopen`, the golden-key minimap button, or the Titan Panel button) lists the same items and numbers for every character: click a row there, then click the item in your bags — two clicks; the list is for looking, the bags are for doing. Rows for items your character can't process are there to inform, and don't click. Your modifier is Alt by default; change it with `/iopen alt`, `/iopen ctrl`, `/iopen shift` or `/iopen ctrlalt`, with the cycle control at the top of the At a Glance tab, or in the right-click menu on either button. `/iopen help` lists the options in game. Auctionator, AuctionMaster, Auctioneer, TradeSkillMaster and Titan Panel are all optional — the addon works with none of them installed. Works for Horde and Alliance.

Prices are only as fresh as your price add-on's data — your last scan or its desktop feed; with no price add-on at all, disenchant values are not shown (they need material prices) and item prices fall back to vendor. Deciphering a Comprehension scroll turns it into a random scroll of its tier, so scrolls are compared on the undecoded scroll's price — there is no honest per-scroll "after" price. And values are shown only where verified yield data exists: Forever's newest items may show no disenchant value until their yields are verified — that blank is deliberate, not a bug.

Install from CurseForge, Wago or WoWInterface, picking the **Forever** version — or manually: extract the zip so the `IdealOneClickPurveyorEvaluatorNet` folder sits in `World of Warcraft\_forever_\Interface\AddOns\`, with `IdealOneClickPurveyorEvaluatorNet.toc`, `Data.lua`, `IOPEN.lua` and `IOPEN_Titan.lua` directly inside it. Restart the game or reload your UI, and enable **Ideal One-Click Purveyor, Evaluator & Net** on the addons screen.

## The Ideal Family

More from Thaxtin: https://www.curseforge.com/members/IdealThaxtin

- **Ideal Reminder System (IRS)** — Buff, weapon-enchant and item reminders for WoW Forever. Auto class presets, party Soulstone tracking, and click-to-add custom reminders — no IDs to type.
- **Ideal Dungeon Level Explorer (IDLE)** — dungeon timing at a glance: the level you can pick up ALL of a dungeon's quests, and the level you can realistically complete them all. Opens from its minimap button (the Dungeon Finder eye).
- **Ideal Monster Observation Bank (IMOB)** — Quietly learns the truth about WoW Forever mobs — what they cast, what they drop, and whether they run — from real fights, and banks it for your tooltips.
- **Ideal Gold Overview, Live Display (IGOLD)** — Your gold, day by day: today's net, yesterday, this week and this month, every character's balance and the all-characters total.

## Bug Report Template

Reporting a problem? Copy this and fill it in — and post it in CurseForge Comments:
Version:
What happened:
What you expected instead:
Screenshot or error text, if you have it:
Item:
Materials you actually received (if you disenchanted it):
Enchanting or Lockpicking skill (only if it wouldn't disenchant or open):
