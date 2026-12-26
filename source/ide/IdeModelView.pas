unit IdeModelView;

{ View > Model View's own viewer (no picture): a diagram model (Insight.Diagram: boxes and the lines between them)
  laid out in rows - an ancestor above its heirs, a unit above the ones it uses - and drawn with the IDE's canvas, so
  it follows the theme and the DPI, zooms (Ctrl+wheel) and scrolls, and a double click goes to the code.
  IDE-only. }

interface

uses
  System.UITypes, System.SysUtils, System.Classes, System.Types, System.Math, System.Generics.Collections, Winapi.Windows, Winapi.Messages,
  Vcl.WinControls, Vcl.Controls, Vcl.Direct2D, Vcl.ScrollControl, Vcl.Themes, Insight.Diagram, IdeViewZoom;

type
  { a box or one of its members was double clicked: where it is declared (ALine from 1; AFileName '' when the project
    does not have it) }
  TModelNavigateEvent = procedure(ASender: TObject; const AFileName: string; ALine: Integer) of object;

  TModelView = class(TScrollControl)
  private
    FModel: TDiagramModel;
    { the boxes (logical pixels at the control's DPI, zoom 1) and the lines' corner points, made when drawn }
    FBoxes: TArray<TRect>;
    FPaths: TArray<TArray<TPoint>>;
    FLayoutDirty, FFitPending: Boolean;
    FLogicalWidth, FLogicalHeight: Integer;
    FZoom: Single;
    FZoomBar: TViewZoomBar;
    FSelected, FHot: Integer;
    { the boxes the user moved, by name (their top left, logical pixels): kept while the view lives, not saved }
    FMoved: TDictionary<string, TPoint>;
    { a box held with the mouse: it, where the mouse and the box were, whether it has moved yet }
    FDragNode: Integer;
    FDragFrom, FDragOrigin: TPoint;
    FDragging: Boolean;
    FOnNavigate: TModelNavigateEvent;
    procedure Layout(ACanvas: TD2DCanvas);
    procedure SetZoom(AValue: Single; AAnchorX, AAnchorY: Integer);
    function CurrentZoom: Single;
    { where the zoom bar floats: inside the scroll bars (which lie over the window's edges) }
    function ZoomBarArea: TRect;
    function LineHeight: Integer;
    function BoxAt(AX, AY: Integer; out AMemberLine: Integer): Integer;
    { how many times a line's path goes through a box other than its two ends }
    function PathCrossings(const APath: TArray<TPoint>; AFrom, ATarget: Integer): Integer;
    function Scaled(AValue: Integer): Integer;
    function ToScreen(const APoint: TPoint): TPoint;
    procedure DrawArrowHead(ACanvas: TD2DCanvas; const ATip, AFrom: TPoint; AHollow: Boolean; AColor: TColor);
    procedure DrawMemberMark(ACanvas: TD2DCanvas; AKind: TDiagramMemberKind; const AArea: TRect);
    procedure SetSelected(AValue: Integer);
  protected
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    function DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean; override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure CMMouseLeave(var AMessage: TMessage); message CM_MOUSELEAVE;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure SetModel(const AModel: TDiagramModel);
    { the whole diagram in the window (zoom 1 at most) }
    procedure FitToWindow;
    { the boxes moved by hand go back to the places the layout gives }
    procedure ResetLayout;
    procedure ZoomBy(AFactor: Single);
    { the box of this type or unit selected; False when there is none }
    function SelectNode(const AName: string): Boolean;
    function SelectedName: string;
    { the middle of a type's box in the control (-1,-1: not drawn), and where its top left is in the diagram }
    function BoxCenter(const AName: string): TPoint;
    function BoxOrigin(const AName: string): TPoint;
    property Model: TDiagramModel read FModel;
    property Zoom: Single read FZoom;
    property OnNavigate: TModelNavigateEvent read FOnNavigate write FOnNavigate;

  public
    function AutomationKind: TAutomationKind; override;
  end;

implementation

const
  MinZoom = 0.2;
  MaxZoom = 3.0;

constructor TModelView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FZoom := 1;
  { the bars show whenever the diagram is larger than the window (not only on hover) }
  ScrollBarAutoHide := False;
  FZoomBar := TViewZoomBar.Create(MinZoom, MaxZoom, SetZoom, FitToWindow, CurrentZoom);
  FMoved := TDictionary<string, TPoint>.Create;
  FDragNode := -1;
  FSelected := -1;
  FHot := -1;
  FLayoutDirty := True;
end;

function TModelView.Scaled(AValue: Integer): Integer;
begin
  Result := MulDiv(AValue, CurrentPPI, 96);
end;

function TModelView.ToScreen(const APoint: TPoint): TPoint;
begin
  Result := Point(Round(APoint.X * FZoom) - ScrollLeft, Round(APoint.Y * FZoom) - ScrollTop);
end;

{ the members' groups: where one kind of member follows another (a divider is drawn there) }
function GroupBreaks(const ANode: TDiagramNode; AUpTo: Integer): Integer;
begin
  Result := 0;
  for var Index := 1 to Min(AUpTo, High(ANode.Members)) do
    if ANode.Members[Index].Kind <> ANode.Members[Index - 1].Kind then
      Inc(Result);
end;

function TModelView.PathCrossings(const APath: TArray<TPoint>; AFrom, ATarget: Integer): Integer;
begin
  Result := 0;
  for var Step := 0 to High(APath) - 1 do
  begin
    var A := APath[Step];
    var B := APath[Step + 1];
    for var Index := 0 to High(FBoxes) do
    begin
      if (Index = AFrom) or (Index = ATarget) then
        Continue;
      var Box := FBoxes[Index];
      if A.Y = B.Y then
      begin
        if (A.Y > Box.Top) and (A.Y < Box.Bottom) and (Max(A.X, B.X) > Box.Left) and (Min(A.X, B.X) < Box.Right) then
          Inc(Result);
      end
      else if (A.X > Box.Left) and (A.X < Box.Right) and (Max(A.Y, B.Y) > Box.Top) and (Min(A.Y, B.Y) < Box.Bottom) then
        Inc(Result);
    end;
  end;
end;

function TModelView.LineHeight: Integer;
begin
  Result := Max(Scaled(18), Round(Font.Size * CurrentPPI / 72 * 1.5));
end;

procedure TModelView.SetModel(const AModel: TDiagramModel);
begin
  var Kept := SelectedName;
  FModel := AModel;
  FSelected := -1;
  FHot := -1;
  FLayoutDirty := True;
  if Kept <> '' then
    SelectNode(Kept);
  Invalidate;
end;

procedure TModelView.SetSelected(AValue: Integer);
begin
  if AValue <> FSelected then
  begin
    FSelected := AValue;
    Invalidate;
  end;
end;

function TModelView.SelectNode(const AName: string): Boolean;
begin
  var Index := FModel.IndexOf(AName);
  Result := Index >= 0;
  SetSelected(Index);
end;

function TModelView.SelectedName: string;
begin
  Result := if (FSelected >= 0) and (FSelected <= High(FModel.Nodes)) then FModel.Nodes[FSelected].Name else '';
end;

{ ---- layout ---- }

function TModelView.BoxCenter(const AName: string): TPoint;
begin
  Result := Point(-1, -1);
  for var Index := 0 to High(FModel.Nodes) do
    if (Index <= High(FBoxes)) and SameText(FModel.Nodes[Index].Name, AName) then
      Exit(ToScreen(Point((FBoxes[Index].Left + FBoxes[Index].Right) div 2, FBoxes[Index].Top + Scaled(8))));
end;

function TModelView.BoxOrigin(const AName: string): TPoint;
begin
  Result := Point(-1, -1);
  for var Index := 0 to High(FModel.Nodes) do
    if (Index <= High(FBoxes)) and SameText(FModel.Nodes[Index].Name, AName) then
      Exit(FBoxes[Index].TopLeft);
end;

function CountOf(ADictionary: TDictionary<Integer, Integer>; AKey: Integer): Integer;
begin
  if not ADictionary.TryGetValue(AKey, Result) then
    Result := 0;
end;

procedure TModelView.Layout(ACanvas: TD2DCanvas);
type
  TSide = (sTop, sBottom, sLeft, sRight);
var
  Rank: TArray<Integer>;
  Widths, Heights: TArray<Integer>;
begin
  FLayoutDirty := False;
  var Count := Length(FModel.Nodes);
  FBoxes := nil;
  FPaths := nil;
  FLogicalWidth := 0;
  FLogicalHeight := 0;
  if Count = 0 then
    Exit;
  var Pad := Scaled(10);
  var Line := LineHeight;
  { the size of each box: its name (bold), its stereotype line, its members }
  SetLength(Widths, Count);
  SetLength(Heights, Count);
  for var Index := 0 to Count - 1 do
  begin
    var Node := FModel.Nodes[Index];
    ACanvas.SetFont(Font.Name, Font.Size, True);
    var Wide := ACanvas.TextWidth(Node.Name);
    var RowCount := 1;
    if Node.Kind in [dnInterface, dnRecord] then
      Inc(RowCount);
    ACanvas.SetFont(Font.Name, Font.Size);
    for var Member in Node.Members do
      Wide := Max(Wide, ACanvas.TextWidth(Member.Text) + Scaled(16));
    if Node.Truncated then
      Inc(RowCount);
    Inc(RowCount, Length(Node.Members));
    Widths[Index] := Max(Scaled(96), Wide + 2 * Pad);
    Heights[Index] := RowCount * Line + Pad + (if Length(Node.Members) > 0 then Pad div 2 else 0) +
      GroupBreaks(Node, High(Node.Members)) * (Pad div 2);
  end;
  { rows: an ancestor above its heirs, a unit above the ones it uses }
  SetLength(Rank, Count);
  for var Pass := 0 to Count do
  begin
    var Changed := False;
    for var Edge in FModel.Edges do
      { a use that closes a circle orders nothing: only an implementation's can }
      if (Edge.InCycle and Edge.InImplementation) then
        Continue
      else if (Edge.Kind in [deInherits, deImplements, deUses]) or
        ((Edge.Kind = deAssociation) and FModel.Nodes[Edge.Target].Brief) then
        if Rank[Edge.Target] < Rank[Edge.From] + 1 then
        begin
          Rank[Edge.Target] := Rank[Edge.From] + 1;
          Changed := True;
        end;
    if not Changed then
      Break;
  end;
  var MaxRank := 0;
  for var Value in Rank do
    MaxRank := Max(MaxRank, Value);
  { each row's order: by the middle of the boxes it hangs from in the row above (twice), the wide rows folded }
  var Rows: TArray<TArray<Integer>>;
  SetLength(Rows, MaxRank + 1);
  for var Index := 0 to Count - 1 do
    Rows[Rank[Index]] := Rows[Rank[Index]] + [Index];
  var Place: TArray<Double>;
  SetLength(Place, Count);
  for var Sweep := 0 to 1 do
    for var Level := 0 to MaxRank do
    begin
      var Members := Rows[Level];
      var Keys: TArray<Double>;
      SetLength(Keys, Length(Members));
      for var Slot := 0 to High(Members) do
      begin
        var Sum := 0.0;
        var Number := 0;
        for var Edge in FModel.Edges do
          if (Edge.Target = Members[Slot]) and (Rank[Edge.From] < Level) then
          begin
            Sum := Sum + Place[Edge.From];
            Inc(Number);
          end;
        Keys[Slot] := if Number > 0 then Sum / Number else Slot;
      end;
      { a stable sort by the key }
      for var A := 1 to High(Members) do
      begin
        var Node := Members[A];
        var Key := Keys[A];
        var B := A - 1;
        while (B >= 0) and (Keys[B] > Key) do
        begin
          Members[B + 1] := Members[B];
          Keys[B + 1] := Keys[B];
          Dec(B);
        end;
        Members[B + 1] := Node;
        Keys[B + 1] := Key;
      end;
      Rows[Level] := Members;
      for var Slot := 0 to High(Members) do
        Place[Members[Slot]] := Slot;
    end;
  { the widest a row may be before it goes on in a line below it }
  var Gap := Scaled(28);
  var Margin := Scaled(24);
  var RowGap := Scaled(56);
  var LimitWidth := Scaled(1500);
  for var Index := 0 to Count - 1 do
    LimitWidth := Max(LimitWidth, Widths[Index] + 2 * Margin);
  SetLength(FBoxes, Count);
  var Lines: TArray<TArray<Integer>> := nil;
  for var Level := 0 to MaxRank do
  begin
    var Current: TArray<Integer> := nil;
    var Used := Margin;
    for var Index in Rows[Level] do
    begin
      if (Current <> nil) and (Used + Widths[Index] + Margin > LimitWidth) then
      begin
        Lines := Lines + [Current];
        Current := nil;
        Used := Margin;
      end;
      Current := Current + [Index];
      Inc(Used, Widths[Index] + Gap);
    end;
    if Current <> nil then
      Lines := Lines + [Current];
  end;
  var WidestLine := 0;
  for var Members in Lines do
  begin
    var Total := 2 * Margin - Gap;
    for var Index in Members do
      Inc(Total, Widths[Index] + Gap);
    WidestLine := Max(WidestLine, Total);
  end;
  var Top := Margin;
  var BoxLine: TArray<Integer>;
  SetLength(BoxLine, Count);
  var ChannelY: TArray<Integer> := nil;
  var LineNumber := 0;
  for var Members in Lines do
  begin
    var Total := -Gap;
    var Tallest := 0;
    for var Index in Members do
    begin
      Inc(Total, Widths[Index] + Gap);
      Tallest := Max(Tallest, Heights[Index]);
    end;
    var Left := (WidestLine - Total) div 2;
    for var Index in Members do
    begin
      FBoxes[Index] := Rect(Left, Top, Left + Widths[Index], Top + Heights[Index]);
      BoxLine[Index] := LineNumber;
      Inc(Left, Widths[Index] + Gap);
    end;
    { the channel under this line, between it and the next: the lines run along it }
    ChannelY := ChannelY + [Top + Tallest + RowGap div 2];
    Inc(LineNumber);
    Inc(Top, Tallest + RowGap);
  end;
  FLogicalWidth := WidestLine;
  FLogicalHeight := Top - RowGap + Margin;
  { the boxes the user moved stay where they were put; the diagram is as large as they need }
  for var Index := 0 to Count - 1 do
  begin
    var Moved: TPoint;
    if FMoved.TryGetValue(FModel.Nodes[Index].Name, Moved) then
      FBoxes[Index] := Rect(Moved.X, Moved.Y, Moved.X + Widths[Index], Moved.Y + Heights[Index]);
    FLogicalWidth := Max(FLogicalWidth, FBoxes[Index].Right + Margin);
    FLogicalHeight := Max(FLogicalHeight, FBoxes[Index].Bottom + Margin);
  end;
  { the lines: out of the side that faces the other box, along the side by turns }
  SetLength(FPaths, Length(FModel.Edges));
  var Slots: TDictionary<Integer, Integer> := nil;
  var Totals := TDictionary<Integer, Integer>.Create;
  Slots := TDictionary<Integer, Integer>.Create;
  try
    var Sides: TArray<TArray<TSide>>;
    SetLength(Sides, Length(FModel.Edges));
    for var E := 0 to High(FModel.Edges) do
    begin
      var Edge := FModel.Edges[E];
      SetLength(Sides[E], 2);
      var P := FBoxes[Edge.From];
      var Q := FBoxes[Edge.Target];
      if Q.Top >= P.Bottom then
      begin
        Sides[E][0] := sBottom;
        Sides[E][1] := sTop;
      end
      else if Q.Bottom <= P.Top then
      begin
        Sides[E][0] := sTop;
        Sides[E][1] := sBottom;
      end
      else if Q.Left >= P.Right then
      begin
        Sides[E][0] := sRight;
        Sides[E][1] := sLeft;
      end
      else
      begin
        Sides[E][0] := sLeft;
        Sides[E][1] := sRight;
      end;
      for var End_ := 0 to 1 do
      begin
        var Key := (if End_ = 0 then Edge.From else Edge.Target) * 8 + Ord(Sides[E][End_]);
        Totals.AddOrSetValue(Key, CountOf(Totals, Key) + 1);
      end;
    end;
    for var E := 0 to High(FModel.Edges) do
    begin
      var Edge := FModel.Edges[E];
      var Ends: array[0..1] of TPoint;
      for var End_ := 0 to 1 do
      begin
        var Owner := if End_ = 0 then Edge.From else Edge.Target;
        var Box := FBoxes[Owner];
        var Key := Owner * 8 + Ord(Sides[E][End_]);
        var Number := CountOf(Slots, Key);
        Slots.AddOrSetValue(Key, Number + 1);
        var Count_ := Totals[Key];
        case Sides[E][End_] of
          sTop: Ends[End_] := Point(Box.Left + Box.Width * (Number + 1) div (Count_ + 1), Box.Top);
          sBottom: Ends[End_] := Point(Box.Left + Box.Width * (Number + 1) div (Count_ + 1), Box.Bottom);
          sLeft: Ends[End_] := Point(Box.Left, Box.Top + Box.Height * (Number + 1) div (Count_ + 1));
        else
          Ends[End_] := Point(Box.Right, Box.Top + Box.Height * (Number + 1) div (Count_ + 1));
        end;
      end;
      var Path: TArray<TPoint>;
      if Sides[E][0] in [sTop, sBottom] then
      begin
        { down (or up), across, down: along one of the channels between the rows, the one that goes through the fewest
          boxes (then the shortest), a little different for each line }
        var Best := -1;
        var BestScore := MaxInt;
        for var Channel := Min(BoxLine[Edge.From], BoxLine[Edge.Target]) to
          Max(BoxLine[Edge.From], BoxLine[Edge.Target]) - 1 do
        begin
          var Y := ChannelY[Channel] + ((E mod 5) - 2) * Scaled(4);
          { a moved box may leave a channel outside the way between the two ends }
          if (Y <= Min(Ends[0].Y, Ends[1].Y)) or (Y >= Max(Ends[0].Y, Ends[1].Y)) then
            Continue;
          var Candidate: TArray<TPoint> := [Ends[0], Point(Ends[0].X, Y), Point(Ends[1].X, Y), Ends[1]];
          var Score := PathCrossings(Candidate, Edge.From, Edge.Target) * 1000000 +
            Abs(Ends[0].Y - Y) + Abs(Ends[1].X - Ends[0].X) + Abs(Y - Ends[1].Y);
          if Score < BestScore then
          begin
            BestScore := Score;
            Best := Y;
          end;
        end;
        if Best < 0 then
          Best := (Ends[0].Y + Ends[1].Y) div 2;
        Path := [Ends[0], Point(Ends[0].X, Best), Point(Ends[1].X, Best), Ends[1]];
      end
      else
      begin
        var Middle := (Ends[0].X + Ends[1].X) div 2;
        Path := [Ends[0], Point(Middle, Ends[0].Y), Point(Middle, Ends[1].Y), Ends[1]];
      end;
      FPaths[E] := Path;
    end;
  finally
    Slots.Free;
    Totals.Free;
  end;
end;

{ ---- drawing ---- }

{ what a member is, by a small mark before it: a field a hollow square, a method a filled circle, a property a filled
  diamond, an event a hollow triangle }
procedure TModelView.DrawMemberMark(ACanvas: TD2DCanvas; AKind: TDiagramMemberKind; const AArea: TRect);
begin
  var Size := Max(5, AArea.Width - 2);
  var Left := AArea.Left + (AArea.Width - Size) div 2;
  var Top := AArea.Top + (AArea.Height - Size) div 2;
  var Box := Rect(Left, Top, Left + Size, Top + Size);
  var CenterX := Left + Size div 2;
  var CenterY := Top + Size div 2;
  case AKind of
    dmField:
      ACanvas.DrawRect(Box, Theme('text.secondary'));
    dmMethod:
      ACanvas.FillEllipse(Box, Theme('accent'));
    dmProperty:
      ACanvas.FillPolygon([Point(CenterX, Top), Point(Box.Right, CenterY), Point(CenterX, Box.Bottom), Point(Left, CenterY)],
        Theme('status.warning'));
    dmEvent:
      ACanvas.DrawPolygon([Point(CenterX, Top), Point(Box.Right, Box.Bottom), Point(Left, Box.Bottom)], Theme('accent'));
  end;
end;

procedure TModelView.DrawArrowHead(ACanvas: TD2DCanvas; const ATip, AFrom: TPoint; AHollow: Boolean; AColor: TColor);
begin
  { the head at ATip, the line coming from AFrom (zoomed pixels) }
  var DX := ATip.X - AFrom.X;
  var DY := ATip.Y - AFrom.Y;
  var Length_ := Sqrt(DX * DX + DY * DY);
  if Length_ < 0.5 then
    Exit;
  var UX := DX / Length_;
  var UY := DY / Length_;
  var Size := Max(6, Round(Scaled(10) * FZoom));
  var Base := Point(Round(ATip.X - UX * Size), Round(ATip.Y - UY * Size));
  var Left := Point(Round(Base.X - UY * Size / 2), Round(Base.Y + UX * Size / 2));
  var Right := Point(Round(Base.X + UY * Size / 2), Round(Base.Y - UX * Size / 2));
  if AHollow then
  begin
    ACanvas.FillPolygon([ATip, Left, Right], Theme('bg'));
    ACanvas.DrawPolygon([ATip, Left, Right], AColor);
  end
  else
  begin
    ACanvas.DrawLine(ATip.X, ATip.Y, Left.X, Left.Y, AColor);
    ACanvas.DrawLine(ATip.X, ATip.Y, Right.X, Right.Y, AColor);
  end;
end;

procedure TModelView.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  if FLayoutDirty then
    Layout(ACanvas);
  { nothing to fit (an empty model) is not asked again: it would repaint for ever }
  if FFitPending then
  begin
    FFitPending := False;
    if FLogicalWidth > 0 then
      FitToWindow;
  end;
  SetContentSize(Round(FLogicalWidth * FZoom), Round(FLogicalHeight * FZoom));
  ACanvas.FillRect(ClientRect, Theme('bg'));
  var OffsetX := -ScrollLeft;
  var OffsetY := -ScrollTop;
  var LineColor := Theme('text.secondary');
  var Accent := Theme('accent');

  { the lines under the boxes }
  for var E := 0 to High(FModel.Edges) do
  begin
    var Edge := FModel.Edges[E];
    var Path := FPaths[E];
    var Dashed := (Edge.Kind = deImplements) or Edge.InImplementation;
    var Color := if (Edge.From = FSelected) or (Edge.Target = FSelected) then Accent else
      if Edge.InCycle then Theme('status.danger') else LineColor;
    for var Step := 0 to High(Path) - 1 do
    begin
      var A := ToScreen(Path[Step]);
      var B := ToScreen(Path[Step + 1]);
      if Dashed and (A.X = B.X) then
        ACanvas.DrawDashedVLine(A.X, Min(A.Y, B.Y), Max(A.Y, B.Y), Color, 5, 4)
      else if Dashed and (A.Y = B.Y) then
        ACanvas.DrawDashedHLine(Min(A.X, B.X), Max(A.X, B.X), A.Y, Color, 5, 4)
      else
        ACanvas.DrawLine(A.X, A.Y, B.X, B.Y, Color);
    end;
    var Last := High(Path);
    case Edge.Kind of
      deInherits, deImplements: DrawArrowHead(ACanvas, ToScreen(Path[0]), ToScreen(Path[1]), True, Color);
      deAssociation, deUses: DrawArrowHead(ACanvas, ToScreen(Path[Last]), ToScreen(Path[Last - 1]), False, Color);
    end;
    if (Edge.Kind = deAssociation) and (Edge.Caption <> '') and (FZoom >= 0.5) then
    begin
      var Tip := ToScreen(Path[Last]);
      ACanvas.SetFont(Font.Name, Font.Size * 0.85 * FZoom);
      ACanvas.DrawTextRect(Rect(Tip.X + 4, Tip.Y - Round(LineHeight * FZoom) - 2, Tip.X + Round(Scaled(160) * FZoom),
        Tip.Y - 2), Edge.Caption, taLeftJustify, Theme('text.secondary'), 1, 0);
    end;
  end;
  { the boxes }
  var Line := Round(LineHeight * FZoom);
  var Pad := Round(Scaled(10) * FZoom);
  for var Index := 0 to High(FModel.Nodes) do
  begin
    var Node := FModel.Nodes[Index];
    var Box := FBoxes[Index];
    var Area := Rect(Round(Box.Left * FZoom) + OffsetX, Round(Box.Top * FZoom) + OffsetY,
      Round(Box.Right * FZoom) + OffsetX, Round(Box.Bottom * FZoom) + OffsetY);
    if (Area.Right < 0) or (Area.Bottom < 0) or (Area.Left > ClientWidth) or (Area.Top > ClientHeight) then
      Continue;
    var Radius := Max(2, Round(Scaled(3) * FZoom));
    ACanvas.FillRoundRect(Area, Radius, if Node.Brief then Theme('bg.secondary') else Theme('bg.card'));
    var Border := if Index = FSelected then Accent else if Node.InCycle then Theme('status.danger') else
      if Index = FHot then Theme('border.strong') else Theme('border');
    if Node.Brief then
      ACanvas.DrawDashedRect(Area, Border, 4)
    else
      ACanvas.DrawRoundRectOutline(Area, Radius, Border, 1, if Index = FSelected then 2 else 1);
    if FZoom < 0.35 then
    begin
      Continue;
    end;
    var Top := Area.Top + Pad div 2;
    var Muted := Theme('text.secondary');
    if Node.Kind in [dnInterface, dnRecord] then
    begin
      ACanvas.SetFont(Font.Name, Font.Size * 0.85 * FZoom);
      ACanvas.DrawTextRect(Rect(Area.Left, Top, Area.Right, Top + Line),
        if Node.Kind = dnInterface then '<<interface>>' else '<<record>>', taCenter, Muted, 1, 0);
      Inc(Top, Line);
    end;
    ACanvas.SetFont(Font.Name, Font.Size * FZoom, True);
    ACanvas.DrawTextRect(Rect(Area.Left, Top, Area.Right, Top + Line), Node.Name, taCenter,
      if Node.Brief then Muted else Theme('text'), 1, 0);
    Inc(Top, Line);
    if (Length(Node.Members) > 0) and (FZoom >= 0.5) then
    begin
      ACanvas.DrawLine(Area.Left, Top + Pad div 4, Area.Right, Top + Pad div 4, Border);
      Inc(Top, Pad div 2);
      ACanvas.SetFont(Font.Name, Font.Size * FZoom);
      for var Slot := 0 to High(Node.Members) do
      begin
        { fields, methods, properties, events: a divider between the groups }
        if (Slot > 0) and (Node.Members[Slot].Kind <> Node.Members[Slot - 1].Kind) then
        begin
          ACanvas.DrawLine(Area.Left, Top + Pad div 4, Area.Right, Top + Pad div 4, Border);
          Inc(Top, Pad div 2);
        end;
        DrawMemberMark(ACanvas, Node.Members[Slot].Kind, Rect(Area.Left + Pad, Top, Area.Left + Pad + Round(Scaled(12) * FZoom), Top + Line));
        ACanvas.DrawTextRect(Rect(Area.Left + Pad + Round(Scaled(16) * FZoom), Top, Area.Right - Pad, Top + Line),
          Node.Members[Slot].Text, taLeftJustify, Theme('text'), 1, 0);
        Inc(Top, Line);
      end;
      if Node.Truncated then
        ACanvas.DrawTextRect(Rect(Area.Left + Pad, Top, Area.Right - Pad, Top + Line), '...', taLeftJustify, Muted, 1, 0);
    end;
  end;
  PaintScrollBars(ACanvas);
  FZoomBar.Paint(ACanvas, Font.Name, FZoom, ZoomBarArea, CurrentPPI);
end;

{ ---- mouse ---- }

function TModelView.BoxAt(AX, AY: Integer; out AMemberLine: Integer): Integer;
begin
  Result := -1;
  AMemberLine := 0;
  var X := (AX + ScrollLeft) / FZoom;
  var Y := (AY + ScrollTop) / FZoom;
  for var Index := High(FBoxes) downto 0 do
    if (X >= FBoxes[Index].Left) and (X < FBoxes[Index].Right) and (Y >= FBoxes[Index].Top) and
      (Y < FBoxes[Index].Bottom) then
    begin
      Result := Index;
      var Node := FModel.Nodes[Index];
      { a member row: below the name (and the stereotype line) }
      var Header := LineHeight * (if Node.Kind in [dnInterface, dnRecord] then 2 else 1) + Scaled(10) div 2 + Scaled(10) div 2;
      var Offset := Y - FBoxes[Index].Top - Header;
      for var Slot := 0 to High(Node.Members) do
      begin
        var RowTop := Slot * LineHeight + GroupBreaks(Node, Slot) * (Scaled(10) div 2);
        if (Offset >= RowTop) and (Offset < RowTop + LineHeight) then
        begin
          AMemberLine := Node.Members[Slot].Line;
          Break;
        end;
      end;
      Exit;
    end;
end;

procedure TModelView.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  var Redraw: Boolean;
  var OnBar := FZoomBar.MouseMove(AX, AY, Redraw);
  if Redraw then
    Invalidate;
  if OnBar then
  begin
    if FHot >= 0 then
    begin
      FHot := -1;
      Invalidate;
    end;
    Cursor := crDefault;
    Exit;
  end;
  { a box held: it follows the mouse (a little movement first, so a click does not move it) }
  if FDragNode >= 0 then
  begin
    { the window keeps the mouse for the box from the press to the release }
    var MovedX := AX - FDragFrom.X;
    var MovedY := AY - FDragFrom.Y;
    if not FDragging and ((Abs(MovedX) > Scaled(4)) or (Abs(MovedY) > Scaled(4))) then
      FDragging := True;
    if FDragging then
    begin
      FMoved.AddOrSetValue(FModel.Nodes[FDragNode].Name, Point(Max(0, FDragOrigin.X + Round(MovedX / FZoom)),
        Max(0, FDragOrigin.Y + Round(MovedY / FZoom))));
      FLayoutDirty := True;
      Cursor := crSizeAll;
      Invalidate;
    end;
    Exit;
  end;
  inherited;
  var MemberLine: Integer;
  var Hot := BoxAt(AX, AY, MemberLine);
  if Hot <> FHot then
  begin
    FHot := Hot;
    Cursor := if Hot >= 0 then crHandPoint else crDefault;
    Invalidate;
  end;
end;

procedure TModelView.CMMouseLeave(var AMessage: TMessage);
begin
  inherited;
  if FZoomBar.MouseLeave then
    Invalidate;
  if FHot >= 0 then
  begin
    FHot := -1;
    Invalidate;
  end;
end;

procedure TModelView.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if (AButton = mbLeft) and FZoomBar.MouseDown(AX, AY) then
    Exit;
  inherited;
  if (AButton <> mbLeft) or IsScrollBarHit(AX, AY) then
    Exit;
  var MemberLine: Integer;
  var Hit := BoxAt(AX, AY, MemberLine);
  SetSelected(Hit);
  if (Hit >= 0) and not (ssDouble in AShift) then
  begin
    FDragNode := Hit;
    FDragging := False;
    FDragFrom := Point(AX, AY);
    FDragOrigin := FBoxes[Hit].TopLeft;
  end;
  if (Hit >= 0) and (ssDouble in AShift) and Assigned(FOnNavigate) and (FModel.Nodes[Hit].FileName <> '') then
    FOnNavigate(Self, FModel.Nodes[Hit].FileName, if MemberLine > 0 then MemberLine else FModel.Nodes[Hit].Line);
end;

function TModelView.ZoomBarArea: TRect;
begin
  Result := ClientRect;
  Dec(Result.Right, Scaled(14));
  Dec(Result.Bottom, Scaled(14));
end;

function TModelView.CurrentZoom: Single;
begin
  Result := FZoom;
end;

procedure TModelView.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if FZoomBar.MouseUp then
    Exit;
  if FDragNode >= 0 then
  begin
    FDragNode := -1;
    FDragging := False;
    Cursor := crHandPoint;
  end;
  inherited;
end;

destructor TModelView.Destroy;
begin
  FZoomBar.Free;
  FMoved.Free;
  inherited Destroy;
end;

procedure TModelView.SetZoom(AValue: Single; AAnchorX, AAnchorY: Integer);
begin
  AValue := Min(MaxZoom, Max(MinZoom, AValue));
  if SameValue(AValue, FZoom, 0.001) then
    Exit;
  { what is under the anchor stays under it }
  var LogicalX := (AAnchorX + ScrollLeft) / FZoom;
  var LogicalY := (AAnchorY + ScrollTop) / FZoom;
  FZoom := AValue;
  SetContentSize(Round(FLogicalWidth * FZoom), Round(FLogicalHeight * FZoom));
  ScrollLeft := Round(LogicalX * FZoom - AAnchorX);
  ScrollTop := Round(LogicalY * FZoom - AAnchorY);
  Invalidate;
end;

procedure TModelView.ZoomBy(AFactor: Single);
begin
  SetZoom(FZoom * AFactor, ClientWidth div 2, ClientHeight div 2);
end;

procedure TModelView.ResetLayout;
begin
  FMoved.Clear;
  FLayoutDirty := True;
  Invalidate;
end;

procedure TModelView.FitToWindow;
begin
  { the layout is made when drawn: not there yet, then at the first drawing }
  if FLayoutDirty or (FLogicalWidth <= 0) then
  begin
    FFitPending := True;
    Invalidate;
    Exit;
  end;
  FZoom := 1;
  var Fit := Min(ClientWidth / FLogicalWidth, ClientHeight / FLogicalHeight);
  SetZoom(Min(1.0, Fit), 0, 0);
  ScrollLeft := 0;
  ScrollTop := 0;
end;

function TModelView.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean;
begin
  if ssCtrl in AShift then
  begin
    var Local := ScreenToClient(AMousePos);
    SetZoom(FZoom * Power(1.1, AWheelDelta / 120), Local.X, Local.Y);
    Exit(True);
  end;
  Result := inherited DoMouseWheel(AShift, AWheelDelta, AMousePos);
end;

function TModelView.AutomationKind: TAutomationKind;
begin
  Result := akImage;
end;

end.
