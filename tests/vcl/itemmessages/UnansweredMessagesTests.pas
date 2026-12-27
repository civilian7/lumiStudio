/// <summary>A Win32 control's message nobody answers: the developer is told, once, and nothing else happens.</summary>
unit UnansweredMessagesTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Log,
  Winapi.Windows,
  Winapi.Messages,
  Winapi.CommCtrl,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.Edit,
  Vcl.ComboBox,
  Vcl.ListBox,
  Vcl.ListView,
  Vcl.PageControl,
  Vcl.TabControl,
  Vcl.TreeView;
{$ENDREGION}

type
  { told once for a class: every test has its own }
  TOwnCombo = class(TComboBox);
  TOwnList = class(TListBox);
  TOwnListView = class(TListView);
  TOwnTree = class(TTreeView);
  TOwnTabs = class(TTabControl);
  TOwnPages = class(TPageControl);
  TOwnEdit = class(TEdit);
  TAskedCombo = class(TComboBox);

  TUnansweredMessagesTests = class(TTestCase)
  private
    FHost: TForm;
    FTold: TStringList;
    procedure Logged(const AEntry: TLogEntry);
    { what sending AMsg once told, and its answer }
    function Told(AControl: TCustomWinControl; AMsg: Cardinal; out AAnswer: Integer): Integer;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Combo_TellsOnce;
    procedure List_Tells;
    procedure CommonControls_TellOfTheirOwn;
    procedure ApplicationMessages_AreNotTold;
    procedure AnsweredMessages_AreNotTold;
  end;

implementation

procedure TUnansweredMessagesTests.SetUp;
begin
  FHost := TForm.CreateNew(nil);
  FTold := TStringList.Create;
  TLog.Instance.Subscribe(Logged);
end;

procedure TUnansweredMessagesTests.Logged(const AEntry: TLogEntry);
begin
  if AEntry.Tag = 'Controls' then
    FTold.Add(AEntry.Text);
end;

procedure TUnansweredMessagesTests.TearDown;
begin
  TLog.Instance.Unsubscribe(Logged);
  FreeAndNil(FTold);
  FreeAndNil(FHost);
end;

function TUnansweredMessagesTests.Told(AControl: TCustomWinControl; AMsg: Cardinal; out AAnswer: Integer): Integer;
begin
  if AControl.Parent = nil then
    AControl.Parent := FHost;
  FTold.Clear;
  AAnswer := SendMessage(AControl.Handle, AMsg, 0, 0);
  Result := FTold.Count;
end;

procedure TUnansweredMessagesTests.Combo_TellsOnce;
begin
  var Answer: Integer;
  var Combo := TOwnCombo.Create(FHost);
  Combo.Name := 'Cities';
  Chk.AreEqual(1, Told(Combo, CB_GETLOCALE, Answer));
  Chk.AreEqual(CB_ERR, Answer, 'and no 0 that looks like an answer');
  Chk.Contains(FTold[0], 'TOwnCombo');
  Chk.Contains(FTold[0], 'Cities');
  Chk.Contains(FTold[0], 'CB_');
  Chk.Contains(FTold[0], '$015A');
  Chk.AreEqual(0, Told(Combo, CB_GETLOCALE, Answer), 'the second time');
  Chk.AreEqual(1, Told(Combo, CB_GETTOPINDEX, Answer), 'another message');
end;

procedure TUnansweredMessagesTests.List_Tells;
begin
  var Answer: Integer;
  Chk.AreEqual(1, Told(TOwnList.Create(FHost), LB_GETLOCALE, Answer));
  Chk.AreEqual(LB_ERR, Answer);
  Chk.Contains(FTold[0], 'LB_');
end;

procedure TUnansweredMessagesTests.CommonControls_TellOfTheirOwn;
begin
  var Answer: Integer;
  Chk.AreEqual(1, Told(TOwnListView.Create(FHost), LVM_GETITEMCOUNT, Answer));
  Chk.Contains(FTold[0], 'LVM_');
  Chk.AreEqual(1, Told(TOwnTree.Create(FHost), TVM_GETCOUNT, Answer));
  Chk.Contains(FTold[0], 'TVM_');
  Chk.AreEqual(1, Told(TOwnTabs.Create(FHost), TCM_GETITEMCOUNT, Answer));
  Chk.Contains(FTold[0], 'TCM_');
  Chk.AreEqual(1, Told(TOwnPages.Create(FHost), TCM_GETITEMCOUNT, Answer));
end;

{ LVM_GETITEMCOUNT is WM_USER + $C04 as well: an application's own message }
procedure TUnansweredMessagesTests.ApplicationMessages_AreNotTold;
begin
  var Answer: Integer;
  Chk.AreEqual(0, Told(TOwnEdit.Create(FHost), LVM_GETITEMCOUNT, Answer));
  Chk.AreEqual(0, Told(TOwnTree.Create(FHost), LVM_GETITEMCOUNT, Answer), 'a list view''s sent to a tree');
  Chk.AreEqual(0, Told(TOwnListView.Create(FHost), WM_APP + 100, Answer));
  Chk.AreEqual(0, Told(TOwnListView.Create(FHost), WM_USER + 1, Answer));
end;

procedure TUnansweredMessagesTests.AnsweredMessages_AreNotTold;
begin
  var Answer: Integer;
  Chk.AreEqual(0, Told(TAskedCombo.Create(FHost), CB_GETCURSEL, Answer));
  Chk.AreEqual(CB_ERR, Answer);
  Chk.AreEqual(0, Told(TOwnTree.Create(FHost), TVM_EDITLABELW, Answer));
  Chk.AreEqual(0, Told(TOwnTabs.Create(FHost), TCM_HITTEST, Answer));
end;

initialization
  RegisterTests([TUnansweredMessagesTests]);

end.
