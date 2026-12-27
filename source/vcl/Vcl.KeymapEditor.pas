/// <summary>
///   단축키 편집 대화상자 — 등록된 명령의 단축키를 사용자가 바꾸고, 바꾼 것이 다음
///   실행에도 살아 있게 한다.
/// </summary>
/// <remarks>
///   <para>주의: <b>재료는 전부 이미 있었다.</b> 명령 사전(<c>TCommandManager</c>)·키맵 전환
///   (<c>ApplyKeymap</c>)·설정 저장(<c>keybindings</c> 섹션)·단축키 입력 컨트롤
///   (<c>TKeyCaptureEdit</c>)이 각각 따로 있었고, 그것을 한 화면으로 잇는 자리만
///   비어 있었다.</para>
///
///   <para>주의: <b>충돌을 막지 않고 보여 준다.</b> 같은 키를 둘이 물면 조용히 하나만 먹는데,
///   무엇을 버릴지는 사용자가 정할 일이다 — 편집 중에 빨간 글씨로 알리고 저장은 허용한다.</para>
/// </remarks>
unit Vcl.KeymapEditor;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.Generics.Collections,
  Winapi.Windows,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Buttons,
  Vcl.CommandManager,
  Vcl.Edit,
  Vcl.Forms,
  Vcl.KeyCaptureEdit,
  Vcl.Labels,
  System.Lang,
  Vcl.ListView,
  Vcl.Panel,
  Vcl.Themes,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>단축키 편집 대화상자.</summary>
  TKeymapEditorDialog = class(TReadyDialog)
  private
    FList: TListView;
    FSearch: TEdit;
    FCapture: TKeyCaptureEdit;
    FLblConflict: TLabel;
    FBtnClear: TButton;
    FBtnResetAll: TButton;
    FBtnClose: TButton;
    FManager: TCommandManager;

    { 목록 줄 → 명령 이름. 표시 순서와 1:1 이라 인덱스로 되짚는다. }
    FRowNames: TStringList;

    procedure ReloadList;
    function  SelectedCommand: TCommand;
    procedure UpdateConflict;
    procedure DoSearchChange(ASender: TObject);
    procedure DoListSelect(ASender: TObject);
    procedure DoCaptureChange(ASender: TObject);
    procedure DoClear(ASender: TObject);
    procedure DoResetAll(ASender: TObject);
    procedure CloseClick(ASender: TObject);
  protected
    procedure CreateControls; override;
  public
    /// <summary>단축키 편집 창을 만들고, 명령 매니저가 주어지지 않으면 전역 인스턴스를 사용한다.</summary>
    constructor CreateEditor(AOwner: TComponent; AManager: TCommandManager); reintroduce;
    destructor Destroy; override;

    /// <summary>단축키 편집 창을 띄운다.</summary>
    /// <remarks>
    ///   바꾼 즉시 적용·저장되므로 '확인/취소' 가 없다 — 되돌리려면 창 안의
    ///   <b>기본값으로</b> 단추를 쓴다.
    /// </remarks>
    /// <param name="AOwner">소유 폼. <c>nil</c> 이면 <c>Application</c>.</param>
    /// <param name="AManager">편집할 명령 매니저. <c>nil</c> 이면 전역 인스턴스.</param>
    class procedure Execute(AOwner: TComponent; AManager: TCommandManager = nil); static;
  end;

implementation

{$REGION 'uses'}
uses
  System.StrUtils;
{$ENDREGION}

const
  DLG_W = 620;
  DLG_H = 480;
  MARGIN = 12;
  ROW_H = 28;

