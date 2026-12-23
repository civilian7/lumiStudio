/// <summary>
///   테마 + 언어 통합 셀렉터 팝업. 화면 좌표에 borderless 팝업을 띄워
///   사용 가능한 테마(정적 색상 칩 미리보기)와 언어를 한 목록에 보여주고,
///   선택 시 즉시(라이브) 적용합니다. 캡션바의 [언어]/[테마] 버튼에서 호출합니다.
/// </summary>
unit Vcl.ThemeSelector;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.Generics.Collections,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.UIAProvider,
  Vcl.PopupControl;
{$ENDREGION}

type
  /// <summary>
  ///   셀렉터 행 종류. 테마/언어/구분선.
  /// </summary>
  TSelectorRowKind = (
    srkTheme,
    srkLanguage,
    srkDivider,
    srkAction      // 하단 액션 항목(예: "설정...") — 클릭 시 호스트 콜백
  );

  /// <summary>
  ///   셀렉터의 한 행 모델. 테마/언어 행은 식별값(Id)과 표시명(Caption)을 가진다.
  /// </summary>
  TSelectorRow = record
    Kind: TSelectorRowKind;
    Id: string;       // 테마명 또는 언어코드
    Caption: string;  // 표시 텍스트
  end;

  /// <summary>
  ///   팝업 내부에서 실제 D2D 렌더링·마우스 처리를 담당하는 윈도우 자식 컨트롤.
  ///   행 선택 시 OnPick 콜백으로 소유 팝업에 알린다.
  /// </summary>
  TSelectorContent = class(TCustomControl, IAccessibleControl)
  strict private
    const
      { 주의: 96DPI 기준 논리값 — 쓸 때 Sc 로 올린다(이름의 _96 이 그 약속이다). }
      ROW_HEIGHT_96 = 28;
      DIVIDER_HEIGHT_96 = 9;
      PADDING_96 = 10;
      MINIWIN_W_96 = 42;        { 테마 미리보기 미니 창 너비 }
      MINIWIN_H_96 = 22;        { 미니 창 높이 }
      MINIWIN_TITLE_H_96 = 7;   { 미니 창 타이틀바 높이 }
      WIDTH_96 = 240;           { 목록 폭 }
  var
    FActionCaption: string;
    FCurrentLanguage: string;
    FHoverIndex: Integer;
    FRows: TList<TSelectorRow>;
    FShowLanguages: Boolean;
    FShowThemes: Boolean;
    FThemeNames: TArray<string>;

    FOnPick: TProc<Integer>;

    function  RowTop(AIndex: Integer): Integer;
    function  RowHeightOf(AIndex: Integer): Integer;
    function  IndexAtY(AY: Integer): Integer;
    /// <summary>지금 배율로 목록의 폭·높이를 다시 재어 담은 팝업 창에 맞춘다.</summary>
    procedure FitToCurrentDpi;
  protected
    /// <summary>핸들이 생긴 순간 실제 DPI 로 크기를 다시 잰다(<see cref="FitToCurrentDpi"/>).</summary>
    procedure CreateWnd; override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    /// <summary>뗀 자리의 행을 고른다.</summary>
    /// <remarks>
    ///   주의: <b><c>Click</c> 이 아니라 여기서 고른다</b>.
    ///   <c>TControl.Click</c> 은 좌표를 받지 않아 <c>Mouse.CursorPos</c>(프로세스
    ///   전역의 <b>실제</b> 커서)를 읽어야 한다. 사람이 손으로 누를 때는 그 값이 마침
    ///   눌린 자리와 같지만, 좌표를 실어 보내는 경로
    ///   (자동화·원격 조작·합성 입력)에서는 실제 커서가 딴 데 있어 <b>언제나 빗나간다</b>.
    ///   주의: 메뉴가 그렇듯 <b>뗄 때</b> 고른다 — 눌러서 끌다 놓는 조작이 그대로 먹힌다.
    /// </remarks>
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    /// <summary>화살표로 행을 옮기고 Enter 로 고른다.</summary>
    /// <remarks>
    ///   팝업이 열릴 때 <c>TPopupControl.ShowAt</c> 이 이 컨트롤에 포커스를 주므로
    ///   키보드 선택은 여기서 받는다.
    ///   주의: <b>구분선 행은 건너뛴다</b> — 거기 커서가 서면 Enter 가 아무 일도 하지 않아
    ///   목록이 고장 난 것처럼 보인다.
    /// </remarks>
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    function  WantKeyDlgCode: Word; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>행 목록을 빌드하고 컨트롤 크기를 산정한다.</summary>
    procedure BuildRows;

    /// <summary>체크 표시할 언어 코드 — <see cref="CurrentLanguage"/> 가 비면 지금 적용된 언어.</summary>
    function  EffectiveLanguage: string;

    /// <summary>실제로 낼 테마 이름 — <see cref="ThemeNames"/> 를 등록된 것과 맞춘 결과.</summary>
    function  ResolveThemeNames: TArray<string>;

    /// <summary>주어진 인덱스의 행 모델을 반환한다.</summary>
    function  RowAt(AIndex: Integer): TSelectorRow;

    // IAccessibleControl — UIA 셀렉터 목록(urList + 테마/언어/액션 항목 urListItem). 항목 Invoke/Select=적용.
    function  UIARole: TUIARole;
    function  UIAName: string;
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

    /// <summary>행 클릭 시 호출되는 콜백(행 인덱스 전달).</summary>
    property OnPick: TProc<Integer> read FOnPick write FOnPick;

    /// <summary>비어있지 않으면 하단에 구분선 + 이 캡션의 액션 항목(srkAction)을 추가한다.
    ///   BuildRows 호출 전에 설정해야 한다.</summary>
    property ActionCaption: string read FActionCaption write FActionCaption;
    /// <summary>언어 절(구분선 + 언어 행)을 보일지. 기본 True. <c>BuildRows</c> 호출 전에 설정해야 한다.</summary>
    /// <remarks>
    ///   이 목록의 언어 행은 <b>그 자리에서 곧바로</b> 언어를 바꾼다. 언어를 다시 시작해야 반영하거나
    ///   설정 파일에 저장하는 앱에서는 이 행이 그 흐름과 어긋나므로 끈다.
    ///   켜 두어도 언어가 둘 미만이면 절이 나오지 않는다.
    /// </remarks>
    property ShowLanguages: Boolean read FShowLanguages write FShowLanguages;
    /// <summary>False 면 테마 절을 내지 않는다. 기본 True.</summary>
    property ShowThemes: Boolean read FShowThemes write FShowThemes;
    /// <summary>언어 행에서 체크 표시할 코드. 비면 지금 적용된 언어(<c>CurrentLangCode</c>).</summary>
    /// <remarks>
    ///   주의: 다시 시작해야 반영하는 앱은 <b>고른 뒤 아직 다시 시작하지 않은</b> 언어를 여기 준다 — 그러지 않으면
    ///   방금 고른 언어가 아니라 옛 언어에 체크가 남아 고른 것이 무시된 것처럼 보인다.
    /// </remarks>
    property CurrentLanguage: string read FCurrentLanguage write FCurrentLanguage;
    /// <summary>보여 줄 테마 이름. 비어 있으면 <see cref="AvailableThemes"/> 전부를 낸다.
    ///   <c>BuildRows</c> 호출 전에 설정해야 한다.</summary>
    /// <remarks>
    ///   주의: <b>차례는 준 대로 따른다</b> — 제품이 「Light, Dark」로 주면 그 순서로 나온다.
    ///   등록 순서가 제품이 보이고 싶은 순서와 같으리라는 보장이 없다.
    ///   주의: <b>등록되지 않은 이름은 건너뛴다.</b> 다만 그렇게 걸러 <b>하나도 남지 않으면
    ///   전부를 낸다</b> — 오타 하나로 <b>고를 것이 없는 빈 목록</b>이 되는 편이 거르지 않은
    ///   것보다 나쁘다(사용자는 테마를 아예 바꿀 수 없게 되고, 그 이유가 화면에 드러나지 않는다).
    /// </remarks>
    property ThemeNames: TArray<string> read FThemeNames write FThemeNames;
  end;

  /// <summary>
  ///   테마 + 언어 통합 셀렉터 팝업.
  /// </summary>
  TThemeSelector = class(TPopupControl)
  strict private
    FActionClicked: Boolean;
    FChanged: Boolean;
    FContent: TSelectorContent;
    FDeferLanguage: Boolean;
    FPickedLanguage: string;

    procedure HandlePick(AIndex: Integer);
  public
    /// <summary>
    ///   화면 좌표 (AX, AY) 에 셀렉터를 표시합니다(모달 루프). 테마/언어 선택 시
    ///   즉시 라이브 적용하고 팝업을 닫습니다.
    /// </summary>
    /// <param name="AX">팝업 좌상단 화면 X 좌표(보통 버튼 좌측).</param>
    /// <param name="AY">팝업 좌상단 화면 Y 좌표(보통 버튼 하단).</param>
    /// <param name="AActionClicked">하단 액션 항목(예: "설정...")이 클릭됐으면 True.</param>
    /// <param name="AActionCaption">비어있지 않으면 하단에 그 캡션의 액션 항목을 표시.</param>
    /// <param name="AThemeNames">보여 줄 테마 이름. 비어 있으면 등록된 테마 전부를 냅니다.
    ///   차례는 준 대로 따르고, 등록되지 않은 이름은 건너뜁니다.</param>
    /// <param name="AShowLanguages">False 면 언어 절을 내지 않습니다
    ///   (<see cref="TSelectorContent.ShowLanguages"/> 참조). 기본 True.</param>
    /// <param name="AOnLanguage">주면 언어 행을 골라도 <b>그 자리에서 바꾸지 않고</b>, 팝업이 닫힌 뒤 고른 코드를
    ///   이 콜백에 넘긴다(다시 시작해야 반영하는 앱이 저장·재시작을 묻는 자리). 비면 종전대로 곧바로 바꾼다.</param>
    /// <param name="ACurrentLanguage">언어 행에서 체크 표시할 코드. 비면 지금 적용된 언어
    ///   (<see cref="TSelectorContent.CurrentLanguage"/> 참조).</param>
    /// <param name="AShowThemes">False 면 테마 절을 내지 않습니다. 기본 True.</param>
    /// <returns>테마 또는 언어가 변경됐으면 True.</returns>
    /// <remarks>
    ///   주의: <c>AOnLanguage</c> 는 <b>팝업의 모달 고리가 풀린 뒤</b> 부른다 — 콜백이 확인 창을 띄워도 팝업 위에
    ///   겹치지 않는다.
    ///   주의: <b>테마를 몇 개 낼지는 제품이 정할 일이다.</b> 내장은 Light·Dark 뿐이지만 앱이나 확장이
    ///   등록한 테마도 함께 나온다 — 보여 줄 것만 <c>AThemeNames</c> 로 고른다.
    ///   <para>주의: 모두 걸러져 하나도 안 남으면 <b>전부를 낸다</b>(<see cref="TSelectorContent.ThemeNames"/> 참조).</para>
    /// </remarks>
    class function Execute(const AX, AY: Integer; out AActionClicked: Boolean; const AActionCaption: string = '';
      const AThemeNames: TArray<string> = nil; const AShowLanguages: Boolean = True;
      const AOnLanguage: TProc<string> = nil; const ACurrentLanguage: string = '';
      const AShowThemes: Boolean = True): Boolean;
  end;

