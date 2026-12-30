{$WARN WIDECHAR_REDUCED OFF} // CharInSet is slow in loops
unit Vcl.TextEditor.Highlighter.Rules;

interface

uses
  System.Classes, System.SysUtils, Vcl.TextEditor.Consts, Vcl.TextEditor.Highlighter.Attributes, Vcl.TextEditor.Highlighter.Token, Vcl.TextEditor.Types;

type
  TTextEditorRange = class;
  TTextEditorSet = class;

  TTextEditorAbstractParser = class abstract
  public
    function GetToken(const ACurrentRule: TTextEditorRange; const APLine: PChar; var ARun: Integer; var AToken: TTextEditorToken): Boolean; virtual; abstract;
  end;

  TTextEditorParser = class(TTextEditorAbstractParser)
  strict private
    FHeadNode: TTextEditorTokenNode;
    FSets: TList;
  public
    constructor Create(const AChar: Char; const AToken: TTextEditorToken; const ABreakType: TTextEditorBreakType); reintroduce; overload; virtual;
    constructor Create(const ASet: TTextEditorSet); reintroduce; overload; virtual;
    destructor Destroy; override;
    function GetToken(const ACurrentRange: TTextEditorRange; const APLine: PChar; var ARun: Integer; var AToken: TTextEditorToken): Boolean; override;
    procedure AddSet(const ASet: TTextEditorSet);
    procedure AddTokenNode(const AString: string; const AToken: TTextEditorToken; const ABreakType: TTextEditorBreakType);
    property HeadNode: TTextEditorTokenNode read FHeadNode;
    property Sets: TList read FSets;
  end;

  TTextEditorDefaultParser = class(TTextEditorAbstractParser)
  strict private
    FToken: TTextEditorToken;
  public
    constructor Create(const AToken: TTextEditorToken); reintroduce; virtual;
    destructor Destroy; override;
    function GetToken(const ACurrentRange: TTextEditorRange; const APLine: PChar; var ARun: Integer; var AToken: TTextEditorToken): Boolean; override;
    property Token: TTextEditorToken read FToken;
  end;

  TDelimitersParser = class(TTextEditorAbstractParser)
  strict private
    FToken: TTextEditorToken;
  public
    constructor Create(const AToken: TTextEditorToken); virtual;
    destructor Destroy; override;
    function GetToken(const ACurrentRange: TTextEditorRange; const APLine: PChar; var ARun: Integer; var AToken: TTextEditorToken): Boolean; override;
    property Token: TTextEditorToken read FToken;
  end;

  TTextEditorRule = class(TTextEditorAbstractRule)
  private
    FStyle: string;
    FAttribute: TTextEditorHighlighterAttribute;
  protected
    FParent: TTextEditorRange;
  public
    constructor Create;
    destructor Destroy; override;
    property Attribute: TTextEditorHighlighterAttribute read FAttribute;
    property Parent: TTextEditorRange read FParent write FParent;
    property Style: string read FStyle;
  end;

  TTextEditorKeyList = class(TTextEditorRule)
  strict private
    FKeyList: TStringList;
  public
    constructor Create;
    destructor Destroy; override;
    property KeyList: TStringList read FKeyList write FKeyList;
  end;

  TTextEditorSet = class(TTextEditorRule)
  strict private
    FCharSet: TTextEditorCharSet;
  public
    constructor Create(const ACharSet: TTextEditorCharSet = []);
    property CharSet: TTextEditorCharSet read FCharSet write FCharSet;
  end;

  TTextEditorAbstractParserArray = array [AnsiChar] of TTextEditorAbstractParser;

  /// <summary>아직 읽지 않은 포함 강조 정의(<c>"File"</c>) 한 건.</summary>
  /// <remarks>
  ///   강조 정의가 <c>"DeferIncludes": true</c> 이면 임포터가 포함 파일을 곧바로 읽지 않고 이것을
  ///   그 포함을 품은 범위에 걸어 둔다. 그 범위가 처음 열릴 때
  ///   <see cref="TTextEditorHighlighter.LoadDeferredIncludes"/> 가 읽는다.
  /// </remarks>
  TTextEditorDeferredInclude = record
    /// <summary>포함한 정의의 요소 이름 앞에 붙일 접두어(<c>"ElementPrefix"</c>).</summary>
    ElementPrefix: string;
    /// <summary>포함할 강조 정의 이름(<c>"File"</c>).</summary>
    FileName: string;
    /// <summary>그 정의에서 가져올 범위 이름(<c>"IncludeRange"</c>). MainRules 이름이면 규칙 전체.</summary>
    IncludeRange: string;
    /// <summary>하위 범위 하나를 가져올 때 그 내용을 채울 자리(임포터가 미리 만들어 둔 빈 범위).</summary>
    Target: TTextEditorRange;
  end;

  /// <summary>A language a multi-line string can hold (<c>"EmbeddedLanguages"</c> of a definition).</summary>
  TTextEditorEmbeddedLanguage = record
    /// <summary>The definition with its rules; empty: none, the text is plain.</summary>
    FileName: string;
    /// <summary>What the first line starts with when no tag names a language.</summary>
    StartsWith: TArray<string>;
    /// <summary>The comments before the string that name the language: <c>{sql} '''</c>.</summary>
    Tags: TArray<string>;
  end;

  TTextEditorCaseFunction = function(const AChar: Char): Char;
  TTextEditorStringCaseFunction = function(const AString: string): string;

  TTextEditorRange = class(TTextEditorRule)
  strict private
    FAllowedCharacters: TTextEditorCharSet;
    FAlternativeCloseArray: TTextEditorArrayOfString;
    FAlternativeCloseArrayCount: Integer;
    FCaseFunct: TTextEditorCaseFunction;
    FCaseSensitive: Boolean;
    FCloseOnAnyTerm: Boolean;
    FCloseOnEndOfLine: Boolean;
    FCloseOnTerm: Boolean;
    FCloseParent: Boolean;
    FCloseRequired: Boolean;
    FSampleComment: Boolean;
    FSampleParameter: Boolean;
    FCloseToken: TTextEditorMultiToken;
    FClosingToken: TTextEditorToken;
    FDefaultSymbols: TTextEditorDefaultParser;
    FDefaultTermSymbol: TDelimitersParser;
    FDefaultToken: TTextEditorToken;
    FDeferredIncludes: TArray<TTextEditorDeferredInclude>;
    FDelimiters: TTextEditorCharSet;
    FEmbeddedHost: TTextEditorRange;
    FEmbeddedLanguages: TArray<TTextEditorEmbeddedLanguage>;
    FEmbeddedRanges: TArray<TTextEditorRange>;
    FHereDocument: Boolean;
    FKeyList: TList;
    FOpenBeginningOfLine: Boolean;
    FOpenEndOfLine: Boolean;
    FOpenToken: TTextEditorMultiToken;
    FPrepared: Boolean;
    FRanges: TList;
    FSets: TList;
    FSkipWhitespace: Boolean;
    FSkipWhitespaceOnce: Boolean;
    FStringCaseFunct: TTextEditorStringCaseFunction;
    FSymbolList: TTextEditorAbstractParserArray;
    FTokens: TList;
    FUseDelimitersForText: Boolean;
    function GetKeyList(const AIndex: Integer): TTextEditorKeyList;
    function GetKeyListCount: Integer;
    function GetRange(const AIndex: Integer): TTextEditorRange;
    function GetRangeCount: Integer;
    function GetSet(const AIndex: Integer): TTextEditorSet;
    function GetSetCount: Integer;
    function GetToken(const AIndex: Integer): TTextEditorToken;
    procedure SetAlternativeCloseArrayCount(const AValue: Integer);
    procedure SetCaseSensitive(const AValue: Boolean);
  public
    constructor Create(const AOpenToken: string = ''; const ACloseToken: string = ''); virtual;
    destructor Destroy; override;
    function FindToken(const AString: string): TTextEditorToken;
    /// <summary>아직 읽지 않은 포함 정의가 걸려 있는가.</summary>
    function HasDeferredIncludes: Boolean;
    /// <summary>걸려 있던 포함 정의 목록을 돌려주고 비운다.</summary>
    /// <returns>걸려 있던 목록. 없으면 빈 배열.</returns>
    /// <remarks>주의: 읽기 <b>전에</b> 비운다 — 읽다가 실패해도 같은 범위가 열릴 때마다 다시 시도하지 않는다.</remarks>
    function TakeDeferredIncludes: TArray<TTextEditorDeferredInclude>;
    procedure AddDeferredInclude(const AInclude: TTextEditorDeferredInclude);
    /// <summary>The range of a language this string can hold, made at its first use.</summary>
    /// <param name="AIndex">Its index in <see cref="EmbeddedLanguages"/>.</param>
    /// <param name="AIsNew">True when it was made now: its rules are still to be read, prepared and colored.</param>
    function EmbeddedRange(const AIndex: Integer; out AIsNew: Boolean): TTextEditorRange;
    /// <summary>미뤄 읽은 포함이 끝에 붙인 범위들을, 처음부터 읽었을 때의 자리로 옮긴다.</summary>
    /// <param name="APlaceholder">그 포함의 자리 표시 범위.</param>
    /// <param name="AFirstNew">읽기 전의 <see cref="RangeCount"/> — 그 뒤가 새로 붙은 범위다.</param>
    /// <remarks>
    ///   처음부터 읽으면 포함한 범위들이 <b>자리 표시 바로 앞</b>에 놓인다(자리 표시는 내용을 읽은 뒤에
    ///   붙는다). 여는 표식이 같은 범위가 둘이면 뒤의 것이 이기므로 차례가 같아야 결과도 같다.
    /// </remarks>
    procedure PlaceIncludedRanges(const APlaceholder: TTextEditorRange; const AFirstNew: Integer);
    procedure AddKeyList(const ANewKeyList: TTextEditorKeyList);
    procedure AddRange(const ANewRange: TTextEditorRange);
    procedure AddSet(const ANewSet: TTextEditorSet);
    procedure AddToken(const AToken: TTextEditorToken);
    procedure AddTokenRange(const AOpenToken: string; AOpenTokenBreakType: TTextEditorBreakType;
      const ACloseToken: string; const ACloseTokenBreakType: TTextEditorBreakType);
    procedure Clear;
    procedure ClearReservedWords;
    procedure Prepare;
    /// <summary>이미 준비된 이 범위에 규칙이 늘었을 때, <b>이 범위만</b> 다시 준비한다.</summary>
    /// <remarks>
    ///   주의: 부모가 넣어 둔 <b>닫는 토큰은 그 객체 그대로</b> 살린다. 부모의 여는 토큰
    ///   (<c>ClosingToken</c>)과 지금 열려 있는 범위(<c>ClosingToken</c>)가 그 객체를 가리킨다 —
    ///   새로 만들면 그 둘이 해제된 객체를 가리켜 <b>범위가 닫히지 않는다</b>.
    ///   그래서 <see cref="Reset"/> 전에 그것만 떼어 두었다가 되돌린 뒤 <see cref="Prepare"/> 한다.
    ///   준비되지 않은 범위면 아무것도 하지 않는다(나중의 전체 준비가 함께 처리한다).
    /// </remarks>
    procedure PrepareAgain;
    procedure Reset;
    procedure SetDelimiters(const ADelimiters: TTextEditorCharSet);
    property AllowedCharacters: TTextEditorCharSet read FAllowedCharacters write FAllowedCharacters;
    property AlternativeCloseArray: TTextEditorArrayOfString read FAlternativeCloseArray write FAlternativeCloseArray;
    property AlternativeCloseArrayCount: Integer read FAlternativeCloseArrayCount write SetAlternativeCloseArrayCount;
    property CaseFunct: TTextEditorCaseFunction read FCaseFunct;
    property CaseSensitive: Boolean read FCaseSensitive write SetCaseSensitive;
    property CloseOnAnyTerm: Boolean read FCloseOnAnyTerm write FCloseOnAnyTerm;
    property CloseOnEndOfLine: Boolean read FCloseOnEndOfLine write FCloseOnEndOfLine;
    property CloseOnTerm: Boolean read FCloseOnTerm write FCloseOnTerm;
    property CloseParent: Boolean read FCloseParent write FCloseParent;
    /// <summary>닫는 표식이 <b>같은 줄에</b> 없으면 이 범위를 아예 열지 않는다.</summary>
    /// <remarks>
    ///   주의: <b>마크다운의 <c>**</c> 같은 <u>짝 표식</u>을 위한 것이다.</b> 이것이 없으면 짝이
    ///   없는 여는 표식 하나가 <b>줄 끝까지</b> 물들인다 — 한 문장이 두 줄에 걸치면
    ///   (<c>**앞줄</c> / <c>뒷줄** 그리고 나머지</c>) 뒷줄의 <c>**</c> 가 <b>새 범위를 열어</b>
    ///   그 뒤가 통째로 굵게 칠해졌다(사용자 신고 2026-09-08).
    ///   <para>주의: CommonMark 도 같은 규칙이다 — 짝이 없는 <c>**</c> 는 <b>그냥 글자</b>다.</para>
    ///   <para>주의: <b>여러 줄에 걸치는 범위에는 쓰지 않는다</b>(코드 울타리 <c>```</c>·주석) —
    ///   그런 범위는 닫는 표식이 <b>다음 줄에</b> 있는 것이 정상이다.</para>
    ///   <para>주의: 닫는 표식이 비어 있는 범위(<c>Close</c> 미지정)에는 걸리지 않는다 — 요구할
    ///   대상이 없다.</para>
    /// </remarks>
    property CloseRequired: Boolean read FCloseRequired write FCloseRequired;
    /// <summary>A comment of 2-way SQL: when it holds a name (<c>/* name:Type */</c>) with a sample value right after
    /// it, it is colored by the range beside it that is <see cref="SampleParameter"/>.</summary>
    property SampleComment: Boolean read FSampleComment write FSampleComment;
    /// <summary>The range a <see cref="SampleComment"/> goes to; nothing opens it by itself.</summary>
    property SampleParameter: Boolean read FSampleParameter write FSampleParameter;
    property CloseToken: TTextEditorMultiToken read FCloseToken write FCloseToken;
    property ClosingToken: TTextEditorToken read FClosingToken write FClosingToken;
    property DefaultToken: TTextEditorToken read FDefaultToken;
    property Delimiters: TTextEditorCharSet read FDelimiters write FDelimiters;
    /// <summary>This range or the one around it that holds the text of a multi-line string; nil elsewhere.</summary>
    function Embedding: TTextEditorRange;
    /// <summary>The string this range holds the text of, or nil.</summary>
    property EmbeddedHost: TTextEditorRange read FEmbeddedHost;
    property EmbeddedLanguages: TArray<TTextEditorEmbeddedLanguage> read FEmbeddedLanguages write FEmbeddedLanguages;
    property HereDocument: Boolean read FHereDocument write FHereDocument;
    property KeyListCount: Integer read GetKeyListCount;
    property KeyList[const AIndex: Integer]: TTextEditorKeyList read GetKeyList;
    property OpenBeginningOfLine: Boolean read FOpenBeginningOfLine write FOpenBeginningOfLine;
    property OpenEndOfLine: Boolean read FOpenEndOfLine write FOpenEndOfLine;
    property OpenToken: TTextEditorMultiToken read FOpenToken write FOpenToken;
    property Prepared: Boolean read FPrepared;
    property RangeCount: Integer read GetRangeCount;
    property Ranges[const AIndex: Integer]: TTextEditorRange read GetRange;
    property SetCount: Integer read GetSetCount;
    property Sets[const AIndex: Integer]: TTextEditorSet read GetSet;
    property SkipWhitespace: Boolean read FSkipWhitespace write FSkipWhitespace;
    property SkipWhitespaceOnce: Boolean read FSkipWhitespaceOnce write FSkipWhitespaceOnce;
    property StringCaseFunct: TTextEditorStringCaseFunction read FStringCaseFunct;
    property SymbolList: TTextEditorAbstractParserArray read FSymbolList;
    property Tokens[const AIndex: Integer]: TTextEditorToken read GetToken;
    property UseDelimitersForText: Boolean read FUseDelimitersForText write FUseDelimitersForText;
  end;

