unit Vcl.Mask;

{ merged (tools\vclport\merge_units.py): SCRegexMask, SCMaskEdit }
(* Regex mask engine: a small regular expression (Thompson NFA) for judging during input.

  Warning: System.RegularExpressions answers only "does it all match". A mask must ask <c>during</c> input "can what
    has been typed so far be a prefix of a matching text" (characters that cannot are not accepted), so the NFA is run
    directly (a prefix if the state set is not empty).
  Warning: supported: literals, escapes (\d \w \s \D \W \S, \x{HHHH}, \uHHHH, special characters), character sets
    [...] (ranges, negation, escapes), ., groups (...) and (?:...), alternation |, repetition * + ? {n} {n,} {n,m}.
    ^ and $ are ignored because the mask always looks at the whole. Backreferences, lookahead and the like have no
    meaning in a mask and are not accepted (ERegexMaskError). *)

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.UITypes,
  System.MaskUtils,
  Vcl.Edit;
{$ENDREGION}

{ ---- SCRegexMask ---- }


type
  /// <summary>
  ///   The Delphi mask exception. This unit does not raise it itself: the default of <c>ValidateError</c> is a warning
  ///   display. Code that needs an exception overrides <c>ValidateError</c> and raises this.
  /// </summary>
  EDBEditError = class(Exception);

  /// <summary>Expression syntax error.</summary>
  ERegexMaskError = class(Exception);

  /// <summary>Regex mask: compiles the expression once and judges input text.</summary>
  TRegexMask = class
  private
    type
      { Code point ranges: surrogate pairs (emoji, extended Han characters) are handled as one character. }
      TRange = record
        Lo, Hi: UCS4Char;
      end;

      TStateKind = (skChar, skSplit, skMatch);

      TState = record
        Kind: TStateKind;
        { skChar: the set of accepted characters }
        Ranges: TArray<TRange>;
        Negated: Boolean;
        { Next of skChar / the two branches of skSplit }
        Out1: Integer;
        Out2: Integer;
      end;

      TFrag = record
        Start: Integer;
        Outs: TArray<Integer>;   { Places to connect: state number*2 + (0=Out1, 1=Out2) }
      end;

      TNodeKind = (nkSet, nkConcat, nkAlt, nkRepeat, nkEmpty);

      TNode = class
        Kind: TNodeKind;
        Ranges: TArray<TRange>;
        Negated: Boolean;
        Children: TArray<TNode>;
        MinCount: Integer;
        MaxCount: Integer;       { -1 = unbounded }
        destructor Destroy; override;
      end;
  private
    FPattern: string;
    FStates: TArray<TState>;
    FStart: Integer;
    FPos: Integer;
    { Parser }
    function Peek: Char;
    function AtEnd: Boolean;
    function Next: Char;
    function ParseAlt: TNode;
    function ParseConcat: TNode;
    function ParseRepeat: TNode;
    function ParseAtom: TNode;
    function ParseClass: TNode;
    function ParseEscape(out ARanges: TArray<TRange>; out ANegated: Boolean): Boolean;
    function ParseInt: Integer;
    { NFA }
    function NewState(AKind: TStateKind): Integer;
    procedure Patch(const AOuts: TArray<Integer>; ATarget: Integer);
    function Compile(ANode: TNode): TFrag;
    function CompileOnce(ANode: TNode): TFrag;
    procedure AddClosure(AState: Integer; var ASet: TArray<Boolean>);
    function Accepts(const AState: TState; C: UCS4Char): Boolean;
    /// <summary>Reads one character from the pattern: for a surrogate pair, the combined code point.</summary>
    function NextCodePoint(AFirst: Char): UCS4Char;
    function StatesAfter(const AText: string; out ASet: TArray<Boolean>): Boolean;
  public
    /// <summary>Compiles the expression.</summary>
    /// <exception cref="ERegexMaskError">Syntax error: carries the reason and position.</exception>
    constructor Create(const APattern: string);
    /// <summary>Whether something more typed after this text could match the expression (always True for an empty
/// text).</summary>
    function IsPrefix(const AText: string): Boolean;
    /// <summary>Whether this text matches the whole expression.</summary>
    function IsComplete(const AText: string): Boolean;
    /// <summary>
    ///   If exactly one character can come after this text, that character (auto-filling separators); #0 if none, or
    ///   several, or it already matches fully.
    /// </summary>
    function NextForced(const AText: string): Char;
    /// <summary>Returns the regular expression passed when the mask was created, as is.</summary>
    property Pattern: string read FPattern;
  end;


{ ---- SCMaskEdit ---- }


type
  /// <summary>Mask kind: standard (VCL TMaskEdit notation) or regex.</summary>
  TMaskEditKind = (
    /// <summary>Slot notation as in VCL TMaskEdit (0 9 L A …): input with fixed positions.</summary>
    mekStandard,
    /// <summary>
    ///   Regex: input whose length varies (email, numeric range, alternatives …). Characters that cannot match are not
    ///   accepted, and separators that must come are filled automatically. If not fully matched, validation
    ///   (ValidateInput) raises an error.
    /// </summary>
    mekRegex
  );

  /// <summary>
  ///   Editor that enforces an input format (phone numbers, resident registration numbers, dates etc.).
  /// </summary>
  /// <remarks>
  ///   <c>Text</c> is the value. Unfilled positions are spaces, not underscores (<c>12 -    </c>), and if the second
  ///   field of the mask is <c>0</c>, the separators are removed. Warning: if nothing was typed, it is an empty string
  ///   (Delphi returns the separators and spaces).
  ///   <c>SelStart</c> and <c>SelText</c> are the position and characters of the text shown on screen.
  /// </remarks>
  TCustomMaskEdit = class(TCustomEdit)
  private
    FEditMask: string;
    FMaskKind: TMaskEditKind;
    FRegex: TRegexMask;
    FRegexError: string;
    { the standard mask, read by System.MaskUtils (positions, blank, case) }
    FMask: TEditMaskPattern;
    procedure SetMaskKind(AValue: TMaskEditKind);
    function  GetEditText: string;
    /// <summary>On a separator input, closes the current digit group right-aligned and moves to the next group.</summary>
    function  CommitDigitGroup(ASep: Char): Boolean;
    /// <summary>The run of consecutive digit slots the caret belongs to.</summary>
    function  CurrentDigitGroup(out AFrom, ATo: Integer): Boolean;
    function  IsDigitSlot(AIndex: Integer): Boolean;
    function  IsInputSlot(AIndex: Integer): Boolean;
    function  NextInputSlot(AFrom: Integer): Integer;
    function  PrevInputSlot(AFrom: Integer): Integer;
    procedure BuildTemplate;
    procedure SetEditMask(const AValue: string);
  protected
    /// <summary>
    ///   Called when <see cref="ValidateEdit"/> finds an unfilled required position: same name as Delphi's. By default
    ///   it shows a warning (Delphi raises an exception). Ported code overrides it to use its own notification.
    /// </summary>
    procedure ValidateError; virtual;
    function  ProcessChar(var AChar: Char; APos: Integer): Boolean; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure KeyPress(var Key: Char); override;
    procedure DeleteSelection; override;
    function  GetTextValue: string; override;
    function  ShownTextOf(const AValue: string): string; override;
    function  TypingEnd: Integer; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Whether the regex mask is on (MaskKind = mekRegex and there is an expression).</summary>
    function  IsRegexMasked: Boolean;
    /// <summary>Whether the current text matches the whole expression in a regex mask. True if not a regex mask.</summary>
    function  IsRegexComplete: Boolean;
    /// <summary>Declared rules + mask: for a regex mask also checks for a full match (if the expression is wrong, the
