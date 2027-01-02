{$WARN WIDECHAR_REDUCED OFF} // CharInSet is slow in loops
unit Vcl.TextEditor.Highlighter;

interface

uses
  System.Classes, System.Generics.Collections, System.RegularExpressions, System.SysUtils, Vcl.WinControls, Vcl.TextEditor.CodeFolding.Regions, Vcl.TextEditor.Consts, Vcl.TextEditor.Highlighter.Attributes,
  Vcl.TextEditor.Highlighter.Colors, Vcl.TextEditor.Highlighter.Comments, Vcl.TextEditor.Highlighter.Rules, Vcl.TextEditor.Highlighter.Token,
  Vcl.TextEditor.Lines, Vcl.TextEditor.SkipRegions, Vcl.TextEditor.Types;

type
  /// <summary>Editor setting: the syntax highlighter: which language definition colors the text.</summary>
  TTextEditorHighlighter = class(TPersistent)
  strict private
    FAllDelimiters: TTextEditorCharSet;
    FAttributes: TStringList;
    FAttributesStale: Boolean;
    FBeforePrepare: TTextEditorHighlighterPrepare;
    FBeginningOfLine: Boolean;
    FBreakTokenOnCharsetChange: Boolean;
    FBythonPreprocessor: Boolean;
    FChanged: Boolean;
    FCodeFoldingRangeCount: Integer;
    FCodeFoldingRegions: TTextEditorCodeFoldingRegions;
    FCodeFoldingVoidElements: TStringList;
    FColors: TTextEditorHighlighterColors;
    FComments: TTextEditorHighlighterComments;
    FCompletionProposalSkipRegions: TTextEditorSkipRegions;
    FEditor: TWinControl;
    FEndOfLine: Boolean;
    FExcludedWordBreakCharacters: TTextEditorCharSet;
    FFoldCloseKeyChars: TTextEditorCharSet;
    FFoldKeyChars: TTextEditorCharSet;
    FFoldOpenKeyChars: TTextEditorCharSet;
    FFoldTags: Boolean;
    FFoldCommentRuns: string;
    FCommentRunRegionItem: TTextEditorCodeFoldingRegionItem;
    FFoldSections: TArray<string>;
    FSectionRegionItem: TTextEditorCodeFoldingRegionItem;
    FIsSharedCloseFound: Boolean;
    FJSON: TStrings;
    FLine: PChar;
    FLines: TTextEditorLines;
    FLoaded: Boolean;
    FLoading: Boolean;
    FMainRules: TTextEditorRange;
    FMatchingPairHighlight: Boolean;
    FMatchingPairs: TList;
    FMaxLengthOfContinuousString: Integer;
    FName: string;
    FOptions: TTextEditorHighlighterOptions;
    FPatterns: TDictionary<string, TRegEx>;
    FPreviousEndOfLine: Boolean;
    FRange: TTextEditorRange;
    FRightToLeftToken: Boolean;
    FRunPosition: Integer;
    FSample: string;
    FSkipCloseKeyChars: TTextEditorCharSet;
    FSkipOpenKeyChars: TTextEditorCharSet;
    FSkipWhitespace: Boolean;
    FTemporaryTokens: TList;
    FToken: TTextEditorToken;
    FTokenPosition: Integer;
    { the range of the language ATag names (nil: none), or of the one the text's first line starts with (the plain one
      when it starts with none) }
    function EmbeddedLanguageByTag(const AHost: TTextEditorRange; const ATag: string): TTextEditorRange;
    function LooksLike(const APattern, AText: string): Boolean;
    function EmbeddedLanguageByText(const AHost: TTextEditorRange; const AText: string): TTextEditorRange;
    { the range of a language, its rules read and colored }
    function EmbeddedLanguage(const AHost: TTextEditorRange; const AIndex: Integer): TTextEditorRange;
    { the text of the comment that ends just before APosition of the line; '' without one }
    function CommentBefore(const APosition: Integer): string;
    { a line of a multi-line string: chooses the language at its first line, and ends it at the closing quotes }
    procedure EnterEmbeddedLine(const ALine: string);
    function GetAttributes: TStringList;
    function GetLoad: TFileName;
    /// <summary>Whether a marker that closes <paramref name="ARange"/> remains after the cursor on the current
///   line.</summary>
    /// <param name="ARange">The range about to be opened.</param>
    /// <returns>True if it remains. Also True for a range with no closing marker at all (nothing to
    ///   require).</returns>
    /// <remarks>Warning: <see cref="TTextEditorRange.CloseRequired"/> decides "open or not" with this.</remarks>
    function IsCloseTokenOnLine(const ARange: TTextEditorRange): Boolean;
    procedure AddAllAttributes(const ARange: TTextEditorRange);
    procedure AddKeywords(const AKeywords: TStringList);
    procedure FreeTemporaryTokens;
    procedure SetJSON(const AValue: TStrings);
    procedure SetLoad(const AFileName: TFileName);
    procedure UpdateAttributes(const ARange: TTextEditorRange; const AParentRange: TTextEditorRange); overload;
  protected
    function GetAttribute(const AIndex: Integer): TTextEditorHighlighterAttribute;
    procedure AddAttribute(const AHighlighterAttribute: TTextEditorHighlighterAttribute);
    procedure Prepare;
    procedure Reset;
    procedure SetCodeFoldingRangeCount(const AValue: Integer);
  public
    constructor Create(AOwner: TWinControl);
    destructor Destroy; override;
    function InCodeFoldingVoidElements(const AName: string): Boolean;
    function RangeAttribute: TTextEditorHighlighterAttribute;
    function TokenAttribute: TTextEditorHighlighterAttribute;
    function TokenLength: Integer;
    function TokenType: TTextEditorRangeType;
    procedure AddKeyChar(const AKeyCharType: TTextEditorKeyCharType; const AChar: Char);
    procedure Assign(ASource: TPersistent); override;
    procedure Clear;
    procedure CreateCodeFoldingVoidElements;
    procedure GetKeywords(var AStringList: TStringList);
    procedure GetToken(var AResult: string);
    procedure LoadFromFile(const AFileName: string);
    procedure LoadFromJSON;
    procedure LoadFromStream(const AStream: TStream; const AName: string = '');
    /// <summary>Reads and attaches now the included highlight definition deferred on a range
