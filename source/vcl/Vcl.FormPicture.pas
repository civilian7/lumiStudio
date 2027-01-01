unit Vcl.FormPicture;

{ Pictures of windows as PNG files, transparent outside the rounded corners Windows 11 cuts them to (a capture has
  them square, with whatever is behind the cut). TForm.SaveScreenshot, the IDE's captures, lumi form shot and lumi run
  --shot all come here. }

interface

{$REGION 'uses'}
uses
  System.Types, Win32.Foundation;
{$ENDREGION}

{ the whole window as it is seen - title bar and all, without the invisible resize borders - covered or not.
  Raises when there is no such window or it is minimized }
procedure SaveWindowPicture(AWindow: HWND; const AFileName: string; out AWidth, AHeight: Integer);
{ a bitmap file of the window's client area (32 bits, bottom up, as TForm.SaveScreenshot writes it) as a PNG file.
  AArea: the part of the client area to keep, in client pixels (cut to what there is); empty: all of it. A corner of
  the window inside it is cut as on the screen, the other corners stay square }
procedure SaveClientBitmapAsPng(AWindow: HWND; const ABitmapFile, APngFile: string; const AArea: TRect); overload;
procedure SaveClientBitmapAsPng(AWindow: HWND; const ABitmapFile, APngFile: string); overload;
{ lumi run --shot: with --lumi-shot=folder on its command line the program goes off the screen (Unattended), saves
  each form and dialog that is shown, whoever owns it, as <name>.png (without a name: its class; a name used twice gets
  2, 3) after a moment and ends - nothing of its own ending runs, so taking a picture
  changes no settings. With --lumi-figma too (lumi run --figma) each is written as <name>.lumifigma.json
  (Vcl.FormFigma) in the picture's place. Application.Initialize calls it }
procedure StartRunShot;

implementation

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Math, System.IOUtils, System.CommandLine, Win32.Graphics.Gdi, Win32.Graphics.Dwm,
  Win32.Storage.Xps, Win32.UI.HiDpi, Win32.UI.WindowsAndMessaging, Win32.System.Threading, Vcl.Direct2D, Vcl.Base.Forms, Vcl.FormFigma;
{$ENDREGION}

var
  ShotFolder: string;
  ShotFigma: Boolean;

{ the radius, in pixels, Windows rounds this window's corners with: 0 none (maximized, Windows 10, told not to) }
function CornerRadius(AWindow: HWND): Integer;
const
  CornerPreference = 33;
begin
  Result := 0;
  if (Win32BuildNumber < 22000) or IsZoomed(AWindow) then
    Exit;
  var Preference: DWORD := 0;
  if DwmGetWindowAttribute(AWindow, CornerPreference, @Preference, SizeOf(Preference)) <> S_OK then
    Preference := 0;
  var Radius := 0;
  case Preference of
    { the default: windows with a frame are round, bare pop-ups are not }
    0: if GetWindowLongPtr(AWindow, GWL_STYLE) and (WS_CAPTION or WS_THICKFRAME) <> 0 then
         Radius := 8;
    2: Radius := 8;
    3: Radius := 4;
  end;
  Result := MulDiv(Radius, GetDpiForWindow(AWindow), 96);
end;

procedure RoundWindowCorners(AWindow: HWND; var APixels: TArray<Cardinal>; AWidth, AHeight: Integer; const AOrigin: TPoint);
begin
  var Radius := CornerRadius(AWindow);
  if Radius <= 0 then
    Exit;
  var Frame: TRect;
  if (DwmGetWindowAttribute(AWindow, Cardinal(DWMWA_EXTENDED_FRAME_BOUNDS), @Frame, SizeOf(Frame)) <> S_OK) and
    not GetWindowRect(AWindow, Frame) then
    Exit;
  { the frame in the picture's pixels: a corner of it outside the picture (a title bar above the client area) is not
    one of the picture's }
  Frame.Offset(-AOrigin.X, -AOrigin.Y);
  for var Corner := 0 to 3 do
  begin
    var Left := (Corner and 1) = 0;
    var Top := (Corner and 2) = 0;
    var SquareX := if Left then Frame.Left else Frame.Right - Radius;
    var SquareY := if Top then Frame.Top else Frame.Bottom - Radius;
    var CenterX := if Left then SquareX + Radius else SquareX;
    var CenterY := if Top then SquareY + Radius else SquareY;
    for var Y := Max(SquareY, 0) to Min(SquareY + Radius, AHeight) - 1 do
      for var X := Max(SquareX, 0) to Min(SquareX + Radius, AWidth) - 1 do
      begin
        { how much of the pixel is inside the circle }
        var Coverage := EnsureRange(Radius - Sqrt(Sqr(X + 0.5 - CenterX) + Sqr(Y + 0.5 - CenterY)) + 0.5, 0, 1);
        var Index := Y * AWidth + X;
        APixels[Index] := (APixels[Index] and $00FFFFFF) or (Cardinal(Round(255 * Coverage)) shl 24);
      end;
  end;
end;

{ Windows draws the one-pixel border of a window itself, so a capture of the whole window has black there: gives those
  pixels the color beside them, a shade toward gray. The picture is the whole frame }
procedure DrawWindowBorder(AWindow: HWND; var APixels: TArray<Cardinal>; AWidth, AHeight: Integer);
const
  { how far inside the edge the color is taken: past the border and its anti-aliasing }
  Inward = 2;
var
  Radius: Integer;

  procedure Draw(X, Y: Integer);
  begin
    var Index := Y * AWidth + X;
    if APixels[Index] and $00FFFFFF <> 0 then
      Exit;
    var Beside := APixels[EnsureRange(Y, Inward, AHeight - 1 - Inward) * AWidth + EnsureRange(X, Inward, AWidth - 1 - Inward)];
    var Shade := APixels[Index] and $FF000000;
    for var Channel := 0 to 2 do
      Shade := Shade or (Cardinal((((Beside shr (Channel * 8)) and $FF) * 3 + 128) div 4) shl (Channel * 8));
    APixels[Index] := Shade;
  end;

begin
  if (Win32BuildNumber < 22000) or IsZoomed(AWindow) or (AWidth <= 2 * Inward) or (AHeight <= 2 * Inward) then
    Exit;
  Radius := CornerRadius(AWindow);
  for var X := Radius to AWidth - 1 - Radius do
  begin
    Draw(X, 0);
    Draw(X, AHeight - 1);
  end;
  for var Y := Radius to AHeight - 1 - Radius do
  begin
    Draw(0, Y);
    Draw(AWidth - 1, Y);
  end;
  { round the corners: the pixels the circle's edge goes through }
  for var Y := 0 to Radius - 1 do
    for var X := 0 to Radius - 1 do
    begin
      var Distance := Sqrt(Sqr(Radius - X - 0.5) + Sqr(Radius - Y - 0.5));
      if (Distance > Radius - 1.5) and (Distance < Radius + 0.5) then
      begin
        Draw(X, Y);
        Draw(AWidth - 1 - X, Y);
        Draw(X, AHeight - 1 - Y);
        Draw(AWidth - 1 - X, AHeight - 1 - Y);
      end;
    end;
end;

{ the pixels with their corners cut, as a PNG file; AOrigin: where pixel (0, 0) is on the screen }
procedure WritePicture(AWindow: HWND; var APixels: TArray<Cardinal>; AWidth, AHeight: Integer; const AOrigin: TPoint;
  const AFileName: string; ABorder: Boolean = False);
begin
  { what GDI drew has no opacity }
  for var I := 0 to High(APixels) do
    APixels[I] := APixels[I] or $FF000000;
  RoundWindowCorners(AWindow, APixels, AWidth, AHeight, AOrigin);
  if ABorder then
    DrawWindowBorder(AWindow, APixels, AWidth, AHeight);
  var Bytes := EncodeBufferToPng(APixels, AWidth, AHeight);
  if Bytes = nil then
    raise Exception.Create('the picture was not written: ' + AFileName);
  TFile.WriteAllBytes(AFileName, Bytes);
end;

procedure SaveClientBitmapAsPng(AWindow: HWND; const ABitmapFile, APngFile: string);
begin
  SaveClientBitmapAsPng(AWindow, ABitmapFile, APngFile, Default(TRect));
end;

procedure SaveClientBitmapAsPng(AWindow: HWND; const ABitmapFile, APngFile: string; const AArea: TRect);
const
  HeaderSize = SizeOf(BITMAPFILEHEADER) + SizeOf(BITMAPINFOHEADER);
begin
  var Bytes := TFile.ReadAllBytes(ABitmapFile);
  var Width := 0;
  var Height := 0;
  if Length(Bytes) >= HeaderSize then
  begin
    Width := PInteger(@Bytes[SizeOf(BITMAPFILEHEADER) + 4])^;
    Height := PInteger(@Bytes[SizeOf(BITMAPFILEHEADER) + 8])^;
  end;
  if (Width <= 0) or (Height <= 0) then
    raise Exception.Create('the window has no client area: ' + APngFile);
  var Pixels: TArray<Cardinal>;
  SetLength(Pixels, Width * Height);
  for var Row := 0 to Height - 1 do
    Move(Bytes[HeaderSize + (Height - 1 - Row) * Width * 4], Pixels[Row * Width], Width * 4);
  var Origin := Default(TPoint);
  ClientToScreen(AWindow, Origin);
  if not AArea.IsEmpty then
  begin
    var Area := Rect(Max(AArea.Left, 0), Max(AArea.Top, 0), Min(AArea.Right, Width), Min(AArea.Bottom, Height));
    if (Area.Width <= 0) or (Area.Height <= 0) then
      raise Exception.Create('the area is outside the window: ' + APngFile);
    var Part: TArray<Cardinal>;
    SetLength(Part, Area.Width * Area.Height);
    for var Row := 0 to Area.Height - 1 do
      Move(Pixels[(Area.Top + Row) * Width + Area.Left], Part[Row * Area.Width], Area.Width * SizeOf(Cardinal));
    Pixels := Part;
    Width := Area.Width;
    Height := Area.Height;
    Origin.Offset(Area.Left, Area.Top);
  end;
  WritePicture(AWindow, Pixels, Width, Height, Origin, APngFile);
end;

procedure SaveWindowPicture(AWindow: HWND; const AFileName: string; out AWidth, AHeight: Integer);
const
  { PW_RENDERFULLCONTENT: what Direct2D drew too }
  WholeWindow = 2;
begin
  var Bounds: TRect;
  if not GetWindowRect(AWindow, Bounds) or (Bounds.Width <= 0) or (Bounds.Height <= 0) then
    raise Exception.Create('no such window');
  if IsIconic(AWindow) then
    raise Exception.Create('the window is minimized: it has no picture');

  var Info := Default(BITMAPINFO);
  Info.bmiHeader.biSize := SizeOf(Info.bmiHeader);
  Info.bmiHeader.biWidth := Bounds.Width;
  Info.bmiHeader.biHeight := -Bounds.Height;
  Info.bmiHeader.biPlanes := 1;
  Info.bmiHeader.biBitCount := 32;
  var Whole: TArray<Cardinal>;
  SetLength(Whole, Bounds.Width * Bounds.Height);
  var Screen := GetDC(0);
  var Memory := CreateCompatibleDC(Screen);
  var Bits: Pointer := nil;
  var Bitmap := CreateDIBSection(Screen, Info, DIB_RGB_COLORS, Bits, 0, 0);
  ReleaseDC(0, Screen);
  try
    if (Bitmap = 0) or (Bits = nil) then
      raise Exception.Create('no picture of that size');
    var Before := SelectObject(Memory, HGDIOBJ(Bitmap));
    try
      if not PrintWindow(AWindow, Memory, PRINT_WINDOW_FLAGS(WholeWindow)) then
        raise Exception.Create('the window was not drawn');
      GdiFlush;
      Move(Bits^, Whole[0], Length(Whole) * SizeOf(Cardinal));
    finally
      SelectObject(Memory, Before);
    end;
  finally
    if Bitmap <> 0 then
      DeleteObject(HGDIOBJ(Bitmap));
    DeleteDC(Memory);
  end;

  { the window's rectangle includes borders nobody sees: cut to the frame that is seen }
  var Frame: TRect;
  if DwmGetWindowAttribute(AWindow, Cardinal(DWMWA_EXTENDED_FRAME_BOUNDS), @Frame, SizeOf(Frame)) <> S_OK then
    Frame := Bounds;
  var Left := EnsureRange(Frame.Left - Bounds.Left, 0, Bounds.Width);
  var Top := EnsureRange(Frame.Top - Bounds.Top, 0, Bounds.Height);
  AWidth := Min(Frame.Width, Bounds.Width - Left);
  AHeight := Min(Frame.Height, Bounds.Height - Top);
  if (AWidth <= 0) or (AHeight <= 0) then
    raise Exception.Create('no such window');
  var Pixels: TArray<Cardinal>;
  SetLength(Pixels, AWidth * AHeight);
  for var Row := 0 to AHeight - 1 do
    Move(Whole[(Top + Row) * Bounds.Width + Left], Pixels[Row * AWidth], AWidth * SizeOf(Cardinal));
  WritePicture(AWindow, Pixels, AWidth, AHeight, Point(Bounds.Left + Left, Bounds.Top + Top), AFileName, True);
end;

{ EnumThreadWindows: every form window that is seen is added to the list AList points to. A dialog is a form too,
  and it is often owned by another form or by nothing, so Application's components do not name them all }
function AddShownForm(AWindow: HWND; AList: LPARAM): BOOL; stdcall;
var
  ClassName: array[0..63] of WideChar;
begin
  Result := True;
  if not IsWindowVisible(AWindow) or (GetClassNameW(AWindow, @ClassName[0], Length(ClassName)) = 0) or
    (string(PWideChar(@ClassName[0])) <> 'UIForm') then
    Exit;
  { a form's window holds the form }
  var Owner := TObject(GetWindowLongPtrW(AWindow, GWLP_USERDATA));
  if Owner is TForm then
    TList(Pointer(AList)).Add(Owner);
end;

procedure TakeShots(AWindow: HWND; AMessage: UINT; ATimer: UINT_PTR; ATime: DWORD); stdcall;
begin
  KillTimer(0, ATimer);
  var Code := 0;
  try
    ForceDirectories(ShotFolder);
    var Forms := autofree TList.Create;
    { the application's own first, in the order they were made: a form shown inside another has no window to find }
    for var I := 0 to Application.ComponentCount - 1 do
      { an MDI child has no window of its own: it is in the picture of the main window }
      if (Application.Components[I] is TForm) and TForm(Application.Components[I]).Visible and
        (TForm(Application.Components[I]).FormStyle <> fsMDIChild) then
        Forms.Add(Application.Components[I]);
    var Windows := autofree TList.Create;
    EnumThreadWindows(GetCurrentThreadId, @AddShownForm, LPARAM(Pointer(Windows)));
    { Windows lists the topmost first: turned round, of two alike the earlier one usually gets the name alone }
    for var I := Windows.Count - 1 downto 0 do
      if Forms.IndexOf(Windows[I]) < 0 then
        Forms.Add(Windows[I]);
    var Names := autofree TStringList.Create;
    for var I := 0 to Forms.Count - 1 do
    begin
      var Form := TForm(Forms[I]);
      var Base := if Form.Name <> '' then Form.Name else Form.ClassName;
      var Name := Base;
      var Number := 1;
      while Names.IndexOf(Name) >= 0 do
      begin
        Inc(Number);
        Name := Base + IntToStr(Number);
      end;
      Names.Add(Name);
      var FileName := Name + (if ShotFigma then '.lumifigma.json' else '.png');
      if ShotFigma then
        TFile.WriteAllText(IncludeTrailingPathDelimiter(ShotFolder) + FileName, FormAsFigmaJson(Form), TEncoding.UTF8)
      else
        Form.SaveScreenshot(IncludeTrailingPathDelimiter(ShotFolder) + FileName);
      { what was written, for lumi run to name and, the next time, to remove: nothing else of the folder is its own }
      TFile.AppendAllText(IncludeTrailingPathDelimiter(ShotFolder) + 'shot-list.txt', FileName + sLineBreak);
    end;
  except
    on E: Exception do
    begin
      TFile.WriteAllText(IncludeTrailingPathDelimiter(ShotFolder) + 'shot-error.txt', E.ClassName + ': ' + E.Message);
      Code := 1;
    end;
  end;
  TerminateProcess(GetCurrentProcess, Code);
end;
procedure StartRunShot;
begin
  var Delay := 1500;
  for var Arg in TCommandLine.ProcessArgs do
    if Arg.StartsWith('--lumi-shot=') then
      ShotFolder := Copy(Arg, Length('--lumi-shot=') + 1, MaxInt)
    else if Arg.StartsWith('--lumi-shot-delay=') then
      Delay := StrToIntDef(Copy(Arg, Length('--lumi-shot-delay=') + 1, MaxInt), Delay)
    else if Arg = '--lumi-figma' then
      ShotFigma := True;
  if ShotFolder = '' then
    Exit;
  { off the screen, no focus taken, no input of the user's }
  Application.Unattended := True;
  { a timer of the thread: it fires in a dialog's loop too (a login at the start) }
  SetTimer(0, 0, Delay, @TakeShots);
end;

end.
