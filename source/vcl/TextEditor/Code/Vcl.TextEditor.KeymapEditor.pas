{ TextEditor.SCKeymapEditor: a table that changes the editor shortcuts command by command (a reusable control).

  Warning: it is a control, not a window. It was split from the dialog so that it can go as is into a tab
  of a settings window (the Visual Studio and JetBrains way). The dialog (<c>TEditorKeymapDialog</c>) only holds
  it.

  Warning: the keys that currently work are read <u>from a real table</u>. Computing separately "what wins
  when the keymap and the user overrides are combined" would some day disagree with what is actually applied (and
  the screen would look right, so no one would find it). So they are applied to a temporary key table exactly
  as in reality, and that table is read.

  Warning: changes are held <u>only inside</u>. The caller decides when to put them into the global overrides
  (<c>CommitOverrides</c>): "OK" in a settings window, or the OK of the dialog. }
unit Vcl.TextEditor.KeymapEditor;

{$I Vcl.TextEditor.Defines.inc}

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Generics.Collections,
  Vcl.WinControls,
  Vcl.ControlEvents,
  Vcl.Panel,
  Vcl.Labels,
  Vcl.Buttons,
  Vcl.ListView,
  Vcl.KeyCaptureEdit,
  Vcl.TextEditor.KeyCommands,
  Vcl.TextEditor.Keymaps;
{$ENDREGION}

type
  /// <summary>A table that changes the editor shortcuts command by command: two columns "Command | Shortcut" under
  ///   group header rows, and below, one row with a shortcut input box and "No shortcut" and "Reset to this keymap's
  ///   default" buttons.</summary>
  TEditorKeymapEditor = class(TPanel)
  private
    FBtnClear: TButton;
    FBtnReset: TButton;
    FCapture: TKeyCaptureEdit;
    FConflict: TLabel;
    { The list is being refilled: selection notifications arriving then do not touch the input box. }
    FFilling: Boolean;
    FKeymapName: string;
    FList: TListView;
    FLocal: TDictionary<Integer, string>;
    { List item -> command value. Group header rows are not items, so it is 1:1 with the item index. }
    FRowIds: TList<Integer>;
    FScratch: TTextEditorKeyCommands;

    FOnChange: TNotifyEvent;
    procedure DoCaptureChange(ASender: TObject);
    /// <summary>Notice text if the shortcut of the selected command clashes with another command. Empty if not.</summary>
    function  ConflictText: string;
    procedure DoClearClick(ASender: TObject);
    procedure DoListSelect(ASender: TObject);
    procedure DoResetClick(ASender: TObject);
    function  GetOverrides: TArray<TPair<Integer, string>>;
    procedure Rebuild;
    procedure Relayout;
    procedure Reload;
    function  SelectedId: Integer;
    procedure SetKeymapName(const AValue: string);
    function  ShortcutOf(AId: Integer): string;
    procedure SyncCapture;
    procedure UpdateConflict;
  protected
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    procedure CreateWnd; override;
    /// <summary>Called after the user changes a shortcut in the table. Calls <see cref="OnChange"/>.</summary>
    procedure DoChange; virtual;
    procedure Resize; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Applies the overrides held inside on top of a key table; the global ones are not touched.</summary>
    /// <param name="AKeyCommands">A table that already has the keymap applied (after
    ///   <c>EditorKeymapApply(…, False)</c>). If <c>nil</c>, nothing happens.</param>
    /// <remarks>Warning: use it to measure, before confirming, "what would clash if these overrides were applied".
    ///   Applying them globally to measure would leave something to revert on cancel.</remarks>
    procedure ApplyOverridesTo(AKeyCommands: TTextEditorKeyCommands);
    /// <summary>Replaces the global overrides entirely with the ones held inside
    ///   (<c>EditorKeymapSetOverride</c>).</summary>
    /// <remarks>Warning: applying to editors (<c>EditorKeymapApply</c>) and saving (<c>EditorKeymapOverrideText</c>)
    ///   are the caller's job. If this is not called, the changes made in the table are discarded.</remarks>
    procedure CommitOverrides;
    /// <summary>Reads the globally loaded overrides and redraws the table; changes made inside are discarded.</summary>
    /// <remarks><see cref="OnChange"/> is not called (the user did not change anything).</remarks>
    procedure LoadOverrides;

    /// <summary>The keymap name the table is based on. Changing it redraws at once with that keymap.</summary>
    /// <remarks><c>EditorKeymapApply</c> reads an empty name as the default keymap.
    ///   Warning: overrides remain regardless of the keymap; commands the user changed stay as they are after
    ///   switching keymaps.</remarks>
    property KeymapName: string read FKeymapName write SetKeymapName;
    /// <summary>Overrides held inside (command value -> shortcut text; <c>KEYMAP_NONE</c> means "no shortcut").</summary>
    property Overrides: TArray<TPair<Integer, string>> read GetOverrides;

    /// <summary>When the user changes a shortcut in the table (input, "No shortcut", "Reset to this keymap's
    ///   default").</summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

