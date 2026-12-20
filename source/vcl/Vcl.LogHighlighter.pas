/// <summary>
///   로그 한 줄을 규칙(정규식)으로 토큰화해 색·스타일 세그먼트 배열로 분해하는
///   엔진. UI/테마에 의존하지 않으며 DUnitX로 단위테스트한다.
/// </summary>
unit Vcl.LogHighlighter;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.UITypes,
  System.RegularExpressions,
  System.Generics.Defaults,
  Vcl.Controls,
  System.Generics.Collections;
{$ENDREGION}

const
  /// <summary>세그먼트가 뷰어의 기본 글자색/무배경을 사용하도록 지시하는 센티넬.
  ///   실제 RGB 색과 겹치지 않는 값이므로 사용자 규칙의 Color/BgColor 로 이 값을 쓰지 말 것.</summary>
  clLogDefault = TColor($20000000);

type
  /// <summary>토큰화된 한 조각. Color/BgColor가 clLogDefault면 기본값을 사용한다.</summary>
  TLogSegment = record
    Text: string;
    Color: TColor;
    BgColor: TColor;
    Bold: Boolean;
    Italic: Boolean;
    /// <summary>이 조각이 <b>링크</b>인지(매칭된 규칙의 <c>IsLink</c>).</summary>
    IsLink: Boolean;
    /// <summary>링크에 딸린 사용자 값(규칙의 <c>LinkData</c>). 이벤트로 그대로 전달된다.</summary>
    LinkData: string;
  end;

  /// <summary>강조 규칙 한 건(정규식 + 시각 속성). 컬렉션 항목으로 디자인타임 편집 가능.</summary>
  TLogHighlightRule = class(TCollectionItem)
  private
    FPattern: string;
    FColor: TColor;
    FBgColor: TColor;
    FBold: Boolean;
    FItalic: Boolean;
    FEnabled: Boolean;
    FRegEx: TRegEx;
    FRegExValid: Boolean;
    FRegExDirty: Boolean;
    FDefaultKind: Integer;
    FIsLink: Boolean;
    FLinkData: string;
    procedure SetBgColor(AValue: TColor);
    procedure SetBold(AValue: Boolean);
    procedure SetColor(AValue: TColor);
    procedure SetEnabled(AValue: Boolean);
    procedure SetItalic(AValue: Boolean);

    function  GetRegEx: TRegEx;
    procedure ReadDefaultKind(AReader: TReader);
    procedure SetPattern(const AValue: string);
    procedure WriteDefaultKind(AWriter: TWriter);
  protected
    procedure DefineProperties(AFiler: TFiler); override;
    function GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;

    procedure Assign(ASource: TPersistent); override;

    /// <summary><c>RegEx</c>를 처음 읽거나 패턴 변경 후 읽을 때 컴파일한다. 이후에는 캐시된 정규식을 반환한다.</summary>
    property RegEx: TRegEx read GetRegEx;
    /// <summary>마지막 컴파일 시도에서 비어 있지 않은 패턴의 컴파일에 성공했는지 나타낸다.</summary>
    /// <remarks>주의: 패턴을 바꿔도 이 값은 바로 갱신되지 않으므로 먼저 <c>RegEx</c>를 읽어야 한다.</remarks>
    property RegExValid: Boolean read FRegExValid;
    /// <summary>테마에 맞춰 글자색을 갱신할 때 사용하는 내장 규칙 식별자. 사용자 규칙은 0이다.</summary>
    property DefaultKind: Integer read FDefaultKind write FDefaultKind;
  published
    /// <summary>강조할 텍스트를 찾는 정규식 패턴. 비어 있거나 컴파일에 실패하면 토큰화에서 건너뛴다.</summary>
    property Pattern: string read FPattern write SetPattern;
    /// <summary>매칭된 텍스트의 글자색. <c>clLogDefault</c>면 뷰어의 기본 글자색을 사용한다.</summary>
    property Color: TColor read FColor write SetColor default clLogDefault;
    /// <summary>매칭된 텍스트의 배경색. <c>clLogDefault</c>면 배경을 칠하지 않는다.</summary>
    property BgColor: TColor read FBgColor write SetBgColor default clLogDefault;
    /// <summary>매칭된 텍스트를 굵게 표시할지 지정한다.</summary>
    property Bold: Boolean read FBold write SetBold default False;
    /// <summary>매칭된 텍스트를 기울임꼴로 표시할지 지정한다.</summary>
    property Italic: Boolean read FItalic write SetItalic default False;
    /// <summary>토큰화할 때 이 규칙을 적용할지 지정한다.</summary>
    property Enabled: Boolean read FEnabled write SetEnabled default True;
    /// <summary>
    ///   매칭된 텍스트를 <b>링크</b>로 다룰지(기본 False). 밑줄로 그려지고 클릭하면
    ///   <c>TLogViewer.OnLinkClick</c> 이 발생합니다.
    /// </summary>
    /// <remarks>
    ///   주의: 링크 판별을 <b>정규식 규칙에 얹은</b> 이유: URL 자동탐지로 한정하면 파일 경로·티켓
    ///   번호·스택 프레임 같은 <b>앱마다 다른 것</b>을 링크로 만들 수 없다. 이미 있는
    ///   <c>Pattern</c> 을 재사용하므로 새 판별 기전을 만들지 않는다.
    /// </remarks>
    property IsLink: Boolean read FIsLink write FIsLink default False;
    /// <summary>
    ///   링크에 딸릴 사용자 값. 클릭 이벤트로 그대로 전달돼, 무엇으로 점프할지 앱이 정한다.
    /// </summary>
    property LinkData: string read FLinkData write FLinkData;
  end;

  /// <summary>강조 규칙 컬렉션. Update 시 소유 하이라이터에 변경을 통지한다.</summary>
  TLogHighlightRules = class(TControlOwnedCollection)
  private
    function GetItem(AIndex: Integer): TLogHighlightRule;
  protected
    procedure Update(AItem: TCollectionItem); override;
  public
    /// <summary>기본 속성으로 새 강조 규칙을 컬렉션 끝에 추가하고 반환한다.</summary>
    function Add: TLogHighlightRule; overload;
    /// <summary>정규식과 색을 지정해 규칙을 추가합니다(코드 조립용).</summary>
    /// <param name="APattern">정규식 패턴. 잘못된 식이면 <c>RegExValid</c> 가 False 가 된다.</param>
    /// <param name="AColor">글자색.</param>
    /// <param name="ABold">굵게 표시할지.</param>
    /// <returns>추가된 규칙.</returns>
    function Add(const APattern: string; AColor: TColor;
      ABold: Boolean = False): TLogHighlightRule; overload;
    /// <summary>0부터 시작하는 인덱스로 컬렉션의 강조 규칙을 가져온다.</summary>
    property Items[AIndex: Integer]: TLogHighlightRule read GetItem; default;
  end;

  /// <summary>토큰화 엔진. Rules로 규칙을 관리하고 Tokenize로 세그먼트를 만든다.</summary>
  [ComponentPlatforms(pfidWindows)]
  TLogHighlighter = class(TComponent)
  private
    FRules: TLogHighlightRules;
    FOnChange: TNotifyEvent;
    function MakeDefaultSeg(const AText: string): TLogSegment;
    procedure SetRules(AValue: TLogHighlightRules);
    function  IsRulesStored: Boolean;
  protected
    procedure DoChange; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>로그 한 줄을 색·스타일 세그먼트 배열로 분해한다. 빈 문자열이면 빈 배열.</summary>
    function  Tokenize(const AText: string): TArray<TLogSegment>;
    /// <summary>자주 쓰는 패턴을 내장 기본 규칙으로 추가한다.</summary>
    procedure AddDefaultRules(ADark: Boolean);
    /// <summary>DefaultKind>0 인 내장 규칙의 색만 테마에 맞게 갱신한다.</summary>
    procedure RefreshThemeColors(ADark: Boolean);

    /// <summary>규칙 변경을 구독자(OnChange)에게 통지합니다.</summary>
    procedure Changed;
  published
    /// <summary>토큰화에 사용하는 강조 규칙 컬렉션. 대입하면 소유 컬렉션에 규칙을 복사한다.</summary>
    property Rules: TLogHighlightRules read FRules write SetRules stored IsRulesStored;
    /// <summary>규칙 컬렉션이 변경을 통지하거나 <c>Changed</c>가 호출될 때 발생하는 이벤트.</summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

