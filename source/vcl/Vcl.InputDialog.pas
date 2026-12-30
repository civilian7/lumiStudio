/// <summary>
///   Theme-aware input dialog. Replaces VCL InputQuery.
/// </summary>
unit Vcl.InputDialog;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.UITypes,
  System.Classes,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Controls,
  Vcl.Labels,
  Vcl.Edit,
  Vcl.Memo,
  Vcl.ScrollController,
  Vcl.DialogFooter,
  Vcl.Forms,
  Vcl.Panel,
  Vcl.Themes;
{$ENDREGION}

type
  /// <summary>
  ///   Theme-aware input dialog
  /// </summary>
  TInputDialog = class(TReadyDialog)
  private
    FEdit: TEdit;
    FMemo: TMemo;
    FMultiline: Boolean;
    FLblPrompt: TLabel;
    FPanelBody: TPanel;
    FFooter: TDialogFooter;

    FDefault: string;
    FPrompt: string;

    class function ExecuteInternal(const ATitle, APrompt: string; var AValue: string;
      AMultiline: Boolean): Boolean; static;
    procedure DoEditKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure DoFooterClick(AButton: TDialogButton);
  protected
    procedure CreateControls; override;
    procedure DoStartUp; override;
    procedure InitializeNewForm; override;
  public
    /// <summary>Creates a dialog for single-line or multi-line input with the given title, prompt and initial value.</summary>
    constructor CreateFor(const ATitle, APrompt, ADefault: string;
      AMultiline: Boolean); reintroduce;

    /// <summary>
    ///   Shows the input dialog.
    /// </summary>
    /// <param name="ATitle">
    ///   Dialog title
    /// </param>
    /// <param name="APrompt">
    ///   Input field label
    /// </param>
    /// <param name="AValue">
    ///   Initial value (in/out)
    /// </param>
    /// <returns>
    ///   True=OK, False=Cancel
    /// </returns>
    class function Execute(const ATitle, APrompt: string; var AValue: string): Boolean;

    /// <summary>Shows a multi-line input dialog.</summary>
    /// <param name="ATitle">Dialog title.</param>
    /// <param name="APrompt">Input field label.</param>
    /// <param name="AValue">Initial value (in/out). Updated only on OK.</param>
    /// <returns>True=OK, False=Cancel.</returns>
    /// <remarks>
    ///   Warning: unlike the single-line version, <c>Enter</c> is a line break — confirm with <c>Ctrl+Enter</c>
    ///   or the OK button. A window that claims to take several lines but closes on Enter cannot take a second line.
    /// </remarks>
    class function ExecuteMulti(const ATitle, APrompt: string; var AValue: string): Boolean;
  end;

/// <summary>
///   Themed single-line input function used like VCL InputQuery.
///   On OK writes the input into AValue and returns True; on Cancel/ESC returns False without changing AValue.
/// </summary>
/// <param name="ACaption">
///   Dialog caption (a string already translated by the caller)
/// </param>
/// <param name="APrompt">
///   Prompt label shown above the input field
/// </param>
/// <param name="AValue">
///   Initial value and result (in/out). Updated only on OK.
/// </param>
/// <returns>
///   True if the user presses OK, False on Cancel/ESC
/// </returns>
function InputQuery(const ACaption, APrompt: string; var AValue: string): Boolean;

/// <summary>
///   Themed single-line input function used like VCL InputBox.
///   On OK returns the entered string; on Cancel/ESC returns ADefault as is.
/// </summary>
/// <param name="ACaption">
///   Dialog caption (a string already translated by the caller)
/// </param>
/// <param name="APrompt">
///   Prompt label shown above the input field
/// </param>
/// <param name="ADefault">
///   Initial value, and the default returned on Cancel
/// </param>
/// <returns>
///   The entered string on OK, ADefault on Cancel/ESC
/// </returns>
function InputBox(const ACaption, APrompt, ADefault: string): string;

/// <summary>
///   Themed multi-line input function. Used for values that can be several lines of text, like notes and
///   comments.
/// </summary>
/// <param name="ACaption">Dialog caption (a string already translated by the caller).</param>
/// <param name="APrompt">Prompt label shown above the input field.</param>
/// <param name="AValue">Initial value and result (in/out). Updated only on OK.</param>
/// <returns>True if the user presses OK, False on Cancel/ESC.</returns>
/// <remarks>
///   Warning: confirm is <c>Ctrl+Enter</c> — <c>Enter</c> is used for line breaks.
/// </remarks>
function InputQueryMulti(const ACaption, APrompt: string; var AValue: string): Boolean;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows,
  Vcl.Style,
  Vcl.Color;
{$ENDREGION}

