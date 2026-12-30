/// <summary>
///   Dataset navigation and editing button bar (Delphi's TDBNavigator). First, prior, next, last, insert, delete,
///   edit, post, cancel and refresh as icon buttons, enabled and disabled by dataset state (at first/last, editing,
///   modifiable).
/// </summary>
/// <remarks>
///   The buttons are owned by the navigator (not the form) — only one navigator is saved in the form file, and the
///   buttons to show are chosen with <see cref="TDBNavigator.VisibleButtons"/>. Hints are the nav.* keys of the
///   language file.
/// </remarks>
unit Vcl.DbNavigator;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  Data.DB,
  Vcl.Panel,
  Vcl.Buttons,
  Vcl.ButtonTypes;
{$ENDREGION}

type
  /// <summary>Navigator button (same names and order as Delphi).</summary>
  TNavigateBtn = (nbFirst, nbPrior, nbNext, nbLast, nbInsert, nbDelete, nbEdit, nbPost, nbCancel, nbRefresh);
  /// <summary>Set of buttons to show.</summary>
  TNavButtonSet = set of TNavigateBtn;
  /// <summary>Called after a button is pressed (after the dataset action).</summary>
  TNavClick = procedure(ASender: TObject; AButton: TNavigateBtn) of object;

  TBaseNavigator = class;

  /// <summary>Link that reports dataset state changes to the navigator.</summary>
  TNavDataLink = class(TDataLink)
  private
    FNavigator: TBaseNavigator;
  protected
    procedure ActiveChanged; override;
    procedure DataSetChanged; override;
    procedure EditingChanged; override;
  public
    constructor Create(ANavigator: TBaseNavigator);
  end;

  /// <summary>Dataset navigation and editing button bar.</summary>
  TBaseNavigator = class(TPanel)
  private
    FButtons: array[TNavigateBtn] of TButton;
    FDataLink: TNavDataLink;
    FVisibleButtons: TNavButtonSet;
    FConfirmDelete: Boolean;
    FOnClick: TNavClick;
    function GetDataSource: TDataSource;
    procedure SetDataSource(AValue: TDataSource);
    procedure SetVisibleButtons(AValue: TNavButtonSet);
    procedure ButtonClick(ASender: TObject);
    procedure LayoutButtons;
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    procedure Resize; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    /// <summary>Does what a button does, from code (Delphi's BtnClick): OnClick after the dataset action.</summary>
    procedure BtnClick(AButton: TNavigateBtn);
    /// <summary>Enables and disables buttons to match the dataset state (the link calls it by itself).</summary>
    procedure UpdateButtons;
  published
    /// <summary>Data source of the dataset to move through and edit.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Buttons to show (default all).</summary>
    property VisibleButtons: TNavButtonSet read FVisibleButtons write SetVisibleButtons
      default [nbFirst, nbPrior, nbNext, nbLast, nbInsert, nbDelete, nbEdit, nbPost, nbCancel, nbRefresh];
    /// <summary>Whether to ask before deleting.</summary>
    property ConfirmDelete: Boolean read FConfirmDelete write FConfirmDelete default True;
    /// <summary>After a button is pressed.</summary>
    property OnClick: TNavClick read FOnClick write FOnClick;
  end;

  /// <summary>A row of buttons that move through a dataset and edit it.</summary>
  TDBNavigator = class(TBaseNavigator)
  end;

implementation

{$REGION 'uses'}
uses
  Vcl.WinControls,
  Vcl.DBActns,
  Vcl.MessageDialog,
  System.Lang;
{$ENDREGION}

const
  ButtonIcons: array[TNavigateBtn] of string = ('first', 'prev', 'next', 'last', 'add', 'trash', 'pen', 'check',
    'close', 'refresh');
  ButtonHintKeys: array[TNavigateBtn] of string = ('nav.first', 'nav.prior', 'nav.next', 'nav.last', 'nav.insert',
    'nav.delete', 'nav.edit', 'nav.post', 'nav.cancel', 'nav.refresh');

{$REGION 'TNavDataLink'}

constructor TNavDataLink.Create(ANavigator: TBaseNavigator);
begin
  inherited Create;
  FNavigator := ANavigator;
end;

procedure TNavDataLink.ActiveChanged;
begin
  FNavigator.UpdateButtons;
end;

procedure TNavDataLink.DataSetChanged;
begin
  FNavigator.UpdateButtons;
end;

procedure TNavDataLink.EditingChanged;
begin
  FNavigator.UpdateButtons;
end;

{$ENDREGION}

{$REGION 'TDBNavigator'}

