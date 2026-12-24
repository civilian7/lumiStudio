/// <summary>
///   봉 데이터 컨테이너. 시간 정렬 보장 + 이진 탐색.
/// </summary>
unit Stock.Bars;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Math,
  Stock.Types;
{$ENDREGION}

type
  /// <summary>
  ///   봉 변경 알림 유형.
  /// </summary>
  TStockBarStoreChange = (sbcReset, sbcAppend, sbcUpdate, sbcInsert);

  TStockBarStoreChangeEvent = procedure(ASender: TObject; AChange: TStockBarStoreChange;
    AFromIndex, AToIndex: Integer) of object;

  /// <summary>
  ///   시간순 정렬된 OHLCV 봉 컨테이너.
  ///   Time 단조 증가를 가정하며, 이진 탐색으로 인덱스를 찾습니다.
  /// </summary>
  TStockBars = class
  private
    FBars: TStockBarArray;
    FCount: Integer;
    FOnChange: TStockBarStoreChangeEvent;
    FRevision: Int64;

    procedure DoChange(AChange: TStockBarStoreChange; AFromIndex, AToIndex: Integer);
    procedure EnsureCapacity(AMin: Integer);
    function GetBar(AIndex: Integer): TStockBar;
    function GetBarPtr(AIndex: Integer): PStockBar;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>
    ///   마지막 봉 뒤에 봉을 추가합니다 (Time이 마지막보다 커야 함).
    /// </summary>
    procedure Append(const ABar: TStockBar);
    /// <summary>
    ///   모든 봉을 제거합니다.
    /// </summary>
    procedure Clear;
    /// <summary>
    ///   주어진 Time과 정확히 일치하는 인덱스. 없으면 -1.
    /// </summary>
    function IndexOfTime(ATime: Int64): Integer;
    /// <summary>
    ///   주어진 Time 이상인 첫 번째 인덱스. 없으면 Count.
    /// </summary>
    function IndexOfTimeGE(ATime: Int64): Integer;
    /// <summary>
    ///   전체 데이터를 교체합니다. Time 기준 오름차순 정렬되어 있어야 합니다.
    /// </summary>
    procedure SetData(const ABars: TStockBarArray);
    /// <summary>
    ///   마지막 봉을 갱신합니다 (실시간 틱 반영용).
    /// </summary>
    procedure UpdateLast(const ABar: TStockBar);
    /// <summary>
    ///   특정 시간의 봉을 갱신하거나 없으면 적절한 위치에 삽입합니다.
    /// </summary>
    procedure UpdateOrInsert(const ABar: TStockBar);

    /// <summary>
    ///   봉 개수.
    /// </summary>
    property Count: Integer read FCount;
    /// <summary>
    ///   데이터 변경 횟수. 모든 변경(Reset/Append/Update/Insert)마다 증가.
    ///   봉이 바뀌었는지 볼 때 이 수를 견준다.
    /// </summary>
    property Revision: Int64 read FRevision;
    /// <summary>
    ///   인덱스로 봉 접근(값 복사).
    /// </summary>
    property Bars[AIndex: Integer]: TStockBar read GetBar; default;
    /// <summary>
    ///   인덱스로 봉 포인터 접근(in-place 수정용).
    /// </summary>
    property BarPtr[AIndex: Integer]: PStockBar read GetBarPtr;

    /// <summary>
    ///   봉이 바뀔 때 호출되는 이벤트. AFromIndex..AToIndex 는 바뀐 인덱스 범위.
    /// </summary>
    property OnChange: TStockBarStoreChangeEvent read FOnChange write FOnChange;
  end;

implementation

{$REGION 'TStockBars'}
constructor TStockBars.Create;
begin
  inherited;
  FCount := 0;
end;

destructor TStockBars.Destroy;
begin
  FBars := nil;

  inherited;
end;

