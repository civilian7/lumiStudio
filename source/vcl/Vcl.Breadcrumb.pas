/// <summary>
///   Breadcrumb (path navigation) control. Shows items joined by a separator and handles clicks.
/// </summary>
unit Vcl.Breadcrumb;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.SysUtils,
  System.Classes,
  System.Types,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.ImgList,
  Vcl.Themes,
  Vcl.UIAProvider;
{$ENDREGION}

type
  TBreadcrumb = class;

  /// <summary>
  ///   Breadcrumb item
  /// </summary>
  TBreadcrumbItem = class(TCollectionItem)
  private
    FCaption: string;
    FIconName: string;
    FImageIndex: Integer;
    FKey: string;
    FTag: NativeInt;

    procedure SetCaption(const AValue: string);
    procedure SetIconName(const AValue: string);
    procedure SetImageIndex(AValue: Integer);
  protected
    function GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;
  published
    /// <summary>
    ///   Display text
    /// </summary>
    property Caption: string read FCaption write SetCaption;
    /// <summary>
    ///   Name of the SVG icon on the left. A valid ImageIndex takes priority.
    /// </summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>Icon index in TBreadcrumb.Images. When -1 (default), IconName is used.</summary>
    property ImageIndex: Integer read FImageIndex write SetImageIndex default -1;
    /// <summary>
    ///   The path segment (route segment) this item points to. It is set automatically when filled through
    ///   <see cref="TBreadcrumb.Path"/>.
    /// </summary>
    property Key: string read FKey write FKey;
    /// <summary>
    ///   User-defined tag
    /// </summary>
    property Tag: NativeInt read FTag write FTag default 0;
  end;

  /// <summary>
  ///   Collection of breadcrumb items
  /// </summary>
  TBreadcrumbItems = class(TControlOwnedCollection)
  private
    function GetItem(AIndex: Integer): TBreadcrumbItem;
  protected
    procedure Update(AItem: TCollectionItem); override;
  public
    /// <summary>
    ///   Adds an item.
    /// </summary>
    function Add(const ACaption: string; const AIconName: string = ''): TBreadcrumbItem;

    /// <summary>Accesses a path segment by index.</summary>
    property Items[AIndex: Integer]: TBreadcrumbItem read GetItem; default;
  end;

  /// <summary>
  ///   Item click event
  /// </summary>
  TBreadcrumbClickEvent = procedure(ASender: TObject; AIndex: Integer;
    AItem: TBreadcrumbItem) of object;

  /// <summary>
  ///   The host decides the display name of a path segment (route id → human-readable name).
  /// </summary>
  /// <param name="ASender">Breadcrumb.</param>
  /// <param name="AKey">Cumulative path up to this segment (for example <c>home/settings</c>).</param>
  /// <param name="ASegment">This segment itself (for example <c>settings</c>).</param>
  /// <param name="ACaption">Name to show. The default is the segment string.</param>
  TBreadcrumbResolveEvent = procedure(ASender: TObject; const AKey, ASegment: string;
    var ACaption: string) of object;

  /// <summary>
  ///   Occurs when an item is clicked to move to its path.
  /// </summary>
  /// <param name="ASender">Breadcrumb.</param>
  /// <param name="APath">Cumulative path (up to that item).</param>
  TBreadcrumbNavigateEvent = procedure(ASender: TObject; const APath: string) of object;

  /// <summary>One spot placed on screen: an item, or a "…" standing for folded items.</summary>
  TBreadcrumbPart = record
    /// <summary>Item index. -1 for a folded spot ("…").</summary>
    ItemIndex: Integer;
    /// <summary>First and last of the folded items (only for a folded spot).</summary>
    FoldedFrom, FoldedTo: Integer;
    /// <summary>Text to draw. When there is not enough room its middle is shortened to "…".</summary>
    Text: string;
    /// <summary>Whether the text was shortened.</summary>
    Shortened: Boolean;
    Bounds: TRect;
  end;

  /// <summary>
  ///   Themed breadcrumb. The last item is highlighted as the current location; clicking raises OnItemClick.
  /// </summary>
  /// <remarks>
  ///   When there is not enough room, the middles of the long items at the front are first shortened to "…" (the
  ///   beginning and the extension stay visible), and if still not enough, the items from the second on are folded
  ///   into a single "…". The last item is shortened only when there is still no room. When ShowHint is on, the hint
  ///   of a shortened spot shows the full name.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TBreadcrumb = class(TCustomControl, IAccessibleControl)
  public
    /// <summary>False: not a value entry field, so skipped when moving between fields with Enter.</summary>
    function TakesEntry: Boolean; override;
  private
    FFocusIndex: Integer;
    FHoverIndex: Integer;
    FImagesLink: TImageListLink;
    FItems: TBreadcrumbItems;
    FPath: string;
    FPathDelimiter: Char;

    FOnNavigate: TBreadcrumbNavigateEvent;
    FOnResolveCaption: TBreadcrumbResolveEvent;

    FOnItemClick: TBreadcrumbClickEvent;

    procedure CMHintShow(var AMsg: TCMHintShow); message CM_HINTSHOW;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    function  GetImages: TImageList;
    function  IndexAtX(AX: Integer): Integer;
    /// <summary>Width of an item without its text (icon and its spacing).</summary>
    function  IconRoom(AItem: TBreadcrumbItem): Integer;
    /// <summary>Text with the middle shortened to "…" to fit the width. Characters (Hangul jamo, combining characters,