///   (<c>"DeferIncludes"</c>).</summary>
    /// <param name="ARange">The range being opened for the first time. If nothing is deferred, nothing happens.</param>
    /// <remarks>
    ///   <para>Warning: it is read on the main thread, synchronously, at the moment the range is first
    ///   opened (<see cref="Next"/> calls it). Range states (<c>Lines.Ranges</c>) are carried on by scanning from
    ///   the top, so if the rules are in place the moment it opens, the states of the lines below are the same
    ///   as if everything had been read from the start, and there is nothing to rescan.
    ///   Reading on a worker would mean touching the definition objects together with painting and scanning,
    ///   rescanning and repainting below after reading, and showing the code block uncolored once in between.</para>
    ///   <para>The rules read stay in this definition: editors that borrow the definition
    ///   (<c>TCodeEditor.ShareDefinitions</c>) share what was read once.</para>
    ///   <para>If reading fails (broken JSON and so on), it only logs and the range is left without the included
    ///   rules: we are in the middle of painting, so letting an exception through would break the whole paint.</para>
    /// </remarks>
    procedure LoadDeferredIncludes(const ARange: TTextEditorRange);
    procedure Next;
    procedure NextToEndOfLine;
    procedure PrepareYAMLHighlighter;
    procedure ResetRange;
    procedure SetLine(const AValue: string);
    procedure SetOption(const AOption: TTextEditorHighlighterOption; const AEnabled: Boolean);
    procedure SetRange(const AValue: Pointer);
    procedure UpdateAttributes; overload;
    property Attribute[const AIndex: Integer]: TTextEditorHighlighterAttribute read GetAttribute;
    property Attributes: TStringList read GetAttributes;
    property BeforePrepare: TTextEditorHighlighterPrepare read FBeforePrepare write FBeforePrepare;
    property BreakTokenOnCharsetChange: Boolean read FBreakTokenOnCharsetChange write FBreakTokenOnCharsetChange default True;
    property BythonPreprocessor: Boolean read FBythonPreprocessor write FBythonPreprocessor default False;
    property Changed: Boolean read FChanged write FChanged default False;
    property CodeFoldingRangeCount: Integer read FCodeFoldingRangeCount write SetCodeFoldingRangeCount;
    property CodeFoldingRegions: TTextEditorCodeFoldingRegions read FCodeFoldingRegions write FCodeFoldingRegions;
    property CodeFoldingVoidElements: TStringList read FCodeFoldingVoidElements write FCodeFoldingVoidElements;
    property Colors: TTextEditorHighlighterColors read FColors write FColors;
    property Comments: TTextEditorHighlighterComments read FComments write FComments;
    property CompletionProposalSkipRegions: TTextEditorSkipRegions read FCompletionProposalSkipRegions write FCompletionProposalSkipRegions;
    property Editor: TWinControl read FEditor;
    property EndOfLine: Boolean read FEndOfLine;
    property ExcludedWordBreakCharacters: TTextEditorCharSet read FExcludedWordBreakCharacters write FExcludedWordBreakCharacters;
    property FoldCloseKeyChars: TTextEditorCharSet read FFoldCloseKeyChars write FFoldCloseKeyChars;
    property FoldKeyChars: TTextEditorCharSet read FFoldKeyChars write FFoldKeyChars;
    property FoldOpenKeyChars: TTextEditorCharSet read FFoldOpenKeyChars write FFoldOpenKeyChars;
    property FoldTags: Boolean read FFoldTags write FFoldTags default False;
    { runs of two or more lines starting with this (Pascal: ///, the XML documentation) fold; '' none }
    property FoldCommentRuns: string read FFoldCommentRuns write FFoldCommentRuns;
    { the region item of those folds (made on first use, owned) }
    function CommentRunRegionItem: TTextEditorCodeFoldingRegionItem;
    { a class's or a record's sections fold, a line opening each (Pascal: private, strict private, public,
      published ...: lower case, words one space apart), to the next one or the end; none: no sections }
    property FoldSections: TArray<string> read FFoldSections write FFoldSections;
    { the region item of those folds (made on first use, owned) }
    function SectionRegionItem: TTextEditorCodeFoldingRegionItem;
    property IsSharedCloseFound: Boolean read FIsSharedCloseFound write FIsSharedCloseFound;
    property Lines: TTextEditorLines read FLines write FLines;
    property Loaded: Boolean read FLoaded write FLoaded;
    property Loading: Boolean read FLoading write FLoading;
    property MainRules: TTextEditorRange read FMainRules;
    property MatchingPairHighlight: Boolean read FMatchingPairHighlight write FMatchingPairHighlight default True;
    property MatchingPairs: TList read FMatchingPairs write FMatchingPairs;
    property MaxLengthOfContinuousString: Integer read FMaxLengthOfContinuousString write FMaxLengthOfContinuousString default 500;
    property Name: string read FName write FName;
    property Options: TTextEditorHighlighterOptions read FOptions write FOptions;
    property Range: TTextEditorRange read FRange;
    property RightToLeftToken: Boolean read FRightToLeftToken write FRightToLeftToken;
    property Sample: string read FSample write FSample;
    property SkipCloseKeyChars: TTextEditorCharSet read FSkipCloseKeyChars write FSkipCloseKeyChars;
    property SkipOpenKeyChars: TTextEditorCharSet read FSkipOpenKeyChars write FSkipOpenKeyChars;
    property TokenPosition: Integer read FTokenPosition;
  published
    property JSON: TStrings read FJSON write SetJSON;
    property Load: TFileName read GetLoad write SetLoad stored False;
  end;

  /// <summary>Editor setting: the color theme: loading and saving it.</summary>
  TTextEditorTheme = class(TPersistent)
  strict private
    FHighlighter: TTextEditorHighlighter;
    function GetLoad: TFileName;
    function GetSave: TFileName;
    procedure SetLoad(const AFileName: TFileName);
    procedure SetSave(const AFileName: TFileName);
  public
    constructor Create(const AHighlighter: TTextEditorHighlighter); overload;
  published
    property Load: TFileName read GetLoad write SetLoad stored False;
    property Save: TFileName read GetSave write SetSave stored False;
  end;

implementation

uses
  System.Types, System.Log, Vcl.TextEditor, Vcl.TextEditor.Highlighter.Import.JSON, Vcl.TextEditor.Language, Vcl.TextEditor.Utils;

{ TTextEditorHighlighter }

constructor TTextEditorHighlighter.Create(AOwner: TWinControl);
begin
  inherited Create;

  FAllDelimiters := TCharacterSets.DefaultDelimiters + TCharacterSets.AbsoluteDelimiters;
  FBeginningOfLine := True;
  FBreakTokenOnCharsetChange := True;
  FChanged := False;
  FCodeFoldingRangeCount := 0;
  FEditor := AOwner;
  FEndOfLine := False;
  FExcludedWordBreakCharacters := [];
  FLoaded := False;
  FLoading := False;
  FMaxLengthOfContinuousString := 500;
  FPreviousEndOfLine := False;
  FRightToLeftToken := False;

  FAttributes := TStringList.Create;
  FAttributes.Duplicates := dupIgnore;
  FAttributes.Sorted := False;

  FColors := TTextEditorHighlighterColors.Create(Self);

  FComments := TTextEditorHighlighterComments.Create;

  FCompletionProposalSkipRegions := TTextEditorSkipRegions.Create(TTextEditorSkipRegionItem);

  FJSON := TStringList.Create;
  FJSON.TrailingLineBreak := False;

  FMainRules := TTextEditorRange.Create;
  FMainRules.Parent := FMainRules;

  FRange := MainRules;

  FMatchingPairs := TList.Create;
  FTemporaryTokens := TList.Create;
end;

destructor TTextEditorHighlighter.Destroy;
begin
  Clear;

  FComments.Free;
  FMainRules.Free;
  FAttributes.Free;
  FCompletionProposalSkipRegions.Free;
  FMatchingPairs.Free;
  FPatterns.Free;
  FColors.Free;

  FreeTemporaryTokens;

  FTemporaryTokens.Free;
  FJSON.Free;
  FCommentRunRegionItem.Free;
  FSectionRegionItem.Free;

  inherited Destroy;
end;

function TTextEditorHighlighter.CommentRunRegionItem: TTextEditorCodeFoldingRegionItem;
begin
  if not Assigned(FCommentRunRegionItem) then
  begin
    FCommentRunRegionItem := TTextEditorCodeFoldingRegionItem.Create(nil);
    FCommentRunRegionItem.OpenToken := FFoldCommentRuns;
    FCommentRunRegionItem.NoSubs := True;
    FCommentRunRegionItem.ShowGuideLine := False;
  end;

  Result := FCommentRunRegionItem;
end;

function TTextEditorHighlighter.SectionRegionItem: TTextEditorCodeFoldingRegionItem;
begin
  if not Assigned(FSectionRegionItem) then
  begin
    FSectionRegionItem := TTextEditorCodeFoldingRegionItem.Create(nil);
    FSectionRegionItem.OpenToken := 'SECTION';
    FSectionRegionItem.NoSubs := True;
    FSectionRegionItem.ShowGuideLine := False;
  end;

  Result := FSectionRegionItem;
end;

procedure TTextEditorHighlighter.AddKeyChar(const AKeyCharType: TTextEditorKeyCharType; const AChar: Char);
begin
  case AKeyCharType of
    ctFoldOpen:
      begin
        FFoldOpenKeyChars := FFoldOpenKeyChars + [AChar];
        FFoldKeyChars := FFoldKeyChars + [AChar];
      end;
    ctFoldClose:
      begin
        FFoldCloseKeyChars := FFoldCloseKeyChars + [AChar];
        FFoldKeyChars := FFoldKeyChars + [AChar];
      end;
    ctSkipOpen:
      FSkipOpenKeyChars := FSkipOpenKeyChars + [AChar];
    ctSkipClose:
      FSkipCloseKeyChars := FSkipCloseKeyChars + [AChar];
  end;
end;

procedure TTextEditorHighlighter.AddKeywords(const AKeywords: TStringList);
var
  LKeyList: TTextEditorKeyList;
begin
  LKeyList := TTextEditorKeyList.Create;

  LKeyList.TokenType := ttReservedWord;

  for var LIndex := 0 to AKeywords.Count - 1 do
    LKeyList.KeyList.Add(Trim(AKeywords[LIndex]));

  LKeyList.Attribute.Element := 'ReservedWord';
  LKeyList.Attribute.ParentForeground := False;
  LKeyList.Attribute.ParentBackground := True;

  FMainRules.AddKeyList(LKeyList);
end;

procedure TTextEditorHighlighter.Assign(ASource: TPersistent);
begin
  if Assigned(ASource) and (ASource is TTextEditorHighlighter) then
  with ASource as TTextEditorHighlighter do
    Self.FJSON.Assign(FJSON)
  else
    inherited Assign(ASource);
end;

function TTextEditorHighlighter.InCodeFoldingVoidElements(const AName: string): Boolean;
begin
  Result := False;

  if Assigned(FCodeFoldingVoidElements) and (FCodeFoldingVoidElements.Count > 0) then
    Result := FCodeFoldingVoidElements.IndexOf(AName) <> -1;
end;

procedure TTextEditorHighlighter.AddAllAttributes(const ARange: TTextEditorRange);
begin
  AddAttribute(ARange.Attribute);

  for var LIndex := 0 to ARange.KeyListCount - 1 do
    AddAttribute(ARange.KeyList[LIndex].Attribute);

  for var LIndex := 0 to ARange.SetCount - 1 do
    AddAttribute(ARange.Sets[LIndex].Attribute);

  for var LIndex := 0 to ARange.RangeCount - 1 do
    AddAllAttributes(ARange.Ranges[LIndex]);
end;

function TTextEditorHighlighter.EmbeddedLanguage(const AHost: TTextEditorRange; const AIndex: Integer): TTextEditorRange;
begin
  var LIsNew: Boolean;
  Result := AHost.EmbeddedRange(AIndex, LIsNew);

  if LIsNew then
  begin
    LoadDeferredIncludes(Result);
    Result.Prepare;
    UpdateAttributes(Result, AHost);
  end;
end;

function TTextEditorHighlighter.EmbeddedLanguageByTag(const AHost: TTextEditorRange; const ATag: string): TTextEditorRange;
begin
  Result := nil;

  if ATag = '' then
    Exit;

  for var I := 0 to High(AHost.EmbeddedLanguages) do
  begin
    for var LTag in AHost.EmbeddedLanguages[I].Tags do
    begin
      if SameText(LTag, ATag) then
        Exit(EmbeddedLanguage(AHost, I));
    end;
  end;
end;

{ the first line of a string is asked again each time it is drawn: a pattern is compiled once }
function TTextEditorHighlighter.LooksLike(const APattern, AText: string): Boolean;
begin
  if APattern = '' then
    Exit(False);

  if not Assigned(FPatterns) then
    FPatterns := TDictionary<string, TRegEx>.Create;

  var LRegEx: TRegEx;

  if not FPatterns.TryGetValue(APattern, LRegEx) then
  begin
    LRegEx := TRegEx.Create(APattern, []);
    FPatterns.Add(APattern, LRegEx);
  end;

  { a line of any length: what tells the language is at its start }
  Result := LRegEx.IsMatch(Copy(AText, 1, 400));
end;

function TTextEditorHighlighter.EmbeddedLanguageByText(const AHost: TTextEditorRange; const AText: string): TTextEditorRange;
begin
  var LPlain := -1;

  for var I := 0 to High(AHost.EmbeddedLanguages) do
  begin
    for var LWords in AHost.EmbeddedLanguages[I].StartsWith do
    begin
      var LStart := Copy(AText, 1, Length(LWords));

      { all capitals or none: "Update the list" and "With regards" are not SQL }
      if ((LStart = UpperCase(LWords)) or (LStart = LowerCase(LWords))) and
        ((Length(AText) = Length(LWords)) or (AText[Length(LWords) + 1] <= ' ')) then
        Exit(EmbeddedLanguage(AHost, I));
    end;

    if LooksLike(AHost.EmbeddedLanguages[I].Matches, AText) then
      Exit(EmbeddedLanguage(AHost, I));

    if AHost.EmbeddedLanguages[I].FileName = '' then
      LPlain := I;
  end;

  if LPlain >= 0 then
    Result := EmbeddedLanguage(AHost, LPlain)
  else
    Result := AHost;
end;

function TTextEditorHighlighter.CommentBefore(const APosition: Integer): string;
begin
  Result := '';
  var LEnd := APosition - 1;

  while (LEnd >= 0) and (FLine[LEnd] <= ' ') do
    Dec(LEnd);

  if (LEnd < 1) or (FLine[LEnd] <> '}') then
    Exit;

  var LStart := LEnd - 1;

  while (LStart >= 0) and (FLine[LStart] <> '{') and (FLine[LStart] <> '}') do
    Dec(LStart);

  if (LStart >= 0) and (FLine[LStart] = '{') then
  begin
    SetString(Result, FLine + LStart + 1, LEnd - LStart - 1);
    Result := System.SysUtils.Trim(Result);
  end;
end;

{ AText without the comments it starts with, of any language a string can hold; empty when nothing follows them }
function AfterComments(const AText: string): string;
begin
  Result := AText;

  repeat
    var LClose := '';

    if Result.StartsWith('/*') then
      LClose := '*/'
    else
    if Result.StartsWith('<!--') then
      LClose := '-->'
    else
    if Result.StartsWith('//') or Result.StartsWith('-- ') or (Result = '--') then
      Exit('')
    else
      Exit;

    var LEnd := Pos(LClose, Result, 3);

    if LEnd = 0 then
      Exit('');

    Result := TrimLeft(Copy(Result, LEnd + Length(LClose), MaxInt));
  until Result = '';
end;

procedure TTextEditorHighlighter.EnterEmbeddedLine(const ALine: string);
begin
  var LHost := FRange;
  var LChoose := Assigned(FRange) and (Length(FRange.EmbeddedLanguages) > 0);

  if not LChoose then
  begin
    if not Assigned(FRange) then
      Exit;

    var LInside := FRange.Embedding;

    if Assigned(LInside) then
      LHost := LInside.EmbeddedHost
    else
    { a comment over several lines, before the text that tells the language }
    if Assigned(FRange.Parent) and (Length(FRange.Parent.EmbeddedLanguages) > 0) then
      LHost := FRange.Parent
    else
      Exit;
  end;

  var LText := TrimLeft(ALine);

  if LText = '' then
    Exit;

  { the closing quotes are the first on their line, for the compiler too: whatever the text left open ends there }
  var LQuotes := LHost.CloseToken.Symbols[0];

  if LText.StartsWith(LQuotes) and not LText.StartsWith(LQuotes + LQuotes[1]) then
  begin
    FRange := LHost;
    FRange.ClosingToken := FRange.FindToken(LQuotes);
  end
  else
  if LChoose then
  begin
    { a comment tells no language: the line stays the string's, whose rules color it, and the next one is asked }
    LText := AfterComments(LText);

    if LText <> '' then
      FRange := EmbeddedLanguageByText(LHost, LText);
  end;
end;

procedure TTextEditorHighlighter.SetLine(const AValue: string);
begin
  if hoExecuteBeforePrepare in Options then
  begin
    if Assigned(FBeforePrepare) then
      FBeforePrepare;

    Prepare;
  end
  else
  if Assigned(FRange) and not FRange.Prepared then
    Prepare;

  EnterEmbeddedLine(AValue);

  { 줄이 미뤄 둔 범위 안에서 시작하는 일은 없어야 한다(열리는 순간 읽으므로) — 바깥에서
    SetRange 로 엉뚱한 범위를 넘겨도 규칙 없이 훑지 않게 한 번 더 막는다. }
  if Assigned(FRange) and FRange.HasDeferredIncludes then
  begin
    LoadDeferredIncludes(FRange);
  end;

  FLine := PChar(AValue);
  FRunPosition := 0;
  FTokenPosition := 0;
  FEndOfLine := False;
  FBeginningOfLine := True;
  FPreviousEndOfLine := False;
  FRightToLeftToken := False;
  FToken := nil;

  Next;
end;

procedure TTextEditorHighlighter.SetJSON(const AValue: TStrings);
begin
  FJSON.Assign(AValue);
end;

procedure TTextEditorHighlighter.SetLoad(const AFileName: TFileName);
var
  LFileStream: TFileStream;
begin
  LFileStream := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone);
  try
    FJSON.LoadFromStream(LFileStream);
  finally
    LFileStream.Free;
  end;
end;

procedure TTextEditorHighlighter.FreeTemporaryTokens;
var
  LToken: TTextEditorToken;
begin
  for var LIndex := 0 to FTemporaryTokens.Count - 1 do
  begin
    LToken := TTextEditorToken(FTemporaryTokens[LIndex]);

    FreeAndNil(LToken);
  end;

  FTemporaryTokens.Clear;
end;

function TTextEditorHighlighter.IsCloseTokenOnLine(const ARange: TTextEditorRange): Boolean;
begin
  { 요구할 대상이 없으면 요구하지 않는다 — 닫는 표식이 없는 범위(<c>#</c> 제목 등)는
    <c>CloseOnEndOfLine</c> 이 줄 끝에서 닫는 것이 정상이다. }
  if not Assigned(ARange.ClosingToken) then
  begin
    Exit(True);
  end;

  var LClose := ARange.ClosingToken.Symbol;

  if LClose = '' then
  begin
    Exit(True);
  end;

  { 주의: <c>FRunPosition</c> 은 <b>여는 표식 바로 뒤</b>다 — 여기서부터 찾아야 여는 표식 자신을
    닫는 짝으로 잘못 세지 않는다(<c>**</c> 처럼 여닫이가 같은 글자일 때 걸린다). }
  var LIndex := FRunPosition;

  while FLine[LIndex] <> TControlCharacters.Null do
  begin
    if FLine[LIndex] = LClose[1] then
    begin
      var LMatched := True;

      { 주의: 어긋나는 순간 멈추므로 <c>Null</c> 너머를 읽지 않는다 — <c>Null</c> 은 어떤 글자와도
        같지 않아 그 자리에서 걸린다. }
      for var LOffset := 2 to Length(LClose) do
      begin
        if FLine[LIndex + LOffset - 1] <> LClose[LOffset] then
        begin
          LMatched := False;

          Break;
        end;
      end;

      if LMatched then
      begin
        Exit(True);
      end;
    end;

    Inc(LIndex);
  end;

  Result := False;
end;

{ 2-way SQL: AText is after a comment's opening; True when it is "name */" or "name:Type */" with the sample value of
  the parameter right after it (System.SqlMapper takes such a comment for one) }
function IsSampleParameter(AText: PChar): Boolean;

  procedure SkipSpaces;
  begin
    while CharInSet(AText^, [' ', #9]) do
      Inc(AText);
  end;

  function SkipWord: Boolean;
  begin
    Result := CharInSet(AText^, ['A'..'Z', 'a'..'z', '0'..'9', '_']) or (AText^ > #127);
    while CharInSet(AText^, ['A'..'Z', 'a'..'z', '0'..'9', '_']) or (AText^ > #127) do
      Inc(AText);
  end;

begin
  Result := False;
  SkipSpaces;
  if not SkipWord then
    Exit;
  SkipSpaces;
  if AText^ = ':' then
  begin
    Inc(AText);
    SkipSpaces;
    if not SkipWord then
      Exit;
    SkipSpaces;
  end;
  if (AText[0] <> '*') or (AText[1] <> '/') then
    Exit;
  Inc(AText, 2);
  Result := CharInSet(AText^, ['''', '(', '0'..'9', 'A'..'Z', 'a'..'z', '_']) or
    (AText^ = '-') and CharInSet(AText[1], ['0'..'9']);
end;

procedure TTextEditorHighlighter.Next;
var
  LChar: Char;
  LKeyword: PChar;
  LPosition: Integer;
  LCloseParent: Boolean;
  LParser: TTextEditorAbstractParser;
  LDelimiters: TTextEditorCharSet;
  LStartPosition: Integer;
begin
  FreeTemporaryTokens;

  if FPreviousEndOfLine then
  begin
    while Assigned(FRange) and (FRange.CloseOnEndOfLine or FRange.CloseOnTerm) do
      FRange := FRange.Parent;

    FEndOfLine := True;
    Exit;
  end;

  if Assigned(FRange) and (FRange.AlternativeCloseArrayCount > 0) then
  for var LIndex := 0 to FRange.AlternativeCloseArrayCount - 1 do
  begin
    LKeyword := PChar(FRange.AlternativeCloseArray[LIndex]);
    LPosition := FRunPosition;

    while True do
    begin
      LChar := FLine[LPosition];

      if (LChar = TControlCharacters.Null) or (LChar <> LKeyword^) then
        Break;

      Inc(LKeyword);
      Inc(LPosition);
    end;

    if LKeyword^ = TControlCharacters.Null then
    begin
      FRange := FRange.Parent;
      Break;
    end;
  end;

  FTokenPosition := FRunPosition;

  if Assigned(FRange) then
  begin
    LCloseParent := FRange.CloseParent;

    LChar := FLine[FRunPosition];

    if not FSkipWhitespace and FRange.CloseOnTerm and (LChar in FRange.Delimiters) and
      not (FRange.SkipWhitespace and (LChar in TCharacterSets.AbsoluteDelimiters)) or FRange.CloseOnAnyTerm then
    begin
      FRange := FRange.Parent;

      if Assigned(FRange) and LCloseParent then
        FRange := FRange.Parent;
    end;

    if Ord(LChar) <= TCharacters.AnsiCharHigh then
      LParser := FRange.SymbolList[AnsiChar(FRange.CaseFunct(LChar))]
    else
    case LChar of
      { Turkish special characters }
      'ç', 'Ç':
         LParser := FRange.SymbolList['C'];
      'ı', 'İ':
         LParser := FRange.SymbolList['I'];
      'ş', 'Ş':
         LParser := FRange.SymbolList['S'];
      'ğ', 'Ğ':
         LParser := FRange.SymbolList['G'];
    else
      LParser := FRange.SymbolList['a'];
    end;

    FRightToLeftToken := False;

    if not Assigned(LParser) then
      Inc(FRunPosition)
    else
    if not LParser.GetToken(FRange, FLine, FRunPosition, FToken) then
    begin
      FToken := FRange.DefaultToken;
      FSkipWhitespace := False;

      if IsRightToLeftCharacter(LChar, False) then
      begin
        FRightToLeftToken := True;

        while IsRightToLeftCharacter(FLine[FRunPosition]) do
          Inc(FRunPosition);

        while (FRunPosition > 1) and (FLine[FRunPosition - 1] in [TControlCharacters.Tab, TCharacters.Space]) do
          Dec(FRunPosition);
      end
      else
      begin
        if FRange.UseDelimitersForText then
        begin
          LDelimiters := FRange.Delimiters + [TControlCharacters.Null];
        end
        else
        begin
          LDelimiters := FAllDelimiters;
        end;
        LStartPosition := FRunPosition;

        if (FRunPosition > 0) and (FLine[FRunPosition - 1] > TControlCharacters.UnitSeparator) then
        while FRunPosition - LStartPosition < FMaxLengthOfContinuousString do
        begin
          LChar := FLine[FRunPosition];

          if (LChar in LDelimiters) or (LChar <= TControlCharacters.UnitSeparator) or FBreakTokenOnCharsetChange and
             ((Ord(FLine[FRunPosition - 1]) <= TCharacters.AnsiCharHigh) <> (Ord(LChar) <= TCharacters.AnsiCharHigh)) then
            Break;

          Inc(FRunPosition);
        end;
      end;
    end
    else
    if FRange.ClosingToken = FToken then
      FRange := FRange.Parent
    else
    if Assigned(FToken) and Assigned(FToken.OpenRule) and (FToken.OpenRule is TTextEditorRange) then
    begin
      FRange := TTextEditorRange(FToken.OpenRule);
      FRange.ClosingToken := FToken.ClosingToken;
      FSkipWhitespace := FRange.SkipWhitespaceOnce;

      if FRange.AllowedCharacters <> [] then
      begin
        while FLine[FRunPosition] in FRange.AllowedCharacters do
          Inc(FRunPosition);

        FRange := FRange.Parent;
      end
      else
      { 주의: <c>CloseRequired</c> — 닫는 짝이 이 줄에 없으면 <b>연 적이 없던 것으로 되돌린다</b>.
        되돌린 뒤 <c>DefaultToken</c> 을 주므로 여는 표식 자체도 <b>그냥 글자</b>로 그려진다
        (<c>OpenBeginningOfLine</c> 과 같은 되돌림 경로다). }
      if FRange.OpenBeginningOfLine and not FBeginningOfLine or
        FRange.OpenEndOfLine and (FLine[FRunPosition] <> TControlCharacters.Null) or
        FRange.CloseRequired and not IsCloseTokenOnLine(FRange) or
        (FRange.NotAfter <> '') and FollowsText(FLine, FLine + FTokenPosition, FRange.NotAfter) then
      begin
        FRange := FRange.Parent;
        FToken := FRange.DefaultToken;
      end
      else
      begin
        if Length(FRange.EmbeddedLanguages) > 0 then
        begin
          var LLanguage := EmbeddedLanguageByTag(FRange, CommentBefore(FTokenPosition));

          if Assigned(LLanguage) then
            FRange := LLanguage;
        end;

        if FRange.SampleComment and Assigned(FRange.Parent) and IsSampleParameter(FLine + FRunPosition) then
        begin
          var LHost := FRange.Parent;

          for var LIndex := 0 to LHost.RangeCount - 1 do
          if LHost.Ranges[LIndex].SampleParameter then
          begin
            FRange := LHost.Ranges[LIndex];
            FRange.ClosingToken := FRange.FindToken(FRange.CloseToken.Symbols[0]);
            Break;
          end;
        end;

        if FRange.HasDeferredIncludes then
          LoadDeferredIncludes(FRange);
      end;
    end;

    if Assigned(FToken) and FToken.Temporary then
      FTemporaryTokens.Add(FToken);
  end
  else
  if FLine <> '' then
    Inc(FRunPosition);

  if FBeginningOfLine and (FRunPosition >= 1) and not (FLine[FRunPosition - 1] in TCharacterSets.AbsoluteDelimiters) then
    FBeginningOfLine := False;

  if FLine[FRunPosition] = TControlCharacters.Null then
    FPreviousEndOfLine := True;
end;

function TTextEditorHighlighter.RangeAttribute: TTextEditorHighlighterAttribute;
begin
  Result := nil;

  if Assigned(FRange) then
    Result := FRange.Attribute;
end;

function TTextEditorHighlighter.TokenAttribute: TTextEditorHighlighterAttribute;
begin
  if Assigned(FToken) then
  begin
    Result := FToken.Attribute;
  end
  else
  begin
    Result := nil;
  end;
end;

procedure TTextEditorHighlighter.ResetRange;
begin
  FRange := MainRules;
end;

procedure TTextEditorHighlighter.SetCodeFoldingRangeCount(const AValue: Integer);
begin
  if FCodeFoldingRangeCount <> AValue then
  begin
    SetLength(FCodeFoldingRegions, AValue);
    FCodeFoldingRangeCount := AValue;
  end;
end;

procedure TTextEditorHighlighter.SetRange(const AValue: Pointer);
begin
  FRange := TTextEditorRange(AValue);
end;

procedure TTextEditorHighlighter.GetKeywords(var AStringList: TStringList);
var
  LKeyList: TTextEditorKeyList;
begin
  if not Assigned(AStringList) then
    Exit;

  AStringList.BeginUpdate;

  for var LIndex := 0 to FMainRules.KeyListCount - 1 do
  begin
    LKeyList := FMainRules.KeyList[LIndex];

    for var LIndex2 := 0 to LKeyList.KeyList.Count - 1 do
      AStringList.Add(LKeyList.KeyList[LIndex2]);
  end;

  AStringList.EndUpdate;
end;

function TTextEditorHighlighter.GetLoad: TFileName;
begin
  Result := STextEditorHighlighterLoadFromFile;
end;

procedure TTextEditorHighlighter.GetToken(var AResult: string);
var
  LLength: Integer;
begin
  LLength := FRunPosition - FTokenPosition;

  SetString(AResult, FLine + FTokenPosition, LLength);
end;

procedure TTextEditorHighlighter.Reset;
begin
  MainRules.Reset;
end;

function TTextEditorHighlighter.TokenType: TTextEditorRangeType;
var
  LTokenType: TTextEditorRangeType;
  LToken: string;
  LRangeKeyList: TTextEditorKeyList;
begin
  Result := ttUnspecified;

  if not Assigned(FRange) then
    Exit;

  { a string still, whatever language it holds: its names are not the program's }
  if Assigned(FRange.Embedding) then
    Exit(ttString);

  LTokenType := FRange.TokenType;

  if LTokenType <> ttUnspecified then
    Result := LTokenType
  else
  { keyword token type }
  begin
    GetToken(LToken);

    for var LIndex := 0 to FRange.KeyListCount - 1 do
    begin
      LRangeKeyList := FRange.KeyList[LIndex];

      if LRangeKeyList.KeyList.IndexOf(LToken) <> -1 then
        Exit(LRangeKeyList.TokenType);
    end;
  end;
end;

procedure TTextEditorHighlighter.Clear;
var
  LEditor: TCustomTextEditor;
begin
  FBythonPreprocessor := False;
  FFoldTags := False;
  FFoldCommentRuns := '';
  FFoldSections := nil;
  FMatchingPairHighlight := True;
  FFoldKeyChars := [#0];
  FFoldOpenKeyChars := [];
  FFoldCloseKeyChars := [];
  FSkipOpenKeyChars := [];
  FSkipCloseKeyChars := [];
  FAttributes.Clear;
  FAttributesStale := False;
  FMainRules.Clear;
  FComments.Clear;
  FCompletionProposalSkipRegions.Clear;

  for var LIndex := FMatchingPairs.Count - 1 downto 0 do
    Dispose(PTextEditorMatchingPairToken(FMatchingPairs.Items[LIndex]));

  FMatchingPairs.Clear;

  for var LIndex := FCodeFoldingRangeCount - 1 downto 0 do
  begin
    FCodeFoldingRegions[LIndex].Free;
    FCodeFoldingRegions[LIndex] := nil;
  end;

  SetLength(FCodeFoldingRegions, 0);

  CodeFoldingRangeCount := 0;

  LEditor := FEditor as TCustomTextEditor;

  LEditor.ClearMatchingPair;
  LEditor.ClearHighlightLine;

  if Assigned(FCodeFoldingVoidElements) then
    FreeAndNil(FCodeFoldingVoidElements);
end;

procedure TTextEditorHighlighter.CreateCodeFoldingVoidElements;
begin
  if not Assigned(FCodeFoldingVoidElements) then
  begin
    FCodeFoldingVoidElements := TStringList.Create;
    FCodeFoldingVoidElements.Sorted := True;
  end;
end;

procedure TTextEditorHighlighter.Prepare;
begin
  FAttributes.Clear;
  FAttributesStale := False;

  AddAllAttributes(MainRules);

  FMainRules.Reset;
  FMainRules.Prepare;
end;

procedure TTextEditorHighlighter.UpdateAttributes(const ARange: TTextEditorRange; const AParentRange: TTextEditorRange);

  procedure SetAttributes(const AAttribute: TTextEditorHighlighterAttribute; const AParentRange: TTextEditorRange);
  var
    LElement: TTextEditorHighlighterElement;
  begin
    { 주의: 색표에 없는 요소(강조 정의를 싣지 않은 편집기의 기본 규칙은 요소 이름이 비어 있다)는 건드리지 않는다 —
      못 찾은 채 대입하면 빈 레코드의 바탕 0(검정)이 들어가 첫 줄 글자 뒤에 검은 상자가 그려진다. }
    if not FColors.Elements.TryGetValue(AAttribute.Element, LElement) then
    begin
      Exit;
    end;

    // 주의: IfThen 으로 줄이지 않는다 — Assigned 검사가 AParentRange 역참조의 가드다.
    if AAttribute.ParentBackground and Assigned(AParentRange) then
    begin
      AAttribute.Background := AParentRange.Attribute.Background;
    end
    else
    begin
      AAttribute.Background := LElement.Background;
    end;

    if AAttribute.ParentForeground and Assigned(AParentRange) then
    begin
      AAttribute.Foreground := AParentRange.Attribute.Foreground;
    end
    else
    begin
      AAttribute.Foreground := LElement.Foreground;
    end;

    AAttribute.FontStyles := LElement.FontStyles;
  end;

begin
  SetAttributes(ARange.Attribute, AParentRange);

  for var LIndex := 0 to ARange.KeyListCount - 1 do
    SetAttributes(ARange.KeyList[LIndex].Attribute, ARange);

  for var LIndex := 0 to ARange.SetCount - 1 do
    SetAttributes(ARange.Sets[LIndex].Attribute, ARange);

  for var LIndex := 0 to ARange.RangeCount - 1 do
    UpdateAttributes(ARange.Ranges[LIndex], ARange);
end;

procedure TTextEditorHighlighter.UpdateAttributes;
begin
  UpdateAttributes(MainRules, nil);
end;

procedure TTextEditorHighlighter.PrepareYAMLHighlighter;
var
  LKeyList: TTextEditorKeyList;
  LPText, LPStart: PChar;
  LTextLine: string;
  LKeyWord: string;
  LInside: Boolean;
begin
  if Assigned(FLines) then
  begin
    { Parse keywords from text }
    MainRules.ClearReservedWords;

    LKeyList := TTextEditorKeyList.Create;
    try
      LKeyList.TokenType := ttReservedWord;
      LKeyList.Attribute.Element := 'ReservedWord';
      LKeyList.Attribute.ParentBackground := True;
      LKeyList.Attribute.ParentForeground := False;

      for var LLine := FLines.Count - 1 downto 0 do
      begin
        LTextLine := FLines[LLine];

        LPText := PChar(LTextLine);
        LPStart := LPText;
        Inc(LPText, LTextLine.Length);
        LInside := False;

        while LPText > LPStart do
        begin
          if (LPText^ = '"') or (LPText^ = '`') and ((LPText - 1)^ = '`') then
            LInside := not LInside;

          if not LInside and (LPText^ = ':') then
          begin
            Dec(LPText);
            { Space or tab characters }
            LKeyWord := ':';

            while (LPText >= LPStart) and (LPText^ in [TCharacters.Space, TControlCharacters.Tab]) do
            begin
              LKeyWord := LPText^ + LKeyWord;
              Dec(LPText);
            end;

            { Keyword }
            while (LPText >= LPStart) and not (LPText^ in [TCharacters.Space, TControlCharacters.Tab, '{', '(']) do
            begin
              LKeyWord := LPText^ + LKeyWord;
              Dec(LPText);
            end;

            if Vcl.TextEditor.Utils.Trim(LKeyWord) <> ':' then
              LKeyList.KeyList.Add(LKeyWord);
          end;

          Dec(LPText);
        end;
      end;
    finally
      if LKeyList.KeyList.Count > 0 then
      begin
        MainRules.AddKeyList(LKeyList);
        UpdateAttributes;
      end
      else
        LKeyList.Free;

      SetOption(hoExecuteBeforePrepare, False);
    end;
  end;
end;

procedure TTextEditorHighlighter.LoadFromFile(const AFileName: string);
var
  LFileStream: TFileStream;
begin
  FName := ChangeFileExt(ExtractFileName(AFileName), '');

  LFileStream := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone);
  try
    LoadFromStream(LFileStream);
  finally
    LFileStream.Free;
  end;
end;

procedure TTextEditorHighlighter.LoadDeferredIncludes(const ARange: TTextEditorRange);
begin
  if not Assigned(ARange) or not ARange.HasDeferredIncludes then
  begin
    Exit;
  end;

  var LImporter := TTextEditorHighlighterImportJSON.Create(Self);
  try
    try
      LImporter.ImportDeferredIncludes(ARange);
    except
      on E: Exception do
      begin
        { 주의: 삼키는 까닭: 여기는 그리기·범위 훑기 한가운데다. 올려 보내면 그리기가 매번 깨진다.
          정의를 처음부터 다 읽던 때는 이 실패가 SetLanguage 에서 났고 앱이 「강조 없이」로 견뎠다 —
          지금은 그 언어의 코드 블록만 강조 없이 남는다. }
        TLog.Instance.Error(Format(STextEditorErrorInHighlighterImport, [E.ClassName + ': ' + E.Message]), 'Editor');
      end;
    end;
  finally
    LImporter.Free;
  end;

  ARange.PrepareAgain;
  UpdateAttributes(ARange, ARange.Parent);

  { 주의: 목록은 물어볼 때 다시 짓는다 — 언어마다 정의 전체를 다시 훑으면 다 읽는 경우 그것만 12ms 다
    (코드 블록 언어 94개 실측). 강조에는 쓰이지 않는 목록이다. }
  FAttributesStale := True;
end;

function TTextEditorHighlighter.GetAttributes: TStringList;
begin
  if FAttributesStale then
  begin
    FAttributesStale := False;
    FAttributes.Clear;
    AddAllAttributes(FMainRules);
  end;

  Result := FAttributes;
end;

procedure TTextEditorHighlighter.LoadFromJSON;
var
  LStringStream: TStringStream;
begin
  if Assigned(FJSON) and FJSON.Text.Trim.IsEmpty then
    Exit;

  LStringStream := TStringStream.Create;
  try
    FJSON.SaveToStream(LStringStream);
    LoadFromStream(LStringStream);
  finally
    LStringStream.Free;
  end;
end;

procedure TTextEditorHighlighter.LoadFromStream(const AStream: TStream; const AName: string = '');
var
  LEditor: TCustomTextEditor;
  LEditorIsEmpty: Boolean;
  LKeywords: TStringList;
begin
  LEditor := FEditor as TCustomTextEditor;
  LEditorIsEmpty := LEditor.Text.IsEmpty;

  LEditor.ClearCodeFolding;

  FName := AName;
  FLoaded := False;
  FLoading := True;

  AStream.Position := 0;

  with TTextEditorHighlighterImportJSON.Create(Self) do
  try
    ImportFromStream(AStream);
  finally
    Free;
  end;

  if Assigned(LEditor.OnAdditionalKeywords) then
  begin
    LKeywords := TStringList.Create;
    try
      LEditor.OnAdditionalKeywords(LEditor, FName, LKeywords);

      if not Trim(LKeywords.Text).IsEmpty then
        AddKeywords(LKeywords);
    finally
      LKeywords.Free;
    end;
  end;

  UpdateAttributes;

  if Assigned(FBeforePrepare) then
    SetOption(hoExecuteBeforePrepare, True);

  FLoading := False;

  if not LEditorIsEmpty then
  begin
    LEditor.RescanHighlighterRanges;
    LEditor.InitCodeFolding;
  end;

  FLoaded := True;
end;

function TTextEditorHighlighter.GetAttribute(const AIndex: Integer): TTextEditorHighlighterAttribute;
begin
  Result := nil;

  var LAttributes := GetAttributes;

  if (AIndex >= 0) and (AIndex < LAttributes.Count) then
    Result := TTextEditorHighlighterAttribute(LAttributes.Objects[AIndex]);
end;

procedure TTextEditorHighlighter.AddAttribute(const AHighlighterAttribute: TTextEditorHighlighterAttribute);
begin
  FAttributes.AddObject(AHighlighterAttribute.Name, AHighlighterAttribute);
end;

procedure TTextEditorHighlighter.SetOption(const AOption: TTextEditorHighlighterOption; const AEnabled: Boolean);
begin
  if AEnabled then
    Options := Options + [AOption]
  else
    Options := Options - [AOption];
end;

procedure TTextEditorHighlighter.NextToEndOfLine;
begin
  while not FEndOfLine do
    Next;
end;

function TTextEditorHighlighter.TokenLength: Integer;
begin
  Result := FRunPosition - FTokenPosition;
end;

{ TTextEditorTheme }

constructor TTextEditorTheme.Create(const AHighlighter: TTextEditorHighlighter);
begin
  inherited Create;

  FHighlighter := AHighlighter;
end;

function TTextEditorTheme.GetLoad: TFileName;
begin
  Result := STextEditorThemeLoadFromFile;
end;

function TTextEditorTheme.GetSave: TFileName;
begin
  Result := STextEditorThemeSaveToFile;
end;

procedure TTextEditorTheme.SetLoad(const AFileName: TFileName);
begin
  if Assigned(FHighlighter) then
    FHighlighter.Colors.LoadFromFile(AFileName);
end;

procedure TTextEditorTheme.SetSave(const AFileName: TFileName);
begin
  if Assigned(FHighlighter) then
    FHighlighter.Colors.SaveToFile(AFileName);
end;

end.
