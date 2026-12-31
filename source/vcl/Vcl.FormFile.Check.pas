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
{ A check group on a field that is sorted and stores the places of its items (TDBCheckGroup without StoreValues): what is
  stored means another item as soon as one is added. A warning, read and asked for as those of CheckFormLetters. }
function CheckFormStoredPlaces(AClass: TClass; const AText, AFileName: string): TFormDiagnostics;
{ What --formcheck does: every registered form checked, the diagnostics written to AReportFile as a JSON array and
  the schema beside it (formschema.json); True when there are none. }
function WriteFormCheck(const AReportFile: string): Boolean;
{ --formcheck <out.json> on the command line: the check runs once every unit is initialized, before the first line of
  the program itself, and the process ends there (exit code 0 = clean) - no form is made, nothing is finalized. False: not asked for. A
  program may call it earlier (after styles it registers). }
function HandleFormCheck: Boolean;
var
  { The program registers style sheets or form texts in its own lines (lumi build sees it there and sets this): those
    lines run first, up to the first form, data module or message (Vcl.FormFile.AnswerFormCheck) }
  FormCheckAfterRegistration: Boolean = False;
{ The schema of the form files as JSON: every registered form (class, file, base, fields) and every class a form
  file can name or reach, with its published properties (kind, enumeration and set members, the class of an
  object). }
function FormSchemaJson: string;

