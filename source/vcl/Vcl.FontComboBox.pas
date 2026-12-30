unit Vcl.FontComboBox;

// Reusable font controls: a font name combo (preview per item) and a size combo (editable).

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinForms,
  Vcl.Graphics,
  Vcl.ListBox,
  Vcl.ComboBox,
  Vcl.FontTypes;
{$ENDREGION}

type
  TFontSizeComboBox = class;

  /// <summary>
  ///   Provides the list of installed fonts as an editable combo, and renders each drop-down item as a preview in its
  ///   own font.
  /// </summary>
  /// <remarks>
  ///   TComboBox raises DoChange on every keystroke (for auto filtering), and selecting from the drop-down list
  ///   assigns Text directly (SetText), bypassing DoChange. So three points are used to notify only "confirmed" value
  ///   changes through the typed event: (1) drop-down selection confirmed (DoConfirm override), (2) Enter key
  ///   (confirmed while keeping focus, KeyDown override), (3) focus loss (WMKillFocus) - when the user typed and then
  ///   moved elsewhere. This combo with AutoFilter=True reopens the popup with CloseDropdown+ShowDropdown in
  ///   DoEditChanged for every character while typing, and ShowDropdown to ShowAt forces focus into the popup content,
  ///   so WM_KILLFOCUS occurs for every character. That is not a confirmation, so it is suppressed by checking
  ///   IsDropdownOpen (is the drop-down open) at WMKillFocus time. It fires once only when the value actually changed
  ///   compared with the last notified value (prevents duplicate firing).
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TFontComboBox = class(TComboBox)
  private
    FLastNotifiedFont: string;
    FSizeComboBox: TFontSizeComboBox;

    FOnFontChange: TFontNameEvent;

    function  GetSelectedFont: string;
    procedure NotifyFontChanged;
    procedure SetSelectedFont(const AValue: string);
    procedure SetSizeComboBox(AValue: TFontSizeComboBox);
    procedure SyncSizeComboPreview;
    procedure WMKillFocus(var AMsg: TWMKillFocus); message WM_KILLFOCUS;
  protected
    procedure DoConfirm; override;
    procedure InitDropItem(AItem: TListItem; AIndex: Integer); override;
    /// <summary>Always False - the list is the fonts installed on this computer, so it is not a value to write to
/// <c>.dfm</c>.</summary>
    /// <returns>False.</returns>
    function  IsItemsStored: Boolean; override;
    /// <summary>Always False - the index differs per computer. The chosen font is saved as <c>Text</c> (font
