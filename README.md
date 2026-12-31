# BusinessPartner

A World of Warcraft addon for **WoW Forever**. It shows the recipes of all your professions in one window, lets you group them in lists, and turns a shopping list into the materials you need and the crafts to make.

## Install

Copy this folder into `World of Warcraft/_forever_/Interface/AddOns/BusinessPartner`. The folder must be named `BusinessPartner`.

## Usage

Type `/bp` or `/businesspartner`, or pick BusinessPartner in the addon menu on the minimap.

The first time, click each of your professions at the top of the window once. The game only lists a profession's recipes while it's open, so that's when they're saved. After that you can browse and search them at any time, including from your other characters. Opening a profession in the game's own window works too.

### Recipes

Browse by category or search all professions at once, by recipe or reagent name. Select a recipe to see its reagents, craft it, or add it to a list or the shopping list. Click a reagent to see how it's made.

Names have the usual difficulty colors, with white instead of gray for recipes that no longer raise your skill. Blue recipes are known by another of your characters, and red ones by none of them; untick **Known only** to see those. Recipes left over in the game from other versions, such as Season of Discovery, are left out, unless one of your characters knows them.

Click the star at the end of a row to star a recipe, and tick **Starred** to see only those. Stars are the same as the favorites in the game's own profession window, so changing one there changes it here, and the other way around. The game only lets favorites be changed while the profession is open, so a star you change at another time is passed on the next time you open it. A recipe your character doesn't know yet can't be a favorite in the game; its star is passed on once you've learned it.

### Lists

Hover over a button to see what it does. Make lists that mix professions, such as Damage with elixirs and food, or Healing. Select a recipe and press **Lists...** to tick the lists it belongs on. Lists and their targets are shared by all your characters. Drag lists, or the items on them, to change their order.

You can also drag any item from your bags, bank or a merchant onto a list. If one of your characters can make it, its recipe is added; otherwise the item itself is. On the shopping list, such items are something to buy or gather: the count is how many you still have to get, they're listed with the materials too, and they disappear once you have enough.

Set a target for everything on a list: how many you want to have. The **Stock** column shows how many are in your bags (bag) and bank (coins). Names are green if you have the target, yellow if some are missing, and red if more than two thirds are. Tick **Only Missing** (the eye) to see only what you still need. **Add All** (the cart) adds what it takes to reach the targets, and shows how many items that is. Pressing it again doesn't add them twice. The cart button of an item shows how many are missing, and adds only those.

While your bank is open, the arrows between the coins and the bag, below your lists, move the items on the list: → from **bank to bags**, ← from **bags to bank**. Check **All** next to an item to move its whole stock. For the others, → fills your bags up to the target, and ← moves at most the target quantity. Special bags such as quivers and reagent bags aren't filled. If there isn't room for everything, the items at the top of the list go first. Afterwards your bags and bank are cleaned up, the same way as with the game's own cleanup buttons.

**Keep in Bags**, below your lists, is a list that's always there. Its numbers are how many of an item stay in your bags, whichever list you move to the bank. Otherwise it works like the other lists: → fills your bags up to those numbers, and ← moves everything beyond them.

### Shopping list

Set how many of each item you want. The materials for all of them are added up here. A tracker on your screen, which looks like the quest tracker, shows the ones you're still missing. Quantities are the total in your bags and bank; hover over a material to see how many are in each. You usually have to fetch bank materials before you can craft with them: open your bank and press the button with the coins and the bag, next to **Craft all**. It moves only what your bags are still short of. Drag the tracker by its header to move it. Click a missing material that you can craft yourself, such as a bolt of cloth, to put it on the list too.

Drag items and materials to change their order. The tracker uses the same order, and **Craft all** goes through the items in it where it can.

Each character has their own shopping list. Items count down as you craft them, also when you use the game's own window.

### Prices

If [Auctionator](https://www.curseforge.com/wow/addons/auctionator) is installed, the shopping list shows what every item costs for the quantity on the list, and what the materials you're missing cost: with 7 of 10, the price is for 3. Below the materials is the total for the missing ones; below the items is what buying them ready-made would cost. Hover over a row for the price of one, and for what the materials of an item cost.

Prices are the last ones Auctionator saw at the auction house, or a vendor's price if that's lower, so scan now and then. `+ ?` after a total means some prices aren't known, or that something, like an enchant, can't be bought. Something you're making as a material for something else on the list isn't counted twice.

### Bank

Bank items are counted the way Bagnon does it for the character you're playing: by asking the game, which remembers your bank. If the game reports none of an item while you're away from the bank and [Bagnon](https://www.curseforge.com/wow/addons/bagnon) is installed, its saved copy from your last visit is used. The bank of your other characters isn't counted.

### Craft all

The game only lets addons open a profession or start crafting when you click, so **Craft all** can't run unattended. Each click does the next step: a whole batch of one recipe, or opening the next profession. The text next to the button says what comes next. Keep clicking until the list is empty.

Recipes without enough materials are skipped until you have them, and so are ones that need a missing tool, such as an anvil.

| Command | What it does |
| --- | --- |
| `/bp` | Open or close the window |
| `/bp tracker` | Show or hide the material tracker |
| `/bp help` | List the commands in chat |

## Limits

- Enchants and other recipes that need a target can be on a list and count towards the materials, but you craft them in the game's own window.
- Recipes that make a varying number of items are planned with the lowest number, so you may end up with a few extra.
- Not tested in game yet.

## License

[MIT](LICENSE)
