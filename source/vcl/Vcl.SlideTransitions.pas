/// <summary>
///   Drawing the change from one picture to the next: the frame at any moment of a transition effect.
/// </summary>
/// <remarks>
///   What is drawn comes from two procedures, for the old and the new scene, each filling the whole rectangle; an
///   effect only decides what of each is seen, and where. Nothing here keeps time - <c>TSlideShow</c> does - so
///   the same effects serve any two scenes (pages, cards).
/// </remarks>
unit Vcl.SlideTransitions;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Types,
  System.UITypes,
  Vcl.Direct2D;
{$ENDREGION}

type
  /// <summary>How one picture changes to the next. A direction is the one the picture or the edge moves in.</summary>
  TSlideTransition = (
    /// <summary>One of the others, a different one each time.</summary>
    stRandom,
    /// <summary>At once.</summary>
    stNone,
    stFade,
    /// <summary>To the background colour, and from it to the new picture.</summary>
    stFadeThroughColor,
    /// <summary>The new picture pushes the old one out.</summary>
    stPushLeft, stPushRight, stPushUp, stPushDown,
    /// <summary>The new picture moves in over the old one.</summary>
    stCoverLeft, stCoverRight, stCoverUp, stCoverDown,
    /// <summary>The old picture moves away from over the new one.</summary>
    stUncoverLeft, stUncoverRight, stUncoverUp, stUncoverDown,
    /// <summary>The new picture appears in place behind a moving edge.</summary>
    stWipeLeft, stWipeRight, stWipeUp, stWipeDown, stWipeDiagonal,
    /// <summary>Opens from the middle line.</summary>
    stSplitHorizontal, stSplitVertical,
    /// <summary>Strips that move in from the two sides in turn.</summary>
    stCombHorizontal, stCombVertical,
    stBlindsHorizontal, stBlindsVertical,
    /// <summary>Thin bars, in no order.</summary>
    stBarsHorizontal, stBarsVertical,
    /// <summary>A shape that grows from the middle.</summary>
    stBox, stDiamond, stCircle, stPlus,
    /// <summary>A hand that goes round; several; two that open from the top.</summary>
    stClock, stWheel, stWedge,
    /// <summary>Squares: every other one first, in no order, round to the middle, from corner to corner.</summary>
    stCheckerboard, stBlocks, stSpiral, stStairs,
    /// <summary>The new picture grows from the middle; the old one grows and fades away; turns as it grows.</summary>
    stZoom, stZoomThrough, stSpin,
    /// <summary>Turned over like a card.</summary>
    stFlipHorizontal, stFlipVertical
  );

  /// <summary>The order in which a transition's squares and bars appear: made once, when it starts.</summary>
  TSlideTransitionOrder = TArray<Integer>;

/// <summary>An effect to use: <c>stRandom</c> becomes one of the others, not <paramref name="ALast"/>.</summary>
function ResolveTransition(ATransition: TSlideTransition; ALast: TSlideTransition = stNone): TSlideTransition;

/// <summary>The order for an effect, with a new shuffle where it has none of its own.</summary>
function MakeTransitionOrder(ATransition: TSlideTransition): TSlideTransitionOrder;

/// <summary>Draws one moment of a transition.</summary>
/// <param name="AProgress">0 (the old scene) to 1 (the new one). Outside, the nearer end.</param>
/// <param name="ARect">Where: the scenes are drawn into this rectangle.</param>
/// <param name="AOrder">From <see cref="MakeTransitionOrder"/>, the same for all frames.</param>
/// <param name="ABackground">What is seen where neither scene is (a card being turned over).</param>
/// <param name="AReverse">The effect played backwards: a box closes instead of opening.</param>
procedure DrawTransition(ACanvas: TD2DCanvas; ATransition: TSlideTransition; AProgress: Single; const ARect: TRect;
  const AOrder: TSlideTransitionOrder; ABackground: TColor; AReverse: Boolean; const ADrawOld, ADrawNew: TProc);

implementation

{$REGION 'uses'}
uses
  System.Math;
{$ENDREGION}

const
  GridColumns = 16;
  GridRows = 12;
  GridCells = GridColumns * GridRows;
  { a third of the cells: the bars take every third place of the order }
  BarCount = 64;
  BlindCount = 8;
  CombCount = 10;
  WheelSpokes = 4;