resourcestring
  SKeymapTitle       = '단축키';
  SKeymapSearchHint  = '명령 이름이나 설명으로 찾기';
  SKeymapColCategory = '분류';
  SKeymapColCommand  = '명령';
  SKeymapColShortcut = '단축키';
  SKeymapColSource   = '';
  SKeymapUserMark    = '사용자';
  SKeymapCapturePrompt = '새 단축키를 누르세요';
  SKeymapClear       = '단축키 없음';
  SKeymapResetAll    = '모두 기본값으로';
  SKeymapClose       = '닫기';
  SKeymapConflictFmt = '이 키는 이미 "%s" 에 걸려 있습니다';

{$REGION 'TKeymapEditorDialog'}

constructor TKeymapEditorDialog.CreateEditor(AOwner: TComponent; AManager: TCommandManager);
begin
  // 주의: .dfm 이 없는 폼이다 — Create 는 폼 리소스를 찾다 EResNotFound 로 죽는다.
  inherited CreateNew(AOwner);

  FManager := AManager;
  if not Assigned(FManager) then
  begin
    FManager := TCommandManager.Instance;
  end;

  FRowNames := TStringList.Create;

  Caption := SRes(@SKeymapTitle);
  ClientWidth := Sc(DLG_W);
  ClientHeight := Sc(DLG_H);
end;

destructor TKeymapEditorDialog.Destroy;
begin
  FRowNames.Free;

  inherited Destroy;
end;

{ 화면에 보일 키 — 「단축키 없음」('none')은 빈칸이다. }
function ShownKey(const AShortcut: string): string;
begin
  if SameText(AShortcut, 'none') then
  begin
    Result := '';
  end
  else
  begin
    Result := AShortcut;
  end;
end;

procedure TKeymapEditorDialog.CreateControls;
begin
  FSearch := TEdit.Create(Self);
  FSearch.Parent := Self;          // Parent 먼저 — 핸들이 필요한 설정이 뒤따른다
  FSearch.SetBounds(Sc(MARGIN), Sc(MARGIN), Sc(DLG_W) - Sc(MARGIN) * 2, Sc(26));
  FSearch.Anchors := [akLeft, akTop, akRight];
  FSearch.TextHint := SRes(@SKeymapSearchHint);
  FSearch.SearchIcon := True;
  FSearch.OnChange := DoSearchChange;

  FList := TListView.Create(Self);
  FList.Parent := Self;
  FList.SetBounds(Sc(MARGIN), Sc(MARGIN) + Sc(34), Sc(DLG_W) - Sc(MARGIN) * 2, Sc(DLG_H) - Sc(MARGIN) * 2 - Sc(34) - Sc(80));
  FList.Anchors := [akLeft, akTop, akRight, akBottom];
  FList.OnSelect := DoListSelect;

  { 첫 컬럼은 Caption, 나머지는 SubItems[0..] 에 대응한다. }
  FList.Columns.Add.Caption := SRes(@SKeymapColCategory);
  FList.Columns[0].Width := 110;
  FList.Columns.Add.Caption := SRes(@SKeymapColCommand);
  FList.Columns[1].Width := 260;
  FList.Columns.Add.Caption := SRes(@SKeymapColShortcut);
  FList.Columns[2].Width := 140;
  FList.Columns.Add.Caption := SKeymapColSource;
  FList.Columns[3].Width := 60;

  var LBottom := Sc(DLG_H) - Sc(MARGIN) - Sc(62);

  FCapture := TKeyCaptureEdit.Create(Self);
  FCapture.Parent := Self;
  FCapture.SetBounds(Sc(MARGIN), LBottom, Sc(200), Sc(26));
  FCapture.Anchors := [akLeft, akBottom];
  FCapture.PromptText := SRes(@SKeymapCapturePrompt);
  FCapture.OnChange := DoCaptureChange;

  FLblConflict := TLabel.Create(Self);
  FLblConflict.Parent := Self;
  FLblConflict.SetBounds(Sc(MARGIN) + Sc(210), LBottom + Sc(4), Sc(DLG_W) - Sc(MARGIN) * 2 - Sc(210), Sc(20));
  FLblConflict.Anchors := [akLeft, akBottom, akRight];
  FLblConflict.Font.Color := Theme('status.danger');
  FLblConflict.Caption := '';

  FBtnClear := TButton.Create(Self);
  FBtnClear.Parent := Self;
  FBtnClear.Caption := SRes(@SKeymapClear);
  FBtnClear.SetBounds(Sc(MARGIN), LBottom + Sc(34), FBtnClear.PreferredWidth, Sc(28));
  FBtnClear.Anchors := [akLeft, akBottom];
  FBtnClear.OnClick := DoClear;

  FBtnResetAll := TButton.Create(Self);
  FBtnResetAll.Parent := Self;
  FBtnResetAll.Caption := SRes(@SKeymapResetAll);
  FBtnResetAll.SetBounds(FBtnClear.Left + FBtnClear.Width + Sc(8), LBottom + Sc(34),
    FBtnResetAll.PreferredWidth, Sc(28));
  FBtnResetAll.Anchors := [akLeft, akBottom];
  FBtnResetAll.OnClick := DoResetAll;

  FBtnClose := TButton.Create(Self);
  FBtnClose.Parent := Self;
  FBtnClose.Caption := SRes(@SKeymapClose);
  FBtnClose.SetBounds(Sc(DLG_W) - Sc(MARGIN) - Sc(90), LBottom + Sc(34), Sc(90), Sc(28));
  FBtnClose.Anchors := [akRight, akBottom];
  FBtnClose.OnClick := CloseClick;

  ReloadList;
