/// <summary>
///   List actions: copy or move selected items to another list, delete, select all, clear selection. Plus actions that
///   fill list controls (<see cref="TStaticListAction"/>, <see cref="TVirtualListAction"/>).
/// </summary>
unit Vcl.ListActns;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Generics.Collections,
  Vcl.ActionList,
  Vcl.WinControls,
  Vcl.StdActns;
{$ENDREGION}

type
  /// <summary>List command. The name is stored in form files, so add only at the end.</summary>
  TListCommand = (lcNone, lcCopy, lcMove, lcDelete, lcSelectAll, lcClearSelection);

  /// <summary>Action on the selected items of a list. Targets are <c>TListBox</c> and <c>TListView</c>.</summary>
  /// <remarks>In a virtual list where the app holds the items, copy, move and delete are grayed.</remarks>
  TListAction = class(TControlAction)
  private
    FCommand: TListCommand;
    FConfirm: Boolean;
    FDestination: TControl;
    procedure SetCommand(AValue: TListCommand);
    procedure SetDestination(AValue: TControl);
    function CanDo(AList: TControl): Boolean;
    procedure SendTo(AList: TControl; AMoves: Boolean);
  protected
    function TargetClass: TControlClass; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    /// <summary>Delete and move are done only on a fixed list or the list with focus.</summary>
    function NeedsChosenTarget: Boolean; override;
    function HandlesTarget(Target: TObject): Boolean; override;
    procedure UpdateTarget(Target: TObject); override;
    procedure ExecuteTarget(Target: TObject); override;
    /// <summary>Default caption of the command.</summary>
    class function CommandCaption(ACommand: TListCommand): string; static;
    /// <summary>Default icon of the command.</summary>
    class function CommandIcon(ACommand: TListCommand): string; static;
    /// <summary>Creates the action and links it to a button or menu item.</summary>
    class function Bind(AClient: TObject; AList: TControl; ACommand: TListCommand): TListAction; static;
  published
    /// <summary>List command. Choosing it fills caption, hint and icon if they are empty or default.</summary>
    property Command: TListCommand read FCommand write SetCommand default lcNone;
    /// <summary>Asks before deleting (on by default).</summary>
    property Confirm: Boolean read FConfirm write FConfirm default True;
    /// <summary>List to copy or move to. The two commands are grayed if none.</summary>
    property Destination: TControl read FDestination write SetDestination;
  end;

  /// <summary>An item of the list was chosen.</summary>
  TListItemSelectedEvent = procedure(Sender: TObject; AIndex: Integer) of object;

  /// <summary>
  ///   Base of actions that fill lists. Combos, list boxes and list views whose <c>Action</c> is this action all show
  ///   the same items, and choosing in one makes the others follow.
  /// </summary>
  /// <remarks>Items are put in only at run time: they do not remain in the controls in the form file.</remarks>
  TCustomListAction = class(TCustomAction)
  private
    FItemIndex: Integer;
    { the index the clients were given last: another one in a client is the user's }
    FShownIndex: Integer;
    FVersion: Integer;
    { what each client has been filled with }
    FFilled: TDictionary<TObject, Integer>;
    FSyncing: Boolean;
    FOnItemSelected: TListItemSelectedEvent;
    procedure SetItemIndex(AValue: Integer);
    procedure Fill(AClient: TControl);
  protected
    procedure Change; override;
    function GetCount: Integer; virtual; abstract;
    procedure GetItem(AIndex: Integer; out ACaption, AIconName: string; out AImageIndex: Integer); virtual; abstract;
    /// <summary>The items changed: refills the controls at the next idle.</summary>
    procedure ItemsChanged;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    function Update: Boolean; override;
    /// <summary>Syncs the connected controls now. Called automatically at idle.</summary>
    procedure Sync;
    /// <summary>Number of items.</summary>
    property Count: Integer read GetCount;
  published
    property Enabled;
    property HelpContext;
    property Hint;
    property Visible;
    /// <summary>Selected item. -1 if none.</summary>
    property ItemIndex: Integer read FItemIndex write SetItemIndex default -1;
    /// <summary>The user chose an item in a connected control. Changes by code are not reported.</summary>
    property OnItemSelected: TListItemSelectedEvent read FOnItemSelected write FOnItemSelected;
    property OnHint;
    property OnUpdate;
  end;

  /// <summary>Item of <see cref="TStaticListAction"/>.</summary>
  TActionListItem = class(TCollectionItem)
  private
    FCaption: string;
    FIconName: string;
    FImageIndex: Integer;
    FValue: string;
    procedure SetCaption(const AValue: string);
    procedure SetIconName(const AValue: string);
    procedure SetImageIndex(AValue: Integer);
  protected
    function GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;
    procedure Assign(ASource: TPersistent); override;
  published
    property Caption: string read FCaption write SetCaption;
    /// <summary>SVG icon name. Not used in combos.</summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>Picture to use from the control's <c>Images</c>. Not used in combos.</summary>
    property ImageIndex: Integer read FImageIndex write SetImageIndex default -1;
    /// <summary>Value attached to the item. Not shown on screen.</summary>
    property Value: string read FValue write FValue;
  end;

  TStaticListAction = class;

  /// <summary>Items of <see cref="TStaticListAction"/>.</summary>
  TActionListItems = class(TOwnedCollection)
  private
    function GetItem(AIndex: Integer): TActionListItem;
  protected
    procedure Update(AItem: TCollectionItem); override;
  public
    function Add(const ACaption: string; const AValue: string = ''): TActionListItem; overload;
    property Items[AIndex: Integer]: TActionListItem read GetItem; default;
  end;

  /// <summary>Action filling the list with items defined at design time.</summary>
  TStaticListAction = class(TCustomListAction)
  private
    FItems: TActionListItems;
    procedure SetItems(AValue: TActionListItems);
  protected
    function GetCount: Integer; override;
    procedure GetItem(AIndex: Integer; out ACaption, AIconName: string; out AImageIndex: Integer); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  published
    property Items: TActionListItems read FItems write SetItems;
  end;

  TListItemCountEvent = procedure(Sender: TObject; var ACount: Integer) of object;
  TListItemTextEvent = procedure(Sender: TObject; AIndex: Integer; var ACaption, AIconName: string; var AImageIndex: Integer) of object;

  /// <summary>Action filling the list by asking for items through events. When the item count changes it asks again by itself; call <see cref="Refresh"/> if only the contents changed.</summary>
  TVirtualListAction = class(TCustomListAction)
  private
    FCount: Integer;
    FOnGetItem: TListItemTextEvent;
    FOnGetItemCount: TListItemCountEvent;
  protected
    function GetCount: Integer; override;
    procedure GetItem(AIndex: Integer; out ACaption, AIconName: string; out AImageIndex: Integer); override;
  public
    function Update: Boolean; override;
    /// <summary>Asks for the items again.</summary>
    procedure Refresh;
  published
    property OnGetItem: TListItemTextEvent read FOnGetItem write FOnGetItem;
    property OnGetItemCount: TListItemCountEvent read FOnGetItemCount write FOnGetItemCount;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Lang,
  Vcl.ComboBox,
  Vcl.ListBox,
  Vcl.ListView,
  Vcl.TaskDialog;
{$ENDREGION}

{ ---- TListAction ---- }

class function TListAction.CommandCaption(ACommand: TListCommand): string;
begin
  case ACommand of
    lcCopy: Result := SLangDef('action.list.copy', '항목 복사');
    lcMove: Result := SLangDef('action.list.move', '항목 이동');
    lcDelete: Result := SLangDef('action.list.delete', '항목 삭제');
    lcSelectAll: Result := SLangDef('action.list.selectall', '항목 모두 선택');
    lcClearSelection: Result := SLangDef('action.list.clearselection', '선택 해제');
  else
    Result := '';
  end;
end;

class function TListAction.CommandIcon(ACommand: TListCommand): string;
const
  Icons: array[TListCommand] of string = ('', 'copy', 'chevron-right', 'trash', 'select-all', 'close');
begin
  Result := Icons[ACommand];
end;

constructor TListAction.Create(AOwner: TComponent);
begin
  inherited;
  FConfirm := True;
end;

function TListAction.TargetClass: TControlClass;
begin
  Result := TControl;
end;

procedure TListAction.SetCommand(AValue: TListCommand);
begin
  if FCommand = AValue then
    Exit;
  var OldCaption := CommandCaption(FCommand);
  var OldIcon := CommandIcon(FCommand);
  FCommand := AValue;
  ApplyDefaultCaption(Self, OldCaption, CommandCaption(FCommand));
  ApplyDefaultIcon(Self, OldIcon, CommandIcon(FCommand));
end;

function IsList(AControl: TObject): Boolean;
begin
  Result := (AControl is TCustomListBox) or (AControl is TCustomListView);
end;

procedure TListAction.SetDestination(AValue: TControl);
begin
  if FDestination = AValue then
    Exit;
  if Assigned(AValue) and not IsList(AValue) then
    raise EArgumentException.CreateFmt(SLangDef('action.list.notlist', '%s 은(는) 목록이 아닙니다'), [AValue.ClassName]);
  if Assigned(FDestination) then
    FDestination.RemoveFreeNotification(Self);
  FDestination := AValue;
  if Assigned(FDestination) then
    FDestination.FreeNotification(Self);
end;

procedure TListAction.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;
  if (AOperation = opRemove) and (AComponent = FDestination) then
    FDestination := nil;
end;

function TListAction.NeedsChosenTarget: Boolean;
begin
  Result := FCommand in [lcMove, lcDelete];
end;

function TListAction.HandlesTarget(Target: TObject): Boolean;
begin
  Result := (FCommand <> lcNone) and IsList(ResolveTarget(Target)) and inherited HandlesTarget(Target);
end;

function SelectedOf(AList: TControl): Integer;
begin
  Result := if AList is TCustomListBox then TCustomListBox(AList).SelectedCount else TCustomListView(AList).SelectedCount;
end;

{ its items are its own }
function HasOwnItems(AList: TControl): Boolean;
begin
  Result := not (AList is TCustomListBox) or TCustomListBox(AList).CanModifyItems;
end;

function TListAction.CanDo(AList: TControl): Boolean;
begin
  if not IsList(AList) then
    Exit(False);
  case FCommand of
    lcCopy, lcMove:
      Result := Assigned(FDestination) and (FDestination <> AList) and HasOwnItems(AList) and HasOwnItems(FDestination) and
        (SelectedOf(AList) > 0);
    lcDelete: Result := HasOwnItems(AList) and (SelectedOf(AList) > 0);
    lcSelectAll:
      Result := if AList is TCustomListBox then TCustomListBox(AList).MultiSelect and (TCustomListBox(AList).Items.Count > 0)
        else TCustomListView(AList).MultiSelect and (TCustomListView(AList).Items.Count > 0);
    lcClearSelection: Result := SelectedOf(AList) > 0;
  else
    Result := False;
  end;
end;

procedure TListAction.SendTo(AList: TControl; AMoves: Boolean);

  procedure Put(const ACaption, AIconName: string; AImageIndex: Integer; AIsChecked: Boolean; AData: TObject; AOwnsData: Boolean;
    ASubItems: TStrings; ASource: TPersistent);
  begin
    if FDestination is TCustomListView then
    begin
      var Item := TCustomListView(FDestination).Items.Add(ACaption);
      Item.IconName := AIconName;
      Item.ImageIndex := AImageIndex;
      Item.Checked := AIsChecked;
      Item.Data := AData;
      Item.OwnsData := AOwnsData;
      if Assigned(ASubItems) then
        Item.SubItems.Assign(ASubItems);
    end
    else if ASource is Vcl.ListBox.TListItem then
    begin
      var Item := TCustomListBox(FDestination).Items.Add(ACaption);
      Item.Assign(ASource);
      Item.Data := AData;
    end
    else
    begin
      var Item := TCustomListBox(FDestination).Items.Add(ACaption);
      Item.IconName := AIconName;
      Item.ImageIndex := AImageIndex;
      Item.Checked := AIsChecked;
      Item.Data := AData;
    end;
  end;

begin
  if AList is TCustomListBox then
  begin
    for var Index in TCustomListBox(AList).SelectedIndices do
    begin
      var Item := TCustomListBox(AList).Items[Index];
      Put(Item.Caption, Item.IconName, Item.ImageIndex, Item.Checked, Item.Data, False, nil, Item);
    end;
  end
  else
    for var Index in TCustomListView(AList).SelectedIndices do
    begin
      var Item := TCustomListView(AList).Items[Index];
      { an object has one owner: it goes with the item that moves, and a list box keeps none }
      var Data: TObject := Item.Data;
      var Owned := Item.OwnsData;
      if Owned then
        if AMoves and (FDestination is TCustomListView) then
          Item.OwnsData := False
        else
        begin
          Data := nil;
          Owned := False;
        end;
      Put(Item.Caption, Item.IconName, Item.ImageIndex, Item.Checked, Data, Owned, Item.SubItems, nil);
    end;
  if AMoves then
    if AList is TCustomListBox then
      TCustomListBox(AList).DeleteAndSelectNext
    else
      TCustomListView(AList).DeleteAndSelectNext;
end;

procedure TListAction.UpdateTarget(Target: TObject);
begin
  Enabled := CanDo(ResolveTarget(Target));
end;

procedure TListAction.ExecuteTarget(Target: TObject);
begin
  var List := ResolveTarget(Target);
  if not CanDo(List) then
    Exit;
  case FCommand of
    lcCopy: SendTo(List, False);
    lcMove: SendTo(List, True);
    lcDelete:
      if not FConfirm or ConfirmDanger(SLangDef('action.list.delete.confirm', '고른 항목을 지울까요?')) then
        if List is TCustomListBox then
          TCustomListBox(List).DeleteAndSelectNext
        else
          TCustomListView(List).DeleteAndSelectNext;
    lcSelectAll:
      if List is TCustomListBox then
        TCustomListBox(List).SelectAll
      else
        TCustomListView(List).SelectAll;
    lcClearSelection:
      if List is TCustomListBox then
        TCustomListBox(List).ClearSelection
      else
        TCustomListView(List).ClearSelection;
  end;
end;

class function TListAction.Bind(AClient: TObject; AList: TControl; ACommand: TListCommand): TListAction;
begin
  Result := TListAction.Create(ActionOwner(AClient, AList));
  Result.Control := AList;
  Result.Command := ACommand;
  LinkAction(AClient, Result);
end;

{ ---- TCustomListAction ---- }

type
  TLinkAccess = class(TControlActionLink);

constructor TCustomListAction.Create(AOwner: TComponent);
begin
  inherited;
  FItemIndex := -1;
  FShownIndex := -1;
  FVersion := 1;
  FFilled := TDictionary<TObject, Integer>.Create;
end;

destructor TCustomListAction.Destroy;
begin
  inherited;
  FreeAndNil(FFilled);
end;

procedure TCustomListAction.Change;
begin
  inherited;
  { a link gives its control the caption again: what a combo shows is gone }
  ItemsChanged;
end;

procedure TCustomListAction.ItemsChanged;
begin
  Inc(FVersion);
end;

procedure TCustomListAction.SetItemIndex(AValue: Integer);
begin
  if AValue < -1 then
    AValue := -1;
  if AValue = FItemIndex then
    Exit;
  FItemIndex := AValue;
  { the clients are given it, also when the user chose there since }
  if not FSyncing then
    ItemsChanged;
end;

function IndexIn(AClient: TControl): Integer;
begin
  if AClient is TCustomComboBox then
    Result := TCustomComboBox(AClient).ItemIndex
  else if AClient is TCustomListBox then
    Result := TCustomListBox(AClient).SelectedIndex
  else
    Result := TCustomListView(AClient).SelectedIndex;
end;

procedure ShowIndexIn(AClient: TControl; AIndex: Integer);
begin
  if IndexIn(AClient) = AIndex then
    Exit;
  if AClient is TCustomComboBox then
    TCustomComboBox(AClient).ItemIndex := AIndex
  else if AClient is TCustomListBox then
    TCustomListBox(AClient).SelectedIndex := AIndex
  else
    TCustomListView(AClient).SelectedIndex := AIndex;
end;

procedure TCustomListAction.Fill(AClient: TControl);
begin
  var Text, Icon: string;
  var Image: Integer;
  if AClient is TCustomComboBox then
  begin
    var Lines := TCustomComboBox(AClient).Items;
    Lines.BeginUpdate;
    try
      Lines.Clear;
      for var I := 0 to Count - 1 do
      begin
        GetItem(I, Text, Icon, Image);
        Lines.Add(Text);
      end;
    finally
      Lines.EndUpdate;
    end;
  end
  else if AClient is TCustomListBox then
  begin
    var Lines := TCustomListBox(AClient).Items;
    Lines.BeginUpdate;
    try
      Lines.Clear;
      for var I := 0 to Count - 1 do
      begin
        GetItem(I, Text, Icon, Image);
        var Item := Lines.Add(Text);
        Item.IconName := Icon;
        Item.ImageIndex := Image;
      end;
    finally
      Lines.EndUpdate;
    end;
  end
  else
  begin
    var Lines := TCustomListView(AClient).Items;
    Lines.BeginUpdate;
    try
      Lines.Clear;
      for var I := 0 to Count - 1 do
      begin
        GetItem(I, Text, Icon, Image);
        var Item := Lines.Add(Text);
        Item.IconName := Icon;
        Item.ImageIndex := Image;
      end;
    finally
      Lines.EndUpdate;
    end;
  end;
end;

procedure TCustomListAction.Sync;
begin
  if FSyncing or ([csDesigning, csLoading, csDestroying] * ComponentState <> []) then
    Exit;
  var Chosen := -1;
  FSyncing := True;
  try
    var Lists: TArray<TControl> := nil;
    for var I := 0 to ClientCount - 1 do
      if Clients[I] is TControlActionLink then
      begin
        var Client: TObject := TLinkAccess(Clients[I]).FClient;
        if (Client is TCustomComboBox) or IsList(Client) then
          Lists := Lists + [TControl(Client)];
      end;
    var Filled := TDictionary<TObject, Integer>.Create;
    for var List in Lists do
    begin
      var Version: Integer;
      if not FFilled.TryGetValue(List, Version) then
        Version := 0;
      { one that is up to date may have another choice than it was given }
      if (Version = FVersion) and (IndexIn(List) <> FShownIndex) and (Chosen < 0) then
      begin
        FItemIndex := IndexIn(List);
        Chosen := FItemIndex;
      end;
      Filled.Add(List, Version);
    end;
    FFilled.Free;
    FFilled := Filled;
    if FItemIndex >= Count then
      FItemIndex := -1;
    for var List in Lists do
    begin
      if FFilled[List] <> FVersion then
        Fill(List);
      ShowIndexIn(List, FItemIndex);
      FFilled[List] := FVersion;
    end;
    FShownIndex := FItemIndex;
  finally
    FSyncing := False;
  end;
  if (Chosen >= 0) and Assigned(FOnItemSelected) then
    FOnItemSelected(Self, Chosen);
end;

function TCustomListAction.Update: Boolean;
begin
  Result := inherited Update;
  Sync;
end;

{ ---- the static list ---- }

constructor TActionListItem.Create(ACollection: TCollection);
begin
  FImageIndex := -1;
  inherited;
end;

procedure TActionListItem.Assign(ASource: TPersistent);
begin
  if not (ASource is TActionListItem) then
  begin
    inherited;
    Exit;
  end;
  var Source := TActionListItem(ASource);
  FCaption := Source.Caption;
  FIconName := Source.IconName;
  FImageIndex := Source.ImageIndex;
  FValue := Source.Value;
  Changed(False);
end;

function TActionListItem.GetDisplayName: string;
begin
  Result := if FCaption <> '' then FCaption else inherited GetDisplayName;
end;

procedure TActionListItem.SetCaption(const AValue: string);
begin
  FCaption := AValue;
  Changed(False);
end;

procedure TActionListItem.SetIconName(const AValue: string);
begin
  FIconName := AValue;
  Changed(False);
end;

procedure TActionListItem.SetImageIndex(AValue: Integer);
begin
  FImageIndex := AValue;
  Changed(False);
end;

function TActionListItems.GetItem(AIndex: Integer): TActionListItem;
begin
  Result := TActionListItem(inherited GetItem(AIndex));
end;

function TActionListItems.Add(const ACaption, AValue: string): TActionListItem;
begin
  Result := TActionListItem(inherited Add);
  Result.Caption := ACaption;
  Result.Value := AValue;
end;

procedure TActionListItems.Update(AItem: TCollectionItem);
begin
  inherited;
  if Owner is TStaticListAction then
    TStaticListAction(Owner).ItemsChanged;
end;

constructor TStaticListAction.Create(AOwner: TComponent);
begin
  inherited;
  FItems := TActionListItems.Create(Self, TActionListItem);
end;

destructor TStaticListAction.Destroy;
begin
  FreeAndNil(FItems);
  inherited;
end;

procedure TStaticListAction.SetItems(AValue: TActionListItems);
begin
  FItems.Assign(AValue);
end;

function TStaticListAction.GetCount: Integer;
begin
  Result := FItems.Count;
end;

procedure TStaticListAction.GetItem(AIndex: Integer; out ACaption, AIconName: string; out AImageIndex: Integer);
begin
  var Item := FItems[AIndex];
  ACaption := Item.Caption;
  AIconName := Item.IconName;
  AImageIndex := Item.ImageIndex;
end;

{ ---- TVirtualListAction ---- }

function TVirtualListAction.GetCount: Integer;
begin
  Result := FCount;
end;

procedure TVirtualListAction.GetItem(AIndex: Integer; out ACaption, AIconName: string; out AImageIndex: Integer);
begin
  ACaption := '';
  AIconName := '';
  AImageIndex := -1;
  if Assigned(FOnGetItem) then
    FOnGetItem(Self, AIndex, ACaption, AIconName, AImageIndex);
end;

function TVirtualListAction.Update: Boolean;
begin
  if not (csDesigning in ComponentState) and Assigned(FOnGetItemCount) then
  begin
    var Asked := 0;
    FOnGetItemCount(Self, Asked);
    if Asked < 0 then
      Asked := 0;
    if Asked <> FCount then
    begin
      FCount := Asked;
      ItemsChanged;
    end;
  end;
  Result := inherited Update;
end;

procedure TVirtualListAction.Refresh;
begin
  ItemsChanged;
end;

end.
