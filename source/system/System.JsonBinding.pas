/// <summary>
///   JSON 배열(REST 응답)을 <c>TDataSet</c> <b>없이</b> data-aware 컨트롤에 직결하는 소스.
/// </summary>
/// <remarks>
///   주의: <b>이 유닛이 계약의 시험대다.</b> <c>IFieldBinding</c>/<c>IDataCursor</c> 가 정말
///   소스 중립이라면, 여기서 <c>Data.DB</c> 를 한 줄도 쓰지 않고 컨트롤을 붙일 수 있어야
///   한다. 실제로 이 유닛은 FBCore 소속이라 <c>dbrtl</c>/<c>vcldb</c> 를 아예 못 본다 —
///   컴파일이 곧 증명이다.
///
///   <para>주의: <c>TJsonDataSet</c>(JSON → TDataSet 어댑터)과 목적이 다르다. 그쪽은 JSON 을
///   <b>데이터셋인 척</b> 만들어 모든 기존 코드가 쓰게 한다(범용성). 이쪽은 중간 변환 없이
///   <b>DOM 을 그대로</b> 읽는다(가벼움). 둘은 대체 관계가 아니라 선택지다.</para>
///
///   <para>다루는 모양은 <b>객체의 배열</b>이다 — <c>[{"id":1,...},{"id":2,...}]</c>.
///   REST 목록 응답의 표준 모양이고, 그 밖의 모양은 호출측이 먼저 이 모양으로 꺼내야 한다.</para>
/// </remarks>
unit System.JsonBinding;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Variants,
  System.NetEncoding,
  System.DataBinding,
  System.Json;
{$ENDREGION}

