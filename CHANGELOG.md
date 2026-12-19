# Changelog — Ideal One-Click Purveyor, Evaluator & Net (IOPEN)

## 0.3.20

- The minimap button's tooltip groups its left lines together: "Left click: At a Glance", then "Left-drag: move this button", with "Right click: menu" last.

## 0.3.19

- The minimap button now moves the family way: press and hold the left button and drag it around the ring — a plain left click still opens the window, and a drag never fires the click. (Middle-drag is gone.)

## 0.3.18

- The panel is wider — 560 across, the family's standard floor — and the minimap button's right-click menu no longer carries a Hide entry: the "Show the minimap button" tick in the panel is the one place that hides it.

## 0.3.17

- The publish build. The About page now scrolls (its family section names Ideal Reminder System, Ideal Dungeon Level Explorer, Ideal Monster Observation Bank and Ideal Gold Overview, Live Display — the addons published alongside this one), and the Titan button's tooltip wording matches the family's standard form.

## 0.3.16

- The minimap button's right-click menu is now the addon's full menu: the bag-click modifier choices, plus Open IOPEN and Hide minimap button — the same entries the Titan Panel menu carries, which gains its own Open IOPEN entry to match. The minimap tooltip's right-click line now simply says "Right click: menu".

## 0.3.15

- The Titan Panel button's tooltip now tells you what's in your bags — how many items wait to be disenchanted, opened or comprehended, counted by the same scan the panel runs — and states what its left and right clicks do. It used to show the name and version and nothing else.

## 0.3.14

- Fixed: the footer still rode too low, against the panel's bottom border. It now sits at the same height as IMOB's footer, with the same clear space around it — the pages end higher to make the room.

## 0.3.13

- Fixed: the footer sat in the panel's bottom border, struck through by the border and crowded under the footnote — unreadable. The pages now end higher, the footnote (which wraps to three lines) has its full room, and the footer rides in its own clear band at the bottom.

## 0.3.12

- The footer is simplified to its final form: "An Ideal addon by Thaxtin — Ideal One-Click Purveyor, Evaluator & Net (/iopen)" — the About page already lists the other Ideal addons, so the footer no longer repeats them.

## 0.3.11

- Fixed: text could run outside the panel — the footer line was longer than the window and spilled past both edges, and the At a Glance footnote started outside its page. Every string on the panel now lives inside it.
- The footer takes the family's settled form: this addon leads with its slash command — "Ideal One-Click Purveyor, Evaluator & Net (/iopen) — an Ideal addon by Thaxtin" — and the other published Ideal addons follow by name only.

## 0.3.10

