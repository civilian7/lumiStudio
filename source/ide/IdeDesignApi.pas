unit IdeDesignApi;

{ The open API's seventh stage (ToolsAPI v2): the form designer - a form opened, its components (a tree by
  parent), added, deleted, moved and sized, their properties read and written, the selection, event handlers made
  and connected, cut, copy and paste as form text, creation and tab order; the components' verbs, a plugin's too
  (IDesignProviderServices). Commands in api\form.json, designer.json. A path names the form (its .form or its
  unit); none: the one in front, else the last one shown. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, Vcl.WinForms;
{$ENDREGION}

type
  TIdeDesignApi = class
  public
    { the IDE's main window (a TIdeShell: Shell, in this unit's implementation) }
    ShellForm: Vcl.WinForms.TWinForm;
    constructor Create(AShell: Vcl.WinForms.TWinForm);
    procedure RegisterCommands;
  end;

{ AText with the identifier AOld (any case, a whole word, not in a string or a comment) as ANew }
function RenameIdentifier(const AText, AOld, ANew: string; out ACount: Integer): string;

implementation

{$REGION 'uses'}
uses
  System.TypInfo, System.Variants, System.Math, System.IOUtils, System.StrUtils, System.Generics.Collections, System.Generics.Defaults,
  Vcl.Base.Controls, Vcl.FormFile, Vcl.Designer, System.Json, Vcl.Commands, Vcl.Events, Vcl.IdeServices, Vcl.PageControl, System.Lang,
  IdeTypes, IdeStrings, IdeShell, IdeFormDesigner;
{$ENDREGION}

type
  { the main window as what it is (the interface cannot name TIdeShell: IdeShell uses this unit there) }
  TIdeDesignApiShell = class helper for TIdeDesignApi
    function Shell: TIdeShell; inline;
  end;

function TIdeDesignApiShell.Shell: TIdeShell;
begin
  Result := TIdeShell(ShellForm);
end;

constructor TIdeDesignApi.Create(AShell: Vcl.WinForms.TWinForm);
begin
  inherited Create;
  ShellForm := AShell;
end;

