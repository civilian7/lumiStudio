/// <summary>
///   Key-Value list editor. The key column is read-only and only the value column is edited inline.
///   Used for parameter input, settings tables and the like.
///   <see cref="TValueListEditor.ShowRowNumbers"/> turns on a sequence number (#) column, and
///   <see cref="TValueListEditor.ShowClearButton"/> a button that clears the value
///   (both off by default).
/// </summary>
unit Vcl.ValEdit;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.Generics.Collections,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.StdCtrls,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.Controls,
  Vcl.ComboBox,   { in-place combo }
  Vcl.Edit,
  Vcl.Samples.Spin,    { in-place spin }
  Vcl.Direct2D,
  Vcl.ScrollBarRenderer,
  Vcl.Themes,
  Vcl.UIAProvider,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>Kind of in-place editor used in the value column.</summary>
  TValueEditorKind = (
    /// Free text (default).
    vekText,
    /// Drop-down + free input.
    vekCombo,
    /// Selection from the drop-down list only.
    vekDropDown,
    /// Numeric spin (Min/Max).
    vekSpin,
    /// On/off toggle. Switches at once on click without an editor.
    vekCheck
  );

/// <summary>If the value is a true/false word, returns the opposite in the same vocabulary.</summary>
/// <param name="AValue">Value to check. Case and leading and trailing spaces are ignored.</param>
/// <param name="APartner">The opposite word (follows the casing shape of the original value).</param>
/// <returns>True if it is a true/false word.</returns>
/// <remarks>
///   Known pairs: true/false · yes/no · y/n · on/off · '예/아니오'.
///   Warning: <c>1</c>/<c>0</c> are left out on purpose — there is no way to tell them from integers, so a numeric
///   setting whose value is 1 would turn into a toggle.
/// </remarks>
function BooleanPartner(const AValue: string; out APartner: string): Boolean;

type
  TValueItems = class;

  /// <summary>
  ///   One row of the value list. Can be created and edited in the collection editor of the form designer.
  /// </summary>
  /// <remarks>
  ///   Warning: do not change it to a <c>record</c> — value types are not stored in a <c>.dfm</c>, so there would be
  ///   no way to make rows at design time. It is streamed because it is a <c>TCollectionItem</c>.
  /// </remarks>
  TValueItem = class(TCollectionItem)
  private
    FEditorKind: TValueEditorKind;
    FKey: string;
    FMaxValue: Integer;
    FMinValue: Integer;
    FPickList: string;
    FValue: string;
    procedure SetEditorKind(AValue: TValueEditorKind);
    procedure SetKey(const AValue: string);
    procedure SetPickList(const AValue: string);
    procedure SetValue(const AValue: string);
  protected
    function  GetDisplayName: string; override;
  published
    /// <summary>Editor kind of this row. Default <c>vekText</c>.</summary>
    property EditorKind: TValueEditorKind read FEditorKind write SetEditorKind default vekText;
    /// <summary>Row name (left cell).</summary>
    property Key: string read FKey write SetKey;
    /// <summary>Spin upper limit (<c>vekSpin</c>). If equal to <c>MinValue</c> there is no limit.</summary>
    property MaxValue: Integer read FMaxValue write FMaxValue default 0;
    /// <summary>Spin lower limit (<c>vekSpin</c>).</summary>
    property MinValue: Integer read FMinValue write FMinValue default 0;
    /// <summary>Drop-down candidate list. Separated by <c>;</c> (<c>vekCombo</c>/<c>vekDropDown</c>).</summary>
    property PickList: string read FPickList write SetPickList;
    /// <summary>Row value (right cell).</summary>
    property Value: string read FValue write SetValue;
  end;

  /// <summary>Row collection of the value list.</summary>
  TValueItems = class(TControlOwnedCollection)
  private
    function  GetItem(AIndex: Integer): TValueItem;
    procedure SetItem(AIndex: Integer; AValue: TValueItem);
  protected
    { Warning: connects the <c>Changed</c> that items call to an actual repaint.
      Without this override, changing an item value in code left the screen as it was, because the default
      implementation of <c>TCollection.Update</c> is empty. }
    procedure Update(AItem: TCollectionItem); override;
  public
    constructor Create(AOwner: TPersistent);
    /// <summary>Adds an empty row.</summary>
    function  Add: TValueItem; overload;
    /// <summary>Adds a row with the given name and value.</summary>
    function  Add(const AKey, AValue: string): TValueItem; overload;
    /// <summary>Accesses a row by index.</summary>
    property Items[AIndex: Integer]: TValueItem read GetItem write SetItem; default;
  end;

  TValueListEditChangeEvent = procedure(ASender: TObject; AIndex: Integer;
    const AKey, AValue: string) of object;

  /// <summary>
  ///   Table of two cells, name and value. Used where key and value are placed side by side, such as a settings
  ///   screen or parameter editor.
  /// </summary>
  /// <remarks>
  ///   An editor kind (<see cref="TValueEditorKind"/>) can be given per row, and if not given,
  ///   <c>AutoDetectEditor</c> picks by looking at the shape of the value.
  /// </remarks>
  /// <example>
  ///   <code>
  ///   vle.Items.Add('포트', '8080').EditorKind := vekSpin;
  ///   vle.Items.Add('프로토콜', 'https').PickList := 'http;https';
  ///   </code>
  /// </example>
  [ComponentPlatforms(pfidWindows)]
  TValueListEditor = class(TCustomControl, IAccessibleControl, IAccessibleEditable)
  private
    FAutoSelect: Boolean;
    FAutoDetectEditor: Boolean;
    FCheckedText: string;
    FComboControl: TComboBox;
    FDefaultEditorKind: TValueEditorKind;
    FEditControl: TEdit;
    FSpinControl: TSpinEdit;
    FEditCol: Integer;
    FEditRow: Integer;
    FHoverRow: Integer;
    FItems: TValueItems;
    FKeyWidth: Integer;
    FOnValueChanged: TValueListEditChangeEvent;
    FReadOnly: Boolean;
    FRowHeight: Integer;
    FScrollHover: Boolean;   // Hover over the scrollbar strip — condition for the common-spec expansion (step 2)
    FScrollPos: Integer;
    { Delta not yet making one notch on high-resolution wheels. Used by <c>WheelNotches</c>. }
    FWheelRem: Integer;
    FSelectedRow: Integer;
    FOnSelectionChanged: TNotifyEvent;
    FShowClearButton: Boolean;
    FShowRowNumbers: Boolean;
    procedure SetSelectedRow(AValue: Integer);
    procedure DoSelectionChanged; virtual;
    procedure SetKeyWidth(AValue: Integer);
    procedure SetRowHeight(AValue: Integer);
    procedure SetCheckedText(const AValue: string);
    function  IsCheckedTextStored: Boolean;

    procedure CMWantSpecialKey(var AMsg: TWMKey); message CM_WANTSPECIALKEY;
    procedure DoEditExit(Sender: TObject);
    procedure DoEditKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    { Moves rows with the up and down arrows. The editor opens only for rows where text is typed }
    procedure GoToRow(ARow: Integer);
    { Commits the value and moves to the row. For a check, opening is itself flipping, so it is only selected }
    procedure OpenRow(ARow: Integer);
    { Closes the editor and the table takes focus back }
    procedure LeaveEditor;
    function  GetVisibleRowCount: Integer;
    /// <summary>Width of the sequence number column scaled to the current DPI. 0 if <see cref="ShowRowNumbers"/> is