implementation

type
  // 내장 규칙 식별자(테마 색 갱신용)
  TDefaultKind = (
    dkNumber,
    dkHex,
    dkString,
    dkBracket,
    dkUrl,
    dkBool
  );

const
  // 패턴은 테마 무관, 색만 테마별로 결정
  DEFAULT_PATTERNS: array[TDefaultKind] of string = (
    // 부호(±)는 앞이 비단어 문자일 때만 매칭됨(\b 가 부호 뒤에 위치). 로그 표시 용도로는 충분.
    '[-+]?\b\d+(\.\d+)?\b',
    '(0[xX][0-9A-Fa-f]+)|(#[0-9A-Fa-f]{3,8}\b)',
    '"[^"]*"|''[^'']*''',
    '\[[^\]]+\]',
    '(https?|ftp|file)://\S+|[A-Za-z]:\\[^\s]+',
    '\b(true|false|null|nil|none)\b'
  );

function DefaultColor(AKind: TDefaultKind; ADark: Boolean): TColor;
begin
  if ADark then
  begin
    case AKind of
      dkNumber:  Result := $A8CEB0;
      dkHex:     Result := $C8A8E0;
      dkString:  Result := $7EC8E3;
      dkBracket: Result := $D0B070;
      dkUrl:     Result := $E0A060;
      dkBool:    Result := $6090F0;
    else
      Result := clLogDefault;
    end;
  end
  else
  begin
    case AKind of
      dkNumber:  Result := $208040;
      dkHex:     Result := $803090;
      dkString:  Result := $1060A0;
      dkBracket: Result := $806020;
      dkUrl:     Result := $1040C0;
      dkBool:    Result := $2030B0;
    else
      Result := clLogDefault;
    end;
  end;