/// emoji) are not split.</summary>
    function  ShortenMiddle(const AText: string; AMaxWidth: Integer): string;
    /// <summary>Spots to place on screen (from the left).</summary>
    /// <remarks>
    ///   Warning: the horizontal layout calculation is kept only here. <c>Paint</c> and <c>IndexAtX</c> each had
    ///   their own copy of the same running sum, and adding UIA elements would have made three. Fixing only one
    ///   side would make the drawn position and click detection disagree while the build still passes.
    ///   <para>It opens <c>BeginD2DPaint</c> because D2D text measurement is needed: main thread only.</para>
    /// </remarks>
    function  LayoutParts: TArray<TBreadcrumbPart>;
    /// <summary>Rectangle of each item in client coordinates. The indexes match <c>Items</c>. A folded item has an
/// empty rectangle.</summary>
    function  ItemRects: TArray<TRect>;
    procedure ItemsChanged;
    procedure SetImages(AValue: TImageList);
    procedure SetItems(AValue: TBreadcrumbItems);
    procedure SetPath(const AValue: string);
    procedure SetPathDelimiter(AValue: Char);
    /// <summary>Splits Path into segments and rebuilds Items.</summary>
    procedure RebuildFromPath;
    function  IsItemsStored: Boolean;
  protected
    /// <summary>Items are file and folder names, so '&' is drawn as a character.</summary>
    function  DrawsLiteralText: Boolean; override;
    /// <summary>The item at that point while designing.</summary>
    function  DesignItemAt(AX, AY: Integer): TPersistent; override;
    // IAccessibleControl: UIA exposure (breadcrumb: Invoke on path segments).
    function  UIARole: TUIARole;
    function  UIAName: string;
    function  UIAValue: string;
    function  UIAPatterns: TUIAPatterns;
    function  UIAEnabled: Boolean;
    procedure UIAInvoke;
    function  UIAToggleState: TUIAToggle;
    procedure UIAToggle;
    function  UIAReadOnly: Boolean;
    procedure UIASetValue(const AValue: string);
    function  UIAElements: TUIAElements;
    procedure UIAElementInvoke(const AId: Integer);
    procedure UIAElementSelect(const AId: Integer);
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean);
    function  UIASelected: Boolean;
    procedure UIASelectSelf;
    procedure UIAElementToggle(const AId: Integer);
    function  UIARange: TUIARange;
    procedure UIARangeSetValue(const AValue: Double);
    function  UIAExpanded: Boolean;
    procedure UIAExpandSelf(const AExpand: Boolean);

    /// <summary>Activates one segment (OnItemClick → OnNavigate).</summary>
    /// <param name="AIndex">Segment index. Nothing happens if it is out of range.</param>
    /// <remarks>Kept in this one place so that mouse click, keyboard Enter and UIA Invoke take the same path: if the
    /// paths split, only one side gets fixed later.</remarks>
    procedure DoItemActivate(AIndex: Integer); virtual;
    procedure DoEnter; override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    /// <summary>Receives arrow keys directly. Warning: DLGC_WANTALLKEYS is not used: it would swallow Tab too
    /// and block tab navigation.</summary>
    function  WantKeyDlgCode: Word; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    /// <summary>The text the item shows now. Shortened when there is not enough room; an empty string when