/// False.</summary>
    function  NumWidth: Integer;
    function  RowAtY(AY: Integer): Integer;
    procedure SetAutoSelect(AValue: Boolean);
    procedure SetShowClearButton(AValue: Boolean);
    procedure SetShowRowNumbers(AValue: Boolean);
    procedure ShowEditor(ARow, ACol: Integer);
    procedure HideEditor;
    /// <summary>Commits the value of the given row (repaints if changed).</summary>
    /// <param name="ARow">Target row. Does nothing if out of range.</param>
    /// <param name="AText">New value.</param>
    /// <param name="AFireEvent">If True, raises <c>OnValueChanged</c> when the value changed.</param>
    /// <returns>True if the value actually changed.</returns>
    /// <remarks>
    ///   Extracted so that the inline editor commit (<see cref="HideEditor"/>) and UIA value writing use the same
    ///   path. <c>HideEditor</c> must keep the existing order of raising the event after hiding the editor, so it
    ///   passes <paramref name="AFireEvent"/> as False and raises it itself in its own place.
    /// </remarks>
    function  CommitValue(ARow: Integer; const AText: string; AFireEvent: Boolean): Boolean;

    { IAccessibleEditable — writing the value cell (col 1). }
    procedure UIAElementSetValue(const AId: Integer; const AValue: string);
    /// <summary>The editor visible now. nil if none.</summary>
    function  ActiveEditor: TWinControl;
    /// <summary>Text of the current editor.</summary>
    function  ActiveEditorText: string;
    /// <summary>Editor kind of a row (the default if out of range).</summary>
    function  EditorKindOf(ARow: Integer): TValueEditorKind;
    /// <summary>Picks an editor from the shape of the value. vekText if it cannot be picked.</summary>
    function  DetectEditorKind(const AValue: string): TValueEditorKind;
    procedure SetAutoDetectEditor(AValue: Boolean);
    /// <summary>Creates the needed editor and connects the common events (lazy creation).</summary>
    procedure EnsureEditors;
    procedure SetDefaultEditorKind(AValue: TValueEditorKind);
    procedure SetItems(AValue: TValueItems);
    procedure UpdateScrollRange;
    function  IsKeyWidthStored: Boolean;
    function  IsRowHeightStored: Boolean;
    function  IsItemsStored: Boolean;
  protected
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    procedure CreateWnd; override;
    function  DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure Resize; override;

    // IAccessibleControl — exposes a UIA key-value data grid (Grid FragmentRoot + cell fragments).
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
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    /// <summary>Puts in the value being typed and leaves the editor open (before a command runs). See
/// <see cref="Vcl.Base.Controls.TControl.FinishEdit"/>.</summary>
    function  FinishEdit: Boolean; override;

    /// <summary>Adds one row.</summary>
    /// <param name="AKey">Left cell (name).</param>
    /// <param name="AValue">Right cell (value).</param>
    procedure AddItem(const AKey, AValue: string);
    /// <summary>
    ///   Sets the editor kind and additional information of a row.
    /// </summary>
    /// <param name="AIndex">Row index. Does nothing if out of range.</param>
    /// <param name="AKind">Editor kind.</param>
    /// <param name="APickList">Drop-down candidates separated by <c>;</c> (combo family only).</param>
    /// <param name="AMin">Spin lower limit.</param>
    /// <param name="AMax">Spin upper limit. No limit if equal to <c>AMin</c>.</param>
    procedure SetItemEditor(AIndex: Integer; AKind: TValueEditorKind;
      const APickList: string = ''; AMin: Integer = 0; AMax: Integer = 0);
    /// <summary>Removes all rows and resets selection and scrolling.</summary>
    procedure Clear;

    /// <summary>Rectangle one row takes (client coordinates). An empty rectangle if out of range.</summary>
    /// <remarks>Warning: used when placing a popup or editor over the selected row. It uses the same arithmetic as
    ///   <c>RowAtY</c>, so it does not diverge from the "clicked row".</remarks>
    function  RowRect(ARow: Integer): TRect;

    /// <summary>Rectangle of the value (right) cell. An empty rectangle if out of range.</summary>
    function  ValueRect(ARow: Integer): TRect;

    /// <summary>Reads the value of a row.</summary>
    /// <param name="AIndex">Row index (from 0).</param>
    /// <returns>Value. An empty string if out of range.</returns>
    function  GetValue(AIndex: Integer): string;
    /// <summary>Changes the value of a row. Does nothing if out of range.</summary>
    /// <param name="AIndex">Row index (from 0).</param>
    /// <param name="AValue">New value.</param>
    /// <remarks>Warning: <c>OnValueChanged</c> is not raised — because the change was called by code.</remarks>
    procedure SetValue(AIndex: Integer; const AValue: string);

    /// <summary>Number of rows visible on screen.</summary>
    property ItemCount: Integer read GetVisibleRowCount;
  published
    /// <summary>Row collection. Name, value and editor kind can be set in the form designer.</summary>
    property Items: TValueItems read FItems write SetItems stored IsItemsStored;
    /// <summary>
    ///   When cell editing starts (mouse click, Enter, for text cells ↑↓ too), leaves the existing text of the
    ///   inline editor fully selected (on by default). In parameter tables where the value is often replaced
    ///   entirely, being able to type over it right away is the default behavior.
    /// </summary>
    /// <remarks>
    ///   It delegates as is to the <c>AutoSelect</c> that the internal editors
    ///   (<see cref="TEdit"/>/<see cref="TComboBox"/>/<see cref="TSpinEdit"/>) have in common (SelectAll on
    ///   receiving focus, precedent in <c>Vcl.Edit.pas</c>) — no separate rendering or hit testing is made.
    /// </remarks>
    property AutoSelect: Boolean read FAutoSelect write SetAutoSelect default True;
    /// <summary>Width of the left (name) cell (logical px at 96 DPI). Also changes by dragging the dividing
/// line.</summary>
    property KeyWidth: Integer read FKeyWidth write SetKeyWidth stored IsKeyWidthStored;
    /// <summary>
    ///   If True, values cannot be edited — the inline editor does not open by any route: mouse, Enter, ↑↓, Tab or
    ///   UIA. Used for tables that only show, such as judgment results or property views. Selection, scrolling and
    ///   the copy target indication stay as they are.
    /// </summary>
    /// <remarks>Warning: do not imitate it with <c>Enabled := False</c> — the text is dimmed and values are hard to
    ///   read.</remarks>
    property ReadOnly: Boolean read FReadOnly write FReadOnly default False;
    /// <summary>Height of one row (logical px at 96 DPI).</summary>
    property RowHeight: Integer read FRowHeight write SetRowHeight stored IsRowHeightStored;
    /// <summary>Selected row index (from 0). -1 for no selection.</summary>
    property SelectedRow: Integer read FSelectedRow write SetSelectedRow default -1;

    /// <summary>Occurs when the selected row changes (mouse, keyboard and <c>Clear</c> alike).</summary>
    /// <remarks>
    ///   Warning: going back to the empty state, <see cref="SelectedRow"/> is <c>-1</c> — the handler must cope
    ///   with that value (<c>Clear</c> raises this event).
    ///
    ///   Warning: it comes only when the value changes. Pressing the same row again does not raise it.
    /// </remarks>
    property OnSelectionChanged: TNotifyEvent read FOnSelectionChanged
      write FOnSelectionChanged;
    /// <summary>
    ///   Shows an (X) clear button in the inline editor (default False). Turn it on in screens where values are
    ///   often emptied (parameter input and the like). The default is False because in narrow cells the X overlay
    ///   covers the text; turning it on only in screens with a roomy value column is recommended.
    ///   The actual display is delegated to the property of the same name of <see cref="TEdit"/> — the button
    ///   appears only when the editor has text and is focused or hovered.
    /// </summary>
    property ShowClearButton: Boolean read FShowClearButton write SetShowClearButton default False;
    /// <summary>
    ///   Shows a sequence number (#) column starting from 1 left of the key column (default False). Turn it on in
    ///   screens with many rows where one needs to say "which item number". The column width is scaled to the
    ///   current DPI.
    /// </summary>
    property ShowRowNumbers: Boolean read FShowRowNumbers write SetShowRowNumbers default False;
    /// <summary>
    ///   Editor kind used when none is given for a row. Default <c>vekText</c>.
    /// </summary>
    property DefaultEditorKind: TValueEditorKind read FDefaultEditorKind
      write SetDefaultEditorKind default vekText;
    /// <summary>
    ///   Whether to pick by the shape of the value when no editor is given for a row. Default False.
    /// </summary>
    /// <remarks>
    ///   <list type="bullet">
    ///     <item>A value made only of an integer → <c>vekSpin</c></item>
    ///     <item>true/false · yes/no · y/n · on/off · '예/아니오' → <c>vekCheck</c></item>
    ///     <item>Anything else (including an empty value) → <see cref="DefaultEditorKind"/></item>
    ///   </list>
    ///   Warning: values with digits mixed in, such as <c>1.2.3</c> or <c>010-1234</c>, do not become a spin —
    ///     only a whole integer match counts. Making a version or phone number a spin would break the value with
    ///     one arrow press.
    ///   Warning: <c>1</c>/<c>0</c> are not treated as a toggle — they cannot be told from integers.
    ///   Warning: the judgment is made again every time the editor opens. So if a number is put in an empty cell,
    ///     it turns into a spin the next time it opens.
    ///   Warning: for a row set with <c>SetItemEditor</c>, that setting wins.
    /// </remarks>
    property AutoDetectEditor: Boolean read FAutoDetectEditor write SetAutoDetectEditor default False;
    /// <summary>
    ///   String used when a <c>vekCheck</c> row shows on. Off is an empty string.
    /// </summary>
    /// <remarks>
    ///   If the value is a true/false word such as <c>true</c>/<c>yes</c>, it flips to the opposite in that
    ///   vocabulary instead of this value — so that the side reading the value (settings file, DB) does not
    ///   suddenly receive a different word.
    /// </remarks>
    property CheckedText: string read FCheckedText write SetCheckedText stored IsCheckedTextStored;
    /// <summary>
    ///   Called when the value is committed after a user edit (Enter/Tab/focus loss).
    /// </summary>
    property OnValueChanged: TValueListEditChangeEvent
      read FOnValueChanged write FOnValueChanged;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Lang,
  Vcl.UIAutomation,   { UIA_SelectionItem_ElementSelectedEventId }
  Vcl.Style,
  System.Utils;
{$ENDREGION}


