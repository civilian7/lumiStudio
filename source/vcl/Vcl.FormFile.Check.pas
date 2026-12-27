unit Vcl.FormFile.Check;

(* The build's form check (lumi build runs the program with --formcheck): every form the program registered
  checked against its classes' RTTI, the application and form style sheets with them, the diagnostics written as a
  JSON array and the schema of the form files beside them (formschema.json: editors complete form files with it).
  lumi links this unit into a program with forms (its forms registration unit uses it); the program does not name
  it. A design host that loads a package (lumidesign packagecheck) calls WriteFormCheck. *)

interface

{$REGION 'uses'}
uses
  SysUtils, Classes, TypInfo, System.FormText, Vcl.FormFile;
{$ENDREGION}

{ Check every registered definition against RTTI, the style sheets with them. }
function CheckRegisteredForms: TFormDiagnostics;
{ What a letter after & promises and does not do, in the form file AText of AClass (an ancestor's registered form read
  with it): two captions with the same one (Alt goes to one of them), a label that leads nowhere. Warnings: the form
  works. CheckRegisteredForms asks it for every form. }
function CheckFormLetters(AClass: TClass; const AText, AFileName: string): TFormDiagnostics;
{ What --formcheck does: every registered form checked, the diagnostics written to AReportFile as a JSON array and
  the schema beside it (formschema.json); True when there are none. }
function WriteFormCheck(const AReportFile: string): Boolean;
{ --formcheck <out.json> on the command line: the check run, ExitCode set (0 = clean) and True - the program should
  then stop. Application.CreateForm and Run ask it themselves (Vcl.FormFile.RunFormCheck); a program that makes no
  form is checked as it ends. }
function HandleFormCheck: Boolean;
{ The schema of the form files as JSON: every registered form (class, file, base, fields) and every class a form
  file can name or reach, with its published properties (kind, enumeration and set members, the class of an
  object). }
function FormSchemaJson: string;

implementation

{$REGION 'uses'}
uses
  Vcl.Base.Graphics, Vcl.Styles;
{$ENDREGION}

{ A type selector names a control class: a registered class or form class,
  or one of their ancestors (Button, Form, Control). }
function StyleTypeKnown(const AName: string): Boolean;
begin
  if (GetClass('T' + AName) <> nil) or SameText(AName, 'Control') or SameText(AName, 'WinControl') or
    SameText(AName, 'Form') then
    Exit(True);
  for var Def in RegisteredFormDefs do
  begin
    var Current := Def.FormClass;
    while Assigned(Current) do
    begin
      if SameText(string(Current.ClassName), 'T' + AName) then
        Exit(True);
      Current := Current.ClassParent;
    end;
  end;
  Result := False;
end;

