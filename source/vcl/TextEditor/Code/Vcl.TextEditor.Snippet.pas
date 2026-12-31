unit Vcl.TextEditor.Snippet;

{$I Vcl.TextEditor.Defines.inc}

(*
  TextEditor.SCSnippet: Monaco/LSP snippet Tier 2 engine
  ======================================================
  Supports $1/$2/$0 tab stops, ${1:default} placeholders, mirrors (multiple occurrences of the same $N kept in
  sync), and ${1|a,b|} choice (first option). Variables ($TM_* and the like) are Tier 3: handled here as
  empty or literal.

  Core design: the tab stop values (FValues[index]) are the single source; on each Tab move the current text of
  the active field is read into the value and the whole snippet area is re-rendered (area replacement). This way
  mirror sync and position shifts from editing are handled consistently without individual offset arithmetic.
  The internal render string unifies line breaks to #10 to keep (line,col) coordinate calculation stable.

  Warning: GUI behavior can only be compile-verified (headless). Checking the real key input flow at run time
  is recommended.
*)

{$REGION 'uses'}
interface

uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Generics.Defaults,
  Vcl.TextEditor,
  Vcl.TextEditor.Types;
{$ENDREGION}

type
  TSnippetNodeKind = (snkText, snkStop);

  TSnippetNode = record
    Kind: TSnippetNodeKind;
    Text: string;    // snkText: literal / snkStop: (not used; the value is in FValues)
    Index: Integer;  // snkStop: tab stop index (0 = final)
  end;

  /// <summary>One snippet expansion session. Attach to Editor and walk the tab stops with Start→Next/Prev.</summary>
  TSnippetSession = class
  strict private
    FEditor: TTextEditor;
    FNodes: TArray<TSnippetNode>;
    FValues: TDictionary<Integer, string>;
    FOrder: TArray<Integer>;          // visiting order: 1,2,...,N, then 0
    FPrimaryOffset: TDictionary<Integer, Integer>; // index → char offset of the first occurrence (0-based)
    FPrimaryLen: TDictionary<Integer, Integer>;
    FAnchor: TTextEditorTextPosition; // insertion start position
    FRender: string;                  // current render string (#10 line breaks)
    FActiveOrderIdx: Integer;
    FActiveStart: TTextEditorTextPosition;
    FActive: Boolean;

    function  AdvancePos(const AAnchor: TTextEditorTextPosition; const AText: string; const ACount: Integer): TTextEditorTextPosition;
    procedure Parse(const ABody: string);
    function  Render: string;
    function  ReadActiveValue: string;
    procedure SelectStop(const AOrderPos: Integer);
  public
    constructor Create(const AEditor: TTextEditor);
    destructor Destroy; override;

    /// <summary>Parses and inserts the snippet body and activates the first tab stop. With no tab stop, inserts
/// plain text and returns False.</summary>
    function Start(const ABody: string): Boolean;
    /// <summary>Commits the active field (mirror sync) and moves to the next tab stop. Returns False on reaching the
/// final one ($0/end), which ends the session.</summary>
    function Next: Boolean;
    /// <summary>Goes to the previous tab stop.</summary>
    function Prev: Boolean;
    /// <summary>Ends the session (the edits are kept).</summary>
    procedure Cancel;

    property Active: Boolean read FActive;
  end;

implementation

constructor TSnippetSession.Create(const AEditor: TTextEditor);
begin
  inherited Create;

  FEditor := AEditor;
  FValues := TDictionary<Integer, string>.Create;
  FPrimaryOffset := TDictionary<Integer, Integer>.Create;
  FPrimaryLen := TDictionary<Integer, Integer>.Create;
end;

destructor TSnippetSession.Destroy;
begin
  FValues.Free;
  FPrimaryOffset.Free;
  FPrimaryLen.Free;

  inherited;
end;

function TSnippetSession.AdvancePos(const AAnchor: TTextEditorTextPosition;
  const AText: string; const ACount: Integer): TTextEditorTextPosition;
