unit Vcl.TextEditor.Monarch.Converter;

{$REGION 'uses'}
interface

uses
  System.SysUtils,
  System.Json,
  System.JsonHelpers;
{$ENDREGION}

/// <summary>Converts Monarch JSON into TTextEditor highlighter JSON.</summary>
/// <param name="AMonarchJson">JSON string in Monarch format</param>
/// <param name="ALangName">Language name (used to generate the Sample)</param>
/// <param name="AReport">Report string with the number of tokenizer rules that could not be translated</param>
/// <returns>TTextEditor highlighter JSON string</returns>
function ConvertMonarch(const AMonarchJson, ALangName: string; out AReport: string): string;

implementation

// ---------------------------------------------------------------------------
// Helper: JSON array of strings
// ---------------------------------------------------------------------------
// Monarch 의 문자열 배열 키(keywords/typeKeywords/operators 등) 하나를
// TTextEditor KeyList 항목으로 변환해 AList 에 덧붙인다. 키가 없거나 빈 배열이면 아무것도 안 한다.
//   주의: 만들어 돌려주지 않고 받는 배열에 쓴다 — System.Json 은 부모가 자식을 소유하므로
//     따로 만들어 붙이면 소유가 둘로 갈린다.
procedure AddWordEntry(const AMonarch: TJsonObject; const AList: TJsonArray;
  const AKey, AType, AElement: string);
begin
  if not AMonarch.Contains(AKey) or (AMonarch.Types[AKey] <> jdtArray) then
    Exit;

  var LArr := AMonarch.A[AKey];
  if LArr.Count = 0 then
    Exit;

  var LEntry := AList.AddObject;
  LEntry.S['Type'] := AType;

  var LWords := LEntry.A['Words'];
  for var I := 0 to LArr.Count - 1 do
    LWords.Add(LArr.S[I]);

  LEntry.O['Attributes'].S['Element'] := AElement;
end;

// 단순 문자열 Range 항목을 AList 에 덧붙인다 (Open/Close 동일 구분자)
procedure AddStringRange(const AList: TJsonArray; const ADelimiter: string);
begin
  var LRange := AList.AddObject;
  LRange.S['Type'] := 'String';
  LRange.O['Attributes'].S['Element'] := 'String';
  LRange.O['Properties'].B['CloseOnEndOfLine'] := True;

  var LTok := LRange.O['TokenRange'];
  LTok.S['Open'] := ADelimiter;
  LTok.S['Close'] := ADelimiter;
end;

// ---------------------------------------------------------------------------
// Main converter
// ---------------------------------------------------------------------------
function ConvertMonarch(const AMonarchJson, ALangName: string; out AReport: string): string;
var
  LSkippedCount: Integer;
begin
  LSkippedCount := 0;
  AReport := '';

  var LMonarch := TJsonHelper.TryParseObj(AMonarchJson);
  if LMonarch = nil then
  begin
    AReport := 'ERROR: invalid Monarch JSON';
    Exit('');
  end;

  try
    { 주의: 위에서 아래로 만든다 — System.Json 은 O[]/A[] 를 부르면 부모가 자식을 만들어 소유하므로,
      따로 만들어 붙이던 순서가 뒤집힌다. 덕분에 실패 경로에서 풀 것이 루트 하나다. }
    var LRoot := TJsonObject.Create;
    try
      var LHighlighter := LRoot.O['Highlighter'];

      // -- Sample -----------------------------------------------------------
      var LSample := LHighlighter.A['Sample'];
      LSample.Add('-- ' + ALangName + ' sample' + #13#10);
      LSample.Add('SELECT 1;' + #13#10);
      LSample.Add('/* block comment */');

      // -- MainRules --------------------------------------------------------
      var LMainRules := LHighlighter.O['MainRules'];
      LMainRules.O['Attributes'].S['Element'] := 'Editor';

      var LSubRules := LMainRules.O['SubRules'];
      var LRangeArray := LSubRules.A['Range'];

      // 1. Line comment
      var LCommentsObj := LMonarch.PathObj('comments');
      if Assigned(LCommentsObj) then
      begin
        if LCommentsObj.Contains('lineComment') then
        begin
          var LLCRange := LRangeArray.AddObject;
          LLCRange.S['Type'] := 'LineComment';
          LLCRange.O['Attributes'].S['Element'] := 'Comment';
          LLCRange.O['Properties'].B['CloseOnEndOfLine'] := True;
          LLCRange.O['TokenRange'].S['Open'] := LCommentsObj.S['lineComment'];
        end;

        // 2. Block comment
        var LBCArr := LCommentsObj.PathArr('blockComment');
        if Assigned(LBCArr) and (LBCArr.Count >= 2) then
        begin
          var LBCRange := LRangeArray.AddObject;
          LBCRange.S['Type'] := 'BlockComment';
          LBCRange.O['Attributes'].S['Element'] := 'Comment';

          var LBCTok := LBCRange.O['TokenRange'];
          LBCTok.S['Open'] := LBCArr.S[0];
          LBCTok.S['Close'] := LBCArr.S[1];
        end;
      end;

      // 3. String ranges (single + double quote)
      AddStringRange(LRangeArray, '''');
      AddStringRange(LRangeArray, '"');

      // -- KeyList ----------------------------------------------------------
      // 4. 단어 카테고리들 (Monarch 공통 필드) → KeyList
      //    keywords/typeKeywords → ReservedWord, builtinFunctions/builtins → Method, operators → Symbol
      var LKeyListArray := LSubRules.A['KeyList'];
      for var LSpec in [
        'keywords|ReservedWord|ReservedWord',
        'typeKeywords|ReservedWord|ReservedWord',
        'builtinFunctions|ReservedWord|Method',
        'builtins|ReservedWord|Method',
        'operators|Symbol|Symbol'] do
      begin
        var LParts := LSpec.Split(['|']);
        AddWordEntry(LMonarch, LKeyListArray, LParts[0], LParts[1], LParts[2]);
      end;

      { 비어 있으면 키 자체를 없앤다 — A[] 는 부르는 것만으로 빈 배열을 만들어 둔다. }
      if LRangeArray.Count = 0 then
        LSubRules.Remove('Range');

      if LKeyListArray.Count = 0 then
        LSubRules.Remove('KeyList');

      // -- Count skipped tokenizer rules -----------------------------------
      var LTokenizerObj := LMonarch.PathObj('tokenizer');
      if Assigned(LTokenizerObj) then
      begin
        var LRootArr := LTokenizerObj.PathArr('root');
        if Assigned(LRootArr) then
          LSkippedCount := LRootArr.Count;
      end;

      AReport := Format('Skipped %d tokenizer rule(s) (states/embedded not supported)', [LSkippedCount]);

      Result := LRoot.ToJSON(False);
    finally
      LRoot.Free;
    end;
  finally
    LMonarch.Free;
  end;
end;

end.
