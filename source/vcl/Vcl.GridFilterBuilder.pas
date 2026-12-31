/// <summary>
///   Condition tree model of the grid filter builder, and the edit dialog.
/// </summary>
/// <remarks>
///   Warning: the model does not know the grid: it receives cell values and column types through callbacks.
///   That way controls without a "row = record" axis, such as a vertical grid or tree list, can use the same tree, and
///   no circular reference with Vcl.Grid arises.
/// </remarks>
unit Vcl.GridFilterBuilder;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  System.Generics.Collections;
{$ENDREGION}

type
  /// <summary>Tree node kind.</summary>
  TFilterNodeKind = (
    fnkGroup,
    fnkCondition
  );

  /// <summary>How a group combines its children.</summary>
  TFilterGroupKind = (
    fgkAnd,
    fgkOr
  );

  /// <summary>Condition operator.</summary>
  TFilterOp = (
    foEqual,
    foNotEqual,
    foGreater,
    foGreaterEqual,
    foLess,
    foLessEqual,
    foContains,
    foNotContains,
    foStartsWith,
    foEndsWith,
    foBetween,
    foIsEmpty,
    foIsNotEmpty
  );

  /// <summary>
  ///   What value a column is compared as; it selects the parsing rules.
  /// </summary>
  /// <remarks>
  ///   Warning: <c>fckNumber</c> and <c>fckDate</c> are separate because of the date fallback. If a numeric
  ///   column were also read as a date, a value such as part number <c>3-5-2024</c> would be mistaken for a date. The
  ///   date fallback is allowed only for <c>fckDate</c>.
  /// </remarks>
  TFilterColumnKind = (
    fckText,
    fckNumber,
    fckDate
  );

  /// <summary>Returns the value of the given column of one row (callback used in evaluation).</summary>
  /// <param name="ACol">Column index.</param>
  TFilterValueProc = reference to function(ACol: Integer): string;
  /// <summary>The value if the given column of one row is a numeric or date field. Saves writing it as text and reading it back.</summary>
  /// <param name="ACol">Column index.</param>
  /// <param name="AValue">The value read.</param>
  /// <returns>False means the text of <c>TFilterValueProc</c> is read.</returns>
  TFilterNumberProc = reference to function(ACol: Integer; out AValue: Double): Boolean;
  /// <summary>The kind of the column (selects the comparison method and value parsing rules).</summary>
  /// <param name="ACol">Column index.</param>
  TFilterColumnKindProc = reference to function(ACol: Integer): TFilterColumnKind;
  /// <summary>Display name of the column (used in the human-readable summary string).</summary>
  /// <param name="ACol">Column index.</param>
  TFilterColumnNameProc = reference to function(ACol: Integer): string;
  /// <summary>Yes/no decision about a column (such as whether it is selectable).</summary>
  /// <param name="ACol">Column index.</param>
  TFilterColumnFlagProc = reference to function(ACol: Integer): Boolean;

  /// <summary>The condition's comparison value read as a number.</summary>
  TFilterReadNumber = record
    IsRead: Boolean;
    IsNumber: Boolean;
    Text: string;
    DecimalPoint: Char;
    Number: Double;
  end;

  /// <summary>Node of the filter condition tree. A group owns its children.</summary>
  TFilterNode = class
  private
    FChildren: TObjectList<TFilterNode>;
    FColIndex: Integer;
    FGroupKind: TFilterGroupKind;
    FKind: TFilterNodeKind;
    FOp: TFilterOp;
    FValue1: string;
    FValue2: string;
    { comparison value read in advance so it is not read again for every row }
    FReads: array[0..1] of TFilterReadNumber;
    { the number to compare in a numeric column (0: Value1, 1: Value2) }
    function  TryGetNumber(AIndex: Integer; out AValue: Double): Boolean;
  public
    constructor Create(AKind: TFilterNodeKind);
    destructor Destroy; override;

    /// <summary>Creates and attaches one child group.</summary>
    /// <param name="AGroupKind">How it combines.</param>
    /// <returns>The added group node.</returns>
    function  AddGroup(AGroupKind: TFilterGroupKind = fgkAnd): TFilterNode;
    /// <summary>Creates and attaches one child condition.</summary>
    /// <param name="ACol">Target column.</param>
    /// <param name="AOp">Operator.</param>
    /// <returns>The added condition node.</returns>
    function  AddCondition(ACol: Integer; AOp: TFilterOp = foEqual): TFilterNode;
    /// <summary>Deep copies this node and all its children.</summary>
    function  Clone: TFilterNode;
    /// <summary>When a column has moved, shifts the column numbers the conditions point to (children included).</summary>
    /// <param name="AFromIndex">Original position of the moved column.</param>
    /// <param name="AToIndex">New position of the moved column.</param>
    procedure MoveColumn(AFromIndex, AToIndex: Integer);
    /// <summary>Overwrites with the content of another node (children included). Existing children are freed.</summary>
    /// <param name="ASource">Node to copy from.</param>
    procedure Assign(ASource: TFilterNode);
    /// <summary>
    ///   Whether this condition is filled in enough to be used in the decision. If the operator needs a value and the
    ///   value is empty, it is considered incomplete and False is returned. A group node is always True.
    /// </summary>
    /// <remarks>
    ///   Warning: a node right after 'add condition' has an empty value. If it counted as a valid condition right
    ///   away, pressing OK before the user filled the value would leave no rows at all. This is the same rule as the
    ///   filter row treating an empty expression as passing (<c>MatchesFilterExpr</c>).
    ///   <c>foIsEmpty</c>/<c>foIsNotEmpty</c> need no value, so they are always complete.
    /// </remarks>
    /// <returns>True if usable in the decision.</returns>
    function  IsComplete: Boolean;
    /// <summary>
    ///   Whether it contains at least one condition usable in the decision (<see cref="IsComplete"/>).
    ///   False if there are only groups or only conditions with empty values.
    /// </summary>
    function  HasConditions: Boolean;
    /// <summary>Whether this node (or a descendant) has a condition on the given column.</summary>
    /// <param name="ACol">Column index to find.</param>
    /// <returns>True if there is at least one.</returns>
    function  UsesColumn(ACol: Integer): Boolean;
    /// <summary>
    ///   Removes all conditions on the given column from this node and its descendants. A group that becomes empty
    ///   because its conditions are gone stays (an empty group passes in evaluation, so the result is unaffected).
    /// </summary>
    /// <param name="ACol">Column index to remove.</param>
    /// <returns>True if at least one was removed.</returns>
    function  RemoveColumn(ACol: Integer): Boolean;

    /// <summary>
    ///   The child nodes. Only group nodes have them — on a condition node it is <c>nil</c>, so check
    ///   <see cref="Kind"/> first. They are owned, so a node removed from here is freed.
    /// </summary>
    property Children: TObjectList<TFilterNode> read FChildren;
    /// <summary>Index of the column the condition looks at. Meaningless on a group node.</summary>
    /// <remarks>
    ///   Warning: this value does not follow when columns are deleted or reordered (the same for the checklist and
    ///   filter row). Out of range, the name lookup gives "(컬럼 미선택)" and the condition is left out of evaluation —
    ///   no exception is raised.
    /// </remarks>
    property ColIndex: Integer read FColIndex write FColIndex;
    /// <summary>How a group node combines its children (AND/OR). Meaningless on a condition node.</summary>
    property GroupKind: TFilterGroupKind read FGroupKind write FGroupKind;
    /// <summary>Node kind. Does not change after creation (switching group and condition means a new node).</summary>
    property Kind: TFilterNodeKind read FKind;
    /// <summary>The condition's operator. An operator that does not suit the column kind counts as passing in evaluation.</summary>
    property Op: TFilterOp read FOp write FOp;
    /// <summary>The condition's comparison value. If empty, it counts as incomplete and is left out of evaluation (<see cref="IsComplete"/>).</summary>
    property Value1: string read FValue1 write FValue1;
    /// <summary>The second value of <c>foBetween</c>. Not used by other operators.</summary>
    property Value2: string read FValue2 write FValue2;
  end;

