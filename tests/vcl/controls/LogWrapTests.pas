{ The log viewer's word wrap: a long message takes the lines it needs, and everything that finds a row by its place - a click,
  the keys, the wheel, the scroll bar, following the newest - knows that the rows differ in height. The clicks, keys and wheel
  turns are the messages Windows sends to the form. }
unit LogWrapTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.Math,
  System.UITypes,
  System.Log,
  Winapi.Windows,
  Winapi.Messages,
  fpcunit,
  testregistry,
  TestChk,
  TestPictures,
  Vcl.Graphics,
  Vcl.Controls,
  Vcl.WinControls,
  Vcl.Forms,
  Vcl.Themes,
  Vcl.ControlCommands,
  Vcl.LogHighlighter,
  Vcl.LogViewer;
{$ENDREGION}

type
  TLogWrapTests = class(TTestCase)
  private
    FHost: TForm;
    FViewer: TLogViewer;
    FAsked, FLeast, FMost: Integer;
    FLink: string;
    procedure EntryAsked(ASender: TObject; AIndex: Integer; var AEntry: TLogEntry);
    procedure LinkClicked(ASender: TObject; AEntryIndex: Integer; const ALinkText, ALinkData: string);
    procedure Painted;
    function RowAt(AY: Integer): Integer;
    { the first and the last line of pixels of a row in the view; -1 when it is not shown }
    procedure FindRow(ARow: Integer; out ATop, ABottom: Integer);
    function HeightOf(ARow: Integer): Integer;
    function ViewBottom: Integer;
    { the last row is whole: its end is the end of the view (or above it) }
    procedure CheckLastIsWhole(const AWhen: string);
    procedure ClickAt(AX, AY: Integer);
    procedure Press(AKey: Word; AShift: TShiftState = []);
    procedure Wheel(ANotches: Integer);
    procedure Fill(ACount: Integer);
    procedure SetTheHostWidth(AWidth: Integer);
    procedure SetDpi(ADpi: Integer);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Off_RowsAreAsBefore;
    procedure LongMessage_MakesTheRowTaller;
    procedure VeryLongWord_IsLaidOutInTime;
    procedure LineBreaks_AreLines;
    procedure Click_OnTheSecondLineSelectsItsRow;
    procedure SelectionBand_CoversEveryLine;
    procedure Selecting_DoesNotChangeTheHeight;
    procedure Link_OnTheSecondLine;
    procedure End_ShowsTheLastWhole;
    procedure Down_ReachesTheLastWhole;
    procedure PageDown_SkipsNothing;
    procedure Up_GoesBackToTheFirst;
    procedure AutoScroll_FollowsLongEntries;
    procedure AutoScroll_FromAThread;
    procedure AutoScroll_StopsWhenScrolledUp;
    procedure NewestFirst_StaysOnTop;
    procedure TallEntry_IsReadToItsEnd;
    procedure Width_WrapsAgain;
    procedure Width_KeepsFollowing;
    procedure Font_WrapsAgain;
    procedure ScreenScale_ClickFindsItsRow;
    procedure Filter_KeepsAPlace;
    procedure Trimming_KeepsThePlace;
    procedure ScrollBar_GoesToBothEnds;
    procedure Off_ScrollBarGoesToTheEnd;
    procedure Find_ShowsTheRow;
    procedure VirtualMode_AsksForTheRowsShown;
    procedure VirtualMode_FollowsAndTrims;
    procedure Command_Toggles;
    procedure Toggle_KeepsTheSelectedRowInView;
    procedure Pictures;
  end;

implementation

type
  TLogViewerAccess = class(TLogViewer);

const
  LONG_TEXT = 'The nightly job read the orders of every shop, compared them with the stock of the warehouse and wrote ' +
    'the differences to the ledger, where the accountant looks at them in the morning.';
  LONG_KOREAN = '주문 1024건을 모두 읽어 창고 재고와 견주었고 차이가 난 품목은 장부에 적어 두었으니 아침에 담당자가 확인한 뒤 ' +
    '발주 수량을 고쳐 거래처로 다시 보내야 합니다.';

procedure TLogWrapTests.SetUp;
begin
  FHost := TForm.CreateNew(nil);
  FHost.Position := poDesigned;
  FHost.SetBounds(0, 0, 480, 320);
  FViewer := TLogViewer.Create(FHost);
  FViewer.UnsubscribeFromLog;
  FViewer.Parent := FHost;
  FViewer.Align := alClient;
  FViewer.NewestFirst := False;
  FViewer.WordWrap := True;
  FAsked := 0;
  FLeast := MaxInt;
  FMost := -1;
end;

