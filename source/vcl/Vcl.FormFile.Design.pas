unit Vcl.FormFile.Design;

(* Form files at design time: a form written back as its file (the designer's save - only what differs from its
  base forms, the original's comments kept), a form opened without its class (TDesignedForm), and the palette's
  icons and descriptions the design packages register. Vcl.FormFile reads and applies form files (what a running
  program needs); this unit is the designer's, a program does not link it. *)

interface

{$REGION 'uses'}
uses
  SysUtils, Classes, TypInfo, Vcl.FormFile;
{$ENDREGION}

{ AForm as a form file in the platform's syntax, written the one way: only the
  values that differ from the form its base forms make (a new instance with
  the ancestors' form files applied), Bounds as one bundle, no coordinates an
  Align decides, TabOrder only where the declaration order does not say it,
  properties in declaration order and events last. The same state gives the
  same text. AOriginal: the text the form was loaded from - its comments are
  kept, before (or at the end of) the line of the same component or
  property; a comment whose line is gone goes to the end of the form. }
function SaveFormFile(AForm: TComponent; const AOriginal: string = ''): string;
{ Apply a form file text to AForm (its base forms' files first): what a
  designer reloads after editing. Raises EFormFileError on diagnostics. }
procedure LoadFormText(AForm: TComponent; const AText, AFileName: string);
type
  { A form opened by a design host that does not have its class (an IDE
    has TForm, not the application's TCustomerForm): the file is applied to
    ARoot, an instance of a class the host has, after its base forms' files
    (ABaseTexts, the farthest first). The class name, the extends and the
    event handlers' names are kept and written back by Save - the same text
    the application's own class would save. No class check and no field
    check (the build does those). }
  TDesignedForm = class
  private
    FRoot: TComponent;
    FFormClassName, FBaseClassName, FOriginal, FFileName: string;
    FBaseTexts: TArray<string>;
    FEvents, FBaseEvents: TStringList;
    FInheritedNames: TArray<string>;
    FDiagnostics: TFormDiagnostics;
    FWarnings: TFormDiagnostics;
  public
    constructor Create(ARoot: TComponent; const AText, AFileName: string; const ABaseTexts: array of string); overload;
    { ABaseFiles: where the base texts are from, for what is wrong in one }
    constructor Create(ARoot: TComponent; const AText, AFileName: string; const ABaseTexts, ABaseFiles: array of string); overload;
    destructor Destroy; override;
    { the form file now: only what differs from the base forms, deterministic,
      the original's comments kept }
    function Save: string;
    { AComponent and what is in it as a new component's block, what the base forms gave it too (a copy of an inherited
      one) }
    function ComponentText(AComponent: TComponent): string;
    property Root: TComponent read FRoot;
    property FormClassName: string read FFormClassName;
    property BaseClassName: string read FBaseClassName;
    { Component.Event=Handler, as the files say }
    property Events: TStringList read FEvents;
    { the same, as the base forms alone say (an inherited form's handlers that are its ancestors') }
    property BaseEvents: TStringList read FBaseEvents;
    { the components the base forms make }
    property InheritedNames: TArray<string> read FInheritedNames;
    property Diagnostics: TFormDiagnostics read FDiagnostics;
    { what the file says for nothing (LUMI1022): the form is good, Save leaves it out }
    property Warnings: TFormDiagnostics read FWarnings;
  end;

{ For a designer: the components a new AFormClass has before its own form
  file (its base forms' and its constructor's) - kept, not deleted; and the
  components of AForm that have no published field of that name (the unit
  needs one: LUMI1012). }
function BaseFormComponentNames(AFormClass: TClass): TStringArray;
function ComponentsWithoutField(AForm: TComponent): TStringArray;

{ a component's palette icon: SVG text (24-unit, currentColor), as Delphi's .dcr bitmaps but vector -
  the design packages register them (dcl*.fpk, the icons in source\vcl\icons) }
procedure RegisterFormClassIcon(AClass: TClass; const ASvg: string);
{ its SVG: the class's own, else an ancestor's, else the default component picture (Delphi's); '' for a class
  that is not a component }
function FormClassIcon(AClass: TClass): string;
{ what a component is for, in a sentence (Delphi's registration has no place for it): the palette's tooltip, the
  design host's listing (lumidesign palette), the IDE's API. A resourcestring, so it follows the language (its
  key Unit.Name in data\lang\<code>.lang). A design package registers it in Register and takes it back in its
  finalization (the string lives in the package) }
procedure RegisterComponentDescription(AClass: TClass; ADescription: PResStringRec);
procedure UnregisterComponentDescription(AClass: TClass);
{ in the current language ('' none) }
function ComponentDescription(AClass: TClass): string;

implementation

{$REGION 'uses'}
uses
  Vcl.Base.Graphics, Vcl.Base.Controls, System.Lang, System.TypInfoExt;
{$ENDREGION}

type
  { reaches TComponent.SetParentComponent (protected) }
  TComponentAccess = class(TComponent);

threadvar
  { the design load or save in progress (its events, base texts, class names) }
  GDesign: TDesignedForm;

var
  GFormClassIconTexts: TArray<string>;

{ ---- writing (the designer's save) ---- }

{ the base forms' files applied to AForm, its own class's left out }
procedure ApplyBaseForms(AForm: TComponent);
begin
  var Chain: TArray<TFormFileDef> := nil;
  var FormClass := AForm.ClassType.ClassParent;
  while Assigned(FormClass) do
  begin
    var Def := FindFormDef(FormClass);
    if Assigned(Def) then
      Chain := [Def] + Chain;
    FormClass := FormClass.ClassParent;
  end;
  for var Def in Chain do
  begin
    var Diags := WalkFormText(Def.FormClass, AForm, Def.Text, Def.FileName);
    if Length(Diags) > 0 then
      raise EFormFileError.Create(Diags[0].ToText);
  end;
end;

procedure LoadFormText(AForm: TComponent; const AText, AFileName: string);
begin
  ApplyBaseForms(AForm);
  var Diags := WalkFormText(AForm.ClassType, AForm, AText, AFileName);
  if Length(Diags) > 0 then
  begin
    var Message := '';
    for var Diag in Diags do
      Message := Message + Diag.ToText + LineEnding;
    raise EFormFileError.Create(Message);
  end;
end;

{ "text" with the syntax's escapes (one line) }
function QuoteText(const AText: string): string;
begin
  Result := '"';
  for var Ch in AText do
    case Ch of
      '"': Result := Result + '\"';
      '\': Result := Result + '\\';
      #9: Result := Result + '\t';
      #10: Result := Result + '\n';
      #13: ;
    else
      if Ch < ' ' then
        Result := Result + '\u{' + IntToHex(Ord(Ch), 4) + '}'
      else
        Result := Result + Ch;
    end;
  Result := Result + '"';
end;

{ a picture's file as the form file names it: below the form's folder it is written from there (the build copies it
  beside the program), another one keeps its full path }
function PictureFileText(const ASourceName: string): string;
begin
  Result := ASourceName;
  var Folder := if Assigned(GDesign) then ExtractFilePath(GDesign.FFileName) else '';
  if (Folder <> '') and (Length(Result) > Length(Folder)) and SameText(Copy(Result, 1, Length(Folder)), Folder) then
    Result := Copy(Result, Length(Folder) + 1, MaxInt).Replace(PathDelim, '/');
end;

type
  TFormWriter = class
    Output: TStringList;
    Root: TComponent;
    { a control's font is being written, with what it has in common with a new one's }
    WholeFont: Boolean;
    { a component is written as a new one: its handlers are, the base forms' too }
    AsNew: Boolean;
    function Pad(AIndent: Integer): string;
    function TextLiteral(const AText: string; AIndent: Integer): string;
    function ScalarText(AInstance: TObject; AInfo: PPropInfo; AIndent: Integer): string;
    function SameValue(AInstance, APrototype: TObject; AInfo: PPropInfo): Boolean;
    function GivenAnyway(AInstance, APrototype: TObject; AInfo: PPropInfo): Boolean;
    procedure WriteValueLines(const AName, AValue: string; AIndent: Integer);
    function ObjectLines(AInstance, APrototype: TObject; AIndent: Integer): TArray<string>;
    function CollectionText(ACollection: TCollection; AIndent: Integer): TArray<string>;
    function HeightFollows(AComponent: TComponent): Boolean;
    procedure WriteProps(AInstance, APrototype: TObject; AIndent: Integer; AExpectedTabOrder: Integer);
    procedure WriteChildren(AParent: TComponent; APrototypeRoot: TComponent; AIndent: Integer);
    procedure WriteNew(AComponent, APrototypeRoot: TComponent; AIndent, AExpectedTabOrder: Integer);
    { the components in AParent tab in the same order when a TabOrder equal to the place in it is not written (read
      back it is 0, or the base form's) }
    function PlacesSayTabOrder(AParent, APrototypeRoot: TComponent): Boolean;
  end;

{ a text as the syntax writes it: "..." on one line, a """ block when it has several }
function TFormWriter.TextLiteral(const AText: string; AIndent: Integer): string;
begin
  if Pos(#10, AText) = 0 then
    Exit(QuoteText(AText));
  { the block's lines indented one level past the property }
  Result := '"""';
  for var BlockLine in AText.Replace(#13, '').Split([#10]) do
    Result := Result + #10 + Pad(AIndent + 1) + BlockLine;
  Result := Result + #10 + Pad(AIndent + 1) + '"""';
end;

function TFormWriter.Pad(AIndent: Integer): string;
begin
  Result := StringOfChar(' ', AIndent * 2);
end;

{ the value of a scalar property as the syntax writes it ('' when it cannot be written) }
function TFormWriter.ScalarText(AInstance: TObject; AInfo: PPropInfo; AIndent: Integer): string;
begin
  var Settings := DefaultFormatSettings;
  Settings.DecimalSeparator := '.';
  var TypeData := AInfo^.PropType;
  case TypeData^.Kind of
    tkInteger, tkChar, tkWChar:
      Result := IntToStr(GetOrdProp(AInstance, AInfo));
    tkInt64, tkQWord:
      Result := IntToStr(GetInt64Prop(AInstance, AInfo));
    tkFloat:
      begin
        { a form file has no word for Nan and the infinities }
        var Number: Double := GetFloatProp(AInstance, AInfo);
        Result := if Number.IsNan or Number.IsInfinity then '' else GetFloatText(AInstance, AInfo, Settings);
      end;
    tkBool:
      Result := if GetOrdProp(AInstance, AInfo) <> 0 then 'true' else 'false';
    tkEnumeration:
      Result := GetEnumName(TypeData, GetOrdProp(AInstance, AInfo));
    tkSet:
      begin
        var ElementType := GetTypeData(TypeData)^.CompType;
        var Mask := GetOrdProp(AInstance, AInfo);
        var Names := '';
        for var Ordinal := GetTypeData(ElementType)^.MinValue to GetTypeData(ElementType)^.MaxValue do
          if (Ordinal < 64) and (Mask and (Int64(1) shl Ordinal) <> 0) then
            Names := Names + (if Names = '' then '' else ', ') + GetEnumName(ElementType, Ordinal);
        Result := '[' + Names + ']';
      end;
    tkSString, tkLString, tkAString, tkUString, tkWString:
      Result := TextLiteral(GetUnicodeStrProp(AInstance, AInfo), AIndent);
    tkMethod:
      begin
        var Method := GetMethodProp(AInstance, AInfo);
        Result := if Assigned(Method.Code) and Assigned(Root) then string(Root.MethodName(Method.Code)) else '';
      end;
    tkClass:
      begin
        var Value := GetObjectProp(AInstance, AInfo);
        Result := if (Value is TComponent) and (TComponent(Value).Owner = Root) and (TComponent(Value).Name <> '') then
          TComponent(Value).Name else '';
      end;
  else
    Result := '';
  end;
end;

function TFormWriter.SameValue(AInstance, APrototype: TObject; AInfo: PPropInfo): Boolean;
begin
  if not Assigned(APrototype) then
    Exit(False);
  if WholeFont then
    for var Part in ['Name', 'Size', 'Style', 'Color'] do
      if SameText(string(AInfo^.Name), Part) then
        Exit(False);
  var PrototypeInfo := GetPropInfo(APrototype, string(AInfo^.Name));
  if PrototypeInfo = nil then
    Exit(False);
  { a reference compares by name: the prototype's component is another object }
  if AInfo^.PropType^.Kind = tkClass then
  begin
    var Value := GetObjectProp(AInstance, AInfo);
    var PrototypeValue := GetObjectProp(APrototype, PrototypeInfo);
    if (Value is TComponent) or (PrototypeValue is TComponent) then
      Exit(((Value = nil) and (PrototypeValue = nil)) or ((Value is TComponent) and (PrototypeValue is TComponent) and
        SameText(TComponent(Value).Name, TComponent(PrototypeValue).Name)));
  end;
  if AInfo^.PropType^.Kind = tkMethod then
  begin
    var Method := GetMethodProp(AInstance, AInfo);
    var PrototypeMethod := GetMethodProp(APrototype, PrototypeInfo);
    Exit(Method.Code = PrototypeMethod.Code);
  end;
  Result := ScalarText(AInstance, AInfo, 0) = ScalarText(APrototype, PrototypeInfo, 0);
end;

{ a number that was given although it is the one shown while none is (a grid column's MaxValue, 100): its stored
  specifier tells the two apart, and without the line the limit would be gone. A Boolean declared nodefault is the same
  (TDatabase.RaiseOnDecimalLoss: the True that was given asks more than the one it starts with). A component of an
  inherited form is always asked to store, so that one tells nothing. }
function TFormWriter.GivenAnyway(AInstance, APrototype: TObject; AInfo: PPropInfo): Boolean;
begin
  Result := False;
  if not ((AInfo^.PropType^.Kind = tkFloat) or ((AInfo^.PropType^.Kind = tkBool) and (AInfo^.Default = Low(Integer)))) or
    not Assigned(APrototype) or
    ((AInstance is TComponent) and (csAncestor in TComponent(AInstance).ComponentState)) then
    Exit;
  var PrototypeInfo := GetPropInfo(APrototype, string(AInfo^.Name));
  Result := Assigned(PrototypeInfo) and IsStoredProp(AInstance, AInfo) and not IsStoredProp(APrototype, PrototypeInfo);
end;

procedure TFormWriter.WriteValueLines(const AName, AValue: string; AIndent: Integer);
begin
  var ValueLines := AValue.Split([#10]);
  Output.Add(Pad(AIndent) + AName + ' = ' + ValueLines[0]);
  for var Index := 1 to High(ValueLines) do
    Output.Add(ValueLines[Index]);
end;

{ the properties of a nested object that differ from the prototype's, as lines }
function TFormWriter.ObjectLines(AInstance, APrototype: TObject; AIndent: Integer): TArray<string>;
begin
  var Saved := Output;
  Output := TStringList.Create;
  try
    WriteProps(AInstance, APrototype, AIndent, -1);
    Result := Output.ToStringArray;
  finally
    Output.Free;
    Output := Saved;
  end;
end;

{ a collection, every item with the values that differ from a new item's }
type
  TTransientQuery = function: Boolean of object;

{ an item its owner made for something that is in the file itself (a tool bar's host of a child control): the item
  answers a published IsTransientItem }
function IsTransientCollectionItem(AItem: TCollectionItem): Boolean;
begin
  var Query: TMethod;
  Query.Code := AItem.MethodAddress('IsTransientItem');
  Query.Data := AItem;
  Result := Assigned(Query.Code) and TTransientQuery(Query)();
end;

function TFormWriter.CollectionText(ACollection: TCollection; AIndent: Integer): TArray<string>;
begin
  Result := nil;
  for var Index := 0 to ACollection.Count - 1 do
  begin
    var Item := ACollection.Items[Index];
    if IsTransientCollectionItem(Item) then
      Continue;
    var Fresh := TCollectionItemClass(Item.ClassType).Create(nil);
    try
      Result := Result + [Pad(AIndent) + '{'] + ObjectLines(Item, Fresh, AIndent + 1) + [Pad(AIndent) + '}'];
    finally
      Fresh.Free;
    end;
  end;
end;

{ AComponent's height is worked out from what is in it, by itself or - the form's - by a component on it }
function TFormWriter.HeightFollows(AComponent: TComponent): Boolean;
begin
  var Layout: IFormFileLayout;
  if AComponent <> Root then
    Exit(Supports(AComponent, IFormFileLayout, Layout) and Layout.LayoutDecides(AComponent, 'Height'));
  Result := False;
  for var Index := 0 to Root.ComponentCount - 1 do
    if Supports(Root.Components[Index], IFormFileLayout, Layout) and Layout.LayoutDecides(Root, 'Height') then
      Exit(True);
end;

procedure TFormWriter.WriteProps(AInstance, APrototype: TObject; AIndent: Integer; AExpectedTabOrder: Integer);
begin
  var List: PPropList := nil;
  { declaration order (FPC sorts by name unless told not to); tkAny: FPC's
    tkProperties leaves the events out }
  var Count := GetPropList(AInstance.ClassInfo, tkAny, nil, False);
  if Count = 0 then
    Exit;
  GetMem(List, Count * SizeOf(PPropInfo));
  try
    GetPropList(AInstance.ClassInfo, tkAny, List, False);
    { nor are those a container of its own layout decides (TFieldPanel: IsFormLayoutClass) }
    var InLayoutClass := False;
    if AInstance is TComponent then
    begin
      var Parent := TComponent(AInstance).GetParentComponent;
      InLayoutClass := Assigned(Parent) and IsFormLayoutClass(Parent.ClassType);
    end;
    { the coordinates an Align decides are not written; the others as one Bounds }
    var AlignInfo := GetPropInfo(AInstance, 'Align');
    var AlignName := if Assigned(AlignInfo) and (AlignInfo^.PropType^.Kind = tkEnumeration) then
      GetEnumName(AlignInfo^.PropType, GetOrdProp(AInstance, AlignInfo)) else '';
    var Layout: TArray<string> := nil;
    if SameText(AlignName, 'alClient') then
      Layout := ['Left', 'Top', 'Width', 'Height']
    else if SameText(AlignName, 'alTop') or SameText(AlignName, 'alBottom') then
      Layout := ['Left', 'Top', 'Width']
    else if SameText(AlignName, 'alLeft') or SameText(AlignName, 'alRight') then
      Layout := ['Left', 'Top', 'Height'];
    var BoundsNames: TArray<string> := ['Left', 'Top', 'Width', 'Height'];
    { the form itself: its Left and Top written on their own when typed (the window's place: a negative one keeps
      it off the screen), its size as Width and Height }
    var HasBounds := (AInstance <> Root) and not InLayoutClass and (Layout = nil) and Assigned(GetPropInfo(AInstance, 'Left')) and
      Assigned(GetPropInfo(AInstance, 'Top')) and Assigned(GetPropInfo(AInstance, 'Width')) and
      Assigned(GetPropInfo(AInstance, 'Height'));
    var Events := TStringList.Create;
    try
      for var Index := 0 to Count - 1 do
      begin
        var Info := List^[Index];
        var Name := string(Info^.Name);
        { a component's name is its header (Button1: TButton); a collection item's (a field definition's) is a value }
        if SameText(Name, 'Name') and (AInstance is TComponent) then
          Continue;
        var InLayout := False;
        for var LayoutName in Layout do
          if SameText(Name, LayoutName) then
            InLayout := True;
        if InLayout or (InLayoutClass and IsPlaceProperty(Name)) or
          ((AInstance is TComponent) and SameText(Name, 'Height') and HeightFollows(TComponent(AInstance))) then
          Continue;
        if HasBounds and (SameText(Name, 'Top') or SameText(Name, 'Width') or SameText(Name, 'Height')) then
          Continue;
        if HasBounds and SameText(Name, 'Left') then
        begin
          var Differs := False;
          for var BoundsName in BoundsNames do
            if not SameValue(AInstance, APrototype, GetPropInfo(AInstance, BoundsName)) then
              Differs := True;
          if Differs then
            { integer or floating (a platform control's units are Single) }
            Output.Add(Format('%sBounds = (%s, %s, %s, %s)', [Pad(AIndent),
              ScalarText(AInstance, GetPropInfo(AInstance, 'Left'), 0), ScalarText(AInstance, GetPropInfo(AInstance, 'Top'), 0),
              ScalarText(AInstance, GetPropInfo(AInstance, 'Width'), 0), ScalarText(AInstance, GetPropInfo(AInstance, 'Height'), 0)]));
          Continue;
        end;
        { a component of another module: the name the file said, or the one chosen (nothing is linked) }
        if (Info^.PropType^.Kind = tkClass) and (GetObjectProp(AInstance, Info) = nil) then
        begin
          var External := FormExternalRefs.Value(AInstance, Name);
          if External <> '' then
          begin
            if not Assigned(APrototype) or (FormExternalRefs.Value(APrototype, Name) <> External) then
              Output.Add(Pad(AIndent) + Name + ' = ' + External);
            Continue;
          end;
        end;
        if SameText(Name, 'TabOrder') and (AExpectedTabOrder >= 0) and (Info^.PropType^.Kind in [tkInteger, tkInt64]) and
          (GetOrdProp(AInstance, Info) = AExpectedTabOrder) then
          Continue;
        { the property's stored specifier, as Delphi's writer asks it (SC's Font: not written while it is the
          default one) }
        if not IsStoredProp(AInstance, Info) then
          Continue;
        case Info^.PropType^.Kind of
          tkClass:
            begin
              var Value := GetObjectProp(AInstance, Info);
              var PrototypeValue: TObject := nil;
              if Assigned(APrototype) and Assigned(GetPropInfo(APrototype, Name)) then
                PrototypeValue := GetObjectProp(APrototype, Name);
              if Value is TComponent then
              begin
                if not SameValue(AInstance, APrototype, Info) then
                  Output.Add(Pad(AIndent) + Name + ' = ' + ScalarText(AInstance, Info, AIndent));
              end
              else if Value is TPicture then
              begin
                { a picture is the file it came from }
                var Mine := PictureFileText(TPicture(Value).SourceName);
                var Theirs := if PrototypeValue is TPicture then PictureFileText(TPicture(PrototypeValue).SourceName) else '';
                if (Mine <> '') and (Mine <> Theirs) then
                  Output.Add(Pad(AIndent) + Name + ' = file(' + QuoteText(Mine) + ')');
              end
              else if Value is TStrings then
              begin
                { a string list is its lines, as a text }
                var Mine := TStrings(Value).Text;
                var Theirs := if PrototypeValue is TStrings then TStrings(PrototypeValue).Text else '';
                { empty lines at its end are lines too: the text keeps its last line break then }
                var Lines := TStrings(Value);
                if (Lines.Count = 0) or (Lines[Lines.Count - 1] <> '') then
                  Mine := Mine.TrimRight([#13, #10]);
                if TStrings(Value).Text <> Theirs then
                  WriteValueLines(Name, TextLiteral(Mine, AIndent), AIndent);
              end
              else if Value is TCollection then
              begin
                var Mine := CollectionText(TCollection(Value), AIndent + 1);
                var Theirs: TArray<string> := nil;
                if PrototypeValue is TCollection then
                  Theirs := CollectionText(TCollection(PrototypeValue), AIndent + 1);
                if string.Join(#10, Mine) <> string.Join(#10, Theirs) then
                begin
                  Output.Add(Pad(AIndent) + Name + ' = [');
                  Output.AddStrings(Mine);
                  Output.Add(Pad(AIndent) + ']');
                end;
              end
              else if Value is TPersistent then
              begin
                { set on a control where the form's font would be taken else: all of it, or it would come back with
                  the form's name, or color }
                WholeFont := SameText(Name, 'Font') and (AInstance is Vcl.Base.Controls.TControl) and
                  Vcl.Base.Controls.TControl(AInstance).KeepsOwnFont;
                var Inner := ObjectLines(Value, PrototypeValue, AIndent + 1);
                WholeFont := False;
                if Length(Inner) > 0 then
                begin
                  Output.Add(Pad(AIndent) + Name + ' = {');
                  Output.AddStrings(Inner);
                  Output.Add(Pad(AIndent) + '}');
                end;
              end
              else if (Value = nil) and (((PrototypeValue is TComponent) and (TComponent(PrototypeValue).Name <> '')) or
                (Assigned(APrototype) and (FormExternalRefs.Value(APrototype, Name) <> ''))) then
                { the base form's reference cleared }
                Output.Add(Pad(AIndent) + Name + ' = nil');
            end;
          tkMethod:
            if Assigned(GDesign) then
            begin
              { design: the handlers are names in a table }
              if DesignEventPath(AInstance) <> '' then
              begin
                var Key := DesignEventPath(AInstance) + '.' + Name;
                var Mine := GDesign.FEvents.Values[Key];
                var Theirs := if AsNew then '' else GDesign.FBaseEvents.Values[Key];
                if (Mine <> '') and (Mine <> Theirs) then
                  Events.Add(Pad(AIndent) + Name + ' = ' + Mine)
                else if (Mine = '') and (Theirs <> '') and (AInstance is TComponent) then
                  { the base form's handler let go of }
                  Events.Add(Pad(AIndent) + Name + ' = nil');
              end;
            end
            else if not SameValue(AInstance, APrototype, Info) and (ScalarText(AInstance, Info, AIndent) <> '') then
              Events.Add(Pad(AIndent) + Name + ' = ' + ScalarText(AInstance, Info, AIndent));
        else
          if Assigned(Info^.SetProc) and (not SameValue(AInstance, APrototype, Info) or
            GivenAnyway(AInstance, APrototype, Info)) then
          begin
            var Text := ScalarText(AInstance, Info, AIndent);
            if Text <> '' then
              WriteValueLines(Name, Text, AIndent);
          end;
        end;
      end;
      Output.AddStrings(Events);
    finally
      Events.Free;
    end;
  finally
    FreeMem(List);
  end;
end;

{ the components whose parent is AParent (the root: no parent, or the root),
  in the order the root owns them; a component the base forms made is an
  "inherited" block, written only when it changed or holds new ones }
procedure TFormWriter.WriteChildren(AParent: TComponent; APrototypeRoot: TComponent; AIndent: Integer);
begin
  var TabIndex := 0;
  var IsByPlace := PlacesSayTabOrder(AParent, APrototypeRoot);
  for var Index := 0 to Root.ComponentCount - 1 do
  begin
    var Component := Root.Components[Index];
    var Parent := FormParentOf(Component, Root);
    if (Parent <> AParent) and not ((AParent = Root) and (Parent = nil)) then
      Continue;
    var Expected := -1;
    if Assigned(GetPropInfo(Component, 'TabOrder')) then
    begin
      if IsByPlace then
        Expected := TabIndex;
      Inc(TabIndex);
    end;
    var Prototype: TComponent := nil;
    if Assigned(APrototypeRoot) and (Component.Name <> '') then
      Prototype := APrototypeRoot.FindComponent(Component.Name);
    if Assigned(Prototype) then
    begin
      var Mark := Output.Count;
      Output.Add(Pad(AIndent) + 'inherited ' + Component.Name + ' {');
      var Before := Output.Count;
      WriteProps(Component, Prototype, AIndent + 1, Expected);
      WriteChildren(Component, APrototypeRoot, AIndent + 1);
      if Output.Count = Before then
        { unchanged: no block }
        while Output.Count > Mark do
          Output.Delete(Output.Count - 1)
      else
        Output.Add(Pad(AIndent) + '}');
      Continue;
    end;
    WriteNew(Component, APrototypeRoot, AIndent, Expected);
  end;
end;

function TFormWriter.PlacesSayTabOrder(AParent, APrototypeRoot: TComponent): Boolean;
begin
  var Now: TArray<Integer> := nil;
  var ReadBack: TArray<Integer> := nil;
  for var I := 0 to Root.ComponentCount - 1 do
  begin
    var Component := Root.Components[I];
    var Parent := FormParentOf(Component, Root);
    if (Parent <> AParent) and not ((AParent = Root) and (Parent = nil)) then
      Continue;
    if GetPropInfo(Component, 'TabOrder') = nil then
      Continue;
    var Value := Integer(GetOrdProp(Component, 'TabOrder'));
    var Left := 0;
    if Assigned(APrototypeRoot) and (Component.Name <> '') then
    begin
      var Prototype := APrototypeRoot.FindComponent(Component.Name);
      if Assigned(Prototype) and Assigned(GetPropInfo(Prototype, 'TabOrder')) then
        Left := Integer(GetOrdProp(Prototype, 'TabOrder'));
    end;
    ReadBack := ReadBack + [if Value = Length(Now) then Left else Value];
    Now := Now + [Value];
  end;
  Result := True;
  for var I := 0 to High(Now) do
    for var J := I + 1 to High(Now) do
      if (Now[I] <= Now[J]) <> (ReadBack[I] <= ReadBack[J]) then
        Exit(False);
end;

{ a component with all that differs from a new one of its class }
procedure TFormWriter.WriteNew(AComponent, APrototypeRoot: TComponent; AIndent, AExpectedTabOrder: Integer);
begin
  Output.Add(Pad(AIndent) + AComponent.Name + ': ' + AComponent.ClassName + ' {');
  var Fresh := TComponentClass(AComponent.ClassType).Create(nil);
  try
    WriteProps(AComponent, Fresh, AIndent + 1, AExpectedTabOrder);
  finally
    Fresh.Free;
  end;
  { a non-visual component: where the designer shows it }
  if (GetPropInfo(AComponent, 'Left') = nil) and (AComponent.DesignInfo <> 0) then
    Output.Add(Format('%sDesignPosition = (%d, %d)', [Pad(AIndent + 1), AComponent.DesignInfo and $FFFF,
      (AComponent.DesignInfo shr 16) and $FFFF]));
  WriteChildren(AComponent, APrototypeRoot, AIndent + 1);
  Output.Add(Pad(AIndent) + '}');
end;

{ ---- comments kept on save ----
  Every line of a form file gets a key: the path of the blocks it is in and
  the component or property it starts ("Root/First/Items/#2/Caption"). The
  comments of the original text are attached to the key of the line after
  them (or of their own line, at its end) and put back where the written
  text has the same key. }

type
  TKeyedLine = record
    Key: string;          // '' for a closing brace, a blank line or a comment
    Comment: string;      // a comment line ('' otherwise)
    Trailing: string;     // a comment at the line's end
    CloseKey: string;     // a closing brace's block ('' another line)
  end;

{ where a // or /* comment starts outside "...", 0 when there is none }
function CommentStart(const ALine: string): Integer;
begin
  var InText := False;
  var Index := 1;
  while Index <= Length(ALine) do
  begin
    var Ch := ALine[Index];
    if InText then
    begin
      if Ch = '\' then
        Inc(Index)
      else if Ch = '"' then
        InText := False;
    end
    else if Ch = '"' then
      InText := True
    else if (Ch = '/') and (Index < Length(ALine)) and (ALine[Index + 1] in ['/', '*']) then
      Exit(Index);
    Inc(Index);
  end;
  Result := 0;
end;

function KeyLines(const ALines: TArray<string>): TArray<TKeyedLine>;
begin
  SetLength(Result, Length(ALines));
  var Stack := TStringList.Create;
  var ItemCounts := TStringList.Create;   // per open list: items so far
  try
    var InBlock := False;      // inside a """ text
    var InComment := False;    // inside a /* */ over lines
    for var Index := 0 to High(ALines) do
    begin
      Result[Index] := Default(TKeyedLine);
      var Line := Trim(ALines[Index]);
      if InBlock then
      begin
        if Line.EndsWith('"""') then
          InBlock := False;
        Continue;
      end;
      if InComment then
      begin
        Result[Index].Comment := Line;
        if Pos('*/', Line) > 0 then
          InComment := False;
        Continue;
      end;
      if Line.StartsWith('//') or Line.StartsWith('/*') then
      begin
        Result[Index].Comment := Line;
        InComment := Line.StartsWith('/*') and (Pos('*/', Line) = 0);
        Continue;
      end;
      var At := CommentStart(Line);
      if At > 0 then
      begin
        Result[Index].Trailing := Trim(Copy(Line, At, MaxInt));
        Line := Trim(Copy(Line, 1, At - 1));
      end;
      if (Line = '') or Line.StartsWith('format ') then
        Continue;
      if (Line[1] = '}') or (Line[1] = ']') then
      begin
        Result[Index].CloseKey := string.Join('/', Stack.ToStringArray) + '/' + Line[1];
        if Stack.Count > 0 then
          Stack.Delete(Stack.Count - 1);
        Continue;
      end;
      var Path := string.Join('/', Stack.ToStringArray);
      var Name := '';
      var Opens := Line.EndsWith('{') or Line.EndsWith('[');
      if Line = '{' then
      begin
        { an item of a list: its place in it }
        var Count := StrToIntDef(ItemCounts.Values[Path], 0) + 1;
        ItemCounts.Values[Path] := IntToStr(Count);
        Name := '#' + IntToStr(Count);
      end
      else if Line.StartsWith('form ') then
        Name := Trim(Copy(Line, 6, Pos(':', Line) - 6))
      else if Line.StartsWith('inherited ') then
        Name := Trim(Copy(Line, 11, Length(Line) - 11).TrimRight(['{', ' ']))
      else
      begin
        var Equals := Pos('=', Line);
        var Colon := Pos(':', Line);
        if (Equals > 0) and ((Colon = 0) or (Equals < Colon)) then
          Name := Trim(Copy(Line, 1, Equals - 1))
        else if Colon > 0 then
          Name := Trim(Copy(Line, 1, Colon - 1));
        { a """ text: its lines are not keyed }
        if (Equals > 0) and (Trim(Copy(Line, Equals + 1, MaxInt)) = '"""') then
          InBlock := True;
      end;
      Result[Index].Key := Path + '/' + Name;
      if Opens then
        Stack.Add(Name);
    end;
  finally
    ItemCounts.Free;
    Stack.Free;
  end;
end;

function KeepComments(const AOriginal, AWritten: string): string;
begin
  var Original := AOriginal.Replace(#13, '').Split([#10]);
  var Written := AWritten.Replace(#13, '').Split([#10]);
  var OriginalKeys := KeyLines(Original);
  var WrittenKeys := KeyLines(Written);
  { the comments before each key, and at its end }
  var Before := TStringList.Create;
  var After := TStringList.Create;
  var Orphans := TStringList.Create;
  var Output := TStringList.Create;
  try
    var Pending := TStringList.Create;
    try
      for var Index := 0 to High(OriginalKeys) do
      begin
        if OriginalKeys[Index].Comment <> '' then
          Pending.Add(OriginalKeys[Index].Comment)
        else if OriginalKeys[Index].Key <> '' then
        begin
          if Pending.Count > 0 then
            Before.Values[OriginalKeys[Index].Key] := Pending.Text;
          Pending.Clear;
          if OriginalKeys[Index].Trailing <> '' then
            After.Values[OriginalKeys[Index].Key] := OriginalKeys[Index].Trailing;
        end
        else if (OriginalKeys[Index].CloseKey <> '') and (OriginalKeys[Index].Trailing <> '') then
          After.Values[OriginalKeys[Index].CloseKey] := OriginalKeys[Index].Trailing;
      end;
      Orphans.AddStrings(Pending);
    finally
      Pending.Free;
    end;
    { keys the written text no longer has: their comments are orphans }
    var WrittenSet := TStringList.Create;
    try
      WrittenSet.Sorted := True;
      for var Keyed in WrittenKeys do
        if Keyed.Key + Keyed.CloseKey <> '' then
          WrittenSet.Add(Keyed.Key + Keyed.CloseKey);
      for var Index := 0 to Before.Count - 1 do
        if WrittenSet.IndexOf(Before.Names[Index]) < 0 then
          Orphans.Text := Orphans.Text + Before.ValueFromIndex[Index];
      for var Index := 0 to After.Count - 1 do
        if WrittenSet.IndexOf(After.Names[Index]) < 0 then
          Orphans.Add(After.ValueFromIndex[Index]);
    finally
      WrittenSet.Free;
    end;
    { the last closing brace of the form: where orphans go }
    var LastBrace := High(Written);
    while (LastBrace > 0) and (Trim(Written[LastBrace]) <> '}') do
      Dec(LastBrace);
    for var Index := 0 to High(Written) do
    begin
      var Line := Written[Index];
      var Indent := Copy(Line, 1, Length(Line) - Length(TrimLeft(Line)));
      if (Index = LastBrace) and (Orphans.Count > 0) then
        for var Orphan in Orphans do
          Output.Add(Indent + '  ' + Orphan);
      var Key := WrittenKeys[Index].Key + WrittenKeys[Index].CloseKey;
      if Key <> '' then
      begin
        var BeforeIndex := Before.IndexOfName(Key);
        if BeforeIndex >= 0 then
          for var Comment in Before.ValueFromIndex[BeforeIndex].TrimRight([#13, #10]).Split([#10]) do
            Output.Add(Indent + Comment.TrimRight([#13]));
        var AfterIndex := After.IndexOfName(Key);
        if AfterIndex >= 0 then
          Line := Line + ' ' + After.ValueFromIndex[AfterIndex];
      end;
      Output.Add(Line);
    end;
    { Text ends every line; the written text's own last line break is kept by its empty last item }
    Result := string.Join(#10, Output.ToStringArray);
  finally
    Output.Free;
    Orphans.Free;
    After.Free;
    Before.Free;
  end;
end;

{ ---- TDesignedForm ---- }

constructor TDesignedForm.Create(ARoot: TComponent; const AText, AFileName: string; const ABaseTexts: array of string);
begin
  Create(ARoot, AText, AFileName, ABaseTexts, []);
end;

constructor TDesignedForm.Create(ARoot: TComponent; const AText, AFileName: string; const ABaseTexts, ABaseFiles: array of string);
begin
  inherited Create;
  FRoot := ARoot;
  FOriginal := AText;
  FFileName := AFileName;
  FBaseTexts := nil;
  for var BaseText in ABaseTexts do
    FBaseTexts := FBaseTexts + [BaseText];
  FEvents := TStringList.Create;
  FBaseEvents := TStringList.Create;
  { the class and the base it names }
  FDiagnostics := ParseFormHeader(AText, AFileName, FFormClassName, FBaseClassName);
  if Length(FDiagnostics) > 0 then
    Exit;
  GDesign := Self;
  FormDesignActive := True;
  try
    { the base forms first: what they make is inherited }
    FormDesignEvents := FBaseEvents;
    for var Index := 0 to High(FBaseTexts) do
      FDiagnostics := FDiagnostics + WalkFormText(ARoot.ClassType, ARoot, FBaseTexts[Index],
        if Index <= High(ABaseFiles) then ABaseFiles[Index] else AFileName);
    FInheritedNames := nil;
    for var Index := 0 to ARoot.ComponentCount - 1 do
      if ARoot.Components[Index].Name <> '' then
        FInheritedNames := FInheritedNames + [ARoot.Components[Index].Name];
    FEvents.Assign(FBaseEvents);
    FormDesignEvents := FEvents;
    FDiagnostics := FDiagnostics + WalkFormText(ARoot.ClassType, ARoot, AText, AFileName, FWarnings);
  finally
    GDesign := nil;
    FormDesignActive := False;
    FormDesignEvents := nil;
  end;
end;

destructor TDesignedForm.Destroy;
begin
  FBaseEvents.Free;
  FEvents.Free;
  inherited Destroy;
end;

function TDesignedForm.Save: string;
begin
  GDesign := Self;
  FormDesignActive := True;
  try
    Result := SaveFormFile(FRoot, FOriginal);
  finally
    GDesign := nil;
    FormDesignActive := False;
    FormDesignEvents := nil;
  end;
end;

function TDesignedForm.ComponentText(AComponent: TComponent): string;
begin
  var Writer := TFormWriter.Create;
  Writer.Output := TStringList.Create;
  GDesign := Self;
  FormDesignActive := True;
  FormFileSaving := True;
  try
    Writer.Root := FRoot;
    Writer.AsNew := True;
    Writer.WriteNew(AComponent, nil, 1, -1);
    Writer.Output.LineBreak := #10;
    Result := Writer.Output.Text;
  finally
    FormFileSaving := False;
    GDesign := nil;
    FormDesignActive := False;
    Writer.Output.Free;
    Writer.Free;
  end;
end;

function BaseFormComponentNames(AFormClass: TClass): TStringArray;
begin
  Result := nil;
  FormMakingPrototype := True;
  var Prototype: TComponent;
  try
    Prototype := TComponentClass(AFormClass).Create(nil);
  finally
    FormMakingPrototype := False;
  end;
  try
    ApplyBaseForms(Prototype);
    for var Index := 0 to Prototype.ComponentCount - 1 do
      if Prototype.Components[Index].Name <> '' then
        Result := Result + [Prototype.Components[Index].Name];
  finally
    Prototype.Free;
  end;
end;

function ComponentsWithoutField(AForm: TComponent): TStringArray;
begin
  Result := nil;
  var Fields := TStringList.Create;
  try
    Fields.CaseSensitive := False;
    AddPublishedComponentFields(AForm.ClassType, Fields);
    for var Index := 0 to AForm.ComponentCount - 1 do
    begin
      var Name := AForm.Components[Index].Name;
      if (Name <> '') and (Fields.IndexOfName(Name) < 0) then
        Result := Result + [Name];
    end;
  finally
    Fields.Free;
  end;
end;

function SaveFormFile(AForm: TComponent; const AOriginal: string): string;
begin
  { the prototype: a new instance with only the base forms' files }
  FormMakingPrototype := True;
  var Prototype: TComponent;
  try
    Prototype := TComponentClass(AForm.ClassType).Create(nil);
  finally
    FormMakingPrototype := False;
  end;
  var Writer := TFormWriter.Create;
  Writer.Output := TStringList.Create;
  FormFileSaving := True;
  try
    if Assigned(GDesign) then
    begin
      { design: the base forms are texts the host gave; their handlers are known already }
      FormDesignEvents := nil;
      for var BaseText in GDesign.FBaseTexts do
        WalkFormText(Prototype.ClassType, Prototype, BaseText, GDesign.FFileName);
    end
    else
      ApplyBaseForms(Prototype);
    Writer.Root := AForm;
    Writer.Output.Add('format ' + FormFormatVersion);
    Writer.Output.Add('');
    var Header := 'form ' + AForm.Name + ': ' + AForm.ClassName;
    if Assigned(GDesign) then
    begin
      Header := 'form ' + AForm.Name + ': ' + GDesign.FFormClassName;
      if GDesign.FBaseClassName <> '' then
        Header := Header + ' extends ' + GDesign.FBaseClassName;
    end
    else if Assigned(AForm.ClassType.ClassParent) and Assigned(FindFormDef(AForm.ClassType.ClassParent)) then
      Header := Header + ' extends ' + AForm.ClassType.ClassParent.ClassName;
    Writer.Output.Add(Header + ' {');
    Writer.WriteProps(AForm, Prototype, 1, -1);
    Writer.WriteChildren(AForm, Prototype, 1);
    Writer.Output.Add('}');
    Writer.Output.LineBreak := #10;
    Result := Writer.Output.Text;
    if AOriginal <> '' then
      Result := KeepComments(AOriginal, Result);
  finally
    FormFileSaving := False;
    Writer.Output.Free;
    Writer.Free;
    Prototype.Free;
  end;
end;
procedure RegisterFormClassIcon(AClass: TClass; const ASvg: string);
begin
  { name #0 text (an SVG holds '=' and line breaks: not a Values pair); the last one wins }
  GFormClassIconTexts := GFormClassIconTexts + [string(AClass.ClassName) + #0 + ASvg];
end;

var
  { class name -> its description's resourcestring (Objects) }
  GComponentDescriptions: TStringList;

procedure RegisterComponentDescription(AClass: TClass; ADescription: PResStringRec);
begin
  if (AClass = nil) or (ADescription = nil) then
    Exit;
  if GComponentDescriptions = nil then
  begin
    GComponentDescriptions := TStringList.Create;
    GComponentDescriptions.CaseSensitive := False;
  end;
  var Index := GComponentDescriptions.IndexOf(AClass.ClassName);
  if Index < 0 then
    GComponentDescriptions.AddObject(AClass.ClassName, TObject(ADescription))
  else
    GComponentDescriptions.Objects[Index] := TObject(ADescription);
end;

procedure UnregisterComponentDescription(AClass: TClass);
begin
  if (AClass = nil) or (GComponentDescriptions = nil) then
    Exit;
  var Index := GComponentDescriptions.IndexOf(AClass.ClassName);
  if Index >= 0 then
    GComponentDescriptions.Delete(Index);
end;

function ComponentDescription(AClass: TClass): string;
begin
  Result := '';
  if (AClass = nil) or (GComponentDescriptions = nil) then
    Exit;
  var Index := GComponentDescriptions.IndexOf(AClass.ClassName);
  if Index >= 0 then
    Result := SRes(PResStringRec(GComponentDescriptions.Objects[Index]));
end;

{$embedstr DefaultComponentIcon 'icons\Component.svg'}

function FormClassIcon(AClass: TClass): string;
begin
  Result := '';
  if (AClass = nil) or not AClass.InheritsFrom(TComponent) then
    Exit;
  var Known := AClass;
  while Known <> TComponent do
  begin
    var Key := string(Known.ClassName) + #0;
    for var I := High(GFormClassIconTexts) downto 0 do
      if GFormClassIconTexts[I].StartsWith(Key) then
        Exit(Copy(GFormClassIconTexts[I], Length(Key) + 1, MaxInt));
    Known := Known.ClassParent;
  end;
  Result := DecodeEmbedded(DefaultComponentIcon);
end;

initialization

finalization
  GComponentDescriptions.Free;

end.