resourcestring
  SKmColCmd     = '명령';
  SKmColKeys    = '단축키';
  SKmUserMark   = '사용자';
  SKmUserKeys   = '%s · 사용자';
  SKmPrompt     = '새 단축키를 누르세요';
  SKmClear      = '단축키 없음';
  SKmReset      = '이 배치의 기본값으로';
  SKmConflict   = '이 키는 이미 「%s」 에 걸려 있습니다';

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  Winapi.Windows,
  Vcl.Themes,
  System.Lang,
  Vcl.ScrollBarRenderer;
{$ENDREGION}

const
  { 96DPI 기준 논리값 }
  ROW_H = 28;
  GAP = 8;
  CONFLICT_GAP = 4;
  CONFLICT_H = 18;
  LIST_MIN_H = 80;
  KEYS_MIN_W = 130;
  KEYS_MAX_W = 220;
  KEYS_RATIO = 45;

  { 묶음 머리 줄을 만드는 숨은 열 — 표의 열은 「명령 | 단축키」 둘뿐이다. }
  COL_GROUP = 2;

{$REGION 'TEditorKeymapEditor'}

constructor TEditorKeymapEditor.Create(AOwner: TComponent);
begin
  inherited;

  BorderEdges := [];

  FLocal := TDictionary<Integer, string>.Create;
  FRowIds := TList<Integer>.Create;
  { 주의: 소유자를 주지 않는다 — 화면에 실리지 않는 <b>셈용</b> 표다. }
  FScratch := TTextEditorKeyCommands.Create(nil);

  { 자리는 Relayout 이 정한다 — 이 컨트롤은 받은 크기를 채우므로 여기 좌표는 뜻이 없다. }
  FList := AddControl<TListView>('lvKeymapCommands', '', 0, 0, 0, 0);
  FList.HeaderSort := False;
  // 표는 탭 바탕 위에 바로 놓인다 — 테두리가 없으면 어디까지가 표인지(스크롤되는 영역) 보이지 않는다.
  FList.Border.Visible := True;
  FList.OnSelect := DoListSelect;
  { 주의: 열 폭은 96DPI 논리값이다 — TListView 가 그릴 때 스스로 올린다. 실제 폭은 Relayout. }
  FList.Columns.Add(SRes(@SKmColCmd));
  FList.Columns.Add(SRes(@SKmColKeys));
  { 주의: 분류는 열이 아니라 <b>묶음 머리 줄</b>이다 — 좁은 탭에서 세 열이면 명령 이름이 잘린다.
    TListView 는 묶을 값을 열에서 읽으므로 폭 0 의 열을 맨 끝에 둔다. }
  FList.Columns.Add('', 0);
  FList.GroupColumn := COL_GROUP;

  FCapture := AddControl<TKeyCaptureEdit>('kceKeymapShortcut', '', 0, 0, 0, ROW_H);
  FCapture.PromptText := SRes(@SKmPrompt);
  FCapture.OnChange := DoCaptureChange;

  FBtnClear := AddControl<TButton>('btnKeymapNoShortcut', SRes(@SKmClear), 0, 0, 0, ROW_H);
  FBtnClear.OnClick := DoClearClick;

  FBtnReset := AddControl<TButton>('btnKeymapReset', SRes(@SKmReset), 0, 0, 0, ROW_H);
  FBtnReset.OnClick := DoResetClick;

  FConflict := AddControl<TLabel>('lblKeymapConflict', '', 0, 0, 0, CONFLICT_H);
  FConflict.AutoSize := False;
  FConflict.Font.Color := Theme('status.danger');
end;

destructor TEditorKeymapEditor.Destroy;
begin
  { 주의: 자식은 inherited 에서 해제된다 — 그때 오는 선택·변경 통지가 이미 해제한 표를 읽지 않게
    먼저 끊는다. }
  if Assigned(FList) then
  begin
    FList.OnSelect := nil;
  end;

  if Assigned(FCapture) then
  begin
    FCapture.OnChange := nil;
  end;

  FreeAndNil(FRowIds);
  FreeAndNil(FScratch);
  FreeAndNil(FLocal);

  inherited;