/// <summary>
///   Decides whether one row passes the tree.
/// </summary>
/// <remarks>
///   Warning: a group with no children passes — the state where the user made only a group and has not added
///   conditions yet must not become a "screen showing nothing".
/// </remarks>
/// <param name="ANode">Node to evaluate. True if nil.</param>
/// <param name="AGetValue">Callback that returns a column value.</param>
/// <param name="AGetColumnKind">Callback that tells the column's kind. If nil, all are treated as <c>fckText</c>.</param>
/// <param name="AGetNumber">Callback that directly gives the value of a numeric/date column. If nil, the text of AGetValue is read.</param>
/// <returns>True if it passes.</returns>
function EvaluateFilterNode(ANode: TFilterNode; const AGetValue: TFilterValueProc;
  const AGetColumnKind: TFilterColumnKindProc; const AGetNumber: TFilterNumberProc = nil): Boolean;

/// <summary>Turns the tree into a JSON string.</summary>
/// <param name="ANode">Root node.</param>
/// <returns>JSON. Empty string if ANode is nil.</returns>
function FilterNodeToJson(ANode: TFilterNode): string;

/// <summary>Turns an operator into the text to show on screen (shared by combo items, tree summary and filter summary panel).</summary>
/// <param name="AOp">Operator.</param>
/// <returns>Display string.</returns>
function FilterOpCaption(AOp: TFilterOp): string;

/// <summary>
///   One-line summary of a node: the combining method for a group, "column operator value" for a condition.
/// </summary>
/// <remarks>
///   Warning: the job of making human-readable summaries is kept in one place, this unit — if the dialog tree
///   and the grid's filter summary panel used different wording, the same condition would look like two.
/// </remarks>
/// <param name="ANode">Node to summarize. Empty string if nil.</param>
/// <param name="AGetColumnName">Callback that returns the column name. If nil or it returns an empty string, "(컬럼 미선택)".</param>
/// <returns>Summary string.</returns>
function DescribeFilterNode(ANode: TFilterNode;
  const AGetColumnName: TFilterColumnNameProc): string;

/// <summary>
///   Makes a one-line summary of the whole tree; nested groups are put in parentheses.
/// </summary>
/// <param name="ANode">Root node. Empty string if nil.</param>
/// <param name="AGetColumnName">Callback that returns the column name.</param>
/// <returns>Summary string. Empty string if there is no condition at all.</returns>
function DescribeFilterTree(ANode: TFilterNode;
  const AGetColumnName: TFilterColumnNameProc): string;

/// <summary>
///   Reads a date for filter comparison. Tries three times: date+time, then date, then ISO.
/// </summary>
/// <remarks>
///   Warning: the grid holds date cells as strings (the app puts them in with <c>FormatDateTime</c>), and the
///   format can go as far as ISO 8601 <c>YYYY-MM-DD HH:NN:SS</c>. Reading only a date fails because of the time tail,
///   and the condition then lets no row pass.
///   Warning: callers must use this fallback only on date columns — used on numeric columns too, a value such
///   as part number <c>3-5-2024</c> is mistaken for a date.
/// </remarks>
/// <param name="AText">Text in a cell or a condition.</param>
/// <param name="AValue">The date read (may include a time).</param>
/// <returns>True if read.</returns>
function TryParseFilterDate(const AText: string; out AValue: TDateTime): Boolean;

