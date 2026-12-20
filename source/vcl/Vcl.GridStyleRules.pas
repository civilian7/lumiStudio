unit Vcl.GridStyleRules;

// TGrid 의 조건부 서식(Conditional Formatting) 규칙 타입.
// Vcl.Grid.pas 비대화 완화를 위해 분리 — 규칙은 순수 데이터 클래스이고 그리드 타입을 참조하지
// 않도록 결합을 완화(생성자 AOwner=TPersistent, Update 무효화 콜백=TWinControl)하여 단방향
// 분리(Vcl.Grid interface → 본 유닛)로 순환 참조가 없다. 규칙 평가·통계(TRuleStats/BuildRuleStats)는
// 그리드 데이터에 의존하므로 Vcl.Grid 에 잔류한다.

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.Classes,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Color,
  Vcl.UITypes;
{$ENDREGION}

type
  /// <summary>셀 하나에 <b>실제로 지정된</b> 서식 항목. 지정하지 않은 항목은 건드리지 않는다.</summary>
  TGridCellStyleFlag = (
    csfBackColor,
    csfFontColor,
    csfFontStyle,
    csfAlignment,
    csfNumberFormat
  );
  /// <summary>셀에 직접 적용할 서식 항목의 집합. 집합에 든 항목만 적용한다.</summary>
  TGridCellStyleFlags = set of TGridCellStyleFlag;

  /// <summary>
  ///   셀 하나에 직접 지정하는 서식(엑셀식 「셀 서식」). 컬럼 기본값과 조건부 서식보다
  ///   <b>우선</b>하지만, 선택·수정 강조보다는 <b>아래</b>다.
  /// </summary>
  /// <remarks>
  ///   주의: <c>Flags</c> 에 든 항목만 적용된다 — 「검정으로 지정」과 「지정 안 함」을 색만으로는
  ///   가를 수 없기 때문이다. <c>clDefault</c> 를 센티널로 쓰면 사용자가 그 색을 고를 길이
  ///   사라진다. 그래서 값과 「지정했는가」를 따로 든다.
  ///
  ///   <para>정렬(<c>Alignment</c>)은 컬럼 정렬을 덮어쓴다. 숫자 열에 문자 주석을 한 칸
  ///   넣는 식의 표에서 필요하다.</para>
  /// </remarks>
  TGridCellStyle = record
    Flags: TGridCellStyleFlags;
    BackColor: TColor;
    FontColor: TColor;
    FontStyle: TFontStyles;
    Alignment: TAlignment;
    /// <summary>
    ///   이 셀만의 표시 서식 — 컬럼의 <c>DisplayFormat</c> 을 덮어쓴다.
    ///   숫자면 <c>FormatFloat</c>, 날짜면 <c>FormatDateTime</c> 문자열이다.
    /// </summary>
    /// <remarks>
    ///   주의: 어느 쪽으로 풀지는 <b>컬럼의 <c>ColumnType</c></b> 이 정한다 — 셀마다 타입을
    ///   따로 두지 않는다. 그리드는 값이 문자열인 표라서, 같은 열의 한 칸만 날짜로 읽으면
    ///   정렬·필터와 어긋난다.
    ///   <para>주의: 빈 문자열을 <c>csfNumberFormat</c> 과 함께 지정하면 <b>서식을 끈다</b> —
    ///   컬럼에 걸린 서식을 이 칸에서만 벗기는 길이다.</para>
    /// </remarks>
    NumberFormat: string;

    /// <summary>아무 항목도 지정되지 않았는가.</summary>
    function  IsEmpty: Boolean;
    /// <summary>모든 지정을 지운다.</summary>
    procedure Clear;
    /// <summary>지정된 항목만 <paramref name="ASource"/> 의 값으로 덮어쓴다.</summary>
    procedure Merge(const ASource: TGridCellStyle);
  end;

  /// <summary>조건부 서식 규칙 종류</summary>
  TGridRuleType = (
    grtCondition,   // 기존 값기반(Operator) — 기본값, 무회귀
    grtDataBar,     // TestColumn 셀에 값 비례 막대
    grtColorScale,  // TestColumn 셀 배경을 min→max 그라데이션
    grtTopBottom    // 컬럼 상위/하위 N개 셀 강조
  );

  /// <summary>조건부 서식 비교 연산자</summary>
  TGridCondOp = (
    gcoEqual,
    gcoNotEqual,
    gcoGreater,
    gcoGreaterEqual,
    gcoLess,
    gcoLessEqual,
    gcoBetween,
    gcoContains,
    gcoStartsWith,
    gcoIsEmpty,
    gcoNotEmpty
  );

  /// <summary>
  ///   조건부 서식 규칙 하나. 특정 컬럼 값을 평가해 셀 또는 행 전체에 스타일을 적용합니다.
  /// </summary>
  TGridStyleRule = class(TCollectionItem)
  private
    FApplyToRow: Boolean;
    FBackColor: TColor;
    FEnabled: Boolean;
    FFontBold: Boolean;
    FFontColor: TColor;
    FFontItalic: Boolean;
    FOperator: TGridCondOp;
    FTestColumn: Integer;
    FValue1: string;
    FValue2: string;
    FRuleType: TGridRuleType;
    FBarColor: TColor;
    FScaleMinColor: TColor;
    FScaleMaxColor: TColor;
    FTopBottomCount: Integer;
    FTopBottomLowest: Boolean;
    procedure SetApplyToRow(AValue: Boolean);
    procedure SetEnabled(AValue: Boolean);
    procedure SetOperator(AValue: TGridCondOp);
    procedure SetRuleType(AValue: TGridRuleType);
    procedure SetTestColumn(AValue: Integer);
    procedure SetTopBottomCount(AValue: Integer);
    procedure SetTopBottomLowest(AValue: Boolean);
    procedure SetValue1(const AValue: string);
    procedure SetValue2(const AValue: string);
    procedure SetBackColor(AValue: TColor);
    procedure SetFontBold(AValue: Boolean);
    procedure SetFontColor(AValue: TColor);
    procedure SetFontItalic(AValue: Boolean);
    procedure SetBarColor(AValue: TColor);
    procedure SetScaleMinColor(AValue: TColor);
    procedure SetScaleMaxColor(AValue: TColor);
  protected
    function  GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;
  published
    /// <summary>True이면 행 전체 셀에 스타일 적용. False이면 TestColumn 셀만 (기본 False)</summary>
    property ApplyToRow: Boolean read FApplyToRow write SetApplyToRow default False;
    /// <summary>배경색. clDefault이면 미변경 (기본 clDefault)</summary>
    property BackColor: TColor read FBackColor write SetBackColor default clDefault;
    /// <summary>규칙 활성화 여부 (기본 True)</summary>
    property Enabled: Boolean read FEnabled write SetEnabled default True;
    /// <summary>굵게 (기본 False)</summary>
    property FontBold: Boolean read FFontBold write SetFontBold default False;
    /// <summary>폰트색. clDefault이면 미변경 (기본 clDefault)</summary>
    property FontColor: TColor read FFontColor write SetFontColor default clDefault;
    /// <summary>기울임 (기본 False)</summary>
    property FontItalic: Boolean read FFontItalic write SetFontItalic default False;
    /// <summary>비교 연산자 (기본 gcoEqual)</summary>
    property &Operator: TGridCondOp read FOperator write SetOperator default gcoEqual;
    /// <summary>평가할 컬럼 인덱스 (기본 0)</summary>
    property TestColumn: Integer read FTestColumn write SetTestColumn default 0;
    /// <summary>비교값 1</summary>
    property Value1: string read FValue1 write SetValue1;
    /// <summary>비교값 2 (gcoBetween 전용)</summary>
    property Value2: string read FValue2 write SetValue2;
    /// <summary>규칙 종류. grtCondition이면 기존 값기반 동작(무회귀) (기본 grtCondition)</summary>
    property RuleType: TGridRuleType read FRuleType write SetRuleType default grtCondition;
    /// <summary>데이터바 색. clDefault이면 기본 파란색 계열 (기본 clDefault)</summary>
    property BarColor: TColor read FBarColor write SetBarColor default clDefault;
    /// <summary>색상스케일 최솟값 색. clDefault이면 연한 빨강 (기본 clDefault)</summary>
    property ScaleMinColor: TColor read FScaleMinColor write SetScaleMinColor default clDefault;
    /// <summary>색상스케일 최댓값 색. clDefault이면 연한 초록 (기본 clDefault)</summary>
    property ScaleMaxColor: TColor read FScaleMaxColor write SetScaleMaxColor default clDefault;
    /// <summary>Top/Bottom N 개수 (기본 3)</summary>
    property TopBottomCount: Integer read FTopBottomCount write SetTopBottomCount default 3;
    /// <summary>True이면 하위 N개 강조, False이면 상위 N개 강조 (기본 False)</summary>
    property TopBottomLowest: Boolean read FTopBottomLowest write SetTopBottomLowest default False;
  end;

  /// <summary>
  ///   조건부 서식 규칙 컬렉션
  /// </summary>
  TGridStyleRules = class(TControlOwnedCollection)
  private
    FVersion: Cardinal;
    function  GetItem(AIndex: Integer): TGridStyleRule;
    procedure SetItem(AIndex: Integer; AValue: TGridStyleRule);
  protected
    procedure Update(AItem: TCollectionItem); override;
  public
    constructor Create(AOwner: TPersistent);

    /// <summary>컬렉션 끝에 기본값으로 초기화된 조건부 서식 규칙을 추가하고 반환한다.</summary>
    function Add: TGridStyleRule; overload;
    /// <summary>비교 조건과 서식을 지정해 규칙을 추가합니다(코드 조립용).</summary>
    /// <param name="AOperator">비교 연산자.</param>
    /// <param name="AFontColor">글자색. <c>clDefault</c> 면 건드리지 않는다.</param>
    /// <param name="ABackColor">배경색. <c>clDefault</c> 면 건드리지 않는다.</param>
    /// <returns>추가된 규칙. 비교값·대상 컬럼은 반환값에 이어서 설정한다.</returns>
    function Add(AOperator: TGridCondOp; AFontColor: TColor = clDefault;
      ABackColor: TColor = clDefault): TGridStyleRule; overload;

    /// <summary>0부터 시작하는 인덱스로 컬렉션의 조건부 서식 규칙에 접근한다.</summary>
    property Items[AIndex: Integer]: TGridStyleRule read GetItem write SetItem; default;
    /// <summary>규칙이 더해지거나 지워지거나 속성이 바뀔 때마다 오르는 값입니다.</summary>
    /// <remarks>그리드가 규칙 통계(DataBar 최솟값·최댓값, TopBottom 경계) 캐시를 다시 쓸지 판정하는 데 씁니다.</remarks>
    property Version: Cardinal read FVersion;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

