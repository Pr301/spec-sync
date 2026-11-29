# SpecSync

A World of Warcraft addon for **WoW Forever**. Assign an Edit Mode layout, a Cooldown Manager layout and an equipment set to your Primary and Secondary spec. SpecSync switches all three automatically when you change spec.

## Features

- **Edit Mode layout** per spec.
- **Cooldown Manager layout** per spec, including Blizzard's Starter layout, or **Disabled** to turn the Cooldown Manager off. Choosing a layout turns the Cooldown Manager back on if it was off.
- **Equipment set** per spec. If some pieces are in your bank during the swap, SpecSync equips them the next time you open the bank.
- Anything that can't change during combat is applied once combat ends.
- **Use current** fills a spec with whatever is active right now.
- Settings are saved per character.

## Install

Copy the `SpecSync` folder into:

```
World of Warcraft/_forever_/Interface/AddOns/
```

Then restart the game.

## Usage

Open the settings with `/specsync`, or find SpecSync in **Options → AddOns** or the addon menu by the minimap.

| Command | What it does |
| --- | --- |
| `/specsync` | Open settings |
| `/specsync apply` | Apply the current spec's profile now |
| `/specsync save` | Save your current setup to the active spec |
| `/specsync status` | Show the active spec and what each part can do |
| `/specsync dumpcdm` | List Cooldown Manager layouts (for troubleshooting) |
| `/specsync debug` | Toggle debug messages |

`/specswap` (the addon's old name) still works as an alias.

## Notes

- Cooldown Manager layouts belong to a spec. Blizzard only lets you activate a layout made for the spec you're in, so layouts for another spec are marked *(other spec)*.
- If you also assign equipment sets to specs in Blizzard's own equipment manager, use one or the other for gear so they don't fight.

## License

[MIT](LICENSE)