end;

procedure TEditorKeymapEditor.ApplyOverridesTo(AKeyCommands: TTextEditorKeyCommands);
begin
  if not Assigned(AKeyCommands) then
  begin
    Exit;
  end;

  for var LPair in FLocal do
  begin
    var LKey: Word := 0;
    var LShift: TShiftState := [];
    var LKey2: Word := 0;
    var LShift2: TShiftState := [];

    var LOff := SameText(LPair.Value, KEYMAP_NONE);

    if not LOff and not EditorParseShortcut(LPair.Value, LKey, LShift, LKey2, LShift2) then
    begin
      Continue;
    end;

    var LIndex := AKeyCommands.FindCommand(LPair.Key);

    while LIndex >= 0 do
    begin
      AKeyCommands.Delete(LIndex);

      LIndex := AKeyCommands.FindCommand(LPair.Key);
    end;

    if LOff then
    begin
      Continue;
    end;

    var LItem := AKeyCommands.NewItem;
    LItem.Command := LPair.Key;
    LItem.Key := LKey;
    LItem.ShiftState := LShift;
    LItem.SecondaryKey := LKey2;
    LItem.SecondaryShiftState := LShift2;
  end;
end;

procedure TEditorKeymapEditor.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  inherited;

  { 자기 크기가 먼저 바뀌어 Resize 가 옛 배율로 돌 수 있다 — 배율이 확정된 뒤 다시 놓는다. }
  Relayout;
end;

procedure TEditorKeymapEditor.CommitOverrides;
begin
  EditorKeymapClearOverrides;

  for var LPair in FLocal do
  begin
    EditorKeymapSetOverride(LPair.Key, LPair.Value);
  end;
end;

procedure TEditorKeymapEditor.CreateWnd;
begin
  inherited;

  Relayout;
end;

procedure TEditorKeymapEditor.DoCaptureChange(ASender: TObject);
begin
  var LId := SelectedId;

  if LId < 0 then
  begin
    Exit;
  end;

  var LText := FCapture.Shortcut;

  { 주의: <b>먼저 재정의를 떼고 그 배치가 주는 값을 본다.</b> 그것과 같아졌으면 재정의를 두지
    않는다 — 그래야 「사용자」 표가 사라지고, 나중에 배치를 바꿨을 때 그 명령이 <b>새 배치를
    따라간다</b>. 같은 글자를 재정의로 남겨 두면 그 자리만 옛 배치에 붙박인다. }
  FLocal.Remove(LId);
  Rebuild;

  if not SameText(ShortcutOf(LId), LText) then
  begin
    { 입력 칸이 비었다는 것은 <b>떼어 내라</b>는 뜻이다. 빈 글자로 담으면 「재정의 지우기」와
      같아져 배치의 글쇠가 되살아난다(EditorKeymapSetOverride 의 규약). }
    if LText = '' then
    begin
      FLocal.AddOrSetValue(LId, KEYMAP_NONE);
    end
    else
    begin
      FLocal.AddOrSetValue(LId, LText);
    end;
  end;

  Reload;
  DoChange;
end;

procedure TEditorKeymapEditor.DoChange;
begin
  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;
end;

procedure TEditorKeymapEditor.DoClearClick(ASender: TObject);
begin
  var LId := SelectedId;

  if LId < 0 then
  begin
    Exit;
  end;

  FLocal.AddOrSetValue(LId, KEYMAP_NONE);

  Reload;
  DoChange;
end;

procedure TEditorKeymapEditor.DoListSelect(ASender: TObject);
begin
  if FFilling then
  begin
    Exit;
  end;

  SyncCapture;
end;

procedure TEditorKeymapEditor.DoResetClick(ASender: TObject);
begin
  FLocal.Clear;

  Reload;
  DoChange;
end;

function TEditorKeymapEditor.GetOverrides: TArray<TPair<Integer, string>>;
begin
  Result := FLocal.ToArray;
end;

procedure TEditorKeymapEditor.LoadOverrides;
begin
  FLocal.Clear;

  for var LInfo in EditorCommandCatalog do
  begin
    var LText := EditorKeymapOverride(LInfo.Id);

    if LText <> '' then
    begin
      FLocal.AddOrSetValue(LInfo.Id, LText);
    end;
  end;

  Reload;
end;

