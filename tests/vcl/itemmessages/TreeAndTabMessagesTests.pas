/// <summary>TVM_EDITLABEL and TCM_HITTEST: the two messages of the tree and the tabs ported code sends.</summary>
unit TreeAndTabMessagesTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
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
  Vcl.TabControl,
  Vcl.PageControl,
  Vcl.TreeView;
{$ENDREGION}

type
  TTreeAndTabMessagesTests = class(TTestCase)
  private
    FHost: TForm;
    procedure HitTests(AControl: TCustomWinControl; const ATab: TRect);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TabControl_HitTest;
    procedure PageControl_HitTest;
    procedure Tree_EditLabel;
  end;

implementation

procedure TTreeAndTabMessagesTests.SetUp;
begin
  FHost := TForm.CreateNew(nil);
  FHost.SetBounds(-20000, 0, 500, 300);
end;

procedure TTreeAndTabMessagesTests.TearDown;
begin
  FreeAndNil(FHost);
end;

{ ATab: the second tab's rectangle }
procedure TTreeAndTabMessagesTests.HitTests(AControl: TCustomWinControl; const ATab: TRect);
begin
  var Asked := Default(TCHITTESTINFO);
  Asked.pt := ATab.CenterPoint;
  Chk.AreEqual(1, Integer(SendMessage(AControl.Handle, TCM_HITTEST, 0, LPARAM(@Asked))));
  Chk.AreEqual(Integer(TCHT_ONITEM), Integer(Asked.flags));
  Asked.pt := Point(50, 150);
  Chk.AreEqual(-1, Integer(SendMessage(AControl.Handle, TCM_HITTEST, 0, LPARAM(@Asked))), 'the page');
  Chk.AreEqual(Integer(TCHT_NOWHERE), Integer(Asked.flags));
  Chk.AreEqual(-1, Integer(SendMessage(AControl.Handle, TCM_HITTEST, 0, 0)));
end;

procedure TTreeAndTabMessagesTests.TabControl_HitTest;
begin
  var Tabs := TTabControl.Create(FHost);
  Tabs.Parent := FHost;
  Tabs.SetBounds(0, 0, 400, 200);
  Tabs.Tabs.Add('one');
  Tabs.Tabs.Add('two');
  FHost.Show;
  HitTests(Tabs, Tabs.TabRect(1));
end;

procedure TTreeAndTabMessagesTests.PageControl_HitTest;
begin
  var Pages := TPageControl.Create(FHost);
  Pages.Parent := FHost;
  Pages.SetBounds(0, 0, 400, 200);
  Pages.AddTab('one');
  Pages.AddTab('two');
  FHost.Show;
  HitTests(Pages, Pages.TabScreenRect(1));
end;

procedure TTreeAndTabMessagesTests.Tree_EditLabel;
begin
  var Tree := TTreeView.Create(FHost);
  Tree.Parent := FHost;
  Tree.SetBounds(0, 0, 200, 200);
  var Node := Tree.AddNode('one');
  FHost.Show;
  Chk.AreEqual(0, Integer(SendMessage(Tree.Handle, TVM_EDITLABELW, 0, LPARAM(Pointer(Node)))), 'AllowNodeEdit is off');
  Chk.IsFalse(Tree.IsEditing);

  Tree.AllowNodeEdit := True;
  Chk.AreEqual(0, Integer(SendMessage(Tree.Handle, TVM_EDITLABELW, 0, 12345)), 'not a node');
  Chk.AreEqual(0, Integer(SendMessage(Tree.Handle, TVM_EDITLABELW, 0, 0)));
  Chk.IsFalse(Tree.IsEditing);
  Chk.IsTrue(SendMessage(Tree.Handle, TVM_EDITLABELW, 0, LPARAM(Pointer(Node))) <> 0, 'the editor');
  Chk.IsTrue(Tree.IsEditing);
  Tree.EndNodeEdit(False);
end;

initialization
  RegisterTests([TTreeAndTabMessagesTests]);

end.