type
  TJsonSource = class;

  /// <summary>
  ///   <see cref="TJsonSource"/> 의 필드 하나에 대한 바인딩.
  /// </summary>
  /// <remarks>
  ///   소스를 <b>소유하지 않는다</b> — 소스가 먼저 사라지면 이 객체는 미바인딩으로 동작한다.
  ///   소유했다면 컨트롤이 붙잡고 있는 동안 소스가 해제되지 않아 수명이 뒤엉킨다.
  ///
  ///   <para>주의: 대상 레코드는 <b>둘 중 하나</b>다 — <c>FRecNo &lt; 0</c> 이면 소스의 현재
  ///   레코드를 <b>따라다니고</b>(단일 값 컨트롤), 0 이상이면 그 행에 <b>고정</b>된다
  ///   (그리드 셀). 따라다니는 바인딩을 그리드에 쓰면 커서가 움직일 때마다 편집 대상이
  ///   바뀐다.</para>
  /// </remarks>
  TJsonFieldBinding = class(TInterfacedObject, IFieldBinding)
  private
    [Weak] FSource: TJsonSource;
    FFieldName: string;
    /// <summary>고정 행 번호. 음수면 소스의 현재 레코드를 따라간다.</summary>
    FRecNo: Integer;
    FEditing: Boolean;
    /// <summary>편집 중 사용자가 친 값. 커밋 전까지 DOM 에 쓰지 않는다.</summary>
    FPending: string;
    FPendingValid: Boolean;
    /// <summary>이 바인딩이 다루는 레코드 객체. 없으면 nil.</summary>
    function  TargetObject: TJsonObject;
  public
    /// <summary>바인딩을 만든다.</summary>
    /// <param name="ASource">대상 소스. <b>소유하지 않는다.</b></param>
    /// <param name="AFieldName">바인딩할 필드(JSON 속성)명.</param>
    /// <param name="ARecNo">고정할 0-based 행. 음수면 현재 레코드를 따라간다.</param>
    constructor Create(ASource: TJsonSource; const AFieldName: string;
      ARecNo: Integer = -1);
    destructor Destroy; override;

    { IFieldBinding }
    /// <summary>소스와 대상 레코드가 있고, 비어 있지 않은 속성명이 필드 스키마에 등록돼 있으면 True 다.</summary>
    function  IsBound: Boolean;
    /// <summary>바인딩을 만들 때 지정한 JSON 속성명을 돌려준다.</summary>
    function  FieldName: string;
    /// <summary>소스 스키마에서 이 속성의 필드 정보를 돌려준다. 등록된 필드를 찾지 못하면 기본값.</summary>
    function  FieldInfo: TFieldInfo;
    /// <summary>편집 중 보류한 문자열이 있으면 그 값을, 그 외에는 대상 레코드의 속성 값을 문자열로 돌려준다.</summary>
    function  GetText: string;
    /// <summary>수정할 수 있으면 대상 속성에 값을 쓴다. 편집 중이면 커밋까지 보류한다.</summary>
    /// <remarks>주의: 기존 정수·실수·불리언 타입으로 변환할 수 없는 입력은 JSON 문자열로 저장된다.</remarks>
    procedure SetText(const AValue: string);
    /// <summary>대상 레코드에 이 속성이 없거나 저장된 값이 JSON null 이면 True 다.</summary>
    function  IsNull: Boolean;
    /// <summary>수정할 수 있으면 대상 레코드에서 JSON 속성을 즉시 제거하고 소스 관측자에게 알린다.</summary>
    procedure Clear;
    /// <summary>대상 레코드에 저장된 속성 값을 Int64 로 읽는다. 속성이 없으면 0.</summary>
    function  GetAsInteger: Int64;
    /// <summary>수정할 수 있으면 대상 레코드에 정수를 즉시 쓰고 소스 관측자에게 알린다.</summary>
    procedure SetAsInteger(const AValue: Int64);
    /// <summary>대상 레코드에 저장된 속성 값을 Double 로 읽는다. 속성이 없으면 0.</summary>
    function  GetAsFloat: Double;
    /// <summary>수정할 수 있으면 대상 레코드에 실수를 즉시 쓰고 소스 관측자에게 알린다.</summary>
    procedure SetAsFloat(const AValue: Double);
    /// <summary>대상 레코드에 저장된 속성 값을 불리언으로 읽는다. 속성이 없으면 False.</summary>
    function  GetAsBoolean: Boolean;
    /// <summary>수정할 수 있으면 대상 레코드에 불리언을 즉시 쓰고 소스 관측자에게 알린다.</summary>
    procedure SetAsBoolean(const AValue: Boolean);
    /// <summary>대상 레코드에 저장된 속성 값을 TDateTime 으로 읽는다. 속성이 없으면 0.</summary>
    function  GetAsDateTime: TDateTime;
    /// <summary>수정할 수 있으면 대상 레코드에 날짜·시각을 즉시 쓰고 소스 관측자에게 알린다.</summary>
    procedure SetAsDateTime(const AValue: TDateTime);
    /// <summary>대상 레코드의 속성 값을 문자열로 읽어 Base64 디코딩한다. 빈 문자열이거나 디코딩에 실패하면 nil.</summary>
    function  GetAsBytes: TBytes;
    /// <summary>수정할 수 있으면 바이트를 Base64 로 인코딩해 소스의 텍스트 쓰기 경로로 즉시 반영한다.</summary>
    procedure SetAsBytes(const AValue: TBytes);
    /// <summary>대상 레코드와 필드에 바인딩되어 있고 소스가 <c>dcEdit</c> 를 지원하면 True 다.</summary>
    function  CanModify: Boolean;
    /// <summary>수정할 수 있으면 이 바인딩의 편집 상태를 켜고 True 를 돌려준다. 이미 편집 중이면 소스의 편집 수를 유지한다.</summary>
    function  BeginEdit: Boolean;
    /// <summary>아무 동작도 하지 않는다. 보류된 텍스트가 있으면 커밋할 값으로 취급한다.</summary>
    procedure MarkModified;
    /// <summary>이 바인딩에서 시작한 편집이 진행 중이면 True 다.</summary>
    function  IsEditing: Boolean;
    /// <summary>편집 중이면 수정 가능한 보류 값을 대상 속성에 쓰고 편집 상태와 버퍼를 비운다.</summary>
    /// <remarks>주의: 현재 레코드를 따라가는 바인딩은 커서를 옮긴 뒤 커밋하면 이동한 행에 값을 쓴다.</remarks>
    procedure CommitRecord;
    /// <summary>소스가 지원하는 데이터 작업을 돌려준다. 소스가 없으면 빈 집합.</summary>
    function  Capabilities: TDataCapabilities;
    { 관측은 소스가 관리한다 — 필드 바인딩은 위임만 한다. 레코드 이동은 모든 필드에
      영향을 주므로 관측 대상이 필드가 아니라 소스인 것이 맞다. }
    /// <summary>값·위치 변화를 받을 관측자를 소스에 등록한다. 소스가 없으면 무시한다.</summary>
    procedure AddObserver(const AObserver: IDataObserver);
    /// <summary>소스에서 값·위치 변화 관측자를 해제한다. 소스가 없으면 무시한다.</summary>
    procedure RemoveObserver(const AObserver: IDataObserver);
  end;

  /// <summary>
  ///   JSON 객체 배열 위의 커서. 레코드 이동과 필드 값 접근을 제공합니다.
  /// </summary>
  TJsonSource = class(TInterfacedObject, IDataCursor)
  private
    FArray: TJsonArray;
    FOwnsArray: Boolean;
    FRecNo: Integer;
    FFields: TArray<TFieldInfo>;
    FReadOnly: Boolean;
    FObservers: TArray<IDataObserver>;
    /// <summary>편집 중인 필드 바인딩 수. <c>State</c> 가 이것으로 답한다.</summary>
    FEditingCount: Integer;
    /// <summary>등록된 관측자 모두에게 변화를 알린다.</summary>
    procedure NotifyObservers;
    /// <summary>첫 레코드의 키 목록으로 필드 스키마를 만든다.</summary>
    procedure BuildFields;
    /// <summary>현재 레코드 객체. 없으면 nil.</summary>
    function  CurrentObject: TJsonObject;
    /// <summary>필드 바인딩이 편집을 시작·종료할 때 부른다(같은 유닛 내부용).</summary>
    /// <param name="ABegin">True 면 시작, False 면 종료.</param>
    procedure NoteFieldEditing(ABegin: Boolean);
  public
    /// <summary>
    ///   JSON 문자열을 파싱해 소스를 만듭니다.
    /// </summary>
    /// <param name="AJson">객체의 배열 형태 JSON.</param>
    /// <param name="AReadOnly">True 면 편집 능력을 광고하지 않습니다.</param>
    /// <exception cref="EJsonParserException">JSON 이 잘못된 경우.</exception>
    constructor Create(const AJson: string; AReadOnly: Boolean = False); overload;

    /// <summary>
    ///   이미 있는 배열 위에 소스를 만듭니다.
    /// </summary>
    /// <param name="AArray">대상 배열.</param>
    /// <param name="AOwnsArray">True 면 이 객체가 배열을 해제합니다.</param>
    /// <param name="AReadOnly">True 면 편집 능력을 광고하지 않습니다.</param>
    constructor Create(AArray: TJsonArray; AOwnsArray: Boolean;
      AReadOnly: Boolean = False); overload;

    destructor Destroy; override;

    /// <summary>이 소스의 필드 하나에 대한 바인딩을 만듭니다.</summary>
    /// <param name="AFieldName">JSON 속성명.</param>
    /// <returns>필드 바인딩. 필드가 없어도 객체는 만들어지고 <c>IsBound</c> 가 False 다.</returns>
    function  BindField(const AFieldName: string): IFieldBinding;

    { IDataCursor }
    /// <summary>첫 레코드의 JSON 키로 만든 스키마에 등록된 필드 수를 돌려준다.</summary>
    function  FieldCount: Integer;
    /// <summary>0-based 인덱스로 스키마의 필드 정보를 돌려준다. 범위 밖이면 기본값.</summary>
    function  FieldInfo(AIndex: Integer): TFieldInfo;
    /// <summary>대소문자를 구분하지 않고 스키마에서 일치하는 첫 필드의 0-based 인덱스를 찾는다. 없으면 -1.</summary>
    function  IndexOfField(const AName: string): Integer;
    /// <summary>소스 JSON 배열의 원소 수를 돌려준다. 배열이 없으면 0.</summary>
    function  RecordCount: Integer;
    /// <summary>현재 레코드의 0-based 행 번호를 돌려준다. 초기 배열이 없거나 비어 있으면 -1.</summary>
    function  RecNo: Integer;
    /// <summary>유효한 0-based 행으로 커서를 옮기고 관측자에게 알린다. 범위 밖이면 무시한다.</summary>
    procedure MoveTo(ARecNo: Integer);
    /// <summary>현재 레코드에서 지정 필드의 속성이 없거나 값이 JSON null 이면 True 를 돌려준다.</summary>
    function  IsNull(AField: Integer): Boolean;
    /// <summary>현재 레코드의 지정 필드 값을 문자열로 읽는다. 레코드나 속성이 없으면 빈 문자열.</summary>
    function  GetAsString(AField: Integer): string;
    /// <summary>현재 레코드의 지정 필드 값을 Int64 로 읽는다. 레코드나 속성이 없으면 0.</summary>
    function  GetAsInteger(AField: Integer): Int64;
    /// <summary>현재 레코드의 지정 필드 값을 Double 로 읽는다. 레코드나 속성이 없으면 0.</summary>
    function  GetAsFloat(AField: Integer): Double;
    /// <summary>현재 필드의 값을 Variant 로 돌려준다. 값이 없으면 Null, 스키마상 정수·실수·통화 필드는 숫자, 나머지는 문자열이다.</summary>
    function  GetValue(AField: Integer): Variant;
    /// <summary>커서를 옮기지 않고 지정 행의 필드 값을 문자열로 읽는다. 행 번호가 음수거나 값을 찾지 못하면 빈 문자열.</summary>
    function  GetAsStringAt(ARecNo, AField: Integer): string;
    /// <summary>커서를 옮기지 않고 지정 행의 필드 값이 JSON null 이거나 없는지 확인한다. 음수 행은 True.</summary>
    function  IsNullAt(ARecNo, AField: Integer): Boolean;
    /// <summary>배열이 없으면 <c>dstInactive</c>, 편집 중인 필드가 있으면 <c>dstEdit</c>, 그 외에는 <c>dstBrowse</c> 를 돌려준다.</summary>
    function  State: TDataState;
    { 주의: 무동작이다. 배열 인덱싱은 현재 위치를 건드리지 않으므로 막을 것도 되돌릴 것도 없다.
      데이터셋 어댑터가 DisableControls + RecNo 복원을 하는 자리이며, 여기가 비어 있다는
      것이 스캔 개념이 소스별 사정이라는 증거다. }
    /// <summary>배열을 행 번호로 직접 읽으므로 스캔을 시작할 때 별도 준비를 하지 않는다.</summary>
    procedure BeginScan;
    /// <summary>스캔 중 커서가 이동하지 않으므로 스캔을 끝낼 때 위치를 복원하지 않는다.</summary>
    procedure EndScan;
    /// <summary>스키마의 지정 필드에 대해 새 행 바인딩을 만든다. 행 번호가 음수면 현재 레코드를 따라간다.</summary>
    function  BindFieldAt(ARecNo, AField: Integer): IFieldBinding;
    /// <summary>레코드 이동은 항상 지원하며, 읽기 전용이 아니면 편집도 지원한다.</summary>
    function  Capabilities: TDataCapabilities;

    /// <summary>필드 값을 문자열로 씁니다(현재 레코드).</summary>
    /// <param name="AFieldName">JSON 속성명.</param>
    /// <param name="AValue">쓸 값.</param>
    procedure SetFieldText(const AFieldName, AValue: string);
    /// <summary>필드 값을 문자열로 읽습니다(현재 레코드). 없으면 빈 문자열.</summary>
    /// <param name="AFieldName">JSON 속성명.</param>
    function  GetFieldText(const AFieldName: string): string;
    /// <summary>현재 레코드에 해당 필드가 있고 값이 null 이 아닌지.</summary>
    /// <param name="AFieldName">JSON 속성명.</param>
    function  HasValue(const AFieldName: string): Boolean;
    /// <summary>현재 레코드 객체를 돌려줍니다(편집용). 없으면 nil.</summary>
    function  CurrentRecord: TJsonObject;
    /// <summary>지정 행의 레코드 객체를 돌려줍니다. 음수면 현재 레코드, 범위 밖이면 nil.</summary>
    /// <param name="ARecNo">0-based 행 번호. 음수면 현재 레코드.</param>
    function  RecordAt(ARecNo: Integer): TJsonObject;
    /// <summary>지정 행의 필드 값을 문자열로 씁니다(원래 JSON 타입 보존).</summary>
    /// <param name="ARecNo">0-based 행 번호. 음수면 현재 레코드.</param>
    /// <param name="AFieldName">JSON 속성명.</param>
    /// <param name="AValue">쓸 값.</param>
    procedure SetFieldTextAt(ARecNo: Integer; const AFieldName, AValue: string);
    /// <summary>지정 행의 필드 값을 문자열로 읽습니다. 없으면 빈 문자열.</summary>
    /// <param name="ARecNo">0-based 행 번호. 음수면 현재 레코드.</param>
    /// <param name="AFieldName">JSON 속성명.</param>
    function  GetFieldTextAt(ARecNo: Integer; const AFieldName: string): string;
    /// <summary>지정 행에 해당 필드가 있고 값이 null 이 아닌지.</summary>
    /// <param name="ARecNo">0-based 행 번호. 음수면 현재 레코드.</param>
    /// <param name="AFieldName">JSON 속성명.</param>
    function  HasValueAt(ARecNo: Integer; const AFieldName: string): Boolean;

    /// <summary>값·위치 변화를 받을 관측자를 등록합니다.</summary>
    /// <param name="AObserver">등록할 관측자. 중복 등록은 무시됩니다.</param>
    procedure AddObserver(const AObserver: IDataObserver);
    /// <summary>관측자를 뗍니다. 없는 것을 떼도 무해합니다.</summary>
    /// <param name="AObserver">뗄 관측자.</param>
    procedure RemoveObserver(const AObserver: IDataObserver);
    /// <summary>필드 바인딩이 DOM 을 직접 고친 뒤 부릅니다(타입별 접근자 경로).</summary>
    procedure NotifyFromBinding;

    /// <summary>편집 가능 여부(읽기전용으로 만들었으면 False).</summary>
    property CanEdit: Boolean read FReadOnly write FReadOnly;
  end;