- First published build — and the window now wears the full family panel basics, adopted whole: every button (the three tabs and the Bag clicks button alike) is built from the one house kit with the deep red-brown face and gold edge, the active tab is marked by the selection pair (bright label and gold underline), the stock close button is replaced by the house X, a one-line subtitle sits under the title, and the signature footer ("An Ideal addon by Thaxtin", with the other published Ideal addons named) runs along the bottom.
- The About page is rebuilt as separate spaced blocks — heading, author, description, licence, help line, the family section with each addon's name in gold, notes — instead of one packed page of text. The What's New page starts at publish with a single "Published" line and grows from there; the pre-publish build history lives in this changelog.
- On Titan Panel, the button now files under the family's own "Ideal" category in Titan's plugin menu, beside its Ideal siblings, instead of the generic Information heading.
- Under the hood: the bag-tooltip dedupe is now mark-before-render (DisenchantHelper's pattern) instead of a scan of the rendered lines — same behaviour, cheaper and reentrancy-safe.

## 0.3.9

- Fixed: the banner title could draw wider than the window and spill past the sides of the pane. The title is now measured again every time the window opens — once its letters are properly on screen — and sized to fit the banner plate, so the name and version sit centred over the plate with nothing past its edges.
- Under the hood: the title fit now runs twice — when the window is built, and again every time it is shown. The build-time measurement happens before the title has been laid out and can read narrower than the title really renders; the show-time pass measures the laid-out title and lands the size that truly fits. Nothing else changes.

## 0.3.8

- Prices now come from whichever price add-on you run: Auctionator, AuctionMaster, Auctioneer and TradeSkillMaster are all supported, tried in that order, and every price is labelled with the add-on it came from — Auctionator average, AuctionMaster median, Auctioneer market, or TSM realm value. Nothing is blended across add-ons: every figure, disenchant values included, is priced by one add-on alone. With none of them installed, the vendor price is the fallback, as before.
- Under the hood: the pre-publish diagnostic log is gone — the release build keeps no log of any kind, and a log saved by a test build is dropped the first time this build loads. Prices are looked up through one provider layer: an installed-but-broken price add-on is simply skipped for the next one, and can never break this addon.

## 0.3.7 (pre-publish build)

- The addon now lives under its full name: the folder, the saved settings and the AddOns list entry all say Ideal One-Click Purveyor, Evaluator & Net, and your settings carry across on their own the first time it loads. One install note: because the folder changed its name, delete the old IOPEN folder from your AddOns folder after updating, and restart the game once. Nothing changes in how the addon looks or works — same buttons, same numbers, same clicks.
- Under the hood: the saved-settings global carries the full name too (IdealOneClickPurveyorEvaluatorNetDB), with a one-time copy-over the first time this build loads, so an existing modifier choice, minimap position and button visibility survive the rename untouched. The /iopen help line now reads its version from the same place every other surface does.

## 0.3.6 (pre-publish build)

- A small internal tidy-up: the Titan Panel piece now sits in its own file (IOPEN_Titan.lua), apart from the rest of the addon, so a fault is easier to place — if it has nothing to do with Titan Panel, it isn't in that file. This is a restructure only: nothing changes in how the addon looks or works — same buttons, same numbers, same clicks, and the addon still shows as one entry in the AddOns list.

## 0.3.5 (pre-publish build)

- A small tidy on the buttons: the golden key minimap button and the Titan Panel button now open their hover tips the same way — the short name, IOPEN, and the version — so the two buttons read as two faces of the one addon, whichever one you use.
- Internal, pre-publish builds only: a lean diagnostic log now keeps short notes of anomalies only (errors, guard hits, unreadable values) in the saved settings, capped at 50 entries with the oldest dropping off. It changes nothing a player sees or clicks, and it is stripped from the release build.

## 0.3.4

- The numbers are for everyone now: hover an item in your bags and its disenchant values show whether or not you are an enchanter — on anything that isn't soulbound — so the whole table can decide whether to sell it, vendor it or send it to an enchanter. The At a Glance list likewise shows everything for every character: disenchant items, lockboxes and scrolls, all at once. The clicks themselves still belong to the characters who can do the deed.

## 0.3.3

- The banner title now sits on the banner where it belongs — centred over the red plate, in letters sized to fit the window — and reads as the addon's name and version, nothing more.

## 0.3.2

- The window now wears the family banner — the royal-red and gold plate across the top, with the addon's name in gold letters over it — and the Ideal seal ghosts faintly behind the panel, the same as on its sister addons. On Titan Panel, the button's name is now carried as its label, so Titan's Show Label Text option governs it properly. One install note: this build adds new art files, so restart the game once after updating — a /reload alone will not catalogue them.

## 0.3.1

- Titan Panel polish: IOPEN now sits under Information in Titan's plugin list, under its full name, its name shows just once on the bar, and its right-click menu opens at the Titan button itself, with Titan's own display options in it alongside the bag-click choices. If you don't run Titan Panel, nothing changes.

## 0.3.0

- IOPEN now has a Titan Panel button, for players who run Titan Panel: it wears the golden key, a left click opens the window on At a Glance, and a right click chooses your bag-click modifier — the same menu as the golden key minimap button's. If you don't run Titan Panel, nothing changes.

## 0.2.2

- Your At a Glance rows now read as a comparison — the auction price, a Vs, and the disenchant value — and a footnote at the bottom of the tab explains the averages: every price is an average over the last 21 days, and disenchant values are expected values from the likely yields. The ~ is gone. On bag tooltips, every material in the disenchant breakdown now carries its own little icon, and the totals' (average*) asterisk points to that same footnote.

## 0.2.1

- The numbers on your bag tooltips now wear proper coin icons and sit in a tidier layout — each material an item yields on the left with its price on the right, and the auction-versus-disenchant totals on their own lines so the comparison is easy to read. The figures in the At a Glance list carry the same coin icons.

## 0.2.0

- Your bag tooltips now carry the numbers: hover an item in your bags and a disenchantable shows what it should yield and what that is worth on average, set against its average auction price with the better one lit gold — lockboxes show their unopened price and the skill they need, and scrolls their price and tier. The list now lives in the new At a Glance tab of the one window, beside What's New and About, and the window opens on it. The golden key minimap button now has three clicks: left opens the window, right chooses your bag-click modifier, and a middle-drag moves the button. Bag clicks still work in one click, just as before.

## 0.1.6

- Bag clicks now work in one click: hold your chosen modifier and click the item once to disenchant it, pick its lock, use a key on it or read its scroll. The window's rows still take two clicks — click the row, then click the item in your bags.

## 0.1.5

- The click works now — one click in the window disenchants, opens or deciphers the item, fired on the press, and holding the modifier and clicking an item in your bags works with Bagnon too. The window now wears the family panel: solid crimson and gold, no see-through, with the version in its header — and the Ideal seal now marks the addon in the AddOns list.

## 0.1.4

- Fixed: the What's New & About window — the text now fits inside it and the tabs sit where they belong.

## 0.1.3

- Fixed: clicking an item in the window now works — the buttons were armed with spell numbers instead of spell names.

## 0.1.2

- Middle-click or right-click the golden key minimap button to open a small What's New & About window: What's New lists what changed in each build, and About says what the addon is, who made it, and the other Ideal addons. Left-click still opens and closes the window.

## 0.1.1

- A golden key minimap button opens and closes the window — drag it around the minimap edge to move it, and untick "Show the minimap button" in the window's options to hide it; /iopen works either way.
- A small options strip now sits at the bottom of the window: the "Show the minimap button" tick, and a button that steps the bag-click modifier through Alt, Ctrl, Shift and Ctrl+Alt (the same choice as the /iopen slash commands).

## 0.1.0 — first build

- One window with three sections — Disenchant, Lockboxes, Comprehension scrolls — listing the matching items in your bags. A plain left click on a row processes that item: one click, one item.
- Each item shows one comparison number: its average auction price from Auctionator (an optional extra — without Auctionator the vendor price is used instead).
- Disenchant rows also show the expected value of what the disenchant yields, from verified yield tables, including Forever's rule for uncommon weapons at item level 21–30. Items with no verified yield data show no value rather than a guess.
- Lockbox rows show the unopened box's price and the lockpicking skill needed; rogues pick the lock, and skeleton keys or a Scroll of Khadgar's Unlocking in your bags are used automatically if you can't pick it. A picked box's next click opens it.
- Scroll rows show the undecoded scroll's price and its Comprehension tier.
- Alt-click (changeable to Ctrl, Shift or Ctrl+Alt with /iopen) does the same thing straight from your normal bags.
- Safety: every click re-checks the bag slot before it fires, crafted wands are never offered, and nothing arms during combat.
