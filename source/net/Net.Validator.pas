{******************************************************************************}
{                                                                              }
{       입력 검증기 — RTTI 어트리뷰트로 record/class 필드 규칙 선언             }
{                                                                              }
{******************************************************************************}
unit Net.Validator;

(*
  record/class 필드에 어트리뷰트로 검증 규칙을 선언하고 한 번에 검증.

  지원 어트리뷰트:
    [VRequired]              필수(공백/빈 문자열 금지)
    [VMin(n)]                정수/실수 최솟값
    [VMax(n)]                정수/실수 최댓값
    [VMinLength(n)]          문자열 최소 길이
    [VMaxLength(n)]          문자열 최대 길이
    [VPattern('regex')]      문자열 정규식 매칭
    [VEmail]                 이메일 형식
    [VOneOf('a,b,c')]        허용값 목록

  사용:
    type
      TLoginReq = record
        [VRequired] [VMinLength(3)] [VMaxLength(50)] [VPattern('^[a-zA-Z0-9_]+$')]
        username: string;
        [VRequired] [VMinLength(8)]
        password: string;
        [VEmail]
        email: string;
        [VMin(1)] [VMax(120)]
        age: Integer;
      end;

    var R: TLoginReq; ... ;
    var Res := TValidator.Validate<TLoginReq>(R);
    if not Res.Valid then
      for var E in Res.Errors do Writeln(E.Field, ': ', E.Message);

  HTTP 통합:
    var R := TJsonBind.ParseBody<TLoginReq>(Req);
    TValidator.ValidateOrRaise<TLoginReq>(R);   // 실패 시 EHttpStatusException(422) raise
*)

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Rtti,
  System.TypInfo,
  System.RegularExpressions,
  System.Generics.Collections;
{$ENDREGION}

type
  /// <summary>검증 관련 예외 클래스.</summary>
  EValidation = class(Exception);

  /// <summary>필수.</summary>
  VRequiredAttribute = class(TCustomAttribute);

  /// <summary>수치 필드의 최솟값 제약.</summary>
  VMinAttribute = class(TCustomAttribute)
  private FValue: Double;
  public constructor Create(const AValue: Double);
    /// <summary>최솟값.</summary>
    property Value: Double read FValue;
  end;

  /// <summary>수치 필드의 최댓값 제약.</summary>
  VMaxAttribute = class(TCustomAttribute)
  private FValue: Double;
  public constructor Create(const AValue: Double);
    /// <summary>최댓값.</summary>
    property Value: Double read FValue;
  end;

  /// <summary>문자열 필드의 최소 길이 제약.</summary>
  VMinLengthAttribute = class(TCustomAttribute)
  private FValue: Integer;
  public constructor Create(const AValue: Integer);
    /// <summary>최소 길이.</summary>
    property Value: Integer read FValue;
  end;

  /// <summary>문자열 필드의 최대 길이 제약.</summary>
  VMaxLengthAttribute = class(TCustomAttribute)
  private FValue: Integer;
  public constructor Create(const AValue: Integer);
    /// <summary>최대 길이.</summary>
    property Value: Integer read FValue;
  end;

  /// <summary>문자열 필드가 정규식 패턴과 맞아야 한다는 제약.</summary>
  VPatternAttribute = class(TCustomAttribute)
  private FPattern: string;
  public constructor Create(const APattern: string);
    /// <summary>정규식 패턴.</summary>
    property Pattern: string read FPattern;
  end;

  /// <summary>이메일 형식 제약.</summary>
  VEmailAttribute = class(TCustomAttribute);

  /// <summary>값이 허용 목록 중 하나여야 한다는 제약.</summary>
  VOneOfAttribute = class(TCustomAttribute)
  private FValuesCsv: string;
  public constructor Create(const AValuesCsv: string);
    /// <summary>허용 값 목록(쉼표로 구분).</summary>
    property ValuesCsv: string read FValuesCsv;
  end;

  /// <summary>검증 오류 하나. 필드 이름, 규칙 이름, 메시지.</summary>
  TValidationError = record
    Field: string;
    Rule: string;
    Message: string;
  end;

  /// <summary>검증 결과. 오류가 없으면 Valid 가 참이다.</summary>
  TValidationResult = record
    Valid: Boolean;
    Errors: TArray<TValidationError>;
    /// <summary>Valid 와 Errors 를 담은 JSON 문자열로 바꾼다.</summary>
    function ToJson: string;
  end;

  /// <summary>RTTI 특성(VMin 등)으로 record·class 필드를 검사하는 검증기.</summary>
  TValidator = class
  strict private
    class procedure CheckField(const AField: TRttiField; const AValue: TValue;
      var AResult: TValidationResult); static;
    class procedure AddError(var AResult: TValidationResult;
      const AField, ARule, AMsg: string); static;
  public
    /// <summary>record/class 인스턴스 검증.</summary>
    class function Validate<T>(const AInstance: T): TValidationResult; static;
    /// <summary>검증 실패 시 422 EHttpStatusException raise.</summary>
    class procedure ValidateOrRaise<T>(const AInstance: T); static;
  end;

