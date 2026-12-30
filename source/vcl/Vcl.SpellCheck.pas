/// <summary>
///   Spell checker: finds words not in the word list and suggests close words.
/// </summary>
/// <remarks>
///   Warning: it contains no dictionary. The app provides the word list
///   (<see cref="TSpellChecker.LoadDictionary"/> or <c>Words</c>). It works with any language given a list, and this
///   library does not take on the license of dictionary data: usable dictionaries usually carry copyright and
///   license terms and cannot be redistributed.
///   <para>Warning: there is no morphological analysis: in languages where particles and endings attach, like
///   Korean, a list containing only stems would call correct words wrong. For such languages put inflected
///   forms in the list too, or intercept the judgment with <see cref="TSpellChecker.OnCheckWord"/>.</para>
///   <para>Suggestions are found by edit distance 1 to 2 (substitution, deletion, insertion,
///   transposition).</para>
/// </remarks>
unit Vcl.SpellCheck;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  System.Generics.Collections;
{$ENDREGION}

type
  /// <summary>Position of one wrong word.</summary>
  TSpellError = record
    /// <summary>Start position in the text (1-based, the same as Delphi string indexes).</summary>
    Start: Integer;
    /// <summary>Word length.</summary>
    Length: Integer;
    /// <summary>The wrong word as is.</summary>
    Word: string;
  end;

  /// <summary>Event by which the app intercepts the judgment of one word.</summary>
  /// <param name="ASender">Checker.</param>
  /// <param name="AWord">Word to judge.</param>
  /// <param name="AIsCorrect">Leave True if the word is correct. The default is the dictionary lookup result.</param>
  /// <param name="AHandled">If set True, the dictionary is not consulted further.</param>
  TSpellCheckWordEvent = procedure(ASender: TObject; const AWord: string;
    var AIsCorrect: Boolean; var AHandled: Boolean) of object;

  /// <summary>Spell checker (non-visual).</summary>
  [ComponentPlatforms(pfidWindows)]
  TSpellChecker = class(TComponent)
  private
    FCaseSensitive: Boolean;
    FIgnoreNumbers: Boolean;
    FIgnoreUpperCase: Boolean;
    FMinWordLength: Integer;
    FWordSet: TDictionary<string, Byte>;
    FWords: TStringList;

    FOnCheckWord: TSpellCheckWordEvent;
    function  Normalize(const AWord: string): string;
    procedure RebuildSet;
    procedure SetWords(AValue: TStringList);
    procedure SetCaseSensitive(AValue: Boolean);
    procedure WordsChanged(ASender: TObject);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   Reads a word list file: one word per line (UTF-8).
    /// </summary>
    /// <param name="AFileName">File to read. Silently ignored without exception if missing.</param>
    /// <remarks>Adds to the existing list: to replace it, call <c>Words.Clear</c> first.</remarks>
    procedure LoadDictionary(const AFileName: string);
    /// <summary>Whether one word is in the dictionary.</summary>
    /// <param name="AWord">Word to judge.</param>
    /// <returns>True if the word is correct.</returns>
    /// <remarks>Empty words, too short words, and (depending on settings) numbers and upper case abbreviations are
    /// considered correct.</remarks>
    function  IsCorrect(const AWord: string): Boolean;
    /// <summary>
    ///   Finds all wrong words in the text.
    /// </summary>
    /// <param name="AText">Text to check.</param>
    /// <returns>Positions of the wrong words. An empty array if the dictionary is empty (it does not call
    /// everything wrong).</returns>
    /// <remarks>Warning: covering every word with red lines when the dictionary is empty would make the screen
    ///   unusable, so nothing is returned then.</remarks>
    function  Check(const AText: string): TArray<TSpellError>;
    /// <summary>
    ///   Finds candidates close to a wrong word (edit distance 1 to 2).
    /// </summary>
    /// <param name="AWord">Wrong word.</param>
    /// <param name="AMax">Maximum count (default 5).</param>
    /// <returns>Candidates sorted by closeness.</returns>
    function  Suggest(const AWord: string; AMax: Integer = 5): TArray<string>;
  published
    /// <summary>Whether case is distinguished. Default False (not distinguished).</summary>
    property CaseSensitive: Boolean read FCaseSensitive write SetCaseSensitive default False;
    /// <summary>Whether words mixed with digits are skipped. Default True.</summary>
    property IgnoreNumbers: Boolean read FIgnoreNumbers write FIgnoreNumbers default True;
    /// <summary>Whether all upper case words (abbreviations) are skipped. Default True.</summary>
    property IgnoreUpperCase: Boolean read FIgnoreUpperCase write FIgnoreUpperCase default True;
    /// <summary>Words shorter than this are not checked. Default 2.</summary>
    property MinWordLength: Integer read FMinWordLength write FMinWordLength default 2;
    /// <summary>Word list. One per line.</summary>
    property Words: TStringList read FWords write SetWords;

    /// <summary>The app intercepts word judgment (morphology, domain terms etc.).</summary>
    property OnCheckWord: TSpellCheckWordEvent read FOnCheckWord write FOnCheckWord;
  end;

