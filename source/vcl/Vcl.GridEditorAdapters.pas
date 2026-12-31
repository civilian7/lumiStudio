/// <summary>
///   Collection of adapters that let existing platform edit controls be used as grid cell editors.
/// </summary>
/// <remarks>
///   Warning: just putting this unit in <c>uses</c> registers the names below in <see cref="TGridEditors"/>
///   (registration happens in <c>initialization</c>). After that, writing only the name in a column, as in
///   <c>Columns[N].EditorName := 'color'</c>, is enough.
///
///   <para>Registered names</para>
///   <list>
///     <item><c>color</c> - <c>TColorButton</c>. The cell value is in <c>ColorToString</c> format
///       (<c>clRed</c> or <c>$00RRGGBB</c>)</item>
///     <item><c>font</c> - <c>TFontComboBox</c>. The cell value is the font name</item>
///     <item><c>fontsize</c> - <c>TFontSizeComboBox</c>. The cell value is the size (number)</item>
///     <item><c>number</c> - <c>TNumberEdit</c>. The cell value is locale independent number text
///       (<c>1234.5</c>)</item>
///   </list>
///
///   <para>Warning: to make a new editor yourself, make a control implementing <see cref="IGridInplaceEditor"/> and
///   add it with <c>TGridEditors.Register</c>. The adapters of this unit are the models - each is around 40 lines.
///   To tell the grid about ending the edit (Enter, Esc, focus leaving), also implement
///   <see cref="IGridEditorHostAware"/> (without it, it closes only when another cell is pressed).</para>
///
///   <para>Warning: not here: file and folder selection (keeping the edit state while showing a modal dialog needs
///   separate handling) and star rating and tags (each is in the <c>FBControls.Widgets</c> package and cannot be
///   referenced from <c>FBControls.Grid</c> where this unit is). If needed, register them on the app side the same
///   way.</para>
/// </remarks>
unit Vcl.GridEditorAdapters;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Types,
  System.UITypes,
  Vcl.WinControls,
  Vcl.ColorButton,
  Vcl.ComboBox,
  Vcl.FontComboBox,
  Vcl.Grid,
  Vcl.NumberEdit,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>Color cell editor - editing the cell shows a color palette.</summary>
  /// <remarks>The cell value is in <c>ColorToString</c> format. An unreadable value starts as black.</remarks>
  TGridColorInplaceEdit = class(TColorButton, IGridInplaceEditor, IGridEditorHostAware)
  private
    FHost: IGridEditorHost;
    /// <summary>True while the palette popup is up. <see cref="DoClick"/> sets it.</summary>
    /// <remarks>Warning: <c>ShowPalette</c> runs its own tracking loop and does not return meanwhile —
    ///   focus moves to the popup during that time, so without this flag the grid closes the edit and
    ///   the popup disappears before a color can be picked.</remarks>
    FInPalette: Boolean;
  protected
    procedure DoClick; override;
    procedure DoExit; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>Stores the grid host to notify of edit commit and cancel.</summary>
    procedure SetEditorHost(const AHost: IGridEditorHost);

    /// <summary>Reads the cell string as a color, shows a button at the cell and focuses it. Starts with black if it cannot be read.</summary>
    procedure Activate(const ACellRect: TRect; const AContext: TInplaceEditContext;
      const AText: string);
    /// <summary>The palette opens when the user presses the button.</summary>
    procedure PostActivate;
    /// <summary>Returns the current color in <c>ColorToString</c> form and always sets <c>AAccepted</c> to True.</summary>
    function  GetValue(out AAccepted: Boolean): string;
    /// <summary>Hides the color button shown over the cell.</summary>
    procedure Deactivate;
    /// <summary>Returns True while the color palette is open so the grid keeps the edit.</summary>
    function  IsModalActive: Boolean;
  end;

  /// <summary>Font name cell editor.</summary>
  TGridFontInplaceEdit = class(TFontComboBox, IGridInplaceEditor, IGridEditorHostAware)
  private
    FHost: IGridEditorHost;
  protected
    procedure DoExit; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>Stores the grid host to notify of edit commit and cancel.</summary>
    procedure SetEditorHost(const AHost: IGridEditorHost);

    /// <summary>Sets the cell string as the font name, shows a combo box at the cell and focuses it.</summary>
    procedure Activate(const ACellRect: TRect; const AContext: TInplaceEditContext;
      const AText: string);
    /// <summary>Leaves the state of the font combo box as it is right after activation.</summary>
    procedure PostActivate;
    /// <summary>Returns the font name entered in the combo box and always sets <c>AAccepted</c> to True.</summary>
    function  GetValue(out AAccepted: Boolean): string;
    /// <summary>Hides the font combo box shown over the cell.</summary>
    procedure Deactivate;
    /// <summary>Returns True while the font list is open so the grid keeps the edit.</summary>
    function  IsModalActive: Boolean;
  end;

  /// <summary>Font size cell editor.</summary>
  TGridFontSizeInplaceEdit = class(TFontSizeComboBox, IGridInplaceEditor, IGridEditorHostAware)
  private
    FHost: IGridEditorHost;
  protected
    procedure DoExit; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>Stores the grid host to notify of edit commit and cancel.</summary>
    procedure SetEditorHost(const AHost: IGridEditorHost);

    /// <summary>Reads the cell string as a number to set the font size, shows a combo box at the cell and focuses it. Starts with 10 if it cannot be read.</summary>
    procedure Activate(const ACellRect: TRect; const AContext: TInplaceEditContext;
      const AText: string);
    /// <summary>Leaves the state of the font size combo box as it is right after activation.</summary>
    procedure PostActivate;
    /// <summary>Returns the font size as a number string and always sets <c>AAccepted</c> to True. Integer sizes get no decimal point.</summary>
    function  GetValue(out AAccepted: Boolean): string;
    /// <summary>Hides the font size combo box shown over the cell.</summary>
    procedure Deactivate;
    /// <summary>Returns True while the font size list is open so the grid keeps the edit.</summary>
    function  IsModalActive: Boolean;
  end;

  /// <summary>Number cell editor: adds commas while you type, accepts expressions such as <c>=1200*3</c>, and opens a calculator with F4.</summary>
  /// <remarks>
  ///   Decimal places and commas follow the column's <c>DisplayFormat</c> (<c>#,##0.00</c> means two places). If it is
  ///   empty, the number of places is not limited. The value is handled as <c>TDecimal</c>, so long numbers stay intact.
  ///   <para>Warning: the column's <c>MinValue</c>/<c>MaxValue</c> are not looked at; they belong to the spin editor. Check the range in the grid's <c>OnValidateEdit</c>.</para>
  ///   <para>A cell that cannot be read as a number opens as an empty box, and the cell stays as it is if you close without touching it.</para>
  /// </remarks>
  TGridNumberInplaceEdit = class(TNumberEdit, IGridInplaceEditor, IGridEditorHostAware)
  private
    FHost: IGridEditorHost;
    procedure UseFormat(const AFormat: string);
  protected
    procedure DoExit; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>Stores the grid host to notify of edit commit.</summary>
    procedure SetEditorHost(const AHost: IGridEditorHost);

    /// <summary>Puts the cell's number into the box, selects all, shows it at the cell and focuses it.</summary>
    procedure Activate(const ACellRect: TRect; const AContext: TInplaceEditContext;
      const AText: string);
    /// <summary>The calculator opens with F4 or Alt+Down.</summary>
    procedure PostActivate;
    /// <summary>Returns locale-independent number text. An empty box gives an empty string. <c>AAccepted</c> is False if the typed expression was wrong.</summary>
    function  GetValue(out AAccepted: Boolean): string;
    /// <summary>Hides the number box shown over the cell.</summary>
    procedure Deactivate;
    /// <summary>Returns True while the calculator is open so the grid keeps the edit.</summary>
    function  IsModalActive: Boolean;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  System.Decimals,
  Winapi.Windows,
  Vcl.Controls,
  Vcl.Edit;
{$ENDREGION}