implementation

{$REGION 'uses'}
uses
  Vcl.WinForms,
  Vcl.Svg,
  Vcl.Style,
  Vcl.Themes,
  System.Lang,
  Vcl.Color;
{$ENDREGION}

{$REGION 'TSelectorContent'}
constructor TSelectorContent.Create(AOwner: TComponent);
begin
  inherited;
  ControlStyle := ControlStyle + [csOpaque, csClickEvents];
  FRows := TList<TSelectorRow>.Create;
  FHoverIndex := -1;
  FShowLanguages := True;
  FShowThemes := True;
  Width := WIDTH_96;
end;

destructor TSelectorContent.Destroy;
begin
  FRows.Free;

  inherited;
end;

{ 실제로 낼 테마 이름 — ThemeNames 를 등록된 것과 맞춰 걸러 낸다. 규칙은 ThemeNames 주석에 있다. }
function TSelectorContent.ResolveThemeNames: TArray<string>;
begin
  Result := AvailableThemes;

  if Length(FThemeNames) = 0 then
  begin
    Exit;
  end;

  var LAll := Result;
  var LPicked: TArray<string> := nil;

  for var LWanted in FThemeNames do
  begin
    for var LName in LAll do
    begin
      { 테마 이름은 사람이 적는 값이라 대소문자까지 맞추라고 요구하지 않는다. }
      if SameText(LWanted, LName) then
      begin
        LPicked := LPicked + [LName];

        Break;
      end;
    end;
  end;

  { 주의: 하나도 못 찾았으면 거르지 않는다 — 빈 목록은 「고를 것이 없다」라 오타를 낸 쪽이
    아니라 사용자가 벌을 받는다. }
  if Length(LPicked) > 0 then
  begin
    Result := LPicked;
  end;
