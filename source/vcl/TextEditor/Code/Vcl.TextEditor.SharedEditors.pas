{ TextEditor.SCSharedEditors: a group that edits one buffer in several editors together.

  Warning: the library's <c>ChainEditor</c> shares only the lines and the undo history. What an app had to do
  by hand on top of it (a notification that comes once whichever editor is edited, keeping "modified" in step,
  removing multi-carets made stale by edits in the other editor, the release order) this class handles in one
  place. Rewriting the same thing in each app misses one release order and leads to use after free.

  Warning: it does not own the editors. The app's tabs and forms create and free the editors. The group only
  notices an editor being freed through the free notification (<c>FreeNotification</c>) and removes it from the
  list, so whatever order the group and the editors are freed in, nothing freed is touched.

  Warning: they are bound in a star shape. All views are bound directly to <c>Primary</c> (a view is not
  bound to a view). }
unit Vcl.TextEditor.SharedEditors;

{$I Vcl.TextEditor.Defines.inc}

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  System.Generics.Collections,
  Vcl.TextEditor;
{$ENDREGION}

type
  /// <summary>A rule for using the group was broken (adding a view without a source, adding the source as a view,
  ///   and so on).</summary>
  ESharedEditorError = class(Exception);

  /// <summary>How the list of views changed.</summary>
  TSharedViewAction = (
    svaAdded,
    svaRemoved
  );

  /// <summary>The text changed in one of the bound editors.</summary>
  /// <param name="ASender">The group (<see cref="TSharedEditorGroup"/>).</param>
  /// <param name="AEditor">The editor that was edited; it may be the source or a view.</param>
  TSharedEditorChangeEvent = procedure(ASender: TObject; AEditor: TCustomTextEditor) of object;

  /// <summary>The list of views changed.</summary>
  /// <param name="ASender">The group.</param>
  /// <param name="AEditor">The view editor added or removed. Warning: on <c>svaRemoved</c> that editor may be
  ///   being freed: if <c>csDestroying in AEditor.ComponentState</c>, do not touch it except to remove
  ///   event handlers.</param>
  /// <param name="AAction">Added or removed.</param>
  TSharedViewEvent = procedure(ASender: TObject; AEditor: TCustomTextEditor; AAction: TSharedViewAction) of object;

  /// <summary>
  ///   Binds one buffer (lines and undo history) so that several editors edit it together. The source
  ///   (<see cref="Primary"/>) owns the buffer, and views (<see cref="AddView"/>) are bound to the source with
  ///   <c>ChainEditor</c>. Scrolling, caret, selection, folding and word wrap are separate for each editor.
  /// </summary>
  /// <remarks>
  ///   <para>Warning: the group uses the <c>OnChange</c> of bound editors: a handler present when added is kept and
  ///   called first, and restored on removal (if the slot still belongs to the group). Overwriting <c>OnChange</c>
  ///   after adding cuts off that editor's notification. Use <see cref="OnChanged"/> instead.</para>
  ///   <para><c>TCustomTextEditor</c> shifts the caret, selection, top line and bookmarks for edits made in another
  ///   editor. Multi-carets exist only as view positions and go stale on such edits, so this group removes the
  ///   multi-carets of all editors except the one edited.</para>
  ///   <para>Limits: (1) the undo history is one shared: Ctrl+Z on one side may undo what the other
  ///   typed (the same model as two windows of one document in VS Code or Obsidian). (2) When the other side inserts
  ///   characters before my caret on the same line, the caret's character position is not shifted (the line
  ///   notification has no character range; same level as bookmarks). (3) The behavior between editors with folding
  ///   on was not tested because it cannot be judged on a hidden form (check by eye).</para>
  ///   <para>When the group is freed, the remaining views detach from the source and go back to their own empty
  ///   buffer. Hiding or closing the views is the app's job.</para>
  /// </remarks>
  /// <example>
  ///   <code>
  ///   FGroup := TSharedEditorGroup.Create(nil);
  ///   FGroup.Primary := FSource;
  ///   FGroup.OnChanged := EditorsChanged;
  ///   FGroup.AddView(LViewEditor);
  ///   </code>
  /// </example>
  TSharedEditorGroup = class(TComponent)
  private
    type
      TEntry = record
        Editor: TCustomTextEditor;
        SavedOnChange: TNotifyEvent;
      end;
  private
    FPrimary: TEntry;
    FViews: TList<TEntry>;

    FOnChanged: TSharedEditorChangeEvent;
    FOnViewsChanged: TSharedViewEvent;
    procedure DetachView(const AIndex: Integer; const AEditorGoing: Boolean);
    procedure DoViewsChanged(const AEditor: TCustomTextEditor; const AAction: TSharedViewAction);
    procedure EditorChange(ASender: TObject);
    function  GetEditor(const AIndex: Integer): TCustomTextEditor;
    function  GetEditorCount: Integer;
    function  GetModified: Boolean;
    function  GetView(const AIndex: Integer): TCustomTextEditor;
    function  GetViewCount: Integer;
    procedure HookChange(var AEntry: TEntry);
    function  IsOurHandler(const AEditor: TCustomTextEditor): Boolean;
    procedure ReleasePrimary(const AEditorGoing: Boolean);
    function  SavedChangeOf(const AEditor: TCustomTextEditor): TNotifyEvent;
    procedure SetModified(const AValue: Boolean);
    procedure SetPrimary(const AValue: TCustomTextEditor);
    procedure UnhookChange(const AEntry: TEntry);
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Creates an empty group. The source is given with <see cref="Primary"/>.</summary>
    /// <param name="AOwner">Owner of the group (usually the tab that has the source editor). If nil, the caller
    ///   frees it.</param>
    constructor Create(AOwner: TComponent); override;
    /// <summary>Detaches all views from the source (each goes back to an empty buffer), restores the editors'
    ///   <c>OnChange</c>, then frees. The editors are not freed.</summary>
    destructor Destroy; override;

    /// <summary>Adds an editor as a view: binds it to the source with <c>ChainEditor</c> and hooks <c>OnChange</c> to
    ///   the group.</summary>
    /// <param name="AEditor">View editor. If it is already a view of this group, nothing happens. The text of its own
    ///   buffer before binding is discarded.</param>
    /// <remarks>Warning: <c>OnChange</c> is hooked after binding, so <see cref="OnChanged"/> does not come
    ///   even if the editor reports a change at the moment of binding. An editor already bound to another source is
    ///   not added (a library assertion catches it). On success <see cref="OnViewsChanged"/> comes with
    ///   <c>svaAdded</c>.</remarks>
    /// <exception cref="ESharedEditorError">There is no source, or <c>AEditor</c> is nil or the source
    ///   itself.</exception>
    procedure AddView(const AEditor: TCustomTextEditor);
    /// <summary>Does the same thing to the source and all views: the source first, then the views in the order
    ///   added.</summary>
    /// <param name="AProc">Called for each editor. A view may be removed inside it (a copy of the list is
    ///   walked).</param>
    /// <remarks>Use it to keep in step things held separately per editor, such as line decorations (margin marks,
    ///   block rescans, settings).</remarks>
    procedure ForEachEditor(const AProc: TProc<TCustomTextEditor>);
    /// <summary>Does the same thing to the views only (not the source).</summary>
    /// <param name="AProc">Called for each view. A view may be removed inside it.</param>
    procedure ForEachView(const AProc: TProc<TCustomTextEditor>);
    /// <summary>Whether the editor is in this group (source or view).</summary>
    /// <param name="AEditor">The editor to look for.</param>
    /// <returns>True if it is the source or a view.</returns>
    function  HasEditor(const AEditor: TCustomTextEditor): Boolean;
    /// <summary>Detaches one view from the source and removes it from the list: restores <c>OnChange</c>, then
    ///   <c>RemoveChainedEditor</c>.</summary>
    /// <param name="AEditor">The view to detach. If it is not in the list, nothing happens.</param>
    /// <remarks>The detached view goes back to its own empty buffer. <see cref="OnViewsChanged"/> comes with
    ///   <c>svaRemoved</c>. If a view editor is simply freed, the same happens by itself through the free
    ///   notification.</remarks>
    procedure RemoveView(const AEditor: TCustomTextEditor);

    /// <summary>Number of editors (including the source). 0 if there is no source.</summary>
    property EditorCount: Integer read GetEditorCount;
    /// <summary>An editor: 0 is the source, views from 1.</summary>
    /// <param name="AIndex">0 to <see cref="EditorCount"/> - 1.</param>
    property Editors[const AIndex: Integer]: TCustomTextEditor read GetEditor;
    /// <summary>Whether any of the bound editors is "modified". Writing gives all the same value.</summary>
    /// <remarks>Warning: an editor's <c>Modified</c> is separate per editor: text typed on one side also turns it on
    ///   for the other through the undo notification, but <c>Modified := False</c> after saving goes only to that
    ///   editor. Clear it with this property.</remarks>
    property Modified: Boolean read GetModified write SetModified;
    /// <summary>The editor that owns the buffer.</summary>
    /// <remarks>Changing it while there are views re-binds the views to the new source (each sees the new source's
    ///   text). Giving nil detaches all views. When the source editor is freed, the library detaches the views first,
    ///   and the group removes them from the list through the free notification (<see cref="OnViewsChanged"/> gives
    ///   <c>svaRemoved</c> for each view).</remarks>
    property Primary: TCustomTextEditor read FPrimary.Editor write SetPrimary;
    /// <summary>Number of views (not counting the source).</summary>
    property ViewCount: Integer read GetViewCount;
    /// <summary>A view editor, in the order added.</summary>
    /// <param name="AIndex">0 to <see cref="ViewCount"/> - 1.</param>
    property Views[const AIndex: Integer]: TCustomTextEditor read GetView;

    /// <summary>The text changed in one of the bound editors: comes once, from the edited editor.</summary>
    /// <remarks>Warning: <c>TCustomTextEditor.OnChange</c> fires only from the edited editor. The group receives it,
    ///   removes the multi-carets of the others and then calls this event. It does not come while the source is
    ///   being freed.</remarks>
    property OnChanged: TSharedEditorChangeEvent read FOnChanged write FOnChanged;
    /// <summary>A view was added or removed: the place to attach and remove line decorations held per editor (margin
    ///   marks and so on).</summary>
    property OnViewsChanged: TSharedViewEvent read FOnViewsChanged write FOnViewsChanged;
  end;

