unit Vcl.Ribbon.Design;

{ The ribbon's component editor (Delphi's ribbon has the same: Add Tab, Add Group ... on its menu): a new tab, a
  new group in the tab shown, a new item of a kind in the group that is selected (or holds the selected item), and
  the collection editors of the tabs and of the quick access tool bar. What is made is selected, so the Object
  Inspector shows it; Delete removes the selected one. A double click makes the ribbon's OnItemClick handler.
  The backstage's: its Items editor. In the design package dclvclapp. }

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.Designer, Vcl.Ribbon;
{$ENDREGION}

type
  TRibbonEditor = class(TDefaultEditor)
  private
    function Ribbon: TRibbon;
    { the tab a new group goes into: the selected one, the selected group's or item's, else the one shown; made
      when the ribbon has none }
    function TargetTab: TRibbonTab;
    { the group a new item goes into: the selected one, the selected item's, else the shown tab's last; made when
      the tab has none }
    function TargetGroup: TRibbonGroup;
    procedure Made(AItem: TPersistent);
    procedure NewTab;
    procedure NewGroup;
    procedure NewItem(AKind: TRibbonItemKind);
  public
    function DefaultEventName: string; override;
    function GetVerbCount: Integer; override;
    function GetVerb(AIndex: Integer): string; override;
    function GetVerbIcon(AIndex: Integer): string; override;
    procedure ExecuteVerb(AIndex: Integer); override;
  end;

  TBackstageEditor = class(TComponentEditor)
  public
    function GetVerbCount: Integer; override;
    function GetVerb(AIndex: Integer): string; override;
    function GetVerbIcon(AIndex: Integer): string; override;
    procedure ExecuteVerb(AIndex: Integer); override;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils, System.Lang;
{$ENDREGION}

resourcestring
  SVerbNewTab = '새 탭';
  SVerbNewGroup = '새 그룹';
  SVerbNewButton = '새 단추';
  SVerbNewToggle = '새 토글 단추';
  SVerbNewDropdown = '새 드롭다운 단추';
  SVerbNewSplit = '새 분할 단추';
  SVerbNewGallery = '새 갤러리';
  SVerbNewSeparator = '새 구분선';
  SVerbTabsEditor = '탭 편집기...';
  SVerbQuickAccessEditor = '빠른 실행 도구 모음 편집기...';
  SVerbItemsEditor = '항목 편집기...';

var
  Verbs: array[0..10] of TResStringItem;

const
  CVerbCount = 10;
  CItemKinds: array[2..7] of TRibbonItemKind = (rikButton, rikToggle, rikDropdown, rikSplit, rikGallery, rikSeparator);

function TRibbonEditor.Ribbon: TRibbon;
begin
  Result := Component as TRibbon;
end;

function TRibbonEditor.DefaultEventName: string;
begin
  Result := 'OnItemClick';
end;

function TRibbonEditor.GetVerbCount: Integer;
begin
  Result := CVerbCount;
end;

function TRibbonEditor.GetVerb(AIndex: Integer): string;
begin
  case AIndex of
    0: Result := SRes(@SVerbNewTab);
    1: Result := SRes(@SVerbNewGroup);
    2: Result := SRes(@SVerbNewButton);
    3: Result := SRes(@SVerbNewToggle);
    4: Result := SRes(@SVerbNewDropdown);
    5: Result := SRes(@SVerbNewSplit);
    6: Result := SRes(@SVerbNewGallery);
    7: Result := SRes(@SVerbNewSeparator);
    8: Result := SRes(@SVerbTabsEditor);
  else
    Result := SRes(@SVerbQuickAccessEditor);
  end;
end;

function TRibbonEditor.GetVerbIcon(AIndex: Integer): string;
begin
  case AIndex of
    0: Result := 'tab-next';
    1: Result := 'group';
    2: Result := 'add';
    3: Result := 'check';
    4: Result := 'chevron-down';
    7: Result := 'border-left';
    8: Result := 'columns';
  else
    Result := '';
  end;
end;

function TRibbonEditor.TargetTab: TRibbonTab;
begin
  var Picked := Designer.SelectedItem;
  if (Picked is TRibbonTab) and (TRibbonTab(Picked).Ribbon = Ribbon) then
    Exit(TRibbonTab(Picked));
  if (Picked is TRibbonGroup) and (TRibbonGroup(Picked).Ribbon = Ribbon) then
    Exit(TRibbonGroup(Picked).Tab);
  if (Picked is TRibbonItem) and (TRibbonItem(Picked).Ribbon = Ribbon) and Assigned(TRibbonItem(Picked).Group) then
    Exit(TRibbonItem(Picked).Group.Tab);
  Result := Ribbon.ActiveTab;
  if Result = nil then
  begin
    Result := Ribbon.Tabs.Add('Tab' + IntToStr(Ribbon.Tabs.Count + 1));
    Ribbon.ActiveTabIndex := Result.Index;
  end;
