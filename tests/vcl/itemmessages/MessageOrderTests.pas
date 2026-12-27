/// <summary>A derived class that declares a message method has the message first; what it hands on by inherited is answered as ever.</summary>
unit MessageOrderTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Winapi.Windows,
  Winapi.Messages,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.Edit,
  Vcl.Memo,
  Vcl.ListBox,
  Vcl.ComboBox;
{$ENDREGION}

type
  { ported code: it counts, and leaves the answer to its ancestor }
  TOwnEdit = class(TEdit)
  private
    FSeen: Integer;
    FKept: Boolean;
    procedure EMReplaceSel(var AMessage: TMessage); message EM_REPLACESEL;
    procedure EMGetLimitText(var AMessage: TMessage); message EM_GETLIMITTEXT;
    procedure WMSetText(var AMessage: TMessage); message WM_SETTEXT;
    procedure WMPaste(var AMessage: TMessage); message WM_PASTE;
  end;

  TOwnMemo = class(TMemo)
  private
    FSeen: Integer;
    FKept: Boolean;
    procedure EMReplaceSel(var AMessage: TMessage); message EM_REPLACESEL;
    procedure WMPaste(var AMessage: TMessage); message WM_PASTE;
  end;

  TOwnList = class(TListBox)
  private
    FSeen: Integer;
    procedure LBAddString(var AMessage: TMessage); message LB_ADDSTRING;
  end;

  TOwnCombo = class(TComboBox)
  private
    FSeen: Integer;
    procedure CBAddString(var AMessage: TMessage); message CB_ADDSTRING;
  end;

  { the last word: before the control's own answer too }
  TLastEdit = class(TEdit)
  public
    procedure DefaultHandler(var AMessage); override;
  end;

  TMessageOrderTests = class(TTestCase)
  private
    FHost: TForm;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Edit_MethodIsFirst;
    procedure Memo_MethodIsFirst;
    procedure List_MethodIsFirst;
    procedure Combo_MethodIsFirst;
    procedure DefaultHandler_CanAnswer;
  end;

implementation

procedure TOwnEdit.EMReplaceSel(var AMessage: TMessage);
begin
  Inc(FSeen);
  if not FKept then
    inherited;
end;

procedure TOwnEdit.EMGetLimitText(var AMessage: TMessage);
begin
  inherited;
  AMessage.Result := AMessage.Result + 1000;
end;

procedure TOwnEdit.WMSetText(var AMessage: TMessage);
begin
  Inc(FSeen);
  inherited;
end;

procedure TOwnEdit.WMPaste(var AMessage: TMessage);
begin
  Inc(FSeen);
end;

procedure TOwnMemo.EMReplaceSel(var AMessage: TMessage);
begin
  Inc(FSeen);
  if not FKept then
    inherited;
end;

procedure TOwnMemo.WMPaste(var AMessage: TMessage);
begin
  Inc(FSeen);
end;

procedure TOwnList.LBAddString(var AMessage: TMessage);
begin
  Inc(FSeen);
  inherited;
end;

procedure TOwnCombo.CBAddString(var AMessage: TMessage);
begin
  Inc(FSeen);
  inherited;
end;

procedure TLastEdit.DefaultHandler(var AMessage);
begin
  if TMessage(AMessage).Msg = EM_GETLINECOUNT then
    TMessage(AMessage).Result := 77
  else
    inherited DefaultHandler(AMessage);
end;

procedure TMessageOrderTests.SetUp;
begin
  FHost := TForm.CreateNew(nil);
  FHost.SetBounds(-20000, 0, 500, 400);
end;

procedure TMessageOrderTests.TearDown;
begin
  FreeAndNil(FHost);
end;

procedure TMessageOrderTests.Edit_MethodIsFirst;
begin
  var Edit := TOwnEdit.Create(FHost);
  Edit.Parent := FHost;
  SendMessage(Edit.Handle, WM_SETTEXT, 0, LPARAM(PChar('one')));
  Chk.AreEqual(1, Edit.FSeen, 'WM_SETTEXT');
  Chk.AreEqual('one', Edit.Text);
  SendMessage(Edit.Handle, EM_SETSEL, 0, -1);
  SendMessage(Edit.Handle, EM_REPLACESEL, 0, LPARAM(PChar('two')));
  Chk.AreEqual(2, Edit.FSeen, 'EM_REPLACESEL');
  Chk.AreEqual('two', Edit.Text, 'inherited does it');
  Edit.FKept := True;
  SendMessage(Edit.Handle, EM_REPLACESEL, 0, LPARAM(PChar('three')));
  Chk.AreEqual('two', Edit.Text, 'and without inherited nothing does');
  SendMessage(Edit.Handle, WM_PASTE, 0, 0);
  Chk.AreEqual(4, Edit.FSeen, 'WM_PASTE');
  Chk.AreEqual('two', Edit.Text);
  Edit.MaxLength := 5;
  Chk.AreEqual(1005, Integer(SendMessage(Edit.Handle, EM_GETLIMITTEXT, 0, 0)), 'the answer comes back by inherited');
  Chk.AreEqual(1005, Integer(Edit.Perform(EM_GETLIMITTEXT, 0, 0)), 'Perform');
end;

procedure TMessageOrderTests.Memo_MethodIsFirst;
begin
  var Memo := TOwnMemo.Create(FHost);
  Memo.Parent := FHost;
  SendMessage(Memo.Handle, EM_REPLACESEL, 0, LPARAM(PChar('two')));
  Chk.AreEqual(1, Memo.FSeen);
  Chk.AreEqual('two', Memo.Text.TrimRight);
  Memo.FKept := True;
  SendMessage(Memo.Handle, EM_REPLACESEL, 0, LPARAM(PChar('three')));
  SendMessage(Memo.Handle, WM_PASTE, 0, 0);
  Chk.AreEqual(3, Memo.FSeen);
  Chk.AreEqual('two', Memo.Text.TrimRight);
end;

procedure TMessageOrderTests.List_MethodIsFirst;
begin
  var List := TOwnList.Create(FHost);
  List.Parent := FHost;
  Chk.AreEqual(0, Integer(SendMessage(List.Handle, LB_ADDSTRING, 0, LPARAM(PChar('one')))));
  Chk.AreEqual(1, List.FSeen);
  Chk.AreEqual(1, List.Items.Count);
end;

procedure TMessageOrderTests.Combo_MethodIsFirst;
begin
  var Combo := TOwnCombo.Create(FHost);
  Combo.Parent := FHost;
  Chk.AreEqual(0, Integer(SendMessage(Combo.Handle, CB_ADDSTRING, 0, LPARAM(PChar('one')))));
  Chk.AreEqual(1, Combo.FSeen);
  Chk.AreEqual(1, Combo.Items.Count);
end;

procedure TMessageOrderTests.DefaultHandler_CanAnswer;
begin
  var Edit := TLastEdit.Create(FHost);
  Edit.Parent := FHost;
  Chk.AreEqual(77, Integer(SendMessage(Edit.Handle, EM_GETLINECOUNT, 0, 0)));
end;

initialization
  RegisterTests([TMessageOrderTests]);

end.