function ResolveTransition(ATransition, ALast: TSlideTransition): TSlideTransition;
begin
  Result := ATransition;
  if Result = stRandom then
  begin
    repeat
      Result := TSlideTransition(Ord(stFade) + Random(Ord(High(TSlideTransition)) - Ord(stFade) + 1));
    until Result <> ALast;
  end;
end;

function MakeTransitionOrder(ATransition: TSlideTransition): TSlideTransitionOrder;
begin
  Result := nil;
  SetLength(Result, GridCells);

  if ATransition = stSpiral then
  begin
    { from the top left corner round the edge, inwards }
    var Left := 0;
    var Top := 0;
    var Right := GridColumns - 1;
    var Bottom := GridRows - 1;
    var Place := 0;
    while (Left <= Right) and (Top <= Bottom) do
    begin
      for var I := Left to Right do
      begin
        Result[Top * GridColumns + I] := Place;
        Inc(Place);
      end;

      for var I := Top + 1 to Bottom do
      begin
        Result[I * GridColumns + Right] := Place;
        Inc(Place);
      end;

      if Top < Bottom then
      begin
        for var I := Right - 1 downto Left do
        begin
          Result[Bottom * GridColumns + I] := Place;
          Inc(Place);
        end;
      end;

      if Left < Right then
      begin
        for var I := Bottom - 1 downto Top + 1 do
        begin
          Result[I * GridColumns + Left] := Place;
          Inc(Place);
        end;
      end;

      Inc(Left);
      Inc(Top);
      Dec(Right);
      Dec(Bottom);
    end;

    Exit;
  end;

  for var I := 0 to GridCells - 1 do
  begin
    Result[I] := I;
  end;

  for var I := GridCells - 1 downto 1 do
  begin
    var Other := Random(I + 1);
    var Place := Result[I];
    Result[I] := Result[Other];
    Result[Other] := Place;
  end;
end;

{ part APart of ACount of a length, on whole pixels: the parts meet without a seam }
function PartAt(ALength, APart, ACount: Integer): Integer;
begin
  Result := MulDiv(ALength, APart, ACount);
end;

{ the part of the rectangle where the new scene is seen, as the canvas' path (from the rectangle's top left corner).
  The figures do not overlap: where two did, there would be a hole. False: the effect is not of this kind }
function BuildRevealed(ACanvas: TD2DCanvas; ATransition: TSlideTransition; AProgress: Single; AWidth, AHeight: Integer;
  const AOrder: TSlideTransitionOrder): Boolean;

  procedure AddRect(ALeft, ATop, ARight, ABottom: Single);
  begin
    if (ARight <= ALeft) or (ABottom <= ATop) then
    begin
      Exit;
    end;

    ACanvas.MoveTo(ALeft, ATop);
    ACanvas.LineTo(ARight, ATop);
    ACanvas.LineTo(ARight, ABottom);
    ACanvas.LineTo(ALeft, ABottom);
    ACanvas.ClosePath;
  end;

  procedure AddCell(AColumn, ARow: Integer; APart: Single = 1);
  begin
    var Left := PartAt(AWidth, AColumn, GridColumns);
    var Right := PartAt(AWidth, AColumn + 1, GridColumns);
    AddRect(Left, PartAt(AHeight, ARow, GridRows), Left + Round((Right - Left) * APart), PartAt(AHeight, ARow + 1, GridRows));
  end;

  { a slice of the circle round the rectangle, clockwise from AStart (0: to the right) }
  procedure AddSlice(AStart, ASweep: Single);
  begin
    var CentreX := AWidth / 2;
    var CentreY := AHeight / 2;
    ACanvas.MoveTo(CentreX, CentreY);
    ACanvas.PathArc(CentreX, CentreY, Hypot(CentreX, CentreY) + 1, AStart, ASweep);
    ACanvas.ClosePath;
  end;