/// <summary>Reads a number from a cell or condition for the filter, by the same rule the grid uses to judge a numeric column.</summary>
/// <remarks>
///   Warning: reads with the locale format first, and failing that strips thousands commas and reads with a dot (.)
///   decimal point — the grid judges "1,234.50", or "3.14" in a comma locale, as a numeric column, and if the filter
///   read only by locale those cells would fail every comparison.
/// </remarks>
/// <param name="AText">Text of the cell or condition.</param>
/// <param name="AValue">The number read.</param>
/// <returns>True if read.</returns>
function TryParseFilterNumber(const AText: string; out AValue: Double): Boolean;

/// <summary>Compares two numbers. If they look equal as <c>Double</c>, the written texts are read as decimals and compared to the last digit.</summary>
/// <param name="ALeftText">Text in which the left number is written.</param>
/// <param name="ARightText">Text in which the right number is written.</param>
/// <param name="ALeft">Left number read with <see cref="TryParseFilterNumber"/>.</param>
/// <param name="ARight">Right number read with <see cref="TryParseFilterNumber"/>.</param>
/// <returns>Negative if the left is smaller, 0 if equal, positive if greater.</returns>
function CompareFilterNumbers(const ALeftText, ARightText: string; const ALeft, ARight: Double): Integer;

/// <summary>
///   Builds a tree from JSON. On a format mismatch, returns nil and writes a log.
/// </summary>
/// <param name="AJson">JSON to read.</param>
/// <returns>New root node (owned by the caller). nil on failure.</returns>
function FilterNodeFromJson(const AJson: string): TFilterNode;

resourcestring
  SGridFilterBuilderTreeNotObject = '필터 트리 JSON 최상위가 객체가 아닙니다';
  SGridFilterBuilderTreeNoKind = '필터 트리 JSON 에 노드 종류(kind)가 없습니다';
  SGridFilterBuilderTreeParseFailedFormat = '필터 트리 JSON 파싱 실패: %s (%s)';

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.StrUtils,
  System.Decimals,
  Vcl.GridChangeTracker,
  System.Json,
  System.Lang,
  System.Log;
{$ENDREGION}

{$REGION 'TFilterNode'}

function TFilterNode.TryGetNumber(AIndex: Integer; out AValue: Double): Boolean;
begin
  var LText := if AIndex = 0 then FValue1 else FValue2;
  if not FReads[AIndex].IsRead or (FReads[AIndex].Text <> LText) or
    (FReads[AIndex].DecimalPoint <> FormatSettings.DecimalSeparator) then
  begin
    FReads[AIndex].IsRead := True;
    FReads[AIndex].Text := LText;
    FReads[AIndex].DecimalPoint := FormatSettings.DecimalSeparator;
    FReads[AIndex].IsNumber := TryParseFilterNumber(LText, FReads[AIndex].Number);
  end;

  AValue := FReads[AIndex].Number;
  Result := FReads[AIndex].IsNumber;
end;

constructor TFilterNode.Create(AKind: TFilterNodeKind);
begin
  inherited Create;

  FKind := AKind;
  FColIndex := -1;
  FGroupKind := fgkAnd;
  FOp := foEqual;

  if AKind = fnkGroup then
  begin
    FChildren := TObjectList<TFilterNode>.Create(True);
  end;
end;

destructor TFilterNode.Destroy;
begin
  FreeAndNil(FChildren);

  inherited;
end;

function TFilterNode.AddGroup(AGroupKind: TFilterGroupKind): TFilterNode;
begin
  Result := nil;

  if FKind <> fnkGroup then
  begin
    Exit;
  end;

  Result := TFilterNode.Create(fnkGroup);
  Result.GroupKind := AGroupKind;
  FChildren.Add(Result);
end;

function TFilterNode.AddCondition(ACol: Integer; AOp: TFilterOp): TFilterNode;
begin
  Result := nil;

  if FKind <> fnkGroup then
  begin
    Exit;
  end;

  Result := TFilterNode.Create(fnkCondition);
  Result.ColIndex := ACol;
  Result.Op := AOp;
  FChildren.Add(Result);
end;

function TFilterNode.IsComplete: Boolean;
begin
  if FKind = fnkGroup then
  begin
    Exit(True);
  end;

  { 값이 필요 없는 연산자는 언제나 완성이다. }
  if FOp in [foIsEmpty, foIsNotEmpty] then
  begin
    Exit(True);
  end;

  if Trim(FValue1) = '' then
  begin
    Exit(False);
  end;

  { '사이' 는 두 값이 다 있어야 범위가 된다 — 한쪽만 채운 상태는 아직 조건이 아니다. }
  if FOp = foBetween then
  begin
    Exit(Trim(FValue2) <> '');
  end;

  Result := True;
end;

function TFilterNode.HasConditions: Boolean;
begin
  Result := False;

  if FKind = fnkCondition then
  begin
    { 주의: 값이 비어 있는 조건은 세지 않는다 — 그러지 않으면 '조건 추가' 직후 확인만 눌러도
      아무 행도 안 남는다(사용자 눈에는 그리드가 고장난 것으로 보인다). }
    Exit(IsComplete);
  end;

  { 주의: for-in 이 아니라 인덱스 순회다 — TList<T>.GetEnumerator 는 클래스라 그룹마다 힙
    할당이 난다. 이 함수는 행 루프 밖에서 불리지만 UsesColumn 은 헤더 그리기마다 돈다. }
  for var I := 0 to FChildren.Count - 1 do
  begin
    if FChildren[I].HasConditions then
    begin
      Exit(True);
    end;
  end;
