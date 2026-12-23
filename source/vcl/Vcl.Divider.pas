/// <summary>
///   구분선 컨트롤. 가로/세로 테마 구분선과 선택적 캡션을 표시합니다.
/// </summary>
unit Vcl.Divider;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.SysUtils,
  System.Classes,
  System.Types,
  Winapi.Messages,  { TMessage · CM_TEXTCHANGED — 캡션 갱신 훅 }
  Vcl.WinControls,
  Vcl.Color,
  Vcl.PropertyTypes,     { TProperty — Line 그룹 프로퍼티 }
  Vcl.Controls,
  Vcl.Themes,
  Vcl.UIAProvider;
{$ENDREGION}

type
  /// <summary>
  ///   구분선 방향
  /// </summary>
  TDividerOrientation = (
    doHorizontal,
    doVertical
  );

  /// <summary>
  ///   캡션 정렬 (가로 구분선 전용)
  /// </summary>
  TDividerCaptionAlign = (
    dcaLeft,
    dcaCenter,
    dcaRight
  );

  /// <summary>구분선 선 모양.</summary>
  TDividerLineStyle = (
    dlsSolid,
    dlsDash,
    dlsDot
  );

  /// <summary>
  ///   구분선의 선 속성(색·굵기·모양·불투명도)을 묶는 그룹 프로퍼티.
  /// </summary>
  /// <remarks>
  ///   <para>주의: <c>Alpha</c>·<c>Width</c> 는 <c>Single</c> 이라 <b><c>default</c> 를 쓸 수 없다</b>
  ///   — Delphi 의 <c>default</c> 지시어는 서수형에만 붙는다. 실수 프로퍼티에 아무것도 달지
  ///   않으면 RTL 은 <b>0 을 기본값으로 간주</b>하므로, 기본값이 0 이 아닌 <c>0.6</c>·<c>1.0</c>
  ///   은 <b>손대지 않은 폼에서도 매번 <c>.dfm</c> 에 기록된다</b>. 그래서 <c>stored</c> 판정
  ///   함수를 둔다.</para>
  /// </remarks>
  TDividerLine = class(TProperty)
  strict private
    FAlpha: Single;
    FColor: TColor;
    FStyle: TDividerLineStyle;
    FWidth: Single;
    function  IsAlphaStored: Boolean;
    function  IsWidthStored: Boolean;
    procedure SetAlpha(const AValue: Single);
    procedure SetColor(const AValue: TColor);
    procedure SetStyle(const AValue: TDividerLineStyle);
    procedure SetWidth(const AValue: Single);
  public
    constructor Create(AOwner: TPersistent = nil); reintroduce;
    procedure Assign(ASource: TPersistent); override;
  published
    /// <summary>선 불투명도(0.0~1.0, 기본 0.6). 범위를 벗어나면 클램프한다.</summary>
    property Alpha: Single read FAlpha write SetAlpha stored IsAlphaStored;
    /// <summary>선 색. <c>clNone</c>(기본)이면 스타일시트/테마 <c>border</c> 를 쓴다.</summary>
    property Color: TColor read FColor write SetColor default clNone;
    /// <summary>선 모양(실선/파선/점선, 기본 실선).</summary>
    property Style: TDividerLineStyle read FStyle write SetStyle default dlsSolid;
    /// <summary>선 굵기(px, 기본 1.0). 최소 0.5.</summary>
    property Width: Single read FWidth write SetWidth stored IsWidthStored;
  end;

  /// <summary>
  ///   테마 적용 구분선. 가로/세로 선을 그리며, 가로일 때 캡션을 끼워 넣을 수 있습니다.
  ///   선의 색·굵기·모양·불투명도는 <see cref="TDivider.Line"/> 그룹으로 제어합니다.
  ///
  ///   HWND 가 없는 그래픽 컨트롤이라 OS 가 스스로 발견하지 못한다 — UIA 에는 부모 SC 컨트롤의
  ///   <b>프래그먼트</b>로 노출된다(<c>TUIAProvider.AppendGraphicChildren</c>).
  ///   따라서 <b>부모가 SC 컨트롤일 때만</b> 접근성 트리에 나타난다.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TDivider = class(TGraphicControl, IAccessibleControl)
  private
    { 주의: <c>Caption</c> 의 캐시 — 주인은 <c>TControl.Caption</c>, 갱신은 <see cref="CMTextChanged"/> 뿐. }
    FCaption: string;
    FLine: TDividerLine;
    FCaptionAlign: TDividerCaptionAlign;
    FOrientation: TDividerOrientation;

    procedure CMTextChanged(var AMsg: TMessage); message CM_TEXTCHANGED;
    procedure LineChanged(ASender: TObject);
    procedure Repaint2;   // 값 변경 공통 리페인트
    procedure SetLine(const AValue: TDividerLine);
    procedure SetCaptionAlign(AValue: TDividerCaptionAlign);
    procedure SetOrientation(AValue: TDividerOrientation);
  protected
    /// <summary>
    ///   현재 DPI(이 컨트롤의 CurrentPPI)를 반환합니다.
    /// </summary>
    function  GetDividerPPI: Integer;
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    /// <summary>
    ///   선 색을 결정한다 — <c>LineColor</c> 가 지정돼 있으면 그것이 최우선이고 항상 그린다.
    ///   미지정이면 호출측이 스타일시트/테마로 해석해 넘긴 값(<c>ACascaded</c>)을 쓰되,
    ///   <c>ACascadedDraw</c> 가 False(스타일시트가 <c>border-color: transparent</c> 로
    ///   테두리 없음을 지정)면 선을 그리지 말아야 한다는 뜻으로 <c>ADraw</c> 를 False 로 낸다.
    /// </summary>
    /// <param name="ACascaded">스타일시트/테마 캐스케이드로 이미 해석된 색.</param>
    /// <param name="ACascadedDraw"><c>ResolveStyleColor</c> 가 돌려준, 캐스케이드 색이 실제로
    ///   그릴 수 있는 색인지 여부.</param>
    /// <param name="ADraw">선을 그려야 하면 True, transparent 로 생략해야 하면 False.</param>
    function  ResolvedLineColor(ACascaded: TColor; ACascadedDraw: Boolean; out ADraw: Boolean): TColor;
    /// <summary>선 모양에 맞춰 수평선을 그린다(실선/파선/점선 공통 진입점).</summary>
    procedure PaintHLine(AX1, AX2, AY: Integer; AColor: TColor);
    procedure DoPaint; override;

    // IAccessibleControl — 구분선은 조작 대상이 아니라 <b>영역 경계</b>다. 캡션이 있으면 그것이
    // 곧 섹션 제목이라 스크린 리더가 읽어야 한다. 패턴은 없다(그래픽 자식은 Id 위임 경로가
    // 없어 패턴을 광고하면 죽은 패턴이 된다 — Vcl.UIAProvider.AppendGraphicChildren 주석 참조).
    /// <summary>UIA 역할 — 캡션이 있으면 텍스트, 없으면 장식용 그룹.</summary>
    function  UIARole: TUIARole;
    /// <summary>UIA Name — 캡션(없으면 Hint → 컴포넌트 Name).</summary>
    function  UIAName: string;
    /// <summary>UIA Value — 캡션과 동일(읽기 전용).</summary>
    function  UIAValue: string;
    function  UIAPatterns: TUIAPatterns;
    function  UIAEnabled: Boolean;
    procedure UIAInvoke;
    function  UIAToggleState: TUIAToggle;
    procedure UIAToggle;
    function  UIAReadOnly: Boolean;
    procedure UIASetValue(const AValue: string);
    function  UIAElements: TUIAElements;
    procedure UIAElementInvoke(const AId: Integer);
    procedure UIAElementSelect(const AId: Integer);
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean);
    function  UIASelected: Boolean;
    procedure UIASelectSelf;
    procedure UIAElementToggle(const AId: Integer);
    function  UIARange: TUIARange;
    procedure UIARangeSetValue(const AValue: Double);
    function  UIAExpanded: Boolean;
    procedure UIAExpandSelf(const AExpand: Boolean);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    /// <summary><c>AddControl&lt;T&gt;</c> 가 넘긴 글자를 <b>자체 캡션</b>에 넣습니다.</summary>
    /// <param name="AValue">표시할 글자(구분선 가운데에 들어가는 섹션 제목).</param>
    /// <returns>항상 True.</returns>
    /// <remarks>
    ///   주의: 조상 <c>TGraphicControl</c> 은 글자를 받지 않는다고 답한다 — 재정의하지 않으면
    ///   <c>AddControl</c> 이 「글자를 받지 않는다」며 <c>EControlError</c> 를 낸다.
    /// </remarks>
    function  SetDisplayText(const AValue: string): Boolean; override;
  published
    /// <summary>
    ///   가로 구분선 중앙에 표시할 캡션. 비우면 선만 그립니다.
    /// </summary>
    property Caption;
    /// <summary>
    ///   캡션 정렬 (가로 전용)
    /// </summary>
    property CaptionAlign: TDividerCaptionAlign read FCaptionAlign write SetCaptionAlign default dcaCenter;
    /// <summary>
    ///   선의 색·굵기·모양·불투명도 그룹.
    /// </summary>
    property Line: TDividerLine read FLine write SetLine;
    /// <summary>
    ///   구분선 방향
    /// </summary>
    property Orientation: TDividerOrientation read FOrientation write SetOrientation default doHorizontal;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,    { SameValue — Single 비교 }
  Winapi.Windows,
  Vcl.WinForms,
  Vcl.Direct2D,
  Vcl.Style;
{$ENDREGION}

