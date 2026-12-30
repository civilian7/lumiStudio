/// <summary>
///   Data-aware lookup combo — stores the <c>KeyField</c> of the list dataset (<c>ListSource</c>) and shows
///   <c>ListField</c>.
///   Common code combos (gender, department, prescription type …) are the most frequent on business screens.
/// </summary>
/// <remarks>
///   Adds only a list on top of <c>TDBComboBox</c> (field ↔ selection, <c>SelectByValue</c> by stored value).
///   <list type="bullet">
///     <item>The list is refilled when the <c>ListSource</c> dataset opens or changes (<c>Open</c>, <c>Refresh</c>,
///       service requery). A screen can just get the common code service as a <c>TServiceDataSet</c> and plug it
///       in.</item>
///     <item>Warning: after refilling the list, reselecting the current value does not put the dataset into edit
///       state — that reselection is not a user selection. To go through the parent's field → screen path (inside the
///       guard), <c>DataSource</c> is detached briefly during rebuilding and reattached.</item>
///     <item>If the field has a value not in the list, the selection looks empty (the value stays — it is not
///       erased).</item>
///   </list>
/// </remarks>
unit Vcl.DbLookupCombo;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Variants,
  Data.DB,
  Vcl.DataControls;
{$ENDREGION}

type
  TDBLookupCombo = class;

  /// <summary>Link that listens to changes of the list dataset (internal).</summary>
  TLookupListLink = class(TDataLink)
  strict private
    FOwner: TDBLookupCombo;
  protected
    procedure ActiveChanged; override;
    procedure DataSetChanged; override;
    procedure DataSetScrolled(ADistance: Integer); override;
    procedure LayoutChanged; override;
  public
    constructor Create(AOwner: TDBLookupCombo);
  end;

  /// <summary>Data-aware combo that stores the <c>KeyField</c> value of the list dataset into the field and shows <c>ListField</c>.</summary>
  [ComponentPlatforms(pfidWindows)]
  TDBLookupCombo = class(TDBComboBox)
  strict private
    FKeyField: string;
    FListField: string;
    FListLink: TLookupListLink;
    FRebuilding: Boolean;
    function  GetListSource: TDataSource;
    procedure SetKeyField(const AValue: string);
    procedure SetListField(const AValue: string);
    procedure SetListSource(AValue: TDataSource);
  protected
    procedure Loaded; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    /// <summary>Refills the list from the current <c>ListSource</c> (usually automatic — rarely called by hand).</summary>
    procedure RebuildList;
    /// <summary>Display text of that key. Empty string if not in the list.</summary>
    function  DisplayOf(const AKey: string): string;
  published
    /// <summary>List dataset (common codes and so on).</summary>
    property ListSource: TDataSource read GetListSource write SetListSource;
    /// <summary>Field in the list whose value is stored (code).</summary>
    property KeyField: string read FKeyField write SetKeyField;
    /// <summary>Field in the list to show (name).</summary>
    property ListField: string read FListField write SetListField;
  end;

implementation

{$REGION 'uses'}
uses
  Vcl.DataSetBinding;
{$ENDREGION}

{$REGION 'TLookupListLink'}
constructor TLookupListLink.Create(AOwner: TDBLookupCombo);
begin
  inherited Create;
  FOwner := AOwner;
end;

procedure TLookupListLink.ActiveChanged;
begin
  FOwner.RebuildList;
end;

procedure TLookupListLink.DataSetChanged;
begin
  // 그리드의 그리기가 낸 메아리에 목록을 다시 읽지 않는다(IsScanEcho 참조).
  if IsScanEcho(DataSet) then
  begin
    Exit;
  end;

  FOwner.RebuildList;
end;

procedure TLookupListLink.DataSetScrolled(ADistance: Integer);
begin
  { 주의: 조상은 스크롤을 「바뀌었다」로 넘긴다. 목록은 현재 레코드를 보여 주는 것이 아니므로 커서가 움직였다고
    다시 읽을 것이 없다 — 넘기면 목록 데이터셋을 훑어보는 것만으로 전 레코드를 매번 다시 읽는다. }
end;

procedure TLookupListLink.LayoutChanged;
begin
  FOwner.RebuildList;
