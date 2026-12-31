{ State of one mark placed in the gutter or mark column: whether it is on and where it sits.

  Warning: the name says "glyph" but there is no picture. It used to hold two <c>TBitmap</c>s (one plugged in
  from outside and a built-in one read from resources), made transparent with a mask color and stamped with GDI
  <c>Canvas.Draw</c>. That drawing path was removed, and no one read the bitmaps after that, yet each editor
  opened still made ten bitmaps through five of these objects (<c>ActiveLine</c>,
  <c>CodeFolding.Hint.Indicator</c>, <c>Scroll</c>, <c>SyncEdit</c>, <c>WordWrap</c>). The name was not changed
  because <c>uses</c> clauses and property names are embedded all over the repository.

  Warning: the two that remain have owners. <c>Visible</c> decides behavior (whether the sync edit
  start spot can be clicked, whether the fold mark is drawn), and <c>Left</c> is the horizontal position of that
  spot. <c>Bitmap</c>, <c>MaskColor</c>, <c>Width</c> and <c>Height</c> were removed because setting them did
  nothing: left in, users would search long for the cause.

  Warning: if pictures are needed again, take them by name from <c>SvgIcons</c> (Vcl.Svg) and draw with D2D. The
  mask color approach cannot follow DPI and themes and leaves jagged edges. }
unit Vcl.TextEditor.Glyph;

interface

{$REGION 'uses'}
uses
  System.Classes;
{$ENDREGION}

type
  /// <summary>Editor setting: a small mark the editor draws: whether it shows and how far in.</summary>
  TTextEditorGlyph = class(TPersistent)
  strict private
    FLeft: Integer;
    FVisible: Boolean;

    FOnChange: TNotifyEvent;
    procedure SetLeft(const AValue: Integer);
    procedure SetVisible(const AValue: Boolean);
  public
    /// <summary>Creates one mark.</summary>
    /// <remarks>Warning: a constructor without arguments: it used to take a resource name and a mask color and read
    ///   a bitmap (see the unit header). All the values callers passed were discarded.</remarks>
    constructor Create;
    procedure Assign(ASource: TPersistent); override;
    /// <summary>The screen scale changed: moves the horizontal position accordingly.</summary>
    /// <param name="AMultiplier">Numerator of the new scale.</param>
    /// <param name="ADivider">Denominator of the new scale.</param>
    procedure ChangeScale(const AMultiplier, ADivider: Integer);
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  published
    /// <summary>Horizontal position of the mark (from the left). At 96DPI.</summary>
    property Left: Integer read FLeft write SetLeft default 2;
    /// <summary>Whether this mark is used. Decides behavior (see the unit header).</summary>
    property Visible: Boolean read FVisible write SetVisible default True;
  end;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows;   { MulDiv }
{$ENDREGION}

constructor TTextEditorGlyph.Create;
begin
  inherited Create;

  FVisible := True;
  FLeft := 2;
end;

procedure TTextEditorGlyph.Assign(ASource: TPersistent);
begin
  if Assigned(ASource) and (ASource is TTextEditorGlyph) then
  begin
    var LSource := TTextEditorGlyph(ASource);

    FVisible := LSource.FVisible;
    FLeft := LSource.FLeft;

    if Assigned(FOnChange) then
    begin
      FOnChange(Self);
    end;
  end
  else
  begin
    inherited Assign(ASource);
  end;
end;

procedure TTextEditorGlyph.ChangeScale(const AMultiplier, ADivider: Integer);
begin
  { 주의: 배율을 그대로 쓴다 — 정수 나눗셈으로 몫을 먼저 내면 125%·150% 에서 1 이 되어 배율이
    죽는다(그 DPI 에서 자리가 안 옮겨졌다). }
  FLeft := MulDiv(FLeft, AMultiplier, ADivider);
end;

procedure TTextEditorGlyph.SetVisible(const AValue: Boolean);
begin
  if FVisible = AValue then
  begin
    Exit;
  end;

  FVisible := AValue;

  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;
end;

procedure TTextEditorGlyph.SetLeft(const AValue: Integer);
begin
  if FLeft = AValue then
  begin
    Exit;
  end;

  FLeft := AValue;

  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;
end;

end.