procedure TLogWrapTests.TearDown;
begin
  FreeAndNil(FHost);
end;

procedure TLogWrapTests.EntryAsked(ASender: TObject; AIndex: Integer; var AEntry: TLogEntry);
begin
  Inc(FAsked);
  FLeast := Min(FLeast, AIndex);
  FMost := Max(FMost, AIndex);
  AEntry.Level := llInfo;
  AEntry.Text := IntToStr(AIndex) + ' ' + LONG_TEXT;
end;

procedure TLogWrapTests.LinkClicked(ASender: TObject; AEntryIndex: Integer; const ALinkText, ALinkData: string);
begin
  FLink := IntToStr(AEntryIndex) + ':' + ALinkText;
end;

procedure TLogWrapTests.Painted;
begin
  FHost.Show;
  FHost.ActiveControl := FViewer;
  Application.ProcessMessages;
  FViewer.Repaint;
end;

function TLogWrapTests.RowAt(AY: Integer): Integer;
begin
  var Column: TLogColumn;
  FViewer.HitTest(FViewer.ClientWidth div 2, AY, Result, Column);
end;

procedure TLogWrapTests.FindRow(ARow: Integer; out ATop, ABottom: Integer);
begin
  ATop := -1;
  ABottom := -1;
  for var Y := 0 to FViewer.ClientHeight - 1 do
    if RowAt(Y) = ARow then
    begin
      if ATop < 0 then
        ATop := Y;
      ABottom := Y;
    end;
end;

function TLogWrapTests.HeightOf(ARow: Integer): Integer;
begin
  var Top, Bottom: Integer;
  FindRow(ARow, Top, Bottom);
  Result := if Top < 0 then 0 else Bottom - Top + 1;
end;

function TLogWrapTests.ViewBottom: Integer;
begin
  Result := FViewer.ClientHeight - 1;
end;

procedure TLogWrapTests.CheckLastIsWhole(const AWhen: string);
begin
  var Last := FViewer.FilteredCount - 1;
  Chk.AreEqual(Last, RowAt(ViewBottom), AWhen + ': the last row is at the bottom');
  { a long row above it, whole in the view, has the same message }
  Chk.IsTrue(HeightOf(Last) > 40, AWhen);
  Chk.AreEqual(HeightOf(Last - 2), HeightOf(Last), AWhen + ': whole');
end;

procedure TLogWrapTests.ClickAt(AX, AY: Integer);
begin
  var Where := FViewer.ClientToScreen(Point(AX, AY));
  Winapi.Windows.ScreenToClient(FHost.Handle, Where);
  SendMessage(FHost.Handle, WM_LBUTTONDOWN, MK_LBUTTON, MakeLong(Where.X, Where.Y));
  SendMessage(FHost.Handle, WM_LBUTTONUP, 0, MakeLong(Where.X, Where.Y));
end;