end;
{$ENDREGION}

{$REGION 'TDBLookupCombo'}
constructor TDBLookupCombo.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FListLink := TLookupListLink.Create(Self);
end;

destructor TDBLookupCombo.Destroy;
begin
  FreeAndNil(FListLink);
  inherited;
end;

function TDBLookupCombo.GetListSource: TDataSource;
begin
  Result := FListLink.DataSource;
end;

procedure TDBLookupCombo.SetListSource(AValue: TDataSource);
begin
  if FListLink.DataSource = AValue then
    Exit;
  if FListLink.DataSource <> nil then
    FListLink.DataSource.RemoveFreeNotification(Self);
  FListLink.DataSource := AValue;
  if AValue <> nil then
    AValue.FreeNotification(Self);
  RebuildList;
end;

procedure TDBLookupCombo.SetKeyField(const AValue: string);
begin
  if FKeyField <> AValue then
  begin
    FKeyField := AValue;
    RebuildList;
  end;
end;

procedure TDBLookupCombo.SetListField(const AValue: string);
begin
  if FListField <> AValue then
  begin
    FListField := AValue;
    RebuildList;
  end;
end;

procedure TDBLookupCombo.Loaded;
begin
  inherited;
  RebuildList;
end;

procedure TDBLookupCombo.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;
  if (AOperation = opRemove) and (FListLink <> nil) and (AComponent = FListLink.DataSource) then
    FListLink.DataSource := nil;
end;

procedure TDBLookupCombo.RebuildList;
var
  LKey, LShow: TField;
begin
  if FRebuilding or (csLoading in ComponentState) or (csDestroying in ComponentState) or (FListLink = nil) then
    Exit;

  { 주의: 목록 데이터셋이 편집·삽입 중이면 다시 읽지 않는다(지금 목록을 그대로 둔다). 읽으려면 First 로 커서를 옮겨야
    하고, 그것이 진행 중인 Insert 를 취소하거나(고친 것이 없으면) 반쯤 채운 레코드를 확정해 버린다.
    Post·Cancel 뒤에 오는 통지에서 읽는다. }
  if (FListLink.DataSet <> nil) and (FListLink.DataSet.State in [dsEdit, dsInsert]) then
  begin
    Exit;
  end;

  FRebuilding := True;
  { 재선택이 「사용자 선택」으로 잡혀 데이터셋이 Edit 로 들어가지 않게, 재구성 동안 필드 바인딩을 뗀다.
    다시 붙이면 부모가 자기 가드 안에서 필드 값으로 고른다. }
  var LBound := DataSource;
  if LBound <> nil then
    DataSource := nil;
  try
    ClearItems;
    var LDataSet := FListLink.DataSet;

    if (LDataSet <> nil) and LDataSet.Active and (FKeyField <> '') then
    begin
      LKey := LDataSet.FindField(FKeyField);
      LShow := LDataSet.FindField(FListField);
      if LShow = nil then
        LShow := LKey;
      if LKey <> nil then
      begin
        var LMark := LDataSet.GetBookmark;
        LDataSet.DisableControls;
        try
          LDataSet.First;
          while not LDataSet.Eof do
          begin
            AddItem(LShow.AsString, LKey.AsString);
            LDataSet.Next;
          end;
          if LDataSet.BookmarkValid(LMark) then
            LDataSet.GotoBookmark(LMark);
        finally
          LDataSet.FreeBookmark(LMark);
          LDataSet.EnableControls;
        end;
      end;
    end;
  finally
    if LBound <> nil then
      DataSource := LBound;
    FRebuilding := False;
  end;
end;

function TDBLookupCombo.DisplayOf(const AKey: string): string;
begin
  Result := '';
  var LDataSet := FListLink.DataSet;
  if (LDataSet = nil) or not LDataSet.Active or (FKeyField = '') then
    Exit;
  var LShow := FListField;
  if LShow = '' then
    LShow := FKeyField;
  var V := LDataSet.Lookup(FKeyField, AKey, LShow);
  if not VarIsNull(V) then
    Result := VarToStr(V);
end;
{$ENDREGION}

initialization
  { the form file finds them by name (the palette's Data Controls page) }
  RegisterClasses([TDBLookupCombo]);

end.