/// name).</summary>
    /// <returns>False.</returns>
    function  IsItemIndexStored: Boolean; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    /// <summary>Refills the list with this computer's fonts.</summary>
    /// <remarks>
    ///   Warning: old <c>.dfm</c> files contain the font list (<c>Items.Strings</c>) of the computer that saved them -
    ///   left as is, that list covers this computer's fonts. The chosen font (<c>Text</c>) is kept.
    /// </remarks>
    procedure Loaded; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>
    ///   Applies the current font name (and the size too if a paired size combo exists) to AFont.
    /// </summary>
    /// <param name="AFont">Target font. Does nothing if nil.</param>
    procedure ApplyTo(AFont: TFont);

    /// <summary>
    ///   Reflects AFont's name (and the size too if a paired size combo exists) into the combo.
    ///   No event is raised - to distinguish values the program fills from values the user chose.
    /// </summary>
    procedure LoadFrom(AFont: TFont);

    /// <summary>Reads the installed font list again (reflects fonts installed or removed).</summary>
    procedure RefreshFonts;

    /// <summary>The currently selected or entered font name. Setting it raises no event.</summary>
    property SelectedFont: string read GetSelectedFont write SetSelectedFont;
  published
    /// <summary>
    ///   Size combo to pair with. When set, the size list is previewed in the font chosen now, and
    ///   <c>ApplyTo</c>/<c>LoadFrom</c> handle name and size together.
    ///   Warning: when the target is destroyed, <c>Notification</c> cuts the reference (prevents a dangling pointer).
    /// </summary>
    property SizeComboBox: TFontSizeComboBox read FSizeComboBox write SetSizeComboBox;
    /// <summary>
    ///   Whether to show the clear (X) button. A font combo must always have one valid font, so "clear" is not a
    ///   meaningful action - off by default.
    /// </summary>
    property ShowClearButton default False;
    /// <summary>Input mode. Default <c>cbsDropDownList</c> - choose among the fonts installed on this computer (typing a
    /// character jumps to fonts starting with it). Use <c>cbsDropDown</c> to also accept names of fonts that are not
    /// installed.</summary>
    /// <remarks>Warning: even when selection only, a name set by the program (<c>SelectedFont</c>, <c>LoadFrom</c>)
    /// is shown even if not in the list - the font of settings saved on another computer does not disappear.</remarks>
    property Style default cbsDropDownList;

    /// <summary>Raised when the user confirms a font (drop-down selection, or moving focus after typing).</summary>
    property OnFontChange: TFontNameEvent read FOnFontChange write FOnFontChange;
  end;

  /// <summary>
  ///   Provides the list of standard font sizes as an editable combo. Any decimal size can be typed.
  /// </summary>
  /// <remarks>
  ///   The confirmation notification path is the same as TFontComboBox (drop-down selection DoConfirm + Enter +
  ///   focus loss; WMKillFocus suppresses false firing on focus moving to the popup with IsDropdownOpen).
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TFontSizeComboBox = class(TComboBox)
  private
    FLastNotifiedSize: Double;
    FPreviewFontName: string;

    FOnSizeChange: TFontSizeEvent;

    function  GetSelectedSize: Double;
    procedure NotifySizeChanged;
    procedure SetPreviewFontName(const AValue: string);
    procedure SetSelectedSize(AValue: Double);
    procedure WMKillFocus(var AMsg: TWMKillFocus); message WM_KILLFOCUS;
  protected
    procedure DoConfirm; override;
    procedure InitDropItem(AItem: TListItem; AIndex: Integer); override;
    /// <summary>Written to <c>.dfm</c> only when the list differs from the default size list.</summary>
    /// <returns>True if it is to be written.</returns>
    function  IsItemsStored: Boolean; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>
    ///   Font name used to preview the size list. Usually filled automatically by the paired
    ///   <see cref="TFontComboBox"/>. If empty it draws with the control's default font.
    /// </summary>
    property PreviewFontName: string read FPreviewFontName write SetPreviewFontName;

    /// <summary>Current size (0 if parsing fails). Decimals allowed. Setting it raises no event.</summary>
    property SelectedSize: Double read GetSelectedSize write SetSelectedSize;
  published
    /// <summary>
    ///   Whether to show the clear (X) button. A size combo must always have one valid size, so "clear" is not a
    ///   meaningful action - off by default.
    /// </summary>
    property ShowClearButton default False;
    /// <summary>Input mode. Default <c>cbsDropDown</c> - sizes not in the list can be typed too.</summary>
    property Style default cbsDropDown;
    /// <summary>Whether to filter the list while typing. Default False - it is a short list of numbers, so there is
/// nothing to filter.</summary>
    property AutoFilter default False;

    /// <summary>Raised when the user confirms a size (drop-down selection, or moving focus after typing).</summary>
    property OnSizeChange: TFontSizeEvent read FOnSizeChange write FOnSizeChange;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math;
{$ENDREGION}

const
  CStdSizes: array[0..16] of string = (
    '8', '9', '10', '10.5', '11', '12', '14', '16', '18',
    '20', '22', '24', '26', '28', '36', '48', '72'
  );

{$REGION 'TFontComboBox'}
constructor TFontComboBox.Create(AOwner: TComponent);
begin
  inherited;

  AutoFilter := True;   // cbsDropDown 으로 바꿨을 때 타이핑 시 필터(화살표 오픈은 전체표시 — TComboBox.FFilterOnShow)
  { 글꼴 이름은 깔린 것 중에서 고른다: 콤보의 기본(고르기 전용) 그대로 }
  Style := cbsDropDownList;
  ShowClearButton := False;   // published default 와 일치
  RefreshFonts;
  FLastNotifiedFont := SelectedFont;
end;

procedure TFontComboBox.RefreshFonts;
begin
  Items.Assign(Screen.Fonts);