implementation

{ JSON 타입 → 소스 중립 논리 타입. }
function JsonTypeToDataType(AType: TJsonDataType): TDataType;
begin
  case AType of
    jdtString:
      Result := dtString;

    jdtInt, jdtLong, jdtULong:
      Result := dtInteger;

    jdtFloat:
      Result := dtFloat;

    jdtDateTime, jdtUtcDateTime:
      Result := dtDateTime;

    jdtBool:
      Result := dtBoolean;
  else
    { 배열·객체·없음은 문자열로 다룬다 — 컨트롤이 표시할 수 있는 형태가 그것뿐이다. }
    Result := dtUnknown;
  end;
end;

{$REGION 'TJsonSource'}

constructor TJsonSource.Create(const AJson: string; AReadOnly: Boolean);
begin
  inherited Create;

  FArray := TJsonBaseObject.Parse(AJson) as TJsonArray;
  FOwnsArray := True;
  FReadOnly := AReadOnly;
  FRecNo := -1;

  if (FArray <> nil) and (FArray.Count > 0) then
  begin
    FRecNo := 0;
  end;

  BuildFields;
end;

constructor TJsonSource.Create(AArray: TJsonArray; AOwnsArray: Boolean; AReadOnly: Boolean);
begin
  inherited Create;

  FArray := AArray;
  FOwnsArray := AOwnsArray;
  FReadOnly := AReadOnly;
  FRecNo := -1;

  if (FArray <> nil) and (FArray.Count > 0) then
  begin
    FRecNo := 0;
  end;

  BuildFields;
