# SpecSync

A World of Warcraft addon for **WoW Forever**. Assign an Edit Mode layout, a Cooldown Manager layout and an equipment set to your Primary and Secondary spec. SpecSync switches all three automatically when you change spec.

## Features

- **Edit Mode layout** per spec.
- **Cooldown Manager layout** per spec, including Blizzard's Starter layout, or **Disabled** to turn the Cooldown Manager off. Choosing a layout turns the Cooldown Manager back on if it was off.
- **Equipment set** per spec. If some pieces are in your bank during the swap, SpecSync equips them the next time you open the bank. You can turn this off in settings.
- **Gear badges**: gear you're wearing or carrying in your bags and bank shows a small icon for each equipment set it belongs to. Choose which sets show in settings. The border is blue for the Primary set, orange for Secondary and grey for other sets. Works in the character window, Blizzard's bags and Bagnon.
- Anything that can't change during combat is applied once combat ends.
- **Use current** fills a spec with whatever is active right now.
- Settings are saved per character.

## Install

Download the latest zip from [Releases](https://github.com/Pr301/spec-sync/releases) and extract it into:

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

## Releasing

Releases are built by GitHub Actions with the [BigWigs packager](https://github.com/BigWigsMods/packager). To publish a new version, tag it and push the tag:

```bash
git tag v0.2.0
git push origin v0.2.0
```

The workflow builds `SpecSync-v0.2.0.zip`, fills in the version in `SpecSync.toc`, and publishes a GitHub release with a changelog from the commits.

To also upload to CurseForge:

1. Add `## X-Curse-Project-ID: <project id>` to `SpecSync.toc`.
2. Create an API token at authors.curseforge.com → API tokens.
3. Add it to this repo as an Actions secret named `CF_API_TOKEN` (Settings → Secrets and variables → Actions).

## License

[MIT](LICENSE)