/// reason).</summary>
    function  ValidateInput(out AError: string): Boolean; override;

    /// <summary>In mask mode, overwrites input slots with each input character from the current caret slot, after
    ///   automatically skipping literals. Without a mask, the base insertion behavior.</summary>
    procedure InsertText(const AStr: string); override;
    function  IsFilled: Boolean; override;

    /// <summary>In mask mode, restores the input slot before the caret to the fill character and moves the caret to that
    ///   slot. Does nothing if there is no previous input slot. Without a mask, the base Backspace behavior.</summary>
    procedure MaskBackspace;
    { Restores the input positions of the selected characters to the fill character and puts the caret before the
  selection. False if no position was cleared. }
    function  BlankSelection: Boolean;

    /// <summary>Checks whether each required input slot (0/L/A/C/#) is filled, and if not, shows the warning balloon with
    ///   the base ShowRequiredWarning.</summary>
    procedure ValidateEdit;
    /// <summary>See <see cref="Vcl.Base.Controls.TControl.InputUnread"/>.</summary>
    function InputUnread(out AReason: string): Boolean; override;
    /// <summary>True if a mask is set (EditMask &lt;&gt; '').</summary>
    function  IsMasked: Boolean;
  published
    /// <summary>
    ///   Mask kind: standard (default) or regex. Warning: declared before EditMask: the DFM must read the kind first
    ///   to interpret the expression correctly.
    /// </summary>
    property MaskKind: TMaskEditKind read FMaskKind write SetMaskKind default mekStandard;
    { EditText is read-only (the result of applying the mask) and not subject to streaming: kept public. }
    /// <summary>
    ///   Input format string. If empty, behaves like an ordinary editor. Changing it shows the existing value fitted
    ///   to the new format.
    /// </summary>
    /// <remarks>Uses the same notation as VCL <c>TMaskEdit.EditMask</c>.</remarks>
    property EditMask: string read FEditMask write SetEditMask;
    /// <summary>The pure input value, excluding literal and fill characters.</summary>
    property EditText: string read GetEditText;
  end;

  [ComponentPlatforms(pfidWindows)]
  TMaskEdit = class(TCustomMaskEdit)
  end;


implementation

{$REGION 'uses'}
uses
  System.Character,
  System.Lang,
  System.Math,
  System.Generics.Collections,
  Winapi.Windows;
{$ENDREGION}

{ ---- SCRegexMask ---- }


resourcestring
  SRxBadEnd = '식이 끝나지 않았습니다(%d)';
  SRxBadClose = '닫는 괄호가 없습니다(%d)';
  SRxBadRepeat = '반복할 것이 없습니다(%d)';
  SRxBadCount = '반복 횟수가 잘못됐습니다(%d)';
  SRxUnsupported = '마스크에서 쓸 수 없는 식입니다(%d)';

const
  MAX_REPEAT = 1000;

function R(Lo, Hi: UCS4Char): TRegexMask.TRange; overload;
begin
  Result.Lo := Lo;
  Result.Hi := Hi;
end;

function R(Lo, Hi: Char): TRegexMask.TRange; overload;
begin
  Result.Lo := UCS4Char(Ord(Lo));
  Result.Hi := UCS4Char(Ord(Hi));
end;

{ TRegexMask.TNode }

destructor TRegexMask.TNode.Destroy;
begin
  for var C in Children do
  begin
    C.Free;
  end;

  inherited;
end;

{ TRegexMask }

constructor TRegexMask.Create(const APattern: string);
begin
  inherited Create;
  FPattern := APattern;
  FPos := 1;

  { ^ … $ — 마스크는 늘 전체를 보므로 닻은 빈 것으로 읽는다(ParseAtom). }

  var LRoot := ParseAlt;
  try
    if not AtEnd then
    begin
      if Peek = ')' then
      begin
        raise ERegexMaskError.CreateFmt(SRes(@SRxBadClose), [FPos]);
      end;

      raise ERegexMaskError.CreateFmt(SRes(@SRxBadEnd), [FPos]);
    end;

    var LFrag := Compile(LRoot);
    var LMatch := NewState(skMatch);
    Patch(LFrag.Outs, LMatch);
    FStart := LFrag.Start;
  finally
    LRoot.Free;
  end;
end;

{$REGION '파서'}
function TRegexMask.AtEnd: Boolean;
begin
  Result := FPos > Length(FPattern);
end;

function TRegexMask.Peek: Char;
begin
  if FPos <= Length(FPattern) then
  begin
    Result := FPattern[FPos];
  end
  else
  begin
    Result := #0;
  end;
end;

function TRegexMask.Next: Char;
begin
  Result := Peek;
  Inc(FPos);
end;

function TRegexMask.ParseInt: Integer;
begin
  Result := -1;
  while not AtEnd and Peek.IsDigit do
  begin
    if Result < 0 then
    begin
      Result := 0;
    end;

    Result := Result * 10 + (Ord(Next) - Ord('0'));
    if Result > MAX_REPEAT then
    begin
      raise ERegexMaskError.CreateFmt(SRes(@SRxBadCount), [FPos]);
    end;
  end;
end;

function TRegexMask.ParseAlt: TNode;
begin
  Result := ParseConcat;
  if AtEnd or (Peek <> '|') then
  begin
    Exit;
  end;

  var LAlt := TNode.Create;
  LAlt.Kind := nkAlt;
  LAlt.Children := [Result];
  { 주의: 구문 오류는 예외로 나온다 — 만들던 가지를 놓고 나가야 한다(편집기에서 패턴을 한 글자씩 칠 때마다 샜다). }
  try
    while not AtEnd and (Peek = '|') do
    begin
      Next;
      LAlt.Children := LAlt.Children + [ParseConcat];
    end;
  except
    LAlt.Free;
    raise;
  end;

  Result := LAlt;
