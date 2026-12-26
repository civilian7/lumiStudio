{ The Shift of the mouse events: the buttons, Shift and Ctrl a message says (its wParam), as Delphi's - not the
  keyboard's and the mouse's state now, which a sent message does not change. The answers are those of Delphi 13. }
unit MouseShiftTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  System.TypInfo,
  Winapi.Windows,
  Winapi.Messages,
  fpcunit,
  testregistry,
  TestChk,
  OwnDesktop,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.PaintBox;
{$ENDREGION}

type
  TMouseShiftTests = class(TTestCase)
  private
    FHost: TForm;
    FBox: TPaintBox;
    FLog: string;
    procedure BoxDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure BoxUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure BoxMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
    procedure KeyWentDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    { what the events said of one message to the form's window }
    function  Told(AMsg: Cardinal; AKeys: WPARAM): string;
  protected
    procedure SetUp; override;
    procedure RunBare; override;
    procedure TearDown; override;
  published
    procedure Move_HasTheButtonsOfTheMessage;
    procedure Move_HasTheKeysOfTheMessage;
    procedure Down_HasItsButton;
    procedure Up_HasTheButtonsStillDown;
    procedure Form_IsToldTheSame;
    procedure Posted_HasTheButton;
    procedure Key_IsStillTheKeyboards;
  end;

implementation

const
  KeyShift = 4;     { MK_SHIFT }
  KeyControl = 8;   { MK_CONTROL }
  Place = 20 or (20 shl 16);

{ Alt is the keyboard's (Delphi too): held by whoever sits there, it is no part of the answer }
function Named(AShift: TShiftState): string;
begin
  Result := '';
  if ssShift in AShift then Result := Result + ' shift';
  if ssCtrl in AShift then Result := Result + ' ctrl';
  if ssLeft in AShift then Result := Result + ' left';
  if ssRight in AShift then Result := Result + ' right';
  if ssMiddle in AShift then Result := Result + ' middle';
  if ssDouble in AShift then Result := Result + ' double';
end;

{ keys, menus and focus: whoever sits at the keyboard would have a hand in them }
procedure TMouseShiftTests.RunBare;
const
  INPUT_TESTS =
    'Key_IsStillTheKeyboards';
begin
  if not RanOnOwnDesktop(Self, INPUT_TESTS) then
    inherited RunBare;
end;

procedure TMouseShiftTests.SetUp;
begin
  FHost := TForm.CreateNew(nil);
  FHost.SetBounds(0, 0, 300, 200);
  FBox := TPaintBox.Create(FHost);
  FBox.Parent := FHost;
  FBox.Align := alClient;
  FBox.OnMouseDown := BoxDown;
  FBox.OnMouseUp := BoxUp;
  FBox.OnMouseMove := BoxMove;
  FHost.HandleNeeded;
end;

procedure TMouseShiftTests.TearDown;
begin
  ReleaseCapture;
  FreeAndNil(FHost);
end;

procedure TMouseShiftTests.BoxDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  FLog := FLog + 'down:' + Named(Shift);
end;

procedure TMouseShiftTests.BoxUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  FLog := FLog + 'up:' + Named(Shift);
end;

procedure TMouseShiftTests.BoxMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
begin
  FLog := FLog + 'move:' + Named(Shift);
end;

procedure TMouseShiftTests.KeyWentDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  FLog := FLog + 'key:' + Named(Shift);
end;

function TMouseShiftTests.Told(AMsg: Cardinal; AKeys: WPARAM): string;
begin
  FLog := '';
  SendMessage(FHost.Handle, AMsg, AKeys, Place);
  Result := FLog;
end;

procedure TMouseShiftTests.Move_HasTheButtonsOfTheMessage;
begin
  Chk.AreEqual('move:', Told(WM_MOUSEMOVE, 0));
  Chk.AreEqual('move: left', Told(WM_MOUSEMOVE, MK_LBUTTON));
  Chk.AreEqual('move: right', Told(WM_MOUSEMOVE, MK_RBUTTON));
  Chk.AreEqual('move: left middle', Told(WM_MOUSEMOVE, MK_LBUTTON or MK_MBUTTON));
end;

procedure TMouseShiftTests.Move_HasTheKeysOfTheMessage;
begin
  Chk.AreEqual('move: shift', Told(WM_MOUSEMOVE, KeyShift));
  Chk.AreEqual('move: shift ctrl left', Told(WM_MOUSEMOVE, MK_LBUTTON or KeyShift or KeyControl));
end;

procedure TMouseShiftTests.Down_HasItsButton;
begin
  Chk.AreEqual('down: left', Told(WM_LBUTTONDOWN, MK_LBUTTON));
  Told(WM_LBUTTONUP, 0);
  Chk.AreEqual('down: right', Told(WM_RBUTTONDOWN, MK_RBUTTON));
  Told(WM_RBUTTONUP, 0);
  Chk.AreEqual('down: middle', Told(WM_MBUTTONDOWN, MK_MBUTTON));
  Told(WM_MBUTTONUP, 0);
  Chk.AreEqual('down: ctrl left', Told(WM_LBUTTONDOWN, MK_LBUTTON or KeyControl));
  Told(WM_LBUTTONUP, 0);
end;

procedure TMouseShiftTests.Up_HasTheButtonsStillDown;
begin
  Told(WM_LBUTTONDOWN, MK_LBUTTON);
  Chk.AreEqual('down: left right', Told(WM_RBUTTONDOWN, MK_LBUTTON or MK_RBUTTON));
  Chk.AreEqual('up: left', Told(WM_RBUTTONUP, MK_LBUTTON));
  Chk.AreEqual('up:', Told(WM_LBUTTONUP, 0));
end;

procedure TMouseShiftTests.Form_IsToldTheSame;
begin
  FBox.Visible := False;
  FHost.OnMouseDown := BoxDown;
  FHost.OnMouseMove := BoxMove;
  Chk.AreEqual('move: left', Told(WM_MOUSEMOVE, MK_LBUTTON));
  Chk.AreEqual('down: left', Told(WM_LBUTTONDOWN, MK_LBUTTON));
  Told(WM_LBUTTONUP, 0);
end;

procedure TMouseShiftTests.Posted_HasTheButton;
begin
  FLog := '';
  PostMessage(FHost.Handle, WM_LBUTTONDOWN, MK_LBUTTON, Place);
  PostMessage(FHost.Handle, WM_MOUSEMOVE, MK_LBUTTON, Place);
  PostMessage(FHost.Handle, WM_LBUTTONUP, 0, Place);
  var Message: TMsg;
  while PeekMessage(Message, FHost.Handle, WM_MOUSEFIRST, WM_MOUSELAST, PM_REMOVE) do
    DispatchMessage(Message);
  Chk.AreEqual('down: leftmove: leftup:', FLog);
end;

{ a key message says nothing of Shift and Ctrl: they are the keyboard's, and the message's wParam is the key }
procedure TMouseShiftTests.Key_IsStillTheKeyboards;
begin
  FHost.KeyPreview := False;
  FHost.OnKeyDown := KeyWentDown;
  FHost.SetFocus;
  FLog := '';
  { 'A' is $41: read as mouse keys it would be the left button }
  SendMessage(FHost.Handle, WM_KEYDOWN, Ord('A'), 0);
  Chk.IsFalse(FLog.Contains('left'), 'the key is not a button: ' + FLog);
end;

initialization
  RegisterTest(TMouseShiftTests);

end.