{ 셀 문자열을 색으로 읽는다. 읽을 수 없으면 ADefault.
  주의: StringToColor 는 알 수 없는 문자열에서 예외를 던진다 — 셀에는 사용자가 무엇이든
  넣을 수 있으므로 반드시 감싼다. }
function GridCellToColor(const AText: string; ADefault: TColor): TColor;
begin
  Result := ADefault;
  if Trim(AText) = '' then
  begin
    Exit;
  end;

  try
    Result := StringToColor(Trim(AText));
  except
    on E: EConvertError do
    begin
      { 색으로 읽을 수 없는 값 — 기본색으로 시작한다(사용자 입력이라 예외가 정상 경로다). }
      Result := ADefault;
    end;
  end;
end;

{$REGION 'TGridColorInplaceEdit'}

constructor TGridColorInplaceEdit.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  { 셀 안에 들어가는 편집기 — 만들어 두고 Activate 에서 보인다. Parent 를 가장 먼저. }
  if AOwner is TWinControl then
  begin
    Parent := TWinControl(AOwner);
  end;

  Visible := False;
  ShowText := True;
end;

procedure TGridColorInplaceEdit.SetEditorHost(const AHost: IGridEditorHost);
begin
  FHost := AHost;
end;

procedure TGridColorInplaceEdit.Activate(const ACellRect: TRect;
  const AContext: TInplaceEditContext; const AText: string);
