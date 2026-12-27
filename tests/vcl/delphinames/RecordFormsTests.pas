/// <summary>Winapi functions called with a record itself where the SDK takes a pointer that may be nil, as Delphi's units declare
/// them, and types of one name that several units have.</summary>
unit RecordFormsTests;

interface

{$REGION 'uses'}
uses
  Winapi.Windows,
  Winapi.UxTheme,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  System.Actions,
  Vcl.ActnList,
  Vcl.ImgList,
  Vcl.Graphics,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.Menus,
  fpcunit,
  testregistry,
  TestChk;
{$ENDREGION}

type
  TRecordFormsTests = class(TTestCase)
  published
    procedure ExtTextOut_FillsTheRectangle;
    procedure Window_TakesTheRectangle;
    procedure DiskSpace_InEitherInteger;
    procedure SystemFunctions_FillTheRecord;
    procedure Popup_KeepsClearOfTheRectangle;
    procedure Privileges_AreAskedFor;
    procedure ImageIndex_IsOneType;
    procedure ActionTypes_AreOneType;
  end;

implementation

procedure TRecordFormsTests.ExtTextOut_FillsTheRectangle;
begin
  var Drawn := TBitmap.Create;
  try
    Drawn.SetSize(20, 10);
    Drawn.Canvas.Brush.Color := clWhite;
    Drawn.Canvas.FillRect(Rect(0, 0, 20, 10));
    SetBkColor(Drawn.Canvas.Handle, ColorToRGB(clRed));

    var Area := Rect(0, 0, 10, 10);
    Chk.IsTrue(ExtTextOut(Drawn.Canvas.Handle, 0, 0, ETO_OPAQUE, Area, PChar(''), 0, nil), 'the rectangle');
    Chk.AreEqual(Integer(clRed), Integer(Drawn.Canvas.Pixels[5, 5]), 'inside');
    Chk.AreEqual(Integer(clWhite), Integer(Drawn.Canvas.Pixels[15, 5]), 'outside');

    Area.Offset(10, 0);
    Chk.IsTrue(ExtTextOut(Drawn.Canvas.Handle, 0, 0, ETO_OPAQUE, @Area, PChar(''), 0, nil), 'its pointer');
    Chk.AreEqual(Integer(clRed), Integer(Drawn.Canvas.Pixels[15, 5]), 'inside the second');
    Chk.IsTrue(ExtTextOut(Drawn.Canvas.Handle, 0, 0, 0, nil, PChar('x'), 1, nil), 'none');
    Chk.IsTrue(ExtTextOutA(Drawn.Canvas.Handle, 0, 0, ETO_OPAQUE, Area, PAnsiChar(''), 0, nil), 'the A function');
  finally
    Drawn.Free;
  end;
end;

procedure TRecordFormsTests.Window_TakesTheRectangle;
begin
  var Window := CreateWindowEx(0, 'STATIC', nil, WS_POPUP, 0, 0, 50, 50, 0, 0, HInstance, nil);
  Chk.IsTrue(Window <> 0, 'a window');
  try
    var Area := Rect(0, 0, 10, 10);
    Chk.IsTrue(InvalidateRect(Window, Area, True), 'InvalidateRect');
    Chk.IsTrue(InvalidateRect(Window, @Area, True), 'its pointer');
    Chk.IsTrue(InvalidateRect(Window, nil, True), 'nil');
    Chk.IsTrue(ValidateRect(Window, Area), 'ValidateRect');
    Chk.IsTrue(ValidateRect(Window, nil), 'ValidateRect, nil');
    Chk.IsTrue(RedrawWindow(Window, Area, 0, RDW_INVALIDATE), 'RedrawWindow');
    Chk.IsTrue(RedrawWindow(Window, nil, 0, RDW_VALIDATE), 'RedrawWindow, nil');

    Area := Rect(1, 2, 3, 4);
    Chk.IsFalse(GetUpdateRect(Window, Area, False), 'a hidden window has nothing to paint');
    Chk.IsTrue(Area.IsEmpty, 'the rectangle is written');
    Chk.IsFalse(GetUpdateRect(Window, nil, False), 'GetUpdateRect, nil');

    Area := Rect(0, 0, 10, 10);
    Chk.IsTrue(ScrollWindowEx(Window, 1, 1, Area, Area, 0, nil, 0) <> 0, 'ScrollWindowEx');
    Chk.IsTrue(ScrollWindowEx(Window, 1, 1, nil, nil, 0, nil, 0) <> 0, 'ScrollWindowEx, nil');
  finally
    DestroyWindow(Window);
  end;
end;

