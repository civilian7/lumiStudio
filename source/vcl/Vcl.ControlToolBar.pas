/// <summary>Toolbar that operates one control. Just set <c>Control</c> and that control's command buttons are
/// filled in and work at once.</summary>
unit Vcl.ControlToolBar;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Generics.Collections,
  Vcl.ActionList,
  Vcl.WinControls,
  Vcl.Bar,
  Vcl.ControlCommands;
{$ENDREGION}

type
  /// <summary>Toolbar that fills its buttons itself from the target control's commands. No separate actions or action
/// list need to be made.</summary>
  /// <remarks>
  ///   For controls that offer a command list (<c>ICommandProvider</c>), such as grid, list view, log view, vertical
  ///   grid, pivot and spreadsheet, that list appears; for other controls, the commands of the contracts they
  ///   implement (edit, view, navigation, find, export, print).
  ///   <para>App buttons put in <c>Items</c> are placed after the filled buttons. Filled buttons are not saved in the
  ///   form file.</para>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TControlToolBar = class(TToolBar)
  private
    FControl: TControl;
    FCommands: TStringList;
    FList: TControlCommands;
    FBuilt: TList<TToolItem>;
    FLangObserver: Integer;
    procedure ClearBuilt;
    procedure CommandsChanged(Sender: TObject);
    function GetCommands: TStrings;
    procedure SetCommands(AValue: TStrings);
    procedure SetControl(AValue: TControl);
    function IsCommandsStored: Boolean;
    function NewItem(AType: TToolItemType): TToolItem;
    procedure AddCommand(ACommand: TControlCommand);
  protected
    procedure Loaded; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    /// <summary>Fills the buttons again. Call when the list the control offers has changed.</summary>
    procedure Rebuild;
    /// <summary>The command's action: used to change the caption or wire it to another button too. nil if none.
/// </summary>
    /// <param name="AId">Command name.</param>
    /// <remarks>Warning: refilling frees it. Do not hold it for long.</remarks>
    function CommandAction(const AId: string): TCustomAction;
    /// <summary>All command names the control offers now (including those not shown by default, excluding those called
/// only through JSON).</summary>
    function CommandIds: TArray<string>;
  published
    /// <summary>Control to operate.</summary>
    property Control: TControl read FControl write SetControl;
    /// <summary>
    ///   Command names to show, one per line, in the order to place them. <c>-</c> is a separator. Left empty
    ///   (default), the default buttons the control decides appear.
    /// </summary>
    /// <remarks>Names the control does not have are skipped. <see cref="CommandIds"/> tells the usable names.
    /// </remarks>
    property Commands: TStrings read GetCommands write SetCommands stored IsCommandsStored;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Lang;
{$ENDREGION}

constructor TControlToolBar.Create(AOwner: TComponent);
begin
  inherited;
  FBuilt := TList<TToolItem>.Create;
  FCommands := TStringList.Create;
  FCommands.OnChange := CommandsChanged;
  FLangObserver := RegisterLanguageObserver(
    procedure
    begin
      Rebuild;
    end);
end;

destructor TControlToolBar.Destroy;
begin
  UnregisterLanguageObserver(FLangObserver);
  ClearBuilt;
  FreeAndNil(FBuilt);
  FreeAndNil(FCommands);
  inherited;
end;

procedure TControlToolBar.ClearBuilt;
begin
  { only what was made here: the buttons of the app stay }
  if Assigned(FBuilt) then
  begin
    for var I := FBuilt.Count - 1 downto 0 do
      FBuilt[I].Free;
    FBuilt.Clear;
  end;
  FreeAndNil(FList);
end;

procedure TControlToolBar.CommandsChanged(Sender: TObject);
begin
  Rebuild;
end;

function TControlToolBar.GetCommands: TStrings;
begin
  Result := FCommands;
end;

procedure TControlToolBar.SetCommands(AValue: TStrings);
begin
  FCommands.Assign(AValue);
end;

