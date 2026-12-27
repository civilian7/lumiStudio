# Drawing on Canvas in Paint

A control has no window of its own: the form draws one picture with Direct2D. Delphi code that overrides `Paint` and draws on `Canvas` works all the same, and nothing has to be declared for it.

```pascal
procedure TLevelBar.Paint;
begin
  inherited Paint;                               // Direct2D draws the background
  Canvas.Brush.Color := clGreen;
  Canvas.FillRect(Rect(2, 2, FLevel, Height - 2));
  DrawEdge(Canvas.Handle, Edge, EDGE_SUNKEN, BF_RECT);
end;
```

- Where nothing is drawn, what is behind the control shows.
- `Canvas` has what is on the screen so far. Reading `Pixels` or inverting with `PatBlt` works on those colors.
- `Canvas.Handle` can go to any Win32 function.
- On a display scaled above 100% the coordinates stay the same and the canvas scales. Text and lines are sharp; bitmaps are stretched.
- `Canvas` works in `TPaintBox.OnPaint` as well, and is in what `RenderToBitmap` and `SaveToFile` give.

A control that does not use `Canvas` is not slower for it. In a new control `D2D` is the faster way: `Canvas` reads the screen back before it draws. Controls side by side whose `Paint` uses nothing but `Canvas` are read together. One that draws with `inherited Paint` or `D2D` first and then uses `Canvas` is read on its own, which takes two or three times as long.

## Mixing with Direct2D

The two lie over each other in the order they are written: Direct2D, then `Canvas`, then Direct2D again. Two things to keep to:

- Read `Canvas.Handle` each time you use it. What is drawn after Direct2D on a handle kept in a variable goes on the picture at the next use of `Canvas`, or at the end of `Paint`.
- To measure text, `Canvas.Handle` may be given another device context for a while and then 0. 0 means "none given": the next use of `Canvas` draws on the control. `Paint` always begins drawing on the control.
- Read `PaintTarget` again too, once `Canvas` has drawn.

To open a `TD2DCanvas` of your own on the same frame, write `BeginDraw(Canvas, ...)` and not `BeginDraw(Canvas.Handle, ...)`. It does not read the handle, so the screen is not read back.

## Drawing outside Paint

What is drawn on `Canvas` elsewhere, in `OnMouseMove` for example, shows with the next frame. As on a window in Delphi, it stays until the control is painted again.

- It goes when that control is invalidated or resized. On a `TGraphicControl` it also goes when the parent is invalidated.
- It stays when another control is painted.
- Inverting the same place twice (`DSTINVERT`, `pmNotXor`) gives the first picture back.
- Before the form has been painted for the first time, nothing shows.
- A `TControlCanvas` draws on the control its `Control` names.

For something that has to stay, keep the value in a field, call `Invalidate` and draw it in `Paint`.

## PaintsWithGdi

Drawing on `Canvas` is no reason to override `PaintsWithGdi`. It is for a class that handles `WM_PAINT` itself. When it is `True`, the whole control is painted on a black bitmap: nothing shows through, and on a scaled display it is blurred.

## A form as a picture and on paper

`GetFormImage` returns the form's client area as a new `TBitmap`, which the caller frees. The form does not have to be on the screen.

`Print` prints that picture on one page, without asking. It goes to the printer chosen in `Printer` if the project uses `Vcl.Printers`, otherwise to the default printer.

| `PrintScale` | Size |
| --- | --- |
| `poProportional` | as large as on the screen (the default) |
| `poPrintToFit` | fits the page |
| `poNone` | pixel for pixel, which is small on a printer |
