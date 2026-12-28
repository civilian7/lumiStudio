/// <summary>
///   데이터셋 이동·편집 단추 줄(델파이의 TDBNavigator). 처음·이전·다음·끝·추가·삭제·편집·저장·취소·새로 고침을
///   아이콘 단추로 두고, 데이터셋 상태(처음/끝, 편집 중, 고칠 수 있는가)에 따라 단추를 켜고 끈다.
/// </summary>
/// <remarks>
///   단추는 내비게이터가 소유한다(폼 소유가 아니다) — 폼 파일에는 내비게이터 하나만 저장되고, 보일 단추는
///   <see cref="TDBNavigator.VisibleButtons"/> 로 고른다. 힌트는 언어 파일의 nav.* 키다.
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
  /// <summary>내비게이터의 단추(델파이와 같은 이름·순서).</summary>
  TNavigateBtn = (nbFirst, nbPrior, nbNext, nbLast, nbInsert, nbDelete, nbEdit, nbPost, nbCancel, nbRefresh);
  /// <summary>보일 단추의 집합.</summary>
  TNavButtonSet = set of TNavigateBtn;
  /// <summary>단추를 누른 뒤(데이터셋 동작을 한 다음) 부른다.</summary>
  TNavClick = procedure(ASender: TObject; AButton: TNavigateBtn) of object;

  TBaseNavigator = class;

  /// <summary>데이터셋의 상태 변화를 내비게이터에 알리는 연결.</summary>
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

  /// <summary>데이터셋 이동·편집 단추 줄.</summary>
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
    /// <summary>단추가 하는 일을 코드로(델파이의 BtnClick): 데이터셋 동작 뒤 OnClick.</summary>
    procedure BtnClick(AButton: TNavigateBtn);
    /// <summary>데이터셋 상태에 맞춰 단추를 켜고 끈다(연결이 스스로 부른다).</summary>
    procedure UpdateButtons;
  published
    /// <summary>움직이고 고칠 데이터셋의 데이터 소스.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>보일 단추(기본 전부).</summary>
    property VisibleButtons: TNavButtonSet read FVisibleButtons write SetVisibleButtons
      default [nbFirst, nbPrior, nbNext, nbLast, nbInsert, nbDelete, nbEdit, nbPost, nbCancel, nbRefresh];
    /// <summary>삭제 전에 묻는가.</summary>
    property ConfirmDelete: Boolean read FConfirmDelete write FConfirmDelete default True;
    /// <summary>단추를 누른 뒤.</summary>
    property OnClick: TNavClick read FOnClick write FOnClick;
  end;

  TDBNavigator = class(TBaseNavigator)
  end;

implementation

{$REGION 'uses'}
uses
  Vcl.WinControls,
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

  var Editing := DataSet.State in [dsEdit, dsInsert];
  var CanModify := DataSet.CanModify;
  var Empty := DataSet.IsEmpty;
  FButtons[nbFirst].Enabled := not DataSet.Bof;
  FButtons[nbPrior].Enabled := not DataSet.Bof;
  FButtons[nbNext].Enabled := not DataSet.Eof;
  FButtons[nbLast].Enabled := not DataSet.Eof;
  FButtons[nbInsert].Enabled := CanModify;
  FButtons[nbDelete].Enabled := CanModify and not Empty;
  FButtons[nbEdit].Enabled := CanModify and not Editing and not Empty;
  FButtons[nbPost].Enabled := Editing;
  FButtons[nbCancel].Enabled := Editing;
  FButtons[nbRefresh].Enabled := not Editing;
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