begin
  Result := True;
  ACanvas.BeginPath;

  var CentreX := AWidth / 2;
  var CentreY := AHeight / 2;
  var AcrossX := Round(AWidth * AProgress);
  var AcrossY := Round(AHeight * AProgress);

  case ATransition of
    stWipeRight: AddRect(0, 0, AcrossX, AHeight);
    stWipeLeft: AddRect(AWidth - AcrossX, 0, AWidth, AHeight);
    stWipeDown: AddRect(0, 0, AWidth, AcrossY);
    stWipeUp: AddRect(0, AHeight - AcrossY, AWidth, AHeight);

    stWipeDiagonal:
      begin
        ACanvas.MoveTo(0, 0);
        ACanvas.LineTo(AWidth * AProgress * 2, 0);
        ACanvas.LineTo(0, AHeight * AProgress * 2);
        ACanvas.ClosePath;
      end;

    stSplitHorizontal: AddRect(0, CentreY * (1 - AProgress), AWidth, CentreY * (1 + AProgress));
    stSplitVertical: AddRect(CentreX * (1 - AProgress), 0, CentreX * (1 + AProgress), AHeight);

    stBlindsHorizontal:
      for var I := 0 to BlindCount - 1 do
      begin
        var Top := PartAt(AHeight, I, BlindCount);
        AddRect(0, Top, AWidth, Top + Round((PartAt(AHeight, I + 1, BlindCount) - Top) * AProgress));
      end;

    stBlindsVertical:
      for var I := 0 to BlindCount - 1 do
      begin
        var Left := PartAt(AWidth, I, BlindCount);
        AddRect(Left, 0, Left + Round((PartAt(AWidth, I + 1, BlindCount) - Left) * AProgress), AHeight);
      end;

    stBarsHorizontal, stBarsVertical:
      for var I := 0 to BarCount - 1 do
      begin
        if AOrder[I * GridCells div BarCount] >= AProgress * GridCells then
        begin
          Continue;
        end;

        if ATransition = stBarsHorizontal then
        begin
          AddRect(0, PartAt(AHeight, I, BarCount), AWidth, PartAt(AHeight, I + 1, BarCount));
        end
        else
        begin
          AddRect(PartAt(AWidth, I, BarCount), 0, PartAt(AWidth, I + 1, BarCount), AHeight);
        end;
      end;

    stBox:
      AddRect(CentreX * (1 - AProgress), CentreY * (1 - AProgress), CentreX * (1 + AProgress), CentreY * (1 + AProgress));

    stDiamond:
      begin
        { twice the rectangle at the end: its sides then pass through the corners }
        ACanvas.MoveTo(CentreX, CentreY - AHeight * AProgress);
        ACanvas.LineTo(CentreX + AWidth * AProgress, CentreY);
        ACanvas.LineTo(CentreX, CentreY + AHeight * AProgress);
        ACanvas.LineTo(CentreX - AWidth * AProgress, CentreY);
        ACanvas.ClosePath;
      end;

    stCircle:
      begin
        ACanvas.PathArc(CentreX, CentreY, (Hypot(CentreX, CentreY) + 1) * AProgress, 0, 2 * Pi);
        ACanvas.ClosePath;
      end;

    stPlus:
      begin
        var Left := CentreX * (1 - AProgress);
        var Right := CentreX * (1 + AProgress);
        AddRect(Left, 0, Right, AHeight);
        AddRect(0, CentreY * (1 - AProgress), Left, CentreY * (1 + AProgress));
        AddRect(Right, CentreY * (1 - AProgress), AWidth, CentreY * (1 + AProgress));
      end;

    stClock: AddSlice(-Pi / 2, 2 * Pi * AProgress);
    stWedge: AddSlice(-Pi / 2 - Pi * AProgress, 2 * Pi * AProgress);

    stWheel:
      for var I := 0 to WheelSpokes - 1 do
      begin
        AddSlice(-Pi / 2 + I * 2 * Pi / WheelSpokes, 2 * Pi / WheelSpokes * AProgress);
      end;

    stCheckerboard:
      { every other square opens in the first half, the rest in the second }
      for var I := 0 to GridCells - 1 do
      begin
        var Column := I mod GridColumns;
        var Row := I div GridColumns;
        AddCell(Column, Row, EnsureRange(AProgress * 2 - Ord(Odd(Column + Row)), 0, 1));
      end;

    stBlocks, stSpiral:
      for var I := 0 to GridCells - 1 do
      begin
        if AOrder[I] < AProgress * GridCells then
        begin
          AddCell(I mod GridColumns, I div GridColumns);
        end;
      end;

    stStairs:
      for var I := 0 to GridCells - 1 do
      begin
        if I mod GridColumns + I div GridColumns < AProgress * (GridColumns + GridRows - 1) then
        begin
          AddCell(I mod GridColumns, I div GridColumns);
        end;
      end;
  else
    Result := False;
  end;