procedure TEditorKeymapEditor.Rebuild;
begin
  EditorKeymapApply(FScratch, FKeymapName, False);
  ApplyOverridesTo(FScratch);
end;

procedure TEditorKeymapEditor.Relayout;
begin
  { 주의: 핸들이 생기기 전에는 배치하지 않는다 — <c>TListView</c> 는 크기를 받는 순간 핸들을
    요구해, 부모 창이 아직 없는 생성 직후에 부르면 「has no parent window」 로 죽는다(실측).
    핸들이 생길 때 <c>CreateWnd</c> 가 한 번 부르고, 그 뒤로는 <c>Resize</c> 가 부른다.
    조상 생성자가 크기를 정할 때도 불리므로 자식이 있는지부터 본다. }
  if not Assigned(FConflict) or not HandleAllocated then
  begin
    Exit;
  end;

  var LW := ClientWidth;
  var LRowH := Sc(ROW_H);
  var LGap := Sc(GAP);
  // 주의: 겹침 안내 줄은 안내가 있을 때만 자리를 잡는다 — 늘 비워 두면 단추 줄 아래가 휑하다(사용자 지적 2026-10-13).
  var LConflictShown := FConflict.Caption <> '';
  var LConflictH := 0;

  if LConflictShown then
  begin
    LConflictH := Sc(CONFLICT_GAP) + Sc(CONFLICT_H);
  end;

  FConflict.Visible := LConflictShown;

  var LListH := System.Math.Max(Sc(LIST_MIN_H), ClientHeight - LRowH - LGap - LConflictH);

  FList.SetBounds(0, 0, LW, LListH);

  { 주의: 두 열이 표 폭을 나눈다 — 고정폭이면 좁은 탭에서 단축키 열이 오른쪽 밖으로 밀려난다.
    세로 스크롤바 띠만큼은 비워 둔다(넘치면 가로 스크롤바가 생긴다). }
  var LAvail := MulDiv(System.Math.Max(0, LW - TScrollBarRenderer.BarThickness(CurrentPPI)), 96, CurrentPPI);
  var LKeys := EnsureRange(LAvail * KEYS_RATIO div 100, KEYS_MIN_W, KEYS_MAX_W);

  FList.Columns[0].Width := System.Math.Max(0, LAvail - LKeys);
  FList.Columns[1].Width := LKeys;

  var LY := LListH + LGap;
  var LResetW := FBtnReset.PreferredWidth;
  var LClearW := FBtnClear.PreferredWidth;
  var LResetX := LW - LResetW;
  var LClearX := LResetX - LGap - LClearW;

  FBtnReset.SetBounds(LResetX, LY, LResetW, LRowH);
  FBtnClear.SetBounds(LClearX, LY, LClearW, LRowH);
  { 주의: 입력 칸이 남은 폭을 가진다 — 최소 폭을 고집하면 좁은 탭에서 단추 밑으로 파고든다(실측). }
  FCapture.SetBounds(0, LY, System.Math.Max(0, LClearX - LGap), LRowH);

  { 겹침 안내는 그 줄 <b>아래</b>다 — 옆에 두면 단추가 밀려 줄이 폭을 넘는다. }
  FConflict.SetBounds(0, LY + LRowH + Sc(CONFLICT_GAP), LW, Sc(CONFLICT_H));
end;

procedure TEditorKeymapEditor.Reload;
begin
  var LKeepId := SelectedId;

  Rebuild;

  FFilling := True;
  FList.BeginUpdate;
  try
    FList.ClearItems;
    FRowIds.Clear;

    { 주의: 사전은 이미 묶음 차례다 — 묶음 머리 줄은 「연달아 같은 값」만 한 묶음으로 친다. }
    for var LInfo in EditorCommandCatalog do
    begin
      var LKeys := ShortcutOf(LInfo.Id);

      if FLocal.ContainsKey(LInfo.Id) then
      begin
        if LKeys = '' then
        begin
          LKeys := SRes(@SKmUserMark);
        end
        else
        begin
          LKeys := Format(SRes(@SKmUserKeys), [LKeys]);
        end;
      end;

      var LRow := FList.AddItem(LInfo.Caption);
      LRow.SubItems.Add(LKeys);
      LRow.SubItems.Add(LInfo.Category);

      FRowIds.Add(LInfo.Id);
    end;
  finally
    FList.EndUpdate;
  end;

  try
    { 고쳐 놓고 자리를 잃으면 이어서 고칠 수가 없다 — 같은 줄로 돌아간다. }
    var LIndex := FRowIds.IndexOf(LKeepId);

    if LIndex >= 0 then
    begin
      FList.SelectedIndex := LIndex;
    end;
  finally
    FFilling := False;
  end;

  SyncCapture;
