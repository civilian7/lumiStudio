# Charts: user's guide

How to work with a chart on the screen, in a program made with lumi. The guide for those who write the program is [Charts: programmer's guide](charts.md).

A program may have turned some of this off.

## Charts

### Reading values

Hold the mouse over the data and the value at that place is shown in a small box. In a chart of two or more lines, the line nearest the mouse stands out and the others fade.

### Zooming and moving

| To | Do |
|---|---|
| Zoom in or out | Turn the wheel. The chart zooms about the place of the mouse |
| Move | Drag the chart |
| Go back to the first range | Double-click |

When a chart has two axes above and below, or left and right, both move together. A chart whose axis across is one of names (categories) zooms and moves across only; its range upward follows the data in view.

### The range strip

Some charts have a thin strip below them that sets the span in view.

| To | Do |
|---|---|
| Move the span | Drag the chosen span in the strip |
| Widen or narrow it | Drag either end of the chosen span |

### Charts in three dimensions

| To | Do |
|---|---|
| Turn the chart | Drag |
| Move it sideways | Drag with Shift held |
| Come nearer or go farther | Turn the wheel |
| Go back to the first view | Double-click |

### Charts whose points can be dragged or added

Where the program allows it, a point can be dragged to change its value. Press near the point and drag; it does not leave the range of the axes.

In a chart that is being drawn on, each click inside the plot adds a point to the line. A double-click ends the drawing.

## Taking the chart elsewhere

If the program has an Edit menu, Copy (Ctrl+C) with the chart selected puts it on the clipboard as a picture. If it has a menu to save a file, the chart is saved as PNG or SVG. A PNG is a picture of dots; an SVG stays sharp however large it is drawn.

## When something does not work

| What happens | What to look at |
|---|---|
| The wheel and dragging do nothing | The program may have turned them off |
| The keys do nothing | Click the chart to give it the focus |
| Zoomed in so far that no data shows | Double-click the chart to go back to the first range |
| No value box | The program may have turned it off |
