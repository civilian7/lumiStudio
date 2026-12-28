unit Launcher.Prompt;

{ The windows of an update, for an application with a VCL main form: a chip that shows there is a new version, the card
  with what is new in it, the download, and when to put it in place. The chip with the program's name and version, for
  a title bar, is TProgramChip (Launcher.Chip).

    Chip := TUpdateChip.Create(Self);      // where the application likes it; it hides itself
    WatchForUpdate(Settings.CheckUpdates); // when the main form is shown
    AskForUpdate;                          // the command of the menu }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.ExtCtrls,
  Launcher.Client;
{$ENDREGION}

type
  { visible only while there is a new version that the user has not skipped. A click opens its card }
  TUpdateChip = class(TCustomControl)
  private
    FTimer: TTimer;
    FPhase: Integer;
    FOnChange: TNotifyEvent;
    procedure ShowProgress(Sender: TObject);
    procedure ShowState;
  protected
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure Click; override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { it was shown or hidden, or has another width }
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

{ tells what became of the last update, and with ACheck looks for a new version now and every hour: then the chips
  appear }
procedure WatchForUpdate(ACheck: Boolean = True);
{ the user has changed the setting }
procedure CheckRegularly(AOn: Boolean);
{ the user asks: the answer is always shown }
procedure AskForUpdate;
{ the new version there is and the user has not skipped, '' for none: for an application that shows it its own way }
function UpdateVersion: string;
{ AListener is told as OnUpdateChange is, for any number of them: a control that shows the new version }
procedure ListenForUpdate(const AListener: TNotifyEvent);
procedure ForgetUpdateListener(const AListener: TNotifyEvent);

var
  { UpdateVersion may have another answer: a check has ended, or the user has skipped the version. In the main thread;
    Sender is nil }
  OnUpdateChange: TNotifyEvent;
  { the command line the application is started with again after an update: what is open, for instance }
  UpdateParameters: TFunc<string>;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Types,
  System.DateUtils,
  System.Lang,
  System.Generics.Collections,
  System.RegularExpressions,
  System.UITypes,
  Winapi.Windows,
  Winapi.Messages,
  Winapi.ShellAPI,
  Winapi.CommCtrl,
  Launcher.Texts,
  Vcl.Base.Forms,
  Vcl.WinForms,
  Vcl.Forms,
  Vcl.Graphics,
  Vcl.Canvas,
  Vcl.Buttons,
  Vcl.ButtonTypes,
  Vcl.Dialogs,
  Vcl.Labels,
  Vcl.RangeControls,
  Vcl.ScrollBox,
  Vcl.Panel,
  Vcl.Themes,
  Vcl.Toast,
  Launcher.Install,
  Launcher.Releases;
{$ENDREGION}

const
  CardWidth = 380;
  CardMargin = 12;
  CardPadding = 18;
  NotesHeight = 190;
  BlinkTime = 1600;
  BlinkStep = 80;
  CheckInterval = 60 * 60 * 1000;

  ResultUpdate = 101;
  ResultSkip = 102;
  ResultRestart = 103;
  ResultDiscard = 104;

var
  GChips: TList<TUpdateChip>;
  GListeners: TList<TNotifyEvent>;
  { the newest version, once a check has found one }
  GRelease: TRelease;
  GSkipped: Boolean;
  GChecking: Boolean;
  GCheckTimer: TTimer;

type
  { the upper part of the card. It has the focus at first, so that Enter does nothing }
  TCardHead = class(TCustomControl)
  private
    FCurrent: string;
    FNewest: string;
    FIcon: HICON;
  protected
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    destructor Destroy; override;
  end;

  TNoteKind = (nkText, nkHeading, nkItem, nkSpace);

  TNoteLine = record
    Kind: TNoteKind;
    Text: string;
    Top: Integer;
    Height: Integer;
  end;

  { the text of a release: of its Markdown the headings, lists and paragraphs, without links and pictures }
  TNotesView = class(TCustomControl)
  private
    FLines: TArray<TNoteLine>;
    procedure Load(const AMarkdown: string);
    procedure Measure;
  protected
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  end;

  TUpdateCard = class(TWinForm)
  private
    FHead: TCardHead;
    FBox: TScrollBox;
    FRelease: TRelease;
    procedure Build(ASkipped: Boolean);
    procedure PlaceOver(AForm: TCustomWinForm);
    procedure CardKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure FullNotesClick(Sender: TObject);
    function Scaled(AValue: Integer): Integer;
  protected
    procedure CreateParams(var AParams: TCreateParams); override;
    procedure DoShow; override;
  end;

  { a line and the buttons under it }
  TUpdateWindow = class(TForm)
  private
    FText: TLabel;
    procedure Build(const AText: string; const ACaptions: array of string; const AResults: array of Integer);
    function Scaled(AValue: Integer): Integer;
  end;

  TDownloadWindow = class(TUpdateWindow)
  private
    FDownload: TUpdateDownload;
    FRelease: TRelease;
    FBar: TProgressBar;
    FTimer: TTimer;
    FReady: Boolean;
    procedure Start(const ARelease: TRelease);
    procedure ShowProgress(Sender: TObject);
  public
    destructor Destroy; override;
  end;

function SizeText(ASize: Int64): string;
begin
  Result := if ASize >= 1024 * 1024 then Format('%.1f MB', [ASize / (1024 * 1024)])
    else Format('%d KB', [(ASize + 1023) div 1024]);
end;

procedure OpenPage(const AUrl: string);
begin
  { it comes from outside: nothing but a page }
  if AUrl.StartsWith('https://') then
    ShellExecute(0, 'open', PChar(AUrl), nil, nil, SW_SHOWNORMAL);
end;

function UpdateVersion: string;
begin
  Result := if GRelease.Found and not GSkipped then GRelease.Version else '';
end;

procedure ShowChips;
begin
  for var Chip in GChips.ToArray do
    Chip.ShowState;
  for var Listener in GListeners.ToArray do
    Listener(nil);
  if Assigned(OnUpdateChange) then
    OnUpdateChange(nil);
end;

procedure ListenForUpdate(const AListener: TNotifyEvent);
begin
  GListeners.Add(AListener);
end;

procedure ForgetUpdateListener(const AListener: TNotifyEvent);
begin
  { at the end of the program the list may be gone before the last window }
  if GListeners = nil then
    Exit;
  for var I := GListeners.Count - 1 downto 0 do
    if (TMethod(GListeners[I]).Code = TMethod(AListener).Code) and
      (TMethod(GListeners[I]).Data = TMethod(AListener).Data) then
      GListeners.Delete(I);
end;

{ ---- TUpdateChip ---- }

constructor TUpdateChip.Create(AOwner: TComponent);
begin
  inherited;
  Height := 22;
  Width := 60;
  Cursor := crHandPoint;
  { a title bar gives the mouse only to controls that take the focus }
  TabStop := True;
  Visible := False;
  FTimer := TTimer.Create(Self);
  FTimer.Enabled := False;
  FTimer.Interval := BlinkStep;
  FTimer.OnTimer := ShowProgress;
  GChips.Add(Self);
end;

destructor TUpdateChip.Destroy;
begin
  if GChips <> nil then
    GChips.Remove(Self);
  inherited;
end;

procedure TUpdateChip.ShowState;
begin
  var Found := GRelease.Found and not GSkipped;
  if Found then
  begin
    var Measured := MeasureBegin(CurrentPPI);
    try
      Measured.SetFont(Font.Name, 9, True);
      Width := Measured.TextWidth('v' + GRelease.Version) + Sc(20);
    finally
      MeasureEnd;
    end;
    Hint := SRes(@SUpdateChipHint, [GRelease.Version]);
    ShowHint := True;
  end;
  Visible := Found;
  var Animated: BOOL := True;
  SystemParametersInfo(SPI_GETCLIENTAREAANIMATION, 0, @Animated, 0);
  FTimer.Enabled := Found and Animated;
  Invalidate;
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TUpdateChip.ShowProgress(Sender: TObject);
begin
  FPhase := (FPhase + BlinkStep) mod BlinkTime;
  if IsWindowVisible(Handle) then
    Invalidate;
end;

{ only the ground of the chip blinks: its text stays readable }
procedure TUpdateChip.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  D2D.Clear(ParentBgColor);
  var Wave := 0.5 - 0.5 * Cos(2 * Pi * FPhase / BlinkTime);
  var Area := ClientRect;
  D2D.FillRoundRect(Area, Area.Height div 2, Theme('status.success'), 0.3 - 0.2 * Wave);
  if Focused then
    D2D.DrawRoundRectOutline(Area, Area.Height div 2, Theme('status.success'));
  D2D.SetFont(Font.Name, 9, True);
  D2D.DrawTextRect(Area, 'v' + GRelease.Version, taCenter, Theme('status.success'), 1, 0, False);
end;

procedure TUpdateChip.Click;
begin
  inherited;
  AskForUpdate;
end;

procedure TUpdateChip.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  inherited;
  if (AKey = VK_RETURN) or (AKey = VK_SPACE) then
  begin
    AKey := 0;
    AskForUpdate;
  end;
end;

{ ---- TCardHead ---- }

destructor TCardHead.Destroy;
begin
  if FIcon <> 0 then
    DestroyIcon(FIcon);
  inherited;
end;

procedure TCardHead.DoPaintD2D(ACanvas: TD2DCanvas);

  function Darker(AColor: TColor): TColor;
  begin
    Result := RGB(GetRValue(AColor) * 78 div 100, GetGValue(AColor) * 78 div 100, GetBValue(AColor) * 78 div 100);
  end;

begin
  var Area := ClientRect;
  var Accent := ColorToRGB(Theme('accent'));
  var Stops: TArray<TGradientStop>;
  SetLength(Stops, 2);
  Stops[0].Color := Accent;
  Stops[0].Alpha := 1;
  Stops[0].Offset := 0;
  Stops[1].Color := Darker(Accent);
  Stops[1].Alpha := 1;
  Stops[1].Offset := 1;
  { across the corners at 45 degrees }
  var Half := (Area.Width + Area.Height) div 4;
  var Middle := Point(Area.Width div 2, Area.Height div 2);
  D2D.FillGradientRectPoints(Area, Stops, Point(Middle.X - Half, Middle.Y - Half),
    Point(Middle.X + Half, Middle.Y + Half));

  var Side := Sc(56);
  var Tile := Rect(0, 0, Side, Side);
  Tile.Offset((Area.Width - Side) div 2, Sc(24));
  var Shadow := Tile;
  Shadow.Offset(0, Sc(2));
  D2D.FillRoundRect(Shadow, Sc(14), clBlack, 0.15);
  D2D.FillRoundRect(Tile, Sc(14), clWhite, 0.95);
  var Picture := D2D.CreateBitmapFromHIcon(FIcon);
  if Picture <> nil then
  begin
    var Inner := Tile;
    Inner.Inflate(-Sc(6), -Sc(6));
    D2D.DrawBitmap(Picture, Inner);
  end;

  var Top := Tile.Bottom + Sc(10);
  D2D.SetFont(Font.Name, 14, True);
  D2D.DrawTextRect(Rect(0, Top, Area.Width, Top + Sc(28)), SRes(@SUpdateNewVersion), taCenter, clWhite, 1, 0, False);

  Inc(Top, Sc(38));
  D2D.SetFont(Font.Name, 9, True);
  var Before := 'v' + FCurrent;
  var After := 'v' + FNewest;
  var BeforeWidth := D2D.TextWidth(Before) + Sc(20);
  var AfterWidth := D2D.TextWidth(After) + Sc(20);
  var Between := Sc(32);
  var Pill := Rect(0, 0, BeforeWidth, Sc(24));
  Pill.Offset((Area.Width - BeforeWidth - Between - AfterWidth) div 2, Top);
  D2D.FillRoundRect(Pill, Sc(12), clWhite, 0.22);
  D2D.DrawTextRect(Pill, Before, taCenter, clWhite, 1, 0, False);
  D2D.DrawTextRect(Rect(Pill.Right, Pill.Top, Pill.Right + Between, Pill.Bottom), '→', taCenter, clWhite, 1, 0, False);
  Pill := Rect(Pill.Right + Between, Pill.Top, Pill.Right + Between + AfterWidth, Pill.Bottom);
  D2D.FillRoundRect(Pill, Sc(12), clWhite, 1);
  D2D.DrawTextRect(Pill, After, taCenter, Darker(Accent), 1, 0, False);
end;

{ ---- TNotesView ---- }

procedure TNotesView.Load(const AMarkdown: string);
begin
  FLines := nil;
  var Text := TRegEx.Replace(AMarkdown, '<!--.*?-->', '', [roSingleLine]);
  { pictures go, of a link its text stays }
  Text := TRegEx.Replace(Text, '!\[[^\]]*\]\([^)]*\)', '');
  Text := TRegEx.Replace(Text, '\[([^\]]+)\]\([^)]*\)', '$1');
  Text := TRegEx.Replace(Text, '\*\*([^*\n]+)\*\*', '$1');
  Text := Text.Replace('`', '').Replace(#13, '');
  for var Source in Text.Split([#10]) do
  begin
    var Line := Default(TNoteLine);
    Line.Text := Source.Trim;
    if Line.Text = '' then
      Line.Kind := nkSpace
    else if Line.Text.StartsWith('#') then
    begin
      Line.Kind := nkHeading;
      Line.Text := Line.Text.TrimLeft(['#']).Trim;
    end
    else if Line.Text.StartsWith('- ') or Line.Text.StartsWith('* ') then
    begin
      Line.Kind := nkItem;
      Line.Text := Line.Text.Substring(2).Trim;
    end;
    { one space is enough, and none at the beginning }
    if (Line.Kind = nkSpace) and ((FLines = nil) or (FLines[High(FLines)].Kind = nkSpace)) then
      Continue;
    FLines := FLines + [Line];
  end;
  if (FLines <> nil) and (FLines[High(FLines)].Kind = nkSpace) then
    SetLength(FLines, High(FLines));
end;

procedure TNotesView.Measure;
begin
  var Canvas := MeasureBegin(CurrentPPI);
  try
    var Top := Sc(8);
    for var I := 0 to High(FLines) do
    begin
      Canvas.SetFont(Font.Name, 9, FLines[I].Kind = nkHeading);
      var Left := if FLines[I].Kind = nkItem then Sc(14) else 0;
      FLines[I].Top := Top;
      FLines[I].Height := if FLines[I].Kind = nkSpace then Sc(6)
        else Canvas.TextHeightForWidth(FLines[I].Text, Round(Width) - Sc(20) - Left) + Sc(3);
      Inc(Top, FLines[I].Height);
    end;
    Height := Top + Sc(6);
  finally
    MeasureEnd;
  end;
end;

procedure TNotesView.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  D2D.Clear(ParentBgColor);
  for var Line in FLines do
  begin
    if Line.Kind = nkSpace then
      Continue;
    D2D.SetFont(Font.Name, 9, Line.Kind = nkHeading);
    var Area := Rect(Sc(10), Line.Top, Round(Width) - Sc(10), Line.Top + Line.Height);
    if Line.Kind = nkItem then
    begin
      D2D.DrawText('•', Area.Left + Sc(2), Area.Top, Theme('text'));
      Inc(Area.Left, Sc(14));
    end;
    D2D.DrawTextRect(Area, Line.Text, taLeftJustify, Theme('text'), 1, 0, False);
  end;
end;

{ ---- TUpdateCard ---- }

procedure TUpdateCard.CreateParams(var AParams: TCreateParams);
begin
  inherited;
  AParams.Style := WS_POPUP or WS_BORDER;
  AParams.WindowClass.Style := AParams.WindowClass.Style or CS_DROPSHADOW;
end;

function DwmSetWindowAttribute(AWindow: HWND; AAttribute: DWORD; AValue: Pointer; ASize: DWORD): HRESULT; stdcall;
  external 'dwmapi.dll';

procedure TUpdateCard.DoShow;
begin
  inherited;
  { round corners, as the windows of Windows 11 have them (DWMWA_WINDOW_CORNER_PREFERENCE, DWMWCP_ROUND); before
    Windows 11 the call fails and the card stays square }
  var Corner: Integer := 2;
  DwmSetWindowAttribute(Handle, 33, @Corner, SizeOf(Corner));
  { it measures nothing before there is a window }
  if FBox <> nil then
  begin
    FBox.HandleNeeded;
    FBox.UpdateContentSize;
  end;
end;

function TUpdateCard.Scaled(AValue: Integer): Integer;
begin
  Result := MulDiv(AValue, CurrentPPI, 96);
end;

procedure TUpdateCard.CardKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key = VK_ESCAPE then
    ModalResult := mrCancel;
end;

procedure TUpdateCard.FullNotesClick(Sender: TObject);
begin
  OpenPage(FRelease.PageUrl);
end;

procedure TUpdateCard.Build(ASkipped: Boolean);
var
  Top: Integer;

  procedure AddLine(const AText: string);
  begin
    var Line := TLabel.Create(Self);
    Line.Parent := Self;
    Line.AutoSize := False;
    Line.Ellipsis := lePath;
    Line.TextColor := Theme('text.secondary');
    Line.Caption := AText;
    { a label keeps a few pixels before its text }
    Line.SetBounds(Scaled(CardPadding - 4), Top, ClientWidth - 2 * Scaled(CardPadding - 4), Scaled(20));
    Inc(Top, Scaled(20));
  end;

begin
  BorderStyle := bsNone;
  Position := poDesigned;
  Color := Theme('bg.card');
  KeyPreview := True;
  OnKeyDown := CardKeyDown;
  Caption := SRes(@SUpdateNewVersion);
  ClientWidth := Scaled(CardWidth);

  FHead := TCardHead.Create(Self);
  FHead.Parent := Self;
  FHead.FCurrent := OwnVersion;
  FHead.FNewest := FRelease.Version;
  { the program's own icon, in the size it is drawn in }
  var IconId: UINT := 0;
  PrivateExtractIcons(PChar(ParamStr(0)), 0, Scaled(44), Scaled(44), @FHead.FIcon, @IconId, 1, 0);
  FHead.TabStop := True;
  FHead.SetBounds(0, 0, ClientWidth, Scaled(24 + 56 + 10 + 28 + 10 + 24 + 20));
  ActiveControl := FHead;

  Top := Round(FHead.Height) + Scaled(14);
  var When := FRelease.PublishedAt;
  if When <> '' then
    try
      AddLine(FormatDateTime('yyyy-mm-dd', ISO8601ToDate(When, False)));
    except
      { not a time: there is nothing to show }
    end;
  AddLine(FRelease.AssetName + ' · ' + SizeText(FRelease.AssetSize));
  if ASkipped then
    AddLine(SRes(@SUpdateSkipped));

  if FRelease.Notes.Trim <> '' then
  begin
    Inc(Top, Scaled(8));
    AddLine(SRes(@SUpdateWhatsNew));
    Inc(Top, Scaled(4));
    { its colour is the line around the text }
    var Frame := TPanel.Create(Self);
    Frame.Parent := Self;
    Frame.Color := Theme('border');
    FBox := TScrollBox.Create(Self);
    FBox.Parent := Frame;
    { its scroll bar as a control of its own asks for another painting in each one, without end, and such messages go
      before the mouse and the keys: nothing on the card could be clicked. The text leaves room for the bar }
    FBox.ScrollBarWindowed := False;
    { that there is more is to be seen without the mouse over it }
    FBox.ScrollBarAutoHide := False;
    var View := TNotesView.Create(Self);
    View.Parent := FBox;
    View.Load(FRelease.Notes);
    { the scroll bar has its room beside the text }
    View.SetBounds(0, 0, ClientWidth - 2 * Scaled(CardPadding) - Scaled(18), 10);
    View.Measure;
    Frame.SetBounds(Scaled(CardPadding), Top, ClientWidth - 2 * Scaled(CardPadding),
      Min(Round(View.Height) + 2, Scaled(NotesHeight)));
    FBox.SetBounds(1, 1, Frame.Width - 2, Frame.Height - 2);
    Inc(Top, Round(Frame.Height));
  end;
  if FRelease.PageUrl <> '' then
  begin
    Inc(Top, Scaled(6));
    var Link := TLinkLabel.Create(Self);
    Link.Parent := Self;
    Link.Caption := SRes(@SUpdateFullNotes);
    Link.OnClick := FullNotesClick;
    Link.SetBounds(Scaled(CardPadding - 4), Top, Round(Link.Width), Scaled(20));
    Inc(Top, Scaled(20));
  end;

  Inc(Top, Scaled(12));
  var Captions: TArray<string> := [SRes(@SUpdateInstall), SRes(@SUpdateLater), SRes(@SUpdateSkip)];
  const Results: array[0..2] of Integer = (ResultUpdate, mrCancel, ResultSkip);
  var Gap := Scaled(8);
  var ButtonWidth := (ClientWidth - 2 * Scaled(CardPadding) - 2 * Gap) div 3;
  for var I := 0 to 2 do
  begin
    var Button := TButton.Create(Self);
    Button.Parent := Self;
    Button.Caption := Captions[I];
    Button.ModalResult := Results[I];
    if I = 0 then
      Button.Variant := bvPrimary;
    Button.Enabled := (I < 2) or not ASkipped;
    Button.SetBounds(Scaled(CardPadding) + I * (ButtonWidth + Gap), Top, ButtonWidth, Scaled(32));
  end;
  ClientHeight := Top + Scaled(32 + 16);
end;

{ in the upper right corner of the form's content }
procedure TUpdateCard.PlaceOver(AForm: TCustomWinForm);
begin
  var Corner := AForm.ClientToScreen(Point(AForm.ClientWidth, 0));
  var Work := Screen.MonitorFromWindow(AForm.Handle).WorkareaRect;
  Left := EnsureRange(Corner.X - Round(Width) - Scaled(CardMargin), Work.Left, Max(Work.Left, Work.Right - Round(Width)));
  Top := EnsureRange(Corner.Y + Scaled(CardMargin), Work.Top, Max(Work.Top, Work.Bottom - Round(Height)));
end;

{ ---- TUpdateWindow ---- }

procedure TUpdateWindow.Build(const AText: string; const ACaptions: array of string; const AResults: array of Integer);
const
  ButtonWidth = 124;
begin
  BorderStyle := bsDialog;
  Position := poMainFormCenter;
  Caption := SRes(@SUpdateInstall);
  ClientWidth := Scaled(430);
  FText := TLabel.Create(Self);
  FText.Parent := Self;
  FText.AutoSize := False;
  FText.Caption := AText;
  FText.SetBounds(Scaled(16), Scaled(14), ClientWidth - Scaled(32), Scaled(20));
  for var I := 0 to High(ACaptions) do
  begin
    var Button := TButton.Create(Self);
    Button.Parent := Self;
    Button.Caption := ACaptions[I];
    Button.ModalResult := AResults[I];
    { Esc, and the focus at first }
    if AResults[I] = mrCancel then
    begin
      Button.Cancel := True;
      ActiveControl := Button;
    end;
    Button.SetBounds(ClientWidth - Scaled(20 + ButtonWidth + (High(ACaptions) - I) * (ButtonWidth + 8)), Scaled(72),
      Scaled(ButtonWidth), Scaled(30));
  end;
  ClientHeight := Scaled(118);
end;

function TUpdateWindow.Scaled(AValue: Integer): Integer;
begin
  Result := MulDiv(AValue, CurrentPPI, 96);
end;

{ ---- TDownloadWindow ---- }

procedure TDownloadWindow.Start(const ARelease: TRelease);
begin
  FRelease := ARelease;
  FDownload := TUpdateDownload.Create;
  Build('', [SRes(@SUpdateCancel)], [mrCancel]);
  FBar := TProgressBar.Create(Self);
  FBar.Parent := Self;
  FBar.SetBounds(Scaled(20), Scaled(40), ClientWidth - Scaled(40), Scaled(16));
  FTimer := TTimer.Create(Self);
  FTimer.Interval := 100;
  FTimer.OnTimer := ShowProgress;
  ShowProgress(nil);
end;

destructor TDownloadWindow.Destroy;
begin
  FDownload.Free;
  inherited;
end;

procedure TDownloadWindow.ShowProgress(Sender: TObject);
begin
  if FDownload.Ended(FReady) then
  begin
    FTimer.Enabled := False;
    ModalResult := mrOk;
    Exit;
  end;
  var Percent := FDownload.Percent;
  FBar.Position := Percent;
  FText.Caption := if Percent >= 100 then SRes(@SUpdateUnpacking)
    else SRes(@SUpdateDownloading, [FRelease.Version, Percent, SizeText(FRelease.AssetSize)]);
end;

{ ---- the steps ---- }

{ the program's other windows stand in the way of an update: the user closes them, or gives it up (False) }
function OthersClosed: Boolean;
begin
  repeat
    var Others := TStringList.Create;
    try
      for var Name in OthersRunning do
        Others.Values[Name] := IntToStr(StrToIntDef(Others.Values[Name], 0) + 1);
      if Others.Count = 0 then
        Exit(True);
      var Names := '';
      for var I := 0 to Others.Count - 1 do
        Names := Names + (if I = 0 then '' else ', ') + Others.Names[I] +
          (if Others.ValueFromIndex[I] = '1' then '' else ' × ' + Others.ValueFromIndex[I]);

      var Window := TUpdateWindow.CreateNew(nil);
      try
        Window.Build(SRes(@SUpdateCloseOthers, [Names]), [SRes(@SUpdateCheckAgain), SRes(@SUpdateCancel)],
          [mrRetry, mrCancel]);
        Window.FText.WordWrap := True;
        Window.FText.Height := Window.Scaled(54);
        if Window.ShowModal <> mrRetry then
          Exit(False);
      finally
        Window.Free;
      end;
    finally
      Others.Free;
    end;
  until False;
end;

procedure AskWhenToApply;
begin
  var Answer := mrNone;
  var Window := TUpdateWindow.CreateNew(nil);
  try
    Window.Build(SRes(@SUpdateReady, [ReadyVersion]),
      [SRes(@SUpdateRestartNow), SRes(@SUpdateOnExit), SRes(@SUpdateDiscard)],
      [ResultRestart, mrCancel, ResultDiscard]);
    Answer := Window.ShowModal;
  finally
    Window.Free;
  end;
  { another window may have been opened since the download. Not closed: the version is kept for the end of the program }
  if (Answer = ResultRestart) and OthersClosed then
  begin
    var Parameters := if Assigned(UpdateParameters) then UpdateParameters() else '';
    if RestartToUpdate(Parameters) then
      Application.MainForm.Close;
  end
  else if Answer = ResultDiscard then
    DiscardReady
  else
    UpdateAfterExit;
end;

procedure DownloadUpdate(const ARelease: TRelease);
begin
  var Ready := False;
  var Window := TDownloadWindow.CreateNew(nil);
  try
    Window.Start(ARelease);
    if Window.ShowModal <> mrOk then
    begin
      Window.FDownload.Stop;
      Exit;
    end;
    Ready := Window.FReady;
  finally
    Window.Free;
  end;
  if Ready then
    AskWhenToApply
  else
    MessageDlg(SRes(@SUpdateNotReady) + #13#10#13#10 + ExtractFilePath(LauncherFile) + UpdateFolderName +
      '\launcher.log', mtError, [mbOK], 0);
end;

{ the card has no title and no close button: a click beside it, on the disabled window, puts it away. Of such a click
  Windows tells that window only in WM_SETCURSOR }
function CloseCardOutside(AWindow: HWND; AMessage: UINT; AWParam: WPARAM; ALParam: LPARAM; AId: UINT_PTR;
  ACard: DWORD_PTR): LRESULT; stdcall;
begin
  if (AMessage = WM_SETCURSOR) and (SmallInt(LoWord(ALParam)) = HTERROR) and (HiWord(ALParam) = WM_LBUTTONDOWN) then
  begin
    var Card := TUpdateCard(ACard);
    if Card.ModalResult = mrNone then
      Card.ModalResult := mrCancel;
    { the loop looks at the result after a message }
    PostMessage(Card.Handle, WM_NULL, 0, 0);
    Exit(1);
  end;
  Result := DefSubclassProc(AWindow, AMessage, AWParam, ALParam);
end;

procedure ShowCard(const ARelease: TRelease; ASkipped: Boolean);
begin
  var Answer := mrNone;
  var Card := TUpdateCard.CreateNew(Application.MainForm);
  try
    Card.FRelease := ARelease;
    Card.Build(ASkipped);
    Card.PlaceOver(Application.MainForm);
    var Behind := Application.MainForm.Handle;
    SetWindowSubclass(Behind, @CloseCardOutside, 1, DWORD_PTR(Card));
    try
      Answer := Card.ShowModal;
    finally
      RemoveWindowSubclass(Behind, @CloseCardOutside, 1);
    end;
  finally
    Card.Free;
  end;
  if Answer = ResultSkip then
  begin
    SkipVersion(ARelease.Version);
    GSkipped := True;
    ShowChips;
  end
  else if Answer = ResultUpdate then
  begin
    if ASkipped then
      SkipVersion('');
    { before the download, not after it }
    if OthersClosed then
      DownloadUpdate(ARelease);
  end;
end;

procedure Check(ADue: Boolean);
begin
  if GChecking then
    Exit;
  GChecking := True;
  CheckForUpdate(ADue,
    procedure(AState: TUpdateState; const ARelease: TRelease)
    begin
      GChecking := False;
      if AState in [usAvailable, usSkipped, usLatest] then
      begin
        GRelease := ARelease;
        GSkipped := AState = usSkipped;
        ShowChips;
      end;
      if ADue then
        Exit;
      case AState of
        usAvailable, usSkipped: ShowCard(ARelease, AState = usSkipped);
        usLatest: MessageDlg(SRes(@SUpdateLatest, [OwnVersion]), mtInformation, [mbOK], 0);
        usFailed: MessageDlg(SRes(@SUpdateCheckFailed), mtError, [mbOK], 0);
        usNoLauncher: ;
      end;
    end);
end;

type
  TRegularCheck = class
    class procedure Look(Sender: TObject);
  end;

class procedure TRegularCheck.Look(Sender: TObject);
begin
  { one that is ready is told already }
  if ReadyVersion = '' then
    Check(True);
end;

procedure CheckRegularly(AOn: Boolean);
begin
  if GCheckTimer = nil then
  begin
    GCheckTimer := TTimer.Create(nil);
    GCheckTimer.Enabled := False;
    GCheckTimer.Interval := CheckInterval;
    GCheckTimer.OnTimer := TRegularCheck.Look;
  end;
  if AOn and not GCheckTimer.Enabled then
    Check(True);
  GCheckTimer.Enabled := AOn;
end;

procedure WatchForUpdate(ACheck: Boolean);
begin
  case TakeUpdateResult(var Before, var After) of
    urDone: TToast.ShowSuccess(SRes(@SUpdateDone, [Before, After]), 5000);
    urInUse: MessageDlg(SRes(@SUpdateInUse, [After]), mtWarning, [mbOK], 0);
    urFailed: MessageDlg(SRes(@SUpdateRolledBack, [After]), mtError, [mbOK], 0);
    urNotApplied: MessageDlg(SRes(@SUpdateNotApplied, [After]), mtError, [mbOK], 0);
    urNone: ;
  end;
  CheckRegularly(ACheck);
end;

procedure AskForUpdate;
begin
  if ReadyVersion <> '' then
    AskWhenToApply
  else if GRelease.Found and not GSkipped then
    ShowCard(GRelease, False)
  else
    Check(False);
end;

initialization
  GChips := TList<TUpdateChip>.Create;
  GListeners := TList<TNotifyEvent>.Create;

finalization
  FreeAndNil(GCheckTimer);
  FreeAndNil(GChips);
  FreeAndNil(GListeners);

end.