end;

function TFilterNode.UsesColumn(ACol: Integer): Boolean;
begin
  Result := False;

  if FKind = fnkCondition then
  begin
    { 미완성 조건은 아무 행도 거르지 않는다 — 헤더에 필터 표시를 붙이면 거짓말이 된다. }
    Exit((FColIndex = ACol) and IsComplete);
  end;

  for var I := 0 to FChildren.Count - 1 do
  begin
    if FChildren[I].UsesColumn(ACol) then
    begin
      Exit(True);
    end;
  end;
end;

function TFilterNode.RemoveColumn(ACol: Integer): Boolean;
begin
  Result := False;

  if FKind = fnkCondition then
  begin
    Exit;
  end;

  { 주의: 뒤에서 앞으로 훑는다 — 앞에서부터 지우면 인덱스가 밀려 조건 하나를 건너뛴다. }
  for var I := FChildren.Count - 1 downto 0 do
  begin
    var LChild := FChildren[I];

    if (LChild.Kind = fnkCondition) and (LChild.ColIndex = ACol) then
    begin
      FChildren.Delete(I);   { OwnsObjects 라 여기서 해제된다. }
      Result := True;
    end
    else
    if LChild.RemoveColumn(ACol) then
    begin
      Result := True;
    end;
  end;
end;

procedure TFilterNode.Assign(ASource: TFilterNode);
begin
  if not Assigned(ASource) then
  begin
    Exit;
  end;

  { 주의: Kind 는 바꾸지 않는다 — 그룹 노드가 조건이 되면 FChildren 이 nil 인 채 남아
    다음 AddGroup 에서 AV 가 난다. 종류가 다르면 복사하지 않는다. }
  if FKind <> ASource.Kind then
  begin
    Exit;
  end;

  FColIndex := ASource.ColIndex;
  FGroupKind := ASource.GroupKind;
  FOp := ASource.Op;
  FValue1 := ASource.Value1;
  FValue2 := ASource.Value2;

  { 주의: 자식은 먼저 복제해 두고 비운다 — 자기 자신이나 제 자손을 받으면, 먼저 비우는 순간 읽을 원본이 사라졌다
    (자기 자신이면 트리가 통째로 지워지고, 자손이면 해제된 것을 읽었다). }
  if FKind = fnkGroup then
  begin
    var LCopies: TArray<TFilterNode> := nil;
    for var I := 0 to ASource.Children.Count - 1 do
    begin
      LCopies := LCopies + [ASource.Children[I].Clone];
    end;

    FChildren.Clear;
    for var LCopy in LCopies do
    begin
      FChildren.Add(LCopy);
    end;
  end;
end;

procedure TFilterNode.MoveColumn(AFromIndex, AToIndex: Integer);
begin
  if FKind = fnkCondition then
  begin
    FColIndex := MovedColumnIndex(FColIndex, AFromIndex, AToIndex);
  end;

  if Assigned(FChildren) then
  begin
    for var LChild in FChildren do
    begin
      LChild.MoveColumn(AFromIndex, AToIndex);
    end;
  end;
end;

function TFilterNode.Clone: TFilterNode;
begin
  Result := TFilterNode.Create(FKind);
  Result.Assign(Self);
end;

{$ENDREGION}

