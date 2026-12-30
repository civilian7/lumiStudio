/// <summary>
///   Combo for picking a fill pattern (brush style) by picture.
/// </summary>
/// <remarks>
///   If a field for choosing a fill says 'horizontal line pattern', the person choosing has to read the words and
///   picture the pattern in their head. This combo draws, in the item's place, a sample actually filled with that
///   pattern.
///   <para>It is based on the <c>OwnerDraw</c> + <c>DrawComboItem</c> hook of
///   <see cref="Vcl.ComboBox.TComboBox"/>. The same drawing code is used for the closed field and the drop-down
///   list, so it does not look different open and closed; it is built like the two combos of
///   <see cref="Vcl.LineCombos"/>.</para>
///   <para>Warning: the value is not held apart from <c>ItemIndex</c>. The value is always read from the current
///   index: holding two copies would move only one when the value is changed by code, putting them out of
///   step.</para>
/// </remarks>
unit Vcl.BrushComboBox;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Types,
  System.UITypes,
  Vcl.Color,
  Vcl.ComboBox,
  Vcl.Direct2D,
  Vcl.UITypes;
{$ENDREGION}

type
  /// <summary>
  ///   Fill pattern combo: none (transparent) / solid / horizontal / vertical / diagonal / back diagonal / grid /
  ///   diagonal grid.
  /// </summary>
  /// <remarks>
  ///   The list follows the eight values of VCL <see cref="Vcl.Graphics.TBrushStyle"/> as they are: values saved by
  ///   reports and charts are those ordinals, so shrinking the list or changing its order would open existing
  ///   documents with a different pattern.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TBrushComboBox = class(TComboBox)
  strict private
    function  GetBrushStyle: TBrushStyle;
    procedure SetBrushStyle(AValue: TBrushStyle);
  protected
    procedure DrawComboItem(AD2D: TD2DCanvas; AIndex: Integer; const ARect: TRect;
      ASelected, AHover: Boolean; var AHandled: Boolean); override;
    /// <summary>Always False: the list is a fixed list filled by the constructor (it is screen text, so it is not kept
/// in the <c>.dfm</c>).</summary>
    /// <returns>False.</returns>
    function  IsItemsStored: Boolean; override;
    /// <summary>Always False: the chosen value is stored as <c>BrushStyle</c>.</summary>
    /// <returns>False.</returns>
    function  IsItemIndexStored: Boolean; override;
    /// <summary>Always False: the text is the name of the chosen item.</summary>
    /// <returns>False.</returns>
    function  IsTextStored: Boolean; override;
  public
    constructor Create(AOwner: TComponent); override;
  published
    /// <summary>
    ///   The chosen fill pattern. A value not in the list falls back to solid (<c>bsSolid</c>).
    /// </summary>
    property BrushStyle: TBrushStyle read GetBrushStyle write SetBrushStyle default bsSolid;
    /// <summary>Draws items as pattern samples. The default is True.</summary>
    property OwnerDraw default True;
  end;

/// <summary>
///   Fills a fill pattern inside the given rectangle, drawing neither background nor border.
/// </summary>
/// <param name="AD2D">Canvas to draw on.</param>
/// <param name="ARect">Area to fill.</param>
/// <param name="APPI">Current DPI. The pattern spacing is scaled up by this value.</param>
/// <param name="AStyle">Fill pattern. With <c>bsClear</c> nothing is drawn.</param>
/// <param name="AInk">Pattern color.</param>
/// <remarks>
///   Warning: the chosen pattern must be drawable outside the combo too. If this code existed only inside the combo
///   item renderer, a caller applying the chosen pattern to shapes, charts or previews would have to write the
///   diagonal spacing rule again; then only one side gets fixed and the list and the actual picture differ (the
///   same reason as <see cref="Vcl.LineCombos.DrawLineStylePreview"/>).
///   <para>Antialiasing is not used. A pattern is a picture of densely placed 1px lines, so drawing it smoothly
///   would blur it into gray lumps and the patterns could not be told apart.</para>
/// </remarks>
procedure FillBrushPattern(AD2D: TD2DCanvas; const ARect: TRect; APPI: Integer;
  AStyle: TBrushStyle; AInk: TColor);

