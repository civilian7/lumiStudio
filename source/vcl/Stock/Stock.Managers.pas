/// <summary>차트 매니저 공통 베이스 — string Id + 컬렉션 + Find/Remove/Clear 일원화.
///
/// Phase 4 (Manager/Painter 추상화).
/// 기존 매니저들(IndicatorManager/DrawingManager/MarkersManager/PriceAlertManager/CompareManager)은
/// 모두 string Id 기반으로 FNextId(Integer) + FItems + Add/Remove/Find/Clear 중복 구현 중.
/// 본 베이스는 string Id 자동 발급(접두어+증가번호) + ObjectList 컨테이너 + Find/Remove 일원화.
/// </summary>
unit Stock.Managers;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Generics.Collections;
{$ENDREGION}

type
  /// <summary>
  ///   string Id 를 가진 매니저 항목의 공통 인터페이스.
  /// </summary>
  IStockManagerItem = interface
    ['{8A1B2C3D-4E5F-6789-ABCD-EF0123456789}']
    /// <summary>항목을 식별하는 문자열 반환.</summary>
    function GetId: string;
    /// <summary>GetId 로 조회하는 읽기 전용 항목 식별자.</summary>
    property Id: string read GetId;
  end;

  /// <summary>
  ///   매니저 변경 이벤트.
  /// </summary>
  TStockManagerChange = (mcAdd, mcRemove, mcClear, mcUpdate);
  TStockManagerNotify = reference to procedure(AChange: TStockManagerChange;
    const AItemId: string);

  /// <summary>
  ///   제네릭 매니저 베이스 — string Id/컬렉션/Find/Remove/Clear 일원화.
  ///   자식 클래스는 GetItemId 만 구현하면 됨 (Id 부여는 NewId 로 외부에서).
  /// </summary>
  TStockManager<T: class> = class
  strict private
    FIdPrefix: string;
    FItems: TObjectList<T>;
    FNextId: Integer;
    FOnChange: TStockManagerNotify;
  protected
    procedure DoChange(AChange: TStockManagerChange; const AItemId: string);
    /// <summary>
    ///   구현체가 Id 를 객체에서 조회.
    /// </summary>
    function GetItemId(AItem: T): string; virtual; abstract;
  public
    constructor Create(const AIdPrefix: string = 'item');
    destructor Destroy; override;

    /// <summary>
    ///   항목 추가 (Id 는 항목 생성 시점에 부여돼 있어야 함).
    /// </summary>
    function Add(AItem: T): T;
    /// <summary>
    ///   전체 제거.
    /// </summary>
    procedure Clear;
    /// <summary>
    ///   항목 수.
    /// </summary>
    function Count: Integer;
    /// <summary>
    ///   Id 로 검색. 없으면 nil.
    /// </summary>
    function FindById(const AId: string): T;
    /// <summary>
    ///   새 Id 발급 — "<prefix>_<n>".
    /// </summary>
    function NewId: string;
    /// <summary>
    ///   Id 로 제거.
    /// </summary>
    function Remove(const AId: string): Boolean;
    /// <summary>
    ///   읽기 전용 항목 배열.
    /// </summary>
    function ToArray: TArray<T>;

    /// <summary>매니저가 항목 객체를 소유하는 내부 목록.</summary>
    /// <remarks>주의: 목록을 직접 변경하면 매니저의 변경 알림이 발생하지 않음.</remarks>
    property Items: TObjectList<T> read FItems;
    /// <summary>변경 종류와 항목 Id 를 받는 콜백. 전체 제거 시 빈 Id 전달.</summary>
    property OnChange: TStockManagerNotify read FOnChange write FOnChange;
  end;

implementation

{$REGION 'TStockManager<T>'}
constructor TStockManager<T>.Create(const AIdPrefix: string);
begin
  inherited Create;
  FItems := TObjectList<T>.Create(True);
  FNextId := 0;
  if AIdPrefix = '' then
    FIdPrefix := 'item'
  else
    FIdPrefix := AIdPrefix;
end;

destructor TStockManager<T>.Destroy;
begin
  // OnChange 콜백을 먼저 해제 — Free 도중 자식 객체 알림이 dangling closure 로 가는 것 방지.
  FOnChange := nil;
  FItems.Free;

  inherited;
end;

function TStockManager<T>.Add(AItem: T): T;
begin
  FItems.Add(AItem);
  DoChange(mcAdd, GetItemId(AItem));
  Result := AItem;
end;

procedure TStockManager<T>.Clear;
begin
  FItems.Clear;
  DoChange(mcClear, '');
end;

function TStockManager<T>.Count: Integer;
begin
  Result := FItems.Count;
end;

procedure TStockManager<T>.DoChange(AChange: TStockManagerChange;
  const AItemId: string);
begin
  if Assigned(FOnChange) then
    FOnChange(AChange, AItemId);
end;

function TStockManager<T>.FindById(const AId: string): T;
begin
  for var LItem in FItems do
    if GetItemId(LItem) = AId then
      Exit(LItem);

  Result := nil;
end;

function TStockManager<T>.NewId: string;
begin
  Inc(FNextId);
  Result := FIdPrefix + '_' + IntToStr(FNextId);
end;

function TStockManager<T>.Remove(const AId: string): Boolean;
begin
  var LItem := FindById(AId);
  Result := LItem <> nil;
  if Result then
  begin
    FItems.Remove(LItem);  // OwnsObjects=True → Free 자동
    DoChange(mcRemove, AId);
  end;
end;

function TStockManager<T>.ToArray: TArray<T>;
begin
  Result := FItems.ToArray;
end;
{$ENDREGION}

end.
