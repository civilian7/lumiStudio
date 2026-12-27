/// <summary>
///   필드 → 입력 컨트롤 규칙. 화면 자동 생성 위저드·필드 목록 창의 끌어다 놓기·표준 Fields Editor 의 끌어다 놓기가
///   <b>같은 규칙</b>을 쓴다 — 어느 길로 만들어도 같은 필드에는 같은 SC 컨트롤이 놓인다.
/// </summary>
/// <remarks>
///   <para>주의: 만드는 컨트롤은 <b>SC 컨트롤로 한정</b>한다(VCL 표준 데이터 인지 컨트롤을 내지 않는다).</para>
///   <para>라벨은 필드의 <c>DisplayLabel</c>(한글 이름)을 쓴다. 체크상자는 자기 캡션이 라벨이라 따로 두지 않는다.</para>
/// </remarks>
unit Vcl.DbFieldControls;

interface

{$REGION 'uses'}
uses
  System.Classes,
  Data.DB,
  Vcl.WinControls;
{$ENDREGION}

type
  /// <summary>필드 하나에 놓을 컨트롤의 정보.</summary>
  TFieldControlInfo = record
    /// <summary>입력 컨트롤 클래스.</summary>
    ControlClass: TControlClass;
    /// <summary>권하는 폭(픽셀, 96 DPI).</summary>
    Width: Integer;
    /// <summary>권하는 높이(픽셀, 96 DPI).</summary>
    Height: Integer;
    /// <summary>캡션이 라벨을 겸하는가(체크상자) — 그러면 앞에 라벨을 따로 두지 않는다.</summary>
    CaptionIsLabel: Boolean;
  end;

/// <summary>필드에 맞는 SC 입력 컨트롤 정보를 고른다.</summary>
/// <remarks>
///   문자열 → <c>TDBEdit</c>, 정수·실수·금액 → <c>TDBNumberEdit</c>, 날짜·시각 → <c>TDBDateTimePicker</c>,
///   논리 → <c>TDBCheckBox</c>, 메모 → <c>TDBMemo</c>, 그림 → <c>TDBImage</c>. 그 밖은 <c>TDBEdit</c>.
///   주의: 정수라도 자동 증가·키처럼 읽기 전용이면 편집상자로 둔다 — 번호에 쉼표가 붙지 않는다.
/// </remarks>
/// <param name="AField">필드.</param>
/// <returns>컨트롤 정보.</returns>
function FieldControlInfo(AField: TField): TFieldControlInfo;

/// <summary>필드 타입만으로 컨트롤 정보를 고른다(필드 객체가 없을 때 — FieldDefs 등).</summary>
/// <param name="ADataType">필드 타입.</param>
/// <returns>컨트롤 정보.</returns>
function FieldControlInfoForType(ADataType: TFieldType): TFieldControlInfo;

/// <summary>필드 타입·길이·읽기 전용으로 컨트롤 정보를 고른다 — 필드 객체 없이(FieldDefs·데이터셋이 닫혀 있을 때).</summary>
/// <param name="ADataType">필드 타입.</param>
/// <param name="ASize">문자열 길이(문자열이 아니면 0).</param>
/// <param name="AReadOnly">읽기 전용인가.</param>
/// <returns>컨트롤 정보.</returns>
function FieldControlInfoEx(ADataType: TFieldType; ASize: Integer; AReadOnly: Boolean): TFieldControlInfo;

/// <summary>컨트롤을 데이터에 잇는다 — <c>DataSource</c>·<c>DataField</c> 를 RTTI 로 쓴다.</summary>
/// <param name="AControl">입력 컨트롤.</param>
/// <param name="ADataSource">데이터소스.</param>
/// <param name="AFieldName">필드 이름.</param>
procedure BindFieldControl(AControl: TControl; ADataSource: TDataSource; const AFieldName: string);

/// <summary>필드의 화면 표시 이름 — DisplayLabel, 비어 있으면 FieldName.</summary>
function FieldCaption(AField: TField): string;

/// <summary>컴포넌트 이름에 쓸 필드 이름 조각(<c>PT_ID</c> → <c>PtId</c>, <c>PatientDs</c> → <c>PatientDs</c>, 식별자에 못 쓰는 글자는 뺀다).</summary>
/// <remarks>주의: 대소문자가 섞인 낱말은 그대로 둔다 — 이미 파스칼 표기인 이름을 소문자로 뭉개지 않는다. 전부 대문자이거나 소문자인 낱말만 첫 글자를 올린다.</remarks>
function FieldIdent(const AFieldName: string): string;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.TypInfo,
  Vcl.DataControls,
  Vcl.DbNumberEdit;
{$ENDREGION}