{$REGION 'TGridCellStyle'}
procedure TGridCellStyle.Clear;
begin
  Flags := [];
  BackColor := clDefault;
  FontColor := clDefault;
  FontStyle := [];
  Alignment := taLeftJustify;
  NumberFormat := '';
end;

function TGridCellStyle.IsEmpty: Boolean;
begin
  Result := Flags = [];
end;

procedure TGridCellStyle.Merge(const ASource: TGridCellStyle);
begin
  if csfBackColor in ASource.Flags then
  begin
    BackColor := ASource.BackColor;
  end;

  if csfFontColor in ASource.Flags then
  begin
    FontColor := ASource.FontColor;
  end;

  if csfFontStyle in ASource.Flags then
  begin
    FontStyle := ASource.FontStyle;
  end;

  if csfAlignment in ASource.Flags then
  begin
    Alignment := ASource.Alignment;
  end;

  if csfNumberFormat in ASource.Flags then
  begin
    NumberFormat := ASource.NumberFormat;
  end;

  Flags := Flags + ASource.Flags;
end;
{$ENDREGION}

{$REGION 'TGridStyleRule'}
procedure TGridStyleRule.SetBackColor(AValue: TColor);
begin
  if FBackColor <> AValue then
  begin
    FBackColor := AValue;

    { 값만 바꾸고 끝내지 않는다 — 컬렉션의 Update 가 이 알림을 받아 다시 그린다. }
    Changed(False);
  end;