constructor TBaseNavigator.Create(AOwner: TComponent);
begin
  inherited;
  FDataLink := TNavDataLink.Create(Self);
  FVisibleButtons := [nbFirst, nbPrior, nbNext, nbLast, nbInsert, nbDelete, nbEdit, nbPost, nbCancel, nbRefresh];
  FConfirmDelete := True;
  Caption := '';
  SetBounds(Left, Top, 240, 28);

  for var Kind := Low(TNavigateBtn) to High(TNavigateBtn) do
  begin
    var Button := TButton.Create(Self);
    Button.Parent := Self;
    Button.Display := bdIcon;
    Button.Variant := bvGhost;
    Button.IconName := ButtonIcons[Kind];
    Button.Hint := SLang(ButtonHintKeys[Kind]);
    Button.ShowHint := True;
    Button.TabStop := False;
    Button.Tag := Ord(Kind);
    Button.OnClick := ButtonClick;
    { 치던 것을 버리는 단추다 — 필드가 받지 않는 값이어도 눌린다 }
    Button.FinishesEdit := not (Kind in [nbDelete, nbCancel]);
    FButtons[Kind] := Button;
  end;

  LayoutButtons;
  UpdateButtons;
end;

destructor TBaseNavigator.Destroy;
begin
  FDataLink.Free;
  FDataLink := nil;
  inherited;
end;

function TBaseNavigator.GetDataSource: TDataSource;
begin
  Result := FDataLink.DataSource;
end;

procedure TBaseNavigator.SetDataSource(AValue: TDataSource);
begin
  FDataLink.DataSource := AValue;
  if Assigned(AValue) then
  begin
    AValue.FreeNotification(Self);
  end;
  UpdateButtons;
end;

procedure TBaseNavigator.SetVisibleButtons(AValue: TNavButtonSet);
begin
  FVisibleButtons := AValue;
  LayoutButtons;
end;

procedure TBaseNavigator.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;
  if (AOperation = opRemove) and Assigned(FDataLink) and (AComponent = FDataLink.DataSource) then
  begin
    FDataLink.DataSource := nil;
    UpdateButtons;
  end;
end;

procedure TBaseNavigator.Resize;
begin
  inherited;
  LayoutButtons;
end;

procedure TBaseNavigator.LayoutButtons;
begin
  if FButtons[nbFirst] = nil then
  begin
    Exit;
  end;

  { 보이는 단추가 폭을 똑같이 나눈다 — 남는 몇 px 는 앞 단추부터 하나씩 }
  var Count := 0;
  for var Kind := Low(TNavigateBtn) to High(TNavigateBtn) do
  begin
    if Kind in FVisibleButtons then
    begin
      Inc(Count);
    end;
  end;

  var Left := 0;
  var Index := 0;
  for var Kind := Low(TNavigateBtn) to High(TNavigateBtn) do
  begin
    var Button := FButtons[Kind];
    Button.Visible := Kind in FVisibleButtons;
    if not Button.Visible then
    begin
      Continue;
    end;

    var Width := ClientWidth div Count;
    if Index < ClientWidth mod Count then
    begin
      Inc(Width);
    end;
    Button.SetBounds(Left, 0, Width, ClientHeight);
    Inc(Left, Width);
    Inc(Index);
  end;
end;

procedure TBaseNavigator.UpdateButtons;
begin
  if FButtons[nbFirst] = nil then
  begin
    Exit;
  end;

  var DataSet: TDataSet := nil;
  if Assigned(FDataLink) and FDataLink.Active then
  begin
    DataSet := FDataLink.DataSet;
  end;

  { 설계 중이거나 연결이 없으면 전부 흐리게(델파이와 같음) }
  if (DataSet = nil) or (csDesigning in ComponentState) then
  begin
    for var Kind := Low(TNavigateBtn) to High(TNavigateBtn) do
    begin
      FButtons[Kind].Enabled := False;
    end;
    Exit;
  end;

  { the data set's actions are enabled by the same rule; daNone comes before daFirst }
  for var Kind := Low(TNavigateBtn) to High(TNavigateBtn) do
    FButtons[Kind].Enabled := TDataSetAction.CanDo(DataSet, TDataSetCommand(Ord(Kind) + 1));
end;

procedure TBaseNavigator.ButtonClick(ASender: TObject);
begin
  BtnClick(TNavigateBtn(TComponent(ASender).Tag));
end;

procedure TBaseNavigator.BtnClick(AButton: TNavigateBtn);
begin
  var DataSet: TDataSet := nil;
  if FDataLink.Active then
  begin
    DataSet := FDataLink.DataSet;
  end;

  if Assigned(DataSet) then
  begin
    case AButton of
      nbFirst:
        DataSet.First;
      nbPrior:
        DataSet.Prior;
      nbNext:
        DataSet.Next;
      nbLast:
        DataSet.Last;
      nbInsert:
        DataSet.Insert;
      nbDelete:
        begin
          if not FConfirmDelete or TMessageDialog.Confirm(SLang('nav.delete.confirm')) then
          begin
            DataSet.Delete;
          end;
        end;
      nbEdit:
        DataSet.Edit;
      nbPost:
        DataSet.Post;
      nbCancel:
        DataSet.Cancel;
      nbRefresh:
        DataSet.Refresh;
    end;
  end;

  if Assigned(FOnClick) then
  begin
    FOnClick(Self, AButton);
  end;
end;

{$ENDREGION}

initialization
  RegisterClasses([TDBNavigator]);

end.