end;

destructor TJsonSource.Destroy;
begin
  if FOwnsArray then
  begin
    FreeAndNil(FArray);
  end;

  inherited;
end;

procedure TJsonSource.BuildFields;
begin
  FFields := nil;
  if (FArray = nil) or (FArray.Count = 0) then
  begin
    Exit;
  end;

  { 주의: 첫 레코드의 키로 스키마를 잡는다. JSON 배열은 레코드마다 키가 다를 수 있지만,
    REST 목록 응답은 사실상 동형이다. 뒤 레코드에만 있는 키는 스키마에 안 잡히고
    값 접근도 되지 않는다 — 조용히 다른 스키마를 섞는 것보다 낫다. }
  var LObj := FArray.O[0];
  if LObj = nil then
  begin
    Exit;
  end;

  SetLength(FFields, LObj.Count);
  for var I := 0 to LObj.Count - 1 do
  begin
    var LName := LObj.Names[I];

    FFields[I] := Default(TFieldInfo);
    FFields[I].Name := LName;
    FFields[I].DataType := JsonTypeToDataType(LObj.Types[LName]);
    FFields[I].ReadOnly := FReadOnly;
    FFields[I].DisplayLabel := LName;
  end;
end;

function TJsonSource.CurrentObject: TJsonObject;
begin
  Result := RecordAt(-1);
