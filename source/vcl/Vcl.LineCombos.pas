/// <summary>
///   Two combos that choose line style and line width by picture.
/// </summary>
/// <remarks>
///   If a line selection cell says '파선', the chooser must read the word and draw the line in their head. These two
///   actually draw the line in the item place.
///   <para>Based on <c>OwnerDraw</c> + the <c>DrawComboItem</c> hook of <see cref="Vcl.ComboBox.TComboBox"/>. The same
///   drawing code is used for the closed cell and the drop-down list, so they do not look different open and
///   closed.</para>
///   <para>Warning: the value and <c>ItemIndex</c> are not held separately. The value is always read from the
///   current index — holding both a field and an index and syncing them by hand on each <c>Click</c> makes them
///   diverge when the value is changed in code.</para>
/// </remarks>
unit Vcl.LineCombos;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Types,
  System.UITypes,
  Vcl.Color,
  Vcl.ComboBox,
  Vcl.Canvas,
  Vcl.Direct2D,
  Vcl.UITypes;
{$ENDREGION}

type
  /// <summary>Line style.</summary>
  /// <remarks>
  ///   Warning: <c>TPenStyle</c> is not enough — GDI pens have no double line, which is common in drawing and
  ///   report borders. So it has its own enumeration.
  ///   Warning: do not reorder or insert in the middle — ordinals are stored in <c>.dfm</c> and documents.
  ///   Append new values only at the end.
  /// </remarks>
  TLineStyleKind = (
    /// <summary>Solid line.</summary>
    lskSolid,
    /// <summary>Dashed line.</summary>
    lskDash,
    /// <summary>Dotted line.</summary>
    lskDot,
    /// <summary>Dash-dot line.</summary>
    lskDashDot,
    /// <summary>Dash-dot-dot line.</summary>
    lskDashDotDot,
    /// <summary>Double solid line. Not in GDI pens, so drawn as two lines.</summary>
    lskDouble,
    /// <summary>Sparse dotted line.</summary>
    lskAltDot
  );

  /// <summary>
  ///   Line style combo: solid / dashed / dotted / dash-dot / dash-dot-dot / double / sparse dotted.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TLineStyleComboBox = class(TComboBox)
  strict private
    function  GetKind: TLineStyleKind;
    procedure SetKind(AValue: TLineStyleKind);
    function  GetLineStyle: TPenStyle;
    procedure SetLineStyle(AValue: TPenStyle);
  protected
    procedure DrawComboItem(AD2D: TD2DCanvas; AIndex: Integer; const ARect: TRect;
      ASelected, AHover: Boolean; var AHandled: Boolean); override;
    /// <summary>Always False: the list is a fixed list filled by the constructor (it is screen text, so it is not kept
/// in the <c>.dfm</c>).</summary>
    /// <returns>False.</returns>
    function  IsItemsStored: Boolean; override;
    /// <summary>Always False: the chosen value is stored as <c>Kind</c>.</summary>
    /// <returns>False.</returns>
    function  IsItemIndexStored: Boolean; override;
    /// <summary>Always False: the text is the name of the chosen item.</summary>
    /// <returns>False.</returns>
    function  IsTextStored: Boolean; override;
  public
    constructor Create(AOwner: TComponent); override;
  published
    /// <summary>Chosen line style.</summary>
    property Kind: TLineStyleKind read GetKind write SetKind default lskSolid;
    /// <summary>
    ///   The chosen line style as GDI <c>TPenStyle</c>. Assigning a value not in the list falls to solid.
    /// </summary>
    /// <remarks>
    ///   Warning: a style <c>TPenStyle</c> cannot express (<c>lskDouble</c>) reads as <c>psSolid</c> — the value is
    ///   lost. Use it only when passing to GDI, and save and compare with <see cref="Kind"/>.
    /// </remarks>
    property LineStyle: TPenStyle read GetLineStyle write SetLineStyle stored False default psSolid;
    /// <summary>Draws items as line samples. Default True.</summary>
    property OwnerDraw default True;
  end;

  /// <summary>
  ///   Line width combo: 1 / 1.5 / 2 / 3 pt.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TLineWidthComboBox = class(TComboBox)
  strict private
    function  GetLineWidth: Single;
    procedure SetLineWidth(AValue: Single);
    function  IsLineWidthStored: Boolean;
  protected
    procedure DrawComboItem(AD2D: TD2DCanvas; AIndex: Integer; const ARect: TRect;
      ASelected, AHover: Boolean; var AHandled: Boolean); override;
    /// <summary>Always False: the list is a fixed list filled by the constructor (it is screen text, so it is not kept