/// folded.</summary>
    function  ShownText(AIndex: Integer): string;
  published
    /// <summary>
    ///   List of path items
    /// </summary>
    /// <remarks>
    ///   A setter is required: a published property without a setter fails during DFM streaming with
    ///   EReadError (SReadOnlyProperty) (a TCollection is a TPersistent).
    /// </remarks>
    property Items: TBreadcrumbItems read FItems write SetItems stored IsItemsStored;
    /// <summary>
    ///   Path string. Setting it splits it by the separator and fills <see cref="Items"/> automatically.
    /// </summary>
    /// <remarks>
    ///   It is for screens using routing to pass "where we are now" in one line: assign once when switching screens,
    ///   such as <c>Path := 'home/settings/display'</c>, and the depth is shown automatically.
    ///   Each item's <c>Key</c> holds the cumulative path, so clicking one in the middle goes back up
    ///   (<see cref="OnNavigate"/>).
    ///
    ///   To give a display name different from the route id, use <see cref="OnResolveCaption"/>.
    ///   Editing <c>Items</c> directly can make it disagree with this value; using only one of the two is
    ///   recommended.
    /// </remarks>
    property Path: string read FPath write SetPath;
    /// <summary>Path separator. The default is <c>'/'</c>.</summary>
    property PathDelimiter: Char read FPathDelimiter write SetPathDelimiter default '/';
    /// <summary>SVG image list used to draw icons by item ImageIndex.</summary>
    property Images: TImageList read GetImages write SetImages;

    /// <summary>
    ///   Occurs when an item is clicked
    /// </summary>
    property OnItemClick: TBreadcrumbClickEvent read FOnItemClick write FOnItemClick;
    /// <summary>
    ///   Occurs when an item is clicked, with the cumulative path up to that item.
    /// </summary>
    property OnNavigate: TBreadcrumbNavigateEvent read FOnNavigate write FOnNavigate;
    /// <summary>
    ///   Decides the display name of a path segment (called only when filling through <see cref="Path"/>).
    /// </summary>
    property OnResolveCaption: TBreadcrumbResolveEvent read FOnResolveCaption write FOnResolveCaption;
  end;

implementation

{$REGION 'uses'}
uses
  System.Generics.Collections,
  System.Math,
  System.StrUtils,
  Winapi.Windows,
  Vcl.Color,
  Vcl.Style,
  Vcl.Svg;
{$ENDREGION}

const
  CPadH = 8;
  CIconSize = 14;
  CIconGap = 5;
  CSepSize = 12;
  CSepGap = 4;
  { 줄인 항목의 글자가 이보다 좁아지면 줄이지 않고 접는다 }
  CMinTextWidth = 56;
  CEllipsis = '…';

{$REGION 'TBreadcrumbItem'}

constructor TBreadcrumbItem.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);
  FImageIndex := -1;
end;

function TBreadcrumbItem.GetDisplayName: string;
begin
  if FCaption <> '' then
    Result := FCaption
  else
    Result := inherited GetDisplayName;
end;

procedure TBreadcrumbItem.SetCaption(const AValue: string);
begin
  if FCaption <> AValue then
  begin
    FCaption := AValue;
    Changed(False);
  end;
end;

procedure TBreadcrumbItem.SetIconName(const AValue: string);
begin
  if FIconName <> AValue then
  begin
    FIconName := AValue;
    Changed(False);
  end;
end;

procedure TBreadcrumbItem.SetImageIndex(AValue: Integer);
begin
  if FImageIndex <> AValue then
  begin
    FImageIndex := AValue;
    Changed(False);
  end;
end;

{$ENDREGION}

{$REGION 'TBreadcrumbItems'}

function TBreadcrumbItems.Add(const ACaption: string; const AIconName: string): TBreadcrumbItem;
begin
  Result := TBreadcrumbItem(inherited Add);
  Result.FCaption := ACaption;
  Result.FIconName := AIconName;
  Changed;
end;

function TBreadcrumbItems.GetItem(AIndex: Integer): TBreadcrumbItem;
begin
  Result := TBreadcrumbItem(inherited Items[AIndex]);
end;

procedure TBreadcrumbItems.Update(AItem: TCollectionItem);
begin
  inherited;

  if GetOwner is TBreadcrumb then
    TBreadcrumb(GetOwner).ItemsChanged;
end;

{$ENDREGION}

{$REGION 'TBreadcrumb'}

function TBreadcrumb.IsItemsStored: Boolean;
begin
  Result := Items.Count > 0;
end;

function TBreadcrumb.TakesEntry: Boolean;
begin
  Result := False;
end;

constructor TBreadcrumb.Create(AOwner: TComponent);
begin
  inherited;

  { 세그먼트가 오너드로우라 자식 컨트롤이 없다 — 켜지 않으면 키보드로 경로를 되짚을
    방법이 없다. }
  TabStop := True;

  FFocusIndex := -1;
  FHoverIndex := -1;
  FItems := TBreadcrumbItems.Create(Self, TBreadcrumbItem);
  FImagesLink := TImageListLink.Create(Self);
  FPathDelimiter := '/';
  Width := 320;
  Height := 26;