end;

{ a scene, moved }
procedure DrawMoved(ACanvas: TD2DCanvas; AX, AY: Integer; const ADraw: TProc);
begin
  ACanvas.TranslateBy(AX, AY);
  try
    ADraw();
  finally
    ACanvas.PopTransform;
  end;
end;

{ a scene scaled about the middle of the rectangle, and turned }
procedure DrawScaled(ACanvas: TD2DCanvas; const ARect: TRect; AScaleX, AScaleY, ADegrees: Single; const ADraw: TProc);
begin
  { a scale of nothing cannot be undone, and Direct2D refuses it }
  if (AScaleX < 0.001) or (AScaleY < 0.001) then
  begin
    Exit;
  end;

  var CentreX := (ARect.Left + ARect.Right) / 2;
  var CentreY := (ARect.Top + ARect.Bottom) / 2;
  ACanvas.TranslateBy(CentreX, CentreY);
  ACanvas.RotateAround(0, 0, ADegrees);
  ACanvas.ScaleBy(AScaleX, AScaleY);
  ACanvas.TranslateBy(-CentreX, -CentreY);
  try
    ADraw();
  finally
    ACanvas.PopTransform;
    ACanvas.PopTransform;
    ACanvas.PopTransform;
    ACanvas.PopTransform;
  end;
end;

procedure DrawFaded(ACanvas: TD2DCanvas; AOpacity: Single; const ADraw: TProc);
begin
  ACanvas.PushOpacity(AOpacity);
  try
    ADraw();
  finally
    ACanvas.PopClip;
  end;
end;

procedure DrawTransition(ACanvas: TD2DCanvas; ATransition: TSlideTransition; AProgress: Single; const ARect: TRect;
  const AOrder: TSlideTransitionOrder; ABackground: TColor; AReverse: Boolean; const ADrawOld, ADrawNew: TProc);