end;

{$REGION 'TLogHighlightRule'}
procedure TLogHighlightRule.SetBgColor(AValue: TColor);
begin
  if FBgColor <> AValue then
  begin
    FBgColor := AValue;
    Changed(False);   { 컬렉션의 Update 가 소유 컨트롤을 다시 그린다 }
  end;
end;

procedure TLogHighlightRule.SetBold(AValue: Boolean);
begin
  if FBold <> AValue then
  begin
    FBold := AValue;
    Changed(False);   { 컬렉션의 Update 가 소유 컨트롤을 다시 그린다 }
  end;
end;

procedure TLogHighlightRule.SetColor(AValue: TColor);
begin
  if FColor <> AValue then
  begin
    FColor := AValue;
    Changed(False);   { 컬렉션의 Update 가 소유 컨트롤을 다시 그린다 }
  end;
end;

procedure TLogHighlightRule.SetEnabled(AValue: Boolean);
begin
  if FEnabled <> AValue then
  begin
    FEnabled := AValue;
    Changed(False);   { 컬렉션의 Update 가 소유 컨트롤을 다시 그린다 }
  end;
end;

procedure TLogHighlightRule.SetItalic(AValue: Boolean);
begin
  if FItalic <> AValue then
  begin
    FItalic := AValue;
    Changed(False);   { 컬렉션의 Update 가 소유 컨트롤을 다시 그린다 }
  end;
end;

constructor TLogHighlightRule.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);

  FColor := clLogDefault;
  FBgColor := clLogDefault;
  FBold := False;
  FItalic := False;
  FEnabled := True;
  FRegExValid := False;
  FRegExDirty := True;
  FDefaultKind := 0;
end;