end;

procedure TSelectorContent.BuildRows;
begin
  FRows.Clear;

  { 테마 섹션 — ThemeNames 가 있으면 그것만, 없으면 등록된 전부(ThemeNames 주석 참조). }
  var LThemes: TArray<string> := nil;
  if FShowThemes then
  begin
    LThemes := ResolveThemeNames;
  end;

  for var LName in LThemes do
  begin
    var LRow: TSelectorRow;
    LRow.Kind := srkTheme;
    LRow.Id := LName;
    LRow.Caption := LName;
    FRows.Add(LRow);
  end;

  { 언어 섹션 — 언어가 2개 이상일 때만(1개뿐이면 선택 의미가 없어 구분선·섹션 생략) }
  var LLangs: TArray<TPair<string, string>> := nil;
  if FShowLanguages then
  begin
    LLangs := AvailableLanguages;
  end;

  if Length(LLangs) > 1 then
  begin
    { 구분선 — 앞에 테마 절이 있을 때만 }
    if FRows.Count > 0 then
    begin
      var LDivider: TSelectorRow;
      LDivider.Kind := srkDivider;
      LDivider.Id := '';
      LDivider.Caption := '';
      FRows.Add(LDivider);
    end;

    for var LPair in LLangs do
    begin
      var LRow: TSelectorRow;
      LRow.Kind := srkLanguage;
      LRow.Id := LPair.Key;
      LRow.Caption := LPair.Value;
      FRows.Add(LRow);
    end;
  end;

  { 하단 액션 항목(예: "설정...") — 캡션이 지정된 경우만 구분선 + 항목 추가 }
  if FActionCaption <> '' then
  begin
    if FRows.Count > 0 then
    begin
      var LDivider: TSelectorRow;
      LDivider.Kind := srkDivider;
      LDivider.Id := '';
      LDivider.Caption := '';
      FRows.Add(LDivider);
    end;

    var LAction: TSelectorRow;
    LAction.Kind := srkAction;
    LAction.Id := '';
    LAction.Caption := FActionCaption;
    FRows.Add(LAction);
  end;

  { 높이 산정 }
  var LTotal := 0;
  for var I := 0 to FRows.Count - 1 do
  begin
    LTotal := LTotal + RowHeightOf(I);
  end;

  Height := LTotal + Sc(PADDING_96) * 2;
