/// <summary>TFormScript: a script over a form made here (never shown) with an edit, a button and a label.</summary>
unit FormScriptTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Rtti,
  System.UITypes,
  Vcl.Base.Controls,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Forms,
  Vcl.Edit,
  Vcl.Buttons,
  Vcl.Labels,
  Vcl.CheckControls,
  Vcl.Script,
  System.Script.QuickJS.Events;
{$ENDREGION}

type
  TFormScriptTests = class(TTestCase)
  private
    FForm: TForm;
    FEdit: TEdit;
    FButton: TButton;
    FLabel: TLabel;
    FScript: TFormScript;
    FClicks: Integer;
    FLog: string;
    FError: string;
    procedure ButtonClicked(Sender: TObject);
    procedure Logged(Sender: TObject; const AText: string);
    procedure Failed(Sender: TObject; const AText: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Properties_ByComponentName;
    procedure Form_AsFormAndByName;
    procedure Method_CallsDelphi;
    procedure Event_SetByScript_ResetGivesBack;
    procedure Event_HandlerTakesItselfOff;
    procedure Property_OfAnotherClassRefused;
    procedure Call_GlobalFunction;
    procedure Error_RaisesOrGoesToOnError;
    procedure TimeLimit_StopsEndlessLoop;
    procedure TimeLimit_StopsEndlessEvent;
    procedure Console_GoesToOnLog;
    procedure FreedComponent_RefusesWithoutCrash;
    procedure Run_StartsAnew;
    procedure Click_AsDelphi;
    procedure MouseClick_OnClickOnce;
  end;

implementation

procedure TFormScriptTests.SetUp;
begin
  FForm := TForm.Create(nil);
  FForm.Name := 'OrderForm';
  FForm.Caption := 'order';
  FEdit := TEdit.Create(FForm);
  FEdit.Name := 'edtName';
  FEdit.Parent := FForm;
  FButton := TButton.Create(FForm);
  FButton.Name := 'btnSave';
  FButton.Parent := FForm;
  FLabel := TLabel.Create(FForm);
  FLabel.Name := 'lblStatus';
  FLabel.Parent := FForm;
  FScript := TFormScript.Create(FForm);
  FScript.Name := 'Script1';
  FClicks := 0;
  FLog := '';
  FError := '';
end;

procedure TFormScriptTests.TearDown;
begin
  FForm.Free;
end;

procedure TFormScriptTests.ButtonClicked(Sender: TObject);
begin
  Inc(FClicks);
end;

procedure TFormScriptTests.Logged(Sender: TObject; const AText: string);
begin
  FLog := FLog + AText + '|';
end;

procedure TFormScriptTests.Failed(Sender: TObject; const AText: string);
begin
  FError := AText;
end;

procedure TFormScriptTests.Properties_ByComponentName;
begin
  Chk.AreEqual('홍길동', FScript.Eval('edtName.Text = "홍길동"; edtName.Text'));
  Chk.AreEqual('홍길동', FEdit.Text, 'the Delphi control itself');
  FScript.Eval('btnSave.Enabled = edtName.Text === ""');
  Chk.IsFalse(FButton.Enabled);
end;

procedure TFormScriptTests.Form_AsFormAndByName;
begin
  Chk.AreEqual('order', FScript.Eval('form.Caption'));
  FScript.Eval('OrderForm.Caption = "주문"');
  Chk.AreEqual('주문', FForm.Caption, 'the form by its own name too');
end;

procedure TFormScriptTests.Method_CallsDelphi;
begin
  FButton.OnClick := ButtonClicked;
  FScript.Eval('btnSave.Click(); btnSave.click()');
  Chk.AreEqual(2, FClicks, 'Click and its lower-case alias');
end;

procedure TFormScriptTests.Event_SetByScript_ResetGivesBack;
begin
  FScript.Eval('btnSave.OnClick = function (sender) { lblStatus.Caption = "saved " + sender.Name; }');
  Chk.IsTrue(Assigned(FButton.OnClick), 'the script set the event');
  FButton.Click;
  Chk.AreEqual('saved btnSave', FLabel.Caption, 'Delphi''s click ran the script''s function');
  FScript.Reset;
  Chk.IsFalse(Assigned(FButton.OnClick), 'Reset gives the event back');
  FButton.Click;
end;

{ A handler that sets its own event to another function, or to null, is still running in the binding it takes off:
  the binding was freed under the call. }
procedure TFormScriptTests.Event_HandlerTakesItselfOff;
begin
  FScript.Eval('var count = 0;' +
    'btnSave.OnClick = function () { count++; btnSave.OnClick = function () { count += 10; btnSave.OnClick = null; }; }');
  FButton.Click;
  Chk.AreEqual('1', FScript.Eval('count'), 'the first function');
  FButton.Click;
  Chk.AreEqual('11', FScript.Eval('count'), 'the one it put in its place');
  Chk.IsFalse(Assigned(FButton.OnClick), 'which took the event off');
  FButton.Click;
  Chk.AreEqual('11', FScript.Eval('count'), 'nothing more');
  CheckSynchronize;
  Chk.AreEqual('홍', FScript.Eval('edtName.Text = "홍"; edtName.Text'), 'and the script goes on');
end;

{ an object of another class is not put into a property: Button.Action = Edit was assigned as it came }
procedure TFormScriptTests.Property_OfAnotherClassRefused;
begin
  FScript.OnError := Failed;
  FScript.Eval('btnSave.Action = edtName');
  Chk.IsTrue(FButton.Action = nil, 'not assigned');
  Chk.IsTrue(FError <> '', 'and said so');
end;

procedure TFormScriptTests.Call_GlobalFunction;
begin
  FScript.Eval('function add(a, b) { return a + b; }');
  Chk.AreEqual('5', FScript.Call('add', [TValue.From<Integer>(2), TValue.From<Integer>(3)]));
  Chk.AreEqual('ab', FScript.Call('add', [TValue.From<string>('a'), TValue.From<string>('b')]));
  Chk.WillRaise(
    procedure
    begin
      FScript.Call('missing', []);
    end, EFormScriptError);
end;

procedure TFormScriptTests.Error_RaisesOrGoesToOnError;
begin
  Chk.WillRaise(
    procedure
    begin
      FScript.Eval('throw new Error("bad order")');
    end, EFormScriptError);
  Chk.Contains(FScript.LastError, 'bad order');
  FScript.OnError := Failed;
  FScript.Eval('nosuch.Text');
  Chk.Contains(FError, 'nosuch', 'OnError takes it instead');
  Chk.AreEqual('1', FScript.Eval('1'));
  Chk.AreEqual('', FScript.LastError, 'cleared by one that succeeds');
end;

procedure TFormScriptTests.TimeLimit_StopsEndlessLoop;
begin
  FScript.TimeLimit := 200;
  var Started := TThread.GetTickCount64;
  Chk.WillRaise(
    procedure
    begin
      FScript.Eval('while (true) {}');
    end, EFormScriptError);
  Chk.IsTrue(TThread.GetTickCount64 - Started < 3000, 'stopped near the limit');
  Chk.AreEqual('2', FScript.Eval('1 + 1'), 'and the script goes on afterwards');
end;

{ a function set on an event runs when the control fires it, outside Eval: it has its own time limit }
procedure TFormScriptTests.TimeLimit_StopsEndlessEvent;
begin
  FScript.TimeLimit := 200;
  FScript.Eval('btnSave.OnClick = function () { while (true) {} }');
  var Reported := '';
  var Saved := TQuickJSEventManager.OnEventError;
  TQuickJSEventManager.OnEventError :=
    procedure(AText: string)
    begin
      Reported := AText;
    end;
  try
    var Started := TThread.GetTickCount64;
    FButton.Click;
    Chk.IsTrue(TThread.GetTickCount64 - Started < 3000, 'stopped near the limit');
    Chk.IsTrue(Reported <> '', 'the stop is reported to the host');
  finally
    TQuickJSEventManager.OnEventError := Saved;
  end;
  Chk.AreEqual('2', FScript.Eval('1 + 1'), 'and the script goes on afterwards');
end;

procedure TFormScriptTests.Console_GoesToOnLog;
begin
  FScript.OnLog := Logged;
  FScript.Eval('console.log("a", 1, {k: 2}); host.log("b"); console.warn("c")');
  Chk.AreEqual('a 1 {"k":2}|b|warn: c|', FLog);
end;

procedure TFormScriptTests.FreedComponent_RefusesWithoutCrash;
begin
  FScript.Eval('var kept = edtName;');
  FEdit.Free;
  FEdit := nil;
  Chk.WillRaise(
    procedure
    begin
      FScript.Eval('kept.Text = "x"');
    end, EFormScriptError);
  Chk.AreEqual('ok', FScript.Eval('"ok"'));
end;

procedure TFormScriptTests.Run_StartsAnew;
begin
  FScript.Eval('var counter = 41;');
  FScript.Script.Text := 'var counter = (typeof counter === "undefined") ? 1 : counter + 1;';
  FScript.Run;
  Chk.AreEqual('1', FScript.Eval('counter'), 'Run drops what Eval left');
  Chk.IsTrue(FScript.Running);
  FScript.Reset;
  Chk.IsFalse(FScript.Running);
end;

{ Click is Delphi's: a button is pressed (not while disabled); a check box fires OnClick and keeps its state }
procedure TFormScriptTests.Click_AsDelphi;
begin
  FButton.OnClick := ButtonClicked;
  FButton.Enabled := False;
  FButton.Click;
  Chk.AreEqual(0, FClicks, 'a disabled button');
  FButton.Enabled := True;
  FButton.Click;
  Chk.AreEqual(1, FClicks);

  var Check := TCheckBox.Create(FForm);
  Check.Parent := FForm;
  Check.OnClick := ButtonClicked;
  Check.Click;
  Chk.AreEqual(2, FClicks, 'the check box''s OnClick');
  Chk.IsFalse(Check.Checked, 'Click does not toggle');
end;

type
  { the form's way in to a control's mouse entries (protected) }
  TMouseEntry = class(Vcl.Base.Controls.TControl);

{ the left button down and up at (5, 5), as the form passes them on }
procedure MouseClick(AControl: Vcl.Base.Controls.TControl);
begin
  TMouseEntry(AControl).MouseButtonDown(mbLeft, 5, 5, []);
  TMouseEntry(AControl).MouseButtonUp(mbLeft, 5, 5, []);
end;

{ a mouse click (left button down and up inside) fires OnClick once - the button clicks in its own MouseUp, the
  surface must not click it again - and toggles a check box once }
procedure TFormScriptTests.MouseClick_OnClickOnce;
begin
  FButton.OnClick := ButtonClicked;
  FButton.SetBounds(10, 10, 80, 28);
  MouseClick(FButton);
  Chk.AreEqual(1, FClicks, 'the button');

  var Check := TCheckBox.Create(FForm);
  Check.Parent := FForm;
  Check.SetBounds(10, 50, 120, 24);
  Check.OnClick := ButtonClicked;
  MouseClick(Check);
  Chk.AreEqual(2, FClicks, 'the check box');
  Chk.IsTrue(Check.Checked, 'one toggle');
end;

initialization
  RegisterTest(TFormScriptTests);

end.