{ 96DPI 기준 논리 기본값 상수 — 물리 픽셀 전환은 Create/ChangeScale 에서 수행 }
const
  HEADER_H_BASE = 24;  // 헤더 높이 (96DPI 기준, 논리 픽셀)
  // 스크롤바 폭은 공용 규격(TScrollBarRenderer.BarThickness)을 쓴다 — 자체 상수를 두지 않는다
  ROW_H_BASE    = 26;  // 행 높이 기본값 (96DPI 기준, 논리 픽셀)
  NUM_W_BASE    = 36;  // 순번(#) 열 폭 (96DPI 기준, 논리 픽셀) — ShowRowNumbers 일 때만
  KEY_W_BASE    = 150; // 키 열 너비 기본값 (96DPI 기준, 논리 픽셀)

  { 자동 판정이 아는 참/거짓 짝. 소문자로 적어 두고 비교는 대소문자를 무시한다.
    주의: '1'/'0' 은 없다 — 정수와 구분할 방법이 없어, 값이 1 인 숫자 설정이 토글로 바뀐다. }
  BOOL_PAIRS: array[0..4, 0..1] of string = (
    ('true', 'false'),
    ('yes', 'no'),
    ('y', 'n'),
    ('on', 'off'),
    ('예', '아니오'));

function BooleanPartner(const AValue: string; out APartner: string): Boolean;

  { 원래 값의 대소문자 모양을 따라간다 — 'TRUE' 를 끄면 'FALSE' 가 되어야지
    'false' 가 되면 안 된다. 설정 파일에서 그 차이가 눈에 띈다. }
  function MatchCase(const ASample, AWord: string): string;
  begin
    if (ASample <> '') and (ASample = ASample.ToUpper) then
    begin
      Result := AWord.ToUpper;

      Exit;
    end;

    if (ASample <> '') and (ASample[1] = ASample.ToUpper[1]) then
    begin
      Result := AWord.Substring(0, 1).ToUpper + AWord.Substring(1);

      Exit;
    end;

    Result := AWord;
  end;

begin
  Result := False;
  APartner := '';

  var LText := AValue.Trim;
  if LText = '' then
  begin
    Exit;
  end;

  var LLower := LText.ToLower;
  for var I := Low(BOOL_PAIRS) to High(BOOL_PAIRS) do
  begin
    if LLower = BOOL_PAIRS[I, 0] then
    begin
      APartner := MatchCase(LText, BOOL_PAIRS[I, 1]);
      Result := True;

      Exit;
    end;

    if LLower = BOOL_PAIRS[I, 1] then
    begin
      APartner := MatchCase(LText, BOOL_PAIRS[I, 0]);
      Result := True;

      Exit;
    end;
  end;
end;

type
  { 값 칸의 콤보: 목록이 닫혀 있어도 Enter 와 Esc 를 받는다(폼의 기본·취소 단추로 가면 창이 닫힌다) }
  TValueComboBox = class(TComboBox)
  private
    procedure CMWantSpecialKey(var AMsg: TWMKey); message CM_WANTSPECIALKEY;
  end;

procedure TValueComboBox.CMWantSpecialKey(var AMsg: TWMKey);
begin
  inherited;
  if (AMsg.CharCode = VK_RETURN) or (AMsg.CharCode = VK_ESCAPE) then
  begin
    AMsg.Result := 1;
  end;
end;

{ TValueListEditor }

{$REGION 'TValueListEditor'}
function TValueListEditor.IsItemsStored: Boolean;
begin
  Result := Items.Count > 0;
end;

function TValueListEditor.IsRowHeightStored: Boolean;
begin
  Result := StoredUnlessDefault(Self, FRowHeight = MulDiv(ROW_H_BASE, CurrentPPI, 96));
end;

function TValueListEditor.IsKeyWidthStored: Boolean;
begin
  Result := StoredUnlessDefault(Self, FKeyWidth = MulDiv(KEY_W_BASE, CurrentPPI, 96));
end;

procedure TValueListEditor.SetSelectedRow(AValue: Integer);
begin
  if FSelectedRow <> AValue then
  begin
    FSelectedRow := AValue;

    { 선택 강조가 옮겨 가야 한다. }
    Invalidate;

    { 주의: 선택이 옮겨 갔다는 것을 알린다. 마우스·키보드·Clear 가 모두 이 세터를 지나므로
      한 곳에서 알리면 된다 — <b>FSelectedRow 에 직접 대입</b>해 세터를 우회하면
      마우스 클릭조차 통지되지 않는다. }
    DoSelectionChanged;
  end;
end;

procedure TValueListEditor.DoSelectionChanged;
begin
  { 주의: 선택이 바뀐 것을 보조기술에 알린다 — 올리지 않으면 이전 항목을 계속 읽는다. }
  NotifyUIAEvent(UIA_SelectionItem_ElementSelectedEventId);

  if Assigned(FOnSelectionChanged) then
  begin
    FOnSelectionChanged(Self);
  end;
end;

function TValueListEditor.RowRect(ARow: Integer): TRect;
begin
  Result := TRect.Empty;
  if (ARow < 0) or (ARow >= FItems.Count) or (FRowHeight <= 0) then
  begin
    Exit;
  end;

  { 주의: <c>RowAtY</c> 와 <b>같은 산술</b>을 쓴다 — 둘이 어긋나면 「클릭한 행」과
    「그 행에 띄운 것」이 서로 다른 자리를 가리킨다. }
  var LHeaderH := MulDiv(HEADER_H_BASE, CurrentPPI, 96);
  var LTop := LHeaderH + ARow * FRowHeight - FScrollPos;

  Result := Rect(0, LTop, ClientWidth, LTop + FRowHeight);
end;

function TValueListEditor.ValueRect(ARow: Integer): TRect;
begin
  Result := RowRect(ARow);
  if Result.IsEmpty then
  begin
    Exit;
  end;

  Result.Left := NumWidth + FKeyWidth + 1;
end;

procedure TValueListEditor.SetKeyWidth(AValue: Integer);
begin
  if FKeyWidth <> AValue then
  begin
    FKeyWidth := AValue;
    Invalidate;   { 값만 바꾸고 끝내지 않는다 — 코드로 바꿔도 화면이 그대로이던 자리 }
  end;
end;

procedure TValueListEditor.SetRowHeight(AValue: Integer);
begin
  if FRowHeight <> AValue then
  begin
    FRowHeight := AValue;
    Invalidate;   { 값만 바꾸고 끝내지 않는다 — 코드로 바꿔도 화면이 그대로이던 자리 }
  end;
end;

function TValueListEditor.IsCheckedTextStored: Boolean;
begin
  Result := StoredUnlessDefault(Self, FCheckedText = 'Yes');
end;

procedure TValueListEditor.SetCheckedText(const AValue: string);
begin
  if FCheckedText <> AValue then
  begin
    FCheckedText := AValue;
    Invalidate;   { 값만 바꾸고 끝내지 않는다 — 코드로 바꿔도 화면이 그대로이던 자리 }
  end;
end;

constructor TValueListEditor.Create(AOwner: TComponent);
begin
  inherited;
  { 내부 FEditControl 이 TAB 순회에 포함되도록(WS_EX_CONTROLPARENT) }
  ControlStyle := ControlStyle + [csAcceptsControls];
  FItems := TValueItems.Create(Self);

  { 레이아웃 필드: 96DPI 기준 논리값을 현재 PPI 로 초기화 → 물리 픽셀로 보관.
    Paint/RowAtY/ShowEditor 는 이 값을 직접 사용 (re-MulDiv 없음). }
  FKeyWidth := MulDiv(KEY_W_BASE, CurrentPPI, 96);
  FRowHeight := MulDiv(ROW_H_BASE, CurrentPPI, 96);

  { 주의: 디자이너 초기 크기 — 없으면 0x0 으로 떨어져 보이지도 잡히지도 않는다.
    키/값 두 열과 여러 행이 보일 만한 최소치로 잡는다. }
  Width := 260;
  Height := 200;

  FSelectedRow := -1;
  FEditRow := -1;
  FEditCol := -1;
  FHoverRow := -1;
  TabStop := True;

  FShowClearButton := False;
  FShowRowNumbers := False;
  FAutoSelect := True;   // 기본 켬 — EnsureEditors/세터가 내부 편집기에 전파

  FEditControl := TEdit.Create(Self);
  { 값을 고치는 동안 Enter 와 Esc 는 폼의 기본·취소 단추가 아니라 값의 것이다 }
  FEditControl.SpecialKeys := [eskReturn, eskEscape];
  FEditControl.Visible := False;
  { 기본은 끔 — 인플레이스 셀 에디터라 좁은 셀에서 X 오버레이가 글자를 가린다.
    값 열이 넉넉한 화면은 ShowClearButton := True 로 켠다(세터가 여기에 위임한다). }
  FEditControl.ShowClearButton := False;
  FEditControl.AutoSelect := FAutoSelect;
  FEditControl.Standalone := False;   // D2D 컨트롤 — BorderStyle 대신 Standalone OFF 로 테두리 제거
  FEditControl.OnExit := DoEditExit;
  FEditControl.OnKeyDown := DoEditKeyDown;

  FCheckedText := 'Yes';
  FAutoDetectEditor := False;
  FDefaultEditorKind := vekText;
  EnsureEditors;