begin
  Color := GridCellToColor(AText, clBlack);

  SetBounds(ACellRect.Left, ACellRect.Top, ACellRect.Width + 1, ACellRect.Height + 1);
  Visible := True;
  SetFocus;
end;

procedure TGridColorInplaceEdit.PostActivate;
begin
  { 팔레트를 자동으로 띄우지 않는다 — 셀에 들어오기만 해도 팝업이 뜨면 방향키로 셀을
    지나갈 수 없다. 사용자가 한 번 더 누르면 DoClick 이 띄운다. }
end;

function TGridColorInplaceEdit.GetValue(out AAccepted: Boolean): string;
begin
  AAccepted := True;
  Result := ColorToString(Color);
end;

procedure TGridColorInplaceEdit.Deactivate;
begin
  Visible := False;
end;

function TGridColorInplaceEdit.IsModalActive: Boolean;
begin
  Result := FInPalette;
end;

procedure TGridColorInplaceEdit.DoClick;
begin
  { inherited 가 ShowPalette 의 추적 루프를 돌린다 — 그동안 IsModalActive 가 True 여야
    그리드가 편집을 닫지 않는다. }
  FInPalette := True;
  try
    inherited;
  finally
    FInPalette := False;
  end;

  { 색을 고르고 팝업이 닫혔다 — 그 값으로 확정한다. }
  if Assigned(FHost) then
  begin
    FHost.EditorCommit;
  end;
end;

procedure TGridColorInplaceEdit.DoExit;
begin
  inherited;

  if not FInPalette and Assigned(FHost) then
  begin
    FHost.EditorCommit;
  end;
end;

procedure TGridColorInplaceEdit.KeyDown(var Key: Word; Shift: TShiftState);
begin
  if FInPalette then
  begin
    inherited;
    Exit;
  end;

  if (Key = VK_RETURN) and Assigned(FHost) then
  begin
    Key := 0;
    FHost.EditorCommit;
    Exit;
  end;

  if (Key = VK_ESCAPE) and Assigned(FHost) then
  begin
    Key := 0;
    FHost.EditorCancel;
    Exit;
  end;

  inherited;
end;

{$ENDREGION}

{$REGION 'TGridFontInplaceEdit'}

constructor TGridFontInplaceEdit.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  if AOwner is TWinControl then
  begin
    Parent := TWinControl(AOwner);
  end;

  Visible := False;
  Standalone := False;        // 테두리 없음 + 좁은 패딩 — 기본 편집기와 같은 모양
  ShowClearButton := False;   // 셀에서 X 버튼은 자리만 차지한다
end;

procedure TGridFontInplaceEdit.SetEditorHost(const AHost: IGridEditorHost);
begin
  FHost := AHost;
end;

procedure TGridFontInplaceEdit.Activate(const ACellRect: TRect;
  const AContext: TInplaceEditContext; const AText: string);
begin
  SelectedFont := AText;

  SetBounds(ACellRect.Left, ACellRect.Top, ACellRect.Width + 1, ACellRect.Height + 1);
  Visible := True;
  SetFocus;
end;

procedure TGridFontInplaceEdit.PostActivate;
begin
end;

function TGridFontInplaceEdit.GetValue(out AAccepted: Boolean): string;
begin
  AAccepted := True;
  Result := SelectedFont;
end;

procedure TGridFontInplaceEdit.Deactivate;
begin
  Visible := False;
end;

function TGridFontInplaceEdit.IsModalActive: Boolean;
begin
  { 목록이 떠 있는 동안은 포커스도 Enter/Esc 도 목록의 것이다. }
  Result := IsDropdownOpen;
end;

procedure TGridFontInplaceEdit.DoExit;
begin
  inherited;

  if not IsDropdownOpen and Assigned(FHost) then
  begin
    FHost.EditorCommit;
  end;
end;

