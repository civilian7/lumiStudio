/// <summary>
///   데이터셋과 피벗 그리드를 잇는 컴포넌트(<see cref="TDbPivotLink"/>). Vcl.DbBoardCtrls 에서 떼어 왔다 — 피벗
///   패키지(vclpivot)에 두어, 보드 컨트롤을 쓰는 앱이 피벗을 끌고 가지 않게.
/// </summary>
unit Vcl.DbPivotLink;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  Data.DB,
  Vcl.PivotGrid;
{$ENDREGION}

type
  TDbPivotLink = class;

  /// <summary>데이터셋 통지를 <see cref="TDbPivotLink"/> 로 넘기는 링크.</summary>
  TDbPivotDataLink = class(TDataLink)
  strict private
    FOwner: TDbPivotLink;
  protected
    procedure ActiveChanged; override;
    procedure DataSetChanged; override;
    procedure DataSetScrolled(ADistance: Integer); override;
    procedure LayoutChanged; override;
    procedure RecordChanged(AField: TField); override;
  public
    /// <summary>링크를 만든다.</summary>
    /// <param name="AOwner">통지를 받을 컴포넌트. 소유하지 않는다.</param>
    constructor Create(AOwner: TDbPivotLink);
  end;

  /// <summary>데이터셋과 피벗 그리드를 잇는다 — 데이터셋이 열리거나 바뀌면 피벗의 원본을 다시 읽힌다.</summary>
  /// <remarks>
  ///   읽기는 <c>TPivotDataSetSource</c> 가 한다(레코드를 통째로 복사한 스냅숏). 이 컴포넌트는 그것을 <b>언제</b>
  ///   다시 만들지만 정한다.
  ///   <para>주의: 피벗에는 현재 레코드가 없으므로 커서만 움직인 통지에는 다시 읽지 않는다. 다시 읽는 때는
  ///   열림·닫힘, 필드 구성 변경, 레코드 수 변화, 편집한 레코드의 저장이다. 건수가 같은 재조회(<c>Refresh</c>)는
  ///   알아챌 수 없으니 <see cref="Reload"/> 를 직접 부른다.</para>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDbPivotLink = class(TComponent)
  strict private
    FDirty: Boolean;
    FLink: TDbPivotDataLink;
    FLoadCount: Integer;
    FLoadedRecords: Integer;
    FPivotGrid: TPivotGrid;
    FReading: Boolean;
    function  GetDataSource: TDataSource;
    procedure SetDataSource(AValue: TDataSource);
    procedure SetPivotGrid(AValue: TPivotGrid);
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>컴포넌트를 만들고 데이터 연결을 준비한다.</summary>
    /// <param name="AOwner">소유자.</param>
    constructor Create(AOwner: TComponent); override;
    /// <summary>데이터 연결을 끊고 해제한다.</summary>
    destructor Destroy; override;

    /// <summary>링크가 「내용이 바뀌었다」를 알릴 때 부른다.</summary>
    procedure LinkDataChanged;
    /// <summary>링크가 「편집 중인 레코드의 값이 바뀌었다」를 알릴 때 부른다.</summary>
    procedure LinkRecordChanged;
    /// <summary>데이터셋을 다시 읽어 피벗에 물리고 큐브를 다시 계산한다. 닫혀 있으면 피벗을 비운다.</summary>
    /// <remarks>편집·삽입 중에는 읽지 않고, 저장되면 읽는다.</remarks>
    procedure Reload;

    /// <summary>피벗에 원본을 물린 횟수.</summary>
    property LoadCount: Integer read FLoadCount;
  published
    /// <summary>레코드를 읽어 올 데이터 소스.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>원본을 물릴 피벗 그리드.</summary>
    property PivotGrid: TPivotGrid read FPivotGrid write SetPivotGrid;
  end;

implementation

{$REGION 'uses'}
uses
  Vcl.DataSetBinding,
  System.Pivot.Types,
  Vcl.PivotDataSetSource;
{$ENDREGION}

{$REGION 'TDbPivotDataLink'}

constructor TDbPivotDataLink.Create(AOwner: TDbPivotLink);
begin
  inherited Create;

  FOwner := AOwner;