resourcestring
  STextEditorSharedNoView = '보기로 더할 편집기가 없습니다.';
  STextEditorSharedNoPrimary = '원본 편집기(Primary)를 먼저 정해야 보기를 더할 수 있습니다.';
  STextEditorSharedPrimaryAsView = '원본 편집기를 자기 보기로 더할 수 없습니다.';
  STextEditorSharedViewAsPrimary = '이미 보기로 묶인 편집기를 원본으로 바꿀 수 없습니다. 먼저 RemoveView 로 빼십시오.';

implementation

{$REGION 'uses'}
uses
  System.Lang;
{$ENDREGION}

{$REGION 'TSharedEditorGroup'}

constructor TSharedEditorGroup.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FViews := TList<TEntry>.Create;
end;

destructor TSharedEditorGroup.Destroy;
begin
  // 주의: 사건부터 끊는다 — 떼는 중에 앱의 처리기가 불리면 그 앱은 이미 풀리는 중일 수 있다.
  FOnChanged := nil;
  FOnViewsChanged := nil;

  if Assigned(FViews) then
  begin
    for var I := FViews.Count - 1 downto 0 do
    begin
      DetachView(I, False);
    end;
  end;

  ReleasePrimary(False);
  FreeAndNil(FViews);
  inherited Destroy;