procedure TGridFontInplaceEdit.KeyDown(var Key: Word; Shift: TShiftState);
begin
  { 드롭다운이 열려 있으면 Enter/Esc 는 목록의 것이다 — 가로채지 않는다. }
  if IsDropdownOpen then
  begin
    inherited;
    Exit;
  end;

  if (Key = VK_RETURN) and Assigned(FHost) then
  begin
    Key := 0;
    FHost.EditorCommit;
    Exit;
  end;

  if (Key = VK_ESCAPE) and Assigned(FHost) then
  begin
    Key := 0;
    FHost.EditorCancel;
    Exit;
  end;

  inherited;
end;

{$ENDREGION}

{$REGION 'TGridFontSizeInplaceEdit'}

constructor TGridFontSizeInplaceEdit.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  if AOwner is TWinControl then
  begin
    Parent := TWinControl(AOwner);
  end;

  Visible := False;
  Standalone := False;
  ShowClearButton := False;
end;

procedure TGridFontSizeInplaceEdit.SetEditorHost(const AHost: IGridEditorHost);
begin
  FHost := AHost;
end;

procedure TGridFontSizeInplaceEdit.Activate(const ACellRect: TRect;
  const AContext: TInplaceEditContext; const AText: string);
begin
  { 주의: 셀 값은 로캘과 무관하게 점(.)으로 읽고 쓴다 — 로캘을 따르면 쉼표 로캘에서 「10.5」 가 10 으로 열리고
    12.5 가 「12,5」 로 저장되어 다른 로캘·다른 앱이 잘못 읽는다. 사람이 쳐 넣은 쉼표 값도 받는다. }
  var LSize: Double;
  if not TryStrToFloat(Trim(AText), LSize, TFormatSettings.Invariant) and
     not TryStrToFloat(Trim(AText), LSize) then
  begin
    LSize := 10;
  end;
  SelectedSize := LSize;

  SetBounds(ACellRect.Left, ACellRect.Top, ACellRect.Width + 1, ACellRect.Height + 1);
  Visible := True;
  SetFocus;
end;

procedure TGridFontSizeInplaceEdit.PostActivate;
begin
end;

function TGridFontSizeInplaceEdit.GetValue(out AAccepted: Boolean): string;
begin
  AAccepted := True;

  { 정수 크기는 소수점을 붙이지 않는다 — 셀에 '10' 이 아니라 '10.0' 이 남으면 눈에 띈다. }
  if SameValue(SelectedSize, Int(SelectedSize)) then
  begin
    Result := IntToStr(Trunc(SelectedSize));
  end
  else
  begin
    Result := FloatToStr(SelectedSize, TFormatSettings.Invariant);
  end;
end;

procedure TGridFontSizeInplaceEdit.Deactivate;
begin
  Visible := False;
end;

function TGridFontSizeInplaceEdit.IsModalActive: Boolean;
begin
  Result := IsDropdownOpen;
end;

procedure TGridFontSizeInplaceEdit.DoExit;
begin
  inherited;

  if not IsDropdownOpen and Assigned(FHost) then
  begin
    FHost.EditorCommit;
  end;
end;

procedure TGridFontSizeInplaceEdit.KeyDown(var Key: Word; Shift: TShiftState);
begin
  if IsDropdownOpen then
  begin
    inherited;
    Exit;
  end;

  if (Key = VK_RETURN) and Assigned(FHost) then
  begin
    Key := 0;
    FHost.EditorCommit;
    Exit;
  end;

  if (Key = VK_ESCAPE) and Assigned(FHost) then
  begin
    Key := 0;
    FHost.EditorCancel;
    Exit;
  end;

  inherited;
end;

{$ENDREGION}

{$REGION 'TGridNumberInplaceEdit'}

constructor TGridNumberInplaceEdit.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  if AOwner is TWinControl then
  begin
    Parent := TWinControl(AOwner);
  end;

  Visible := False;
  Standalone := False;
  ShowClearButton := False;
  ShowCalculator := False;    // 단추만 없다 — F4 와 Alt+아래로 열린다
  NumberKind := nkDecimal;
  { Enter·Esc 가 폼의 기본·취소 단추로 가지 않게 한다 }
  SpecialKeys := [eskReturn, eskEscape];
end;

procedure TGridNumberInplaceEdit.SetEditorHost(const AHost: IGridEditorHost);
begin
  FHost := AHost;
end;

