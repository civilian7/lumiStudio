unit Vcl.FormFile.Check;

(* The build's form check (lumi build runs the program with --formcheck): every form the program registered
  checked against its classes' RTTI, the application and form style sheets with them, the diagnostics written as a
  JSON array and the schema of the form files beside them (formschema.json: editors complete form files with it).
  lumi links this unit into a program with forms (its forms registration unit uses it); the program does not name
  it. A design host that loads a package (lumidesign packagecheck) calls WriteFormCheck. *)

interface

{$REGION 'uses'}
uses
  SysUtils, Classes, TypInfo, Vcl.FormFile;
{$ENDREGION}

{ Check every registered definition against RTTI, the style sheets with them. }
function CheckRegisteredForms: TFormDiagnostics;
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

function CheckRegisteredForms: TFormDiagnostics;
begin
  Result := nil;
  for var Def in RegisteredFormDefs do
    Result := Result + CheckFormText(Def.FormClass, Def.Text, Def.FileName);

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