implementation

uses
  System.Json,
  Net.HttpServer.Base;

{$REGION 'attribute constructors'}
constructor VMinAttribute.Create(const AValue: Double); begin inherited Create; FValue := AValue; end;
constructor VMaxAttribute.Create(const AValue: Double); begin inherited Create; FValue := AValue; end;
constructor VMinLengthAttribute.Create(const AValue: Integer); begin inherited Create; FValue := AValue; end;
constructor VMaxLengthAttribute.Create(const AValue: Integer); begin inherited Create; FValue := AValue; end;
constructor VPatternAttribute.Create(const APattern: string); begin inherited Create; FPattern := APattern; end;
constructor VOneOfAttribute.Create(const AValuesCsv: string); begin inherited Create; FValuesCsv := AValuesCsv; end;
{$ENDREGION}

{ TValidationResult }

function TValidationResult.ToJson: string;
var
  LObj: TJsonObject;
  LArr: TJsonArray;
  LErr: TJsonObject;
begin
  LObj := TJsonObject.Create;
  try
    LObj.B['valid'] := Valid;
    LArr := LObj.A['errors'];
    for var E in Errors do
    begin
      LErr := LArr.AddObject;
      LErr.S['field'] := E.Field;
      LErr.S['rule'] := E.Rule;
      LErr.S['message'] := E.Message;
    end;
    Result := LObj.ToJSON;
  finally
    LObj.Free;
  end;
end;

{ TValidator }

class procedure TValidator.AddError(var AResult: TValidationResult;
  const AField, ARule, AMsg: string);
var
  LErr: TValidationError;
begin
  LErr.Field := AField;
  LErr.Rule := ARule;
  LErr.Message := AMsg;
  SetLength(AResult.Errors, Length(AResult.Errors) + 1);
  AResult.Errors[High(AResult.Errors)] := LErr;
  AResult.Valid := False;
end;

class procedure TValidator.CheckField(const AField: TRttiField; const AValue: TValue;
  var AResult: TValidationResult);

  function _Num: Double;
  begin
    case AField.FieldType.TypeKind of
      tkInteger, tkInt64: Result := AValue.AsInt64;
      tkFloat: Result := AValue.AsExtended;
    else
      Result := 0;
    end;
  end;

  function _Str: string;
  begin
    if (AField.FieldType.TypeKind in [tkString, tkUString, tkLString, tkWString]) then
      Result := AValue.AsString
    else
      Result := '';
  end;

var
  LName: string;
  LAttr: TCustomAttribute;
  LStr: string;
  LNum: Double;