{ 96DPI 기준 논리 상수 }
const
  CPad = 8;
  CGap = 8;
  CDefaultHeight = 21;

{$REGION 'TDividerLine'}

constructor TDividerLine.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner);

  { 기존 렌더와 동일한 기본값(회귀 0) — 색은 테마 border, 알파 0.6, 1px 실선. }
  FAlpha := 0.6;
  FColor := clNone;
  FStyle := dlsSolid;
  FWidth := 1.0;
end;

procedure TDividerLine.Assign(ASource: TPersistent);
begin
  if ASource is TDividerLine then
  begin
    var LSrc := TDividerLine(ASource);
    FAlpha := LSrc.FAlpha;
    FColor := LSrc.FColor;
    FStyle := LSrc.FStyle;
    FWidth := LSrc.FWidth;
    Change(pcRepaint);

    Exit;
  end;

  inherited;
end;

function TDividerLine.IsAlphaStored: Boolean;
begin
  Result := Abs(FAlpha - 0.6) > 1E-6;
end;

function TDividerLine.IsWidthStored: Boolean;
begin
  Result := not SameValue(FWidth, 1.0);
end;

procedure TDividerLine.SetAlpha(const AValue: Single);
begin
  var LNew := AValue;
  if LNew < 0 then
  begin
    LNew := 0;
  end
  else
  if LNew > 1 then
  begin
    LNew := 1;
  end;

  if not SameValue(FAlpha, LNew) then
  begin
    FAlpha := LNew;
    Change(pcRepaint);
  end;