const
  { an include of a definition's whole rules, whatever its main range is called }
  INCLUDE_ALL_RULES = '*';

implementation

uses
  System.UITypes, Vcl.TextEditor.Utils;

{ TTextEditorParser }

constructor TTextEditorParser.Create(const AChar: Char; const AToken: TTextEditorToken;
  const ABreakType: TTextEditorBreakType);
begin
  inherited Create;

  FHeadNode := TTextEditorTokenNode.Create(AChar, AToken, ABreakType);
  FSets := TList.Create;
end;

constructor TTextEditorParser.Create(const ASet: TTextEditorSet);
begin
  inherited Create;

  FSets := TList.Create;
  AddSet(ASet);
end;

destructor TTextEditorParser.Destroy;
begin
  if Assigned(FHeadNode) then
    FreeAndNil(FHeadNode);

  FSets.Clear;

  FreeAndNil(FSets);

  inherited;
end;

procedure TTextEditorParser.AddTokenNode(const AString: string; const AToken: TTextEditorToken; const ABreakType: TTextEditorBreakType);
var
  LTokenNodeList: TTextEditorTokenNodeList;
  LTokenNode: TTextEditorTokenNode;
  LLength: Integer;
  LChar: Char;
begin
  LTokenNodeList := HeadNode.NextNodes;
  LTokenNode := nil;
  LLength := AString.Length;

  for var LIndex := 1 to LLength do
  begin
    LChar := AString[LIndex];
    LTokenNode := LTokenNodeList.FindNode(LChar);

    if not Assigned(LTokenNode) then
    begin
      LTokenNode := TTextEditorTokenNode.Create(LChar);
      LTokenNodeList.AddNode(LTokenNode);
    end;

    LTokenNodeList := LTokenNode.NextNodes;
  end;

  LTokenNode.BreakType := ABreakType;
  LTokenNode.Token := AToken;
end;

procedure TTextEditorParser.AddSet(const ASet: TTextEditorSet);
begin
  Sets.Add(ASet);
end;

function TTextEditorParser.GetToken(const ACurrentRange: TTextEditorRange; const APLine: PChar; var ARun: Integer; var AToken: TTextEditorToken): Boolean;
var
  LStartPosition: Integer;
  LCurrentTokenNode: TTextEditorTokenNode;
  LNextPosition: Integer;
  LStartTokenNode: TTextEditorTokenNode;
  LFindTokenNode: TTextEditorTokenNode;
  LPreviousPosition: Integer;
  LAllowedDelimiters: TTextEditorCharSet;
  LSet: TTextEditorSet;
  LChar: Char;
begin
  Result := False;

  LStartPosition := ARun;

  if Assigned(HeadNode) then
  begin
    LCurrentTokenNode := HeadNode;
    LNextPosition := LStartPosition;
    LStartTokenNode := nil;

    repeat
      if Assigned(LStartTokenNode) then
      begin
        LCurrentTokenNode := LStartTokenNode;
        ARun := LNextPosition;
        LStartTokenNode := nil;
      end;

      if Assigned(LCurrentTokenNode.Token) then
      begin
        LFindTokenNode := LCurrentTokenNode;
      end
      else
      begin
        LFindTokenNode := nil;
      end;

      LPreviousPosition := ARun;

      while (LCurrentTokenNode.NextNodes.Count > 0) and (APLine[ARun] <> TControlCharacters.Null) do
      begin
        Inc(ARun);

        LCurrentTokenNode := LCurrentTokenNode.NextNodes.FindNode(ACurrentRange.CaseFunct(APLine[ARun]));

        if not Assigned(LCurrentTokenNode) then
        begin
          Dec(ARun);
          Break;
        end;

        if Assigned(LCurrentTokenNode.Token) then
        begin
          LFindTokenNode := LCurrentTokenNode;
          LPreviousPosition := ARun;
        end;

        if not Assigned(LStartTokenNode) then
          if LCurrentTokenNode.Char in ACurrentRange.Delimiters then
          begin
            LStartTokenNode := LCurrentTokenNode;
            LNextPosition := ARun;
          end;
      end;

      ARun := LPreviousPosition;

      if not Assigned(LFindTokenNode) or not Assigned(LFindTokenNode.Token) or
        ((LFindTokenNode.Token.Attribute.EscapeChar <> TControlCharacters.Null) and
        (LStartPosition > 0) and (APLine[LStartPosition - 1] = LFindTokenNode.Token.Attribute.EscapeChar)) then
        Continue;

      if APLine[ARun] <> TControlCharacters.Null then
        Inc(ARun);

      if (LFindTokenNode.BreakType = btAny) or (APLine[ARun] in ACurrentRange.Delimiters) then
      begin
        AToken := LFindTokenNode.Token;
        Exit(True);
      end;
    until not Assigned(LStartTokenNode);
  end;

  LAllowedDelimiters := ACurrentRange.Delimiters;

  for var LIndex := 0 to Sets.Count - 1 do
    LAllowedDelimiters := LAllowedDelimiters - TTextEditorSet(Sets.List[LIndex]).CharSet;

  for var LIndex := 0 to Sets.Count - 1 do
  begin
    ARun := LStartPosition;
    LSet := TTextEditorSet(Sets.List[LIndex]);

    repeat
      Inc(ARun);
      LChar := APLine[ARun];
    until not (LChar in LSet.CharSet) or (LChar = TControlCharacters.Null);

    if LChar in LAllowedDelimiters then
    begin
      AToken := TTextEditorToken.Create(LSet.Attribute);
      AToken.Temporary := True;
      Exit(True);
    end;
  end;

  ARun := LStartPosition + 1;
end;

{ TTextEditorDefaultParser }

constructor TTextEditorDefaultParser.Create(const AToken: TTextEditorToken);
begin
  inherited Create;

  FToken := AToken;
end;

destructor TTextEditorDefaultParser.Destroy;
begin
  FreeAndNil(FToken);

  inherited;
end;

function TTextEditorDefaultParser.GetToken(const ACurrentRange: TTextEditorRange; const APLine: PChar; var ARun: Integer; var AToken: TTextEditorToken): Boolean;
begin
  Inc(ARun);

  Result := False;
end;

{ TDelimitersParser }

constructor TDelimitersParser.Create(const AToken: TTextEditorToken);
begin
  inherited Create;

  FToken := AToken;
end;

destructor TDelimitersParser.Destroy;
begin
  FreeAndNil(FToken);

  inherited;
end;

function TDelimitersParser.GetToken(const ACurrentRange: TTextEditorRange; const APLine: PChar; var ARun: Integer; var AToken: TTextEditorToken): Boolean;
begin
  if APLine[ARun] <> TControlCharacters.Null then
    Inc(ARun);

  AToken := Self.Token;
  Result := True;
end;

{ TTextEditorRule }

constructor TTextEditorRule.Create;
begin
  inherited;

  FAttribute := TTextEditorHighlighterAttribute.Create('');
end;

destructor TTextEditorRule.Destroy;
begin
  FAttribute.Free;
  FAttribute := nil;

  inherited;
end;

{ TTextEditorRange }

constructor TTextEditorRange.Create(const AOpenToken: string; const ACloseToken: string);
begin
  inherited Create;

  FOpenToken := TTextEditorMultiToken.Create;
  FCloseToken := TTextEditorMultiToken.Create;
  AddTokenRange(AOpenToken, btUnspecified, ACloseToken, btUnspecified);

  SetCaseSensitive(False);

  FAlternativeCloseArrayCount := 0;

  FPrepared := False;

  FRanges := TList.Create;
  FKeyList := TList.Create;
  FSets := TList.Create;
  FTokens := TList.Create;

  FDelimiters := TCharacterSets.DefaultDelimiters;
  FAllowedCharacters := [];
end;

destructor TTextEditorRange.Destroy;
begin
  Clear;
  Reset;

  FOpenToken.Free;
  FCloseToken.Free;

  FreeAndNil(FAttribute);

  FKeyList.Free;
  FSets.Free;
  FTokens.Free;
  FRanges.Free;

  inherited;
end;

procedure TTextEditorRange.AddToken(const AToken: TTextEditorToken);
var
  LLow, LHigh, LMiddle, LCompare: Integer;
  LToken: TTextEditorToken;
begin
  LLow := 0;
  LHigh := FTokens.Count - 1;

  while LLow <= LHigh do
  begin
    LMiddle := LLow + (LHigh - LLow) shr 1;
    LToken := TTextEditorToken(FTokens.Items[LMiddle]);

    LCompare := CompareStr(LToken.Symbol, AToken.Symbol);

    if LCompare < 0 then
      LLow := LMiddle + 1
    else
    if LCompare > 0 then
      LHigh := LMiddle - 1
    else
      Exit;
  end;

  FTokens.Insert(LLow, AToken);
end;

function TTextEditorRange.FindToken(const AString: string): TTextEditorToken;
var
  LLow, LHigh, LMiddle, LCompare: Integer;
  LToken: TTextEditorToken;
begin
  Result := nil;

  LLow := 0;
  LHigh := FTokens.Count - 1;

  while LLow <= LHigh do
  begin
    LMiddle := LLow + (LHigh - LLow) shr 1;
    LToken := TTextEditorToken(FTokens.Items[LMiddle]);

    LCompare := CompareStr(LToken.Symbol, AString);

    if LCompare = 0 then
      Exit(LToken)
    else
    if LCompare < 0 then
      LLow := LMiddle + 1
    else
      LHigh := LMiddle - 1;
  end;
end;

function TTextEditorRange.HasDeferredIncludes: Boolean;
begin
  Result := Length(FDeferredIncludes) > 0;
end;

function TTextEditorRange.TakeDeferredIncludes: TArray<TTextEditorDeferredInclude>;
begin
  Result := FDeferredIncludes;
  FDeferredIncludes := nil;
end;

procedure TTextEditorRange.AddDeferredInclude(const AInclude: TTextEditorDeferredInclude);
begin
  FDeferredIncludes := FDeferredIncludes + [AInclude];
end;

function TTextEditorRange.Embedding: TTextEditorRange;
begin
  Result := Self;

  while Assigned(Result) and not Assigned(Result.FEmbeddedHost) do
  begin
    if Result.Parent = Result then
      Exit(nil);

    Result := Result.Parent;
  end;
end;

function TTextEditorRange.EmbeddedRange(const AIndex: Integer; out AIsNew: Boolean): TTextEditorRange;
begin
  if Length(FEmbeddedRanges) = 0 then
    SetLength(FEmbeddedRanges, Length(FEmbeddedLanguages));

  Result := FEmbeddedRanges[AIndex];
  AIsNew := not Assigned(Result);

  if not AIsNew then
    Exit;

  Result := TTextEditorRange.Create;
  Result.FEmbeddedHost := Self;

  if FEmbeddedLanguages[AIndex].FileName = '' then
  begin
    { no rules: the string's own color }
    Result.Attribute.Element := Attribute.Element;
  end
  else
  begin
    Result.Attribute.Element := 'Editor';

    { where the import puts the definition's rules }
    var LPlace := TTextEditorRange.Create;
    Result.AddRange(LPlace);

    var LInclude: TTextEditorDeferredInclude;
    LInclude.ElementPrefix := '';
    LInclude.FileName := FEmbeddedLanguages[AIndex].FileName;
    LInclude.IncludeRange := INCLUDE_ALL_RULES;
    LInclude.Target := LPlace;
    Result.AddDeferredInclude(LInclude);
  end;

  AddRange(Result);
  FEmbeddedRanges[AIndex] := Result;
end;

procedure TTextEditorRange.PlaceIncludedRanges(const APlaceholder: TTextEditorRange; const AFirstNew: Integer);
begin
  var LPosition := FRanges.IndexOf(APlaceholder);

  if (LPosition = -1) or (LPosition >= AFirstNew) then
  begin
    Exit;
  end;

  var LNew := TList.Create;
  try
    for var LIndex := AFirstNew to FRanges.Count - 1 do
    begin
      LNew.Add(FRanges[LIndex]);
    end;

    FRanges.Count := AFirstNew;
    FRanges.Delete(LPosition);

    for var LIndex := 0 to LNew.Count - 1 do
    begin
      FRanges.Insert(LPosition + LIndex, LNew[LIndex]);
    end;

    FRanges.Insert(LPosition + LNew.Count, APlaceholder);
  finally
    LNew.Free;
  end;
end;

procedure TTextEditorRange.PrepareAgain;
begin
  if not FPrepared then
  begin
    Exit;
  end;

  var LKept := TList.Create;
  try
    if Assigned(FParent) and (FParent <> Self) then
    begin
      for var LIndex := 0 to FParent.FTokens.Count - 1 do
      begin
        var LOpenToken := TTextEditorToken(FParent.FTokens[LIndex]);

        if (LOpenToken.OpenRule = Self) and Assigned(LOpenToken.ClosingToken) and
          (LKept.IndexOf(LOpenToken.ClosingToken) = -1) then
        begin
          var LPosition := FTokens.IndexOf(LOpenToken.ClosingToken);

          if LPosition <> -1 then
          begin
            FTokens.Delete(LPosition);
            LKept.Add(LOpenToken.ClosingToken);
          end;
        end;
      end;
    end;

    Reset;

    for var LIndex := 0 to LKept.Count - 1 do
    begin
      AddToken(TTextEditorToken(LKept[LIndex]));
    end;
  finally
    LKept.Free;
  end;

  Prepare;
end;

procedure TTextEditorRange.AddRange(const ANewRange: TTextEditorRange);
begin
  FRanges.Add(ANewRange);
  ANewRange.Parent := Self;
end;

procedure TTextEditorRange.AddKeyList(const ANewKeyList: TTextEditorKeyList);
begin
  FKeyList.Add(ANewKeyList);
  ANewKeyList.Parent := Self;
end;

procedure TTextEditorRange.AddSet(const ANewSet: TTextEditorSet);
begin
  FSets.Add(ANewSet);
  ANewSet.Parent := Self;
end;

function TTextEditorRange.GetRangeCount: Integer;
begin
  Result := FRanges.Count;
end;

function TTextEditorRange.GetKeyListCount: Integer;
begin
  Result := FKeyList.Count;
end;

function TTextEditorRange.GetSetCount: Integer;
begin
  Result := FSets.Count;
end;

function TTextEditorRange.GetToken(const AIndex: Integer): TTextEditorToken;
begin
  Result := TTextEditorToken(FTokens[AIndex]);
end;

function TTextEditorRange.GetRange(const AIndex: Integer): TTextEditorRange;
begin
  Result := TTextEditorRange(FRanges[AIndex]);
end;

function TTextEditorRange.GetKeyList(const AIndex: Integer): TTextEditorKeyList;
begin
  Result := TTextEditorKeyList(FKeyList[AIndex]);
end;

function TTextEditorRange.GetSet(const AIndex: Integer): TTextEditorSet;
begin
  Result := TTextEditorSet(FSets.List[AIndex]);
end;

procedure TTextEditorRange.AddTokenRange(const AOpenToken: string; AOpenTokenBreakType: TTextEditorBreakType;
  const ACloseToken: string; const ACloseTokenBreakType: TTextEditorBreakType);
begin
  FOpenToken.AddSymbol(AOpenToken);
  FOpenToken.BreakType := AOpenTokenBreakType;
  FCloseToken.AddSymbol(ACloseToken);
  FCloseToken.BreakType := ACloseTokenBreakType;
end;

procedure TTextEditorRange.SetDelimiters(const ADelimiters: TTextEditorCharSet);
begin
  Delimiters := ADelimiters;

  for var LIndex := 0 to RangeCount - 1 do
    Ranges[LIndex].SetDelimiters(ADelimiters);
end;

procedure TTextEditorRange.SetAlternativeCloseArrayCount(const AValue: Integer);
begin
  FAlternativeCloseArrayCount := AValue;
  SetLength(FAlternativeCloseArray, AValue);
end;

procedure TTextEditorRange.SetCaseSensitive(const AValue: Boolean);
begin
  FCaseSensitive := AValue;

  if AValue then
  begin
    FCaseFunct := CaseNone;
    FStringCaseFunct := CaseStringNone;
  end
  else
  begin
    FCaseFunct := CaseUpper;
    FStringCaseFunct := AnsiUpperCase;
  end;
end;

procedure TTextEditorRange.Prepare;

  function InsertTokenDefault(const AToken: TTextEditorToken; const ARules: TTextEditorRange;
    const AAttribute: TTextEditorHighlighterAttribute): TTextEditorToken;
  begin
    Result := ARules.FindToken(AToken.Symbol);

    if Assigned(Result) then
      AToken.Free
    else
      Result := AToken;

    ARules.AddToken(Result);

    if not Assigned(Result.Attribute) then
      Result.Attribute := AAttribute;
  end;

  procedure InsertToken(const AToken: TTextEditorToken; const ARules: TTextEditorRange);
  var
    LToken: TTextEditorToken;
  begin
    LToken := ARules.FindToken(AToken.Symbol);

    if Assigned(LToken) then
    begin
      LToken.Attribute := AToken.Attribute;
      AToken.Free;
    end
    else
      ARules.AddToken(AToken);
  end;

var
  LTempToken: TTextEditorToken;
  LRange: TTextEditorRange;
  LToken: TTextEditorToken;
  LKeyList: TTextEditorKeyList;
  LAnsiChar: AnsiChar;
  LLength: Integer;
  LChar: Char;
  LBreakType: TTextEditorBreakType;
  LFirstChar: Char;
  LSymbol: string;
  LSet: TTextEditorSet;
begin
  Reset;

  FDefaultToken := TTextEditorToken.Create(Attribute);

  if Assigned(FDefaultTermSymbol) then
  begin
    FDefaultTermSymbol.Free;
    FDefaultTermSymbol := nil;
  end;

  FDefaultTermSymbol := TDelimitersParser.Create(TTextEditorToken.Create(Attribute));
  FDefaultSymbols := TTextEditorDefaultParser.Create(TTextEditorToken.Create(Attribute));

  FDelimiters := FDelimiters + TCharacterSets.AbsoluteDelimiters;

  if Assigned(FRanges) then
  begin
    for var LIndex := 0 to FRanges.Count - 1 do
    begin
      LRange := TTextEditorRange(FRanges[LIndex]);

      for var LIndex2 := 0 to LRange.FOpenToken.SymbolCount - 1 do
      begin
        LTempToken := TTextEditorToken.Create(LRange.OpenToken, LIndex2);

        LToken := InsertTokenDefault(LTempToken, Self, LRange.Attribute);
        LToken.OpenRule := LRange;

        LTempToken := TTextEditorToken.Create(LRange.CloseToken, LIndex2);

        LToken.ClosingToken := InsertTokenDefault(LTempToken, LRange, LRange.Attribute);
      end;

      LRange.Prepare;
    end;
  end;

  if Assigned(FKeyList) then
  begin
    for var LIndex := 0 to FKeyList.Count - 1 do
    begin
      LKeyList := TTextEditorKeyList(FKeyList[LIndex]);

      for var LIndex2 := 0 to LKeyList.KeyList.Count - 1 do
      begin
        LTempToken := TTextEditorToken.Create(LKeyList.Attribute);
        LTempToken.Symbol := LKeyList.KeyList[LIndex2];

        InsertToken(LTempToken, Self);
      end;
    end;
  end;

  if Assigned(FTokens) then
  begin
    for var LIndex := 0 to FTokens.Count - 1 do
    begin
      LTempToken := TTextEditorToken(FTokens[LIndex]);
      LLength := LTempToken.Symbol.Length;

      if LLength < 1 then
        Continue;

      LSymbol := LTempToken.Symbol;
      LFirstChar := LSymbol[1];

      if LFirstChar in FDelimiters then
        LBreakType := btAny
      else
      if LTempToken.BreakType <> btUnspecified then
        LBreakType := LTempToken.BreakType
      else
        LBreakType := btTerm;

      LChar := CaseFunct(LFirstChar);

      if Ord(LChar) <= TCharacters.AnsiCharHigh then
      begin
        LAnsiChar := AnsiChar(LChar);

        if not Assigned(SymbolList[LAnsiChar]) then
        begin
          if LLength = 1 then
          begin
            LToken := LTempToken;
          end
          else
          begin
            LToken := FDefaultToken;
          end;

          FSymbolList[LAnsiChar] := TTextEditorParser.Create(LFirstChar, LToken, LBreakType);
        end;

        if LSymbol[LLength] in FDelimiters then
          LBreakType := btAny;

        if LLength <> 1 then
          TTextEditorParser(SymbolList[LAnsiChar]).AddTokenNode(StringCaseFunct(Copy(LSymbol, 2)), LTempToken,
            LBreakType);
      end;
    end;
  end;

  if Assigned(FSets) and (FSets.Count > 0) then
  begin
    for var LIndex := 0 to TCharacters.AnsiCharHigh do
    begin
      LAnsiChar := AnsiChar(CaseFunct(Char(LIndex)));

      for var LIndex2 := 0 to FSets.Count - 1 do
      begin
        LSet := TTextEditorSet(FSets.List[LIndex2]);

        if LAnsiChar in LSet.CharSet then
        begin
          if Assigned(SymbolList[LAnsiChar]) then
            TTextEditorParser(SymbolList[LAnsiChar]).AddSet(LSet)
          else
            FSymbolList[LAnsiChar] := TTextEditorParser.Create(LSet);
        end;
      end;
    end;
  end;

  for var LIndex := 0 to TCharacters.AnsiCharHigh do
  begin
    LAnsiChar := AnsiChar(LIndex);

    if not Assigned(SymbolList[LAnsiChar]) then
      if LAnsiChar in FDelimiters then
      begin
        FSymbolList[LAnsiChar] := FDefaultTermSymbol;
      end
      else
      begin
        FSymbolList[LAnsiChar] := FDefaultSymbols;
      end;
  end;

  FPrepared := True;
end;

procedure TTextEditorRange.Reset;
var
  LAnsiChar: AnsiChar;
begin
  if not FPrepared then
    Exit;

  for var LIndex := 0 to TCharacters.AnsiCharHigh do
  begin
    LAnsiChar := AnsiChar(LIndex);

    if Assigned(SymbolList[LAnsiChar]) and (SymbolList[LAnsiChar] <> FDefaultTermSymbol) and
      (SymbolList[LAnsiChar] <> FDefaultSymbols) then
      FSymbolList[LAnsiChar].Free;

    FSymbolList[LAnsiChar] := nil;
  end;

  FreeAndNil(FDefaultToken);
  FreeAndNil(FDefaultTermSymbol);
  FreeAndNil(FDefaultSymbols);

  if Assigned(FRanges) then
  for var LIndex := 0 to FRanges.Count - 1 do
    TTextEditorRange(FRanges[LIndex]).Reset;

  ClearList(FTokens);
  FPrepared := False;
end;

procedure TTextEditorRange.Clear;
begin
  OpenToken.Clear;
  CloseToken.Clear;

  FCloseOnAnyTerm := False;
  FCloseOnTerm := False;
  FCloseOnEndOfLine := False;
  FCloseParent := False;
  FCloseRequired := False;
  FSampleComment := False;
  FSampleParameter := False;
  FHereDocument := False;
  FDeferredIncludes := nil;
  FEmbeddedLanguages := nil;
  FEmbeddedRanges := nil;

  Reset;

  if Assigned(FRanges) then
  for var LIndex := 0 to FRanges.Count - 1 do
    TTextEditorRange(FRanges[LIndex]).Clear;

  ClearList(FRanges);
  ClearList(FTokens);
  ClearList(FKeyList);
  ClearList(FSets);
end;

procedure TTextEditorRange.ClearReservedWords;
var
  LKeyList: TTextEditorKeyList;
begin
  if not Assigned(FKeyList) then
    Exit;

  for var LIndex := FKeyList.Count - 1 downto 0 do
  begin
    LKeyList := TTextEditorKeyList(FKeyList[LIndex]);

    if Assigned(LKeyList) and (LKeyList.TokenType = ttReservedWord) then
    begin
      LKeyList.Free;
      FKeyList.Delete(LIndex);
    end;
  end;
end;

{ TTextEditorKeyList }

constructor TTextEditorKeyList.Create;
begin
  inherited;

  FKeyList := TStringList.Create;
  FKeyList.Sorted := True;
  FAttribute.Foreground := TColors.SysWindowText;
  FAttribute.Background := TColors.SysWindow;
end;

destructor TTextEditorKeyList.Destroy;
begin
  FreeAndNil(FKeyList);

  inherited;
end;

constructor TTextEditorSet.Create(const ACharSet: TTextEditorCharSet = []);
begin
  inherited Create;

  FCharSet := ACharSet;

  FAttribute.Foreground := TColors.SysWindowText;
  FAttribute.Background := TColors.SysWindow;
end;

end.