end;

function TFontComboBox.IsItemsStored: Boolean;
begin
  Result := False;
end;

function TFontComboBox.IsItemIndexStored: Boolean;
begin
  Result := False;
end;

procedure TFontComboBox.Loaded;
begin
  inherited;

  var LFont := Text;
  RefreshFonts;
  var LIndex := Items.IndexOf(LFont);
  if (LIndex >= 0) and (ItemIndex <> LIndex) then
  begin
    ItemIndex := LIndex;
  end;

  FLastNotifiedFont := SelectedFont;
end;

procedure TFontComboBox.InitDropItem(AItem: TListItem; AIndex: Integer);
begin
  // 항목 텍스트를 그 글꼴 이름으로 미리보기.
  AItem.FontName := AItem.Caption;
end;

procedure TFontComboBox.SetSizeComboBox(AValue: TFontSizeComboBox);
begin
  if FSizeComboBox = AValue then
  begin
    Exit;
  end;

  FSizeComboBox := AValue;

  { 주의: FreeNotification 을 걸어야 대상이 먼저 파괴될 때 Notification 이 온다. 이게 없으면
    폼을 닫는 순서에 따라 허상 포인터를 그리게 된다. }
  if Assigned(FSizeComboBox) then
  begin
    FSizeComboBox.FreeNotification(Self);
  end;

  SyncSizeComboPreview;
end;

procedure TFontComboBox.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and (AComponent = FSizeComboBox) then
  begin
    FSizeComboBox := nil;
  end;
end;

{ 고른 글꼴을 크기 콤보의 미리보기 글꼴로 넘긴다 — 크기 목록이 실제 글꼴 모양으로 보인다. }
procedure TFontComboBox.SyncSizeComboPreview;
begin
  if Assigned(FSizeComboBox) then
  begin
    FSizeComboBox.PreviewFontName := GetSelectedFont;
  end;
end;

procedure TFontComboBox.ApplyTo(AFont: TFont);
begin
  if not Assigned(AFont) then
  begin
    Exit;
  end;

  var LName := GetSelectedFont;
  if LName <> '' then
  begin
    AFont.Name := LName;
  end;

  if Assigned(FSizeComboBox) then
  begin
    var LSize := FSizeComboBox.SelectedSize;
    if LSize > 0 then
    begin
      AFont.Size := Round(LSize);
    end;
  end;
end;

procedure TFontComboBox.LoadFrom(AFont: TFont);
begin
  if not Assigned(AFont) then
  begin
    Exit;
  end;

  SetSelectedFont(AFont.Name);

  if Assigned(FSizeComboBox) then
  begin
    FSizeComboBox.SelectedSize := AFont.Size;
  end;
end;

function TFontComboBox.GetSelectedFont: string;
begin
  Result := Text;
end;

procedure TFontComboBox.SetSelectedFont(const AValue: string);
begin
  Text := AValue;
  FLastNotifiedFont := AValue;   // 프로그램적 설정은 이벤트 미발생 + 기준값 갱신
  { 이벤트는 없어도 짝지은 크기 목록은 따라간다(도구 막대가 커서 자리의 글꼴을 넣을 때) }
  SyncSizeComboPreview;
end;

procedure TFontSizeComboBox.SetPreviewFontName(const AValue: string);
begin
  if FPreviewFontName = AValue then
  begin
    Exit;
  end;

  FPreviewFontName := AValue;
  Invalidate;
end;

procedure TFontSizeComboBox.InitDropItem(AItem: TListItem; AIndex: Integer);
begin
  { 짝지어진 글꼴 콤보가 채워 준 이름으로 크기 목록을 미리보기한다.
    비어 있으면 FontName 을 건드리지 않아 컨트롤 기본 글꼴로 그려진다. }
  AItem.FontName := FPreviewFontName;
end;

procedure TFontComboBox.NotifyFontChanged;
begin
  if SelectedFont <> FLastNotifiedFont then
  begin
    FLastNotifiedFont := SelectedFont;

    { 크기 콤보 미리보기는 이벤트보다 <b>먼저</b> 맞춘다 — 핸들러가 크기 드롭다운을 여는
      경우에도 이미 새 글꼴로 그려진다. }
    SyncSizeComboPreview;

    if Assigned(FOnFontChange) then
    begin
      FOnFontChange(Self, SelectedFont);
    end;
  end;
