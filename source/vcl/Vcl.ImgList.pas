/// <summary>
///   SVG 기반 이미지 리스트. VCL TImageList(래스터)의 SVG 대응 — 항목이 자체 SVG/path 를
///   보유하고(DFM 저장), ImageIndex 로 조회·렌더한다. 렌더는 TSvgIcon(Direct2D → 비트맵,
///   버퍼 캐시)을 재사용한다.
/// </summary>
/// <remarks>
///   컨트롤 연결 패턴(표준 VCL 방식):
///   <code>
///   private
///     FImages: TImageList;
///     FImageIndex: Integer;
///     procedure SetImages(AValue: TImageList);
///   protected
///     procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
///   published
///     property Images: TImageList read FImages write SetImages;
///     property ImageIndex: Integer read FImageIndex write SetImageIndex default -1;
///
///   procedure TMyControl.SetImages(AValue: TImageList);
///   begin
///     if FImages = AValue then Exit;
///     if Assigned(FImages) then FImages.RemoveFreeNotification(Self);
///     FImages := AValue;
///     if Assigned(FImages) then
///     begin
///       FImages.FreeNotification(Self);
///       FImages.OnChange := ImagesChanged;   // 항목 변경 시 재그리기 구독
///     end;
///     Invalidate;
///   end;
///
///   procedure TMyControl.ImagesChanged(ASender: TObject);
///   begin
///     Invalidate;
///   end;
///
///   procedure TMyControl.Notification(AComponent: TComponent; AOperation: TOperation);
///   begin
///     inherited;
///     if (AOperation = opRemove) and (AComponent = FImages) then
///       FImages := nil;
///   end;
///
///   // 그리기 시:
///   if Assigned(FImages) then
///     FImages.Draw(FD2D, FImageIndex, LX, LY, LSize, LColor);
///   </code>
/// </remarks>
unit Vcl.ImgList;


interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.UITypes,
  System.Generics.Collections,
  Vcl.WinControls,
  Vcl.Direct2D,
  Vcl.Controls,
  Vcl.Svg,
  Vcl.Color,
  Winapi.Windows,
  Vcl.Graphics;
{$ENDREGION}


