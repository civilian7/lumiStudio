/// <summary>컨트롤 하나를 다루는 툴바. <c>Control</c> 만 지정하면 그 컨트롤의 명령 버튼이 채워지고 바로 동작한다.</summary>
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
  /// <summary>대상 컨트롤의 명령으로 버튼을 스스로 채우는 툴바. 액션이나 액션 리스트를 따로 만들 필요가 없다.</summary>
  /// <remarks>
  ///   그리드·리스트뷰·로그 뷰·세로 그리드·피벗·스프레드시트처럼 명령 목록(<c>ICommandProvider</c>)을 내놓는 컨트롤은 그 목록이, 다른
  ///   컨트롤은 구현한 계약(편집·보기·이동·찾기·내보내기·인쇄)의 명령이 나온다.
  ///   <para><c>Items</c> 에 넣은 앱의 버튼은 채운 버튼 뒤에 놓인다. 채운 버튼은 폼 파일에 저장되지 않는다.</para>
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
    /// <summary>버튼을 다시 채운다. 컨트롤이 내놓는 목록이 달라졌을 때 부른다.</summary>
    procedure Rebuild;
    /// <summary>명령의 액션 — 캡션을 바꾸거나 다른 버튼에도 걸 때 쓴다. 없으면 nil.</summary>
    /// <param name="AId">명령 이름.</param>
    /// <remarks>주의: 다시 채우면 해제된다. 오래 들고 있지 않는다.</remarks>
    function CommandAction(const AId: string): TCustomAction;
    /// <summary>지금 컨트롤이 내놓는 명령 이름 모두(기본으로 나오지 않는 것도, JSON 으로만 부르는 것은 빼고).</summary>
    function CommandIds: TArray<string>;
  published
    /// <summary>다룰 컨트롤.</summary>
    property Control: TControl read FControl write SetControl;
    /// <summary>
    ///   보일 명령 이름을 한 줄에 하나씩, 놓을 차례대로. <c>-</c> 는 구분선이다. 비워 두면(기본) 컨트롤이 정한 기본 버튼이 나온다.
    /// </summary>
    /// <remarks>컨트롤에 없는 이름은 건너뛴다. 쓸 수 있는 이름은 <see cref="CommandIds"/> 가 알려 준다.</remarks>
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