function EvaluateFilterNode(ANode: TFilterNode; const AGetValue: TFilterValueProc;
  const AGetColumnKind: TFilterColumnKindProc; const AGetNumber: TFilterNumberProc): Boolean;

  { 주의: 중첩 파라미터 이름을 ACond 로 둔다 — ANode 로 두면 바깥 파라미터를 가려(shadow) 어느
    노드를 보고 있는지 읽는 사람이 헷갈린다. }
  function CompareCell(ACond: TFilterNode): Boolean;

    { 숫자로 못 읽으면 날짜로 한 번 더 본다 — 그리드는 날짜 셀을 문자열로 들고 있다.
      셀·조건 값 양쪽이 이 함수 하나를 같이 쓰므로 규칙이 어긋날 일이 없다.
      주의: 날짜 폴백은 fckDate 에서만이다 — 숫자 컬럼까지 태우면 품번 '3-5-2024' 가 날짜로 읽힌다. }
    function TryReadNumeric(const AInput: string; AKind: TFilterColumnKind;
      out AValue: Double): Boolean;
    begin
      { 주의: 날짜 열은 날짜로 먼저 읽는다 — 수로 먼저 읽으면 「> 2024」 가 날짜 일련번호 2024(1905년)로 읽혀 거의
        모든 행이 통과했다. }
      var LDate: TDateTime := 0;
      if (AKind = fckDate) and TryParseFilterDate(AInput, LDate) then
      begin
        AValue := LDate;
        Exit(True);
      end;

      if TryParseFilterNumber(AInput, AValue) then
      begin
        Exit(True);
      end;

      Result := False;

      if AKind <> fckDate then
      begin
        Exit;
      end;

      Result := TryParseFilterDate(AInput, LDate);

      if Result then
      begin
        AValue := LDate;
      end;
    end;

    function TryReadCondition(AIndex: Integer; AKind: TFilterColumnKind; out AValue: Double): Boolean;
    begin
      Result := if AKind = fckNumber then ACond.TryGetNumber(AIndex, AValue)
        else TryReadNumeric(if AIndex = 0 then ACond.Value1 else ACond.Value2, AKind, AValue);
    end;

  begin
    var LKind := fckText;

    if Assigned(AGetColumnKind) then
    begin
      LKind := AGetColumnKind(ACond.ColIndex);
    end;

    { 값을 바로 읽었으면 글은 Double 로 가려지지 않을 때만 짓는다 }
    var LCell: Double := 0;
    var LHasValue := (LKind <> fckText) and not (ACond.Op in [foIsEmpty, foIsNotEmpty]) and Assigned(AGetNumber) and
      AGetNumber(ACond.ColIndex, LCell);
    var LText := if LHasValue then '' else AGetValue(ACond.ColIndex);

    { 빈값 판정은 타입과 무관하다. }
    case ACond.Op of
      foIsEmpty:
        Exit(Trim(LText) = '');

      foIsNotEmpty:
        Exit(Trim(LText) <> '');
    end;

    if LKind in [fckNumber, fckDate] then
    begin
      var LV1: Double := 0;

      { 주의: 셀을 숫자로 못 읽어도 '같지 않다'는 참이다 — 빈 셀이 섞인 숫자 컬럼에 ≠ 를 걸면
        그 행들이야말로 조건을 만족한다. 무조건 False 로 떨구면 답이 틀린다.
        (그리드 필터 행의 MatchesFilterExpr 과 같은 규칙 — 두 필터가 같은 답을 내야 한다.) }
      var LCellOk := LHasValue or TryReadNumeric(LText, LKind, LCell);

      if not LCellOk and (ACond.Op <> foNotEqual) then
      begin
        Exit(False);
      end;

      if ACond.Op = foBetween then
      begin
        var LV2: Double := 0;

        if not TryReadCondition(0, LKind, LV1) or
          not TryReadCondition(1, LKind, LV2) then
        begin
          Exit(False);
        end;

        { 주의: 두 값의 순서를 정규화한다 — 거꾸로 넣었다고 아무것도 안 나오면 원인을 알 수 없다. }
        var LLo := System.Math.Min(LV1, LV2);
        var LHi := System.Math.Max(LV1, LV2);

        if LKind = fckNumber then
        begin
          if LHasValue and (SameValue(LCell, LLo) or SameValue(LCell, LHi)) then
          begin
            LText := AGetValue(ACond.ColIndex);
          end;

          var LLoText := if LV1 <= LV2 then ACond.Value1 else ACond.Value2;
          var LHiText := if LV1 <= LV2 then ACond.Value2 else ACond.Value1;
          Exit((CompareFilterNumbers(LText, LLoText, LCell, LLo) >= 0) and
            (CompareFilterNumbers(LText, LHiText, LCell, LHi) <= 0));
        end;

        { 상한이 시각 없는 날짜면 그날 끝까지 포함한다(아래 foEqual 과 같은 규칙). }
        if (LKind = fckDate) and SameValue(Frac(LHi), 0) then
        begin
          Exit((LCell >= LLo) and (LCell < LHi + 1));
        end;

        Exit((LCell >= LLo) and (LCell <= LHi));
      end;

      if not TryReadCondition(0, LKind, LV1) then
      begin
        Exit(False);
      end;

      { 조건 값은 읽혔는데 셀을 못 읽었다면 여기 오는 연산자는 foNotEqual 뿐이다 — 참. }
      if not LCellOk then
      begin
        Exit(True);
      end;

      if LKind = fckNumber then
      begin
        if LHasValue and SameValue(LCell, LV1) then
        begin
          LText := AGetValue(ACond.ColIndex);
        end;

        var LOrder := CompareFilterNumbers(LText, ACond.Value1, LCell, LV1);
        case ACond.Op of
          foEqual: Result := LOrder = 0;
          foNotEqual: Result := LOrder <> 0;
          foGreater: Result := LOrder > 0;
          foGreaterEqual: Result := LOrder >= 0;
          foLess: Result := LOrder < 0;
          foLessEqual: Result := LOrder <= 0;
        else
          { 숫자 컬럼에 문자열 연산자가 들어온 경우 — UI 가 막지만 JSON 으로는 들어올 수 있다. }
          Result := True;
        end;

        Exit;
      end;

      { 주의: 날짜 셀에 시각이 붙어 있으면 '=' 를 값 일치로 보면 안 된다. 그리드는 ctDate 를
        'yyyy-mm-dd hh:nn:ss' 로 들고 있어 날짜만 준 조건이 45514.0 과 45514.54 를 견주게 되고
        그날 행이 하나도 안 걸린다. 조건 값에 시각이 없으면 그날 하루 전체를 뜻하는 것으로 본다.
        (그리드 필터 행의 MatchesFilterExpr 과 같은 규칙 — 두 필터가 같은 답을 내야 한다.) }
      var LDayWide := (LKind = fckDate) and SameValue(Frac(LV1), 0);

      case ACond.Op of
        foEqual:
          if LDayWide then
          begin
            Result := (LCell >= LV1) and (LCell < LV1 + 1);
          end
          else
          begin
            Result := SameValue(LCell, LV1);
          end;

        foNotEqual:
          if LDayWide then
          begin
            Result := (LCell < LV1) or (LCell >= LV1 + 1);
          end
          else
          begin
            Result := not SameValue(LCell, LV1);
          end;

        foGreater:
          // 시각 없는 날짜보다 「뒤」는 그날이 끝난 뒤다(그리드 필터 행과 같은 규칙).
          if LDayWide then
          begin
            Result := LCell >= LV1 + 1;
          end
          else
          begin
            Result := LCell > LV1;
          end;

        foGreaterEqual:
          Result := LCell >= LV1;

        foLess:
          Result := LCell < LV1;

        foLessEqual:
          if LDayWide then
          begin
            Result := LCell < LV1 + 1;
          end
          else
          begin
            Result := LCell <= LV1;
          end;
      else
        { 숫자 컬럼에 문자열 연산자가 들어온 경우 — UI 가 막지만 JSON 으로는 들어올 수 있다. }
        Result := True;
      end;

      Exit;
    end;

    { 문자열 비교 — 대소문자 무시(그리드의 다른 필터와 같은 기준).
      주의: 같다·크다도 사용자 로캘로 접는다 — 포함·시작·끝(ContainsText 등)은 이미 그런데 SameText·CompareText 는
      ASCII 만 접어, 「Москва」 가 「москва」 를 포함은 하는데 같지는 않았다. }
    case ACond.Op of
      foEqual:
        Result := SameText(LText, ACond.Value1, loUserLocale);

      foNotEqual:
        Result := not SameText(LText, ACond.Value1, loUserLocale);

      foContains:
        Result := ContainsText(LText, ACond.Value1);

      foNotContains:
        Result := not ContainsText(LText, ACond.Value1);

      foStartsWith:
        Result := StartsText(ACond.Value1, LText);

      foEndsWith:
        Result := EndsText(ACond.Value1, LText);

      foBetween:
        begin
          var LLo := ACond.Value1;
          var LHi := ACond.Value2;

          if AnsiCompareText(LLo, LHi) > 0 then
          begin
            LLo := ACond.Value2;
            LHi := ACond.Value1;
          end;

          Result := (AnsiCompareText(LText, LLo) >= 0) and (AnsiCompareText(LText, LHi) <= 0);
        end;

      foGreater:
        Result := AnsiCompareText(LText, ACond.Value1) > 0;

      foGreaterEqual:
        Result := AnsiCompareText(LText, ACond.Value1) >= 0;

      foLess:
        Result := AnsiCompareText(LText, ACond.Value1) < 0;

      foLessEqual:
        Result := AnsiCompareText(LText, ACond.Value1) <= 0;
    else
      Result := True;
    end;
  end;

