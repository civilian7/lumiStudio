/// <summary>
///   칠 무늬(브러시 스타일)를 <b>그림으로</b> 고르는 콤보.
/// </summary>
/// <remarks>
///   칠을 고르는 칸에 '가로줄 무늬'라고 써 두면 고르는 사람이 글자를 읽고 머릿속에서
///   무늬를 그려야 한다. 이 콤보는 항목 자리에 <b>그 무늬를 실제로 칠한 견본</b>을 그린다.
///   <para>바탕은 <see cref="Vcl.ComboBox.TComboBox"/> 의 <c>OwnerDraw</c> +
///   <c>DrawComboItem</c> 훅이다. 닫힌 칸과 드롭다운 목록에 같은 그리기 코드가 쓰이므로,
///   펼쳤을 때와 닫았을 때가 달라 보이지 않는다 — <see cref="Vcl.LineCombos"/> 의 두 콤보와
///   같은 짜임이다.</para>
///   <para>주의: 값과 <c>ItemIndex</c> 를 <b>따로 들지 않는다</b>. 값은 언제나 현재 인덱스에서
///   읽는다 — 두 벌을 들면 코드로 값을 바꿀 때 한쪽만 움직여 어긋난다.</para>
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
  ///   칠 무늬 콤보 — 없음(투명) / 단색 / 가로 / 세로 / 대각 / 역대각 / 격자 / 사선격자.
  /// </summary>
  /// <remarks>
  ///   목록은 VCL <see cref="Vcl.Graphics.TBrushStyle"/> 의 여덟 값을 그대로 따른다 —
  ///   리포트·차트가 저장해 둔 값이 그 서수라, 목록을 줄이거나 순서를 바꾸면 기존 문서가
  ///   다른 무늬로 열린다.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TBrushComboBox = class(TComboBox)
  strict private
    function  GetBrushStyle: TBrushStyle;
    procedure SetBrushStyle(AValue: TBrushStyle);
  protected
    procedure DrawComboItem(AD2D: TD2DCanvas; AIndex: Integer; const ARect: TRect;
      ASelected, AHover: Boolean; var AHandled: Boolean); override;
    /// <summary>언제나 False — 목록은 생성자가 채우는 고정 목록이다(화면 문구라 <c>.dfm</c> 에 두지 않는다).</summary>
    /// <returns>False.</returns>
    function  IsItemsStored: Boolean; override;
    /// <summary>언제나 False — 고른 값은 <c>BrushStyle</c> 로 저장된다.</summary>
    /// <returns>False.</returns>
    function  IsItemIndexStored: Boolean; override;
    /// <summary>언제나 False — 글자는 고른 항목의 이름이다.</summary>
    /// <returns>False.</returns>
    function  IsTextStored: Boolean; override;
  public
    constructor Create(AOwner: TComponent); override;
  published
    /// <summary>
    ///   고른 칠 무늬. 목록에 없는 값을 넣으면 단색(<c>bsSolid</c>)으로 떨어집니다.
    /// </summary>
    property BrushStyle: TBrushStyle read GetBrushStyle write SetBrushStyle default bsSolid;
    /// <summary>항목을 무늬 견본으로 그린다. 기본 True.</summary>
    property OwnerDraw default True;
  end;

/// <summary>
///   칠 무늬를 <b>주어진 사각형 안에</b> 채운다 — 바탕도 테두리도 그리지 않는다.
/// </summary>
/// <param name="AD2D">그릴 캔버스.</param>
/// <param name="ARect">채울 영역.</param>
/// <param name="APPI">현재 DPI. 무늬 간격을 이 값으로 올린다.</param>
/// <param name="AStyle">칠 무늬. <c>bsClear</c> 면 아무것도 그리지 않는다.</param>
/// <param name="AInk">무늬 색.</param>
/// <remarks>
///   주의: <b>고른 무늬를 콤보 밖에서도 그릴 수 있어야 한다.</b> 이 코드가 콤보 항목
///   렌더러 안에만 있으면, 고른 무늬를 도형·차트·미리보기에 반영하려는 호출부가 대각선
///   간격 규칙을 <b>다시 적어야</b> 한다 — 그러면 한쪽만 고쳐져
///   목록과 실제 그림이 달라진다(<see cref="Vcl.LineCombos.DrawLineStylePreview"/> 와 같은 이유).
///   <para>안티에일리어싱을 쓰지 않는다. 무늬는 1px 선이 촘촘히 놓인 그림이라 부드럽게
///   그리면 회색 덩어리로 뭉개져 무늬끼리 구분이 안 된다.</para>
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
