{ The list under the filter button of a grid's heading: its values and their marks, looking for one, the keys, and its
  buttons. The mouse opens it, as in an application. }
unit GridFilterTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  Winapi.Windows,
  Winapi.Messages,
  fpcunit,
  testregistry,
  TestChk,
  OwnDesktop,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.Grid,
  Vcl.GridFilter,
  Vcl.PopupControl,
  Vcl.UIAProvider;
{$ENDREGION}

type
  TGridFilterTests = class(TTestCase)
  private
    FHost: TForm;
    FGrid: TGrid;
    FList: TGridFilterContent;
    FFooter: TGridFilterFooter;
    { opens the list of a column with the mouse and does AStep in it }
    procedure InList(AColumn: Integer; const AStep: TProc);
    procedure Press(AKey: Word; ACount: Integer = 1);
    procedure Say(const AText: string);
    procedure Click(AControl: TWinControl; AX, AY: Integer);
    { the line of the ANumber-th value; -1 that of all of them }
    procedure ClickLine(ANumber: Integer);
    { the values the list shows, those without a mark in brackets }
    function  Values: string;
    { the names of the rows that are left }
    function  Rows: string;
  protected
    procedure SetUp; override;
    procedure RunBare; override;
    procedure TearDown; override;
  published
    procedure Values_AreSortedAndMarked;
    procedure Clicked_ValueIsOff;
    procedure Clicked_AllAreOffAndOn;
    procedure Keys_StepAndMark;
    procedure Keys_StopAtTheEnds;
    procedure Search_ShowsWhatHasTheText;
    procedure Search_KeepsWhatWasOff;
    procedure Search_AllMarksOnlyWhatIsShown;
    procedure Escape_ChangesNothing;
    procedure Buttons_ApplyResetCancel;
    procedure Long_KeysScroll;
  end;

implementation

procedure TGridFilterTests.RunBare;
const
  INPUT_TESTS =
    'Values_AreSortedAndMarked,Clicked_ValueIsOff,Clicked_AllAreOffAndOn,Keys_StepAndMark,Keys_StopAtTheEnds,' +
    'Search_ShowsWhatHasTheText,Search_KeepsWhatWasOff,Search_AllMarksOnlyWhatIsShown,Escape_ChangesNothing,' +
    'Buttons_ApplyResetCancel,Long_KeysScroll';
begin
  if not RanOnOwnDesktop(Self, INPUT_TESTS) then
    inherited RunBare;
end;

procedure TGridFilterTests.SetUp;
begin
  Application.Unattended := True;
  FHost := TForm.CreateNew(nil);
  FHost.SetBounds(0, 0, 500, 400);
  FGrid := TGrid.Create(FHost);
  FGrid.Parent := FHost;
  FGrid.Align := alClient;
  FGrid.Options := FGrid.Options + [goFiltering];
  for var I := 0 to 1 do
    FGrid.Columns.Add.Width := 150;
  var Names: TArray<string> := ['Pear', 'Apple', 'Fig', 'Apple', 'Pineapple', ''];
  FGrid.RowCount := Length(Names);
  for var I := 0 to High(Names) do
  begin
    FGrid.Cells[0, I] := Names[I];
    FGrid.Cells[1, I] := IntToStr(I);
  end;
  FHost.Show;
  FGrid.SetFocus;
  Application.ProcessMessages;
end;

procedure TGridFilterTests.TearDown;
begin
  PopupDriver := nil;
  FreeAndNil(FHost);
end;

procedure TGridFilterTests.InList(AColumn: Integer; const AStep: TProc);
begin
  var IsOpened := False;
  var Failure := '';
  PopupDriver :=
    procedure(APopup: TPopupControl)
    begin
      IsOpened := True;
      for var I := 0 to APopup.ControlCount - 1 do
        if APopup.Controls[I] is TGridFilterContent then
          FList := TGridFilterContent(APopup.Controls[I])
        else if APopup.Controls[I] is TGridFilterFooter then
          FFooter := TGridFilterFooter(APopup.Controls[I]);
      { what is raised in here ends at the mouse message }
      try
        AStep();
      except
        on E: Exception do
          Failure := E.ClassName + ': ' + E.Message;
      end;
    end;
  try
    var First := FGrid.CellRect(AColumn, 0);
    Click(FGrid, First.Right - 12, First.Top - 8);
  finally
    PopupDriver := nil;
    FList := nil;
    FFooter := nil;
  end;
  Chk.IsTrue(IsOpened, 'the button opens the list');
  Chk.AreEqual('', Failure);