begin
  Result := AAnchor;
  var LIdx := 1;
  while LIdx <= ACount do
  begin
    var LCh := AText[LIdx];
    if LCh = #13 then
    begin
      Inc(Result.Line);
      Result.Char := 1;
      if (LIdx < Length(AText)) and (AText[LIdx + 1] = #10) then
        Inc(LIdx);
    end
    else
    if LCh = #10 then
    begin
      Inc(Result.Line);
      Result.Char := 1;
    end
    else
      Inc(Result.Char);
    Inc(LIdx);
  end;
end;

procedure TSnippetSession.Parse(const ABody: string);
var
  LBuf: TStringBuilder;
  LIndices: TList<Integer>;

  procedure FlushText;
  begin
    if LBuf.Length > 0 then
    begin
      var LNode: TSnippetNode;
      LNode.Kind := snkText;
      LNode.Text := LBuf.ToString;
      LNode.Index := -1;
      FNodes := FNodes + [LNode];
      LBuf.Clear;
    end;
  end;

  procedure SeedValue(const AIndex: Integer; const ADefault: string);
  begin
    if not LIndices.Contains(AIndex) then
      LIndices.Add(AIndex);

    var LExisting: string;
    if not FValues.TryGetValue(AIndex, LExisting) then
      FValues.AddOrSetValue(AIndex, ADefault)
    else
    if (LExisting = '') and (ADefault <> '') then
      FValues.AddOrSetValue(AIndex, ADefault);
  end;

  procedure AddStop(const AIndex: Integer; const ADefault: string);
  begin
    FlushText;
    var LNode: TSnippetNode;
    LNode.Kind := snkStop;
    LNode.Text := '';
    LNode.Index := AIndex;
    FNodes := FNodes + [LNode];
    SeedValue(AIndex, ADefault);
  end;

begin
  FNodes := nil;
  FValues.Clear;
  var LBody := ABody.Replace(#13#10, #10).Replace(#13, #10);
  LBuf := TStringBuilder.Create;
  LIndices := TList<Integer>.Create;
  try
    var LPos := 1;
    var LLen := Length(LBody);
    while LPos <= LLen do
    begin
      var LCh := LBody[LPos];

      // 이스케이프: \$ \} \\
      if (LCh = '\') and (LPos < LLen) and CharInSet(LBody[LPos + 1], ['$', '}', '\']) then
      begin
        LBuf.Append(LBody[LPos + 1]);
        Inc(LPos, 2);
        Continue;
      end;

      if LCh = '$' then
      begin
        // $123 (중괄호 없는 탭스톱)
        if (LPos < LLen) and CharInSet(LBody[LPos + 1], ['0'..'9']) then
        begin
          var LNum := '';
          Inc(LPos);
          while (LPos <= LLen) and CharInSet(LBody[LPos], ['0'..'9']) do
          begin
            LNum := LNum + LBody[LPos];
            Inc(LPos);
          end;
          AddStop(StrToInt(LNum), '');
          Continue;
        end;

        // ${...}
        if (LPos < LLen) and (LBody[LPos + 1] = '{') then
        begin
          var LClose := LBody.IndexOf('}', LPos + 1); // 0-base 결과
          if LClose >= 0 then
          begin
            var LInner := LBody.Substring(LPos + 1, LClose - (LPos + 1)); // {} 안쪽
            LInner := LInner.Substring(1); // 여는 '{' 제거
            LPos := LClose + 2; // '}' 다음(1-base)

            // 숫자로 시작 → 탭스톱
            if (LInner <> '') and CharInSet(LInner[1], ['0'..'9']) then
            begin
              var LNumEnd := 1;
              while (LNumEnd <= Length(LInner)) and CharInSet(LInner[LNumEnd], ['0'..'9']) do
                Inc(LNumEnd);
              var LIdx := StrToInt(Copy(LInner, 1, LNumEnd - 1));
              var LRest := Copy(LInner, LNumEnd, MaxInt);
              var LDefault := '';
              if LRest.StartsWith(':') then
                LDefault := LRest.Substring(1)
              else
              if LRest.StartsWith('|') then
              begin
                // ${1|a,b,c|} → 첫 옵션
                var LOpts := LRest.Trim(['|']);
                var LComma := LOpts.IndexOf(',');
                if LComma >= 0 then
                  LDefault := LOpts.Substring(0, LComma)
                else
                  LDefault := LOpts;
              end;
              AddStop(LIdx, LDefault);
            end
            else
            begin
              // 변수 ${NAME} / ${NAME:default} → Tier2: default 또는 빈값을 리터럴로
              var LColon := LInner.IndexOf(':');
              if LColon >= 0 then
                LBuf.Append(LInner.Substring(LColon + 1));
            end;
            Continue;
          end;
        end;

        // 그 외 $ → 변수명($NAME) 건너뛰기 또는 리터럴 $
        if (LPos < LLen) and CharInSet(LBody[LPos + 1], ['a'..'z', 'A'..'Z', '_']) then
        begin
          Inc(LPos);
          while (LPos <= LLen) and CharInSet(LBody[LPos], ['a'..'z', 'A'..'Z', '0'..'9', '_']) do
            Inc(LPos);
          // 변수 → Tier2: 빈값
          Continue;
        end;

        LBuf.Append('$');
        Inc(LPos);
        Continue;
      end;

      LBuf.Append(LCh);
      Inc(LPos);
    end;

    FlushText;

    // 방문 순서: 양수 오름차순 + 0 은 맨 끝
    LIndices.Sort;
    FOrder := nil;
    for var LI in LIndices do
      if LI <> 0 then
        FOrder := FOrder + [LI];
    if LIndices.Contains(0) then
      FOrder := FOrder + [0];
  finally
    LBuf.Free;
    LIndices.Free;
  end;
end;

function TSnippetSession.Render: string;
var
  LSB: TStringBuilder;
begin
  FPrimaryOffset.Clear;
  FPrimaryLen.Clear;
  LSB := TStringBuilder.Create;
  try
    for var LNode in FNodes do
    begin
      if LNode.Kind = snkText then
        LSB.Append(LNode.Text)
      else
      begin
        var LVal := '';
        FValues.TryGetValue(LNode.Index, LVal);
        if not FPrimaryOffset.ContainsKey(LNode.Index) then
        begin
          FPrimaryOffset.AddOrSetValue(LNode.Index, LSB.Length);
          FPrimaryLen.AddOrSetValue(LNode.Index, Length(LVal));
        end;
        LSB.Append(LVal);
      end;
    end;
    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

function TSnippetSession.ReadActiveValue: string;
begin
  var LCaret := FEditor.TextPosition;
  // 캐럿이 필드 시작보다 앞이면(비정상) 기존 값 유지
  if (LCaret.Line < FActiveStart.Line) or
    ((LCaret.Line = FActiveStart.Line) and (LCaret.Char < FActiveStart.Char)) then
    Exit(FValues[FOrder[FActiveOrderIdx]]);

  FEditor.SelectionStartPosition := FActiveStart;
  FEditor.SelectionEndPosition := LCaret;
  Result := FEditor.SelectedText;
end;

procedure TSnippetSession.SelectStop(const AOrderPos: Integer);
begin
  var LIdx := FOrder[AOrderPos];
  var LOff := FPrimaryOffset[LIdx];
  var LLen := FPrimaryLen[LIdx];
  var LStart := AdvancePos(FAnchor, FRender, LOff);
  var LEnd := AdvancePos(FAnchor, FRender, LOff + LLen);

  FEditor.SelectionStartPosition := LStart;
  FEditor.SelectionEndPosition := LEnd;
  FEditor.TextPosition := LEnd;
  FActiveStart := LStart;
  FActiveOrderIdx := AOrderPos;
end;

function TSnippetSession.Start(const ABody: string): Boolean;
begin
  Parse(ABody);
  FRender := Render;

  // 캐럿 위치에 삽입(선택이 있으면 대체)
  FAnchor := FEditor.SelectionStartPosition;
  FEditor.SelectedText := FRender;

  if Length(FOrder) = 0 then
  begin
    // 탭스톱 없음 — 평문 삽입만
    FActive := False;
    Exit(False);
  end;

  FActive := True;
  SelectStop(0);
  Result := True;
end;

function TSnippetSession.Next: Boolean;
begin
  if not FActive then
    Exit(False);

  // 1) 활성 필드 값 확정
  var LActiveIdx := FOrder[FActiveOrderIdx];
  var LVal := ReadActiveValue;

  // 2) 현재 버퍼 내용(렌더에서 활성 primary 만 새 값으로 치환)으로 영역 끝 계산
  var LOff := FPrimaryOffset[LActiveIdx];
  var LLen := FPrimaryLen[LActiveIdx];
  var LCurBuf := Copy(FRender, 1, LOff) + LVal + Copy(FRender, LOff + LLen + 1, MaxInt);
  var LRegionEnd := AdvancePos(FAnchor, LCurBuf, Length(LCurBuf));

  // 3) 값 반영 후 전체 재렌더(미러 동기) → 영역 교체
  FValues.AddOrSetValue(LActiveIdx, LVal);
  var LNewRender := Render;
  FEditor.SelectionStartPosition := FAnchor;
  FEditor.SelectionEndPosition := LRegionEnd;
  FEditor.SelectedText := LNewRender;
  FRender := LNewRender;

  // 4) 다음 탭스톱
  Inc(FActiveOrderIdx);
  if FActiveOrderIdx > High(FOrder) then
  begin
    Cancel;
    Exit(False);
  end;

  SelectStop(FActiveOrderIdx);

  // $0(최종)에 도달하면 캐럿만 두고 세션 종료
  if FOrder[FActiveOrderIdx] = 0 then
  begin
    FActive := False;
    Exit(False);
  end;

  Result := True;
end;

function TSnippetSession.Prev: Boolean;
begin
  if (not FActive) or (FActiveOrderIdx <= 0) then
    Exit(False);

  var LActiveIdx := FOrder[FActiveOrderIdx];
  var LVal := ReadActiveValue;
  var LOff := FPrimaryOffset[LActiveIdx];
  var LLen := FPrimaryLen[LActiveIdx];
  var LCurBuf := Copy(FRender, 1, LOff) + LVal + Copy(FRender, LOff + LLen + 1, MaxInt);
  var LRegionEnd := AdvancePos(FAnchor, LCurBuf, Length(LCurBuf));

  FValues.AddOrSetValue(LActiveIdx, LVal);
  var LNewRender := Render;
  FEditor.SelectionStartPosition := FAnchor;
  FEditor.SelectionEndPosition := LRegionEnd;
  FEditor.SelectedText := LNewRender;
  FRender := LNewRender;

  Dec(FActiveOrderIdx);
  SelectStop(FActiveOrderIdx);
  Result := True;
end;

procedure TSnippetSession.Cancel;
begin
  FActive := False;
end;

end.
