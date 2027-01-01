{ What a timer's event raises, in whatever message loop it runs. }
unit TimerErrorTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Winapi.Windows,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Forms,
  Vcl.Timers;
{$ENDREGION}

type
  TTimerErrorTests = class(TTestCase)
  private
    FTimer: TTimer;
    FFired, FTold, FToldInside: Integer;
    FFreesItself: Boolean;
    FOuter: TExceptionEvent;
    procedure FailHere(ASender: TObject);
    procedure Told(ASender: TObject; AError: Exception);
    procedure PumpAsWindowsDoes(AMilliseconds: Integer);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Raised_InALoopOfWindows_GoesToTheApplication;
    procedure WhileItsErrorIsTold_ItDoesNotFire;
    procedure FreedByItsEvent_ThenRaised;
  end;

implementation

procedure TTimerErrorTests.SetUp;
begin
  FFired := 0;
  FTold := 0;
  FToldInside := 0;
  FFreesItself := False;
  FOuter := Application.OnException;
  Application.OnException := Told;
  FTimer := TTimer.Create(nil);
  FTimer.Interval := 10;
  FTimer.OnTimer := FailHere;
end;

procedure TTimerErrorTests.TearDown;
begin
  FreeAndNil(FTimer);
  Application.OnException := FOuter;
end;

procedure TTimerErrorTests.FailHere(ASender: TObject);
begin
  Inc(FFired);
  if FFreesItself then
    FreeAndNil(FTimer);
  raise EInvalidOperation.Create('from a timer');
end;

{ an error window is open here: its loop sends the timers' messages }
procedure TTimerErrorTests.Told(ASender: TObject; AError: Exception);
begin
  Inc(FTold);
  if FTold > 1 then
    Exit;
  var Before := FFired;
  PumpAsWindowsDoes(150);
  FToldInside := FFired - Before;
end;

{ the loop of a message box: nothing of the application's is around it }
procedure TTimerErrorTests.PumpAsWindowsDoes(AMilliseconds: Integer);
begin
  var Until_ := GetTickCount64 + UInt64(AMilliseconds);
  while GetTickCount64 < Until_ do
  begin
    var Message: TMsg;
    while PeekMessage(Message, 0, 0, 0, PM_REMOVE) do
    begin
      TranslateMessage(Message);
      DispatchMessage(Message);
    end;
    Sleep(2);
  end;
end;

procedure TTimerErrorTests.Raised_InALoopOfWindows_GoesToTheApplication;
begin
  PumpAsWindowsDoes(400);
  Chk.IsTrue(FTold > 1, 'told, and the timer runs on');
  Chk.AreEqual(FFired, FTold);
end;

procedure TTimerErrorTests.WhileItsErrorIsTold_ItDoesNotFire;
begin
  PumpAsWindowsDoes(400);
  Chk.IsTrue(FTold > 0);
  Chk.AreEqual(0, FToldInside);
end;

procedure TTimerErrorTests.FreedByItsEvent_ThenRaised;
begin
  FFreesItself := True;
  PumpAsWindowsDoes(250);
  Chk.AreEqual(1, FFired);
  Chk.AreEqual(1, FTold);
end;

initialization
  RegisterTest(TTimerErrorTests);

end.