end;

procedure TGridStyleRule.SetFontBold(AValue: Boolean);
begin
  if FFontBold <> AValue then
  begin
    FFontBold := AValue;

    { 값만 바꾸고 끝내지 않는다 — 컬렉션의 Update 가 이 알림을 받아 다시 그린다. }
    Changed(False);
  end;
end;

procedure TGridStyleRule.SetFontColor(AValue: TColor);
begin
  if FFontColor <> AValue then
  begin
    FFontColor := AValue;

    { 값만 바꾸고 끝내지 않는다 — 컬렉션의 Update 가 이 알림을 받아 다시 그린다. }
    Changed(False);
  end;
end;

procedure TGridStyleRule.SetFontItalic(AValue: Boolean);
begin
  if FFontItalic <> AValue then
  begin
    FFontItalic := AValue;

    { 값만 바꾸고 끝내지 않는다 — 컬렉션의 Update 가 이 알림을 받아 다시 그린다. }
    Changed(False);
  end;
end;

procedure TGridStyleRule.SetBarColor(AValue: TColor);
begin
  if FBarColor <> AValue then
  begin
    FBarColor := AValue;

    { 값만 바꾸고 끝내지 않는다 — 컬렉션의 Update 가 이 알림을 받아 다시 그린다. }
    Changed(False);
  end;
