unit Vcl.ExtCtrls;

{ What the platform's units use from Vcl.ExtCtrls, on the platform (FPC only; the port
  build aliases Vcl.ExtCtrls to this unit): TTimer is the platform's
  (Vcl.Timers: OnTimer on the thread that enabled it), and the VCL's bevel
  enumerations. }

interface

uses
  System.Types, System.UITypes, Vcl.Graphics,
  { TBevelCut, TBevelWidth: Vcl.WinControls (Delphi: Vcl.Controls) }
  export Vcl.Timers;

type
  TBevelShape = (bsBox, bsFrame, bsTopLine, bsBottomLine, bsLeftLine, bsRightLine, bsSpacer);
  TBevelStyle = (bsLowered, bsRaised);
  { Delphi's: what a TSplitter's MinSize takes }
  NaturalNumber = 1..High(Integer);

{ Delphi's: a frame of Width lines along the inside of Rect on a GDI canvas - the left and top ones in TopColor,
  the right and bottom ones in BottomColor - and Rect made smaller by what was drawn. }
procedure Frame3D(Canvas: TCanvas; var Rect: TRect; TopColor, BottomColor: TColor; Width: Integer);

implementation

procedure Frame3D(Canvas: TCanvas; var Rect: TRect; TopColor, BottomColor: TColor; Width: Integer);
begin
  Canvas.Pen.Width := 1;
  { the lines run through the last point inside the rectangle }
  Dec(Rect.Right);
  Dec(Rect.Bottom);
  for var I := 1 to Width do
  begin
    Canvas.Pen.Color := TopColor;
    Canvas.Polyline([Point(Rect.Left, Rect.Bottom), Point(Rect.Left, Rect.Top), Point(Rect.Right, Rect.Top)]);
    Canvas.Pen.Color := BottomColor;
    Canvas.Polyline([Point(Rect.Right, Rect.Top), Point(Rect.Right, Rect.Bottom), Point(Rect.Left - 1, Rect.Bottom)]);
    InflateRect(Rect, -1, -1);
  end;
  Inc(Rect.Right);
  Inc(Rect.Bottom);
end;

end.
