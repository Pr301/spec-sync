# SpecSwap

A World of Warcraft addon for **WoW Forever**. Assign an Edit Mode layout, a Cooldown Manager layout and an equipment set to your Primary and Secondary spec. SpecSwap switches all three automatically when you change spec.

## Features

- **Edit Mode layout** per spec.
- **Cooldown Manager layout** per spec, including Blizzard's Starter layout, or **Disabled** to turn the Cooldown Manager off. Choosing a layout turns the Cooldown Manager back on if it was off.
- **Equipment set** per spec. If some pieces are in your bank during the swap, SpecSwap equips them the next time you open the bank.
- Anything that can't change during combat is applied once combat ends.
- **Use current** fills a spec with whatever is active right now.
- Settings are saved per character.

## Install

Copy the `SpecSwap` folder into:

```
World of Warcraft/_forever_/Interface/AddOns/
```

Then restart the game.

## Usage

Open the settings with `/specswap`, or find SpecSwap in **Options → AddOns** or the addon menu by the minimap.

| Command | What it does |
| --- | --- |
| `/specswap` | Open settings |
| `/specswap apply` | Apply the current spec's profile now |
| `/specswap save` | Save your current setup to the active spec |
| `/specswap status` | Show the active spec and what each part can do |
| `/specswap dumpcdm` | List Cooldown Manager layouts (for troubleshooting) |
| `/specswap debug` | Toggle debug messages |

## Notes

- Cooldown Manager layouts belong to a spec. Blizzard only lets you activate a layout made for the spec you're in, so layouts for another spec are marked *(other spec)*.
- If you also assign equipment sets to specs in Blizzard's own equipment manager, use one or the other for gear so they don't fight.

## License

[MIT](LICENSE)