begin
  Result := True;

  if not Assigned(ANode) then
  begin
    Exit;
  end;

  if ANode.Kind = fnkCondition then
  begin
    { 값이 안 채워진 조건은 아직 조건이 아니다 — 통과시킨다(필터 행의 빈 조건식과 같다). }
    if not ANode.IsComplete then
    begin
      Exit;
    end;

    Exit(CompareCell(ANode));
  end;

  { 자식이 없는 그룹은 통과다. }
  if ANode.Children.Count = 0 then
  begin
    Exit;
  end;

  if ANode.GroupKind = fgkAnd then
  begin
    { 주의: 인덱스 순회다 — 이 함수는 행마다 도는 핫패스라 for-in 의 열거자 힙 할당이 그룹 수만큼 쌓인다. }
    for var I := 0 to ANode.Children.Count - 1 do
    begin
      if not EvaluateFilterNode(ANode.Children[I], AGetValue, AGetColumnKind, AGetNumber) then
      begin
        Exit(False);
      end;
    end;

    Exit(True);
  end;

  { 주의: OR 에서는 미완성 자식을 "통과"로 세면 안 된다 — 하나만 비어 있어도 그룹 전체가 늘
    참이 되어 나머지 조건이 통째로 무력해진다. AND 와 달리 건너뛴다. }
  var LConsidered := False;
  for var I := 0 to ANode.Children.Count - 1 do
  begin
    if not ANode.Children[I].HasConditions then
    begin
      Continue;
    end;

    LConsidered := True;

    if EvaluateFilterNode(ANode.Children[I], AGetValue, AGetColumnKind, AGetNumber) then
    begin
      Exit(True);
    end;
  end;

  { 셀 수 있는 자식이 하나도 없었으면 빈 그룹과 같다 — 통과. }
  Result := not LConsidered;
end;

function FilterNodeFromJson(const AJson: string): TFilterNode;

  function ReadNode(ASource: TJsonObject): TFilterNode;
  begin
    Result := nil;

    { 주의: children 배열에 JSON null 이 섞이면 O[I] 가 예외 없이 nil 을 돌려준다 — 여기서
      막지 않으면 아래 Contains 호출에서 AV 다. }
    if not Assigned(ASource) then
    begin
      Exit;
    end;

    { 주의: Contains 로 먼저 본다 — JsonDataObjects 는 없는 키를 읽으면 0 을 돌려주므로,
      'kind' 가 아예 없는 객체도 fnkGroup(0)으로 통과해 버린다. }
    if not ASource.Contains('kind') then
    begin
      Exit;
    end;

    var LKindVal := ASource.I['kind'];

    if (LKindVal < Ord(Low(TFilterNodeKind))) or (LKindVal > Ord(High(TFilterNodeKind))) then
    begin
      Exit;
    end;

    var LKind := TFilterNodeKind(LKindVal);
    Result := TFilterNode.Create(LKind);
    try
      if LKind = fnkGroup then
      begin
        var LGroup := ASource.I['group'];

        if (LGroup >= Ord(Low(TFilterGroupKind))) and (LGroup <= Ord(High(TFilterGroupKind))) then
        begin
          Result.GroupKind := TFilterGroupKind(LGroup);
        end;

        if ASource.Contains('children') then
        begin
          var LChildren := ASource.A['children'];

          for var I := 0 to LChildren.Count - 1 do
          begin
            var LChild := ReadNode(LChildren.O[I]);

            if Assigned(LChild) then
            begin
              Result.Children.Add(LChild);
            end;
          end;
        end;

        Exit;
      end;

      { 주의: 'col' 이 없으면 0 이 돌아오는데, 모델의 "미설정" 값은 -1 이다(Create 참조).
        가드가 없으면 구버전 저장본이 "컬럼 미선택"이 아니라 0번 컬럼으로 조용히 해석된다. }
      if ASource.Contains('col') then
      begin
        Result.ColIndex := ASource.I['col'];
      end;

      var LOp := ASource.I['op'];

      if (LOp >= Ord(Low(TFilterOp))) and (LOp <= Ord(High(TFilterOp))) then
      begin
        Result.Op := TFilterOp(LOp);
      end;

      Result.Value1 := ASource.S['v1'];
      Result.Value2 := ASource.S['v2'];
    except
      { 주의: 자기 프레임이 만든 것은 자기가 치운다 — 바깥의 FilterNodeFromJson 이 잡아 봐야
        Result := ReadNode(...) 대입이 예외로 끊겨 이 객체에 닿을 수 없다(고아가 된다).
        이미 Children 에 붙은 자식들은 TObjectList 소유라 이 해제로 함께 정리된다. }
      FreeAndNil(Result);

      raise;
    end;
  end;