end;

procedure TGridFilterTests.Click(AControl: TWinControl; AX, AY: Integer);
begin
  { the window is that of the form or of the popup }
  var Window := AControl;
  var Spot := Point(AX, AY);
  while Window.Parent <> nil do
  begin
    Spot.Offset(Window.Left, Window.Top);
    Window := Window.Parent;
  end;
  SendMessage(Window.Handle, WM_LBUTTONDOWN, MK_LBUTTON, MakeLParam(Spot.X, Spot.Y));
  SendMessage(Window.Handle, WM_LBUTTONUP, 0, MakeLParam(Spot.X, Spot.Y));
end;

procedure TGridFilterTests.ClickLine(ANumber: Integer);
begin
  var Top := FList.PreferredListHeight(0);
  var LineHeight := FList.PreferredListHeight(1) - Top;
  Click(FList, 20, Top + ANumber * LineHeight + LineHeight div 2);
end;

procedure TGridFilterTests.Press(AKey: Word; ACount: Integer);
begin
  for var I := 1 to ACount do
    SendMessage(FList.Handle, WM_KEYDOWN, AKey, 1);
end;

procedure TGridFilterTests.Say(const AText: string);
begin
  for var Letter in AText do
    SendMessage(FList.Handle, WM_CHAR, Ord(Letter), 1);
end;

function TGridFilterTests.Values: string;
begin
  Result := '';
  for var Item in FList.UIAElements do
    Result := Result + (if Result = '' then '' else ' ') + (if Item.Checked then Item.Name else '[' + Item.Name + ']');
end;

function TGridFilterTests.Rows: string;
begin
  Result := '';
  for var I := 0 to FGrid.RowCount - 1 do
    Result := Result + FGrid.Cells[1, FGrid.VisualToDataRow(I)];
end;

procedure TGridFilterTests.Values_AreSortedAndMarked;
begin
  FGrid.SetColumnFilter(0, ['Fig']);
  Chk.AreEqual('01345', Rows);
  InList(0,
    procedure
    begin
      Chk.AreEqual('(empty) Apple [Fig] Pear Pineapple', Values, 'each once');
      Chk.AreEqual(0, FList.ColIndex);
    end);
  InList(1,
    procedure
    begin
      Chk.AreEqual('0 1 2 3 4 5', Values, 'those of the hidden rows too');
      Chk.AreEqual(1, FList.ColIndex);
    end);
  Chk.AreEqual('01345', Rows, 'looking changes nothing');
end;

procedure TGridFilterTests.Clicked_ValueIsOff;
begin
  InList(0,
    procedure
    begin
      ClickLine(1);
      ClickLine(3);
      ClickLine(3);
      Chk.AreEqual('(empty) [Apple] Fig Pear Pineapple', Values);
      Press(VK_RETURN);
    end);
  Chk.AreEqual('0245', Rows);
  InList(0,
    procedure
    begin
      ClickLine(1);
      Press(VK_RETURN);
    end);
  Chk.AreEqual('012345', Rows, 'on again');
end;

procedure TGridFilterTests.Clicked_AllAreOffAndOn;
begin
  InList(0,
    procedure
    begin
      ClickLine(-1);
      Chk.AreEqual('[(empty)] [Apple] [Fig] [Pear] [Pineapple]', Values);
      ClickLine(-1);
      Chk.AreEqual('(empty) Apple Fig Pear Pineapple', Values);
      ClickLine(-1);
      ClickLine(2);
      Press(VK_RETURN);
    end);
  Chk.AreEqual('2', Rows);
end;

procedure TGridFilterTests.Keys_StepAndMark;
begin
  InList(0,
    procedure
    begin
      { all, the empty one, Apple }
      Press(VK_DOWN, 3);
      Say(' ');
      Chk.AreEqual('(empty) [Apple] Fig Pear Pineapple', Values);
      Press(VK_DOWN, 2);
      Press(VK_UP);
      Say(' ');
      Chk.AreEqual('(empty) [Apple] [Fig] Pear Pineapple', Values);
      Press(VK_RETURN);
    end);
  Chk.AreEqual('045', Rows);
end;