procedure TLogHighlightRule.Assign(ASource: TPersistent);
begin
  if ASource is TLogHighlightRule then
  begin
    var LSrc := TLogHighlightRule(ASource);
    FPattern := LSrc.FPattern;
    FColor := LSrc.FColor;
    FBgColor := LSrc.FBgColor;
    FBold := LSrc.FBold;
    FIsLink := TLogHighlightRule(ASource).FIsLink;
    FLinkData := TLogHighlightRule(ASource).FLinkData;
    FItalic := LSrc.FItalic;
    FEnabled := LSrc.FEnabled;
    FDefaultKind := LSrc.FDefaultKind;
    FRegExDirty := True;
    Changed(False);
  end
  else
  begin
    inherited Assign(ASource);
  end;
end;

function TLogHighlightRule.GetDisplayName: string;
begin
  if FPattern <> '' then
  begin
    Result := FPattern;
  end
  else
  begin
    Result := inherited GetDisplayName;
  end;
end;

procedure TLogHighlightRule.SetPattern(const AValue: string);
begin
  if FPattern = AValue then
  begin
    Exit;
  end;

  FPattern := AValue;
  FRegExDirty := True;
  Changed(False);
end;

function TLogHighlightRule.GetRegEx: TRegEx;
begin
  if FRegExDirty then
  begin
    try
      FRegEx := TRegEx.Create(FPattern, [roCompiled]);
      FRegExValid := FPattern <> '';
    except
      on E: Exception do
      begin
        // 사용자가 잘못된 정규식을 입력해도 앱이 중단되어서는 안 된다.
        // FRegExValid := False 로 이 규칙을 무시하도록 처리한다.
        FRegExValid := False;
      end;
    end;

    FRegExDirty := False;
  end;

  Result := FRegEx;
end;

procedure TLogHighlightRule.DefineProperties(AFiler: TFiler);
begin
  inherited;

  // DefaultKind 는 published 가 아니므로 OI 에는 숨기되, 내장 규칙 식별을 위해
  // DFM 에 직렬화한다(값이 0 인 사용자 규칙은 기록하지 않음).
  AFiler.DefineProperty('DefaultKind', ReadDefaultKind, WriteDefaultKind, FDefaultKind <> 0);
end;

procedure TLogHighlightRule.ReadDefaultKind(AReader: TReader);
begin
  FDefaultKind := AReader.ReadInteger;
end;

procedure TLogHighlightRule.WriteDefaultKind(AWriter: TWriter);
begin
  AWriter.WriteInteger(FDefaultKind);
end;
{$ENDREGION}

{$REGION 'TLogHighlightRules'}
function TLogHighlightRules.Add: TLogHighlightRule;
begin
  Result := TLogHighlightRule(inherited Add);
end;

function TLogHighlightRules.Add(const APattern: string; AColor: TColor;
  ABold: Boolean): TLogHighlightRule;
begin
  Result := Add;
  Result.Pattern := APattern;
  Result.Color := AColor;
  Result.Bold := ABold;
end;

function TLogHighlightRules.GetItem(AIndex: Integer): TLogHighlightRule;
begin
  Result := TLogHighlightRule(inherited Items[AIndex]);
end;

procedure TLogHighlightRules.Update(AItem: TCollectionItem);
begin
  inherited Update(AItem);

  if Owner is TLogHighlighter then
    TLogHighlighter(Owner).Changed;
end;
{$ENDREGION}

{$REGION 'TLogHighlighter'}
function TLogHighlighter.IsRulesStored: Boolean;
begin
  Result := Rules.Count > 0;
end;

constructor TLogHighlighter.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  FRules := TLogHighlightRules.Create(Self, TLogHighlightRule);
end;

destructor TLogHighlighter.Destroy;
begin
  FRules.Free;

  inherited;
end;

procedure TLogHighlighter.Changed;
begin
  DoChange;
end;

procedure TLogHighlighter.DoChange;
begin
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

function TLogHighlighter.MakeDefaultSeg(const AText: string): TLogSegment;
begin
  Result.Text := AText;
  Result.Color := clLogDefault;
  Result.BgColor := clLogDefault;
  Result.Bold := False;
  Result.Italic := False;
  { 주의: 새 필드를 빠뜨리면 함수 결과 레코드의 Boolean 이 초기화되지 않아 아무 조각이나
    링크로 그려질 수 있다(관리 타입이 아니라 자동 초기화 대상이 아니다). }
  Result.IsLink := False;
  Result.LinkData := '';