begin
  Result := nil;

  if Trim(AJson) = '' then
  begin
    Exit;
  end;

  { 주의: Parse 뿐 아니라 ReadNode 재귀까지 한 try 안에 둔다 — 자식 노드 안쪽에서 나는 형식
    오류(kind 가 숫자가 아님·children 이 배열이 아님 등)도 이 함수의 계약대로 예외를
    삼키고 nil 을 돌려줘야 하기 때문이다. }
  var LRoot: TJsonObject := nil;
  try
    try
      { 주의: Parse 는 형식이 어긋나면 예외를 던진다 — 여기서 잡아 로그로 바꾼다. 예외를 그대로
        올려 보내지 않는 것은 LoadLayout 과 같은 관행이다(저장본이 낡았다고 앱이 죽으면 안 된다). }
      LRoot := TJsonObject.Parse(AJson) as TJsonObject;

      if not Assigned(LRoot) then
      begin
        TLog.Instance.Warn(SRes(@SGridFilterBuilderTreeNotObject), 'GRID');

        Exit;
      end;

      Result := ReadNode(LRoot);

      if not Assigned(Result) then
      begin
        TLog.Instance.Warn(SRes(@SGridFilterBuilderTreeNoKind), 'GRID');
      end;
    except
      on E: Exception do
      begin
        { 주의: 만들다 만 트리를 버린다 — 여기서 놓치면 누수다. }
        FreeAndNil(Result);
        TLog.Instance.Warn(SRes(@SGridFilterBuilderTreeParseFailedFormat, [E.Message, E.ClassName]), 'GRID');
      end;
    end;
  finally
    LRoot.Free;
  end;
end;

function TryParseFilterNumber(const AText: string; out AValue: Double): Boolean;
begin
  Result := TryReadNumber(AText, AValue);
end;

function CompareNumberTexts(const ALeftText, ARightText: string): Integer;
begin
  Result := 0;
  var LLeft, LRight: TDecimal;
  if (ALeftText <> ARightText) and TryReadNumber(ALeftText, LLeft) and TryReadNumber(ARightText, LRight) then
  begin
    Result := TDecimal.Compare(LLeft, LRight);
  end;
end;

{ 행마다 도는 핫패스다 — 십진수 지역 변수(처음과 끝의 정리가 따른다)는 필요할 때만 부르는 위 함수에 둔다 }
function CompareFilterNumbers(const ALeftText, ARightText: string; const ALeft, ARight: Double): Integer;
begin
  Result := if SameValue(ALeft, ARight) then CompareNumberTexts(ALeftText, ARightText) else if ALeft < ARight then -1 else 1;
end;

function TryParseFilterDate(const AText: string; out AValue: TDateTime): Boolean;
begin
  AValue := 0;

  var LText := Trim(AText);

  if LText = '' then
  begin
    Exit(False);
  end;

  { 주의: 날짜+시각을 먼저 본다 — 그리드의 ctDate 셀은 'YYYY-MM-DD HH:NN:SS' 로 들어오는데
    날짜만 읽으려 하면 시각 꼬리 때문에 통째로 실패한다. }
  if TryStrToDateTime(LText, AValue) then
  begin
    Exit(True);
  end;

  { 그다음 로케일 날짜 — 사용자가 화면에서 보는 대로 친 경우다. }
  if TryStrToDate(LText, AValue) then
  begin
    Exit(True);
  end;

  { 마지막으로 ISO — 앱이 저장용으로 흔히 쓰는 형식이고, 로케일이 'yyyy-mm-dd' 가 아닌
    환경에서는 위 두 단계가 모두 실패한다. }
  var LFmt := TFormatSettings.Invariant;
  LFmt.ShortDateFormat := 'yyyy-mm-dd';
  LFmt.DateSeparator := '-';
  LFmt.TimeSeparator := ':';

  if TryStrToDateTime(LText, AValue, LFmt) then
  begin
    Exit(True);
  end;

  Result := TryStrToDate(LText, AValue, LFmt);
end;

function FilterOpCaption(AOp: TFilterOp): string;
begin
  case AOp of
    foEqual:
      begin
        Result := '=';
      end;
    foNotEqual:
      begin
        Result := '≠';
      end;
    foGreater:
      begin
        Result := '>';
      end;
    foGreaterEqual:
      begin
        Result := '≥';
      end;
    foLess:
      begin
        Result := '<';
      end;
    foLessEqual:
      begin
        Result := '≤';
      end;
    foContains:
      begin
        Result := SLangDef('grid.filterop.contains', '포함');
      end;
    foNotContains:
      begin
        Result := SLangDef('grid.filterop.notcontains', '포함 안 함');
      end;
    foStartsWith:
      begin
        Result := SLangDef('grid.filterop.startswith', '시작');
      end;
    foEndsWith:
      begin
        Result := SLangDef('grid.filterop.endswith', '끝');
      end;
    foBetween:
      begin
        Result := SLangDef('grid.filterop.between', '사이');
      end;
    foIsEmpty:
      begin
        Result := SLangDef('grid.filterop.isempty', '비어 있음');
      end;
    foIsNotEmpty:
      begin
        Result := SLangDef('grid.filterop.isnotempty', '비어 있지 않음');
      end;
  else
    begin
      Result := '';
    end;
  end;
