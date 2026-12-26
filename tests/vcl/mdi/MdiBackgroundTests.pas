/// <summary>
///   The picture behind the children of an MDI main form (MDIBackground, MDIBackgroundStyle): what is on the screen,
///   point by point, and what the form file says.
/// </summary>
/// <remarks>
///   LUMI_KEEP_SHOTS=<folder> keeps the pictures the tests look at. LUMI_MDI_TIMES=1 measures the drawing as well.
/// </remarks>
unit MdiBackgroundTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.UITypes,
  System.Types,
  Winapi.Windows,
  Winapi.Messages,
  fpcunit,
  testregistry,
  Vcl.Base.Graphics,
  Vcl.Base.Controls,
  Vcl.Base.Forms,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Graphics,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.Forms,
  Vcl.Mdi,
  Vcl.Panel;
{$ENDREGION}

type
  TMdiBackgroundTests = class(TTestCase)
  private
    FMain: TForm;
    FShot: Vcl.Graphics.TBitmap;
    FFolder: string;
    FPaints: Integer;
    function  Client: TMdiClient;
    procedure Pump;
    procedure CountPaint(ASender: TObject; ACanvas: TD2DCanvas; var ADefault: Boolean);
    { the window as it is on the screen, kept as AName.bmp }
    procedure Shoot(const AName: string; AForm: TCustomForm = nil);
    { the color ($RRGGBB) at a point of the MDI area, in its units }
    function  ColorAt(AX, AY: Single): Cardinal;
    procedure CheckColor(const AWhat: string; AExpected: Cardinal; AX, AY: Single);
    procedure CheckPlain(const AWhat: string; AX, AY: Single);
    function  PlainColor: Cardinal;
    { a picture's file in the tests' own folder }
    function  PictureFile(const AName: string; const ABytes: TBytes): string;
    procedure Load(const AName: string; const ABytes: TBytes);
    procedure CheckQuadrantsStretched(const AWhat: string);
    procedure CheckQuadrantsCentered(const AWhat: string);
    function  NewChild(AWidth, AHeight: Integer): TForm;
    { where the children's frames are, how far the area is scrolled and how much of it is seen }
    function  Places(const AChildren: TArray<TForm>): string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Nothing_IsTheColorItWas;
    procedure Tile_RepeatsFromTheTopLeft;
    procedure Tile_OnePoint_FillsTheArea;
    procedure Tile_LargerThanTheArea_ShowsItsTopLeft;
    procedure Stretch_FillsTheWholeArea;
    procedure Center_IsTheSizeOfThePicture;
    procedure Center_LargerThanTheArea_ShowsItsMiddle;
    procedure EveryStyle_FollowsTheSizeOfTheWindow;
    procedure Transparent_ShowsTheColorUnderIt;
    procedure Svg_InEveryStyle;
    procedure Magnified_IsAsMuchLarger;
    procedure Changed_IsSeenAtOnce;
    procedure NotAPicture_DrawsNothing;
    procedure VeryLarge_IsDrawn;
    procedure Maximized_CoversIt_AndItComesBack;
    procedure Children_StayWhereTheyWere;
    procedure Idle_DoesNotPaintAgain;
    procedure NewTarget_ThePictureIsMadeAgain;
    procedure OrdinaryForm_ShowsNothing;
    procedure FormFile_SavedAndReadBack;
    procedure FormFile_EmptyIsNotWritten;
    procedure Designer_ShowsItWhereTheAreaWillBe;
    procedure Inspector_EditsIt;
    procedure Times;
  end;

implementation

{$REGION 'uses'}
uses
  System.NetEncoding,
  System.IOUtils,
  Vcl.FormFile,
  Vcl.FormFile.Design,
  Vcl.FormFile.Surface,
  Vcl.Inspector,
  Vcl.Inspector.Types,
  Vcl.Inspector.Editors,
  Vcl.Inspector.Dialogs,
  Vcl.Themes;
{$ENDREGION}

const
  Red = $FF0000;
  Lime = $00FF00;
  Blue = $0000FF;
  Yellow = $FFFF00;
  Magenta = $FF00FF;
  TopPanelHeight = 40;

  { 32 x 32: red and lime over blue and yellow }
  Quadrants = 'iVBORw0KGgoAAAANSUhEUgAAACAAAAAgCAYAAABzenr0AAAANUlEQVR42u3OsQ0AMAwCMP5/Os0PVMpiEDPOJNPsQwEAAAAAAACO' +
    'AeX/JtUAAAAAAAAAzgEPKMv3eUpmLE8AAAAASUVORK5CYII=';
  { 32 x 32: the left half transparent, the right one magenta }
  HalfTransparent = 'iVBORw0KGgoAAAANSUhEUgAAACAAAAAgCAYAAABzenr0AAAAL0lEQVR42u3OsQ0AAAzCMP5/mh7B0MWRsjsZa9rlAAAAAAAAAAAA' +
    'AAAAAAAAfAMOOM76TIpavW0AAAAASUVORK5CYII=';
  { 1 x 1, red }
  OnePoint = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP4z8DwHwAFAAH/VscvDQAAAABJRU5ErkJggg==';
  QuadrantsSvg = '<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32" viewBox="0 0 32 32">' +
    '<rect width="16" height="16" fill="#ff0000"/><rect x="16" width="16" height="16" fill="#00ff00"/>' +
    '<rect y="16" width="16" height="16" fill="#0000ff"/><rect x="16" y="16" width="16" height="16" fill="#ffff00"/></svg>';

type
  TPaintingForm = class(TForm);
  { VisibleItems is protected }
  TOpenInspector = class(TObjectInspector);
  { SetDesigning is protected }
  TDesigningForm = class(TFormSurface);

function Bytes(const ABase64: string): TBytes;
begin
  Result := TNetEncoding.Base64.DecodeStringToBytes(ABase64);
end;

{ a 24 bit .bmp: the left half red, the right half lime }
function WideBitmap(AWidth, AHeight: Integer): TBytes;
begin
  var Row := (AWidth * 3 + 3) and not 3;
  SetLength(Result, 54 + Row * AHeight);
  FillChar(Result[0], Length(Result), 0);
  Result[0] := Ord('B');
  Result[1] := Ord('M');
  PInteger(@Result[2])^ := Length(Result);
  PInteger(@Result[10])^ := 54;
  PInteger(@Result[14])^ := 40;
  PInteger(@Result[18])^ := AWidth;
  PInteger(@Result[22])^ := AHeight;
  Result[26] := 1;
  Result[28] := 24;
  for var I := 0 to AHeight - 1 do
    for var J := 0 to AWidth - 1 do
      Result[54 + I * Row + J * 3 + (if J < AWidth div 2 then 2 else 1)] := 255;
end;

function Near(AColor, AExpected: Cardinal; ATolerance: Integer = 8): Boolean;
begin
  Result := True;
  for var I := 0 to 2 do
    if Abs(Integer((AColor shr (I * 8)) and $FF) - Integer((AExpected shr (I * 8)) and $FF)) > ATolerance then
      Exit(False);
end;

{ TMdiBackgroundTests }

procedure TMdiBackgroundTests.SetUp;
begin
  Vcl.Base.Forms.Application.Unattended := True;
  FFolder := IncludeTrailingPathDelimiter(TPath.Combine(ExtractFilePath(ParamStr(0)), 'background'));
  ForceDirectories(FFolder);
  FShot := Vcl.Graphics.TBitmap.Create;
  FPaints := 0;

  FMain := TForm.CreateNew(nil);
  FMain.Caption := 'MDI background';
  FMain.FormStyle := fsMDIForm;
  FMain.SetBounds(0, 0, 800, 600 + TopPanelHeight);

  var TopPanel := TPanel.Create(FMain);
  TopPanel.Parent := FMain;
  TopPanel.Align := alTop;
  TopPanel.Height := TopPanelHeight;

  Vcl.Base.Forms.Application.SetMainForm(FMain);
  FMain.Show;
  Pump;
  Client.OnAfterPaint := CountPaint;
end;

procedure TMdiBackgroundTests.TearDown;
begin
  Vcl.Base.Forms.Application.SetMainForm(nil);
  FreeAndNil(FMain);
  FreeAndNil(FShot);
  Pump;
end;

function TMdiBackgroundTests.Client: TMdiClient;
begin
  Result := FMain.MdiClient;
end;

procedure TMdiBackgroundTests.Pump;
begin
  Vcl.Base.Forms.Application.ProcessMessages;
  CheckSynchronize;
  Vcl.Base.Forms.Application.ProcessMessages;
end;

procedure TMdiBackgroundTests.CountPaint(ASender: TObject; ACanvas: TD2DCanvas; var ADefault: Boolean);
begin
  Inc(FPaints);
end;

procedure TMdiBackgroundTests.Shoot(const AName: string; AForm: TCustomForm);
begin
  var Form: TCustomForm := FMain;
  if Assigned(AForm) then
    Form := AForm;
  var Folder := GetEnvironmentVariable('LUMI_KEEP_SHOTS');
  if Folder = '' then
    Folder := FFolder;
  ForceDirectories(Folder);
  var FileName := TPath.Combine(Folder, AName + '.bmp');
  Form.SaveScreenshot(FileName);
  FShot.LoadFromFile(FileName);
end;

function TMdiBackgroundTests.ColorAt(AX, AY: Single): Cardinal;
begin
  var Column := Trunc(AX * FMain.Scale);
  var Row := Trunc((AY + TopPanelHeight) * FMain.Scale);
  AssertTrue(Format('%d, %d is inside the picture', [Column, Row]), (Column >= 0) and (Row >= 0) and
    (Column < FShot.Width) and (Row < FShot.Height));
  var Line := PByte(FShot.ScanLine[Row]) + Column * (if FShot.PixelFormat = pf24bit then 3 else 4);
  Result := (Cardinal(Line[2]) shl 16) or (Cardinal(Line[1]) shl 8) or Line[0];
end;

procedure TMdiBackgroundTests.CheckColor(const AWhat: string; AExpected: Cardinal; AX, AY: Single);
begin
  var Color := ColorAt(AX, AY);
  AssertTrue(Format('%s at %g, %g: #%.6x expected, #%.6x found', [AWhat, AX, AY, AExpected, Color]), Near(Color, AExpected));
end;

function TMdiBackgroundTests.PlainColor: Cardinal;
begin
  var Color := Vcl.Graphics.ColorToRGB(Theme('bg.tertiary'));
  Result := (Cardinal(GetRValue(Color)) shl 16) or (Cardinal(GetGValue(Color)) shl 8) or GetBValue(Color);
end;

procedure TMdiBackgroundTests.CheckPlain(const AWhat: string; AX, AY: Single);
begin
  CheckColor(AWhat, PlainColor, AX, AY);
end;

function TMdiBackgroundTests.PictureFile(const AName: string; const ABytes: TBytes): string;
begin
  Result := FFolder + AName;
  TFile.WriteAllBytes(Result, ABytes);
end;

procedure TMdiBackgroundTests.Load(const AName: string; const ABytes: TBytes);
begin
  FMain.MDIBackground.LoadFromFile(PictureFile(AName, ABytes));
  Pump;
end;

function TMdiBackgroundTests.NewChild(AWidth, AHeight: Integer): TForm;
begin
  Result := TForm.CreateNew(FMain);
  Result.Caption := 'Child';
  Result.Width := AWidth;
  Result.Height := AHeight;
  Result.FormStyle := fsMDIChild;
end;

function TMdiBackgroundTests.Places(const AChildren: TArray<TForm>): string;
begin
  Result := Format('%d %d %d', [Client.ScrollLeft, Client.ClientWidth, Client.ClientHeight]);
  for var Child in AChildren do
    Result := Result + Format(' / %g %g %g %g', [Double(Child.MdiFrame.Left), Double(Child.MdiFrame.Top),
      Double(Child.MdiFrame.Width), Double(Child.MdiFrame.Height)]);
end;

procedure TMdiBackgroundTests.CheckQuadrantsStretched(const AWhat: string);
begin
  var Right: Single := Client.Width - 3;
  var Bottom: Single := Client.Height - 3;
  CheckColor(AWhat + ', the top left corner', Red, 2, 2);
  CheckColor(AWhat + ', the top right corner', Lime, Right, 2);
  CheckColor(AWhat + ', the bottom left corner', Blue, 2, Bottom);
  CheckColor(AWhat + ', the bottom right corner', Yellow, Right, Bottom);
  { the halves meet in the middle of the area, blended over one point of the picture at most }
  CheckColor(AWhat + ', left of the middle', Red, Client.Width * 0.46, Client.Height * 0.46);
  CheckColor(AWhat + ', right of the middle', Yellow, Client.Width * 0.54, Client.Height * 0.54);
end;

procedure TMdiBackgroundTests.CheckQuadrantsCentered(const AWhat: string);
begin
  var MiddleX: Single := Client.Width / 2;
  var MiddleY: Single := Client.Height / 2;
  CheckColor(AWhat, Red, MiddleX - 8, MiddleY - 8);
  CheckColor(AWhat, Lime, MiddleX + 8, MiddleY - 8);
  CheckColor(AWhat, Blue, MiddleX - 8, MiddleY + 8);
  CheckColor(AWhat, Yellow, MiddleX + 8, MiddleY + 8);
  CheckColor(AWhat + ', inside its edge', Red, MiddleX - 14, MiddleY - 14);
  CheckPlain(AWhat + ', left of it', MiddleX - 19, MiddleY);
  CheckPlain(AWhat + ', right of it', MiddleX + 19, MiddleY);
  CheckPlain(AWhat + ', over it', MiddleX, MiddleY - 19);
  CheckPlain(AWhat + ', under it', MiddleX, MiddleY + 19);
  CheckPlain(AWhat + ', in the corner', 3, 3);
end;

procedure TMdiBackgroundTests.Nothing_IsTheColorItWas;
begin
  AssertTrue('empty to begin with', FMain.MDIBackground.Empty);
  AssertTrue('tiles to begin with', FMain.MDIBackgroundStyle = mdbTile);
  for var Style := Low(TMdiBackgroundStyle) to High(TMdiBackgroundStyle) do
  begin
    FMain.MDIBackgroundStyle := Style;
    Pump;
    Shoot('empty');
    CheckPlain('no picture', 3, 3);
    CheckPlain('no picture', 400, 300);
    CheckPlain('no picture', 796, 596);
  end;
end;

procedure TMdiBackgroundTests.Tile_RepeatsFromTheTopLeft;
begin
  Load('quadrants.png', Bytes(Quadrants));
  Shoot('tile');
  for var I := 0 to 24 do
    for var J := 0 to 17 do
    begin
      CheckColor('tile', Red, I * 32 + 8, J * 32 + 8);
      CheckColor('tile', Lime, I * 32 + 24, J * 32 + 8);
      CheckColor('tile', Blue, I * 32 + 8, J * 32 + 24);
      CheckColor('tile', Yellow, I * 32 + 24, J * 32 + 24);
    end;
end;

procedure TMdiBackgroundTests.Tile_OnePoint_FillsTheArea;
begin
  Load('point.png', Bytes(OnePoint));
  Shoot('tile-one-point');
  CheckColor('one point', Red, 1, 1);
  CheckColor('one point', Red, 401, 299);
  CheckColor('one point', Red, 798, 598);
end;

procedure TMdiBackgroundTests.Tile_LargerThanTheArea_ShowsItsTopLeft;
begin
  Load('wide.bmp', WideBitmap(1400, 900));
  Shoot('tile-large');
  CheckColor('its left half', Red, 2, 2);
  CheckColor('its left half', Red, 690, 590);
  CheckColor('its right half', Lime, 710, 590);
end;

procedure TMdiBackgroundTests.Stretch_FillsTheWholeArea;
begin
  FMain.MDIBackgroundStyle := mdbStretch;
  Load('quadrants.png', Bytes(Quadrants));
  Shoot('stretch');
  CheckQuadrantsStretched('stretched');
end;

procedure TMdiBackgroundTests.Center_IsTheSizeOfThePicture;
begin
  FMain.MDIBackgroundStyle := mdbCenter;
  Load('quadrants.png', Bytes(Quadrants));
  Shoot('center');
  CheckQuadrantsCentered('centered');
end;

procedure TMdiBackgroundTests.Center_LargerThanTheArea_ShowsItsMiddle;
begin
  FMain.MDIBackgroundStyle := mdbCenter;
  Load('wide.bmp', WideBitmap(1400, 900));
  Shoot('center-large');
  CheckColor('left of the middle', Red, 390, 300);
  CheckColor('right of the middle', Lime, 410, 300);
  CheckColor('the corner', Red, 2, 2);
  CheckColor('the corner', Lime, 797, 597);
end;

procedure TMdiBackgroundTests.EveryStyle_FollowsTheSizeOfTheWindow;
begin
  Load('quadrants.png', Bytes(Quadrants));
  for var Size in [Point(500, 300), Point(901, 555), Point(200, 700)] do
  begin
    FMain.SetBounds(0, 0, Size.X, Size.Y + TopPanelHeight);

    FMain.MDIBackgroundStyle := mdbStretch;
    Pump;
    AssertEquals('the area is as wide as the window', Size.X, Client.Width);
    Shoot(Format('stretch-%dx%d', [Size.X, Size.Y]));
    CheckQuadrantsStretched('resized');

    FMain.MDIBackgroundStyle := mdbCenter;
    Pump;
    Shoot(Format('center-%dx%d', [Size.X, Size.Y]));
    CheckQuadrantsCentered('resized');

    FMain.MDIBackgroundStyle := mdbTile;
    Pump;
    Shoot(Format('tile-%dx%d', [Size.X, Size.Y]));
    CheckColor('resized, the first tile', Red, 8, 8);
    CheckColor('resized, the last whole tile', Yellow, (Size.X div 32) * 32 - 8, (Size.Y div 32) * 32 - 8);
  end;
end;

procedure TMdiBackgroundTests.Transparent_ShowsTheColorUnderIt;
begin
  Load('half.png', Bytes(HalfTransparent));
  Shoot('tile-transparent');
  CheckPlain('tile, transparent', 8, 8);
  CheckColor('tile, opaque', Magenta, 24, 8);
  CheckPlain('tile, transparent', 32 * 9 + 8, 32 * 5 + 8);

  FMain.MDIBackgroundStyle := mdbStretch;
  Pump;
  Shoot('stretch-transparent');
  CheckPlain('stretch, transparent', 100, 300);
  CheckColor('stretch, opaque', Magenta, 700, 300);

  FMain.MDIBackgroundStyle := mdbCenter;
  Pump;
  Shoot('center-transparent');
  CheckPlain('center, transparent', 392, 300);
  CheckColor('center, opaque', Magenta, 408, 300);
end;

procedure TMdiBackgroundTests.Svg_InEveryStyle;
begin
  Load('quadrants.svg', TEncoding.UTF8.GetBytes(QuadrantsSvg));
  AssertEquals('its width', 32, FMain.MDIBackground.Width);
  AssertEquals('its height', 32, FMain.MDIBackground.Height);
  Shoot('svg-tile');
  CheckColor('tile', Red, 32 * 7 + 8, 32 * 4 + 8);
  CheckColor('tile', Yellow, 32 * 7 + 24, 32 * 4 + 24);

  FMain.MDIBackgroundStyle := mdbStretch;
  Pump;
  Shoot('svg-stretch');
  CheckQuadrantsStretched('SVG');
  { shapes, not enlarged points: the halves meet sharply }
  CheckColor('SVG, just left of the middle', Red, 396, 100);
  CheckColor('SVG, just right of the middle', Lime, 404, 100);

  { its bitmap is kept for a size near by, made again for another }
  for var I := 1 to 6 do
  begin
    FMain.SetBounds(0, 0, 800 + I * 90, 600 + TopPanelHeight);
    Pump;
  end;
  Shoot('svg-stretch-resized');
  CheckQuadrantsStretched('SVG, resized');

  FMain.MDIBackgroundStyle := mdbCenter;
  Pump;
  Shoot('svg-center');
  CheckQuadrantsCentered('SVG');
end;

procedure TMdiBackgroundTests.Magnified_IsAsMuchLarger;
begin
  { as a display at 150% does: the units stay, a unit is 1.5 pixels }
  var Usual := FMain.Scale;
  FMain.Zoom := 1.5;
  Pump;
  AssertEquals('pixels a unit', Usual * 1.5, FMain.Scale, 0.001);
  for var Extension in ['.png', '.svg'] do
  begin
    FMain.MDIBackgroundStyle := mdbTile;
    if Extension = '.svg' then
      Load('quadrants.svg', TEncoding.UTF8.GetBytes(QuadrantsSvg))
    else
      Load('quadrants.png', Bytes(Quadrants));
    Shoot('magnified-tile' + Extension.Replace('.', '-'));
    CheckColor('tile' + Extension, Red, 32 * 5 + 8, 32 * 3 + 8);
    CheckColor('tile' + Extension, Yellow, 32 * 5 + 24, 32 * 3 + 24);

    FMain.MDIBackgroundStyle := mdbCenter;
    Pump;
    Shoot('magnified-center' + Extension.Replace('.', '-'));
    CheckQuadrantsCentered('center' + Extension);
  end;
end;

procedure TMdiBackgroundTests.Changed_IsSeenAtOnce;
begin
  FMain.MDIBackgroundStyle := mdbStretch;
  Load('quadrants.png', Bytes(Quadrants));
  FPaints := 0;
  Load('point.png', Bytes(OnePoint));
  AssertTrue('painted without being asked to', FPaints > 0);
  Shoot('changed');
  CheckColor('the new picture', Red, 790, 590);

  FPaints := 0;
  FMain.MDIBackgroundStyle := mdbCenter;
  Pump;
  AssertTrue('another style: painted', FPaints > 0);

  FPaints := 0;
  FMain.MDIBackground.Clear;
  Pump;
  AssertTrue('cleared: painted', FPaints > 0);
  Shoot('cleared');
  CheckPlain('cleared', 400, 300);

  { from another picture }
  var Other := Vcl.Base.Graphics.TPicture.Create;
  try
    Other.LoadFromBytes(Bytes(OnePoint));
    FMain.MDIBackgroundStyle := mdbTile;
    FMain.MDIBackground := Other;
  finally
    Other.Free;
  end;
  Pump;
  Shoot('assigned');
  CheckColor('assigned', Red, 400, 300);
end;

procedure TMdiBackgroundTests.NotAPicture_DrawsNothing;
begin
  { a text, a picture cut short, nothing at all }
  var Cut := Copy(Bytes(Quadrants), 0, 60);
  for var Content in [TEncoding.UTF8.GetBytes('this is not a picture'), Cut, TBytes(nil),
      TEncoding.UTF8.GetBytes('<svg'), TEncoding.UTF8.GetBytes('<svg width="0" height="0"></svg>')] do
    for var Style := Low(TMdiBackgroundStyle) to High(TMdiBackgroundStyle) do
    begin
      FMain.MDIBackgroundStyle := Style;
      Load('broken.png', Content);
      Shoot('broken');
      CheckPlain('nothing drawn', 5, 5);
      CheckPlain('nothing drawn', 400, 300);
    end;

  Load('quadrants.png', Bytes(Quadrants));
  Shoot('after-broken');
  CheckColor('a good one after it', Red, 392, 292);
end;

procedure TMdiBackgroundTests.VeryLarge_IsDrawn;
begin
  { wider than any Direct2D bitmap (16384) }
  FMain.MDIBackgroundStyle := mdbStretch;
  Load('verywide.bmp', WideBitmap(20000, 40));
  AssertEquals('its size is its own', 20000, FMain.MDIBackground.Width);
  Shoot('stretch-very-wide');
  CheckColor('left', Red, 380, 300);
  CheckColor('right', Lime, 420, 300);

  FMain.MDIBackgroundStyle := mdbCenter;
  Pump;
  Shoot('center-very-wide');
  CheckColor('left', Red, 390, 300);
  CheckColor('right', Lime, 410, 300);
  CheckPlain('above', 390, 270);

  FMain.MDIBackgroundStyle := mdbTile;
  Pump;
  Shoot('tile-very-wide');
  CheckColor('every row', Red, 2, 2);
  CheckColor('every row', Red, 790, 590);
end;

procedure TMdiBackgroundTests.Maximized_CoversIt_AndItComesBack;
begin
  Load('quadrants.png', Bytes(Quadrants));
  var Child := NewChild(300, 200);
  Child.Left := 100;
  Child.Top := 100;
  Pump;
  Shoot('child');
  CheckColor('beside the child', Red, 8, 8);

  Child.WindowState := wsMaximized;
  Pump;
  Shoot('child-maximized');
  for var I := 0 to 24 do
  begin
    var Color := ColorAt(I * 32 + 8, 32 * 12 + 8);
    AssertFalse(Format('no picture through the maximized child (#%.6x)', [Color]), Near(Color, Red));
  end;

  Child.WindowState := wsNormal;
  Pump;
  Shoot('child-restored');
  CheckColor('back', Red, 8, 8);
  CheckColor('back', Yellow, 760, 568);
end;

procedure TMdiBackgroundTests.Children_StayWhereTheyWere;
begin
  var Children := [NewChild(300, 200), NewChild(300, 200), NewChild(300, 200)];
  Children[2].WindowState := wsMinimized;
  Children[1].Left := 700;
  Pump;
  var Before := Places(Children);

  Load('wide.bmp', WideBitmap(1400, 900));
  for var Style := Low(TMdiBackgroundStyle) to High(TMdiBackgroundStyle) do
  begin
    FMain.MDIBackgroundStyle := Style;
    Pump;
    AssertEquals('places, icons and scrolling', Before, Places(Children));
  end;
  Shoot('children');
end;

procedure TMdiBackgroundTests.Idle_DoesNotPaintAgain;
begin
  Load('quadrants.png', Bytes(Quadrants));
  for var Style := Low(TMdiBackgroundStyle) to High(TMdiBackgroundStyle) do
  begin
    FMain.MDIBackgroundStyle := Style;
    Pump;
    { what showing the window left behind }
    for var I := 1 to 10 do
    begin
      Sleep(10);
      Pump;
    end;
    FPaints := 0;
    for var I := 1 to 20 do
    begin
      Sleep(10);
      Pump;
    end;
    AssertTrue(Format('painting asks for no painting (%d in 200 ms)', [FPaints]), FPaints <= 1);
  end;
end;

procedure TMdiBackgroundTests.NewTarget_ThePictureIsMadeAgain;
begin
  FMain.MDIBackgroundStyle := mdbStretch;
  Load('quadrants.png', Bytes(Quadrants));
  Shoot('target-first');
  { what a lost device does: the window's render target is let go and the next paint makes another }
  for var I := 1 to 5 do
  begin
    TPaintingForm(FMain).DiscardTarget;
    FMain.Invalidate;
    Pump;
    Shoot('target-new');
    CheckQuadrantsStretched('a new target');
    CheckColor('a new target, the next frame', Red, 2, 2);
  end;
end;

procedure TMdiBackgroundTests.OrdinaryForm_ShowsNothing;
begin
  var Plain := TForm.CreateNew(nil);
  try
    Plain.SetBounds(0, 0, 400, 300);
    { a second color: a picture of one color is taken again and again (SaveScreenshot) }
    var Bar := TPanel.Create(Plain);
    Bar.Parent := Plain;
    Bar.Align := alTop;
    Bar.Height := TopPanelHeight;
    Plain.Show;
    Pump;
    Shoot('ordinary-before', Plain);
    var Before := ColorAt(200, 100);
    Plain.MDIBackground.LoadFromBytes(Bytes(OnePoint));
    Plain.MDIBackgroundStyle := mdbStretch;
    Pump;
    AssertNull('no MDI area', Plain.MdiClient);
    Shoot('ordinary-after', Plain);
    AssertEquals('as before', Before, ColorAt(200, 100));
  finally
    Plain.Free;
  end;
end;

procedure TMdiBackgroundTests.FormFile_SavedAndReadBack;
begin
  var Inside := PictureFile('quadrants.png', Bytes(Quadrants));
  var FormFile := FFolder + 'Main.form';
  var Text := '';

  var Edited := TFormSurface.Create(nil);
  try
    var Design := TDesignedForm.Create(Edited, 'format 1'#10#10'form Main: TMain {'#10'  FormStyle = fsMDIForm'#10'}'#10, FormFile, []);
    try
      AssertEquals('read without a complaint', 0, Length(Design.Diagnostics));
      { as the inspector's dialog does: a file chosen by its full name }
      Edited.MDIBackground.LoadFromFile(Inside);
      Edited.MDIBackgroundStyle := mdbCenter;
      Text := Design.Save;
    finally
      Design.Free;
    end;
  finally
    Edited.Free;
  end;
  AssertTrue('the picture, from the form''s folder:'#10 + Text, Pos('  MDIBackground = file("quadrants.png")', Text) > 0);
  AssertTrue('the style:'#10 + Text, Pos('  MDIBackgroundStyle = mdbCenter', Text) > 0);

  var Opened := TFormSurface.Create(nil);
  try
    var Design := TDesignedForm.Create(Opened, Text, FormFile, []);
    try
      var Complaints := '';
      for var Diag in Design.Diagnostics do
        Complaints := Complaints + Diag.ToText + #10;
      AssertEquals('read back without a complaint', '', Complaints);
      AssertEquals('the picture', 32, Opened.MDIBackground.Width);
      AssertTrue('the style', Opened.MDIBackgroundStyle = mdbCenter);
      AssertEquals('written the same again', Text, Design.Save);

      { from another folder: its full name, which is read as well }
      var Outside := TPath.Combine(TPath.GetDirectoryName(ExcludeTrailingPathDelimiter(FFolder)), 'outside.png');
      TFile.WriteAllBytes(Outside, Bytes(OnePoint));
      Opened.MDIBackground.LoadFromFile(Outside);
      Text := Design.Save;
      AssertTrue('the full name:'#10 + Text, Pos('file("' + Outside.Replace('\', '\\') + '")', Text) > 0);
    finally
      Design.Free;
    end;
  finally
    Opened.Free;
  end;

  var Again := TForm.CreateNew(nil);
  try
    LoadFormText(Again, Text.Replace(': TMain', ': TForm'), FormFile);
    AssertTrue('the application''s form has the style', Again.MDIBackgroundStyle = mdbCenter);
    AssertEquals('read by its full name', 1, Again.MDIBackground.Width);
  finally
    Again.Free;
  end;
end;

procedure TMdiBackgroundTests.FormFile_EmptyIsNotWritten;
begin
  var Edited := TFormSurface.Create(nil);
  try
    var Design := TDesignedForm.Create(Edited, 'format 1'#10#10'form Main: TMain {'#10'  FormStyle = fsMDIForm'#10'}'#10,
      FFolder + 'Main.form', []);
    try
      AssertEquals('never set', 0, Pos('MDIBackground', Design.Save));
      Edited.MDIBackground.LoadFromFile(PictureFile('quadrants.png', Bytes(Quadrants)));
      AssertTrue('set', Pos('MDIBackground', Design.Save) > 0);
      Edited.MDIBackground.Clear;
      AssertEquals('cleared', 0, Pos('MDIBackground', Design.Save));
    finally
      Design.Free;
    end;
  finally
    Edited.Free;
  end;
end;

procedure TMdiBackgroundTests.Designer_ShowsItWhereTheAreaWillBe;
begin
  { a form designed inside a window, as in the IDE: at the top left of FMain's place for it }
  var Host := TForm.CreateNew(nil);
  var Surface := TFormSurface.Create(nil);
  try
    Host.SetBounds(0, 0, 600, 500);
    TDesigningForm(Surface).SetDesigning(True);
    Surface.Parent := Host;
    Surface.SetBounds(0, 0, 400, 300 + TopPanelHeight);
    var Bar := TPanel.Create(Surface);
    Bar.Parent := Surface;
    Bar.Align := alTop;
    Bar.Height := TopPanelHeight;
    Surface.FormStyle := fsMDIForm;
    Surface.Visible := True;
    Host.Show;
    Pump;

    Surface.MDIBackgroundStyle := mdbStretch;
    Surface.MDIBackground.LoadFromBytes(Bytes(Quadrants));
    Pump;
    Shoot('designer', Host);
    CheckColor('under the bar, left', Red, 4, 4);
    CheckColor('right', Lime, 394, 4);
    CheckColor('bottom left', Blue, 4, 294);
    CheckColor('bottom right', Yellow, 394, 294);
    AssertFalse('not outside the form', Near(ColorAt(420, 294), Yellow));

    Surface.FormStyle := fsNormal;
    Pump;
    Shoot('designer-ordinary', Host);
    AssertFalse('an ordinary form', Near(ColorAt(4, 4), Red));
  finally
    Surface.Free;
    Host.Free;
  end;
end;

procedure TMdiBackgroundTests.Inspector_EditsIt;
begin
  var Host := TForm.CreateNew(nil);
  var Surface := TFormSurface.Create(nil);
  var Dialog: TInspectorGraphicDialog := nil;
  try
    Host.SetBounds(0, 0, 420, 900);
    var Inspector := TOpenInspector.Create(Host);
    Inspector.Parent := Host;
    Inspector.Align := alClient;
    Surface.MDIBackground.LoadFromFile(PictureFile('quadrants.png', Bytes(Quadrants)));
    Inspector.Component := Surface;
    Host.Show;
    Pump;

    var Found := 0;
    for var I := 0 to Inspector.VisibleItems.Count - 1 do
    begin
      var Row := Inspector.VisibleItems[I];
      if SameText(Row.Caption, 'MDIBackgroundStyle') then
        Inc(Found);
      if not SameText(Row.Caption, 'MDIBackground') then
        Continue;
      Inc(Found);
      AssertEquals('its editor', 'TPictureInspectorEditor', FindInspectorEditorClass(Row).ClassName);
      var Editor := FindInspectorEditorClass(Row).Create(Inspector, Row, Inspector.Source, nil);
      try
        AssertTrue('a ... button', ieaDialog in Editor.GetAttributes);
        AssertEquals('the file''s name', 'quadrants.png', Editor.GetValueText);
      finally
        Editor.Free;
      end;
    end;
    AssertEquals('both properties are there', 2, Found);

    Dialog := TInspectorGraphicDialog.CreateFor(Surface.MDIBackground);
    Dialog.Show;
    Pump;
    Shoot('inspector-dialog', Dialog);
  finally
    Dialog.Free;
    Host.Free;
    Surface.Free;
  end;
end;

procedure TMdiBackgroundTests.Times;

  { milliseconds a frame, off the screen (no waiting for the monitor), until its points can be read }
  function Measure(APicture: Vcl.Base.Graphics.TPicture; AStyle: TMdiBackgroundStyle; AWidth, AHeight, AStep: Integer): Double;
  const
    Frames = 40;
  begin
    var Surface := TD2DBitmapCanvas.Create(AWidth, AHeight);
    try
      var Pixels: TBytes;
      SetLength(Pixels, AWidth * AHeight * 4);
      var Frequency, Before, After: Int64;
      QueryPerformanceFrequency(Frequency);
      Before := 0;
      for var I := 0 to Frames do
      begin
        { the first one makes the bitmap }
        if I = 1 then
          QueryPerformanceCounter(Before);
        AssertTrue('a frame', Surface.BeginDraw);
        Surface.FillRect(Rect(0, 0, AWidth, AHeight), clGray);
        if Assigned(APicture) then
          PaintMdiBackground(Surface.CurrentTarget, Surface.DeviceGeneration,
            TRectF.Create(0, 0, AWidth - I * AStep, AHeight - I * AStep), APicture, AStyle);
        Surface.EndDraw;
      end;
      Surface.CopyPixelsTo(@Pixels[0], AWidth * 4);
      QueryPerformanceCounter(After);
      Result := (After - Before) * 1000 / Frequency / Frames;
    finally
      Surface.Free;
    end;
  end;

begin
  if GetEnvironmentVariable('LUMI_MDI_TIMES') = '' then
    Exit;

  WriteLn(Format('3840x2160, no picture: %.2f ms a frame', [Measure(nil, mdbTile, 3840, 2160, 0)]));
  for var Kind in ['32x32 PNG', '1x1 PNG', '1400x900 BMP', 'SVG'] do
  begin
    var Picture := Vcl.Base.Graphics.TPicture.Create;
    try
      if Kind = 'SVG' then
        Picture.LoadFromBytes(TEncoding.UTF8.GetBytes(QuadrantsSvg))
      else if Kind = '1x1 PNG' then
        Picture.LoadFromBytes(Bytes(OnePoint))
      else if Kind = '32x32 PNG' then
        Picture.LoadFromBytes(Bytes(Quadrants))
      else
        Picture.LoadFromBytes(WideBitmap(1400, 900));
      for var Style := Low(TMdiBackgroundStyle) to High(TMdiBackgroundStyle) do
        WriteLn(Format('3840x2160, %s, %s: %.2f ms a frame, %.2f while the size changes', [Kind,
          (if Style = mdbTile then 'tile' else if Style = mdbStretch then 'stretch' else 'center'),
          Measure(Picture, Style, 3840, 2160, 0), Measure(Picture, Style, 3840, 2160, 20)]));
    finally
      Picture.Free;
    end;
  end;
end;

initialization
  RegisterTest(TMdiBackgroundTests);
end.