end;

procedure TFontComboBox.DoConfirm;
begin
  inherited;

  NotifyFontChanged;
end;

procedure TFontComboBox.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited;

  { Enter 확정 — 포커스를 유지한 채(드롭다운 미오픈) 타이핑을 마친 경우도 확정 통지 }
  if Key = VK_RETURN then
  begin
    NotifyFontChanged;
  end;
end;

procedure TFontComboBox.WMKillFocus(var AMsg: TWMKillFocus);
begin
  inherited;

  { 드롭다운이 열려 포커스가 팝업(리스트박스)으로 강제 이전된 경우는 "확정"이 아니므로
    통지하지 않는다(AutoFilter 타이핑 중 매 글자 CloseDropdown+ShowDropdown 재오픈 →
    ShowAt 이 팝업 콘텐츠로 SetFocus 하여 매 글자 WM_KILLFOCUS 가 발생하는 것을 억제) }
  if IsDropdownOpen then
  begin
    Exit;
  end;

  NotifyFontChanged;
end;
{$ENDREGION}

{$REGION 'TFontSizeComboBox'}
function TFontSizeComboBox.IsItemsStored: Boolean;
begin
  if Items.Count <> Length(CStdSizes) then
  begin
    Exit(True);
  end;

  for var I := 0 to Items.Count - 1 do
  begin
    if Items[I] <> CStdSizes[I] then
    begin
      Exit(True);
    end;
  end;

  Result := csAncestor in ComponentState;
end;

constructor TFontSizeComboBox.Create(AOwner: TComponent);
begin
  inherited;

  AutoFilter := False;   // 짧은 숫자 목록 — 필터 불필요
  { 주의: 합쳐진 콤보의 기본은 <b>고르기 전용</b>이다 — 여기는 직접 입력을 받아야 하므로 명시한다. }
  Style := cbsDropDown;
  ShowClearButton := False;   // published default 와 일치
  for var I := Low(CStdSizes) to High(CStdSizes) do
  begin
    Items.Add(CStdSizes[I]);
  end;

  FLastNotifiedSize := SelectedSize;
end;

function TFontSizeComboBox.GetSelectedSize: Double;
begin
  // 로케일 무관 파싱(소수점 '.'), 실패 시 0.
  if not TryStrToFloat(Text, Result, TFormatSettings.Invariant) then
  begin
    Result := 0;
  end;
end;

procedure TFontSizeComboBox.SetSelectedSize(AValue: Double);
begin
  Text := Format('%g', [AValue], TFormatSettings.Invariant);
  FLastNotifiedSize := AValue;   // 프로그램적 설정은 이벤트 미발생 + 기준값 갱신
end;

procedure TFontSizeComboBox.NotifySizeChanged;
begin
  var LSize := SelectedSize;
  if (LSize > 0) and not SameValue(LSize, FLastNotifiedSize) then
  begin
    FLastNotifiedSize := LSize;
    if Assigned(FOnSizeChange) then
    begin
      FOnSizeChange(Self, LSize);
    end;
  end;
end;

procedure TFontSizeComboBox.DoConfirm;
begin
  inherited;

  NotifySizeChanged;
end;

procedure TFontSizeComboBox.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited;

  { Enter 확정 — 포커스를 유지한 채(드롭다운 미오픈) 타이핑을 마친 경우도 확정 통지 }
  if Key = VK_RETURN then
  begin
    NotifySizeChanged;
  end;
end;

procedure TFontSizeComboBox.WMKillFocus(var AMsg: TWMKillFocus);
begin
  inherited;

  { 드롭다운이 열려 포커스가 팝업(리스트박스)으로 강제 이전된 경우는 "확정"이 아니므로
    통지하지 않는다(화살표 클릭 등으로 타이핑 도중 드롭다운이 열린 경우 대비) }
  if IsDropdownOpen then
  begin
    Exit;
  end;

  NotifySizeChanged;
end;
{$ENDREGION}

end.
