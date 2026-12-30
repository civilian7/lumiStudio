unit Data.Rest.Schema;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Data.DB,
  System.Json,
  Data.JsonDataSet;
{$ENDREGION}

type
  /// <summary>Shape of a service response.</summary>
  TRestResultKind = (
    rkList,
    rkSingle,
    rkScalar,
    rkNone
  );

  /// <summary>Definition of one response field (an item of fields in contract §2.4).</summary>
  /// <remarks>
  ///   Warning: the vocabulary follows the contract as is — <c>Size</c> is the string length, not a number
  ///   of decimal digits. The digits of <c>decimal</c> come separately as <c>Precision</c> (total) and
  ///   <c>Scale</c> (fraction).
  ///   Warning: there is no <c>Required</c> field — the contract's <c>fields[]</c> has no <c>required</c> key (that
  ///   is a property of <c>params[]</c>), only <c>nullable</c>. Whether it is required is decided in one place,
  ///   <c>Nullable</c> (<c>TFieldDef.Required := not Nullable</c>).
  /// </remarks>
  TRestFieldSpec = record
    FieldName: string;
    Caption: string;      // the contract's label — goes to TField.DisplayLabel
    Description: string;  // the contract's description — goes to TFieldDef.Description
    DataType: TFieldType;
    Size: Integer;        // the contract's size — maximum string length
    Precision: Integer;   // the contract's precision — total digits of decimal
    Scale: Integer;       // the contract's scale — fraction digits of decimal
    Nullable: Boolean;    // the contract's nullable — True if omitted
    Key: Boolean;         // the contract's key — a field that identifies the row (when sending updates and deletes). False if omitted
  end;

  /// <summary>Definition of one request parameter (an item of params in contract §2.3).</summary>
  TRestParamSpec = record
    ParamName: string;
    Caption: string;
    DataType: TFieldType;
    Size: Integer;
    Required: Boolean;
  end;

  /// <summary>One save API per kind — the contract's save.insert/update/delete. A string means once as an array,
/// {"serviceId","each":true} means one at a time.</summary>
  TRestSaveKindSpec = record
    ServiceId: string;
    EachRow: Boolean;
  end;

  /// <summary>
  ///   The contract's save — serviceId (an API that takes everything at once) or insert, update, delete (an API
  ///   per kind), and sendOriginal (the original values too on update).
  /// </summary>
  TRestSaveSpec = record
    ServiceId: string;
    Insert: TRestSaveKindSpec;
    Update: TRestSaveKindSpec;
    Delete: TRestSaveKindSpec;
    SendOriginal: Boolean;
    /// <summary>Whether there is at least one per-kind API.</summary>
    function HasPerKind: Boolean;
    /// <summary>Whether saving is defined (all at once or per kind).</summary>
    function Any: Boolean;
  end;

  /// <summary>Schema of one service (all of contract §4.2).</summary>
  TRestServiceSchema = record
    ServiceId: string;
    Name: string;
    RootPath: string;
    ResultKind: TRestResultKind;
    Params: TArray<TRestParamSpec>;
    Fields: TArray<TRestFieldSpec>;
    Save: TRestSaveSpec;
  end;

/// <summary>Converts the contract's type vocabulary (§4.3) to a Delphi field type.</summary>
/// <param name="AType">Contract type name (lowercase).</param>
/// <param name="ADataType">Conversion result.</param>
/// <returns>True for a known type. If unknown, False and ADataType is ftWideString.</returns>
/// <remarks>
///   Warning: unknown types are not silently discarded — discarding one makes the field vanish, leaving the form
///   empty with no way to find why. False is returned so that the caller can leave a warning.
/// </remarks>
function RestTypeToFieldType(const AType: string; out ADataType: TFieldType): Boolean;

/// <summary>Parses a schema response (§4.2).</summary>
/// <param name="AObj">Response JSON object.</param>
/// <param name="ASchema">Parse result.</param>
/// <param name="AWarnings">List of problems passed over, such as unknown types.</param>
/// <returns>True if serviceId and fields were read.</returns>
function RestParseSchema(AObj: TJsonObject; out ASchema: TRestServiceSchema;
  out AWarnings: TArray<string>): Boolean;

/// <summary>Applies the schema to the dataset's <c>FieldDefs</c> (existing definitions are cleared).</summary>
procedure RestApplyToFieldDefs(const ASchema: TRestServiceSchema; AFieldDefs: TFieldDefs);

/// <summary>Names of the fields with "key": true in the contract, joined with ; — put into the dataset's KeyFields.
/// An empty string if there are none.</summary>
function RestKeyFields(const ASchema: TRestServiceSchema): string;

/// <summary>
///   Puts the contract's key, per-kind save APIs and sendOriginal into the dataset (empty ones are not touched).
///   Warning: the all-at-once API (save.serviceId) is the SaveServiceId of a service or REST dataset, so the
///   caller puts it in.
/// </summary>
procedure RestApplySave(const ASchema: TRestServiceSchema; ADataSet: TJsonDataSet);

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.JsonHelpers;

function TRestSaveSpec.HasPerKind: Boolean;
begin
  Result := (Insert.ServiceId <> '') or (Update.ServiceId <> '') or (Delete.ServiceId <> '');
