/// <summary>
///   A slide show: pictures one after another, with a transition from each to the next.
/// </summary>
/// <remarks>
///   <para>Give it files (<see cref="TSlideShow.Files"/>) and it runs by itself, or show pictures from code
///   (<see cref="TSlideShow.LoadFromFile"/>, a stream, bytes, a bitmap): each one changes the shown picture with the
///   same transition. A picture of a database field is shown that way, from the data source's <c>OnDataChange</c>.</para>
///   <para>The next file is decoded in a thread while the current picture is shown. The transitions are
///   <c>Vcl.SlideTransitions</c>'; when Windows is set to show no animations a picture changes at once.</para>
/// </remarks>
unit Vcl.SlideShow;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  Winapi.Messages,
  Winapi.D2D1,
  Vcl.WinControls,
  Vcl.Graphics,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.Timers,
  Vcl.AnimTypes,
  Vcl.AnimEngine,
  Vcl.SlideTransitions;
{$ENDREGION}

type
  /// <summary>How a picture is fitted into the control.</summary>
  TSlideFit = (
    /// <summary>All of it, with the background beside it.</summary>
    sfContain,
    /// <summary>Over the whole control; what sticks out is cut off.</summary>
    sfCover,
    /// <summary>Stretched to the control.</summary>
    sfFill,
    /// <summary>In its own size, in the middle.</summary>
    sfCenter
  );

  /// <summary>A decoded picture. Made in any thread, drawn in the main one.</summary>
  ISlidePicture = interface
    ['{6E0C7B1D-2C5E-4B0B-9A5B-51E1F1A0C3D7}']
    procedure Draw(ACanvas: TD2DCanvas; const ARect: TRect; AFit: TSlideFit; ABackground: TColor);
    function Width: Integer;
    function Height: Integer;
  end;

  /// <summary>A file that could not be shown.</summary>
  TSlideErrorEvent = procedure(Sender: TObject; const AFileName: string) of object;

  /// <summary>Shows pictures one after another with transition effects.</summary>
  [ComponentPlatforms(pfidWindows)]
  TSlideShow = class(TCustomControl)
  private
    FActive: Boolean;
    FAnimation: TAnimHandle;
    FBackColor: TColor;
    FCurrent: ISlidePicture;
    FDuration: Integer;
    FEase: TEaseKind;
    FEffect: TSlideTransition;
    FFiles: TStringList;
    FFit: TSlideFit;
    FInterval: Integer;
    FItemIndex: Integer;
    FLoader: TThread;          { decodes the next file }
    FLoop: Boolean;
    FManual: Boolean;
    FOrder: TSlideTransitionOrder;
    FPrevious: ISlidePicture;  { the old picture while a transition runs }
    FProgress: Single;
    FReverse: Boolean;
    FShownFile: string;        { the entry of Files that is shown, '' when the picture came from code }
    FTimer: TTimer;
    FTransition: TSlideTransition;
    FTransitioning: Boolean;
    FOnChange: TNotifyEvent;
    FOnError: TSlideErrorEvent;
    FOnFinish: TNotifyEvent;
    FOnTransitionEnd: TNotifyEvent;
    FOnTransitionStart: TNotifyEvent;

    procedure DropLoader;
    procedure FilesChanged(Sender: TObject);
    procedure FinishTransition;
    function  FullName(const AFileName: string): string;
    function  GetFiles: TStrings;
    function  GetProgress: Integer;
    function  IsItemIndexStored: Boolean;
    procedure LoadAhead;
    procedure PaintPicture(ACanvas: TD2DCanvas; const APicture: ISlidePicture; const ARect: TRect; ABackground: TColor);
    function  PictureOf(AIndex: Integer): ISlidePicture;
    { ASkipBad: a file that cannot be read leaves the shown picture }
    function  ShowItem(AIndex: Integer; ASkipBad: Boolean = False): Boolean;
    procedure ShowPicture(const APicture: ISlidePicture);
    procedure SetActive(AValue: Boolean);
    procedure SetBackColor(AValue: TColor);
    procedure SetFiles(AValue: TStrings);
    procedure SetFit(AValue: TSlideFit);
    procedure SetInterval(AValue: Integer);
    procedure SetItemIndex(AValue: Integer);
    procedure SetLoop(AValue: Boolean);
    procedure SetProgress(AValue: Integer);
    function  Step(ABy: Integer): Boolean;
    procedure TimerTick(Sender: TObject);
    procedure UpdateTimer;
  protected
    procedure CMShowingChanged(var AMsg: TMessage); message CM_SHOWINGCHANGED;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure Loaded; override;
    procedure ThemeChanged; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    function AutomationKind: TAutomationKind; override;

    /// <summary>Shows a picture file (what Windows decodes: PNG, JPEG, GIF, BMP, TIFF ...).</summary>
    /// <returns>False when it cannot be read; the shown picture then stays.</returns>
    function  LoadFromFile(const AFileName: string): Boolean;
    /// <summary>Shows the picture file a stream holds, from its position on.</summary>
    function  LoadFromStream(AStream: TStream): Boolean;
    /// <summary>Shows the picture file these bytes are.</summary>
    function  LoadFromBytes(const AData: TBytes): Boolean;
    /// <summary>Shows a copy of a bitmap.</summary>
    procedure LoadFromBitmap(ABitmap: TBitmap);
    /// <summary>Shows no picture, only the background.</summary>
    procedure Clear;

    /// <summary>Goes to the next file. False: there is none.</summary>
    function  Next: Boolean;
    /// <summary>Goes to the file before. False: there is none.</summary>
    function  Previous: Boolean;
    /// <summary>Ends a running transition at once, with the new picture.</summary>
    procedure Settle;

    /// <summary>Whether a transition is running.</summary>
    property Transitioning: Boolean read FTransitioning;
    /// <summary>The effect of the running transition, or of the last one.</summary>
    property Effect: TSlideTransition read FEffect;
    /// <summary>How far the running transition is, in percent. Setting it stops the clock and leaves the
    ///   transition there; 100 ends it. Without a transition it is 100 and setting it does nothing.</summary>
    property Progress: Integer read GetProgress write SetProgress;
  published
    /// <summary>The pictures' files. A relative name is from the program's folder.</summary>
    property Files: TStrings read GetFiles write SetFiles;
    /// <summary>The shown file's place in <see cref="Files"/>; -1 without files.</summary>
    property ItemIndex: Integer read FItemIndex write SetItemIndex stored IsItemIndexStored;
    /// <summary>Whether it goes on to the next file by itself, every <see cref="Interval"/>.</summary>
    property Active: Boolean read FActive write SetActive default True;
    /// <summary>How long a picture stays, in milliseconds, from the end of its transition.</summary>
    property Interval: Integer read FInterval write SetInterval default 5000;
    /// <summary>Whether the first file follows the last one. Without it the show ends there: <see cref="OnFinish"/>.</summary>
    property Loop: Boolean read FLoop write SetLoop default True;
    /// <summary>The effect from one picture to the next.</summary>
    property Transition: TSlideTransition read FTransition write FTransition default stFade;
    /// <summary>Plays the effect backwards: a box closes instead of opening.</summary>
    property Reverse: Boolean read FReverse write FReverse default False;
    /// <summary>How long a transition takes, in milliseconds.</summary>
    property Duration: Integer read FDuration write FDuration default 800;
    /// <summary>How a transition speeds up and slows down.</summary>
    property Ease: TEaseKind read FEase write FEase default ekInOutCubic;
    /// <summary>A transition waits at its start for <see cref="Progress"/> to be set (by a slider, a drag).</summary>
    property Manual: Boolean read FManual write FManual default False;
    /// <summary>How a picture is fitted into the control.</summary>
    property Fit: TSlideFit read FFit write SetFit default sfContain;
    /// <summary>The colour behind the pictures. <c>clNone</c>: the style's or the theme's.</summary>
    property BackColor: TColor read FBackColor write SetBackColor default clNone;

    /// <summary>Another picture is shown, or none; its transition starts now.</summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    property OnTransitionStart: TNotifyEvent read FOnTransitionStart write FOnTransitionStart;
    property OnTransitionEnd: TNotifyEvent read FOnTransitionEnd write FOnTransitionEnd;
    /// <summary>The last file has been shown for its time and <see cref="Loop"/> is off.</summary>
    property OnFinish: TNotifyEvent read FOnFinish write FOnFinish;
    /// <summary>One of the files could not be shown; the show goes on with the one after it.</summary>
    property OnError: TSlideErrorEvent read FOnError write FOnError;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.IOUtils,
  Winapi.Windows,
  Winapi.ActiveX,
  Vcl.Style, Vcl.Themes,
  Vcl.Wic;
{$ENDREGION}