type
  TImageList = class;

  /// <summary>
  ///   이미지 리스트의 한 항목. SvgText(풀 SVG, 다색) 또는 PathData(단일 path, 재색상) 중
  ///   하나로 SVG 를 정의한다. SvgText 가 우선.
  /// </summary>
  TImageItem = class(TCollectionItem)
  private
    FIcon: TSvgIcon;   // 지연 생성 캐시
    FName: string;
    FPathData: string;
    FStrokeWidth: Single;
    FSvgText: string;
    FViewBoxH: Single;
    FViewBoxW: Single;

    function  GetIcon: TSvgIcon;
    procedure InvalidateIcon;
    procedure SetPathData(const AValue: string);
    procedure SetStrokeWidth(const AValue: Single);
    procedure SetSvgText(const AValue: string);
    procedure SetViewBoxH(const AValue: Single);
    procedure SetViewBoxW(const AValue: Single);
  protected
    function GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;
    destructor Destroy; override;

    procedure Assign(ASource: TPersistent); override;

    /// <summary>이 항목의 렌더용 TSvgIcon(지연 생성). 소스가 비어 있으면 nil.</summary>
    property Icon: TSvgIcon read GetIcon;
  published
    /// <summary>디자인타임 식별용 이름(선택). 렌더에는 영향 없음.</summary>
    property Name: string read FName write FName;
    /// <summary>단일 path 의 d 데이터(단색·재색상용). SvgText 가 비어 있을 때 사용.</summary>
    property PathData: string read FPathData write SetPathData;
    /// <summary>풀 SVG XML(다색, 색 재지정 없이 원본 렌더). 지정 시 PathData 보다 우선.</summary>
    property SvgText: string read FSvgText write SetSvgText;
    /// <summary>PathData 모드의 viewBox 폭(기본 24).</summary>
    property ViewBoxW: Single read FViewBoxW write SetViewBoxW;
    /// <summary>PathData 모드의 viewBox 높이(기본 24).</summary>
    property ViewBoxH: Single read FViewBoxH write SetViewBoxH;
    /// <summary>PathData 모드에서 0 이면 fill, &gt;0 이면 stroke(아웃라인) 렌더.</summary>
    property StrokeWidth: Single read FStrokeWidth write SetStrokeWidth;
  end;

  /// <summary>TImageItem 컬렉션.</summary>
  TImageCollection = class(TControlOwnedCollection)
  private
    function  GetItem(AIndex: Integer): TImageItem;
    procedure SetItem(AIndex: Integer; const AValue: TImageItem);
  protected
    procedure Update(AItem: TCollectionItem); override;
  public
    constructor Create(AOwner: TPersistent);
    /// <summary>새 항목을 추가해 반환합니다.</summary>
    function Add: TImageItem;
    /// <summary>인덱스로 이미지에 접근합니다.</summary>
    property Items[AIndex: Integer]: TImageItem read GetItem write SetItem; default;
  end;

  /// <summary>
  ///   델파이 <c>Vcl.ImgList.TChangeLink</c> — 이미지 목록이 바뀌면 <c>OnChange</c> 를 부른다. 옮긴 코드가
  ///   <c>Images.RegisterChanges(FLink)</c> 로 쓴다. 해제하면 스스로 등록을 푼다.
  /// </summary>
  TChangeLink = class(TObject)
  private
    FSender: TImageList;
    FOnChange: TNotifyEvent;
  public
    destructor Destroy; override;
    procedure Change; virtual;
    property Sender: TImageList read FSender write FSender;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

  /// <summary>
  ///   SVG 아이콘 이미지 리스트 컴포넌트. 컨트롤의 Images 프로퍼티에 연결하고 ImageIndex 로
  ///   항목을 지정해 그린다.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TImageList = class(TComponent)
  private
    FChangeListeners: TList<TNotifyEvent>;
    FChangeLinks: TList<TChangeLink>;
    FColor: TColor;
    FItems: TImageCollection;
    FSize: Integer;

    FOnChange: TNotifyEvent;
    procedure SetItems(const AValue: TImageCollection);
    function  IsItemsStored: Boolean;
    procedure SetSquareSize(AValue: Integer);
    /// <summary>GDI 캔버스에 그린다. 그릴 그림이 없거나 그리지 못했으면 False.</summary>
    function  Painted(ACanvas: Vcl.Graphics.TCanvas; AX, AY, AIndex: Integer; AEnabled: Boolean): Boolean;
  protected
    /// <summary>Items 변경 시 OnChange 및 등록된 모든 리스너를 호출합니다.</summary>
    procedure DoChange; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>변경 알림 리스너를 등록합니다(다중 구독). 여러 컨트롤이 한 리스트를 공유할 때 각자 등록.</summary>
    procedure RegisterChanges(AListener: TNotifyEvent); overload;
    /// <summary>변경 알림 리스너를 해제합니다.</summary>
    procedure UnregisterChanges(AListener: TNotifyEvent); overload;
    /// <summary>델파이 모양 — 링크의 <c>OnChange</c> 가 변경을 받는다.</summary>
    procedure RegisterChanges(ALink: TChangeLink); overload;
    procedure UnregisterChanges(ALink: TChangeLink); overload;

    /// <summary>항목 수.</summary>
    function Count: Integer;
    /// <summary>인덱스의 렌더용 아이콘. 범위 밖이거나 소스가 비면 nil.</summary>
    function GetIcon(AIndex: Integer): TSvgIcon;
    /// <summary>인덱스가 유효한 항목을 가리키는지.</summary>
    function IsValidIndex(AIndex: Integer): Boolean;

    /// <summary>기본 Size·Color 로 (AX,AY)에 그립니다.</summary>
    procedure Draw(AD2D: TD2DCanvas; AIndex, AX, AY: Integer); overload;
    /// <summary>크기·색을 지정해 그립니다. PathData 항목만 색이 적용됩니다(풀 SVG 는 원본색).</summary>
    procedure Draw(AD2D: TD2DCanvas; AIndex, AX, AY, ASize: Integer; AColor: TColor; AAlpha: Single = 1.0); overload;
    /// <summary>활성 여부에 맞게 그립니다 — 비활성인 색 아이콘(풀 SVG)은 옅게(<c>TSvgIcon.DrawState</c>).
    ///   AColor 는 그 상태의 글자 색 그대로.</summary>
    procedure DrawState(AD2D: TD2DCanvas; AIndex, AX, AY, ASize: Integer; AColor: TColor; AEnabled: Boolean;
      AAlpha: Single = 1.0);
    /// <summary>델파이 모양 — GDI 캔버스의 (X, Y) 에 기본 Size·Color 로 그립니다.</summary>
    /// <remarks>
    ///   아이콘의 투명도를 살려 얹는다(알파 블렌드). <paramref name="Enabled"/> 가 False 면 흐리게 그린다.
    ///   인덱스가 범위 밖이면 아무것도 그리지 않는다.
    /// </remarks>
    procedure Draw(Canvas: Vcl.Graphics.TCanvas; X, Y, Index: Integer; Enabled: Boolean = True); overload;
    /// <summary>델파이 모양 — 비트맵을 리스트의 크기로 맞추고 그림을 그린다. 그림이 없으면 False 이고 비트맵은 그대로다.</summary>
    /// <remarks>비트맵에 있던 것 위에 얹는다(델파이와 같다): 아이콘의 투명한 자리에는 원래 화소가 남는다.</remarks>
    function GetBitmap(Index: Integer; Image: Vcl.Graphics.TBitmap): Boolean;
    /// <summary>델파이의 Width — <see cref="Size"/> 와 같은 값이다(아이콘은 정사각형).</summary>
    /// <remarks>주의: Width 와 Height 는 <b>한 값</b>이라, 한쪽을 바꾸면 다른 쪽도 바뀐다.</remarks>
    property Width: Integer read FSize write SetSquareSize;
    /// <summary>델파이의 Height — <see cref="Size"/> 와 같은 값이다(아이콘은 정사각형).</summary>
    property Height: Integer read FSize write SetSquareSize;
  published
    /// <summary>이미지 항목 목록.</summary>
    property Items: TImageCollection read FItems write SetItems stored IsItemsStored;
    /// <summary>기본 렌더 크기(픽셀). Draw 의 크기 미지정 오버로드에서 사용. 기본 16.</summary>
    property Size: Integer read FSize write FSize default 16;
    /// <summary>PathData 항목의 기본 렌더 색. 기본 clWindowText.</summary>
    property Color: TColor read FColor write FColor default clWindowText;
    /// <summary>Items(항목 추가·삭제·속성 변경)가 바뀔 때 발생. 연결 컨트롤이 Invalidate 하도록 구독.</summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

  /// <summary>
  ///   컨트롤이 TImageList 를 참조할 때의 연결 보일러플레이트(free-notification + 변경 구독 +
  ///   무효화)를 캡슐화한다. 컨트롤은 이 링크를 소유(Create/Free)하고, 자신의 Notification 을
  ///   HandleNotification 으로 포워딩하며, Images 프로퍼티를 링크에 위임하면 된다.
  /// </summary>
  TImageListLink = class
  private
    FControl: TControl;
    FImages: TImageList;

    FOnChange: TNotifyEvent;
    procedure ImagesChanged(ASender: TObject);
    procedure SetImages(AValue: TImageList);
  public
    /// <summary>AControl = 이 링크를 소유하는 컨트롤(무효화·free-notification 대상).</summary>
    constructor Create(AControl: TControl);
    destructor Destroy; override;
    /// <summary>소유 컨트롤의 Notification 에서 호출 — 이미지리스트 해제 시 참조를 정리한다.</summary>
    procedure HandleNotification(AComponent: TComponent; AOperation: TOperation);
    /// <summary>연결된 이미지 리스트. 설정 시 이전 리스트 구독 해제 + 새 리스트 구독.</summary>
    property Images: TImageList read FImages write SetImages;
    /// <summary>연결된 리스트가 바뀌거나(교체·해제 포함) 그 내용이 바뀌면 무효화 <b>전에</b> 불린다.</summary>
    /// <remarks>아이콘 유무처럼 리스트 내용에서 계산해 캐시한 값을 버리는 자리다.</remarks>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

