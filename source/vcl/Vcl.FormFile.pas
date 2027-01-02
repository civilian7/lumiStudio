unit Vcl.FormFile;

(* Declarative form files (.form): UTF-8 text in the platform's own syntax
  (docs\design\form-file-modernization.md), one property per line, blocks in
  braces:

    format 1

    form CustomerForm: TCustomerForm {
      Caption = "고객 관리"
      Bounds = (0, 0, 800, 600)
      Grid: TGrid {
        Align = alClient
        DataSource = Customers
      }
      SaveButton: TButton {
        Caption = "저장"
        OnClick = SaveClick
      }
    }

  Values: "text" (escapes \" \\ \n \t \u{AC00}; """ blocks span lines),
  numbers, true / false, names (an enumeration value, a component, an event
  handler - the property's type says which), [a, b] sets, (x, y) bundles
  (Bounds, ClientSize), { Name = value } nested objects, [ { .. } { .. } ]
  collections, Margins.Left = 4 paths. // and /* */ are comments.

  The same parser serves two purposes:
  - load: applied to a form instance through RTTI when the form is created;
  - check: validated against class RTTI at build time, without creating
    anything. Every problem the loader would hit at run time - unknown class,
    property, enum value, event handler or component reference - is reported
    as a diagnostic with file, line, column and a stable code, so the build
    fails instead of the running application.

  This unit is what a running program needs (read, find, apply). Vcl.FormFile.Check checks every form and writes
  the schema (--formcheck: lumi build links it); Vcl.FormFile.Design writes a form back (the designer's save) and
  holds the palette's icons and descriptions (design time). *)

interface

uses
  SysUtils, Classes, TypInfo, System.FormText;

type
  { the parser and its diagnostics are the rtl's (System.FormText): lumi reads form files without the VCL }
  TFormDiagnostic = System.FormText.TFormDiagnostic;
  TFormDiagnostics = System.FormText.TFormDiagnostics;

  EFormFileError = class(Exception);

{ The form classes of a program or a package: the unit lumi build makes from the project's form files calls it
  (Delphi's RegisterClasses). Each is found by its name (FindClass, a frame a form file places) and --formcheck
  checks it. A form's text is its unit's $R *.form: the resource named as its class, in its class's module. }
procedure RegisterForms(const AClasses: array of TPersistentClass);
type
  { fills an object from a file's bytes; AName is the name the form file gave (its extension tells the kind) }
  TFileValueLoader = procedure(AObject: TObject; const ABytes: TBytes; const AName: string);

{ A class file("...") fills besides a text, a string list and the platform's picture: a property of the class (or of
  one from it) takes file("..."), and the loader fills its object. Vcl.Graphics registers Delphi's TPicture. }
procedure RegisterFileValueClass(AClass: TClass; ALoader: TFileValueLoader);
{ A form's text given here, not by a resource (tests, a form made in code); AFileName is what diagnostics name }
procedure RegisterFormText(AClass: TClass; const AText, AFileName: string);
var
  { --formcheck, answered before the program makes its first form or asks something: Vcl.FormFile.Check sets it - lumi
    build links that unit into a program with forms. The program ends in it when the check runs; False: not
    asked for }
  RunFormCheck: function: Boolean;
{ RunFormCheck, once; where a program would make a form, a data module or a frame, show one or a message box }
procedure AnswerFormCheck;
{ Apply the registered definition of AForm's class, if there is one. AForm and what the file makes are csLoading
  meanwhile; then each one's Loaded runs, AForm's first, a child's before its parent's (Delphi's order). A frame a form
  file places is told with that form. }
procedure LoadRegisteredForm(AForm: TComponent);
{ AClass's descendants are placed on forms and read a form file of their own in their constructor (frames) }
procedure RegisterFrameBase(AClass: TClass);
{ AClass or a class it comes from has a form file }
function HasFormFile(AClass: TClass): Boolean;
{ A form file is setting AComponent's properties just now. csLoading says so of a component the file makes; one of a
  base form has been loaded by the time the form that extends it changes it, and has csLoading no more. }
function IsSetByFormFile(AComponent: TComponent): Boolean;
{ ... and the same file gives APath too ('TabBarHeight', 'TabOptions.BarHeight'), before or after the property just being
  set: for a property under two names, so that the order in the file does not decide }
function IsAlsoSetByFormFile(AComponent: TComponent; const APath: string): Boolean;
{ Check one definition text against RTTI (used by tests and tools). }
function CheckFormText(ARootClass: TClass; const AText, AFileName: string): TFormDiagnostics;
{ Where a form file's file("...") values are read, in the order looked: beside AModule - the module of the class whose
  form file it is, a package's own folder - then below FormFileBaseDir (the program's folder when empty), each in the
  form file's own folder; a form file named with a full path looks beside itself only. AModule 0: no module's folder. }
var
  FormFileBaseDir: string;
function FormFilePlaces(const AFormFileName, APath: string; AModule: HMODULE = 0): TArray<string>;
{ the first of FormFilePlaces that is there; the last one when none is }
function ResolveFormFile(const AFormFileName, APath: string; AModule: HMODULE = 0): string;

{ The syntax of a form file only, no class needed (converted files, editors). }
function CheckFormSyntax(const AText, AFileName: string): TFormDiagnostics;
{ Register component classes usable in form files. }
{ ACategory: the palette page they go on (Delphi's RegisterComponents('Standard', ...)); '' none }
procedure RegisterFormClasses(const AClasses: array of TPersistentClass; const ACategory: string = '');
{ The classes RegisterFormClasses registered, in that order (a component palette). }
function RegisteredFormClasses: TArray<TPersistentClass>;
{ the palette page a class was registered on ('' none) }
function FormClassCategory(AClass: TClass): string;
{ a file $embedstr gave (its bytes, one character each) as text: UTF-8, without a BOM }
function DecodeEmbedded(const AEmbedded: string): string;
{ ---- the engine, for Vcl.FormFile.Check and Vcl.FormFile.Design (not for applications) ---- }

const
  { the form file format this parser reads (the file's first line: format 1) }
  FormFormatVersion = System.FormText.FormFormatVersion;

type
  { a form's text: a resource found for its class, or given (RegisterFormText) }
  TFormFileDef = class
    FormClass: TClass;
    Text, FileName: string;
  end;

type
  { a component a form file declares in another module than the one being edited: "Module.Name", its class }
  TFormModuleMember = record
    Reference: string;
    ComponentClass: TClass;
  end;

  { a designer's references into other modules (DataSource = DataModule1.DataSource1): kept as the names the file
    says, nothing linked - the other module need not be open, and closing it loses nothing }
  TFormExternalRefs = class(TComponent)
  private
    FItems: array of record
      Instance, Root: TObject;
      PropName, Target: string;
    end;
    procedure Remove(AIndex: Integer);
    function IndexOf(AInstance: TObject; const APropName: string): Integer;
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    { '' none }
    function Value(AInstance: TObject; const APropName: string): string;
    { ATarget '' removes it. ARoot: the form AInstance is on (what a collection item's entry goes with) }
    procedure Put(AInstance: TObject; ARoot: TComponent; const APropName, ATarget: string);
    { what is on AFrom goes to ATo (pasted components) }
    procedure MoveRoot(AFrom, ATo: TComponent);
  end;

function FormExternalRefs: TFormExternalRefs;

type
  { a container that works out places or sizes a form file would otherwise hold: asked while one is written }
  IFormFileLayout = interface
    ['{D1A6C0F3-7B25-4C9E-96E8-2F40B8A5713D}']
    { AProperty of AComponent - itself, or the form it is on - follows from its content: not written }
    function LayoutDecides(AComponent: TComponent; const AProperty: string): Boolean;
  end;

{ The children of an AClass get their place and size from it (TFieldPanel, TFieldBox): a form file that says one is
  warned about (LUMI1022), a designer does not write it. }
procedure RegisterFormLayoutClass(AClass: TClass);
function IsFormLayoutClass(AClass: TClass): Boolean;
{ AProperty (of a form file: Bounds too) is a child's place or size }
function IsPlaceProperty(const AProperty: string): Boolean;

var
  { set by a designer: the components of other modules AEdited may refer to }
  FormModuleMembers: function(AEdited: TComponent): TArray<TFormModuleMember>;

  { Set by a designer: the module AModuleName that AEdited may refer to, loaded for the time of AUse and freed after
    it (its components designing: a data set reads its fields, a relative database file is found). AUse is not called
    when there is no such module. The module's own form file is not changed }
  FormModuleUse: procedure(AEdited: TComponent; const AModuleName: string; AUse: TProc<TComponent>);

{ the root's name in a form file's text and its components as name=type }
procedure ParseFormMembers(const AText: string; out ARootName: string; AList: TStringList);

{ AClass's form text (its resource is read the first time), nil none }
function FindFormDef(AClass: TClass): TFormFileDef;
{ every form RegisterForms and RegisterFormText named, their texts read }
function RegisteredFormDefs: TArray<TFormFileDef>;
{ AText checked against ARootClass and applied to ARoot (nil: checked only); its diagnostics }
function WalkFormText(ARootClass: TClass; ARoot: TComponent; const AText, AFileName: string): TFormDiagnostics; overload;
{ AWarnings: what is told but keeps no form from loading }
function WalkFormText(ARootClass: TClass; ARoot: TComponent; const AText, AFileName: string;
  out AWarnings: TFormDiagnostics): TFormDiagnostics; overload;
{ the class a form file of ARootClass names: the type of one of its published fields, else a registered one }
function FormComponentClass(ARootClass: TClass; const AName: string): TClass;
{ the published component fields of AClass and its ancestors: name=class }
procedure AddPublishedComponentFields(AClass: TClass; AList: TStringList);
{ an event's owner in the design's table: a component's name (Button1.OnClick), a collection item's path
  (Popup1.Items[0].OnClick - SC's menu items); '' none }
function DesignEventPath(AInstance: TObject): string;
{ the class a form file's header names and its extends ('' none), and the file's syntax errors }
function ParseFormHeader(const AText, AFileName: string; out AClassName, ABaseClassName: string): TFormDiagnostics;
{ the form file sets AName (or a part of it: Padding.Left) of the form itself }
function FormFileSetsRoot(const AText, AName: string): Boolean;
{ the names of the components a form file declares, nested ones too }
function FormFileComponentNames(const AText: string): TStringArray;
function FormFileJsonEscape(const AText: string): string;

threadvar
  { a designer's load or save (Vcl.FormFile.Design's TDesignedForm): no class check, events go to FormDesignEvents }
  FormDesignActive: Boolean;
  FormDesignEvents: TStringList;
  { a designer's paste: the form pasted into. A name the text has no component for is one of that form's; when it has
    none either (or one of another class) the reference is left out and named in FormDroppedRefs, no error }
  FormPasteRoot: TComponent;
  FormDroppedRefs: TArray<string>;
  { while a prototype is made: LoadRegisteredForm applies nothing (the writer applies the base forms itself) }
  FormMakingPrototype: Boolean;
  { while a form file is written (SaveFormFile): a form's Visible is what it was set to, not whether it is shown now }
  FormFileSaving: Boolean;

{ APointer is inside AModule's image (or in memory no longer committed): what a package going takes with it - the
  registries' module unload procs ask (form classes, component and property editors) }
function InModule(APointer: Pointer; AModule: HMODULE): Boolean;

{ where the children of AContainer in a form file go: the container itself, or the part of it that holds them (a
  TContentPanel's Content), as Delphi's reader asks GetChildParent }
function FormChildParent(AContainer: TComponent): TComponent;
{ the component of ARoot whose block in the form file AComponent is in: the other way of FormChildParent }
function FormParentOf(AComponent, ARoot: TComponent): TComponent;

{ the item class of a component's collection property: from a component made for it and freed (nil: none, or
  the class is no component) }
function CollectionItemClass(AClass: TClass; AInfo: PPropInfo): TCollectionItemClass;

implementation

uses
  Vcl.Base.Graphics, Win32.System.Memory, Win32.System.LibraryLoader, System.Lang, System.PropertyChecks, System.TypInfoExt;

type
  TFileValueClass = record
    ValueClass: TClass;
    Loader: TFileValueLoader;
  end;

var
  FileValueClasses: array of TFileValueClass;

function FileValueLoaderOf(AClass: TClass): TFileValueLoader;
begin
  Result := nil;
  if AClass = nil then
    Exit;
  for var I := 0 to High(FileValueClasses) do
    if AClass.InheritsFrom(FileValueClasses[I].ValueClass) then
      Exit(FileValueClasses[I].Loader);
end;

{ one parameter as it is compared and shown: "var Key: Word" }
function ParamText(AFlags: TParamFlags; const AName: string; AType: PPTypeInfo): string;
begin
  var TypeName := if (AType <> nil) and (AType^ <> nil) then string(AType^^.Name) else '';
  { the RTTI's names of Integer and Cardinal }
  if SameText(TypeName, 'LongInt') then
    TypeName := 'Integer'
  else if SameText(TypeName, 'LongWord') then
    TypeName := 'Cardinal';
  if pfArray in AFlags then
    TypeName := 'array of ' + TypeName;
  Result := (if pfVar in AFlags then 'var ' else if pfOut in AFlags then 'out ' else
    if AFlags * [pfConst, pfConstRef] <> [] then 'const ' else '') + AName + (if TypeName <> '' then ': ' + TypeName else '');
end;

{ Does the published method at ACode take the parameters the event type AEvent calls it with? A handler with
  others would read them wrongly (X, Y: Single for Integers), and nothing else tells. AWanted, AGiven: both
  parameter lists. A method without RTTI of its parameters is taken as fitting. }
function HandlerFits(AClass: TClass; ACode: Pointer; AEvent: PTypeInfo; out AWanted, AGiven: string): Boolean;
const
  HiddenFlags = [pfHidden, pfHigh, pfSelf, pfVmt, pfResult];
begin
  Result := True;
  AWanted := '';
  AGiven := '';
  var Methods: PExtendedMethodInfoTable := nil;
  var MethodCount := GetPublishedMethodList(AClass, Methods);
  if MethodCount <= 0 then
    Exit;
  try
    var Handler: PVmtMethodExEntry := nil;
    for var I := 0 to MethodCount - 1 do
      if Methods^[I]^.CodeAddress = ACode then
      begin
        Handler := Methods^[I];
        Break;
      end;
    if Handler = nil then
      Exit;

    var GivenTypes: TStringArray := nil;
    for var I := 0 to Integer(Handler^.ParamCount) - 1 do
    begin
      var Param := Handler^.Param[I];
      if Param^.Flags * HiddenFlags <> [] then
        Continue;
      GivenTypes := GivenTypes + [ParamText(Param^.Flags, '', Param^.ParamType)];
      AGiven := AGiven + (if AGiven <> '' then '; ' else '') + ParamText(Param^.Flags, string(Param^.Name), Param^.ParamType);
    end;

    { the event type: its parameters, the result's type, the calling convention, then the parameters' types }
    var Data := GetTypeData(AEvent);
    var At := PByte(@Data^.ParamList[0]);
    for var I := 1 to Data^.ParamCount do
    begin
      Inc(At, SizeOf(TParamFlags));
      Inc(At, At^ + 1);
      Inc(At, At^ + 1);
    end;
    var IsFunction := Data^.MethodKind in [mkFunction, mkClassFunction];
    if IsFunction then
    begin
      Inc(At, At^ + 1);
      Inc(At, SizeOf(PPTypeInfo));
    end;
    Inc(At, SizeOf(TCallConv));
    var Types := PPointer(At);

    var WantedTypes: TStringArray := nil;
    At := PByte(@Data^.ParamList[0]);
    for var I := 1 to Data^.ParamCount do
    begin
      var Flags := TParamFlags(Pointer(At)^);
      Inc(At, SizeOf(TParamFlags));
      var ParamName := string(PShortString(At)^);
      Inc(At, At^ + 1);
      Inc(At, At^ + 1);
      var ParamType := PPTypeInfo(Types^);
      Inc(Types);
      if Flags * HiddenFlags <> [] then
        Continue;
      WantedTypes := WantedTypes + [ParamText(Flags, '', ParamType)];
      AWanted := AWanted + (if AWanted <> '' then '; ' else '') + ParamText(Flags, ParamName, ParamType);
    end;

    AWanted := '(' + AWanted + ')';
    AGiven := '(' + AGiven + ')';
    Result := (Length(GivenTypes) = Length(WantedTypes)) and (IsFunction = (Handler^.Kind in [mkFunction, mkClassFunction]));
    for var I := 0 to High(WantedTypes) do
      Result := Result and SameText(GivenTypes[I], WantedTypes[I]);
  finally
    FreeMem(Methods);
  end;
end;

{ an event's owner in the design's table: a component's name (Button1.OnClick), a collection item's path
  (Popup1.Items[0].OnClick - SC's menu items); '' none }
function DesignEventPath(AInstance: TObject): string;
begin
  Result := '';
  if AInstance is TComponent then
    Result := TComponent(AInstance).Name
  else if AInstance is TCollectionItem then
    Result := TCollectionItem(AInstance).GetNamePath;
end;

var
  GLayoutClasses: TArray<TClass>;

function IsFormLayoutClass(AClass: TClass): Boolean;
begin
  Result := False;
  if Assigned(AClass) then
    for var LayoutClass in GLayoutClasses do
      if AClass.InheritsFrom(LayoutClass) then
        Exit(True);
end;

procedure RegisterFormLayoutClass(AClass: TClass);
begin
  if not IsFormLayoutClass(AClass) then
    GLayoutClasses := GLayoutClasses + [AClass];
end;

function IsPlaceProperty(const AProperty: string): Boolean;
begin
  Result := False;
  for var Name in ['Bounds', 'Left', 'Top', 'Width', 'Height', 'Align'] do
    if SameText(AProperty, Name) then
      Exit(True);
end;

type
  { reaches TComponent.SetParentComponent and GetChildParent (protected) }
  TComponentAccess = class(TComponent);

  TFixup = record
    Instance: TObject;
    Prop: PPropInfo;
    Target: string;
    { the component itself, when it is not on the form read (FormPasteRoot's) }
    Outside: TComponent;
    Line, Col: Integer;
  end;

var
  GDefs: TList;
  { the classes RegisterForms registered, in that order }
  GForms: TList;

type
  { a running program's references into other modules: made when the other module is there (whichever is created
    first), set to nil when it goes }
  TFormLinks = class(TComponent)
  private
    FRoots: array of TComponent;
    FPending: array of record
      Instance: TObject;
      Root: TComponent;
      Prop: PPropInfo;
      ModuleName, TargetName: string;
    end;
    FLinked: array of record
      Instance, Target: TComponent;
      Prop: PPropInfo;
    end;
    procedure RemovePending(AIndex: Integer);
    procedure RemoveLinked(AIndex: Integer);
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    procedure Wait(AInstance: TObject; ARoot: TComponent; AProp: PPropInfo; const AReference: string);
    { the reference is cleared by a derived form: it waits no more }
    procedure Forget(AInstance: TObject; AProp: PPropInfo);
    { ARoot's form file is applied: it can be referred to, and what waits is linked }
    procedure Loaded(ARoot: TComponent);
  end;

var
  GFrameBases: TArray<TClass>;
  GLinks: TFormLinks;

threadvar
  { what a frame just made has, the frame first: the form that places it tells them Loaded (TWalker.MakeFrame) }
  GFrameParts: TArray<TComponent>;

var
  GExternalRefs: TFormExternalRefs;

procedure AddFormComponents(AClass: TClass; AList: TStringList); forward;

function FormExternalRefs: TFormExternalRefs;
begin
  if GExternalRefs = nil then
    GExternalRefs := TFormExternalRefs.Create(nil);
  Result := GExternalRefs;
end;

function TFormExternalRefs.IndexOf(AInstance: TObject; const APropName: string): Integer;
begin
  for var I := 0 to High(FItems) do
    if (FItems[I].Instance = AInstance) and SameText(FItems[I].PropName, APropName) then
      Exit(I);
  Result := -1;
end;

procedure TFormExternalRefs.Remove(AIndex: Integer);
begin
  FItems[AIndex] := FItems[High(FItems)];
  SetLength(FItems, Length(FItems) - 1);
end;

procedure TFormExternalRefs.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited Notification(AComponent, AOperation);
  if AOperation <> opRemove then
    Exit;
  for var I := High(FItems) downto 0 do
    if (FItems[I].Instance = AComponent) or (FItems[I].Root = AComponent) then
      Remove(I);
end;

procedure TFormExternalRefs.MoveRoot(AFrom, ATo: TComponent);
begin
  for var I := 0 to High(FItems) do
    if FItems[I].Root = AFrom then
    begin
      FItems[I].Root := ATo;
      ATo.FreeNotification(Self);
    end;
end;

function TFormExternalRefs.Value(AInstance: TObject; const APropName: string): string;
begin
  var Found := IndexOf(AInstance, APropName);
  Result := if Found >= 0 then FItems[Found].Target else '';
end;

procedure TFormExternalRefs.Put(AInstance: TObject; ARoot: TComponent; const APropName, ATarget: string);
begin
  var Found := IndexOf(AInstance, APropName);
  if ATarget = '' then
  begin
    if Found >= 0 then
      Remove(Found);
    Exit;
  end;
  if Found < 0 then
  begin
    Found := Length(FItems);
    SetLength(FItems, Found + 1);
    FItems[Found].Instance := AInstance;
    FItems[Found].Root := ARoot;
    FItems[Found].PropName := APropName;
    if AInstance is TComponent then
      TComponent(AInstance).FreeNotification(Self);
    if Assigned(ARoot) then
      ARoot.FreeNotification(Self);
  end;
  FItems[Found].Target := ATarget;
end;

procedure TFormLinks.RemovePending(AIndex: Integer);
begin
  FPending[AIndex] := FPending[High(FPending)];
  SetLength(FPending, Length(FPending) - 1);
end;

procedure TFormLinks.RemoveLinked(AIndex: Integer);
begin
  FLinked[AIndex] := FLinked[High(FLinked)];
  SetLength(FLinked, Length(FLinked) - 1);
end;

procedure TFormLinks.Wait(AInstance: TObject; ARoot: TComponent; AProp: PPropInfo; const AReference: string);
begin
  var Count := Length(FPending);
  SetLength(FPending, Count + 1);
  var Dot := Pos('.', AReference);
  FPending[Count].Instance := AInstance;
  FPending[Count].Root := ARoot;
  FPending[Count].Prop := AProp;
  FPending[Count].ModuleName := Copy(AReference, 1, Dot - 1);
  FPending[Count].TargetName := Copy(AReference, Dot + 1, MaxInt);
  ARoot.FreeNotification(Self);
  if AInstance is TComponent then
    TComponent(AInstance).FreeNotification(Self);
end;

procedure TFormLinks.Forget(AInstance: TObject; AProp: PPropInfo);
begin
  for var I := High(FPending) downto 0 do
    if (FPending[I].Instance = AInstance) and (FPending[I].Prop^.Name = AProp^.Name) then
      RemovePending(I);
end;

procedure TFormLinks.Loaded(ARoot: TComponent);
begin
  var Known := False;
  for var Root in FRoots do
    Known := Known or (Root = ARoot);
  if not Known then
  begin
    FRoots := FRoots + [ARoot];
    ARoot.FreeNotification(Self);
  end;
  for var I := High(FPending) downto 0 do
  begin
    { a property's setter may make another form: the list is shorter or longer then }
    if I > High(FPending) then
      Continue;
    var Wanted := FPending[I];
    var Module: TComponent := nil;
    for var Root in FRoots do
      if (Module = nil) and SameText(Root.Name, Wanted.ModuleName) then
        Module := Root;
    var Target := if Assigned(Module) then Module.FindComponent(Wanted.TargetName) else nil;
    if (Target = nil) or not Target.InheritsFrom(GetTypeData(Wanted.Prop^.PropType)^.ClassType) then
      Continue;
    RemovePending(I);
    SetObjectProp(Wanted.Instance, Wanted.Prop, Target);
    if Wanted.Instance is TComponent then
    begin
      var Count := Length(FLinked);
      SetLength(FLinked, Count + 1);
      FLinked[Count].Instance := TComponent(Wanted.Instance);
      FLinked[Count].Target := Target;
      FLinked[Count].Prop := Wanted.Prop;
      Target.FreeNotification(Self);
    end;
  end;
end;

procedure TFormLinks.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited Notification(AComponent, AOperation);
  if AOperation <> opRemove then
    Exit;
  for var I := High(FRoots) downto 0 do
    if FRoots[I] = AComponent then
      Delete(FRoots, I, 1);
  for var I := High(FPending) downto 0 do
    if (FPending[I].Instance = AComponent) or (FPending[I].Root = AComponent) then
      RemovePending(I);
  for var I := High(FLinked) downto 0 do
  begin
    if I > High(FLinked) then
      Continue;
    var Link := FLinked[I];
    if Link.Instance = AComponent then
      RemoveLinked(I)
    else if Link.Target = AComponent then
    begin
      RemoveLinked(I);
      { the module went before the form that used it }
      if not (csDestroying in Link.Instance.ComponentState) and (GetObjectProp(Link.Instance, Link.Prop) = AComponent) then
        SetObjectProp(Link.Instance, Link.Prop, nil);
    end;
  end;
end;

{ the check's: what is wrong with "Module.Name" for a property of AWanted among the program's forms ('' nothing) }
function ExternalReferenceProblem(const AReference: string; AWanted: TClass): string;
begin
  var Dot := Pos('.', AReference);
  var ModuleName := Copy(AReference, 1, Dot - 1);
  var TargetName := Copy(AReference, Dot + 1, MaxInt);
  for var Def in RegisteredFormDefs do
  begin
    var Members := TStringList.Create;
    try
      Members.CaseSensitive := False;
      var RootName := '';
      ParseFormMembers(Def.Text, RootName, Members);
      if not SameText(RootName, ModuleName) then
        Continue;
      { an inherited form's: its ancestors' components too }
      AddFormComponents(Def.FormClass, Members);
      var Found := Members.IndexOfName(TargetName);
      if Found < 0 then
        Exit(Format('%s has no component named "%s"', [ModuleName, TargetName]));
      var FoundClass := GetClass(Members.ValueFromIndex[Found]);
      if Assigned(FoundClass) and not FoundClass.InheritsFrom(AWanted) then
        Exit(Format('%s is a %s, not a %s', [AReference, string(FoundClass.ClassName), string(AWanted.ClassName)]));
      Exit('');
    finally
      Members.Free;
    end;
  end;
  Result := Format('no form or data module named "%s"', [ModuleName]);
end;

function FormFileJsonEscape(const AText: string): string;
begin
  Result := System.FormText.FormFileJsonEscape(AText);
end;

{ ---- checking and applying ---- }

type
  TWalker = class
    Parser: TFormTextParser;
    Apply: Boolean;
    Root: TComponent;
    RootClass: TClass;
    { the module of the class whose form file is walked (RootClass may be a descendant in another one): its file("...")
      values are beside it }
    FileModule: HMODULE;
    Names: TStringList;
    { the base forms' components: name=type, for inherited blocks }
    BaseComponents: TStringList;
    Fixups: array of TFixup;
    { the components made from the file, in order: csLoading while their properties are read, Loaded at the end
      (as Delphi's reader: a data set's Active waits for its field definitions, a timer's Enabled for its interval) }
    Created: TArray<TComponent>;
    { told without keeping the form from loading (CheckPlaces) }
    Warnings: TFormDiagnostics;
    procedure Error(ALine, ACol: Integer; const ACode, AMsg: string);
    { the class a form file names: a registered one, else (Delphi's reader) the type of one of the form class's
      published fields - a component whose unit registers nothing is placed on a form all the same }
    function ClassNamed(const AName: string): TClass;
    procedure CollectNames(ANode: TFormObjNode);
    { the new components of ANode's tree: name=type }
    procedure AddComponents(ANode: TFormObjNode; AList: TStringList);
    { an error at the component's own line (the root's when not found) }
    procedure ErrorAt(ARootNode: TFormObjNode; const AName, ACode, AMsg: string);
    procedure WalkProp(AClass: TClass; AInstance: TObject; AProp: TFormPropNode; const AName: string);
    procedure WalkProps(AClass: TClass; AInstance: TObject; AProps: TList);
    { AParentClass: what the children of ANode are put into }
    procedure WalkComponent(AInstance: TComponent; ANode: TFormObjNode; AClass: TClass);
    function MakeFrame(AClass: TComponentClass): TComponent;
    procedure WalkChildren(AParentInstance: TComponent; ANode: TFormObjNode; AParentClass: TClass);
    procedure CheckPlaces(AChild: TFormObjNode; AParentClass: TClass);
    procedure ResolveFixups;
  end;

{ the value of a name as the type declares it, or -1. A form file is written with those names only: another name of a
  value (csDropDownList, see RegisterEnumAliases) is refused and ARealName tells the one to write }
function RealEnumValue(AType: PTypeInfo; const AName: string; out ARealName: string): Integer;
begin
  ARealName := '';
  Result := GetEnumValue(AType, AName);
  if Result < 0 then
    Exit;
  var Declared := GetEnumName(AType, Result);
  if not SameText(Declared, AName) then
  begin
    ARealName := Declared;
    Result := -1;
  end;
end;

procedure TWalker.Error(ALine, ACol: Integer; const ACode, AMsg: string);
begin
  Parser.Error(ALine, ACol, ACode, AMsg);
end;

function TWalker.ClassNamed(const AName: string): TClass;
begin
  Result := FormComponentClass(RootClass, AName);
end;

function FormComponentClass(ARootClass: TClass; const AName: string): TClass;
begin
  { the form's own field types first: a class its unit extends under the same name (an interposer) is what its fields
    are declared as - the registered class of that name is its ancestor }
  Result := nil;
  var Current := ARootClass;
  while Assigned(Current) and (Current <> TComponent) do
  begin
    var Table := PVmtFieldTable(PVmt(Current)^.vFieldTable);
    if Assigned(Table) and Assigned(Table^.ClassTab) then
      for var I := 0 to Table^.ClassTab^.Count - 1 do
      begin
        var FieldClass := TClass(Pointer(Table^.ClassTab^.ClassRef[I])^);
        if SameText(string(FieldClass.ClassName), AName) then
          Exit(FieldClass);
      end;
    Current := Current.ClassParent;
  end;
  Result := GetClass(AName);
end;

procedure TWalker.CollectNames(ANode: TFormObjNode);
begin
  for var Index := 0 to ANode.Children.Count - 1 do
  begin
    var Child := TFormObjNode(ANode.Children[Index]);
    { an inherited block names a base form's component, not a new one }
    if not Child.IsInherited then
      if Names.IndexOf(Child.Name) >= 0 then
        Error(Child.Line, Child.Col, 'LUMI1007', 'duplicate component name "' + Child.Name + '"')
      else
        Names.Add(Child.Name);
    CollectNames(Child);
  end;
end;

procedure TWalker.AddComponents(ANode: TFormObjNode; AList: TStringList);
begin
  for var Index := 0 to ANode.Children.Count - 1 do
  begin
    var Child := TFormObjNode(ANode.Children[Index]);
    if not Child.IsInherited then
      AList.Values[Child.Name] := Child.TypeName;
    AddComponents(Child, AList);
  end;
end;

procedure TWalker.ErrorAt(ARootNode: TFormObjNode; const AName, ACode, AMsg: string);

  function Find(ANode: TFormObjNode): TFormObjNode;
  begin
    for var Index := 0 to ANode.Children.Count - 1 do
    begin
      var Child := TFormObjNode(ANode.Children[Index]);
      if SameText(Child.Name, AName) and not Child.IsInherited then
        Exit(Child);
      Result := Find(Child);
      if Assigned(Result) then
        Exit;
    end;
    Result := nil;
  end;

begin
  var Found := Find(ARootNode);
  if Assigned(Found) then
    Error(Found.Line, Found.Col, ACode, AMsg)
  else
    Error(ARootNode.Line, ARootNode.Col, ACode, AMsg);
end;

function KindName(AKind: TTypeKind): string;
begin
  Result := string(GetEnumName(TypeInfo(TTypeKind), Ord(AKind)));
end;

const
  ValueKindNames: array[TFormValueKind] of string = ('text', 'number', 'name', 'set', 'bundle', 'object', 'collection',
    'file');

{ the published properties a bundle value (x, y, ...) sets, in order }
function BundleProps(AClass: TClass; const AName: string): TArray<string>;
begin
  if SameText(AName, 'Bounds') then
    Result := ['Left', 'Top', 'Width', 'Height']
  else if SameText(AName, 'ClientSize') then
  begin
    if GetPropInfo(AClass, 'ClientWidth') <> nil then
      Result := ['ClientWidth', 'ClientHeight']
    else
      Result := ['Width', 'Height'];
  end
  else
    Result := nil;
end;

var
  { IsSetByFormFile; an object of a component's (its Font) leaves the component there }
  GComponentBeingSet: TComponent;
  { what the file gives it: TFormPropNode }
  GPropsBeingSet: TList;

function IsSetByFormFile(AComponent: TComponent): Boolean;
begin
  Result := Assigned(AComponent) and (AComponent = GComponentBeingSet);
end;

{ AProps has APath, written as a path (TabOptions.BarHeight = 40) or as a property inside its object's braces }
function HasPath(AProps: TList; const APath: string): Boolean;
begin
  Result := False;
  for var I := 0 to AProps.Count - 1 do
  begin
    var Node := TFormPropNode(AProps[I]);
    if SameText(Node.Name, APath) then
      Exit(True);
    if (Node.Kind = vkObject) and APath.StartsWith(Node.Name + '.', True) and
      HasPath(Node.Props, APath.Substring(Length(Node.Name) + 1)) then
      Exit(True);
  end;
end;

function IsAlsoSetByFormFile(AComponent: TComponent; const APath: string): Boolean;
begin
  Result := IsSetByFormFile(AComponent) and HasPath(GPropsBeingSet, APath);
end;

procedure TWalker.WalkProps(AClass: TClass; AInstance: TObject; AProps: TList);
begin
  { a setter may make another form }
  var Before := GComponentBeingSet;
  var PropsBefore := GPropsBeingSet;
  if AInstance is TComponent then
  begin
    GComponentBeingSet := TComponent(AInstance);
    GPropsBeingSet := AProps;
  end;
  try
    for var Index := 0 to AProps.Count - 1 do
    begin
      var Prop := TFormPropNode(AProps[Index]);
      WalkProp(AClass, AInstance, Prop, Prop.Name);
    end;
  finally
    GComponentBeingSet := Before;
    GPropsBeingSet := PropsBefore;
  end;
end;

function CollectionItemClass(AClass: TClass; AInfo: PPropInfo): TCollectionItemClass;
begin
  Result := nil;
  if not AClass.InheritsFrom(TComponent) then
    Exit;

  try
    var Probe := TComponentClass(AClass).Create(nil);
    try
      var Collection := GetObjectProp(Probe, AInfo);
      if Collection is TCollection then
        Result := TCollection(Collection).ItemClass;
    finally
      Probe.Free;
    end;
  except
    Result := nil;
  end;
end;

procedure TWalker.WalkProp(AClass: TClass; AInstance: TObject; AProp: TFormPropNode; const AName: string);
begin
  var Settings := DefaultFormatSettings;
  Settings.DecimalSeparator := '.';
  var Owner := AClass.ClassName;

  { Margins.Left = 4: the property of the object property }
  var Dot := Pos('.', AName);
  if Dot > 0 then
  begin
    var Head := Copy(AName, 1, Dot - 1);
    var HeadInfo := GetPropInfo(AClass, Head);
    if HeadInfo = nil then
    begin
      Error(AProp.Line, AProp.Col, 'LUMI1002', Format('%s has no published property "%s"', [Owner, Head]));
      Exit;
    end;
    if HeadInfo^.PropType^.Kind <> tkClass then
    begin
      Error(AProp.Line, AProp.Col, 'LUMI1003', Format('%s.%s is not an object: "%s" cannot be set',
        [Owner, Head, AName]));
      Exit;
    end;
    var SubInstance: TObject := nil;
    if Apply and Assigned(AInstance) then
      SubInstance := GetObjectProp(AInstance, HeadInfo);
    WalkProp(GetTypeData(HeadInfo^.PropType)^.ClassType, SubInstance, AProp, Copy(AName, Dot + 1, MaxInt));
    Exit;
  end;

  { a non-visual component's place on the design surface: DesignPosition = (x, y) (Delphi's DesignInfo) }
  if SameText(AName, 'DesignPosition') and AClass.InheritsFrom(TComponent) and (GetPropInfo(AClass, 'Left') = nil) then
  begin
    if (AProp.Kind <> vkTuple) or (AProp.Items.Count <> 2) then
    begin
      Error(AProp.Line, AProp.Col, 'LUMI1003', Format('%s.%s expects (x, y)', [Owner, AName]));
      Exit;
    end;
    var PlaceX := StrToIntDef(TFormPropNode(AProp.Items[0]).Value, 0);
    var PlaceY := StrToIntDef(TFormPropNode(AProp.Items[1]).Value, 0);
    if Apply and Assigned(AInstance) then
      TComponent(AInstance).DesignInfo := LongInt((PlaceY shl 16) or (PlaceX and $FFFF));
    Exit;
  end;

  { Bounds = (x, y, w, h), ClientSize = (w, h) }
  var Bundle := BundleProps(AClass, AName);
  if Assigned(Bundle) then
  begin
    if (AProp.Kind <> vkTuple) or (AProp.Items.Count <> Length(Bundle)) then
    begin
      Error(AProp.Line, AProp.Col, 'LUMI1003', Format('%s.%s expects (%s)', [Owner, AName,
        string.Join(', ', Bundle)]));
      Exit;
    end;
    for var Index := 0 to High(Bundle) do
      WalkProp(AClass, AInstance, TFormPropNode(AProp.Items[Index]), Bundle[Index]);
    Exit;
  end;

  var Info := GetPropInfo(AClass, AName);
  if Info = nil then
  begin
    Error(AProp.Line, AProp.Col, 'LUMI1002', Format('%s has no published property "%s"', [Owner, AName]));
    Exit;
  end;
  if AProp.Kind = vkFile then
  begin
    { file("..."): a text, a string list or a picture from a file beside the form }
    var FilePath := ResolveFormFile(Parser.FileName, AProp.Value, FileModule);
    var TargetClass: TClass := nil;
    if Info^.PropType^.Kind = tkClass then
      TargetClass := GetTypeData(Info^.PropType)^.ClassType;
    var IsText := Info^.PropType^.Kind in [tkSString, tkLString, tkAString, tkUString, tkWString];
    if not IsText and not (Assigned(TargetClass) and (TargetClass.InheritsFrom(TStrings) or TargetClass.InheritsFrom(TPicture) or
      Assigned(FileValueLoaderOf(TargetClass)))) then
      Error(AProp.Line, AProp.Col, 'LUMI1013', Format('%s.%s: file(...) fills a text, a string list or a picture, not a %s',
        [Owner, AName, KindName(Info^.PropType^.Kind)]))
    else if not FileExists(FilePath) then
      Error(AProp.Line, AProp.Col, 'LUMI1013', Format('%s.%s: no file "%s" (looked for %s)', [Owner, AName, AProp.Value,
        string.Join(' and ', FormFilePlaces(Parser.FileName, AProp.Value, FileModule))]))
    else if Apply and Assigned(AInstance) then
    begin
      var Stream := TFileStream.Create(FilePath, fmOpenRead or fmShareDenyWrite);
      var Bytes: TBytes;
      try
        SetLength(Bytes, Stream.Size);
        if Length(Bytes) > 0 then
          Stream.ReadBuffer(Bytes[0], Length(Bytes));
      finally
        Stream.Free;
      end;
      if TargetClass = nil then
      begin
        var Text := TEncoding.UTF8.GetString(Bytes);
        if Text.StartsWith(#$FEFF) then
          Text := Text.Substring(1);
        SetUnicodeStrProp(AInstance, Info, Text);
      end
      else if TargetClass.InheritsFrom(TPicture) then
        TPicture(GetObjectProp(AInstance, Info)).LoadFromBytes(Bytes, AProp.Value)
      else if Assigned(FileValueLoaderOf(TargetClass)) then
        FileValueLoaderOf(TargetClass)(GetObjectProp(AInstance, Info), Bytes, AProp.Value)
      else
        TStrings(GetObjectProp(AInstance, Info)).LoadFromFile(FilePath, TEncoding.UTF8);
    end;
    Exit;
  end;
  var TypeData := Info^.PropType;
  case TypeData^.Kind of
    tkInteger, tkInt64, tkQWord, tkChar, tkWChar:
      begin
        var IntValue: Int64;
        var Known := False;
        if (AProp.Kind = vkIdent) and (TypeData^.Kind = tkInteger) then
        begin
          { clRed, crHourGlass, HANGEUL_CHARSET: the names registered for the type (RegisterIntegerConsts) }
          var ValueOfName := FindIdentToInt(TypeData);
          if Assigned(ValueOfName) then
          begin
            var Named: Longint;
            if not ValueOfName(AProp.Value, Named) then
            begin
              Error(AProp.Line, AProp.Col, 'LUMI1004', Format('%s.%s: "%s" is not a name of %s, and not a number',
                [Owner, AName, AProp.Value, string(TypeData^.Name)]));
              Exit;
            end;
            { claRed is $FFFF0000: the value of an unsigned type and not a negative number }
            IntValue := if GetTypeData(TypeData)^.OrdType = otULong then Int64(Cardinal(Named)) else Named;
            Known := True;
          end;
        end;

        if not Known and ((AProp.Kind <> vkNumber) or not TryStrToInt64(AProp.Value, IntValue)) then
          Error(AProp.Line, AProp.Col, 'LUMI1003', Format('%s.%s expects an integer, got %s %s',
            [Owner, AName, ValueKindNames[AProp.Kind], AProp.Value]))
        else if Apply and Assigned(AInstance) then
          try
            SetInt64Prop(AInstance, Info, IntValue);
          except
            { a value the property refuses is told with its place in the file }
            on E: ERangeError do
              Error(AProp.Line, AProp.Col, 'LUMI1003', E.Message);
          end;
      end;
    tkFloat:
      begin
        var FloatValue: Double;
        if (AProp.Kind <> vkNumber) or not TryStrToFloat(AProp.Value, FloatValue, Settings) then
          Error(AProp.Line, AProp.Col, 'LUMI1003', Format('%s.%s expects a number, got %s %s',
            [Owner, AName, ValueKindNames[AProp.Kind], AProp.Value]))
        else if Apply and Assigned(AInstance) then
          TrySetFloatText(AInstance, Info, AProp.Value, Settings);
      end;
    tkBool:
      if (AProp.Kind <> vkIdent) or ((AProp.Value <> 'true') and (AProp.Value <> 'false')) then
        Error(AProp.Line, AProp.Col, 'LUMI1003', Format('%s.%s expects true or false, got %s%s',
          [Owner, AName, AProp.Value, if (AProp.Kind = vkIdent) and (SameText(AProp.Value, 'true') or
          SameText(AProp.Value, 'false')) then ': write it in lower case, ' + AProp.Value.ToLower else '']))
      else if Apply and Assigned(AInstance) then
        SetOrdProp(AInstance, Info, Ord(AProp.Value = 'true'));
    tkEnumeration:
      begin
        var EnumValue := -1;
        var RealName := '';
        if AProp.Kind = vkIdent then
          EnumValue := RealEnumValue(TypeData, AProp.Value, RealName);
        if EnumValue < 0 then
        begin
          var Count := GetEnumNameCount(TypeData);
          Error(AProp.Line, AProp.Col, 'LUMI1004', Format('%s.%s: "%s" is not a value of %s (%s .. %s)%s',
            [Owner, AName, AProp.Value, string(TypeData^.Name), GetEnumName(TypeData, 0),
             GetEnumName(TypeData, Count - 1), if RealName <> '' then ': write ' + RealName else '']));
        end
        else if Apply and Assigned(AInstance) then
          SetOrdProp(AInstance, Info, EnumValue);
      end;
    tkSet:
      begin
        var ElementType := GetTypeData(TypeData)^.CompType;
        var Mask: Int64 := 0;
        var Valid := AProp.Kind = vkSet;
        if not Valid then
          Error(AProp.Line, AProp.Col, 'LUMI1003', Format('%s.%s expects a set [..], got %s %s',
            [Owner, AName, ValueKindNames[AProp.Kind], AProp.Value]))
        else
          for var Index := 0 to AProp.Items.Count - 1 do
          begin
            var Element := TFormPropNode(AProp.Items[Index]);
            var RealName := '';
            var Ordinal := if Element.Kind = vkIdent then RealEnumValue(ElementType, Element.Value, RealName) else -1;
            if Ordinal < 0 then
            begin
              Error(Element.Line, Element.Col, 'LUMI1004', Format('%s.%s: "%s" is not a value of %s%s',
                [Owner, AName, Element.Value, string(ElementType^.Name),
                 if RealName <> '' then ': write ' + RealName else '']));
              Valid := False;
            end
            else
              Mask := Mask or (Int64(1) shl Ordinal);
          end;
        if Valid and Apply and Assigned(AInstance) then
          SetOrdProp(AInstance, Info, Mask);
      end;
    tkSString, tkLString, tkAString, tkUString, tkWString:
      if (AProp.Kind = vkIdent) and Assigned(FindIdentToString(TypeData)) then
      begin
        { Driver = dbPostgreSQL: a name registered for the type (RegisterStringConsts) }
        var TextOfName := FindIdentToString(TypeData);
        var Named := '';
        if not TextOfName(AProp.Value, Named) then
          Error(AProp.Line, AProp.Col, 'LUMI1004', Format('%s.%s: "%s" is not a name of %s, and not a quoted text',
            [Owner, AName, AProp.Value, string(TypeData^.Name)]))
        else if Apply and Assigned(AInstance) then
          SetUnicodeStrProp(AInstance, Info, Named);
      end
      else if AProp.Kind <> vkString then
        Error(AProp.Line, AProp.Col, 'LUMI1003', Format('%s.%s expects a quoted text, got %s %s',
          [Owner, AName, ValueKindNames[AProp.Kind], AProp.Value]))
      else if Apply and Assigned(AInstance) then
        SetUnicodeStrProp(AInstance, Info, AProp.Value);
    tkMethod:
      if (AProp.Kind = vkIdent) and SameText(AProp.Value, 'nil') then
      begin
        { no handler: the base form's is let go of }
        if FormDesignActive then
        begin
          if Assigned(FormDesignEvents) and (DesignEventPath(AInstance) <> '') then
            FormDesignEvents.Values[DesignEventPath(AInstance) + '.' + AName] := '';
        end
        else if Apply and Assigned(AInstance) then
        begin
          var NoMethod := Default(TMethod);
          SetMethodProp(AInstance, Info, NoMethod);
        end;
      end
      else if FormDesignActive then
      begin
        { design: the handler's name is kept, nothing runs }
        if AProp.Kind <> vkIdent then
          Error(AProp.Line, AProp.Col, 'LUMI1005', Format('%s.%s: a handler is a method name', [Owner, AName]))
        else if Assigned(FormDesignEvents) and (DesignEventPath(AInstance) <> '') then
          FormDesignEvents.Values[DesignEventPath(AInstance) + '.' + AName] := AProp.Value;
      end
      else
      begin
        var Code: Pointer := nil;
        var Wanted, Given: string;
        if AProp.Kind = vkIdent then
          Code := RootClass.MethodAddress(ShortString(AProp.Value));
        if Code = nil then
          Error(AProp.Line, AProp.Col, 'LUMI1005', Format('%s.%s: %s has no published method "%s"',
            [Owner, AName, RootClass.ClassName, AProp.Value]))
        else if not HandlerFits(RootClass, Code, Info^.PropType, Wanted, Given) then
          Error(AProp.Line, AProp.Col, 'LUMI1021', Format('%s.%s expects %s, but %s.%s is %s',
            [Owner, AName, Wanted, RootClass.ClassName, AProp.Value, Given]))
        else if Apply and Assigned(AInstance) then
        begin
          var Method: TMethod;
          Method.Code := Code;
          Method.Data := Root;
          SetMethodProp(AInstance, Info, Method);
        end;
      end;
    tkClass:
      begin
        var PropClass := GetTypeData(TypeData)^.ClassType;
        case AProp.Kind of
          vkIdent:
            if SameText(AProp.Value, 'nil') then
            begin
              { no component: the base form's is let go of }
              if not PropClass.InheritsFrom(TComponent) then
                Error(AProp.Line, AProp.Col, 'LUMI1003', Format('%s.%s is not a component reference: it cannot be nil',
                  [Owner, AName]))
              else if Apply and Assigned(AInstance) then
              begin
                if FormDesignActive then
                  FormExternalRefs.Put(AInstance, Root, string(Info^.Name), '')
                else if Assigned(GLinks) then
                  GLinks.Forget(AInstance, Info);
                SetObjectProp(AInstance, Info, nil);
              end;
            end
            else if Pos('.', AProp.Value) > 0 then
            begin
              { a component of another module (DataModule1.DataSource1) }
              if FormDesignActive then
              begin
                if Assigned(AInstance) then
                  FormExternalRefs.Put(AInstance, Root, string(Info^.Name), AProp.Value);
              end
              else if Apply then
              begin
                if Assigned(AInstance) then
                begin
                  if GLinks = nil then
                    GLinks := TFormLinks.Create(nil);
                  GLinks.Wait(AInstance, Root, Info, AProp.Value);
                end;
              end
              else
              begin
                var Problem := ExternalReferenceProblem(AProp.Value, PropClass);
                if Problem <> '' then
                  Error(AProp.Line, AProp.Col, 'LUMI1006', Format('%s.%s: %s', [Owner, AName, Problem]));
              end;
            end
            else if (Names.IndexOf(AProp.Value) < 0) and Assigned(FormPasteRoot) then
            begin
              var Outside := FormPasteRoot.FindComponent(AProp.Value);
              if (Outside = nil) or not Outside.InheritsFrom(PropClass) then
                FormDroppedRefs := FormDroppedRefs + [AName + ' = ' + AProp.Value]
              else if Apply and Assigned(AInstance) then
              begin
                var Fixup := Default(TFixup);
                Fixup.Instance := AInstance;
                Fixup.Prop := Info;
                Fixup.Target := AProp.Value;
                Fixup.Outside := Outside;
                Fixup.Line := AProp.Line;
                Fixup.Col := AProp.Col;
                var Count := Length(Fixups);
                SetLength(Fixups, Count + 1);
                Fixups[Count] := Fixup;
              end;
            end
            else if Names.IndexOf(AProp.Value) < 0 then
              Error(AProp.Line, AProp.Col, 'LUMI1006', Format('%s.%s: no component named "%s" in this form',
                [Owner, AName, AProp.Value]))
            else if Apply and Assigned(AInstance) then
            begin
              var Count := Length(Fixups);
              SetLength(Fixups, Count + 1);
              Fixups[Count].Instance := AInstance;
              Fixups[Count].Prop := Info;
              Fixups[Count].Target := AProp.Value;
              Fixups[Count].Line := AProp.Line;
              Fixups[Count].Col := AProp.Col;
            end;
          vkObject:
            begin
              var SubInstance: TObject := nil;
              if Apply and Assigned(AInstance) then
                SubInstance := GetObjectProp(AInstance, Info)
              else if not Apply then
              begin
                { the build's check: what the class itself knows about its values (a mapper's XML) }
                var ObjectCheck := FindObjectPropertyCheck(PropClass);
                if Assigned(ObjectCheck) then
                begin
                  var Pairs: TArray<string> := nil;
                  for var Index := 0 to AProp.Props.Count - 1 do
                  begin
                    var Literal := TFormPropNode(AProp.Props[Index]);
                    if Literal.Kind in [vkString, vkIdent, vkNumber] then
                      Pairs := Pairs + [Literal.Name, Literal.Value];
                  end;
                  var Problem := ObjectCheck(Pairs);
                  if Problem <> '' then
                    Error(AProp.Line, AProp.Col, 'LUMI1020', Format('%s.%s: %s', [Owner, AName, Problem]));
                end;
              end;
              WalkProps(PropClass, SubInstance, AProp.Props);
            end;
          vkString:
            { a string list from text: one item per line }
            if not PropClass.InheritsFrom(TStrings) then
              Error(AProp.Line, AProp.Col, 'LUMI1003', Format('%s.%s expects a component name or { .. }, got %s',
                [Owner, AName, ValueKindNames[AProp.Kind]]))
            else if Apply and Assigned(AInstance) then
              TStrings(GetObjectProp(AInstance, Info)).Text := AProp.Value;
          vkCollection:
            if not PropClass.InheritsFrom(TCollection) then
              Error(AProp.Line, AProp.Col, 'LUMI1003', Format('%s.%s is not a collection', [Owner, AName]))
            else if Apply and Assigned(AInstance) then
            begin
              var Collection := TCollection(GetObjectProp(AInstance, Info));
              Collection.Clear;
              for var Index := 0 to AProp.Items.Count - 1 do
              begin
                var Item := Collection.Add;
                WalkProps(Item.ClassType, Item, TFormPropNode(AProp.Items[Index]).Props);
              end;
            end
            else if not Apply then
            begin
              { the build's check: each item's properties by its class (a collection names its item class only
                when made, so a throwaway component of the owner's class tells it) }
              var ItemClass := CollectionItemClass(AClass, Info);
              if ItemClass <> nil then
                for var Index := 0 to AProp.Items.Count - 1 do
                  WalkProps(ItemClass, nil, TFormPropNode(AProp.Items[Index]).Props);
            end;
        else
          Error(AProp.Line, AProp.Col, 'LUMI1003', Format('%s.%s expects a component name or { .. }, got %s',
            [Owner, AName, ValueKindNames[AProp.Kind]]));
        end;
      end;
  else
    Error(AProp.Line, AProp.Col, 'LUMI1003', Format('%s.%s: properties of kind %s cannot be set in a form file',
      [Owner, AName, KindName(TypeData^.Kind)]));
  end;
end;

procedure TWalker.CheckPlaces(AChild: TFormObjNode; AParentClass: TClass);
begin
  if not IsFormLayoutClass(AParentClass) then
    Exit;
  for var Index := 0 to AChild.Props.Count - 1 do
  begin
    var Prop := TFormPropNode(AChild.Props[Index]);
    if not IsPlaceProperty(Prop.Name) then
      Continue;
    var Diagnostic := Default(TFormDiagnostic);
    Diagnostic.FileName := Parser.FileName;
    Diagnostic.Line := Prop.Line;
    Diagnostic.Col := Prop.Col;
    Diagnostic.Code := 'LUMI1022';
    Diagnostic.Message := Format('%s.%s has no effect: a %s places and sizes what is in it', [AChild.Name, Prop.Name,
      AParentClass.ClassName]);
    Diagnostic.Warning := True;
    Warnings := Warnings + [Diagnostic];
  end;
end;

function IsFrameClass(AClass: TClass): Boolean;
begin
  for var Base in GFrameBases do
    if AClass.InheritsFrom(Base) then
      Exit(True);
  Result := False;
end;

{ csReading while its properties and its children are read, as Delphi's TReader has it }
procedure TWalker.WalkComponent(AInstance: TComponent; ANode: TFormObjNode; AClass: TClass);
begin
  if Assigned(AInstance) then
    TComponentAccess(AInstance).SetReading(True);
  try
    WalkProps(AClass, AInstance, ANode.Props);
    WalkChildren(AInstance, ANode, AClass);
  finally
    if Assigned(AInstance) then
      TComponentAccess(AInstance).SetReading(False);
  end;
end;

procedure TWalker.WalkChildren(AParentInstance: TComponent; ANode: TFormObjNode; AParentClass: TClass);
begin
  for var Index := 0 to ANode.Children.Count - 1 do
  begin
    var Child := TFormObjNode(ANode.Children[Index]);
    if Child.IsInherited then
    begin
      { a component of a base form: its properties changed, children added }
      var BaseIndex := BaseComponents.IndexOfName(Child.Name);
      if BaseIndex < 0 then
      begin
        Error(Child.Line, Child.Col, 'LUMI1014', Format('the base form has no component "%s"', [Child.Name]));
        Continue;
      end;
      var BaseClass := ClassNamed(BaseComponents.ValueFromIndex[BaseIndex]);
      if BaseClass = nil then
      begin
        Error(Child.Line, Child.Col, 'LUMI1001', Format('unknown component class "%s"',
          [BaseComponents.ValueFromIndex[BaseIndex]]));
        Continue;
      end;
      var BaseComponent: TComponent := nil;
      if Apply then
        BaseComponent := Root.FindComponent(Child.Name);
      CheckPlaces(Child, AParentClass);
      { its base form was finished before (a designer applies each file by itself): it loads again, as Delphi's does }
      var LoadsAgain := Assigned(BaseComponent) and not (csLoading in BaseComponent.ComponentState);
      if LoadsAgain then
        TComponentAccess(BaseComponent).Loading;
      try
        WalkComponent(BaseComponent, Child, BaseClass);
      finally
        if LoadsAgain then
          Created := Created + [BaseComponent];
      end;
      Continue;
    end;
    var ChildClass := ClassNamed(Child.TypeName);
    if (ChildClass = nil) or not ChildClass.InheritsFrom(TComponent) then
    begin
      { Delphi's menu components: a menu's items are not components here }
      var Hint := '';
      if SameText(Child.TypeName, 'TMenuItem') then
        Hint := ' - a menu''s items are its Items = [ { Caption = "..." } ]'
      else if SameText(Child.TypeName, 'TMainMenu') then
        Hint := ' - the menu of a form is a TMenuBar';
      Error(Child.Line, Child.Col, 'LUMI1001', Format('unknown component class "%s"%s', [Child.TypeName, Hint]));
      Continue;
    end;
    var Component: TComponent := nil;
    var IsFrame := Apply and IsFrameClass(ChildClass);
    if Apply then
    begin
      Component := if IsFrame then MakeFrame(TComponentClass(ChildClass)) else TComponentClass(ChildClass).Create(Root);
      Component.Name := Child.Name;
      var Field: ^TComponent := Root.FieldAddress(ShortString(Child.Name));
      if Assigned(Field) then
        Field^ := Component;
      { the parent before csLoading: what Delphi's ReadState does (an action joins its list, which its
        SetParentComponent skips while loading) }
      if Assigned(AParentInstance) then
        TComponentAccess(Component).SetParentComponent(FormChildParent(AParentInstance));
      TComponentAccess(Component).Loading;
    end;
    CheckPlaces(Child, AParentClass);
    { its children come before it in Created, as Delphi tells them Loaded; a frame is there already }
    try
      WalkComponent(Component, Child, ChildClass);
    finally
      if Apply and not IsFrame then
        Created := Created + [Component];
    end;
  end;
end;

{ a frame: made as Delphi's reader makes an inline object - csInline and csLoading before its
  constructor, which reads that file. What the frame has comes to Created now, the frame first }
function TWalker.MakeFrame(AClass: TComponentClass): TComponent;
begin
  var Outside := GFrameParts;
  GFrameParts := nil;
  try
    Result := TComponent(AClass.NewInstance);
    TComponentAccess(Result).SetInline(True);
    TComponentAccess(Result).Loading;
    Result.Create(Root);
    Created := Created + (if Length(GFrameParts) > 0 then GFrameParts else [Result]);
  finally
    GFrameParts := Outside;
  end;
end;

procedure TWalker.ResolveFixups;
begin
  for var Index := 0 to High(Fixups) do
  begin
    var Target := if Assigned(Fixups[Index].Outside) then Fixups[Index].Outside
      else Root.FindComponent(Fixups[Index].Target);
    if Target = nil then
      Error(Fixups[Index].Line, Fixups[Index].Col, 'LUMI1006', 'no component named "' + Fixups[Index].Target + '"')
    else
      SetObjectProp(Fixups[Index].Instance, Fixups[Index].Prop, Target);
  end;
end;

{ a resource of AModule as text (UTF-8, no BOM); '' when there is none }
function ResourceText(AModule: HMODULE; const AName: string; AType: PWideChar): string;
begin
  Result := '';
  var Info := FindResourceW(AModule, PWideChar(UnicodeString(AName)), AType);
  if Info = 0 then
    Exit;
  var Data := LockResource(LoadResource(AModule, Info));
  if Data = nil then
    Exit;
  var Bytes: RawByteString;
  SetLength(Bytes, SizeofResource(AModule, Info));
  if Length(Bytes) > 0 then
    Move(Data^, Bytes[1], Length(Bytes));
  SetCodePage(Bytes, CP_UTF8, False);
  Result := UTF8Decode(Bytes);
  if (Result <> '') and (Result[1] = #$FEFF) then
    Delete(Result, 1, 1);
end;

{ AClass's form: one given before (RegisterFormText, a resource read before), else the resource its unit's
  $R *.form linked into its module - named as the class (Delphi's .dfm), its file's name beside it (FORMFILE) }
function FindFormDef(AClass: TClass): TFormFileDef;
begin
  for var Index := 0 to GDefs.Count - 1 do
    if TFormFileDef(GDefs[Index]).FormClass = AClass then
      Exit(TFormFileDef(GDefs[Index]));
  Result := nil;
  if (AClass = nil) or not AClass.InheritsFrom(TComponent) then
    Exit;
  var Module := FindResourceHInstance(FindClassHInstance(AClass));
  if Module = 0 then
    Exit;
  var ResourceName := UpperCase(string(AClass.ClassName));
  var Text := ResourceText(Module, ResourceName, PWideChar(10) { RT_RCDATA });
  if Text = '' then
    Exit;
  Result := TFormFileDef.Create;
  Result.FormClass := AClass;
  Result.Text := Text;
  Result.FileName := Trim(ResourceText(Module, ResourceName, 'FORMFILE'));
  if Result.FileName = '' then
    Result.FileName := Copy(string(AClass.ClassName), 2, MaxInt) + '.form';
  GDefs.Add(Result);
end;

{ the forms RegisterForms named: read now (a check goes through GDefs) }
procedure LoadRegisteredFormDefs;
begin
  if Assigned(GForms) then
    for var Index := 0 to GForms.Count - 1 do
      FindFormDef(TClass(GForms[Index]));
end;

{ the components the form files of AClass and its ancestors declare: name=type }
procedure AddFormComponents(AClass: TClass; AList: TStringList);

  procedure AddNode(ANode: TFormObjNode);
  begin
    for var Index := 0 to ANode.Children.Count - 1 do
    begin
      var Child := TFormObjNode(ANode.Children[Index]);
      if not Child.IsInherited then
        AList.Values[Child.Name] := Child.TypeName;
      AddNode(Child);
    end;
  end;

begin
  var Def := FindFormDef(AClass);
  if Def = nil then
    Exit;
  var Parser := TFormTextParser.Create;
  try
    var Node := Parser.Parse(Def.Text);
    try
      if Assigned(Node) then
      begin
        if Node.BaseTypeName <> '' then
          AddFormComponents(AClass.ClassParent, AList);
        AddNode(Node);
      end;
    finally
      Node.Free;
    end;
  finally
    Parser.Free;
  end;
end;

procedure ParseFormMembers(const AText: string; out ARootName: string; AList: TStringList);

  procedure AddNode(ANode: TFormObjNode);
  begin
    for var I := 0 to ANode.Children.Count - 1 do
    begin
      var Child := TFormObjNode(ANode.Children[I]);
      if not Child.IsInherited then
        AList.Values[Child.Name] := Child.TypeName;
      AddNode(Child);
    end;
  end;

begin
  ARootName := '';
  var Parser := TFormTextParser.Create;
  try
    var Node := Parser.Parse(AText);
    try
      if Assigned(Node) then
      begin
        ARootName := Node.Name;
        AddNode(Node);
      end;
    finally
      Node.Free;
    end;
  finally
    Parser.Free;
  end;
end;

{ the published component fields of AClass and its ancestors: name=class }
procedure AddPublishedComponentFields(AClass: TClass; AList: TStringList);
begin
  var Current := AClass;
  while Assigned(Current) and (Current <> TComponent) do
  begin
    var Table := PVmtFieldTable(PVmt(Current)^.vFieldTable);
    if Assigned(Table) and Assigned(Table^.ClassTab) then
      for var Index := 0 to Table^.Count - 1 do
      begin
        var Entry := Table^.Field[Index];
        var FieldClass := TClass(Pointer(Table^.ClassTab^.ClassRef[Entry^.TypeIndex - 1])^);
        if AList.IndexOfName(string(Entry^.Name)) < 0 then
          AList.Values[string(Entry^.Name)] := FieldClass.ClassName;
      end;
    Current := Current.ClassParent;
  end;
end;

{ the form's name for a form made now: a form file opened twice for one owner (an MDI application's child windows) gives
  SheetForm, SheetForm_1, SheetForm_2 as Delphi's loader does, not "Duplicate name". The designer's form keeps the
  file's name: it is saved under it }
function FreeRootName(ARoot: TComponent; const AName: string): string;
begin
  Result := AName;
  if FormDesignActive or not Assigned(ARoot.Owner) then
    Exit;
  var Number := 0;
  while True do
  begin
    var Taken := ARoot.Owner.FindComponent(Result);
    if (Taken = nil) or (Taken = ARoot) then
      Exit;
    Inc(Number);
    Result := AName + '_' + Number.ToString;
  end;
end;

{ each component finishes, in the list's order }
procedure FinishLoading(const AComponents: TArray<TComponent>);
begin
  for var Made in AComponents do
    TComponentAccess(Made).Loaded;
end;

{ ARootClass: the class whose form file AText is (checked against its form
  line); ARoot: the instance it is applied to (a descendant when a derived
  form loads its bases), nil to check only;
  ALoading: the components not finished yet - of the base forms' files before this one, then this one's too }
function Walk(ARootClass: TClass; ARoot: TComponent; const AText, AFileName: string;
  out AWarnings: TFormDiagnostics; var ALoading: TArray<TComponent>): TFormDiagnostics;
begin
  AWarnings := nil;
  var Parser := TFormTextParser.Create;
  var Walker := TWalker.Create;
  Walker.Names := TStringList.Create;
  Walker.Names.CaseSensitive := False;
  Walker.BaseComponents := TStringList.Create;
  Walker.BaseComponents.CaseSensitive := False;
  try
    Parser.FileName := AFileName;
    var Node := Parser.Parse(AText);
    try
      if Assigned(Node) then
      begin
        if not FormDesignActive and not SameText(Node.TypeName, string(ARootClass.ClassName)) then
          Parser.Error(Node.Line, Node.Col, 'LUMI1009', Format('the file describes %s but is registered for %s',
            [Node.TypeName, ARootClass.ClassName]));
        Walker.Parser := Parser;
        { extends: the class's own parent, whose form file is there }
        if FormDesignActive and Assigned(ARoot) then
        begin
          { design: the base forms' files are applied already - their components are in ARoot }
          for var Index := 0 to ARoot.ComponentCount - 1 do
            if ARoot.Components[Index].Name <> '' then
            begin
              Walker.BaseComponents.Values[ARoot.Components[Index].Name] := ARoot.Components[Index].ClassName;
              Walker.Names.Add(ARoot.Components[Index].Name);
            end;
        end
        else if Node.BaseTypeName <> '' then
        begin
          var ParentClass := ARootClass.ClassParent;
          if not SameText(string(ParentClass.ClassName), Node.BaseTypeName) then
            Parser.Error(Node.Line, Node.Col, 'LUMI1014', Format('%s extends %s, but its class derives from %s',
              [Node.TypeName, Node.BaseTypeName, ParentClass.ClassName]))
          else if FindFormDef(ParentClass) = nil then
            Parser.Error(Node.Line, Node.Col, 'LUMI1014', Format('%s has no form file to extend', [Node.BaseTypeName]))
          else
          begin
            AddFormComponents(ParentClass, Walker.BaseComponents);
            for var Index := 0 to Walker.BaseComponents.Count - 1 do
              Walker.Names.Add(Walker.BaseComponents.Names[Index]);
          end;
        end;
        Walker.FileModule := FindClassHInstance(ARootClass);
        Walker.Apply := Assigned(ARoot);
        Walker.Root := ARoot;
        Walker.Created := ALoading;
        { the form's name, as Delphi's loader sets it }
        if Assigned(ARoot) and ((ARoot.ClassType = ARootClass) or FormDesignActive) and (Node.Name <> '') then
          ARoot.Name := FreeRootName(ARoot, Node.Name);
        { handlers are looked up on the instance's class: a base form's handlers
          are its methods too }
        Walker.RootClass := if Assigned(ARoot) then ARoot.ClassType else ARootClass;
        Walker.CollectNames(Node);
        if Length(Parser.Diags) = 0 then
        begin
          try
            Walker.WalkComponent(ARoot, Node, ARootClass);
            if Walker.Apply and (Length(Parser.Diags) = 0) then
              Walker.ResolveFixups;
          finally
            ALoading := Walker.Created;
          end;
        end;
        { one name in two places: the form file's components and the class's
          published fields agree (the last form of the chain only: a base form
          is checked with its own class) }
        if not FormDesignActive and (not Assigned(ARoot) or (ARoot.ClassType = ARootClass)) then
        begin
          var Fields := TStringList.Create;
          var Components := TStringList.Create;
          try
            Fields.CaseSensitive := False;
            Components.CaseSensitive := False;
            AddPublishedComponentFields(ARootClass, Fields);
            Components.AddStrings(Walker.BaseComponents);
            Walker.AddComponents(Node, Components);
            for var Index := 0 to Components.Count - 1 do
            begin
              var Name := Components.Names[Index];
              var FieldIndex := Fields.IndexOfName(Name);
              var ComponentClass := Walker.ClassNamed(Components.ValueFromIndex[Index]);
              if ComponentClass = nil then
                { an unknown class is LUMI1001 already }
              else if FieldIndex < 0 then
              begin
                Walker.ErrorAt(Node, Name, 'LUMI1012', Format('%s has no published field "%s: %s" for the form''s component',
                  [ARootClass.ClassName, Name, Components.ValueFromIndex[Index]]));
                { the fix: that field in the form class }
                var Last := High(Parser.Diags);
                Parser.Diags[Last].FixClass := ARootClass.ClassName;
                Parser.Diags[Last].FixField := Name;
                Parser.Diags[Last].FixType := ComponentClass.ClassName;
                Parser.Diags[Last].FixUnit := ComponentClass.UnitName;
              end
              else if Assigned(ComponentClass) and Assigned(Walker.ClassNamed(Fields.ValueFromIndex[FieldIndex])) and
                not ComponentClass.InheritsFrom(Walker.ClassNamed(Fields.ValueFromIndex[FieldIndex])) then
                Walker.ErrorAt(Node, Name, 'LUMI1012', Format('the field %s.%s is a %s; the form makes a %s',
                  [ARootClass.ClassName, Name, Fields.ValueFromIndex[FieldIndex], Components.ValueFromIndex[Index]]));
            end;
            for var Index := 0 to Fields.Count - 1 do
              if Components.IndexOfName(Fields.Names[Index]) < 0 then
                Parser.Error(Node.Line, Node.Col, 'LUMI1012', Format('the field %s.%s has no component in the form file (it would stay nil)',
                  [ARootClass.ClassName, Fields.Names[Index]]));
          finally
            Components.Free;
            Fields.Free;
          end;
        end;
      end;
    finally
      Node.Free;
    end;
    Result := Parser.Diags;
    AWarnings := Walker.Warnings;
  finally
    Walker.BaseComponents.Free;
    Walker.Names.Free;
    Walker.Free;
    Parser.Free;
  end;
end;

function DecodeEmbedded(const AEmbedded: string): string;
var
  B: RawByteString;
  I: Integer;
begin
  SetLength(B, Length(AEmbedded));
  for I := 1 to Length(AEmbedded) do
    B[I] := AnsiChar(Ord(AEmbedded[I]) and $FF);
  SetCodePage(B, CP_UTF8, False);
  Result := UTF8Decode(B);
  if (Result <> '') and (Result[1] = #$FEFF) then
    Delete(Result, 1, 1);
end;

procedure RegisterFileValueClass(AClass: TClass; ALoader: TFileValueLoader);
begin
  for var I := 0 to High(FileValueClasses) do
    if FileValueClasses[I].ValueClass = AClass then
    begin
      FileValueClasses[I].Loader := ALoader;
      Exit;
    end;
  SetLength(FileValueClasses, Length(FileValueClasses) + 1);
  FileValueClasses[High(FileValueClasses)].ValueClass := AClass;
  FileValueClasses[High(FileValueClasses)].Loader := ALoader;
end;

procedure RegisterForms(const AClasses: array of TPersistentClass);
begin
  if GForms = nil then
    GForms := TList.Create;
  for var FormClass in AClasses do
  begin
    if GForms.IndexOf(FormClass) < 0 then
      GForms.Add(FormClass);
    if GetClass(FormClass.ClassName) = nil then
      RegisterClass(FormClass);
  end;
end;

procedure RegisterFormText(AClass: TClass; const AText, AFileName: string);
begin
  var Def := TFormFileDef.Create;
  Def.FormClass := AClass;
  Def.Text := AText;
  if (Def.Text <> '') and (Def.Text[1] = #$FEFF) then
    Delete(Def.Text, 1, 1);
  Def.FileName := AFileName;
  GDefs.Add(Def);
  { a frame's class is named by the form files it is placed on: found by its name }
  if AClass.InheritsFrom(TPersistent) and (GetClass(AClass.ClassName) = nil) then
    RegisterClass(TPersistentClass(AClass));
end;

var
  GFormCheckAsked: Boolean;

procedure AnswerFormCheck;
begin
  if GFormCheckAsked then
    Exit;
  GFormCheckAsked := True;
  if Assigned(RunFormCheck) then
    RunFormCheck;
end;

{ a form and its bases: the base form files first, the class's own last }
procedure LoadRegisteredForm(AForm: TComponent);
begin
  if FormMakingPrototype then
    Exit;
  AnswerFormCheck;
  var Chain: TArray<TFormFileDef> := nil;
  var FormClass := AForm.ClassType;
  while Assigned(FormClass) do
  begin
    var Def := FindFormDef(FormClass);
    if Assigned(Def) then
      Chain := [Def] + Chain;
    FormClass := FormClass.ClassParent;
  end;
  if Length(Chain) = 0 then
    Exit;
  { a frame another form's file is just making: that form tells it Loaded, with the rest }
  var IsPart := csInline in AForm.ComponentState;
  TComponentAccess(AForm).Loading;
  { the components finish when the whole form is read, with what the forms derived from it change (Delphi's Loaded);
    a form whose file is wrong is not made, and nothing on it is told }
  var Reading: TArray<TComponent> := [AForm];
  for var Def in Chain do
  begin
    var Warnings: TFormDiagnostics;
    var Diags := Walk(Def.FormClass, AForm, Def.Text, Def.FileName, Warnings, Reading);
    if Length(Diags) > 0 then
    begin
      var Message := '';
      for var Diag in Diags do
        Message := Message + Diag.ToText + LineEnding;
      raise EFormFileError.Create(Message);
    end;
  end;
  if IsPart then
    GFrameParts := GFrameParts + Reading
  else
    FinishLoading(Reading);
  { a designer links nothing }
  if not FormDesignActive then
  begin
    if GLinks = nil then
      GLinks := TFormLinks.Create(nil);
    GLinks.Loaded(AForm);
  end;
end;

procedure RegisterFrameBase(AClass: TClass);
begin
  GFrameBases := GFrameBases + [AClass];
end;

function HasFormFile(AClass: TClass): Boolean;
begin
  while Assigned(AClass) do
  begin
    if Assigned(FindFormDef(AClass)) then
      Exit(True);
    AClass := AClass.ClassParent;
  end;
  Result := False;
end;

{ System.Classes.ReadDataModuleFile }
function ReadModuleFile(AModule: TDataModule): Boolean;
begin
  Result := FormMakingPrototype or HasFormFile(AModule.ClassType);
  if Result then
    LoadRegisteredForm(AModule);
end;

function FormFilePlaces(const AFormFileName, APath: string; AModule: HMODULE): TArray<string>;
begin
  { a full path is itself (a picture chosen in the designer from outside the form's folder) }
  if (Length(APath) > 2) and ((APath[2] = ':') or APath.StartsWith('\\') or APath.StartsWith('//')) then
    Exit([ExpandFileName(APath.Replace('/', PathDelim))]);

  var Base := ExtractFilePath(AFormFileName);
  var Relative := APath.Replace('/', PathDelim);
  if (Length(Base) > 1) and ((Base[2] = ':') or Base.StartsWith('\\')) then
    Exit([ExpandFileName(Base + Relative)]);

  Result := nil;
  if AModule <> 0 then
    Result := [ExpandFileName(ExtractFilePath(GetModuleName(AModule)) + Base + Relative)];
  var Common := IncludeTrailingPathDelimiter(if FormFileBaseDir <> '' then FormFileBaseDir else ExtractFilePath(ParamStr(0)));
  var Beside := ExpandFileName(Common + Base + Relative);
  if (Result = nil) or not SameText(Result[0], Beside) then
    Result := Result + [Beside];
end;

function ResolveFormFile(const AFormFileName, APath: string; AModule: HMODULE): string;
begin
  for var Place in FormFilePlaces(AFormFileName, APath, AModule) do
  begin
    Result := Place;
    if FileExists(Place) then
      Exit;
  end;
end;

function FormChildParent(AContainer: TComponent): TComponent;
begin
  Result := TComponentAccess(AContainer).GetChildParent;
  if Result = nil then
    Result := AContainer;
end;

function FormParentOf(AComponent, ARoot: TComponent): TComponent;
begin
  Result := AComponent.GetParentComponent;
  if (Result = nil) or (Result = ARoot) or (Result.Owner = ARoot) then
    Exit;
  var Outer := Result.GetParentComponent;
  while Assigned(Outer) and (Outer <> ARoot) do
  begin
    if (Outer.Owner = ARoot) and (FormChildParent(Outer) = Result) then
      Exit(Outer);
    Outer := Outer.GetParentComponent;
  end;
end;

function CheckFormSyntax(const AText, AFileName: string): TFormDiagnostics;
begin
  var Parser := TFormTextParser.Create;
  try
    Parser.FileName := AFileName;
    Parser.Parse(AText).Free;
    Result := Parser.Diags;
  finally
    Parser.Free;
  end;
end;

function CheckFormText(ARootClass: TClass; const AText, AFileName: string): TFormDiagnostics;
begin
  var Warnings: TFormDiagnostics;
  var Reading: TArray<TComponent> := nil;
  Result := Walk(ARootClass, nil, AText, AFileName, Warnings, Reading);
  Result := Result + Warnings;
end;

var
  GFormClasses: TList;

var
  GFormClassCategories: TStringList;

procedure RegisterFormClasses(const AClasses: array of TPersistentClass; const ACategory: string);
var
  C: TPersistentClass;
begin
  if GFormClasses = nil then
    GFormClasses := TList.Create;
  if GFormClassCategories = nil then
    GFormClassCategories := TStringList.Create;
  for C in AClasses do
  begin
    if GetClass(string(C.ClassName)) = nil then
      RegisterClass(C);
    if GFormClasses.IndexOf(C) < 0 then
      GFormClasses.Add(C);
    if ACategory <> '' then
      GFormClassCategories.Values[string(C.ClassName)] := ACategory;
  end;
end;

function FormClassCategory(AClass: TClass): string;
begin
  Result := if Assigned(GFormClassCategories) and Assigned(AClass) then
    GFormClassCategories.Values[string(AClass.ClassName)] else '';
end;

function RegisteredFormClasses: TArray<TPersistentClass>;
begin
  Result := nil;
  if Assigned(GFormClasses) then
    for var Index := 0 to GFormClasses.Count - 1 do
      Result := Result + [TPersistentClass(GFormClasses[Index])];
end;

var
  I: Integer;

{ a package going (UnloadPackage): its classes off the palette's list and its form definitions dropped - they
  point into its image (an IDE's Install Packages removes one this way) }
function InModule(APointer: Pointer; AModule: HMODULE): Boolean;
var
  Info: MEMORY_BASIC_INFORMATION;
begin
  if VirtualQuery(APointer, @Info, SizeOf(Info)) <> SizeOf(Info) then
    Exit(True);
  Result := (HMODULE(Info.AllocationBase) = AModule) or (Info.State <> MEM_COMMIT);
end;

function RegisteredFormDefs: TArray<TFormFileDef>;
begin
  LoadRegisteredFormDefs;
  Result := nil;
  for var Index := 0 to GDefs.Count - 1 do
    Result := Result + [TFormFileDef(GDefs[Index])];
end;

function WalkFormText(ARootClass: TClass; ARoot: TComponent; const AText, AFileName: string): TFormDiagnostics;
begin
  var Warnings: TFormDiagnostics;
  Result := WalkFormText(ARootClass, ARoot, AText, AFileName, Warnings);
end;

function WalkFormText(ARootClass: TClass; ARoot: TComponent; const AText, AFileName: string;
  out AWarnings: TFormDiagnostics): TFormDiagnostics;
begin
  var Reading: TArray<TComponent> := nil;
  if Assigned(ARoot) and not (csLoading in ARoot.ComponentState) then
  begin
    TComponentAccess(ARoot).Loading;
    Reading := [ARoot];
  end;
  try
    Result := Walk(ARootClass, ARoot, AText, AFileName, AWarnings, Reading);
  finally
    FinishLoading(Reading);
  end;
end;

function ParseFormHeader(const AText, AFileName: string; out AClassName, ABaseClassName: string): TFormDiagnostics;
begin
  AClassName := '';
  ABaseClassName := '';
  var Parser := TFormTextParser.Create;
  try
    Parser.FileName := AFileName;
    var Node := Parser.Parse(AText);
    try
      if Assigned(Node) then
      begin
        AClassName := Node.TypeName;
        ABaseClassName := Node.BaseTypeName;
      end;
    finally
      Node.Free;
    end;
    Result := Parser.Diags;
  finally
    Parser.Free;
  end;
end;

function FormFileSetsRoot(const AText, AName: string): Boolean;
begin
  Result := False;
  var Parser := TFormTextParser.Create;
  try
    var Node := Parser.Parse(AText);
    try
      if Assigned(Node) then
        for var I := 0 to Node.Props.Count - 1 do
        begin
          var Name := TFormPropNode(Node.Props[I]).Name;
          if SameText(Name, AName) or Name.StartsWith(AName + '.', True) then
            Exit(True);
        end;
    finally
      Node.Free;
    end;
  finally
    Parser.Free;
  end;
end;

function FormFileComponentNames(const AText: string): TStringArray;

  procedure AddNames(ANode: TFormObjNode);
  begin
    for var Index := 0 to ANode.Children.Count - 1 do
    begin
      var Child := TFormObjNode(ANode.Children[Index]);
      Result := Result + [Child.Name];
      AddNames(Child);
    end;
  end;

begin
  Result := nil;
  var Parser := TFormTextParser.Create;
  try
    var Node := Parser.Parse(AText);
    try
      if Assigned(Node) then
        AddNames(Node);
    finally
      Node.Free;
    end;
  finally
    Parser.Free;
  end;
end;

procedure FormFileModuleUnload(AModule: HMODULE);
begin
  for var Index := High(GLayoutClasses) downto 0 do
    if InModule(GLayoutClasses[Index], AModule) then
      Delete(GLayoutClasses, Index, 1);
  if Assigned(GFormClasses) then
    for var Index := GFormClasses.Count - 1 downto 0 do
      if InModule(GFormClasses[Index], AModule) then
        GFormClasses.Delete(Index);
  if Assigned(GForms) then
    for var Index := GForms.Count - 1 downto 0 do
      if InModule(GForms[Index], AModule) then
        GForms.Delete(Index);
  for var Index := GDefs.Count - 1 downto 0 do
    if InModule(TFormFileDef(GDefs[Index]).FormClass, AModule) then
    begin
      TFormFileDef(GDefs[Index]).Free;
      GDefs.Delete(Index);
    end;
end;

initialization
  GDefs := TList.Create;
  AddModuleUnloadProc(FormFileModuleUnload);
  ReadDataModuleFile := ReadModuleFile;

finalization
  if @ReadDataModuleFile = @ReadModuleFile then
    ReadDataModuleFile := nil;
  FreeAndNil(GLinks);
  FreeAndNil(GExternalRefs);
  RemoveModuleUnloadProc(FormFileModuleUnload);
  for I := 0 to GDefs.Count - 1 do
    TFormFileDef(GDefs[I]).Free;
  GDefs.Free;
  GForms.Free;
  FreeAndNil(GFormClasses);
  FreeAndNil(GFormClassCategories);

end.