end;

function TSelectorContent.EffectiveLanguage: string;
begin
  Result := FCurrentLanguage;

  if Result = '' then
  begin
    Result := CurrentLangCode;
  end;
end;

function TSelectorContent.RowAt(AIndex: Integer): TSelectorRow;
begin
  Result := FRows[AIndex];
end;

function TSelectorContent.RowHeightOf(AIndex: Integer): Integer;
begin
  if FRows[AIndex].Kind = srkDivider then
  begin
    Result := Sc(DIVIDER_HEIGHT_96);
  end
  else
  begin
    Result := Sc(ROW_HEIGHT_96);
  end;
end;

function TSelectorContent.RowTop(AIndex: Integer): Integer;
begin
  Result := Sc(PADDING_96);
  for var I := 0 to AIndex - 1 do
  begin
    Result := Result + RowHeightOf(I);
  end;
end;

function TSelectorContent.IndexAtY(AY: Integer): Integer;
begin
  Result := -1;
  var LY := Sc(PADDING_96);
  for var I := 0 to FRows.Count - 1 do
  begin
    var LH := RowHeightOf(I);
    if (AY >= LY) and (AY < LY + LH) then
    begin
      if FRows[I].Kind <> srkDivider then
      begin
        Result := I;
      end;
      Exit;
    end;

    LY := LY + LH;
  end;
end;