end;

procedure TSharedEditorGroup.AddView(const AEditor: TCustomTextEditor);
begin
  if not Assigned(AEditor) then
  begin
    raise ESharedEditorError.Create(SRes(@STextEditorSharedNoView));
  end;

  if not Assigned(FPrimary.Editor) then
  begin
    raise ESharedEditorError.Create(SRes(@STextEditorSharedNoPrimary));
  end;

  if AEditor = FPrimary.Editor then
  begin
    raise ESharedEditorError.Create(SRes(@STextEditorSharedPrimaryAsView));
  end;

  if HasEditor(AEditor) then
  begin
    Exit;
  end;

  var LEntry: TEntry;
  LEntry.Editor := AEditor;
  LEntry.SavedOnChange := nil;

  AEditor.ChainEditor(FPrimary.Editor);
  AEditor.FreeNotification(Self);
  // 주의: 묶은 <b>뒤에</b> 건다 — 묶는 순간의 알림이 앱에 「고쳤다」로 가지 않게.
  HookChange(LEntry);
  FViews.Add(LEntry);

  DoViewsChanged(AEditor, svaAdded);
end;

procedure TSharedEditorGroup.DetachView(const AIndex: Integer; const AEditorGoing: Boolean);
begin
  var LEntry := FViews[AIndex];
  FViews.Delete(AIndex);

  var LEditor := LEntry.Editor;

  if not AEditorGoing then
  begin
    LEditor.RemoveFreeNotification(Self);
    // 주의: 처리기를 먼저 되돌린다 — 떼는 순간 편집기가 바뀜을 알려도 묶음의 처리기를 타지 않게.
    UnhookChange(LEntry);

    // 주의: 원본이 이미 풀려 라이브러리가 떼어 둔 경우(Lines 가 달라졌다)에는 다시 떼지 않는다.
    if Assigned(FPrimary.Editor) and not (csDestroying in FPrimary.Editor.ComponentState) and
      (LEditor.Lines = FPrimary.Editor.Lines) then
    begin
      LEditor.RemoveChainedEditor;
    end;

  end;

  DoViewsChanged(LEditor, svaRemoved);
