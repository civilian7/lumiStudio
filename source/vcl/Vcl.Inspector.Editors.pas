/// <summary>
///   Property editors: the value display and edit policy per type. Registered per type in a global registry, and the
///   inspector creates and owns an instance per item.
///   The original zObjInspector's global DefaultValueManager (one app-wide global class) was dropped because it made
///   different behavior per inspector impossible.
/// </summary>
unit Vcl.Inspector.Editors;

interface

{$REGION 'uses'}
uses
  Vcl.Base.Graphics,   { first: so that TColor here does not hide that of later units }
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  System.Rtti,
  System.TypInfo,
  System.Generics.Collections,
  Vcl.Graphics,
  Vcl.Direct2D,
  Vcl.Inspector.Types;
{$ENDREGION}

type
  /// <summary>Kind of in-place edit control.</summary>
  TInspectorEditKind = (
    iekNone,       // not editable (category, read-only, container)
    iekText,       // free text
    iekDropDown,   // select from the list only
    iekComboText   // list + free input
  );

  /// <summary>Extra display traits an editor requests of the inspector grid.</summary>
  TInspectorEditorAttribute = (
    ieaDialog,          // ... button → calls Edit
    ieaCheckBox,        // check box at the left of the value cell (ExtraClick)
    ieaColorChip,       // color chip at the left of the value cell (ExtraClick)
    ieaSubProperties,   // can expand children
    ieaSortValues,      // sort drop-down items
    ieaOwnerDrawValues  // the editor draws drop-down items itself (DrawValueItem)
  );
  /// <summary>Set of TInspectorEditorAttribute: the bundle of traits one editor has.</summary>
  TInspectorEditorAttributes = set of TInspectorEditorAttribute;

  TInspectorEditor = class;
  /// <summary>Editor class reference type. The registration table and the class override hook pass editor classes with this type.</summary>
  TInspectorEditorClass = class of TInspectorEditor;

  /// <summary>
  ///   Veto hook just before setting a value. The inspector control (T5) injects DoItemSetValue with this signature.
  ///   Returning False cancels the set. AValue is var, so the hook can alter it.
  ///   Defined in this unit to avoid touching Vcl.Inspector.Types (preventing a circular reference).
  /// </summary>
  TInspectorSetValueHook = function(AItem: TInspectorItem; var AValue: TValue): Boolean of object;

  /// <summary>
  ///   Editor class override hook (TCustomObjectInspector.OnGetEditorClass). The default class chosen by the registry
  ///   comes in as AClass, and the consumer can change it to another class or clear it with nil (making it not
  ///   editable). TInspectorEditorClass is in this unit, so the event type is here too
  ///   (Vcl.Inspector.Types does not use this unit, to prevent a cycle).
  /// </summary>
  TInspectorEditorClassEvent = procedure(ASender: TObject; AItem: TInspectorItem;
    var AClass: TInspectorEditorClass) of object;

  /// <summary>
  ///   Property editor base. One instance per item; the inspector owns and frees it.
  /// </summary>
  TInspectorEditor = class
  private
    FDisplayText: string;
    FHook: TInspectorSetValueHook;
    FInspector: TComponent;
    FItem: TInspectorItem;
    FSource: IInspectorSource;
  protected
    /// <summary>
    ///   Runs the veto hook just before changing the target object via a dialog (in-place edit of a reference property).
    ///   Editors that Assign to the target object without reassigning the property, like TFont/TStrings/TGraphic, do not
    ///   go through SetValueRaw, so they must call the hook explicitly with this helper or the lock (OnItemSetValue) is
    ///   bypassed. The hook receives a TValue holding the current object (no value reassignment).
    /// </summary>
    /// <returns>True if there is no hook or the hook allows. False if refused: the caller must not Assign.</returns>
    function  AllowDialogChange: Boolean;
    /// <summary>Current value (via the source).</summary>
    function  GetValue: TValue;
    /// <summary>Sets the value. If AHook is given, it goes through it first before calling the source (veto). False on failure.</summary>
    function  SetValueRaw(const AValue: TValue): Boolean;

    property Inspector: TComponent read FInspector;
    property Item: TInspectorItem read FItem;
    property Source: IInspectorSource read FSource;
  public
    /// <summary>
    ///   Creates the editor. AInspector is the host component, AItem the target item, ASource the provider that reads and
    ///   writes the value. AHook is the veto hook just before setting the value (nil allowed) — the T5 control passes
    ///   DoItemSetValue. There is no control class yet and a circular reference would arise, so it is loosely coupled
    ///   with TComponent + a callback type.
    /// </summary>
    constructor Create(AInspector: TComponent; AItem: TInspectorItem; const ASource: IInspectorSource; AHook: TInspectorSetValueHook); virtual;

    /// <summary>Check state when ieaCheckBox.</summary>
    function  Checked: Boolean; virtual;
    /// <summary>Color to paint the chip when ieaColorChip.</summary>
    function  ChipColor: TColor; virtual;
    /// <summary>
    ///   Draws one item of the drop-down list itself. For properties whose value itself is a picture (color, brush
    ///   pattern, line style etc.), listing only names would not let you choose.
    /// </summary>
    /// <param name="AD2D">Canvas to draw on. Background and selection highlight are already painted.</param>
    /// <param name="AIndex">Item number. If the value equals the enumeration ordinal, just cast it.</param>
    /// <param name="AText">Display string.</param>
    /// <param name="ARect">Area to draw in (canvas coordinates).</param>
    /// <param name="ATextColor">Text color the inspector decided, reflecting selection and hover state.</param>
    /// <returns>True if drawn here. If False, the default render runs as is.</returns>
    /// <remarks>
    ///   Warning: it is not called unless <c>ieaOwnerDrawValues</c> is put in <c>GetAttributes</c> — the
    ///   inspector sees that trait and hooks drawing on the combo.
    ///   The color policy (background, selection, text color) is gathered in one place in the inspector, so only the
    ///   value is drawn here.
    /// </remarks>
    function  DrawValueItem(AD2D: TD2DCanvas; AIndex: Integer; const AText: string;
      const ARect: TRect; ATextColor: TColor): Boolean; virtual;
    /// <summary>... button (dialog). True if the value changed.</summary>
    function  Edit: Boolean; virtual;
    /// <summary>Click on the check box/color chip (ExtraRect). True if the value changed.</summary>
    function  ExtraClick: Boolean; virtual;
    /// <summary>Display and edit traits of this editor.</summary>
    function  GetAttributes: TInspectorEditorAttributes; virtual;
    /// <summary>Kind of in-place edit control.</summary>
    function  GetEditKind: TInspectorEditKind; virtual;
    /// <summary>Fills the drop-down items. Objects[] can carry ordinals or objects.</summary>
    procedure GetValues(AList: TStrings); virtual;
    /// <summary>String shown in the value cell.</summary>
    function  GetValueText: string; virtual;
    /// <summary>
    ///   Sets the value from the string the user typed or selected.
    ///   Returns False if conversion fails — no exception is raised (to avoid exceptions during focus changes).
    /// </summary>
    function  SetValueText(const AText: string): Boolean; virtual;

    /// <summary>
    ///   The value text the grid last drew in this row. Used by the inspector's TrackChange to compare with the current
    ///   value and judge whether external code changed it (replacing polling). The editor lives as long as the item, so
    ///   keeping it here cleans it up when the item is freed.
    /// </summary>
    property DisplayText: string read FDisplayText write FDisplayText;
  end;

  /// <summary>Default editor that shows and edits integer/float/string/character properties as free text.</summary>
  TTextInspectorEditor = class(TInspectorEditor)
  public
    /// <summary>A string property opens a text edit window with the '...' button (lines are separated by LF in the value).</summary>
    function  Edit: Boolean; override;
    function  GetAttributes: TInspectorEditorAttributes; override;
    /// <summary>Uses free text input (iekText) as the in-place edit control.</summary>
    function  GetEditKind: TInspectorEditKind; override;
    /// <summary>Converts the string to the property type and sets it. False if it cannot be converted.</summary>
    function  SetValueText(const AText: string): Boolean; override;
  end;

  /// <summary>Editor that shows and edits an enumeration property as a drop-down list.</summary>
  TEnumInspectorEditor = class(TInspectorEditor)
  public
    /// <summary>Sorts the drop-down items by name (ieaSortValues).</summary>
    function  GetAttributes: TInspectorEditorAttributes; override;
    /// <summary>Uses a select-only drop-down (iekDropDown) as the in-place edit control.</summary>
    function  GetEditKind: TInspectorEditKind; override;
    /// <summary>Fills all members of the enumeration by name and puts the ordinals in Objects[].</summary>
    procedure GetValues(AList: TStrings); override;
    /// <summary>Converts the enumeration name string to an ordinal and sets it. False for an unknown name.</summary>
    function  SetValueText(const AText: string): Boolean; override;
  end;

  /// <summary>Editor for Boolean properties only. Toggled with the check box at the left of the value cell.</summary>
  TBoolInspectorEditor = class(TEnumInspectorEditor)
  public
    /// <summary>Returns False if the value is empty, otherwise the Boolean value.</summary>
    function  Checked: Boolean; override;
    /// <summary>Sets the inverted check state and returns True if the set was accepted.</summary>
    function  ExtraClick: Boolean; override;
    /// <summary>Adds the check box (ieaCheckBox) to the basic traits.</summary>
    function  GetAttributes: TInspectorEditorAttributes; override;
    procedure GetValues(AList: TStrings); override;
    function  SetValueText(const AText: string): Boolean; override;
  end;

  /// <summary>Editor that shows and toggles one set element (iikSetElement) with a check box.</summary>
  TSetElementInspectorEditor = class(TInspectorEditor)
  public
    /// <summary>Returns True if the element is in the set. False if the value is empty.</summary>
    function  Checked: Boolean; override;
    /// <summary>Sets the element's inclusion inverted.</summary>
    function  ExtraClick: Boolean; override;
    /// <summary>Gives only the check box trait (ieaCheckBox).</summary>
    function  GetAttributes: TInspectorEditorAttributes; override;
    /// <summary>No in-place editing (iekNone): edited only by the check box.</summary>
    function  GetEditKind: TInspectorEditKind; override;
    /// <summary>Returns inclusion as the string 'True' or 'False'.</summary>
    function  GetValueText: string; override;
  end;

  /// <summary>
  ///   Editor for object (tkClass) and set (tkSet) container properties. No direct editing; only child expansion.
  /// </summary>
  TClassInspectorEditor = class(TInspectorEditor)
  public
    /// <summary>Gives only the child property expansion trait (ieaSubProperties).</summary>
    function  GetAttributes: TInspectorEditorAttributes; override;
    /// <summary>No direct editing (iekNone).</summary>
    function  GetEditKind: TInspectorEditKind; override;
  end;

  /// <summary>
  ///   Property pointing to another component (PopupMenu, DataSource, FocusControl …): like Delphi, pick a fitting
  ///   component of the same form from a list. A component that is part of its own body (csSubComponent) is expanded
  ///   and edited like an object.
  /// </summary>
  TComponentRefInspectorEditor = class(TInspectorEditor)
  private
    function  EditedComponent: TComponent;
    function  ExternalValue: string;
    function  IsPart: Boolean;
    function  PropertyName: string;
  protected
    /// <summary>Whether to list a component that fits the declared type. Descendants narrow it for properties with broad types.</summary>
    function  Accepts(AComponent: TComponent): Boolean; virtual;
    /// <summary>Components of other modules have no object, so they are filtered by class.</summary>
    function  AcceptsClass(AClass: TClass): Boolean; virtual;
  public
    /// <summary>Selectable components: those of the edited component's owner (form), sorted by name.</summary>
    function  Candidates: TArray<TComponent>;
    function  GetAttributes: TInspectorEditorAttributes; override;
    function  GetEditKind: TInspectorEditKind; override;
    procedure GetValues(AList: TStrings); override;
    /// <summary>"Module.Name" if it points to another module.</summary>
    function  GetValueText: string; override;
    /// <summary>Connects by name, and disconnects for (none).</summary>
    function  SetValueText(const AText: string): Boolean; override;
  end;

  /// <summary>PopupMenu: only menus the control can pop up.</summary>
  TPopupMenuRefEditor = class(TComponentRefInspectorEditor)
  protected
    function  AcceptsClass(AClass: TClass): Boolean; override;
  end;

  /// <summary>Images: image lists only (that of TActionList is declared as TComponent).</summary>
  TImagesRefEditor = class(TComponentRefInspectorEditor)
  protected
    function  AcceptsClass(AClass: TClass): Boolean; override;
  end;

  /// <summary>TPageControl.ActivePage: only pages of that page control.</summary>
  TActivePageRefEditor = class(TComponentRefInspectorEditor)
  protected
    function  Accepts(AComponent: TComponent): Boolean; override;
    function  AcceptsClass(AClass: TClass): Boolean; override;
  end;

  /// <summary>
  ///   Editor for event (tkMethod) properties. Shows the name of the connected method, and disconnects with empty
  ///   string input. Filling the list (form designer integration) is outside v1 scope and extended by the consumer.
  /// </summary>
  TMethodInspectorEditor = class(TInspectorEditor)
  public
    /// <summary>Uses a free input combo (iekComboText). The list is not filled (v1).</summary>
    function  GetEditKind: TInspectorEditKind; override;
    /// <summary>Returns the connected method name. Empty string if not connected or the owner is not a component.</summary>
    function  GetValueText: string; override;
    /// <summary>An empty string disconnects. Other strings are not accepted and False is returned.</summary>
    function  SetValueText(const AText: string): Boolean; override;
  end;

  /// <summary>
  ///   TColor property editor. Draws a color chip at the left of the value cell (ieaColorChip), and a chip click or the
  ///   ... button opens the color dialog. The drop-down is filled with color names and each item's color is carried in
  ///   Objects[] (the control draws a per-item chip preview), so a color can also be given as text.
  /// </summary>
  TColorInspectorEditor = class(TInspectorEditor)
  private
    FCollectList: TStrings;   // target collected by the GetValues callback (valid only during the call)
    procedure CollectColor(const AName: string);
    function  CurrentColor: TColor;
    function  TryTextToColor(const AText: string; out AColor: TColor): Boolean;
  public
    /// <summary>Returns the current value as the chip color.</summary>
    function  ChipColor: TColor; override;
    /// <summary>Picks a color with the color dialog and sets it. False if cancelled.</summary>
    function  Edit: Boolean; override;
    /// <summary>A color chip click opens the color dialog, like Edit.</summary>
    function  ExtraClick: Boolean; override;
    /// <summary>Gives the color chip (ieaColorChip) and dialog (ieaDialog) traits.</summary>
    function  GetAttributes: TInspectorEditorAttributes; override;
    /// <summary>Uses a combo (iekComboText) taking the color name list and free input.</summary>
    function  GetEditKind: TInspectorEditKind; override;
    /// <summary>Fills the color names registered in Vcl and puts each item's color in Objects[].</summary>
    procedure GetValues(AList: TStrings); override;
    /// <summary>Returns the current color as a ColorToString form string.</summary>
    function  GetValueText: string; override;
    /// <summary>Converts a color name or $00RRGGBB string to a color and sets it. False if it cannot be interpreted.</summary>
    function  SetValueText(const AText: string): Boolean; override;
  end;

  /// <summary>
  ///   TCursor property editor. Offers the cursor names registered in Screen.Cursors as a drop-down.
  /// </summary>
  TCursorInspectorEditor = class(TInspectorEditor)
  private
    FCollectList: TStrings;   // target collected by the GetValues callback (valid only during the call)
    procedure CollectCursor(const AName: string);
    function  CurrentCursor: TCursor;
    function  TryTextToCursor(const AText: string; out ACursor: TCursor): Boolean;
  public
    /// <summary>Uses a drop-down (iekDropDown) choosing only registered cursors. Free input is not accepted.</summary>
    function  GetEditKind: TInspectorEditKind; override;
    /// <summary>Fills the cursor names registered in Vcl.WinControls and puts the cursor values in Objects[].</summary>
    procedure GetValues(AList: TStrings); override;
    /// <summary>Returns the current cursor as a CursorToString form name.</summary>
    function  GetValueText: string; override;
    /// <summary>Converts a cursor name to a cursor value and sets it. False for an unregistered name.</summary>
    function  SetValueText(const AText: string): Boolean; override;
  end;

  /// <summary>
  ///   TShortCut property editor. Offers common combinations (modifiers × letters/function keys) as a drop-down and
  ///   also allows free input (iekComboText). An empty string means no shortcut (0).
  /// </summary>
  TShortCutInspectorEditor = class(TInspectorEditor)
  private
    function  CurrentShortCut: TShortCut;
  public
    /// <summary>Uses a combo (iekComboText) taking a list of common combinations and free input.</summary>
    function  GetEditKind: TInspectorEditKind; override;
    /// <summary>Fills the list of common shortcut combinations (modifiers × letters and function keys).</summary>
    procedure GetValues(AList: TStrings); override;
    /// <summary>Returns the current shortcut as a ShortCutToText form string. Empty if none.</summary>
    function  GetValueText: string; override;
    /// <summary>An empty string clears the shortcut (0). False if it cannot be interpreted.</summary>
    function  SetValueText(const AText: string): Boolean; override;
  end;

  /// <summary>
  ///   TFont property editor. The ... button (or double-click) opens the font dialog, and OK Assigns to the target font
  ///   object (not a property reassignment: TFont is a reference property).
  /// </summary>
  TFontInspectorEditor = class(TInspectorEditor)
  public
    /// <summary>Assigns the value chosen in the font dialog to the target TFont. False if cancelled or the hook refuses.</summary>
    function  Edit: Boolean; override;
    /// <summary>Gives the dialog (ieaDialog) and child expansion (ieaSubProperties) traits.</summary>
    function  GetAttributes: TInspectorEditorAttributes; override;
    /// <summary>No in-place editing (iekNone): edited only by the dialog.</summary>
    function  GetEditKind: TInspectorEditKind; override;
  end;

  /// <summary>
  ///   TStrings property editor. The ... button (or double-click) opens the string edit dialog.
  /// </summary>
  TStringsInspectorEditor = class(TInspectorEditor)
  public
    /// <summary>Updates the target TStrings in place with the string edit dialog. Goes through the veto hook before writing back.</summary>
    function  Edit: Boolean; override;
    /// <summary>Gives only the dialog trait (ieaDialog).</summary>
    function  GetAttributes: TInspectorEditorAttributes; override;
    /// <summary>No in-place editing (iekNone).</summary>
    function  GetEditKind: TInspectorEditKind; override;
  end;

  /// <summary>
  ///   TGraphic (TBitmap/TIcon/TPngImage…) property editor. The ... button (or double-click) opens the graphic edit
  ///   dialog. By class inheritance chain matching, all TGraphic descendants use this editor.
  /// </summary>
  TGraphicInspectorEditor = class(TInspectorEditor)
  public
    /// <summary>Updates the target TGraphic in place with the graphic edit dialog. Goes through the veto hook before writing back.</summary>
    function  Edit: Boolean; override;
    /// <summary>Gives only the dialog trait (ieaDialog).</summary>
    function  GetAttributes: TInspectorEditorAttributes; override;
    /// <summary>No in-place editing (iekNone).</summary>
    function  GetEditKind: TInspectorEditKind; override;
  end;

  /// <summary>
  ///   Property editor for the base library's picture (<c>Vcl.Base.Graphics.TPicture</c>): TImage.Picture and a form's
  ///   MDIBackground. The value is the picture's file name, and the ... button opens the graphic edit dialog.
  /// </summary>
  TPictureInspectorEditor = class(TInspectorEditor)
  public
    function  Edit: Boolean; override;
    function  GetAttributes: TInspectorEditorAttributes; override;
    function  GetEditKind: TInspectorEditKind; override;
    function  GetValueText: string; override;
  end;

  /// <summary>
  ///   TCollection property editor. TCollection.Items[] is not an RTTI property and cannot be reached by RTTI
  ///   expansion, so the ... button (or double-click) opens a dedicated collection dialog
  ///   (the counterpart of the Delphi IDE's collection editor). By class inheritance chain matching, all TCollection
  ///   descendants such as TOwnedCollection use this editor.
  /// </summary>
  TCollectionInspectorEditor = class(TInspectorEditor)
  protected
    function  CurrentCollection: TCollection;
  public
    /// <summary>Opens the collection edit dialog. The dialog edits directly, and the veto hook runs once before opening.</summary>
    function  Edit: Boolean; override;
    /// <summary>Gives only the dialog trait (ieaDialog).</summary>
    function  GetAttributes: TInspectorEditorAttributes; override;
    /// <summary>No in-place editing (iekNone).</summary>
    function  GetEditKind: TInspectorEditKind; override;
    /// <summary>Shows in the form '(class name, count)'. The basic text if not a collection.</summary>
    function  GetValueText: string; override;
  end;

