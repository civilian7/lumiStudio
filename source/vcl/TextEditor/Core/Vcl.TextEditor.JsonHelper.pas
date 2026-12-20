unit Vcl.TextEditor.JsonHelper;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.Json,
  Vcl.TextEditor.Consts;
{$ENDREGION}

type
  /// <summary>System.Json 값에 에디터 전용 변환을 더하는 헬퍼.
  ///   예전에는 TextEditor 가 JsonDataObjects 를 자체 포크(TextEditor.JSONDataObjects, 4천여 줄)해
  ///   그 안에 이 변환을 직접 심어 두었다. 라이브러리 본체는 core\System.Json 하나로 합치고,
  ///   VCL 색 변환처럼 <b>도메인 전용</b> 확장만 이렇게 얇은 헬퍼로 남긴다
  ///   (System.Json 은 VCL 에 의존하지 않으므로 색 변환을 그쪽에 넣지 않는다).</summary>
  TTextEditorJsonValueHelper = record helper for TJsonDataValueHelper
    /// <summary>JSON 문자열 값을 색으로 변환한다. 값이 비어 있으면 시스템 기본색.</summary>
    /// <returns>변환된 색. 빈 값이면 <c>TColors.SysDefault</c>.</returns>
    function ToColor: TColor;
    /// <summary>JSON 값을 정수로 변환한다. 숫자로 해석할 수 없으면 기본값을 돌려준다.</summary>
    /// <param name="ADefault">변환 실패 시 사용할 값.</param>
    function ToInt(const ADefault: Integer): Integer;
    /// <summary>JSON 문자열의 각 문자를 모아 문자 집합으로 만든다(구분자·기호 정의용).</summary>
    function ToSet: TTextEditorCharSet;
    /// <summary>JSON 문자열 값을 돌려준다. 비어 있으면 기본값.</summary>
    /// <param name="ADefault">값이 비었을 때 사용할 문자열.</param>
    function ToStr(const ADefault: string): string;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  Vcl.Graphics;
{$ENDREGION}

function TTextEditorJsonValueHelper.ToColor: TColor;
begin
  if string(Self).Trim.IsEmpty then
  begin
    Result := TColors.SysDefault;
  end
  else
  begin
    Result := Vcl.Graphics.StringToColor(Self);
  end;
end;

function TTextEditorJsonValueHelper.ToInt(const ADefault: Integer): Integer;
var
  LErrorCode: Integer;
begin
  Val(string(Self), Result, LErrorCode);

  if LErrorCode <> 0 then
  begin
    Result := ADefault;
  end;
end;

function TTextEditorJsonValueHelper.ToSet: TTextEditorCharSet;
begin
  Result := [];

  for var LIndex := 1 to Length(string(Self)) do
  begin
    Result := Result + [string(Self)[LIndex]];
  end;
end;

function TTextEditorJsonValueHelper.ToStr(const ADefault: string): string;
begin
  if string(Self).Trim.IsEmpty then
  begin
    Result := ADefault;
  end
  else
  begin
    Result := Self;
  end;
end;

end.
