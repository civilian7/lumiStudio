unit Vcl.Designer.Editors;

{ The component editors that open a property's editor (Delphi's "Columns Editor...", "Panels Editor..." and the
  like): the verb is the first one, so a double click opens it too. They name the property only, so a design
  package registers them for its classes without linking the editor's window - the host's (OnEditProperty). }

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.Designer;
{$ENDREGION}

type
  { TGrid's and TDbGrid's }
  TColumnsEditor = class(TComponentEditor)
  public
    function GetVerbCount: Integer; override;
    function GetVerb(AIndex: Integer): string; override;
    function GetVerbIcon(AIndex: Integer): string; override;
    procedure ExecuteVerb(AIndex: Integer); override;
  end;

  { TStatusBar's }
  TPanelsEditor = class(TComponentEditor)
  public
    function GetVerbCount: Integer; override;
    function GetVerb(AIndex: Integer): string; override;
    function GetVerbIcon(AIndex: Integer): string; override;
    procedure ExecuteVerb(AIndex: Integer); override;
  end;

  { TTreeView's }
  TTreeItemsEditor = class(TComponentEditor)
  public
    function GetVerbCount: Integer; override;
    function GetVerb(AIndex: Integer): string; override;
    function GetVerbIcon(AIndex: Integer): string; override;
    procedure ExecuteVerb(AIndex: Integer); override;
  end;

  { TListView's: the columns, the items }
  TListViewEditor = class(TComponentEditor)
  public
    function GetVerbCount: Integer; override;
    function GetVerb(AIndex: Integer): string; override;
    function GetVerbIcon(AIndex: Integer): string; override;
    procedure ExecuteVerb(AIndex: Integer); override;
  end;

  { a memory dataset's fields (FieldDefs) }
  TFieldDefsEditor = class(TComponentEditor)
  public
    function GetVerbCount: Integer; override;
    function GetVerb(AIndex: Integer): string; override;
    function GetVerbIcon(AIndex: Integer): string; override;
    procedure ExecuteVerb(AIndex: Integer); override;
  end;

  { TQuery's: its SQL, its parameters }
  TQueryEditor = class(TComponentEditor)
  public
    function GetVerbCount: Integer; override;
    function GetVerb(AIndex: Integer): string; override;
    function GetVerbIcon(AIndex: Integer): string; override;
    procedure ExecuteVerb(AIndex: Integer); override;
  end;

  { TDatabase's connection parameters }
  TDatabaseEditor = class(TComponentEditor)
  public
    function GetVerbCount: Integer; override;
    function GetVerb(AIndex: Integer): string; override;
    function GetVerbIcon(AIndex: Integer): string; override;
    procedure ExecuteVerb(AIndex: Integer); override;
  end;

  { a memo's Lines }
  TLinesEditor = class(TDefaultEditor)
  public
    function GetVerbCount: Integer; override;
    function GetVerb(AIndex: Integer): string; override;
    function GetVerbIcon(AIndex: Integer): string; override;
    procedure ExecuteVerb(AIndex: Integer); override;
  end;

  { a list box's, a combo box's, a radio group's ... Items }
  TListItemsEditor = class(TDefaultEditor)
  public
    function GetVerbCount: Integer; override;
    function GetVerb(AIndex: Integer): string; override;
    function GetVerbIcon(AIndex: Integer): string; override;
    procedure ExecuteVerb(AIndex: Integer); override;
  end;

  { a tab control's Tabs }
  TTabsEditor = class(TDefaultEditor)
  public
    function GetVerbCount: Integer; override;
    function GetVerb(AIndex: Integer): string; override;
    function GetVerbIcon(AIndex: Integer): string; override;
    procedure ExecuteVerb(AIndex: Integer); override;
  end;

  { a menu bar's and a popup menu's Items }
  TMenuItemsEditor = class(TComponentEditor)
  public
    function GetVerbCount: Integer; override;
    function GetVerb(AIndex: Integer): string; override;
    function GetVerbIcon(AIndex: Integer): string; override;
    procedure ExecuteVerb(AIndex: Integer); override;
  end;

  { a grid panel's columns and rows }
  TGridBandsEditor = class(TDefaultEditor)
  public
    function GetVerbCount: Integer; override;
    function GetVerb(AIndex: Integer): string; override;
    function GetVerbIcon(AIndex: Integer): string; override;
    procedure ExecuteVerb(AIndex: Integer); override;
  end;

  { a task dialog's Buttons }
  TDialogButtonsEditor = class(TComponentEditor)
  public
    function GetVerbCount: Integer; override;
    function GetVerb(AIndex: Integer): string; override;
    function GetVerbIcon(AIndex: Integer): string; override;
    procedure ExecuteVerb(AIndex: Integer); override;
  end;

  { a map view's Markers }
  TMarkersEditor = class(TComponentEditor)
  public
    function GetVerbCount: Integer; override;
    function GetVerb(AIndex: Integer): string; override;
    function GetVerbIcon(AIndex: Integer): string; override;
    procedure ExecuteVerb(AIndex: Integer); override;
  end;

  { a navigation view's Items and FooterItems }
  TNavItemsEditor = class(TDefaultEditor)
  public
    function GetVerbCount: Integer; override;
    function GetVerb(AIndex: Integer): string; override;
    function GetVerbIcon(AIndex: Integer): string; override;
    procedure ExecuteVerb(AIndex: Integer); override;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang;
{$ENDREGION}

resourcestring
  SVerbColumnsEditor = '열 편집기...';
  SVerbPanelsEditor = '패널 편집기...';
  SVerbItemsEditor = '항목 편집기...';
  SVerbFieldsEditor = '필드 편집기...';
  SVerbSqlEditor = 'SQL 편집기...';
  SVerbParamsEditor = '매개변수 편집기...';
  SVerbDatabaseEditor = '연결 매개변수 편집기...';
  SVerbLinesEditor = '줄 편집기...';
  SVerbTabsEditor = '탭 편집기...';
  SVerbMenuEditor = '메뉴 편집기...';
  SVerbRowsEditor = '행 편집기...';
  SVerbButtonsEditor = '단추 편집기...';
  SVerbMarkersEditor = '마커 편집기...';
  SVerbFooterItemsEditor = '아래쪽 항목 편집기...';

var
  Verbs: array[0..13] of TResStringItem;

function TColumnsEditor.GetVerbCount: Integer;
begin
  Result := 1;
end;

function TColumnsEditor.GetVerb(AIndex: Integer): string;
begin
  Result := SRes(@SVerbColumnsEditor);
end;

function TColumnsEditor.GetVerbIcon(AIndex: Integer): string;
begin
  Result := 'columns';
end;

procedure TColumnsEditor.ExecuteVerb(AIndex: Integer);
begin
  Designer.EditProperty(Component, 'Columns');
end;

function TPanelsEditor.GetVerbCount: Integer;
begin
  Result := 1;
end;

function TPanelsEditor.GetVerb(AIndex: Integer): string;
begin
  Result := SRes(@SVerbPanelsEditor);
end;

function TPanelsEditor.GetVerbIcon(AIndex: Integer): string;
begin
  Result := 'columns';
end;

procedure TPanelsEditor.ExecuteVerb(AIndex: Integer);
begin
  Designer.EditProperty(Component, 'Panels');
end;

function TTreeItemsEditor.GetVerbCount: Integer;
begin
  Result := 1;
end;

function TTreeItemsEditor.GetVerb(AIndex: Integer): string;
begin
  Result := SRes(@SVerbItemsEditor);
end;

function TTreeItemsEditor.GetVerbIcon(AIndex: Integer): string;
begin
  Result := 'tree';
end;

procedure TTreeItemsEditor.ExecuteVerb(AIndex: Integer);
begin
  Designer.EditProperty(Component, 'RootNodes');
end;

function TListViewEditor.GetVerbCount: Integer;
begin
  Result := 2;
end;

function TListViewEditor.GetVerb(AIndex: Integer): string;
begin
  Result := if AIndex = 0 then SRes(@SVerbColumnsEditor) else SRes(@SVerbItemsEditor);
end;

function TListViewEditor.GetVerbIcon(AIndex: Integer): string;
begin
  Result := if AIndex = 0 then 'columns' else 'list-bullet';
end;

procedure TListViewEditor.ExecuteVerb(AIndex: Integer);
begin
  Designer.EditProperty(Component, if AIndex = 0 then 'Columns' else 'Items');
end;

function TFieldDefsEditor.GetVerbCount: Integer;
begin
  Result := 1;
end;

function TFieldDefsEditor.GetVerb(AIndex: Integer): string;
begin
  Result := SRes(@SVerbFieldsEditor);
end;

function TFieldDefsEditor.GetVerbIcon(AIndex: Integer): string;
begin
  Result := 'field-text';
end;

procedure TFieldDefsEditor.ExecuteVerb(AIndex: Integer);
begin
  Designer.EditProperty(Component, 'FieldDefs');
end;

function TQueryEditor.GetVerbCount: Integer;
begin
  Result := 2;
end;

function TQueryEditor.GetVerb(AIndex: Integer): string;
begin
  Result := if AIndex = 0 then SRes(@SVerbSqlEditor) else SRes(@SVerbParamsEditor);
end;

function TQueryEditor.GetVerbIcon(AIndex: Integer): string;
begin
  Result := if AIndex = 0 then 'file-sql' else 'tag';
end;

procedure TQueryEditor.ExecuteVerb(AIndex: Integer);
begin
  Designer.EditProperty(Component, if AIndex = 0 then 'SQL' else 'Params');
end;

function TDatabaseEditor.GetVerbCount: Integer;
begin
  Result := 1;
end;

function TDatabaseEditor.GetVerb(AIndex: Integer): string;
begin
  Result := SRes(@SVerbDatabaseEditor);
end;

function TDatabaseEditor.GetVerbIcon(AIndex: Integer): string;
begin
  Result := 'settings';
end;

procedure TDatabaseEditor.ExecuteVerb(AIndex: Integer);
begin
  Designer.EditProperty(Component, 'Params');
end;

function TLinesEditor.GetVerbCount: Integer;
begin
  Result := 1;
end;

function TLinesEditor.GetVerb(AIndex: Integer): string;
begin
  Result := SRes(@SVerbLinesEditor);
end;

function TLinesEditor.GetVerbIcon(AIndex: Integer): string;
begin
  Result := 'list-bullet';
end;

procedure TLinesEditor.ExecuteVerb(AIndex: Integer);
begin
  Designer.EditProperty(Component, 'Lines');
end;

function TListItemsEditor.GetVerbCount: Integer;
begin
  Result := 1;
end;

function TListItemsEditor.GetVerb(AIndex: Integer): string;
begin
  Result := SRes(@SVerbItemsEditor);
end;

function TListItemsEditor.GetVerbIcon(AIndex: Integer): string;
begin
  Result := 'list-bullet';
end;

procedure TListItemsEditor.ExecuteVerb(AIndex: Integer);
begin
  Designer.EditProperty(Component, 'Items');
end;

function TTabsEditor.GetVerbCount: Integer;
begin
  Result := 1;
end;

function TTabsEditor.GetVerb(AIndex: Integer): string;
begin
  Result := SRes(@SVerbTabsEditor);
end;

function TTabsEditor.GetVerbIcon(AIndex: Integer): string;
begin
  Result := 'list-bullet';
end;

procedure TTabsEditor.ExecuteVerb(AIndex: Integer);
begin
  Designer.EditProperty(Component, 'Tabs');
end;

function TMenuItemsEditor.GetVerbCount: Integer;
begin
  Result := 1;
end;

function TMenuItemsEditor.GetVerb(AIndex: Integer): string;
begin
  Result := SRes(@SVerbMenuEditor);
end;

function TMenuItemsEditor.GetVerbIcon(AIndex: Integer): string;
begin
  Result := 'list-bullet';
end;

procedure TMenuItemsEditor.ExecuteVerb(AIndex: Integer);
begin
  Designer.EditProperty(Component, 'Items');
end;

function TGridBandsEditor.GetVerbCount: Integer;
begin
  Result := 2;
end;

function TGridBandsEditor.GetVerb(AIndex: Integer): string;
begin
  Result := if AIndex = 0 then SRes(@SVerbColumnsEditor) else SRes(@SVerbRowsEditor);
end;

function TGridBandsEditor.GetVerbIcon(AIndex: Integer): string;
begin
  Result := 'columns';
end;

procedure TGridBandsEditor.ExecuteVerb(AIndex: Integer);
begin
  Designer.EditProperty(Component, if AIndex = 0 then 'ColumnCollection' else 'RowCollection');
end;

function TDialogButtonsEditor.GetVerbCount: Integer;
begin
  Result := 1;
end;

function TDialogButtonsEditor.GetVerb(AIndex: Integer): string;
begin
  Result := SRes(@SVerbButtonsEditor);
end;

function TDialogButtonsEditor.GetVerbIcon(AIndex: Integer): string;
begin
  Result := 'list-bullet';
end;

procedure TDialogButtonsEditor.ExecuteVerb(AIndex: Integer);
begin
  Designer.EditProperty(Component, 'Buttons');
end;

function TMarkersEditor.GetVerbCount: Integer;
begin
  Result := 1;
end;

function TMarkersEditor.GetVerb(AIndex: Integer): string;
begin
  Result := SRes(@SVerbMarkersEditor);
end;

function TMarkersEditor.GetVerbIcon(AIndex: Integer): string;
begin
  Result := 'list-bullet';
end;

procedure TMarkersEditor.ExecuteVerb(AIndex: Integer);
begin
  Designer.EditProperty(Component, 'Markers');
end;

function TNavItemsEditor.GetVerbCount: Integer;
begin
  Result := 2;
end;

function TNavItemsEditor.GetVerb(AIndex: Integer): string;
begin
  Result := if AIndex = 0 then SRes(@SVerbItemsEditor) else SRes(@SVerbFooterItemsEditor);
end;

function TNavItemsEditor.GetVerbIcon(AIndex: Integer): string;
begin
  Result := 'list-bullet';
end;

procedure TNavItemsEditor.ExecuteVerb(AIndex: Integer);
begin
  Designer.EditProperty(Component, if AIndex = 0 then 'Items' else 'FooterItems');
end;

initialization
  Verbs[0].Res := @SVerbColumnsEditor; Verbs[0].Name := 'SVerbColumnsEditor';
  Verbs[1].Res := @SVerbPanelsEditor; Verbs[1].Name := 'SVerbPanelsEditor';
  Verbs[2].Res := @SVerbItemsEditor; Verbs[2].Name := 'SVerbItemsEditor';
  Verbs[3].Res := @SVerbFieldsEditor; Verbs[3].Name := 'SVerbFieldsEditor';
  Verbs[4].Res := @SVerbSqlEditor; Verbs[4].Name := 'SVerbSqlEditor';
  Verbs[5].Res := @SVerbParamsEditor; Verbs[5].Name := 'SVerbParamsEditor';
  Verbs[6].Res := @SVerbDatabaseEditor; Verbs[6].Name := 'SVerbDatabaseEditor';
  Verbs[7].Res := @SVerbLinesEditor; Verbs[7].Name := 'SVerbLinesEditor';
  Verbs[8].Res := @SVerbTabsEditor; Verbs[8].Name := 'SVerbTabsEditor';
  Verbs[9].Res := @SVerbMenuEditor; Verbs[9].Name := 'SVerbMenuEditor';
  Verbs[10].Res := @SVerbRowsEditor; Verbs[10].Name := 'SVerbRowsEditor';
  Verbs[11].Res := @SVerbButtonsEditor; Verbs[11].Name := 'SVerbButtonsEditor';
  Verbs[12].Res := @SVerbMarkersEditor; Verbs[12].Name := 'SVerbMarkersEditor';
  Verbs[13].Res := @SVerbFooterItemsEditor; Verbs[13].Name := 'SVerbFooterItemsEditor';
  RegisterLangStrings('Vcl.Designer.Editors', Verbs);

finalization
  UnregisterLangStrings(Verbs);

end.