end;

destructor TBreadcrumb.Destroy;
begin
  FItems.Free;
  FreeAndNil(FImagesLink);

  inherited;
end;

function TBreadcrumb.GetImages: TImageList;
begin
  Result := FImagesLink.Images;
end;

procedure TBreadcrumb.SetImages(AValue: TImageList);
begin
  FImagesLink.Images := AValue;
end;

procedure TBreadcrumb.SetPath(const AValue: string);
begin
  if FPath = AValue then
  begin
    Exit;
  end;

  FPath := AValue;
  RebuildFromPath;
end;

procedure TBreadcrumb.SetPathDelimiter(AValue: Char);
begin
  if FPathDelimiter = AValue then
  begin
    Exit;
  end;

  FPathDelimiter := AValue;
  if FPath <> '' then
  begin
    RebuildFromPath;
  end;
end;

procedure TBreadcrumb.RebuildFromPath;
begin
  FItems.BeginUpdate;
  try
    FItems.Clear;

    var LAccum := '';
    for var LSegment in SplitString(FPath, FPathDelimiter) do
    begin
      { 앞뒤·중복 구분자로 생기는 빈 조각은 버린다('/a//b/' → a, b). }
      if LSegment = '' then
      begin
        Continue;
      end;

      if LAccum = '' then
      begin
        LAccum := LSegment;
      end
      else
      begin
        LAccum := LAccum + FPathDelimiter + LSegment;
      end;

      var LCaption := LSegment;
      if Assigned(FOnResolveCaption) then
      begin
        FOnResolveCaption(Self, LAccum, LSegment, LCaption);
      end;

      var LItem := FItems.Add(LCaption);
      LItem.Key := LAccum;
    end;
  finally
    FItems.EndUpdate;
  end;

  Invalidate;
end;

procedure TBreadcrumb.SetItems(AValue: TBreadcrumbItems);
begin
  FItems.Assign(AValue);
end;

procedure TBreadcrumb.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;
  if Assigned(FImagesLink) then
  begin
    FImagesLink.HandleNotification(AComponent, AOperation);
  end;
end;

procedure TBreadcrumb.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  if FHoverIndex >= 0 then
  begin
    FHoverIndex := -1;
    ChangeHotPart(NO_PART);
    Invalidate;
  end;
end;

function TBreadcrumb.IconRoom(AItem: TBreadcrumbItem): Integer;
begin
  Result := 0;
  { Paint 의 ItemIcon(Images, ImageIndex, IconName) 판정과 동일 기준 }
  if Assigned(ItemIcon(FImagesLink.Images, AItem.ImageIndex, AItem.IconName)) then
  begin
    Result := Sc(CIconSize) + Sc(CIconGap);
  end;
end;

function TBreadcrumb.ShortenMiddle(const AText: string; AMaxWidth: Integer): string;
begin
  if MeasureTextWidth(AText) <= AMaxWidth then
  begin
    Exit(AText);
  end;

  { 글자 경계: 여기서만 자른다 }
  var Stops: TArray<Integer> := [0];
  while Stops[High(Stops)] < Length(AText) do
  begin
    Stops := Stops + [NextTextPos(AText, Stops[High(Stops)])];
  end;

  var LetterCount := High(Stops);
  Result := CEllipsis;
  var Low := 1;
  var Most := LetterCount - 1;
  while Low <= Most do
  begin
    var Kept := (Low + Most) div 2;
    var TailStart := Stops[LetterCount - Kept div 2];
    var Candidate := Copy(AText, 1, Stops[Kept - Kept div 2]) + CEllipsis +
      Copy(AText, TailStart + 1, Length(AText) - TailStart);
    if MeasureTextWidth(Candidate) <= AMaxWidth then
    begin
      Result := Candidate;
      Low := Kept + 1;
    end
    else
    begin
      Most := Kept - 1;
    end;
  end;
end;

