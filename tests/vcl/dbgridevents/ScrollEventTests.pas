unit ScrollEventTests;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  System.Types,
  System.UITypes,
  Winapi.Windows,
  Data.DB,
  fpcunit,
  testregistry,
  Vcl.StdCtrls,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.MemTable,
  Vcl.DbMoreCtrls,
  Vcl.ScrollController,
  Vcl.RangeControls;
{$ENDREGION}

type
  TBarAccess = class(TScrollBar);

  TScrollEventTests = class(TTestCase)
  private
    FForm: TForm;
    FBar: TBarAccess;
    FSaid: string;
    { what the handler puts the position to; -1: nothing }
    FGoTo: Integer;
    procedure Scrolled(Sender: TObject; ScrollCode: TScrollCode; var ScrollPos: Integer);
    procedure Changed(Sender: TObject);
    procedure Key(AKey: Word; AUp: Boolean = True);
    procedure CheckSaid(const AExpected, AWhat: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Keys;
    procedure HeldKey_EndsOnce;
    procedure AtTheEnd_ComesAllTheSame;
    procedure HandlerDecidesWhere;
    procedure HandlerMayRefuse;
    procedure HandlerBeyondTheRange;
    procedure Arrows;
    procedure Track;
    procedure Thumb;
    procedure Thumb_MovedWithoutButton_Ends;
    procedure Wheel;
    procedure InCode_IsNoScroll;
    procedure FocusLost_EndsTheKey;
    procedure MouseMovesWhileAKeyIsHeld;
    procedure Cause_IsStillTold;
    procedure DataAware_FieldIsNoScroll;
  end;

implementation

procedure TScrollEventTests.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 400, 300);
  FBar := TBarAccess.Create(FForm);
  FBar.Parent := FForm;
  FBar.SetBounds(0, 0, 20, 240);
  FBar.OnScroll := Scrolled;
  FBar.OnChange := Changed;
  FForm.HandleNeeded;
  FSaid := '';
  FGoTo := -1;
end;

procedure TScrollEventTests.TearDown;
begin
  FreeAndNil(FForm);
end;

procedure TScrollEventTests.Scrolled(Sender: TObject; ScrollCode: TScrollCode; var ScrollPos: Integer);
const
  CODES: array[TScrollCode] of string = ('LineUp', 'LineDown', 'PageUp', 'PageDown', 'Position', 'Track', 'Top',
    'Bottom', 'EndScroll');
begin
  FSaid := FSaid + Format('%s %d>%d ', [CODES[ScrollCode], TScrollBar(Sender).Position, ScrollPos]);
  if FGoTo >= 0 then
    ScrollPos := FGoTo;
end;

procedure TScrollEventTests.Changed(Sender: TObject);
begin
  FSaid := FSaid + Format('changed %d ', [TScrollBar(Sender).Position]);
end;

procedure TScrollEventTests.Key(AKey: Word; AUp: Boolean);
begin
  var Down := AKey;
  FBar.KeyDown(Down, []);
  if AUp then
    FBar.KeyUp(AKey, []);
end;

procedure TScrollEventTests.CheckSaid(const AExpected, AWhat: string);
begin
  CheckEquals(AExpected, Trim(FSaid), AWhat);
  FSaid := '';
end;

procedure TScrollEventTests.Keys;
begin
  Key(VK_DOWN);
  CheckSaid('LineDown 0>1 changed 1 EndScroll 1>1', 'down');
  Key(VK_NEXT);
  CheckSaid('PageDown 1>11 changed 11 EndScroll 11>11', 'page down');
  Key(VK_LEFT);
  CheckSaid('LineUp 11>10 changed 10 EndScroll 10>10', 'left');
  Key(VK_PRIOR);
  CheckSaid('PageUp 10>0 changed 0 EndScroll 0>0', 'page up');
  Key(VK_END);
  CheckSaid('Bottom 0>100 changed 100 EndScroll 100>100', 'end');
  Key(VK_HOME);
  CheckSaid('Top 100>0 changed 0 EndScroll 0>0', 'home');
end;

procedure TScrollEventTests.HeldKey_EndsOnce;
begin
  Key(VK_RIGHT, False);
  Key(VK_RIGHT, False);
  Key(VK_RIGHT);
  CheckSaid('LineDown 0>1 changed 1 LineDown 1>2 changed 2 LineDown 2>3 changed 3 EndScroll 3>3', 'held');
end;

procedure TScrollEventTests.AtTheEnd_ComesAllTheSame;
begin
  Key(VK_UP);
  CheckSaid('LineUp 0>0 EndScroll 0>0', 'no change, no OnChange');
end;

procedure TScrollEventTests.HandlerDecidesWhere;
begin
  FGoTo := 40;
  Key(VK_DOWN, False);
  CheckSaid('LineDown 0>1 changed 40', 'elsewhere');
  CheckEquals(40, FBar.Position);
end;

procedure TScrollEventTests.HandlerMayRefuse;
begin
  FBar.Position := 7;
  FSaid := '';
  FGoTo := 7;
  Key(VK_NEXT, False);
  CheckSaid('PageDown 7>17', 'it stays');
  CheckEquals(7, FBar.Position);
end;

procedure TScrollEventTests.HandlerBeyondTheRange;
begin
  FGoTo := 5000;
  Key(VK_DOWN, False);
  CheckSaid('LineDown 0>1 changed 100', 'to the end');
end;