end;

procedure TSharedEditorGroup.DoViewsChanged(const AEditor: TCustomTextEditor; const AAction: TSharedViewAction);
begin
  if Assigned(FOnViewsChanged) then
  begin
    FOnViewsChanged(Self, AEditor, AAction);
  end;
end;

procedure TSharedEditorGroup.EditorChange(ASender: TObject);
begin
  if not (ASender is TCustomTextEditor) then
  begin
    Exit;
  end;

  var LEditor := TCustomTextEditor(ASender);
  var LSaved := SavedChangeOf(LEditor);

  if Assigned(LSaved) then
  begin
    LSaved(ASender);
  end;

  // 주의: 원본이나 이 편집기가 풀리는 중이면 라이브러리가 사슬을 떼며 바뀜을 알린다 — 그건 고친 것이 아니다.
  if not Assigned(FPrimary.Editor) or (csDestroying in FPrimary.Editor.ComponentState) or
    (csDestroying in LEditor.ComponentState) then
  begin
    Exit;
  end;

  ForEachEditor(
    procedure(AOther: TCustomTextEditor)
    begin
      if (AOther <> LEditor) and not (csDestroying in AOther.ComponentState) then
      begin
        AOther.ClearMultiCarets;
      end;
    end);

  if Assigned(FOnChanged) then
  begin
    FOnChanged(Self, LEditor);
  end;
end;

procedure TSharedEditorGroup.ForEachEditor(const AProc: TProc<TCustomTextEditor>);
begin
  if not Assigned(FPrimary.Editor) then
  begin
    Exit;
  end;

  AProc(FPrimary.Editor);
  ForEachView(AProc);