function InputQuery(const ACaption, APrompt: string; var AValue: string): Boolean;
begin
  Result := TInputDialog.Execute(ACaption, APrompt, AValue);
end;

function InputQueryMulti(const ACaption, APrompt: string; var AValue: string): Boolean;
begin
  Result := TInputDialog.ExecuteMulti(ACaption, APrompt, AValue);
end;

function InputBox(const ACaption, APrompt, ADefault: string): string;
begin
  Result := ADefault;
  TInputDialog.Execute(ACaption, APrompt, Result);
end;

{$REGION 'TInputDialog'}
procedure TInputDialog.DoStartUp;
begin
  inherited;

  // 주의: 입력을 받으려고 띄운 창이니 곧바로 칠 수 있어야 한다. <c>TabOrder</c> 는 Tab
  // <b>순서</b>일 뿐 첫 포커스를 정하지 않는다.
  // 주의: <b>DoShow 는 이르다.</b> VCL 은 <c>DoShow</c> 를 부른 <b>뒤에</b> <c>ShowWindow</c>
  // 를 부르므로, 그 시점의 창은 아직 화면에 없다 — 숨은 창에 건 포커스는 OS 가 무시하고,
  // 그런데도 <c>ActiveControl</c> 은 채워져 <c>TDialog.WMStartUp</c> 의 <c>SelectFirst</c>
  // 폴백까지 건너뛴다. 그래서 캐럿이 보이지 않고, 마우스로 찍어야 생겼다.
  // <c>DoStartUp</c> 은 창이 뜬 뒤 도착하는 <c>WM_STARTUP</c> 에서 불린다 — 여기가 그 자리다.
  if Assigned(FMemo) and FMemo.CanFocus then
  begin
    FMemo.SetFocus;
  end
  else
  if Assigned(FEdit) and FEdit.CanFocus then
  begin
    FEdit.SetFocus;
    // 기본값이 통째로 잡혀 있어야 바로 덮어쓸 수 있다 — 포커스가 선택을 지우기도 한다.
    FEdit.SelectAll;
  end;
end;

procedure TInputDialog.InitializeNewForm;
begin
  inherited;

  ContentPadding := 0;
end;

constructor TInputDialog.CreateFor(const ATitle, APrompt, ADefault: string;
  AMultiline: Boolean);
begin
  inherited CreateNew(Application);

  { 주의: CreateControls 보다 먼저 정해야 한다 — 그 안에서 어떤 입력 컨트롤을 만들지 가른다. }
  FMultiline := AMultiline;
  FPrompt := APrompt;
  FDefault := ADefault;

  Caption := ATitle;
  SetTitle(ATitle);
  ApplyFormTheme;
end;