end;

function DescribeFilterNode(ANode: TFilterNode;
  const AGetColumnName: TFilterColumnNameProc): string;
begin
  Result := '';

  if not Assigned(ANode) then
  begin
    Exit;
  end;

  if ANode.Kind = fnkGroup then
  begin
    if ANode.GroupKind = fgkAnd then
    begin
      Result := SLangDef('grid.filtergroup.and', '모두 만족(AND)');
    end
    else
    begin
      Result := SLangDef('grid.filtergroup.or', '하나라도 만족(OR)');
    end;

    Exit;
  end;

  var LName := '';

  if Assigned(AGetColumnName) then
  begin
    LName := AGetColumnName(ANode.ColIndex);
  end;

  if LName = '' then
  begin
    LName := SLangDef('grid.filterbuilder.nocolumn', '(열 미선택)');
  end;

  Result := LName + ' ' + FilterOpCaption(ANode.Op);

  case ANode.Op of
    foBetween:
      begin
        Result := Result + ' ' + ANode.Value1 + ' ~ ' + ANode.Value2;
      end;
    foIsEmpty,
    foIsNotEmpty:
      begin
        { 빈값 연산자는 값을 붙이지 않는다. }
      end;
  else
    begin
      Result := Result + ' ' + ANode.Value1;
    end;
  end;
end;

function DescribeFilterTree(ANode: TFilterNode;
  const AGetColumnName: TFilterColumnNameProc): string;

  function Describe(ASource: TFilterNode; ATop: Boolean): string;
  begin
    Result := '';

    if not Assigned(ASource) then
    begin
      Exit;
    end;

    if ASource.Kind = fnkCondition then
    begin
      { 값이 안 채워진 조건은 판정에 쓰이지 않는다 — 요약에 넣으면 걸리지도 않은 조건이
        걸린 것처럼 보인다. }
      if not ASource.IsComplete then
      begin
        Exit;
      end;

      Exit(DescribeFilterNode(ASource, AGetColumnName));
    end;

    var LSep := ' AND ';

    if ASource.GroupKind = fgkOr then
    begin
      LSep := ' OR ';
    end;

    { 주의: 괄호는 실제로 적힌 항목 수로 판단한다 — Children.Count 로 세면 요약에서 빠진 빈
      그룹·미완성 조건까지 세어 항목 하나짜리 그룹이 (A) 로 나온다. }
    var LCount := 0;
    for var I := 0 to ASource.Children.Count - 1 do
    begin
      var LText := Describe(ASource.Children[I], False);

      { 조건이 하나도 없는 빈 그룹은 요약에 넣지 않는다 — 평가에서도 통과라 아무 뜻이 없다. }
      if LText = '' then
      begin
        Continue;
      end;

      if Result <> '' then
      begin
        Result := Result + LSep;
      end;

      Result := Result + LText;
      Inc(LCount);
    end;

    { 중첩 그룹만 괄호로 묶는다 — 루트까지 묶으면 요약이 늘 괄호로 시작한다. }
    if not ATop and (LCount > 1) then
    begin
      Result := '(' + Result + ')';
    end;
  end;

begin
  Result := Describe(ANode, True);
end;

function FilterNodeToJson(ANode: TFilterNode): string;

  { 주의: 대상 객체를 받아 채운다 — AddObject 가 만든 객체는 배열이 소유하므로, 새로 만들어
    돌려주는 방식이면 소유권이 갈린다(Vcl.Dock.Layout.WriteNode 와 같은 모양). }
  procedure WriteNode(ASource: TFilterNode; ATarget: TJsonObject);
  begin
    ATarget.I['kind'] := Ord(ASource.Kind);

    if ASource.Kind = fnkGroup then
    begin
      ATarget.I['group'] := Ord(ASource.GroupKind);

      var LChildren := ATarget.A['children'];

      for var I := 0 to ASource.Children.Count - 1 do
      begin
        WriteNode(ASource.Children[I], LChildren.AddObject);
      end;

      Exit;
    end;

    ATarget.I['col'] := ASource.ColIndex;
    ATarget.I['op'] := Ord(ASource.Op);
    ATarget.S['v1'] := ASource.Value1;
    ATarget.S['v2'] := ASource.Value2;
  end;

begin
  Result := '';

  if not Assigned(ANode) then
  begin
    Exit;
  end;

  var LRoot := TJsonObject.Create;
  try
    WriteNode(ANode, LRoot);
    Result := LRoot.ToJSON;
  finally
    LRoot.Free;
  end;
end;

var
  GridFilterBuilderResStrings: array[0..2] of TResStringItem;

initialization
  GridFilterBuilderResStrings[0].Res := @SGridFilterBuilderTreeNotObject; GridFilterBuilderResStrings[0].Name := 'SGridFilterBuilderTreeNotObject';
  GridFilterBuilderResStrings[1].Res := @SGridFilterBuilderTreeNoKind; GridFilterBuilderResStrings[1].Name := 'SGridFilterBuilderTreeNoKind';
  GridFilterBuilderResStrings[2].Res := @SGridFilterBuilderTreeParseFailedFormat; GridFilterBuilderResStrings[2].Name := 'SGridFilterBuilderTreeParseFailedFormat';
  RegisterLangStrings('Vcl.GridFilterBuilder', GridFilterBuilderResStrings);

finalization
  UnregisterLangStrings(GridFilterBuilderResStrings);

end.