{ System.SysUtils has one of its own, as Delphi's does }
procedure TRecordFormsTests.DiskSpace_InEitherInteger;
var
  Free, Total: Int64;
  FreeUnsigned, TotalUnsigned, AllUnsigned: UInt64;
begin
  var Folder := IncludeTrailingPathDelimiter(GetEnvironmentVariable('SystemRoot'));
  Chk.IsTrue(Winapi.Windows.GetDiskFreeSpaceEx(PChar(Folder), Free, Total, nil), 'Int64');
  Chk.IsTrue((Total > 0) and (Free <= Total), 'written');
  Chk.IsTrue(Winapi.Windows.GetDiskFreeSpaceEx(PChar(Folder), FreeUnsigned, TotalUnsigned, nil), 'UInt64');
  Chk.AreEqual(Total, Int64(TotalUnsigned), 'the same');
  Chk.IsTrue(Winapi.Windows.GetDiskFreeSpaceEx(PChar(Folder), FreeUnsigned, TotalUnsigned, @AllUnsigned), 'all three');
  Chk.IsTrue(Winapi.Windows.GetDiskFreeSpaceEx(PChar(Folder), nil, nil, @AllUnsigned), 'pointers');
end;

procedure TRecordFormsTests.SystemFunctions_FillTheRecord;
var
  Version: TOSVersionInfoEx;
  Area: TRect;
  Lines: Integer;
  Written: TFileTime;
  Moment: TSystemTime;
  Rights: TSecurityAttributes;
begin
  Version := Default(TOSVersionInfoEx);
  Version.dwOSVersionInfoSize := SizeOf(Version);
  Chk.IsTrue(GetVersionEx(Version), 'the longer record');
  Chk.IsTrue(Version.dwMajorVersion >= 6, 'written');

  Chk.IsTrue(SystemParametersInfo(SPI_GETWORKAREA, 0, Area, 0), 'a rectangle');
  Chk.IsFalse(Area.IsEmpty, 'the work area');
  Lines := -1;
  Chk.IsTrue(SystemParametersInfo(SPI_GETWHEELSCROLLLINES, 0, Lines, 0), 'a number');
  Chk.IsTrue(Lines >= 0, 'the lines of the wheel');
  Chk.IsTrue(SystemParametersInfo(SPI_GETWORKAREA, 0, @Area, 0), 'a pointer');

  GetSystemTimeAsFileTime(Written);
  Chk.IsTrue(FileTimeToSystemTime(@Written, Moment), 'a pointer and a record');
  Chk.IsTrue(Moment.wYear >= 2026, 'the year');
  Chk.IsTrue(FileTimeToSystemTime(Written, Moment), 'two records');

  Rights := Default(TSecurityAttributes);
  Rights.nLength := SizeOf(Rights);
  var Job := CreateJobObject(Rights, nil);
  Chk.IsTrue(Job <> 0, 'CreateJobObject');
  CloseHandle(Job);
end;

procedure TRecordFormsTests.Popup_KeepsClearOfTheRectangle;
begin
  var Anchor := Point(100, 100);
  var Size: TSize := TSize.Create(50, 50);
  var Clear := Rect(90, 90, 120, 120);
  var Found: TRect;
  Chk.IsTrue(CalculatePopupWindowPosition(Anchor, Size, TPM_LEFTALIGN or TPM_VERTICAL, Clear, Found), 'the record');
  Chk.IsFalse(Found.IntersectsWith(Clear), 'clear of it');
  Chk.IsTrue(CalculatePopupWindowPosition(Anchor, Size, TPM_LEFTALIGN, nil, Found), 'nil');
  Chk.AreEqual(50, Found.Width, 'its size');
end;

procedure TRecordFormsTests.Privileges_AreAskedFor;
var
  Token: THandle;
  Wanted, Before: TTokenPrivileges;
  Needed: DWORD;
begin
  Chk.IsTrue(OpenProcessToken(GetCurrentProcess, TOKEN_ADJUST_PRIVILEGES or TOKEN_QUERY, Token), 'the token');
  try
    { nothing is changed: the privilege is taken as it is by default, and put back }
    Wanted := Default(TTokenPrivileges);
    Wanted.PrivilegeCount := 1;
    Chk.IsTrue(LookupPrivilegeValue(nil, 'SeChangeNotifyPrivilege', Wanted.Privileges[0].Luid), 'its number');
    Wanted.Privileges[0].Attributes := SE_PRIVILEGE_ENABLED;
    Needed := 0;
    Chk.IsTrue(AdjustTokenPrivileges(Token, False, Wanted, SizeOf(Before), Before, Needed), 'records');
    Chk.IsTrue(AdjustTokenPrivileges(Token, False, Wanted, 0, nil, Needed), 'nothing of before');
    Chk.IsTrue(AdjustTokenPrivileges(Token, False, @Wanted, 0, nil, nil), 'pointers');
  finally
    CloseHandle(Token);
  end;
end;

function NextPicture(var APicture: System.UITypes.TImageIndex): Integer;
begin
  Inc(APicture);
  Result := APicture;
end;

procedure TRecordFormsTests.ImageIndex_IsOneType;
var
  OfActions: Vcl.ActnList.TImageIndex;
  OfImages: Vcl.ImgList.TImageIndex;
  OfSystem: System.Actions.TImageIndex;
begin
  { a var parameter takes its own type only }
  OfActions := 1;
  OfImages := 2;
  OfSystem := 3;
  Chk.AreEqual(2, NextPicture(OfActions), 'Vcl.ActnList');
  Chk.AreEqual(3, NextPicture(OfImages), 'Vcl.ImgList');
  Chk.AreEqual(4, NextPicture(OfSystem), 'System.Actions');

  var Item := NewItem('One', 0, False, True, nil, 0, '');
  try
    Item.ImageIndex := OfActions;
    Chk.AreEqual(2, Item.ImageIndex, 'of a menu item');
  finally
    Item.Free;
  end;
end;

procedure TRecordFormsTests.ActionTypes_AreOneType;
begin
  var Kind: System.Classes.THelpType := Vcl.ActnList.htContext;
  Chk.IsTrue(Kind = System.Classes.htContext, 'THelpType');
  var State: System.Actions.TActionListState := Vcl.ActnList.asSuspended;
  Chk.IsTrue(State = System.Actions.asSuspended, 'TActionListState');

  var Action := TAction.Create(nil);
  try
    Action.HelpType := System.Classes.htContext;
    Chk.IsTrue(Action.HelpType = Vcl.ActnList.htContext, 'of an action');
  finally
    Action.Free;
  end;
end;

initialization
  RegisterTest(TRecordFormsTests);

end.