implementation

{$REGION 'uses'}
uses
  System.Character,
  System.Generics.Defaults,   { TComparer — 후보를 가까운 순으로 정렬 }
  System.Math;
{$ENDREGION}

{ 두 낱말의 편집 거리(Levenshtein). ALimit 를 넘으면 즉시 ALimit+1 을 돌려준다 —
  후보를 고르는 데 정확한 큰 값은 필요 없고, 끝까지 재면 사전 크기에 비례해 느려진다. }
function WordEditDistance(const A, B: string; ALimit: Integer): Integer;
begin
  var LLenA := Length(A);
  var LLenB := Length(B);

  { 길이 차이만으로 이미 한계를 넘으면 더 볼 것 없다. }
  if Abs(LLenA - LLenB) > ALimit then
  begin
    Exit(ALimit + 1);
  end;

  var LPrev: TArray<Integer>;
  var LCur: TArray<Integer>;
  SetLength(LPrev, LLenB + 1);
  SetLength(LCur, LLenB + 1);

  for var J := 0 to LLenB do
  begin
    LPrev[J] := J;
  end;

  for var I := 1 to LLenA do
  begin
    LCur[0] := I;
    var LRowMin := LCur[0];

    for var J := 1 to LLenB do
    begin
      var LCost := 1;
      if A[I] = B[J] then
      begin
        LCost := 0;
      end;

      LCur[J] := Min(Min(LCur[J - 1] + 1, LPrev[J] + 1), LPrev[J - 1] + LCost);

      if LCur[J] < LRowMin then
      begin
        LRowMin := LCur[J];
      end;
    end;

    { 이 줄 전체가 한계를 넘었으면 결과도 넘는다 — 조기 종료. }
    if LRowMin > ALimit then
    begin
      Exit(ALimit + 1);
    end;

    LPrev := Copy(LCur);
  end;

  Result := LPrev[LLenB];
end;

constructor TSpellChecker.Create(AOwner: TComponent);
begin
  inherited;

  FWords := TStringList.Create;
  FWords.OnChange := WordsChanged;
  FWordSet := TDictionary<string, Byte>.Create;

  FIgnoreNumbers := True;
  FIgnoreUpperCase := True;
  FMinWordLength := 2;
end;

destructor TSpellChecker.Destroy;
begin
  FreeAndNil(FWordSet);
  FreeAndNil(FWords);

  inherited;
end;

function TSpellChecker.Normalize(const AWord: string): string;
begin
  if FCaseSensitive then
  begin
    Result := AWord;
  end
  else
  begin
    Result := AWord.ToLower;
  end;
end;

procedure TSpellChecker.SetCaseSensitive(AValue: Boolean);
begin
  { 주의: 조회 집합은 이 값으로 정규화해 두었다 — 바꾸면 다시 만든다. 그러지 않으면 실행 중에 바꾼 뒤 대문자가 섞인 사전
    낱말이 전부 틀렸다고 나왔다. }
  if FCaseSensitive <> AValue then
  begin
    FCaseSensitive := AValue;
    RebuildSet;
  end;
end;

{ 낱말을 이루는 UTF-16 단위인가 — 글자·숫자, 결합 문자(NFD 의 악센트), 서로게이트(확장 한자·이모지의 반쪽). }
function IsWordUnit(AChar: Char): Boolean;
begin
  Result := AChar.IsLetterOrDigit or AChar.IsSurrogate or
    (AChar.GetUnicodeCategory in [TUnicodeCategory.ucNonSpacingMark, TUnicodeCategory.ucCombiningMark,
      TUnicodeCategory.ucEnclosingMark]);
end;

procedure TSpellChecker.RebuildSet;
begin
  FWordSet.Clear;

  for var I := 0 to FWords.Count - 1 do
  begin
    var LW := FWords[I].Trim;
    if LW <> '' then
    begin
      FWordSet.AddOrSetValue(Normalize(LW), 0);
    end;
  end;
end;

procedure TSpellChecker.WordsChanged(ASender: TObject);
begin
  { 주의: 목록이 바뀔 때마다 조회용 집합을 다시 만든다 — 목록을 그대로 훑으면 낱말 하나마다
    사전 전체를 도는 셈이라 본문이 길어지면 못 쓴다. }
  RebuildSet;
end;

procedure TSpellChecker.SetWords(AValue: TStringList);
begin
  FWords.Assign(AValue);
end;