end;

function TRestSaveSpec.Any: Boolean;
begin
  Result := (ServiceId <> '') or HasPerKind;
end;

function ParseSaveKind(ASave: TJsonObject; const AName: string): TRestSaveKindSpec;
begin
  Result := Default(TRestSaveKindSpec);
  if not ASave.Contains(AName) then
  begin
    Exit;
  end;

  case ASave.Types[AName] of
    jdtString:
      begin
        Result.ServiceId := ASave.S[AName];
      end;
    jdtObject:
      begin
        var O := ASave.O[AName];
        Result.ServiceId := O.Str('serviceId', '');
        Result.EachRow := O.Bool('each', False);
      end;
  end;
end;

procedure RestApplySave(const ASchema: TRestServiceSchema; ADataSet: TJsonDataSet);
begin
  if not Assigned(ADataSet) then
  begin
    Exit;
  end;

  var LKeys := RestKeyFields(ASchema);
  if LKeys <> '' then
  begin
    ADataSet.KeyFields := LKeys;
  end;

  var S := ASchema.Save;
  if S.Insert.ServiceId <> '' then
  begin
    ADataSet.InsertServiceId := S.Insert.ServiceId;
    ADataSet.InsertCallMode := TSaveCallMode(Ord(S.Insert.EachRow));
  end;

  if S.Update.ServiceId <> '' then
  begin
    ADataSet.UpdateServiceId := S.Update.ServiceId;
    ADataSet.UpdateCallMode := TSaveCallMode(Ord(S.Update.EachRow));
  end;

  if S.Delete.ServiceId <> '' then
  begin
    ADataSet.DeleteServiceId := S.Delete.ServiceId;
    ADataSet.DeleteCallMode := TSaveCallMode(Ord(S.Delete.EachRow));
  end;

  if S.SendOriginal then
  begin
    ADataSet.SendOriginalValues := True;
  end;
end;
{$ENDREGION}

function RestTypeToFieldType(const AType: string; out ADataType: TFieldType): Boolean;
begin
  Result := True;

  var LType := AType.Trim.ToLower;

  if LType = 'string' then
  begin
    ADataType := ftWideString;
  end
  else
  if LType = 'text' then
  begin
    ADataType := ftWideMemo;
  end
  else
  if LType = 'int32' then
  begin
    ADataType := ftInteger;
  end
  else
  if LType = 'int64' then
  begin
    ADataType := ftLargeint;
  end
  else
  if LType = 'decimal' then
  begin
    ADataType := ftFMTBCD;   // 금액 — float 로 받으면 반올림 오차가 쌓인다
  end
  else
  if LType = 'float' then
  begin
    ADataType := ftFloat;
  end
  else
  if LType = 'bool' then
  begin
    ADataType := ftBoolean;
  end
  else
  if LType = 'date' then
  begin
    ADataType := ftDate;
  end
  else
  if LType = 'time' then
  begin
    ADataType := ftTime;
  end
  else
  if LType = 'datetime' then
  begin
    ADataType := ftDateTime;
  end
  else
  if LType = 'bytes' then
  begin
    ADataType := ftBlob;
  end
  else
  if LType = 'json' then
  begin
    ADataType := ftWideMemo;   // 중첩 객체·배열은 직렬화 텍스트로 읽는다
  end
  else
  begin
    ADataType := ftWideString;
    Result := False;
  end;
end;

function ParseKind(const AText: string): TRestResultKind;
begin
  var LText := AText.Trim.ToLower;

  if LText = 'single' then
  begin
    Exit(rkSingle);
  end;

  if LText = 'scalar' then
  begin
    Exit(rkScalar);
  end;

  if LText = 'none' then
  begin
    Exit(rkNone);
  end;

  Result := rkList;
end;

function RestParseSchema(AObj: TJsonObject; out ASchema: TRestServiceSchema;
  out AWarnings: TArray<string>): Boolean;