end;

procedure TDividerLine.SetColor(const AValue: TColor);
begin
  if FColor <> AValue then
  begin
    FColor := AValue;
    Change(pcRepaint);
  end;
end;

procedure TDividerLine.SetStyle(const AValue: TDividerLineStyle);
begin
  if FStyle <> AValue then
  begin
    FStyle := AValue;
    Change(pcRepaint);
  end;
end;

procedure TDividerLine.SetWidth(const AValue: Single);
begin
  var LNew := AValue;
  if LNew < 0.5 then
  begin
    LNew := 0.5;
  end;

  if not SameValue(FWidth, LNew) then
  begin
    FWidth := LNew;
    Change(pcRepaint);
  end;
end;

{$ENDREGION}

{$REGION 'TDivider'}

constructor TDivider.Create(AOwner: TComponent);
begin
  inherited;

  FCaptionAlign := dcaCenter;
  FOrientation := doHorizontal;
  FLine := TDividerLine.Create(Self);
  FLine.OnChanged := LineChanged;
  Width := 200;
  { 주의: 기본 크기는 <b>96DPI 논리값 그대로</b> 둔다 — 배율은 VCL 이 입힌다.
    "ChangeScale 이 DPI 전환 시 재조정한다"고 가정하면 안 된다:
    <c>TControl.ChangeScale</c> 은 재조정이 아니라 <c>Height</c> 를 <b>또</b>
    <c>MulDiv(M, D)</c> 한다(런타임 생성 컨트롤은 <c>DefaultScalingFlags</c> 라 sfHeight 가
    항상 켜져 있다 — Vcl.WinControls.pas). 생성자에서 미리 올리면 150%에서 2.25배가 된다.
    주의: <c>Height</c> 만 미리 올리면 <b>한 축만</b> 어긋난다 — 둘 다 논리값으로 둔다. }
  Height := CDefaultHeight;
end;

destructor TDivider.Destroy;
begin
  FreeAndNil(FLine);

  inherited;