/// <summary>
///   아이템 아이콘을 해석한다: AImages[AImageIndex] 가 유효하면 그 아이콘을, 아니면 AIconName 을
///   전역 레지스트리(SvgIcons)에서 찾는다. 둘 다 없으면 nil. 아이템 컨트롤의 아이콘 그리기 공통.
/// </summary>
function ItemIcon(AImages: TImageList; AImageIndex: Integer; const AIconName: string): TSvgIcon;


type
  TImageIndex = System.UITypes.TImageIndex;


implementation

{ ---- Vcl.ImgList ---- }


{$REGION 'TImageItem'}
constructor TImageItem.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);
  FViewBoxW := 24;
  FViewBoxH := 24;
  FStrokeWidth := 0;
end;

destructor TImageItem.Destroy;
begin
  FreeAndNil(FIcon);
  inherited;
end;

procedure TImageItem.Assign(ASource: TPersistent);
begin
  if ASource is TImageItem then
  begin
    var LSrc := TImageItem(ASource);
    FName := LSrc.FName;
    FPathData := LSrc.FPathData;
    FSvgText := LSrc.FSvgText;
    FViewBoxW := LSrc.FViewBoxW;
    FViewBoxH := LSrc.FViewBoxH;
    FStrokeWidth := LSrc.FStrokeWidth;
    InvalidateIcon;
    Changed(False);
  end
  else
  begin
    inherited Assign(ASource);
  end;