/// <summary>Registers the editor class to use for the type that exactly matches ATypeInfo.</summary>
procedure RegisterInspectorEditor(ATypeInfo: PTypeInfo; AEditorClass: TInspectorEditorClass); overload;
/// <summary>Registers the editor class to use for tkClass properties of AClass (or its subclasses).</summary>
procedure RegisterInspectorEditor(AClass: TClass; AEditorClass: TInspectorEditorClass); overload;
/// <summary>
///   Delphi's <c>RegisterPropertyEditor</c>: among properties whose type is ATypeInfo (for class types, subclasses
///   included), registers the editor to use for APropertyName (empty string: any name) of AComponentClass (nil: any
///   class, subclasses included).
///   It takes precedence over type and class registration; the one with a name given, the nearer component class, then
///   the later registration wins, in that order.
///   When a package unloads, all its registrations are removed.
/// </summary>
procedure RegisterPropertyEditor(ATypeInfo: PTypeInfo; AComponentClass: TClass; const APropertyName: string;
  AEditorClass: TInspectorEditorClass);
/// <summary>
///   Registers the global fallback editor used for items without PropTypeInfo (manual source items, T11).
///   If not registered, TTextInspectorEditor is the default fallback.
/// </summary>
procedure RegisterFallbackInspectorEditor(AEditorClass: TInspectorEditorClass);
/// <summary>
///   Finds the editor class fitting an item.
///   Precedence: ① exact PTypeInfo → ② class inheritance chain (nearest ancestor) → ③ TypeKind default.
///   It does not crash even if AItem.PropTypeInfo is nil (manual source item) but returns the fallback.
/// </summary>
function FindInspectorEditorClass(AItem: TInspectorItem): TInspectorEditorClass;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows,
  Vcl.FormFile,
  Vcl.WinControls,
  Vcl.Menus,
  Vcl.Dialogs,
  System.Lang,
  Vcl.DialogService,
  Vcl.Controls,
  Vcl.ImgList,
  Vcl.PageControl,
  Vcl.Inspector.Rtti,
  Vcl.Inspector.Dialogs;
{$ENDREGION}