end;

function TJsonSource.RecordAt(ARecNo: Integer): TJsonObject;
begin
  Result := nil;

  { 음수는 "현재 레코드" 를 뜻한다 — 따라다니는 바인딩과 행 고정 바인딩이 같은 코드를 쓴다. }
  var LRecNo := ARecNo;
  if LRecNo < 0 then
  begin
    LRecNo := FRecNo;
  end;

  if (FArray = nil) or (LRecNo < 0) or (LRecNo >= FArray.Count) then
  begin
    Exit;
  end;

  Result := FArray.O[LRecNo];
end;

procedure TJsonSource.NoteFieldEditing(ABegin: Boolean);
begin
  if ABegin then
  begin
    Inc(FEditingCount);

    Exit;
  end;

  if FEditingCount > 0 then
  begin
    Dec(FEditingCount);
  end;
end;

procedure TJsonSource.AddObserver(const AObserver: IDataObserver);
begin
  if AObserver = nil then
  begin
    Exit;
  end;

  for var I := 0 to High(FObservers) do
  begin
    if FObservers[I] = AObserver then
    begin
      Exit;
    end;
  end;

  FObservers := FObservers + [AObserver];
end;

procedure TJsonSource.RemoveObserver(const AObserver: IDataObserver);
begin
  for var I := 0 to High(FObservers) do
  begin
    if FObservers[I] = AObserver then
    begin
      Delete(FObservers, I, 1);

      Exit;
    end;
  end;
end;

procedure TJsonSource.NotifyObservers;
begin
  { 주의: 사본을 돌린다 — 핸들러가 도중에 관측자를 떼면(컨트롤 해제 등) 원본을 순회하던
    인덱스가 어긋난다. }
  var LSnapshot := Copy(FObservers);

  for var I := 0 to High(LSnapshot) do
  begin
    LSnapshot[I].BindingDataChanged;
  end;
end;

procedure TJsonSource.NotifyFromBinding;
begin
  NotifyObservers;
end;

function TJsonSource.CurrentRecord: TJsonObject;
begin
  Result := CurrentObject;
end;

function TJsonSource.BindField(const AFieldName: string): IFieldBinding;
begin
  Result := TJsonFieldBinding.Create(Self, AFieldName);
end;

function TJsonSource.FieldCount: Integer;
begin
  Result := Length(FFields);
end;

function TJsonSource.FieldInfo(AIndex: Integer): TFieldInfo;
begin
  if (AIndex < 0) or (AIndex > High(FFields)) then
  begin
    Exit(Default(TFieldInfo));
  end;

  Result := FFields[AIndex];
end;

function TJsonSource.IndexOfField(const AName: string): Integer;
begin
  for var I := 0 to High(FFields) do
  begin
    if SameText(FFields[I].Name, AName) then
    begin
      Exit(I);
    end;
  end;

  Result := -1;
end;

function TJsonSource.RecordCount: Integer;
begin
  if FArray = nil then
  begin
    Exit(0);
  end;

  Result := FArray.Count;
end;

function TJsonSource.RecNo: Integer;
begin
  Result := FRecNo;
end;

procedure TJsonSource.MoveTo(ARecNo: Integer);
begin
  if (FArray = nil) or (ARecNo < 0) or (ARecNo >= FArray.Count) then
  begin
    Exit;
  end;

  FRecNo := ARecNo;
  NotifyObservers;
end;

function TJsonSource.HasValue(const AFieldName: string): Boolean;
begin
  Result := HasValueAt(-1, AFieldName);
end;

function TJsonSource.HasValueAt(ARecNo: Integer; const AFieldName: string): Boolean;
begin
  var LObj := RecordAt(ARecNo);
  Result := (LObj <> nil) and LObj.Contains(AFieldName) and
    (LObj.Types[AFieldName] <> jdtNone);
