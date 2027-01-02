program ExtractReference;

uses
  System.SysUtils, System.Classes, System.IOUtils, System.Json,
  Insight.Outline, Insight.Docs, Insight.Lexer;

const
  Kinds: array[TOutlineKind] of string = ('file', 'uses', 'unit', 'section',
    'class', 'record', 'interface', 'enum', 'alias', 'callback', 'field',
    'method', 'property', 'value', 'routine', 'variable', 'constant', 'resource');
  Access: array[TVisibility] of string = ('', 'private', 'strict private',
    'protected', 'strict protected', 'public', 'published');

procedure Extract(const SourceFile, TargetFile: string);
var
  Lines: TArray<string>;
  Doc: TJsonObject;

  procedure Visit(Parent: TOutlineNode; const Owner: string);
  begin
    for var I := 0 to Parent.Count - 1 do
    begin
      var Node := Parent[I];
      if Node.InImplementation or (Node.Visibility in [vPrivate, vStrictPrivate]) then
        Continue;
      if Node.Kind = okTypeSection then
      begin
        Visit(Node, Owner);
        Continue;
      end;
      if (Node.Kind = okUses) or (Node.Name = '') then
        Continue;
      var Kind := Kinds[Node.Kind];
      if (Node.Kind = okProperty) and Node.Name.StartsWith('On') and
        (Length(Node.Name) > 2) and CharInSet(Node.Name[3], ['A'..'Z']) then
        Kind := 'event';
      var Item := JsonObjectOf(['name', Node.Name, 'owner', Owner, 'kind', Kind,
        'access', Access[Node.Visibility], 'line', Node.Line, 'detail', Node.Detail,
        'comment', DeclarationComment(Lines, Node.Line)]);
      if Node.IsClassMember then
        Item.B['static'] := True;
      Doc.A['symbols'].Add(Item);
      if Node.Count > 0 then
        Visit(Node, if Owner = '' then Node.Name else Owner + '.' + Node.Name);
    end;
  end;

begin
  var Text := TFile.ReadAllText(SourceFile, TEncoding.UTF8);
  // Truncate before parsing: implementation-only types have no visibility flag.
  for var Token in Tokenize(Text) do
    if Token.IsWord('implementation') then
    begin
      SetLength(Text, Token.Offset);
      Break;
    end;
  Lines := Text.Replace(#13#10, #10).Split([#10]);
  var Outline := ParseOutline(Text);
  try
    Doc := JsonObjectOf(['unit', Outline.UnitName, 'kind', Outline.UnitKind]);
    try
      if SameText(Outline.UnitKind, 'unit') then
        Visit(Outline.Root, '');
      TFile.WriteAllBytes(TargetFile, TEncoding.UTF8.GetBytes(Doc.ToJSON(True)));
    finally
      Doc.Free;
    end;
  finally
    Outline.Free;
  end;
end;

begin
  var Files := TFile.ReadAllLines(ParamStr(1), TEncoding.UTF8);
  for var I := 0 to High(Files) do
  begin
    try
      Extract(Files[I], TPath.Combine(ParamStr(2), IntToStr(I) + '.json'));
    except
      on E: Exception do
      begin
        WriteLn(StdErr, Files[I], ' ', E.Message);
        Halt(1);
      end;
    end;
  end;
end.