begin
  LName := AField.Name;

  for LAttr in AField.GetAttributes do
  begin
    if (LAttr is VRequiredAttribute) then
    begin
      LStr := _Str;
      if (AField.FieldType.TypeKind in [tkString, tkUString, tkLString, tkWString])
         and (Trim(LStr) = '') then
        AddError(AResult, LName, 'required', LName + ' is required')
      else if (AField.FieldType.TypeKind in [tkInteger, tkInt64]) and (AValue.AsInt64 = 0) then
        AddError(AResult, LName, 'required', LName + ' is required');
    end
    else if (LAttr is VMinAttribute) then
    begin
      LNum := _Num;
      if (LNum < (LAttr as VMinAttribute).Value) then
        AddError(AResult, LName, 'min',
          Format('%s must be >= %g', [LName, (LAttr as VMinAttribute).Value]));
    end
    else if (LAttr is VMaxAttribute) then
    begin
      LNum := _Num;
      if (LNum > (LAttr as VMaxAttribute).Value) then
        AddError(AResult, LName, 'max',
          Format('%s must be <= %g', [LName, (LAttr as VMaxAttribute).Value]));
    end
    else if (LAttr is VMinLengthAttribute) then
    begin
      LStr := _Str;
      if (Length(LStr) < (LAttr as VMinLengthAttribute).Value) then
        AddError(AResult, LName, 'minLength',
          Format('%s must be at least %d chars', [LName, (LAttr as VMinLengthAttribute).Value]));
    end
    else if (LAttr is VMaxLengthAttribute) then
    begin
      LStr := _Str;
      if (Length(LStr) > (LAttr as VMaxLengthAttribute).Value) then
        AddError(AResult, LName, 'maxLength',
          Format('%s must be at most %d chars', [LName, (LAttr as VMaxLengthAttribute).Value]));
    end
    else if (LAttr is VPatternAttribute) then
    begin
      LStr := _Str;
      if (LStr <> '') and not TRegEx.IsMatch(LStr, (LAttr as VPatternAttribute).Pattern) then
        AddError(AResult, LName, 'pattern', LName + ' format invalid');
    end
    else if (LAttr is VEmailAttribute) then
    begin
      LStr := _Str;
      if (LStr <> '') and not TRegEx.IsMatch(LStr,
           '^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$') then
        AddError(AResult, LName, 'email', LName + ' must be a valid email');
    end
    else if (LAttr is VOneOfAttribute) then
    begin
      LStr := _Str;
      if (LStr <> '') then
      begin
        var LOk := False;
        for var LV in (LAttr as VOneOfAttribute).ValuesCsv.Split([',']) do
          if SameText(Trim(LV), LStr) then begin LOk := True; Break; end;
        if not LOk then
          AddError(AResult, LName, 'oneOf',
            LName + ' must be one of ' + (LAttr as VOneOfAttribute).ValuesCsv);
      end;
    end;
  end;
end;

class function TValidator.Validate<T>(const AInstance: T): TValidationResult;
var
  LCtx: TRttiContext;
  LType: TRttiType;
  LField: TRttiField;
  LValue: TValue;
  LPtr: Pointer;
begin
  Result := Default(TValidationResult);
  Result.Valid := True;

  LCtx := TRttiContext.Create;
  try
    LType := LCtx.GetType(TypeInfo(T));
    if (LType = nil) then
      raise EValidation.Create('No RTTI for T');

    if (LType.TypeKind = tkRecord) then
      LPtr := @AInstance
    else if (LType.TypeKind = tkClass) then
      LPtr := PPointer(@AInstance)^
    else
      raise EValidation.Create('Validate<T>: T must be record or class');

    for LField in LType.GetFields do
    begin
      LValue := LField.GetValue(LPtr);
      CheckField(LField, LValue, Result);
    end;
  finally
    LCtx.Free;
  end;
end;

class procedure TValidator.ValidateOrRaise<T>(const AInstance: T);
var
  LRes: TValidationResult;
  LExc: EHttpStatusException;
begin
  LRes := Validate<T>(AInstance);
  if LRes.Valid then Exit;
  LExc := EHttpStatusException.Create(LRes.ToJson, 422);
  raise LExc;
end;

end.