/// in the <c>.dfm</c>).</summary>
    /// <returns>False.</returns>
    function  IsItemsStored: Boolean; override;
    /// <summary>Always False: the chosen value is stored as <c>LineWidth</c>.</summary>
    /// <returns>False.</returns>
    function  IsItemIndexStored: Boolean; override;
    /// <summary>Always False: the text is the name of the chosen item.</summary>
    /// <returns>False.</returns>
    function  IsTextStored: Boolean; override;
  public
    constructor Create(AOwner: TComponent); override;
  published
    /// <summary>
    ///   Chosen line width (pt). Assigning a value not in the list selects the closest item.
    /// </summary>
    property LineWidth: Single read GetLineWidth write SetLineWidth stored IsLineWidthStored;
    /// <summary>Draws items as line samples. Default True.</summary>
    property OwnerDraw default True;
  end;

/// <summary>Display name of a line style.</summary>
function LineStyleName(AKind: TLineStyleKind): string;

/// <summary>
///   Draws a line style preview: used where exactly the same look as the combo items is needed.
/// </summary>
/// <param name="AD2D">Canvas to draw on.</param>
/// <param name="ARect">Item area. The line goes at the vertical center.</param>
/// <param name="APPI">Current DPI. Logical dimensions at 96 are scaled up to this.</param>
/// <param name="AKind">Line style.</param>
/// <param name="AWidth">Line width (pt).</param>
/// <param name="ALabel">Name written right of the line. Only the line if an empty string.</param>
/// <param name="AColor">Line and text color.</param>
/// <remarks>
///   Warning: exported so callers do not write the dash rules again. Drawing the same style separately in two
///   places leads to only one being fixed, making list and preview differ.
/// </remarks>
procedure DrawLineStylePreview(AD2D: TD2DCanvas; const ARect: TRect; APPI: Integer;
  AKind: TLineStyleKind; AWidth: Single; const ALabel: string; AColor: TColor);

implementation

{$REGION 'uses'}
uses
  System.Math,
  Winapi.Windows,
  Vcl.Themes;
{$ENDREGION}

const
  { 96DPI 논리 치수 — 그릴 때 현재 배율로 스케일한다. }
  CPREV_LEFT  = 8;    // 미리보기 선 왼쪽 여백
  CPREV_W     = 56;   // 미리보기 선 길이
  CLABEL_GAP  = 10;   // 미리보기와 라벨 사이

  CStyleNames: array[TLineStyleKind] of string =
    ('실선', '파선', '점선', '일점쇄선', '이점쇄선', '이중선', '성긴점선');

  { GDI 로 넘길 때의 근사값. lskDouble 은 대응이 없어 실선으로 떨어진다. }
  CStyleVals: array[TLineStyleKind] of TPenStyle =
    (psSolid, psDash, psDot, psDashDot, psDashDotDot, psSolid, psDot);

  CWidthNames: array[0..3] of string = ('1 pt', '1.5 pt', '2 pt', '3 pt');
  CWidthVals: array[0..3] of Single = (1.0, 1.5, 2.0, 3.0);

{ 두 콤보가 함께 쓰는 그리기 조각 }

/// <summary>
///   선택·호버 배경을 칠한다. 닫힌 칸(둘 다 False)에서는 아무 것도 하지 않는다 —
///   그 배경은 에디트가 이미 칠한 뒤다.
/// </summary>
procedure DrawItemBackground(AD2D: TD2DCanvas; const ARect: TRect;
  ASelected, AHover: Boolean);