begin
  { backwards: the new scene is what the effect takes away }
  if AReverse then
  begin
    DrawTransition(ACanvas, ATransition, 1 - AProgress, ARect, AOrder, ABackground, False, ADrawNew, ADrawOld);
    Exit;
  end;

  if (AProgress >= 1) or (ATransition in [stRandom, stNone]) then
  begin
    ADrawNew();
    Exit;
  end;

  if AProgress <= 0 then
  begin
    ADrawOld();
    Exit;
  end;

  var Width := ARect.Width;
  var Height := ARect.Height;
  if (Width <= 0) or (Height <= 0) then
  begin
    Exit;
  end;

  var MovedX := Round(Width * AProgress);
  var MovedY := Round(Height * AProgress);

  ACanvas.PushClip(ARect);
  try
    case ATransition of
      stFade:
        begin
          ADrawOld();
          DrawFaded(ACanvas, AProgress, ADrawNew);
        end;

      stFadeThroughColor:
        begin
          ACanvas.FillRect(ARect, ABackground);
          if AProgress < 0.5 then
          begin
            DrawFaded(ACanvas, 1 - AProgress * 2, ADrawOld);
          end
          else
          begin
            DrawFaded(ACanvas, AProgress * 2 - 1, ADrawNew);
          end;
        end;

      stPushLeft:
        begin
          DrawMoved(ACanvas, -MovedX, 0, ADrawOld);
          DrawMoved(ACanvas, Width - MovedX, 0, ADrawNew);
        end;
      stPushRight:
        begin
          DrawMoved(ACanvas, MovedX, 0, ADrawOld);
          DrawMoved(ACanvas, MovedX - Width, 0, ADrawNew);
        end;
      stPushUp:
        begin
          DrawMoved(ACanvas, 0, -MovedY, ADrawOld);
          DrawMoved(ACanvas, 0, Height - MovedY, ADrawNew);
        end;
      stPushDown:
        begin
          DrawMoved(ACanvas, 0, MovedY, ADrawOld);
          DrawMoved(ACanvas, 0, MovedY - Height, ADrawNew);
        end;

      stCoverLeft, stCoverRight, stCoverUp, stCoverDown:
        begin
          ADrawOld();
          case ATransition of
            stCoverLeft: DrawMoved(ACanvas, Width - MovedX, 0, ADrawNew);
            stCoverRight: DrawMoved(ACanvas, MovedX - Width, 0, ADrawNew);
            stCoverUp: DrawMoved(ACanvas, 0, Height - MovedY, ADrawNew);
          else
            DrawMoved(ACanvas, 0, MovedY - Height, ADrawNew);
          end;
        end;

      stUncoverLeft, stUncoverRight, stUncoverUp, stUncoverDown:
        begin
          ADrawNew();
          case ATransition of
            stUncoverLeft: DrawMoved(ACanvas, -MovedX, 0, ADrawOld);
            stUncoverRight: DrawMoved(ACanvas, MovedX, 0, ADrawOld);
            stUncoverUp: DrawMoved(ACanvas, 0, -MovedY, ADrawOld);
          else
            DrawMoved(ACanvas, 0, MovedY, ADrawOld);
          end;
        end;

      stCombHorizontal, stCombVertical:
        begin
          ADrawOld();
          for var I := 0 to CombCount - 1 do
          begin
            var FromFarSide := Odd(I);
            if ATransition = stCombHorizontal then
            begin
              ACanvas.PushClip(Rect(ARect.Left, ARect.Top + PartAt(Height, I, CombCount), ARect.Right,
                ARect.Top + PartAt(Height, I + 1, CombCount)));
              DrawMoved(ACanvas, if FromFarSide then Width - MovedX else MovedX - Width, 0, ADrawNew);
            end
            else
            begin
              ACanvas.PushClip(Rect(ARect.Left + PartAt(Width, I, CombCount), ARect.Top,
                ARect.Left + PartAt(Width, I + 1, CombCount), ARect.Bottom));
              DrawMoved(ACanvas, 0, if FromFarSide then Height - MovedY else MovedY - Height, ADrawNew);
            end;
            ACanvas.PopClip;
          end;
        end;

      stZoom:
        begin
          ADrawOld();
          DrawScaled(ACanvas, ARect, AProgress, AProgress, 0, ADrawNew);
        end;

      stZoomThrough:
        begin
          ADrawNew();
          DrawFaded(ACanvas, 1 - AProgress,
            procedure
            begin
              DrawScaled(ACanvas, ARect, 1 + AProgress * 0.5, 1 + AProgress * 0.5, 0, ADrawOld);
            end);
        end;

      stSpin:
        begin
          ADrawOld();
          DrawScaled(ACanvas, ARect, AProgress, AProgress, (AProgress - 1) * 360, ADrawNew);
        end;

      stFlipHorizontal, stFlipVertical:
        begin
          ACanvas.FillRect(ARect, ABackground);
          var Shown := Abs(Cos(AProgress * Pi));
          var ScaleX := if ATransition = stFlipHorizontal then Shown else 1.0;
          var ScaleY := if ATransition = stFlipVertical then Shown else 1.0;
          if AProgress < 0.5 then
          begin
            DrawScaled(ACanvas, ARect, ScaleX, ScaleY, 0, ADrawOld);
          end
          else
          begin
            DrawScaled(ACanvas, ARect, ScaleX, ScaleY, 0, ADrawNew);
          end;
        end;
    else
      ADrawOld();

      { the path is made from the rectangle's corner, and the scene is drawn where it is }
      ACanvas.TranslateBy(ARect.Left, ARect.Top);
      var Revealed := BuildRevealed(ACanvas, ATransition, AProgress, Width, Height, AOrder);
      if Revealed then
      begin
        ACanvas.PushClipPath;
        DrawMoved(ACanvas, -ARect.Left, -ARect.Top, ADrawNew);
        ACanvas.PopClip;
      end;
      ACanvas.PopTransform;
    end;
  finally
    ACanvas.PopClip;
  end;
end;

end.