end;

procedure TLogHighlighter.SetRules(AValue: TLogHighlightRules);
begin
  FRules.Assign(AValue);
end;

function TLogHighlighter.Tokenize(const AText: string): TArray<TLogSegment>;
type
  TMatchSpan = record
    StartIdx: Integer;
    Len: Integer;
    Rule: TLogHighlightRule;
  end;
var
  LSpans: TList<TMatchSpan>;
  LResult: TList<TLogSegment>;
begin
  if AText = '' then
  begin
    Exit(nil);
  end;

  LSpans := TList<TMatchSpan>.Create;
  LResult := TList<TLogSegment>.Create;
  try
    for var I := 0 to FRules.Count - 1 do
    begin
      var LRule := FRules[I];
      if not LRule.Enabled then
        Continue;

      var LRe := LRule.RegEx;
      if not LRule.RegExValid then
        Continue;

      var LMatch := LRe.Match(AText);
      { zero-width 매치(예: ^, \b, a*)는 NextMatch 가 같은 위치를 반복해 무한루프가 될 수 있다.
        가능한 매치 위치 수 상한(2N+4)으로 반복을 제한한다. }
      var LGuard := 2 * Length(AText) + 4;
      while LMatch.Success and (LGuard > 0) do
      begin
        Dec(LGuard);

        if LMatch.Length > 0 then
        begin
          var LSpan: TMatchSpan;
          LSpan.StartIdx := LMatch.Index;
          LSpan.Len := LMatch.Length;
          LSpan.Rule := LRule;
          LSpans.Add(LSpan);
        end;

        LMatch := LMatch.NextMatch;
      end;
    end;

    LSpans.Sort(TComparer<TMatchSpan>.Construct(
      function(const A, B: TMatchSpan): Integer
      begin
        Result := A.StartIdx - B.StartIdx;
        if Result = 0 then
          Result := A.Rule.Index - B.Rule.Index;
      end));

    var LCursor := 1;
    for var I := 0 to LSpans.Count - 1 do
    begin
      var LSpan := LSpans[I];
      if LSpan.StartIdx < LCursor then
        Continue;

      if LSpan.StartIdx > LCursor then
        LResult.Add(MakeDefaultSeg(Copy(AText, LCursor, LSpan.StartIdx - LCursor)));

      var LSeg: TLogSegment;
      LSeg.Text := Copy(AText, LSpan.StartIdx, LSpan.Len);
      LSeg.Color := LSpan.Rule.Color;
      LSeg.BgColor := LSpan.Rule.BgColor;
      LSeg.Bold := LSpan.Rule.Bold;
      LSeg.Italic := LSpan.Rule.Italic;
      LSeg.IsLink := LSpan.Rule.IsLink;
      LSeg.LinkData := LSpan.Rule.LinkData;
      LResult.Add(LSeg);

      LCursor := LSpan.StartIdx + LSpan.Len;
    end;

    if LCursor <= Length(AText) then
      LResult.Add(MakeDefaultSeg(Copy(AText, LCursor, MaxInt)));

    Result := LResult.ToArray;
  finally
    LResult.Free;
    LSpans.Free;
  end;
end;

procedure TLogHighlighter.AddDefaultRules(ADark: Boolean);
begin
  for var LKind := Low(TDefaultKind) to High(TDefaultKind) do
  begin
    var LRule := FRules.Add;
    LRule.Pattern := DEFAULT_PATTERNS[LKind];
    LRule.Color := DefaultColor(LKind, ADark);
    LRule.DefaultKind := Ord(LKind) + 1;
  end;
end;

procedure TLogHighlighter.RefreshThemeColors(ADark: Boolean);
begin
  for var I := 0 to FRules.Count - 1 do
  begin
    var LRule := FRules[I];
    if LRule.DefaultKind > 0 then
    begin
      LRule.Color := DefaultColor(TDefaultKind(LRule.DefaultKind - 1), ADark);
    end;
  end;

  Changed;
end;
{$ENDREGION}

end.
