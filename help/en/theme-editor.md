# Theme Editor

Tools > Theme Editor makes themes of your own with the IDE's colors changed.

## Make a theme

1. Click **New** and give the theme a name and a base (light or dark). To start from a theme you already have, click **Duplicate**.
2. Select a color in the list and change its value. Type it as `#rrggbb` or use **Pick**.
3. The IDE shows the change at once. **Reset to Base** puts back that color only.

The built-in themes (Light and Dark) cannot be changed or deleted. Duplicate one and edit the copy.

Colors you do not set follow the base theme. When you change a color that others are derived from, such as a background, the related colors you have not set change with it.

Text and background pairs with a contrast below 4.5:1 are listed at the bottom.

## Files

Each theme is one JSON file, `%LOCALAPPDATA%\Lumi\lumiStudio\themes\<name>.json`.

```json
{
  "name": "My Dark",
  "base": "dark",
  "colors": {
    "bg": "#1b1d23",
    "syntax.keyword": "#c792ea"
  }
}
```

Use **Export** and **Import** to move a theme to another computer. Tools > Export Settings includes only the name of the selected theme, so move the theme file separately.

## Command line and plugins

The `theme.*` methods do the same things. `theme.tokens` lists the color names.

[![Choose a color on the left and check the preview on the right.](assets/theme.png)](assets/theme.png)

*Choose a color on the left and check the preview on the right.*
