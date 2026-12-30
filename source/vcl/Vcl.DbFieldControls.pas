/// <summary>
///   Field → input control rules. The screen generation wizard, drag and drop from the field list window and drag and
///   drop of the standard Fields Editor use the same rules — whichever way you create, the same field gets the same platform
///   control.
/// </summary>
/// <remarks>
///   <para>Warning: the controls created are limited to platform controls (no standard VCL data-aware controls).</para>
///   <para>Labels use the field's <c>DisplayLabel</c> (Korean name). A check box has its own caption as label, so
///   none is added.</para>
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
  /// <summary>Information about the control to place for one field.</summary>
  TFieldControlInfo = record
    /// <summary>Input control class.</summary>
    ControlClass: TControlClass;
    /// <summary>Recommended width (pixels, 96 DPI).</summary>
    Width: Integer;
    /// <summary>Recommended height (pixels, 96 DPI).</summary>
    Height: Integer;
    /// <summary>Whether the caption doubles as the label (check box) — then no label is placed before it.</summary>
    CaptionIsLabel: Boolean;
  end;

/// <summary>Chooses platform input control information suited to a field.</summary>
/// <remarks>
///   String → <c>TDBEdit</c>, integer, float, currency → <c>TDBNumberEdit</c>, date and time →
///   <c>TDBDateTimePicker</c>, boolean → <c>TDBCheckBox</c>, memo → <c>TDBMemo</c>, graphic → <c>TDBImage</c>.
///   Anything else → <c>TDBEdit</c>.
///   Warning: even an integer, if read-only like an auto-increment or key, stays an edit box — no commas are added to
///   the number.
/// </remarks>
/// <param name="AField">Field.</param>
/// <returns>Control information.</returns>
function FieldControlInfo(AField: TField): TFieldControlInfo;

/// <summary>Chooses control information from the field type alone (when there is no field object — FieldDefs and so on).</summary>
/// <param name="ADataType">Field type.</param>
/// <returns>Control information.</returns>
function FieldControlInfoForType(ADataType: TFieldType): TFieldControlInfo;

/// <summary>Chooses control information from field type, length and read-only — without a field object (FieldDefs, closed dataset).</summary>
/// <param name="ADataType">Field type.</param>
/// <param name="ASize">String length (0 if not a string).</param>
/// <param name="AReadOnly">Whether read-only.</param>
/// <returns>Control information.</returns>
function FieldControlInfoEx(ADataType: TFieldType; ASize: Integer; AReadOnly: Boolean): TFieldControlInfo;

/// <summary>Links a control to data — writes <c>DataSource</c> and <c>DataField</c> through RTTI.</summary>
/// <param name="AControl">Input control.</param>
/// <param name="ADataSource">Data source.</param>
/// <param name="AFieldName">Field name.</param>
procedure BindFieldControl(AControl: TControl; ADataSource: TDataSource; const AFieldName: string);

/// <summary>Display name of a field — DisplayLabel, or FieldName if empty.</summary>
function FieldCaption(AField: TField): string;

/// <summary>Field name fragment for a component name (<c>PT_ID</c> → <c>PtId</c>, <c>PatientDs</c> → <c>PatientDs</c>; characters not allowed in identifiers are dropped).</summary>
/// <remarks>Warning: words with mixed case are left as is — a name already in Pascal casing is not flattened to lowercase. Only words that are all upper or all lower case get their first letter capitalized.</remarks>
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