end;

procedure TGridStyleRule.SetScaleMinColor(AValue: TColor);
begin
  if FScaleMinColor <> AValue then
  begin
    FScaleMinColor := AValue;

    { 값만 바꾸고 끝내지 않는다 — 컬렉션의 Update 가 이 알림을 받아 다시 그린다. }
    Changed(False);
  end;
end;

procedure TGridStyleRule.SetScaleMaxColor(AValue: TColor);
begin
  if FScaleMaxColor <> AValue then
  begin
    FScaleMaxColor := AValue;

    { 값만 바꾸고 끝내지 않는다 — 컬렉션의 Update 가 이 알림을 받아 다시 그린다. }
    Changed(False);
  end;
end;

procedure TGridStyleRule.SetApplyToRow(AValue: Boolean);
begin
  if FApplyToRow <> AValue then
  begin
    FApplyToRow := AValue;
    Changed(False);   { 컬렉션의 Update 가 소유 컨트롤을 다시 그린다 }
  end;
end;

procedure TGridStyleRule.SetEnabled(AValue: Boolean);
begin
  if FEnabled <> AValue then
  begin
    FEnabled := AValue;
    Changed(False);   { 컬렉션의 Update 가 소유 컨트롤을 다시 그린다 }
  end;
end;

procedure TGridStyleRule.SetOperator(AValue: TGridCondOp);
begin
  if FOperator <> AValue then
  begin
    FOperator := AValue;
    Changed(False);   { 컬렉션의 Update 가 소유 컨트롤을 다시 그리고 규칙 버전을 올린다 }
  end;
end;