end;

function TJsonSource.GetFieldText(const AFieldName: string): string;
begin
  Result := GetFieldTextAt(-1, AFieldName);
end;

function TJsonSource.GetFieldTextAt(ARecNo: Integer; const AFieldName: string): string;
begin
  var LObj := RecordAt(ARecNo);
  if (LObj = nil) or not LObj.Contains(AFieldName) then
  begin
    Exit('');
  end;

  { S[] 는 숫자·불리언도 문자열로 캐스팅해 준다 — 컨트롤이 원하는 것이 그것이다. }
  Result := LObj.S[AFieldName];
end;

procedure TJsonSource.SetFieldText(const AFieldName, AValue: string);
begin
  SetFieldTextAt(-1, AFieldName, AValue);
end;

procedure TJsonSource.SetFieldTextAt(ARecNo: Integer; const AFieldName, AValue: string);
begin
  if FReadOnly then
  begin
    Exit;
  end;

  var LObj := RecordAt(ARecNo);
  if LObj = nil then
  begin
    Exit;
  end;

  { 주의: 원래 타입을 지킨다. 전부 문자열로 써 버리면 왕복 후 스키마가 바뀌어,
    서버가 415/422 로 거절하거나 조용히 타입이 바뀐다. }
  var LType := jdtString;
  if LObj.Contains(AFieldName) then
  begin
    LType := LObj.Types[AFieldName];
  end;

  case LType of
    jdtInt, jdtLong, jdtULong:
      begin
        var LInt: Int64 := 0;
        if TryStrToInt64(AValue, LInt) then
        begin
          LObj.L[AFieldName] := LInt;
        end
        else
        begin
          LObj.S[AFieldName] := AValue;
        end;
      end;

    jdtFloat:
      begin
        var LFloat: Double := 0;
        if TryStrToFloat(AValue, LFloat) then
        begin
          LObj.F[AFieldName] := LFloat;
        end
        else
        begin
          LObj.S[AFieldName] := AValue;
        end;
      end;

    jdtBool:
      begin
        var LBool := False;
        if TryStrToBool(AValue, LBool) then
        begin
          LObj.B[AFieldName] := LBool;
        end
        else
        begin
          LObj.S[AFieldName] := AValue;
        end;
      end;
  else
    LObj.S[AFieldName] := AValue;
  end;

  NotifyObservers;
end;

function TJsonSource.IsNull(AField: Integer): Boolean;
begin
  Result := not HasValue(FieldInfo(AField).Name);
end;

function TJsonSource.GetAsString(AField: Integer): string;
begin
  Result := GetFieldText(FieldInfo(AField).Name);
end;

function TJsonSource.GetAsInteger(AField: Integer): Int64;
begin
  var LObj := CurrentObject;
  var LName := FieldInfo(AField).Name;
  if (LObj = nil) or (LName = '') or not LObj.Contains(LName) then
  begin
    Exit(0);
  end;

  Result := LObj.L[LName];
end;

function TJsonSource.GetAsFloat(AField: Integer): Double;
begin
  var LObj := CurrentObject;
  var LName := FieldInfo(AField).Name;
  if (LObj = nil) or (LName = '') or not LObj.Contains(LName) then
  begin
    Exit(0);
  end;

  Result := LObj.F[LName];
end;

function TJsonSource.GetValue(AField: Integer): Variant;
begin
  if IsNull(AField) then
  begin
    Exit(Null);
  end;

  case FieldInfo(AField).DataType of
    dtInteger:
      Result := GetAsInteger(AField);

    dtFloat, dtCurrency:
      Result := GetAsFloat(AField);
  else
    Result := GetAsString(AField);
  end;
end;

function TJsonSource.GetAsStringAt(ARecNo, AField: Integer): string;
begin
  { 배열이라 인덱싱이 공짜다 — 현재 위치를 건드리지 않고, 편집 중에도 막을 이유가 없다
    (보류 값은 바인딩 안에만 있고 DOM 은 언제나 확정된 값이다). }
  Result := '';
  if ARecNo < 0 then
  begin
    Exit;
  end;

  var LName := FieldInfo(AField).Name;
  if LName = '' then
  begin
    Exit;
  end;

  Result := GetFieldTextAt(ARecNo, LName);
end;

function TJsonSource.IsNullAt(ARecNo, AField: Integer): Boolean;
begin
  Result := True;
  if ARecNo < 0 then
  begin
    Exit;
  end;

  var LName := FieldInfo(AField).Name;
  if LName = '' then
  begin
    Exit;
  end;

  Result := not HasValueAt(ARecNo, LName);
end;

function TJsonSource.State: TDataState;
begin
  if FArray = nil then
  begin
    Exit(dstInactive);
  end;

  { 주의: 삽입 상태는 없다 — 이 소스는 dcInsert 를 광고하지 않는다. 없는 상태를 답하면
    호출측이 대응 UI 를 열어 두고 아무 일도 일어나지 않는다. }
  if FEditingCount > 0 then
  begin
    Exit(dstEdit);
  end;

  Result := dstBrowse;