begin
  if ASelected then
  begin
    AD2D.FillRect(ARect, Theme('accent'), 0.35);

    Exit;
  end;

  if AHover then
  begin
    AD2D.FillRect(ARect, Theme('accent'), 0.18);
  end;
end;

function LineStyleName(AKind: TLineStyleKind): string;
begin
  Result := CStyleNames[AKind];
end;

/// <summary>미리보기 선과 라벨을 그린다. 항목 세로 중앙에 맞춘다.</summary>
procedure DrawLineStylePreview(AD2D: TD2DCanvas; const ARect: TRect; APPI: Integer;
  AKind: TLineStyleKind; AWidth: Single; const ALabel: string; AColor: TColor);
begin
  var LLeft := ARect.Left + MulDiv(CPREV_LEFT, APPI, 96);
  var LRight := LLeft + MulDiv(CPREV_W, APPI, 96);
  var LY := (ARect.Top + ARect.Bottom) div 2;
  var LW := Max(1.0, AWidth * APPI / 96);

  { 대시 길이는 <b>선 굵기의 배수</b>다(TStrokeStyle 규약) — 굵은 선일수록 간격도
    함께 벌어져야 점선이 뭉치지 않는다. }
  var LStroke := SolidStroke;
  case AKind of
    lskDash:       LStroke := DashStroke([3.0, 2.0]);
    lskDot:        LStroke := DashStroke([1.0, 2.0]);
    lskDashDot:    LStroke := DashStroke([4.0, 2.0, 1.0, 2.0]);
    lskDashDotDot: LStroke := DashStroke([4.0, 2.0, 1.0, 2.0, 1.0, 2.0]);
    lskAltDot:     LStroke := DashStroke([1.0, 4.0]);
  end;

  { 주의: 이중선은 스트로크로 표현할 수 없다 — 두 줄을 나란히 긋는다. 간격은 굵기에
    비례시켜야 굵은 선에서 한 줄로 붙어 보이지 않는다. }
  if AKind = lskDouble then
  begin
    var LOffset := Max(1, Round(LW));
    AD2D.DrawLineEx(LLeft, LY - LOffset, LRight, LY - LOffset, AColor, SolidStroke, 1.0, LW);
    AD2D.DrawLineEx(LLeft, LY + LOffset, LRight, LY + LOffset, AColor, SolidStroke, 1.0, LW);
  end
  else
  begin
    AD2D.DrawLineEx(LLeft, LY, LRight, LY, AColor, LStroke, 1.0, LW);
  end;

  if ALabel = '' then
  begin
    Exit;
  end;

  var LTextX := LRight + MulDiv(CLABEL_GAP, APPI, 96);
  AD2D.DrawText(ALabel, LTextX, LY - AD2D.TextHeight(ALabel) div 2, AColor);
end;

{$REGION 'TLineStyleComboBox'}
constructor TLineStyleComboBox.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  { 주의: 항목은 <b>생성자에서</b> 채운다. VCL 콤보와 달리 Items 는 컨트롤이 가진 문자열
    목록이라 윈도우 핸들이 필요 없다 — 'has no parent window' 를 피하려고 CreateWnd 로
    미루던 옛 구현의 이유가 여기서는 성립하지 않는다. }
  for var LKind := Low(TLineStyleKind) to High(TLineStyleKind) do
    Items.Add(CStyleNames[LKind]);

  OwnerDraw := True;
  ItemIndex := 0;
end;

function TLineStyleComboBox.IsItemsStored: Boolean;
begin
  Result := False;
end;

function TLineStyleComboBox.IsItemIndexStored: Boolean;
begin
  Result := False;
end;

function TLineStyleComboBox.IsTextStored: Boolean;
begin
  Result := False;
end;

procedure TLineStyleComboBox.DrawComboItem(AD2D: TD2DCanvas; AIndex: Integer;
  const ARect: TRect; ASelected, AHover: Boolean; var AHandled: Boolean);
