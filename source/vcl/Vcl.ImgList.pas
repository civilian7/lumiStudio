/// <summary>
///   SVG-based image list. The SVG counterpart of VCL TImageList (raster): each item holds its own SVG/path
///   (stored in the DFM) and is looked up and rendered by ImageIndex. Rendering reuses TSvgIcon (Direct2D → bitmap,
///   buffer cache).
/// </summary>
/// <remarks>
///   Control connection pattern (standard VCL way):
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
///       FImages.OnChange := ImagesChanged;   // subscribe to repaint on item change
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
///   // when drawing:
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
  ///   One item of the image list. Defines an SVG by either SvgText (full SVG, multicolor) or PathData (single path,
  ///   recolorable). SvgText takes precedence.
  /// </summary>
  TImageItem = class(TCollectionItem)
  private
    FIcon: TSvgIcon;   // lazily created cache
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

    /// <summary>TSvgIcon for rendering this item (created lazily). nil if the source is empty.</summary>
    property Icon: TSvgIcon read GetIcon;
  published
    /// <summary>Name for design-time identification (optional). Does not affect rendering.</summary>
    property Name: string read FName write FName;
    /// <summary>d data of a single path (for monochrome and recoloring). Used when SvgText is empty.</summary>
    property PathData: string read FPathData write SetPathData;
    /// <summary>Full SVG XML (multicolor, rendered as original without recoloring). When set, takes precedence over PathData.</summary>
    property SvgText: string read FSvgText write SetSvgText;
    /// <summary>viewBox width in PathData mode (default 24).</summary>
    property ViewBoxW: Single read FViewBoxW write SetViewBoxW;
    /// <summary>viewBox height in PathData mode (default 24).</summary>
    property ViewBoxH: Single read FViewBoxH write SetViewBoxH;
    /// <summary>In PathData mode, renders with fill if 0, stroke (outline) if &gt;0.</summary>
    property StrokeWidth: Single read FStrokeWidth write SetStrokeWidth;
  end;

  /// <summary>TImageItem collection.</summary>
  TImageCollection = class(TControlOwnedCollection)
  private
    function  GetItem(AIndex: Integer): TImageItem;
    procedure SetItem(AIndex: Integer; const AValue: TImageItem);
  protected
    procedure Update(AItem: TCollectionItem); override;
  public
    constructor Create(AOwner: TPersistent);
    /// <summary>Adds a new item and returns it.</summary>
    function Add: TImageItem;
    /// <summary>Accesses an image by index.</summary>
    property Items[AIndex: Integer]: TImageItem read GetItem write SetItem; default;
  end;

  /// <summary>
  ///   Delphi <c>Vcl.ImgList.TChangeLink</c>: calls <c>OnChange</c> when the image list changes. Ported code uses
  ///   <c>Images.RegisterChanges(FLink)</c>. It unregisters itself when freed.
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
  ///   SVG icon image list component. Connect it to a control's Images property and draw an item by ImageIndex.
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
    /// <summary>Draws on a GDI canvas. False if there is no picture or it could not be drawn.</summary>
    function  Painted(ACanvas: Vcl.Graphics.TCanvas; AX, AY, AIndex: Integer; AEnabled: Boolean): Boolean;
  protected
    /// <summary>Calls OnChange and all registered listeners when Items change.</summary>
    procedure DoChange; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Registers a change notification listener (multiple subscribers). When several controls share one list, each registers.</summary>
    procedure RegisterChanges(AListener: TNotifyEvent); overload;
    /// <summary>Unregisters a change notification listener.</summary>
    procedure UnregisterChanges(AListener: TNotifyEvent); overload;
    /// <summary>Delphi form: the link's <c>OnChange</c> receives changes.</summary>
    procedure RegisterChanges(ALink: TChangeLink); overload;
    procedure UnregisterChanges(ALink: TChangeLink); overload;

    /// <summary>Number of items.</summary>
    function Count: Integer;
    /// <summary>Icon for rendering at the index. nil if out of range or the source is empty.</summary>
    function GetIcon(AIndex: Integer): TSvgIcon;
    /// <summary>Whether the index points to a valid item.</summary>
    function IsValidIndex(AIndex: Integer): Boolean;

    /// <summary>Draws at (AX,AY) with the default Size and Color.</summary>
    procedure Draw(AD2D: TD2DCanvas; AIndex, AX, AY: Integer); overload;
    /// <summary>Draws with the given size and color. The color applies only to PathData items (full SVG keeps original colors).</summary>
    procedure Draw(AD2D: TD2DCanvas; AIndex, AX, AY, ASize: Integer; AColor: TColor; AAlpha: Single = 1.0); overload;
    /// <summary>Draws according to enabled state: a disabled color icon (full SVG) is faded (<c>TSvgIcon.DrawState</c>).
    ///   AColor is the text color of that state as is.</summary>
    procedure DrawState(AD2D: TD2DCanvas; AIndex, AX, AY, ASize: Integer; AColor: TColor; AEnabled: Boolean;
      AAlpha: Single = 1.0);
    /// <summary>Delphi form: draws at (X, Y) of a GDI canvas with the default Size and Color.</summary>
    /// <remarks>
    ///   Composites keeping the icon's transparency (alpha blend). Drawn faded if <paramref name="Enabled"/> is False.
    ///   Draws nothing if the index is out of range.
    /// </remarks>
    procedure Draw(Canvas: Vcl.Graphics.TCanvas; X, Y, Index: Integer; Enabled: Boolean = True); overload;
    /// <summary>Delphi form: sizes the bitmap to the list's size and draws the picture. False and the bitmap unchanged if there is no picture.</summary>
    /// <remarks>Draws on top of what was in the bitmap (same as Delphi): transparent spots of the icon keep the original pixels.</remarks>
    function GetBitmap(Index: Integer; Image: Vcl.Graphics.TBitmap): Boolean;
    /// <summary>Delphi's Width: the same value as <see cref="Size"/> (icons are square).</summary>
    /// <remarks>Warning: Width and Height are one value, so changing one changes the other.</remarks>
    property Width: Integer read FSize write SetSquareSize;
    /// <summary>Delphi's Height: the same value as <see cref="Size"/> (icons are square).</summary>
    property Height: Integer read FSize write SetSquareSize;
  published
    /// <summary>List of image items.</summary>
    property Items: TImageCollection read FItems write SetItems stored IsItemsStored;
    /// <summary>Default render size (pixels). Used by the Draw overloads without a size. Default 16.</summary>
    property Size: Integer read FSize write FSize default 16;
    /// <summary>Default render color of PathData items. Default clWindowText.</summary>
    property Color: TColor read FColor write FColor default clWindowText;
    /// <summary>Fires when Items change (item added, removed, property changed). Connected controls subscribe to Invalidate.</summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

  /// <summary>
  ///   Encapsulates the connection boilerplate when a control references a TImageList (free notification + change
  ///   subscription + invalidation). The control owns this link (Create/Free), forwards its Notification to
  ///   HandleNotification, and delegates its Images property to the link.
  /// </summary>
  TImageListLink = class
  private
    FControl: TControl;
    FImages: TImageList;

    FOnChange: TNotifyEvent;
    procedure ImagesChanged(ASender: TObject);
    procedure SetImages(AValue: TImageList);
  public
    /// <summary>AControl = the control owning this link (target of invalidation and free notification).</summary>
    constructor Create(AControl: TControl);
    destructor Destroy; override;
    /// <summary>Call from the owning control's Notification: cleans up the reference when the image list is freed.</summary>
    procedure HandleNotification(AComponent: TComponent; AOperation: TOperation);
    /// <summary>The connected image list. Setting it unsubscribes the previous list and subscribes the new one.</summary>
    property Images: TImageList read FImages write SetImages;
    /// <summary>Called before invalidating when the connected list changes (including replacement and release) or its content changes.</summary>
    /// <remarks>The place to discard values computed from list content and cached, such as whether there is an icon.</remarks>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

/// <summary>
///   Resolves an item icon: AImages[AImageIndex] if valid, otherwise finds AIconName in the global registry
///   (SvgIcons). nil if neither exists. Shared by item controls for drawing icons.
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