end;

procedure TValueListEditor.EnsureEditors;
begin
  { 콤보·스핀은 쓸 때만 만든다 — 대부분의 행은 텍스트 편집기라 항상 만들면 낭비다.
    주의: Parent 를 가장 먼저 지정한다. 그러지 않으면 SetFocus/SetBounds 에서
    "Control has no parent window" 가 난다(CLAUDE.md GUI 규칙). }
  if not Assigned(FComboControl) then
  begin
    FComboControl := TValueComboBox.Create(Self);
    FComboControl.Parent := Self;
    FComboControl.Visible := False;
    FComboControl.Standalone := False;
    FComboControl.AutoSelect := FAutoSelect;
    FComboControl.Style := cbsDropDown;   // 합쳐진 콤보의 기본은 고르기 전용 — 여기는 입력을 받는다
    FComboControl.OnExit := DoEditExit;
    FComboControl.OnKeyDown := DoEditKeyDown;
  end;

  if not Assigned(FSpinControl) then
  begin
    FSpinControl := TSpinEdit.Create(Self);
    FSpinControl.Parent := Self;
    FSpinControl.Visible := False;
    FSpinControl.Standalone := False;
    FSpinControl.AutoSelect := FAutoSelect;
    FSpinControl.OnExit := DoEditExit;
    FSpinControl.OnKeyDown := DoEditKeyDown;
    FSpinControl.SpecialKeys := [eskReturn, eskEscape];
  end;
end;

destructor TValueListEditor.Destroy;
begin
  FItems.Free;
  inherited;
end;

procedure TValueListEditor.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  { 물리 픽셀로 보관하는 레이아웃 필드를 새 배율에 맞게 재계산 }
  FKeyWidth  := MulDiv(FKeyWidth, M, D);
  FRowHeight := MulDiv(FRowHeight, M, D);
  inherited;
end;

procedure TValueListEditor.CreateWnd;
begin
  inherited;
  if FEditControl.Parent = nil then
    FEditControl.Parent := Self;
  FEditControl.Font.Name := SLang('system.font');
  { Font.Size 는 포인트 단위(DPI 독립) — VCL 이 DPI에 맞춰 자동 스케일하므로 유지 }
  FEditControl.Font.Size := 9;
  { 주의: 바깥에서 자식 인스턴스의 폰트를 대입했으므로 기준값을 재씨앗한다(F6) — 안 하면
    밀도가 이 에디트의 글자 크기를 영영 건드리지 않는다. }
  FEditControl.SyncBaseFontSize;
end;

{$REGION 'TValueItem'}

function TValueItem.GetDisplayName: string;
begin
  if FKey <> '' then
  begin
    Result := FKey;
  end
  else
  begin
    Result := inherited GetDisplayName;
  end;
end;

procedure TValueItem.SetEditorKind(AValue: TValueEditorKind);
begin
  if FEditorKind <> AValue then
  begin
    FEditorKind := AValue;
    Changed(False);
  end;
end;

procedure TValueItem.SetKey(const AValue: string);
begin
  if FKey <> AValue then
  begin
    FKey := AValue;
    Changed(False);
  end;
end;

procedure TValueItem.SetPickList(const AValue: string);
begin
  if FPickList <> AValue then
  begin
    FPickList := AValue;
    Changed(False);
  end;
end;

procedure TValueItem.SetValue(const AValue: string);
begin
  if FValue <> AValue then
  begin
    FValue := AValue;
    Changed(False);
  end;
end;

{$ENDREGION}

{$REGION 'TValueItems'}

constructor TValueItems.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TValueItem);
end;

function TValueItems.Add: TValueItem;
begin
  Result := TValueItem(inherited Add);
end;

function TValueItems.Add(const AKey, AValue: string): TValueItem;
begin
  Result := Add;
  Result.Key := AKey;
  Result.Value := AValue;
end;

procedure TValueItems.Update(AItem: TCollectionItem);
begin
  inherited Update(AItem);

  var LOwner := GetOwner;
  if LOwner is TControl then
  begin
    TControl(LOwner).Invalidate;
  end;
end;

function TValueItems.GetItem(AIndex: Integer): TValueItem;
begin
  Result := TValueItem(inherited Items[AIndex]);
end;

procedure TValueItems.SetItem(AIndex: Integer; AValue: TValueItem);
begin
  inherited SetItem(AIndex, AValue);
end;

{$ENDREGION}

procedure TValueListEditor.AddItem(const AKey, AValue: string);
begin
  FItems.Add(AKey, AValue);
  Invalidate;
end;

procedure TValueListEditor.Clear;
begin
  HideEditor;
  FItems.Clear;
  FScrollPos := 0;
  SelectedRow := -1;
  Invalidate;
end;

function TValueListEditor.GetValue(AIndex: Integer): string;
begin
  if (AIndex >= 0) and (AIndex < FItems.Count) then
    Result := FItems[AIndex].Value
  else
    Result := '';
end;

procedure TValueListEditor.SetValue(AIndex: Integer; const AValue: string);
begin
  if (AIndex >= 0) and (AIndex < FItems.Count) then
  begin
    FItems[AIndex].Value := AValue;
    Invalidate;
  end;
end;

function TValueListEditor.GetVisibleRowCount: Integer;
begin
  Result := FItems.Count;
end;

function TValueListEditor.NumWidth: Integer;
begin
  if FShowRowNumbers then
  begin
    Result := MulDiv(NUM_W_BASE, CurrentPPI, 96);
  end
  else
  begin
    Result := 0;
  end;
end;

procedure TValueListEditor.SetAutoSelect(AValue: Boolean);
begin
  if FAutoSelect = AValue then
  begin
    Exit;
  end;

  FAutoSelect := AValue;
  { 주의: 내부 편집기가 이미 SelectAll 동작을 갖고 있으므로(Vcl.Edit.pas AutoSelect) 그대로 위임한다.
    아직 만들어지지 않은 콤보/스핀 편집기는 EnsureEditors 생성 시점에 FAutoSelect 값을 읽는다. }
  FEditControl.AutoSelect := AValue;
  if Assigned(FComboControl) then
  begin
    FComboControl.AutoSelect := AValue;
  end;

  if Assigned(FSpinControl) then
  begin
    FSpinControl.AutoSelect := AValue;
  end;
end;

procedure TValueListEditor.SetShowClearButton(AValue: Boolean);
begin
  if FShowClearButton = AValue then
  begin
    Exit;
  end;

  FShowClearButton := AValue;
  { 주의: 버튼을 직접 그리지 않는다 — TEdit 이 이미 지우기 버튼(히트테스트·호버·DPI 포함)을
    갖고 있으므로 그쪽에 위임한다 — 부모가 따로 그리고 히트테스트하면 같은 기능이 두 벌이 된다. }
  FEditControl.ShowClearButton := AValue;
end;

procedure TValueListEditor.SetShowRowNumbers(AValue: Boolean);
begin
  if FShowRowNumbers = AValue then
  begin
    Exit;
  end;

  FShowRowNumbers := AValue;
  { 순번 열이 생기거나 사라지면 값 열의 x 원점이 바뀐다 — 열려 있던 에디터는 닫는다. }
  HideEditor;
  Invalidate;
end;

function TValueListEditor.RowAtY(AY: Integer): Integer;
var
  LHeaderH: Integer;
begin
  { 헤더 높이를 현재 PPI 로 스케일 }
  LHeaderH := MulDiv(HEADER_H_BASE, CurrentPPI, 96);
  if (AY < LHeaderH) or (FRowHeight <= 0) then
  begin
    Exit(-1);   // FRowHeight 0 시 나눗셈 예외 방지
  end;

  Result := (AY - LHeaderH + FScrollPos) div FRowHeight;
  if Result >= FItems.Count then
    Result := -1;
