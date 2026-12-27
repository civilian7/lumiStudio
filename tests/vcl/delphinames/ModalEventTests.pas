/// <summary>Application.OnModalBegin and OnModalEnd.</summary>
unit ModalEventTests;

interface

{$REGION 'uses'}
uses
  Winapi.Windows,
  Winapi.Messages,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.WinForms,
  Vcl.Controls,
  Vcl.AppEvnts,
  Vcl.Dialogs,
  Vcl.Forms;
{$ENDREGION}

type
  TModalEventTests = class(TTestCase)
  private
    FLog: string;
    FInner: TForm;
    FOuter: TForm;
    FAsked: Boolean;
    procedure Began(Sender: TObject);
    procedure Ended(Sender: TObject);
    procedure BeganToo(Sender: TObject);
    procedure EndedToo(Sender: TObject);
    procedure BeganAndRaised(Sender: TObject);
    procedure AskedAtEnd(Sender: TObject);
    procedure ShowRaises(Sender: TObject);
    procedure OpenInner(Sender: TObject);
    procedure CloseIt(Sender: TObject);
    { answers a Windows box (it runs its own message loop: a timer without a window) }
    procedure CloseBoxSoon;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure One;
    procedure Nested_TellNothing;
    procedure ShowModalRaises_StillEnds;
    procedure HandlerRaises_NothingOpens;
    procedure MessageOfAnEndHandler;
    procedure ApplicationEvents;
    procedure MessageBoxes;
    procedure WindowsMessageBox;
    procedure CodeOfItsOwn;
  end;

implementation

procedure TModalEventTests.SetUp;
begin
  FLog := '';
  FAsked := False;
  FOuter := TForm.CreateNew(nil);
  FOuter.SetBounds(0, 0, 200, 100);
  FInner := TForm.CreateNew(nil);
  FInner.SetBounds(0, 0, 200, 100);
  FInner.OnShow := CloseIt;
  Application.OnModalBegin := Began;
  Application.OnModalEnd := Ended;
end;

procedure TModalEventTests.TearDown;
begin
  Application.OnModalBegin := nil;
  Application.OnModalEnd := nil;
  FInner.Free;
  FOuter.Free;
  Chk.AreEqual(0, Application.ModalLevel, 'none is left open');
end;

procedure TModalEventTests.Began(Sender: TObject);
begin
  Chk.IsFalse(FOuter.Visible, 'before the window');
  FLog := FLog + 'begin ';
end;

procedure TModalEventTests.Ended(Sender: TObject);
begin
  Chk.IsFalse(FOuter.Visible, 'after the window');
  FLog := FLog + 'end ';
end;

procedure TModalEventTests.BeganToo(Sender: TObject);
begin
  FLog := FLog + 'begin2 ';
end;

procedure TModalEventTests.EndedToo(Sender: TObject);
begin
  FLog := FLog + 'end2 ';
end;

procedure TModalEventTests.BeganAndRaised(Sender: TObject);
begin
  FLog := FLog + 'begin ';
  raise EAbort.Create('refused');
end;

procedure TModalEventTests.AskedAtEnd(Sender: TObject);
begin
  FLog := FLog + 'end ';
  if FAsked then
    Fail('the event came again');
  FAsked := True;
  FInner.ShowModal;
end;

procedure TModalEventTests.ShowRaises(Sender: TObject);
begin
  raise EInvalidOperation.Create('OnShow');
end;

procedure TModalEventTests.OpenInner(Sender: TObject);
begin
  FLog := FLog + 'inner ';
  FInner.ShowModal;
  FLog := FLog + 'closed ';
  FOuter.ModalResult := mrOk;
end;

procedure TModalEventTests.CloseIt(Sender: TObject);
begin
  TForm(Sender).ModalResult := mrOk;
end;

procedure AnswerBox(AWindow: HWND; AMessage: UINT; AId: UINT_PTR; ATime: DWORD); stdcall;
begin
  var Box := FindWindow('#32770', 'ModalEventTests');
  if Box = 0 then
    Exit;
  KillTimer(0, AId);
  PostMessage(Box, WM_CLOSE, 0, 0);
end;

procedure TModalEventTests.CloseBoxSoon;
begin
  SetTimer(0, 0, 50, @AnswerBox);
end;

procedure TModalEventTests.One;
begin
  FOuter.OnShow := CloseIt;
  Chk.AreEqual(mrOk, FOuter.ShowModal, 'the result');
  Chk.AreEqual('begin end ', FLog);
  FOuter.ShowModal;
  Chk.AreEqual('begin end begin end ', FLog, 'and the next');
end;

procedure TModalEventTests.Nested_TellNothing;
begin
  FOuter.OnShow := OpenInner;
  FOuter.ShowModal;
  Chk.AreEqual('begin inner closed end ', FLog);
end;

procedure TModalEventTests.ShowModalRaises_StillEnds;
begin
  FOuter.OnShow := ShowRaises;
  var Raised := False;
  try
    FOuter.ShowModal;
  except
    on EInvalidOperation do
      Raised := True;
  end;
  Chk.IsTrue(Raised, 'the exception comes through');
  Chk.AreEqual('begin end ', FLog);
end;

procedure TModalEventTests.HandlerRaises_NothingOpens;
begin
  Application.OnModalBegin := BeganAndRaised;
  FOuter.OnShow := OpenInner;
  var Raised := False;
  try
    FOuter.ShowModal;
  except
    on EAbort do
      Raised := True;
  end;
  Chk.IsTrue(Raised, 'the exception comes through');
  Chk.AreEqual('begin end ', FLog, 'what it did is undone');
  Chk.AreEqual(0, Application.ModalLevel, 'none is counted');
end;

procedure TModalEventTests.MessageOfAnEndHandler;
begin
  Application.OnModalEnd := AskedAtEnd;
  FOuter.OnShow := CloseIt;
  FOuter.ShowModal;
  Chk.AreEqual('begin end ', FLog);
end;

procedure TModalEventTests.ApplicationEvents;
begin
  var Events := TApplicationEvents.Create(nil);
  try
    Events.OnModalBegin := BeganToo;
    Events.OnModalEnd := EndedToo;
    FOuter.OnShow := CloseIt;
    FOuter.ShowModal;
    Chk.AreEqual('begin begin2 end end2 ', FLog);
  finally
    Events.Free;
  end;
end;

procedure TModalEventTests.MessageBoxes;
begin
  { closes by itself: the platform's own window }
  MessageDlg('ModalEventTests', mtInformation, [mbOK], 0, mbOK, 300);
  Chk.AreEqual('begin end ', FLog, 'MessageDlg');
end;

procedure TModalEventTests.WindowsMessageBox;
begin
  CloseBoxSoon;
  Application.MessageBox('?', 'ModalEventTests', MB_OK);
  Chk.AreEqual('begin end ', FLog, 'Application.MessageBox');
end;

procedure TModalEventTests.CodeOfItsOwn;
begin
  Application.ModalStarted;
  try
    Chk.AreEqual(1, Application.ModalLevel, 'one');
    FOuter.OnShow := CloseIt;
    FOuter.ShowModal;
    Chk.AreEqual('begin ', FLog, 'within it');
  finally
    Application.ModalFinished;
  end;
  Chk.AreEqual('begin end ', FLog);
  Application.ModalFinished;
  Chk.AreEqual(0, Application.ModalLevel, 'one too many is nothing');
end;

initialization
  RegisterTest(TModalEventTests);

end.