function TBreadcrumb.LayoutParts: TArray<TBreadcrumbPart>;
begin
  Result := nil;
  var LastItem := FItems.Count - 1;
  if LastItem < 0 then
  begin
    Exit;
  end;

  { 주의: 누름·호버·자동화는 그리는 중이 아닐 때 묻는다 — <c>BeginD2DPaint</c> 는 폼이 그리는 동안에만 열리므로
    그것으로 재면 늘 빈 답이 된다. <c>MeasureTextWidth</c> 는 언제나 재고, 그리기와 같은 글꼴·배율을 쓴다. }
  var TextWidths: TArray<Integer> := nil;
  var IconRooms: TArray<Integer> := nil;
  SetLength(TextWidths, FItems.Count);
  SetLength(IconRooms, FItems.Count);
  for var I := 0 to LastItem do
  begin
    TextWidths[I] := MeasureTextWidth(FItems[I].Caption);
    IconRooms[I] := IconRoom(FItems[I]);
  end;

  var Separator := Sc(CSepGap) + Sc(CSepSize) + Sc(CSepGap);
  { 오른쪽에는 포커스 테두리 자리만 남긴다 }
  var Room := Width - Sc(CPadH) - Sc(2);
  var FoldedFrom := 0;
  var FoldedTo := -1;
  var Limit := MaxInt;

  { 마지막을 뺀 항목의 글자를 ALimit 로 줄였을 때의 전체 폭 }
  var WidthWith: TFunc<Integer, Integer, Integer, Integer> :=
    function(AFrom, ATo, ALimit: Integer): Integer
    begin
      Result := IconRooms[LastItem] + TextWidths[LastItem];
      for var I := 0 to LastItem - 1 do
        if (I < AFrom) or (I > ATo) then
          Inc(Result, IconRooms[I] + Min(TextWidths[I], ALimit) + Separator);
      if ATo >= AFrom then
        Inc(Result, MeasureTextWidth(CEllipsis) + Separator);
    end;

  if WidthWith(0, -1, MaxInt) > Room then
  begin
    var Least := Sc(CMinTextWidth);
    { 둘째부터 하나씩 접고, 그래도 모자라면 첫 항목까지 접는다 }
    if WidthWith(0, -1, Least) > Room then
    begin
      FoldedFrom := 1;
      FoldedTo := 1;
      while (FoldedTo < LastItem - 1) and (WidthWith(FoldedFrom, FoldedTo, Least) > Room) do
      begin
        Inc(FoldedTo);
      end;

      if (LastItem < 2) or (WidthWith(FoldedFrom, FoldedTo, Least) > Room) then
      begin
        FoldedFrom := 0;
        FoldedTo := LastItem - 1;
      end;
    end;

    { 들어가는 가장 넓은 한도: 긴 항목만 줄고 짧은 항목은 그대로다 }
    Limit := Least;
    var Widest := Max(Least, Room);
    while Limit < Widest do
    begin
      var Middle := Limit + (Widest - Limit + 1) div 2;
      if WidthWith(FoldedFrom, FoldedTo, Middle) <= Room then
        Limit := Middle
      else
        Widest := Middle - 1;
    end;
  end;

  var Left := Sc(CPadH);
  for var I := 0 to LastItem do
  begin
    if (I > FoldedFrom) and (I <= FoldedTo) then
    begin
      Continue;
    end;

    var Part := Default(TBreadcrumbPart);
    var PartWidth: Integer;
    if (I = FoldedFrom) and (FoldedTo >= FoldedFrom) then
    begin
      Part.ItemIndex := -1;
      Part.FoldedFrom := FoldedFrom;
      Part.FoldedTo := FoldedTo;
      Part.Text := CEllipsis;
      PartWidth := MeasureTextWidth(CEllipsis);
    end
    else
    begin
      Part.ItemIndex := I;
      Part.Text := FItems[I].Caption;
      var TextRoom := Limit;
      if I = LastItem then
      begin
        TextRoom := Sc(CPadH) + Room - Left - IconRooms[I];
      end;

      if (Limit < MaxInt) and (TextWidths[I] > TextRoom) then
      begin
        Part.Text := ShortenMiddle(Part.Text, TextRoom);
        Part.Shortened := True;
      end;
      PartWidth := IconRooms[I] + MeasureTextWidth(Part.Text);
    end;

    Part.Bounds := Rect(Left, 0, Left + PartWidth, Height);
    Inc(Left, PartWidth + Separator);
    Result := Result + [Part];
  end;
end;

function TBreadcrumb.ItemRects: TArray<TRect>;
begin
  Result := nil;
  SetLength(Result, FItems.Count);
  for var I := 0 to High(Result) do
  begin
    Result[I] := Rect(0, 0, 0, 0);
  end;

  for var Part in LayoutParts do
  begin
    if Part.ItemIndex >= 0 then
    begin
      Result[Part.ItemIndex] := Part.Bounds;
    end;
  end;
end;

