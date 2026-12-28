unit IdeSplash;

{ lumiStudio's splash (Delphi's): the product's name and codename on a picture - Seoul at the right: Namsan with its
  tower over the city at dusk, for the codename (res\splash-<scale>.png, tools\gen-splash.py: one of the splash's own size for each scale of the screen) - the
  version and build under the name, and a status line at the bottom that says what the start is doing. The texts are
  painted over the picture: they change with the language and the start's steps. }

interface

uses
  System.UITypes, System.SysUtils, System.Classes, System.Types, System.Math, Winapi.Windows, Winapi.Messages,
  Winapi.D2D1, Vcl.WinControls, Vcl.Controls, Vcl.Direct2D;

type
  TIdeSplash = class(TCustomControl)
  private
    FTitle: string;
    FCodename: string;
    FDetail: string;
    FStatus: string;
    procedure SetStatus(const AValue: string);
  protected
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    constructor Create(AOwner: TComponent); override;
    property Title: string read FTitle write FTitle;
    property Codename: string read FCodename write FCodename;
    { the version and the build, under the name }
    property Detail: string read FDetail write FDetail;
    { what the start does now: drawn at once (the start does not pump messages between its steps) }
    property Status: string read FStatus write SetStatus;
    { a click on it: the IDE hides it then (it stays until clicked) }
    property OnClick;
  end;

  { About's badge (Delphi's helmet): the program's icon - Blaise Pascal's portrait - as large as the control }
  TIdeEmblem = class(TCustomControl)
  protected
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  end;

  { the update dialog's head: a blue field, the program's icon, "a new version", and the version now -> the new one
    as two pills }
  TIdeUpdateBanner = class(TCustomControl)
  private
    FTitle: string;
    FOldVersion: string;
    FNewVersion: string;
  protected
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    property Title: string read FTitle write FTitle;
    property OldVersion: string read FOldVersion write FOldVersion;
    property NewVersion: string read FNewVersion write FNewVersion;
  end;

  { About's backdrop: the splash's Namsan, its tower and the city, faint in one grey at the bottom right, under the
    text }
  TIdeSeoulBackdrop = class(TCustomControl)
  protected
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  end;

