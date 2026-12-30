/// <summary>
///   Component linking a dataset and a pivot grid (<see cref="TDBPivotLink"/>). Split off from Vcl.DbBoardCtrls — it
///   is in the pivot package (vclpivot) so that apps using board controls do not drag the pivot along.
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
  TDBPivotLink = class;

  /// <summary>Link that forwards dataset notifications to <see cref="TDBPivotLink"/>.</summary>
  TDBPivotDataLink = class(TDataLink)
  strict private
    FOwner: TDBPivotLink;
  protected
    procedure ActiveChanged; override;
    procedure DataSetChanged; override;
    procedure DataSetScrolled(ADistance: Integer); override;
    procedure LayoutChanged; override;
    procedure RecordChanged(AField: TField); override;
  public
    /// <summary>Creates the link.</summary>
    /// <param name="AOwner">Component that receives the notifications. Not owned.</param>
    constructor Create(AOwner: TDBPivotLink);
  end;

  /// <summary>Links a dataset and a pivot grid — when the dataset opens or changes, has the pivot reread its source.</summary>
  /// <remarks>
  ///   <c>TPivotDataSetSource</c> does the reading (a snapshot copying the records whole). This component only decides
  ///   when to make it again.
  ///   <para>Warning: a pivot has no current record, so notifications where only the cursor moved do not reread. It
  ///   rereads on open/close, field configuration change, record count change and saving of an edited record. A
  ///   requery with the same count (<c>Refresh</c>) cannot be detected, so call <see cref="Reload"/> yourself.</para>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBPivotLink = class(TComponent)
  strict private
    FDirty: Boolean;
    FLink: TDBPivotDataLink;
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
    /// <summary>Creates the component and prepares the data link.</summary>
    /// <param name="AOwner">Owner.</param>
    constructor Create(AOwner: TComponent); override;
    /// <summary>Cuts the data connection and frees itself.</summary>
    destructor Destroy; override;

    /// <summary>Called when the link reports "content changed".</summary>
    procedure LinkDataChanged;
    /// <summary>Called when the link reports "a value of the record being edited changed".</summary>
    procedure LinkRecordChanged;
    /// <summary>Rereads the dataset, attaches it to the pivot and recomputes the cube. If closed, the pivot is emptied.</summary>
    /// <remarks>Does not read during edit or insert; reads when saved.</remarks>
    procedure Reload;

    /// <summary>Number of times a source was attached to the pivot.</summary>
    property LoadCount: Integer read FLoadCount;
  published
    /// <summary>Data source to read records from.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Pivot grid to attach the source to.</summary>
    property PivotGrid: TPivotGrid read FPivotGrid write SetPivotGrid;
  end;

implementation

{$REGION 'uses'}
uses
  Vcl.DataSetBinding,
  System.Pivot.Types,
  Vcl.PivotDataSetSource;
{$ENDREGION}

{$REGION 'TDBPivotDataLink'}

constructor TDBPivotDataLink.Create(AOwner: TDBPivotLink);
begin
  inherited Create;

  FOwner := AOwner;
end;

procedure TDBPivotDataLink.ActiveChanged;
begin
  FOwner.Reload;
end;

procedure TDBPivotDataLink.DataSetChanged;
begin
  if IsScanEcho(DataSet) then
  begin
    Exit;
  end;

  FOwner.LinkDataChanged;
end;

procedure TDBPivotDataLink.DataSetScrolled(ADistance: Integer);
begin
  { 피벗에는 현재 레코드가 없다 — 조상처럼 DataSetChanged 로 넘기면 스크롤마다 전 레코드를 다시 읽는다. }
end;

procedure TDBPivotDataLink.LayoutChanged;
begin
  FOwner.Reload;
end;

procedure TDBPivotDataLink.RecordChanged(AField: TField);
begin
  FOwner.LinkRecordChanged;
end;

{$ENDREGION}

{$REGION 'TDBPivotLink'}

constructor TDBPivotLink.Create(AOwner: TComponent);
begin
  inherited;

  FLoadedRecords := -1;
  FLink := TDBPivotDataLink.Create(Self);
end;

destructor TDBPivotLink.Destroy;
begin
  FreeAndNil(FLink);

  inherited;
end;

function TDBPivotLink.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

procedure TDBPivotLink.LinkDataChanged;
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

procedure TDBPivotLink.LinkRecordChanged;
begin
  FDirty := True;
end;

procedure TDBPivotLink.Notification(AComponent: TComponent; AOperation: TOperation);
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

procedure TDBPivotLink.Reload;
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

procedure TDBPivotLink.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;

  if AValue <> nil then
  begin
    AValue.FreeNotification(Self);
  end;
end;

procedure TDBPivotLink.SetPivotGrid(AValue: TPivotGrid);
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