procedure TSpellChecker.LoadDictionary(const AFileName: string);
begin
  if not FileExists(AFileName) then
  begin
    Exit;
  end;

  var LList := TStringList.Create;
  try
    LList.LoadFromFile(AFileName, TEncoding.UTF8);
    FWords.AddStrings(LList);
  finally
    LList.Free;
  end;
end;

function TSpellChecker.IsCorrect(const AWord: string): Boolean;
begin
  Result := True;

  var LWord := AWord.Trim;
  if (LWord = '') or (Length(LWord) < FMinWordLength) then
  begin
    Exit;
  end;

  { 숫자가 섞였으면 낱말이 아니다(코드·수량). }
  if FIgnoreNumbers then
  begin
    for var I := 1 to Length(LWord) do
    begin
      if LWord[I].IsDigit then
      begin
        Exit;
      end;
    end;
  end;

  { 모두 대문자면 약어로 본다. }
  if FIgnoreUpperCase and (LWord = LWord.ToUpper) and (LWord <> LWord.ToLower) then
  begin
    Exit;
  end;

  Result := FWordSet.ContainsKey(Normalize(LWord));

  { 앱이 판정을 가로챌 수 있다 — 도메인 용어·형태소 처리 자리다. }
  if Assigned(FOnCheckWord) then
  begin
    var LHandled := False;
    FOnCheckWord(Self, LWord, Result, LHandled);
  end;
end;

function TSpellChecker.Check(const AText: string): TArray<TSpellError>;
begin
  Result := nil;

  { 주의: 사전이 비어 있으면 아무것도 틀리지 않았다고 본다 — 그러지 않으면 사전을 넣기 전
    화면이 온통 빨간 줄이 된다. }
  if (FWordSet.Count = 0) and not Assigned(FOnCheckWord) then
  begin
    Exit;
  end;

  var LList := TList<TSpellError>.Create;
  try
    var I := 1;
    while I <= Length(AText) do
    begin
      { 낱말 경계 — 글자·숫자(결합 문자·서로게이트 포함)와 <b>낱말 안의</b> 아포스트로피(don't)만 낱말로 본다.
        주의: 앞뒤의 따옴표는 낱말이 아니다 — 묶으면 「'사과'」 가 사전의 「사과」 와 달라 틀렸다고 나오고 위치·길이도
        따옴표만큼 어긋났다. 주의: 한 UTF-16 단위씩 IsLetterOrDigit 로만 보면 NFD 악센트·확장 한자에서 낱말이 끊겼다. }
      if not IsWordUnit(AText[I]) then
      begin
        Inc(I);

        Continue;
      end;

      var LStart := I;
      while (I <= Length(AText)) and (IsWordUnit(AText[I]) or
        ((AText[I] = '''') and (I < Length(AText)) and IsWordUnit(AText[I + 1]))) do
      begin
        Inc(I);
      end;

      var LWord := Copy(AText, LStart, I - LStart);
      if not IsCorrect(LWord) then
      begin
        var LErr: TSpellError;
        LErr.Start := LStart;
        LErr.Length := Length(LWord);
        LErr.Word := LWord;
        LList.Add(LErr);
      end;
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

function TSpellChecker.Suggest(const AWord: string; AMax: Integer): TArray<string>;
type
  TCand = record
    Word: string;
    Dist: Integer;
  end;
begin
  Result := nil;
  if (AMax <= 0) or (AWord.Trim = '') then
  begin
    Exit;
  end;

  var LTarget := Normalize(AWord.Trim);

  { 거리 2 까지만 본다 — 그보다 멀면 사람이 "그걸 치려던 것"으로 읽지 않는다. }
  var LLimit := 2;

  var LCands := TList<TCand>.Create;
  try
    for var I := 0 to FWords.Count - 1 do
    begin
      var LW := FWords[I].Trim;
      if LW = '' then
      begin
        Continue;
      end;

      var LDist := WordEditDistance(LTarget, Normalize(LW), LLimit);
      if LDist <= LLimit then
      begin
        var LC: TCand;
        LC.Word := LW;
        LC.Dist := LDist;
        LCands.Add(LC);
      end;
    end;

    { 가까운 순 — 같은 거리면 짧은 낱말을 먼저(대개 그쪽이 기본형이다). }
    LCands.Sort(TComparer<TCand>.Construct(
      function(const A, B: TCand): Integer
      begin
        Result := A.Dist - B.Dist;
        if Result = 0 then
        begin
          Result := Length(A.Word) - Length(B.Word);
        end;
      end));

    var LCount := Min(AMax, LCands.Count);
    SetLength(Result, LCount);
    for var I := 0 to LCount - 1 do
    begin
      Result[I] := LCands[I].Word;
    end;
  finally
    LCands.Free;
  end;
end;

end.
