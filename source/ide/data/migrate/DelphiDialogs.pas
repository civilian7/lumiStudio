unit DelphiDialogs;

{ Delphi's dialogs as components of a form, for a converted project: TOpenDialog, TSaveDialog and those for pictures,
  TColorDialog, TFontDialog, TPrintDialog and TPrinterSetupDialog, each with Delphi's properties and Execute: Boolean.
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

implementation

uses
  Winapi.CommDlg, Vcl.CommonDialogs, Vcl.Forms, Vcl.FormFile, Vcl.Printers;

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
  Result := Execute(GetActiveWindow);
end;

function TWindowsDialog.Execute(ParentWnd: HWND): Boolean;
begin
  if Assigned(FOnShow) then
    FOnShow(Self);
  Result := Ask(ParentWnd);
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
function AskForPrinter(var AData: PRINTDLGW_): Boolean;
begin
  if Printer.Printers.Count > 0 then
  begin
    var Kept: THandle := 0;
    Printer.GetPrinter(nil, nil, nil, Kept);
    if Kept <> 0 then
    begin
      var Size := GlobalSize(HGLOBAL(Kept));
      AData.hDevMode := GlobalAlloc(GMEM_MOVEABLE, Size);
      Move(GlobalLock(HGLOBAL(Kept))^, GlobalLock(AData.hDevMode)^, Size);
      GlobalUnlock(HGLOBAL(Kept));
      GlobalUnlock(AData.hDevMode);
    end;
  end;
  Result := PrintDlgW(AData);
  if Result and (AData.hDevNames <> 0) then
  begin
    var Names := PDevNames(GlobalLock(AData.hDevNames));
    try
      Printer.SetPrinter(PWideChar(Names) + Names.wDeviceOffset, nil, nil, THandle(AData.hDevMode));
      { Printer's from now on }
      AData.hDevMode := 0;
    finally
      GlobalUnlock(AData.hDevNames);
    end;
  end;
  if AData.hDevMode <> 0 then
    GlobalFree(AData.hDevMode);
  if AData.hDevNames <> 0 then
    GlobalFree(AData.hDevNames);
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

initialization
  RegisterFormClasses([TOpenDialog, TSaveDialog, TOpenPictureDialog, TSavePictureDialog, TColorDialog, TFontDialog, TDelphiPrintDialog, TPrinterSetupDialog], 'Delphi');

end.
