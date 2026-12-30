/// <summary>
///   Engine that tokenizes one log line by rules (regular expressions) and splits it into an array of color and style
///   segments. Does not depend on UI or theme, and is unit-tested with DUnitX.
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
  /// <summary>Sentinel telling a segment to use the viewer's default text color / no background.
  ///   It does not collide with real RGB colors, so do not use this value as Color/BgColor of user rules.</summary>
  clLogDefault = TColor($20000000);

type
  /// <summary>One tokenized piece. If Color/BgColor is clLogDefault, the default is used.</summary>
  TLogSegment = record
    Text: string;
    Color: TColor;
    BgColor: TColor;
    Bold: Boolean;
    Italic: Boolean;
    /// <summary>Whether this piece is a link (<c>IsLink</c> of the matched rule).</summary>
    IsLink: Boolean;
    /// <summary>User value attached to the link (the rule's <c>LinkData</c>). Passed to the event as is.</summary>
    LinkData: string;
  end;

  /// <summary>One highlight rule (regular expression + visual attributes). Editable at design time as a collection item.</summary>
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

    /// <summary>Compiles when <c>RegEx</c> is first read, or read after a pattern change. Returns the cached regex afterwards.</summary>
    property RegEx: TRegEx read GetRegEx;
    /// <summary>Whether compiling the non-empty pattern succeeded at the last compile attempt.</summary>
    /// <remarks>Warning: changing the pattern does not update this value right away, so read <c>RegEx</c> first.</remarks>
    property RegExValid: Boolean read FRegExValid;
    /// <summary>Built-in rule identifier used when updating text colors to the theme. User rules are 0.</summary>
    property DefaultKind: Integer read FDefaultKind write FDefaultKind;
  published
    /// <summary>Regular expression pattern finding the text to highlight. Skipped in tokenizing if empty or compilation fails.</summary>
    property Pattern: string read FPattern write SetPattern;
    /// <summary>Text color of matched text. With <c>clLogDefault</c> the viewer's default text color is used.</summary>
    property Color: TColor read FColor write SetColor default clLogDefault;
    /// <summary>Background color of matched text. With <c>clLogDefault</c> no background is painted.</summary>
    property BgColor: TColor read FBgColor write SetBgColor default clLogDefault;
    /// <summary>Whether to show matched text bold.</summary>
    property Bold: Boolean read FBold write SetBold default False;
    /// <summary>Whether to show matched text italic.</summary>
    property Italic: Boolean read FItalic write SetItalic default False;
    /// <summary>Whether this rule applies when tokenizing.</summary>
    property Enabled: Boolean read FEnabled write SetEnabled default True;
    /// <summary>
    ///   Whether to treat matched text as a link (default False). It is underlined, and clicking it raises
    ///   <c>TLogViewer.OnLinkClick</c>.
    /// </summary>
    /// <remarks>
    ///   Warning: why link detection is put on regex rules: restricted to URL auto-detection, app-specific
    ///   things such as file paths, ticket numbers and stack frames could not be made links. It reuses the existing
    ///   <c>Pattern</c>, so no new detection mechanism is made.
    /// </remarks>
    property IsLink: Boolean read FIsLink write FIsLink default False;
    /// <summary>
    ///   User value to attach to the link. Passed to the click event as is, and the app decides what to jump to.
    /// </summary>
    property LinkData: string read FLinkData write FLinkData;
  end;

  /// <summary>Highlight rule collection. On Update notifies the owning highlighter of changes.</summary>
  TLogHighlightRules = class(TControlOwnedCollection)
  private
    function GetItem(AIndex: Integer): TLogHighlightRule;
  protected
    procedure Update(AItem: TCollectionItem); override;
  public
    /// <summary>Adds a new highlight rule with default properties at the end of the collection and returns it.</summary>
    function Add: TLogHighlightRule; overload;
    /// <summary>Adds a rule with a regular expression and color (for code assembly).</summary>
    /// <param name="APattern">Regular expression pattern. With a bad expression <c>RegExValid</c> becomes False.</param>
    /// <param name="AColor">Text color.</param>
    /// <param name="ABold">Whether to show bold.</param>
    /// <returns>The added rule.</returns>
    function Add(const APattern: string; AColor: TColor;
      ABold: Boolean = False): TLogHighlightRule; overload;
    /// <summary>Gets a highlight rule of the collection by 0-based index.</summary>
    property Items[AIndex: Integer]: TLogHighlightRule read GetItem; default;
  end;

  /// <summary>Tokenizing engine. Manage rules with Rules and make segments with Tokenize.</summary>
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

    /// <summary>Splits one log line into an array of color and style segments. An empty string gives an empty array.</summary>
    function  Tokenize(const AText: string): TArray<TLogSegment>;
    /// <summary>Adds commonly used patterns as built-in default rules.</summary>
    procedure AddDefaultRules(ADark: Boolean);
    /// <summary>Updates only the colors of built-in rules with DefaultKind>0 to match the theme.</summary>
    procedure RefreshThemeColors(ADark: Boolean);

    /// <summary>Notifies subscribers (OnChange) of rule changes.</summary>
    procedure Changed;
  published
    /// <summary>Highlight rule collection used for tokenizing. Assigning copies the rules into the owned collection.</summary>
    property Rules: TLogHighlightRules read FRules write SetRules stored IsRulesStored;
    /// <summary>Event raised when the rule collection notifies a change or <c>Changed</c> is called.</summary>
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
