{ Enter and Esc in the dialogs the library has ready-made: Enter is OK and Esc is Cancel wherever the focus is, but in a
  control with a use of its own for Enter (a text of several lines, a shortcut being pressed) the key is that control's.
  The keys go to the dialog's window, as the queue gives them. }
unit DialogKeyTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Settings,
  System.Classes,
  Winapi.Windows,
  Winapi.Messages,
  fpcunit,
  testregistry,
  TestChk,
  KeyTestCase,
  System.Pivot.Types,
  Vcl.Base.Forms,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Controls,
  Vcl.Graphics,
  Vcl.Buttons,
  Vcl.Edit,
  Vcl.Memo,
  Vcl.ComboBox,
  Vcl.KeyCaptureEdit,
  Vcl.SignaturePad,
  Vcl.DialogFooter,
  Vcl.Timers,
  Vcl.Forms;
{$ENDREGION}

type
  TDialogKeyTests = class(TKeyTestCase)
  private
    FKey: Word;
    FTicks: Integer;
    FStayed: Boolean;
    FPrepare: TProc<TWinControl>;
    procedure Tick(Sender: TObject);
    { what a key does in the dialog AOpen shows: 'OK', 'Cancel', or 'stays' - it is open after the key }
    function Answer(AKey: Word; const AOpen: TFunc<Boolean>; const APrepare: TProc<TWinControl> = nil): string;
    { Enter answers OK, Esc Cancel }
    procedure Accepts(const AName: string; const AOpen: TFunc<Boolean>; const APrepare: TProc<TWinControl> = nil);
  published
    procedure Color_Enter;
    procedure Font_Enter;
    procedure Print_Enter;
    procedure PrinterSetup_Enter;
    procedure FilterBuilder_Enter;
    procedure PivotValue_Enter;
    procedure Signature_Enter;
    procedure Settings_Enter;
    procedure Symbols_EnterTakesTheSymbol;
    procedure Keymap_EnterIsAShortcutToo;
    procedure Cron_Enter;
    procedure Password_Enter;
    procedure InputLine_Enter;
    procedure InputLines_EnterIsALine;
    procedure InspectorLines_EnterIsALine;
    { an application's own question: the safe side }
    procedure OwnDialog_StaysOnCancel;
    procedure Question_StaysOnNo;
    procedure FocusGivenBeforeItIsShown;
  end;

implementation

{$REGION 'uses'}
uses
  Vcl.ColorDialog,
  Vcl.FontDialog,
  Vcl.PrintDialog,
  Vcl.PrinterSetupDialog,
  Vcl.GridFilterBuilder,
  Vcl.GridFilterBuilderDlg,
  Vcl.PivotValueDlg,
  Vcl.SignatureDialog,
  Vcl.SettingsForm,
  Vcl.CronBuilderDialog,
  Vcl.PasswordDialog,
  Vcl.InputDialog,
  Vcl.InputBox,
  Vcl.Inspector.Dialogs,
  Vcl.TextEditor.SymbolDialog,
  Vcl.TextEditor.KeymapDialog;
{$ENDREGION}

type
  TPadAccess = class(TSignaturePad);

{ the first control of AClass in AParent, in any depth; nil none }
function Within(AParent: TWinControl; AClass: TClass): TWinControl;
begin
  for var I := 0 to AParent.ControlCount - 1 do
    if AParent.Controls[I] is TWinControl then
    begin
      var Child := TWinControl(AParent.Controls[I]);
      if Child is AClass then
        Exit(Child);
      Result := Within(Child, AClass);
      if Assigned(Result) then
        Exit;
    end;
  Result := nil;
end;

procedure TDialogKeyTests.Tick(Sender: TObject);
begin
  var Dialog := InnermostModalForm;
  if not Assigned(Dialog) or not Dialog.Visible or (Dialog.ModalResult <> mrNone) then
    Exit;
  Inc(FTicks);
  case FTicks of
    2:
      if Assigned(FPrepare) then
        FPrepare(TWinControl(TObject(Dialog)));
    4: PostMessage(Dialog.Handle, WM_KEYDOWN, FKey, 1);
    12:
      begin
        FStayed := True;
        Dialog.ModalResult := mrCancel;
      end;
  end;
end;

function TDialogKeyTests.Answer(AKey: Word; const AOpen: TFunc<Boolean>; const APrepare: TProc<TWinControl>): string;
begin
  FKey := AKey;
  FTicks := 0;
  FStayed := False;
  FPrepare := APrepare;
  var Timer := autofree TTimer.Create(nil);
  Timer.Interval := 40;
  Timer.OnTimer := Tick;
  Timer.Enabled := True;
  var Taken := AOpen();
  Timer.Enabled := False;
  if FStayed then
    Exit('stays');
  Result := if Taken then 'OK' else 'Cancel';
end;

procedure TDialogKeyTests.Accepts(const AName: string; const AOpen: TFunc<Boolean>; const APrepare: TProc<TWinControl>);
begin
  Chk.AreEqual('OK', Answer(VK_RETURN, AOpen, APrepare), AName + ': Enter');
  Chk.AreEqual('Cancel', Answer(VK_ESCAPE, AOpen, APrepare), AName + ': Esc');
end;

procedure TDialogKeyTests.Color_Enter;
begin
  var Open: TFunc<Boolean> := function: Boolean
    begin
      var Color: TColor := clRed;
      Result := TColorDialog.Execute(Color);
    end;
  Accepts('color', Open);
  Accepts('color, in a field', Open, procedure(ADialog: TWinControl)
    begin
      Within(ADialog, TEdit).SetFocus;
    end);
end;

procedure TDialogKeyTests.Font_Enter;
begin
  Accepts('font', function: Boolean
    begin
      var Font := autofree TFont.Create;
      Result := TFontDialog.Execute(Font);
    end);
end;

procedure TDialogKeyTests.Print_Enter;
begin
  Accepts('print', function: Boolean
    begin
      Result := TPrintDialog.Execute(3).Confirmed;
    end);
end;

procedure TDialogKeyTests.PrinterSetup_Enter;
begin
  { its OK keeps the printer in the program's settings: not in a file of this test }
  TAppConfig.Default.AutoSave := False;
  Accepts('printer setup', function: Boolean
    begin
      Result := TPrinterSetupDialog.Execute.Copies > 0;
    end);
end;

procedure TDialogKeyTests.FilterBuilder_Enter;
begin
  var Open: TFunc<Boolean> := function: Boolean
    begin
      var Tree := autofree TFilterNode.Create(fnkGroup);
      var Names := autofree TStringList.Create;
      Names.Add('Name');
      Result := EditFilterTree(Tree, Names, function(ACol: Integer): TFilterColumnKind
        begin
          Result := Default(TFilterColumnKind);
        end);
    end;
  { the tree of conditions opens the cell with it; from anywhere else it is OK }
  Chk.AreEqual('stays', Answer(VK_RETURN, Open), 'in the tree');
  Accepts('filter', Open, procedure(ADialog: TWinControl)
    begin
      (ADialog as TCustomWinForm).ActiveControl := nil;
    end);
end;

procedure TDialogKeyTests.PivotValue_Enter;
begin
  Accepts('pivot value', function: Boolean
    begin
      var Field := autofree TPivotField.Create(nil);
      var Changed: Boolean;
      Result := EditPivotValueField(Field, Changed);
    end);
end;

procedure TDialogKeyTests.Signature_Enter;
begin
  var Open: TFunc<Boolean> := function: Boolean
    begin
      var Pad := autofree TSignaturePad.Create(nil);
      Pad.Parent := Form;
      Result := TSignatureDialog.Execute(Pad);
    end;
  Chk.AreEqual('stays', Answer(VK_RETURN, Open), 'nothing signed: OK cannot be pressed');
  Accepts('signature', Open, procedure(ADialog: TWinControl)
    begin
      var Pad := TPadAccess(Within(ADialog, TSignaturePad));
      Pad.MouseDown(mbLeft, [ssLeft], 20, 20);
      Pad.MouseMove([ssLeft], 60, 40);
      Pad.MouseMove([ssLeft], 90, 30);
      Pad.MouseUp(mbLeft, [], 90, 30);
    end);
end;

procedure TDialogKeyTests.Settings_Enter;
begin
  Accepts('settings', function: Boolean
    begin
      Result := TSettingsForm.Execute(procedure(ASettings: TSettingsForm)
        begin
          ASettings.Width := 700;
        end);
    end);
end;

procedure TDialogKeyTests.Symbols_EnterTakesTheSymbol;
begin
  var Seen := '';
  var Open: TFunc<Boolean> := function: Boolean
    begin
      Result := TSymbolDialog.Execute(Seen);
    end;
  Chk.AreEqual('stays', Answer(VK_RETURN, Open), 'in the grid it takes the symbol');
  Accepts('symbols, in the text of the taken ones', Open, procedure(ADialog: TWinControl)
    begin
      var Taken := TEdit(Within(ADialog, TEdit));
      Taken.Text := 'x';
      Taken.SetFocus;
    end);
  Chk.AreEqual('Cancel', Answer(VK_ESCAPE, Open));
end;

procedure TDialogKeyTests.Keymap_EnterIsAShortcutToo;
begin
  var Open: TFunc<Boolean> := function: Boolean
    begin
      var Name := '';
      Result := TEditorKeymapDialog.Execute(Name);
    end;
  Accepts('keymap', Open);
  Chk.AreEqual('stays', Answer(VK_RETURN, Open, procedure(ADialog: TWinControl)
    begin
      Within(ADialog, TKeyCaptureEdit).SetFocus;
    end), 'where a shortcut is pressed Enter is one');
end;

procedure TDialogKeyTests.Cron_Enter;
begin
  Accepts('cron', function: Boolean
    begin
      var Cron: string;
      Result := TCronBuilderDialog.Execute('0 9 * * *', Cron);
    end);
end;

procedure TDialogKeyTests.Password_Enter;
begin
  Accepts('password', function: Boolean
    begin
      var Password, NewPassword: string;
      Result := TPasswordDialog.Execute(pmOpen, Password, NewPassword);
    end,
    procedure(ADialog: TWinControl)
    begin
      TCustomEdit(Within(ADialog, TCustomEdit)).SetDisplayText('abc');
    end);
end;

procedure TDialogKeyTests.InputLine_Enter;
begin
  Accepts('input dialog', function: Boolean
    begin
      var Value := 'a';
      Result := TInputDialog.Execute('Title', 'Name', Value);
    end);
  Accepts('input box', function: Boolean
    begin
      var Value := 'a';
      Result := TInputBox.Show('Title', 'Name', Value);
    end);
end;

procedure TDialogKeyTests.InputLines_EnterIsALine;
begin
  var Open: TFunc<Boolean> := function: Boolean
    begin
      var Value := 'a';
      Result := TInputDialog.ExecuteMulti('Title', 'Text', Value);
    end;
  Chk.AreEqual('stays', Answer(VK_RETURN, Open));
  Chk.AreEqual('Cancel', Answer(VK_ESCAPE, Open));
end;

procedure TDialogKeyTests.InspectorLines_EnterIsALine;
begin
  var Open: TFunc<Boolean> := function: Boolean
    begin
      var Lines := autofree TStringList.Create;
      Lines.Add('a');
      Result := TInspectorStringsDialog.Execute(Lines);
    end;
  Chk.AreEqual('stays', Answer(VK_RETURN, Open));
  Chk.AreEqual('Cancel', Answer(VK_ESCAPE, Open));
end;

procedure TDialogKeyTests.OwnDialog_StaysOnCancel;
begin
  Chk.AreEqual('Cancel', Answer(VK_RETURN, function: Boolean
    begin
      var Dialog := autofree TDialog.CreateNew(nil);
      TEdit.Create(Dialog).Parent := Dialog.ContentPanel;
      TDialogFooter.Create(Dialog.ContentPanel, [dbOK, dbCancel]);
      Result := Dialog.ShowModal = mrOk;
    end));
end;

procedure TDialogKeyTests.Question_StaysOnNo;
begin
  Chk.AreEqual('Cancel', Answer(VK_RETURN, function: Boolean
    begin
      var Dialog := autofree TReadyDialog.CreateNew(nil);
      TDialogFooter.Create(Dialog.ContentPanel, [dbYes, dbNo]);
      Result := Dialog.ShowModal = mrYes;
    end));
end;

procedure TDialogKeyTests.FocusGivenBeforeItIsShown;
begin
  var Dialog := autofree TDialog.CreateNew(nil);
  var First := TEdit.Create(Dialog);
  First.Parent := Dialog.ContentPanel;
  var Second := TEdit.Create(Dialog);
  Second.Parent := Dialog.ContentPanel;
  var Seen: TObject := nil;
  var Open: TFunc<Boolean> := function: Boolean
    begin
      Result := Dialog.ShowModal = mrOk;
    end;
  var Look: TProc<TWinControl> := procedure(ADialog: TWinControl)
    begin
      Seen := Dialog.ActiveControl;
    end;
  Dialog.ActiveControl := Second;
  Answer(VK_ESCAPE, Open, Look);
  Chk.IsTrue(Seen = Second, 'the first time');
  { closed, and shown again }
  Dialog.ActiveControl := First;
  Answer(VK_ESCAPE, Open, Look);
  Chk.IsTrue(Seen = First, 'shown again');
end;

initialization
  RegisterTest(TDialogKeyTests.Suite);

end.
