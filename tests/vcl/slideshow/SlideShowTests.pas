/// <summary>The transition effects, frame by frame, and the slide show that plays them.</summary>
unit SlideShowTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  System.TypInfo,
  System.IOUtils,
  Winapi.Windows,
  Winapi.ActiveX,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Graphics,
  Vcl.WinForms,
  Vcl.Forms,
  Vcl.Direct2D,
  Vcl.Wic,
  Vcl.SlideTransitions,
  Vcl.SlideShow;
{$ENDREGION}

type
  TTransitionTests = class(TTestCase)
  strict private
    { how many of the pixels are the new scene's, in percent }
    function NewShare(ATransition: TSlideTransition; AProgress: Single; AReverse: Boolean = False): Double;
  published
    procedure EachEffect_StartsOldAndEndsNew;
    procedure EachEffect_ShowsBothOnTheWay;
    procedure RevealingEffects_OnlyGrow;
    procedure Reverse_IsTheOtherWayRound;
    procedure Order_HasEachPlaceOnce;
    procedure Random_IsAnotherOne;
    procedure Draw_StaysInItsRectangle;
  end;

  TSlideShowTests = class(TTestCase)
  strict private
    FFolder: string;
    FForm: TForm;
    FShow: TSlideShow;
    FBad: string;
    FFinished, FChanges, FEnds: Integer;
    procedure BadFile(Sender: TObject; const AFileName: string);
    procedure Changed(Sender: TObject);
    procedure Ended(Sender: TObject);
    procedure Finished(Sender: TObject);
    function PictureFile(const AName: string; AColor: TColor): string;
    { runs messages until the condition holds, or for two seconds }
    function WaitUntil(const ACondition: TFunc<Boolean>): Boolean;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure FirstFile_IsShown;
    procedure Next_PlaysTheTransition;
    procedure Next_GoesRound_OrStops;
    procedure Manual_WaitsForProgress;
    procedure BadFile_IsPassedOver;
    procedure RunsByItself_AndFinishes;
    procedure List_KeepsTheShownFile;
    procedure Pictures_ComeFromCodeToo;
    procedure FreedWhileRunning;
  end;

implementation

const
  Side = 120;
  OldColor = TColor($000000FF);   { red }
  NewColor = TColor($00FF0000);   { blue }

{$REGION 'TTransitionTests'}
function TTransitionTests.NewShare(ATransition: TSlideTransition; AProgress: Single; AReverse: Boolean): Double;
begin
  RandSeed := 1;
  var Order := MakeTransitionOrder(ATransition);
  var Canvas := autofree TD2DBitmapCanvas.Create(Side, Side);
  Chk.IsTrue(Canvas.BeginDraw, 'a surface');
  Canvas.Clear(clWhite);
  DrawTransition(Canvas, ATransition, AProgress, Rect(0, 0, Side, Side), Order, clWhite, AReverse,
    procedure
    begin
      Canvas.FillRect(Rect(0, 0, Side, Side), OldColor);
    end,
    procedure
    begin
      Canvas.FillRect(Rect(0, 0, Side, Side), NewColor);
    end);
  Canvas.EndDraw;

  var Count := 0;
  for var Y := 0 to Side - 1 do
  begin
    for var X := 0 to Side - 1 do
    begin
      { blue over red: also a mixture, by its larger part }
      var Pixel := Canvas.SnapshotPixel(X, Y);
      if (Pixel and $FF) > ((Pixel shr 16) and $FF) then
      begin
        Inc(Count);
      end;
    end;
  end;

  Result := Count * 100 / (Side * Side);
end;

procedure TTransitionTests.EachEffect_StartsOldAndEndsNew;
begin
  for var Transition := stFade to High(TSlideTransition) do
  begin
    var Title := GetEnumName(TypeInfo(TSlideTransition), Ord(Transition));
    Chk.AreEqual(0.0, NewShare(Transition, 0), 0.001, Title + ' at its start');
    Chk.AreEqual(100.0, NewShare(Transition, 1), 0.001, Title + ' at its end');
    Chk.IsTrue(NewShare(Transition, 0.04) < 20, Title + ' begins slowly');
    Chk.IsTrue(NewShare(Transition, 0.97) > 70, Title + Format(' is nearly there: %.1f', [NewShare(Transition, 0.97)]));
  end;
end;

procedure TTransitionTests.EachEffect_ShowsBothOnTheWay;
begin
  for var Transition := stPushLeft to High(TSlideTransition) do
  begin
    { a card is one side or the other, and the fading ones mix }
    if Transition in [stFlipHorizontal, stFlipVertical, stZoomThrough] then
    begin
      Continue;
    end;

    var Share := NewShare(Transition, 0.5);
    Chk.IsTrue((Share > 15) and (Share < 85),
      GetEnumName(TypeInfo(TSlideTransition), Ord(Transition)) + Format(' half way: %.1f', [Share]));
  end;
end;

procedure TTransitionTests.RevealingEffects_OnlyGrow;
begin
  for var Transition := stPushLeft to stZoom do
  begin
    var Last := 0.0;
    for var I := 1 to 10 do
    begin
      var Share := NewShare(Transition, I / 10);
      Chk.IsTrue(Share >= Last - 0.5,
        GetEnumName(TypeInfo(TSlideTransition), Ord(Transition)) + Format(' at %d0: %.1f after %.1f', [I, Share, Last]));
      Last := Share;
    end;
  end;
end;

procedure TTransitionTests.Reverse_IsTheOtherWayRound;
begin
  Chk.AreEqual(0.0, NewShare(stBox, 0, True), 0.001, 'the start');
  Chk.AreEqual(100.0, NewShare(stBox, 1, True), 0.001, 'the end');
  { opening, a box of half the sides is a quarter; closing, all but a quarter }
  Chk.AreEqual(25.0, NewShare(stBox, 0.5), 2, 'opening');
  Chk.AreEqual(75.0, NewShare(stBox, 0.5, True), 2, 'closing');
end;

procedure TTransitionTests.Order_HasEachPlaceOnce;
begin
  for var Transition in [stSpiral, stBlocks] do
  begin
    var Order := MakeTransitionOrder(Transition);
    var Seen := autofree TBits.Create;
    Seen.Size := Length(Order);
    for var Place in Order do
    begin
      Chk.IsFalse(Seen[Place], Format('twice: %d', [Place]));
      Seen[Place] := True;
    end;
  end;
end;

procedure TTransitionTests.Random_IsAnotherOne;
begin
  for var I := 1 to 300 do
  begin
    var Transition := ResolveTransition(stRandom, stFade);
    Chk.IsFalse(Transition in [stRandom, stNone, stFade], 'a real one, and not the last');
  end;

  Chk.IsTrue(ResolveTransition(stBox) = stBox, 'any other is itself');
end;

procedure TTransitionTests.Draw_StaysInItsRectangle;
begin
  for var Transition := stFade to High(TSlideTransition) do
  begin
    var Canvas := autofree TD2DBitmapCanvas.Create(Side, Side);
    Chk.IsTrue(Canvas.BeginDraw, 'a surface');
    Canvas.Clear(clWhite);
    var Inside := Rect(30, 40, 90, 100);
    DrawTransition(Canvas, Transition, 0.6, Inside, MakeTransitionOrder(Transition), clBlack, False,
      procedure
      begin
        Canvas.FillRect(Inside, OldColor);
      end,
      procedure
      begin
        Canvas.FillRect(Inside, NewColor);
      end);
    Canvas.EndDraw;

    var Title := GetEnumName(TypeInfo(TSlideTransition), Ord(Transition));
    for var I := 0 to Side - 1 do
    begin
      for var Edge in [29, 90] do
      begin
        Chk.AreEqual($FFFFFF, Integer(Canvas.SnapshotPixel(Edge, I) and $FFFFFF), Title + ' beside it');
      end;
      for var Edge in [39, 100] do
      begin
        Chk.AreEqual($FFFFFF, Integer(Canvas.SnapshotPixel(I, Edge) and $FFFFFF), Title + ' above or below it');
      end;
    end;
    Chk.IsTrue(Integer(Canvas.SnapshotPixel(60, 70) and $FFFFFF) <> $FFFFFF, Title + ' in it');
  end;
end;
{$ENDREGION}

{$REGION 'TSlideShowTests'}
function TSlideShowTests.PictureFile(const AName: string; AColor: TColor): string;
begin
  Result := TPath.Combine(FFolder, AName);
  var Bitmap := autofree Vcl.Graphics.TBitmap.Create;
  Bitmap.PixelFormat := pf24bit;
  Bitmap.SetSize(60, 40);
  Bitmap.Canvas.Brush.Color := AColor;
  Bitmap.Canvas.FillRect(Rect(0, 0, 60, 40));
  Chk.IsTrue(TWic.SaveToFile(Bitmap, Result), 'the picture is written');
end;

procedure TSlideShowTests.SetUp;
begin
  inherited;
  CoInitialize(nil);
  FFolder := TPath.Combine(ExtractFilePath(ParamStr(0)), 'slides');
  ForceDirectories(FFolder);
  FBad := '';
  FFinished := 0;
  FChanges := 0;
  FEnds := 0;

  FForm := TForm.CreateNew(nil);
  FForm.ClientWidth := 300;
  FForm.ClientHeight := 200;
  FShow := TSlideShow.Create(FForm);
  FShow.Parent := FForm;
  FShow.SetBounds(0, 0, 300, 200);
  FShow.Active := False;
  FShow.Duration := 100;
  FShow.OnChange := Changed;
  FShow.OnTransitionEnd := Ended;
  FShow.OnFinish := Finished;
  FShow.OnError := BadFile;
  FForm.Show;
end;

procedure TSlideShowTests.TearDown;
begin
  FreeAndNil(FForm);
  inherited;
end;

procedure TSlideShowTests.BadFile(Sender: TObject; const AFileName: string);
begin
  FBad := ExtractFileName(AFileName);
end;

procedure TSlideShowTests.Changed(Sender: TObject);
begin
  Inc(FChanges);
end;

procedure TSlideShowTests.Ended(Sender: TObject);
begin
  Inc(FEnds);
end;

procedure TSlideShowTests.Finished(Sender: TObject);
begin
  Inc(FFinished);
end;

function TSlideShowTests.WaitUntil(const ACondition: TFunc<Boolean>): Boolean;
begin
  var StopAt := GetTickCount64 + 2000;
  repeat
    Application.ProcessMessages;
    if ACondition() then
    begin
      Exit(True);
    end;
    Sleep(5);
  until GetTickCount64 > StopAt;
  Result := False;
end;

procedure TSlideShowTests.FirstFile_IsShown;
begin
  Chk.AreEqual(-1, FShow.ItemIndex, 'no files');
  FShow.Files.Add(PictureFile('a.png', clRed));
  FShow.Files.Add(PictureFile('b.png', clBlue));
  Chk.AreEqual(0, FShow.ItemIndex, 'the first');
  Chk.AreEqual(1, FChanges, 'shown once');
end;

procedure TSlideShowTests.Next_PlaysTheTransition;
begin
  FShow.Files.Add(PictureFile('a.png', clRed));
  FShow.Files.Add(PictureFile('b.png', clBlue));
  FShow.Settle;
  FEnds := 0;
  Chk.IsTrue(FShow.Next, 'there is a next one');
  Chk.AreEqual(1, FShow.ItemIndex, 'the second');
  Chk.IsTrue(WaitUntil(function: Boolean begin Result := FEnds = 1; end), 'the transition ends');
  Chk.IsFalse(FShow.Transitioning, 'and is over');
  Chk.AreEqual(100, FShow.Progress, 'at its end');
end;

procedure TSlideShowTests.Next_GoesRound_OrStops;
begin
  FShow.Files.Add(PictureFile('a.png', clRed));
  FShow.Files.Add(PictureFile('b.png', clBlue));
  Chk.IsTrue(FShow.Previous, 'round to the last');
  Chk.AreEqual(1, FShow.ItemIndex, 'the last');
  FShow.Loop := False;
  Chk.IsFalse(FShow.Next, 'nothing after the last');
  Chk.AreEqual(1, FShow.ItemIndex, 'still the last');
end;

procedure TSlideShowTests.Manual_WaitsForProgress;
begin
  FShow.Manual := True;
  FShow.Files.Add(PictureFile('a.png', clRed));
  Chk.IsTrue(FShow.Transitioning, 'it waits');
  Chk.AreEqual(0, FShow.Progress, 'at its start');
  FShow.Progress := 40;
  Chk.AreEqual(40, FShow.Progress, 'where it was put');
  FShow.Progress := 100;
  Chk.IsFalse(FShow.Transitioning, 'done');
  Chk.AreEqual(1, FEnds, 'ended once');
end;

procedure TSlideShowTests.BadFile_IsPassedOver;
begin
  FShow.Files.Add(PictureFile('a.png', clRed));
  FShow.Files.Add(TPath.Combine(FFolder, 'none.png'));
  FShow.Files.Add(PictureFile('c.png', clGreen));
  Chk.IsTrue(FShow.Next, 'one after the bad one');
  Chk.AreEqual('none.png', FBad, 'told');
  Chk.AreEqual(2, FShow.ItemIndex, 'the one after it');
end;

procedure TSlideShowTests.RunsByItself_AndFinishes;
begin
  FShow.Files.Add(PictureFile('a.png', clRed));
  FShow.Files.Add(PictureFile('b.png', clBlue));
  FShow.Loop := False;
  FShow.Interval := 50;
  FShow.Active := True;
  Chk.IsTrue(WaitUntil(function: Boolean begin Result := FFinished = 1; end), 'it comes to the end');
  Chk.AreEqual(1, FShow.ItemIndex, 'at the last one');
  Chk.IsFalse(FShow.Active, 'and stops');
end;

procedure TSlideShowTests.List_KeepsTheShownFile;
begin
  var First := PictureFile('a.png', clRed);
  FShow.Files.Add(First);
  FShow.Files.Insert(0, PictureFile('b.png', clBlue));
  Chk.AreEqual(1, FShow.ItemIndex, 'moved along with it');
  Chk.AreEqual(1, FChanges, 'and not shown again');
  FShow.Files.Clear;
  Chk.AreEqual(-1, FShow.ItemIndex, 'none');
end;

procedure TSlideShowTests.Pictures_ComeFromCodeToo;
begin
  Chk.IsTrue(FShow.LoadFromFile(PictureFile('a.png', clRed)), 'a file');
  Chk.IsFalse(FShow.LoadFromBytes([1, 2, 3]), 'not a picture');
  Chk.AreEqual(1, FChanges, 'the first stays');
  Chk.IsTrue(FShow.LoadFromBytes(TFile.ReadAllBytes(PictureFile('b.png', clBlue))), 'bytes');
  var Bitmap := autofree Vcl.Graphics.TBitmap.Create;
  Bitmap.SetSize(10, 10);
  FShow.LoadFromBitmap(Bitmap);
  Chk.AreEqual(3, FChanges, 'and a bitmap');
end;

procedure TSlideShowTests.FreedWhileRunning;
begin
  FShow.Files.Add(PictureFile('a.png', clRed));
  FShow.Files.Add(PictureFile('b.png', clBlue));
  FShow.Next;
  FreeAndNil(FShow);
  WaitUntil(function: Boolean begin Result := False; end);
end;
{$ENDREGION}

initialization
  RegisterTest(TTransitionTests);
  RegisterTest(TSlideShowTests);

end.