resourcestring
  SInspectorItemCount = '(%s, %d개)';

type
  TPropertyEditorEntry = record
    TypeInfo: PTypeInfo;
    ComponentClass: TClass;
    PropertyName: string;
    EditorClass: TInspectorEditorClass;
  end;

var
  { a type's (a class's) registrations, the last one the editor: a package that took over one and goes gives it
    back }
  GClassEditors: TDictionary<TClass, TArray<TInspectorEditorClass>>;
  GFallbackEditorClass: TInspectorEditorClass;
  GPropertyEditors: TArray<TPropertyEditorEntry>;
  GTypeEditors: TDictionary<PTypeInfo, TArray<TInspectorEditorClass>>;

procedure RegisterInspectorEditor(ATypeInfo: PTypeInfo; AEditorClass: TInspectorEditorClass);
begin
  var Editors: TArray<TInspectorEditorClass> := nil;
  GTypeEditors.TryGetValue(ATypeInfo, Editors);
  GTypeEditors.AddOrSetValue(ATypeInfo, Editors + [AEditorClass]);
end;

procedure RegisterInspectorEditor(AClass: TClass; AEditorClass: TInspectorEditorClass);
begin
  var Editors: TArray<TInspectorEditorClass> := nil;
  GClassEditors.TryGetValue(AClass, Editors);
  GClassEditors.AddOrSetValue(AClass, Editors + [AEditorClass]);
end;

