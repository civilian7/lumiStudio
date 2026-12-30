unit Vcl.GridStyleRules;

// Conditional formatting rule types of TGrid.
// Split out to keep Vcl.Grid.pas from bloating. The rules are pure data classes, decoupled so they do not refer to
// grid types (constructor AOwner=TPersistent, Update invalidation callback=TWinControl), giving a one-way split
// (Vcl.Grid interface → this unit) with no circular reference. Rule evaluation and statistics
// (TRuleStats/BuildRuleStats) depend on grid data, so they stay in Vcl.Grid.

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
  /// <summary>Format items actually set on one cell. Items not set are not touched.</summary>
  TGridCellStyleFlag = (
    csfBackColor,
    csfFontColor,
    csfFontStyle,
    csfAlignment,
    csfNumberFormat
  );
  /// <summary>Set of format items to apply directly to a cell. Only items in the set are applied.</summary>
  TGridCellStyleFlags = set of TGridCellStyleFlag;

  /// <summary>
  ///   Format set directly on one cell (Excel-style "Format Cells"). It takes precedence over column defaults
  ///   and conditional formatting, but is below selection and modification highlights.
  /// </summary>
  /// <remarks>
  ///   Warning: only items in <c>Flags</c> are applied — color alone cannot tell "set to black" from "not set".
  ///   Using <c>clDefault</c> as a sentinel would leave the user no way to choose that color. So the values and
  ///   "whether it was set" are kept separately.
  ///
  ///   <para>Alignment (<c>Alignment</c>) overrides column alignment. It is needed in tables such as putting a single
  ///   text note in a numeric column.</para>
  /// </remarks>
  TGridCellStyle = record
    Flags: TGridCellStyleFlags;
    BackColor: TColor;
    FontColor: TColor;
    FontStyle: TFontStyles;
    Alignment: TAlignment;
    /// <summary>
    ///   Display format of this cell only: overrides the column's <c>DisplayFormat</c>.
    ///   A <c>FormatFloat</c> string for numbers, a <c>FormatDateTime</c> string for dates.
    /// </summary>
    /// <remarks>
    ///   Warning: which way it is interpreted is decided by the column's <c>ColumnType</c> — cells have no type
    ///   of their own. The grid is a table of string values, so reading just one cell of a column as a date would
    ///   disagree with sorting and filtering.
    ///   <para>Warning: setting an empty string together with <c>csfNumberFormat</c> turns formatting off —
    ///   the way to strip the column's format from this cell only.</para>
    /// </remarks>
    NumberFormat: string;

    /// <summary>Whether no item is set.</summary>
    function  IsEmpty: Boolean;
    /// <summary>Clears all settings.</summary>
    procedure Clear;
    /// <summary>Overwrites only the set items with the values of <paramref name="ASource"/>.</summary>
    procedure Merge(const ASource: TGridCellStyle);
  end;

  /// <summary>Kind of conditional formatting rule</summary>
  TGridRuleType = (
    grtCondition,   // The existing value-based (Operator): default, no regression
    grtDataBar,     // bar proportional to the value in TestColumn cells
    grtColorScale,  // min→max gradient on TestColumn cell backgrounds
    grtTopBottom    // highlight the top/bottom N cells of a column
  );

  /// <summary>Conditional formatting comparison operator</summary>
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
  ///   One conditional formatting rule. Evaluates a value of a given column and applies a style to a cell or the whole row.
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
    /// <summary>If True, the style applies to all cells of the row. If False, only the TestColumn cell (default False)</summary>
    property ApplyToRow: Boolean read FApplyToRow write SetApplyToRow default False;
    /// <summary>Background color. Unchanged if clDefault (default clDefault)</summary>
    property BackColor: TColor read FBackColor write SetBackColor default clDefault;
    /// <summary>Whether the rule is active (default True)</summary>
    property Enabled: Boolean read FEnabled write SetEnabled default True;
    /// <summary>Bold (default False)</summary>
    property FontBold: Boolean read FFontBold write SetFontBold default False;
    /// <summary>Font color. Unchanged if clDefault (default clDefault)</summary>
    property FontColor: TColor read FFontColor write SetFontColor default clDefault;
    /// <summary>Italic (default False)</summary>
    property FontItalic: Boolean read FFontItalic write SetFontItalic default False;
    /// <summary>Comparison operator (default gcoEqual)</summary>
    property &Operator: TGridCondOp read FOperator write SetOperator default gcoEqual;
    /// <summary>Index of the column to evaluate (default 0)</summary>
    property TestColumn: Integer read FTestColumn write SetTestColumn default 0;
    /// <summary>Comparison value 1</summary>
    property Value1: string read FValue1 write SetValue1;
    /// <summary>Comparison value 2 (gcoBetween only)</summary>
    property Value2: string read FValue2 write SetValue2;
    /// <summary>Rule kind. grtCondition is the existing value-based behavior (no regression) (default grtCondition)</summary>
    property RuleType: TGridRuleType read FRuleType write SetRuleType default grtCondition;
    /// <summary>Data bar color. With clDefault, the default blue family (default clDefault)</summary>
    property BarColor: TColor read FBarColor write SetBarColor default clDefault;
    /// <summary>Color of the color scale minimum. Light red if clDefault (default clDefault)</summary>
    property ScaleMinColor: TColor read FScaleMinColor write SetScaleMinColor default clDefault;
    /// <summary>Color of the color scale maximum. Light green if clDefault (default clDefault)</summary>
    property ScaleMaxColor: TColor read FScaleMaxColor write SetScaleMaxColor default clDefault;
    /// <summary>Count for Top/Bottom N (default 3)</summary>
    property TopBottomCount: Integer read FTopBottomCount write SetTopBottomCount default 3;
    /// <summary>If True, highlights the bottom N; if False, the top N (default False)</summary>
    property TopBottomLowest: Boolean read FTopBottomLowest write SetTopBottomLowest default False;
  end;

  /// <summary>
  ///   Conditional formatting rule collection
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

    /// <summary>Adds a conditional formatting rule initialized with defaults at the end of the collection and returns it.</summary>
    function Add: TGridStyleRule; overload;
    /// <summary>Adds a rule with the comparison condition and format given (for assembling in code).</summary>
    /// <param name="AOperator">Comparison operator.</param>
    /// <param name="AFontColor">Text color. Not touched if <c>clDefault</c>.</param>
    /// <param name="ABackColor">Background color. Not touched if <c>clDefault</c>.</param>
    /// <returns>The added rule. Set comparison values and target column on the returned value.</returns>
    function Add(AOperator: TGridCondOp; AFontColor: TColor = clDefault;
      ABackColor: TColor = clDefault): TGridStyleRule; overload;

    /// <summary>Accesses a conditional formatting rule of the collection by 0-based index.</summary>
    property Items[AIndex: Integer]: TGridStyleRule read GetItem write SetItem; default;
    /// <summary>A value that rises every time a rule is added, removed or a property changes.</summary>
    /// <remarks>The grid uses it to decide whether to redo the cache of rule statistics (DataBar minimum and maximum, TopBottom boundaries).</remarks>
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
