unit ScriptViewTests;

{ The test script window on a site made for the test: files of a folder, results the test says. }

interface

uses
  System.SysUtils, LumiTests, Vcl.Controls, Vcl.Forms, IdeScriptCode, IdeScriptSite, IdeScriptView, IdeScriptWindow;

type
  { the IDE as the view sees it; the view frees it }
  TFakeSite = class(TScriptSite)
  public
    Folder: string;
    Asked: string;
    Answer: TScriptResults;
    OnRun: TProc;
    function ProjectFolder: string; override;
    function Projects(out AFormClasses: TArray<string>): TArray<TScriptProject>; override;
    function PartsOf(const AFormClass: string): TArray<TScriptNamed>; override;
    function AddScript(const AFormClass: string): string; override;
    function Run(const AOnly: string): TScriptResults; override;
    function LastResults: TScriptResults; override;
    procedure Stop; override;
    function EditorOption(const AKey: string): string; override;
  end;

  [Tests]
  TScriptViewTests = class
  strict private
    FFolder: string;
    FSite: TFakeSite;
    FWindow: TScriptWindow;
    function View: TScriptView;
    function FileOf(const AName: string): string;
    procedure Write(const AName, AText: string);
    procedure Pump(AMilliseconds: Integer = 60);
    { the tree's nodes: text, its icon in brackets }
    function TreeText: string;
    procedure Say(const AScript, ATest, AStatus: string; ALine: Integer = 0; const AMessage: string = '');
  public
    [Setup]
    procedure Open;
    [TearDown]
    procedure Close;
    [Test]
    procedure TheScriptsAndTheirTests;
    [Test]
    procedure TheFormsComponents;
    [Test]
    procedure AComponentIsPutAtTheCursor;
    [Test]
    procedure TypingShowsTheNewTest;
    [Test]
    procedure RunningSavesFirst;
    [Test]
    procedure AFailureStandsAtItsLine;
    [Test]
    procedure TheTestAtTheCursorRuns;
    [Test]
    procedure AllScriptsRun;
    [Test]
    procedure ABuildThatFailedIsSaid;
    [Test]
    procedure AResultOfARemovedTestGoes;
    [Test]
    procedure AFileChangedOutsideIsReadAgain;
    [Test]
    procedure AFileChangedOutsideIsNotOverwrittenUnasked;
    [Test]
    procedure ClosingAsksAboutChanges;
    [Test]
    procedure AnotherProjectWaitsForTheChanges;
    [Test]
    procedure ANewScriptForAForm;
    [Test]
    procedure ItCannotCloseWhileTestsRun;
    [Test]
    procedure TheKeys;
    [Test]
    procedure NoProject;
  end;

implementation

uses
  Winapi.Windows, System.Classes, System.IOUtils, System.UITypes, System.Generics.Collections, Testing.Modal, Vcl.TreeView, Vcl.ComboBox, Vcl.TextEditor.CodeEditor, Vcl.TextEditor.Utils;

{$REGION 'TFakeSite'}
function TFakeSite.ProjectFolder: string;
begin
  Result := Folder;
end;

function TFakeSite.Projects(out AFormClasses: TArray<string>): TArray<TScriptProject>;
begin
  AFormClasses := ['TCustomerDialog', 'TOrderForm', 'TStockForm'];
  var Project: TScriptProject;
  Project.Folder := Folder;
  Project.Scripts := TDirectory.GetFiles(Folder, '*.test.js');
  TArray.Sort<string>(Project.Scripts);
  Result := [Project];
end;

function TFakeSite.PartsOf(const AFormClass: string): TArray<TScriptNamed>;
begin
  Result := nil;
  if AFormClass <> 'TOrderForm' then
    Exit;
  SetLength(Result, 2);
  Result[0].Name := 'edtQty';
  Result[0].TypeName := 'TEdit';
  Result[1].Name := 'btnAdd';
  Result[1].TypeName := 'TButton';
end;

function TFakeSite.AddScript(const AFormClass: string): string;
begin
  Result := TPath.Combine(Folder, Copy(AFormClass, 2, MaxInt) + '.test.js');
  TFile.WriteAllText(Result, 'useForm(''' + AFormClass + ''');'#13#10);
end;

function TFakeSite.Run(const AOnly: string): TScriptResults;
begin
  Asked := AOnly;
  if Assigned(OnRun) then
    OnRun();
  Result := Answer;
end;

function TFakeSite.LastResults: TScriptResults;
begin
  Result := Default(TScriptResults);
end;

procedure TFakeSite.Stop;
begin
  Asked := 'stop';
end;

function TFakeSite.EditorOption(const AKey: string): string;
begin
  Result := '';
end;
{$ENDREGION}

function TScriptViewTests.View: TScriptView;
begin
  Result := FWindow.View;
end;

function TScriptViewTests.FileOf(const AName: string): string;
begin
  Result := TPath.Combine(FFolder, AName);
end;

procedure TScriptViewTests.Write(const AName, AText: string);
begin
  TFile.WriteAllText(FileOf(AName), AText.Replace(#10, #13#10));
end;

procedure TScriptViewTests.Pump(AMilliseconds: Integer);
begin
  var Ends := GetTickCount64 + UInt64(AMilliseconds);
  repeat
    Application.ProcessMessages;
    Sleep(5);
  until GetTickCount64 > Ends;
end;

procedure TScriptViewTests.Open;
begin
  FFolder := TPath.Combine(TPath.GetTempPath, 'lumi-scripts-' + TGUID.NewGuid.ToString);
  ForceDirectories(FFolder);
  Write('OrderForm.test.js', 'useForm(''TOrderForm'');'#10#10'test(''adds'', () => {'#10'  btnAdd.click();'#10'});'#10#10'test(''clears'', () => {'#10'});'#10);
  Write('Stock.test.js', 'useForm(''TStockForm'');'#10'test(''counts'');'#10);
  FSite := TFakeSite.Create;
  FSite.Folder := FFolder;
  FWindow := TScriptWindow.Create(nil, FSite);
  FWindow.Present;
  Pump;
end;

procedure TScriptViewTests.Close;
begin
  FWindow.Free;
  TDirectory.Delete(FFolder, True);
end;

function TScriptViewTests.TreeText: string;
begin
  Result := '';
  for var I := 0 to View.Tree.RootNodes.Count - 1 do
  begin
    var Node := TTreeNode(View.Tree.RootNodes[I]);
    Result := Result + Node.Text + ':';
    for var J := 0 to Node.Children.Count - 1 do
      Result := Result + ' ' + Node.Children[J].Text + '[' + Node.Children[J].IconName + ']';
    Result := Result + '; ';
  end;
end;

procedure TScriptViewTests.Say(const AScript, ATest, AStatus: string; ALine: Integer; const AMessage: string);
begin
  var Item := Default(TScriptResult);
  Item.Script := FileOf(AScript);
  Item.Name := ATest;
  Item.Status := AStatus;
  Item.Line := ALine;
  Item.Message := AMessage;
  FSite.Answer.Results := FSite.Answer.Results + [Item];
end;

procedure TScriptViewTests.TheScriptsAndTheirTests;
begin
  Check.Equal('OrderForm: adds[] clears[]; Stock: counts[]; ', TreeText);
  Check.Equal(FileOf('OrderForm.test.js'), View.Page.FileName);
  Check.Equal(2, Length(View.Page.Editor.RunMarks));
  Check.Contains(ExtractFileName(FFolder), FWindow.Caption);
end;

procedure TScriptViewTests.TheFormsComponents;
begin
  Check.Equal(2, View.PartList.Items.Count);
  Check.Equal('btnAdd', View.PartList.Items[1].Caption);
  View.OpenScript(FileOf('Stock.test.js'));
  Check.Equal(0, View.PartList.Items.Count);
end;

procedure TScriptViewTests.AComponentIsPutAtTheCursor;
begin
  View.Page.Editor.TextPosition := GetPosition(1, 7);
  View.PartList.ItemIndex := 0;
  View.InsertPart;
  Check.Equal('edtQty});', View.Page.Editor.Lines[7]);
end;

procedure TScriptViewTests.TypingShowsTheNewTest;
begin
  View.Page.Editor.TextPosition := GetPosition(1, 8);
  View.Page.Editor.InsertText('test(''new'');');
  Pump(500);
  Check.Equal('OrderForm *: adds[] clears[] new[]; Stock: counts[]; ', TreeText);
end;

procedure TScriptViewTests.RunningSavesFirst;
begin
  View.Page.Editor.TextPosition := GetPosition(1, 8);
  View.Page.Editor.InsertText('test(''new'');');
  var Saved := '';
  FSite.OnRun := procedure begin Saved := TFile.ReadAllText(FileOf('OrderForm.test.js')); end;
  Say('OrderForm.test.js', 'new', 'pass');
  View.RunScript;
  Check.Equal('OrderForm', FSite.Asked);
  Check.Contains('test(''new'');', Saved);
  Check.IsFalse(View.Page.Editor.Modified);
  Check.Equal('OrderForm: adds[] clears[] new[check]; Stock: counts[]; ', TreeText);
end;

procedure TScriptViewTests.AFailureStandsAtItsLine;
begin
  Say('OrderForm.test.js', 'adds', 'fail', 4, 'expected 3 but was 4');
  Say('OrderForm.test.js', 'clears', 'pass');
  View.RunScript;
  Check.Equal('OrderForm: adds[close] clears[check]; Stock: counts[]; ', TreeText);
  Check.Equal(1, Length(View.Page.Editor.LineNotes));
  Check.Equal(3, View.Page.Editor.LineNotes[0].Line);
  Check.Equal('expected 3 but was 4', View.Page.Editor.LineNotes[0].Text);
  Check.IsTrue(View.Page.Editor.RunMarks[0].Kind = rmFailed);
  Check.IsFalse(View.Page.Editor.RunMarks[0].IsOld);
  { a change: still there, of the text before }
  View.Page.Editor.TextPosition := GetPosition(1, 0);
  View.Page.Editor.InsertText(' ');
  Pump(500);
  Check.IsTrue(View.Page.Editor.RunMarks[0].IsOld);
end;

procedure TScriptViewTests.TheTestAtTheCursorRuns;
begin
  View.Page.Editor.TextPosition := GetPosition(1, 7);
  View.RunTest;
  Check.Equal('OrderForm.clears', FSite.Asked);
  View.Page.Editor.TextPosition := GetPosition(1, 0);
  View.RunTest;
  Check.Equal('OrderForm', FSite.Asked);
end;

procedure TScriptViewTests.AllScriptsRun;
begin
  View.RunAll;
  Check.Equal('OrderForm,Stock', FSite.Asked);
end;

procedure TScriptViewTests.ABuildThatFailedIsSaid;
begin
  FSite.Answer.IsBroken := True;
  View.RunScript;
  Check.IsTrue(View.Status.SimpleText <> '');
  Check.IsFalse(View.Status.SimpleText.Contains('0'));
  FSite.OnRun := procedure begin raise Exception.Create('no test project'); end;
  View.RunScript;
  Check.Equal('no test project', View.Status.SimpleText);
  Check.IsFalse(View.IsBusy);
end;

procedure TScriptViewTests.AResultOfARemovedTestGoes;
begin
  Say('OrderForm.test.js', 'adds', 'pass');
  View.RunScript;
  FSite.Answer := Default(TScriptResults);
  View.RunScript;
  Check.Equal('OrderForm: adds[] clears[]; Stock: counts[]; ', TreeText);
end;

procedure TScriptViewTests.AFileChangedOutsideIsReadAgain;
begin
  Sleep(20);
  Write('OrderForm.test.js', 'test(''other'');');
  View.FollowProject;
  Pump;
  Check.Equal('test(''other'');', View.Page.Editor.Lines[0]);
  Check.Equal('OrderForm: other[]; Stock: counts[]; ', TreeText);
end;

procedure TScriptViewTests.AFileChangedOutsideIsNotOverwrittenUnasked;
begin
  View.Page.Editor.InsertText('// mine ');
  Sleep(20);
  Write('OrderForm.test.js', 'theirs');
  View.FollowProject;
  Pump;
  Check.Contains('// mine', View.Page.Editor.Text);
  Modal.Answer('OrderForm.test.js', mrNo);
  View.RunScript;
  Check.Equal('', FSite.Asked);
  Check.Equal('theirs', TFile.ReadAllText(FileOf('OrderForm.test.js')));
  Modal.Answer('OrderForm.test.js', mrYes);
  View.SaveScript;
  Check.Contains('// mine', TFile.ReadAllText(FileOf('OrderForm.test.js')));
end;

procedure TScriptViewTests.ClosingAsksAboutChanges;
begin
  Check.IsTrue(FWindow.CloseQuery);
  View.Page.Editor.InsertText('// mine ');
  Modal.Answer('OrderForm.test.js', mrCancel);
  Check.IsFalse(FWindow.CloseQuery);
  Modal.Answer('OrderForm.test.js', mrNo);
  Check.IsTrue(FWindow.CloseQuery);
  Check.IsFalse(TFile.ReadAllText(FileOf('OrderForm.test.js')).Contains('mine'));
  Modal.Answer('OrderForm.test.js', mrYes);
  Check.IsTrue(FWindow.CloseQuery);
  Check.Contains('mine', TFile.ReadAllText(FileOf('OrderForm.test.js')));
end;

procedure TScriptViewTests.AnotherProjectWaitsForTheChanges;
begin
  var Other := TPath.Combine(FFolder, 'other');
  ForceDirectories(Other);
  TFile.WriteAllText(TPath.Combine(Other, 'Third.test.js'), 'test(''x'');');
  View.Page.Editor.InsertText('// mine ');
  FSite.Folder := Other;
  Modal.Answer('OrderForm.test.js', mrCancel);
  View.FollowProject;
  Pump;
  Check.Equal(FFolder, View.Folder);
  Modal.Answer('OrderForm.test.js', mrYes);
  View.FollowProject;
  Pump;
  Check.Equal(Other, View.Folder);
  Check.Equal('Third: x[]; ', TreeText);
  Check.Contains('mine', TFile.ReadAllText(FileOf('OrderForm.test.js')));
end;

procedure TScriptViewTests.ANewScriptForAForm;
begin
  Modal.Answer<TNewScriptDialog>(procedure(ADialog: TNewScriptDialog)
    begin
      { the first form without a script }
      Check.Equal('TCustomerDialog', ADialog.Forms.Text);
      ADialog.ModalResult := mrOk;
    end);
  View.NewScript;
  Check.Equal(FileOf('CustomerDialog.test.js'), View.Page.FileName);
  Check.IsTrue(TreeText.StartsWith('CustomerDialog:'));
end;

procedure TScriptViewTests.ItCannotCloseWhileTestsRun;
begin
  var Asked := True;
  var Was := 0;
  FSite.OnRun := procedure
    begin
      Asked := FWindow.CloseQuery;
      Was := Ord(View.Page.Editor.RunMarks[0].Kind);
      { a second run, asked for meanwhile, is not begun }
      FSite.Asked := '';
      View.RunAll;
      View.Stop;
    end;
  View.RunScript;
  Check.IsFalse(Asked);
  Check.Equal(Ord(rmRunning), Was);
  Check.Equal('stop', FSite.Asked);
  Check.IsTrue(FWindow.CloseQuery);
end;

procedure TScriptViewTests.TheKeys;
begin
  Check.IsTrue(View.HandleKey(VK_F9, []));
  Check.Equal('OrderForm', FSite.Asked);
  View.Page.Editor.TextPosition := GetPosition(1, 3);
  Check.IsTrue(View.HandleKey(VK_F10, [ssCtrl, ssAlt]));
  Check.Equal('OrderForm.adds', FSite.Asked);
  View.Page.Editor.InsertText('x');
  Check.IsTrue(View.HandleKey(Ord('S'), [ssCtrl]));
  Check.IsFalse(View.Page.Editor.Modified);
  Check.IsFalse(View.HandleKey(VK_F9, [ssShift]));
end;

procedure TScriptViewTests.NoProject;
begin
  FSite.Folder := '';
  View.FollowProject;
  Pump;
  Check.Equal('', TreeText);
  Check.IsTrue(View.Page = nil);
  View.RunScript;
  View.RunAll;
  View.NewScript;
  Check.Equal('', FSite.Asked);
end;

initialization
  RegisterTests([TScriptViewTests]);
end.