var
  { classes the schema has besides the registered forms' own: the design host adds the form classes themselves }
  SchemaExtraClasses: TArray<TClass>;
{ the class of that name in the schema; nil when it has none }
function FormSchemaClass(const AName: string): TClass;

{ does a type selector of a style sheet name a control class }
function StyleTypeKnown(const AName: string): Boolean;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows, Vcl.Base.Graphics, Vcl.Base.Controls, Vcl.Styles;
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
  TPlacePart = (pcLeft, pcTop, pcWidth, pcHeight);

  { something of the form file that Alt and a letter may reach: a control, an entry of a menu; also what tells whether two
    of them are seen together (the containers, their places) and the actions the captions come from }
  TAccelCaption = record
    Name, TypeName: string;
    { the letter of its Caption, or of the action that gives it one }
    Letter: Char;
    HasCaption: Boolean;
    Action: string;
    { the list of a menu it is in ('Bar.Items[0].Items'); '' what is on the form, the entries along a menu bar too }
    List: string;
    InMenu: Boolean;
    { what it is in: the index in the list, -1 the form }
    Parent: Integer;
    { which of Left, Top, Width and Height the file gives }
    Places: set of TPlacePart;
    Left, Top, Width, Height: Integer;
    Align: string;
    HasChildren, HasTarget, LettersOff, Hidden: Boolean;
    { where the caption (or the Action that gives it) is; Line 0: in the form file of an ancestor }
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

{ what a component and a menu's entry have in common; False: another property }
function ReadAccelProp(AProp: TFormPropNode; AOwnFile: Boolean; var ACaption: TAccelCaption): Boolean;
begin
  Result := True;
  if SameText(AProp.Name, 'Caption') and (AProp.Kind = vkString) then
  begin
    ACaption.HasCaption := AProp.Value <> '';
    ACaption.Letter := AccelLetter(AProp.Value);
  end
  else if SameText(AProp.Name, 'Action') and (AProp.Kind = vkIdent) then
  begin
    ACaption.Action := AProp.Value;
    if ACaption.HasCaption then
      Exit;
  end
  else
    Exit(False);
  ACaption.Line := if AOwnFile then AProp.Line else 0;
  ACaption.Col := AProp.Col;
end;

{ the entries of a menu, those under them in lists of their own }
procedure ReadMenuAccels(AItems: TFormPropNode; const APath, AList: string; AParent: Integer; AHidden, AOwnFile: Boolean;
  var ACaptions: TAccelCaptions);
begin
  for var I := 0 to AItems.Items.Count - 1 do
  begin
    var Item := TFormPropNode(AItems.Items[I]);
    if Item.Kind <> vkObject then
      Continue;
    var Entry := Default(TAccelCaption);
    Entry.Name := Format('%s[%d]', [APath, I]);
    Entry.List := AList;
    Entry.InMenu := True;
    Entry.Parent := AParent;
    Entry.Hidden := AHidden;
    var Below: TFormPropNode := nil;
    for var J := 0 to Item.Props.Count - 1 do
    begin
      var Prop := TFormPropNode(Item.Props[J]);
      if ReadAccelProp(Prop, AOwnFile, Entry) then
        Continue;
      if SameText(Prop.Name, 'Visible') then
        Entry.Hidden := AHidden or SameText(Prop.Value, 'False')
      else if SameText(Prop.Name, 'Items') and (Prop.Kind = vkCollection) then
        Below := Prop;
    end;
    ACaptions := ACaptions + [Entry];
    if Assigned(Below) then
      ReadMenuAccels(Below, Entry.Name + '.Items', Entry.Name + '.Items', AParent, Entry.Hidden, AOwnFile, ACaptions);
  end;
end;

procedure ReadPlace(AProp: TFormPropNode; var ACaption: TAccelCaption);

  function Number(AIndex: Integer): Integer;
  begin
    Result := StrToIntDef(TFormPropNode(AProp.Items[AIndex]).Value, 0);
  end;

begin
  if SameText(AProp.Name, 'Bounds') and (AProp.Kind = vkTuple) and (AProp.Items.Count = 4) then
  begin
    ACaption.Places := [pcLeft, pcTop, pcWidth, pcHeight];
    ACaption.Left := Number(0);
    ACaption.Top := Number(1);
    ACaption.Width := Number(2);
    ACaption.Height := Number(3);
  end
  else if SameText(AProp.Name, 'Align') then
    ACaption.Align := AProp.Value
  else if SameText(AProp.Name, 'Left') then
  begin
    Include(ACaption.Places, pcLeft);
    ACaption.Left := StrToIntDef(AProp.Value, 0);
  end
  else if SameText(AProp.Name, 'Top') then
  begin
    Include(ACaption.Places, pcTop);
    ACaption.Top := StrToIntDef(AProp.Value, 0);
  end
  else if SameText(AProp.Name, 'Width') then
  begin
    Include(ACaption.Places, pcWidth);
    ACaption.Width := StrToIntDef(AProp.Value, 0);
  end
  else if SameText(AProp.Name, 'Height') then
  begin
    Include(ACaption.Places, pcHeight);
    ACaption.Height := StrToIntDef(AProp.Value, 0);
  end;
end;

procedure ReadAccels(ANode: TFormObjNode; AParent: Integer; AHidden, AOwnFile: Boolean; var AList: TAccelCaptions);
begin
  for var I := 0 to ANode.Children.Count - 1 do
  begin
    var Child := TFormObjNode(ANode.Children[I]);
    var Slot := -1;
    for var J := 0 to High(AList) do
      if not AList[J].InMenu and SameText(AList[J].Name, Child.Name) then
        Slot := J;
    if Slot < 0 then
    begin
      Slot := Length(AList);
      SetLength(AList, Slot + 1);
      AList[Slot] := Default(TAccelCaption);
      AList[Slot].Name := Child.Name;
      AList[Slot].TypeName := Child.TypeName;
      AList[Slot].Parent := AParent;
      AList[Slot].Hidden := AHidden;
      if AParent >= 0 then
        AList[AParent].HasChildren := True;
    end;
    var Menu: TFormPropNode := nil;
    for var J := 0 to Child.Props.Count - 1 do
    begin
      var Prop := TFormPropNode(Child.Props[J]);
      if ReadAccelProp(Prop, AOwnFile, AList[Slot]) then
        Continue;
      if SameText(Prop.Name, 'FocusControl') then
        AList[Slot].HasTarget := True
      else if SameText(Prop.Name, 'ShowAccelChar') then
        AList[Slot].LettersOff := SameText(Prop.Value, 'False')
      else if SameText(Prop.Name, 'Visible') then
        AList[Slot].Hidden := AHidden or SameText(Prop.Value, 'False')
      else if SameText(Prop.Name, 'Items') and (Prop.Kind = vkCollection) then
        Menu := Prop
      else
        ReadPlace(Prop, AList[Slot]);
    end;
    var IsBar := SameText(AList[Slot].TypeName, 'TMenuBar');
    if Assigned(Menu) and (IsBar or SameText(AList[Slot].TypeName, 'TPopupMenu')) then
    begin
      { the entries given here take the place of the ancestor's }
      for var J := 0 to High(AList) do
        if AList[J].InMenu and (AList[J].Parent = Slot) then
        begin
          AList[J].Letter := #0;
          AList[J].Action := '';
        end;
      var Path := AList[Slot].Name + '.Items';
      { Alt opens what is along a menu bar from any field, as it presses a button }
      ReadMenuAccels(Menu, Path, if IsBar then '' else Path, Slot, AList[Slot].Hidden, AOwnFile, AList);
    end;
    ReadAccels(Child, Slot, AList[Slot].Hidden, AOwnFile, AList);
  end;
end;

procedure ReadTextAccels(const AText: string; AOwnFile: Boolean; var AList: TAccelCaptions);
begin
  var Parser := TFormTextParser.Create;
  try
    var Root := Parser.Parse(AText);
    try
      if Assigned(Root) then
        ReadAccels(Root, -1, False, AOwnFile, AList);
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

{ what has an action and no caption of its own shows the action's }
procedure ReadActionAccels(var AList: TAccelCaptions);
begin
  for var I := 0 to High(AList) do
    if (AList[I].Action <> '') and not AList[I].HasCaption then
      for var J := 0 to High(AList) do
        if not AList[J].InMenu and SameText(AList[J].Name, AList[I].Action) then
        begin
          AList[I].Letter := AList[J].Letter;
          AList[I].Hidden := AList[I].Hidden or AList[J].Hidden;
          if AList[I].Line = 0 then
          begin
            AList[I].Line := AList[J].Line;
            AList[I].Col := AList[J].Col;
          end;
        end;
end;

function CheckFormLetters(AClass: TClass; const AText, AFileName: string): TFormDiagnostics;
var
  Captions: TAccelCaptions;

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

  { on the form or in a menu: an action is where it is put, not by itself }
  function IsShown(const ACaption: TAccelCaption): Boolean;
  begin
    if ACaption.InMenu then
      Exit(True);
    var ControlClass := if ACaption.TypeName = '' then nil else GetClass(ACaption.TypeName);
    Result := Assigned(ControlClass) and ControlClass.InheritsFrom(TControl);
  end;

  function IsPage(AIndex: Integer): Boolean;
  begin
    Result := SameText(Captions[AIndex].TypeName, 'TPageTabSheet');
  end;

  { two controls of one container in the same place }
  function Overlap(AOne, AOther: Integer): Boolean;
  begin
    var One := Captions[AOne];
    var Other := Captions[AOther];
    if (One.Align <> '') and not SameText(One.Align, 'alNone') then
      Exit(SameText(One.Align, 'alClient') and SameText(Other.Align, 'alClient'));
    if (Other.Align <> '') and not SameText(Other.Align, 'alNone') then
      Exit(False);
    Result := (One.Places = [pcLeft, pcTop, pcWidth, pcHeight]) and (Other.Places = One.Places) and
      (One.Left < Other.Left + Other.Width) and (Other.Left < One.Left + One.Width) and
      (One.Top < Other.Top + Other.Height) and (Other.Top < One.Top + One.Height);
  end;

  { another caption or container has its place: the program shows them in turns }
  function InTurns(AIndex: Integer): Boolean;
  begin
    Result := False;
    for var I := 0 to High(Captions) do
      if (I <> AIndex) and not Captions[I].InMenu and (Captions[I].Parent = Captions[AIndex].Parent) and
        (Captions[I].HasCaption or (Captions[I].Action <> '') or Captions[I].HasChildren) and Overlap(I, AIndex) then
        Exit(True);
  end;

  { AIndex and what it is in, the outermost first; the letter of a page is on its tab, outside the page }
  function PathTo(AIndex: Integer): TArray<Integer>;
  begin
    Result := nil;
    var Current := if Captions[AIndex].InMenu or IsPage(AIndex) then Captions[AIndex].Parent else AIndex;
    while Current >= 0 do
    begin
      Result := [Current] + Result;
      Current := Captions[Current].Parent;
    end;
  end;

  { surely: not on two pages, and not both in places that controls take turns in. Which of those are shown at one time
    only the program knows. }
  function SeenTogether(AOne, AOther: Integer): Boolean;
  begin
    if Captions[AOne].List <> Captions[AOther].List then
      Exit(False);
    if Captions[AOne].List <> '' then
      Exit(True);
    var One := PathTo(AOne);
    var Other := PathTo(AOther);
    var Level := 0;
    while (Level < Length(One)) and (Level < Length(Other)) and (One[Level] = Other[Level]) do
      Inc(Level);
    if (Level = Length(One)) or (Level = Length(Other)) then
      Exit(True);
    Result := not (IsPage(One[Level]) and IsPage(Other[Level])) and not (InTurns(One[Level]) and InTurns(Other[Level]));
  end;

  function Counts(const ACaption: TAccelCaption): Boolean;
  begin
    Result := (ACaption.Letter <> #0) and not ACaption.LettersOff and not ACaption.Hidden and IsShown(ACaption) and
      (not IsLabel(ACaption) or ACaption.HasTarget);
  end;

  { one action in two places does the same from both }
  function SameAction(const AOne, AOther: TAccelCaption): Boolean;
  begin
    Result := (AOne.Action <> '') and SameText(AOne.Action, AOther.Action);
  end;

begin
  Result := nil;
  Captions := nil;
  ReadFormAccels(AClass.ClassParent, Captions);
  ReadTextAccels(AText, True, Captions);
  ReadActionAccels(Captions);
  for var I := 0 to High(Captions) do
  begin
    if (Captions[I].Letter = #0) or Captions[I].LettersOff or Captions[I].Hidden then
      Continue;
    if (Captions[I].Line > 0) and not Captions[I].HasTarget and IsLabel(Captions[I]) then
      Warn(Captions[I], 'LUMI1024', Format('%s: Alt+%s does nothing without a FocusControl; for the character write && ' +
        'or set ShowAccelChar = false', [Captions[I].Name, Captions[I].Letter]));
    if not Counts(Captions[I]) then
      Continue;
    for var J := 0 to I - 1 do
      if Counts(Captions[J]) and (Captions[J].Letter = Captions[I].Letter) and
        ((Captions[I].Line > 0) or (Captions[J].Line > 0)) and not SameAction(Captions[I], Captions[J]) and
        SeenTogether(I, J) then
      begin
        Warn(if Captions[I].Line > 0 then Captions[I] else Captions[J], 'LUMI1023',
          Format('Alt+%s belongs to both %s and %s', [Captions[I].Letter, Captions[J].Name, Captions[I].Name]));
        Break;
      end;
  end;
end;

{ ---- the places of the items, stored ---- }

type
  { what the form files say of a control on a field whose class has Sorted and StoreValues }
  TStoredPlaces = record
    Name: string;
    OnField, Sorted, StoreValues: Boolean;
    { where Sorted is; Line 0: in the form file of an ancestor }
    Line, Col: Integer;
  end;
  TStoredPlacesArray = array of TStoredPlaces;

procedure ReadStoredPlaces(AFormClass: TClass; ANode: TFormObjNode; AOwnFile: Boolean; var AList: TStoredPlacesArray);
begin
  for var I := 0 to ANode.Children.Count - 1 do
  begin
    var Child := TFormObjNode(ANode.Children[I]);
    ReadStoredPlaces(AFormClass, Child, AOwnFile, AList);

    var Slot := -1;
    for var J := 0 to High(AList) do
      if SameText(AList[J].Name, Child.Name) then
        Slot := J;
    if Slot < 0 then
    begin
      { "inherited Name" of another control has no type: nothing was kept of it }
      var ChildClass := if Child.TypeName = '' then nil else FormComponentClass(AFormClass, Child.TypeName);
      if (ChildClass = nil) or (GetPropInfo(ChildClass, 'Sorted') = nil) or (GetPropInfo(ChildClass, 'StoreValues') = nil) then
        Continue;
      Slot := Length(AList);
      SetLength(AList, Slot + 1);
      AList[Slot] := Default(TStoredPlaces);
      AList[Slot].Name := Child.Name;
    end;

    for var J := 0 to Child.Props.Count - 1 do
    begin
      var Prop := TFormPropNode(Child.Props[J]);
      if SameText(Prop.Name, 'DataField') then
        AList[Slot].OnField := Prop.Value <> ''
      else if SameText(Prop.Name, 'StoreValues') then
        AList[Slot].StoreValues := SameText(Prop.Value, 'True')
      else if SameText(Prop.Name, 'Sorted') then
      begin
        AList[Slot].Sorted := SameText(Prop.Value, 'True');
        AList[Slot].Line := if AOwnFile then Prop.Line else 0;
        AList[Slot].Col := Prop.Col;
      end;
    end;
  end;
end;

procedure ReadTextStoredPlaces(AFormClass: TClass; const AText: string; AOwnFile: Boolean; var AList: TStoredPlacesArray);
begin
  var Parser := TFormTextParser.Create;
  try
    var Root := Parser.Parse(AText);
    try
      if Assigned(Root) then
        ReadStoredPlaces(AFormClass, Root, AOwnFile, AList);
    finally
      Root.Free;
    end;
  finally
    Parser.Free;
  end;
end;

{ of AClass's registered form, an ancestor's first }
procedure ReadFormStoredPlaces(AClass: TClass; var AList: TStoredPlacesArray);
begin
  if AClass = nil then
    Exit;
  ReadFormStoredPlaces(AClass.ClassParent, AList);
  for var Def in RegisteredFormDefs do
    if Def.FormClass = AClass then
      ReadTextStoredPlaces(AClass, Def.Text, False, AList);
end;

function CheckFormStoredPlaces(AClass: TClass; const AText, AFileName: string): TFormDiagnostics;
begin
  Result := nil;
  var Groups: TStoredPlacesArray := nil;
  ReadFormStoredPlaces(AClass.ClassParent, Groups);
  ReadTextStoredPlaces(AClass, AText, True, Groups);
  for var Group in Groups do
  begin
    { an ancestor's own: told in its file }
    if not Group.OnField or not Group.Sorted or Group.StoreValues or (Group.Line = 0) then
      Continue;
    var Diagnostic := Default(TFormDiagnostic);
    Diagnostic.FileName := AFileName;
    Diagnostic.Line := Group.Line;
    Diagnostic.Col := Group.Col;
    Diagnostic.Code := 'LUMI1025';
    Diagnostic.Message := Format('%s stores the places of its items: with Sorted a new item changes what is already stored. ' +
      'Set StoreValues = true or leave out Sorted', [Group.Name]);
    Diagnostic.Warning := True;
    Result := Result + [Diagnostic];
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
      Result := Result + CheckFormLetters(Def.FormClass, Def.Text, Def.FileName) +
        CheckFormStoredPlaces(Def.FormClass, Def.Text, Def.FileName);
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

function HandleFormCheck: Boolean;
begin
  Result := False;
  for var Index := 1 to ParamCount do
    if ParamStr(Index) = '--formcheck' then
      { ended here, not by Halt: a unit's finalization is the application's code too (settings it saves, a connection
        it closes) }
      TerminateProcess(GetCurrentProcess, if WriteFormCheck(ParamStr(ParamCount)) then 0 else 1);
end;

var
  { what System called at this point before }
  NextInitProc: TProcedure;

{ System.InitProc: the units are initialized, the program has not begun }
procedure CheckBeforeProgram;
begin
  if not FormCheckAfterRegistration then
    AnswerFormCheck;
  if Assigned(NextInitProc) then
    NextInitProc();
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
      begin
        var PropClass := GetTypeData(List^[Index]^.PropType)^.ClassType;
        AddSchemaClass(PropClass, AClasses);
        { and what a collection's items are: what a collection item may set }
        if PropClass.InheritsFrom(TCollection) then
          AddSchemaClass(CollectionItemClass(AClass, List^[Index]), AClasses);
      end;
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

function PropSchemaJson(AOwner: TClass; AInfo: PPropInfo): string;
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
        if Kind = 'collection' then
        begin
          var ItemClass := CollectionItemClass(AOwner, AInfo);
          if Assigned(ItemClass) then
            Extra := Extra + ',"item":"' + FormFileJsonEscape(ItemClass.ClassName) + '"';
        end;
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
    for var Extra in SchemaExtraClasses do
      AddSchemaClass(Extra, Classes);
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
            Props := Props + (if Props = '' then '' else ',') + PropSchemaJson(SchemaClass, List^[PropIndex]);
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

function FormSchemaClass(const AName: string): TClass;
begin
  var Classes := autofree TStringList.Create;
  Classes.Sorted := True;
  Classes.CaseSensitive := False;
  for var FormClass in RegisteredFormClasses do
    AddSchemaClass(FormClass, Classes);
  for var Def in RegisteredFormDefs do
    AddSchemaClass(Def.FormClass, Classes);
  { the form roots (TForm, TDialog): in the schema's answer, so their descriptions too }
  for var Extra in SchemaExtraClasses do
    AddSchemaClass(Extra, Classes);
  var Position := Classes.IndexOf(AName);
  Result := if Position < 0 then nil else TClass(Classes.Objects[Position]);
end;

initialization
  RunFormCheck := HandleFormCheck;
  NextInitProc := TProcedure(InitProc);
  InitProc := @CheckBeforeProgram;

finalization
  { a program that made no form (a console program with form units): checked as it ends }
  AnswerFormCheck;

end.