function TBreadcrumb.ShownText(AIndex: Integer): string;
begin
  Result := '';
  for var Part in LayoutParts do
  begin
    if (Part.ItemIndex = AIndex) and (AIndex >= 0) then
    begin
      Exit(Part.Text);
    end;
  end;
end;

procedure TBreadcrumb.CMHintShow(var AMsg: TCMHintShow);
begin
  for var Part in LayoutParts do
  begin
    if (AMsg.HintInfo.CursorPos.X < Part.Bounds.Left) or (AMsg.HintInfo.CursorPos.X >= Part.Bounds.Right) then
    begin
      Continue;
    end;

    var FullText := '';
    if Part.Shortened then
    begin
      FullText := FItems[Part.ItemIndex].Caption;
    end
    else
    if Part.ItemIndex < 0 then
    begin
      for var I := Part.FoldedFrom to Part.FoldedTo do
      begin
        if I > Part.FoldedFrom then
          FullText := FullText + sLineBreak;
        FullText := FullText + FItems[I].Caption;
      end;
    end;

    if FullText <> '' then
    begin
      AMsg.HintInfo.HintStr := FullText;
      { 자리마다 다시 묻게 한다(TCustomTreeView.CMHintShow 와 같다) }
      AMsg.HintInfo.CursorRect := Part.Bounds;
      AMsg.HintInfo.ReshowTimeout := 0;
      AMsg.Result := 0;
      Exit;
    end;
  end;

  inherited;
end;

function TBreadcrumb.DrawsLiteralText: Boolean;
begin
  Result := True;
end;

function TBreadcrumb.DesignItemAt(AX, AY: Integer): TPersistent;
begin
  Result := nil;

  var LIdx := IndexAtX(AX);
  if (LIdx >= 0) and (LIdx < FItems.Count) then
  begin
    Result := FItems[LIdx];
  end;
end;

function TBreadcrumb.IndexAtX(AX: Integer): Integer;
begin
  Result := -1;

  { 배치 계산은 ItemRects 한 곳 — 그려진 자리와 클릭 판정이 갈리지 않는다. }
  var LRects := ItemRects;
  for var I := 0 to High(LRects) do
  begin
    if (AX >= LRects[I].Left) and (AX < LRects[I].Right) then
    begin
      Exit(I);
    end;
  end;
end;

procedure TBreadcrumb.ItemsChanged;
begin
  FFocusIndex := -1;
  FHoverIndex := -1;
  Invalidate;
end;

procedure TBreadcrumb.DoItemActivate(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex >= FItems.Count) then
  begin
    Exit;
  end;

  if Assigned(FOnItemClick) then
  begin
    FOnItemClick(Self, AIndex, FItems[AIndex]);
  end;

  { 경로 이동 — Key 가 비어 있으면(Items 를 직접 채운 경우) 발생시키지 않는다. }
  if Assigned(FOnNavigate) and (FItems[AIndex].Key <> '') then
  begin
    FOnNavigate(Self, FItems[AIndex].Key);
  end;
end;

procedure TBreadcrumb.DoEnter;
begin
  inherited;

  { 포커스를 받은 순간 커서가 보여야 한다 — 화살표를 눌러야 나타나면 Enter 가 어디로
    가는지 알 수 없다. }
  if (FFocusIndex < 0) and (FItems.Count > 0) then
  begin
    FFocusIndex := 0;
  end;
end;

function TBreadcrumb.WantKeyDlgCode: Word;
begin
  Result := inherited WantKeyDlgCode or DLGC_WANTARROWS;
end;

procedure TBreadcrumb.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  inherited;

  if not Enabled or (FItems.Count = 0) then
  begin
    Exit;
  end;

  if (AKey = VK_RETURN) or (AKey = VK_SPACE) then
  begin
    DoItemActivate(FFocusIndex);
    AKey := 0;

    Exit;
  end;

  if AKey = VK_HOME then
  begin
    FFocusIndex := 0;
    Invalidate;
    AKey := 0;

    Exit;
  end;

  if AKey = VK_END then
  begin
    FFocusIndex := FItems.Count - 1;
    Invalidate;
    AKey := 0;

    Exit;
  end;

  var LDelta: Integer;
  if AKey = VK_LEFT then
  begin
    LDelta := -1;
  end
  else
  if AKey = VK_RIGHT then
  begin
    LDelta := 1;
  end
  else
  begin
    Exit;
  end;

  { 커서가 아직 없으면 진행 방향의 첫 자리에서 출발한다. }
  var LNext := FFocusIndex;
  if LNext < 0 then
  begin
    LNext := -LDelta;
  end;

  { 접은 항목은 건너뛴다: 보이지 않는 곳에 커서가 서지 않는다 }
  var FoldedFrom := 0;
  var FoldedTo := -1;
  for var Part in LayoutParts do
  begin
    if Part.ItemIndex < 0 then
    begin
      FoldedFrom := Part.FoldedFrom;
      FoldedTo := Part.FoldedTo;
    end;
  end;

  repeat
    LNext := (LNext + LDelta + FItems.Count) mod FItems.Count;
  until (LNext < FoldedFrom) or (LNext > FoldedTo);
  FFocusIndex := LNext;
  Invalidate;
  AKey := 0;