begin
  if (AIndex < 0) or (AIndex > Ord(High(TLineStyleKind))) then
  begin
    { 우리가 모르는 인덱스 — 앱 핸들러에 기회를 준다(기본 렌더로 떨어질 수도 있다). }
    inherited DrawComboItem(AD2D, AIndex, ARect, ASelected, AHover, AHandled);

    Exit;
  end;

  DrawItemBackground(AD2D, ARect, ASelected, AHover);
  DrawLineStylePreview(AD2D, ARect, CurrentPPI, TLineStyleKind(AIndex), 1.0,
    CStyleNames[TLineStyleKind(AIndex)], Theme('text'));

  AHandled := True;
end;

function TLineStyleComboBox.GetKind: TLineStyleKind;
begin
  if (ItemIndex < 0) or (ItemIndex > Ord(High(TLineStyleKind))) then
  begin
    Exit(lskSolid);
  end;

  Result := TLineStyleKind(ItemIndex);
end;

procedure TLineStyleComboBox.SetKind(AValue: TLineStyleKind);
begin
  ItemIndex := Ord(AValue);
end;

function TLineStyleComboBox.GetLineStyle: TPenStyle;
begin
  Result := CStyleVals[GetKind];
end;

procedure TLineStyleComboBox.SetLineStyle(AValue: TPenStyle);
begin
  { 주의: 앞에서부터 찾는다 — psSolid 는 lskSolid 와 lskDouble 둘 다에 대응하므로
    먼저 나오는 lskSolid 가 잡혀야 왕복이 안정된다. }
  for var LKind := Low(TLineStyleKind) to High(TLineStyleKind) do
  begin
    if CStyleVals[LKind] = AValue then
    begin
      SetKind(LKind);

      Exit;
    end;
  end;

  SetKind(lskSolid);   // 목록에 없는 모양 — 실선으로
end;

{$ENDREGION}

{$REGION 'TLineWidthComboBox'}
constructor TLineWidthComboBox.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  for var I := 0 to High(CWidthNames) do
    Items.Add(CWidthNames[I]);

  OwnerDraw := True;
  ItemIndex := 0;
end;

function TLineWidthComboBox.IsItemsStored: Boolean;
begin
  Result := False;
end;

function TLineWidthComboBox.IsItemIndexStored: Boolean;
begin
  Result := False;
end;

function TLineWidthComboBox.IsTextStored: Boolean;
begin
  Result := False;
end;

function TLineWidthComboBox.IsLineWidthStored: Boolean;
begin
  { 기본은 첫 항목(1 pt) — 생성자가 ItemIndex := 0 으로 고른다. }
  Result := (csAncestor in ComponentState) or (ItemIndex <> 0);
end;

procedure TLineWidthComboBox.DrawComboItem(AD2D: TD2DCanvas; AIndex: Integer;
  const ARect: TRect; ASelected, AHover: Boolean; var AHandled: Boolean);
begin
  if (AIndex < 0) or (AIndex > High(CWidthVals)) then
  begin
    inherited DrawComboItem(AD2D, AIndex, ARect, ASelected, AHover, AHandled);

    Exit;
  end;

  DrawItemBackground(AD2D, ARect, ASelected, AHover);
  DrawLineStylePreview(AD2D, ARect, CurrentPPI, lskSolid, CWidthVals[AIndex],
    CWidthNames[AIndex], Theme('text'));

  AHandled := True;
end;

function TLineWidthComboBox.GetLineWidth: Single;
begin
  if (ItemIndex < 0) or (ItemIndex > High(CWidthVals)) then
  begin
    Exit(CWidthVals[0]);
  end;

  Result := CWidthVals[ItemIndex];
end;

procedure TLineWidthComboBox.SetLineWidth(AValue: Single);
begin
  // 가장 가까운 굵기 항목 — 목록에 없는 값(1.2 등)도 자연스럽게 받아 준다
  var LBest := 0;
  var LBestDiff := Abs(CWidthVals[0] - AValue);
  for var I := 1 to High(CWidthVals) do
  begin
    var LDiff := Abs(CWidthVals[I] - AValue);
    if LDiff < LBestDiff then
    begin
      LBestDiff := LDiff;
      LBest := I;
    end;
  end;

  ItemIndex := LBest;
end;

{$ENDREGION}

end.
