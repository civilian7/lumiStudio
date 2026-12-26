unit Migrate.Source.StyleHook;

{ a style hook paints a control for a VCL style, and there are none here: the class, its methods and the lines that
  register it are out. What can not be taken apart safely stays as it is }

interface

implementation

{$REGION 'uses'}
uses
  System.SysUtils, Insight.Lexer, Migrate.Sources;
{$ENDREGION}

type
  TStyleHookCase = class(TSourceCase)
  private
    { the last token of a class's declaration, or of a method's body; -1: not sure }
    function EndOfClass(ASource: TSourceText; AToken: Integer): Integer;
    function EndOfMethod(ASource: TSourceText; AToken: Integer): Integer;
    procedure TakeClassOut(ASource: TSourceText; AToken: Integer);
  public
    procedure Convert(ASource: TSourceText); override;
  end;

function TStyleHookCase.EndOfClass(ASource: TSourceText; AToken: Integer): Integer;
begin
  Result := -1;
  var Tokens := ASource.Tokens;
  for var I := AToken + 3 to High(Tokens) - 1 do
  begin
    if (Tokens[I].Kind = tkDirective) or Tokens[I].IsWord('record') or (Tokens[I].IsWord('=') and Tokens[I + 1].IsWord('class')) then
      Exit;
    if Tokens[I].IsWord('end') then
      Exit(if Tokens[I + 1].IsWord(';') then I + 1 else -1);
  end;
end;

function TStyleHookCase.EndOfMethod(ASource: TSourceText; AToken: Integer): Integer;
begin
  Result := -1;
  var Tokens := ASource.Tokens;
  var Depth := 0;
  for var I := AToken + 1 to High(Tokens) - 1 do
  begin
    if Tokens[I].Kind = tkDirective then
      Exit;
    { a routine within it: its body is not the method's }
    if (Depth = 0) and Among(Tokens[I].Text, ['procedure', 'function', 'constructor', 'destructor', 'implementation', 'initialization']) then
      Exit;
    if Among(Tokens[I].Text, ['begin', 'case', 'try', 'asm', 'record']) and not Tokens[I - 1].IsWord('.') then
      Inc(Depth)
    else if Tokens[I].IsWord('end') and not Tokens[I - 1].IsWord('.') then
    begin
      Dec(Depth);
      if Depth = 0 then
        Exit(if Tokens[I + 1].IsWord(';') then I + 1 else -1);
    end;
  end;
end;

procedure TStyleHookCase.TakeClassOut(ASource: TSourceText; AToken: Integer);
begin
  var Tokens := ASource.Tokens;
  var Firsts: TArray<Integer> := [AToken];
  var Lasts: TArray<Integer> := [EndOfClass(ASource, AToken)];
  if Lasts[0] < 0 then
    Exit;
  for var I := ASource.ImplementationToken + 1 to High(Tokens) - 3 do
    if Among(Tokens[I].Text, ['procedure', 'function', 'constructor', 'destructor']) and Tokens[I + 1].IsWord(Tokens[AToken].Text) and Tokens[I + 2].IsWord('.') then
    begin
      Firsts := Firsts + [if Tokens[I - 1].IsWord('class') then I - 1 else I];
      Lasts := Lasts + [EndOfMethod(ASource, I)];
      if Lasts[High(Lasts)] < 0 then
        Exit;
    end;
  { "type" with nothing behind it is none }
  if Tokens[AToken - 1].IsWord('type') and (Lasts[0] < High(Tokens)) and Among(Tokens[Lasts[0] + 1].Text, ['implementation', 'var', 'const', 'type', 'procedure', 'function', 'resourcestring']) then
    Dec(Firsts[0]);
  for var I := 0 to High(Firsts) do
    ASource.TakeOut(Firsts[I], Lasts[I]);
  ASource.Check(AToken, Tokens[AToken].Text, 'a style hook, and there are no VCL styles here: the class is out');
end;

procedure TStyleHookCase.Convert(ASource: TSourceText);
begin
  var Tokens := ASource.Tokens;
  for var I := 1 to High(Tokens) - 5 do
    if (Tokens[I].Kind = tkIdentifier) and Tokens[I + 1].IsWord('=') and Tokens[I + 2].IsWord('class') and Tokens[I + 3].IsWord('(') and
      Tokens[I + 4].Lower.EndsWith('stylehook') and not ASource.IsDeclaredByProject(Tokens[I + 4].Text) then
      TakeClassOut(ASource, I);
  for var I := 0 to High(Tokens) - 3 do
    if ASource.IsStatement(I) and (Tokens[I].IsWord('TCustomStyleEngine') or Tokens[I].IsWord('TStyleManager')) and Tokens[I + 1].IsWord('.') then
    begin
      var Name := if Tokens[I + 2].IsWord('Engine') and (I + 4 <= High(Tokens)) then I + 4 else I + 2;
      if Tokens[Name].IsWord('RegisterStyleHook') or Tokens[Name].IsWord('UnRegisterStyleHook') then
        ASource.CommentOut(I, ASource.EndOfStatement(I));
    end;
end;

initialization
  RegisterSource(smEnd, 50, TStyleHookCase.Create);
end.