end;

procedure TDbPivotDataLink.ActiveChanged;
begin
  FOwner.Reload;
end;

procedure TDbPivotDataLink.DataSetChanged;
begin
  if SCIsScanEcho(DataSet) then
  begin
    Exit;
  end;

  FOwner.LinkDataChanged;
end;

procedure TDbPivotDataLink.DataSetScrolled(ADistance: Integer);
begin
  { 피벗에는 현재 레코드가 없다 — 조상처럼 DataSetChanged 로 넘기면 스크롤마다 전 레코드를 다시 읽는다. }
end;

procedure TDbPivotDataLink.LayoutChanged;
begin
  FOwner.Reload;
end;

procedure TDbPivotDataLink.RecordChanged(AField: TField);
begin
  FOwner.LinkRecordChanged;
end;

{$ENDREGION}

{$REGION 'TDbPivotLink'}

constructor TDbPivotLink.Create(AOwner: TComponent);
begin
  inherited;

  FLoadedRecords := -1;
  FLink := TDbPivotDataLink.Create(Self);
end;

destructor TDbPivotLink.Destroy;
begin
  FreeAndNil(FLink);

  inherited;
end;

function TDbPivotLink.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

procedure TDbPivotLink.LinkDataChanged;
begin
  { 주의: 스냅숏 원본은 읽는 동안 스스로 DisableControls·EnableControls 를 하고, 그 끝의 통지가 여기로 온다.
    그것에 다시 읽으면 끝나지 않는다. }
  if FReading then
  begin
    Exit;
  end;

  var LDs := FLink.DataSet;
  if (LDs = nil) or not LDs.Active or (LDs.State <> dsBrowse) then
  begin
    Exit;
  end;

  { First·Last·Locate 도 이 통지로 온다 — 내용이 바뀐 흔적(편집한 레코드, 달라진 건수)이 있을 때만 읽는다. }
  if FDirty or (LDs.RecordCount <> FLoadedRecords) then
  begin
    Reload;
  end;
end;

procedure TDbPivotLink.LinkRecordChanged;
begin
  FDirty := True;
end;

procedure TDbPivotLink.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if AOperation <> opRemove then
  begin
    Exit;
  end;

  if AComponent = FPivotGrid then
  begin
    FPivotGrid := nil;
  end;

  if (FLink <> nil) and (AComponent = FLink.DataSource) then
  begin
    SetDataSource(nil);
  end;
end;

procedure TDbPivotLink.Reload;
begin
  if (csDestroying in ComponentState) or FReading or (FPivotGrid = nil) or
     (csDestroying in FPivotGrid.ComponentState) then
  begin
    Exit;
  end;

  var LDs := FLink.DataSet;
  var LActive := FLink.Active and (LDs <> nil) and LDs.Active;

  { 주의: 편집·삽입 중에는 읽지 않는다 — 스냅숏이 First 로 커서를 옮기며 미완성 편집을 저장시킨다. }
  if LActive and (LDs.State <> dsBrowse) then
  begin
    FDirty := True;
    Exit;
  end;

  var LSource: IPivotDataSource := nil;
  if LActive then
  begin
    FReading := True;
    try
      LSource := TPivotDataSetSource.Create(LDs);
    finally
      FReading := False;
    end;

    FLoadedRecords := LDs.RecordCount;
  end
  else
  begin
    FLoadedRecords := -1;
  end;

  FDirty := False;
  Inc(FLoadCount);

  FPivotGrid.Source := LSource;
  FPivotGrid.Refresh;
end;

procedure TDbPivotLink.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;

  if AValue <> nil then
  begin
    AValue.FreeNotification(Self);
  end;
end;

procedure TDbPivotLink.SetPivotGrid(AValue: TPivotGrid);
begin
  if FPivotGrid = AValue then
  begin
    Exit;
  end;

  if FPivotGrid <> nil then
  begin
    FPivotGrid.RemoveFreeNotification(Self);
  end;

  FPivotGrid := AValue;

  if FPivotGrid <> nil then
  begin
    FPivotGrid.FreeNotification(Self);
    Reload;
  end;
end;

{$ENDREGION}

end.