procedure TLogWrapTests.Press(AKey: Word; AShift: TShiftState);
begin
  { the keys held down are the keyboard's own state: with one, the control is given the key itself }
  if AShift = [] then
    SendMessage(FHost.Handle, WM_KEYDOWN, AKey, 0)
  else
    TLogViewerAccess(FViewer).KeyDown(AKey, AShift);
end;

procedure TLogWrapTests.Wheel(ANotches: Integer);
begin
  var Where := FViewer.ClientToScreen(Point(100, 100));
  FViewer.Perform(WM_MOUSEWHEEL, WPARAM(MakeLong(0, Word(SmallInt(ANotches * WHEEL_DELTA)))),
    LPARAM(MakeLong(Word(Where.X), Word(Where.Y))));
end;

{ short and long ones in turn }
procedure TLogWrapTests.Fill(ACount: Integer);
begin
  for var I := 0 to ACount - 1 do
    FViewer.Log(IntToStr(I) + ' ' + (if Odd(I) then LONG_TEXT else 'short'));
end;

procedure TLogWrapTests.SetTheHostWidth(AWidth: Integer);
begin
  FHost.Width := AWidth;
  Application.ProcessMessages;
  FViewer.Repaint;
end;

procedure TLogWrapTests.Off_RowsAreAsBefore;
begin
  FViewer.WordWrap := False;
  Fill(40);
  Painted;
  FViewer.TopIndex := 0;
  var Height := HeightOf(0);
  Chk.IsTrue(Height >= 24);
  for var Row := 1 to 5 do
    Chk.AreEqual(Height, HeightOf(Row), 'row ' + IntToStr(Row));
  Chk.IsFalse(TLogViewer.Create(FHost).WordWrap, 'off unless asked for');

  { on and off again: the same rows at the same places }
  FViewer.WordWrap := True;
  Chk.IsTrue(HeightOf(1) > Height, 'on');
  FViewer.WordWrap := False;
  Chk.AreEqual(Height, HeightOf(1), 'off again');
end;

procedure TLogWrapTests.LongMessage_MakesTheRowTaller;
begin
  FViewer.Log('short');
  FViewer.Log(LONG_TEXT);
  FViewer.Log(LONG_KOREAN);
  FViewer.Log(StringOfChar('W', 200));
  FViewer.Log('short');
  Painted;
  var One := HeightOf(0);
  Chk.IsTrue(HeightOf(1) >= One + 2 * 10, 'words');
  Chk.IsTrue(HeightOf(2) >= One + 2 * 10, 'Korean');
  Chk.IsTrue(HeightOf(3) >= One + 2 * 10, 'one word longer than the column');
  Chk.AreEqual(One, HeightOf(4), 'a short one is a row as before');
end;

{ Korean without a space: keeping words together cost a layout of seconds, for a word no line can hold }
procedure TLogWrapTests.VeryLongWord_IsLaidOutInTime;
begin
  { shown before it is timed: on a desktop of its own (lumi tests --hidden) Windows takes two seconds to activate a
    window, which is no layout }
  Painted;
  FViewer.Log(StringOfChar(#$AC00, 200000));
  var Start := GetTickCount64;
  Painted;
  Chk.IsTrue(GetTickCount64 - Start < 1200, IntToStr(GetTickCount64 - Start) + ' ms');
  Chk.IsTrue(HeightOf(0) > 100, 'it takes many lines');
end;

procedure TLogWrapTests.LineBreaks_AreLines;
begin
  FViewer.Log('one'#13#10'two'#10'three'#13#10);
  FViewer.Log('one');
  FViewer.Log('');
  FViewer.Log('one'#10'two');
  Painted;
  var One := HeightOf(1);
  var Line := HeightOf(3) - One;
  Chk.IsTrue(Line >= 10, 'a second line');
  Chk.AreEqual(One + 2 * Line, HeightOf(0), 'three lines, none for the break at the end');
  Chk.AreEqual(One, HeightOf(2), 'an empty message');
end;

procedure TLogWrapTests.Click_OnTheSecondLineSelectsItsRow;
begin
  Fill(8);
  Painted;
  FViewer.TopIndex := 0;
  var One := HeightOf(0);
  var Top, Bottom: Integer;
  FindRow(1, Top, Bottom);
  { where the row after it would be if every row were one line high }
  ClickAt(FViewer.ClientWidth div 2, Top + One + 4);
  Chk.AreEqual(1, FViewer.SelectedStart, 'its second line');
  ClickAt(FViewer.ClientWidth div 2, Bottom - 1);
  Chk.AreEqual(1, FViewer.SelectedStart, 'its last line');
  ClickAt(FViewer.ClientWidth div 2, Bottom + 3);
  Chk.AreEqual(2, FViewer.SelectedStart, 'the row under it');
end;

procedure TLogWrapTests.SelectionBand_CoversEveryLine;
begin
  Fill(8);
  Painted;
  FViewer.TopIndex := 0;
  var Top, Bottom: Integer;
  FindRow(1, Top, Bottom);
  FViewer.SelectEntry(1);
  FViewer.TopIndex := 0;
  Painted;
  var Name := PictureFile('logwrapband.bmp');
  FHost.SaveScreenshot(Name);
  var Shot := autofree Vcl.Graphics.TBitmap.Create;
  Shot.LoadFromFile(Name);
  var Origin := FHost.ScreenToClient(FViewer.ClientToScreen(Point(0, 0)));
  var Scale := Shot.Width / FHost.ClientWidth;
  var ColorAt := function(AY: Integer): TColor
    begin
      { left of the time: nothing is written there }
      Result := Shot.Canvas.Pixels[Round((Origin.X + 2) * Scale), Round((Origin.Y + AY) * Scale)];
    end;
  Chk.IsTrue(ColorAt(Top + 3) <> ColorAt(Bottom + 4), 'the band is seen');
  Chk.AreEqual(Integer(ColorAt(Top + 3)), Integer(ColorAt(Bottom - 2)), 'to the last line');
end;

{ bold pieces are wider: a selected row is drawn in one colour and stays as high as it was }
procedure TLogWrapTests.Selecting_DoesNotChangeTheHeight;
begin
  FViewer.SyntaxHighlight := True;
  FViewer.HighlightRules.Clear;
  var Rule := FViewer.HighlightRules.Add as TLogHighlightRule;
  Rule.Pattern := '[a-z]+';
  Rule.Bold := True;
  Fill(6);
  Painted;
  FViewer.TopIndex := 0;
  var Height := HeightOf(1);
  ClickAt(FViewer.ClientWidth div 2, HeightOf(0) + HeightOf(0) + 5);
  Chk.AreEqual(1, FViewer.SelectedStart);
  Painted;
  Chk.AreEqual(Height, HeightOf(1));
end;

procedure TLogWrapTests.Link_OnTheSecondLine;
begin
  FViewer.SyntaxHighlight := True;
  FViewer.HighlightRules.Clear;
  var Rule := FViewer.HighlightRules.Add as TLogHighlightRule;
  Rule.Pattern := 'order-\d+';
  Rule.IsLink := True;
  FViewer.OnLinkClick := LinkClicked;
  FViewer.Log('first');
  FViewer.Log('가나다 라마바'#13#10'order-77 again');
  Painted;
  var Top, Bottom: Integer;
  FindRow(1, Top, Bottom);
  var Left := FViewer.HeaderColumnRect(lcMessage).Left + 16;
  FLink := '';
  ClickAt(Left, Top + 6);
  Chk.AreEqual('', FLink, 'the first line has none');
  ClickAt(Left, Bottom - 8);
  Chk.AreEqual('1:order-77', FLink);
end;

procedure TLogWrapTests.End_ShowsTheLastWhole;
begin
  FViewer.AutoScroll := False;
  Fill(60);
  Painted;
  Chk.AreEqual(0, FViewer.TopIndex);
  Press(VK_END, [ssCtrl]);
  Painted;
  Chk.AreEqual(59, FViewer.SelectedStart);
  CheckLastIsWhole('Ctrl+End');
  var AtEnd := FViewer.TopIndex;
  FViewer.AutoScroll := False;
  FViewer.TopIndex := 59;
  Chk.AreEqual(AtEnd, FViewer.TopIndex, 'nothing is under the last row');
end;

procedure TLogWrapTests.Down_ReachesTheLastWhole;
begin
  FViewer.AutoScroll := False;
  Fill(40);
  Painted;
  ClickAt(FViewer.ClientWidth div 2, HeightOf(0));
  var Start := FViewer.SelectedStart;
  for var I := Start + 1 to 39 do
  begin
    Press(VK_DOWN);
    Chk.AreEqual(I, FViewer.SelectedStart);
    var Top, Bottom: Integer;
    FindRow(I, Top, Bottom);
    Chk.IsTrue(Top >= 0, 'row ' + IntToStr(I) + ' is shown');
    { the row above it is shown too, so its top is whole; its end is in the view or at its bottom }
    Chk.IsTrue((I = 0) or (RowAt(Top - 1) = I - 1), 'the top of row ' + IntToStr(I));
    if Odd(I) then
      Chk.IsTrue(Bottom - Top > 40, 'every line of row ' + IntToStr(I));
  end;
  CheckLastIsWhole('Down');
end;

procedure TLogWrapTests.PageDown_SkipsNothing;
begin
  FViewer.AutoScroll := False;
  Fill(60);
  Painted;
  var Seen := RowAt(ViewBottom);
  var Pages := 0;
  repeat
    Press(VK_NEXT);
    Inc(Pages);
    var First := FViewer.TopIndex;
    Chk.IsTrue(First <= Seen, Format('page %d begins at %d, seen to %d', [Pages, First, Seen]));
    var Reached := RowAt(ViewBottom);
    Chk.IsTrue(Reached >= Seen, 'forward');
    Seen := Reached;
  until (Seen = 59) and FViewer.AutoScroll or (Pages > 100);
  Chk.IsTrue(Pages < 60, 'the end is reached');
  CheckLastIsWhole('PageDown');
  for var I := 1 to 100 do
    Press(VK_PRIOR);
  Chk.AreEqual(0, FViewer.TopIndex);
  Chk.IsFalse(FViewer.AutoScroll);
end;

procedure TLogWrapTests.Up_GoesBackToTheFirst;
begin
  Fill(30);
  Painted;
  Press(VK_END, [ssCtrl]);
  for var I := 28 downto 0 do
  begin
    Press(VK_UP);
    Chk.AreEqual(I, FViewer.SelectedStart);
    Chk.IsTrue(HeightOf(I) > 0, 'row ' + IntToStr(I) + ' is shown');
  end;
  Chk.AreEqual(0, FViewer.TopIndex);
  Chk.AreEqual(0, RowAt(FViewer.HeaderColumnRect(lcMessage).Bottom));
end;

procedure TLogWrapTests.AutoScroll_FollowsLongEntries;
begin
  Painted;
  for var I := 0 to 40 do
  begin
    FViewer.Log(IntToStr(I) + ' ' + LONG_TEXT + ' ' + LONG_KOREAN);
    Application.ProcessMessages;
    if I >= 5 then
    begin
      Chk.AreEqual(I, RowAt(ViewBottom), 'the newest at the bottom');
      Chk.IsTrue(HeightOf(I) = HeightOf(I - 1), 'and whole');
    end;
  end;
end;

procedure TLogWrapTests.AutoScroll_FromAThread;
begin
  Painted;
  var Worker := TThread.CreateAnonymousThread(procedure
    begin
      for var I := 0 to 199 do
        FViewer.Log(IntToStr(I) + ' ' + LONG_TEXT);
    end);
  Worker.FreeOnTerminate := False;
  Worker.Start;
  while not Worker.Finished do
    Application.ProcessMessages;
  Worker.Free;
  Application.ProcessMessages;
  Chk.AreEqual(200, FViewer.FilteredCount);
  Chk.AreEqual(199, RowAt(ViewBottom));
end;

procedure TLogWrapTests.AutoScroll_StopsWhenScrolledUp;
begin
  Fill(40);
  Painted;
  for var I := 1 to 3 do
    Wheel(1);
  Chk.IsFalse(FViewer.AutoScroll);
  var Top := FViewer.TopIndex;
  var Row := RowAt(ViewBottom);
  Chk.IsTrue(Row < 39, 'scrolled up');
  FViewer.Log(LONG_TEXT);
  Painted;
  Chk.AreEqual(Top, FViewer.TopIndex, 'what is read stays');
  Chk.AreEqual(Row, RowAt(ViewBottom));
  for var I := 1 to 10 do
    Wheel(-1);
  Chk.IsTrue(FViewer.AutoScroll, 'at the end it follows again');
  FViewer.Log(LONG_TEXT);
  Chk.AreEqual(41, RowAt(ViewBottom));
end;

procedure TLogWrapTests.NewestFirst_StaysOnTop;
begin
  FViewer.NewestFirst := True;
  Fill(40);
  Painted;
  Chk.AreEqual(0, FViewer.TopIndex);
  Chk.IsTrue(HeightOf(0) > HeightOf(1), 'the newest is the long one');
  FViewer.Log('short');
  Chk.IsTrue(HeightOf(0) < HeightOf(1), 'the heights go with their entries');
  Wheel(-1);
  Chk.IsFalse(FViewer.AutoScroll);
  Wheel(1);
  Chk.IsTrue(FViewer.AutoScroll);
  Press(VK_END, [ssCtrl]);
  FViewer.AutoScroll := False;
  FViewer.TopIndex := 40;
  Chk.AreEqual(40, RowAt(ViewBottom), 'the oldest at the bottom');
end;

{ an entry of more lines than the view has: by the keys and the wheel all of it comes by }
procedure TLogWrapTests.TallEntry_IsReadToItsEnd;
begin
  FViewer.AutoScroll := False;
  FViewer.Log('before');
  var Text := 'line 0';
  for var I := 1 to 99 do
    Text := Text + #13#10 + 'line ' + IntToStr(I);
  FViewer.Log(Text);
  FViewer.Log('after');
  Painted;
  ClickAt(FViewer.ClientWidth div 2, HeightOf(0));
  Press(VK_HOME, [ssCtrl]);
  Press(VK_DOWN);
  Chk.AreEqual(1, FViewer.SelectedStart);
  Chk.AreEqual(1, FViewer.TopIndex, 'from its first line');
  var Steps := 0;
  while (FViewer.SelectedStart = 1) and (Steps < 500) do
  begin
    Press(VK_DOWN);
    Inc(Steps);
  end;
  Chk.IsTrue(Steps > 40, 'through its lines: ' + IntToStr(Steps));
  Chk.AreEqual(2, FViewer.SelectedStart, 'then the next row');
  Chk.AreEqual(2, RowAt(ViewBottom));

  { up: from its first line that shows, back to its top }
  Press(VK_UP);
  Chk.AreEqual(1, FViewer.SelectedStart);
  Press(VK_UP);
  Chk.AreEqual(0, FViewer.SelectedStart);

  { the wheel goes through it too }
  FViewer.TopIndex := 1;
  Steps := 0;
  while (RowAt(ViewBottom) = 1) and (Steps < 500) do
  begin
    Wheel(-1);
    Inc(Steps);
  end;
  Chk.IsTrue(Steps > 10, 'turns: ' + IntToStr(Steps));

  { alone in the list, and followed: its end }
  FViewer.Clear;
  FViewer.AutoScroll := True;
  FViewer.Log(Text);
  Painted;
  Chk.AreEqual(0, RowAt(ViewBottom));
  Wheel(1);
  Chk.IsFalse(FViewer.AutoScroll, 'there was more above');
end;

procedure TLogWrapTests.Width_WrapsAgain;
begin
  Fill(4);
  Painted;
  var Narrow := HeightOf(1);
  SetTheHostWidth(900);
  var Wide := HeightOf(1);
  Chk.IsTrue(Wide < Narrow, Format('%d and %d', [Narrow, Wide]));
  SetTheHostWidth(480);
  Chk.AreEqual(Narrow, HeightOf(1));
  { a column beside it takes from its width }
  FViewer.ColumnWidth[lcTimestamp] := 250;
  FViewer.Repaint;
  Chk.IsTrue(HeightOf(1) > Narrow, 'a wider column beside it');
end;

procedure TLogWrapTests.Width_KeepsFollowing;
begin
  Fill(41);
  FViewer.Log(LONG_TEXT);
  Painted;
  Chk.AreEqual(41, RowAt(ViewBottom));
  SetTheHostWidth(300);
  Chk.AreEqual(41, RowAt(ViewBottom), 'narrower');
  SetTheHostWidth(900);
  Chk.AreEqual(41, RowAt(ViewBottom), 'wider');
  FHost.Height := 200;
  Application.ProcessMessages;
  Chk.AreEqual(41, RowAt(ViewBottom), 'lower');
end;

procedure TLogWrapTests.Font_WrapsAgain;
begin
  Fill(3);
  Painted;
  var One := HeightOf(0);
  var Long := HeightOf(1);
  FViewer.Font.Size := 14;
  FViewer.Repaint;
  Chk.IsTrue(HeightOf(0) > One, 'a larger font');
  Chk.IsTrue(HeightOf(1) > Long);
end;

{ what Windows says when the window comes to a screen of another scale: the control keeps its own units, the window draws them larger }
procedure TLogWrapTests.SetDpi(ADpi: Integer);
begin
  var Place: TRect;
  GetWindowRect(FHost.Handle, Place);
  var Now := GetDpiForWindow(FHost.Handle);
  Place.Width := MulDiv(Place.Width, ADpi, Now);
  Place.Height := MulDiv(Place.Height, ADpi, Now);
  SendMessage(FHost.Handle, WM_DPICHANGED, MakeWParam(ADpi, ADpi), LPARAM(@Place));
  Painted;
end;

procedure TLogWrapTests.ScreenScale_ClickFindsItsRow;
begin
  Fill(8);
  Painted;
  FViewer.TopIndex := 0;
  SetDpi(144);
  Chk.AreEqual(0, FViewer.TopIndex);
  var Top, Bottom: Integer;
  FindRow(1, Top, Bottom);
  Chk.IsTrue(Bottom - Top > 40, 'wrapped');
  ClickAt(FViewer.ClientWidth div 2, Bottom - 2);
  Chk.AreEqual(1, FViewer.SelectedStart, 'its last line');
  ClickAt(FViewer.ClientWidth div 2, Bottom + 3);
  Chk.AreEqual(2, FViewer.SelectedStart, 'the row under it');
end;

procedure TLogWrapTests.Filter_KeepsAPlace;
begin
  Fill(60);
  Painted;
  FViewer.AutoScroll := False;
  FViewer.Filter.Text := 'short';
  Painted;
  Chk.AreEqual(30, FViewer.FilteredCount);
  Chk.AreEqual(HeightOf(29), HeightOf(28), 'the heights are the rows'' own');
  FViewer.Filter.Text := 'ledger';
  Painted;
  Chk.IsTrue(HeightOf(FViewer.TopIndex + 1) > 40);
  FViewer.Filter.Text := 'nothing like this';
  Painted;
  Chk.AreEqual(-1, RowAt(100));
  Chk.AreEqual(0, FViewer.TopIndex);
  FViewer.Filter.Text := '';
  Painted;
  Chk.IsTrue(RowAt(ViewBottom) >= 0);
end;

{ the oldest go: the same entries stay in view }
procedure TLogWrapTests.Trimming_KeepsThePlace;
begin
  FViewer.MaxEntries := 100;
  FViewer.AutoScroll := False;
  Fill(110);
  Painted;
  FViewer.TopIndex := 60;
  var Top := FViewer.GetEntry(FViewer.TopIndex).Text;
  FViewer.Log(LONG_TEXT);
  Painted;
  Chk.AreEqual(100, FViewer.FilteredCount, 'trimmed');
  Chk.AreEqual(Top, FViewer.GetEntry(FViewer.TopIndex).Text);
  Chk.AreEqual('short', FViewer.GetEntry(FViewer.TopIndex).Text.Split([' '])[1]);
  Chk.IsTrue(HeightOf(FViewer.TopIndex + 1) > HeightOf(FViewer.TopIndex));
end;

procedure TLogWrapTests.ScrollBar_GoesToBothEnds;
begin
  FViewer.AutoScroll := False;
  Fill(60);
  Painted;
  var Bar := FViewer.ClientWidth - 3;
  var Viewer := TLogViewerAccess(FViewer);
  Viewer.MouseDown(mbLeft, [ssLeft], Bar, 4);
  Viewer.MouseMove([ssLeft], Bar, FViewer.ClientHeight div 2);
  var Middle := FViewer.TopIndex;
  Chk.IsTrue((Middle > 10) and (Middle < 50), 'the middle: ' + IntToStr(Middle));
  Viewer.MouseMove([ssLeft], Bar, FViewer.ClientHeight - 1);
  Chk.AreEqual(59, RowAt(ViewBottom));
  Chk.IsTrue(FViewer.AutoScroll);
  Viewer.MouseMove([ssLeft], Bar, 0);
  Chk.AreEqual(0, FViewer.TopIndex);
  Viewer.MouseUp(mbLeft, [], Bar, 0);
end;

{ without the wrap: the thumb is longer than its least length here, and the end was not reached }
procedure TLogWrapTests.Off_ScrollBarGoesToTheEnd;
begin
  FViewer.WordWrap := False;
  FViewer.AutoScroll := False;
  Fill(60);
  Painted;
  var Bar := FViewer.ClientWidth - 3;
  var Viewer := TLogViewerAccess(FViewer);
  Viewer.MouseDown(mbLeft, [ssLeft], Bar, 1);
  Viewer.MouseMove([ssLeft], Bar, FViewer.ClientHeight - 1);
  Viewer.MouseUp(mbLeft, [], Bar, FViewer.ClientHeight - 1);
  Chk.IsTrue(FViewer.AutoScroll, 'the end is reached: ' + IntToStr(FViewer.TopIndex));
end;

procedure TLogWrapTests.Find_ShowsTheRow;
begin
  Fill(60);
  Painted;
  FViewer.TopIndex := 0;
  Chk.IsTrue(FViewer.FindNext('41 The nightly'));
  Painted;
  Chk.AreEqual(41, FViewer.SelectedStart);
  var Top, Bottom: Integer;
  FindRow(41, Top, Bottom);
  Chk.IsTrue((Top > 60) and (Bottom < FViewer.ClientHeight - 40), Format('in the middle: %d to %d', [Top, Bottom]));
  FViewer.ToggleBookmark(3);
  FViewer.TopIndex := 0;
  Chk.IsTrue(FViewer.GotoBookmark(3));
  Chk.IsTrue(HeightOf(41) > 40);
end;

procedure TLogWrapTests.VirtualMode_AsksForTheRowsShown;
begin
  FViewer.AutoScroll := False;
  FViewer.VirtualMode := True;
  FViewer.OnGetEntry := EntryAsked;
  FViewer.VirtualCount := 1000000;
  Painted;
  Chk.IsTrue((FMost >= 1) and (FMost < 14), 'from the top: to ' + IntToStr(FMost));
  FLeast := MaxInt;
  FMost := -1;
  FAsked := 0;
  FViewer.TopIndex := 500000;
  Painted;
  Chk.AreEqual(500000, FViewer.TopIndex);
  Chk.AreEqual(500000, FLeast, 'none above');
  Chk.AreEqual(RowAt(ViewBottom), FMost, 'none below');
  Chk.IsTrue(FAsked < 200, IntToStr(FAsked) + ' questions');

  FLeast := MaxInt;
  Press(VK_END, [ssCtrl]);
  Painted;
  Chk.AreEqual(999999, RowAt(ViewBottom));
  Chk.IsTrue(FLeast > 999980, 'only the last ones: from ' + IntToStr(FLeast));
end;

procedure TLogWrapTests.VirtualMode_FollowsAndTrims;
begin
  FViewer.VirtualMode := True;
  FViewer.OnGetEntry := EntryAsked;
  FViewer.VirtualCount := 50;
  Painted;
  Chk.AreEqual(49, RowAt(ViewBottom));
  FViewer.VirtualCount := 80;
  Painted;
  Chk.AreEqual(79, RowAt(ViewBottom), 'followed');
  FViewer.AutoScroll := False;
  FViewer.TopIndex := 40;
  FViewer.VirtualRemoved(30);
  Painted;
  Chk.AreEqual(10, FViewer.TopIndex, 'the same line on top');
  FViewer.VirtualReset(2);
  Painted;
  Chk.AreEqual(0, FViewer.TopIndex);
  Chk.IsTrue(HeightOf(1) > 40);
end;

procedure TLogWrapTests.Command_Toggles;
begin
  Fill(3);
  Painted;
  FViewer.TopIndex := 0;
  var Wrapped := HeightOf(1);
  ExecuteControlCommand(FViewer, 'WordWrap', '');
  Chk.IsFalse(FViewer.WordWrap);
  Chk.AreEqual(HeightOf(0), HeightOf(1));
  ExecuteControlCommand(FViewer, 'WordWrap', '');
  Chk.IsTrue(FViewer.WordWrap);
  Chk.AreEqual(Wrapped, HeightOf(1));
end;

{ a long line is chosen, and wrapped to be read: it is still there }
procedure TLogWrapTests.Toggle_KeepsTheSelectedRowInView;
begin
  FViewer.WordWrap := False;
  FViewer.AutoScroll := False;
  Fill(40);
  Painted;
  var Row := RowAt(ViewBottom - 30);
  ClickAt(FViewer.ClientWidth div 2, ViewBottom - 30);
  Chk.AreEqual(Row, FViewer.SelectedStart);
  FViewer.WordWrap := True;
  Chk.IsTrue(HeightOf(Row) > 20, 'wrapped');
  FViewer.WordWrap := False;
  Chk.IsTrue(HeightOf(Row) > 20, 'and back');
end;

{ to be looked at: LUMI_KEEP_SHOTS=1 keeps them. A form of its own for each: the light and the dark theme, as it is and at the
  scale of a 150 % screen }
procedure TLogWrapTests.Pictures;

  procedure Take(const AName: string; ATheme: TThemeType; AZoomed, AWrapped, AScrolled: Boolean);
  begin
    TearDown;
    SetTheme(ATheme);
    SetUp;
    FViewer.WordWrap := AWrapped;
    FViewer.AutoScroll := False;
    FViewer.Visibility.ShowLevel := True;
    FViewer.Visibility.ShowTag := True;
    FViewer.Visibility.ShowIndicator := True;
    FViewer.Visibility.ShowGridHLines := True;
    FViewer.SyntaxHighlight := True;
    var Rule := FViewer.HighlightRules.Add as TLogHighlightRule;
    Rule.Pattern := 'warehouse and wrote';
    Rule.BgColor := clYellow;
    Rule.Color := clBlack;
    Rule.Bold := True;
    Rule := FViewer.HighlightRules.Add as TLogHighlightRule;
    Rule.Pattern := 'morning';
    Rule.IsLink := True;
    FViewer.Log('short & plain', llInfo, 'app');
    FViewer.Log(LONG_KOREAN + ' https://example.com/orders/1024', llWarning, 'stock');
    FViewer.Log('2026-12-30 08:15:02 ERROR "C:\data\orders.db" failed after 1250 ms: ' + LONG_TEXT, llError, 'db');
    FViewer.Log('띄어쓰기없이아주길게이어진한국어메시지는칸의너비에서글자단위로나뉘어야합니다그래야모두읽을수있습니다', llInfo, 'app');
    FViewer.Log('Stack:'#13#10'  at Orders.Read (line 12)'#13#10'  at Main (line 3)', llFatal, 'app');
    FViewer.Log(LONG_KOREAN, llDebug, 'stock');
    FViewer.Log('last', llInfo);
    FViewer.SearchText := '재고';
    FViewer.SelectEntry(5);
    FHost.SetBounds(0, 0, 640, if AScrolled then 300 else 460);
    Painted;
    if AZoomed then
      SetDpi(144);
    FViewer.TopIndex := 0;
    if AScrolled then
      Wheel(-1);
    { the window's own pixels: GetFormImage draws at 96 dpi whatever the screen }
    FViewer.Repaint;
    Application.ProcessMessages;
    FHost.SaveScreenshot(PictureFile(AName + '.bmp'));
    Chk.IsTrue(RowAt(100) >= 0, AName);
  end;

begin
  var WasDark := IsDarkTheme;
  try
    Take('logwrap-light-100', ttLight, False, True, False);
    Take('logwrap-light-150', ttLight, True, True, False);
    Take('logwrap-dark-100', ttDark, False, True, False);
    Take('logwrap-dark-150', ttDark, True, True, False);
    Take('logwrap-off-150', ttLight, True, False, False);
    Take('logwrap-scrolled-100', ttLight, False, True, True);
  finally
    SetTheme(if WasDark then ttDark else ttLight);
  end;
end;

initialization
  RegisterTest(TLogWrapTests);

end.
