# Ribbon

`TRibbon` is the command area you know from the top of Word or Excel: tabs hold groups, and groups hold buttons. `TBackstage` is the screen that covers the window when "File" is clicked. Both are on the **Ribbon Controls** page of the palette.

## Putting one on a form

1. Drop a `TRibbon` on the form. It docks to the top.
2. Right-click the ribbon and choose **New tab**, **New group**, **New button** in turn. A new group goes into the selected tab, a new button into the selected group.
3. Click a tab, a group or a button inside the ribbon to select it; its properties show in the Object Inspector.
4. Handle clicks in one place with the ribbon's `OnItemClick`, or per button with `OnClick` or `Action`.

Drop a `TBackstage` on the form and set the ribbon's `Backstage` property to it, and "File" opens it. It always shows in the designer, but a program starts with it closed.

## Kinds of button

Set by the button's `Kind` property.

| Value | Look and behavior |
|---|---|
| `rikButton` | A plain button |
| `rikToggle` | Stays pressed. Read it with `Checked`. |
| `rikDropdown` | Opens a list. Write the list in `Choices`, one per line, or attach a menu to `DropdownMenu`. |
| `rikSplit` | A button and an arrow. The button runs at once, the arrow opens the list. |
| `rikGallery` | Lays the choices out as cells. Write them in `Choices`; read the chosen one with `ChoiceIndex`. |
| `rikControl` | Hosts another control such as a combo box. Attach it to `Control`. |
| `rikSeparator` | A separator |

To draw inside a gallery's cells yourself, handle the ribbon's `OnDrawGalleryCell` and widen the cells with the item's `CellWidth` so the preview fits. Use it to show a name in its own formatting, as Word's style gallery does.

`Size` is one of large (`risLarge`), medium (`risMedium`) and picture only (`risSmall`).

## Icons

Write the name of a registered icon in the `IconName` of a button or a group. If the pictures are in an image list (`TImageList`), attach it to the ribbon's `Images` and choose one with the button's `ImageIndex`.

For icons in several colors, as in Word, use SVG files. Keep them in a folder and register it once when the program starts; the file name without its extension becomes the icon's name.

```pascal
uses
  Vcl.Svg;

SvgIcons.RegisterFromFolder(IconFolder);              // paste.svg → 'paste'
SvgIcons.RegisterFromFile('paste', PasteFileName);    // a single file
SvgIcons.AddSvg('paste', PasteSvg);                   // a string holding the SVG
```

In an image list, put the SVG in the item's `SvgText`. [SVG pictures](svg.md) tells which elements are drawn.

Colors written in the SVG stay the same in every theme. For an outline that would disappear on a dark theme, write `currentColor` instead of a color, and that part follows the text color. It does not follow if the outermost `<svg>` sets a `color` of its own.

```xml
<svg viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg">
  <path d="M5 3h14v18H5z" fill="none" stroke="currentColor"/>
  <path d="M8 8h8v3H8z" fill="#2b7cd3"/>
</svg>
```

The icon of a disabled button is dimmed for you, so no separate dimmed picture is needed.

## When the window gets narrow

When the groups do not fit, they shrink from the right. One group goes all the way down, from large buttons to medium ones, to pictures only, to a single collapsed button, before the group on its left starts to shrink. Clicking a collapsed group opens it as a panel.

To choose which group shrinks first, give it a larger `ShrinkPriority`. The group with the larger value shrinks first; among equal values, the one on the right. A collapsed group shows the group's `IconName`.

## Keyboard

Pressing Alt shows a letter on every tab; pressing that letter shows a letter on every button of the tab. These letters are keytips.

- Write the letter in the `KeyTip` of a tab, a group or a button. Two letters such as `ZF` work too.
- A group's `LauncherKeyTip` is the keytip of the small arrow at its bottom right (the dialog launcher).
- The "File" button's keytip is the ribbon's `ApplicationKeyTip`; the buttons of the quick access tool bar get the digits 1, 2, 3…
- Esc goes back one step. The arrow keys and Tab move between buttons; Enter or Space runs one.
- Turning the mouse wheel over the ribbon changes the tab. Over a gallery it scrolls the gallery by a row.
- Ctrl+F1, or a double click on a tab, minimizes the ribbon to its tabs. Clicking a tab then expands it only until a command is chosen.

