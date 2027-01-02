# Arranging Controls in the Form Designer

Select controls in the form designer and right-click for the layout commands. Alignment, size and scale are in the **Position** menu. This page describes the others.

[![Select left alignment and leave the vertical setting unchanged to align only the left edges.](assets/alignment.png)](assets/alignment.png)

*Select left alignment and leave the vertical setting unchanged to align only the left edges.*

## Spacing

Increases (by the grid size), decreases or removes the horizontal or vertical space between the selected controls of one parent. The first control stays where it is.

## Selection

| Command | What it selects |
|---|---|
| Select all of this class | The controls on the form that have the class of the first selected one |
| Select siblings | The controls that have the parent of the first selected one |
| Select children | The controls inside the first selected one |

## Anchors

Sets in one step how controls follow the size of the form: Stretch with width, Stretch both ways, Follow the right edge, Follow the bottom edge, Reset anchors.

## Tidying up

| Command | What it does |
|---|---|
| Attach labels to inputs | Finds the input beside each label and sets `FocusControl`, `LabelPosition` and `LabelSpacing`. With labels selected, only for those |
| Tab order by position | From top to bottom, and from left to right within a row |
| Wrap in Panel, Wrap in GroupBox | Moves the selected controls into a new container. Inherited controls and tab sheets stay where they are |
| Size to contents | Fits the selected container, or the form when none is selected, to the controls inside |
| Same width / height as first selected | Takes the size of the first selected control |
| Copy position and size, then paste | Gives one control's place to the others you select |

Undo takes back every one of these commands.

## Exporting to Figma

Right-click in the form designer and choose **Export to Figma** to make a `.lumifigma.json` file. From the command line, the application is started and all the forms and dialogs it opens are exported.

```
lumi run <project> --figma[=folder]
```

In Figma desktop, register `data\figma\manifest.json` of the lumiStudio installation folder once with **Plugins > Development > Import plugin from manifest**. Run the plugin and pick the file. Each form becomes a frame, each control a layer with the component's name, and texts stay editable.

The controls are redrawn to look alike, so they are not the same to the pixel. For the real screen use `lumi run --shot`. Nonvisual components are not exported.

## Importing changes from Figma

After changing the exported design in Figma, press **Export changes** in the plugin. It saves only what changed, as `<form name>.lumifigma-changes.json`. With a form's frame selected it saves that form, otherwise every form on the page.

- In the designer: open the form, right-click and choose **Import from Figma**. One undo takes it back.
- From the command line: `lumi form apply <file> [--form=File.form] [--check]`. `--check` only shows what would change.

| Changed in Figma | In the form |
|---|---|
| Position, size | `Bounds` (for an aligned control only the height or width it can have of its own) |
| Text, the gray hint in an input | `Caption` or `Text`, `TextHint` |
| Hiding, showing | `Visible` |
| Width and text of a grid's header cell | `Columns` (when the form file has the columns) |
| Deleting or adding a layer, moving it into another container | Not applied, but reported |
| Colors, fonts | Not applied |
| Controls inside a frame | Not applied. Change them in the frame's own form |

Events, data bindings and comments stay. Moving a label that has a `LabelPosition` removes that setting. Layers are found by information kept in them at the import, not by their names (`edtName : TDBEdit`), so you may rename them.


[![Use the form designer options to set grid visibility and snapping independently.](assets/design-settings.png)](assets/design-settings.png)

*Use the form designer options to set grid visibility and snapping independently.*
