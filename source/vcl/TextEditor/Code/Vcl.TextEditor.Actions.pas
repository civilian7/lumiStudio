unit Vcl.TextEditor.Actions;

{ 코드 편집기 표준 액션 — 잘라내기·복사·붙여넣기·실행 취소·다시 실행·모두 고르기. 도구 모음 단추·메뉴에 걸면 포커스를 가진
  코드 편집기(또는 Control 로 고정한 편집기)에 적용된다. 디자인 패키지의 「도구 모음 만들기」가 이것으로 단추를 잇는다. }

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.WinControls,
  Vcl.StdActns,
  Vcl.TextEditor.CodeEditor;
{$ENDREGION}

type
  /// <summary>코드 편집기 액션의 베이스 — 대상은 <see cref="TCodeEditor"/>.</summary>
  TCodeEditorAction = class(TControlAction)
  protected
    function TargetClass: TControlClass; override;
    /// <summary>대상 편집기. 없으면 nil.</summary>
    function Editor(ATarget: TObject): TCodeEditor;
  end;

  /// <summary>잘라내기.</summary>
  TCodeEditorCutAction = class(TCodeEditorAction)
  public
    constructor Create(AOwner: TComponent); override;
    procedure ExecuteTarget(Target: TObject); override;
  end;

  /// <summary>복사.</summary>
  TCodeEditorCopyAction = class(TCodeEditorAction)
  public
    constructor Create(AOwner: TComponent); override;
    procedure ExecuteTarget(Target: TObject); override;
  end;

  /// <summary>붙여넣기.</summary>
  TCodeEditorPasteAction = class(TCodeEditorAction)
  public
    constructor Create(AOwner: TComponent); override;
    procedure ExecuteTarget(Target: TObject); override;
  end;

  /// <summary>실행 취소 — 되돌릴 것이 없으면 흐려진다.</summary>
  TCodeEditorUndoAction = class(TCodeEditorAction)
  public
    constructor Create(AOwner: TComponent); override;
    procedure ExecuteTarget(Target: TObject); override;
    procedure UpdateTarget(Target: TObject); override;
  end;

  /// <summary>다시 실행 — 다시 할 것이 없으면 흐려진다.</summary>
  TCodeEditorRedoAction = class(TCodeEditorAction)
  public
    constructor Create(AOwner: TComponent); override;
    procedure ExecuteTarget(Target: TObject); override;
    procedure UpdateTarget(Target: TObject); override;
  end;

  /// <summary>모두 고르기.</summary>
  TCodeEditorSelectAllAction = class(TCodeEditorAction)
  public
    constructor Create(AOwner: TComponent); override;
    procedure ExecuteTarget(Target: TObject); override;
  end;

implementation

{$REGION 'uses'}
uses
  Vcl.Menus,
  System.Lang;
{$ENDREGION}

resourcestring
  SEdAct_Cut = '잘라내기';
  SEdAct_Copy = '복사';
  SEdAct_Paste = '붙여넣기';
  SEdAct_Undo = '실행 취소';
  SEdAct_Redo = '다시 실행';
  SEdAct_SelectAll = '모두 고르기';

{$REGION 'TCodeEditorAction'}
function TCodeEditorAction.TargetClass: TControlClass;
begin
  Result := TCodeEditor;
end;

function TCodeEditorAction.Editor(ATarget: TObject): TCodeEditor;
begin
  Result := TCodeEditor(ResolveTarget(ATarget));
end;
{$ENDREGION}

{$REGION '액션'}
constructor TCodeEditorCutAction.Create(AOwner: TComponent);
begin
  inherited;
  Caption := SRes(@SEdAct_Cut);
  ShortCut := TextToShortCut('Ctrl+X');
end;

procedure TCodeEditorCutAction.ExecuteTarget(Target: TObject);
begin
  var E := Editor(Target);
  if Assigned(E) then
  begin
    E.CutToClipboard;
  end;
end;

constructor TCodeEditorCopyAction.Create(AOwner: TComponent);
begin
  inherited;
  Caption := SRes(@SEdAct_Copy);
  ShortCut := TextToShortCut('Ctrl+C');
end;

procedure TCodeEditorCopyAction.ExecuteTarget(Target: TObject);
begin
  var E := Editor(Target);
  if Assigned(E) then
  begin
    E.CopyToClipboard;
  end;
end;

constructor TCodeEditorPasteAction.Create(AOwner: TComponent);
begin
  inherited;
  Caption := SRes(@SEdAct_Paste);
  ShortCut := TextToShortCut('Ctrl+V');
end;

procedure TCodeEditorPasteAction.ExecuteTarget(Target: TObject);
begin
  var E := Editor(Target);
  if Assigned(E) then
  begin
    E.PasteFromClipboard;
  end;
end;

constructor TCodeEditorUndoAction.Create(AOwner: TComponent);
begin
  inherited;
  Caption := SRes(@SEdAct_Undo);
  ShortCut := TextToShortCut('Ctrl+Z');
end;

procedure TCodeEditorUndoAction.ExecuteTarget(Target: TObject);
begin
  var E := Editor(Target);
  if Assigned(E) then
  begin
    E.UndoEdit;
  end;
end;

procedure TCodeEditorUndoAction.UpdateTarget(Target: TObject);
begin
  var E := Editor(Target);
  Enabled := Assigned(E) and E.CanUndo;
end;

constructor TCodeEditorRedoAction.Create(AOwner: TComponent);
begin
  inherited;
  Caption := SRes(@SEdAct_Redo);
  ShortCut := TextToShortCut('Ctrl+Y');
end;

procedure TCodeEditorRedoAction.ExecuteTarget(Target: TObject);
begin
  var E := Editor(Target);
  if Assigned(E) then
  begin
    E.RedoEdit;
  end;
end;

procedure TCodeEditorRedoAction.UpdateTarget(Target: TObject);
begin
  var E := Editor(Target);
  Enabled := Assigned(E) and E.CanRedo;
end;

constructor TCodeEditorSelectAllAction.Create(AOwner: TComponent);
begin
  inherited;
  Caption := SRes(@SEdAct_SelectAll);
  ShortCut := TextToShortCut('Ctrl+A');
end;

procedure TCodeEditorSelectAllAction.ExecuteTarget(Target: TObject);
begin
  var E := Editor(Target);
  if Assigned(E) then
  begin
    E.SelectAll;
  end;
end;
{$ENDREGION}

var
  ActionsResStrings: array[0..5] of TResStringItem;

initialization
  ActionsResStrings[0].Res := @SEdAct_Cut; ActionsResStrings[0].Name := 'SEdAct_Cut';
  ActionsResStrings[1].Res := @SEdAct_Copy; ActionsResStrings[1].Name := 'SEdAct_Copy';
  ActionsResStrings[2].Res := @SEdAct_Paste; ActionsResStrings[2].Name := 'SEdAct_Paste';
  ActionsResStrings[3].Res := @SEdAct_Undo; ActionsResStrings[3].Name := 'SEdAct_Undo';
  ActionsResStrings[4].Res := @SEdAct_Redo; ActionsResStrings[4].Name := 'SEdAct_Redo';
  ActionsResStrings[5].Res := @SEdAct_SelectAll; ActionsResStrings[5].Name := 'SEdAct_SelectAll';
  SCRegisterResStrings('Vcl.TextEditor.Actions', ActionsResStrings);

finalization
  SCUnregisterResStrings(ActionsResStrings);

end.