begin
  Result := False;
  ASchema := Default(TRestServiceSchema);
  AWarnings := nil;

  if not Assigned(AObj) then
  begin
    Exit;
  end;

  ASchema.ServiceId := AObj.Str('serviceId', '');
  ASchema.Name := AObj.Str('name', '');
  ASchema.RootPath := AObj.Str('rootPath', '');
  ASchema.ResultKind := ParseKind(AObj.Str('resultKind', 'list'));
  { 저장 — save.serviceId(한 번에) 또는 save.insert·update·delete(종류별) }
  ASchema.Save := Default(TRestSaveSpec);
  if AObj.Contains('save') and (AObj.Types['save'] = jdtObject) then
  begin
    var LSave := AObj.O['save'];
    ASchema.Save.ServiceId := LSave.Str('serviceId', '');
    ASchema.Save.Insert := ParseSaveKind(LSave, 'insert');
    ASchema.Save.Update := ParseSaveKind(LSave, 'update');
    ASchema.Save.Delete := ParseSaveKind(LSave, 'delete');
    ASchema.Save.SendOriginal := LSave.Bool('sendOriginal', False);
  end;

  if ASchema.ServiceId = '' then
  begin
    Exit;
  end;

  var LWarn := TStringList.Create;
  try
    var LFields := AObj.PathArr('fields');
    if Assigned(LFields) then
    begin
      SetLength(ASchema.Fields, LFields.Count);
      var LFieldCount := 0;
      for var I := 0 to LFields.Count - 1 do
      begin
        // 주의: 배열 안의 항목이 객체가 아니면(예: [1,2,3]) O[I] 가 EJsonCastException 을 던진다.
        // 파싱 실패는 정상 경로다 — 예외로 죽이지 않고 건너뛰되 경고를 남긴다.
        if LFields.Types[I] <> jdtObject then
        begin
          LWarn.Add(Format('fields[%d] 이 객체가 아닙니다 — 건너뜁니다', [I]));
          Continue;
        end;

        var LItem := LFields.O[I];
        var LSpec := Default(TRestFieldSpec);

        LSpec.FieldName := LItem.Str('name', '');
        LSpec.Caption := LItem.Str('label', '');
        LSpec.Description := LItem.Str('description', '');
        LSpec.Size := LItem.Int('size', 0);
        LSpec.Precision := LItem.Int('precision', 0);
        LSpec.Scale := LItem.Int('scale', 0);
        // 주의: 생략 시 기본값이 True 다(계약 §2.4) — 세 번째 인자를 빼면 기본이 False 가 되어
        //   서버가 nullable 을 생략한 필드가 전부 필수가 된다.
        LSpec.Nullable := LItem.Bool('nullable', True);
        LSpec.Key := LItem.Bool('key', False);

        var LTypeText := LItem.Str('type', '');
        if not RestTypeToFieldType(LTypeText, LSpec.DataType) then
        begin
          LWarn.Add(Format('알 수 없는 타입 "%s" — 필드 %s 를 문자열로 받습니다',
            [LTypeText, LSpec.FieldName]));
        end;

        ASchema.Fields[LFieldCount] := LSpec;
        Inc(LFieldCount);
      end;
      SetLength(ASchema.Fields, LFieldCount);
    end;

    var LParams := AObj.PathArr('params');
    if Assigned(LParams) then
    begin
      SetLength(ASchema.Params, LParams.Count);
      var LParamCount := 0;
      for var I := 0 to LParams.Count - 1 do
      begin
        if LParams.Types[I] <> jdtObject then
        begin
          LWarn.Add(Format('params[%d] 이 객체가 아닙니다 — 건너뜁니다', [I]));
          Continue;
        end;

        var LItem := LParams.O[I];
        var LSpec := Default(TRestParamSpec);

        LSpec.ParamName := LItem.Str('name', '');
        LSpec.Caption := LItem.Str('label', '');
        LSpec.Size := LItem.Int('size', 0);
        LSpec.Required := LItem.Bool('required', False);

        var LTypeText := LItem.Str('type', '');
        if not RestTypeToFieldType(LTypeText, LSpec.DataType) then
        begin
          LWarn.Add(Format('알 수 없는 파라미터 타입 "%s" — %s',
            [LTypeText, LSpec.ParamName]));
        end;

        ASchema.Params[LParamCount] := LSpec;
        Inc(LParamCount);
      end;
      SetLength(ASchema.Params, LParamCount);
    end;

    AWarnings := LWarn.ToStringArray;
  finally
    LWarn.Free;
  end;

  Result := True;
end;

function RestKeyFields(const ASchema: TRestServiceSchema): string;
begin
  Result := '';
  for var F in ASchema.Fields do
  begin
    if F.Key and (F.FieldName <> '') then
    begin
      if Result <> '' then
      begin
        Result := Result + ';';
      end;

      Result := Result + F.FieldName;
    end;
  end;
end;

procedure RestApplyToFieldDefs(const ASchema: TRestServiceSchema; AFieldDefs: TFieldDefs);
begin
  if not Assigned(AFieldDefs) then
  begin
    Exit;
  end;

  AFieldDefs.Clear;

  for var LSpec in ASchema.Fields do
  begin
    if LSpec.FieldName = '' then
    begin
      Continue;
    end;

    var LDef := AFieldDefs.AddFieldDef;
    LDef.Name := LSpec.FieldName;
    LDef.Description := LSpec.Description;
    LDef.DataType := LSpec.DataType;

    // 주의: Size 는 문자열류에만 뜻이 있다. 다른 타입에 넣으면 RTL 이 필드 생성에서 걸린다.
    if LSpec.DataType in [ftString, ftWideString, ftMemo, ftWideMemo, ftBytes, ftVarBytes] then
    begin
      LDef.Size := LSpec.Size;
    end;

    if LSpec.DataType = ftFMTBCD then
    begin
      // 주의: FMTBCD 는 TFieldDef.Size 가 소수 자릿수다 — 계약의 scale 이 여기 들어간다.
      //   size(문자열 길이)를 넣으면 금액의 소수 자릿수가 통째로 어긋난다.
      LDef.Precision := LSpec.Precision;
      LDef.Size := LSpec.Scale;
    end;

    LDef.Required := not LSpec.Nullable;
  end;
end;

end.