end;

function TImageItem.GetDisplayName: string;
begin
  if FName <> '' then
  begin
    Result := FName;
  end
  else
  begin
    Result := Format('Item %d', [Index]);
  end;
end;

procedure TImageItem.InvalidateIcon;
begin
  FreeAndNil(FIcon);
end;

function TImageItem.GetIcon: TSvgIcon;
begin
  if FIcon = nil then
  begin
    if FSvgText <> '' then
    begin
      FIcon := TSvgIcon.CreateFromSvg(FSvgText);
    end
    else
    if FPathData <> '' then
    begin
      FIcon := TSvgIcon.Create(FPathData, FViewBoxW, FViewBoxH, FStrokeWidth);
    end;
  end;

  Result := FIcon;
end;

procedure TImageItem.SetPathData(const AValue: string);
begin
  if FPathData = AValue then
  begin
    Exit;
  end;

  FPathData := AValue;
  InvalidateIcon;
  Changed(False);
end;

procedure TImageItem.SetSvgText(const AValue: string);
begin
  if FSvgText = AValue then
  begin
    Exit;
  end;

  FSvgText := AValue;
  InvalidateIcon;
  Changed(False);
end;

procedure TImageItem.SetStrokeWidth(const AValue: Single);
begin
  if FStrokeWidth = AValue then
  begin
    Exit;
  end;

  FStrokeWidth := AValue;
  InvalidateIcon;
  Changed(False);
end;

procedure TImageItem.SetViewBoxW(const AValue: Single);
begin
  if FViewBoxW = AValue then
  begin
    Exit;
  end;

  FViewBoxW := AValue;
  InvalidateIcon;
  Changed(False);
end;

procedure TImageItem.SetViewBoxH(const AValue: Single);
begin
  if FViewBoxH = AValue then
  begin
    Exit;
  end;

  FViewBoxH := AValue;
  InvalidateIcon;
  Changed(False);
end;
{$ENDREGION}

{$REGION 'TImageCollection'}
constructor TImageCollection.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TImageItem);
end;

function TImageCollection.Add: TImageItem;
begin
  Result := TImageItem(inherited Add);
end;

function TImageCollection.GetItem(AIndex: Integer): TImageItem;
begin
  Result := TImageItem(inherited Items[AIndex]);
end;

procedure TImageCollection.SetItem(AIndex: Integer; const AValue: TImageItem);
begin
  inherited Items[AIndex] := AValue;
end;

procedure TImageCollection.Update(AItem: TCollectionItem);
begin
  inherited;
  if GetOwner is TImageList then
  begin
    TImageList(GetOwner).DoChange;
  end;
end;
{$ENDREGION}

{$REGION 'TImageList'}
function TImageList.IsItemsStored: Boolean;
begin
  Result := Items.Count > 0;
end;

constructor TImageList.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FChangeListeners := TList<TNotifyEvent>.Create;
  FChangeLinks := TList<TChangeLink>.Create;
  FItems := TImageCollection.Create(Self);
  FSize := 16;
  FColor := clWindowText;
end;

destructor TImageList.Destroy;
begin
  FItems.Free;
  // inherited 가 링크된 컨트롤들에게 opRemove 를 브로드캐스트하고, 링크는 그 시점에
  // UnregisterChanges 를 호출한다 — 리스너 목록은 반드시 inherited 이후에 해제한다.
  inherited;
  FreeAndNil(FChangeListeners);

  { 남은 링크는 이 목록을 더 가리키지 않게 한다 — 링크가 나중에 해제되며 등록을 풀려 든다 }
  if Assigned(FChangeLinks) then
  begin
    for var LLink in FChangeLinks do
    begin
      LLink.FSender := nil;
    end;
  end;

  FreeAndNil(FChangeLinks);
end;