procedure TInputDialog.CreateControls;
begin
  // 주의: 창 크기는 여기서 Sc() 로 준다 — CreateNew 가 끝난 뒤라 CurrentPPI 가 화면 배율로 확정돼
  // 있다. 생성자에서 맨값을 주면 고배율에서 창만 96DPI 크기로 남아 본문이 잘린다.
  Width := Sc(400);
  // 주의: 푸터가 44 로 커진 만큼(36→44) 창도 함께 키운다. 안 그러면 본문만 줄어든다.
  if FMultiline then
  begin
    // 여러 줄은 한 줄판보다 세로가 길어야 쓸모가 있다(대여섯 줄).
    Height := Sc(276);
  end
  else
  begin
    Height := Sc(168);
  end;

  { 푸터 — 주의: <b>바디보다 먼저</b> 만든다. alBottom 이 제 자리를 먼저 떼어 가야 뒤이어
    만드는 alClient 바디가 <b>처음부터 최종 크기</b>를 갖는다. 순서를 뒤집으면 바디가
    나중에 푸터 높이만큼 줄어드는데, 그 안의 컨트롤이 akBottom 으로 묶여 있으면 앵커가
    그 줄어든 만큼 <b>컨트롤 높이에서</b> 빼 간다 — 메모가 짧아지고 아래에 빈 띠가
    남는다.
    주의: 확인/취소를 직접 놓지 않는다. 폭·자리·기본 버튼 지정·탭 순서·밀도 대응은 모두
    <see cref="Vcl.DialogFooter.TDialogFooter"/> 의 몫이다 — 손으로 놓으면 밀도가 바뀌거나
    번역이 길어질 때 이 창만 어긋난다.
    소유자가 TWinControl 이면 생성자가 Parent 까지 잡는다(Vcl.DialogFooter 규약). }
  FFooter := TDialogFooter.Create(ContentPanel, [dbOK, dbCancel]);
  FFooter.OnClick := DoFooterClick;
  { 한 줄 물음은 Enter 가 확인이고, 여러 줄은 칸이 Enter 를 줄바꿈으로 쓴다(확인은 Ctrl+Enter) }

  { 바디 }
  FPanelBody := TPanel.Create(Self);
  FPanelBody.Parent := ContentPanel;
  FPanelBody.Align := alClient;
  var LBodyBg: TColor;
  ResolveStyleColor(ResolvedPartStyle('body').Bg, Theme('bg'), LBodyBg);
  FPanelBody.Color := LBodyBg;

  { 주의: 자리는 Align + Margins 로 잡는다 — 좌표를 박아 두면 창 크기가 달라지거나 라벨이
    번역돼 두 줄이 될 때 그대로 겹친다. AutoSize 인 라벨은 alTop 이 높이를 재 준다. }
  FLblPrompt := TLabel.Create(Self);
  FLblPrompt.Parent := FPanelBody;
  FLblPrompt.AlignWithMargins := True;
  FLblPrompt.Margins.SetBounds(Sc(16), Sc(16), Sc(16), Sc(4));
  FLblPrompt.Align := alTop;
  FLblPrompt.Caption := FPrompt;

  if FMultiline then
  begin
    // 주의: Parent 를 가장 먼저 — 핸들이 필요한 속성·메서드가 그다음이다.
    FMemo := TMemo.Create(Self);
    FMemo.Parent := FPanelBody;
    FMemo.AlignWithMargins := True;
    FMemo.Margins.SetBounds(Sc(16), 0, Sc(16), Sc(16));
    FMemo.Align := alClient;
    FMemo.WordWrap := True;
    // 세로 스크롤만 — 자동 줄바꿈이 켜져 있어 가로로 넘칠 일이 없다.
    FMemo.ScrollBarVisible := sbvVertical;
    FMemo.Text := FDefault;
    FMemo.TabStop := True;
    FMemo.TabOrder := 0;
    FMemo.OnKeyDown := DoEditKeyDown;
  end
  else
  begin
    FEdit := TEdit.Create(Self);
    FEdit.Parent := FPanelBody;
    // 주의: alTop 형제의 순서는 z-order 가 아니라 <b>Top 좌표</b>가 정한다. 라벨과 둘 다
    // Top=0 인 채로 두면 편집기가 라벨 위로 올라갈 수 있다 — 아래로 밀어 두고 맡긴다.
    FEdit.Top := FPanelBody.Height;
    FEdit.AlignWithMargins := True;
    FEdit.Margins.SetBounds(Sc(16), 0, Sc(16), Sc(16));
    FEdit.Align := alTop;
    FEdit.Height := Sc(24);
    FEdit.Text := FDefault;
    FEdit.SelectAll;
    FEdit.TabStop := True;
    FEdit.TabOrder := 0;
    FEdit.OnKeyDown := DoEditKeyDown;
  end;
end;

procedure TInputDialog.DoFooterClick(AButton: TDialogButton);
begin
  if AButton = dbOK then
  begin
    ModalResult := mrOk;
  end
  else
  begin
    ModalResult := mrCancel;
  end;
end;

procedure TInputDialog.DoEditKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key = VK_RETURN then
  begin
    // 주의: 여러 줄에서는 Enter 가 <b>줄바꿈</b>이다 — 여기서 창을 닫으면 두 번째 줄을 칠 수
    // 없다. 그 판의 확인은 Ctrl+Enter(와 확인 버튼)다.
    if FMultiline and not (ssCtrl in Shift) then
    begin
      Exit;
    end;

    ModalResult := mrOk;
    Key := 0;
  end
  else
  if Key = VK_ESCAPE then
  begin
    ModalResult := mrCancel;
    Key := 0;
  end;
end;

class function TInputDialog.Execute(const ATitle, APrompt: string; var AValue: string): Boolean;
begin
  Result := ExecuteInternal(ATitle, APrompt, AValue, False);
end;

class function TInputDialog.ExecuteMulti(const ATitle, APrompt: string;
  var AValue: string): Boolean;
begin
  Result := ExecuteInternal(ATitle, APrompt, AValue, True);
end;

class function TInputDialog.ExecuteInternal(const ATitle, APrompt: string;
  var AValue: string; AMultiline: Boolean): Boolean;
begin
  var LDlg := TInputDialog.CreateFor(ATitle, APrompt, AValue, AMultiline);
  try
    Result := LDlg.ShowModal = mrOk;

    if Result then
    begin
      if AMultiline then
      begin
        AValue := LDlg.FMemo.Text;
      end
      else
      begin
        AValue := LDlg.FEdit.Text;
      end;
    end;
  finally
    LDlg.Free;
  end;
end;

{$ENDREGION}

end.