function Info(AClass: TControlClass; AWidth, AHeight: Integer; ACaptionIsLabel: Boolean = False): TFieldControlInfo;
begin
  Result.ControlClass := AClass;
  Result.Width := AWidth;
  Result.Height := AHeight;
  Result.CaptionIsLabel := ACaptionIsLabel;
end;

function FieldControlInfoForType(ADataType: TFieldType): TFieldControlInfo;
begin
  case ADataType of
    ftBoolean:
      Result := Info(TDBCheckBox, 160, 23, True);
    ftSmallint, ftInteger, ftWord, ftLargeint, ftShortint, ftByte, ftLongWord:
      Result := Info(TDBNumberEdit, 120, 23);
    { 주의: ftSingle·ftExtended 는 System.TypInfo 의 TFloatType 에도 있어 단위 이름으로 한정한다. }
    ftFloat, ftCurrency, ftBCD, ftFMTBcd, Data.DB.ftExtended, Data.DB.ftSingle:
      Result := Info(TDBNumberEdit, 140, 23);
    { (the platform's Data.DB has no ftTimeStampOffset) }
    ftDate, ftTime, ftDateTime, ftTimeStamp:
      Result := Info(TDBDateTimePicker, 140, 23);
    ftMemo, ftWideMemo, ftFmtMemo:
      Result := Info(TDBMemo, 320, 80);
    ftGraphic, ftBlob:
      Result := Info(TDBImage, 160, 120);
  else
    Result := Info(TDBEdit, 200, 23);
  end;
end;

function FieldControlInfo(AField: TField): TFieldControlInfo;
begin
  Result := FieldControlInfoEx(AField.DataType, AField.Size, AField.ReadOnly);
end;

function FieldControlInfoEx(ADataType: TFieldType; ASize: Integer; AReadOnly: Boolean): TFieldControlInfo;
begin
  Result := FieldControlInfoForType(ADataType);

  { 읽기 전용 정수(키)는 편집상자 — 번호에 쉼표가 붙지 않는다. }
  if AReadOnly and
     (ADataType in [ftSmallint, ftInteger, ftWord, ftLargeint, ftShortint, ftByte, ftLongWord, ftAutoInc]) then
  begin
    Result := Info(TDBEdit, 120, 23);
  end;

  { 문자열은 길이에 맞춰 폭을 정한다 — 두 글자짜리 코드에 200 픽셀은 화면을 낭비한다. }
  if (Result.ControlClass = TDBEdit) and (ADataType in [ftString, ftWideString, ftFixedChar, ftFixedWideChar]) and
     (ASize > 0) then
  begin
    var LWidth := ASize * 8 + 16;
    if LWidth < 80 then
    begin
      LWidth := 80;
    end;

    if LWidth > 320 then
    begin
      LWidth := 320;
    end;

    Result.Width := LWidth;
  end;
end;

procedure BindFieldControl(AControl: TControl; ADataSource: TDataSource; const AFieldName: string);
begin
  if IsPublishedProp(AControl, 'DataSource') then
  begin
    SetObjectProp(AControl, 'DataSource', ADataSource);
  end;

  if IsPublishedProp(AControl, 'DataField') then
  begin
    SetStrProp(AControl, 'DataField', AFieldName);
  end;
end;

function FieldCaption(AField: TField): string;
begin
  Result := AField.DisplayLabel;
  if Result = '' then
  begin
    Result := AField.FieldName;
  end;
end;

{ 낱말 하나 — 대소문자가 한쪽으로만 되어 있으면 첫 글자만 대문자로, 섞여 있으면 첫 글자만 올리고 나머지는 그대로. }
function IdentWord(const AWord: string): string;
begin
  Result := '';
  for var LCh in AWord do
  begin
    if CharInSet(LCh, ['A'..'Z', 'a'..'z', '0'..'9']) then
    begin
      Result := Result + LCh;
    end;
  end;

  if Result = '' then
  begin
    Exit;
  end;

  if (Result = UpperCase(Result)) or (Result = LowerCase(Result)) then
  begin
    Result := LowerCase(Result);
  end;

  Result := UpperCase(Result[1]) + Result.Substring(1);
end;

function FieldIdent(const AFieldName: string): string;
begin
  Result := '';
  for var LWord in AFieldName.Split(['_', ' ', '-']) do
  begin
    Result := Result + IdentWord(LWord);
  end;

  if Result = '' then
  begin
    Result := 'Field';
  end;
end;

end.
