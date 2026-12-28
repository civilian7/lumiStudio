unit System.FormText;

(* The text of a form file (.form) as a tree: the syntax only, no class is needed - what Vcl.FormFile applies to a
  form or checks against RTTI, and what a tool reads without the visual library (lumi manual). The syntax is
  described in Vcl.FormFile and help\form-syntax.md. *)

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes;
{$ENDREGION}

const
  { the form file format this parser reads (the file's first line: format 1) }
  FormFormatVersion = '1';

type
  TFormDiagnostic = record
    FileName: string;
    Line, Col: Integer;
    Code: string;
    Message: string;
    { told, but the form is good: a build goes on }
    Warning: Boolean;
    { LUMI1012 for a component without a field: the field a tool adds to
      FixClass (lumi build --fix) - its name, type and the type's unit }
    FixClass, FixField, FixType, FixUnit: string;
    function ToText: string;
    function ToJson: string;
  end;
  TFormDiagnostics = array of TFormDiagnostic;

  TFormValueKind = (vkString, vkNumber, vkIdent, vkSet, vkTuple, vkObject, vkCollection, vkFile);

  TFormPropNode = class
    Name: string;
    Kind: TFormValueKind;
    Value: string;
    { where it starts (its name, a value without one its first character) and the place just after its last character }
    Line, Col: Integer;
    EndLine, EndCol: Integer;
    { vkSet, vkTuple, vkCollection: the element values (TFormPropNode) }
    Items: TList;
    { vkObject: its properties (TFormPropNode) }
    Props: TList;
    constructor Create;
    destructor Destroy; override;
  end;

  TFormObjNode = class
    Name, TypeName: string;
    { the root's "extends" type }
    BaseTypeName: string;
    (* "inherited Name { .. }": a component of the base form *)
    IsInherited: Boolean;
    { where its header starts and the place just after its closing brace }
    Line, Col: Integer;
    EndLine, EndCol: Integer;
    Props: TList;
    Children: TList;
    constructor Create;
    destructor Destroy; override;
  end;

  TFormTokenKind = (tkEnd, tkName, tkNumber, tkText, tkSymbol);

  TFormToken = record
    Kind: TFormTokenKind;
    Text: string;
    Line, Col: Integer;
  end;

  TFormTextParser = class
    FileName: string;
    Diags: TFormDiagnostics;
    Source: string;
    Position, Line, Col: Integer;
    Token: TFormToken;
    { the place just after the token before Token: where what was just read ends }
    LastEndLine, LastEndCol: Integer;
    { values in values and components in components: each level is a call }
    Depth: Integer;
    procedure Error(ALine, ACol: Integer; const ACode, AMsg: string);
    procedure Advance;
    procedure SkipBlank;
    procedure ReadText;
    procedure Next;
    function IsSymbol(const ASymbol: string): Boolean;
    function IsName(const AName: string): Boolean;
    function Expect(const ASymbol: string): Boolean;
    function TooDeep: Boolean;
    function ParseValue: TFormPropNode;
    function ParseValueAt: TFormPropNode;
    function ParseObjectValue: TFormPropNode;
    procedure ParseBlock(ANode: TFormObjNode);
    procedure ParseBlockAt(ANode: TFormObjNode);
    { the file's first lines alone: format, form Name: Type [extends Base]; nil when it starts otherwise }
    function ParseHeader(const AText: string): TFormObjNode;
    function Parse(const AText: string): TFormObjNode;
  end;

function FormFileJsonEscape(const AText: string): string;

implementation

function FormFileJsonEscape(const AText: string): string;
var
  C: Char;
begin
  Result := '';
  for C in AText do
    case C of
      '"': Result := Result + '\"';
      '\': Result := Result + '\\';
      #10: Result := Result + '\n';
      #13: Result := Result + '\r';
      #9: Result := Result + '\t';
    else
      if C < ' ' then
        Result := Result + '\u' + IntToHex(Ord(C), 4)
      else
        Result := Result + C;
    end;
end;

function TFormDiagnostic.ToText: string;
begin
  Result := Format('%s(%d,%d) %s: %s %s', [FileName, Line, Col, if Warning then 'Warning' else 'Error', Code, Message]);
end;

function TFormDiagnostic.ToJson: string;
begin
  Result := Format('{"file":"%s","line":%d,"column":%d,"severity":"%s","code":"%s","message":"%s"',
    [FormFileJsonEscape(FileName), Line, Col, if Warning then 'warning' else 'error', Code, FormFileJsonEscape(Message)]);
  if FixField <> '' then
    Result := Result + Format(',"fix":{"addField":"%s","type":"%s","unit":"%s","class":"%s"}',
      [FormFileJsonEscape(FixField), FormFileJsonEscape(FixType), FormFileJsonEscape(FixUnit), FormFileJsonEscape(FixClass)]);
  Result := Result + '}';
end;

constructor TFormPropNode.Create;
begin
  Items := TList.Create;
  Props := TList.Create;
end;

destructor TFormPropNode.Destroy;
begin
  for var Index := 0 to Items.Count - 1 do
    TFormPropNode(Items[Index]).Free;
  for var Index := 0 to Props.Count - 1 do
    TFormPropNode(Props[Index]).Free;
  Items.Free;
  Props.Free;
  inherited Destroy;
end;

constructor TFormObjNode.Create;
begin
  Props := TList.Create;
  Children := TList.Create;
end;

destructor TFormObjNode.Destroy;
begin
  for var Index := 0 to Props.Count - 1 do
    TFormPropNode(Props[Index]).Free;
  for var Index := 0 to Children.Count - 1 do
    TFormObjNode(Children[Index]).Free;
  Props.Free;
  Children.Free;
  inherited Destroy;
end;

{ ---- parser ---- }

procedure TFormTextParser.Error(ALine, ACol: Integer; const ACode, AMsg: string);
begin
  var Count := Length(Diags);
  SetLength(Diags, Count + 1);
  Diags[Count].FileName := FileName;
  Diags[Count].Line := ALine;
  Diags[Count].Col := ACol;
  Diags[Count].Code := ACode;
  Diags[Count].Message := AMsg;
end;

procedure TFormTextParser.Advance;
begin
  if (Position <= Length(Source)) and (Source[Position] = #10) then
  begin
    Inc(Line);
    Col := 1;
  end
  else
    Inc(Col);
  Inc(Position);
end;

procedure TFormTextParser.SkipBlank;
begin
  while Position <= Length(Source) do
  begin
    var Ch := Source[Position];
    if CharInSet(Ch, [' ', #9, #10, #13]) or (Ch = #$FEFF) then
      Advance
    else if (Ch = '/') and (Position < Length(Source)) and (Source[Position + 1] = '/') then
    begin
      while (Position <= Length(Source)) and (Source[Position] <> #10) do
        Advance;
    end
    else if (Ch = '/') and (Position < Length(Source)) and (Source[Position + 1] = '*') then
    begin
      var StartLine := Line;
      var StartCol := Col;
      Advance;
      Advance;
      while (Position < Length(Source)) and not ((Source[Position] = '*') and (Source[Position + 1] = '/')) do
        Advance;
      if Position >= Length(Source) then
      begin
        Error(StartLine, StartCol, 'LUMI1008', 'comment "/*" has no closing "*/"');
        Position := Length(Source) + 1;
      end
      else
      begin
        Advance;
        Advance;
      end;
    end
    else
      Break;
  end;
end;

{ "text" with escapes, or a """ block: its lines lose the indentation of
  the closing """; the lines are joined with LF (as \n), the file's and the platform's line ends do not enter the value }
procedure TFormTextParser.ReadText;
begin
  var StartLine := Line;
  var StartCol := Col;
  if Copy(Source, Position, 3) = '"""' then
  begin
    Advance; Advance; Advance;
    var Body := '';
    while (Position <= Length(Source)) and (Copy(Source, Position, 3) <> '"""') do
    begin
      Body := Body + Source[Position];
      Advance;
    end;
    if Position > Length(Source) then
    begin
      Error(StartLine, StartCol, 'LUMI1008', 'text block """ has no closing """');
      Token.Text := Body;
      Exit;
    end;
    Advance; Advance; Advance;
    var BlockLines := Body.Replace(#13, '').Split([#10]);
    { the first line break belongs to the opening """, the last line holds the
      closing one's indentation }
    var Indent := '';
    if Length(BlockLines) > 0 then
    begin
      Indent := BlockLines[High(BlockLines)];
      if Trim(Indent) = '' then
        SetLength(BlockLines, Length(BlockLines) - 1)
      else
        Indent := '';
    end;
    if (Length(BlockLines) > 0) and (Trim(BlockLines[0]) = '') then
      Delete(BlockLines, 0, 1);
    var Joined := '';
    for var Index := 0 to High(BlockLines) do
    begin
      var BlockLine := BlockLines[Index];
      if BlockLine.StartsWith(Indent) then
        BlockLine := Copy(BlockLine, Length(Indent) + 1, MaxInt);
      Joined := Joined + (if Index > 0 then #10 else '') + BlockLine;
    end;
    Token.Text := Joined;
    Exit;
  end;
  Advance;
  var Text := '';
  while (Position <= Length(Source)) and not CharInSet(Source[Position], ['"', #10]) do
  begin
    if (Source[Position] = '\') and (Position < Length(Source)) then
    begin
      var EscapeCol := Col;
      Advance;
      case Source[Position] of
        '"', '\': Text := Text + Source[Position];
        'n': Text := Text + #10;
        't': Text := Text + #9;
        'u':
          begin
            (* \u{AC00} *)
            if (Position < Length(Source)) and (Source[Position + 1] = '{') then
            begin
              Advance;
              var Hex := '';
              while (Position < Length(Source)) and (Source[Position + 1] <> '}') do
              begin
                Advance;
                Hex := Hex + Source[Position];
              end;
              Advance;
              var CodePoint: Integer;
              if TryStrToInt('$' + Hex, CodePoint) and (CodePoint >= 0) and (CodePoint <= $10FFFF) then
                Text := Text + UnicodeString(UCS4String([UCS4Char(CodePoint), 0]))
              else
                Error(Line, EscapeCol, 'LUMI1008', 'invalid character code \u{' + Hex + '}');
            end
            else
              Error(Line, EscapeCol, 'LUMI1008', 'expected \u{hex}');
          end;
      else
        Error(Line, EscapeCol, 'LUMI1008', 'unknown escape \' + Source[Position]);
      end;
      Advance;
      Continue;
    end;
    Text := Text + Source[Position];
    Advance;
  end;
  if (Position > Length(Source)) or (Source[Position] <> '"') then
    Error(StartLine, StartCol, 'LUMI1008', 'unterminated text')
  else
    Advance;
  Token.Text := Text;
end;

procedure TFormTextParser.Next;
begin
  LastEndLine := Line;
  LastEndCol := Col;
  SkipBlank;
  Token.Line := Line;
  Token.Col := Col;
  Token.Text := '';
  if Position > Length(Source) then
  begin
    Token.Kind := tkEnd;
    Exit;
  end;
  var Ch := Source[Position];
  if CharInSet(Ch, ['A'..'Z', 'a'..'z', '_']) or (Ord(Ch) > 127) then
  begin
    Token.Kind := tkName;
    { a path or a qualified type: Margins.Left, Vcl.Grid.TGrid }
    while (Position <= Length(Source)) and (CharInSet(Source[Position], ['A'..'Z', 'a'..'z', '0'..'9', '_']) or
      (Ord(Source[Position]) > 127) or ((Source[Position] = '.') and (Position < Length(Source)) and
      CharInSet(Source[Position + 1], ['A'..'Z', 'a'..'z', '_']))) do
    begin
      Token.Text := Token.Text + Source[Position];
      Advance;
    end;
  end
  else if CharInSet(Ch, ['0'..'9', '$']) or ((Ch = '-') and (Position < Length(Source)) and
    CharInSet(Source[Position + 1], ['0'..'9', '$'])) then
  begin
    Token.Kind := tkNumber;
    Token.Text := Ch;
    Advance;
    { the sign of an exponent: 1.5E-7 }
    var Hexadecimal := (Ch = '$') or ((Position <= Length(Source)) and (Source[Position] = '$'));
    while (Position <= Length(Source)) and (CharInSet(Source[Position], ['0'..'9', '.', 'A'..'F', 'a'..'f', 'x']) or
      (not Hexadecimal and CharInSet(Source[Position], ['+', '-']) and CharInSet(Source[Position - 1], ['E', 'e']) and
      (Position < Length(Source)) and CharInSet(Source[Position + 1], ['0'..'9']))) do
    begin
      Token.Text := Token.Text + Source[Position];
      Advance;
    end;
  end
  else if Ch = '"' then
  begin
    Token.Kind := tkText;
    ReadText;
  end
  else if CharInSet(Ch, ['{', '}', '[', ']', '(', ')', ':', '=', ',', ';']) then
  begin
    Token.Kind := tkSymbol;
    Token.Text := Ch;
    Advance;
  end
  else
  begin
    Error(Line, Col, 'LUMI1008', 'unexpected character "' + Ch + '"');
    Advance;
    Next;
  end;
end;

function TFormTextParser.IsSymbol(const ASymbol: string): Boolean;
begin
  Result := (Token.Kind = tkSymbol) and (Token.Text = ASymbol);
end;

function TFormTextParser.IsName(const AName: string): Boolean;
begin
  Result := (Token.Kind = tkName) and (Token.Text = AName);
end;

function TFormTextParser.Expect(const ASymbol: string): Boolean;
begin
  Result := IsSymbol(ASymbol);
  if Result then
    Next
  else
    Error(Token.Line, Token.Col, 'LUMI1008', Format('expected "%s"%s', [ASymbol,
      if Token.Kind = tkEnd then ' before the end of the file' else ', found "' + Token.Text + '"']));
end;

(* the { Name = value ... } object value *)
function TFormTextParser.ParseObjectValue: TFormPropNode;
begin
  Result := TFormPropNode.Create;
  Result.Kind := vkObject;
  Result.Line := Token.Line;
  Result.Col := Token.Col;
  Next;
  while not IsSymbol('}') and (Token.Kind <> tkEnd) do
  begin
    if Token.Kind <> tkName then
    begin
      Error(Token.Line, Token.Col, 'LUMI1008', 'expected "Property = value", found "' + Token.Text + '"');
      Next;
      Continue;
    end;
    var Name := Token.Text;
    var NameLine := Token.Line;
    var NameCol := Token.Col;
    Next;
    if not Expect('=') then
      Continue;
    var Value := ParseValue;
    Value.Name := Name;
    Value.Line := NameLine;
    Value.Col := NameCol;
    Result.Props.Add(Value);
    if IsSymbol(';') or IsSymbol(',') then
      Next;
  end;
  Expect('}');
  Result.EndLine := LastEndLine;
  Result.EndCol := LastEndCol;
end;

{ A file of some ten thousand "[" ended the program (the stack): past this depth it is an error, and the rest is not read. }
function TFormTextParser.TooDeep: Boolean;
const
  MaxDepth = 256;
begin
  Result := Depth > MaxDepth;
  if Result and (Token.Kind <> tkEnd) then
  begin
    Error(Token.Line, Token.Col, 'LUMI1008', 'nested deeper than ' + IntToStr(MaxDepth) + ' levels');
    Position := Length(Source) + 1;
    Token.Kind := tkEnd;
    Token.Text := '';
  end;
end;

function TFormTextParser.ParseValue: TFormPropNode;
begin
  Inc(Depth);
  try
    if TooDeep then
    begin
      Result := TFormPropNode.Create;
      Result.Line := Token.Line;
      Result.Col := Token.Col;
    end
    else
      Result := ParseValueAt;
  finally
    Dec(Depth);
  end;
end;

procedure TFormTextParser.ParseBlock(ANode: TFormObjNode);
begin
  Inc(Depth);
  try
    if not TooDeep then
      ParseBlockAt(ANode);
  finally
    Dec(Depth);
  end;
end;

function TFormTextParser.ParseValueAt: TFormPropNode;
begin
  Result := TFormPropNode.Create;
  Result.Line := Token.Line;
  Result.Col := Token.Col;
  case Token.Kind of
    tkText:
      begin
        Result.Kind := vkString;
        Result.Value := Token.Text;
        Next;
      end;
    tkNumber:
      begin
        Result.Kind := vkNumber;
        Result.Value := Token.Text;
        Next;
      end;
    tkName:
      if Token.Text = 'file' then
      begin
        { file("images/logo.png") }
        Result.Kind := vkFile;
        Next;
        if Expect('(') then
        begin
          if Token.Kind = tkText then
          begin
            Result.Value := Token.Text;
            Next;
          end
          else
            Error(Token.Line, Token.Col, 'LUMI1008', 'file(...) takes a quoted path');
          Expect(')');
        end;
      end
      else
      begin
        Result.Kind := vkIdent;
        Result.Value := Token.Text;
        Next;
      end;
    tkSymbol:
      if Token.Text = '[' then
      begin
        (* a set [a, b], or a collection [ { .. } { .. } ] *)
        Result.Kind := vkSet;
        Next;
        while not IsSymbol(']') and (Token.Kind <> tkEnd) do
        begin
          if IsSymbol('{') then
          begin
            Result.Kind := vkCollection;
            Result.Items.Add(ParseObjectValue);
          end
          else
            Result.Items.Add(ParseValue);
          if IsSymbol(',') then
            Next;
        end;
        Expect(']');
      end
      else if Token.Text = '(' then
      begin
        Result.Kind := vkTuple;
        Next;
        while not IsSymbol(')') and (Token.Kind <> tkEnd) do
        begin
          Result.Items.Add(ParseValue);
          if IsSymbol(',') then
            Next
          else
            Break;
        end;
        Expect(')');
      end
      else if Token.Text = '{' then
      begin
        Result.Free;
        Result := ParseObjectValue;
      end
      else
      begin
        Error(Token.Line, Token.Col, 'LUMI1008', 'expected a value, found "' + Token.Text + '"');
        Result.Kind := vkIdent;
        Next;
      end;
  else
    Error(Token.Line, Token.Col, 'LUMI1008', 'expected a value before the end of the file');
    Result.Kind := vkIdent;
  end;
  Result.EndLine := LastEndLine;
  Result.EndCol := LastEndCol;
end;

(* a block: Property = value, Name: Type { .. }, inherited Name { .. } *)
procedure TFormTextParser.ParseBlockAt(ANode: TFormObjNode);
begin
  var OpenLine := Token.Line;
  var OpenCol := Token.Col;
  if not Expect('{') then
    Exit;
  while not IsSymbol('}') do
  begin
    if Token.Kind = tkEnd then
    begin
      Error(OpenLine, OpenCol, 'LUMI1008', Format('"%s" has no closing "}"', [ANode.Name]));
      ANode.EndLine := LastEndLine;
      ANode.EndCol := LastEndCol;
      Exit;
    end;
    if Token.Kind <> tkName then
    begin
      Error(Token.Line, Token.Col, 'LUMI1008', 'expected "Property = value", "Name: Type {" or "inherited Name {", found "' +
        Token.Text + '"');
      Next;
      Continue;
    end;
    var NameLine := Token.Line;
    var NameCol := Token.Col;
    if IsName('inherited') then
    begin
      Next;
      var Child := TFormObjNode.Create;
      Child.IsInherited := True;
      Child.Name := Token.Text;
      Child.Line := NameLine;
      Child.Col := NameCol;
      ANode.Children.Add(Child);
      if Token.Kind <> tkName then
        Error(Token.Line, Token.Col, 'LUMI1008', 'expected the name of an inherited component')
      else
        Next;
      ParseBlock(Child);
      Continue;
    end;
    var Name := Token.Text;
    Next;
    if IsSymbol(':') then
    begin
      Next;
      var Child := TFormObjNode.Create;
      Child.Name := Name;
      Child.Line := NameLine;
      Child.Col := NameCol;
      ANode.Children.Add(Child);
      if Token.Kind = tkName then
      begin
        Child.TypeName := Token.Text;
        Next;
      end
      else
        Error(Token.Line, Token.Col, 'LUMI1008', 'expected a component type after "' + Name + ':"');
      ParseBlock(Child);
    end
    else if IsSymbol('=') then
    begin
      Next;
      var Prop := ParseValue;
      Prop.Name := Name;
      Prop.Line := NameLine;
      Prop.Col := NameCol;
      ANode.Props.Add(Prop);
    end
    else
    begin
      Error(Token.Line, Token.Col, 'LUMI1008', Format('expected "=" or ":" after "%s"', [Name]));
      if Token.Kind <> tkEnd then
        Next;
    end;
  end;
  Next;
  ANode.EndLine := LastEndLine;
  ANode.EndCol := LastEndCol;
end;

function TFormTextParser.ParseHeader(const AText: string): TFormObjNode;
begin
  Result := nil;
  Source := AText;
  Position := 1;
  Line := 1;
  Col := 1;
  Next;
  if not IsName('format') then
  begin
    Error(Token.Line, Token.Col, 'LUMI1011', 'a form file starts with "format ' + FormFormatVersion + '"');
    Exit;
  end;
  Next;
  if (Token.Kind <> tkNumber) or (Token.Text <> FormFormatVersion) then
  begin
    Error(Token.Line, Token.Col, 'LUMI1011', Format('form file format "%s" is not supported (this build reads %s)',
      [Token.Text, FormFormatVersion]));
    Exit;
  end;
  Next;
  if not IsName('form') then
  begin
    Error(Token.Line, Token.Col, 'LUMI1008', 'expected "form Name: Type {"');
    Exit;
  end;
  Result := TFormObjNode.Create;
  Result.Line := Token.Line;
  Result.Col := Token.Col;
  Next;
  if Token.Kind = tkName then
  begin
    Result.Name := Token.Text;
    Next;
  end
  else
    Error(Token.Line, Token.Col, 'LUMI1008', 'expected the form''s name after "form"');
  if Expect(':') then
  begin
    if Token.Kind = tkName then
    begin
      Result.TypeName := Token.Text;
      Next;
    end
    else
      Error(Token.Line, Token.Col, 'LUMI1008', 'expected the form''s type');
  end;
  if IsName('extends') then
  begin
    Next;
    if Token.Kind = tkName then
    begin
      Result.BaseTypeName := Token.Text;
      Next;
    end
    else
      Error(Token.Line, Token.Col, 'LUMI1008', 'expected the base form''s type after "extends"');
  end;
end;

{ the file: format 1, then form Name: Type [extends Base] and its block }
function TFormTextParser.Parse(const AText: string): TFormObjNode;
begin
  Result := ParseHeader(AText);
  if Result = nil then
    Exit;
  ParseBlock(Result);
  if Token.Kind <> tkEnd then
    Error(Token.Line, Token.Col, 'LUMI1008', 'unexpected text after the form''s closing "}"');
end;

end.