end;

procedure TSharedEditorGroup.ForEachView(const AProc: TProc<TCustomTextEditor>);
begin
  if not Assigned(FViews) then
  begin
    Exit;
  end;

  var LViews := FViews.ToArray;

  for var LEntry in LViews do
  begin
    // 주의: 앞선 호출이 이 보기를 뺐을 수 있다 — 아직 명단에 있는 것만.
    if HasEditor(LEntry.Editor) then
    begin
      AProc(LEntry.Editor);
    end;

  end;
end;

function TSharedEditorGroup.GetEditor(const AIndex: Integer): TCustomTextEditor;
begin
  if AIndex = 0 then
  begin
    Result := FPrimary.Editor;
  end
  else
  begin
    Result := FViews[AIndex - 1].Editor;
  end;
end;

function TSharedEditorGroup.GetEditorCount: Integer;
begin
  Result := 0;

  if Assigned(FPrimary.Editor) then
  begin
    Result := 1 + FViews.Count;
  end;
end;

function TSharedEditorGroup.GetModified: Boolean;
begin
  Result := False;

  if not Assigned(FPrimary.Editor) then
  begin
    Exit;
  end;

  Result := FPrimary.Editor.Modified;

  for var LEntry in FViews do
  begin
    Result := Result or LEntry.Editor.Modified;
  end;
end;

function TSharedEditorGroup.GetView(const AIndex: Integer): TCustomTextEditor;
begin
  Result := FViews[AIndex].Editor;
end;

function TSharedEditorGroup.GetViewCount: Integer;
begin
  Result := FViews.Count;
end;

function TSharedEditorGroup.HasEditor(const AEditor: TCustomTextEditor): Boolean;
begin
  Result := False;

  if not Assigned(AEditor) then
  begin
    Exit;
  end;

  if AEditor = FPrimary.Editor then
  begin
    Exit(True);
  end;

  for var LEntry in FViews do
  begin
    if LEntry.Editor = AEditor then
    begin
      Exit(True);
    end;

  end;
end;

procedure TSharedEditorGroup.HookChange(var AEntry: TEntry);
begin
  AEntry.SavedOnChange := AEntry.Editor.OnChange;
  AEntry.Editor.OnChange := EditorChange;
end;

function TSharedEditorGroup.IsOurHandler(const AEditor: TCustomTextEditor): Boolean;
begin
  var LHandler: TNotifyEvent := AEditor.OnChange;
  var LOurs: TNotifyEvent := EditorChange;
  Result := (TMethod(LHandler).Code = TMethod(LOurs).Code) and (TMethod(LHandler).Data = TMethod(LOurs).Data);
end;

procedure TSharedEditorGroup.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited Notification(AComponent, AOperation);

  if (AOperation <> opRemove) or not Assigned(FViews) then
  begin
    Exit;
  end;

  if AComponent = FPrimary.Editor then
  begin
    // 주의: 원본의 줄은 이미 풀렸다(소멸자 본문이 끝난 뒤의 알림이다). 보기는 라이브러리가 소멸자 첫머리에서 떼어 두었으니
    //   여기서는 명단만 비운다 — 원본의 Lines 를 읽지 않는다.
    for var I := FViews.Count - 1 downto 0 do
    begin
      var LEntry := FViews[I];
      FViews.Delete(I);

      if not (csDestroying in LEntry.Editor.ComponentState) then
      begin
        LEntry.Editor.RemoveFreeNotification(Self);
        UnhookChange(LEntry);
      end;

      DoViewsChanged(LEntry.Editor, svaRemoved);
    end;

    FPrimary.Editor := nil;
    FPrimary.SavedOnChange := nil;

    Exit;
  end;

  for var I := FViews.Count - 1 downto 0 do
  begin
    if FViews[I].Editor = AComponent then
    begin
      DetachView(I, True);
    end;

  end;
