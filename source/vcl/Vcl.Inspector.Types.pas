/// <summary>
///   Common types of the Object Inspector: item nodes, source provider interface, exceptions, event types.
///   This unit does not refer to the control (Vcl.Inspector.pas) (to avoid cycles). The inspector instance is received
///   as TComponent and cast in the implementation.
/// </summary>
unit Vcl.Inspector.Types;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Rtti,
  System.TypInfo,
  System.Generics.Collections;
{$ENDREGION}

type
  /// <summary>Kind of inspector item.</summary>
  TInspectorItemKind = (
    iikCategory,     // category header row
    iikProperty,     // ordinary property
    iikSetElement,   // set element: check box
    iikEvent         // tkMethod: shown on the events tab
  );

  /// <summary>Inspector display page (tab).</summary>
  TInspectorPage = (
    ipProperties,
    ipEvents
  );

  /// <summary>General inspector error.</summary>
  EInspectorError = class(Exception);
  /// <summary>Value conversion/set error. Not used for normal input validation (parse failure returns Boolean).</summary>
  EInspectorValueError = class(EInspectorError);

  TInspectorItem = class;
  TInspectorItemList = TObjectList<TInspectorItem>;

  /// <summary>
  ///   Inspector item node. A real tree with parent/child links that owns its children (TObjectList).
  ///   The original zObjInspector's record + raw pointer (PPropItem) approach caused dangling and was dropped.
  /// </summary>
  TInspectorItem = class
  private
    FCaption: string;
    FChildren: TInspectorItemList;
    FChildrenBuilt: Boolean;
    FData: TObject;
    FExpandable: Boolean;
    FExpanded: Boolean;
    FInstance: TObject;
    FKind: TInspectorItemKind;
    FLevel: Integer;
    FMatchesFilter: Boolean;
    FName: string;
    FParent: TInspectorItem;
    FPropTypeInfo: PTypeInfo;
    FQualifiedName: string;
    FReadOnly: Boolean;
    FRttiProp: TRttiProperty;
    FSetOrdinal: Integer;

    function  GetHasChildren: Boolean;
  public
    constructor Create(AParent: TInspectorItem);
    destructor Destroy; override;

    /// <summary>Creates a child node, adds it to Children and returns it (Level computed automatically).</summary>
    function  AddChild: TInspectorItem;
    /// <summary>Whether the same instance as AInstance is already in the ancestor chain (circular reference check).</summary>
    function  HasAncestorInstance(AInstance: TObject): Boolean;

    /// <summary>Name shown in the inspector.</summary>
    property Caption: string read FCaption write FCaption;
    /// <summary>List of child items. Empty before lazy expansion.</summary>
    property Children: TInspectorItemList read FChildren;
    /// <summary>Whether children have already been created (lazy expansion flag).</summary>
    property ChildrenBuilt: Boolean read FChildrenBuilt write FChildrenBuilt;
    /// <summary>Slot reserved for the provider. The node does not own it (the provider is responsible for freeing).</summary>
    property Data: TObject read FData write FData;
    /// <summary>Whether the item can be expanded.</summary>
    property Expandable: Boolean read FExpandable write FExpandable;
    /// <summary>Whether it is expanded.</summary>
    property Expanded: Boolean read FExpanded write FExpanded;
    /// <summary>Whether there are child items.</summary>
    property HasChildren: Boolean read GetHasChildren;
    /// <summary>The object that actually owns this property.</summary>
    property Instance: TObject read FInstance write FInstance;
    /// <summary>Item kind (property or set element etc.).</summary>
    property Kind: TInspectorItemKind read FKind write FKind;
    /// <summary>Depth computed automatically relative to the parent.</summary>
    property Level: Integer read FLevel;
    /// <summary>Whether it matches the current filter (always True if the filter is empty).</summary>
    property MatchesFilter: Boolean read FMatchesFilter write FMatchesFilter;
    /// <summary>Property name.</summary>
    property Name: string read FName write FName;
    /// <summary>Parent item. nil for a top-level item.</summary>
    property Parent: TInspectorItem read FParent;
    /// <summary>RTTI type information of the property. Used to choose the editor.</summary>
    property PropTypeInfo: PTypeInfo read FPropTypeInfo write FPropTypeInfo;
    /// <summary>Key preserving expanded state. Not used for tree construction (the original's QName sorting trick was dropped).</summary>
    property QualifiedName: string read FQualifiedName write FQualifiedName;
    /// <summary>Whether the property is not writable.</summary>
    property ReadOnly: Boolean read FReadOnly write FReadOnly;
    /// <summary>RTTI information of the property. Used by the RTTI source to read and write the value.</summary>
    property RttiProp: TRttiProperty read FRttiProp write FRttiProp;
    /// <summary>Element ordinal of iikSetElement. -1 otherwise.</summary>
    property SetOrdinal: Integer read FSetOrdinal write FSetOrdinal;
  end;

  /// <summary>
  ///   Provider that supplies items and values to the inspector. The default implementations are TRttiInspectorSource
  ///   (RTTI) and TManualInspectorSource (manual items).
  /// </summary>
  IInspectorSource = interface
    ['{3C7F1B26-9A44-4E1D-9E3F-5B7C2D8A6E11}']
    /// <summary>Attaches to an inspector. AInspector is a TCustomObjectInspector.</summary>
    procedure Attach(AInspector: TComponent);
    /// <summary>Detaches from the inspector. The opposite of Attach.</summary>
    procedure Detach;
    /// <summary>Fills the top-level items into AItems (AItems is owned by the caller and already emptied).</summary>
    procedure BuildRoot(AItems: TInspectorItemList);
    /// <summary>Creates the children of AItem (called lazily at expansion). The provider blocks cycles.</summary>
    procedure BuildChildren(AItem: TInspectorItem);
    /// <summary>Returns the current value of AItem.</summary>
    function  GetValue(AItem: TInspectorItem): TValue;
    /// <summary>Sets the value. False on failure (does not raise).</summary>
    function  SetValue(AItem: TInspectorItem; const AValue: TValue): Boolean;
    /// <summary>String to show in the value cell. '(읽기 불가)' on read failure.</summary>
    function  GetValueText(AItem: TInspectorItem): string;
    /// <summary>Returns whether AItem is read-only.</summary>
    function  IsReadOnly(AItem: TInspectorItem): Boolean;
    /// <summary>Whether the value equals the default (if not, bold + nondefault color).</summary>
    function  IsDefaultValue(AItem: TInspectorItem): Boolean;
  end;

  /// <summary>Per-item veto event. Returning False cancels the action.</summary>
  TInspectorItemEvent = function(ASender: TObject; AItem: TInspectorItem): Boolean of object;
  /// <summary>Display name substitution.</summary>
  TInspectorCaptionEvent = function(ASender: TObject; AItem: TInspectorItem): string of object;
  /// <summary>Just before setting a value. Returning False cancels, and AValue may be altered.</summary>
  TInspectorSetValueEvent = function(ASender: TObject; AItem: TInspectorItem; var AValue: TValue): Boolean of object;
  /// <summary>When a row on the events tab is double-clicked (form designer integration).</summary>
  TInspectorEventDblClick = procedure(ASender: TObject; const AEventName: string) of object;
  /// <summary>Splitter position change. APos can be adjusted.</summary>
  TInspectorSplitterEvent = procedure(ASender: TObject; var APos: Integer) of object;

implementation

{$REGION 'TInspectorItem'}
constructor TInspectorItem.Create(AParent: TInspectorItem);
begin
  inherited Create;
  FParent := AParent;
  FChildren := TInspectorItemList.Create(True);
  FSetOrdinal := -1;
  FMatchesFilter := True;
  if Assigned(AParent) then
  begin
    FLevel := AParent.Level + 1;
  end
  else
  begin
    FLevel := 0;
  end;
end;

destructor TInspectorItem.Destroy;
begin
  FreeAndNil(FChildren);
  inherited;
end;

function TInspectorItem.AddChild: TInspectorItem;
begin
  Result := TInspectorItem.Create(Self);
  FChildren.Add(Result);
end;

function TInspectorItem.GetHasChildren: Boolean;
begin
  Result := FChildren.Count > 0;
end;

function TInspectorItem.HasAncestorInstance(AInstance: TObject): Boolean;
begin
  Result := False;
  if not Assigned(AInstance) then
  begin
    Exit;
  end;

  var LNode := FParent;
  while Assigned(LNode) do
  begin
    if LNode.Instance = AInstance then
    begin
      Result := True;
      Exit;
    end;

    LNode := LNode.Parent;
  end;
end;
{$ENDREGION}

end.