end;

procedure TEditorKeymapEditor.Resize;
begin
  inherited;

  Relayout;
end;

function TEditorKeymapEditor.SelectedId: Integer;
begin
  Result := -1;

  var LIndex := FList.SelectedIndex;

  if (LIndex >= 0) and (LIndex < FRowIds.Count) then
  begin
    Result := FRowIds[LIndex];
  end;
end;

procedure TEditorKeymapEditor.SetKeymapName(const AValue: string);
begin
  FKeymapName := AValue;

  Reload;
end;

function TEditorKeymapEditor.ShortcutOf(AId: Integer): string;
begin
  Result := '';

  var LIndex := FScratch.FindCommand(AId);

  if LIndex < 0 then
  begin
    Exit;
  end;

  var LItem := FScratch[LIndex];

  Result := EditorShortcutText(LItem.Key, LItem.ShiftState,
    LItem.SecondaryKey, LItem.SecondaryShiftState);
end;

procedure TEditorKeymapEditor.SyncCapture;
begin
  var LId := SelectedId;

  { 주의: 입력 칸을 코드로 채울 때는 <c>OnChange</c> 를 잠깐 뗀다 — 안 그러면 「고른 줄의 값을
    그 줄에 다시 쓰는」 통지가 돌아 재정의가 저절로 생긴다. }
  FCapture.OnChange := nil;
  try
    if LId >= 0 then
    begin
      FCapture.Shortcut := ShortcutOf(LId);
    end
    else
    begin
      FCapture.Shortcut := '';
    end;
  finally
    FCapture.OnChange := DoCaptureChange;
  end;

  UpdateConflict;
end;

function TEditorKeymapEditor.ConflictText: string;
begin
  Result := '';

  var LId := SelectedId;

  if LId < 0 then
  begin
    Exit;
  end;

  var LKeys := ShortcutOf(LId);

  if LKeys = '' then
  begin
    Exit;
  end;

  { 주의: <b>막지 않고 알린다.</b> 겹침을 막으면 「A 를 B 로, B 를 A 로」 맞바꾸기가 중간
    단계에서 걸린다 — 무엇을 버릴지는 사용자가 정할 일이다. }
  for var LInfo in EditorCommandCatalog do
  begin
    if LInfo.Id = LId then
    begin
      Continue;
    end;

    if SameText(ShortcutOf(LInfo.Id), LKeys) then
    begin
      Exit(Format(SRes(@SKmConflict), [LInfo.Caption]));
    end;
  end;
end;

procedure TEditorKeymapEditor.UpdateConflict;
begin
  var LText := ConflictText;
  var LWasShown := FConflict.Caption <> '';

  FConflict.Caption := LText;

  // 안내가 생기거나 사라질 때만 다시 놓는다 — 그 줄 자리는 안내가 있을 때만 잡는다(아래 여백이 늘 비지 않게).
  if LWasShown <> (LText <> '') then
  begin
    Relayout;
  end;
end;

{$ENDREGION}

var
  KeymapEditorResStrings: array[0..7] of TResStringItem;

initialization
  KeymapEditorResStrings[0].Res := @SKmColCmd; KeymapEditorResStrings[0].Name := 'SKmColCmd';
  KeymapEditorResStrings[1].Res := @SKmColKeys; KeymapEditorResStrings[1].Name := 'SKmColKeys';
  KeymapEditorResStrings[2].Res := @SKmUserMark; KeymapEditorResStrings[2].Name := 'SKmUserMark';
  KeymapEditorResStrings[3].Res := @SKmUserKeys; KeymapEditorResStrings[3].Name := 'SKmUserKeys';
  KeymapEditorResStrings[4].Res := @SKmPrompt; KeymapEditorResStrings[4].Name := 'SKmPrompt';
  KeymapEditorResStrings[5].Res := @SKmClear; KeymapEditorResStrings[5].Name := 'SKmClear';
  KeymapEditorResStrings[6].Res := @SKmReset; KeymapEditorResStrings[6].Name := 'SKmReset';
  KeymapEditorResStrings[7].Res := @SKmConflict; KeymapEditorResStrings[7].Name := 'SKmConflict';
  RegisterLangStrings('Vcl.TextEditor.KeymapEditor', KeymapEditorResStrings);

finalization
  UnregisterLangStrings(KeymapEditorResStrings);

end.