const
  { a file is decoded no larger than this: a 4K screen's width }
  LargestSide = 3840;

{$REGION 'TSlidePicture'}
type
  TSlidePicture = class(TInterfacedObject, ISlidePicture)
  strict private
    FPixels: TArray<Cardinal>;
    FWidth: Integer;
    FHeight: Integer;
    { the picture as it was last drawn, scaled once with care: a transition then only moves it }
    FScene: ID2D1Bitmap;
    FSceneKey: string;
    procedure DrawScene(ACanvas: TD2DCanvas; const ARect: TRect; AFit: TSlideFit; ABackground: TColor);
  public
    constructor Create(ABitmap: TBitmap);
    procedure Draw(ACanvas: TD2DCanvas; const ARect: TRect; AFit: TSlideFit; ABackground: TColor);
    function Width: Integer;
    function Height: Integer;
  end;

constructor TSlidePicture.Create(ABitmap: TBitmap);
begin
  inherited Create;
  FWidth := ABitmap.Width;
  FHeight := ABitmap.Height;
  SetLength(FPixels, FWidth * FHeight);
  for var I := 0 to FHeight - 1 do
  begin
    Move(ABitmap.ScanLine[I]^, FPixels[I * FWidth], FWidth * SizeOf(Cardinal));
  end;
end;

function TSlidePicture.Width: Integer;
begin
  Result := FWidth;
end;

function TSlidePicture.Height: Integer;
begin
  Result := FHeight;
end;

procedure TSlidePicture.DrawScene(ACanvas: TD2DCanvas; const ARect: TRect; AFit: TSlideFit; ABackground: TColor);
begin
  ACanvas.FillRect(ARect, ABackground);

  var ScaleX := ARect.Width / FWidth;
  var ScaleY := ARect.Height / FHeight;
  case AFit of
    sfContain: ScaleX := Min(ScaleX, ScaleY);
    sfCover: ScaleX := Max(ScaleX, ScaleY);
    sfCenter: ScaleX := 1;
  end;
  if AFit <> sfFill then
  begin
    ScaleY := ScaleX;
  end;

  var ShownWidth := Max(1, Round(FWidth * ScaleX));
  var ShownHeight := Max(1, Round(FHeight * ScaleY));
  var Left := ARect.Left + (ARect.Width - ShownWidth) div 2;
  var Top := ARect.Top + (ARect.Height - ShownHeight) div 2;

  ACanvas.PushClip(ARect);
  try
    ACanvas.DrawBitmap(ACanvas.CreateBitmapFromBuffer(@FPixels[0], FWidth, FHeight),
      Rect(Left, Top, Left + ShownWidth, Top + ShownHeight), 1.0, bqHighCubic);
  finally
    ACanvas.PopClip;
  end;
end;

procedure TSlidePicture.Draw(ACanvas: TD2DCanvas; const ARect: TRect; AFit: TSlideFit; ABackground: TColor);
begin
  { a Direct2D bitmap belongs to its render target: another canvas, or this one's target made anew, needs its own }
  var Key := Format('%p.%d.%d.%d.%d.%d', [Pointer(ACanvas), ACanvas.DeviceGeneration, ARect.Width, ARect.Height,
    Ord(AFit), Integer(ABackground)]);
  if (FScene = nil) or (Key <> FSceneKey) then
  begin
    FScene := ACanvas.SnapshotToBitmap(ARect.Width, ARect.Height,
      procedure(ASceneCanvas: TD2DCanvas)
      begin
        DrawScene(ASceneCanvas, Rect(0, 0, ARect.Width, ARect.Height), AFit, ABackground);
      end);
    FSceneKey := Key;
  end;

  if FScene <> nil then
  begin
    ACanvas.DrawBitmap(FScene, ARect);
  end
  else
  begin
    DrawScene(ACanvas, ARect, AFit, ABackground);
  end;
end;

{ takes the bitmap over; nil for one that could not be read }
function PictureFrom(ABitmap: TBitmap): ISlidePicture;
begin
  Result := nil;
  if ABitmap = nil then
  begin
    Exit;
  end;

  try
    if (ABitmap.Width > 0) and (ABitmap.Height > 0) then
    begin
      Result := TSlidePicture.Create(ABitmap);
    end;
  finally
    ABitmap.Free;
  end;
end;
{$ENDREGION}

{$REGION 'TSlideLoader'}
type
  { decodes one file; the control waits for it when it needs the picture, or drops it }
  TSlideLoader = class(TThread)
  private
    FFileName: string;
    FPicture: ISlidePicture;
  protected
    procedure Execute; override;
  public
    constructor Create(const AFileName: string);
    property FileName: string read FFileName;
    property Picture: ISlidePicture read FPicture;
  end;

constructor TSlideLoader.Create(const AFileName: string);
begin
  { it starts after the constructor (TThread.AfterConstruction): the field is set by then }
  inherited Create(False);
  FFileName := AFileName;
end;

procedure TSlideLoader.Execute;
begin
  var ComReady := Succeeded(CoInitializeEx(nil, COINIT_MULTITHREADED));
  try
    try
      FPicture := PictureFrom(TWic.LoadThumbnail(FFileName, LargestSide, LargestSide));
    except
      { not readable: the control says so when its turn comes }
      FPicture := nil;
    end;
  finally
    if ComReady then
    begin
      CoUninitialize;
    end;
  end;
end;
{$ENDREGION}

{$REGION 'TSlideShow'}
constructor TSlideShow.Create(AOwner: TComponent);
begin
  inherited;
  ControlStyle := ControlStyle + [csOpaque];
  FActive := True;
  FBackColor := clNone;
  FDuration := 800;
  FEase := ekInOutCubic;
  FEffect := stNone;
  FInterval := 5000;
  FItemIndex := -1;
  FLoop := True;
  FTransition := stFade;
  FFiles := TStringList.Create;
  FFiles.OnChange := FilesChanged;
  FTimer := TTimer.Create(nil);
  FTimer.Enabled := False;
  FTimer.OnTimer := TimerTick;
  Width := 320;
  Height := 240;
end;

destructor TSlideShow.Destroy;
begin
  TAnimEngine.Cancel(FAnimation);
  DropLoader;
  FreeAndNil(FTimer);
  FreeAndNil(FFiles);
  inherited;
end;

function TSlideShow.AutomationKind: TAutomationKind;
begin
  Result := akImage;
end;

procedure TSlideShow.CMShowingChanged(var AMsg: TMessage);
begin
  inherited;
  UpdateTimer;
end;

procedure TSlideShow.ThemeChanged;
begin
  Invalidate;
end;

procedure TSlideShow.Loaded;
begin
  inherited;
  if FFiles.Count = 0 then
  begin
    FItemIndex := -1;
    Exit;
  end;

  ShowItem(EnsureRange(FItemIndex, 0, FFiles.Count - 1));
end;

procedure TSlideShow.PaintPicture(ACanvas: TD2DCanvas; const APicture: ISlidePicture; const ARect: TRect; ABackground: TColor);
begin
  if APicture = nil then
  begin
    ACanvas.FillRect(ARect, ABackground);
  end
  else
  begin
    APicture.Draw(ACanvas, ARect, FFit, ABackground);
  end;
end;

procedure TSlideShow.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  var Background := FBackColor;
  if Background = clNone then
  begin
    ResolveStyleColor(ResolvedStyle(ssNormal).Bg, Theme('bg'), Background);
  end;

  var DrawArea := ClientRect;
  if DrawArea.IsEmpty then
  begin
    Exit;
  end;

  if FTransitioning then
  begin
    DrawTransition(ACanvas, FEffect, FProgress, DrawArea, FOrder, Background, FReverse,
      procedure
      begin
        PaintPicture(ACanvas, FPrevious, DrawArea, Background);
      end,
      procedure
      begin
        PaintPicture(ACanvas, FCurrent, DrawArea, Background);
      end);
  end
  else
  begin
    PaintPicture(ACanvas, FCurrent, DrawArea, Background);
  end;
end;

function TSlideShow.FullName(const AFileName: string): string;
begin
  Result := AFileName;
  if (Result <> '') and not TPath.IsPathRooted(Result) then
  begin
    Result := TPath.Combine(ExtractFilePath(ParamStr(0)), Result);
  end;
end;

procedure TSlideShow.DropLoader;
begin
  { waits for the file it is at }
  FreeAndNil(FLoader);
end;

procedure TSlideShow.LoadAhead;
begin
  if (csDesigning in ComponentState) or (FFiles.Count < 2) then
  begin
    Exit;
  end;

  var NextIndex := FItemIndex + 1;
  if NextIndex >= FFiles.Count then
  begin
    if not FLoop then
    begin
      Exit;
    end;

    NextIndex := 0;
  end;

  DropLoader;
  FLoader := TSlideLoader.Create(FullName(FFiles[NextIndex]));
end;

function TSlideShow.PictureOf(AIndex: Integer): ISlidePicture;
begin
  var FileName := FullName(FFiles[AIndex]);
  if (FLoader <> nil) and SameText(TSlideLoader(FLoader).FileName, FileName) then
  begin
    FLoader.WaitFor;
    Result := TSlideLoader(FLoader).Picture;
    DropLoader;
    Exit;
  end;

  Result := PictureFrom(TWic.LoadThumbnail(FileName, LargestSide, LargestSide));
end;

function TSlideShow.ShowItem(AIndex: Integer; ASkipBad: Boolean): Boolean;
begin
  var Picture := PictureOf(AIndex);
  var FileName := FFiles[AIndex];
  Result := Picture <> nil;
  if Result or not ASkipBad then
  begin
    FItemIndex := AIndex;
    FShownFile := FileName;
    { before the events: they may go on to another file }
    LoadAhead;
    ShowPicture(Picture);
  end;

  if not Result and Assigned(FOnError) then
  begin
    FOnError(Self, FileName);
  end;
end;

procedure TSlideShow.ShowPicture(const APicture: ISlidePicture);
begin
  if FTransitioning then
  begin
    FinishTransition;
  end;

  FPrevious := FCurrent;
  FCurrent := APicture;

  { in the designer, before the form is shown and without an effect: at once }
  FEffect := ResolveTransition(FTransition, FEffect);
  if (FEffect = stNone) or (ComponentState * [csDesigning, csLoading] <> []) or not Showing then
  begin
    FPrevious := nil;
    Invalidate;
    UpdateTimer;
    if Assigned(FOnChange) and not (csLoading in ComponentState) then
    begin
      FOnChange(Self);
    end;

    Exit;
  end;

  FOrder := MakeTransitionOrder(FEffect);
  FProgress := 0;
  FTransitioning := True;
  UpdateTimer;
  Invalidate;

  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;

  if Assigned(FOnTransitionStart) then
  begin
    FOnTransitionStart(Self);
  end;

  { an event may have shown another picture, or ended this transition }
  if FManual or not FTransitioning or (FCurrent <> APicture) or (FAnimation <> 0) then
  begin
    Exit;
  end;

  { with animations off in Windows both are called before Start returns }
  FAnimation := TAnimEngine.Start(Self, FDuration, FEase,
    procedure(AProgress: Single)
    begin
      FProgress := EnsureRange(AProgress, 0, 1);
    end,
    procedure
    begin
      FinishTransition;
    end);
end;

procedure TSlideShow.FinishTransition;
begin
  if not FTransitioning then
  begin
    Exit;
  end;

  FTransitioning := False;
  TAnimEngine.Cancel(FAnimation);
  FAnimation := 0;
  FProgress := 1;
  FPrevious := nil;
  FOrder := nil;
  Invalidate;
  UpdateTimer;
  if Assigned(FOnTransitionEnd) then
  begin
    FOnTransitionEnd(Self);
  end;
end;

procedure TSlideShow.Settle;
begin
  FinishTransition;
end;

function TSlideShow.LoadFromFile(const AFileName: string): Boolean;
begin
  var Picture := PictureFrom(TWic.LoadThumbnail(FullName(AFileName), LargestSide, LargestSide));
  Result := Picture <> nil;
  if Result then
  begin
    FShownFile := '';
    ShowPicture(Picture);
  end;
end;

function TSlideShow.LoadFromBytes(const AData: TBytes): Boolean;
begin
  var Picture: ISlidePicture := nil;
  if Length(AData) > 0 then
  begin
    Picture := PictureFrom(TWic.LoadFromBytes(AData));
  end;

  Result := Picture <> nil;
  if Result then
  begin
    FShownFile := '';
    ShowPicture(Picture);
  end;
end;

function TSlideShow.LoadFromStream(AStream: TStream): Boolean;
begin
  var Data: TBytes;
  SetLength(Data, AStream.Size - AStream.Position);
  if Length(Data) > 0 then
  begin
    AStream.ReadBuffer(Data[0], Length(Data));
  end;

  Result := LoadFromBytes(Data);
end;

procedure TSlideShow.LoadFromBitmap(ABitmap: TBitmap);
begin
  if (ABitmap = nil) or (ABitmap.Width <= 0) or (ABitmap.Height <= 0) then
  begin
    Clear;
    Exit;
  end;

  { through the encoder: whatever its pixel format, the pixels come back as the pictures' }
  var Stream := autofree TMemoryStream.Create;
  if TWic.SaveToStream(ABitmap, Stream, wfPng) then
  begin
    Stream.Position := 0;
    LoadFromStream(Stream);
  end;
end;

procedure TSlideShow.Clear;
begin
  FShownFile := '';
  if FCurrent <> nil then
  begin
    ShowPicture(nil);
  end;
end;

function TSlideShow.Step(ABy: Integer): Boolean;
begin
  Result := False;
  var Place := FItemIndex;

  { a file that cannot be read is passed over; each is tried once }
  for var I := 1 to FFiles.Count do
  begin
    Inc(Place, ABy);
    if (Place < 0) or (Place >= FFiles.Count) then
    begin
      if not FLoop then
      begin
        Exit;
      end;

      Place := if Place < 0 then FFiles.Count - 1 else 0;
    end;

    if ShowItem(Place, True) then
    begin
      Exit(True);
    end;

    { OnError may have changed the list }
    if Place >= FFiles.Count then
    begin
      Exit;
    end;
  end;
end;

function TSlideShow.Next: Boolean;
begin
  Result := Step(1);
end;

function TSlideShow.Previous: Boolean;
begin
  Result := Step(-1);
end;

procedure TSlideShow.TimerTick(Sender: TObject);
begin
  FTimer.Enabled := False;
  if Next then
  begin
    Exit;
  end;

  if FLoop then
  begin
    { none of the files can be read now: again after the interval }
    UpdateTimer;
    Exit;
  end;

  FActive := False;
  if Assigned(FOnFinish) then
  begin
    FOnFinish(Self);
  end;
end;

procedure TSlideShow.UpdateTimer;
begin
  { from the start: a picture shown by hand stays its full time too }
  FTimer.Enabled := False;
  FTimer.Interval := FInterval;
  FTimer.Enabled := FActive and (FInterval > 0) and not FTransitioning and Showing and (FItemIndex >= 0) and
    ((FFiles.Count > 1) or not FLoop) and (ComponentState * [csDesigning, csLoading, csDestroying] = []);
end;

procedure TSlideShow.FilesChanged(Sender: TObject);
begin
  if csLoading in ComponentState then
  begin
    Exit;
  end;

  if FFiles.Count = 0 then
  begin
    FItemIndex := -1;
    DropLoader;
    Clear;
    UpdateTimer;
    Exit;
  end;

  { the shown file stays, wherever it is in the list now }
  var ShownIndex := if FShownFile = '' then -1 else FFiles.IndexOf(FShownFile);
  if ShownIndex >= 0 then
  begin
    FItemIndex := ShownIndex;
    LoadAhead;
    UpdateTimer;
    Exit;
  end;

  ShowItem(EnsureRange(FItemIndex, 0, FFiles.Count - 1));
end;

function TSlideShow.GetFiles: TStrings;
begin
  Result := FFiles;
end;

procedure TSlideShow.SetFiles(AValue: TStrings);
begin
  FFiles.Assign(AValue);
end;

function TSlideShow.IsItemIndexStored: Boolean;
begin
  Result := FItemIndex > 0;
end;

procedure TSlideShow.SetItemIndex(AValue: Integer);
begin
  { the files may come after it in the form file: Loaded shows it }
  if csLoading in ComponentState then
  begin
    FItemIndex := AValue;
    Exit;
  end;

  if (AValue < 0) or (AValue >= FFiles.Count) or ((AValue = FItemIndex) and (FShownFile <> '')) then
  begin
    Exit;
  end;

  ShowItem(AValue);
end;

procedure TSlideShow.SetActive(AValue: Boolean);
begin
  if FActive <> AValue then
  begin
    FActive := AValue;
    UpdateTimer;
  end;
end;

procedure TSlideShow.SetInterval(AValue: Integer);
begin
  if FInterval <> AValue then
  begin
    FInterval := Max(0, AValue);
    UpdateTimer;
  end;
end;

procedure TSlideShow.SetLoop(AValue: Boolean);
begin
  if FLoop <> AValue then
  begin
    FLoop := AValue;
    if csLoading in ComponentState then
    begin
      Exit;
    end;

    LoadAhead;
    UpdateTimer;
  end;
end;

procedure TSlideShow.SetFit(AValue: TSlideFit);
begin
  if FFit <> AValue then
  begin
    FFit := AValue;
    Invalidate;
  end;
end;

procedure TSlideShow.SetBackColor(AValue: TColor);
begin
  if FBackColor <> AValue then
  begin
    FBackColor := AValue;
    Invalidate;
  end;
end;

function TSlideShow.GetProgress: Integer;
begin
  Result := if FTransitioning then Round(FProgress * 100) else 100;
end;

procedure TSlideShow.SetProgress(AValue: Integer);
begin
  if not FTransitioning then
  begin
    Exit;
  end;

  TAnimEngine.Cancel(FAnimation);
  FAnimation := 0;
  if AValue >= 100 then
  begin
    FinishTransition;
    Exit;
  end;

  FProgress := Max(0, AValue) / 100;
  Invalidate;
end;
{$ENDREGION}

end.