end;

procedure TKeymapEditorDialog.ReloadList;
begin
  var LFilter := Trim(FSearch.Text);

  FList.BeginUpdate;
  try
    FList.ClearItems;
    FRowNames.Clear;

    { 매니저는 이름→명령 사전이다. 보기 좋으라고 이름순으로 훑는다. }
    var LNames := TStringList.Create;
    try
      for var LPair in FManager.Items do
      begin
        LNames.Add(LPair.Key);
      end;

      LNames.Sort;

      for var LIdx := 0 to LNames.Count - 1 do
      begin
        var LCmd := FManager.Get(LNames[LIdx]);
        if not Assigned(LCmd) then
        begin
          Continue;
        end;

        { 이름·캡션·분류 어디에 걸려도 걸린다 — 사용자가 무엇으로 기억하는지 모른다. }
        if (LFilter <> '') and
           not ContainsText(LCmd.Name, LFilter) and
           not ContainsText(LCmd.Caption, LFilter) and
           not ContainsText(LCmd.Category, LFilter) then
        begin
          Continue;
        end;

        var LCaption := LCmd.Caption;
        if LCaption = '' then
        begin
          LCaption := LCmd.Name;
        end;

        var LSource := '';
        if FManager.IsUserShortcut(LCmd.Name) then
        begin
          LSource := SRes(@SKeymapUserMark);
        end;

        var LItem := FList.AddItem(LCmd.Category);
        LItem.SubItems.Add(LCaption);
        LItem.SubItems.Add(ShownKey(LCmd.Shortcut));
        LItem.SubItems.Add(LSource);

        FRowNames.Add(LCmd.Name);
      end;
    finally
      LNames.Free;
    end;
  finally
    FList.EndUpdate;
  end;

  UpdateConflict;
end;

function TKeymapEditorDialog.SelectedCommand: TCommand;
begin
  Result := nil;

  var LIndex := FList.SelectedIndex;
  if (LIndex < 0) or (LIndex >= FRowNames.Count) then
  begin
    Exit;
  end;

  Result := FManager.Get(FRowNames[LIndex]);
end;