function TControlToolBar.IsCommandsStored: Boolean;
begin
  Result := FCommands.Count > 0;
end;

procedure TControlToolBar.SetControl(AValue: TControl);
begin
  if FControl = AValue then
    Exit;
  if Assigned(FControl) then
    FControl.RemoveFreeNotification(Self);
  FControl := AValue;
  if Assigned(FControl) then
    FControl.FreeNotification(Self);
  Rebuild;
end;

procedure TControlToolBar.Loaded;
begin
  inherited;
  Rebuild;
end;

procedure TControlToolBar.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;
  if (AOperation = opRemove) and (AComponent = FControl) then
  begin
    FControl := nil;
    if not (csDestroying in ComponentState) then
      Rebuild;
  end;
end;

function TControlToolBar.NewItem(AType: TToolItemType): TToolItem;
begin
  Result := TToolItem(Items.Add);
  Result.MarkBuiltIn;
  Result.ItemType := AType;
  Result.Index := FBuilt.Count;
  FBuilt.Add(Result);
end;

procedure TControlToolBar.AddCommand(ACommand: TControlCommand);
begin
  var Item: TToolItem;
  if ACommand.Folder = '' then
  begin
    Item := NewItem(tisButton);
    Item.Action := ACommand.Action;
    { the hint and the overflow menu read the item's own }
    Item.Caption := ACommand.Action.Caption;
    Item.Hint := ACommand.Action.Hint;
    if ACommand.Keys <> '' then
      Item.Hint := Item.Hint + ' (' + ACommand.Keys + ')';
    Exit;
  end;
  Item := nil;
  for var I := 0 to FBuilt.Count - 1 do
    if FBuilt[I].Name = ACommand.Folder then
      Item := FBuilt[I];
  if Item = nil then
  begin
    Item := NewItem(tisDropdown);
    Item.Name := ACommand.Folder;
    Item.Caption := ACommand.FolderCaption;
    Item.Hint := ACommand.FolderCaption;
    Item.IconName := ACommand.FolderIcon;
    Item.ShowSubItemMarks := True;
  end
  else if ACommand.StartsGroup then
    Item.SubItems.AddSeparator;
  Item.SubItems.Add.Action := ACommand.Action;
end;

procedure TControlToolBar.Rebuild;
begin
  if (FBuilt = nil) or (FCommands = nil) or (csLoading in ComponentState) or (csDestroying in ComponentState) then
    Exit;
  Items.BeginUpdate;
  try
    ClearBuilt;
    if FControl = nil then
      Exit;
    FList := CommandsOf(FControl);
    if FCommands.Count = 0 then
    begin
      var NeedsLine := False;
      for var I := 0 to FList.Count - 1 do
      begin
        NeedsLine := NeedsLine or (FList[I].StartsGroup and (FList[I].Folder = ''));
        if not (cpToolBar in FList[I].Places) then
          Continue;
        if NeedsLine and (FBuilt.Count > 0) then
          NewItem(tisSeparator);
        NeedsLine := False;
        AddCommand(FList[I]);
      end;
    end
    else
      for var I := 0 to FCommands.Count - 1 do
      begin
        var Name := FCommands[I].Trim;
        var Command := FList.Find(Name);
        if Name = '-' then
          NewItem(tisSeparator)
        else if Assigned(Command) and not Command.IsCallOnly then
          AddCommand(Command);
      end;
  finally
    Items.EndUpdate;
  end;
  Invalidate;
end;

function TControlToolBar.CommandAction(const AId: string): TCustomAction;
begin
  Result := nil;
  if FList = nil then
    Exit;
  var Command := FList.Find(AId);
  if Assigned(Command) then
    Result := Command.Action;
end;

function TControlToolBar.CommandIds: TArray<string>;
begin
  Result := nil;
  if Assigned(FList) then
    for var I := 0 to FList.Count - 1 do
      if not FList[I].IsCallOnly then
        Result := Result + [FList[I].Id];
end;

end.