procedure TScrollEventTests.Arrows;
begin
  FBar.MouseDown(mbLeft, [ssLeft], 10, 236);
  FBar.MouseUp(mbLeft, [], 10, 236);
  CheckSaid('', 'the arrows are there when the pointer is over the bar');
  FBar.Perform(CM_MOUSEENTER, 0, 0);
  FBar.MouseDown(mbLeft, [ssLeft], 10, 236);
  FBar.MouseUp(mbLeft, [], 10, 236);
  CheckSaid('LineDown 0>1 changed 1 EndScroll 1>1', 'the lower arrow');
  FBar.MouseDown(mbLeft, [ssLeft], 10, 4);
  FBar.MouseUp(mbLeft, [], 10, 4);
  CheckSaid('LineUp 1>0 changed 0 EndScroll 0>0', 'the upper one');
end;

procedure TScrollEventTests.Track;
begin
  FBar.MouseDown(mbLeft, [ssLeft], 10, 200);
  CheckSaid('PageDown 0>10 changed 10', 'below the thumb');
  FBar.MouseUp(mbLeft, [], 10, 200);
  CheckSaid('EndScroll 10>10', 'released');
end;

procedure TScrollEventTests.Thumb;
begin
  FBar.Position := 50;
  FSaid := '';
  FBar.MouseDown(mbLeft, [ssLeft], 10, 120);
  CheckSaid('', 'taken');
  FBar.MouseMove([ssLeft], 10, 142);
  var Now := FBar.Position;
  CheckTrue(Now > 50, 'moved');
  CheckSaid(Format('Track 50>%d changed %d', [Now, Now]), 'dragged');
  FBar.MouseUp(mbLeft, [], 10, 142);
  CheckSaid(Format('Position %d>%d EndScroll %d>%d', [Now, Now, Now, Now]), 'let go');
end;

procedure TScrollEventTests.Thumb_MovedWithoutButton_Ends;
begin
  FBar.MouseDown(mbLeft, [ssLeft], 10, 200);
  FSaid := '';
  FBar.CancelPointerTracking;
  FBar.CancelPointerTracking;
  CheckSaid('EndScroll 10>10', 'the release went elsewhere: once');
end;

procedure TScrollEventTests.Wheel;
begin
  FBar.DoMouseWheel([], -120, Point(0, 0));
  CheckSaid('PageDown 0>10 changed 10 EndScroll 10>10', 'down');
  FBar.DoMouseWheel([], 120, Point(0, 0));
  CheckSaid('PageUp 10>0 changed 0 EndScroll 0>0', 'up');
end;

procedure TScrollEventTests.InCode_IsNoScroll;
begin
  FBar.Position := 30;
  CheckSaid('changed 30', 'Position');
  FBar.ScrollToEnd;
  CheckSaid('changed 100', 'ScrollToEnd');
  FBar.SetParams(5, 0, 50);
  CheckSaid('changed 5', 'SetParams');
end;

procedure TScrollEventTests.FocusLost_EndsTheKey;
begin
  Key(VK_DOWN, False);
  FSaid := '';
  FBar.DoExit;
  CheckSaid('EndScroll 1>1', 'no key up comes here');
  var Up: Word := VK_DOWN;
  FBar.KeyUp(Up, []);
  CheckSaid('', 'once');
end;

procedure TScrollEventTests.MouseMovesWhileAKeyIsHeld;
begin
  Key(VK_DOWN, False);
  FSaid := '';
  FBar.CancelPointerTracking;
  CheckSaid('', 'the key is still down');
end;

type
  TCauses = class
    Said: string;
    procedure Told(Sender: TObject; const AInfo: TScrollEventInfo);
  end;

procedure TCauses.Told(Sender: TObject; const AInfo: TScrollEventInfo);
begin
  Said := Said + IntToStr(Ord(AInfo.Cause)) + ' ';
end;

procedure TScrollEventTests.Cause_IsStillTold;
begin
  var Causes := autofree TCauses.Create;
  FBar.OnScrollInfo := Causes.Told;
  Key(VK_UP);
  FBar.Position := 3;
  Key(VK_DOWN);
  FBar.DoMouseWheel([], -120, Point(0, 0));
  CheckEquals(Format('%d %d %d', [Ord(sccProgram), Ord(sccArrow), Ord(sccWheel)]), Trim(Causes.Said),
    'a key at the end leaves nothing behind');
end;

procedure TScrollEventTests.DataAware_FieldIsNoScroll;
begin
  var Table := TMemTable.Create(FForm);
  Table.FieldDefs.Add('N', ftInteger);
  Table.CreateDataSet;
  Table.AppendRecord([20]);
  Table.AppendRecord([60]);
  Table.First;
  var Source := TDataSource.Create(FForm);
  Source.DataSet := Table;
  var Bar := TDBScrollBar.Create(FForm);
  Bar.Parent := FForm;
  Bar.SetBounds(100, 0, 20, 240);
  Bar.OnScroll := Scrolled;
  Bar.DataField := 'N';
  Bar.DataSource := Source;
  Table.Next;
  CheckEquals(60, Bar.Position, 'the field');
  CheckSaid('', 'nobody scrolled');
  var Down: Word := VK_DOWN;
  TBarAccess(Bar).KeyDown(Down, []);
  CheckSaid('LineDown 60>61', 'a key');
  Table.Post;
  CheckEquals(61, Table.FieldByName('N').AsInteger, 'into the field');
end;

initialization
  RegisterTest(TScrollEventTests);

end.
