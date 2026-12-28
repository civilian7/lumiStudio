unit FreedInEventTests;

{ A control that goes away in its own event (a row's Delete button, a popup's Close): what the library does after the
  handler finds no memory that is gone. The freed memory is filled meanwhile, so it fails every time, not now and then. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.TypInfo,
  Winapi.Windows,
  Winapi.Messages,
  fpcunit,
  testregistry,
  TestChk,
  FreedMemory,
  Vcl.Base.Controls,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.Buttons,
  Vcl.ToolButton,
  Vcl.CheckControls,
  Vcl.RadioGroup,
  Vcl.Edit,
  Vcl.Mask,
  Vcl.Memo,
  Vcl.NumberEdit,
  Vcl.Samples.Spin,
  Vcl.ButtonEdit,
  Vcl.WinXCtrls,
  Vcl.ComboBox,
  Vcl.ListBox,
  Vcl.Labels,
  Vcl.Panel,
  Vcl.Shape,
  Vcl.PaintBox,
  Vcl.ScrollBox,
  Vcl.Grid,
  Vcl.VerticalGrid,
  Vcl.TreeView,
  Vcl.ListView,
  Vcl.PageControl,
  Vcl.TabControl,
  Vcl.DateTimePicker,
  Vcl.RangeControls;
{$ENDREGION}

type
  TFreedInEventTests = class(TTestCase)
  private
    FForm: TForm;
    FControl: TControl;
    FCalled: Integer;
    FRaised: string;
    procedure Raised(Sender: TObject; E: Exception);
    procedure FreeIt;
    procedure Notified(Sender: TObject);
    procedure MousePressed(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure MouseMoved(Sender: TObject; Shift: TShiftState; X, Y: Integer);
    procedure KeyPressed(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure CharacterTyped(Sender: TObject; var Key: Char);
    procedure MenuAsked(Sender: TObject; MousePos: TPoint; var Handled: Boolean);
    procedure Send(const AEvent: string);
    procedure FreeIn(const AEvents: TArray<string>);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Mouse;
    procedure Keys;
    { the field that is left takes the pressed one away: the mouse went on to it }
    procedure Pressed_FreedByTheFieldThatIsLeft;
    { a click after an OnMouseUp that freed the control called its OnClick }
    procedure MouseUp_IsNoClickThen;
    procedure Form_FreedByItsButton;
  end;

implementation

procedure TFreedInEventTests.SetUp;
begin
  FRaised := '';
  FControl := nil;
  Application.OnException := Raised;
end;

procedure TFreedInEventTests.TearDown;
begin
  Application.OnException := nil;
  FreeAndNil(FForm);
end;

procedure TFreedInEventTests.Raised(Sender: TObject; E: Exception);
begin
  FRaised := FRaised + E.ClassName + ' ' + E.Message;
end;

procedure TFreedInEventTests.FreeIt;
begin
  Inc(FCalled);
  FreeAndNil(FControl);
end;

procedure TFreedInEventTests.Notified(Sender: TObject);
begin
  FreeIt;
end;

procedure TFreedInEventTests.MousePressed(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  FreeIt;
end;

procedure TFreedInEventTests.MouseMoved(Sender: TObject; Shift: TShiftState; X, Y: Integer);
begin
  FreeIt;
end;

procedure TFreedInEventTests.KeyPressed(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  FreeIt;
end;

procedure TFreedInEventTests.CharacterTyped(Sender: TObject; var Key: Char);
begin
  FreeIt;
end;

procedure TFreedInEventTests.MenuAsked(Sender: TObject; MousePos: TPoint; var Handled: Boolean);
begin
  FreeIt;
end;

{ all a person does there, up to the event; what follows it goes to the form }
procedure TFreedInEventTests.Send(const AEvent: string);
begin
  var At := MakeLong(30, 20);
  if AEvent.StartsWith('OnKey') then
  begin
    SendMessage(FForm.Handle, WM_KEYDOWN, Ord('A'), 1);
    SendMessage(FForm.Handle, WM_CHAR, Ord('a'), 1);
    SendMessage(FForm.Handle, WM_KEYUP, Ord('A'), 1);
    Exit;
  end;
  if AEvent = 'OnContextPopup' then
  begin
    var Place := FForm.ClientToScreen(Point(30, 20));
    SendMessage(FForm.Handle, WM_CONTEXTMENU, FForm.Handle, MakeLong(Word(Place.X), Word(Place.Y)));
    Exit;
  end;
  SendMessage(FForm.Handle, WM_MOUSEMOVE, 0, At);
  SendMessage(FForm.Handle, WM_LBUTTONDOWN, MK_LBUTTON, At);
  SendMessage(FForm.Handle, WM_LBUTTONUP, 0, At);
  if AEvent = 'OnDblClick' then
  begin
    SendMessage(FForm.Handle, WM_LBUTTONDBLCLK, MK_LBUTTON, At);
    SendMessage(FForm.Handle, WM_LBUTTONUP, 0, At);
  end;
end;

procedure TFreedInEventTests.FreeIn(const AEvents: TArray<string>);
begin
  var Found := '';
  var Heard := 0;
  for var ControlClass in TArray<TControlClass>([TButton, TSpeedButton, TToolButton, TCheckBox, TRadioButton, TEdit,
    TMaskEdit, TMemo, TNumberEdit, TSpinEdit, TButtonEdit, TSearchBox, TComboBox, TListBox, TLabel, TPanel, TGroupBox,
    TRadioGroup, TShape, TPaintBox, TScrollBox, TGrid, TTreeView, TListView, TPageControl, TTabControl,
    TDateTimePicker, TProgressBar, TSegmentedButton,
    TVerticalGrid]) do
    for var Event in AEvents do
    begin
      if not IsPublishedProp(ControlClass, Event) then
        Continue;
      FForm := TForm.CreateNew(nil);
      FForm.SetBounds(0, 0, 400, 300);
      FControl := ControlClass.Create(FForm);
      FControl.SetBounds(0, 0, 200, 120);
      FControl.Parent := FForm;
      if IsPublishedProp(FControl, 'AutoSize') then
        SetOrdProp(FControl, 'AutoSize', 0);
      var Handler: TMethod;
      Handler.Data := Self;
      if (Event = 'OnMouseDown') or (Event = 'OnMouseUp') then
        Handler.Code := @TFreedInEventTests.MousePressed
      else if Event = 'OnMouseMove' then
        Handler.Code := @TFreedInEventTests.MouseMoved
      else if (Event = 'OnKeyDown') or (Event = 'OnKeyUp') then
        Handler.Code := @TFreedInEventTests.KeyPressed
      else if Event = 'OnKeyPress' then
        Handler.Code := @TFreedInEventTests.CharacterTyped
      else if Event = 'OnContextPopup' then
        Handler.Code := @TFreedInEventTests.MenuAsked
      else
        Handler.Code := @TFreedInEventTests.Notified;
      SetMethodProp(FControl, Event, Handler);
      FForm.Show;
      Application.ProcessMessages;
      if Event.StartsWith('OnKey') and (FControl is TWinControl) and TWinControl(FControl).CanFocus then
        TWinControl(FControl).SetFocus;
      FCalled := 0;
      FRaised := '';
      FillFreed;
      try
        try
          Send(Event);
          Application.ProcessMessages;
        except
          on E: Exception do
            Raised(nil, E);
        end;
      finally
        EndFillFreed;
      end;
      Heard += FCalled;
      if (FRaised <> '') or (FCalled > 1) then
        Found := Found + #10 + string(ControlClass.ClassName) + '.' + Event + ' ' + IntToStr(FCalled) + ': ' + FRaised;
      FreeAndNil(FForm);
    end;
  Chk.IsTrue(Heard > 60, 'the handlers ran: ' + IntToStr(Heard));
  if Found <> '' then
    Fail(Found);
end;

procedure TFreedInEventTests.Mouse;
begin
  FreeIn(['OnClick', 'OnDblClick', 'OnMouseDown', 'OnMouseUp', 'OnMouseMove', 'OnMouseEnter', 'OnContextPopup']);
end;

procedure TFreedInEventTests.Keys;
begin
  FreeIn(['OnKeyDown', 'OnKeyPress', 'OnKeyUp']);
end;

procedure TFreedInEventTests.Pressed_FreedByTheFieldThatIsLeft;
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 400, 300);
  var Left := TEdit.Create(FForm);
  Left.SetBounds(0, 150, 100, 24);
  Left.Parent := FForm;
  Left.OnExit := Notified;
  FControl := TEdit.Create(FForm);
  FControl.SetBounds(0, 0, 200, 40);
  FControl.Parent := FForm;
  FForm.Show;
  Left.SetFocus;
  FillFreed;
  try
    SendMessage(FForm.Handle, WM_LBUTTONDOWN, MK_LBUTTON, MakeLong(30, 20));
    SendMessage(FForm.Handle, WM_MOUSEMOVE, MK_LBUTTON, MakeLong(31, 20));
    SendMessage(FForm.Handle, WM_LBUTTONUP, 0, MakeLong(31, 20));
  finally
    EndFillFreed;
  end;
  Chk.AreEqual('', FRaised);
  Chk.IsNull(FControl);
end;

procedure TFreedInEventTests.MouseUp_IsNoClickThen;
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 400, 300);
  var Panel := TPanel.Create(FForm);
  FControl := Panel;
  Panel.SetBounds(0, 0, 200, 40);
  Panel.Parent := FForm;
  Panel.OnMouseUp := MousePressed;
  Panel.OnClick := Notified;
  FForm.Show;
  FCalled := 0;
  Send('OnClick');
  Chk.AreEqual('', FRaised);
  Chk.AreEqual(1, FCalled);
end;

procedure TFreedInEventTests.Form_FreedByItsButton;
begin
  var Form := TForm.CreateNew(nil);
  Form.SetBounds(0, 0, 400, 300);
  var Button := TButton.Create(Form);
  Button.SetBounds(0, 0, 200, 40);
  Button.Parent := Form;
  Button.OnClick := Notified;
  Form.Show;
  FControl := Form;
  var Window := Form.Handle;
  FillFreed;
  try
    SendMessage(Window, WM_LBUTTONDOWN, MK_LBUTTON, MakeLong(30, 20));
    SendMessage(Window, WM_LBUTTONUP, 0, MakeLong(30, 20));
    Application.ProcessMessages;
  finally
    EndFillFreed;
  end;
  Chk.AreEqual('', FRaised);
  Chk.IsNull(FControl);
  Chk.IsFalse(IsWindow(Window));
end;

initialization
  RegisterTest(TFreedInEventTests);
end.