{ a property's value as text: a component by its name, an object by its class, the rest as TypInfo gives it }
function PropertyText(ATarget: TObject; AInfo: PPropInfo): string;
begin
  case AInfo^.PropType^.Kind of
    tkClass:
      begin
        var Value := GetObjectProp(ATarget, AInfo);
        if Value = nil then
          Result := ''
        else if Value is TComponent then
          Result := TComponent(Value).Name
        else
          Result := '(' + string(Value.ClassName) + ')';
      end;
    tkMethod:
      Result := '';
  else
    try
      Result := VarToStr(GetPropValue(ATarget, AInfo, True));
    except
      Result := '';
    end;
  end;
end;

{ ---- the form checks (GExperts' Form Hotkeys, Set FocusControl, Tab Order - as findings, not dialogs) ---- }

type
  TFormFinding = record
    Kind: string;
    Component: string;
    Message: string;
    { the fix's components in order (tabOrder: the parent's controls by place; focusControl: the label, its control) }
    Names: TArray<string>;
  end;

{ a caption's access key, upper case (#0 none): the letter after a single & }
function AccessKeyOf(const ACaption: string): Char;
begin
  Result := #0;
  var Index := 1;
  while Index < Length(ACaption) do
  begin
    if ACaption[Index] = '&' then
    begin
      if ACaption[Index + 1] <> '&' then
        Exit(UpCase(ACaption[Index + 1]));
      Inc(Index);
    end;
    Inc(Index);
  end;
end;

function CaptionOf(AComponent: TComponent): string;
begin
  Result := '';
  var Info := GetPropInfo(AComponent, 'Caption');
  if Assigned(Info) and (Info^.PropType^.Kind in [tkUString, tkAString, tkWString, tkSString]) then
    Result := GetStrProp(AComponent, Info);
end;

{ where an access key has to be unique: the tab sheet a control is on (the others are hidden with theirs), else
  the form }
function AccessScopeOf(AControl: Vcl.Base.Controls.TControl): Vcl.Base.Controls.TControl;
begin
  Result := AControl.Parent;
  while Assigned(Result) and not (Result is TPageTabSheet) and Assigned(Result.Parent) do
    Result := Result.Parent;
end;

{ the controls a parent holds that take the focus by Tab, in the order the eye reads them: by rows (tops closer
  than half the smaller height are one row), then left to right }
function ByPlace(ASurface: TComponent; AParent: Vcl.Base.Controls.TControl): TArray<Vcl.Base.Controls.TControl>;
begin
  Result := nil;
  for var Index := 0 to ASurface.ComponentCount - 1 do
    if (ASurface.Components[Index] is Vcl.Base.Controls.TControl) and
      (Vcl.Base.Controls.TControl(ASurface.Components[Index]).Parent = AParent) and
      Vcl.Base.Controls.TControl(ASurface.Components[Index]).TabStop then
      Result := Result + [Vcl.Base.Controls.TControl(ASurface.Components[Index])];

  TArray.Sort<Vcl.Base.Controls.TControl>(Result, TComparer<Vcl.Base.Controls.TControl>.Construct(
    function(const A, B: Vcl.Base.Controls.TControl): Integer
    begin
      var Tolerance := Min(A.Height, B.Height) / 2;
      if Abs(A.Top - B.Top) >= Tolerance then
        Result := CompareValue(A.Top, B.Top)
      else
        Result := CompareValue(A.Left, B.Left);
    end));
end;

{ a label's nearest control that takes the focus: to its right on its row, or under it starting near its left }
function NearestFocusable(ASurface: TComponent; ALabel: Vcl.Base.Controls.TControl): Vcl.Base.Controls.TControl;
begin
  Result := nil;
  var Best := MaxDouble;

  for var Index := 0 to ASurface.ComponentCount - 1 do
  begin
    if not (ASurface.Components[Index] is Vcl.Base.Controls.TControl) then
      Continue;

    var Candidate := Vcl.Base.Controls.TControl(ASurface.Components[Index]);
    if (Candidate = ALabel) or (Candidate.Parent <> ALabel.Parent) or not Candidate.TabStop then
      Continue;

    var Distance := MaxDouble;
    var RightGap := Candidate.Left - (ALabel.Left + ALabel.Width);
    var SameRow := (Candidate.Top < ALabel.Top + ALabel.Height) and (ALabel.Top < Candidate.Top + Candidate.Height);
    if SameRow and (RightGap >= -2) then
      Distance := RightGap
    else
    begin
      { under it only close by (a caption over its box); farther down is the next row's }
      var BelowGap := Candidate.Top - (ALabel.Top + ALabel.Height);
      if (BelowGap >= -2) and (BelowGap <= 24) and (Abs(Candidate.Left - ALabel.Left) <= 40) then
        Distance := BelowGap * 2 + 1;
    end;

    if Distance < Best then
    begin
      Best := Distance;
      Result := Candidate;
    end;
  end;
end;

const
  { the prefixes a project's .lumi\naming.json starts from (its "prefixes" put over them): class -> prefix; a class
    not here takes its nearest ancestor's }
  DefaultNamePrefixes: array[0..40] of string = (
    'TButton=btn', 'TBitBtn=btn', 'TSpeedButton=sbtn', 'TEdit=edt', 'TMaskEdit=edt', 'TMemo=mmo', 'TRichEdit=red',
    'TLabel=lbl', 'TCheckBox=chk', 'TRadioButton=rb', 'TRadioGroup=rg', 'TCheckGroup=cg', 'TComboBox=cbo', 'TListBox=lst',
    'TListView=lv', 'TTreeView=tv', 'TPanel=pnl', 'TGroupBox=grp', 'TPageControl=pgc', 'TTabSheet=ts',
    'TPageTabSheet=ts', 'TImage=img', 'TTimer=tmr', 'TStringGrid=grd', 'TDBGrid=grd', 'TDataSource=ds',
    'TMainMenu=mm', 'TPopupMenu=pm', 'TMenuItem=mi', 'TActionList=al', 'TAction=act', 'TStatusBar=sb',
    'TToolBar=tb', 'TSplitter=spl', 'TScrollBox=sbx', 'TDateTimePicker=dtp', 'TOpenDialog=dlg', 'TSaveDialog=dlg',
    'TProgressBar=pb', 'TTrackBar=trk', 'TImageList=il');

{ a project's naming rules (class=prefix), nil when it has no .lumi\naming.json (the rules are off) }
function NamingRulesOf(const AProjectFolder: string): TStringList;
begin
  Result := nil;
  var RulesFile := IncludeTrailingPathDelimiter(AProjectFolder) + '.lumi\naming.json';
  if (AProjectFolder = '') or not FileExists(RulesFile) then
    Exit;

  Result := TStringList.Create;
  Result.CaseSensitive := False;
  for var Rule in DefaultNamePrefixes do
    Result.Add(Rule);

  var Doc := ParseJsonObject(TFile.ReadAllText(RulesFile, TEncoding.UTF8));
  try
    if Assigned(Doc) and (Doc.Types['prefixes'] = jdtObject) then
      for var Index := 0 to Doc.O['prefixes'].Count - 1 do
      begin
        var Prefixes := Doc.O['prefixes'];
        Result.Values[Prefixes.Names[Index]] := Prefixes.S[Prefixes.Names[Index]];
      end;
  finally
    Doc.Free;
  end;
end;

{ the prefix a component's class takes ('' none): its own class's, else its nearest ancestor's }
function NamePrefixOf(ARules: TStringList; AComponent: TComponent): string;
begin
  Result := '';
  var Kind: TClass := AComponent.ClassType;
  while Assigned(Kind) and (Result = '') do
  begin
    Result := ARules.Values[string(Kind.ClassName)];
    Kind := Kind.ClassParent;
  end;
end;

{ a name that keeps the rule: the prefix, then a capital or a digit (btnSave, btn1 - not button1, not btnsave) }
function KeepsPrefix(const AName, APrefix: string): Boolean;
begin
  Result := AName.StartsWith(APrefix) and (Length(AName) > Length(APrefix)) and
    CharInSet(AName[Length(APrefix) + 1], ['A'..'Z', '0'..'9', '_']);
end;

{ AText with the identifier AOld (any case, a whole word, not in a string or a comment) as ANew }
function RenameIdentifier(const AText, AOld, ANew: string; out ACount: Integer): string;
begin
  ACount := 0;
  var Built := TStringBuilder.Create;
  try
    var Index := 1;
    var Size := Length(AText);
    while Index <= Size do
    begin
      var Ch := AText[Index];
      var Start := Index;

      if Ch = '''' then
      begin
        Inc(Index);
        while (Index <= Size) and (AText[Index] <> '''') do
          Inc(Index);
        Inc(Index);
      end
      else
      if (Ch = '/') and (Index < Size) and (AText[Index + 1] = '/') then
      begin
        while (Index <= Size) and not CharInSet(AText[Index], [#10, #13]) do
          Inc(Index);
      end
      else
      if Ch = '{' then
      begin
        while (Index <= Size) and (AText[Index] <> '}') do
          Inc(Index);
        Inc(Index);
      end
      else
      if (Ch = '(') and (Index < Size) and (AText[Index + 1] = '*') then
      begin
        Inc(Index, 2);
        while (Index < Size) and not ((AText[Index] = '*') and (AText[Index + 1] = ')')) do
          Inc(Index);
        Inc(Index, 2);
      end
      else
      if CharInSet(Ch, ['A'..'Z', 'a'..'z', '_']) then
      begin
        while (Index <= Size) and CharInSet(AText[Index], ['A'..'Z', 'a'..'z', '0'..'9', '_']) do
          Inc(Index);
        if SameText(Copy(AText, Start, Index - Start), AOld) then
        begin
          Built.Append(ANew);
          Inc(ACount);
          Continue;
        end;
      end
      else
        Inc(Index);

      Built.Append(Copy(AText, Start, Min(Index, Size + 1) - Start));
    end;
    Result := Built.ToString;
  finally
    Built.Free;
  end;
end;

function CheckForm(ASurface: TComponent; ARules: TStringList): TArray<TFormFinding>;
begin
  Result := nil;

  { names against the project's rules (when it has them) }
  if Assigned(ARules) then
    for var Index := 0 to ASurface.ComponentCount - 1 do
    begin
      var Component := ASurface.Components[Index];
      var Prefix := NamePrefixOf(ARules, Component);
      if (Prefix = '') or (Component.Name = '') or KeepsPrefix(Component.Name, Prefix) then
        Continue;

      var Finding := Default(TFormFinding);
      Finding.Kind := 'name';
      Finding.Component := Component.Name;
      Finding.Names := [Component.Name, Prefix];
      Finding.Message := Format('%s: a %s''s name starts with %s', [Component.Name, string(Component.ClassName), Prefix]);
      Result := Result + [Finding];
    end;

  { access keys: two the same in one scope - Alt+key reaches only the first }
  var Keys := TStringList.Create;
  try
    for var Index := 0 to ASurface.ComponentCount - 1 do
      if ASurface.Components[Index] is Vcl.Base.Controls.TControl then
      begin
        var Control := Vcl.Base.Controls.TControl(ASurface.Components[Index]);
        var Key := AccessKeyOf(CaptionOf(Control));
        if Key = #0 then
          Continue;

        var Scope := AccessScopeOf(Control);
        var ScopeName := if Assigned(Scope) then Scope.Name else '';
        var Entry := ScopeName + #1 + Key;
        var At := Keys.IndexOfName(Entry);
        if At < 0 then
          Keys.Add(Entry + '=' + Control.Name)
        else
          Keys.ValueFromIndex[At] := Keys.ValueFromIndex[At] + ',' + Control.Name;
      end;

    for var Index := 0 to Keys.Count - 1 do
    begin
      var Names := Keys.ValueFromIndex[Index].Split([',']);
      if Length(Names) < 2 then
        Continue;

      var Finding := Default(TFormFinding);
      Finding.Kind := 'accessKey';
      Finding.Component := Names[1];
      Finding.Names := Names;
      Finding.Message := Format('access key Alt+%s used by %s', [Keys.Names[Index].Substring(Keys.Names[Index].Length - 1),
        string.Join(', ', Names)]);
      Result := Result + [Finding];
    end;
  finally
    Keys.Free;
  end;

  { a label with an access key and no FocusControl: Alt+key goes nowhere }
  for var Index := 0 to ASurface.ComponentCount - 1 do
  begin
    var Component := ASurface.Components[Index];
    var Info := GetPropInfo(Component, 'FocusControl');
    if (Info = nil) or (Info^.PropType^.Kind <> tkClass) or (AccessKeyOf(CaptionOf(Component)) = #0) or
      (GetObjectProp(Component, Info) <> nil) or not (Component is Vcl.Base.Controls.TControl) then
      Continue;

    var Finding := Default(TFormFinding);
    Finding.Kind := 'focusControl';
    Finding.Component := Component.Name;
    var Nearest := NearestFocusable(ASurface, Vcl.Base.Controls.TControl(Component));
    Finding.Names := [Component.Name] + (if Assigned(Nearest) then [Nearest.Name] else []);
    Finding.Message := Format('%s has an access key and no FocusControl', [Component.Name]) +
      (if Assigned(Nearest) then Format(' (nearest: %s)', [Nearest.Name]) else '');
    Result := Result + [Finding];
  end;

  { the tab order against the places: each parent whose controls Tab through out of reading order }
  var Parents: TArray<Vcl.Base.Controls.TControl> := nil;
  for var Index := 0 to ASurface.ComponentCount - 1 do
    if ASurface.Components[Index] is Vcl.Base.Controls.TControl then
    begin
      var Control := Vcl.Base.Controls.TControl(ASurface.Components[Index]);
      var Known := False;
      for var Parent in Parents do
        Known := Known or (Parent = Control.Parent);
      if not Known then
        Parents := Parents + [Control.Parent];
    end;

  for var Parent in Parents do
  begin
    var Placed := ByPlace(ASurface, Parent);
    if Length(Placed) < 2 then
      Continue;

    var Tabbed := Copy(Placed);
    TArray.Sort<Vcl.Base.Controls.TControl>(Tabbed, TComparer<Vcl.Base.Controls.TControl>.Construct(
      function(const A, B: Vcl.Base.Controls.TControl): Integer
      begin
        { the same tab order: the one made first goes first }
        Result := A.TabOrder - B.TabOrder;
        if Result = 0 then
          Result := A.ComponentIndex - B.ComponentIndex;
      end));

    var Same := True;
    for var Index := 0 to High(Placed) do
      Same := Same and (Placed[Index] = Tabbed[Index]);
    if Same then
      Continue;

    var Finding := Default(TFormFinding);
    Finding.Kind := 'tabOrder';
    var Holder := FormParentOf(Placed[0], ASurface);
    Finding.Component := if Assigned(Holder) then Holder.Name else ASurface.Name;
    for var Control in Placed do
      Finding.Names := Finding.Names + [Control.Name];
    Finding.Message := Format('the tab order in %s is not the order of the places (by place: %s)',
      [Finding.Component, string.Join(', ', Finding.Names)]);
    Result := Result + [Finding];
  end;
end;

procedure TIdeDesignApi.RegisterCommands;
begin
  var Shell := Self.Shell;
  var Designer := Shell.FormDesigner;

  { the design a call names (path: a .form or its unit, opened when it is not), else the one in front }
  var DesignFor := function(ACall: TCommandCall): TDesign
    begin
      var Path := ACall.ArgText('path');
      if Path <> '' then
      begin
        Path := ExpandFileName(Path);
        if not SameText(ExtractFileExt(Path), '.form') then
          Path := ChangeFileExt(Path, '.form');
        if not FileExists(Path) then
          raise Exception.Create('no form file ' + Path);
        Shell.OpenFile(Path);
        Result := Designer.OpenDesign(Path);
      end
      else
        Result := if Assigned(Designer.ActiveDesign) then Designer.ActiveDesign else Designer.LastDesign;
      if Result = nil then
        raise Exception.Create('no form is open in the designer');
    end;

  { a component of the design by its name ('' or the form's: the form) }
  var ComponentFor := function(ADesign: TDesign; const AName: string): TComponent
    begin
      if (AName = '') or SameText(AName, ADesign.Surface.Name) then
        Exit(ADesign.Surface);
      Result := ADesign.Surface.FindComponent(AName);
      if Result = nil then
        raise Exception.CreateFmt('no component %s', [AName]);
    end;

  { what the designer selects for a component: a control itself, a non-visual one's tile }
  var ControlFor := function(ADesign: TDesign; AComponent: TComponent): Vcl.Base.Controls.TControl
    begin
      if AComponent is Vcl.Base.Controls.TControl then
        Result := Vcl.Base.Controls.TControl(AComponent)
      else
        Result := Vcl.Base.Controls.TControl(ADesign.Designer.TileOf(AComponent));
      if Result = nil then
        raise Exception.CreateFmt('%s cannot be selected', [AComponent.Name]);
    end;

  { the names of a call's array argument }
  var NamesOf := function(ACall: TCommandCall; const AKey: string): TArray<string>
    begin
      Result := nil;
      { an array, or (from a plugin's interface) its JSON text }
      var Holder: TJsonObject := nil;
      if Assigned(ACall.Args) and (ACall.Args.Types[AKey] <> jdtArray) then
        Holder := ParseJsonObject('{"a":' + ACall.ArgText(AKey, '[]') + '}');
      try
        var Names: TJsonArray := nil;
        if Assigned(Holder) then
          Names := Holder.A['a']
        else if Assigned(ACall.Args) then
          Names := ACall.Args.A[AKey];
        if Assigned(Names) then
          for var Index := 0 to Names.Count - 1 do
            Result := Result + [Names.S[Index]];
      finally
        Holder.Free;
      end;
    end;

  { a design changed through the API: marked, its inspector and structure showing it }
  var Changed := procedure(ADesign: TDesign)
    begin
      ADesign.Designer.Modified;
      ADesign.Modified := True;
    end;

  RegisterCommand('form.open', function: string begin Result := 'Open a form in the designer'; end,
    procedure(ACall: TCommandCall)
    begin
      var Design := DesignFor(ACall);
      ACall.ResultDoc := JsonObjectOf(['file', Design.FileName, 'class', Design.Designed.FormClassName,
        'name', Design.Surface.Name, 'dataModule', Design.IsDataModule]);
    end, 'designer', '', '', '', Shell);

  RegisterCommand('form.components', function: string begin Result := 'A form''s components'; end,
    procedure(ACall: TCommandCall)
    begin
      var Design := DesignFor(ACall);
      var Components := TJsonArray.Create;
      for var Index := 0 to Design.Surface.ComponentCount - 1 do
      begin
        var Component := Design.Surface.Components[Index];
        var Item := JsonObjectOf(['name', Component.Name, 'class', string(Component.ClassName),
          'inherited', Design.Designer.IsInherited(Component), 'visual', Component is Vcl.Base.Controls.TControl]);
        if Component is Vcl.Base.Controls.TControl then
        begin
          var Control := Vcl.Base.Controls.TControl(Component);
          { as in the form file: a TContentPanel, not its Content }
          var Parent := FormParentOf(Control, Design.Surface);
          Item.S['parent'] := if Assigned(Parent) and (Parent <> Design.Surface) then Parent.Name else '';
          Item.I['left'] := Round(Control.Left);
          Item.I['top'] := Round(Control.Top);
          Item.I['width'] := Round(Control.Width);
          Item.I['height'] := Round(Control.Height);
          Item.I['tabOrder'] := Control.TabOrder;
        end;
        Components.Add(Item);
      end;
      ACall.ResultDoc := JsonObjectOf(['form', Design.Surface.Name, 'components', Components]);
    end, 'designer', '', '', '', Shell);

  RegisterCommand('form.add', function: string begin Result := 'Add a component to a form'; end,
    procedure(ACall: TCommandCall)
    begin
      var Design := DesignFor(ACall);
      var ComponentClass := GetClass(ACall.ArgText('class'));
      if not Assigned(ComponentClass) or not ComponentClass.InheritsFrom(TComponent) then
        raise Exception.CreateFmt('no component class %s', [ACall.ArgText('class')]);
      var Added: TComponent;
      if ComponentClass.InheritsFrom(Vcl.Base.Controls.TControl) then
      begin
        var Parent: Vcl.Base.Controls.TControl := nil;
        if ACall.ArgText('parent') <> '' then
        begin
          var Named := ComponentFor(Design, ACall.ArgText('parent'));
          if not (Named is Vcl.Base.Controls.TControl) then
            raise Exception.CreateFmt('%s cannot hold controls', [ACall.ArgText('parent')]);
          Parent := Vcl.Base.Controls.TControl(Named);
        end;
        Added := Design.Designer.AddControl(Vcl.Base.Controls.TControlClass(ComponentClass), Parent, ACall.ArgInt('x', 16),
          ACall.ArgInt('y', 16));
      end
      else
        Added := Design.Designer.AddComponent(TComponentClass(ComponentClass), ACall.ArgInt('x', 16),
          ACall.ArgInt('y', 16));
      if ACall.ArgText('name') <> '' then
      begin
        { a caption that was its name follows it (Delphi) }
        var OldName := Added.Name;
        var Caption := GetPropInfo(Added, 'Caption');
        var Follows := Assigned(Caption) and (Caption^.PropType^.Kind in [tkUString, tkAString, tkWString, tkSString])
          and (GetStrProp(Added, Caption) = OldName);
        Added.Name := ACall.ArgText('name');
        if Follows then
          SetStrProp(Added, Caption, Added.Name);
        Changed(Design);
      end;
      ACall.Result := Added.Name;
    end, 'designer', '', '', '', Shell);

  RegisterCommand('form.delete', function: string begin Result := 'Delete a form''s component'; end,
    procedure(ACall: TCommandCall)
    begin
      var Design := DesignFor(ACall);
      var Component := ComponentFor(Design, ACall.ArgText('name'));
      if Component = Design.Surface then
        raise Exception.Create('the form itself cannot be deleted');
      if Design.Designer.IsInherited(Component) then
        raise Exception.CreateFmt('%s is inherited: delete it in its base form', [Component.Name]);
      Design.Designer.Select(ControlFor(Design, Component));
      if not Design.Designer.DeleteSelected then
        raise Exception.CreateFmt('%s was not deleted', [ACall.ArgText('name')]);
    end, 'designer', '', '', '', Shell);

  RegisterCommand('form.setBounds', function: string begin Result := 'Move and size a control'; end,
    procedure(ACall: TCommandCall)
    begin
      var Design := DesignFor(ACall);
      var Component := ComponentFor(Design, ACall.ArgText('name'));
      if not (Component is Vcl.Base.Controls.TControl) then
        raise Exception.CreateFmt('%s is not a control', [ACall.ArgText('name')]);
      var Control := Vcl.Base.Controls.TControl(Component);
      Control.SetBounds(ACall.ArgInt('left', Round(Control.Left)), ACall.ArgInt('top', Round(Control.Top)),
        ACall.ArgInt('width', Round(Control.Width)), ACall.ArgInt('height', Round(Control.Height)));
      Changed(Design);
    end, 'designer', '', '', '', Shell);

  RegisterCommand('form.getProperty', function: string begin Result := 'A component''s property'; end,
    procedure(ACall: TCommandCall)
    begin
      var Target := ComponentFor(DesignFor(ACall), ACall.ArgText('component'));
      var Info := GetPropInfo(Target, ACall.ArgText('property'));
      if Info = nil then
        raise Exception.CreateFmt('%s has no property %s', [Target.Name, ACall.ArgText('property')]);
      ACall.Result := PropertyText(Target, Info);
    end, 'designer', '', '', '', Shell);

  RegisterCommand('form.properties', function: string begin Result := 'A component''s properties'; end,
    procedure(ACall: TCommandCall)
    begin
      var Target := ComponentFor(DesignFor(ACall), ACall.ArgText('component'));
      var Properties := TJsonArray.Create;
      var List: PPropList := nil;
      var Count := GetPropList(Target, List);
      try
        for var Index := 0 to Count - 1 do
          if List^[Index]^.PropType^.Kind <> tkMethod then
            Properties.Add(JsonObjectOf(['name', string(List^[Index]^.Name),
              'type', string(List^[Index]^.PropType^.Name), 'value', PropertyText(Target, List^[Index])]));
      finally
        FreeMem(List);
      end;
      ACall.ResultDoc := JsonObjectOf(['component', Target.Name, 'class', string(Target.ClassName),
        'properties', Properties]);
    end, 'designer', '', '', '', Shell);

  RegisterCommand('form.select', function: string begin Result := 'Select components'; end,
    procedure(ACall: TCommandCall)
    begin
      var Design := DesignFor(ACall);
      var Names := NamesOf(ACall, 'names');
      if Length(Names) = 0 then
        raise Exception.Create('names: the components to select');
      for var Index := 0 to High(Names) do
      begin
        var Control := ControlFor(Design, ComponentFor(Design, Names[Index]));
        if Index = 0 then
          Design.Designer.Select(Control)
        else if not Design.Designer.IsSelected(Control) then
          Design.Designer.ToggleSelection(Control);
      end;
    end, 'designer', '', '', '', Shell);

  RegisterCommand('form.selection', function: string begin Result := 'The selected components'; end,
    procedure(ACall: TCommandCall)
    begin
      var Design := DesignFor(ACall);
      var Names := TJsonArray.Create;
      for var Index := 0 to Design.Designer.SelectionCount - 1 do
        Names.Add(Design.Designer.ComponentOf(Design.Designer.Selection[Index]).Name);
      ACall.ResultDoc := JsonObjectOf(['names', Names]);
    end, 'designer', '', '', '', Shell);

  RegisterCommand('form.events', function: string begin Result := 'A form''s event handlers'; end,
    procedure(ACall: TCommandCall)
    begin
      var Design := DesignFor(ACall);
      var Only := ACall.ArgText('component');
      var Events := TJsonArray.Create;
      for var Index := 0 to Design.Designed.Events.Count - 1 do
      begin
        var Key := Design.Designed.Events.Names[Index];
        var Component := Copy(Key, 1, Pos('.', Key) - 1);
        if (Only = '') or SameText(Only, Component) then
          Events.Add(JsonObjectOf(['component', Component, 'event', Copy(Key, Pos('.', Key) + 1, MaxInt),
            'handler', Design.Designed.Events.ValueFromIndex[Index]]));
      end;
      var Methods := TJsonArray.Create;
      for var Method in Shell.HandlerMethods(Design) do
        Methods.Add(Method);
      ACall.ResultDoc := JsonObjectOf(['events', Events, 'methods', Methods]);
    end, 'designer', '', '', '', Shell);

  { an event of a component, checked: a method property }
  var EventOf := function(ADesign: TDesign; ACall: TCommandCall; out AComponent: TComponent): string
    begin
      AComponent := ComponentFor(ADesign, ACall.ArgText('component'));
      Result := ACall.ArgText('event');
      var Info := GetPropInfo(AComponent, Result);
      if (Info = nil) or (Info^.PropType^.Kind <> tkMethod) then
        raise Exception.CreateFmt('%s has no event %s', [AComponent.Name, Result]);
      Result := string(Info^.Name);
    end;

  RegisterCommand('form.createHandler', function: string begin Result := 'Make an event handler'; end,
    procedure(ACall: TCommandCall)
    begin
      var Design := DesignFor(ACall);
      var Component: TComponent;
      var EventName := EventOf(Design, ACall, Component);
      Shell.CreateEventHandler(Design, Component, EventName, ACall.ArgText('method'));
      ACall.Result := Design.Designed.Events.Values[Component.Name + '.' + EventName];
    end, 'designer', '', '', '', Shell);

  RegisterCommand('form.connectHandler', function: string begin Result := 'Connect an event to a handler'; end,
    procedure(ACall: TCommandCall)
    begin
      var Design := DesignFor(ACall);
      var Component: TComponent;
      var EventName := EventOf(Design, ACall, Component);
      var Method := ACall.ArgText('method');
      var Known := Method = '';
      for var Existing in Shell.HandlerMethods(Design) do
        Known := Known or SameText(Existing, Method);
      if not Known then
        raise Exception.CreateFmt('the form class has no method %s (form.createHandler makes one)', [Method]);
      { '' disconnects }
      var Key := Component.Name + '.' + EventName;
      if Method = '' then
      begin
        var At := Design.Designed.Events.IndexOfName(Key);
        if At >= 0 then
          Design.Designed.Events.Delete(At);
      end
      else
        Design.Designed.Events.Values[Key] := Method;
      Design.Modified := True;
      Design.Designer.Modified;
    end, 'designer', '', '', '', Shell);

  RegisterCommand('form.copy', function: string begin Result := 'The selection as form text'; end,
    procedure(ACall: TCommandCall)
    begin
      ACall.Result := DesignFor(ACall).Designer.SelectionText;
    end, 'designer', '', '', '', Shell);

  RegisterCommand('form.paste', function: string begin Result := 'Paste form text'; end,
    procedure(ACall: TCommandCall)
    begin
      var Design := DesignFor(ACall);
      if not Design.Designer.PasteText(ACall.ArgText('text')) then
        raise Exception.Create('not form text');
      var Names := TJsonArray.Create;
      for var Index := 0 to Design.Designer.SelectionCount - 1 do
        Names.Add(Design.Designer.ComponentOf(Design.Designer.Selection[Index]).Name);
      ACall.ResultDoc := JsonObjectOf(['names', Names]);
    end, 'designer', '', '', '', Shell);

  RegisterCommand('form.tabOrder', function: string begin Result := 'Set the tab order'; end,
    procedure(ACall: TCommandCall)
    begin
      var Design := DesignFor(ACall);
      var Order: TArray<Vcl.Base.Controls.TControl> := nil;
      for var Name in NamesOf(ACall, 'names') do
      begin
        var Component := ComponentFor(Design, Name);
        if not (Component is Vcl.Base.Controls.TControl) then
          raise Exception.CreateFmt('%s is not a control', [Name]);
        Order := Order + [Vcl.Base.Controls.TControl(Component)];
      end;
      for var Index := 0 to High(Order) do
        Order[Index].TabOrder := Index;
      Changed(Design);
    end, 'designer', '', '', '', Shell);

  { the form checks: findings as JSON; report (default true): in the error list too, at the component's line of
    the .form (the form's earlier findings replaced) }
  RegisterCommand('form.check', function: string begin Result := SRes(@SFormCheck); end,
    procedure(ACall: TCommandCall)
    begin
      var Design := DesignFor(ACall);
      var Rules := NamingRulesOf(Shell.FFolder);
      var Findings: TArray<TFormFinding>;
      try
        Findings := CheckForm(Design.Surface, Rules);
      finally
        Rules.Free;
      end;

      var Items := TJsonArray.Create;
      for var Finding in Findings do
      begin
        var Names := TJsonArray.Create;
        for var Name in Finding.Names do
          Names.Add(Name);
        Items.Add(JsonObjectOf(['kind', Finding.Kind, 'component', Finding.Component, 'message', Finding.Message,
          'names', Names]));
      end;

      if ACall.ArgText('report', 'true') <> 'false' then
      begin
        var FormLines := TStringList.Create;
        try
          if FileExists(Design.FileName) then
            FormLines.LoadFromFile(Design.FileName, TEncoding.UTF8);

          var Kept: TArray<TDiagnostic> := nil;
          for var Diagnostic in Shell.FDiagnostics do
            if not (Diagnostic.Code.StartsWith('form.') and SameText(Diagnostic.FileName, Design.FileName)) then
              Kept := Kept + [Diagnostic];

          for var Finding in Findings do
          begin
            var Diagnostic := Default(TDiagnostic);
            Diagnostic.FileName := Design.FileName;
            Diagnostic.Line := 1;
            for var Index := 0 to FormLines.Count - 1 do
              if FormLines[Index].TrimLeft.StartsWith(Finding.Component + ':', True) then
              begin
                Diagnostic.Line := Index + 1;
                Break;
              end;
            Diagnostic.Column := 1;
            Diagnostic.Severity := 'Warning';
            Diagnostic.Message := Finding.Message;
            Diagnostic.Code := 'form.' + Finding.Kind;
            Kept := Kept + [Diagnostic];
          end;

          Shell.FDiagnostics := Kept;
          Shell.MessageArea.RefillErrors;
        finally
          FormLines.Free;
        end;

        { the answer where it is seen: the list with the findings, or the messages that say there is none }
        if Length(Findings) > 0 then
        begin
          Shell.Log(SRes(@SFormCheckFound, [Design.Surface.Name, Length(Findings)]));
          Shell.ShowBottomPanel('errors');
        end
        else
        begin
          Shell.Log(SRes(@SFormCheckNone, [Design.Surface.Name]));
          Shell.ShowBottomPanel('output');
        end;
      end;

      ACall.ResultDoc := JsonObjectOf(['form', Design.Surface.Name, 'count', Length(Findings), 'findings', Items]);
    end, 'designer', '', '', '', Shell);

  { the checks' fixes: focusControl (each label to its nearest control), tabOrder (each parent's by place);
    kinds: which (none: both). Access keys are the user's to choose: listed, not changed }
  RegisterCommand('form.fix', function: string begin Result := SRes(@SFormFix); end,
    procedure(ACall: TCommandCall)
    begin
      var Design := DesignFor(ACall);
      var Kinds := NamesOf(ACall, 'kinds');
      if Length(Kinds) = 0 then
        Kinds := ['focusControl', 'tabOrder'];

      var Fixed := TJsonArray.Create;
      for var Finding in CheckForm(Design.Surface, nil) do
      begin
        if not MatchText(Finding.Kind, Kinds) then
          Continue;

        if (Finding.Kind = 'focusControl') and (Length(Finding.Names) = 2) then
        begin
          var LabelComponent := Design.Surface.FindComponent(Finding.Names[0]);
          var Target := Design.Surface.FindComponent(Finding.Names[1]);
          var Info := GetPropInfo(LabelComponent, 'FocusControl');
          if Assigned(Info) and Assigned(Target) and Target.InheritsFrom(GetTypeData(Info^.PropType)^.ClassType) then
          begin
            SetObjectProp(LabelComponent, Info, Target);
            Fixed.Add(JsonObjectOf(['kind', Finding.Kind, 'component', Finding.Component, 'to', Target.Name]));
          end;
        end
        else
        if Finding.Kind = 'tabOrder' then
        begin
          for var Index := 0 to High(Finding.Names) do
            Vcl.Base.Controls.TControl(Design.Surface.FindComponent(Finding.Names[Index])).TabOrder := Index;
          Fixed.Add(JsonObjectOf(['kind', Finding.Kind, 'component', Finding.Component]));
        end;
      end;

      if Fixed.Count > 0 then
        Changed(Design);
      ACall.ResultDoc := JsonObjectOf(['fixed', Fixed]);
    end, 'designer', '', '', '', Shell);

  { the project's naming rules: on when it has .lumi\naming.json }
  RegisterCommand('form.namingRules', function: string begin Result := SRes(@SFormNamingRules); end,
    procedure(ACall: TCommandCall)
    begin
      var Rules := NamingRulesOf(Shell.FFolder);
      try
        var Prefixes := TJsonObject.Create;
        if Assigned(Rules) then
          for var Index := 0 to Rules.Count - 1 do
            Prefixes.S[Rules.Names[Index]] := Rules.ValueFromIndex[Index];
        ACall.ResultDoc := JsonObjectOf(['enabled', Assigned(Rules), 'file',
          IncludeTrailingPathDelimiter(Shell.FFolder) + '.lumi\naming.json', 'prefixes', Prefixes]);
      finally
        Rules.Free;
      end;
    end, 'designer', '', '', '', Shell);

  { a component renamed with what names it: the form, its handlers' keys, a caption that was its name, the unit's
    field and every use of the name in the unit (not in strings or comments). The handlers keep their names
    (Delphi's). Other units that reach it through the form are not changed. }
  RegisterCommand('form.renameComponent', function: string begin Result := SRes(@SFormRenameComponent); end,
    procedure(ACall: TCommandCall)
    begin
      var Design := DesignFor(ACall);
      var Component := ComponentFor(Design, ACall.ArgText('name'));
      var OldName := Component.Name;
      var NewName := ACall.ArgText('newName');
      if Component = Design.Surface then
        raise Exception.Create('the form is renamed with its unit (refactor.renameUnit)');
      if Design.Designer.IsInherited(Component) then
        raise Exception.CreateFmt('%s is inherited: rename it in its base form', [OldName]);
      if not IsValidIdent(NewName) then
        raise Exception.CreateFmt('%s is not a name', [NewName]);
      if (Design.Surface.FindComponent(NewName) <> nil) and not SameText(NewName, OldName) then
        raise Exception.CreateFmt('%s is taken', [NewName]);

      var Caption := GetPropInfo(Component, 'Caption');
      var CaptionFollows := Assigned(Caption) and (Caption^.PropType^.Kind in [tkUString, tkAString, tkWString, tkSString])
        and (GetStrProp(Component, Caption) = OldName);
      Component.Name := NewName;
      if CaptionFollows then
        SetStrProp(Component, Caption, NewName);

      { the handlers' keys: Old.OnClick -> New.OnClick }
      var Events := Design.Designed.Events;
      for var Index := 0 to Events.Count - 1 do
        if Events.Names[Index].StartsWith(OldName + '.', True) then
          Events[Index] := NewName + Copy(Events[Index], Length(OldName) + 1, MaxInt);

      var UseCount := 0;
      var UnitFile := ChangeFileExt(Design.FileName, '.pas');
      { the unit on disk, or only in its editor (a new form not saved yet) }
      if FileExists(UnitFile) or Assigned(Shell.EditorForFile(UnitFile)) then
      begin
        var Renamed := RenameIdentifier(Shell.UnitText(UnitFile), OldName, NewName, UseCount);
        if UseCount > 0 then
          Shell.SetUnitText(UnitFile, Renamed, False);
      end;

      { a component the unit had no field for yet: its field now, under the new name }
      Designer.SyncFormFields(Design, False);
      Shell.ManualArea.ComponentRenamed(Design.Designed.FormClassName, OldName, NewName);

      Changed(Design);
      ACall.ResultDoc := JsonObjectOf(['oldName', OldName, 'newName', NewName, 'unit', UnitFile, 'uses', UseCount]);
    end, 'designer', '', '', '', Shell);

  { GExperts' Replace Components: components of another class, their properties, children, events and names kept
    where the class has them (the form remade from its text: one undo step); the unit's fields retyped, the class's
    unit in uses }
  RegisterCommand('form.replaceClass', function: string begin Result := SRes(@SReplaceClassMenu); end,
    procedure(ACall: TCommandCall)
    begin
      var Design := DesignFor(ACall);
      var NewClass := GetClass(ACall.ArgText('class'));
      if not Assigned(NewClass) or not NewClass.InheritsFrom(TComponent) then
        raise Exception.CreateFmt('%s is not a component class', [ACall.ArgText('class')]);
      var Names := NamesOf(ACall, 'names');
      if Names = nil then
        raise Exception.Create('no component named');

      var Text := Design.Designer.Save;
      var Dropped := TJsonArray.Create;
      var Replaced := TJsonArray.Create;
      var Fields := TJsonArray.Create;
      var UnitFile := ChangeFileExt(Design.FileName, '.pas');
      var UnitText := if FileExists(UnitFile) or Assigned(Shell.EditorForFile(UnitFile)) then Shell.UnitText(UnitFile) else '';
      var UnitChanged := False;
      try
        for var Name in Names do
        begin
          var Component := ComponentFor(Design, Name);
          if Component = Design.Surface then
            raise Exception.Create('the form''s own class is its unit''s');
          if Design.Designer.IsInherited(Component) then
            raise Exception.CreateFmt('%s is inherited: replace it in its base form', [Name]);
          if (Component is Vcl.Base.Controls.TControl) <> NewClass.InheritsFrom(Vcl.Base.Controls.TControl) then
            raise Exception.CreateFmt('%s and %s are not both controls (or both not)', [Component.ClassName, NewClass.ClassName]);
          { its children need a container }
          if (Component is Vcl.Base.Controls.TControl) and (Vcl.Base.Controls.TControl(Component).ChildCount > 0) then
          begin
            var Probe := TComponentClass(NewClass).Create(nil);
            try
              if not ((Probe is Vcl.Base.Controls.TControl) and Vcl.Base.Controls.TControl(Probe).AcceptsControls) then
                raise Exception.CreateFmt('%s holds controls; %s cannot', [Name, NewClass.ClassName]);
            finally
              Probe.Free;
            end;
          end;

          var Gone: TArray<string>;
          Text := ReplaceFormClassText(Text, Component.Name, NewClass, Gone);
          for var PropName in Gone do
            Dropped.Add(Component.Name + '.' + PropName);
          Replaced.Add(Component.Name);
          if (UnitText <> '') and RetypeFormField(UnitText, Design.Designed.FormClassName, Component.Name, NewClass.ClassName) then
          begin
            Fields.Add(Component.Name);
            UnitChanged := True;
          end;
        end;
      except
        Dropped.Free;
        Replaced.Free;
        Fields.Free;
        raise;
      end;

      { the unit first: the remade form's fields are checked against it. One undo step, the unit's change in it }
      var FormBefore := Design.SavedText;
      var UnitBefore := if UnitText <> '' then Shell.UnitText(UnitFile) else '';
      if UnitChanged then
        Shell.SetUnitText(UnitFile, UnitText, False);
      var Remade := Designer.RemakeDesign(Design, Text);
      Designer.SyncFormFields(Remade, False);
      var UnitAfter := if UnitBefore <> '' then Shell.UnitText(UnitFile) else '';
      if UnitAfter <> UnitBefore then
        Shell.AddUnitUndoStep(Remade, FormBefore, UnitBefore, UnitAfter)
      else
      begin
        Remade.UndoTexts.Add(FormBefore);
        Remade.RedoTexts.Clear;
      end;
      ACall.ResultDoc := JsonObjectOf(['replaced', Replaced, 'class', NewClass.ClassName, 'dropped', Dropped,
        'fields', Fields, 'unit', UnitFile]);
    end, 'designer', '', '', '', Shell);

  { GExperts' Components to Code: the components (none named: the selection) and their children as the code that
    makes them at run time }
  RegisterCommand('form.toCode', function: string begin Result := SRes(@SDesignerCopyAsCode); end,
    procedure(ACall: TCommandCall)
    begin
      var Design := DesignFor(ACall);
      var Names := NamesOf(ACall, 'names');
      if Names = nil then
        Names := Designer.SelectedNames;
      if Names = nil then
        raise Exception.Create('no component named or selected');
      for var Name in Names do
        if ComponentFor(Design, Name) = Design.Surface then
          raise Exception.Create('the form itself is its unit''s: name its components');
      var Declarations: string;
      var Code := FormComponentsCode(Design.Designer.Save, Names,
        function(AName: string): Boolean
        begin
          Result := Design.Surface.FindComponent(AName) is Vcl.Base.Controls.TControl;
        end, Declarations);
      ACall.ResultDoc := JsonObjectOf(['code', Code, 'declarations', Declarations]);
    end, 'designer', '', '', '', Shell);

  RegisterCommand('form.creationOrder', function: string begin Result := 'Set the creation order'; end,
    procedure(ACall: TCommandCall)
    begin
      var Design := DesignFor(ACall);
      var Order: TArray<TComponent> := nil;
      for var Name in NamesOf(ACall, 'names') do
        Order := Order + [ComponentFor(Design, Name)];
      Design.Designer.SetCreationOrder(Order);
      Changed(Design);
    end, 'designer', '', '', '', Shell);

  RegisterCommand('designer.verbs', function: string begin Result := 'A component''s verbs'; end,
    procedure(ACall: TCommandCall)
    begin
      var Design := DesignFor(ACall);
      var Component := ComponentFor(Design, ACall.ArgText('component'));
      var Verbs := TJsonArray.Create;
      var Editor := GetComponentEditor(Component, Design.Designer);
      if Assigned(Editor) then
        try
          for var Index := 0 to Editor.GetVerbCount - 1 do
            Verbs.Add(JsonObjectOf(['text', Editor.GetVerb(Index), 'plugin', False]));
        finally
          Editor.Free;
        end;
      for var Verb in PluginVerbs(ClassChainOf(Component), Component.Name) do
        Verbs.Add(JsonObjectOf(['text', Verb.Text, 'plugin', True]));
      ACall.ResultDoc := JsonObjectOf(['component', Component.Name, 'verbs', Verbs]);
    end, 'designer', '', '', '', Shell);

  RegisterCommand('designer.runVerb', function: string begin Result := 'Run a component''s verb'; end,
    procedure(ACall: TCommandCall)
    begin
      var Design := DesignFor(ACall);
      var Component := ComponentFor(Design, ACall.ArgText('component'));
      var Wanted := ACall.ArgText('verb');
      { its own verbs first (a component editor's, as the context menu has them), then the plugins' }
      var Editor := GetComponentEditor(Component, Design.Designer);
      if Assigned(Editor) then
        try
          for var Index := 0 to Editor.GetVerbCount - 1 do
            if SameText(Editor.GetVerb(Index).Replace('&', ''), Wanted.Replace('&', '')) then
            begin
              Editor.ExecuteVerb(Index);
              Exit;
            end;
        finally
          Editor.Free;
        end;
      for var Verb in PluginVerbs(ClassChainOf(Component), Component.Name) do
        if SameText(Verb.Text.Replace('&', ''), Wanted.Replace('&', '')) then
        begin
          RunPluginVerb(Verb, string(Component.ClassName), Component.Name);
          Exit;
        end;
      raise Exception.CreateFmt('%s has no verb %s', [Component.Name, Wanted]);
    end, 'designer', '', '', '', Shell);
end;

end.