procedure TKeymapEditorDialog.UpdateConflict;
begin
  FLblConflict.Caption := '';

  var LCmd := SelectedCommand;
  if not Assigned(LCmd) or (ShownKey(LCmd.Shortcut) = '') then
  begin
    Exit;
  end;

  { 같은 키를 문 다른 명령을 찾는다 — 자기 자신은 뺀다. }
  for var LPair in FManager.Items do
  begin
    var LOther := LPair.Value;
    if not Assigned(LOther) or (LOther = LCmd) then
    begin
      Continue;
    end;

    { 주의: 「단축키 없음」('none')끼리는 충돌이 아니다 — 문자 그대로 비교하면 없음을 고른 명령끼리 서로 충돌로 떴다. }
    if (ShownKey(LOther.Shortcut) <> '') and SameText(LOther.Shortcut, LCmd.Shortcut) then
    begin
      var LName := LOther.Caption;
      if LName = '' then
      begin
        LName := LOther.Name;
      end;

      FLblConflict.Caption := Format(SRes(@SKeymapConflictFmt), [LName]);
      Exit;
    end;
  end;
end;

procedure TKeymapEditorDialog.DoSearchChange(ASender: TObject);
begin
  ReloadList;
end;

procedure TKeymapEditorDialog.DoListSelect(ASender: TObject);
begin
  var LCmd := SelectedCommand;
  if Assigned(LCmd) then
  begin
    FCapture.Shortcut := ShownKey(LCmd.Shortcut);
  end
  else
  begin
    FCapture.Shortcut := '';
  end;

  UpdateConflict;
end;

procedure TKeymapEditorDialog.DoCaptureChange(ASender: TObject);
begin
  var LCmd := SelectedCommand;
  if not Assigned(LCmd) or SameText(FCapture.Shortcut, ShownKey(LCmd.Shortcut)) then
  begin
    Exit;
  end;

  { 주의: 캡처 칸을 비운 것(Backspace·×)은 「단축키 없음」이다 — 빈 값을 그대로 넘기면 재정의 해제라 기본 키로 돌아가,
    칸은 비어 보이는데 명령은 기본 키에 걸린 채 「사용자」 표시가 붙었다. }
  var LKey := FCapture.Shortcut;
  if LKey = '' then
  begin
    LKey := 'none';
  end;

  FManager.SetUserShortcut(LCmd.Name, LKey);

  { 그 줄만 고친다 — 전체를 다시 만들면 고른 자리와 스크롤이 튄다. }
  var LIndex := FList.SelectedIndex;
  if (LIndex >= 0) and (LIndex < FList.Items.Count) then
  begin
    var LItem := FList.Items[LIndex];
    if LItem.SubItems.Count >= 3 then
    begin
      LItem.SubItems[1] := ShownKey(LCmd.Shortcut);
      LItem.SubItems[2] := SRes(@SKeymapUserMark);
    end;

    FList.Invalidate;
  end;

  UpdateConflict;
end;

procedure TKeymapEditorDialog.DoClear(ASender: TObject);
begin
  var LCmd := SelectedCommand;
  if not Assigned(LCmd) then
  begin
    Exit;
  end;

  { '단축키 없음' 은 재정의 해제와 다르다 — 'none' 을 넣어 기본값으로 돌아가지 않게 한다. }
  FManager.SetUserShortcut(LCmd.Name, 'none');
  FCapture.Shortcut := '';

  ReloadList;
end;

procedure TKeymapEditorDialog.DoResetAll(ASender: TObject);
begin
  FManager.ResetUserShortcuts;
  FCapture.Shortcut := '';

  ReloadList;
end;

procedure TKeymapEditorDialog.CloseClick(ASender: TObject);
begin
  ModalResult := mrOk;
end;

class procedure TKeymapEditorDialog.Execute(AOwner: TComponent; AManager: TCommandManager);
begin
  var LOwner := AOwner;
  if not Assigned(LOwner) then
  begin
    LOwner := Application;
  end;

  var LDlg := TKeymapEditorDialog.CreateEditor(LOwner, AManager);
  try
    LDlg.ShowModal;
  finally
    LDlg.Free;
  end;
end;

{$ENDREGION}

end.