procedure RegisterPropertyEditor(ATypeInfo: PTypeInfo; AComponentClass: TClass; const APropertyName: string;
  AEditorClass: TInspectorEditorClass);
begin
  var Entry: TPropertyEditorEntry;
  Entry.TypeInfo := ATypeInfo;
  Entry.ComponentClass := AComponentClass;
  Entry.PropertyName := APropertyName;
  Entry.EditorClass := AEditorClass;
  GPropertyEditors := GPropertyEditors + [Entry];
end;

function ClassDepth(AClass: TClass): Integer;
begin
  Result := 0;
  while Assigned(AClass) do
  begin
    Inc(Result);
    AClass := AClass.ClassParent;
  end;
end;

{ RegisterPropertyEditor's for the item, nil none }
function PropertyEditorFor(AItem: TInspectorItem): TInspectorEditorClass;
begin
  Result := nil;
  var Best := -1;
  for var Entry in GPropertyEditors do
  begin
    if Entry.TypeInfo <> AItem.PropTypeInfo then
      if (Entry.TypeInfo = nil) or (Entry.TypeInfo^.Kind <> tkClass) or (AItem.PropTypeInfo^.Kind <> tkClass) or
        not GetTypeData(AItem.PropTypeInfo)^.ClassType.InheritsFrom(GetTypeData(Entry.TypeInfo)^.ClassType) then
        Continue;
    if Assigned(Entry.ComponentClass) and
      not (Assigned(AItem.Instance) and AItem.Instance.InheritsFrom(Entry.ComponentClass)) then
      Continue;
    if (Entry.PropertyName <> '') and not SameText(Entry.PropertyName, AItem.Name) then
      Continue;
    var Score := ClassDepth(Entry.ComponentClass);
    if Entry.PropertyName <> '' then
      Inc(Score, 1000);
    if Score >= Best then
    begin
      Best := Score;
      Result := Entry.EditorClass;
    end;
  end;
end;

{ AEditors without the ones in AModule }
function EditorsOutside(const AEditors: TArray<TInspectorEditorClass>; AModule: HMODULE): TArray<TInspectorEditorClass>;
begin
  Result := nil;
  for var Editor in AEditors do
    if not InModule(Editor, AModule) then
      Result := Result + [Editor];
end;

{ a package going: its editors and the ones registered for its types forgotten - they point into its image }
procedure InspectorEditorsModuleUnload(AModule: HMODULE);
begin
  for var Info in GTypeEditors.Keys.ToArray do
  begin
    var Kept: TArray<TInspectorEditorClass> := nil;
    if not InModule(Info, AModule) then
      Kept := EditorsOutside(GTypeEditors[Info], AModule);
    if Length(Kept) = 0 then
      GTypeEditors.Remove(Info)
    else
      GTypeEditors[Info] := Kept;
  end;
  for var Key in GClassEditors.Keys.ToArray do
  begin
    var Kept: TArray<TInspectorEditorClass> := nil;
    if not InModule(Key, AModule) then
      Kept := EditorsOutside(GClassEditors[Key], AModule);
    if Length(Kept) = 0 then
      GClassEditors.Remove(Key)
    else
      GClassEditors[Key] := Kept;
  end;
  var Entries: TArray<TPropertyEditorEntry> := nil;
  for var Entry in GPropertyEditors do
    if not InModule(Entry.EditorClass, AModule) and
      not (Assigned(Entry.TypeInfo) and InModule(Entry.TypeInfo, AModule)) and
      not (Assigned(Entry.ComponentClass) and InModule(Entry.ComponentClass, AModule)) then
      Entries := Entries + [Entry];
  GPropertyEditors := Entries;
  if Assigned(GFallbackEditorClass) and InModule(GFallbackEditorClass, AModule) then
    GFallbackEditorClass := nil;
end;

procedure RegisterFallbackInspectorEditor(AEditorClass: TInspectorEditorClass);
begin
  GFallbackEditorClass := AEditorClass;
end;

function FindInspectorEditorClass(AItem: TInspectorItem): TInspectorEditorClass;
begin
  Result := nil;

  if AItem.Kind = iikCategory then
  begin
    Exit;
  end;

  if AItem.Kind = iikSetElement then
  begin
    Result := TSetElementInspectorEditor;
    Exit;
  end;

  if AItem.Kind = iikEvent then
  begin
    Result := TMethodInspectorEditor;
    Exit;
  end;

  if not Assigned(AItem.PropTypeInfo) then
  begin
    if Assigned(GFallbackEditorClass) then
    begin
      Result := GFallbackEditorClass;
    end
    else
    begin
      Result := TTextInspectorEditor;
    end;

    Exit;
  end;

  Result := PropertyEditorFor(AItem);
  if Assigned(Result) then
  begin
    Exit;
  end;

  var LEditors: TArray<TInspectorEditorClass>;
  if GTypeEditors.TryGetValue(AItem.PropTypeInfo, LEditors) then
  begin
    Exit(LEditors[High(LEditors)]);
  end;

  if AItem.PropTypeInfo.Kind = tkClass then
  begin
    var LClass := GetTypeData(AItem.PropTypeInfo)^.ClassType;
    while Assigned(LClass) do
    begin
      if GClassEditors.TryGetValue(LClass, LEditors) then
      begin
        Exit(LEditors[High(LEditors)]);
      end;

      LClass := LClass.ClassParent;
    end;

    Result := TClassInspectorEditor;
    Exit;
  end;

  case AItem.PropTypeInfo.Kind of
    tkBool:
      Result := TBoolInspectorEditor;
    tkEnumeration:
      begin
        if AItem.PropTypeInfo = TypeInfo(Boolean) then
        begin
          Result := TBoolInspectorEditor;
        end
        else
        begin
          Result := TEnumInspectorEditor;
        end;
      end;
    tkSet:
      begin
        Result := TClassInspectorEditor;
      end;
  else
    Result := TTextInspectorEditor;
  end;
end;

{$REGION 'TInspectorEditor'}
constructor TInspectorEditor.Create(AInspector: TComponent; AItem: TInspectorItem;
  const ASource: IInspectorSource; AHook: TInspectorSetValueHook);
begin
  inherited Create;
  FInspector := AInspector;
  FItem := AItem;
  FSource := ASource;
  FHook := AHook;
end;

function TInspectorEditor.AllowDialogChange: Boolean;
begin
  Result := True;
  if not Assigned(FHook) then
  begin
    Exit;
  end;

  // 참조 프로퍼티라 값을 재대입하지는 않는다 — 훅에는 현재 객체를 담은 TValue 를 넘겨
  // 거부(False) 여부만 판단하게 한다.
  var LValue := GetValue;
  Result := FHook(FItem, LValue);
end;

function TInspectorEditor.Checked: Boolean;
begin
  Result := False;
end;

function TInspectorEditor.ChipColor: TColor;
begin
  Result := clNone;
end;

function TInspectorEditor.DrawValueItem(AD2D: TD2DCanvas; AIndex: Integer;
  const AText: string; const ARect: TRect; ATextColor: TColor): Boolean;
begin
  // 기본 에디터는 값이 그림이 아니다 — 기본 렌더에 맡긴다.
  Result := False;
end;

function TInspectorEditor.Edit: Boolean;
begin
  Result := False;
end;

function TInspectorEditor.ExtraClick: Boolean;
begin
  Result := False;
end;

function TInspectorEditor.GetAttributes: TInspectorEditorAttributes;
begin
  Result := [];
end;

function TInspectorEditor.GetEditKind: TInspectorEditKind;
begin
  Result := iekNone;
end;

function TInspectorEditor.GetValue: TValue;
begin
  Result := FSource.GetValue(FItem);
end;

procedure TInspectorEditor.GetValues(AList: TStrings);
begin
  // 기본: 드롭다운 없음(하위 클래스가 필요 시 재정의)
end;

function TInspectorEditor.GetValueText: string;
begin
  Result := FSource.GetValueText(FItem);
end;

function TInspectorEditor.SetValueRaw(const AValue: TValue): Boolean;
begin
  Result := False;
  var LValue := AValue;
  if Assigned(FHook) then
  begin
    if not FHook(FItem, LValue) then
    begin
      Exit;
    end;
  end;

  Result := FSource.SetValue(FItem, LValue);
end;

function TInspectorEditor.SetValueText(const AText: string): Boolean;
begin
  Result := False;   // 기본: 텍스트로부터 변환 불가(하위 클래스가 재정의)
end;
{$ENDREGION}

{$REGION 'TTextInspectorEditor'}
function TTextInspectorEditor.GetAttributes: TInspectorEditorAttributes;
begin
  Result := [];
  if Assigned(Item.PropTypeInfo) and (Item.PropTypeInfo.Kind in [tkUString, tkString]) then
  begin
    Result := [ieaDialog];
  end;
end;

function TTextInspectorEditor.Edit: Boolean;
begin
  Result := False;
  if (not Assigned(Item.PropTypeInfo)) or (not (Item.PropTypeInfo.Kind in [tkUString, tkString])) then
  begin
    Exit;
  end;

  // 창은 줄 단위로 고친다. 값은 플랫폼의 줄바꿈과 무관하게 줄 사이를 LF 로 둔다(.form 과 같다).
  // 값이 비어 있어도 연다(빈 문자열을 처음 채우는 경우).
  var LValue := GetValue;
  var LLines := TStringList.Create;
  try
    if not LValue.IsEmpty then
    begin
      LLines.Text := LValue.AsString;
    end;
    if not TInspectorStringsDialog.Execute(LLines) then
    begin
      Exit;
    end;

    var LText := '';
    for var I := 0 to LLines.Count - 1 do
    begin
      LText := LText + (if I > 0 then #10 else '') + LLines[I];
    end;

    Result := SetValueRaw(TValue.From<string>(LText));
  finally
    LLines.Free;
  end;
end;

function TTextInspectorEditor.GetEditKind: TInspectorEditKind;
begin
  Result := iekText;
end;

function TTextInspectorEditor.SetValueText(const AText: string): Boolean;
begin
  Result := False;
  if not Assigned(Item.PropTypeInfo) then
  begin
    Exit;
  end;

  case Item.PropTypeInfo.Kind of
    tkInteger, tkInt64:
      begin
        var LIntValue: Int64;
        if not TryStrToInt64(AText, LIntValue) then
        begin
          Exit;
        end;

        Result := SetValueRaw(TValue.From<Int64>(LIntValue));
      end;
    tkFloat:
      begin
        var LFloatValue: Double;
        if not TryStrToFloat(AText, LFloatValue) then
        begin
          Exit;
        end;

        Result := SetValueRaw(TValue.From<Double>(LFloatValue));
      end;
    tkUString, tkString:
      begin
        Result := SetValueRaw(TValue.From<string>(AText));
      end;
    tkChar, tkWChar:
      begin
        if Length(AText) <> 1 then
        begin
          Exit;
        end;

        Result := SetValueRaw(TValue.From<Char>(AText[1]));
      end;
  end;
end;
{$ENDREGION}

{$REGION 'TEnumInspectorEditor'}
function TEnumInspectorEditor.GetAttributes: TInspectorEditorAttributes;
begin
  Result := [ieaSortValues];
end;

function TEnumInspectorEditor.GetEditKind: TInspectorEditKind;
begin
  Result := iekDropDown;
end;

procedure TEnumInspectorEditor.GetValues(AList: TStrings);
begin
  if not Assigned(Item.PropTypeInfo) then
  begin
    Exit;
  end;

  var LTypeData := GetTypeData(Item.PropTypeInfo);
  if not Assigned(LTypeData) then
  begin
    Exit;
  end;

  for var I := LTypeData.MinValue to LTypeData.MaxValue do
  begin
    AList.AddObject(GetEnumName(Item.PropTypeInfo, I), TObject(NativeInt(I)));
  end;
end;

function TEnumInspectorEditor.SetValueText(const AText: string): Boolean;
begin
  Result := False;
  if not Assigned(Item.PropTypeInfo) then
  begin
    Exit;
  end;

  var LOrdinal := GetEnumValue(Item.PropTypeInfo, AText);
  if LOrdinal < 0 then
  begin
    Exit;
  end;

  Result := SetValueRaw(TValue.FromOrdinal(Item.PropTypeInfo, LOrdinal));
end;
{$ENDREGION}

{$REGION 'TBoolInspectorEditor'}
function TBoolInspectorEditor.Checked: Boolean;
begin
  Result := False;
  var LValue := GetValue;
  if LValue.IsEmpty then
  begin
    Exit;
  end;

  Result := LValue.AsBoolean;
end;

function TBoolInspectorEditor.ExtraClick: Boolean;
begin
  Result := SetValueRaw(TValue.FromOrdinal(Item.PropTypeInfo, Ord(not Checked)));
end;

function TBoolInspectorEditor.GetAttributes: TInspectorEditorAttributes;
begin
  Result := inherited GetAttributes + [ieaCheckBox];
end;

procedure TBoolInspectorEditor.GetValues(AList: TStrings);
begin
  AList.Add('False');
  AList.Add('True');
end;

function TBoolInspectorEditor.SetValueText(const AText: string): Boolean;
begin
  if SameText(AText, 'True') then
    Exit(SetValueRaw(TValue.FromOrdinal(Item.PropTypeInfo, 1)));
  if SameText(AText, 'False') then
    Exit(SetValueRaw(TValue.FromOrdinal(Item.PropTypeInfo, 0)));
  Result := False;
end;
{$ENDREGION}

{$REGION 'TSetElementInspectorEditor'}
function TSetElementInspectorEditor.Checked: Boolean;
begin
  Result := False;
  var LValue := GetValue;
  if LValue.IsEmpty then
  begin
    Exit;
  end;

  Result := LValue.AsBoolean;
end;

function TSetElementInspectorEditor.ExtraClick: Boolean;
begin
  Result := SetValueRaw(TValue.From<Boolean>(not Checked));
end;

function TSetElementInspectorEditor.GetAttributes: TInspectorEditorAttributes;
begin
  Result := [ieaCheckBox];
end;

function TSetElementInspectorEditor.GetEditKind: TInspectorEditKind;
begin
  Result := iekNone;
end;

function TSetElementInspectorEditor.GetValueText: string;
begin
  Result := BoolToStr(Checked, True);
end;
{$ENDREGION}

{$REGION 'TClassInspectorEditor'}
function TClassInspectorEditor.GetAttributes: TInspectorEditorAttributes;
begin
  Result := [ieaSubProperties];
end;

function TClassInspectorEditor.GetEditKind: TInspectorEditKind;
begin
  Result := iekNone;
end;
{$ENDREGION}

{$REGION 'TMethodInspectorEditor'}
function TMethodInspectorEditor.GetEditKind: TInspectorEditKind;
begin
  Result := iekComboText;
end;

function TMethodInspectorEditor.GetValueText: string;
begin
  Result := '';
  var LValue := GetValue;
  if LValue.IsEmpty then
  begin
    Exit;
  end;

  { 주의: <b>메서드 포인터만</b> TMethod 다 — 익명 메서드 이벤트(reference to)는 인터페이스라
    AsType<TMethod> 가 형 변환 오류를 낸다(그리는 도중이면 인스펙터가 죽는다). 원시 값을 직접 꺼낸다. }
  if (LValue.Kind <> tkMethod) or (LValue.DataSize <> SizeOf(TMethod)) then
  begin
    Exit;
  end;

  var LMethod: TMethod;
  LValue.ExtractRawData(@LMethod);
  if not Assigned(LMethod.Code) then
  begin
    Exit;
  end;

  var LComponent: TComponent := nil;
  if Item.Instance is TComponent then
  begin
    LComponent := TComponent(Item.Instance);
  end;

  if not Assigned(LComponent) then
  begin
    Exit;
  end;

  if Assigned(LComponent.Owner) then
  begin
    Result := LComponent.Owner.MethodName(LMethod.Code);
  end
  else
  begin
    Result := LComponent.MethodName(LMethod.Code);
  end;
end;

function TMethodInspectorEditor.SetValueText(const AText: string): Boolean;
begin
  Result := False;
  if AText <> '' then
  begin
    Exit;   // v1: 메서드 지정(자동완성)은 미지원 — 클리어만 지원(폼 디자이너 연동은 소비자가 확장)
  end;

  var LEmpty: TMethod;
  LEmpty.Code := nil;
  LEmpty.Data := nil;
  Result := SetValueRaw(TValue.From<TMethod>(LEmpty));
end;
{$ENDREGION}

{$REGION 'TColorInspectorEditor'}
function TColorInspectorEditor.ChipColor: TColor;
begin
  Result := CurrentColor;
end;

procedure TColorInspectorEditor.CollectColor(const AName: string);
begin
  if not Assigned(FCollectList) then
  begin
    Exit;
  end;

  var LColor: TColor;
  if not TryTextToColor(AName, LColor) then
  begin
    Exit;
  end;

  // 항목별 칩 미리보기용 — 컨트롤(TInspectorComboEdit.InitDropItem)이 Objects[] 의 색을 읽는다.
  FCollectList.AddObject(AName, TObject(NativeInt(LColor)));
end;

function TColorInspectorEditor.CurrentColor: TColor;
begin
  Result := clNone;
  var LValue := GetValue;
  if LValue.IsEmpty then
  begin
    Exit;
  end;

  Result := TColor(LValue.AsOrdinal);
end;

function TColorInspectorEditor.Edit: Boolean;
begin
  { 주의: 자체 색 대화상자를 쓴다 — 속성 편집기는 인스펙터 안에서 열리므로 OS 창(밝기만 테마를
    따르는)보다 테마가 완전히 맞는 쪽이 맞다. }
  var LColor := CurrentColor;
  Result := TDialogService.SelectColor(LColor) and SetValueRaw(TValue.From<TColor>(LColor));
end;

function TColorInspectorEditor.ExtraClick: Boolean;
begin
  Result := Edit;   // 색상칩 클릭 = ... 버튼과 동일(색상 다이얼로그)
end;

function TColorInspectorEditor.GetAttributes: TInspectorEditorAttributes;
begin
  Result := [ieaColorChip, ieaDialog];
end;

function TColorInspectorEditor.GetEditKind: TInspectorEditKind;
begin
  Result := iekComboText;   // 색 이름 목록 + 자유 입력($00RRGGBB)
end;

procedure TColorInspectorEditor.GetValues(AList: TStrings);
begin
  if not Assigned(AList) then
  begin
    Exit;
  end;

  FCollectList := AList;
  try
    Vcl.Graphics.GetColorValues(CollectColor);
  finally
    FCollectList := nil;
  end;
end;

function TColorInspectorEditor.GetValueText: string;
begin
  Result := ColorToString(CurrentColor);
end;

function TColorInspectorEditor.SetValueText(const AText: string): Boolean;
begin
  Result := False;
  var LColor: TColor;
  if not TryTextToColor(AText, LColor) then
  begin
    Exit;   // StringToColor 는 실패 시 예외를 던진다 — 반드시 가드한 경로로만 변환한다.
  end;

  Result := SetValueRaw(TValue.From<TColor>(LColor));
end;

function TColorInspectorEditor.TryTextToColor(const AText: string; out AColor: TColor): Boolean;
begin
  Result := False;
  AColor := clNone;

  var LText := AText.Trim;
  if LText = '' then
  begin
    Exit;
  end;

  var LIdent: Integer := 0;
  if IdentToColor(LText, LIdent) then
  begin
    AColor := TColor(LIdent);
    Result := True;
    Exit;
  end;

  // clXxx 식별자가 아니면 숫자($00RRGGBB / 10진)로 해석한다.
  var LNumber: Integer := 0;
  Result := TryStrToInt(LText, LNumber);
  if Result then
  begin
    AColor := TColor(LNumber);
  end;
end;
{$ENDREGION}

{$REGION 'TCursorInspectorEditor'}
procedure TCursorInspectorEditor.CollectCursor(const AName: string);
begin
  if not Assigned(FCollectList) then
  begin
    Exit;
  end;

  var LCursor: TCursor;
  if not TryTextToCursor(AName, LCursor) then
  begin
    Exit;
  end;

  FCollectList.AddObject(AName, TObject(NativeInt(LCursor)));
end;

function TCursorInspectorEditor.CurrentCursor: TCursor;
begin
  Result := crDefault;
  var LValue := GetValue;
  if LValue.IsEmpty then
  begin
    Exit;
  end;

  Result := TCursor(LValue.AsOrdinal);
end;

function TCursorInspectorEditor.GetEditKind: TInspectorEditKind;
begin
  Result := iekDropDown;   // 등록된 커서만 유효 — 자유 입력 금지
end;

procedure TCursorInspectorEditor.GetValues(AList: TStrings);
begin
  if not Assigned(AList) then
  begin
    Exit;
  end;

  FCollectList := AList;
  try
    Vcl.WinControls.GetCursorValues(CollectCursor);
  finally
    FCollectList := nil;
  end;
end;

function TCursorInspectorEditor.GetValueText: string;
begin
  Result := CursorToString(CurrentCursor);
end;

function TCursorInspectorEditor.SetValueText(const AText: string): Boolean;
begin
  Result := False;
  var LCursor: TCursor;
  if not TryTextToCursor(AText, LCursor) then
  begin
    Exit;   // StringToCursor 는 미등록 이름에 예외/이상값을 준다 — 가드한 경로로만 변환한다.
  end;

  Result := SetValueRaw(TValue.From<TCursor>(LCursor));
end;

function TCursorInspectorEditor.TryTextToCursor(const AText: string; out ACursor: TCursor): Boolean;
begin
  Result := False;
  ACursor := crDefault;

  var LText := AText.Trim;
  if LText = '' then
  begin
    Exit;
  end;

  var LIdent: Integer := 0;
  if IdentToCursor(LText, LIdent) then
  begin
    ACursor := TCursor(LIdent);
    Result := True;
    Exit;
  end;

  var LNumber: Integer := 0;
  Result := TryStrToInt(LText, LNumber) and (LNumber >= Low(TCursor)) and (LNumber <= High(TCursor));
  if Result then
  begin
    ACursor := TCursor(LNumber);
  end;
end;
{$ENDREGION}

{$REGION 'TShortCutInspectorEditor'}
function TShortCutInspectorEditor.CurrentShortCut: TShortCut;
begin
  Result := 0;
  var LValue := GetValue;
  if LValue.IsEmpty then
  begin
    Exit;
  end;

  Result := TShortCut(LValue.AsOrdinal);
end;

function TShortCutInspectorEditor.GetEditKind: TInspectorEditKind;
begin
  Result := iekComboText;   // 자주 쓰는 조합 목록 + 자유 입력('Ctrl+Shift+P')
end;

procedure TShortCutInspectorEditor.GetValues(AList: TStrings);
const
  // 수식키 조합 — 없음/Ctrl/Shift/Alt 및 그 조합.
  MODIFIERS: array[0..7] of TShortCut = (
    0,
    scCtrl,
    scShift,
    scAlt,
    scCtrl or scShift,
    scCtrl or scAlt,
    scShift or scAlt,
    scCtrl or scShift or scAlt
  );
  // 기능키·편집키 — 문자키(A~Z)는 아래에서 따로 채운다.
  KEYS: array[0..21] of Word = (
    VK_F1, VK_F2, VK_F3, VK_F4, VK_F5, VK_F6,
    VK_F7, VK_F8, VK_F9, VK_F10, VK_F11, VK_F12,
    VK_INSERT, VK_DELETE, VK_BACK, VK_TAB, VK_RETURN, VK_ESCAPE,
    VK_SPACE, VK_HOME, VK_END, VK_PRIOR
  );
begin
  if not Assigned(AList) then
  begin
    Exit;
  end;

  AList.Add('');   // 단축키 없음(0)

  for var I := Low(MODIFIERS) to High(MODIFIERS) do
  begin
    for var LKey := Ord('A') to Ord('Z') do
    begin
      var LText := ShortCutToText(TShortCut(LKey) or MODIFIERS[I]);
      if LText <> '' then
      begin
        AList.Add(LText);
      end;
    end;

    for var J := Low(KEYS) to High(KEYS) do
    begin
      var LText := ShortCutToText(TShortCut(KEYS[J]) or MODIFIERS[I]);
      if LText <> '' then
      begin
        AList.Add(LText);
      end;
    end;
  end;
end;

function TShortCutInspectorEditor.GetValueText: string;
begin
  Result := ShortCutToText(CurrentShortCut);
end;

function TShortCutInspectorEditor.SetValueText(const AText: string): Boolean;
begin
  Result := False;

  var LText := AText.Trim;
  if LText = '' then
  begin
    Result := SetValueRaw(TValue.From<TShortCut>(0));   // 단축키 해제
    Exit;
  end;

  var LShortCut := TextToShortCut(LText);
  if LShortCut = 0 then
  begin
    Exit;   // 해석 불가 — 값을 바꾸지 않는다(예외를 던지지 않는다)
  end;

  Result := SetValueRaw(TValue.From<TShortCut>(LShortCut));
end;
{$ENDREGION}

{$REGION 'TFontInspectorEditor'}
function TFontInspectorEditor.Edit: Boolean;
begin
  Result := False;
  var LValue := GetValue;
  if LValue.IsEmpty or (not LValue.IsObject) then
  begin
    Exit;
  end;

  if not (LValue.AsObject is TFont) then
  begin
    Exit;
  end;

  var LFont := TFont(LValue.AsObject);
  var LPicked := TFont.Create;
  try
    LPicked.Assign(LFont);
    if not TDialogService.SelectFont(LPicked) then
    begin
      Exit;
    end;

    // 주의: Assign 은 SetValueRaw 를 거치지 않는다 — veto 훅(OnItemSetValue)을 명시 호출해야
    //   소비자의 잠금이 뚫리지 않는다.
    if not AllowDialogChange then
    begin
      Exit;
    end;

    // 주의: 프로퍼티 재대입이 아니라 대상 폰트 객체에 Assign — TFont 는 참조 프로퍼티다.
    LFont.Assign(LPicked);
    Result := True;
  finally
    LPicked.Free;
  end;
end;

function TFontInspectorEditor.GetAttributes: TInspectorEditorAttributes;
begin
  Result := [ieaDialog, ieaSubProperties];
end;

function TFontInspectorEditor.GetEditKind: TInspectorEditKind;
begin
  Result := iekNone;   // 인플레이스 편집 없음 — 다이얼로그로만 편집
end;
{$ENDREGION}

{$REGION 'TComponentRefInspectorEditor'}
type
  { an item's owner (a collection item's component) }
  TPersistentAccess = class(TPersistent);

function TComponentRefInspectorEditor.EditedComponent: TComponent;
begin
  var LCurrent: TObject := Item.Instance;
  while Assigned(LCurrent) and not (LCurrent is TComponent) and (LCurrent is TPersistent) do
  begin
    LCurrent := TPersistentAccess(LCurrent).GetOwner;
  end;

  Result := if LCurrent is TComponent then TComponent(LCurrent) else nil;
end;

function TComponentRefInspectorEditor.IsPart: Boolean;
begin
  var LValue := GetValue;
  Result := (LValue.TypeInfo <> nil) and (LValue.AsObject is TComponent) and
    (csSubComponent in TComponent(LValue.AsObject).ComponentStyle);
end;

function TComponentRefInspectorEditor.Accepts(AComponent: TComponent): Boolean;
begin
  Result := AcceptsClass(AComponent.ClassType);
end;

function TComponentRefInspectorEditor.AcceptsClass(AClass: TClass): Boolean;
begin
  Result := True;
end;

function TComponentRefInspectorEditor.PropertyName: string;
begin
  Result := if Assigned(Item.RttiProp) then Item.RttiProp.Name else Item.Name;
end;

function TComponentRefInspectorEditor.ExternalValue: string;
begin
  var LValue := GetValue;
  Result := '';
  if (LValue.TypeInfo <> nil) and (LValue.AsObject = nil) then
  begin
    Result := FormExternalRefs.Value(Item.Instance, PropertyName);
  end;
end;

function TComponentRefInspectorEditor.GetValueText: string;
begin
  Result := ExternalValue;
  if Result = '' then
  begin
    Result := inherited GetValueText;
  end;
end;

function TComponentRefInspectorEditor.Candidates: TArray<TComponent>;
begin
  Result := nil;
  var LEdited := EditedComponent;
  if (LEdited = nil) or (Item.PropTypeInfo = nil) then
  begin
    Exit;
  end;

  var LRoot := if Assigned(LEdited.Owner) then LEdited.Owner else LEdited;
  var LWanted := GetTypeData(Item.PropTypeInfo)^.ClassType;
  var LNames := TStringList.Create;
  try
    for var I := 0 to LRoot.ComponentCount - 1 do
    begin
      var LComponent := LRoot.Components[I];
      if (LComponent <> LEdited) and (LComponent.Name <> '') and LComponent.InheritsFrom(LWanted) and Accepts(LComponent) then
      begin
        LNames.AddObject(LComponent.Name, LComponent);
      end;
    end;

    LNames.Sort;
    SetLength(Result, LNames.Count);
    for var I := 0 to LNames.Count - 1 do
    begin
      Result[I] := TComponent(LNames.Objects[I]);
    end;
  finally
    LNames.Free;
  end;
end;

function TComponentRefInspectorEditor.GetAttributes: TInspectorEditorAttributes;
begin
  Result := [];
  if IsPart then
  begin
    Include(Result, ieaSubProperties);
  end;
end;

function TComponentRefInspectorEditor.GetEditKind: TInspectorEditKind;
begin
  Result := if IsPart then iekNone else iekDropDown;
end;

procedure TComponentRefInspectorEditor.GetValues(AList: TStrings);
begin
  AList.Add(SRes(@SInspectorValueNone));
  for var LComponent in Candidates do
  begin
    AList.AddObject(LComponent.Name, LComponent);
  end;

  var LEdited := EditedComponent;
  if Assigned(FormModuleMembers) and Assigned(LEdited) and (Item.PropTypeInfo <> nil) then
  begin
    var LWanted := GetTypeData(Item.PropTypeInfo)^.ClassType;
    for var LMember in FormModuleMembers(LEdited) do
    begin
      if LMember.ComponentClass.InheritsFrom(LWanted) and AcceptsClass(LMember.ComponentClass) then
      begin
        AList.Add(LMember.Reference);
      end;
    end;
  end;
end;

function TComponentRefInspectorEditor.SetValueText(const AText: string): Boolean;
begin
  Result := False;
  var LChosen: TComponent := nil;
  var LEdited := EditedComponent;
  var LRoot: TComponent := nil;
  if Assigned(LEdited) then
  begin
    LRoot := if Assigned(LEdited.Owner) then LEdited.Owner else LEdited;
  end;

  var LExternal := '';
  if (Pos('.', AText) > 0) and Assigned(FormModuleMembers) and Assigned(LEdited) then
  begin
    for var LMember in FormModuleMembers(LEdited) do
    begin
      if SameText(LMember.Reference, AText) then
      begin
        LExternal := LMember.Reference;
      end;
    end;

    if LExternal = '' then
    begin
      Exit;
    end;
  end
  else if not SameText(AText, SRes(@SInspectorValueNone)) and (AText <> '') then
  begin
    for var LComponent in Candidates do
    begin
      if SameText(LComponent.Name, AText) then
      begin
        LChosen := LComponent;
      end;
    end;

    if LChosen = nil then
    begin
      Exit;
    end;
  end;

  { 이름을 먼저 두고 값을 쓴다 — 값을 쓰면 디자이너가 곧바로 폼 파일 글을 만든다 }
  var LBefore := FormExternalRefs.Value(Item.Instance, PropertyName);
  FormExternalRefs.Put(Item.Instance, LRoot, PropertyName, LExternal);
  var LValue: TValue;
  TValue.Make(@LChosen, Item.PropTypeInfo, LValue);
  Result := SetValueRaw(LValue);
  if not Result then
  begin
    FormExternalRefs.Put(Item.Instance, LRoot, PropertyName, LBefore);
  end;
end;

function TPopupMenuRefEditor.AcceptsClass(AClass: TClass): Boolean;
begin
  Result := AClass.GetInterfaceEntry(IControlContextMenu) <> nil;
end;

function TImagesRefEditor.AcceptsClass(AClass: TClass): Boolean;
begin
  Result := AClass.InheritsFrom(TImageList);
end;

function TActivePageRefEditor.Accepts(AComponent: TComponent): Boolean;
begin
  Result := (AComponent is TPageTabSheet) and (TPageTabSheet(AComponent).PageControl = Item.Instance);
end;

function TActivePageRefEditor.AcceptsClass(AClass: TClass): Boolean;
begin
  Result := False;
end;
{$ENDREGION}

{$REGION 'TStringsInspectorEditor'}
function TStringsInspectorEditor.Edit: Boolean;
begin
  Result := False;
  var LValue := GetValue;
  if LValue.IsEmpty or (not LValue.IsObject) then
  begin
    Exit;
  end;

  if not (LValue.AsObject is TStrings) then
  begin
    Exit;
  end;

  // 대상 객체를 그 자리에서 갱신한다(TStrings 는 참조 프로퍼티).
  // 되쓰기 직전 veto 훅(OnItemSetValue)을 태운다 — Assign 은 SetValueRaw 를 거치지 않는다.
  Result := TInspectorStringsDialog.Execute(TStrings(LValue.AsObject),
    function: Boolean
    begin
      Result := AllowDialogChange;
    end);
end;

function TStringsInspectorEditor.GetAttributes: TInspectorEditorAttributes;
begin
  Result := [ieaDialog];
end;

function TStringsInspectorEditor.GetEditKind: TInspectorEditKind;
begin
  Result := iekNone;
end;
{$ENDREGION}

{$REGION 'TGraphicInspectorEditor'}
function TGraphicInspectorEditor.Edit: Boolean;
begin
  Result := False;
  var LValue := GetValue;
  if LValue.IsEmpty or (not LValue.IsObject) then
  begin
    Exit;
  end;

  if not (LValue.AsObject is TGraphic) then
  begin
    Exit;
  end;

  // 되쓰기 직전 veto 훅(OnItemSetValue)을 태운다 — Assign 은 SetValueRaw 를 거치지 않는다.
  Result := TInspectorGraphicDialog.Execute(TGraphic(LValue.AsObject),
    function: Boolean
    begin
      Result := AllowDialogChange;
    end);
end;

function TGraphicInspectorEditor.GetAttributes: TInspectorEditorAttributes;
begin
  Result := [ieaDialog];
end;

function TGraphicInspectorEditor.GetEditKind: TInspectorEditKind;
begin
  Result := iekNone;
end;
{$ENDREGION}

{$REGION 'TPictureInspectorEditor'}
function TPictureInspectorEditor.Edit: Boolean;
begin
  Result := False;
  var LValue := GetValue;
  if LValue.IsEmpty or (not LValue.IsObject) or not (LValue.AsObject is Vcl.Base.Graphics.TPicture) then
  begin
    Exit;
  end;

  // 되쓰기 직전 veto 훅(OnItemSetValue)을 태운다 — Assign 은 SetValueRaw 를 거치지 않는다.
  Result := TInspectorGraphicDialog.Execute(Vcl.Base.Graphics.TPicture(LValue.AsObject),
    function: Boolean
    begin
      Result := AllowDialogChange;
    end);
end;

function TPictureInspectorEditor.GetAttributes: TInspectorEditorAttributes;
begin
  Result := [ieaDialog];
end;

function TPictureInspectorEditor.GetEditKind: TInspectorEditKind;
begin
  Result := iekNone;
end;

function TPictureInspectorEditor.GetValueText: string;
begin
  var LValue := GetValue;
  if LValue.IsEmpty or (not LValue.IsObject) or not (LValue.AsObject is Vcl.Base.Graphics.TPicture) then
  begin
    Exit(inherited GetValueText);
  end;

  var LPicture := Vcl.Base.Graphics.TPicture(LValue.AsObject);
  if LPicture.Empty then
    Result := SRes(@SInspectorValueNone)
  else if LPicture.SourceName <> '' then
    Result := ExtractFileName(LPicture.SourceName.Replace('/', '\'))
  else
    Result := '(' + LPicture.ClassName + ')';
end;
{$ENDREGION}

{$REGION 'TCollectionInspectorEditor'}
function TCollectionInspectorEditor.CurrentCollection: TCollection;
begin
  Result := nil;
  var LValue := GetValue;
  if LValue.IsEmpty or (not LValue.IsObject) then
  begin
    Exit;
  end;

  if not (LValue.AsObject is TCollection) then
  begin
    Exit;
  end;

  Result := TCollection(LValue.AsObject);
end;

function TCollectionInspectorEditor.Edit: Boolean;
begin
  Result := False;
  var LCollection := CurrentCollection;
  if not Assigned(LCollection) then
  begin
    Exit;
  end;

  // 컬렉션은 다이얼로그가 직접(live) 편집한다 — 되쓰기 시점이 없으므로 veto 훅(OnItemSetValue)은
  // 다이얼로그를 열기 전에 한 번만 태운다(거부되면 열리지 않는다).
  Result := TInspectorCollectionDialog.Execute(LCollection,
    function: Boolean
    begin
      Result := AllowDialogChange;
    end);
end;

function TCollectionInspectorEditor.GetAttributes: TInspectorEditorAttributes;
begin
  Result := [ieaDialog];
end;

function TCollectionInspectorEditor.GetEditKind: TInspectorEditKind;
begin
  Result := iekNone;   // 인플레이스 편집 없음 — 다이얼로그로만 편집
end;

function TCollectionInspectorEditor.GetValueText: string;
begin
  var LCollection := CurrentCollection;
  if not Assigned(LCollection) then
  begin
    Result := inherited GetValueText;
    Exit;
  end;

  Result := Format(SRes(@SInspectorItemCount), [LCollection.ClassName, LCollection.Count]);
end;
{$ENDREGION}

var
  InspectorEditorsResStrings: array[0..0] of TResStringItem;

initialization
  InspectorEditorsResStrings[0].Res := @SInspectorItemCount; InspectorEditorsResStrings[0].Name := 'SInspectorItemCount';
  RegisterLangStrings('Vcl.Inspector.Editors', InspectorEditorsResStrings);

  GClassEditors := TDictionary<TClass, TArray<TInspectorEditorClass>>.Create;
  GTypeEditors := TDictionary<PTypeInfo, TArray<TInspectorEditorClass>>.Create;
  AddModuleUnloadProc(InspectorEditorsModuleUnload);

  // 주의: TColor/TCursor/TShortCut 은 모두 Integer 별칭이지만 각각 고유한 PTypeInfo 를 가지므로
  //   정확 매칭이 동작한다. 등록하지 않으면 tkInteger → 텍스트 에디터로 떨어진다.
  RegisterInspectorEditor(TypeInfo(TColor), TColorInspectorEditor);
  RegisterInspectorEditor(TypeInfo(TCursor), TCursorInspectorEditor);
  RegisterInspectorEditor(TypeInfo(TShortCut), TShortCutInspectorEditor);

  // 클래스 등록은 상속 체인 매칭 — TGraphic 하나로 TBitmap/TIcon/TPngImage 가 모두 걸린다.
  RegisterInspectorEditor(TFont, TFontInspectorEditor);
  RegisterInspectorEditor(TStrings, TStringsInspectorEditor);
  RegisterInspectorEditor(TGraphic, TGraphicInspectorEditor);
  RegisterInspectorEditor(Vcl.Base.Graphics.TPicture, TPictureInspectorEditor);

  // 다른 컴포넌트를 가리키는 프로퍼티는 모두 목록에서 고른다. 타입이 넓은 것은 이름으로 좁힌다.
  RegisterInspectorEditor(TComponent, TComponentRefInspectorEditor);
  RegisterPropertyEditor(TypeInfo(TComponent), nil, 'PopupMenu', TPopupMenuRefEditor);
  RegisterPropertyEditor(TypeInfo(TComponent), nil, 'Images', TImagesRefEditor);
  RegisterPropertyEditor(TypeInfo(TPageTabSheet), TPageControl, 'ActivePage', TActivePageRefEditor);
  // TCollection.Items[] 는 RTTI 프로퍼티가 아니다 — 전용 다이얼로그로만 편집한다(TOwnedCollection 포함).
  RegisterInspectorEditor(TCollection, TCollectionInspectorEditor);

finalization
  UnregisterLangStrings(InspectorEditorsResStrings);
  RemoveModuleUnloadProc(InspectorEditorsModuleUnload);
  FreeAndNil(GTypeEditors);
  FreeAndNil(GClassEditors);

end.