## Quick access tool bar

The row of small buttons at the very top of the ribbon. Put buttons in `QuickAccess`. People using the program can also add or remove buttons by right-clicking them.

If the form is a `TFramelessForm`, turn on `QuickAccessInTitleBar` to move these buttons into the title bar, as Word does.

## Tabs that appear in context

For a tab such as "Table Tools" that shows only while a table is selected, write the name of its set in the tab's `ContextName` and turn `Visible` off. Turn `Visible` on in code when it is needed. With `ContextColor` left empty the tab uses the theme's accent color.

## Colors

The ribbon follows the theme, so switching between a light and a dark theme changes the ribbon with it.

To color only the ribbon, put colors that start with `ribbon.` in the program's theme file. `ScanThemeDirectory` reads theme files and `SetThemeByName` chooses one.

```json
{
  "name": "My Dark",
  "type": "dark",
  "colors": {
    "ribbon.bg": "#202020",
    "ribbon.card.bg": "#2f2f2f",
    "ribbon.tab.active.line": "#ff8c00"
  }
}
```

| Name | What it paints |
|---|---|
| `ribbon.bg` | The row of tabs and the background around the card |
| `ribbon.card.bg`, `ribbon.card.border` | The rounded card the groups sit on, and its border |
| `ribbon.panel.border` | The border of an opened panel (a collapsed group, a gallery) |
| `ribbon.separator` | Lines between groups, borders of gallery cells |
| `ribbon.tab.fg`, `ribbon.tab.active.fg` | Tab text, the selected tab's text |
| `ribbon.tab.hover.bg` | The background of the tab under the mouse |
| `ribbon.tab.active.line` | The underline of the selected tab |
| `ribbon.focus` | The keyboard focus mark |
| `ribbon.item.fg`, `ribbon.item.disabled.fg` | A button's text and picture, a disabled button |
| `ribbon.item.hover.bg` | The button under the mouse, a toggle that is on |
| `ribbon.item.accent` | A pressed button's background and accent border |
| `ribbon.glyph` | Small arrows, the dialog launcher, the collapse chevron |
| `ribbon.group.caption.fg` | Group names |
| `ribbon.gallery.bg`, `ribbon.gallery.cell.bg` | A gallery's background and its cells |
| `ribbon.keytip.bg`, `ribbon.keytip.border`, `ribbon.keytip.fg` | Keytips |
| `ribbon.backstage.bg`, `ribbon.backstage.menu.bg` | The backstage's content side and its menu on the left |
| `ribbon.backstage.separator`, `ribbon.backstage.fg`, `ribbon.backstage.selection` | The backstage's lines, text and selected item |

A color the theme does not set follows the shared colors (`bg`, `text`, `accent` and so on). Keytips also show on buttons moved to the title bar, so to change the keytip colors of both the ribbon and the title bar, set the shared names `keytip.bg`, `keytip.border` and `keytip.fg` instead of `ribbon.keytip.*`. In code, `RibbonColor` in the `Vcl.Ribbon.Theme` unit reads the current color and `SetThemeColor('ribbon.card.bg', …)` changes it.

## Style sheet

The form's style sheet can change colors and fonts as well. A color the style sheet sets comes before the theme's.

```css
TRibbon::tab          { color: #505050; font-size: 13px; }
TRibbon::tab:selected { color: #000000; border-color: #d83b01; }
TRibbon::card         { background-color: #fafafa; border-color: #d0d0d0; }
TRibbon::group        { color: #707070; }
TRibbon::item         { color: #202020; }
TRibbon::item:hover   { background-color: #e5f1fb; }
```

| Part | What changes |
|---|---|
| `::tab` | Tab text color (`color`), the background of the row of tabs (`background-color`), the tab font |
| `::tab:hover` | The background and text color of the tab under the mouse |
| `::tab:selected` | The selected tab's text color and underline (`border-color`) |
| `::card` | The card's background and border |
| `::group` | The color of group names, separators (`border-color`) |
| `::item` | A button's text color and font |
| `::item:hover`, `::item:pressed` | The background in that state |
| `::item:disabled` | A disabled button's text color |