{ The component names a form file declares (the #name selectors of its sheet). }
function StyleFormNames(AFormClass: TClass): TStringArray;
begin
  Result := nil;
  for var Def in RegisteredFormDefs do
    if AFormClass.InheritsFrom(Def.FormClass) then
      Result := Result + FormFileComponentNames(Def.Text);
end;

{ ---- the letters of Alt ---- }

type
  { a caption with a letter to press with Alt }
  TAccelCaption = record
    Name, TypeName: string;
    Letter: Char;
    { the page sheets it is in, the outermost first, each with a / after it: two pages are never seen together }
    Pages: string;
    HasTarget, LettersOff, Hidden: Boolean;
    { where the caption is; Line 0: in the form file of an ancestor }
    Line, Col: Integer;
  end;
  TAccelCaptions = array of TAccelCaption;

{ the letter after the first single &, upper case; #0 none }
function AccelLetter(const ACaption: string): Char;
begin
  var I := 1;
  while I < Length(ACaption) do
  begin
    if ACaption[I] = '&' then
    begin
      if ACaption[I + 1] <> '&' then
        Exit(UpCase(ACaption[I + 1]));
      Inc(I);
    end;
    Inc(I);
  end;
  Result := #0;
end;

{ the captions along a menu bar: Alt opens those menus from any field }
procedure ReadMenuAccels(ABar: TFormObjNode; AHidden, AOwnFile: Boolean; var AList: TAccelCaptions);
begin
  for var I := 0 to ABar.Props.Count - 1 do
  begin
    var Items := TFormPropNode(ABar.Props[I]);
    if not SameText(Items.Name, 'Items') or (Items.Kind <> vkCollection) then
      Continue;
    for var J := 0 to Items.Items.Count - 1 do
    begin
      var Item := TFormPropNode(Items.Items[J]);
      if Item.Kind <> vkObject then
        Continue;
      for var K := 0 to Item.Props.Count - 1 do
      begin
        var Prop := TFormPropNode(Item.Props[K]);
        if not SameText(Prop.Name, 'Caption') or (Prop.Kind <> vkString) then
          Continue;
        var Menu := Default(TAccelCaption);
        Menu.Name := Format('%s.Items[%d]', [ABar.Name, J]);
        Menu.Letter := AccelLetter(Prop.Value);
        Menu.Hidden := AHidden;
        Menu.Line := if AOwnFile then Prop.Line else 0;
        Menu.Col := Prop.Col;
        SetLength(AList, Length(AList) + 1);
        AList[High(AList)] := Menu;
      end;
    end;
  end;
end;

procedure ReadAccels(ANode: TFormObjNode; const APages: string; AHidden, AOwnFile: Boolean; var AList: TAccelCaptions);
begin
  for var I := 0 to ANode.Children.Count - 1 do
  begin
    var Child := TFormObjNode(ANode.Children[I]);
    var Slot := -1;
    for var J := 0 to High(AList) do
      if SameText(AList[J].Name, Child.Name) then
        Slot := J;
    if Slot < 0 then
    begin
      Slot := Length(AList);
      SetLength(AList, Slot + 1);
      AList[Slot] := Default(TAccelCaption);
      AList[Slot].Name := Child.Name;
      AList[Slot].TypeName := Child.TypeName;
      AList[Slot].Pages := APages;
      AList[Slot].Hidden := AHidden;
    end;
    for var J := 0 to Child.Props.Count - 1 do
    begin
      var Prop := TFormPropNode(Child.Props[J]);
      if SameText(Prop.Name, 'Caption') and (Prop.Kind = vkString) then
      begin
        AList[Slot].Letter := AccelLetter(Prop.Value);
        AList[Slot].Line := if AOwnFile then Prop.Line else 0;
        AList[Slot].Col := Prop.Col;
      end
      else if SameText(Prop.Name, 'FocusControl') then
        AList[Slot].HasTarget := True
      else if SameText(Prop.Name, 'ShowAccelChar') then
        AList[Slot].LettersOff := SameText(Prop.Value, 'False')
      else if SameText(Prop.Name, 'Visible') then
        AList[Slot].Hidden := AHidden or SameText(Prop.Value, 'False');
    end;
    if SameText(AList[Slot].TypeName, 'TMenuBar') then
      ReadMenuAccels(Child, AList[Slot].Hidden, AOwnFile, AList);
    var Pages := AList[Slot].Pages;
    if SameText(AList[Slot].TypeName, 'TPageTabSheet') then
      Pages := Pages + Child.Name + '/';
    ReadAccels(Child, Pages, AList[Slot].Hidden, AOwnFile, AList);
  end;
end;

procedure ReadTextAccels(const AText: string; AOwnFile: Boolean; var AList: TAccelCaptions);
begin
  var Parser := TFormTextParser.Create;
  try
    var Root := Parser.Parse(AText);
    try
      if Assigned(Root) then
        ReadAccels(Root, '', False, AOwnFile, AList);
    finally
      Root.Free;
    end;
  finally
    Parser.Free;
  end;
end;

{ the captions of AClass's registered form, an ancestor's first }
procedure ReadFormAccels(AClass: TClass; var AList: TAccelCaptions);
begin
  if AClass = nil then
    Exit;
  ReadFormAccels(AClass.ClassParent, AList);
  for var Def in RegisteredFormDefs do
    if Def.FormClass = AClass then
      ReadTextAccels(Def.Text, False, AList);
end;

function CheckFormLetters(AClass: TClass; const AText, AFileName: string): TFormDiagnostics;

  procedure Warn(const ACaption: TAccelCaption; const ACode, AMessage: string);
  begin
    var Diagnostic := Default(TFormDiagnostic);
    Diagnostic.FileName := AFileName;
    Diagnostic.Line := ACaption.Line;
    Diagnostic.Col := ACaption.Col;
    Diagnostic.Code := ACode;
    Diagnostic.Message := AMessage;
    Diagnostic.Warning := True;
    Result := Result + [Diagnostic];
  end;

  function IsLabel(const ACaption: TAccelCaption): Boolean;
  begin
    var LabelClass := if ACaption.TypeName = '' then nil else GetClass(ACaption.TypeName);
    Result := Assigned(LabelClass) and Assigned(GetPropInfo(LabelClass, 'FocusControl')) and
      Assigned(GetPropInfo(LabelClass, 'ShowAccelChar'));
  end;

  { a page tab's own letter is seen from every page around it }
  function SeenTogether(const AOne, AOther: TAccelCaption): Boolean;
  begin
    Result := AOne.Pages.StartsWith(AOther.Pages) or AOther.Pages.StartsWith(AOne.Pages);
  end;

  function Counts(const ACaption: TAccelCaption): Boolean;
  begin
    Result := (ACaption.Letter <> #0) and not ACaption.LettersOff and not ACaption.Hidden and
      (not IsLabel(ACaption) or ACaption.HasTarget);
  end;

begin
  Result := nil;
  var Captions: TAccelCaptions := nil;
  ReadFormAccels(AClass.ClassParent, Captions);
  ReadTextAccels(AText, True, Captions);
  for var I := 0 to High(Captions) do
  begin
    if (Captions[I].Letter = #0) or Captions[I].LettersOff or Captions[I].Hidden then
      Continue;
    if (Captions[I].Line > 0) and not Captions[I].HasTarget and IsLabel(Captions[I]) then
      Warn(Captions[I], 'LUMI1024', Format('%s: Alt+%s does nothing without a FocusControl; for the character write && ' +
        'or set ShowAccelChar = False', [Captions[I].Name, Captions[I].Letter]));
    if not Counts(Captions[I]) then
      Continue;
    for var J := 0 to I - 1 do
      if Counts(Captions[J]) and (Captions[J].Letter = Captions[I].Letter) and SeenTogether(Captions[I], Captions[J]) and
        ((Captions[I].Line > 0) or (Captions[J].Line > 0)) then
      begin
        Warn(if Captions[I].Line > 0 then Captions[I] else Captions[J], 'LUMI1023',
          Format('Alt+%s belongs to both %s and %s', [Captions[I].Letter, Captions[J].Name, Captions[I].Name]));
        Break;
      end;
  end;
end;

function CheckRegisteredForms: TFormDiagnostics;
begin
  Result := nil;
  for var Def in RegisteredFormDefs do
  begin
    var Found := CheckFormText(Def.FormClass, Def.Text, Def.FileName);
    Result := Result + Found;
    { a form that does not read is told of that alone }
    var Reads := True;
    for var Diagnostic in Found do
      Reads := Reads and Diagnostic.Warning;
    if Reads then
      Result := Result + CheckFormLetters(Def.FormClass, Def.Text, Def.FileName);
  end;

  for var Style in CheckStyles(StyleTypeKnown, StyleFormNames) do
  begin
    var Diagnostic: TFormDiagnostic := Default(TFormDiagnostic);
    Diagnostic.FileName := Style.FileName;
    Diagnostic.Line := Style.Line;
    Diagnostic.Col := Style.Col;
    Diagnostic.Code := Style.Code;
    Diagnostic.Message := Style.Message;
    Result := Result + [Diagnostic];
  end;
end;

function WriteFormCheck(const AReportFile: string): Boolean;
begin
  var Diags := CheckRegisteredForms;
  var Output := TStringList.Create;
  try
    Output.Add('[');
    for var Index := 0 to High(Diags) do
      Output.Add('  ' + Diags[Index].ToJson + (if Index < High(Diags) then ',' else ''));
    Output.Add(']');
    Output.WriteBOM := False;
    Output.SaveToFile(AReportFile, TEncoding.UTF8);
    { the schema beside the report: what an editor completes form files with }
    Output.Text := FormSchemaJson;
    Output.SaveToFile(ExtractFilePath(ExpandFileName(AReportFile)) + 'formschema.json', TEncoding.UTF8);
  finally
    Output.Free;
  end;
  Result := True;
  for var Diagnostic in Diags do
    Result := Result and Diagnostic.Warning;
end;

var
  { HandleFormCheck ran the check (the finalization does not run it again) }
  GAnswered: Boolean;

function HandleFormCheck: Boolean;
begin
  Result := False;
  for var Index := 1 to ParamCount do
    if ParamStr(Index) = '--formcheck' then
    begin
      Result := True;
      GAnswered := True;
      ExitCode := if WriteFormCheck(ParamStr(ParamCount)) then 0 else 1;
      Exit;
    end;
end;

{ the classes a form file can name or reach, by name }
procedure AddSchemaClass(AClass: TClass; AClasses: TStringList);
begin
  if (AClass = nil) or not AClass.InheritsFrom(TPersistent) or (AClasses.IndexOf(AClass.ClassName) >= 0) then
    Exit;
  AClasses.AddObject(AClass.ClassName, TObject(AClass));
  { the component fields of a form class }
  var Current := AClass;
  while Assigned(Current) and (Current <> TComponent) do
  begin
    var Table := PVmtFieldTable(PVmt(Current)^.vFieldTable);
    if Assigned(Table) and Assigned(Table^.ClassTab) then
      for var Index := 0 to Table^.ClassTab^.Count - 1 do
        AddSchemaClass(TClass(Pointer(Table^.ClassTab^.ClassRef[Index])^), AClasses);
    Current := Current.ClassParent;
  end;
  { the classes of its object properties }
  var Count := GetPropList(AClass.ClassInfo, tkAny, nil, False);
  if Count = 0 then
    Exit;
  var List: PPropList;
  GetMem(List, Count * SizeOf(PPropInfo));
  try
    GetPropList(AClass.ClassInfo, tkAny, List, False);
    for var Index := 0 to Count - 1 do
      if List^[Index]^.PropType^.Kind = tkClass then
        AddSchemaClass(GetTypeData(List^[Index]^.PropType)^.ClassType, AClasses);
  finally
    FreeMem(List);
  end;
end;

function MemberNames(ATypeInfo: PTypeInfo): string;
begin
  Result := '';
  var Data := GetTypeData(ATypeInfo);
  for var Ordinal := Data^.MinValue to Data^.MaxValue do
    Result := Result + (if Result = '' then '' else ',') + '"' + FormFileJsonEscape(GetEnumName(ATypeInfo, Ordinal)) + '"';
end;

function PropSchemaJson(AInfo: PPropInfo): string;
begin
  var TypeInfo := AInfo^.PropType;
  var Kind := '';
  var Extra := '';
  case TypeInfo^.Kind of
    tkInteger, tkInt64, tkQWord, tkChar, tkWChar: Kind := 'integer';
    tkFloat: Kind := 'number';
    tkBool: Kind := 'boolean';
    tkSString, tkLString, tkAString, tkUString, tkWString: Kind := 'text';
    tkEnumeration:
      begin
        Kind := 'enum';
        Extra := ',"values":[' + MemberNames(TypeInfo) + ']';
      end;
    tkSet:
      begin
        Kind := 'set';
        Extra := ',"values":[' + MemberNames(GetTypeData(TypeInfo)^.CompType) + ']';
      end;
    tkMethod: Kind := 'event';
    tkClass:
      begin
        var PropClass := GetTypeData(TypeInfo)^.ClassType;
        if PropClass.InheritsFrom(TComponent) then
          Kind := 'reference'
        else if PropClass.InheritsFrom(TCollection) then
          Kind := 'collection'
        else if PropClass.InheritsFrom(TStrings) then
          Kind := 'lines'
        else if PropClass.InheritsFrom(TPicture) then
          Kind := 'picture'
        else
          Kind := 'object';
        Extra := ',"class":"' + FormFileJsonEscape(PropClass.ClassName) + '"';
      end;
  else
    Kind := 'other';
  end;
  Result := '{"name":"' + FormFileJsonEscape(string(AInfo^.Name)) + '","kind":"' + Kind + '"' + Extra + '}';
end;

function FormSchemaJson: string;
begin
  var Classes := TStringList.Create;
  var Output := TStringList.Create;
  try
    Classes.Sorted := True;
    Classes.CaseSensitive := False;
    for var FormClass in RegisteredFormClasses do
      AddSchemaClass(FormClass, Classes);
    var Defs := RegisteredFormDefs;
    Output.Add('{"format":1,"forms":[');
    for var Index := 0 to High(Defs) do
      begin
        var Def := Defs[Index];
        AddSchemaClass(Def.FormClass, Classes);
        var BaseName := if Assigned(Def.FormClass.ClassParent) then Def.FormClass.ClassParent.ClassName else '';
        { its component fields (name: class), the base forms' too: what an inherited block is }
        var Fields := TStringList.Create;
        var FieldsJson := '';
        try
          AddPublishedComponentFields(Def.FormClass, Fields);
          for var FieldIndex := 0 to Fields.Count - 1 do
            FieldsJson := FieldsJson + (if FieldsJson = '' then '' else ',') + '"' + FormFileJsonEscape(Fields.Names[FieldIndex]) +
              '":"' + FormFileJsonEscape(Fields.ValueFromIndex[FieldIndex]) + '"';
        finally
          Fields.Free;
        end;
        Output.Add(Format('  {"class":"%s","file":"%s","base":"%s","fields":{%s}}%s', [FormFileJsonEscape(Def.FormClass.ClassName),
          FormFileJsonEscape(Def.FileName), FormFileJsonEscape(BaseName), FieldsJson, if Index < High(Defs) then ',' else '']));
      end;
    Output.Add('],"classes":{');
    for var Index := 0 to Classes.Count - 1 do
    begin
      var SchemaClass := TClass(Classes.Objects[Index]);
      var Props := '';
      var Count := GetPropList(SchemaClass.ClassInfo, tkAny, nil, False);
      if Count > 0 then
      begin
        var List: PPropList;
        GetMem(List, Count * SizeOf(PPropInfo));
        try
          GetPropList(SchemaClass.ClassInfo, tkAny, List, False);
          for var PropIndex := 0 to Count - 1 do
            Props := Props + (if Props = '' then '' else ',') + PropSchemaJson(List^[PropIndex]);
        finally
          FreeMem(List);
        end;
      end;
      var ParentName := if Assigned(SchemaClass.ClassParent) then SchemaClass.ClassParent.ClassName else '';
      Output.Add(Format('  "%s":{"parent":"%s","component":%s,"props":[%s]}%s', [FormFileJsonEscape(SchemaClass.ClassName),
        FormFileJsonEscape(ParentName), if SchemaClass.InheritsFrom(TComponent) then 'true' else 'false', Props,
        if Index < Classes.Count - 1 then ',' else '']));
    end;
    Output.Add('}}');
    Output.LineBreak := #10;
    Result := Output.Text;
  finally
    Output.Free;
    Classes.Free;
  end;
end;

initialization
  RunFormCheck := HandleFormCheck;

finalization
  { a program that made no form (a console program with form units): checked as it ends }
  if not GAnswered then
    HandleFormCheck;

end.