{ where the IDE's main window will open: AWindowPlace is the options' windowPlace ("left,top,right,bottom,maximized",
  the normal place); maximized, its monitor's work area; none, or off every monitor (one unplugged since), the
  primary monitor's work area }
function MainWindowArea(const AWindowPlace: string): TRect;

implementation

function MainWindowArea(const AWindowPlace: string): TRect;
begin
  var Info: MONITORINFO;
  Info.cbSize := SizeOf(Info);
  var Primary: TPoint := Point(0, 0);
  GetMonitorInfo(MonitorFromPoint(Primary, MONITOR_DEFAULTTOPRIMARY), @Info);
  Result := Info.rcWork;
  var Parts := AWindowPlace.Split([',']);
  if Length(Parts) <> 5 then
    Exit;
  var Place := Rect(StrToIntDef(Parts[0], 0), StrToIntDef(Parts[1], 0), StrToIntDef(Parts[2], 0), StrToIntDef(Parts[3], 0));
  var Monitor := MonitorFromRect(@Place, MONITOR_DEFAULTTONULL);
  if (Place.Width < 200) or (Place.Height < 150) or (Monitor = 0) then
    Exit;
  if Parts[4] = '1' then
  begin
    if GetMonitorInfo(Monitor, @Info) then
      Result := Info.rcWork;
  end
  else
    Result := Place;
end;

const
  { the field: deep blue-grey, lighter toward the bottom; the codename in blue }
  FieldTop = TColor($3A2A1E);
  FieldBottom = TColor($5A4330);
  AccentBlue = TColor($E0A040);
  TextWhite = TColor($FFFFFF);
  TextMuted = TColor($D8C8B8);

constructor TIdeSplash.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FTitle := 'lumiStudio';
end;

procedure TIdeSplash.SetStatus(const AValue: string);
begin
  FStatus := AValue;
  Invalidate;
  { painted now: the start is busy and the message loop has not begun }
  if HandleAllocated then
    UpdateWindow(Handle);
end;

procedure TIdeSplash.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  var Unit_ := CurrentPPI / 96;
  var Margin := Round(40 * Unit_);
  var FontName := Font.Name;
  { the picture (the field's gradient is its fallback) }
  { the picture of the screen's scale: the smallest that is not under it (300 at most) }
  var Scale := CurrentPPI * 100 div 96;
  var Percent := 300;
  for var Candidate in [300, 200, 150, 125, 100] do
    if Candidate >= Scale then
      Percent := Candidate;
  var Picture := ACanvas.CreateBitmapFromResource('SPLASHIMAGE' + IntToStr(Percent));
  if Picture <> nil then
    ACanvas.DrawBitmap(Picture, ClientRect, 1, bqHighCubic)
  else
    ACanvas.FillGradientRect(ClientRect, FieldTop, FieldBottom, True);
  { the name and the codename }
  ACanvas.SetFont(FontName, 34, True);
  ACanvas.DrawTextRect(Rect(Margin, Round(64 * Unit_), ClientWidth - Margin, Round(124 * Unit_)), FTitle,
    taLeftJustify, TextWhite, 1, 0);
  ACanvas.SetFont(FontName, 15);
  ACanvas.DrawTextRect(Rect(Margin + Round(3 * Unit_), Round(124 * Unit_), ClientWidth - Margin, Round(152 * Unit_)), FCodename,
    taLeftJustify, AccentBlue, 1, 0);
  { the version and the build }
  ACanvas.SetFont(FontName, 9.5);
  ACanvas.DrawTextRect(Rect(Margin, ClientHeight - Round(84 * Unit_), ClientWidth - Margin, ClientHeight - Round(62 * Unit_)),
    FDetail, taLeftJustify, TextMuted, 1, 0);
  { the status line, over a thin rule }
  ACanvas.DrawLine(Margin, ClientHeight - Round(50 * Unit_), ClientWidth - Margin, ClientHeight - Round(50 * Unit_), TextMuted, 0.35);
  ACanvas.SetFont(FontName, 9);
  ACanvas.DrawTextRect(Rect(Margin, ClientHeight - Round(44 * Unit_), ClientWidth - Margin, ClientHeight - Round(20 * Unit_)),
    FStatus, taLeftJustify, TextWhite, 0.9, 0);
end;

procedure TIdeEmblem.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { the icon's image nearest the size (the file has 128 and 256), scaled to it }
  var Side := Min(ClientWidth, ClientHeight);
  var Icon := LoadImage(MainInstance, 'MAINICON', IMAGE_ICON, Side, Side, LR_DEFAULTCOLOR);
  if Icon = 0 then
    Exit;
  try
    var Picture := ACanvas.CreateBitmapFromHIcon(Icon);
    if Picture <> nil then
      ACanvas.DrawBitmap(Picture, Rect((ClientWidth - Side) div 2, (ClientHeight - Side) div 2, (ClientWidth + Side) div 2,
        (ClientHeight + Side) div 2), 1, bqHighCubic);
  finally
    DestroyIcon(Icon);
  end;
end;

procedure TIdeUpdateBanner.DoPaintD2D(ACanvas: TD2DCanvas);
const
  FieldTop = TColor($F6823B);
  FieldBottom = TColor($D2501E);
begin
  var Unit_ := CurrentPPI / 96;
  var FontName := Font.Name;
  ACanvas.FillGradientRect(ClientRect, FieldTop, FieldBottom, True);
  { the icon on a rounded tile, as the program's own }
  var Side := Round(64 * Unit_);
  var Left := (ClientWidth - Side) div 2;
  var Top := Round(24 * Unit_);
  var Icon := LoadImage(MainInstance, 'MAINICON', IMAGE_ICON, Side, Side, LR_DEFAULTCOLOR);
  if Icon <> 0 then
    try
      var Picture := ACanvas.CreateBitmapFromHIcon(Icon);
      if Picture <> nil then
        ACanvas.DrawBitmap(Picture, Rect(Left, Top, Left + Side, Top + Side), 1, bqHighCubic);
    finally
      DestroyIcon(Icon);
    end;
  { "a new version" }
  ACanvas.SetFont(FontName, 15, True);
  ACanvas.DrawTextRect(Rect(0, Top + Side + Round(16 * Unit_), ClientWidth, Top + Side + Round(44 * Unit_)), FTitle,
    taCenter, TextWhite, 1, 0);
  { the two pills and the arrow between them }
  ACanvas.SetFont(FontName, 9.5, True);
  var PillHeight := Round(24 * Unit_);
  var PillWidth := Round(76 * Unit_);
  var ArrowWidth := Round(28 * Unit_);
  var PillTop := Top + Side + Round(54 * Unit_);
  var Start := (ClientWidth - (2 * PillWidth + ArrowWidth)) div 2;
  var OldPill := Rect(Start, PillTop, Start + PillWidth, PillTop + PillHeight);
  var NewPill := Rect(Start + PillWidth + ArrowWidth, PillTop, Start + 2 * PillWidth + ArrowWidth, PillTop + PillHeight);
  ACanvas.FillRoundRect(OldPill, PillHeight div 2, TextWhite, 0.22);
  ACanvas.DrawTextRect(OldPill, FOldVersion, taCenter, TextWhite, 1, 0);
  ACanvas.FillRoundRect(NewPill, PillHeight div 2, TextWhite, 1);
  ACanvas.DrawTextRect(NewPill, FNewVersion, taCenter, TColor($D2501E), 1, 0);
  ACanvas.DrawTextRect(Rect(OldPill.Right, PillTop, NewPill.Left, PillTop + PillHeight), #$2192, taCenter, TextWhite, 1, 0);
end;

procedure TIdeSeoulBackdrop.DoPaintD2D(ACanvas: TD2DCanvas);
const
  { the picture's opacity over the dialog (its layers' own are in the picture) }
  Fade = 0.2;
begin
  { res\about-backdrop.png (tools\gen-about-backdrop.py): its height the control's, at the bottom right }
  var Picture := ACanvas.CreateBitmapFromResource('ABOUTBACKDROP');
  if Picture = nil then
    Exit;
  var Size: TD2D1SizeU;
  Picture.GetPixelSize(Size);
  if Size.height = 0 then
    Exit;
  var Wide := Round(ClientHeight * Size.width / Size.height);
  ACanvas.DrawBitmap(Picture, Rect(ClientWidth - Wide, 0, ClientWidth, ClientHeight), Fade, bqHighCubic);
end;

end.