end;

procedure TJsonSource.BeginScan;
begin
  { 무동작 — 선언부 주석 참조. }
end;

procedure TJsonSource.EndScan;
begin
end;

function TJsonSource.BindFieldAt(ARecNo, AField: Integer): IFieldBinding;
begin
  { 주의: 매번 새로 만든다. 하나를 캐시해 대상만 갈아 끼우면 호출자가 들고 있던 참조가
    조용히 다른 셀을 가리킨다. }
  Result := TJsonFieldBinding.Create(Self, FieldInfo(AField).Name, ARecNo);
end;

function TJsonSource.Capabilities: TDataCapabilities;
begin
  { 이동은 언제나 된다(배열이므로). 편집은 읽기전용이 아닐 때만.
    주의: 추가/삭제·정렬·필터는 아직 광고하지 않는다 — 구현하지 않은 능력을 광고하면
    컨트롤이 UI 를 열어 두고 런타임에 아무 일도 일어나지 않는다. }
  Result := [dcNavigate];

  if not FReadOnly then
  begin
    Include(Result, dcEdit);
  end;
end;

{$ENDREGION}

{$REGION 'TJsonFieldBinding'}

constructor TJsonFieldBinding.Create(ASource: TJsonSource; const AFieldName: string;
  ARecNo: Integer);
begin
  inherited Create;

  FSource := ASource;
  FFieldName := AFieldName;
  FRecNo := ARecNo;
end;

destructor TJsonFieldBinding.Destroy;
begin
  { 주의: 편집 중인 채로 버려지는 것이 정상 경로다(그리드가 셀 편집을 취소하면 바인딩을 놓는다).
    보류 값은 함께 사라지므로 그것이 곧 취소이고, 소스의 편집 카운트는 여기서 되돌린다 —
    안 하면 소스가 영원히 dstEdit 를 답한다. }
  if FEditing and (FSource <> nil) then
  begin
    FSource.NoteFieldEditing(False);
  end;

  inherited;
end;

function TJsonFieldBinding.TargetObject: TJsonObject;
begin
  if FSource = nil then
  begin
    Exit(nil);
  end;

  Result := FSource.RecordAt(FRecNo);
end;

function TJsonFieldBinding.IsBound: Boolean;
begin
  Result := (FSource <> nil) and (FFieldName <> '') and
    (FSource.IndexOfField(FFieldName) >= 0) and (TargetObject <> nil);
end;

function TJsonFieldBinding.FieldName: string;
begin
  Result := FFieldName;
end;

function TJsonFieldBinding.FieldInfo: TFieldInfo;
begin
  Result := Default(TFieldInfo);
  if FSource = nil then
  begin
    Exit;
  end;

  Result := FSource.FieldInfo(FSource.IndexOfField(FFieldName));
end;

function TJsonFieldBinding.GetText: string;
begin
  { 편집 중이면 사용자가 친 값을 그대로 보여 준다 — DOM 을 읽으면 타이핑이 되돌아간다. }
  if FEditing and FPendingValid then
  begin
    Exit(FPending);
  end;

  if FSource = nil then
  begin
    Exit('');
  end;

  Result := FSource.GetFieldTextAt(FRecNo, FFieldName);
end;

procedure TJsonFieldBinding.SetText(const AValue: string);
begin
  if not CanModify then
  begin
    Exit;
  end;

  { 편집 중이면 보류해 두고 CommitRecord 에서 한 번에 쓴다 — 데이터셋의
    Edit → Post 의미론과 맞춘다. }
  if FEditing then
  begin
    FPending := AValue;
    FPendingValid := True;

    Exit;
  end;

  FSource.SetFieldTextAt(FRecNo, FFieldName, AValue);
end;

function TJsonFieldBinding.IsNull: Boolean;
begin
  Result := (FSource = nil) or not FSource.HasValueAt(FRecNo, FFieldName);
end;

{ 타입별 접근자 — JSON 네이티브 타입으로 직접 읽고 쓴다. 문자열을 거치면 로케일에 따라
  숫자·날짜가 왕복에서 깨진다. }

procedure TJsonFieldBinding.Clear;
begin
  if not CanModify then
  begin
    Exit;
  end;

  var LObj := TargetObject;
  if LObj <> nil then
  begin
    { 주의: 키를 제거해 '값 없음'으로 만든다. JSON 에는 SQL NULL 이 없고, null 리터럴을
      남기면 서버가 "명시적으로 null 로 설정" 으로 읽어 의미가 달라진다. }
    LObj.Remove(FFieldName);
    FSource.NotifyFromBinding;
  end;
end;

function TJsonFieldBinding.GetAsInteger: Int64;
begin
  Result := 0;
  if FSource = nil then
  begin
    Exit;
  end;

  var LObj := TargetObject;
  if (LObj <> nil) and LObj.Contains(FFieldName) then
  begin
    Result := LObj.L[FFieldName];
  end;
end;

