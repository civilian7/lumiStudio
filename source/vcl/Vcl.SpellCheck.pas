/// <summary>
///   맞춤법 검사기 — 낱말 목록에 없는 낱말을 찾아내고 <b>가까운 낱말</b>을 제안한다.
/// </summary>
/// <remarks>
///   주의: <b>사전을 품고 있지 않다.</b> 낱말 목록은 앱이 넣는다(<see cref="TSpellChecker.LoadDictionary"/>
///   또는 <c>Words</c>). 어느 언어든 목록만 주면 동작하고, 사전 데이터의 라이선스를 이 라이브러리가
///   떠안지 않는다 — 실제로 쓸 만한 사전은 대개 저작권·라이선스가 붙어 있어 함께 배포할 수 없다.
///   <para>주의: 형태소 분석을 하지 않는다 — 한국어처럼 조사·어미가 붙는 언어에서는 어간만 담은
///   목록으로는 <b>맞는 낱말도 틀렸다고 한다</b>. 그런 언어는 목록에 활용형을 함께 넣거나
///   <see cref="TSpellChecker.OnCheckWord"/> 로 판정을 가로채는 것이 맞다.</para>
///   <para>제안은 <b>편집 거리 1~2</b>(글자 바꿈·빠짐·더해짐·자리바꿈)로 찾는다.</para>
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
  /// <summary>틀린 낱말 하나의 자리.</summary>
  TSpellError = record
    /// <summary>본문에서의 시작 위치(1 기준 — 델파이 문자열 인덱스와 같다).</summary>
    Start: Integer;
    /// <summary>낱말 길이.</summary>
    Length: Integer;
    /// <summary>틀린 낱말 그대로.</summary>
    Word: string;
  end;

  /// <summary>낱말 하나의 판정을 앱이 가로채는 이벤트.</summary>
  /// <param name="ASender">검사기.</param>
  /// <param name="AWord">판정할 낱말.</param>
  /// <param name="AIsCorrect">맞는 낱말이면 True 로 둔다. 기본값은 사전 조회 결과다.</param>
  /// <param name="AHandled">True 로 두면 사전을 <b>더 보지 않는다</b>.</param>
  TSpellCheckWordEvent = procedure(ASender: TObject; const AWord: string;
    var AIsCorrect: Boolean; var AHandled: Boolean) of object;

  /// <summary>맞춤법 검사기(비주얼 아님).</summary>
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
    ///   낱말 목록 파일을 읽는다 — <b>한 줄에 한 낱말</b>(UTF-8).
    /// </summary>
    /// <param name="AFileName">읽을 파일. 없으면 예외 없이 조용히 무시한다.</param>
    /// <remarks>기존 목록에 <b>더한다</b> — 갈아 끼우려면 먼저 <c>Words.Clear</c> 한다.</remarks>
    procedure LoadDictionary(const AFileName: string);
    /// <summary>낱말 하나가 사전에 있는지.</summary>
    /// <param name="AWord">판정할 낱말.</param>
    /// <returns>맞는 낱말이면 True.</returns>
    /// <remarks>빈 낱말·너무 짧은 낱말·(설정에 따라) 숫자·대문자 약어는 <b>맞다고</b> 본다.</remarks>
    function  IsCorrect(const AWord: string): Boolean;
    /// <summary>
    ///   본문에서 틀린 낱말을 모두 찾는다.
    /// </summary>
    /// <param name="AText">검사할 본문.</param>
    /// <returns>틀린 낱말들의 자리. 사전이 비어 있으면 <b>빈 배열</b>(전부 틀렸다고 하지 않는다).</returns>
    /// <remarks>주의: 사전이 비었을 때 모든 낱말을 빨간 줄로 덮으면 화면이 못 쓰게 된다 —
    ///   그래서 그때는 아무것도 돌려주지 않는다.</remarks>
    function  Check(const AText: string): TArray<TSpellError>;
    /// <summary>
    ///   틀린 낱말에 가까운 후보를 찾는다(편집 거리 1~2).
    /// </summary>
    /// <param name="AWord">틀린 낱말.</param>
    /// <param name="AMax">최대 개수(기본 5).</param>
    /// <returns>가까운 순으로 정렬한 후보.</returns>
    function  Suggest(const AWord: string; AMax: Integer = 5): TArray<string>;
  published
    /// <summary>대소문자를 구분할지. 기본 False(구분하지 않음).</summary>
    property CaseSensitive: Boolean read FCaseSensitive write SetCaseSensitive default False;
    /// <summary>숫자가 섞인 낱말을 건너뛸지. 기본 True.</summary>
    property IgnoreNumbers: Boolean read FIgnoreNumbers write FIgnoreNumbers default True;
    /// <summary>모두 대문자인 낱말(약어)을 건너뛸지. 기본 True.</summary>
    property IgnoreUpperCase: Boolean read FIgnoreUpperCase write FIgnoreUpperCase default True;
    /// <summary>이 길이 미만은 검사하지 않는다. 기본 2.</summary>
    property MinWordLength: Integer read FMinWordLength write FMinWordLength default 2;
    /// <summary>낱말 목록. 한 줄에 하나.</summary>
    property Words: TStringList read FWords write SetWords;

    /// <summary>낱말 판정을 앱이 가로챕니다(형태소·도메인 용어 등).</summary>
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
