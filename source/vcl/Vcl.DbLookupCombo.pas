/// <summary>
///   데이터 인지 Lookup 콤보 — 목록 데이터셋(<c>ListSource</c>)의 <c>KeyField</c> 를 저장하고 <c>ListField</c> 를 보여 준다.
///   공통코드 콤보(성별·진료과·처방 구분 …)가 업무 화면에서 가장 흔하다.
/// </summary>
/// <remarks>
///   <c>TDbComboBox</c>(필드 ↔ 선택, 저장값 기준 <c>SelectByValue</c>) 위에 목록만 더한다.
///   <list type="bullet">
///     <item>목록은 <c>ListSource</c> 데이터셋이 열리거나 바뀔 때(<c>Open</c>·<c>Refresh</c>·서비스 재조회) 다시 채운다.
///       화면은 공통코드 서비스를 <c>TServiceDataSet</c> 로 받아 그대로 꽂으면 된다.</item>
///     <item>주의: 목록을 다시 채운 뒤 현재 값을 다시 고를 때 <b>데이터셋을 편집 상태로 만들지 않는다</b> — 그 재선택은 사용자 선택이
///       아니다. 부모의 필드 → 화면 반영 경로(가드 안)를 타게 하려고 재구성 동안 <c>DataSource</c> 를 잠시 뗐다가 다시 붙인다.</item>
///     <item>목록에 없는 값이 필드에 있으면 선택이 비어 보인다(값은 그대로 — 지우지 않는다).</item>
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
  TDbLookupCombo = class;

  /// <summary>목록 데이터셋 변화를 듣는 링크(내부용).</summary>
  TLookupListLink = class(TDataLink)
  strict private
    FOwner: TDbLookupCombo;
  protected
    procedure ActiveChanged; override;
    procedure DataSetChanged; override;
    procedure DataSetScrolled(ADistance: Integer); override;
    procedure LayoutChanged; override;
  public
    constructor Create(AOwner: TDbLookupCombo);
  end;

  /// <summary>목록 데이터셋에서 <c>KeyField</c> 값을 필드에 저장하고 <c>ListField</c> 를 보여 주는 데이터 인지 콤보.</summary>
  [ComponentPlatforms(pfidWindows)]
  TDbLookupCombo = class(TDbComboBox)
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
    /// <summary>목록을 지금의 <c>ListSource</c> 로 다시 채운다(보통 자동 — 수동으로 부를 일은 드물다).</summary>
    procedure RebuildList;
    /// <summary>그 키의 표시 글자. 목록에 없으면 빈 문자열.</summary>
    function  DisplayOf(const AKey: string): string;
  published
    /// <summary>목록 데이터셋(공통코드 등).</summary>
    property ListSource: TDataSource read GetListSource write SetListSource;
    /// <summary>목록에서 저장할 값의 필드(코드).</summary>
    property KeyField: string read FKeyField write SetKeyField;
    /// <summary>목록에서 보여 줄 필드(이름).</summary>
    property ListField: string read FListField write SetListField;
  end;

implementation

{$REGION 'uses'}
uses
  Vcl.DataSetBinding;
{$ENDREGION}

{$REGION 'TLookupListLink'}
constructor TLookupListLink.Create(AOwner: TDbLookupCombo);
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

{$REGION 'TDbLookupCombo'}
constructor TDbLookupCombo.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FListLink := TLookupListLink.Create(Self);
end;

destructor TDbLookupCombo.Destroy;
begin
  FreeAndNil(FListLink);
  inherited;
end;

function TDbLookupCombo.GetListSource: TDataSource;
begin
  Result := FListLink.DataSource;
end;

procedure TDbLookupCombo.SetListSource(AValue: TDataSource);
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

procedure TDbLookupCombo.SetKeyField(const AValue: string);
begin
  if FKeyField <> AValue then
  begin
    FKeyField := AValue;
    RebuildList;
  end;
end;

procedure TDbLookupCombo.SetListField(const AValue: string);
begin
  if FListField <> AValue then
  begin
    FListField := AValue;
    RebuildList;
  end;
end;

procedure TDbLookupCombo.Loaded;
begin
  inherited;
  RebuildList;
end;

procedure TDbLookupCombo.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;
  if (AOperation = opRemove) and (FListLink <> nil) and (AComponent = FListLink.DataSource) then
    FListLink.DataSource := nil;
end;

procedure TDbLookupCombo.RebuildList;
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

function TDbLookupCombo.DisplayOf(const AKey: string): string;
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
  RegisterClasses([TDbLookupCombo]);

end.
