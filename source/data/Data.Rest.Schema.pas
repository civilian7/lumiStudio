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
  /// <summary>서비스 응답의 모양.</summary>
  TRestResultKind = (
    rkList,
    rkSingle,
    rkScalar,
    rkNone
  );

  /// <summary>응답 필드 하나의 정의(계약 §2.4 의 fields 항목).</summary>
  /// <remarks>
  ///   주의: 어휘는 계약서를 그대로 따른다 — <c>Size</c> 는 <b>문자열 길이</b>이고 십진 자릿수가
  ///   아니다. <c>decimal</c> 의 자릿수는 <c>Precision</c>(전체)·<c>Scale</c>(소수)로 따로 온다.
  ///   주의: <c>Required</c> 필드는 두지 않는다 — 계약의 <c>fields[]</c> 에는 <c>required</c> 키가
  ///   없고(그것은 <c>params[]</c> 의 성질이다) <c>nullable</c> 만 있다. 필수 여부는
  ///   <c>Nullable</c> 한 곳에서만 결정된다(<c>TFieldDef.Required := not Nullable</c>).
  /// </remarks>
  TRestFieldSpec = record
    FieldName: string;
    Caption: string;      // 계약의 label — TField.DisplayLabel 로 간다
    Description: string;  // 계약의 description — TFieldDef.Description 으로 간다
    DataType: TFieldType;
    Size: Integer;        // 계약의 size — 문자열 최대 길이
    Precision: Integer;   // 계약의 precision — decimal 전체 자릿수
    Scale: Integer;       // 계약의 scale — decimal 소수 자릿수
    Nullable: Boolean;    // 계약의 nullable — 생략 시 True
    Key: Boolean;         // 계약의 key — 행을 가리키는 필드(수정·삭제를 보낼 때). 생략 시 False
  end;

  /// <summary>요청 파라미터 하나의 정의(계약 §2.3 의 params 항목).</summary>
  TRestParamSpec = record
    ParamName: string;
    Caption: string;
    DataType: TFieldType;
    Size: Integer;
    Required: Boolean;
  end;

  /// <summary>종류별 저장 API 하나 — 계약 save.insert/update/delete. 문자열이면 배열로 한 번, {"serviceId","each":true} 면 한 건씩.</summary>
  TRestSaveKindSpec = record
    ServiceId: string;
    EachRow: Boolean;
  end;

  /// <summary>
  ///   계약의 save — serviceId(한 번에 받는 API) 또는 insert·update·delete(종류별 API), sendOriginal(수정 때 원래 값도).
  /// </summary>
  TRestSaveSpec = record
    ServiceId: string;
    Insert: TRestSaveKindSpec;
    Update: TRestSaveKindSpec;
    Delete: TRestSaveKindSpec;
    SendOriginal: Boolean;
    /// <summary>종류별 API 가 하나라도 있는가.</summary>
    function HasPerKind: Boolean;
    /// <summary>저장이 정해져 있는가(한 번에 또는 종류별).</summary>
    function Any: Boolean;
  end;

  /// <summary>서비스 하나의 스키마(계약 §4.2 전체).</summary>
  TRestServiceSchema = record
    ServiceId: string;
    Name: string;
    RootPath: string;
    ResultKind: TRestResultKind;
    Params: TArray<TRestParamSpec>;
    Fields: TArray<TRestFieldSpec>;
    Save: TRestSaveSpec;
  end;

/// <summary>계약 타입 어휘(§4.3)를 델파이 필드 타입으로 환산합니다.</summary>
/// <param name="AType">계약 타입 이름(소문자).</param>
/// <param name="ADataType">환산 결과.</param>
/// <returns>아는 타입이면 True. 모르면 False 이고 ADataType 은 ftWideString.</returns>
/// <remarks>
///   주의: 모르는 타입을 조용히 버리지 않는다 — 버리면 필드가 사라져 폼이 비는데 이유를
///   찾을 수 없다. False 를 돌려 호출측이 경고를 남기게 한다.
/// </remarks>
function RestTypeToFieldType(const AType: string; out ADataType: TFieldType): Boolean;

/// <summary>스키마 응답(§4.2)을 파싱합니다.</summary>
/// <param name="AObj">응답 JSON 오브젝트.</param>
/// <param name="ASchema">파싱 결과.</param>
/// <param name="AWarnings">모르는 타입 등 흘려보낸 문제 목록.</param>
/// <returns>serviceId 와 fields 를 읽어냈으면 True.</returns>
function RestParseSchema(AObj: TJsonObject; out ASchema: TRestServiceSchema;
  out AWarnings: TArray<string>): Boolean;

/// <summary>스키마를 데이터셋의 <c>FieldDefs</c> 에 적용합니다(기존 정의는 지웁니다).</summary>
procedure RestApplyToFieldDefs(const ASchema: TRestServiceSchema; AFieldDefs: TFieldDefs);

/// <summary>계약에서 "key": true 인 필드 이름을 ; 로 이은 것 — 데이터셋 KeyFields 에 넣는다. 없으면 빈 문자열.</summary>
function RestKeyFields(const ASchema: TRestServiceSchema): string;

/// <summary>
///   계약의 키·종류별 저장 API·sendOriginal 을 데이터셋에 넣는다(비어 있는 것은 건드리지 않는다).
///   주의: 한 번에 받는 API(save.serviceId)는 서비스·REST 데이터셋의 SaveServiceId 라 부르는 쪽이 넣는다.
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
