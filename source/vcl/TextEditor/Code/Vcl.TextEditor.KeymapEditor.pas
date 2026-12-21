{ TextEditor.SCKeymapEditor — 편집기 단축키를 명령별로 고치는 표(재사용 컨트롤).

  주의: <b>창이 아니라 컨트롤이다.</b> 설정 창의 한 탭 안에 그대로 들어가도록(Visual Studio·
  JetBrains 방식) 대화상자에서 떼어 냈다. 대화상자(<c>TEditorKeymapDialog</c>)는 이것을 담기만
  한다.

  주의: <b>지금 먹는 글쇠를 <u>실제 표에서</u> 읽는다.</b> 「배치 + 사용자 재정의를 합치면 무엇이
  이기는가」를 따로 계산하면 그 셈이 실제 적용과 어긋나는 날이 온다(그리고 화면에는 맞게 보여
  아무도 못 찾는다). 그래서 <b>임시 글쇠 표</b>에 실제와 똑같이 얹어 보고 그 표를 읽는다.

  주의: <b>바꾼 것은 <u>안에만</u> 든다.</b> 전역 재정의에 얹는 시점(<c>CommitOverrides</c>)은 부른 쪽이
  정한다 — 설정 창이면 「확인」, 대화상자면 그 창의 확인이다. }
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
  /// <summary>편집기 단축키를 명령별로 고치는 표 — 묶음 머리 줄 아래 「명령 | 단축키」 두 열과,
  ///   그 아래 한 줄의 단축키 입력 칸·「단축키 없음」·「이 배치의 기본값으로」 단추.</summary>
  TEditorKeymapEditor = class(TPanel)
  private
    FBtnClear: TButton;
    FBtnReset: TButton;
    FCapture: TKeyCaptureEdit;
    FConflict: TLabel;
    { 목록을 다시 채우는 중 — 그때 온 선택 통지로 입력 칸을 건드리지 않는다. }
    FFilling: Boolean;
    FKeymapName: string;
    FList: TListView;
    FLocal: TDictionary<Integer, string>;
    { 목록 항목 → 명령 값. 묶음 머리 줄은 항목이 아니므로 항목 인덱스와 1:1 이다. }
    FRowIds: TList<Integer>;
    FScratch: TTextEditorKeyCommands;

    FOnChange: TNotifyEvent;
    procedure DoCaptureChange(ASender: TObject);
    /// <summary>고른 명령의 단축키가 다른 명령과 겹치면 그 안내 글. 없으면 빈 글.</summary>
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
    /// <summary>사용자가 표에서 단축키를 바꾼 뒤 불린다. <see cref="OnChange"/> 를 부른다.</summary>
    procedure DoChange; virtual;
    procedure Resize; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>안에 든 재정의를 글쇠 표에 덮어 얹는다 — 전역은 건드리지 않는다.</summary>
    /// <param name="AKeyCommands">배치가 이미 얹힌 표(<c>SCEditorKeymapApply(…, False)</c> 뒤).
    ///   <c>nil</c> 이면 아무 일도 하지 않는다.</param>
    /// <remarks>주의: 확인 전에 「이 재정의로 얹으면 무엇과 겹치는가」를 잴 때 쓴다 —
    ///   전역에 얹어 보고 재면 취소할 때 되돌릴 일이 생긴다.</remarks>
    procedure ApplyOverridesTo(AKeyCommands: TTextEditorKeyCommands);
    /// <summary>안에 든 재정의로 <b>전역 재정의를 통째로 바꾼다</b>(<c>SCEditorKeymapSetOverride</c>).</summary>
    /// <remarks>주의: 편집기에 얹는 것(<c>SCEditorKeymapApply</c>)과 저장(<c>SCEditorKeymapOverrideText</c>)은
    ///   부른 쪽의 몫이다. 부르지 않으면 표에서 바꾼 것은 버려진다.</remarks>
    procedure CommitOverrides;
    /// <summary>전역에 실려 있는 재정의를 읽어 와 표를 다시 그린다 — 안에서 바꾼 것은 버린다.</summary>
    /// <remarks><see cref="OnChange"/> 는 부르지 않는다(사용자가 바꾼 것이 아니다).</remarks>
    procedure LoadOverrides;

    /// <summary>표가 기준으로 삼는 배치 이름. 바꾸면 그 배치로 곧바로 다시 그린다.</summary>
    /// <remarks>빈 이름은 <c>SCEditorKeymapApply</c> 가 기본 배치로 읽는다.
    ///   주의: 재정의는 배치와 무관하게 남는다 — 배치를 바꿔도 사용자가 바꾼 명령은 그대로다.</remarks>
    property KeymapName: string read FKeymapName write SetKeymapName;
    /// <summary>안에 든 재정의(명령 값 → 단축키 글자, <c>KEYMAP_NONE</c> 은 「단축키 없음」).</summary>
    property Overrides: TArray<TPair<Integer, string>> read GetOverrides;

    /// <summary>사용자가 표에서 단축키를 바꿨을 때(입력·「단축키 없음」·「이 배치의 기본값으로」).</summary>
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

    if not LOff and not SCEditorParseShortcut(LPair.Value, LKey, LShift, LKey2, LShift2) then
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
  SCEditorKeymapClearOverrides;

  for var LPair in FLocal do
  begin
    SCEditorKeymapSetOverride(LPair.Key, LPair.Value);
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
      같아져 배치의 글쇠가 되살아난다(SCEditorKeymapSetOverride 의 규약). }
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

  for var LInfo in SCEditorCommandCatalog do
  begin
    var LText := SCEditorKeymapOverride(LInfo.Id);

    if LText <> '' then
    begin
      FLocal.AddOrSetValue(LInfo.Id, LText);
    end;
  end;

  Reload;
end;

procedure TEditorKeymapEditor.Rebuild;
begin
  SCEditorKeymapApply(FScratch, FKeymapName, False);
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
    for var LInfo in SCEditorCommandCatalog do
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

  Result := SCEditorShortcutText(LItem.Key, LItem.ShiftState,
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
  for var LInfo in SCEditorCommandCatalog do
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
  SCRegisterResStrings('Vcl.TextEditor.KeymapEditor', KeymapEditorResStrings);

finalization
  SCUnregisterResStrings(KeymapEditorResStrings);

end.
