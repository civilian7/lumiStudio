unit Reporting.ScriptDebug;

{ A report's script a statement at a time: breakpoints, steps, the variables where it stands. A program that wants it
  makes a TReportScriptDebugger for the text of the script, says where to stop and what to do there, and puts it in
  ReportScriptDebugger while the report is made; a script of another text (a form's) runs as always.

  The script is run with a call in front of its statements (ReportScriptMarked). Only where a statement surely
  begins: "if (a)" and its "return" on the next line, an expression over several lines stay as they are, and a line
  without a mark is not stopped at.

  One thread: the one that made the debugger. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Script.QuickJS.Api;
{$ENDREGION}

type
  { on to the next breakpoint; to the next statement, into the functions called, over them, out of this one; no
    further at all }
  TReportScriptStep = (rsRun, rsInto, rsOver, rsOut, rsStop);

  TReportScriptFrame = record
    { '' : outside every function }
    FunctionName: string;
    Line: Integer;
  end;

  { "item", and what it has: "item.value" }
  TReportScriptVariable = record
    Name: string;
    Text: string;
  end;

  TReportScriptDebugger = class;

  { the script stands before the statement of ADebugger.Line until this returns }
  TReportScriptPause = reference to function(ADebugger: TReportScriptDebugger): TReportScriptStep;

  TReportScriptDebugger = class
  private
    FSource: string;
    FMarked: string;
    FLines: TArray<Integer>;
    FBreakpoints: TArray<Integer>;
    FStep: TReportScriptStep;
    { how many functions deep it stood when the step was asked for }
    FStepDepth: Integer;
    FLine: Integer;
    FThread: TThreadID;
    FContext: PJSContext;
    FIsPaused: Boolean;
    FIsStopped: Boolean;
    FIsUsable: Boolean;
    FOnPause: TReportScriptPause;
    FBeforeRun: TProc;
    procedure SetBreakpoints(const ALines: TArray<Integer>);
    { of the script's own functions }
    function DepthOf(AContext: PJSContext): Integer;
    { what the expression gives, as JSON; False: AText is what was raised }
    function Ask(const AExpression: string; out AText: string): Boolean;
  public
    constructor Create(const ASource: string);
    { the script to be made is the one it was made for, on its thread }
    function Wants(const ASource: string): Boolean;
    { a column of the marked script, in the script as it was written }
    function ColumnOf(ALine, AColumn: Integer): Integer;
    { the first line at ALine or under it that can be stopped at; 0: none }
    function LineAt(ALine: Integer): Integer;
    { AStep is where the report begins: rsInto stops at the first statement }
    procedure Start(AStep: TReportScriptStep = rsRun);

    { while it is paused: the function it stands in first }
    function Frames: TArray<TReportScriptFrame>;
    function Variables: TArray<TReportScriptVariable>;
    { in the function it stands in. It runs: what it changes is changed. False: AText is what is wrong }
    function Evaluate(const AExpression: string; out AText: string): Boolean;

    { of the script's own: a statement is reached; False: the script has to end. ABeforeRun: before anything of the
      script runs while it is paused }
    function Reached(AContext: PJSContext; ALine: Integer; const ABeforeRun: TProc): Boolean;

    property Source: string read FSource;
    { the source with its marks }
    property Marked: string read FMarked;
    property Lines: TArray<Integer> read FLines;
    property Breakpoints: TArray<Integer> read FBreakpoints write SetBreakpoints;
    property Line: Integer read FLine;
    property IsPaused: Boolean read FIsPaused;
    { rsStop was answered: the report ends with EReportCancelled, or an error that has it inside }
    property IsStopped: Boolean read FIsStopped;
    { False: with its marks the script does not compile, and it ran without them }
    property IsUsable: Boolean read FIsUsable write FIsUsable;
    property OnPause: TReportScriptPause read FOnPause write FOnPause;
  end;

var
  { nil: no script is debugged }
  ReportScriptDebugger: TReportScriptDebugger;

{ The script with __dbg(line); in front of the first statement that begins on each line. ALines: those lines, from 1 }
function ReportScriptMarked(const ASource: string; out ALines: TArray<Integer>): string;

implementation

{$REGION 'uses'}
uses
  System.Json;
{$ENDREGION}

{$REGION 'marks'}
type
  TOpening = (opBlock, opDo, opSwitch, opObject, opClass, opParen, opControl, opBracket);

  TOpened = record
    Kind: TOpening;
    { "switch (" }
    IsSwitch: Boolean;
    { in a switch: after "case", up to its colon }
    IsCase: Boolean;
    Questions: Integer;
  end;

  TPrevious = (pvStart, pvWord, pvKeyword, pvValue, pvSign, pvClosing);

const
  Blocks = [opBlock, opDo, opSwitch];
  { they go on with what stands before them }
  Continuing: array[0..9] of string = ('else', 'catch', 'finally', 'in', 'instanceof', 'of', 'case', 'default',
    'function', 'async');
  { no value ends with one }
  Keywords: array[0..32] of string = ('break', 'case', 'catch', 'class', 'const', 'continue', 'debugger', 'default',
    'delete', 'do', 'else', 'extends', 'finally', 'for', 'function', 'if', 'in', 'instanceof', 'let', 'new', 'of',
    'return', 'static', 'switch', 'throw', 'try', 'typeof', 'var', 'void', 'while', 'with', 'yield', 'async');

function IsOneOf(const AWord: string; const AWords: array of string): Boolean;
begin
  for var One in AWords do
    if One = AWord then
      Exit(True);
  Result := False;
end;

function IsNameChar(AChar: Char): Boolean;
begin
  Result := CharInSet(AChar, ['A'..'Z', 'a'..'z', '0'..'9', '_', '$', '#']) or (Ord(AChar) > 127);
end;

function ReportScriptMarked(const ASource: string; out ALines: TArray<Integer>): string;
var
  Text: TStringBuilder;
  Opened: TArray<TOpened>;
  Position, Line: Integer;
  Previous: TPrevious;
  PreviousText: string;
  { of a closing sign: what it closed }
  Closed: TOpened;
  HasNewLine, IsClassHead, IsAfterCase: Boolean;
  { do without braces: its "while" is not a statement }
  BareDo: Integer;

  function At(AOffset: Integer = 0): Char;
  begin
    Result := if Position + AOffset <= ASource.Length then ASource[Position + AOffset] else #0;
  end;

  procedure Take(ACount: Integer = 1);
  begin
    for var I := 1 to ACount do
      if Position <= ASource.Length then
      begin
        if ASource[Position] = #10 then
          Inc(Line);
        Text.Append(ASource[Position]);
        Inc(Position);
      end;
  end;

  procedure TakeText(AQuote: Char);
  begin
    Take;
    while (At <> #0) and (At <> AQuote) and (At <> #10) do
      Take(if At = '\' then 2 else 1);
    Take;
  end;

  { with the expressions in it, and the texts in those }
  procedure TakeTemplate;
  begin
    Take;
    while (At <> #0) and (At <> '`') do
      if At = '\' then
        Take(2)
      else if (At = '$') and (At(1) = '{') then
      begin
        Take(2);
        var Depth := 1;
        while (At <> #0) and (Depth > 0) do
          case At of
            '`': TakeTemplate;
            '"', '''': TakeText(At);
            '{':
              begin
                Inc(Depth);
                Take;
              end;
            '}':
              begin
                Dec(Depth);
                Take;
              end;
          else
            Take;
          end;
      end
      else
        Take;
    Take;
  end;

  procedure TakeExpression;
  begin
    Take;
    var IsInSet := False;
    while (At <> #0) and (At <> #10) and (IsInSet or (At <> '/')) do
    begin
      if At = '[' then
        IsInSet := True
      else if At = ']' then
        IsInSet := False;
      Take(if At = '\' then 2 else 1);
    end;
    Take;
    while IsNameChar(At) do
      Take;
  end;

  function Top: TOpening;
  begin
    Result := if Opened = nil then opBlock else Opened[High(Opened)].Kind;
  end;

  { what stands before is an expression that may be at its end }
  function EndsValue: Boolean;
  begin
    Result := (Previous in [pvWord, pvValue]) or (Previous = pvClosing) and
      (Closed.Kind in [opObject, opParen, opBracket]);
  end;

  { a statement begins with the word or the sign at Position }
  function Begins(const AWord: string): Boolean;
  begin
    if not (Top in Blocks) or (ALines <> nil) and (ALines[High(ALines)] = Line) then
      Exit(False);
    if (AWord <> '') and IsOneOf(AWord, Continuing) then
      Exit(False);
    if (AWord = 'while') and ((BareDo > 0) or (Previous = pvClosing) and (Closed.Kind = opDo)) then
      Exit(False);

    if IsAfterCase or (Previous = pvStart) or (Previous = pvSign) and ((PreviousText = ';') or (PreviousText = '{')) then
      Exit(True);
    if AWord = '' then
      Exit(False);
    if (Previous = pvClosing) and (Closed.Kind in Blocks + [opClass]) then
      Exit(True);
    { no semicolon: the line's end ends it when a name cannot go on with it }
    Result := HasNewLine and EndsValue;
  end;

  procedure MarkHere;
  begin
    ALines := ALines + [Line];
    Text.Append('__dbg(').Append(Line).Append(');');
  end;

  procedure Open(AKind: TOpening; AIsSwitch: Boolean = False);
  begin
    var One := Default(TOpened);
    One.Kind := AKind;
    One.IsSwitch := AIsSwitch;
    Opened := Opened + [One];
  end;

  function KindOfBrace: TOpening;
  begin
    if IsClassHead then
      Exit(opClass);
    if Previous = pvClosing then
      Exit(if Closed.IsSwitch then opSwitch else if Closed.Kind in [opParen, opControl] + Blocks + [opClass] then opBlock
        else opObject);
    if Previous = pvKeyword then
      Exit(if PreviousText = 'do' then opDo else
        if IsOneOf(PreviousText, ['else', 'try', 'finally', 'catch', 'static']) then opBlock else opObject);
    if (Previous = pvStart) or IsAfterCase then
      Exit(opBlock);
    Result := if (Previous = pvSign) and ((PreviousText = '=>') or (Top in Blocks) and
      ((PreviousText = ';') or (PreviousText = '{'))) then opBlock else opObject;
  end;

  procedure Became(AKind: TPrevious; const AText: string);
  begin
    Previous := AKind;
    PreviousText := AText;
    HasNewLine := False;
    IsAfterCase := False;
  end;

begin
  ALines := nil;
  Opened := nil;
  Position := 1;
  Line := 1;
  Previous := pvStart;
  PreviousText := '';
  Closed := Default(TOpened);
  HasNewLine := False;
  IsClassHead := False;
  IsAfterCase := False;
  BareDo := 0;

  Text := TStringBuilder.Create;
  try
    while Position <= ASource.Length do
    begin
      var Letter := At;
      if Letter <= ' ' then
      begin
        HasNewLine := HasNewLine or (Letter = #10);
        Take;
        Continue;
      end;
      if (Letter = '/') and (At(1) = '/') then
      begin
        while (At <> #0) and (At <> #10) do
          Take;
        Continue;
      end;
      if (Letter = '/') and (At(1) = '*') then
      begin
        var Before := Line;
        Take(2);
        while (At <> #0) and not ((At = '*') and (At(1) = '/')) do
          Take;
        Take(2);
        HasNewLine := HasNewLine or (Line > Before);
        Continue;
      end;

      { "do" and no brace }
      if (Previous = pvKeyword) and (PreviousText = 'do') and (Letter <> '{') then
      begin
        Inc(BareDo);
        PreviousText := 'do ';
      end;

      if IsNameChar(Letter) and not CharInSet(Letter, ['0'..'9']) then
      begin
        var Ending := Position;
        while (Ending <= ASource.Length) and IsNameChar(ASource[Ending]) do
          Inc(Ending);
        var Word := Copy(ASource, Position, Ending - Position);
        { a.default }
        var IsMember := (Previous = pvSign) and ((PreviousText = '.') or (PreviousText = '?.'));
        if not IsMember and Begins(Word) then
          MarkHere;
        Take(Word.Length);

        if not IsMember then
        begin
          if (Word = 'while') and (BareDo > 0) and (Top in Blocks) then
            Dec(BareDo);
          if Word = 'class' then
            IsClassHead := True;
          if (Top = opSwitch) and ((Word = 'case') or (Word = 'default')) then
          begin
            Opened[High(Opened)].IsCase := True;
            Opened[High(Opened)].Questions := 0;
          end;
        end;
        Became(if IsMember or not IsOneOf(Word, Keywords) then pvWord else pvKeyword, Word);
        Continue;
      end;

      case Letter of
        '0'..'9':
          begin
            while IsNameChar(At) or (At = '.') do
              Take;
            Became(pvValue, '');
          end;
        '"', '''':
          begin
            TakeText(Letter);
            Became(pvValue, '');
          end;
        '`':
          begin
            TakeTemplate;
            Became(pvValue, '');
          end;
        '/':
          if EndsValue then
          begin
            Take;
            Became(pvSign, '/');
          end
          else
          begin
            TakeExpression;
            Became(pvValue, '');
          end;
        '{':
          begin
            Open(KindOfBrace);
            IsClassHead := False;
            Take;
            Became(pvSign, '{');
          end;
        '(', '[':
          begin
            if Begins('') then
              MarkHere;
            if Letter = '[' then
              Open(opBracket)
            else
              Open(if (Previous = pvKeyword) and IsOneOf(PreviousText, ['if', 'for', 'while', 'with', 'switch']) then
                opControl else opParen, (Previous = pvKeyword) and (PreviousText = 'switch'));
            Take;
            Became(pvSign, Letter);
          end;
        '}', ')', ']':
          begin
            if Opened <> nil then
            begin
              Closed := Opened[High(Opened)];
              SetLength(Opened, Length(Opened) - 1);
            end;
            Take;
            Became(pvClosing, Letter);
          end;
      else
        var Sign: string := Letter;
        if (Letter = '=') and (At(1) = '>') or (Letter = '?') and CharInSet(At(1), ['.', '?']) then
          Sign := Sign + At(1);
        { a++ / 2 }
        if CharInSet(Letter, ['+', '-']) and (At(1) = Letter) and EndsValue and not HasNewLine then
        begin
          Take(2);
          Became(pvValue, '');
          Continue;
        end;
        if CharInSet(Letter, ['+', '-', '!', '~']) and Begins('') then
          MarkHere;
        Take(Sign.Length);
        var IsCaseColon := False;
        if Opened <> nil then
        begin
          var Last := High(Opened);
          if Sign = '?' then
            Inc(Opened[Last].Questions)
          else if (Sign = ':') and Opened[Last].IsCase then
            if Opened[Last].Questions > 0 then
              Dec(Opened[Last].Questions)
            else
            begin
              Opened[Last].IsCase := False;
              IsCaseColon := True;
            end;
        end;
        Became(pvSign, Sign);
        IsAfterCase := IsCaseColon;
      end;
    end;
    Result := Text.ToString;
  finally
    Text.Free;
  end;
end;
{$ENDREGION}

{$REGION 'TReportScriptDebugger'}
const
  { a value on a line, cut when it is long. A text in quotes, a list by how many it has }
  ShowValue =
    'function __show(v) { var cut = function (s) { return s.length > 200 ? s.slice(0, 200) + "..." : s; };' +
    ' if (v === undefined) return "undefined"; if (v === null) return "null";' +
    ' if (typeof v === "string") return cut(JSON.stringify(v));' +
    ' if (typeof v === "function") return "function " + v.name; if (typeof v !== "object") return String(v);' +
    ' if (v instanceof Date) return isNaN(v) ? "Invalid Date" : v.getFullYear() + "-" +' +
    ' [v.getMonth() + 1, v.getDate()].map(function (n) { return String(n).padStart(2, "0"); }).join("-") + " " +' +
    ' [v.getHours(), v.getMinutes(), v.getSeconds()].map(function (n) { return String(n).padStart(2, "0"); }).join(":");' +
    ' if (Array.isArray(v)) return cut("(" + v.length + ") " + JSON.stringify(v.slice(0, 10)));' +
    ' if (v instanceof Error) return String(v); return cut(JSON.stringify(v)); }';

  { __scope__ is the engine's: the variables where the script stands, then what the objects among them have }
  ScopeValues =
    '(function (scope) { ' + ShowValue + ' var found = []; var add = function (name, read) { var said;' +
    ' try { said = __show(read()); } catch (e) { said = String(e); } found.push([name, said]); };' +
    ' var names = Object.keys(scope);' +
    ' names.forEach(function (name) { add(name, function () { return scope[name]; }); });' +
    ' names.forEach(function (name) { var v = scope[name]; if (v !== null && typeof v === "object" && !Array.isArray(v) && !(v instanceof Date))' +
    ' Object.keys(v).slice(0, 40).forEach(function (key) { add(name + "." + key, function () { return v[key]; }); }); });' +
    ' return found; })(__scope__)';

constructor TReportScriptDebugger.Create(const ASource: string);
begin
  inherited Create;
  FSource := ASource.Replace(#13#10, #10);
  FMarked := ReportScriptMarked(FSource, FLines);
  FThread := GetCurrentThreadId;
  FIsUsable := True;
end;

function TReportScriptDebugger.Wants(const ASource: string): Boolean;
begin
  Result := (GetCurrentThreadId = FThread) and (ASource.Replace(#13#10, #10) = FSource);
end;

function TReportScriptDebugger.LineAt(ALine: Integer): Integer;
begin
  Result := 0;
  for var One in FLines do
    if One >= ALine then
      Exit(One);
end;

function TReportScriptDebugger.ColumnOf(ALine, AColumn: Integer): Integer;
begin
  Result := AColumn;
  var Mark := Format('__dbg(%d);', [ALine]);
  var Found := FMarked.IndexOf(Mark);
  if Found < 0 then
    Exit;
  { from the line's beginning }
  var Before := 0;
  while (Found - Before > 0) and (FMarked[Found - Before] <> #10) do
    Inc(Before);
  if AColumn > Before + Mark.Length then
    Result := AColumn - Mark.Length;
end;

procedure TReportScriptDebugger.SetBreakpoints(const ALines: TArray<Integer>);
begin
  FBreakpoints := nil;
  for var One in ALines do
  begin
    var Found := LineAt(One);
    if Found > 0 then
      FBreakpoints := FBreakpoints + [Found];
  end;
end;

procedure TReportScriptDebugger.Start(AStep: TReportScriptStep);
begin
  FStep := AStep;
  FStepDepth := 0;
  FIsStopped := False;
  FIsUsable := True;
end;

function TReportScriptDebugger.Ask(const AExpression: string; out AText: string): Boolean;
begin
  Result := False;
  AText := '';
  if FContext = nil then
    Exit;
  { the time the script stood is not the script's }
  if FIsPaused and Assigned(FBeforeRun) then
    FBeforeRun();
  var Answer := QJS_DebugEval(FContext, PAnsiChar(UTF8Encode(AExpression)));
  if Answer = nil then
    Exit;
  var Said: string;
  try
    Said := UTF8ToString(RawByteString(Answer));
  finally
    QJS_DebugFreeString(Answer);
  end;
  if FIsPaused and Assigned(FBeforeRun) then
    FBeforeRun();

  var Parsed := TJsonBaseObject.Parse(Said);
  try
    if Parsed is TJsonObject then
    begin
      Result := TJsonObject(Parsed).B['ok'];
      AText := TJsonObject(Parsed).S['text'];
    end;
  finally
    Parsed.Free;
  end;
end;

{ "    at paint (script:3:5)" }
function FramesOf(const AStack: string): TArray<TReportScriptFrame>;
const
  Place = 'script:';
begin
  Result := nil;
  for var Written in AStack.Split([#10]) do
  begin
    var Found := Written.IndexOf('(' + Place);
    var IsBare := Found < 0;
    if IsBare then
      Found := Written.IndexOf('at ' + Place);
    if Found < 0 then
      Continue;
    var Frame: TReportScriptFrame;
    var Name := if IsBare then '' else Written.Substring(0, Found).Trim;
    if Name.StartsWith('at ') then
      Name := Name.Substring(3).Trim;
    Frame.FunctionName := if (Name = '<eval>') or (Name = '<anonymous>') then '' else Name;
    var Numbers := Written.Substring(Written.IndexOf(Place, Found) + Place.Length).Split([':', ')']);
    Frame.Line := if Numbers = nil then 0 else StrToIntDef(Numbers[0], 0);
    Result := Result + [Frame];
  end;
end;

function TReportScriptDebugger.Frames: TArray<TReportScriptFrame>;
begin
  Result := nil;
  var Said: string;
  { the engine keeps ten calls unless it is told }
  if not Ask('(function () { var kept = Error.stackTraceLimit; Error.stackTraceLimit = 1000; try {' +
    ' return new Error().stack; } finally { Error.stackTraceLimit = kept; } })()', Said) then
    Exit;
  { a text of JSON inside the answer's }
  var Parsed := TJsonBaseObject.Parse('[' + Said + ']');
  try
    if Parsed is TJsonArray then
      Result := FramesOf(TJsonArray(Parsed).S[0]);
  finally
    Parsed.Free;
  end;
end;

function TReportScriptDebugger.DepthOf(AContext: PJSContext): Integer;
begin
  FContext := AContext;
  Result := Length(Frames);
end;

function TReportScriptDebugger.Variables: TArray<TReportScriptVariable>;
begin
  Result := nil;
  var Said: string;
  if not FIsPaused or not Ask(ScopeValues, Said) then
    Exit;
  var Parsed := TJsonBaseObject.Parse(Said);
  try
    if Parsed is TJsonArray then
      for var I := 0 to TJsonArray(Parsed).Count - 1 do
      begin
        var One: TReportScriptVariable;
        One.Name := TJsonArray(Parsed).A[I].S[0];
        One.Text := TJsonArray(Parsed).A[I].S[1];
        Result := Result + [One];
      end;
  finally
    Parsed.Free;
  end;
end;

function TReportScriptDebugger.Evaluate(const AExpression: string; out AText: string): Boolean;
begin
  AText := '';
  if not FIsPaused or (Trim(AExpression) = '') then
    Exit(False);
  var Said: string;
  { the brackets on a line of their own: a comment at the end takes none of them }
  Result := Ask('(function () { ' + ShowValue + ' return __show; })()((' + AExpression + #10'))', Said);
  if not Result then
  begin
    AText := Said;
    Exit;
  end;
  var Parsed := TJsonBaseObject.Parse('[' + Said + ']');
  try
    AText := if Parsed is TJsonArray then TJsonArray(Parsed).S[0] else Said;
  finally
    Parsed.Free;
  end;
end;

function TReportScriptDebugger.Reached(AContext: PJSContext; ALine: Integer; const ABeforeRun: TProc): Boolean;
begin
  if FIsStopped then
    Exit(False);
  { what an expression runs while the script stands is not stopped in }
  if FIsPaused or not Assigned(FOnPause) then
    Exit(True);

  FBeforeRun := ABeforeRun;
  var IsHere := FStep = rsInto;
  if not IsHere then
    for var One in FBreakpoints do
      IsHere := IsHere or (One = ALine);
  if not IsHere and (FStep in [rsOver, rsOut]) then
  begin
    var Depth := DepthOf(AContext);
    IsHere := if FStep = rsOver then Depth <= FStepDepth else Depth < FStepDepth;
  end;
  if not IsHere then
    Exit(True);

  FContext := AContext;
  FLine := ALine;
  FIsPaused := True;
  try
    FStep := FOnPause(Self);
    if Assigned(FBeforeRun) then
      FBeforeRun();
    if FStep in [rsOver, rsOut] then
      FStepDepth := DepthOf(AContext);
  finally
    FIsPaused := False;
    FContext := nil;
    FBeforeRun := nil;
  end;
  FIsStopped := FStep = rsStop;
  Result := not FIsStopped;
end;
{$ENDREGION}

end.