end;

procedure TValueListEditor.ShowEditor(ARow, ACol: Integer);
var
  LY: Integer;
  LX: Integer;
  LW: Integer;
  LHeaderH: Integer;
  LScrollW: Integer;
begin
  if (ARow < 0) or (ARow >= FItems.Count) or (ACol <> 1) then
  begin
    Exit;
  end;

  { 읽기 전용 — 편집기를 아예 열지 않는다. 마우스·Enter·↑↓·Tab·UIA 전부 여기로 오므로 한 곳이면 된다. }
  if FReadOnly then
  begin
    Exit;
  end;

  if FEditControl.Parent = nil then
  begin
    Exit;
  end;

  HideEditor;
  FEditRow := ARow;
  FEditCol := ACol;

  LHeaderH := MulDiv(HEADER_H_BASE, CurrentPPI, 96);
  LScrollW := TScrollBarRenderer.BarThickness(CurrentPPI);

  LY := LHeaderH + ARow * FRowHeight - FScrollPos;
  { 순번 열이 켜져 있으면 키 열이 그만큼 오른쪽으로 밀리므로 값 열 원점도 같이 밀린다. }
  LX := NumWidth + FKeyWidth + 1;

  { 스크롤바 폭은 실제로 스크롤바가 그려질 때만 뺀다 — 무조건 빼면
    스크롤이 없는 경우 에디터 우측에 빈 공간이 남는다.
    표시 조건은 Paint 의 스크롤바 조건(LTotalH > LViewH)과 동일해야 한다. }
  LW := ClientWidth - NumWidth - FKeyWidth - 2;
  if FItems.Count * FRowHeight > ClientHeight - LHeaderH then
  begin
    LW := LW - LScrollW;
  end;

  { ShowEditor 는 편집 진입마다(핫패스 아님) 1회 호출되므로 직접 해석한다. }
  var LEditorStyle := ResolvedPartStyle('editor', ssNormal);
  var LEditorBg: TColor;
  ResolveStyleColor(LEditorStyle.Bg, Theme('control.bg'), LEditorBg);
  var LEditorFg: TColor;
  ResolveStyleColor(LEditorStyle.Fg, Theme('control.text'), LEditorFg);

  FEditControl.Color := LEditorBg;
  FEditControl.Font.Color := LEditorFg;
  FEditControl.Font.Name := SLang('system.font');
  { Font.Size 는 포인트 단위(DPI 독립) — 유지 }
  FEditControl.Font.Size := 9;
  { 주의: 바깥에서 자식 인스턴스의 폰트를 대입했으므로 기준값을 재씨앗한다(F6). }
  FEditControl.SyncBaseFontSize;

  { ── 종류별 편집기 선택 ── 배치·표시·포커스는 공통이다.
    셀 전체를 채우되 행 구분선 1px 만 남긴다. 텍스트 수직 중앙정렬은 편집기 내부 몫. }
  var LBounds := Rect(LX, LY + 1, LX + LW, LY + 1 + FRowHeight - 2);
  var LItem := FItems[ARow];
  var LCtl: TWinControl;

  case EditorKindOf(ARow) of
    vekCombo, vekDropDown:
      begin
        FComboControl.Color := LEditorBg;
        FComboControl.Font.Color := LEditorFg;
        FComboControl.Font.Name := SLang('system.font');
        FComboControl.Font.Size := 9;
        FComboControl.SyncBaseFontSize;

        FComboControl.Items.Clear;
        if LItem.PickList <> '' then
        begin
          FComboControl.Items.AddStrings(LItem.PickList.Split([';']));
        end;

        { 드롭다운 전용은 타이핑을 막는다 — 목록에 없는 값이 들어오면 안 된다. }
        FComboControl.ReadOnly := EditorKindOf(ARow) = vekDropDown;
        FComboControl.Text := LItem.Value;
        LCtl := FComboControl;
      end;

    vekSpin:
      begin
        FSpinControl.Color := LEditorBg;
        FSpinControl.Font.Color := LEditorFg;
        FSpinControl.Font.Name := SLang('system.font');
        FSpinControl.Font.Size := 9;
        FSpinControl.SyncBaseFontSize;

        { Min=Max 면 제한 없음으로 본다 — 기본값(0,0)이 곧 '제한 없음'이 된다.
          주의: 편집기 하나를 모든 행이 쓴다. 비워 두면 앞 행의 범위로 잘린다. }
        var LLimited := LItem.MinValue <> LItem.MaxValue;
        FSpinControl.Min := if LLimited then LItem.MinValue else -MaxDouble;
        FSpinControl.Max := if LLimited then LItem.MaxValue else MaxDouble;

        { 증감은 글이 아니라 값에서 센다 }
        var LNumber: Double;
        if TryStrToFloat(LItem.Value.Trim, LNumber) then
        begin
          FSpinControl.Value := LNumber;
        end;

        FSpinControl.Text := LItem.Value;
        LCtl := FSpinControl;
      end;

    vekCheck:
      begin
        { 편집기 없이 즉시 토글한다 — 체크 한 칸을 위해 창을 띄우는 것은 과하다. }
        var LPartner: string;
        if BooleanPartner(LItem.Value, LPartner) then
        begin
          { 주의: 그 행이 쓰던 어휘 안에서 뒤집는다. true 를 'Yes' 로 바꿔 버리면 값을 읽는
            쪽(설정 파일·DB)이 갑자기 다른 낱말을 받는다 — 자동 판정이 어휘를 바꾸면
            안 된다. }
          LItem.Value := LPartner;
        end
        else
        if LItem.Value = FCheckedText then
        begin
          LItem.Value := '';
        end
        else
        begin
          LItem.Value := FCheckedText;
        end;

        FEditRow := -1;
        FEditCol := -1;
        Invalidate;

        if Assigned(FOnValueChanged) then
        begin
          FOnValueChanged(Self, ARow, LItem.Key, LItem.Value);
        end;

        Exit;
      end;

    else
      begin
        FEditControl.Color := LEditorBg;
        FEditControl.Font.Color := LEditorFg;
        FEditControl.Font.Name := SLang('system.font');
        FEditControl.Font.Size := 9;
        FEditControl.SyncBaseFontSize;
        FEditControl.Text := LItem.Value;
        LCtl := FEditControl;
      end;
  end;

  if not Assigned(LCtl) then
  begin
    Exit;
  end;

  LCtl.SetBounds(LBounds.Left, LBounds.Top, LBounds.Width, LBounds.Height);
  LCtl.Visible := True;
  LCtl.SetFocus;
end;

function TValueListEditor.ActiveEditor: TWinControl;
begin
  Result := nil;

  if Assigned(FEditControl) and FEditControl.Visible then
  begin
    Result := FEditControl;
  end
  else
  if Assigned(FComboControl) and FComboControl.Visible then
  begin
    Result := FComboControl;
  end
  else
  if Assigned(FSpinControl) and FSpinControl.Visible then
  begin
    Result := FSpinControl;
  end;
end;

function TValueListEditor.ActiveEditorText: string;
begin
  Result := '';

  var LCtl := ActiveEditor;
  if LCtl = FEditControl then
  begin
    Result := FEditControl.Text;
  end
  else
  if LCtl = FComboControl then
  begin
    Result := FComboControl.Text;
  end
  else
  if LCtl = FSpinControl then
  begin
    Result := FSpinControl.Text;
  end;
end;

function TValueListEditor.EditorKindOf(ARow: Integer): TValueEditorKind;
begin
  if (ARow < 0) or (ARow >= FItems.Count) then
  begin
    Result := FDefaultEditorKind;
    Exit;
  end;

  Result := FItems[ARow].EditorKind;
  if Result <> vekText then
  begin
    { SetItemEditor 로 지정한 행이다 — 자동 판정보다 지정이 이긴다. }
    Exit;
  end;

  { 행에 따로 지정하지 않았으면(레코드 기본값) 값의 생김새를 보고, 그래도 못 고르면
    컨트롤 기본을 따른다.
    주의: 판정을 여기서 하는 이유: 이 함수는 <b>편집기를 열 때마다</b> 불린다. 값이 바뀌면
      다음에 열 때 자동으로 다시 판정된다 — 빈 칸에 숫자를 넣어 두면 그다음부터 스핀이다.
      한 번 정해 저장해 두면 값이 바뀌어도 옛 판정이 남는다. }
  if FAutoDetectEditor then
  begin
    Result := DetectEditorKind(FItems[ARow].Value);
    if Result <> vekText then
    begin
      Exit;
    end;
  end;

  Result := FDefaultEditorKind;
