/// <summary>
///   델파이 객체·레코드를 로그 상세로 남긴다 — <c>TLog.Instance.LogObject(메시지, 객체)</c>, <c>LogValue&lt;T&gt;(메시지, 값)</c>.
/// </summary>
/// <remarks>
///   <para>컴포넌트(<c>TComponent</c>)는 DFM 텍스트(형식 <c>dfm</c>)로 — 자식 컴포넌트와 published 속성을 그대로 볼 수 있다.
///   그 밖의 객체·레코드는 RTTI 필드를 JSON(형식 <c>json</c>)으로, 맨 앞에 <c>"$class"</c>(레코드는 <c>"$type"</c>)를 둔다.
///   로그 뷰어는 형식에 맞는 문법 강조로 보인다.</para>
///   <para>주의: 객체 상태는 <b>부른 스레드에서</b> 읽는다 — 다른 스레드가 고치는 중인 객체는 넘기지 않는다.</para>
///   <para>주의: 받는 쪽이 없거나(<c>Enabled</c>) 레벨이 낮으면 직렬화하지 않는다. 직렬화가 실패하면(순환 참조·지원하지 않는 형)
///   클래스 이름과 <c>ToString</c> 만 남긴다 — 로그 때문에 예외가 나지 않는다.</para>
///   <para>주의: 클래스 헬퍼다 — 같은 범위에서 <c>TLog</c> 의 다른 헬퍼와 함께 쓸 수 없다.</para>
/// </remarks>
unit System.Log.Objects;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Log;
{$ENDREGION}

type
  /// <summary>객체·레코드를 상세로 남기는 <c>TLog</c> 확장.</summary>
  TLogObjectHelper = class helper for TLog
  public
    /// <summary>객체를 상세로 남긴다 — 컴포넌트는 DFM, 그 밖은 필드 JSON.</summary>
    /// <param name="AText">한 줄 메시지.</param>
    /// <param name="AObject">남길 객체. nil 이면 메시지만.</param>
    /// <param name="ALevel">레벨.</param>
    /// <param name="ATag">분류 태그.</param>
    procedure LogObject(const AText: string; AObject: TObject; ALevel: TLogLevel = llInfo; const ATag: string = '');
    /// <summary>레코드(또는 형을 아는 객체)를 필드 JSON 으로 남긴다.</summary>
    /// <param name="AText">한 줄 메시지.</param>
    /// <param name="AValue">남길 값.</param>
    /// <param name="ALevel">레벨.</param>
    /// <param name="ATag">분류 태그.</param>
    procedure LogValue<T>(const AText: string; const AValue: T; ALevel: TLogLevel = llInfo; const ATag: string = '');
  end;

/// <summary>객체의 상세 텍스트와 형식(<c>dfm</c>·<c>json</c>·<c>text</c>)을 만든다. 로그 밖에서도 쓴다.</summary>
/// <param name="AObject">객체.</param>
/// <param name="ADetailType">상세 형식.</param>
/// <returns>상세 텍스트.</returns>
function SCLogObjectDetail(AObject: TObject; out ADetailType: string): string;

implementation

{$REGION 'uses'}
uses
  System.TypInfo,
  System.Json,
  System.JsonMapper;
{$ENDREGION}

function ComponentToDfm(AComponent: TComponent): string;
begin
  var LBinary := TMemoryStream.Create;
  try
    LBinary.WriteComponent(AComponent);
    LBinary.Position := 0;
    var LText := TStringStream.Create('', TEncoding.UTF8);
    try
      ObjectBinaryToText(LBinary, LText);
      Result := LText.DataString;
    finally
      LText.Free;
    end;
  finally
    LBinary.Free;
  end;
end;

function SCLogObjectDetail(AObject: TObject; out ADetailType: string): string;
begin
  ADetailType := 'text';
  if not Assigned(AObject) then
  begin
    Exit('nil');
  end;

  try
    if AObject is TComponent then
    begin
      ADetailType := 'dfm';
      Exit(ComponentToDfm(TComponent(AObject)));
    end;

    var LJson := TJsonMapper.ObjectToJson(AObject);
    try
      LJson.S['$class'] := AObject.ClassName;
      ADetailType := 'json';
      Result := LJson.ToJSON(True);
    finally
      LJson.Free;
    end;
  except
    on E: Exception do
    begin
      // 순환 참조·지원하지 않는 형 — 로그 때문에 예외가 나면 안 된다. 알 수 있는 것만 남긴다.
      ADetailType := 'text';
      Result := AObject.ClassName + ': ' + AObject.ToString + sLineBreak + E.ClassName + ': ' + E.Message;
    end;
  end;
end;

procedure TLogObjectHelper.LogObject(const AText: string; AObject: TObject; ALevel: TLogLevel; const ATag: string);
var
  LType: string;
begin
  if not Enabled(ALevel) then
  begin
    Exit;
  end;

  var LDetail := SCLogObjectDetail(AObject, LType);
  LogDetail(AText, LDetail, ALevel, ATag, LType);
end;

procedure TLogObjectHelper.LogValue<T>(const AText: string; const AValue: T; ALevel: TLogLevel; const ATag: string);
begin
  if not Enabled(ALevel) then
  begin
    Exit;
  end;

  var LDetail := '';
  var LType := 'json';
  try
    var LJson := TJsonMapper.ToJson<T>(AValue);
    try
      LJson.S['$type'] := string(PTypeInfo(TypeInfo(T)).Name);
      LDetail := LJson.ToJSON(True);
    finally
      LJson.Free;
    end;
  except
    on E: Exception do
    begin
      LType := 'text';
      LDetail := string(PTypeInfo(TypeInfo(T)).Name) + sLineBreak + E.ClassName + ': ' + E.Message;
    end;
  end;

  LogDetail(AText, LDetail, ALevel, ATag, LType);
end;

end.
