program lumidesign;

(* Design host: what an IDE does with the platform's packages, from the
  command line. Built against the run-time packages (rtl, winapi, ui,
  data) like an application, it loads the design-time packages at run
  time, as Delphi's IDE loads a .bpl, and calls their Register procedures.

    lumidesign palette [--json]   load every design-time package of the
                                 platform (redist\win64\dcl*.fpl), list the
                                 registered components: page, class, unit,
                                 package, published properties and events
    lumidesign check   [--json]   the design-host contract, checked: package
                                 kinds, registration, design mode (a form with
                                 a designer gets the input, its controls run no
                                 event handler), unload and reload
  Form files (.form), for people and AI tools - no program built or run
  (lumi form ... calls these):
    lumidesign schema [Class ...]   the form files' schema as JSON (the classes named: with descriptions): every class
                                 a form file can name (the design packages'
                                 components), its published properties - type,
                                 enumeration values - and events; with classes
                                 named, only those
    lumidesign formcheck File.form ... [--json]   each file loaded as the
                                 designer loads it (its base forms from its
                                 folder and its project's: LumiFormBases): syntax, classes, properties, values,
                                 component references - file, line, column and a
                                 stable code. Event handlers and fields are the
                                 program's: lumi check sees those.
    lumidesign formlayout File.form|File.css ... [--json]   each form shown
                                 (hidden) with the program's style sheets and
                                 looked at, the sheets checked: see DesignLayout
    lumidesign formshot File.form ... [--out=folder] [--size=WxH] [--dark]
                                 formlayout, with a PNG picture of each form (of
                                 each page of its page controls)
    lumidesign fmt File.form ... [--write | --check]   the file in the one way
                                 the designer writes it (only what differs from
                                 the base forms, Bounds as one bundle, comments
                                 kept): printed, written back, or (--check) exit
                                 1 when it is not in that form already
    lumidesign packagecheck Package.fpl Report.json   a package's forms, as
                                 --formcheck checks a program's (lumi build of a
                                 package runs it): the package loaded - its
                                 forms' registration (lumi's LumiForms_ unit)
                                 runs - each checked against its class, the
                                 report and formschema.json written; unloaded
    lumidesign shot Request.json [--from=N]   the pictures of a program's forms
                                 for its manual (lumi manual runs it): see
                                 DesignShot

  With --json the result is one JSON object on stdout.
  Exit code: 0 success, 1 failed check, 2 usage. *)

{$APPTYPE CONSOLE}
{$R lumidesign.res}

uses
  System.Json,
  Windows, SysUtils, Classes, TypInfo,
  Win32.Foundation, Win32.UI.WindowsAndMessaging, Win32.Macros,
  Vcl.Styles, Vcl.Base.Graphics, Vcl.Base.Controls, Vcl.Base.Forms, Vcl.Base.StdCtrls, Vcl.FormFile, Vcl.FormFile.Design, Vcl.Designer, Vcl.FormFile.Surface, Vcl.FormFile.Check,
  Vcl.Buttons, Data.Sql.Components, DesignShot, DesignDocs, DesignLayout, LumiFormBases;

type
  { the REGPROCS export of a package (doc\DYNAMIC_PACKAGES.md) }
  TRegProc = record
    Proc: procedure;
    UnitName: PShortString;
  end;
  PRegProcs = ^TRegProcs;
  TRegProcs = record
    Count: PtrUInt;
    Procs: array[1..MaxInt div SizeOf(TRegProc)] of TRegProc;
  end;

  TRegistered = record
    Page: string;
    ComponentClass: TComponentClass;
    Package: string;
  end;

  TLoaded = record
    FileName: string;
    Handle: HMODULE;
    Flags: Cardinal;
  end;

  { the IDE side of design mode: selects the control under a click }
  TSelectDesigner = class(TDesigner)
    Selected: TControl;
    Messages, Overlays: Integer;
    function IsDesignMsg(AForm: TWinControl; AMsg: Cardinal; AWParam: WPARAM; ALParam: LPARAM): Boolean; override;
    procedure PaintOverlay(AForm: TWinControl; ACanvas: TCanvas); override;
  end;

  TComponentAccess = class(TComponent);