procedure TGridFilterTests.Keys_StopAtTheEnds;
begin
  InList(0,
    procedure
    begin
      Press(VK_UP);
      Say(' ');
      Chk.AreEqual('(empty) Apple Fig Pear [Pineapple]', Values, 'up goes to the last one first');
      Press(VK_DOWN, 3);
      Say(' ');
      Chk.AreEqual('(empty) Apple Fig Pear Pineapple', Values, 'and stays there');
      Press(VK_UP, 20);
      Say(' ');
      Chk.AreEqual('[(empty)] [Apple] [Fig] [Pear] [Pineapple]', Values, 'the line of all is the first');
      Press(VK_ESCAPE);
    end);
end;

procedure TGridFilterTests.Search_ShowsWhatHasTheText;
begin
  InList(0,
    procedure
    begin
      Say('APPLE');
      Chk.AreEqual('Apple Pineapple', Values);
      { the keys go over what is shown }
      Press(VK_DOWN, 3);
      Say(' ');
      Chk.AreEqual('Apple [Pineapple]', Values);
      SendMessage(FList.Handle, WM_CHAR, 8, 1);
      Chk.AreEqual('Apple [Pineapple]', Values);
      for var I := 1 to 4 do
        SendMessage(FList.Handle, WM_CHAR, 8, 1);
      Chk.AreEqual('(empty) Apple Fig Pear [Pineapple]', Values);
      Press(VK_RETURN);
    end);
  Chk.AreEqual('01235', Rows);
end;

{ the list of a grid, unlike that of a sheet: a search only looks }
procedure TGridFilterTests.Search_KeepsWhatWasOff;
begin
  FGrid.SetColumnFilter(0, ['Fig']);
  InList(0,
    procedure
    begin
      Say('pea');
      Chk.AreEqual('Pear', Values);
      ClickLine(0);
      Press(VK_RETURN);
    end);
  Chk.AreEqual('1345', Rows);
end;

procedure TGridFilterTests.Search_AllMarksOnlyWhatIsShown;
begin
  InList(0,
    procedure
    begin
      Say('apple');
      ClickLine(-1);
      Chk.AreEqual('[Apple] [Pineapple]', Values);
      Press(VK_RETURN);
    end);
  Chk.AreEqual('025', Rows);
end;

procedure TGridFilterTests.Escape_ChangesNothing;
begin
  InList(0,
    procedure
    begin
      ClickLine(-1);
      Press(VK_ESCAPE);
    end);
  Chk.AreEqual('012345', Rows);
end;

procedure TGridFilterTests.Buttons_ApplyResetCancel;
begin
  InList(0,
    procedure
    begin
      ClickLine(1);
      { cancel stands at the right end }
      Click(FFooter, FFooter.Width - 16, FFooter.Height div 2);
    end);
  Chk.AreEqual('012345', Rows, 'cancel');
  InList(0,
    procedure
    begin
      ClickLine(1);
      for var Item in (FFooter as IAccessibleControl).UIAElements do
        if Item.Id = 2 then
        begin
          var Spot := FFooter.ScreenToClient(Item.Bounds.CenterPoint);
          Click(FFooter, Spot.X, Spot.Y);
        end;
    end);
  Chk.AreEqual('0245', Rows, 'apply');
  InList(0,
    procedure
    begin
      Click(FFooter, 16, FFooter.Height div 2);
    end);
  Chk.AreEqual('012345', Rows, 'reset');
end;

procedure TGridFilterTests.Long_KeysScroll;
begin
  FGrid.RowCount := 60;
  for var I := 0 to 59 do
  begin
    FGrid.Cells[0, I] := 'v' + IntToStr(100 + I);
    FGrid.Cells[1, I] := '.';
  end;
  InList(0,
    procedure
    begin
      { the last line is seen, and clicked where it is seen }
      Press(VK_UP);
      var Shown := (FList.ClientHeight - FList.PreferredListHeight(0)) div (FList.PreferredListHeight(1) - FList.PreferredListHeight(0));
      Chk.IsTrue(Shown < 60, 'more than fit');
      ClickLine(Shown - 1);
      Press(VK_RETURN);
    end);
  Chk.AreEqual(59, FGrid.RowCount);
  Chk.AreEqual('v158', FGrid.Cells[0, FGrid.VisualToDataRow(58)]);
end;

initialization
  RegisterTest(TGridFilterTests);
end.