end;

function TValueListEditor.DetectEditorKind(const AValue: string): TValueEditorKind;
begin
  Result := vekText;

  var LText := AValue.Trim;
  if LText = '' then
  begin
    { 빈 값은 판정할 수 없다 — 텍스트로 두고, 값이 채워지면 다음에 다시 본다. }
    Exit;
  end;

  var LPartner: string;
  if BooleanPartner(LText, LPartner) then
  begin
    Result := vekCheck;

    Exit;
  end;

  { 주의: 정수 <b>전체 일치</b>만 스핀으로 본다. '1.2.3'·'010-1234' 처럼 숫자가 섞인 값을
    스핀에 넣으면 화살표 한 번에 값이 망가진다. }
  var LNum: Integer;
  if TryStrToInt(LText, LNum) then
  begin
    Result := vekSpin;
  end;
end;

procedure TValueListEditor.SetAutoDetectEditor(AValue: Boolean);
begin
  if FAutoDetectEditor <> AValue then
  begin
    FAutoDetectEditor := AValue;

    { 열려 있던 편집기는 옛 판정으로 만든 것이라 닫는다. }
    HideEditor;
    Invalidate;
  end;
end;

procedure TValueListEditor.SetItems(AValue: TValueItems);
begin
  FItems.Assign(AValue);
  Invalidate;
end;

procedure TValueListEditor.SetDefaultEditorKind(AValue: TValueEditorKind);
begin
  if FDefaultEditorKind <> AValue then
  begin
    FDefaultEditorKind := AValue;
    HideEditor;
  end;
end;

procedure TValueListEditor.SetItemEditor(AIndex: Integer; AKind: TValueEditorKind;
  const APickList: string; AMin, AMax: Integer);
begin
  if (AIndex < 0) or (AIndex >= FItems.Count) then
  begin
    Exit;
  end;

  var LItem := FItems[AIndex];
  LItem.EditorKind := AKind;
  LItem.PickList := APickList;
  LItem.MinValue := AMin;
  LItem.MaxValue := AMax;

  Invalidate;
end;

function TValueListEditor.CommitValue(ARow: Integer; const AText: string;
  AFireEvent: Boolean): Boolean;
var
  LItem: TValueItem;
begin
  Result := False;
  if (ARow < 0) or (ARow >= FItems.Count) then
  begin
    Exit;
  end;

  LItem := FItems[ARow];
  Result := LItem.Value <> AText;
  LItem.Value := AText;
  Invalidate;

  if Result and AFireEvent and Assigned(FOnValueChanged) then
  begin
    FOnValueChanged(Self, ARow, FItems[ARow].Key, FItems[ARow].Value);
  end;
end;

procedure TValueListEditor.UIAElementSetValue(const AId: Integer; const AValue: string);
begin
  if FReadOnly then
  begin
    Exit;
  end;

  { Id 는 UIAElements 의 인코딩(행*2 + 컬럼) — 값 셀(col 1)만 쓸 수 있다.
    키 셀에 쓰려는 시도는 조용히 무시한다(요소가 Editable=False 라 프래그먼트가
    먼저 걸러 내지만, 계약상 여기서도 막는다). }
  if not Enabled then
  begin
    Exit;
  end;

  if (AId < 0) or (AId mod 2 = 0) then
  begin
    Exit;
  end;

  CommitValue(AId div 2, AValue, True);
end;

function TValueListEditor.FinishEdit: Boolean;
begin
  { 편집기는 열어 둔다. 숫자 칸은 친 글자를 먼저 값으로 만든다 }
  var LEditor := ActiveEditor;
  if Assigned(LEditor) and (FEditRow >= 0) then
  begin
    if not LEditor.FinishEdit then
    begin
      Exit(False);
    end;

    CommitValue(FEditRow, ActiveEditorText, True);
  end;

  Result := inherited FinishEdit;
end;

procedure TValueListEditor.HideEditor;
var
  LCommitRow: Integer;
  LChanged: Boolean;
begin
  if (FEditControl.Parent = nil) then
  begin
    Exit;
  end;
  LCommitRow := -1;
  LChanged := False;
  { 어느 편집기가 떠 있었든 그 텍스트를 커밋한다(FEditControl 만이 아니다). }
  var LActive := ActiveEditor;
  if (FEditRow >= 0) and (FEditRow < FItems.Count) and (LActive <> nil) then
  begin
    { 커밋 자체는 CommitValue 한 곳 — UIA 값 쓰기와 같은 경로다.
      이벤트는 편집기를 감춘 뒤에 내야 하므로(기존 순서) 여기서는 발생시키지 않는다. }
    LChanged := CommitValue(FEditRow, ActiveEditorText, False);
    LCommitRow := FEditRow;
  end;

  FEditControl.Visible := False;
  if Assigned(FComboControl) then
  begin
    FComboControl.Visible := False;
  end;

  if Assigned(FSpinControl) then
  begin
    FSpinControl.Visible := False;
  end;
  FEditRow := -1;
  FEditCol := -1;
  Invalidate;

  if LChanged and (LCommitRow >= 0) and Assigned(FOnValueChanged) then
    FOnValueChanged(Self, LCommitRow,
      FItems[LCommitRow].Key, FItems[LCommitRow].Value);
end;

procedure TValueListEditor.DoEditExit(Sender: TObject);
begin
  HideEditor;
end;

procedure TValueListEditor.DoEditKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  { 펼친 목록의 키(고르기·닫기)는 콤보의 것이다 }
  if (Sender = FComboControl) and FComboControl.DroppedDown then
  begin
    Exit;
  end;

  if Key = VK_RETURN then
  begin
    Key := 0;
    var LNextRow := FEditRow + 1;
    LeaveEditor;
    if LNextRow < FItems.Count then
    begin
      OpenRow(LNextRow);
    end;
  end
  else
  if Key = VK_ESCAPE then
  begin
    Key := 0;
    { FEditRow 범위 검사 — 포커스 이탈로 HideEditor 가 먼저 FEditRow := -1 한
      경우 FItems[-1] AV 방지 }
    if (FEditRow >= 0) and (FEditRow < FItems.Count) then
    begin
      { 열려 있는 편집기를 되돌린다 - 콤보·스핀에서 고른 값도 Esc 로 버려야 한다 }
      var LValue := FItems[FEditRow].Value;
      if ActiveEditor = FComboControl then
        FComboControl.Text := LValue
      else if ActiveEditor = FSpinControl then
        FSpinControl.Text := LValue
      else
        FEditControl.Text := LValue;
    end;
    LeaveEditor;
  end
  else
  if (Key = VK_TAB) then
  begin
    Key := 0;
    var LNext: Integer;
    if ssShift in Shift then
      LNext := FEditRow - 1
    else
      LNext := FEditRow + 1;
    LeaveEditor;
    if (LNext >= 0) and (LNext < FItems.Count) then
    begin
      OpenRow(LNext);
    end;
  end
  else
  if (Key in [VK_UP, VK_DOWN]) and (Shift = []) and (ActiveEditor = FEditControl) then
  begin
    var LRow := if Key = VK_UP then FEditRow - 1 else FEditRow + 1;
    Key := 0;
    if (LRow >= 0) and (LRow < FItems.Count) then
    begin
      LeaveEditor;
      GoToRow(LRow);
    end;
  end;
end;

procedure TValueListEditor.LeaveEditor;
begin
  HideEditor;
  if CanFocus then
    SetFocus;
end;

procedure TValueListEditor.CMWantSpecialKey(var AMsg: TWMKey);
begin
  inherited;
  { Enter 는 고른 행을 여는 키다. 폼의 기본 단추로 가면 콤보·스핀·체크 행을 키보드로 고칠 수 없다 }
  if (AMsg.CharCode = VK_RETURN) and (FSelectedRow >= 0) and (FSelectedRow < FItems.Count) then
  begin
    AMsg.Result := 1;
  end;
end;

procedure TValueListEditor.OpenRow(ARow: Integer);
begin
  SelectedRow := ARow;
  if EditorKindOf(ARow) <> vekCheck then
    ShowEditor(ARow, 1);
end;

procedure TValueListEditor.GoToRow(ARow: Integer);
begin
  SelectedRow := ARow;
  { 콤보·스핀은 화살표가 값을 바꾸고 체크는 여는 것이 곧 뒤집는 것이다: 지나가기만 해도 값이 바뀌지 않게 Enter 로 연다 }
  if EditorKindOf(ARow) = vekText then
    ShowEditor(ARow, 1);
end;

procedure TValueListEditor.MouseDown(AButton: TMouseButton; AShift: TShiftState;
  AX, AY: Integer);
var
  LRow: Integer;