implementation

{$REGION 'uses'}
uses
  Winapi.Windows,   { MulDiv — 96DPI 논리값 스케일 }
  Vcl.Themes;
{$ENDREGION}

const
  { 96DPI 논리 치수 — 그릴 때 현재 배율로 스케일한다. }
  CSWATCH_LEFT = 8;    // 견본 왼쪽 여백
  CSWATCH_W    = 34;   // 견본 너비
  CSWATCH_PAD  = 3;    // 견본 위아래 여백
  CLABEL_GAP   = 10;   // 견본과 라벨 사이

  { 주의: VCL TBrushStyle 서수 순서 그대로다. 저장된 값이 이 서수라 순서를 바꾸면 안 된다. }
  CBrushNames: array [0 .. 7] of string = (
    '단색', '없음', '가로줄', '세로줄',
    '대각선', '역대각선', '격자', '사선격자');

  CBrushVals: array [0 .. 7] of TBrushStyle = (
    bsSolid, bsClear, bsHorizontal, bsVertical,
    bsFDiagonal, bsBDiagonal, bsCross, bsDiagCross);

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

/// <summary>
///   무늬 견본을 그린다 — 흰 바탕 + 테두리 안에 해당 무늬의 선을 긋는다.
/// </summary>
/// <remarks>
///   주의: <b>안티에일리어싱을 쓰지 않는다.</b> 무늬는 1px 선이 촘촘히 놓인 그림이라
///   부드럽게 그리면 회색 덩어리로 뭉개져 무늬끼리 구분이 안 된다(인쇄 판독성과 같은 이유).
/// </remarks>
procedure FillBrushPattern(AD2D: TD2DCanvas; const ARect: TRect; APPI: Integer;
  AStyle: TBrushStyle; AInk: TColor);
begin
  if AStyle = bsClear then
  begin
    Exit;
  end;

  var LStep := MulDiv(4, APPI, 96);
  if LStep < 3 then
  begin
    LStep := 3;
  end;

  case AStyle of
    bsSolid:
      AD2D.FillRect(ARect, AInk);

    bsHorizontal, bsCross:
      begin
        var LY := ARect.Top + LStep;
        while LY < ARect.Bottom do
        begin
          AD2D.DrawHLine(ARect.Left, ARect.Right, LY, AInk);
          Inc(LY, LStep);
        end;
      end;
  end;

  if AStyle in [bsVertical, bsCross] then
  begin
    var LX := ARect.Left + LStep;
    while LX < ARect.Right do
    begin
      AD2D.DrawVLine(LX, ARect.Top, ARect.Bottom, AInk);
      Inc(LX, LStep);
    end;
  end;

  if AStyle in [bsFDiagonal, bsBDiagonal, bsDiagCross] then
  begin
    { 주의: 빗금은 사각형 밖에서 시작해 밖에서 끝난다 — 자르지 않으면 견본 옆 여백과 이름 글자 위로 번졌다. }
    AD2D.PushClip(ARect);
    try
      var LSpan := ARect.Width + ARect.Height;
      var LOfs := 0;
      while LOfs < LSpan do
      begin
        { 주의: 방향은 GDI 와 같아야 한다 — bsFDiagonal(HS_FDIAGONAL)은 「\」, bsBDiagonal 은 「/」. 거꾸로 그리면 고른
          견본과 보고서·차트에 찍히는 무늬가 반대로 기운다. }
        if AStyle in [bsFDiagonal, bsDiagCross] then
        begin
          AD2D.DrawLine(ARect.Left + LOfs - ARect.Height, ARect.Top, ARect.Left + LOfs,
            ARect.Bottom, AInk, 1);
        end;

        if AStyle in [bsBDiagonal, bsDiagCross] then
        begin
          AD2D.DrawLine(ARect.Left + LOfs, ARect.Top, ARect.Left + LOfs - ARect.Height,
            ARect.Bottom, AInk, 1);
        end;

        Inc(LOfs, LStep);
      end;
    finally
      AD2D.PopClip;
    end;
  end;
