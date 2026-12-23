/// <summary>
///   선모양·선굵기를 <b>그림으로</b> 고르는 콤보 두 종.
/// </summary>
/// <remarks>
///   선을 고르는 칸에 '파선'이라고 써 두면 고르는 사람이 글자를 읽고 머릿속에서 선을 그려야
///   한다. 이 둘은 항목 자리에 <b>그 선을 실제로 그린다</b>.
///   <para>바탕은 <see cref="Vcl.ComboBox.TComboBox"/> 의 <c>OwnerDraw</c> + <c>DrawComboItem</c>
///   훅이다. 닫힌 칸과 드롭다운 목록에 같은 그리기 코드가 쓰이므로, 펼쳤을 때와 닫았을 때가
///   달라 보이지 않는다.</para>
///   <para>주의: 값과 <c>ItemIndex</c> 를 <b>따로 들지 않는다</b>. 값은 언제나 현재 인덱스에서
///   읽는다 — 필드와 인덱스를 둘 다 들고 <c>Click</c> 마다 손으로 맞추면, 코드로 값을 바꿀 때
///   둘이 어긋난다.</para>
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
  /// <summary>선모양.</summary>
  /// <remarks>
  ///   주의: <c>TPenStyle</c> 로는 모자란다 — GDI 펜에는 <b>이중선</b>이 없고, 도면·리포트
  ///   테두리에서는 그것이 흔히 쓰인다. 그래서 자체 열거형을 둔다.
  ///   주의: <b>순서를 바꾸거나 중간에 끼워 넣지 말 것</b> — 서수가 <c>.dfm</c> 과 문서에
  ///   저장된다. 새 값은 <b>끝에만</b> 덧붙인다.
  /// </remarks>
  TLineStyleKind = (
    /// <summary>실선.</summary>
    lskSolid,
    /// <summary>파선.</summary>
    lskDash,
    /// <summary>점선.</summary>
    lskDot,
    /// <summary>일점쇄선.</summary>
    lskDashDot,
    /// <summary>이점쇄선.</summary>
    lskDashDotDot,
    /// <summary>이중 실선. GDI 펜에는 없어 두 줄로 그린다.</summary>
    lskDouble,
    /// <summary>성긴 점선.</summary>
    lskAltDot
  );

  /// <summary>
  ///   선모양 콤보 — 실선 / 파선 / 점선 / 일점쇄선 / 이점쇄선 / 이중선 / 성긴점선.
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
    /// <summary>언제나 False — 목록은 생성자가 채우는 고정 목록이다(화면 문구라 <c>.dfm</c> 에 두지 않는다).</summary>
    /// <returns>False.</returns>
    function  IsItemsStored: Boolean; override;
    /// <summary>언제나 False — 고른 값은 <c>Kind</c> 로 저장된다.</summary>
    /// <returns>False.</returns>
    function  IsItemIndexStored: Boolean; override;
    /// <summary>언제나 False — 글자는 고른 항목의 이름이다.</summary>
    /// <returns>False.</returns>
    function  IsTextStored: Boolean; override;
  public
    constructor Create(AOwner: TComponent); override;
  published
    /// <summary>고른 선모양.</summary>
    property Kind: TLineStyleKind read GetKind write SetKind default lskSolid;
    /// <summary>
    ///   고른 선모양을 GDI <c>TPenStyle</c> 로. 목록에 없는 값을 넣으면 실선으로 떨어집니다.
    /// </summary>
    /// <remarks>
    ///   주의: <c>TPenStyle</c> 로 표현할 수 없는 모양(<c>lskDouble</c>)은 <c>psSolid</c> 로
    ///   읽힌다 — <b>값이 손실된다</b>. GDI 로 넘길 때만 쓰고, 저장·비교는
    ///   <see cref="Kind"/> 로 하십시오.
    /// </remarks>
    property LineStyle: TPenStyle read GetLineStyle write SetLineStyle stored False default psSolid;
    /// <summary>항목을 선 견본으로 그린다. 기본 True.</summary>
    property OwnerDraw default True;
  end;

  /// <summary>
  ///   선굵기 콤보 — 1 / 1.5 / 2 / 3 pt.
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
    /// <summary>언제나 False — 목록은 생성자가 채우는 고정 목록이다(화면 문구라 <c>.dfm</c> 에 두지 않는다).</summary>
    /// <returns>False.</returns>
    function  IsItemsStored: Boolean; override;
    /// <summary>언제나 False — 고른 값은 <c>LineWidth</c> 로 저장된다.</summary>
    /// <returns>False.</returns>
    function  IsItemIndexStored: Boolean; override;
    /// <summary>언제나 False — 글자는 고른 항목의 이름이다.</summary>
    /// <returns>False.</returns>
    function  IsTextStored: Boolean; override;
  public
    constructor Create(AOwner: TComponent); override;
  published
    /// <summary>
    ///   고른 선굵기(pt). 목록에 없는 값을 넣으면 <b>가장 가까운</b> 항목이 선택됩니다.
    /// </summary>
    property LineWidth: Single read GetLineWidth write SetLineWidth stored IsLineWidthStored;
    /// <summary>항목을 선 견본으로 그린다. 기본 True.</summary>
    property OwnerDraw default True;
  end;

/// <summary>선모양의 표시 이름.</summary>
function LineStyleName(AKind: TLineStyleKind): string;

/// <summary>
///   선모양 미리보기를 그린다 — 콤보 항목과 <b>똑같은 모습</b>이 필요한 곳에서 쓴다.
/// </summary>
/// <param name="AD2D">그릴 캔버스.</param>
/// <param name="ARect">항목 영역. 선은 세로 가운데에 온다.</param>
/// <param name="APPI">현재 DPI. 96 기준 논리 치수를 이 값으로 올린다.</param>
/// <param name="AKind">선모양.</param>
/// <param name="AWidth">선 굵기(pt).</param>
/// <param name="ALabel">선 오른쪽에 적을 이름. 빈 문자열이면 선만.</param>
/// <param name="AColor">선·글자 색.</param>
/// <remarks>
///   주의: <b>대시 규칙을 호출부가 다시 적지 않게</b> 내보낸다. 같은 모양을 두 곳에서
///   따로 그리면 한쪽만 고쳐져 목록과 미리보기가 달라진다.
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