procedure TSelectorContent.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  var LIdx := IndexAtY(AY);
  if LIdx <> FHoverIndex then
  begin
    FHoverIndex := LIdx;
    ChangeHotPart(LIdx);   { 항목 인덱스가 곧 부분 ID — "없음"인 -1 이 NO_PART 와 맞는다 }
    Invalidate;
  end;
end;

procedure TSelectorContent.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;
  if FHoverIndex <> -1 then
  begin
    FHoverIndex := -1;
    ChangeHotPart(NO_PART);
    Invalidate;
  end;
end;

function TSelectorContent.WantKeyDlgCode: Word;
begin
  Result := inherited WantKeyDlgCode or DLGC_WANTARROWS;
end;

procedure TSelectorContent.CreateWnd;
begin
  inherited;

  FitToCurrentDpi;
end;

procedure TSelectorContent.FitToCurrentDpi;
begin
  { 주의: <b>크기를 핸들이 생긴 뒤에 다시 잰다</b>(안 그러면 125% 에서 마지막 줄이 잘린다).
    BuildRows 는 부모도 핸들도 없을 때 불려 96 으로 잰다. 그런데 그리기의 Sc 는 핸들이
    생기면 <b>창의 실제 DPI</b>(CurrentPPI = GetDpiForWindow)로 재므로, 팝업 창의 VCL 배율 맞춤이
    한 번이라도 빗나가면 줄은 크게 그리고 창은 96 크기로 남는다 — 아래가 잘린다.
    주의: 그리는 쪽과 <b>같은 자(Sc)</b>로 다시 재면 VCL 배율 맞춤이 맞든 틀리든 둘이 어긋나지 않는다.
    배율이 제대로 맞은 경우에는 같은 값이 나와 아무것도 바뀌지 않는다. }
  if FRows.Count = 0 then
  begin
    Exit;
  end;

  var LTotal := 0;

  for var I := 0 to FRows.Count - 1 do
  begin
    LTotal := LTotal + RowHeightOf(I);
  end;

  var LWidth := Sc(WIDTH_96);
  var LHeight := LTotal + Sc(PADDING_96) * 2;

  { 컨텐츠는 팝업 창에 alClient 로 담긴다 — 창의 클라이언트 크기를 맞춰야 컨텐츠가 따라 커진다. }
  if Parent is TCustomWinForm then
  begin
    TCustomWinForm(Parent).ClientWidth := LWidth;
    TCustomWinForm(Parent).ClientHeight := LHeight;
  end
  else
  begin
    SetBounds(Left, Top, LWidth, LHeight);
  end;
end;

procedure TSelectorContent.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  inherited;

  if FRows.Count = 0 then
  begin
    Exit;
  end;

  if AKey = VK_RETURN then
  begin
    if (FHoverIndex >= 0) and (FHoverIndex < FRows.Count) and
       (FRows[FHoverIndex].Kind <> srkDivider) and Assigned(FOnPick) then
    begin
      FOnPick(FHoverIndex);
    end;

    AKey := 0;

    Exit;
  end;

  var LDelta: Integer;
  case AKey of
    VK_UP:
      begin
        LDelta := -1;
      end;
    VK_DOWN:
      begin
        LDelta := 1;
      end;
  else
    Exit;
  end;

  { 커서는 마우스 호버와 같은 자리를 쓴다 — 그리기가 이미 그것을 강조하므로
    키로 옮긴 자리도 그대로 보인다. }
  var LNext := FHoverIndex;
  if LNext < 0 then
  begin
    LNext := -LDelta;
  end;

  for var I := 1 to FRows.Count do
  begin
    LNext := (LNext + LDelta + FRows.Count) mod FRows.Count;
    if FRows[LNext].Kind <> srkDivider then
    begin
      FHoverIndex := LNext;
      Invalidate;
      AKey := 0;

      Break;
    end;
  end;
end;

procedure TSelectorContent.MouseUp(AButton: TMouseButton; AShift: TShiftState;
  AX, AY: Integer);
begin
  inherited;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  //* 온 좌표를 그대로 쓴다 — 전역 커서를 되짚지 않는다(선언부 주석 참조).
  var LIdx := IndexAtY(AY);
  if (LIdx >= 0) and Assigned(FOnPick) then
  begin
    FOnPick(LIdx);
  end;
end;

