unit Vcl.TextEditor.CodeFolding.Hint.Form;

{$I Vcl.TextEditor.Defines.inc}

interface

uses
  Winapi.Messages, Winapi.Windows, System.Classes, System.Types, System.UITypes, Vcl.WinControls, Vcl.WinForms, Vcl.Graphics,
  Vcl.TextEditor.PopupWindow,
  Vcl.Direct2D;   { TD2DCanvas: screen drawing is unified on D2D (GDI removed) }

type
  TTextEditorCodeFoldingHintForm = class(TTextEditorPopupWindow)
  strict private
    FBackgroundColor: TColor;
    { Warning: where the GDI buffer was removed. It used to draw on a TBitmap canvas with <c>ExtTextOut</c>,
      <c>Rectangle</c> and <c>TextOut</c> and copy the whole thing: within the same app only this hint had
      different glyph shapes, and lines with characters missing from the code font (emoji and so on) came out as
      tofu (□).
      Warning: measuring is done with this canvas too: if measuring and drawing differ, the window width drifts
      from the text. }
    FD2D: TD2DCanvas;
    FBorderColor: TColor;
    FEffectiveItemHeight: Integer;
    FFont: TFont;
    FFontHeight: Integer;
    FFormWidth: Integer;
    FHeightBuffer: Integer;
    FItemHeight: Integer;
    FItemList: TStrings;
    FMargin: Integer;
    FVisibleLines: Integer;
    procedure AdjustMetrics;
    procedure FontChange(ASender: TObject);
    procedure RecalculateItemHeight;
    procedure SetFont(const AValue: TFont);
    procedure SetItemHeight(const AValue: Integer);
    procedure SetItemList(const AValue: TStrings);
    procedure WMEraseBackgrnd(var AMessage: TMessage); message WM_ERASEBKGND;
    procedure WMGetDlgCode(var AMessage: TWMGetDlgCode); message WM_GETDLGCODE;
  protected
    procedure CreateParams(var AParams: TCreateParams); override;
    procedure DoKeyPressW(AKey: Char);
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure KeyPressW(var AKey: Char); virtual;
    procedure Paint; override;
    { Moves the hint font to the D2D canvas: measuring and drawing use the same values. }
    procedure SyncFont;
  public
    constructor Create(AOwner: TComponent); overload; override;
    destructor Destroy; override;
    procedure Execute(const X, Y: Integer);
    property BackgroundColor: TColor read FBackgroundColor write FBackgroundColor default TColors.SysWindow;
    property BorderColor: TColor read FBorderColor write FBorderColor default TColors.SysBtnFace;
    property Font: TFont read FFont write SetFont;
    property FormWidth: Integer read FFormWidth write FFormWidth; { Don't use the width because it triggers resizing }
    property ItemHeight: Integer read FItemHeight write SetItemHeight default 0;
    property ItemList: TStrings read FItemList write SetItemList;
    property Margin: Integer read FMargin write FMargin default 2;
    property VisibleLines: Integer read FVisibleLines write FVisibleLines;
  end;

implementation

uses
  System.SysUtils, Vcl.TextEditor, Vcl.TextEditor.Consts, Vcl.TextEditor.KeyCommands, Vcl.TextEditor.PaintHelper, Vcl.TextEditor.Utils
{$IFDEF ALPHASKINS}
  , sSkinProvider
{$ENDIF};

constructor TTextEditorCodeFoldingHintForm.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  ControlStyle := ControlStyle + [csNoDesignVisible, csReplicatable];

  if not (csDesigning in ComponentState) then
    ControlStyle := ControlStyle + [csAcceptsControls];

  FD2D := TD2DCanvas.Create;

  FItemList := TStringList.Create;

  FFont := TFont.Create;
  FFont.Name := 'Courier New';
  FFont.Size := 8;

  FBackgroundColor := TColors.SysWindow;
  FBorderColor := TColors.SysBtnFace;

  Visible := False;
  Color := FBackgroundColor;

  FItemHeight := 0;
  FMargin := 2;
  FEffectiveItemHeight := 0;
  RecalculateItemHeight;

  FHeightBuffer := 0;
  FFont.OnChange := FontChange;
{$IFDEF ALPHASKINS}
  with TsSkinProvider.Create(Self) do
  if SkinData.Skinned then
  begin
    DrawNonClientArea := False;
    DrawClientArea := False;
  end;
{$ENDIF}
end;

destructor TTextEditorCodeFoldingHintForm.Destroy;
begin
  FD2D.Free;
  FItemList.Free;
  FFont.Free;

  inherited Destroy;
end;

procedure TTextEditorCodeFoldingHintForm.CreateParams(var AParams: TCreateParams);
begin
  inherited CreateParams(AParams);

  with AParams do
  if ((Win32Platform and VER_PLATFORM_WIN32_NT) <> 0) and (Win32MajorVersion > 4) and (Win32MinorVersion > 0) then
    WindowClass.Style := WindowClass.Style or CS_DROPSHADOW;
end;

procedure TTextEditorCodeFoldingHintForm.KeyDown(var AKey: Word; AShift: TShiftState);
var
  LData: Pointer;
  LChar: Char;
  LEditorCommand: TTextEditorCommand;
begin
  with Owner as TCustomTextEditor do
  begin
    LData := nil;
    LChar := TControlCharacters.Null;
    LEditorCommand := TranslateKeyCode(AKey, AShift);

    CommandProcessor(LEditorCommand, LChar, LData);
  end;

  Invalidate;
end;

procedure TTextEditorCodeFoldingHintForm.DoKeyPressW(AKey: Char);
begin
  if AKey <> TControlCharacters.Null then
    KeyPressW(AKey);
end;

procedure TTextEditorCodeFoldingHintForm.KeyPressW(var AKey: Char);
begin
  if Assigned(OnKeyPress) then
    OnKeyPress(Self, AKey);

  Invalidate;
end;

procedure TTextEditorCodeFoldingHintForm.Paint;
begin
  { 열지 못하면 아무것도 그리지 않고 물러난다 — 반쯤 그린 화면을 남기지 않는다. }
  if not FD2D.BeginDraw(Canvas, ClientRect) then
  begin
    Exit;
  end;

  try
    SyncFont;

    FD2D.FillRect(ClientRect, FBackgroundColor);
    FD2D.DrawRect(ClientRect, FBorderColor);

    for var LIndex := 0 to FItemList.Count - 1 do
    begin
      FD2D.DrawText(FItemList[LIndex], FMargin + 1,
        FEffectiveItemHeight * LIndex + FMargin, FFont.Color);
    end;
  finally
    FD2D.EndDraw;
  end;
end;

procedure TTextEditorCodeFoldingHintForm.SyncFont;
begin
  { 주의: 부모 없이 뜨는 창이라 제 CurrentPPI 를 믿을 수 없다 — <b>편집기의</b> 배율을 쓴다. }
  if Owner is TControl then
  begin
    FD2D.PPI := TControl(Owner).CurrentPPI;
  end;

  FD2D.SetFont(FFont.Name, FFont.Size, fsBold in FFont.Style, fsItalic in FFont.Style);
end;

procedure TTextEditorCodeFoldingHintForm.SetItemList(const AValue: TStrings);
begin
  FItemList.Assign(AValue);
end;

procedure TTextEditorCodeFoldingHintForm.SetItemHeight(const AValue: Integer);
begin
  if FItemHeight <> AValue then
  begin
    FItemHeight := AValue;

    RecalculateItemHeight;
  end;
end;

procedure TTextEditorCodeFoldingHintForm.RecalculateItemHeight;
begin
  SyncFont;
  FFontHeight := FD2D.TextHeight('X');
  if FItemHeight > 0 then
  begin
    FEffectiveItemHeight := FItemHeight;
  end
  else
  begin
    FEffectiveItemHeight := FFontHeight;
  end;
end;

procedure TTextEditorCodeFoldingHintForm.WMEraseBackgrnd(var AMessage: TMessage);
begin
  AMessage.Result := 1;
end;

procedure TTextEditorCodeFoldingHintForm.WMGetDlgCode(var AMessage: TWMGetDlgCode);
begin
  inherited;

  AMessage.Result := AMessage.Result or DLGC_WANTTAB;
end;

procedure TTextEditorCodeFoldingHintForm.SetFont(const AValue: TFont);
begin
  FFont.Assign(AValue);

  RecalculateItemHeight;
  AdjustMetrics;
end;

procedure TTextEditorCodeFoldingHintForm.FontChange(ASender: TObject); //FI:O804 Method parameter is declared but never used
begin
  RecalculateItemHeight;
  AdjustMetrics;
end;

procedure TTextEditorCodeFoldingHintForm.Execute(const X, Y: Integer);

  // 예전엔 이름과 달리 전체 데스크톱 크기를 돌려줘, 다중 모니터에서 잘못 배치되고
  // 작업 표시줄에 가려질 수 있었다. 실제 모니터 작업 영역을 쓴다.
  function WorkArea: TRect;
  begin
    Result := WorkAreaForPoint(Point(X, Y));
  end;

  procedure RecalculateFormPlacement;
  var
    LX, LY: Integer;
    LWidth: Integer;
    LBorderWidth: Integer;
    LHeight: Integer;
    LNewWidth: Integer;
  begin
    LX := X;
    LY := Y;
    LWidth := 0;
    LBorderWidth := 2;
    LHeight := FEffectiveItemHeight * ItemList.Count + LBorderWidth + 2 * Margin;

    SyncFont;

    for var LIndex := 0 to ItemList.Count - 1 do
    begin
      LNewWidth := FD2D.TextWidth(ItemList[LIndex]);

      if LNewWidth > LWidth then
        LWidth := LNewWidth;
    end;

    Inc(LWidth, 2 * Margin + LBorderWidth + 4);

    var LWorkArea := WorkArea;

    if LX + LWidth > LWorkArea.Right then
    begin
      LX := LWorkArea.Right - LWidth - 5;

      if LX < LWorkArea.Left then
        LX := LWorkArea.Left;
    end;

    if LY + LHeight > LWorkArea.Bottom then
    begin
      LY := LY - LHeight - (Owner as TCustomTextEditor).LineHeight - 2;

      if LY < LWorkArea.Top then
        LY := LWorkArea.Top;
    end;

    Width := LWidth;
    Height := LHeight;

    SetWindowPos(Handle, HWND_TOP, LX, LY, 0, 0, SWP_NOACTIVATE or SWP_SHOWWINDOW or SWP_NOSIZE);
  end;

begin
  RecalculateFormPlacement;
  AdjustMetrics;

  Visible := True;
end;

procedure TTextEditorCodeFoldingHintForm.AdjustMetrics;
begin
  { D2D 캔버스는 페인트마다 DC 에 붙으므로 미리 크기를 잡아 둘 버퍼가 없다.
    주의: 비어 있어도 남겨 둔다 — 부르는 자리가 여럿이고, 나중에 다시 할 일이 생길 수 있다. }
end;

end.