end;

function TDivider.GetDividerPPI: Integer;
begin
  { 주의: 자기 CurrentPPI 를 쓴다 — Screen.PixelsPerInch 는 주 모니터 배율이라 다른 배율의
    모니터에서 틀리고, 부모가 붙기 전에는 VCL 이 ChangeScale 로 따로 맞춰 준다. }
  Result := CurrentPPI;
end;

procedure TDivider.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  { Height 는 TControl.ChangeScale 가 M/D 비율로 자동 재계산한다.
    추가로 자체 처리가 필요한 물리 필드가 없으므로 바로 inherited. }
  inherited;
end;

procedure TDivider.Repaint2;
begin
  Invalidate;
end;

procedure TDivider.LineChanged(ASender: TObject);
begin
  { 선 속성은 전부 색·표시 계열이라 재도색으로 충분하다(pcRelayout 없음). }
  Repaint2;
end;

procedure TDivider.SetLine(const AValue: TDividerLine);
begin
  FLine.Assign(AValue);
end;

function TDivider.ResolvedLineColor(ACascaded: TColor; ACascadedDraw: Boolean; out ADraw: Boolean): TColor;
begin
  { LineColor 가 지정돼 있으면 그것이 최우선 — 스타일시트/테마보다 앞서고 항상 그린다. }
  if FLine.Color <> clNone then
  begin
    ADraw := True;
    Exit(FLine.Color);
  end;

  ADraw := ACascadedDraw;
  Result := ACascaded;
end;

procedure TDivider.PaintHLine(AX1, AX2, AY: Integer; AColor: TColor);
begin
  { 파선·점선은 D2D 의 DrawDashedHLine 으로 그린다 — 대시/간격 길이만 다르다.
    주의: 세로 방향은 D2D 에 대응 함수가 없어 실선으로 폴백한다(호출측이 doVertical 에서만
      DrawVLine 을 직접 부르므로 여기 오지 않는다). }
  case FLine.Style of
    dlsDash:
      begin
        D2D.DrawDashedHLine(AX1, AX2, AY, AColor, MulDiv(6, CurrentPPI, 96), MulDiv(4, CurrentPPI, 96),
          FLine.Alpha, FLine.Width);
      end;

    dlsDot:
      begin
        D2D.DrawDashedHLine(AX1, AX2, AY, AColor, MulDiv(2, CurrentPPI, 96), MulDiv(3, CurrentPPI, 96),
          FLine.Alpha, FLine.Width);
      end;
  else
    D2D.DrawHLine(AX1, AX2, AY, AColor, FLine.Alpha, FLine.Width);
  end;
end;

procedure TDivider.DoPaint;
begin
  if not BeginD2DPaint then
  begin
    Exit;
  end;

  { 상태 산정 — 비활성 > 일반 }
  var LState := ssNormal;
  if not Enabled then
  begin
    LState := ssDisabled;
  end;

  var LStyle := ResolvedStyle(LState);

  { 배경 — 스타일 Bg 가 없으면 놓인 곳의 색: 테마의 bg 는 대화상자(panel.bg) 위에서 흰 띠로 보였다 }
  var LBgCol: TColor;
  if ResolveStyleColor(LStyle.Bg, ParentBgColor, LBgCol) then
  begin
    D2D.Clear(LBgCol);
  end;

  { 선 색 — LineColor(프로퍼티) > 스타일시트 BorderColor > 테마 border 순(B 축).
    스타일시트가 transparent(테두리 없음)를 지정하면 LineColor 미지정 시 선을 그리지 않는다
    — ResolveStyleColor 의 불리언 반환을 반드시 봐야 한다(TGroupBox/TColorPalette 와 동일). }
  var LCascaded: TColor;
  var LCascadedDraw := ResolveStyleColor(LStyle.BorderColor, Theme('border'), LCascaded);
  var LLineDraw: Boolean;
  var LLineColor := ResolvedLineColor(LCascaded, LCascadedDraw, LLineDraw);

  { 논리 상수 — at-use DPI 스케일 }
  var LPPI  := GetDividerPPI;
  var LPad  := MulDiv(CPad, LPPI, 96);
  var LGap  := MulDiv(CGap, LPPI, 96);

  if FOrientation = doVertical then
  begin
    if LLineDraw then
    begin
      D2D.DrawVLine(Width div 2, 0, Height, LLineColor, FLine.Alpha, FLine.Width);
    end;

    D2D.EndDraw;
    Exit;
  end;

  var LY := Height div 2;

  if FCaption = '' then
  begin
    if LLineDraw then
    begin
      PaintHLine(0, Width, LY, LLineColor);
    end;

    D2D.EndDraw;
    Exit;
  end;

  { 캡션이 있으면 선을 캡션 좌우로 분리해서 그린다. }
  D2D.SetFont(Font.Name, Font.Size);
  StyleApplyFont(LStyle);
  var LTextW := D2D.TextWidth(FCaption);

  var LTextX: Integer;
  case FCaptionAlign of
    dcaLeft:
      LTextX := LPad;
    dcaRight:
      LTextX := Width - LPad - LTextW;
  else
    LTextX := (Width - LTextW) div 2;
  end;

  if LTextX < LPad then
    LTextX := LPad;

  { 왼쪽 선분 }
  if LLineDraw and (LTextX - LGap > 0) then
    PaintHLine(0, LTextX - LGap, LY, LLineColor);

  { 오른쪽 선분 }
  if LLineDraw and (LTextX + LTextW + LGap < Width) then
    PaintHLine(LTextX + LTextW + LGap, Width, LY, LLineColor);

  { 캡션 — 색 스타일 적용(미지정 시 기존 유지) }
  var LTextDraw: Boolean;
  var LTextCol := StyleTextColor(LStyle, Theme('text.secondary'), LTextDraw);
  if LTextDraw then
  begin
    D2D.DrawTextRect(Rect(LTextX, 0, LTextX + LTextW, Height), FCaption,
      taLeftJustify, LTextCol, 1.0, 0);
  end;

  D2D.EndDraw;
