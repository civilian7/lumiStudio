unit LumiFigma;

{ What was changed in Figma, put back into a form file: the Figma plugin in data\figma writes the changes
  (.lumifigma-changes.json) and ApplyFigmaChanges edits only the properties they name, so that events, data bindings
  and comments stay. lumi form apply and the IDE's Import from Figma both come here. }

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

{ the name of the form the changes are for; raises on a file that is not a change file }
function FigmaChangesForm(const AChanges: string): string;

{ AFormText with the changes applied. AReport: a line for each property written and each change not taken (a removed
  or new layer, a control moved into another container, a place the parent or Align decides). Nothing changed:
  AFormText as it was. Raises on a file that is not a change file, or for another form }
function ApplyFigmaChanges(const AFormText, AChanges: string; out AReport: TArray<string>): string;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.StrUtils,
  System.Json;
{$ENDREGION}

type
  { a form file as lines, each with the brace depth before and after it; braces in strings and comments do not
    count, and the lines inside a multi-line string are no property lines }
  TFormLines = record
    Lines: TStringList;
    Before, After: TArray<Integer>;
    Inside: TArray<Boolean>;
    procedure Scan;
    { the header line of the component AName (the form's own for its name) and its closing line; False: none }
    function Find(const AName: string; out AFirst, ALast: Integer): Boolean;
    { the line, directly in the block AFirst..ALast, that sets AProperty; -1: none }
    function PropertyLine(AFirst, ALast: Integer; const AProperty: string): Integer;
    function ValueOf(ALine: Integer): string;
    procedure Put(AFirst: Integer; var ALast: Integer; const AProperty, AValue: string);
    procedure Remove(var ALast: Integer; ALine: Integer);
    function ClassOf(ALine: Integer): string;
  end;

procedure TFormLines.Scan;
begin
  SetLength(Before, Lines.Count);
  SetLength(After, Lines.Count);
  SetLength(Inside, Lines.Count);
  var Depth := 0;
  var Block := False;
  var Comment := False;
  for var I := 0 to Lines.Count - 1 do
  begin
    var Line := Lines[I];
    Before[I] := Depth;
    Inside[I] := Block or Comment;
    var P := 1;
    var Quoted := False;
    while P <= Length(Line) do
    begin
      var Three := Copy(Line, P, 3);
      var Two := Copy(Line, P, 2);
      if Block then
      begin
        if Three = '"""' then
        begin
          Block := False;
          Inc(P, 2);
        end;
      end
      else if Comment then
      begin
        if Two = '*/' then
        begin
          Comment := False;
          Inc(P);
        end;
      end
      else if Quoted then
      begin
        if Line[P] = '\' then
          Inc(P)
        else if Line[P] = '"' then
          Quoted := False;
      end
      else if Three = '"""' then
      begin
        Block := True;
        Inc(P, 2);
      end
      else if Line[P] = '"' then
        Quoted := True
      else if Two = '//' then
        Break
      else if Two = '/*' then
      begin
        Comment := True;
        Inc(P);
      end
      else if Line[P] = '{' then
        Inc(Depth)
      else if Line[P] = '}' then
        Dec(Depth);
      Inc(P);
    end;
    After[I] := Depth;
  end;
end;

function TFormLines.Find(const AName: string; out AFirst, ALast: Integer): Boolean;
begin
  Result := False;
  AFirst := -1;
  ALast := -1;
  { a component of this form before an 'inherited' entry of the same name (a frame's control set on the form) }
  var Own := False;
  for var I := 0 to Lines.Count - 1 do
    if not Inside[I] and (Lines[I].Trim.StartsWith(AName + ':', True)) then
      Own := True;
  for var I := 0 to Lines.Count - 1 do
  begin
    var Line := Lines[I].Trim;
    { a component's header has no '=': a collection's item is a lone brace, an object value has one }
    if Inside[I] or not Line.EndsWith('{') or (Pos('=', Line) > 0) then
      Continue;
    if Line.StartsWith('form ') then
      Line := Copy(Line, 6, MaxInt)
    else if Line.StartsWith('inherited ') then
    begin
      if Own then
        Continue;
      Line := Copy(Line, 11, MaxInt);
    end;
    var Name := Copy(Line, 1, Length(Line) - 1).Trim;
    var Colon := Pos(':', Name);
    if Colon > 0 then
      Name := Copy(Name, 1, Colon - 1).Trim;
    if not SameText(Name, AName) then
      Continue;
    AFirst := I;
    for var K := I to Lines.Count - 1 do
      if After[K] <= Before[I] then
      begin
        ALast := K;
        Exit(True);
      end;
    Exit;
  end;
end;

function TFormLines.PropertyLine(AFirst, ALast: Integer; const AProperty: string): Integer;
begin
  Result := -1;
  for var I := AFirst + 1 to ALast - 1 do
  begin
    if Inside[I] or (Before[I] <> Before[AFirst] + 1) then
      Continue;
    var Equals := Pos('=', Lines[I]);
    if (Equals > 0) and SameText(Copy(Lines[I], 1, Equals - 1).Trim, AProperty) then
      Exit(I);
  end;
end;

function TFormLines.ValueOf(ALine: Integer): string;
begin
  Result := Copy(Lines[ALine], Pos('=', Lines[ALine]) + 1, MaxInt).Trim;
end;

procedure TFormLines.Put(AFirst: Integer; var ALast: Integer; const AProperty, AValue: string);
begin
  var At := PropertyLine(AFirst, ALast, AProperty);
  var Indent := Lines[AFirst];
  Indent := StringOfChar(' ', Length(Indent) - Length(Indent.TrimLeft) + 2);
  if At >= 0 then
  begin
    { a multi-line string: its other lines go with it }
    while (At + 1 < ALast) and Inside[At + 1] do
    begin
      Lines.Delete(At + 1);
      Dec(ALast);
      Scan;
    end;
    Lines[At] := Indent + AProperty + ' = ' + AValue;
  end
  else
  begin
    Lines.Insert(AFirst + 1, Indent + AProperty + ' = ' + AValue);
    Inc(ALast);
  end;
  Scan;
end;

procedure TFormLines.Remove(var ALast: Integer; ALine: Integer);
begin
  Lines.Delete(ALine);
  Dec(ALast);
  Scan;
end;

function TFormLines.ClassOf(ALine: Integer): string;
begin
  var Line := Lines[ALine].Trim;
  var Colon := Pos(':', Line);
  if Colon = 0 then
    Exit('');
  Result := Copy(Line, Colon + 1, MaxInt).Replace('{', '').Trim;
  var Space := Pos(' ', Result);
  if Space > 0 then
    Result := Copy(Result, 1, Space - 1);
end;

function Quoted(const AText: string): string;
begin
  Result := '"' + AText.Replace('\', '\\', [rfReplaceAll]).Replace('"', '\"', [rfReplaceAll]).Replace(#13, '', [rfReplaceAll])
    .Replace(#10, '\n', [rfReplaceAll]).Replace(#9, '\t', [rfReplaceAll]) + '"';
end;

{ a caption typed in Figma, with the access key the old one had: '&' is not shown there }
function Caption(const AOld, ANew: string): string;
begin
  Result := ANew.Replace('&', '&&', [rfReplaceAll]);
  var Bare := AOld.Replace('&&', '', [rfReplaceAll]);
  var Mark := Pos('&', Bare);
  if (Mark = 0) or (Mark >= Length(Bare)) then
    Exit;
  var Key := Bare[Mark + 1];
  var At := Pos(LowerCase(Key), LowerCase(Result));
  if At > 0 then
    Insert('&', Result, At)
  else
    Result := Result + ' (&' + Key + ')';
end;

function ParseChanges(const AChanges: string): TJsonObject;
begin
  var Parsed := TJsonBaseObject.Parse(AChanges.TrimLeft([#$FEFF]));
  if not (Parsed is TJsonObject) or (TJsonObject(Parsed).I['lumiFigmaChanges'] <> 1) then
  begin
    Parsed.Free;
    raise Exception.Create('not a file of changes the Figma plugin wrote');
  end;
  Result := TJsonObject(Parsed);
end;

function FigmaChangesForm(const AChanges: string): string;
begin
  var Doc := autofree ParseChanges(AChanges);
  Result := Doc.S['form'];
end;

{ one component's changes }
procedure Apply(var AForm: TFormLines; AChange: TJsonObject; ARoot: Boolean; const AName: string;
  AReport: TStringList);
var
  First, Last: Integer;

  procedure Write(const AProperty, AValue: string);
  begin
    AForm.Put(First, Last, AProperty, AValue);
    AReport.Add(AName + ': ' + AProperty + ' = ' + AValue);
  end;

  procedure Drop(const AProperty: string);
  begin
    var At := AForm.PropertyLine(First, Last, AProperty);
    if At < 0 then
      Exit;
    AForm.Remove(Last, At);
    AReport.Add(AName + ': ' + AProperty + ' removed');
  end;

  function Has(const AProperty: string): Boolean;
  begin
    Result := AForm.PropertyLine(First, Last, AProperty) >= 0;
  end;

  function Old(const AProperty: string): string;
  begin
    var At := AForm.PropertyLine(First, Last, AProperty);
    Result := if At >= 0 then AForm.ValueOf(At) else '';
  end;

  procedure Place;
  begin
    var Now := AChange.A['bounds'];
    var Was := AChange.A['was'];
    var Values: array[0..3] of Integer;
    var Moved: array[0..3] of Boolean;
    for var I := 0 to 3 do
    begin
      Values[I] := Now.I[I];
      Moved[I] := Now.I[I] <> Was.I[I];
    end;
    if ARoot then
    begin
      { a size alone, and only by as much as it changed: the file may say ClientSize }
      var Client := Old('ClientSize');
      if Client <> '' then
      begin
        var Parts := Client.Trim(['(', ')']).Split([',']);
        if Length(Parts) = 2 then
          Write('ClientSize', Format('(%d, %d)', [StrToIntDef(Parts[0].Trim, 0) + Now.I[2] - Was.I[2],
            StrToIntDef(Parts[1].Trim, 0) + Now.I[3] - Was.I[3]]));
        Exit;
      end;
      if Moved[2] then
        Write('Width', IntToStr(Values[2]));
      if Moved[3] then
        Write('Height', IntToStr(Values[3]));
      Exit;
    end;
    var Aligned := Old('Align');
    if Has('Bounds') then
      Write('Bounds', Format('(%d, %d, %d, %d)', [Values[0], Values[1], Values[2], Values[3]]))
    else if (Aligned <> '') and (Aligned <> 'alNone') then
    begin
      var Taken := False;
      if ((Aligned = 'alTop') or (Aligned = 'alBottom')) and Moved[3] then
      begin
        Write('Height', IntToStr(Values[3]));
        Taken := True;
      end;
      if ((Aligned = 'alLeft') or (Aligned = 'alRight')) and Moved[2] then
      begin
        Write('Width', IntToStr(Values[2]));
        Taken := True;
      end;
      if not Taken then
        AReport.Add(AName + ': not moved or sized, Align = ' + Aligned + ' decides its place');
      Exit;
    end
    else if Has('Left') or Has('Top') or Has('Width') or Has('Height') then
    begin
      const Names: array[0..3] of string = ('Left', 'Top', 'Width', 'Height');
      for var I := 0 to 3 do
        if Moved[I] then
          Write(Names[I], IntToStr(Values[I]));
    end
    else
      Write('Bounds', Format('(%d, %d, %d, %d)', [Values[0], Values[1], Values[2], Values[3]]));
    { a label placed by its control would go back when the form is loaded }
    if (Moved[0] or Moved[1]) and Has('LabelPosition') then
    begin
      Drop('LabelPosition');
      Drop('LabelSpacing');
    end;
  end;

  procedure Columns;
  begin
    var List := AChange.A['columns'];
    var At := AForm.PropertyLine(First, Last, 'Columns');
    if At < 0 then
    begin
      AReport.Add(AName + ': columns not changed, the form file has none (they are made from the data)');
      Exit;
    end;
    for var C := 0 to List.Count - 1 do
    begin
      var Column := List.O[C];
      { the item's lone brace, counted from the Columns line }
      var Index := -1;
      var Open := -1;
      for var I := At + 1 to Last - 1 do
        if not AForm.Inside[I] and (AForm.Lines[I].Trim = '{') and (AForm.Before[I] = AForm.Before[At]) then
        begin
          Inc(Index);
          if Index = Column.I['index'] then
          begin
            Open := I;
            Break;
          end;
        end;
      if Open < 0 then
      begin
        AReport.Add(AName + ': no column ' + IntToStr(Column.I['index']));
        Continue;
      end;
      var Close := Open;
      while (Close < Last) and (AForm.After[Close] > AForm.Before[Open]) do
        Inc(Close);
      var Before := AForm.Lines.Count;
      if Column.Contains('width') then
        AForm.Put(Open, Close, 'Width', IntToStr(Column.I['width']));
      if Column.Contains('title') then
        AForm.Put(Open, Close, 'Title', Quoted(Column.S['title']));
      Inc(Last, AForm.Lines.Count - Before);
      AReport.Add(AName + ': column ' + IntToStr(Column.I['index']));
    end;
  end;

begin
  if not AForm.Find(AName, First, Last) then
  begin
    AReport.Add(AName + ': not in the form file');
    Exit;
  end;
  if AChange.Contains('bounds') then
  begin
    { the containers that place their controls themselves }
    var Owner := First - 1;
    while (Owner >= 0) and not ((AForm.Before[Owner] = AForm.Before[First] - 1) and AForm.Lines[Owner].Trim.EndsWith('{')) do
      Dec(Owner);
    var Container := if Owner >= 0 then AForm.ClassOf(Owner) else '';
    if SameText(Container, 'TFieldPanel') or SameText(Container, 'TFieldBox') then
      AReport.Add(AName + ': not moved or sized, ' + Container + ' places its controls')
    else
      Place;
  end;
  if AChange.Contains('text') then
  begin
    var Text := AChange.S['text'];
    if Has('Caption') then
      Write('Caption', Quoted(Caption(Old('Caption').Trim(['"']), Text)))
    else if Has('Text') then
      Write('Text', Quoted(Text))
    else if AChange.S['kind'].Equals('label') or AChange.S['kind'].Equals('button') or
      AChange.S['kind'].Equals('check') or AChange.S['kind'].Equals('radio') or AChange.S['kind'].Equals('group') or
      ARoot then
      Write('Caption', Quoted(Caption('', Text)))
    else
      AReport.Add(AName + ': text not changed, what it shows comes from the data or the program');
  end;
  if AChange.Contains('placeholder') then
    Write('TextHint', Quoted(AChange.S['placeholder']));
  if AChange.Contains('visible') then
    if AChange.B['visible'] then
      Drop('Visible')
    else
      Write('Visible', 'false');
  if AChange.Contains('columns') then
    Columns;
end;

function ApplyFigmaChanges(const AFormText, AChanges: string; out AReport: TArray<string>): string;
begin
  var Doc := autofree ParseChanges(AChanges);
  var Report := autofree TStringList.Create;
  var Form: TFormLines;
  var Lines := autofree TStringList.Create;
  Form.Lines := Lines;
  var Break := if Pos(#13#10, AFormText) > 0 then #13#10 else #10;
  for var Line in AFormText.Replace(#13, '', [rfReplaceAll]).Split([#10]) do
    Lines.Add(Line);
  Form.Scan;
  var Name := Doc.S['form'];
  var First, Last: Integer;
  if not Form.Find(Name, First, Last) then
    raise Exception.CreateFmt('the changes are for the form %s, which this file is not', [Name]);

  var Changes := Doc.A['changes'];
  for var I := 0 to Changes.Count - 1 do
  begin
    var Change := Changes.O[I];
    var Target := Change.S['name'];
    if Change.Contains('parent') then
      Report.Add(Target + ': moved into another container, not applied');
    { a frame's own control (Frame1.Edit1): its place and texts are in the frame's form file }
    if Pos('.', Target) > 0 then
      Report.Add(Target + ': a control of a frame, change it in the frame''s own form')
    else
      Apply(Form, Change, SameText(Target, Name), Target, Report);
  end;
  for var I := 0 to Doc.A['removed'].Count - 1 do
    Report.Add(Doc.A['removed'].S[I] + ': deleted in Figma, left in the form (delete it in the designer)');
  for var I := 0 to Doc.A['added'].Count - 1 do
    Report.Add(Doc.A['added'].S[I] + ': a new layer, not added to the form');

  AReport := Report.ToStringArray;
  var Text := '';
  for var I := 0 to Lines.Count - 1 do
    Text := Text + (if I > 0 then Break else '') + Lines[I];
  Result := Text;
end;

end.