procedure TGridNumberInplaceEdit.UseFormat(const AFormat: string);
begin
  { 양수의 서식만 본다 }
  var LFormat := AFormat;
  var LEnd := LFormat.IndexOf(';');
  if LEnd >= 0 then
  begin
    LFormat := LFormat.Substring(0, LEnd);
  end;

  ThousandSeparator := (LFormat = '') or LFormat.Contains(',');

  { % 는 값과 보이는 수가 다르다 — 자릿수를 옮겨 올 수 없다 }
  if (LFormat.IndexOfAny(['0', '#']) < 0) or LFormat.Contains('%') then
  begin
    DecimalPlaces := -1;

    Exit;
  end;

  var LPlaces := 0;
  var LPad := True;
  var LPoint := LFormat.IndexOf('.');
  if LPoint >= 0 then
  begin
    for var LChar in LFormat.Substring(LPoint + 1) do
    begin
      if not CharInSet(LChar, ['0', '#']) then
      begin
        Break;
      end;

      Inc(LPlaces);
      LPad := LPad and (LChar = '0');
    end;
  end;

  DecimalPlaces := LPlaces;
  PadDecimals := LPad;
end;

procedure TGridNumberInplaceEdit.Activate(const ACellRect: TRect;
  const AContext: TInplaceEditContext; const AText: string);
begin
  if Parent is TCustomControl then
  begin
    Font.Assign(TCustomControl(Parent).Font);
    BaseFontSize := Font.Size;   // 그리드의 글꼴을 기준으로 다시 삼는다
  end;

  Alignment := AContext.Alignment;
  Increment := AContext.Increment;
  Clear;
  UseFormat(Trim(AContext.DisplayFormat));

  { 셀의 숫자는 로캘과 무관하게 적힌다. 사람의 표기로 적어 둔 셀(1.234,5)도 읽는다. }
  var LValue: TDecimal;
  if (Trim(AText) <> '') and (TDecimal.TryParse(Trim(AText), LValue) or ReadText(AText, LValue)) then
  begin
    Value := LValue;
  end;

  ErrorText := '';
  SetBounds(ACellRect.Left, ACellRect.Top, ACellRect.Width + 1, ACellRect.Height + 1);
  SelectAll;
  Visible := True;
  SetFocus;
end;

procedure TGridNumberInplaceEdit.PostActivate;
begin
end;

function TGridNumberInplaceEdit.GetValue(out AAccepted: Boolean): string;
begin
  AAccepted := FinishTyped(False);
  Result := ValueText;
end;

procedure TGridNumberInplaceEdit.Deactivate;
begin
  Visible := False;
end;

function TGridNumberInplaceEdit.IsModalActive: Boolean;
begin
  Result := CalculatorOpen;
end;

procedure TGridNumberInplaceEdit.DoExit;
begin
  inherited;

  if not CalculatorOpen and Assigned(FHost) then
  begin
    FHost.EditorCommit;
  end;
end;

procedure TGridNumberInplaceEdit.KeyDown(var Key: Word; Shift: TShiftState);
begin
  { 글자 칸과 같다: Enter 는 확정하고 다음 칸, Esc 는 취소, 화살표는 확정하고 윗줄·아랫줄. Tab 은 그리드가 건
    OnKeyDown 으로 간다. }
  var LForGrid := (Key = VK_RETURN) or (Key = VK_ESCAPE) or
    (((Key = VK_UP) or (Key = VK_DOWN)) and ([ssCtrl, ssAlt] * Shift = []));
  if LForGrid and not CalculatorOpen and (Parent is TCustomGrid) and
    TCustomGrid(Parent).TakesChildKey(Self, Key, Shift) then
  begin
    Key := 0;

    Exit;
  end;

  inherited;
end;

{$ENDREGION}

initialization
  TGridEditors.Register('color',
    function(AOwner: TWinControl): IGridInplaceEditor
    begin
      Result := TGridColorInplaceEdit.Create(AOwner);
    end);

  TGridEditors.Register('font',
    function(AOwner: TWinControl): IGridInplaceEditor
    begin
      Result := TGridFontInplaceEdit.Create(AOwner);
    end);

  TGridEditors.Register('fontsize',
    function(AOwner: TWinControl): IGridInplaceEditor
    begin
      Result := TGridFontSizeInplaceEdit.Create(AOwner);
    end);

  TGridEditors.Register('number',
    function(AOwner: TWinControl): IGridInplaceEditor
    begin
      Result := TGridNumberInplaceEdit.Create(AOwner);
    end);

end.