end;

function TRegexMask.ParseConcat: TNode;
begin
  Result := TNode.Create;
  Result.Kind := nkConcat;
  try
    while not AtEnd and (Peek <> '|') and (Peek <> ')') do
    begin
      Result.Children := Result.Children + [ParseRepeat];
    end;
  except
    Result.Free;
    raise;
  end;
end;

function TRegexMask.ParseRepeat: TNode;
begin
  Result := ParseAtom;
  try
    while not AtEnd and CharInSet(Peek, ['*', '+', '?', '{']) do
    begin
      var LMin := 0;
      var LMax := -1;
      var C := Next;
      case C of
        '*':
          begin
            LMin := 0;
            LMax := -1;
          end;
        '+':
          begin
            LMin := 1;
            LMax := -1;
          end;
        '?':
          begin
            LMin := 0;
            LMax := 1;
          end;
        '{':
          begin
            LMin := ParseInt;
            if LMin < 0 then
            begin
              raise ERegexMaskError.CreateFmt(SRes(@SRxBadCount), [FPos]);
            end;

            LMax := LMin;
            if Peek = ',' then
            begin
              Next;
              LMax := ParseInt;   { 없으면 -1 = 끝없음 }
            end;

            if Next <> '}' then
            begin
              raise ERegexMaskError.CreateFmt(SRes(@SRxBadCount), [FPos]);
            end;

            if (LMax >= 0) and (LMax < LMin) then
            begin
              raise ERegexMaskError.CreateFmt(SRes(@SRxBadCount), [FPos]);
            end;
          end;
      end;

      { 게으른 반복(?) — 판정에는 같은 뜻이다. }
      if not AtEnd and (Peek = '?') then
      begin
        Next;
      end;

      var LRep := TNode.Create;
      LRep.Kind := nkRepeat;
      LRep.Children := [Result];
      LRep.MinCount := LMin;
      LRep.MaxCount := LMax;
      Result := LRep;
    end;
  except
    Result.Free;
    raise;
  end;
end;

