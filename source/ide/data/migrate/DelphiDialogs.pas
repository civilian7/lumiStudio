unit DelphiDialogs;

{ Delphi's dialogs as components of a form, for a converted project: TOpenDialog, TSaveDialog and those for pictures,
  TColorDialog, TFontDialog, TPrintDialog, TPrinterSetupDialog and TPageSetupDialog, each with Delphi's properties and Execute: Boolean.
  The file dialogs are the platform's; the others are Windows' own, which take every value a program sets before and give
  it back after. lumi migrate puts the unit into the project; it is the project's from then on.

  Different from Delphi's:
  - OnCanClose is asked after the file dialog has closed; when it says no, the dialog comes again.
  - Help buttons, Ctl3D and hooks are not there. }

interface

uses
  Winapi.Windows, System.Classes, System.SysUtils, System.UITypes, Vcl.Graphics, Vcl.Dialogs;

type
  TCloseQueryEvent = procedure(Sender: TObject; var CanClose: Boolean) of object;

  TOpenDialog = class(Vcl.Dialogs.TOpenDialog)
  private
    FOnCanClose: TCloseQueryEvent;
    FOnShow, FOnClose: TNotifyEvent;
  protected
    function IsSaving: Boolean; virtual;
  public
    function Execute(ParentWnd: HWND): Boolean; override;
  published
    property FileName;
    property OnCanClose: TCloseQueryEvent read FOnCanClose write FOnCanClose;
    property OnClose: TNotifyEvent read FOnClose write FOnClose;
    property OnShow: TNotifyEvent read FOnShow write FOnShow;
  end;

  TSaveDialog = class(TOpenDialog)
  protected
    function IsSaving: Boolean; override;
  end;

  TOpenPictureDialog = class(TOpenDialog)
  public
    constructor Create(AOwner: TComponent); override;
  end;

  TSavePictureDialog = class(TSaveDialog)
  public
    constructor Create(AOwner: TComponent); override;
  end;

  { those of comdlg32 }
  TWindowsDialog = class(TComponent)
  private
    FOnShow, FOnClose: TNotifyEvent;
  protected
    function Ask(AOwnerWindow: HWND): Boolean; virtual; abstract;
  public
    function Execute: Boolean; overload;
    function Execute(ParentWnd: HWND): Boolean; overload;
  published
    property OnClose: TNotifyEvent read FOnClose write FOnClose;
    property OnShow: TNotifyEvent read FOnShow write FOnShow;
  end;

  TColorDialogOption = (cdFullOpen, cdPreventFullOpen, cdShowHelp, cdSolidColor, cdAnyColor);
  TColorDialogOptions = set of TColorDialogOption;

  TColorDialog = class(TWindowsDialog)
  private
    FColor: TColor;
    FCustomColors: TStrings;
    FOptions: TColorDialogOptions;
    procedure SetCustomColors(AValue: TStrings);
  protected
    function Ask(AOwnerWindow: HWND): Boolean; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  published
    property Color: TColor read FColor write FColor default clBlack;
    { ColorA=FF00FF ... ColorP: blue, green and red, as Delphi writes them }
    property CustomColors: TStrings read FCustomColors write SetCustomColors;
    property Options: TColorDialogOptions read FOptions write FOptions default [];
  end;

  TFontDialogOption = (fdAnsiOnly, fdTrueTypeOnly, fdEffects, fdFixedPitchOnly, fdForceFontExist, fdNoFaceSel,
    fdNoOEMFonts, fdNoSimulations, fdNoSizeSel, fdNoStyleSel, fdNoVectorFonts, fdShowHelp, fdWysiwyg, fdLimitSize,
    fdScalableOnly, fdApplyButton);
  TFontDialogOptions = set of TFontDialogOption;
  TFontDialogDevice = (fdScreen, fdPrinter, fdBoth);

  TFontDialog = class(TWindowsDialog)
  private
    FFont: TFont;
    FDevice: TFontDialogDevice;
    FMinFontSize, FMaxFontSize: Integer;
    FOptions: TFontDialogOptions;
    procedure SetFont(AValue: TFont);
  protected
    function Ask(AOwnerWindow: HWND): Boolean; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  published
    property Device: TFontDialogDevice read FDevice write FDevice default fdScreen;
    property Font: TFont read FFont write SetFont;
    property MaxFontSize: Integer read FMaxFontSize write FMaxFontSize default 0;
    property MinFontSize: Integer read FMinFontSize write FMinFontSize default 0;
    property Options: TFontDialogOptions read FOptions write FOptions default [fdEffects];
  end;

  TPrintRange = (prAllPages, prSelection, prPageNums);
  TPrintDialogOption = (poPrintToFile, poPageNums, poSelection, poWarning, poHelp, poDisablePrintToFile);
  TPrintDialogOptions = set of TPrintDialogOption;

  { Delphi's TPrintDialog (the platform has a dialog of that name). The printer chosen, with its settings, is Printer's
    afterwards }
  TDelphiPrintDialog = class(TWindowsDialog)
  private
    FCollate, FPrintToFile: Boolean;
    FCopies, FFromPage, FToPage, FMinPage, FMaxPage: Integer;
    FPrintRange: TPrintRange;
    FOptions: TPrintDialogOptions;
  protected
    function Ask(AOwnerWindow: HWND): Boolean; override;
  published
    property Collate: Boolean read FCollate write FCollate default False;
    property Copies: Integer read FCopies write FCopies default 0;
    property FromPage: Integer read FFromPage write FFromPage default 0;
    property MinPage: Integer read FMinPage write FMinPage default 0;
    property MaxPage: Integer read FMaxPage write FMaxPage default 0;
    property Options: TPrintDialogOptions read FOptions write FOptions default [];
    property PrintToFile: Boolean read FPrintToFile write FPrintToFile default False;
    property PrintRange: TPrintRange read FPrintRange write FPrintRange default prAllPages;
    property ToPage: Integer read FToPage write FToPage default 0;
  end;

  TPrinterSetupDialog = class(TWindowsDialog)
  protected
    function Ask(AOwnerWindow: HWND): Boolean; override;
  end;

  TPageSetupBeforePaintEvent = procedure(Sender: TObject; const PaperSize: SmallInt; const Orientation: TPrinterOrientation;
    const PageType: TPageType; var DoneDrawing: Boolean) of object;
  TPaintPageEvent = procedure(Sender: TObject; Canvas: TCanvas; PageRect: TRect; var DoneDrawing: Boolean) of object;

  { the paper, its orientation and the margins. Sizes are in Units: thousandths of an inch or hundredths of a millimeter,
    pmDefault the one of Windows' region. The paper and the orientation are Printer's afterwards; the margins are the
    program's to keep }
  TPageSetupDialog = class(TWindowsDialog)
  private
    FOptions: TPageSetupDialogOptions;
    FUnits: TPageMeasureUnits;
    FMinMarginLeft, FMinMarginTop, FMinMarginRight, FMinMarginBottom: Integer;
    FMarginLeft, FMarginTop, FMarginRight, FMarginBottom: Integer;
    FPageWidth, FPageHeight: Integer;
    FBeforePaint: TPageSetupBeforePaintEvent;
    FOnDrawFullPage, FOnDrawMinMargin, FOnDrawMargin, FOnDrawGreekText, FOnDrawEnvStamp, FOnDrawRetAddress: TPaintPageEvent;
    function FlagsOf: Cardinal;
    procedure TakeSizes(const AData: PAGESETUPDLGW_);
    function PaintPart(AMessage: Cardinal; AWParam: WPARAM; ALParam: LPARAM): Boolean;
  protected
    function Ask(AOwnerWindow: HWND): Boolean; override;
  public
    constructor Create(AOwner: TComponent); override;
    { the paper and the margins of the default printer; False without a printer }
    function GetDefaults: Boolean;
  published
    property MinMarginLeft: Integer read FMinMarginLeft write FMinMarginLeft;
    property MinMarginTop: Integer read FMinMarginTop write FMinMarginTop;
    property MinMarginRight: Integer read FMinMarginRight write FMinMarginRight;
    property MinMarginBottom: Integer read FMinMarginBottom write FMinMarginBottom;
    property MarginLeft: Integer read FMarginLeft write FMarginLeft;
    property MarginTop: Integer read FMarginTop write FMarginTop;
    property MarginRight: Integer read FMarginRight write FMarginRight;
    property MarginBottom: Integer read FMarginBottom write FMarginBottom;
    property Options: TPageSetupDialogOptions read FOptions write FOptions default [psoDefaultMinMargins];
    property PageWidth: Integer read FPageWidth write FPageWidth;
    property PageHeight: Integer read FPageHeight write FPageHeight;
    property Units: TPageMeasureUnits read FUnits write FUnits default pmDefault;
    { of the sample page in the dialog }
    property BeforePaint: TPageSetupBeforePaintEvent read FBeforePaint write FBeforePaint;
    property OnDrawFullPage: TPaintPageEvent read FOnDrawFullPage write FOnDrawFullPage;
    property OnDrawMinMargin: TPaintPageEvent read FOnDrawMinMargin write FOnDrawMinMargin;
    property OnDrawMargin: TPaintPageEvent read FOnDrawMargin write FOnDrawMargin;
    property OnDrawGreekText: TPaintPageEvent read FOnDrawGreekText write FOnDrawGreekText;
    property OnDrawEnvStamp: TPaintPageEvent read FOnDrawEnvStamp write FOnDrawEnvStamp;
    property OnDrawRetAddress: TPaintPageEvent read FOnDrawRetAddress write FOnDrawRetAddress;
  end;

implementation

uses
  Winapi.CommDlg, Vcl.Base.Forms, Vcl.CommonDialogs, Vcl.Forms, Vcl.FormFile, Vcl.Printers;

{ TOpenDialog }

function TOpenDialog.IsSaving: Boolean;
begin
  Result := False;
end;

function TOpenDialog.Execute(ParentWnd: HWND): Boolean;
begin
  if Assigned(FOnShow) then
    FOnShow(Self);
  var MayClose: Boolean;
  repeat
    Result := RunThemedFileDialog(Self, IsSaving);
    MayClose := True;
    if Result and Assigned(FOnCanClose) then
      FOnCanClose(Self, MayClose);
  until MayClose;
  if Assigned(FOnClose) then
    FOnClose(Self);
end;

{ TSaveDialog }

function TSaveDialog.IsSaving: Boolean;
begin
  Result := True;
end;

{ TOpenPictureDialog }

constructor TOpenPictureDialog.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Filter := GraphicFilter(TGraphic);
end;

{ TSavePictureDialog }

constructor TSavePictureDialog.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Filter := GraphicFilter(TGraphic);
end;

{ TWindowsDialog }

function TWindowsDialog.Execute: Boolean;
begin
  Result := Execute(DialogOwnerWindow);
end;

function TWindowsDialog.Execute(ParentWnd: HWND): Boolean;
begin
  if Assigned(FOnShow) then
    FOnShow(Self);
  Application.ModalStarted;
  try
    Result := Ask(ParentWnd);
  finally
    Application.ModalFinished;
  end;
  if Assigned(FOnClose) then
    FOnClose(Self);
end;

{ TColorDialog }

constructor TColorDialog.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FCustomColors := TStringList.Create;
end;

destructor TColorDialog.Destroy;
begin
  FCustomColors.Free;
  inherited Destroy;
end;

procedure TColorDialog.SetCustomColors(AValue: TStrings);
begin
  FCustomColors.Assign(AValue);
end;

function TColorDialog.Ask(AOwnerWindow: HWND): Boolean;
begin
  var Custom: array[0..15] of COLORREF;
  for var I := 0 to High(Custom) do
    Custom[I] := COLORREF(StrToInt64Def('$' + FCustomColors.Values['Color' + Char(Ord('A') + I)], $FFFFFF) and $FFFFFF);
  var Data := Default(CHOOSECOLORW_);
  Data.lStructSize := SizeOf(Data);
  Data.hwndOwner := AOwnerWindow;
  Data.rgbResult := COLORREF(ColorToRGB(FColor));
  Data.lpCustColors := @Custom[0];
  var Flags: Cardinal := Cardinal(CC_RGBINIT);
  if cdFullOpen in FOptions then
    Flags := Flags or Cardinal(CC_FULLOPEN);
  if cdPreventFullOpen in FOptions then
    Flags := Flags or Cardinal(CC_PREVENTFULLOPEN);
  if cdSolidColor in FOptions then
    Flags := Flags or Cardinal(CC_SOLIDCOLOR);
  if cdAnyColor in FOptions then
    Flags := Flags or Cardinal(CC_ANYCOLOR);
  Data.Flags := CHOOSECOLOR_FLAGS(Flags);
  Result := ChooseColorW(Data);
  if not Result then
    Exit;
  FColor := TColor(Data.rgbResult);
  FCustomColors.BeginUpdate;
  try
    FCustomColors.Clear;
    for var I := 0 to High(Custom) do
      FCustomColors.Add(Format('Color%s=%.6x', [Char(Ord('A') + I), Cardinal(Custom[I])]));
  finally
    FCustomColors.EndUpdate;
  end;
end;

{ TFontDialog }

constructor TFontDialog.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FFont := TFont.Create;
  FOptions := [fdEffects];
end;

destructor TFontDialog.Destroy;
begin
  FFont.Free;
  inherited Destroy;
end;

procedure TFontDialog.SetFont(AValue: TFont);
begin
  FFont.Assign(AValue);
end;

function TFontDialog.Ask(AOwnerWindow: HWND): Boolean;
const
  Flags_: array[TFontDialogOption] of Cardinal = (Cardinal(CF_SCRIPTSONLY), Cardinal(CF_TTONLY), Cardinal(CF_EFFECTS),
    Cardinal(CF_FIXEDPITCHONLY), Cardinal(CF_FORCEFONTEXIST), Cardinal(CF_NOFACESEL), Cardinal(CF_NOOEMFONTS),
    Cardinal(CF_NOSIMULATIONS), Cardinal(CF_NOSIZESEL), Cardinal(CF_NOSTYLESEL), Cardinal(CF_NOVECTORFONTS), 0,
    Cardinal(CF_WYSIWYG), Cardinal(CF_LIMITSIZE), Cardinal(CF_SCALABLEONLY), 0);
begin
  var Screen_ := GetDC(0);
  var PerInch := GetDeviceCaps(Screen_, LOGPIXELSY);
  ReleaseDC(0, Screen_);
  var Face := Default(LOGFONTW);
  Face.lfHeight := -MulDiv(Abs(FFont.Size), PerInch, 72);
  Face.lfWeight := if fsBold in FFont.Style then FW_BOLD else FW_NORMAL;
  Face.lfItalic := Ord(fsItalic in FFont.Style);
  Face.lfUnderline := Ord(fsUnderline in FFont.Style);
  Face.lfStrikeOut := Ord(fsStrikeOut in FFont.Style);
  Face.lfCharSet := FFont.Charset;
  StrPLCopy(@Face.lfFaceName[0], FFont.Name, Length(Face.lfFaceName) - 1);

  var Data := Default(CHOOSEFONTW_);
  Data.lStructSize := SizeOf(Data);
  Data.hwndOwner := AOwnerWindow;
  Data.lpLogFont := @Face;
  Data.rgbColors := COLORREF(ColorToRGB(FFont.Color));
  Data.nSizeMin := FMinFontSize;
  Data.nSizeMax := if FMaxFontSize > 0 then FMaxFontSize else MaxInt;
  var Flags: Cardinal := Cardinal(CF_INITTOLOGFONTSTRUCT);
  for var Option in FOptions do
    Flags := Flags or Flags_[Option];
  if (FMinFontSize > 0) or (FMaxFontSize > 0) then
    Flags := Flags or Cardinal(CF_LIMITSIZE);
  if FDevice <> fdPrinter then
    Flags := Flags or Cardinal(CF_SCREENFONTS);
  if FDevice <> fdScreen then
  begin
    Flags := Flags or Cardinal(CF_PRINTERFONTS);
    Data.hDC := Printer.Handle;
  end;
  Data.Flags := CHOOSEFONT_FLAGS(Flags);
  Result := ChooseFontW(Data);
  if not Result then
    Exit;

  FFont.BeginUpdate;
  try
    FFont.Name := string(PWideChar(@Face.lfFaceName[0]));
    FFont.Size := (Data.iPointSize + 5) div 10;
    FFont.Charset := Face.lfCharSet;
    var Style: TFontStyles := [];
    if Face.lfWeight >= FW_SEMIBOLD then
      Include(Style, fsBold);
    if Face.lfItalic <> 0 then
      Include(Style, fsItalic);
    if Face.lfUnderline <> 0 then
      Include(Style, fsUnderline);
    if Face.lfStrikeOut <> 0 then
      Include(Style, fsStrikeOut);
    FFont.Style := Style;
    if fdEffects in FOptions then
      FFont.Color := TColor(Data.rgbColors);
  finally
    FFont.EndUpdate;
  end;
end;

{ PrintDlg with Printer's settings. They go in as a copy: the dialog may free what it is given, and Printer keeps its own
  when the answer is no }
function CopyOfSettings: HGLOBAL;
begin
  Result := 0;
  if Printer.Printers.Count = 0 then
    Exit;
  var Kept: THandle := 0;
  Printer.GetPrinter(nil, nil, nil, Kept);
  if Kept = 0 then
    Exit;
  var Size := GlobalSize(HGLOBAL(Kept));
  Result := GlobalAlloc(GMEM_MOVEABLE, Size);
  Move(GlobalLock(HGLOBAL(Kept))^, GlobalLock(Result)^, Size);
  GlobalUnlock(HGLOBAL(Kept));
  GlobalUnlock(Result);
end;

{ what a dialog gives back: chosen, it is Printer's from now on }
procedure TakePrinter(AChosen: Boolean; ADevNames, ADevMode: HGLOBAL);
begin
  if AChosen and (ADevNames <> 0) then
  begin
    var Names := PDevNames(GlobalLock(ADevNames));
    try
      Printer.SetPrinter(PWideChar(Names) + Names.wDeviceOffset, nil, nil, THandle(ADevMode));
      ADevMode := 0;
    finally
      GlobalUnlock(ADevNames);
    end;
  end;
  if ADevMode <> 0 then
    GlobalFree(ADevMode);
  if ADevNames <> 0 then
    GlobalFree(ADevNames);
end;

function AskForPrinter(var AData: PRINTDLGW_): Boolean;
begin
  AData.hDevMode := CopyOfSettings;
  Result := PrintDlgW(AData);
  TakePrinter(Result, AData.hDevNames, AData.hDevMode);
end;

{ TDelphiPrintDialog }

function TDelphiPrintDialog.Ask(AOwnerWindow: HWND): Boolean;
begin
  var Data := Default(PRINTDLGW_);
  Data.lStructSize := SizeOf(Data);
  Data.hwndOwner := AOwnerWindow;
  Data.nFromPage := FFromPage;
  Data.nToPage := FToPage;
  Data.nMinPage := FMinPage;
  Data.nMaxPage := FMaxPage;
  { the dialog begins with the number in the printer's settings }
  if (FCopies > 0) and (Printer.Printers.Count > 0) then
    Printer.Copies := FCopies;
  Data.nCopies := if FCopies > 0 then FCopies else 1;
  var Flags: Cardinal := Cardinal(PD_ALLPAGES);
  if FPrintRange = prSelection then
    Flags := Flags or Cardinal(PD_SELECTION);
  if FPrintRange = prPageNums then
    Flags := Flags or Cardinal(PD_PAGENUMS);
  if FCollate then
    Flags := Flags or Cardinal(PD_COLLATE);
  if FPrintToFile then
    Flags := Flags or Cardinal(PD_PRINTTOFILE);
  if not (poPrintToFile in FOptions) then
    Flags := Flags or Cardinal(PD_HIDEPRINTTOFILE);
  if poDisablePrintToFile in FOptions then
    Flags := Flags or Cardinal(PD_DISABLEPRINTTOFILE);
  if not (poPageNums in FOptions) then
    Flags := Flags or Cardinal(PD_NOPAGENUMS);
  if not (poSelection in FOptions) then
    Flags := Flags or Cardinal(PD_NOSELECTION);
  if not (poWarning in FOptions) then
    Flags := Flags or Cardinal(PD_NOWARNING);
  Data.Flags := PRINTDLGEX_FLAGS(Flags);

  Result := AskForPrinter(Data);
  if not Result then
    Exit;
  Flags := Cardinal(Data.Flags);
  FCollate := Flags and Cardinal(PD_COLLATE) <> 0;
  FPrintToFile := Flags and Cardinal(PD_PRINTTOFILE) <> 0;
  FPrintRange := if Flags and Cardinal(PD_SELECTION) <> 0 then prSelection else if Flags and Cardinal(PD_PAGENUMS) <> 0 then prPageNums else prAllPages;
  FFromPage := Data.nFromPage;
  FToPage := Data.nToPage;
  { a driver that makes the copies itself has the number in its settings, and says one here }
  FCopies := if Data.nCopies > 1 then Data.nCopies else Printer.Copies;
  Printer.Copies := FCopies;
end;

{ TPrinterSetupDialog }

function TPrinterSetupDialog.Ask(AOwnerWindow: HWND): Boolean;
begin
  var Data := Default(PRINTDLGW_);
  Data.lStructSize := SizeOf(Data);
  Data.hwndOwner := AOwnerWindow;
  Data.Flags := PRINTDLGEX_FLAGS(Cardinal(PD_PRINTSETUP));
  Result := AskForPrinter(Data);
end;

{ TPageSetupDialog }

const
  WM_PSD_PAGESETUPDLG = $0400;

var
  { the one that is open: Windows' painting hook has no room for it }
  AskingPageSetup: TPageSetupDialog;

function PaintPagePart(AWindow: HWND; AMessage: Cardinal; AWParam: WPARAM; ALParam: LPARAM): NativeUInt; stdcall;
begin
  Result := 0;
  if Assigned(AskingPageSetup) and AskingPageSetup.PaintPart(AMessage, AWParam, ALParam) then
    Result := 1;
end;

constructor TPageSetupDialog.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FOptions := [psoDefaultMinMargins];
  GetDefaults;
end;

function TPageSetupDialog.FlagsOf: Cardinal;
const
  OptionFlags: array[TPageSetupDialogOption] of Cardinal = (Cardinal(PSD_DEFAULTMINMARGINS), Cardinal(PSD_DISABLEMARGINS),
    Cardinal(PSD_DISABLEORIENTATION), Cardinal(PSD_DISABLEPAGEPAINTING), Cardinal(PSD_DISABLEPAPER),
    Cardinal(PSD_DISABLEPRINTER), Cardinal(PSD_MARGINS), Cardinal(PSD_MINMARGINS), Cardinal(PSD_SHOWHELP),
    0 { psoWarning: the other way round }, Cardinal(PSD_NONETWORKBUTTON));
begin
  Result := 0;
  for var Option in FOptions do
    Result := Result or OptionFlags[Option];
  { there is no help for the button to show }
  Result := Result and not Cardinal(PSD_SHOWHELP);
  if not (psoWarning in FOptions) then
    Result := Result or Cardinal(PSD_NOWARNING);
  case FUnits of
    pmInches: Result := Result or Cardinal(PSD_INTHOUSANDTHSOFINCHES);
    pmMillimeters: Result := Result or Cardinal(PSD_INHUNDREDTHSOFMILLIMETERS);
  end;
end;

procedure TPageSetupDialog.TakeSizes(const AData: PAGESETUPDLGW_);
begin
  FPageWidth := AData.ptPaperSize.X;
  FPageHeight := AData.ptPaperSize.Y;
  FMarginLeft := AData.rtMargin.Left;
  FMarginTop := AData.rtMargin.Top;
  FMarginRight := AData.rtMargin.Right;
  FMarginBottom := AData.rtMargin.Bottom;
end;

function TPageSetupDialog.GetDefaults: Boolean;
begin
  Result := False;
  if Printer.Printers.Count = 0 then
    Exit;
  var Data := Default(PAGESETUPDLGW_);
  Data.lStructSize := SizeOf(Data);
  Data.Flags := PAGESETUPDLG_FLAGS(FlagsOf or Cardinal(PSD_RETURNDEFAULT) or Cardinal(PSD_NOWARNING));
  Result := PageSetupDlgW(Data);
  if Result then
  begin
    TakeSizes(Data);
    FMinMarginLeft := Data.rtMinMargin.Left;
    FMinMarginTop := Data.rtMinMargin.Top;
    FMinMarginRight := Data.rtMinMargin.Right;
    FMinMarginBottom := Data.rtMinMargin.Bottom;
  end;
  TakePrinter(False, Data.hDevNames, Data.hDevMode);
end;

function TPageSetupDialog.Ask(AOwnerWindow: HWND): Boolean;
begin
  var Data := Default(PAGESETUPDLGW_);
  Data.lStructSize := SizeOf(Data);
  Data.hwndOwner := AOwnerWindow;
  Data.ptPaperSize := Point(FPageWidth, FPageHeight);
  Data.rtMinMargin := Rect(FMinMarginLeft, FMinMarginTop, FMinMarginRight, FMinMarginBottom);
  Data.rtMargin := Rect(FMarginLeft, FMarginTop, FMarginRight, FMarginBottom);
  Data.hDevMode := CopyOfSettings;
  var Flags := FlagsOf;
  if not (psoDisablePagePainting in FOptions) then
  begin
    Flags := Flags or Cardinal(PSD_ENABLEPAGEPAINTHOOK);
    Data.lpfnPagePaintHook := @PaintPagePart;
  end;
  Data.Flags := PAGESETUPDLG_FLAGS(Flags);
  var Outer := AskingPageSetup;
  AskingPageSetup := Self;
  try
    Result := PageSetupDlgW(Data);
  finally
    AskingPageSetup := Outer;
  end;
  if Result then
    TakeSizes(Data);
  TakePrinter(Result, Data.hDevNames, Data.hDevMode);
end;

{ True: the program drew it }
function TPageSetupDialog.PaintPart(AMessage: Cardinal; AWParam: WPARAM; ALParam: LPARAM): Boolean;
begin
  Result := False;
  if AMessage = WM_PSD_PAGESETUPDLG then
  begin
    if Assigned(FBeforePaint) then
    begin
      { how the paper lies, as WM_PSD_PAGESETUPDLG has it: 1, 3 landscape paper; $B, $19 landscape envelopes }
      var Lying := HiWord(Cardinal(AWParam));
      FBeforePaint(Self, SmallInt(LoWord(Cardinal(AWParam))),
        if (Lying = $1) or (Lying = $3) or (Lying = $B) or (Lying = $19) then poLandscape else poPortrait,
        if Lying >= $B then ptEnvelope else ptPaper, Result);
    end;
    Exit;
  end;
  var Event: TPaintPageEvent := nil;
  case AMessage of
    WM_PSD_FULLPAGERECT: Event := FOnDrawFullPage;
    WM_PSD_MINMARGINRECT: Event := FOnDrawMinMargin;
    WM_PSD_MARGINRECT: Event := FOnDrawMargin;
    WM_PSD_GREEKTEXTRECT: Event := FOnDrawGreekText;
    WM_PSD_ENVSTAMPRECT: Event := FOnDrawEnvStamp;
    WM_PSD_YAFULLPAGERECT: Event := FOnDrawRetAddress;
  end;
  if not Assigned(Event) then
    Exit;
  var Canvas := TCanvas.Create;
  try
    Canvas.Handle := HDC(AWParam);
    try
      Event(Self, Canvas, PRect(ALParam)^, Result);
    finally
      Canvas.Handle := 0;
    end;
  finally
    Canvas.Free;
  end;
end;

initialization
  RegisterFormClasses([TOpenDialog, TSaveDialog, TOpenPictureDialog, TSavePictureDialog, TColorDialog, TFontDialog, TDelphiPrintDialog, TPrinterSetupDialog, TPageSetupDialog], 'Delphi');

end.