end;

function TRibbonEditor.TargetGroup: TRibbonGroup;
begin
  var Picked := Designer.SelectedItem;
  if (Picked is TRibbonGroup) and (TRibbonGroup(Picked).Ribbon = Ribbon) then
    Exit(TRibbonGroup(Picked));
  if (Picked is TRibbonItem) and (TRibbonItem(Picked).Ribbon = Ribbon) and Assigned(TRibbonItem(Picked).Group) then
    Exit(TRibbonItem(Picked).Group);
  var Tab := TargetTab;
  if Tab.Groups.Count > 0 then
    Exit(Tab.Groups[Tab.Groups.Count - 1]);
  Result := Tab.Groups.Add('Group1');
end;

procedure TRibbonEditor.Made(AItem: TPersistent);
begin
  Designer.Modified;
  Designer.SelectItem(Ribbon, AItem);
end;

procedure TRibbonEditor.NewTab;
begin
  var Tab := Ribbon.Tabs.Add('Tab' + IntToStr(Ribbon.Tabs.Count + 1));
  Ribbon.ActiveTabIndex := Tab.Index;
  Made(Tab);
end;

procedure TRibbonEditor.NewGroup;
begin
  var Tab := TargetTab;
  Ribbon.ActiveTabIndex := Tab.Index;
  Made(Tab.Groups.Add('Group' + IntToStr(Tab.Groups.Count + 1)));
end;

procedure TRibbonEditor.NewItem(AKind: TRibbonItemKind);
begin
  var Group := TargetGroup;
  Ribbon.ActiveTabIndex := Group.Tab.Index;
  var Item := Group.Items.Add;
  Item.Kind := AKind;
  case AKind of
    rikSeparator: ;
    rikGallery:
    begin
      Item.Choices.Add('Choice1');
      Item.Choices.Add('Choice2');
      Item.Choices.Add('Choice3');
    end;
  else
    Item.Caption := 'Button' + IntToStr(Group.Items.Count);
  end;
  Made(Item);
end;

procedure TRibbonEditor.ExecuteVerb(AIndex: Integer);
begin
  case AIndex of
    0: NewTab;
    1: NewGroup;
    2..7: NewItem(CItemKinds[AIndex]);
    8: Designer.EditProperty(Component, 'Tabs');
  else
    Designer.EditProperty(Component, 'QuickAccess');
  end;
end;

function TBackstageEditor.GetVerbCount: Integer;
begin
  Result := 1;
end;

function TBackstageEditor.GetVerb(AIndex: Integer): string;
begin
  Result := SRes(@SVerbItemsEditor);
end;

function TBackstageEditor.GetVerbIcon(AIndex: Integer): string;
begin
  Result := 'columns';
end;

procedure TBackstageEditor.ExecuteVerb(AIndex: Integer);
begin
  Designer.EditProperty(Component, 'Items');
end;

initialization
  Verbs[0].Res := @SVerbNewTab; Verbs[0].Name := 'SVerbNewTab';
  Verbs[1].Res := @SVerbNewGroup; Verbs[1].Name := 'SVerbNewGroup';
  Verbs[2].Res := @SVerbNewButton; Verbs[2].Name := 'SVerbNewButton';
  Verbs[3].Res := @SVerbNewToggle; Verbs[3].Name := 'SVerbNewToggle';
  Verbs[4].Res := @SVerbNewDropdown; Verbs[4].Name := 'SVerbNewDropdown';
  Verbs[5].Res := @SVerbNewSplit; Verbs[5].Name := 'SVerbNewSplit';
  Verbs[6].Res := @SVerbNewGallery; Verbs[6].Name := 'SVerbNewGallery';
  Verbs[7].Res := @SVerbNewSeparator; Verbs[7].Name := 'SVerbNewSeparator';
  Verbs[8].Res := @SVerbTabsEditor; Verbs[8].Name := 'SVerbTabsEditor';
  Verbs[9].Res := @SVerbQuickAccessEditor; Verbs[9].Name := 'SVerbQuickAccessEditor';
  Verbs[10].Res := @SVerbItemsEditor; Verbs[10].Name := 'SVerbItemsEditor';
  RegisterLangStrings('Vcl.Ribbon.Design', Verbs);

finalization
  { the strings live in this package: off the registry before it is unloaded }
  UnregisterLangStrings(Verbs);

end.