const
  { the designer's own marks, not the application's CSS }
  SelectionColor: TStyleColor = (Rgb: $0067C0; A: 1);

type
  TClickCounter = class
    Clicks: Integer;
    procedure Click(Sender: TObject);
  end;

var
  Registered: array of TRegistered;
  Loading: string;
  JsonOut: Boolean;
  Checks: TJsonArray;
  Failures: Integer;

procedure CollectComponents(const Page: string; ComponentClasses: array of TComponentClass);
var
  C: TComponentClass;
begin
  for C in ComponentClasses do
  begin
    SetLength(Registered, Length(Registered) + 1);
    { Page may live in the package's data: copy it before the package goes }
    Registered[High(Registered)].Page := Copy(Page, 1, MaxInt);
    Registered[High(Registered)].ComponentClass := C;
    Registered[High(Registered)].Package := Loading;
    { a form file can name it (the IDE's palette does the same: what is on it can be placed) }
    RegisterFormClasses([TPersistentClass(C)], Copy(Page, 1, MaxInt));
  end;
end;

function TSelectDesigner.IsDesignMsg(AForm: TWinControl; AMsg: Cardinal; AWParam: WPARAM; ALParam: LPARAM): Boolean;
begin
  Inc(Messages);
  if AMsg = WM_LBUTTONDOWN then
  begin
    Selected := AForm.ControlAt(GET_X_LPARAM(ALParam) / AForm.Scale, GET_Y_LPARAM(ALParam) / AForm.Scale);
    AForm.RequestPaint;
  end;
  Result := True;
end;

procedure TSelectDesigner.PaintOverlay(AForm: TWinControl; ACanvas: TCanvas);
var
  X, Y: Single;
begin
  Inc(Overlays);
  if Assigned(Selected) and (Selected <> AForm) then
  begin
    Selected.FormOrigin(X, Y);
    ACanvas.FrameRect(X - 2, Y - 2, Selected.Width + 4, Selected.Height + 4, SelectionColor);
  end;
end;

function Pick(ACond: Boolean; const AYes, ANo: string): string;
begin
  if ACond then Result := AYes else Result := ANo;
end;

{ a document written, then freed }
function JsonText(ADoc: TJsonBaseObject): string;
begin
  try
    Result := ADoc.ToJSON(True);
  finally
    ADoc.Free;
  end;
end;

procedure TClickCounter.Click(Sender: TObject);
begin
  Inc(Clicks);
end;

{ ---- packages ---- }

function RedistDir: string;
begin
  Result := ExpandFileName(ExtractFilePath(ParamStr(0)) + '..\redist\win64\');
end;

function DesignPackageFiles: TStringArray;
var
  SR: TSearchRec;
begin
  Result := nil;
  { beside this program first (bin: where lumi lib puts the packages), else a distribution's redist }
  for var Folder in [ExtractFilePath(ParamStr(0)), RedistDir] do
  begin
    if FindFirst(Folder + 'dcl*.fpl', faAnyFile, SR) = 0 then
    try
      repeat
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] := Folder + SR.Name;
      until FindNext(SR) <> 0;
    finally
      FindClose(SR);
    end;
    if Length(Result) > 0 then
      Exit;
  end;
end;

{ Load a design-time package and run its Register procedures, Delphi's
  install step. }
function InstallPackage(const AFile: string): TLoaded;
var
  Flags: PCardinal;
  Table: PRegProcs;
  I: Integer;
begin
  Result.FileName := ExtractFileName(AFile);
  Result.Handle := LoadPackage(AFile);
  Flags := Pointer(GetProcAddress(Result.Handle, 'PACKAGEFLAGS'));
  Result.Flags := 0;
  if Assigned(Flags) then
    Result.Flags := Flags^;
  Table := Pointer(GetProcAddress(Result.Handle, 'REGPROCS'));
  if Table = nil then
    raise Exception.CreateFmt('%s: no REGPROCS export (a run-only package installs nothing)', [Result.FileName]);
  Loading := Result.FileName;
  RegisterComponentsProc := CollectComponents;
  try
    for I := 1 to Table^.Count do
      if Assigned(Table^.Procs[I].Proc) then
        Table^.Procs[I].Proc();
  finally
    RegisterComponentsProc := nil;
    Loading := '';
  end;
end;

procedure UninstallPackage(var APackage: TLoaded);
var
  I, J: Integer;
begin
  J := 0;
  for I := 0 to High(Registered) do
    if Registered[I].Package <> APackage.FileName then
    begin
      Registered[J] := Registered[I];
      Inc(J);
    end;
  SetLength(Registered, J);
  UnloadPackage(APackage.Handle);
  APackage.Handle := 0;
end;

{ ---- output ---- }

function ComponentJson(const R: TRegistered): TJsonObject;
var
  List: PPropList;
  N, I: Integer;
  Info: PPropInfo;
begin
  var Props := TJsonArray.Create;
  var Events := TJsonArray.Create;
  N := GetPropList(R.ComponentClass, List);
  try
    for I := 0 to N - 1 do
    begin
      Info := List^[I];
      if Info^.PropType^.Kind = tkMethod then
        Events.Add(string(Info^.Name))
      else
        Props.Add(JsonObjectOf(['name', string(Info^.Name), 'type', string(Info^.PropType^.Name)]));
    end;
  finally
    FreeMem(List);
  end;
  Result := JsonObjectOf(['page', R.Page, 'class', string(R.ComponentClass.ClassName),
    'unit', string(R.ComponentClass.UnitName), 'package', R.Package,
    'ancestor', string(R.ComponentClass.ClassParent.ClassName), 'properties', Props, 'events', Events,
    'description', ComponentDescription(R.ComponentClass)]);
end;

procedure Check(AOk: Boolean; const AName: string; const ADetail: string = '');
begin
  if not AOk then
    Inc(Failures);
  Checks.Add(JsonObjectOf(['check', AName, 'pass', AOk, 'detail', ADetail]));
  if not JsonOut then
  begin
    if AOk then Write('[OK]   ') else Write('[FAIL] ');
    WriteLn(AName, '  ', ADetail);
  end;
end;

function Palette: Boolean;
var
  Files: TStringArray;
  Loaded: array of TLoaded;
  Items: TJsonArray;
  F: string;
  I: Integer;
begin
  Files := DesignPackageFiles;
  Items := TJsonArray.Create;
  SetLength(Loaded, 0);
  for F in Files do
  begin
    SetLength(Loaded, Length(Loaded) + 1);
    Loaded[High(Loaded)] := InstallPackage(F);
  end;
  for I := 0 to High(Registered) do
    if JsonOut then
      Items.Add(ComponentJson(Registered[I]))
    else
      WriteLn(Format('%-10s %-14s %-18s %s', [Registered[I].Page, Registered[I].ComponentClass.ClassName,
        Registered[I].ComponentClass.UnitName, Registered[I].Package]));
  for I := High(Loaded) downto 0 do
    UninstallPackage(Loaded[I]);
  if JsonOut then
    WriteLn(JsonText(JsonObjectOf(['ok', True, 'command', 'palette', 'components', Items])))
  else
    Items.Free;
  Result := Length(Files) > 0;
end;

{ ---- form files ---- }

{ every design package installed (their components registered for form files) }
function InstallAll: TArray<TLoaded>;
begin
  Result := nil;
  for var F in DesignPackageFiles do
    Result := Result + [InstallPackage(F)];
end;

procedure UninstallAll(var ALoaded: TArray<TLoaded>);
begin
  for var I := High(ALoaded) downto 0 do
    UninstallPackage(ALoaded[I]);
  ALoaded := nil;
end;

function ReadUtf8(const AFileName: string): string;
begin
  var Lines := TStringList.Create;
  try
    Lines.LoadFromFile(AFileName, TEncoding.UTF8);
    Result := Lines.Text;
  finally
    Lines.Free;
  end;
end;

procedure WriteUtf8(const AFileName, AText: string);
begin
  var Stream := TFileStream.Create(AFileName, fmCreate);
  try
    var Bytes := TEncoding.UTF8.GetBytes(AText);
    if Length(Bytes) > 0 then
      Stream.WriteBuffer(Bytes[0], Length(Bytes));
  finally
    Stream.Free;
  end;
end;

{ AFileName's base forms (its extends), where the IDE's designer finds them too; the project of the current folder is
  asked besides the form's own }
function BasesOf(const AFileName, AText: string): TFormBases;
begin
  Result := FindFormBases(AFileName, AText, GetCurrentDir);
end;

{ the files named after the command (not --options) }
function FileArguments: TStringArray;
begin
  Result := nil;
  for var I := 2 to ParamCount do
    if not ParamStr(I).StartsWith('--') then
      Result := Result + [ParamStr(I)];
end;

function HasOption(const AName: string): Boolean;
begin
  Result := False;
  for var I := 2 to ParamCount do
    if SameText(ParamStr(I), AName) then
      Exit(True);
end;

{ "description" for the class and its properties, where there is one }
procedure Describe(ADefinition: TJsonObject; const AName: string; ADocs: TPropertyDocs);
begin
  var Described := FormSchemaClass(AName);
  if Described = nil then
    Exit;
  { the source's comment, which is English: the registered description is the palette's, in the user's language }
  var Words := ADocs.ClassDescription(Described);
  if Words <> '' then
    ADefinition.S['description'] := Words;
  var Props := ADefinition.A['props'];
  for var I := 0 to Props.Count - 1 do
  begin
    Words := ADocs.Description(Described, Props.O[I].S['name']);
    if Words <> '' then
      Props.O[I].S['description'] := Words;
  end;
end;

{ --brief: each property as one line, "name: kind" with what it takes, without its description }
procedure Shorten(ADefinition: TJsonObject);
begin
  var Lines := TJsonArray.Create;
  var Props := ADefinition.A['props'];
  for var I := 0 to Props.Count - 1 do
  begin
    var Prop := Props.O[I];
    var Line := Prop.S['name'] + ': ' + Prop.S['kind'];
    if Prop.Contains('values') then
    begin
      var Values := '';
      for var J := 0 to Prop.A['values'].Count - 1 do
        Values := Values + (if Values = '' then '' else '|') + Prop.A['values'].S[J];
      Line := Line + ' ' + Values;
    end;
    if Prop.Contains('item') then
      Line := Line + ' of ' + Prop.S['item']
    else if Prop.Contains('class') then
      Line := Line + ' ' + Prop.S['class'];
    Lines.Add(Line);
  end;
  ADefinition.A['props'] := Lines;
end;

function Schema: Boolean;
begin
  var Loaded := InstallAll;
  try
    { what a form file's "form Name: TName" comes from: its own properties are asked for too }
    SchemaExtraClasses := FormRootClasses;
    var Whole := FormSchemaJson;
    var Wanted := FileArguments;
    if Length(Wanted) = 0 then
    begin
      WriteLn(Whole);
      Exit(True);
    end;
    { only the classes named (properties include the inherited ones); Class.Property: that one alone }
    var Brief := HasOption('--brief');
    var Document := ParseJsonObject(Whole);
    try
      var All := Document.O['classes'];
      var Docs := autofree TPropertyDocs.Create(ExpandFileName(ExtractFilePath(ParamStr(0)) + '..\source'));
      var Picked := TJsonObject.Create;
      try
        Result := True;
        for var Name in Wanted do
        begin
          var Dot := Pos('.', Name);
          var ClassPart := if Dot > 0 then Copy(Name, 1, Dot - 1) else Name;
          var Member := if Dot > 0 then Copy(Name, Dot + 1, MaxInt) else '';
          if not All.Contains(ClassPart) then
          begin
            Picked.S[Name] := 'no such class in the form files'' schema';
            Result := False;
            Continue;
          end;
          var Definition := TJsonObject(All.O[ClassPart].Clone);
          Picked.O[Name] := Definition;
          if Member <> '' then
          begin
            var Props := Definition.A['props'];
            for var I := Props.Count - 1 downto 0 do
              if not SameText(Props.O[I].S['name'], Member) then
                Props.Delete(I);
            if Props.Count = 0 then
            begin
              Picked.S[Name] := ClassPart + ' has no property ' + Member + ' in a form file';
              Result := False;
              Continue;
            end;
          end;
          Describe(Definition, ClassPart, Docs);
          if Member <> '' then
            Definition.Remove('description');
          if Brief then
            Shorten(Definition);
        end;
        WriteLn(JsonText(JsonObjectOf(['format', 1, 'classes', Picked.Clone])));
      finally
        Picked.Free;
      end;
    finally
      Document.Free;
    end;
  finally
    UninstallAll(Loaded);
  end;
end;

function SurfaceClassFor(const AText: string; const ABaseTexts: array of string): TFormSurfaceClass;
begin
  Result := TFormSurface;
  if NeedsFrameSurface(AText, ABaseTexts) then
    Result := TFrameSurface
  else if NeedsFramelessSurface(AText, ABaseTexts) then
    Result := TFramelessSurface;
end;

function FormCheck: Boolean;
begin
  Result := True;
  var Loaded := InstallAll;
  try
    var Items := TJsonArray.Create;
    try
      for var FileName in FileArguments do
      begin
        var Text := ReadUtf8(FileName);
        var Bases := BasesOf(FileName, Text);
        var Surface := SurfaceClassFor(Text, Bases.Texts).Create(nil);
        try
          var Designed := TDesignedForm.Create(Surface, Text, FileName, Bases.Texts, Bases.Files);
          try
            for var Diagnostic in Bases.Problems + Designed.Diagnostics + Designed.Warnings do
            begin
              { a frame or a control of the project's own: the build, which has the class, checks it }
              if (Diagnostic.Code = 'LUMI1001') and (Pos('"', Diagnostic.Message) > 0) and
                IsClassOfProject(FileName, string(Diagnostic.Message).Split(['"'])[1]) then
                Continue;
              Result := Result and Diagnostic.Warning;
              if JsonOut then
                Items.Add(ParseJsonObject(Diagnostic.ToJson))
              else
                WriteLn(Diagnostic.ToText);
            end;
          finally
            Designed.Free;
          end;
        finally
          Surface.Free;
        end;
      end;
      if JsonOut then
        WriteLn(JsonText(JsonObjectOf(['ok', Result, 'command', 'formcheck', 'diagnostics', Items.Clone])))
      else if Result then
        WriteLn('FORMCHECK OK files=', Length(FileArguments));
    except
      { said by a class that is here: one of a package's is gone with its package }
      on E: Exception do
        raise Exception.Create(E.ClassName + ': ' + E.Message);
    end;
    Items.Free;
  finally
    UninstallAll(Loaded);
  end;
end;

{ the value of --name=value; '' when not given }
function OptionValue(const AName: string): string;
begin
  Result := '';
  for var I := 2 to ParamCount do
    if ParamStr(I).StartsWith('--' + AName + '=') then
      Exit(Copy(ParamStr(I), Length(AName) + 4, MaxInt));
end;

{ formlayout; formshot: the same, keeping the pictures (--out=folder, --size=WxH, --dark) }
function FormLayout(AShots: Boolean): Boolean;
begin
  PrepareForPictures;
  if AShots then
  begin
    ShotOptions.Folder := ExpandFileName(if OptionValue('out') <> '' then OptionValue('out') else '.');
    if not ForceDirectories(ShotOptions.Folder) then
      raise Exception.Create('cannot make ' + ShotOptions.Folder);
    var Size := LowerCase(OptionValue('size'));
    if Size <> '' then
    begin
      ShotOptions.Width := StrToIntDef(Copy(Size, 1, Pos('x', Size) - 1), 0);
      ShotOptions.Height := StrToIntDef(Copy(Size, Pos('x', Size) + 1, MaxInt), 0);
      if (ShotOptions.Width <= 0) or (ShotOptions.Height <= 0) then
        raise Exception.Create('--size=WidthxHeight, such as --size=800x600');
    end;
    if HasOption('--dark') then
      Vcl.Base.Forms.Application.ColorScheme := csDark;
  end;
  var Loaded := InstallAll;
  try
    var Forms := TJsonArray.Create;
    try
      var Count := 0;
      Result := True;
      var Sheets: TArray<string> := nil;
      var FormFiles: TArray<string> := nil;
      for var FileName in FileArguments do
        if SameText(ExtractFileExt(FileName), '.css') then
          Sheets := Sheets + [FileName]
        else
          FormFiles := FormFiles + [FileName];
      var Reports: TArray<TJsonObject> := nil;
      for var FileName in FormFiles do
      begin
        var Text := ReadUtf8(FileName);
        var Bases := BasesOf(FileName, Text);
        Reports := Reports + [CheckFormLayout(FileName, Text, Bases.Texts, Bases.Files, Sheets)];
      end;
      if (Length(FormFiles) = 0) and (Length(Sheets) > 0) then
        Reports := [CheckStyleSheets(Sheets)];
      for var Report in Reports do
      begin
        Forms.Add(Report);
        Result := Result and (Report.I['errors'] = 0);
        Inc(Count, Report.A['findings'].Count);
        if not JsonOut then
        begin
          for var I := 0 to Report.A['findings'].Count - 1 do
            WriteLn(LayoutFindingText(Report.S['file'], Report.A['findings'].O[I]));
          for var I := 0 to Report.A['pictures'].Count - 1 do
            WriteLn('picture: ', Report.A['pictures'].S[I]);
        end;
      end;
      if JsonOut then
        WriteLn(JsonText(JsonObjectOf(['ok', Result, 'command', 'formlayout', 'forms', Forms.Clone])))
      else
        WriteLn('FORMLAYOUT ', Pick(Result, 'OK', 'FAIL'), ' files=', Length(FileArguments), ' findings=', Count);
    finally
      Forms.Free;
    end;
  finally
    UninstallAll(Loaded);
  end;
end;

function Fmt: Boolean;
begin
  Result := True;
  var Loaded := InstallAll;
  try
    for var FileName in FileArguments do
    begin
      var Text := ReadUtf8(FileName);
      var Bases := BasesOf(FileName, Text);
      var Surface := SurfaceClassFor(Text, Bases.Texts).Create(nil);
      try
        var Designed := TDesignedForm.Create(Surface, Text, FileName, Bases.Texts, Bases.Files);
        try
          var Diagnostics := Bases.Problems + Designed.Diagnostics;
          if Length(Diagnostics) > 0 then
          begin
            { a file with errors is not rewritten: what the writer would drop is what is wrong }
            for var Diagnostic in Diagnostics do
              WriteLn(ErrOutput, Diagnostic.ToText);
            Result := False;
            Continue;
          end;
          var Written := Designed.Save;
          if HasOption('--check') then
          begin
            if Written.Replace(#13#10, #10) <> Text.Replace(#13#10, #10) then
            begin
              WriteLn(FileName, ': not in the one way the designer writes it (lumi form fmt --write)');
              Result := False;
            end;
          end
          else if HasOption('--write') then
            WriteUtf8(FileName, Written)
          else
            Write(Written);
        finally
          Designed.Free;
        end;
      finally
        Surface.Free;
      end;
    end;
  finally
    UninstallAll(Loaded);
  end;
end;

function FindRegistered(const AClass: string): TComponentClass;
var
  R: TRegistered;
begin
  for R in Registered do
    if SameText(R.ComponentClass.ClassName, AClass) then
      Exit(R.ComponentClass);
  Result := nil;
end;

procedure ClickAt(AForm: TForm; AControl: TControl);
var
  X, Y: Single;
  P: LPARAM;
begin
  AControl.FormOrigin(X, Y);
  P := MAKELPARAM(Round((X + AControl.Width / 2) * AForm.Scale), Round((Y + AControl.Height / 2) * AForm.Scale));
  SendMessageW(AForm.Handle, WM_LBUTTONDOWN, MK_LBUTTON, P);
  SendMessageW(AForm.Handle, WM_LBUTTONUP, 0, P);
end;

function CheckContract: Boolean;
var
  Files: TStringArray;
  Pkgs: array of TLoaded;
  Pkg: TLoaded;
  Form: TForm;
  ButtonClass: TComponentClass;
  Button: TButton;
  Designer: TSelectDesigner;
  Counter: TClickCounter;
  Pass: Integer;
  Names: string;
  R: TRegistered;
begin
  Files := DesignPackageFiles;
  Check(Length(Files) > 0, 'design-time packages found', RedistDir + 'dcl*.fpl');
  if Length(Files) = 0 then
    Exit(False);
  for Pass := 1 to 2 do
  begin
    { one design package per run-time package (dclvcl, dclvclctrls ...): all of them, as the IDE loads them }
    Pkgs := nil;
    for var F in Files do
    begin
      Pkg := InstallPackage(F);
      Pkgs := Pkgs + [Pkg];
      Check(Pkg.Flags and 1 <> 0, Format('round %d: %s is design-only (PACKAGEFLAGS)', [Pass, Pkg.FileName]),
        IntToStr(Pkg.Flags));
    end;
    Names := '';
    for R in Registered do
      Names := Names + R.Page + '/' + R.ComponentClass.ClassName + ' ';
    Check((FindRegistered('TButton') <> nil) and (FindRegistered('TDBGrid') <> nil),
      '  Register called through REGPROCS', Trim(Names));
    ButtonClass := FindRegistered('TButton');
    Check((ButtonClass <> nil) and (ButtonClass = TButton), '  registered class is the host''s TButton (one ui)');
    { each component made and freed: one whose unit counts on an initialization this host did not run fails here,
      not in every form check }
    var NotMade := '';
    for var I := 0 to High(Registered) do
      try
        Registered[I].ComponentClass.Create(nil).Free;
      except
        on E: Exception do
          NotMade := NotMade + Registered[I].ComponentClass.ClassName + ' (' + E.ClassName + ') ';
      end;
    Check(NotMade = '', '  every component can be made', NotMade);

    { a form open in the designer }
    Form := TForm.Create(nil);
    Designer := TSelectDesigner.Create;
    Counter := TClickCounter.Create;
    try
      TComponentAccess(Form).SetDesigning(True);
      Form.Caption := 'design';
      Button := TButton(ButtonClass.Create(Form));
      Button.Name := 'Button1';
      Button.Parent := Form;
      Button.SetBounds(40, 40, 120, 32);
      Button.Caption := '저장';
      Button.OnClick := Counter.Click;
      Check(csDesigning in Button.ComponentState, '  child created in design mode (csDesigning)');
      Form.Show;
      Form.Designer := Designer;
      ClickAt(Form, Button);
      Application.ProcessMessages;
      Check((Designer.Selected = Button) and (Counter.Clicks = 0),
        '  designer gets the click, OnClick does not run',
        Format('selected=%s clicks=%d messages=%d', [Pick(Assigned(Designer.Selected), 'Button1', 'nil'),
          Counter.Clicks, Designer.Messages]));
      Form.SaveScreenshot(ExtractFilePath(ParamStr(0)) + '..\out\lumidesign.bmp');
      Check(Designer.Overlays > 0, '  designer paints its overlay', IntToStr(Designer.Overlays) + ' times');
      Form.Designer := nil;
      ClickAt(Form, Button);
      Application.ProcessMessages;
      Check(Counter.Clicks = 1, '  without a designer the click reaches the button', IntToStr(Counter.Clicks));
    finally
      Form.Free;
      Designer.Free;
      Counter.Free;
    end;
    for var Index := High(Pkgs) downto 0 do
      UninstallPackage(Pkgs[Index]);
    Check(Length(Registered) = 0, '  unloaded, palette empty');
  end;
  Result := Failures = 0;
end;

{ shot: the forms drawn, by the request's order from --from }
function Shot: Boolean;
begin
  var First := 0;
  for var I := 2 to ParamCount do
    if ParamStr(I).StartsWith('--from=') then
      First := StrToInt(Copy(ParamStr(I), Length('--from=') + 1, MaxInt));
  if Length(FileArguments) <> 1 then
    raise Exception.Create('usage: lumidesign shot Request.json [--from=N]');
  PrepareForPictures;
  var Loaded := InstallAll;
  try
    Result := DrawFormPictures(FileArguments[0], First);
  finally
    UninstallAll(Loaded);
  end;
end;

{ packagecheck: the package's forms checked in this process, on the same Vcl.FormFile (the vcl package's) }
function PackageCheck: Boolean;
type
  TInstallProc = function(AInstall: BOOL; ACommandLine: PWideChar): HRESULT; stdcall;
begin
  if ParamCount < 3 then
    raise Exception.Create('usage: lumidesign packagecheck Package.fpl Report.json');
  var PackageFile := ExpandFileName(ParamStr(2));
  { its form files' file("...") values: beside the package, as beside a program }
  FormFileBaseDir := ExtractFilePath(PackageFile);
  { an ActiveX library has the platform's units in itself: it checks its own forms (Vcl.AxCtrls) }
  var IsPackage := SameText(ExtractFileExt(PackageFile), '.fpl');
  var Package := if IsPackage then LoadPackage(PackageFile) else LoadLibrary(PChar(PackageFile));
  if Package = 0 then
    RaiseLastOSError;
  try
    if IsPackage then
      Result := WriteFormCheck(ExpandFileName(ParamStr(3)))
    else
    begin
      var Install := TInstallProc(GetProcAddress(Package, 'DllInstall'));
      if not Assigned(Install) then
        raise Exception.Create('no DllInstall in ' + PackageFile);
      Result := Install(True, PChar('formcheck:' + ExpandFileName(ParamStr(3)))) = S_OK;
    end;
  finally
    if IsPackage then
      UnloadPackage(Package)
    else
      FreeLibrary(Package);
  end;
end;

{ reportcheck | reportshot File.lumireport ... [--out=folder] [--json]: DesignReportTool, which dclvclreport sets }
function ReportFiles(AShots: Boolean): Boolean;
begin
  PrepareForPictures;
  var Folder := '';
  if AShots then
  begin
    Folder := ExpandFileName(if OptionValue('out') <> '' then OptionValue('out') else '.');
    if not ForceDirectories(Folder) then
      raise Exception.Create('cannot make ' + Folder);
  end;
  var Loaded := InstallAll;
  var Findings := TStringList.Create;
  try
    if not Assigned(DesignReportTool) then
      raise Exception.Create('the report design package (dclvclreport) is not there: lumi lib');
    Result := True;
    for var FileName in FileArguments do
      Result := DesignReportTool(ExpandFileName(FileName), Folder, Findings) and Result;
    if JsonOut then
    begin
      var List := TJsonArray.Create;
      for var Line in Findings do
        List.Add(Line);
      WriteLn(JsonText(JsonObjectOf(['ok', Result, 'command', (if AShots then 'reportshot' else 'reportcheck'), 'findings', List])));
    end
    else
    begin
      for var Line in Findings do
        WriteLn(Line);
      WriteLn(Pick(Result, 'ok', 'FAILED'));
    end;
  finally
    Findings.Free;
    UninstallAll(Loaded);
  end;
end;

var
  Command: string;
  I: Integer;
  Ok: Boolean;
begin
  SetConsoleOutputCP(CP_UTF8);
  SetTextCodePage(Output, CP_UTF8);
  Command := LowerCase(ParamStr(1));
  for I := 2 to ParamCount do
    if ParamStr(I) = '--json' then
      JsonOut := True;
  Checks := TJsonArray.Create;
  Application.Initialize;
  { a check reads the form, not the data its connections lead to }
  DesignOpensData := False;
  try
    if Command = 'palette' then
      Ok := Palette
    else if Command = 'schema' then
      Ok := Schema
    else if Command = 'formcheck' then
      Ok := FormCheck
    else if (Command = 'formlayout') or (Command = 'formshot') then
      Ok := FormLayout(Command = 'formshot')
    else if Command = 'fmt' then
      Ok := Fmt
    else if (Command = 'reportcheck') or (Command = 'reportshot') then
      Ok := ReportFiles(Command = 'reportshot')
    else if Command = 'packagecheck' then
      Ok := PackageCheck
    else if Command = 'shot' then
      Ok := Shot
    else if Command = 'check' then
    begin
      Ok := CheckContract;
      if JsonOut then
        WriteLn(JsonText(JsonObjectOf(['ok', Ok, 'command', 'check', 'checks', Checks.Clone])))
      else
        WriteLn('DESIGN_CHECK ', Pick(Ok, 'OK', 'FAIL'), ' failures=', Failures);
    end
    else
    begin
      WriteLn('usage: lumidesign palette|check [--json] | schema [Class ...] | formcheck File.form ... [--json] | ' +
        'formlayout File.form ... [--json] | fmt File.form ... [--write | --check] | packagecheck Package.fpl Report.json | shot Request.json [--from=N]');
      Halt(2);
    end;
  except
    on E: Exception do
    begin
      WriteLn('lumidesign: ', E.ClassName, ': ', E.Message);
      Halt(1);
    end;
  end;
  if Ok then Halt(0) else Halt(1);
end.