procedure TSelectorContent.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 시트가 값을 주면 그것을, 없으면 기존 테마 토큰 그대로(무회귀). }
  var LBg: TColor;
  ResolveStyleColor(ResolvedStyle(ssNormal).Bg, Theme('bg'), LBg);
  var LText: TColor;
  ResolveStyleColor(ResolvedStyle(ssNormal).Fg, Theme('text'), LText);
  var LBorder: TColor;
  ResolveStyleColor(ResolvedStyle(ssNormal).BorderColor, Theme('border'), LBorder);
  var LAccent := Theme('accent');

  D2D.Clear(LBg);

  { 팝업 외곽선 }
  D2D.DrawRect(Rect(0, 0, Width - 1, Height - 1), LBorder);

  var LCurTheme := ThemeName;
  var LCurLang := EffectiveLanguage;

  for var I := 0 to FRows.Count - 1 do
  begin
    var LRow := FRows[I];
    var LTop := RowTop(I);

    if LRow.Kind = srkDivider then
    begin
      var LDY := LTop + Sc(DIVIDER_HEIGHT_96) div 2;
      D2D.DrawHLine(Sc(PADDING_96), Width - Sc(PADDING_96), LDY, LBorder);
      Continue;
    end;

    var LRowRect := Rect(Sc(PADDING_96) div 2, LTop, Width - Sc(PADDING_96) div 2, LTop + Sc(ROW_HEIGHT_96));

    { 호버 하이라이트 — 진행률만큼 차오르고 빠진다. }
    var LHoverT := PartHoverAlpha(I);
    if LHoverT > 0.001 then
    begin
      D2D.FillRoundRect(LRowRect, Sc(4), LAccent, 0.16 * LHoverT);
    end;

    var LTextX := Sc(PADDING_96);
    var LSelected := SameText(LRow.Id, LCurLang);

    if LRow.Kind = srkTheme then
    begin
      { 미니 창 목업 — 해당 테마(비활성)의 색으로 타이틀바 + 콘텐츠 + 텍스트줄 + accent 버튼 }
      var LWinX := Sc(PADDING_96);
      var LWinY := LTop + (Sc(ROW_HEIGHT_96) - Sc(MINIWIN_H_96)) div 2;
      var LWin := Rect(LWinX, LWinY, LWinX + Sc(MINIWIN_W_96), LWinY + Sc(MINIWIN_H_96));

      var LWinBg := ThemeColorOf(LRow.Id, 'bg', LBg);
      var LWinTitle := ThemeColorOf(LRow.Id, 'caption.bg', ThemeColorOf(LRow.Id, 'bg.secondary', LWinBg));
      var LWinAccent := ThemeColorOf(LRow.Id, 'accent', LAccent);
      var LWinText := ThemeColorOf(LRow.Id, 'text.secondary', ThemeColorOf(LRow.Id, 'text', LText));
      var LWinBorder := ThemeColorOf(LRow.Id, 'border', LBorder);

      { 콘텐츠 배경 }
      D2D.FillRect(LWin, LWinBg);
      { 타이틀바 + accent 점 }
      D2D.FillRect(Rect(LWin.Left, LWin.Top, LWin.Right, LWin.Top + Sc(MINIWIN_TITLE_H_96)), LWinTitle);
      D2D.FillRect(Rect(LWin.Left + Sc(3), LWin.Top + Sc(2), LWin.Left + Sc(6), LWin.Top + Sc(5)), LWinAccent);
      { 콘텐츠 텍스트 2줄 }
      D2D.FillRect(Rect(LWin.Left + Sc(4), LWin.Top + Sc(MINIWIN_TITLE_H_96) + Sc(4), LWin.Right - Sc(5), LWin.Top + Sc(MINIWIN_TITLE_H_96) + Sc(5)), LWinText);
      D2D.FillRect(Rect(LWin.Left + Sc(4), LWin.Top + Sc(MINIWIN_TITLE_H_96) + Sc(8), LWin.Right - Sc(10), LWin.Top + Sc(MINIWIN_TITLE_H_96) + Sc(9)), LWinText);
      { accent 버튼(우하단) }
      D2D.FillRoundRect(Rect(LWin.Right - Sc(14), LWin.Bottom - Sc(6), LWin.Right - Sc(4), LWin.Bottom - Sc(3)), Sc(1), LWinAccent);
      { 외곽 테두리 }
      D2D.DrawRect(LWin, LWinBorder, 0.8);

      LTextX := LWinX + Sc(MINIWIN_W_96) + Sc(10);
      LSelected := SameText(LRow.Id, LCurTheme);
    end;

    if LRow.Kind = srkLanguage then
    begin
      { 언어 행 — globe 아이콘 }
      var LIconSz := Sc(16);
      var LIconY := LTop + (Sc(ROW_HEIGHT_96) - LIconSz) div 2;
      SvgIcons.Draw('globe', D2D, Sc(PADDING_96), LIconY, LIconSz, LText);
      LTextX := Sc(PADDING_96) + LIconSz + Sc(8);
    end;

    if LRow.Kind = srkAction then
    begin
      { 액션 행(예: "설정...") — settings 아이콘 }
      var LIconSz := Sc(16);
      var LIconY := LTop + (Sc(ROW_HEIGHT_96) - LIconSz) div 2;
      SvgIcons.Draw('settings', D2D, Sc(PADDING_96), LIconY, LIconSz, LText);
      LTextX := Sc(PADDING_96) + LIconSz + Sc(8);
    end;

    { 표시명 }
    var LTextRect := Rect(LTextX, LTop, Width - Sc(PADDING_96) - Sc(22), LTop + Sc(ROW_HEIGHT_96));
    D2D.DrawTextRect(LTextRect, LRow.Caption, taLeftJustify, LText);

    { 현재 선택 체크 글리프 }
    if LSelected then
    begin
      D2D.DrawCheckmark(Width - Sc(PADDING_96) - Sc(9), LTop + Sc(ROW_HEIGHT_96) div 2, Sc(10), LAccent);
    end;
  end;