function TRegexMask.ParseAtom: TNode;
begin
  var C := Peek;
  case C of
    '(':
      begin
        Next;
        if Peek = '?' then
        begin
          Next;
          if Next <> ':' then
          begin
            raise ERegexMaskError.CreateFmt(SRes(@SRxUnsupported), [FPos]);
          end;
        end;

        Result := ParseAlt;
        if Next <> ')' then
        begin
          Result.Free;
          raise ERegexMaskError.CreateFmt(SRes(@SRxBadClose), [FPos]);
        end;
      end;
    '[':
      begin
        Next;
        Result := ParseClass;
      end;
    '.':
      begin
        Next;
        Result := TNode.Create;
        Result.Kind := nkSet;
        Result.Ranges := [R(#10, #10)];
        Result.Negated := True;
      end;
    '\':
      begin
        Next;
        // 이스케이프를 먼저 읽는다 — 잘못된 것이면 예외라, 노드를 먼저 만들면 샌다.
        var LNeg: Boolean;
        var LRanges: TArray<TRange>;
        ParseEscape(LRanges, LNeg);
        Result := TNode.Create;
        Result.Kind := nkSet;
        Result.Ranges := LRanges;
        Result.Negated := LNeg;
      end;
    '^', '$':
      begin
        // 주의: 닻은 어디에 있든 빈 것이다 — 맨 앞·맨 끝만 걷어 내면 갈래마다 닻을 단 패턴(「^A$|^B$」)의 안쪽
        //   닻이 글자로 읽혀 아무것도 받지 않는 마스크가 됐다.
        Next;
        Result := TNode.Create;
        Result.Kind := nkConcat;
      end;
    '*', '+', '?', '{':
      raise ERegexMaskError.CreateFmt(SRes(@SRxBadRepeat), [FPos]);
  else
    begin
      Next;
      { 주의: 서로게이트 쌍은 한 글자다 — 반쪽씩 따로 맞추면 이모지 하나가 두 글자로 세어졌다. }
      var LCode := NextCodePoint(C);
      Result := TNode.Create;
      Result.Kind := nkSet;
      Result.Ranges := [R(LCode, LCode)];
    end;
  end;
end;

function TRegexMask.ParseEscape(out ARanges: TArray<TRange>; out ANegated: Boolean): Boolean;
begin
  Result := True;
  ANegated := False;
  var C := Next;
  case C of
    'd':
      ARanges := [R('0', '9')];
    'D':
      begin
        ARanges := [R('0', '9')];
        ANegated := True;
      end;
    'w':
      ARanges := [R('a', 'z'), R('A', 'Z'), R('0', '9'), R('_', '_'), R(#$AC00, #$D7A3)];
    'W':
      begin
        ARanges := [R('a', 'z'), R('A', 'Z'), R('0', '9'), R('_', '_'), R(#$AC00, #$D7A3)];
        ANegated := True;
      end;
    's':
      ARanges := [R(' ', ' '), R(#9, #13)];
    'S':
      begin
        ARanges := [R(' ', ' '), R(#9, #13)];
        ANegated := True;
      end;
    't':
      ARanges := [R(#9, #9)];
    'n':
      ARanges := [R(#10, #10)];
    'x', 'u':
      begin
        var LHex := '';
        if (C = 'x') and (Peek = '{') then
        begin
          Next;
          while not AtEnd and (Peek <> '}') do
          begin
            LHex := LHex + Next;
          end;

          Next;
        end
        else
        begin
          var LLen := 2;
          if C = 'u' then
          begin
            LLen := 4;
          end;

          for var I := 1 to LLen do
          begin
            LHex := LHex + Next;
          end;
        end;

        var LCode := StrToIntDef('$' + LHex, -1);
        if (LCode < 0) or (LCode > $10FFFF) then
        begin
          raise ERegexMaskError.CreateFmt(SRes(@SRxUnsupported), [FPos]);
        end;

        ARanges := [R(UCS4Char(LCode), UCS4Char(LCode))];
      end;
    #0:
      raise ERegexMaskError.CreateFmt(SRes(@SRxBadEnd), [FPos]);
  else
    begin
      { 역참조(\1)·경계(\b) 는 마스크에 뜻이 없다. }
      if C.IsLetterOrDigit then
      begin
        raise ERegexMaskError.CreateFmt(SRes(@SRxUnsupported), [FPos]);
      end;

      ARanges := [R(C, C)];
    end;
  end;
end;

function TRegexMask.ParseClass: TNode;
begin
  Result := TNode.Create;
  Result.Kind := nkSet;
  if Peek = '^' then
  begin
    Next;
    Result.Negated := True;
  end;

  var LFirst := True;
  while True do
  begin
    if FPos > Length(FPattern) then
    begin
      Result.Free;
      raise ERegexMaskError.CreateFmt(SRes(@SRxBadClose), [FPos]);
    end;

    var C := Next;
    if (C = ']') and not LFirst then
    begin
      Break;
    end;

    LFirst := False;
    var LCode: UCS4Char := 0;
    if C = '\' then
    begin
      var LRanges: TArray<TRange>;
      var LNeg: Boolean;
      ParseEscape(LRanges, LNeg);
      if LNeg then
      begin
        { 집합 안의 \D 같은 부정 — 마스크 집합에서는 드물어 받지 않는다. }
        Result.Free;
        raise ERegexMaskError.CreateFmt(SRes(@SRxUnsupported), [FPos]);
      end;

      // 글자 하나를 낸 이스케이프(\x{AC00})는 범위의 시작일 수 있다 — [\x{AC00}-\x{D7A3}].
      if (Length(LRanges) = 1) and (LRanges[0].Lo = LRanges[0].Hi) then
      begin
        LCode := LRanges[0].Lo;
      end
      else
      begin
        Result.Ranges := Result.Ranges + LRanges;
        Continue;
      end;
    end;

    if C <> '\' then
    begin
      LCode := NextCodePoint(C);
    end;

    { 범위 a-z — 끝의 - 는 글자 그대로. }
    if (Peek = '-') and (FPos + 1 <= Length(FPattern)) and (FPattern[FPos + 1] <> ']') then
    begin
      Next;
      var LHiChar := Next;
      var LHi: UCS4Char;
      if LHiChar = '\' then
      begin
        var LRanges: TArray<TRange>;
        var LNeg: Boolean;
        ParseEscape(LRanges, LNeg);
        LHi := LRanges[0].Lo;
      end
      else
      begin
        LHi := NextCodePoint(LHiChar);
      end;

      Result.Ranges := Result.Ranges + [R(LCode, LHi)];
    end
    else
    begin
      Result.Ranges := Result.Ranges + [R(LCode, LCode)];
    end;
  end;
end;
{$ENDREGION}

{$REGION 'NFA'}
function TRegexMask.NewState(AKind: TStateKind): Integer;
begin
  Result := Length(FStates);
  SetLength(FStates, Result + 1);
  FStates[Result].Kind := AKind;
  FStates[Result].Out1 := -1;
  FStates[Result].Out2 := -1;
end;

procedure TRegexMask.Patch(const AOuts: TArray<Integer>; ATarget: Integer);
begin
  for var O in AOuts do
  begin
    if (O and 1) = 0 then
    begin
      FStates[O shr 1].Out1 := ATarget;
    end
    else
    begin
      FStates[O shr 1].Out2 := ATarget;
    end;
  end;
end;

function TRegexMask.Compile(ANode: TNode): TFrag;
begin
  Result := CompileOnce(ANode);
end;

function TRegexMask.CompileOnce(ANode: TNode): TFrag;

  function Empty: TFrag;
  begin
    { 빈 조각 — 아무것도 먹지 않는 갈래 하나. }
    var S := NewState(skSplit);
    Result.Start := S;
    Result.Outs := [S * 2, S * 2 + 1];   { 두 갈래 모두 다음으로 — Patch 가 같은 곳으로 잇는다 }
  end;

  function Star(AChild: TNode): TFrag;
  begin
    var S := NewState(skSplit);
    var F := CompileOnce(AChild);
    FStates[S].Out1 := F.Start;
    Patch(F.Outs, S);
    Result.Start := S;
    Result.Outs := [S * 2 + 1];
  end;

  function Opt(AChild: TNode): TFrag;
  begin
    var S := NewState(skSplit);
    var F := CompileOnce(AChild);
    FStates[S].Out1 := F.Start;
    Result.Start := S;
    Result.Outs := F.Outs + [S * 2 + 1];
  end;

  function Join(const A, B: TFrag): TFrag;
  begin
    Patch(A.Outs, B.Start);
    Result.Start := A.Start;
    Result.Outs := B.Outs;
  end;

begin
  case ANode.Kind of
    nkSet:
      begin
        var S := NewState(skChar);
        FStates[S].Ranges := ANode.Ranges;
        FStates[S].Negated := ANode.Negated;
        Result.Start := S;
        Result.Outs := [S * 2];
      end;

    nkConcat:
      begin
        if Length(ANode.Children) = 0 then
        begin
          Exit(Empty);
        end;

        Result := CompileOnce(ANode.Children[0]);
        for var I := 1 to High(ANode.Children) do
        begin
          Result := Join(Result, CompileOnce(ANode.Children[I]));
        end;
      end;

    nkAlt:
      begin
        Result := CompileOnce(ANode.Children[0]);
        for var I := 1 to High(ANode.Children) do
        begin
          var S := NewState(skSplit);
          var F := CompileOnce(ANode.Children[I]);
          FStates[S].Out1 := Result.Start;
          FStates[S].Out2 := F.Start;
          Result.Start := S;
          Result.Outs := Result.Outs + F.Outs;
        end;
      end;

    nkRepeat:
      begin
        var LChild := ANode.Children[0];
        var LHave := False;
        { 꼭 있어야 하는 만큼 이어 붙이고, 남은 것은 있어도 되는 것(? 의 사슬)이나 끝없는 것(*)으로. }
        for var I := 1 to ANode.MinCount do
        begin
          if LHave then
          begin
            Result := Join(Result, CompileOnce(LChild));
          end
          else
          begin
            Result := CompileOnce(LChild);
            LHave := True;
          end;
        end;

        if ANode.MaxCount < 0 then
        begin
          if LHave then
          begin
            Result := Join(Result, Star(LChild));
          end
          else
          begin
            Result := Star(LChild);
            LHave := True;
          end;
        end
        else
        begin
          for var I := ANode.MinCount + 1 to ANode.MaxCount do
          begin
            if LHave then
            begin
              Result := Join(Result, Opt(LChild));
            end
            else
            begin
              Result := Opt(LChild);
              LHave := True;
            end;
          end;
        end;

        if not LHave then
        begin
          Result := Empty;   // 반복 0번
        end;
      end;
  else
    Result := Empty;
  end;
end;

procedure TRegexMask.AddClosure(AState: Integer; var ASet: TArray<Boolean>);
begin
  if (AState < 0) or ASet[AState] then
  begin
    Exit;
  end;

  ASet[AState] := True;
  if FStates[AState].Kind = skSplit then
  begin
    AddClosure(FStates[AState].Out1, ASet);
    AddClosure(FStates[AState].Out2, ASet);
  end;
end;

function TRegexMask.NextCodePoint(AFirst: Char): UCS4Char;
begin
  if AFirst.IsHighSurrogate and (FPos <= Length(FPattern)) and FPattern[FPos].IsLowSurrogate then
  begin
    Result := UCS4Char(Char.ConvertToUtf32(AFirst, Next));
  end
  else
  begin
    Result := UCS4Char(Ord(AFirst));
  end;
end;

function TRegexMask.Accepts(const AState: TState; C: UCS4Char): Boolean;
begin
  var LIn := False;
  for var LRange in AState.Ranges do
  begin
    if (C >= LRange.Lo) and (C <= LRange.Hi) then
    begin
      LIn := True;
      Break;
    end;
  end;

  Result := LIn <> AState.Negated;
end;

function TRegexMask.StatesAfter(const AText: string; out ASet: TArray<Boolean>): Boolean;
begin
  SetLength(ASet, Length(FStates));
  AddClosure(FStart, ASet);

  { 주의: 코드 포인트 단위로 걷는다 — 반쪽씩 걸으면 「.」 이 이모지를 두 글자로 세고 반쪽짜리 글을 받았다. }
  var LPos := 1;
  while LPos <= Length(AText) do
  begin
    var C := UCS4Char(Ord(AText[LPos]));
    if AText[LPos].IsHighSurrogate and (LPos < Length(AText)) and AText[LPos + 1].IsLowSurrogate then
    begin
      C := UCS4Char(Char.ConvertToUtf32(AText[LPos], AText[LPos + 1]));
      Inc(LPos);
    end;

    Inc(LPos);
    var LNext: TArray<Boolean>;
    SetLength(LNext, Length(FStates));
    var LAny := False;
    for var I := 0 to High(FStates) do
    begin
      if ASet[I] and (FStates[I].Kind = skChar) and Accepts(FStates[I], C) then
      begin
        AddClosure(FStates[I].Out1, LNext);
        LAny := True;
      end;
    end;

    ASet := LNext;
    if not LAny then
    begin
      Exit(False);
    end;
  end;

  Result := True;
end;

function TRegexMask.IsPrefix(const AText: string): Boolean;
var
  LSet: TArray<Boolean>;
begin
  Result := StatesAfter(AText, LSet);
end;

function TRegexMask.IsComplete(const AText: string): Boolean;
var
  LSet: TArray<Boolean>;
begin
  Result := False;
  if not StatesAfter(AText, LSet) then
  begin
    Exit;
  end;

  for var I := 0 to High(FStates) do
  begin
    if LSet[I] and (FStates[I].Kind = skMatch) then
    begin
      Exit(True);
    end;
  end;
end;

function TRegexMask.NextForced(const AText: string): Char;
var
  LSet: TArray<Boolean>;
begin
  Result := #0;
  if not StatesAfter(AText, LSet) then
  begin
    Exit;
  end;

  for var I := 0 to High(FStates) do
  begin
    if not LSet[I] then
    begin
      Continue;
    end;

    case FStates[I].Kind of
      skMatch:
        Exit(#0);   { 여기서 끝낼 수도 있다 — 억지로 채우지 않는다 }
      skChar:
        begin
          var S := FStates[I];
          if S.Negated or (Length(S.Ranges) <> 1) or (S.Ranges[0].Lo <> S.Ranges[0].Hi) then
          begin
            Exit(#0);
          end;

          // 한 Char 에 들지 않는 글자(서로게이트 쌍)는 자동으로 채우지 않는다.
          if S.Ranges[0].Lo > $FFFF then
          begin
            Exit(#0);
          end;

          if (Result <> #0) and (Ord(Result) <> S.Ranges[0].Lo) then
          begin
            Exit(#0);
          end;

          Result := Char(S.Ranges[0].Lo);
        end;
    end;
  end;
end;
{$ENDREGION}


{ ---- SCMaskEdit ---- }


resourcestring
  SMaskRegexIncomplete = '형식이 맞지 않습니다.';
  SMaskRegexInvalid = '마스크 식이 잘못됐습니다 (%s)';

{$REGION 'TMaskEdit'}
constructor TCustomMaskEdit.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  FMask := TEditMaskPattern.Parse('');
end;

destructor TCustomMaskEdit.Destroy;
begin
  FreeAndNil(FRegex);
  inherited;
end;

procedure TCustomMaskEdit.SetMaskKind(AValue: TMaskEditKind);
begin
  if FMaskKind = AValue then
  begin
    Exit;
  end;

  FMaskKind := AValue;

  { 같은 식을 새 종류로 다시 해석한다. 표준의 자리 틀(___-____)은 정규식에 뜻이 없어 비운다. }
  var LMask := FEditMask;
  FEditMask := '';
  FMask := TEditMaskPattern.Parse('');
  if AValue = mekRegex then
  begin
    Text := '';
  end;

  SetEditMask(LMask);
end;

function TCustomMaskEdit.IsRegexMasked: Boolean;
begin
  Result := (FMaskKind = mekRegex) and Assigned(FRegex);
end;

function TCustomMaskEdit.IsRegexComplete: Boolean;
begin
  Result := not IsRegexMasked or (FText = '') or FRegex.IsComplete(FText);
end;

function TCustomMaskEdit.ValidateInput(out AError: string): Boolean;
begin
  Result := inherited ValidateInput(AError);
  if not Result or (FMaskKind <> mekRegex) or (FEditMask = '') then
  begin
    Exit;
  end;

  if FRegexError <> '' then
  begin
    AError := Format(SRes(@SMaskRegexInvalid), [FRegexError]);
    Exit(False);
  end;

  if not IsRegexComplete then
  begin
    AError := SRes(@SMaskRegexIncomplete);
    var LName := ValidationDisplayName;
    if LName <> '' then
    begin
      AError := LName + ': ' + AError;
    end;

    Result := False;
  end;
end;

procedure TCustomMaskEdit.SetEditMask(const AValue: string);
begin
  if FEditMask = AValue then
  begin
    Exit;
  end;

  { 폼 파일은 Text 를 EditMask 보다 먼저 읽는다 — 있던 값을 새 틀에 다시 앉힌다 }
  var LValue := Text;
  FEditMask := AValue;

  { 정규식 — 자리 틀이 없다. 식을 엮어 두고 입력할 때마다 판정한다. 주의: 식이 틀려도 예외를 내지 않는다(DFM 읽기·디자이너에서
    컨트롤이 깨지면 안 된다) — 까닭을 남겨 검사(ValidateInput)가 보인다. }
  if FMaskKind = mekRegex then
  begin
    FreeAndNil(FRegex);
    FRegexError := '';
    FMask := TEditMaskPattern.Parse('');
    if AValue <> '' then
    begin
      try
        FRegex := TRegexMask.Create(AValue);
      except
        on E: ERegexMaskError do
        begin
          FRegexError := E.Message;
        end;
      end;
    end;

    Invalidate;
    Exit;
  end;

  FMask := TEditMaskPattern.Parse(AValue);
  Text := LValue;
  SelStart := if LValue = '' then TypingEnd else 0;
end;

function TCustomMaskEdit.GetTextValue: string;
begin
  Result := if IsMasked then FMask.ValueOf(FText) else inherited GetTextValue;
end;

function TCustomMaskEdit.ShownTextOf(const AValue: string): string;
begin
  Result := if IsMasked then FMask.ShownOf(AValue) else inherited ShownTextOf(AValue);
end;

{ 첫 빈 칸. 다 찼으면 끝이다 }
function TCustomMaskEdit.TypingEnd: Integer;
begin
  if IsMasked then
  begin
    for var I := 0 to Min(High(FMask.Slots), Length(FText) - 1) do
    begin
      if (FMask.Slots[I].Kind <> mskLiteral) and (FText[I + 1] = FMask.Blank) then
      begin
        Exit(I);
      end;
    end;
  end;

  Result := inherited TypingEnd;
end;

{ 잘라내기·메뉴의 삭제·낱말 지우기의 길. 글을 줄이면 뒤의 글자가 다른 칸의 값이 된다 — 칸만 비운다 }
procedure TCustomMaskEdit.DeleteSelection;
begin
  if not IsMasked then
  begin
    inherited DeleteSelection;
    Exit;
  end;

  var LFrom := SelLo;
  for var I := LFrom to Min(SelHi, Min(Length(FMask.Slots), Length(FText))) - 1 do
  begin
    if FMask.Slots[I].Kind <> mskLiteral then
    begin
      FText[I + 1] := FMask.Blank;
    end;
  end;

  FCaret := LFrom;
  Deselect;
end;

procedure TCustomMaskEdit.BuildTemplate;
begin
  Text := '';

  // 캐럿을 첫 입력 슬롯으로
  var LFirst := NextInputSlot(0);
  if LFirst < 0 then
  begin
    LFirst := 0;
  end;

  SelStart := LFirst;
end;

function TCustomMaskEdit.IsInputSlot(AIndex: Integer): Boolean;
begin
  Result := (AIndex >= 0) and (AIndex <= High(FMask.Slots)) and (FMask.Slots[AIndex].Kind <> mskLiteral);
end;

function TCustomMaskEdit.NextInputSlot(AFrom: Integer): Integer;
begin
  // 범위 가드: 음수 또는 배열 초과 시 안전 반환
  if (AFrom < 0) or (AFrom > High(FMask.Slots)) then
  begin
    Result := -1;
    Exit;
  end;

  var I := AFrom;
  while (I <= High(FMask.Slots)) and (FMask.Slots[I].Kind = mskLiteral) do
  begin
    Inc(I);
  end;

  if I <= High(FMask.Slots) then
  begin
    Result := I;
  end
  else
  begin
    Result := -1;
  end;
end;

function TCustomMaskEdit.PrevInputSlot(AFrom: Integer): Integer;
begin
  // 범위 가드: 배열 초과 시 High(FMask.Slots) 로 클램프, 음수는 즉시 -1 반환
  if AFrom < 0 then
  begin
    Result := -1;
    Exit;
  end;

  var I := AFrom;
  if I > High(FMask.Slots) then
  begin
    I := High(FMask.Slots);
  end;

  while (I >= 0) and (FMask.Slots[I].Kind = mskLiteral) do
  begin
    Dec(I);
  end;

  Result := I;   // -1 이면 없음
end;

// APos 는 베이스의 캐럿 위치가 아니라 슬롯 인덱스(0-based)로 재해석한다.
function TCustomMaskEdit.ProcessChar(var AChar: Char; APos: Integer): Boolean;
begin
  // 마스크 미설정 시 베이스 동작(NumbersOnly/CharCase) 그대로
  if not IsMasked then
  begin
    Result := inherited ProcessChar(AChar, APos);
    Exit;
  end;

  // APos = 슬롯 인덱스. InsertText override 가 입력 슬롯에서만 호출한다.
  if not IsInputSlot(APos) then
  begin
    Result := False;
    Exit;
  end;

  Result := FMask.Accept(APos, AChar);
end;

procedure TCustomMaskEdit.KeyDown(var Key: Word; Shift: TShiftState);
begin
  if not IsMasked then
  begin
    inherited KeyDown(Key, Shift);
    Exit;
  end;

  { Ctrl 과 함께 누른 키(낱말 단위 이동 등)는 조상에 맡긴다 }
  if ssCtrl in Shift then
  begin
    inherited KeyDown(Key, Shift);
    Exit;
  end;

  // 마스크 모드: ←/→ 는 리터럴 슬롯을 자동 스킵(Shift 는 선택 넓히기), Delete 는 채움문자 되돌리기
  case Key of
    VK_LEFT:
      begin
        if HasSel and not (ssShift in Shift) then
        begin
          MoveCaret(SelLo, False)
        end
        else
        begin
          var LPrev := PrevInputSlot(FCaret - 1);
          if LPrev >= 0 then
          begin
            MoveCaret(LPrev, ssShift in Shift);
          end;
        end;

        Key := 0;
        Exit;
      end;
    VK_RIGHT:
      begin
        if HasSel and not (ssShift in Shift) then
        begin
          MoveCaret(SelHi, False)
        end
        else
        begin
          var LNext := NextInputSlot(FCaret + 1);
          if LNext >= 0 then
          begin
            MoveCaret(LNext, ssShift in Shift);
          end;
        end;

        Key := 0;
        Exit;
      end;
    VK_DELETE:
      begin
        if (ssShift in Shift) and HasSel then
        begin
          { Shift+Delete = 잘라내기 — 글을 줄이지 않고 칸만 비운다 }
          CopyToClipboard;
          if not ReadOnly then
          begin
            BlankSelection;
          end;
        end
        else
        if not ReadOnly and not BlankSelection then
        begin
          // 현재 캐럿 위치의 입력 슬롯을 채움문자로 되돌림(캐럿 유지, FText 길이 불변)
          var LSlot := NextInputSlot(SelStart);
          var LFull := FText;
          // FText 가 외부(Cut/IME 등 베이스 DeleteSelection)로 슬롯보다 짧게 축소됐을 수 있어
          // 상한도 확인한다(LFull[LSlot+1] 범위 밖 쓰기 = 버퍼 오버런 방지).
          if (LSlot >= 0) and (LSlot < Length(LFull)) then
          begin
            PushUndo(1);
            LFull[LSlot + 1] := FMask.Blank;
            FText := LFull;
            DoChange;
            Invalidate;
          end;
        end;

        Key := 0;
        Exit;
      end;
  end;

  inherited KeyDown(Key, Shift);
end;

{ 캐럿이 놓인 <b>숫자 그룹</b>(연속된 숫자 슬롯)의 범위를 구한다. 숫자 슬롯이 아니면 False. }
function TCustomMaskEdit.CurrentDigitGroup(out AFrom, ATo: Integer): Boolean;
begin
  Result := False;

  var LPos := FCaret;
  { 캐럿이 그룹 바로 뒤(리터럴 위)에 있을 수 있으므로 한 칸 앞도 본다. }
  if not IsDigitSlot(LPos) and IsDigitSlot(LPos - 1) then
  begin
    LPos := LPos - 1;
  end;

  if not IsDigitSlot(LPos) then
  begin
    Exit;
  end;

  AFrom := LPos;
  while IsDigitSlot(AFrom - 1) do
  begin
    Dec(AFrom);
  end;

  ATo := LPos;
  while IsDigitSlot(ATo + 1) do
  begin
    Inc(ATo);
  end;

  Result := True;
end;

function TCustomMaskEdit.IsDigitSlot(AIndex: Integer): Boolean;
begin
  Result := (AIndex >= 0) and (AIndex <= High(FMask.Slots)) and
    (FMask.Slots[AIndex].Kind = mskDigit);
end;

{ 구분자 입력으로 현재 숫자 그룹을 마감한다. 지금까지 친 숫자를 그룹 <b>오른쪽에 맞추고</b>
  앞을 '0' 으로 채운 뒤, 구분자 다음 입력 슬롯으로 캐럿을 옮긴다.

  이렇게 하지 않으면 '099.099.099.099' 같은 자리 고정 마스크에서 IP 를 넣을 때
  1 을 001 로 <b>세 자리를 다 쳐야</b> 한다(리뷰 66). 이제 "1.2.3.4" 로 입력된다. }
function TCustomMaskEdit.CommitDigitGroup(ASep: Char): Boolean;
begin
  Result := False;

  var LFrom := 0;
  var LTo := 0;
  if not CurrentDigitGroup(LFrom, LTo) then
  begin
    Exit;
  end;

  { 그룹 바로 뒤 슬롯이 이 구분자인 리터럴이어야 한다 — 아니면 평범한 문자 입력으로 넘긴다. }
  var LSepIdx := LTo + 1;
  if (LSepIdx > High(FMask.Slots)) or (FMask.Slots[LSepIdx].Kind <> mskLiteral) or
     (FMask.Slots[LSepIdx].Literal <> ASep) then
  begin
    Exit;
  end;

  var LFull := FText;
  if Length(LFull) <= LTo then
  begin
    Exit;
  end;

  { 그룹 안에서 실제로 입력된 숫자만 모은다. }
  var LDigits := '';
  for var I := LFrom to LTo do
  begin
    var LCh := LFull[I + 1];
    if (LCh >= '0') and (LCh <= '9') then
    begin
      LDigits := LDigits + LCh;
    end;
  end;

  { 아무것도 입력하지 않았으면 구분자만으로 건너뛰지 않는다(빈 칸이 0 으로 채워지는 것 방지). }
  if LDigits = '' then
  begin
    Exit;
  end;

  PushUndo(LTo - LFrom + 1);

  var LWidth := LTo - LFrom + 1;
  while Length(LDigits) < LWidth do
  begin
    LDigits := '0' + LDigits;
  end;

  for var I := 0 to LWidth - 1 do
  begin
    LFull[LFrom + I + 1] := LDigits[I + 1];
  end;

  FText := LFull;

  var LNext := NextInputSlot(LSepIdx + 1);
  if LNext < 0 then
  begin
    LNext := LSepIdx + 1;
  end;

  FCaret := LNext;
  EnsureCaretVisible;
  DoChange;
  Invalidate;

  Result := True;
end;

procedure TCustomMaskEdit.KeyPress(var Key: Char);
begin
  { 구분자를 치면 현재 숫자 그룹을 오른쪽 정렬로 마감하고 다음 그룹으로 넘어간다. }
  if IsMasked and not ReadOnly and (Key >= ' ') and CommitDigitGroup(Key) then
  begin
    Key := #0;
    Exit;
  end;

  if IsMasked and (Key = #8) then
  begin
    // 마스크 모드 Backspace: 베이스 Delete(FText 길이 축소) 방지, 채움문자 되돌리기
    if not ReadOnly then
    begin
      MaskBackspace;
    end;

    Key := #0;
    Exit;
  end;

  inherited KeyPress(Key);
end;

function TCustomMaskEdit.BlankSelection: Boolean;
begin
  Result := False;
  if not HasSel then
  begin
    Exit;
  end;

  var LFrom := SelLo;
  var LTo := SelHi;
  var LFull := FText;
  var LAny := False;
  for var I := LFrom to Min(LTo - 1, Min(High(FMask.Slots), Length(LFull) - 1)) do
  begin
    if (FMask.Slots[I].Kind <> mskLiteral) and (LFull[I + 1] <> FMask.Blank) then
    begin
      LFull[I + 1] := FMask.Blank;
      LAny := True;
    end;
  end;

  if LAny then
  begin
    { a step of its own: joined with the letter typed before it, undo would not bring the selected text back }
    PushUndo(0);
    FText := LFull;
  end;

  MoveCaret(LFrom, False);
  if LAny then
  begin
    DoChange;
  end;

  Invalidate;
  Result := True;
end;

procedure TCustomMaskEdit.MaskBackspace;
begin
  if BlankSelection then
  begin
    Exit;
  end;

  // 캐럿 이전 입력 슬롯을 찾아 채움문자로 되돌리고 캐럿을 그 슬롯으로 이동
  var LPrev := PrevInputSlot(SelStart - 1);
  var LFull := FText;
  if (LPrev < 0) or (LPrev >= Length(LFull)) then
  begin
    Exit;   // 이전 입력 슬롯 없음 / 범위 밖(FText 축소) — 무동작(버퍼 오버런 방지)
  end;

  PushUndo(1);
  LFull[LPrev + 1] := FMask.Blank;
  FText := LFull;
  FCaret := LPrev;
  EnsureCaretVisible;
  DoChange;
  Invalidate;
end;

function TCustomMaskEdit.IsFilled: Boolean;
begin
  { 정규식은 다 친 것 뒤에도 더 올 수 있어 끝을 알 수 없다 }
  if IsRegexMasked or not IsMasked then
  begin
    Exit(inherited);
  end;

  Result := NextInputSlot(SelStart) < 0;
  for var I := 0 to High(FMask.Slots) do
  begin
    if Result and (FMask.Slots[I].Kind <> mskLiteral) then
    begin
      Result := (I < Length(FText)) and (FText[I + 1] <> FMask.Blank);
    end;
  end;
end;

procedure TCustomMaskEdit.InsertText(const AStr: string);
begin
  if ReadOnly then
  begin
    Exit;
  end;

  { 정규식 — 글자마다 「앞부분이 될 수 있는가」를 본다. 안 되면 반드시 와야 하는 구분자를 채워 다시 본다(010 다음 4 → 010-4).
    그래도 안 되면 그 글자는 받지 않는다. 뒤쪽 글은 판정하지 않는다(가운데 고치기는 검사가 마지막에 본다). }
  if IsRegexMasked then
  begin
    var LHead := Copy(FText, 1, SelStart);
    var LBuf := '';
    for var K := 1 to Length(AStr) do
    begin
      var LCh := AStr[K];
      if not inherited ProcessChar(LCh, SelStart + Length(LBuf)) then
      begin
        Continue;
      end;

      if FRegex.IsPrefix(LHead + LBuf + LCh) then
      begin
        LBuf := LBuf + LCh;
        Continue;
      end;

      var LFill := '';
      var LForced := FRegex.NextForced(LHead + LBuf);
      while (LForced <> #0) and (Length(LFill) < 8) do
      begin
        LFill := LFill + LForced;
        if FRegex.IsPrefix(LHead + LBuf + LFill + LCh) then
        begin
          Break;
        end;

        LForced := FRegex.NextForced(LHead + LBuf + LFill);
      end;

      if (LFill <> '') and FRegex.IsPrefix(LHead + LBuf + LFill + LCh) then
      begin
        LBuf := LBuf + LFill + LCh;
      end;
    end;

    if LBuf <> '' then
    begin
      inherited InsertText(LBuf);
    end;

    Exit;
  end;

  // 마스크 미설정 시 베이스 삽입 경로
  if not IsMasked then
  begin
    inherited InsertText(AStr);
    Exit;
  end;

  { 주의: 고른 글자가 있으면 그 자리의 입력 칸을 비우고 <b>선택의 앞</b>에서부터 받는다. 선택만 풀면 캐럿이 선택의
    끝에 남는다 — 전체를 고른 채로 치면(칸에 들어설 때의 기본 상태) 캐럿이 틀의 끝이라 아무 글자도 받지 못한다. }
  var LSelFrom := -1;
  var LSelCount := 0;
  if HasSel then
  begin
    LSelFrom := SelStart;
    LSelCount := SelLength;
  end;

  // 선택 하이라이트 잔존 방지(마스크는 overwrite — DeleteSelection 부적절)
  Deselect;

  { 주의: 지우기 단추·잘라내기·메뉴의 삭제는 조상의 길로 글자를 <b>줄여</b> 버린다. 글자가 틀보다 짧으면 아래의
    칸 덮어쓰기가 범위를 벗어나 아무 글자도 받지 못한다 — 한 번 지우면 그 칸은 다시 입력할 수 없다.
    틀을 다시 깔고 처음 칸부터 받는다. }
  if Length(FText) < Length(FMask.Slots) then
  begin
    BuildTemplate;
  end;

  var LCaret := SelStart;
  var LChanged := False;

  if (LSelFrom >= 0) and (LSelCount > 0) then
  begin
    var LBlanked := FText;
    var LAnyBlanked := False;
    for var I := LSelFrom to Min(LSelFrom + LSelCount - 1, Min(High(FMask.Slots), Length(LBlanked) - 1)) do
    begin
      if (FMask.Slots[I].Kind <> mskLiteral) and (LBlanked[I + 1] <> FMask.Blank) then
      begin
        LBlanked[I + 1] := FMask.Blank;
        LAnyBlanked := True;
      end;
    end;

    if LAnyBlanked then
    begin
      { a step of its own, as in TCustomEdit.InsertStr }
      PushUndo(0);
      FText := LBlanked;
      LChanged := True;
    end;

    LCaret := LSelFrom;
  end;

  for var K := 1 to Length(AStr) do
  begin
    // 현재 캐럿부터 리터럴 자동 스킵(캐럿 전진)
    var LSlot := NextInputSlot(LCaret);
    if LSlot < 0 then
    begin
      Break;   // 더 이상 입력 슬롯 없음
    end;

    var LCh := AStr[K];
    if not ProcessChar(LCh, LSlot) then
    begin
      Continue;   // 거부 문자는 무시(캐럿 유지)
    end;

    // 슬롯 overwrite (FText 는 1-based). FText 가 외부(Cut/IME)로 슬롯보다 짧게 축소됐으면
    // 범위 밖 쓰기가 되므로 상한을 확인한다(버퍼 오버런 방지).
    var LFull := FText;
    if LSlot >= Length(LFull) then
    begin
      Break;
    end;

    { one step for all of it: what was selected and what came in its place, or a pasted text }
    if not LChanged then
      PushUndo(Length(AStr));
    LFull[LSlot + 1] := LCh;
    FText := LFull;
    LChanged := True;

    // 캐럿을 다음 입력 슬롯(리터럴 스킵)으로
    var LAfter := NextInputSlot(LSlot + 1);
    if LAfter < 0 then
    begin
      LCaret := LSlot + 1;
    end
    else
    begin
      LCaret := LAfter;
    end;
  end;

  FCaret := LCaret;
  EnsureCaretVisible;
  if LChanged then
  begin
    DoChange;
  end;

  Invalidate;
end;

procedure TCustomMaskEdit.ValidateEdit;
begin
  if FMaskKind = mekRegex then
  begin
    if not IsRegexComplete then
    begin
      ValidateError;
    end;

    Exit;
  end;

  if FMask.MissingRequired(FText) >= 0 then
  begin
    ValidateError;
  end;
end;

function TCustomMaskEdit.InputUnread(out AReason: string): Boolean;
begin
  { 치다 만 것만이다 — 아무것도 치지 않은 칸은 빈 칸이다 }
  Result := not IsReadOnly and
    (not IsRegexComplete or (IsMasked and (EditText <> '') and (FMask.MissingRequired(FText) >= 0)));
  AReason := if Result then SRes(@SMaskRegexIncomplete) else '';
end;

procedure TCustomMaskEdit.ValidateError;
begin
  ShowRequiredWarning;
end;

function TCustomMaskEdit.IsMasked: Boolean;
begin
  { 자리 틀(슬롯) 마스크만 — 정규식은 보통 편집처럼 움직이고 InsertText 에서 거른다. }
  Result := (FEditMask <> '') and (FMaskKind = mekStandard);
end;

function TCustomMaskEdit.GetEditText: string;
begin
  if not IsMasked then
  begin
    Result := FText;
    Exit;
  end;

  Result := FMask.InputOf(FText);
end;
{$ENDREGION}


initialization
  { Vcl.Mask }

  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TMaskEdit]);


end.