end;

function TDivider.SetDisplayText(const AValue: string): Boolean;
begin
  Caption := AValue;
  Result := True;
end;

procedure TDivider.CMTextChanged(var AMsg: TMessage);
begin
  inherited;

  FCaption := Caption;
  Invalidate;
end;

procedure TDivider.SetCaptionAlign(AValue: TDividerCaptionAlign);
begin
  if FCaptionAlign <> AValue then
  begin
    FCaptionAlign := AValue;
    Invalidate;
  end;
end;

procedure TDivider.SetOrientation(AValue: TDividerOrientation);
begin
  if FOrientation <> AValue then
  begin
    FOrientation := AValue;
    Invalidate;
  end;
end;

function TDivider.UIARole: TUIARole;
begin
  // 캡션이 있으면 섹션 제목처럼 읽혀야 하므로 텍스트.
  if FCaption <> '' then
  begin
    Result := urText;
  end
  else
  begin
    { 주의: 캡션이 없으면 순수 장식이다 — urSeparator 를 주면 프로바이더가
      IsControlElement 를 False 로 답해 훑기에서 아예 빠진다. urGroup 이면
      <b>이름 없는 빈 항목</b>으로 트리에 남아 잡음이 된다. }
    Result := urSeparator;
  end;
end;

function TDivider.UIAName: string;
begin
  Result := UIACaptionName(FCaption);

  if Result = '' then
  begin
    Result := Hint;
  end;

  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TDivider.UIAValue: string;
begin
  Result := FCaption;
end;

function TDivider.UIAPatterns: TUIAPatterns;
begin
  // 패턴 없음 — 구분선은 조작 대상이 아니다.
  Result := [];
end;

function TDivider.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TDivider.UIAInvoke;
begin
  // Invoke 패턴 미지원 — 무동작.
end;

function TDivider.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TDivider.UIAToggle;
begin
  // Toggle 패턴 미지원 — 무동작.
end;

function TDivider.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TDivider.UIASetValue(const AValue: string);
begin
  // 읽기 전용 — 무동작.
end;

function TDivider.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TDivider.UIAElementInvoke(const AId: Integer);
begin
  // 내부 요소 없음.
end;

procedure TDivider.UIAElementSelect(const AId: Integer);
begin
  // 내부 요소 없음.
end;

procedure TDivider.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 내부 요소 없음.
end;

function TDivider.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TDivider.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님.
end;

procedure TDivider.UIAElementToggle(const AId: Integer);
begin
  // 내부 요소 없음.
end;

function TDivider.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TDivider.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TDivider.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TDivider.UIAExpandSelf(const AExpand: Boolean);
begin
  // ExpandCollapse 패턴 미지원 — 무동작.
end;

{$ENDREGION}

end.