end;

function TSelectorContent.UIARole: TUIARole;
begin
  Result := urList;
end;

function TSelectorContent.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TSelectorContent.UIAValue: string;
begin
  Result := '';
end;

function TSelectorContent.UIAPatterns: TUIAPatterns;
begin
  Result := [upSelection];
end;

function TSelectorContent.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TSelectorContent.UIAInvoke;
begin
  // 리스트 루트는 Invoke 대상 아님(no-op).
end;

function TSelectorContent.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TSelectorContent.UIAToggle;
begin
  // no-op.
end;

function TSelectorContent.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TSelectorContent.UIASetValue(const AValue: string);
begin
  // no-op.
end;

function TSelectorContent.UIAElements: TUIAElements;
var
  LList: TList<TUIAElement>;
begin
  // 프로바이더가 메인 스레드에서 호출한다(VCL 접근 안전). 구분선을 제외한 테마/언어/액션 행을
  // 값복사 스냅샷으로 반환한다. 현재 적용 중인 테마/언어 행은 Selected 로 표시한다.
  Result := nil;
  if FRows.Count = 0 then
  begin
    Exit;
  end;

  var LCurTheme := ThemeName;
  var LCurLang := EffectiveLanguage;

  LList := TList<TUIAElement>.Create;
  try
    for var I := 0 to FRows.Count - 1 do
    begin
      var LRow := FRows[I];
      if LRow.Kind = srkDivider then
      begin
        Continue;
      end;

      var LTop := RowTop(I);
      var LClientRect := Rect(0, LTop, Width, LTop + RowHeightOf(I));
      var LTopLeft := ClientToScreen(LClientRect.TopLeft);
      var LBotRight := ClientToScreen(LClientRect.BottomRight);

      var LSelected := False;
      if LRow.Kind = srkTheme then
      begin
        LSelected := SameText(LRow.Id, LCurTheme);
      end
      else
      if LRow.Kind = srkLanguage then
      begin
        LSelected := SameText(LRow.Id, LCurLang);
      end;

      var LElement := Default(TUIAElement);
      LElement.Id := I;
      LElement.Role := urListItem;
      LElement.Name := LRow.Caption;
      LElement.Value := '';
      LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
      LElement.Patterns := [upSelectionItem, upInvoke];
      LElement.Row := -1;
      LElement.Col := -1;
      LElement.Selected := LSelected;
      LElement.Checked := False;
      LElement.Enabled := True;
      LElement.Level := -1;
      LElement.ParentId := -1;

      LList.Add(LElement);
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TSelectorContent.UIAElementInvoke(const AId: Integer);
begin
  // 항목 활성화 = 행 선택(테마/언어 적용 또는 액션) — 마우스 클릭과 동일 경로.
  if (AId >= 0) and (AId < FRows.Count) and (FRows[AId].Kind <> srkDivider) and Assigned(FOnPick) then
  begin
    FOnPick(AId);
  end;