procedure TGridStyleRule.SetRuleType(AValue: TGridRuleType);
begin
  if FRuleType <> AValue then
  begin
    FRuleType := AValue;
    Changed(False);   { 주의: 통계 캐시가 규칙 종류에 따라 다르다 — 알리지 않으면 옛 통계를 쓴다 }
  end;
end;
procedure TGridStyleRule.SetTestColumn(AValue: Integer);
begin
  if FTestColumn <> AValue then
  begin
    FTestColumn := AValue;
    Changed(False);   { 컬렉션의 Update 가 소유 컨트롤을 다시 그린다 }
  end;
end;

procedure TGridStyleRule.SetTopBottomCount(AValue: Integer);
begin
  if FTopBottomCount <> AValue then
  begin
    FTopBottomCount := AValue;
    Changed(False);   { 컬렉션의 Update 가 소유 컨트롤을 다시 그린다 }
  end;
end;

procedure TGridStyleRule.SetTopBottomLowest(AValue: Boolean);
begin
  if FTopBottomLowest <> AValue then
  begin
    FTopBottomLowest := AValue;
    Changed(False);   { 컬렉션의 Update 가 소유 컨트롤을 다시 그린다 }
  end;
end;

procedure TGridStyleRule.SetValue1(const AValue: string);
begin
  if FValue1 <> AValue then
  begin
    FValue1 := AValue;
    Changed(False);   { 컬렉션의 Update 가 소유 컨트롤을 다시 그린다 }
  end;
end;

procedure TGridStyleRule.SetValue2(const AValue: string);
begin
  if FValue2 <> AValue then
  begin
    FValue2 := AValue;
    Changed(False);   { 컬렉션의 Update 가 소유 컨트롤을 다시 그린다 }
  end;
end;

constructor TGridStyleRule.Create(ACollection: TCollection);
begin
  inherited;

  FEnabled := True;
  FTestColumn := 0;
  FOperator := gcoEqual;
  FValue1 := '';
  FValue2 := '';
  FApplyToRow := False;
  FBackColor := clDefault;
  FFontColor := clDefault;
  FFontBold := False;
  FFontItalic := False;
  FRuleType := grtCondition;
  FBarColor := clDefault;
  FScaleMinColor := clDefault;
  FScaleMaxColor := clDefault;
  FTopBottomCount := 3;
  FTopBottomLowest := False;
end;

function TGridStyleRule.GetDisplayName: string;
begin
  Result := 'Rule ' + IntToStr(Index + 1);
end;
{$ENDREGION}

{$REGION 'TGridStyleRules'}
constructor TGridStyleRules.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TGridStyleRule);
end;

function TGridStyleRules.Add: TGridStyleRule;
begin
  Result := TGridStyleRule(inherited Add);
end;

function TGridStyleRules.Add(AOperator: TGridCondOp; AFontColor: TColor;
  ABackColor: TColor): TGridStyleRule;
begin
  Result := Add;
  Result.Operator := AOperator;
  Result.FontColor := AFontColor;
  Result.BackColor := ABackColor;
end;

function TGridStyleRules.GetItem(AIndex: Integer): TGridStyleRule;
begin
  Result := TGridStyleRule(inherited Items[AIndex]);
end;

procedure TGridStyleRules.SetItem(AIndex: Integer; AValue: TGridStyleRule);
begin
  inherited Items[AIndex] := AValue;
end;

procedure TGridStyleRules.Update(AItem: TCollectionItem);
begin
  Inc(FVersion);

  { Owner(그리드)는 TWinControl 계열 — Invalidate/ComponentState 만 쓰므로 그리드 구상 타입 불필요.
    단 Owner 가 nil/비-TWinControl 일 수 있으므로 is 가드(무검증 캐스트 금지). }
  if not (Owner is TWinControl) then
  begin
    Exit;
  end;

  var LOwner := TWinControl(Owner);
  if not (csDestroying in LOwner.ComponentState) then
  begin
    LOwner.Invalidate;
  end;
end;
{$ENDREGION}

end.