destructor TChangeLink.Destroy;
begin
  if Assigned(FSender) then
  begin
    FSender.UnregisterChanges(Self);
  end;

  inherited;
end;

procedure TChangeLink.Change;
begin
  if Assigned(FOnChange) then
  begin
    FOnChange(FSender);
  end;
end;

procedure TImageList.RegisterChanges(ALink: TChangeLink);
begin
  if Assigned(FChangeLinks) and Assigned(ALink) and not FChangeLinks.Contains(ALink) then
  begin
    ALink.FSender := Self;
    FChangeLinks.Add(ALink);
  end;
end;

procedure TImageList.UnregisterChanges(ALink: TChangeLink);
begin
  if Assigned(FChangeLinks) and Assigned(ALink) and (FChangeLinks.Remove(ALink) >= 0) then
  begin
    ALink.FSender := nil;
  end;
end;

procedure TImageList.RegisterChanges(AListener: TNotifyEvent);
begin
  if Assigned(FChangeListeners) and Assigned(AListener) and not FChangeListeners.Contains(AListener) then
  begin
    FChangeListeners.Add(AListener);
  end;
end;

procedure TImageList.UnregisterChanges(AListener: TNotifyEvent);
begin
  if Assigned(FChangeListeners) then
  begin
    FChangeListeners.Remove(AListener);
  end;
end;

procedure TImageList.DoChange;
begin
  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;

  if Assigned(FChangeLinks) then
  begin
    for var LLink in FChangeLinks.ToArray do
    begin
      LLink.Change;
    end;
  end;

  if not Assigned(FChangeListeners) then
  begin
    Exit;
  end;

  // 스냅샷 순회 — 리스너가 통지 중 Register/Unregister 로 목록을 변경해도 안전
  for var LListener in FChangeListeners.ToArray do
  begin
    LListener(Self);
  end;
end;

function TImageList.Count: Integer;
begin
  Result := FItems.Count;
end;

function TImageList.IsValidIndex(AIndex: Integer): Boolean;
begin
  Result := (AIndex >= 0) and (AIndex < FItems.Count);
end;

function TImageList.GetIcon(AIndex: Integer): TSvgIcon;
begin
  if IsValidIndex(AIndex) then
  begin
    Result := FItems[AIndex].Icon;
  end
  else
  begin
    Result := nil;
  end;
end;

procedure TImageList.SetItems(const AValue: TImageCollection);
begin
  FItems.Assign(AValue);
end;

type
  TCanvasAccess = class(Vcl.Graphics.TCanvas);

procedure TImageList.SetSquareSize(AValue: Integer);
begin
  if (AValue > 0) and (AValue <> FSize) then
  begin
    FSize := AValue;
    DoChange;
  end;
end;

procedure TImageList.Draw(Canvas: Vcl.Graphics.TCanvas; X, Y, Index: Integer; Enabled: Boolean);
begin
  Painted(Canvas, X, Y, Index, Enabled);
end;

function TImageList.GetBitmap(Index: Integer; Image: Vcl.Graphics.TBitmap): Boolean;
begin
  if (Image = nil) or (GetIcon(Index) = nil) then
  begin
    Exit(False);
  end;

  Image.SetSize(FSize, FSize);
  Result := Painted(Image.Canvas, 0, 0, Index, True);
end;

function TImageList.Painted(ACanvas: Vcl.Graphics.TCanvas; AX, AY, AIndex: Integer; AEnabled: Boolean): Boolean;
const
  DisabledAlpha = Round(255 * SVG_DISABLED_ALPHA);  { 40 % — D2D 로 그릴 때(DrawState)와 같은 값 }