end;

procedure TSelectorContent.UIAElementSelect(const AId: Integer);
begin
  // 항목 선택 = 행 적용.
  UIAElementInvoke(AId);
end;

procedure TSelectorContent.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 목록 항목은 확장/축소 개념 없음(no-op).
end;

function TSelectorContent.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TSelectorContent.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TSelectorContent.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 항목 없음(no-op).
end;

function TSelectorContent.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TSelectorContent.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원(no-op).
end;

function TSelectorContent.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TSelectorContent.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;
{$ENDREGION}

{$REGION 'TThemeSelector'}
class function TThemeSelector.Execute(const AX, AY: Integer; out AActionClicked: Boolean;
  const AActionCaption: string; const AThemeNames: TArray<string>; const AShowLanguages: Boolean;
  const AOnLanguage: TProc<string>; const ACurrentLanguage: string; const AShowThemes: Boolean): Boolean;
var
  LSelector: TThemeSelector;
  LContent: TSelectorContent;
begin
  AActionClicked := False;

  { 콘텐츠를 먼저 생성·빌드해 크기를 확정한 뒤 팝업에 호스팅(CreatePopup 이
    콘텐츠 크기로 폼을 맞춘다). }
  LContent := TSelectorContent.Create(nil);
  LContent.ActionCaption := AActionCaption;   // 비어있지 않으면 하단 액션 항목 추가
  LContent.ThemeNames := AThemeNames;         // 비어 있으면 등록된 테마 전부
  LContent.ShowLanguages := AShowLanguages;
  LContent.ShowThemes := AShowThemes;
  LContent.CurrentLanguage := ACurrentLanguage;
  LContent.BuildRows;

  var LPicked := '';

  LSelector := TThemeSelector.CreatePopup(LContent);
  try
    LSelector.FContent := LContent;
    LSelector.FDeferLanguage := Assigned(AOnLanguage);
    LContent.OnPick := LSelector.HandlePick;
    LSelector.ShowAt(AX, AY);  // 모달 루프 — ClosePopup 까지 블록
    Result := LSelector.FChanged;
    AActionClicked := LSelector.FActionClicked;
    LPicked := LSelector.FPickedLanguage;
  finally
    LSelector.Free;  // alClient 자식 콘텐츠도 함께 해제됨
  end;

  { 주의: 팝업을 푼 <b>뒤</b>에 넘긴다 — 콜백이 확인 창을 띄우면 모달 고리 안이라 팝업 위에 겹친다. }
  if (LPicked <> '') and Assigned(AOnLanguage) then
  begin
    AOnLanguage(LPicked);
  end;
end;

procedure TThemeSelector.HandlePick(AIndex: Integer);
begin
  var LRow := FContent.RowAt(AIndex);

  case LRow.Kind of
    srkTheme:
      begin
        if not SameText(LRow.Id, ThemeName) then
        begin
          SetThemeByName(LRow.Id);
          NotifyThemeChanged;
          FChanged := True;
        end;
      end;
    srkLanguage:
      begin
        if not SameText(LRow.Id, FContent.EffectiveLanguage) then
        begin
          if FDeferLanguage then
          begin
            { 다시 시작해야 반영하는 앱 — 바꾸지 않고 고른 코드만 쥐었다가 팝업이 닫힌 뒤 넘긴다(Execute). }
            FPickedLanguage := LRow.Id;
          end
          else
          begin
            { 언어는 즉시 적용. 호스트 UI 재구성은 RegisterLanguageObserver
              콜백이 ChangeLanguage 내부에서 발화하며 처리한다. }
            ChangeLanguage(LRow.Id);
          end;

          FChanged := True;
        end;
      end;
    srkAction:
      begin
        { 하단 액션(예: "설정...") — 호스트가 Execute 반환 후 처리(예: 설정창). }
        FActionClicked := True;
      end;
  end;

  ClosePopup;
end;
{$ENDREGION}

end.