begin
  inherited;
  SetFocus;
  LRow := RowAtY(AY);
  if LRow >= 0 then
  begin
    SelectedRow := LRow;
    if AX > NumWidth + FKeyWidth then
      ShowEditor(LRow, 1)
    else
      HideEditor;
    Invalidate;
  end;
end;

procedure TValueListEditor.MouseMove(AShift: TShiftState; AX, AY: Integer);
var
  LRow: Integer;
begin
  inherited;
  LRow := RowAtY(AY);
  if LRow <> FHoverRow then
  begin
    FHoverRow := LRow;
    ChangeHotPart(LRow);   { 행 인덱스가 곧 부분 ID — "없음"인 -1 이 NO_PART 와 맞는다 }
    Invalidate;
  end;

  { 스크롤바 띠 호버 — 공용 규격의 2단계(트랙+화살표) 전환 조건.
    주의: 확장된 동안은 넓어진 띠로 잰다 — 얇은 띠로 재면 넓어진 쪽으로 옮기는 순간 접힌다. }
  var LBarW := TScrollBarRenderer.BarThickness(CurrentPPI);
  if FScrollHover then
  begin
    LBarW := TScrollBarRenderer.ExpandedThickness(CurrentPPI);
  end;

  var LOnBar := AX >= ClientWidth - LBarW;
  if LOnBar <> FScrollHover then
  begin
    FScrollHover := LOnBar;
    Invalidate;
  end;
end;

procedure TValueListEditor.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited;
  case Key of
    VK_UP:
      if FSelectedRow > 0 then
        GoToRow(FSelectedRow - 1);
    VK_DOWN:
      if FSelectedRow < FItems.Count - 1 then
        GoToRow(FSelectedRow + 1);
    VK_RETURN:
      if (FSelectedRow >= 0) and not FEditControl.Visible then
        ShowEditor(FSelectedRow, 1);
  end;
end;

function TValueListEditor.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer;
  MousePos: TPoint): Boolean;
begin
  { 표준 부호 규약(TScrollController.MouseWheel 과 동일):
    WheelDelta > 0 → 위로 스크롤 → FScrollPos 감소.
    WheelDelta < 0 → 아래로 스크롤 → FScrollPos 증가.
    한 노치(120단위)당 행 높이(FRowHeight)만큼 이동. }
  FScrollPos := FScrollPos - WheelNotches(FWheelRem, WheelDelta) * FRowHeight;
  UpdateScrollRange;
  if FEditControl.Visible then
    ShowEditor(FEditRow, 1);
  Invalidate;
  Result := True;
end;

procedure TValueListEditor.UpdateScrollRange;
var
  LMax: Integer;
  LHeaderH: Integer;
begin
  LHeaderH := MulDiv(HEADER_H_BASE, CurrentPPI, 96);
  LMax := FItems.Count * FRowHeight - (ClientHeight - LHeaderH);
  if LMax < 0 then
    LMax := 0;
  if FScrollPos < 0 then
    FScrollPos := 0;
  if FScrollPos > LMax then
    FScrollPos := LMax;
end;

procedure TValueListEditor.Resize;
begin
  inherited;
  UpdateScrollRange;
  if FEditControl.Visible then
    ShowEditor(FEditRow, FEditCol);
end;

procedure TValueListEditor.DoPaintD2D(ACanvas: TD2DCanvas);
var
  I: Integer;
  LY: Integer;
  LItem: TValueItem;
  LHeaderH: Integer;
  LScrollW: Integer;
begin
  { 둥근 모서리 바깥을 부모색으로 먼저 덮는다 — 안 덮으면 네 귀퉁이에 직전 내용이 남는다
    (스타일이 Radius 를 주지 않으면 각진 사각이라 아무 일도 없다). }
  D2D.Clear(ParentBgColor);

  { 현재 DPI 로 스케일된 레이아웃 상수 계산 }
  LHeaderH := MulDiv(HEADER_H_BASE, CurrentPPI, 96);

  { 스크롤바가 실제로 그려질 때만 값 열에서 그 폭을 뺀다(ShowEditor 와 동일 조건). }
  LScrollW := 0;
  if FItems.Count * FRowHeight > ClientHeight - LHeaderH then
  begin
    LScrollW := TScrollBarRenderer.BarThickness(CurrentPPI);
  end;

  { 콘텐츠 배경 box — 미지정 시 기존 Theme('bg') = 회귀 0. 부분(part) 스타일은 행 루프
    밖에서 1회만 해석(핫패스) — header/line/item(선택·호버)/key/value 를 여기서 미리 푼다. }
  var LStyle := ResolvedStyle(ssNormal);
  StyleFillBox(ClientRect, LStyle, Theme('bg'));

  var LBorderColor: TColor;
  ResolveStyleColor(LStyle.BorderColor, Theme('border'), LBorderColor);

  var LHeaderStyle := ResolvedPartStyle('header', ssNormal);
  var LHeaderBg: TColor;
  ResolveStyleColor(LHeaderStyle.Bg, Theme('tab.bar'), LHeaderBg);
  var LHeaderFg: TColor;
  ResolveStyleColor(LHeaderStyle.Fg, Theme('text.secondary'), LHeaderFg);
  var LHeaderBorder: TColor;
  ResolveStyleColor(LHeaderStyle.BorderColor, Theme('border'), LHeaderBorder);

  var LLineStyle := ResolvedPartStyle('line', ssNormal);
  var LLineColor: TColor;
  ResolveStyleColor(LLineStyle.BorderColor, Theme('border'), LLineColor);

  var LSelStyle := ResolvedPartStyle('item', ssSelected);
  var LSelBg: TColor;
  ResolveStyleColor(LSelStyle.Bg, Theme('accent'), LSelBg);

  { 포커스가 없을 때 선택 강조를 죽인다(Windows 표준). 주의: 그대로 진하면 키보드가 지금 어디로
    가는지 알 수 없고, 탭으로 들어와도 화면이 달라지지 않는다. 지우지는 않는다 —
    어느 줄을 골랐는지는 여전히 읽혀야 한다.
    주의: 인플레이스 편집기가 포커스를 가져가면 컨트롤 자신은 <c>Focused</c> 가 아니다 — 그것을
    빼면 <b>값을 고치는 동안 강조가 흐려진다</b>. }
  var LHasFocus := Focused or FEditControl.Visible;

  var LSelAlpha: Single := 0.15;
  if not LHasFocus then
  begin
    LSelAlpha := 0.07;
  end;

  var LHoverStyle := ResolvedPartStyle('item', ssHover);
  var LHoverBg: TColor;
  ResolveStyleColor(LHoverStyle.Bg, Theme('border'), LHoverBg);

  var LKeyStyle := ResolvedPartStyle('key', ssNormal);
  var LKeyFg: TColor;
  ResolveStyleColor(LKeyStyle.Fg, Theme('text.secondary'), LKeyFg);

  var LValueStyle := ResolvedPartStyle('value', ssNormal);
  var LValueFg: TColor;
  ResolveStyleColor(LValueStyle.Fg, Theme('text'), LValueFg);

  { 헤더 — 순번 열이 켜져 있으면 맨 왼쪽에 '#' 열이 하나 더 붙는다. }
  var LNumW := NumWidth;

  D2D.FillRect(Rect(0, 0, ClientWidth, LHeaderH), LHeaderBg);
  D2D.DrawHLine(0, ClientWidth, LHeaderH - 1, LHeaderBorder);
  if LNumW > 0 then
  begin
    D2D.DrawVLine(LNumW, 0, ClientHeight, LBorderColor);
  end;

  D2D.DrawVLine(LNumW + FKeyWidth, 0, ClientHeight, LBorderColor);

  D2D.SetFont(Font.Name, 9, True);
  if LNumW > 0 then
  begin
    D2D.DrawTextRect(Rect(0, 0, LNumW, LHeaderH),
      '#', taCenter, LHeaderFg, 1.0, 0, True);
  end;

  D2D.DrawTextRect(Rect(LNumW, 0, LNumW + FKeyWidth, LHeaderH),
    SLangDef('param.col.name', '파라미터'), taCenter, LHeaderFg, 1.0, 4, True);
  D2D.DrawTextRect(Rect(LNumW + FKeyWidth, 0, ClientWidth, LHeaderH),
    SLangDef('param.col.value', '값'), taCenter, LHeaderFg, 1.0, 4, True);

  { 행 }
  D2D.SetFont(Font.Name, 9);
  D2D.PushClip(Rect(0, LHeaderH, ClientWidth, ClientHeight));

  for I := 0 to FItems.Count - 1 do
  begin
    LY := LHeaderH + I * FRowHeight - FScrollPos;
    if LY + FRowHeight < LHeaderH then
      Continue;
    if LY >= ClientHeight then
      Break;

    LItem := FItems[I];

    { 선택/호버 배경 }
    if I = FSelectedRow then
      D2D.FillRect(Rect(0, LY, ClientWidth, LY + FRowHeight), LSelBg, LSelAlpha)
    else
    begin
      { hover 배경은 진행률만큼 차오르고 빠진다. }
      var LHoverT := PartHoverAlpha(I);
      if LHoverT > 0.001 then
      begin
        D2D.FillRect(Rect(0, LY, ClientWidth, LY + FRowHeight), LHoverBg, 0.3 * LHoverT);
      end;
    end;

    { 행 구분선 }
    D2D.DrawHLine(0, ClientWidth, LY + FRowHeight - 1, LLineColor, 0.3);

    { 순번 }
    if LNumW > 0 then
    begin
      D2D.DrawTextRect(Rect(0, LY, LNumW, LY + FRowHeight),
        IntToStr(I + 1), taCenter, LKeyFg, 0.5, 0, True);
    end;

    { Key }
    D2D.DrawTextRect(Rect(LNumW + MulDiv(6, CurrentPPI, 96), LY, LNumW + FKeyWidth - MulDiv(4, CurrentPPI, 96), LY + FRowHeight),
      LItem.Key, taLeftJustify, LKeyFg, 1.0, 0, True);

    { Value (에디터가 없을 때만 텍스트 표시) }
    if not ((FEditRow = I) and FEditControl.Visible) then
      D2D.DrawTextRect(Rect(LNumW + FKeyWidth + MulDiv(6, CurrentPPI, 96), LY, ClientWidth - LScrollW, LY + FRowHeight),
        LItem.Value, taLeftJustify, LValueFg, 1.0, 0, True);

    { 키보드 커서 — 화살표가 옮기는 줄(FSelectedRow)을 점선으로 두른다.
      주의: Focused 일 때만 — 포커스가 없는데 점선이 남으면 되레 헷갈린다. }
    if LHasFocus and (I = FSelectedRow) then
    begin
      D2D.DrawFocusRect(Rect(1, LY + 1, ClientWidth - 1, LY + FRowHeight - 1), LValueFg, 0.55);
    end;
  end;

  D2D.PopClip;

  { 스크롤바 (필요시) — 다른 컨트롤과 모양이 같도록 공용 렌더러에 위임한다. }
  var LTotalH := FItems.Count * FRowHeight;
  var LViewH := ClientHeight - LHeaderH;
  if LTotalH > LViewH then
  begin
    var LState := Default(TScrollBarState);
    LState.Orientation := sboVertical;
    LState.Bounds      := Rect(ClientWidth - LScrollW, LHeaderH, ClientWidth, ClientHeight);
    LState.ContentSize := LTotalH;
    LState.ViewSize    := LViewH;
    LState.Offset      := FScrollPos;
    LState.PPI         := CurrentPPI;
    LState.Expanded    := FScrollHover;
    LState.ThumbHot    := FScrollHover;
    LState.Dragging    := False;
    LState.HotArrow    := sbpNone;
    LState.ShowArrows  := True;

    TScrollBarRenderer.Paint(D2D, LState);
  end;
