# Pocket logo assets

Chosen direction: a pocket holding a coin + P. Slogan: **What's in my Pocket**.

## Files

| File | Use |
|---|---|
| symbol-light.png | Transparent symbol for light backgrounds; web, profile and small brand areas |
| logo-light.png | Transparent logo with slogan; for light backgrounds in welcome and promotional visuals |
| logo-dark.png | Logo with slogan on navy; for dark promotional and welcome visuals |
| icon-light.png | Light square icon; source for the Home Screen or social media avatar |
| icon-dark.png | Dark square icon; source for the Home Screen or social media avatar |
| approved-concept.png | The initial design reference that was selected |

## Usage

- Light files are for light backgrounds, dark files for dark backgrounds.
- Scale the symbol and logo proportionally; do not stretch them.
- Use the slogan only at sizes where it is readable.
- Recommended background for the transparent light logo: #EEF1F6 or #F7F7FA.
- Night palette: #1A2140, #B4BE7A, #C9D49A, #EFE6D3.
- Light palette: #3B4A7A, #F1F6B8, #DDE6F0, #202124.

## Production and status

Generated as PNG with the built-in imagegen tool. These are raster images, not an editable vector master. Colors and geometry may vary slightly between generated files. The transparent dark versions showed edge artifacts, so they were left out; the dark logo is supplied on a clean navy background.

The icon sources are 1254×1254 pixels. The 1024×1024 app icons exported from them are in `Pocket/Resources/Assets.xcassets/AppIcon.appiconset`. This folder holds design sources only and does not affect app behavior.

Dimensions are in manifest.json and the original generation prompts are in generation-prompts.json. The dark logo with slogan was regenerated at the last stage with a navy background, sage symbol and cream text, keeping the geometry of the light logo.