end;

procedure TSharedEditorGroup.ReleasePrimary(const AEditorGoing: Boolean);
begin
  if not Assigned(FPrimary.Editor) then
  begin
    Exit;
  end;

  if not AEditorGoing then
  begin
    FPrimary.Editor.RemoveFreeNotification(Self);
    UnhookChange(FPrimary);
  end;

  FPrimary.Editor := nil;
  FPrimary.SavedOnChange := nil;
end;

procedure TSharedEditorGroup.RemoveView(const AEditor: TCustomTextEditor);
begin
  for var I := FViews.Count - 1 downto 0 do
  begin
    if FViews[I].Editor = AEditor then
    begin
      DetachView(I, False);
    end;

  end;
end;

function TSharedEditorGroup.SavedChangeOf(const AEditor: TCustomTextEditor): TNotifyEvent;
begin
  Result := nil;

  if AEditor = FPrimary.Editor then
  begin
    Result := FPrimary.SavedOnChange;

    Exit;
  end;

  for var LEntry in FViews do
  begin
    if LEntry.Editor = AEditor then
    begin
      Result := LEntry.SavedOnChange;

      Exit;
    end;

  end;
end;

procedure TSharedEditorGroup.SetModified(const AValue: Boolean);
begin
  ForEachEditor(
    procedure(AEditor: TCustomTextEditor)
    begin
      AEditor.Modified := AValue;
    end);
end;

procedure TSharedEditorGroup.SetPrimary(const AValue: TCustomTextEditor);
begin
  if AValue = FPrimary.Editor then
  begin
    Exit;
  end;

  if Assigned(AValue) and HasEditor(AValue) then
  begin
    raise ESharedEditorError.Create(SRes(@STextEditorSharedViewAsPrimary));
  end;

  // 다시 묶을 보기 — 옛 원본에서 떼어 둔다.
  var LViews: TArray<TCustomTextEditor> := nil;

  for var I := FViews.Count - 1 downto 0 do
  begin
    LViews := [FViews[I].Editor] + LViews;
    DetachView(I, False);
  end;

  ReleasePrimary(False);

  if not Assigned(AValue) then
  begin
    Exit;
  end;

  FPrimary.Editor := AValue;
  AValue.FreeNotification(Self);
  HookChange(FPrimary);

  for var LView in LViews do
  begin
    AddView(LView);
  end;
end;

procedure TSharedEditorGroup.UnhookChange(const AEntry: TEntry);
begin
  // 주의: 자리가 아직 묶음 것일 때만 되돌린다 — 앱이 그새 다른 처리기를 걸었으면(또는 nil 로 끊었으면) 그대로 둔다.
  if IsOurHandler(AEntry.Editor) then
  begin
    AEntry.Editor.OnChange := AEntry.SavedOnChange;
  end;
end;

{$ENDREGION}

var
  SharedEditorsResStrings: array[0..3] of TResStringItem;

initialization
  SharedEditorsResStrings[0].Res := @STextEditorSharedNoView; SharedEditorsResStrings[0].Name := 'STextEditorSharedNoView';
  SharedEditorsResStrings[1].Res := @STextEditorSharedNoPrimary; SharedEditorsResStrings[1].Name := 'STextEditorSharedNoPrimary';
  SharedEditorsResStrings[2].Res := @STextEditorSharedPrimaryAsView; SharedEditorsResStrings[2].Name := 'STextEditorSharedPrimaryAsView';
  SharedEditorsResStrings[3].Res := @STextEditorSharedViewAsPrimary; SharedEditorsResStrings[3].Name := 'STextEditorSharedViewAsPrimary';
  RegisterLangStrings('Vcl.TextEditor.SharedEditors', SharedEditorsResStrings);

finalization
  UnregisterLangStrings(SharedEditorsResStrings);

end.