procedure TStockBars.Append(const ABar: TStockBar);
begin
  if (FCount > 0) and (ABar.Time <= FBars[FCount - 1].Time) then
    raise EArgumentException.CreateFmt(
      'TStockBars.Append: time %d <= last time %d', [ABar.Time, FBars[FCount - 1].Time]);

  EnsureCapacity(FCount + 1);
  FBars[FCount] := ABar;
  Inc(FCount);
  DoChange(sbcAppend, FCount - 1, FCount - 1);
end;

procedure TStockBars.Clear;
begin
  FCount := 0;
  DoChange(sbcReset, 0, -1);
end;

procedure TStockBars.DoChange(AChange: TStockBarStoreChange; AFromIndex, AToIndex: Integer);
begin
  Inc(FRevision);
  if Assigned(FOnChange) then
    FOnChange(Self, AChange, AFromIndex, AToIndex);
end;

procedure TStockBars.EnsureCapacity(AMin: Integer);
begin
  if Length(FBars) < AMin then
    SetLength(FBars, Max(AMin, Length(FBars) * 2 + 64));
end;

function TStockBars.GetBar(AIndex: Integer): TStockBar;
begin
  if (AIndex < 0) or (AIndex >= FCount) then
    raise ERangeError.CreateFmt('TStockBars: index %d out of range (count=%d)', [AIndex, FCount]);

  Result := FBars[AIndex];
end;

function TStockBars.GetBarPtr(AIndex: Integer): PStockBar;
begin
  if (AIndex < 0) or (AIndex >= FCount) then
    raise ERangeError.CreateFmt('TStockBars: index %d out of range (count=%d)', [AIndex, FCount]);

  Result := @FBars[AIndex];
end;

function TStockBars.IndexOfTime(ATime: Int64): Integer;
begin
  var LIdx := IndexOfTimeGE(ATime);
  if (LIdx < FCount) and (FBars[LIdx].Time = ATime) then
    Result := LIdx
  else
    Result := -1;
end;

function TStockBars.IndexOfTimeGE(ATime: Int64): Integer;
begin
  var LLo := 0;
  var LHi := FCount;

  while LLo < LHi do
  begin
    var LMid := (LLo + LHi) shr 1;
    if FBars[LMid].Time < ATime then
      LLo := LMid + 1
    else
      LHi := LMid;
  end;

  Result := LLo;
end;

procedure TStockBars.SetData(const ABars: TStockBarArray);
begin
  // AV 방어 — capacity → move → count 순서. 다른 메시지(WM_PAINT)가
  // 중간 진입해 GetBar 호출 시 FCount 만큼 항상 유효한 데이터 보장.
  var LNew := Length(ABars);
  EnsureCapacity(LNew);
  if LNew > 0 then
    Move(ABars[0], FBars[0], LNew * SizeOf(TStockBar));
  FCount := LNew;
  DoChange(sbcReset, 0, FCount - 1);
end;

procedure TStockBars.UpdateLast(const ABar: TStockBar);
begin
  if FCount = 0 then
    raise EInvalidOpException.Create('TStockBars.UpdateLast: store is empty');

  FBars[FCount - 1] := ABar;
  DoChange(sbcUpdate, FCount - 1, FCount - 1);
end;

procedure TStockBars.UpdateOrInsert(const ABar: TStockBar);
begin
  if FCount = 0 then
  begin
    Append(ABar);
    Exit;
  end;

  var LIdx := IndexOfTimeGE(ABar.Time);

  if (LIdx < FCount) and (FBars[LIdx].Time = ABar.Time) then
  begin
    FBars[LIdx] := ABar;
    DoChange(sbcUpdate, LIdx, LIdx);
    Exit;
  end;

  if LIdx = FCount then
  begin
    Append(ABar);
    Exit;
  end;

  EnsureCapacity(FCount + 1);
  Move(FBars[LIdx], FBars[LIdx + 1], (FCount - LIdx) * SizeOf(TStockBar));
  FBars[LIdx] := ABar;
  Inc(FCount);
  DoChange(sbcInsert, LIdx, LIdx);
end;
{$ENDREGION}

end.