procedure TJsonFieldBinding.SetAsInteger(const AValue: Int64);
begin
  if not CanModify then
  begin
    Exit;
  end;

  var LObj := TargetObject;
  if LObj <> nil then
  begin
    LObj.L[FFieldName] := AValue;
    FSource.NotifyFromBinding;
  end;
end;

function TJsonFieldBinding.GetAsFloat: Double;
begin
  Result := 0;
  if FSource = nil then
  begin
    Exit;
  end;

  var LObj := TargetObject;
  if (LObj <> nil) and LObj.Contains(FFieldName) then
  begin
    Result := LObj.F[FFieldName];
  end;
end;

procedure TJsonFieldBinding.SetAsFloat(const AValue: Double);
begin
  if not CanModify then
  begin
    Exit;
  end;

  var LObj := TargetObject;
  if LObj <> nil then
  begin
    LObj.F[FFieldName] := AValue;
    FSource.NotifyFromBinding;
  end;
end;

function TJsonFieldBinding.GetAsBoolean: Boolean;
begin
  Result := False;
  if FSource = nil then
  begin
    Exit;
  end;

  var LObj := TargetObject;
  if (LObj <> nil) and LObj.Contains(FFieldName) then
  begin
    Result := LObj.B[FFieldName];
  end;
end;

procedure TJsonFieldBinding.SetAsBoolean(const AValue: Boolean);
begin
  if not CanModify then
  begin
    Exit;
  end;

  var LObj := TargetObject;
  if LObj <> nil then
  begin
    LObj.B[FFieldName] := AValue;
    FSource.NotifyFromBinding;
  end;
end;

function TJsonFieldBinding.GetAsDateTime: TDateTime;
begin
  Result := 0;
  if FSource = nil then
  begin
    Exit;
  end;

  var LObj := TargetObject;
  if (LObj <> nil) and LObj.Contains(FFieldName) then
  begin
    Result := LObj.D[FFieldName];
  end;
end;

procedure TJsonFieldBinding.SetAsDateTime(const AValue: TDateTime);
begin
  if not CanModify then
  begin
    Exit;
  end;

  var LObj := TargetObject;
  if LObj <> nil then
  begin
    LObj.D[FFieldName] := AValue;
    FSource.NotifyFromBinding;
  end;
end;

function TJsonFieldBinding.GetAsBytes: TBytes;
begin
  Result := nil;
  if FSource = nil then
  begin
    Exit;
  end;

  { 주의: JSON 에 이진 타입이 없다 — base64 문자열이 관례다. }
  var LText := FSource.GetFieldTextAt(FRecNo, FFieldName);
  if LText = '' then
  begin
    Exit;
  end;

  try
    Result := TNetEncoding.Base64.DecodeStringToBytes(LText);
  except
    { base64 가 아니면 이진 값이 아니다 — 빈 배열로 둔다(예외를 컨트롤로 올리지 않는다). }
    Result := nil;
  end;
end;

procedure TJsonFieldBinding.SetAsBytes(const AValue: TBytes);
begin
  if not CanModify then
  begin
    Exit;
  end;

  FSource.SetFieldTextAt(FRecNo, FFieldName, TNetEncoding.Base64.EncodeBytesToString(AValue));
end;

function TJsonFieldBinding.CanModify: Boolean;
begin
  Result := IsBound and (dcEdit in FSource.Capabilities);
end;

function TJsonFieldBinding.BeginEdit: Boolean;
begin
  Result := CanModify;
  if not Result then
  begin
    Exit;
  end;

  { 이미 편집 중이면 카운트를 또 올리지 않는다 — 계약상 재호출은 True 를 그대로 돌려준다. }
  if not FEditing then
  begin
    FEditing := True;
    FSource.NoteFieldEditing(True);
  end;
end;

procedure TJsonFieldBinding.MarkModified;
begin
  { DOM 은 즉시 반영이 가능하므로 따로 표시할 것이 없다. 보류 값이 곧 '수정됨'이다. }
end;

function TJsonFieldBinding.IsEditing: Boolean;
begin
  Result := FEditing;
end;

procedure TJsonFieldBinding.CommitRecord;
begin
  if not FEditing then
  begin
    Exit;
  end;

  if FPendingValid and CanModify then
  begin
    FSource.SetFieldTextAt(FRecNo, FFieldName, FPending);
  end;

  FEditing := False;
  FPendingValid := False;
  FPending := '';

  if FSource <> nil then
  begin
    FSource.NoteFieldEditing(False);
  end;
end;

procedure TJsonFieldBinding.AddObserver(const AObserver: IDataObserver);
begin
  if FSource <> nil then
  begin
    FSource.AddObserver(AObserver);
  end;
end;

procedure TJsonFieldBinding.RemoveObserver(const AObserver: IDataObserver);
begin
  if FSource <> nil then
  begin
    FSource.RemoveObserver(AObserver);
  end;
end;

function TJsonFieldBinding.Capabilities: TDataCapabilities;
begin
  if FSource = nil then
  begin
    Exit([]);
  end;

  Result := FSource.Capabilities;
end;

{$ENDREGION}

end.
