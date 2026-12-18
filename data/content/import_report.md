# Spreadsheet import report

Source: `Horde Settlement Game - Hordes and Content.xlsx`. Regenerate with `python3 tools/data/import_sheet.py`.

| Tab | Rows imported |
|---|---|
| materials | 13 |
| weapons | 45 |
| weapon_parts | 63 |
| ammo_calibers | 13 |
| ammo_types | 17 |
| buildings | 23 |
| aliens | 8 |
| hordes | 10 |

## Problems found in the sheet (9)

- **Weapons:** Chainsaw: 'Fuel' is not a material in the Materials tab
- **Weapons:** Chainsaw: 'Plastic' is not a material in the Materials tab
- **Weapons:** 'Chainsaw' has availability 'Modern', which isn't one of the 1900 categories
- **Weapons:** 'Spiked club' has availability 'Old', which isn't one of the 1900 categories
- **Weapons:** 'Shovel' has availability 'Old', which isn't one of the 1900 categories
- **Weapons:** 'Spiked club' is listed twice (identical apart from availability); kept the first
- **Weapons:** 'Shovel' is listed twice with different values; kept the first
- **Final horde:** Final horde waves add up to 250, but Settings says 150 and the Night 10 row says 150
- **Hordes:** No rule yet for nights after the last row; the game repeats the last regular night until one is decided
