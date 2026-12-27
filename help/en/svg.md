# SVG pictures

Images (`TImage`), icons and the pictures of a report can be SVGs. Direct2D, a part of Windows, draws them, so there is no DLL to deploy. What Direct2D does not know is turned into what it knows before it is drawn: the files that Illustrator, Figma and Inkscape export can be used as they are.

## What is drawn and what is not

| Element | Drawn | Not drawn |
|---|---|---|
| Shapes, `linearGradient`, `radialGradient`, `clipPath`, an inner `svg` | all | CSS shapes such as `clip-path: circle(...)` |
| `style` (CSS) | tags, `.class`, `#id`, `[attribute]`, `*`, lists with commas, descendants (a blank), children (`>`), `!important`, variables `var(--name)` | `@media`, `@import`, `@font-face`, and selectors with `+`, `~` or `:first-child` |
| Colors | names, `#rgb`, `#rgba`, `rgb()`, `rgba()`, `hsl()`, `currentColor` | `lab()`, `color-mix()` |
| Lengths | `px`, `pt`, `mm`, `cm`, `in`, `em`, `rem`, `%` | `calc()` |
| `use`, `symbol` | with `href` and with `xlink:href` | one that points into another file |
| `image` | a PNG, JPEG, GIF or BMP in the document (`data:`) | a picture in a file or on the web, an SVG in an SVG |
| `text`, `tspan` | font, size, weight, italics, underline, `x`, `y`, `dx`, `dy`, `text-anchor`, `letter-spacing` | `textPath`, vertical text, `rotate` for each letter, emoji in color |
| `pattern` | the fill of a shape | strokes and text, and more than 4,000 tiles |
| `marker` | all | the color `context-stroke` |
| `mask` | hard edges: white shapes, or opaque shapes with `mask-type: alpha` | what fades, by a gradient or half transparent |
| `filter`, `foreignObject`, `mix-blend-mode`, animation | | none. The shape is drawn without the effect. |

Text is drawn with the fonts of the PC that draws it. When a font is missing the next one of the list is used, and Malgun Gothic when all are. Save letters that must look the same everywhere, as in a logo, as outlines.

## Finding out what is missing

`SvgNotDrawn` returns the names of the elements that are left out of the picture. An empty result means that nothing is. It is also empty for a document that cannot be read.

```pascal
uses
  System.Svg;

var Missing := SvgNotDrawn(TFile.ReadAllText(FileName));
if Missing <> nil then
  ShowMessage('Not drawn: ' + string.Join(', ', Missing));   // filter, textPath
```

## Files from elsewhere

An address in an SVG is never opened. Pictures and fonts on the web or in files and external entities (XXE) are not read, so drawing a file from someone else makes no connection. `use` elements and `ENTITY` declarations that point at each other over and over stop at a limit, and `SvgNotDrawn` then names `use`.

## Size

`width` and `height` are the size of the picture. A unit counts 96 pixels an inch (`210mm` is 794 pixels). Without both, the size is that of the `viewBox`.