begin
  Result := False;
  var LIcon := GetIcon(AIndex);
  var LPixels: TArray<Cardinal>;
  if (LIcon = nil) or (ACanvas = nil) or not LIcon.RenderBuffer(FSize, FColor, LPixels) or
    (Length(LPixels) < FSize * FSize) then
  begin
    Exit;
  end;

  { 화소는 미리 곱한 BGRA, 위에서 아래로 — 같은 모양의 DIB 에 옮겨 알파 블렌드한다. }
  var LInfo := Default(TBitmapInfo);
  LInfo.bmiHeader.biSize := SizeOf(LInfo.bmiHeader);
  LInfo.bmiHeader.biWidth := FSize;
  LInfo.bmiHeader.biHeight := -FSize;
  LInfo.bmiHeader.biPlanes := 1;
  LInfo.bmiHeader.biBitCount := 32;
  LInfo.bmiHeader.biCompression := BI_RGB;

  var LBits: Pointer := nil;
  var LSection := CreateDIBSection(0, LInfo, DIB_RGB_COLORS, LBits, 0, 0);
  if (LSection = 0) or (LBits = nil) then
  begin
    Exit;
  end;

  var LMemory := CreateCompatibleDC(0);
  try
    Move(LPixels[0], LBits^, FSize * FSize * SizeOf(Cardinal));
    var LPrevious := SelectObject(LMemory, LSection);

    var LBlend: TBlendFunction;
    LBlend.BlendOp := AC_SRC_OVER;
    LBlend.BlendFlags := 0;
    LBlend.SourceConstantAlpha := if AEnabled then 255 else DisabledAlpha;
    LBlend.AlphaFormat := AC_SRC_ALPHA;
    Result := GdiAlphaBlend(ACanvas.Handle, AX, AY, FSize, FSize, LMemory, 0, 0, FSize, FSize, LBlend);

    SelectObject(LMemory, LPrevious);
  finally
    DeleteDC(LMemory);
    DeleteObject(LSection);
  end;

  TCanvasAccess(ACanvas).Changed;
end;

procedure TImageList.Draw(AD2D: TD2DCanvas; AIndex, AX, AY: Integer);
begin
  Draw(AD2D, AIndex, AX, AY, FSize, FColor, 1.0);
end;

procedure TImageList.Draw(AD2D: TD2DCanvas; AIndex, AX, AY, ASize: Integer; AColor: TColor; AAlpha: Single);
begin
  var LIcon := GetIcon(AIndex);
  if LIcon <> nil then
  begin
    LIcon.Draw(AD2D, AX, AY, ASize, AColor, AAlpha);
  end;
end;

procedure TImageList.DrawState(AD2D: TD2DCanvas; AIndex, AX, AY, ASize: Integer; AColor: TColor; AEnabled: Boolean;
  AAlpha: Single);
begin
  var LIcon := GetIcon(AIndex);
  if LIcon <> nil then
  begin
    LIcon.DrawState(AD2D, AX, AY, ASize, AColor, AEnabled, AAlpha);
  end;
end;
{$ENDREGION}

{$REGION 'TImageListLink'}
constructor TImageListLink.Create(AControl: TControl);
begin
  inherited Create;
  FControl := AControl;
end;

destructor TImageListLink.Destroy;
begin
  SetImages(nil);   // 구독/free-notification 해제
  inherited;
end;

procedure TImageListLink.ImagesChanged(ASender: TObject);
begin
  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;

  if Assigned(FControl) then
  begin
    FControl.Invalidate;
  end;
end;

procedure TImageListLink.SetImages(AValue: TImageList);
begin
  if FImages = AValue then
  begin
    Exit;
  end;

  if Assigned(FImages) then
  begin
    FImages.UnregisterChanges(ImagesChanged);
    FImages.RemoveFreeNotification(FControl);
  end;

  FImages := AValue;

  if Assigned(FImages) then
  begin
    FImages.FreeNotification(FControl);
    FImages.RegisterChanges(ImagesChanged);
  end;

  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;

  if Assigned(FControl) then
  begin
    FControl.Invalidate;
  end;
end;

procedure TImageListLink.HandleNotification(AComponent: TComponent; AOperation: TOperation);
begin
  if (AOperation = opRemove) and (AComponent = FImages) then
  begin
    // 참조를 끊기 전에 리스너 등록도 해제 — 남겨두면 리스트가 파괴된 뒤(또는 다른
    // 폼으로 옮겨진 뒤) 지연 통지가 이 링크를 호출하는 UAF 가 된다.
    // (TImageList.Destroy 가 리스너 목록을 inherited 이후 해제하므로 이 시점에 안전)
    FImages.UnregisterChanges(ImagesChanged);
    FImages := nil;
    if Assigned(FControl) then
    begin
      FControl.Invalidate;
    end;
  end;
end;
{$ENDREGION}

function ItemIcon(AImages: TImageList; AImageIndex: Integer; const AIconName: string): TSvgIcon;
begin
  if Assigned(AImages) and AImages.IsValidIndex(AImageIndex) then
  begin
    Result := AImages.GetIcon(AImageIndex);
  end
  else
  if AIconName <> '' then
  begin
    Result := SvgIcons.Get(AIconName);
  end
  else
  begin
    Result := nil;
  end;
end;




end.