end;

procedure TBreadcrumb.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if AButton = mbLeft then
  begin
    var LIdx := IndexAtX(AX);
    if LIdx >= 0 then
    begin
      { 마우스로 만진 항목이 곧 키보드 커서 — 이어서 화살표를 눌렀을 때 엉뚱한 자리에서
        출발하지 않는다. }
      FFocusIndex := LIdx;
      DoItemActivate(LIdx);
    end;
  end;

  inherited;
end;

procedure TBreadcrumb.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  var LIdx := IndexAtX(AX);

  { 마지막(현재) 항목은 호버 강조하지 않는다. }
  if LIdx = FItems.Count - 1 then
    LIdx := -1;

  if LIdx <> FHoverIndex then
  begin
    FHoverIndex := LIdx;
    ChangeHotPart(LIdx);   { 항목 인덱스가 곧 부분 ID — "없음"인 -1 이 NO_PART 와 맞는다 }
    Invalidate;
  end;

  inherited;
end;

procedure TBreadcrumb.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 핫패스 — 활성(마지막 항목)/비활성 스타일은 루프 밖에서 각 1회만 해석. }
  var LStyleNormal := ResolvedStyle(ssNormal);
  var LStyleSelected := ResolvedStyle(ssSelected);

  { 배경 box — 미지정 시 기존 Theme('bg') 폴백 = 회귀 0 }
  var LBgCol: TColor;
  if ResolveStyleColor(LStyleNormal.Bg, Theme('bg'), LBgCol) then
  begin
    D2D.Clear(LBgCol);
  end;

  { 자리는 LayoutParts 한 곳에서 온다: 그린 자리가 곧 누르는 자리다 }
  var LParts := LayoutParts;
  D2D.SetFont(Font.Name, Font.Size);

  for var J := 0 to High(LParts) do
  begin
    var LPart := LParts[J];
    var I := LPart.ItemIndex;
    var LIsLast := J = High(LParts);

    var LFg := Theme('text.secondary');
    if LIsLast then
      LFg := Theme('text')
    else
    if I >= 0 then
    begin
      { 글자색이 진행률만큼 강조색으로 물든다. }
      LFg := BlendPartColor(LFg, Theme('accent'), PartHoverAlpha(I));
    end;

    { 활성(마지막) 항목은 ssSelected, 그 외는 ssNormal 텍스트색 적용(미지정 시 위 폴백 = 회귀 0) }
    if LIsLast then
    begin
      var LSelFg: TColor;
      if ResolveStyleColor(LStyleSelected.Fg, LFg, LSelFg) then
      begin
        LFg := LSelFg;
      end;
    end
    else
    begin
      var LNormFg: TColor;
      if ResolveStyleColor(LStyleNormal.Fg, LFg, LNormFg) then
      begin
        LFg := LNormFg;
      end;
    end;

    var LX: Integer := LPart.Bounds.Right;
    var LTextX: Integer := LPart.Bounds.Left;

    { 아이콘 — Images/ImageIndex 우선, 미지정 시 IconName(레지스트리) }
    if I >= 0 then
    begin
      var LIcon := ItemIcon(FImagesLink.Images, FItems[I].ImageIndex, FItems[I].IconName);
      if LIcon <> nil then
      begin
        LIcon.Draw(D2D, LTextX, (Height - Sc(CIconSize)) div 2, Sc(CIconSize), LFg);
        Inc(LTextX, Sc(CIconSize) + Sc(CIconGap));
      end;
    end;

    D2D.DrawTextRect(Rect(LTextX, 0, LX, Height), LPart.Text, taLeftJustify, LFg, 1.0, 0);

    { 키보드 커서 — 마우스 호버("가리키는 중")와 뜻이 다르다. 여기는 "Enter 를 누르면
      이 경로로 이동한다" 이므로 Focused 일 때만 그린다. }
    var LHasCursor := I = FFocusIndex;
    if I < 0 then
      LHasCursor := (FFocusIndex >= LPart.FoldedFrom) and (FFocusIndex <= LPart.FoldedTo);
    if Focused and Enabled and LHasCursor then
    begin
      D2D.DrawFocusRect(Rect(LPart.Bounds.Left - Sc(2), Sc(2), LX + Sc(2), Height - Sc(2)), LFg, 0.55);
    end;

    { 구분자(chevron) — 마지막 제외 }
    if not LIsLast then
    begin
      var LSep := SvgIcons.Get('chevron-right');
      if LSep <> nil then
        LSep.Draw(D2D, LX + Sc(CSepGap), (Height - Sc(CSepSize)) div 2, Sc(CSepSize),
          Theme('text.disabled'));
    end;
  end;
end;

{$ENDREGION}

{$REGION 'TBreadcrumb UIA'}

function TBreadcrumb.UIARole: TUIARole;
begin
  // 브레드크럼은 표준 UIA ControlType 이 없어 Custom 으로 노출한다.
  Result := urCustom;
end;

function TBreadcrumb.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TBreadcrumb.UIAValue: string;
begin
  // 브레드크럼 루트는 단일 Value 를 갖지 않는다.
  Result := '';
end;

function TBreadcrumb.UIAPatterns: TUIAPatterns;
begin
  // 루트 자체는 패턴 없음(세그먼트 항목이 Invoke 를 노출).
  Result := [];
end;

function TBreadcrumb.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TBreadcrumb.UIAInvoke;
begin
  // 루트는 Invoke 대상 아님(no-op).
end;

function TBreadcrumb.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TBreadcrumb.UIAToggle;
begin
  // no-op.
end;

function TBreadcrumb.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TBreadcrumb.UIASetValue(const AValue: string);
begin
  // no-op.
end;

function TBreadcrumb.UIAElements: TUIAElements;
var
  LList: TList<TUIAElement>;
begin
  // 프로바이더가 메인 스레드에서 호출한다(VCL 접근 안전). 값복사 스냅샷을 반환한다.
  Result := nil;
  if FItems.Count = 0 then
  begin
    Exit;
  end;

  var LRects := ItemRects;

  LList := TList<TUIAElement>.Create;
  try
    for var I := 0 to FItems.Count - 1 do
    begin
      var LElement := Default(TUIAElement);
      LElement.Id := I;
      LElement.Role := urButton;
      LElement.Name := FItems[I].Caption;
      LElement.Value := '';

      { 세그먼트 사각형 — ItemRects(그리기·클릭과 같은 계산)에서 온다.
        주의: 빈 사각형을 내면 자동화가 요소를 찾아도 <b>가리킬 자리가 없다</b>.
        측정 비용은 클릭 때마다 어차피 치르는 것이라 아끼지 않는다. }
      if I <= High(LRects) then
      begin
        var LTopLeft := ClientToScreen(LRects[I].TopLeft);
        var LBotRight := ClientToScreen(LRects[I].BottomRight);
        LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
      end;

      LElement.Patterns := [upInvoke];
      LElement.Row := -1;
      LElement.Col := -1;
      LElement.Selected := False;
      LElement.Enabled := Enabled;
      LElement.Level := -1;
      LElement.ParentId := -1;

      LList.Add(LElement);
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TBreadcrumb.UIAElementInvoke(const AId: Integer);
begin
  // 세그먼트 활성화 = 해당 경로로 이동. 마우스·키보드와 같은 경로(DoItemActivate).
  DoItemActivate(AId);
end;

procedure TBreadcrumb.UIAElementSelect(const AId: Integer);
begin
  // 세그먼트는 선택 개념 없음(no-op).
end;

procedure TBreadcrumb.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 세그먼트는 확장/축소 개념 없음(no-op).
end;

function TBreadcrumb.UIASelected: Boolean;
begin
  // 루트는 선택 항목형 컨트롤 아님.
  Result := False;
end;

procedure TBreadcrumb.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TBreadcrumb.UIAElementToggle(const AId: Integer);
begin
  // 세그먼트는 체크 토글 개념 없음(no-op).
end;

function TBreadcrumb.UIARange: TUIARange;
begin
  // RangeValue 패턴 미지원 — 기본값 반환.
  Result := Default(TUIARange);
end;

procedure TBreadcrumb.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TBreadcrumb.UIAExpanded: Boolean;
begin
  // ExpandCollapse 패턴 미지원.
  Result := False;
end;

procedure TBreadcrumb.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

end.