end;

procedure DrawBrushSwatch(AD2D: TD2DCanvas; const ARect: TRect; APPI: Integer;
  AStyle: TBrushStyle; ABorder, AInk: TColor);
begin
  var LPad := MulDiv(CSWATCH_PAD, APPI, 96);
  var LRect := Rect(
    ARect.Left + MulDiv(CSWATCH_LEFT, APPI, 96),
    ARect.Top + LPad,
    ARect.Left + MulDiv(CSWATCH_LEFT + CSWATCH_W, APPI, 96),
    ARect.Bottom - LPad);

  { 견본 바탕은 언제나 흰색이다 — 어두운 테마에서도 무늬를 알아볼 수 있어야 한다.
    (칠 무늬는 대개 흰 종이 위에 인쇄된다.) }
  AD2D.FillRect(LRect, clWhite);

  FillBrushPattern(AD2D, LRect, APPI, AStyle, AInk);

  AD2D.DrawRect(LRect, ABorder, 1);
end;

{$REGION 'TBrushComboBox'}
constructor TBrushComboBox.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  OwnerDraw := True;
  Style := cbsDropDownList;

  for var I := Low(CBrushNames) to High(CBrushNames) do
  begin
    AddItem(CBrushNames[I], CBrushNames[I], -1);
  end;

  ItemIndex := 0;   // bsSolid
end;

function TBrushComboBox.IsItemsStored: Boolean;
begin
  Result := False;
end;

function TBrushComboBox.IsItemIndexStored: Boolean;
begin
  Result := False;
end;

function TBrushComboBox.IsTextStored: Boolean;
begin
  Result := False;
end;

procedure TBrushComboBox.DrawComboItem(AD2D: TD2DCanvas; AIndex: Integer;
  const ARect: TRect; ASelected, AHover: Boolean; var AHandled: Boolean);
begin
  AHandled := True;

  if (AIndex < Low(CBrushVals)) or (AIndex > High(CBrushVals)) then
  begin
    Exit;
  end;

  DrawItemBackground(AD2D, ARect, ASelected, AHover);

  var LInk := Theme('text');
  DrawBrushSwatch(AD2D, ARect, CurrentPPI, CBrushVals[AIndex], Theme('border'), LInk);

  var LTextX := ARect.Left + MulDiv(CSWATCH_LEFT + CSWATCH_W + CLABEL_GAP, CurrentPPI, 96);
  AD2D.DrawTextRect(Rect(LTextX, ARect.Top, ARect.Right, ARect.Bottom),
    CBrushNames[AIndex], taLeftJustify, LInk);
end;

function TBrushComboBox.GetBrushStyle: TBrushStyle;
begin
  { 주의: 값은 언제나 인덱스에서 읽는다 — 별도 필드를 두면 둘이 어긋난다. }
  if (ItemIndex < Low(CBrushVals)) or (ItemIndex > High(CBrushVals)) then
  begin
    Exit(bsSolid);
  end;

  Result := CBrushVals[ItemIndex];
end;

procedure TBrushComboBox.SetBrushStyle(AValue: TBrushStyle);
begin
  for var I := Low(CBrushVals) to High(CBrushVals) do
  begin
    if CBrushVals[I] = AValue then
    begin
      ItemIndex := I;

      Exit;
    end;
  end;

  ItemIndex := 0;   // 목록에 없는 값 — 단색으로 떨어진다
end;
{$ENDREGION}

end.