end;

{$ENDREGION}

{$REGION 'TValueListEditor UIA'}
function TValueListEditor.UIARole: TUIARole;
begin
  // 키-값 2열 그리드로 노출.
  Result := urDataGrid;
end;

function TValueListEditor.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TValueListEditor.UIAValue: string;
begin
  // 그리드 자체는 단일 Value 를 갖지 않는다.
  Result := '';
end;

function TValueListEditor.UIAPatterns: TUIAPatterns;
begin
  // 행 선택(UIAElementSelect+Selected 필드)이 이미 구현되어 있으므로 upSelection 도 광고.
  Result := [upGrid, upSelection];
end;

function TValueListEditor.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TValueListEditor.UIAInvoke;
begin
  // 그리드 루트는 Invoke 대상 아님(no-op).
end;

function TValueListEditor.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TValueListEditor.UIAToggle;
begin
  // no-op.
end;

function TValueListEditor.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TValueListEditor.UIASetValue(const AValue: string);
begin
  // no-op.
end;

function TValueListEditor.UIAElements: TUIAElements;
var
  LList: TList<TUIAElement>;
  LHeaderH: Integer;
  LScrollW: Integer;
begin
  // 프로바이더가 메인 스레드에서 호출한다(VCL 접근 안전). 값복사 스냅샷을 반환한다.
  // 각 행을 두 개의 셀(col0=키, col1=값)로 노출한다.
  Result := nil;
  if FItems.Count = 0 then
  begin
    Exit;
  end;

  LHeaderH := MulDiv(HEADER_H_BASE, CurrentPPI, 96);
  LScrollW := TScrollBarRenderer.BarThickness(CurrentPPI);

  LList := TList<TUIAElement>.Create;
  try
    for var I := 0 to FItems.Count - 1 do
    begin
      var LY := LHeaderH + I * FRowHeight - FScrollPos;
      var LItem := FItems[I];

      // col 0 — 키 셀. 순번 열이 켜져 있으면 그만큼 오른쪽에서 시작한다(화면 좌표와 일치시킨다).
      var LKeyRect := Rect(NumWidth, LY, NumWidth + FKeyWidth, LY + FRowHeight);
      var LKeyTL := ClientToScreen(LKeyRect.TopLeft);
      var LKeyBR := ClientToScreen(LKeyRect.BottomRight);

      var LKeyCell := Default(TUIAElement);
      LKeyCell.Id := I * 2;
      LKeyCell.Role := urCell;
      LKeyCell.Name := LItem.Key;
      LKeyCell.Value := '';
      LKeyCell.Bounds := TRect.Create(LKeyTL.X, LKeyTL.Y, LKeyBR.X, LKeyBR.Y);
      LKeyCell.Patterns := [upGridItem, upSelectionItem];
      LKeyCell.Row := I;
      LKeyCell.Col := 0;
      LKeyCell.Selected := (I = FSelectedRow);
      LKeyCell.Enabled := True;
      LKeyCell.Level := -1;
      LKeyCell.ParentId := -1;
      LList.Add(LKeyCell);

      // col 1 — 값 셀.
      var LValRect := Rect(NumWidth + FKeyWidth, LY, ClientWidth - LScrollW, LY + FRowHeight);
      var LValTL := ClientToScreen(LValRect.TopLeft);
      var LValBR := ClientToScreen(LValRect.BottomRight);

      var LValCell := Default(TUIAElement);
      LValCell.Id := I * 2 + 1;
      LValCell.Role := urCell;
      LValCell.Name := LItem.Value;
      LValCell.Value := LItem.Value;
      LValCell.Bounds := TRect.Create(LValTL.X, LValTL.Y, LValBR.X, LValBR.Y);
      { 값 셀은 쓰기 가능하다 — 프래그먼트가 Editable=True 인 요소에 한해
        IAccessibleEditable.UIAElementSetValue 로 위임한다(인라인 편집기 커밋과 같은 경로). }
      LValCell.Editable := Enabled;
      LValCell.Patterns := [upGridItem, upSelectionItem, upValue];
      LValCell.Row := I;
      LValCell.Col := 1;
      LValCell.Selected := (I = FSelectedRow);
      LValCell.Enabled := True;
      LValCell.Level := -1;
      LValCell.ParentId := -1;
      LList.Add(LValCell);
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TValueListEditor.UIAElementInvoke(const AId: Integer);
begin
  // 셀 자체 Invoke 대상 아님(no-op) — 선택은 UIAElementSelect.
end;

procedure TValueListEditor.UIAElementSelect(const AId: Integer);
begin
  // 셀 Id → 행 인덱스(Id div 2). 해당 행을 선택한다.
  var LRow := AId div 2;
  if (LRow < 0) or (LRow >= FItems.Count) then
  begin
    Exit;
  end;

  SelectedRow := LRow;
  Invalidate;
end;

procedure TValueListEditor.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 셀은 확장/축소 개념 없음(no-op).
end;

function TValueListEditor.UIASelected: Boolean;
begin
  // 그리드 루트는 선택 항목형 컨트롤 아님.
  Result := False;
end;

procedure TValueListEditor.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TValueListEditor.UIAElementToggle(const AId: Integer);
begin
  // 셀은 체크 토글 개념 없음(no-op).
end;

function TValueListEditor.UIARange: TUIARange;
begin
  // RangeValue 패턴 미지원 — 기본값 반환.
  Result := Default(TUIARange);
end;

procedure TValueListEditor.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TValueListEditor.UIAExpanded: Boolean;
begin
  // ExpandCollapse 패턴 미지원.
  Result := False;
end;

procedure TValueListEditor.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

initialization
  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TValueListEditor]);

end.
