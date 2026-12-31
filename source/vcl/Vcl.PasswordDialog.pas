/// <summary>
///   Database password entry dialog
/// </summary>
unit Vcl.PasswordDialog;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Vcl.WinControls,
  Vcl.WinForms,
  Winapi.Windows,
  Vcl.ButtonEdit,
  Vcl.Labels,
  Vcl.Buttons,
  Vcl.Forms,
  System.Lang,
  Vcl.Panel;
{$ENDREGION}

type
  /// <summary>
  ///   Password dialog mode
  /// </summary>
  TPasswordMode = (
    pmOpen,      // Open an encrypted DB (1 password)
    pmCreate,    // Set a password when creating a new DB (password + confirm)
    pmChange     // Change password (current password + new password + confirm)
  );

  /// <summary>
  ///   Password entry dialog
  /// </summary>
  TPasswordDialog = class(TReadyDialog)
  private
    FBtnCancel: TButton;
    FBtnOK: TButton;
    FEdtConfirm: TPasswordEdit;
    FEdtNewConfirm: TPasswordEdit;
    FEdtNewPassword: TPasswordEdit;
    FEdtPassword: TPasswordEdit;
    FLblDesc: TLabel;
    FMode: TPasswordMode;
    FPassword: string;
    FPanelBottom: TPanel;
    FNewPassword: string;

    procedure DoOK(Sender: TObject);
    procedure DoCancel(Sender: TObject);
  protected
    procedure CreateControls; override;
  public
    /// <summary>Creates a dialog that builds password entry fields according to the given mode.</summary>
    constructor CreateFor(AMode: TPasswordMode); reintroduce;

    /// <summary>
    ///   Shows the password entry dialog.
    /// </summary>
    /// <param name="AMode">
    ///   Dialog mode
    /// </param>
    /// <param name="APassword">
    ///   Entered password (out)
    /// </param>
    /// <param name="ANewPassword">
    ///   New password (used only in pmChange mode, out)
    /// </param>
    /// <returns>
    ///   True: OK, False: cancel
    /// </returns>
    class function Execute(AMode: TPasswordMode; out APassword: string; out ANewPassword: string): Boolean; static;
  end;

implementation

{$REGION 'uses'}
uses
  Vcl.MessageDialog;
{$ENDREGION}

const
  DLG_WIDTH = 400;
  MARGIN = 16;
  CONTROL_HEIGHT = 24;
  ROW_GAP = 8;
  LABEL_HEIGHT = 18;

{$REGION 'TPasswordDialog'}

class function TPasswordDialog.Execute(AMode: TPasswordMode; out APassword: string; out ANewPassword: string): Boolean;
var
  LForm: TPasswordDialog;
begin
  APassword := '';
  ANewPassword := '';

  LForm := TPasswordDialog.CreateFor(AMode);
  try
    Result := LForm.ShowModal = mrOk;

    if Result then
    begin
      APassword := LForm.FPassword;
      ANewPassword := LForm.FNewPassword;
    end;
  finally
    LForm.Free;
  end;
end;

constructor TPasswordDialog.CreateFor(AMode: TPasswordMode);
begin
  inherited CreateNew(Application);

  { 주의: CreateControls 보다 먼저 정해야 한다 — 모드가 어떤 입력 칸을 만들지 가른다. }
  FMode := AMode;
end;

procedure TPasswordDialog.CreateControls;
var
  LY: Integer;
  LLabel: TLabel;
  LTabIdx: Integer;
begin
  LTabIdx := 0;
  ClientWidth := Sc(DLG_WIDTH);
  SetTitle(SLangDef('encrypt.title', '데이터베이스 암호'));

  var LCW := ContentPanel.ClientWidth;
  LY := Sc(MARGIN);

  // Description label
  FLblDesc := TLabel.Create(Self);
  FLblDesc.Parent := Self;
  FLblDesc.Left := Sc(MARGIN);
  FLblDesc.Top := LY;
  FLblDesc.Width := LCW - Sc(MARGIN) * 2;
  FLblDesc.AutoSize := False;
  FLblDesc.WordWrap := True;

  case FMode of
    pmOpen:   FLblDesc.Caption := SLangDef('encrypt.enter_password', '암호화된 데이터베이스입니다. 암호를 입력하세요.');
    pmCreate: FLblDesc.Caption := SLangDef('encrypt.set_password', '이 데이터베이스에 암호를 설정합니다.');
    pmChange: FLblDesc.Caption := SLangDef('encrypt.change_desc', '데이터베이스 암호를 변경합니다.');
  end;

  Inc(LY, Sc(36));

  // Password field (always shown)
  LLabel := TLabel.Create(Self);
  LLabel.Parent := Self;
  LLabel.Left := Sc(MARGIN);
  LLabel.Top := LY;
  LLabel.Caption := SLangDef('encrypt.password', '암호');

  Inc(LY, Sc(LABEL_HEIGHT));

  FEdtPassword := TPasswordEdit.Create(Self);
  FEdtPassword.Parent := Self;
  FEdtPassword.Left := Sc(MARGIN);
  FEdtPassword.Top := LY;
  FEdtPassword.Width := LCW - Sc(MARGIN) * 2;
  FEdtPassword.TextHint := SLangDef('encrypt.hint.password', '암호 입력');
  FEdtPassword.TabStop := True;
  FEdtPassword.TabOrder := LTabIdx;
  Inc(LTabIdx);

  Inc(LY, Sc(CONTROL_HEIGHT + ROW_GAP));

  // Confirm field (pmCreate only)
  if FMode = pmCreate then
  begin
    LLabel := TLabel.Create(Self);
    LLabel.Parent := Self;
    LLabel.Left := Sc(MARGIN);
    LLabel.Top := LY;
    LLabel.Caption := SLangDef('encrypt.confirm', '암호 확인');

    Inc(LY, Sc(LABEL_HEIGHT));

    FEdtConfirm := TPasswordEdit.Create(Self);
    FEdtConfirm.Parent := Self;
    FEdtConfirm.Left := Sc(MARGIN);
    FEdtConfirm.Top := LY;
    FEdtConfirm.Width := LCW - Sc(MARGIN) * 2;
    FEdtConfirm.TextHint := SLangDef('encrypt.hint.confirm', '암호 다시 입력');
    FEdtConfirm.TabStop := True;
    FEdtConfirm.TabOrder := LTabIdx;
    Inc(LTabIdx);

    Inc(LY, Sc(CONTROL_HEIGHT + ROW_GAP));
  end;

  // New password + confirm (pmChange only)
  if FMode = pmChange then
  begin
    LLabel := TLabel.Create(Self);
    LLabel.Parent := Self;
    LLabel.Left := Sc(MARGIN);
    LLabel.Top := LY;
    LLabel.Caption := SLangDef('encrypt.new_password', '새 암호');

    Inc(LY, Sc(LABEL_HEIGHT));

    FEdtNewPassword := TPasswordEdit.Create(Self);
    FEdtNewPassword.Parent := Self;
    FEdtNewPassword.Left := Sc(MARGIN);
    FEdtNewPassword.Top := LY;
    FEdtNewPassword.Width := LCW - Sc(MARGIN) * 2;
    FEdtNewPassword.TextHint := SLangDef('encrypt.hint.new_password', '새 암호 입력');
    FEdtNewPassword.TabStop := True;
    FEdtNewPassword.TabOrder := LTabIdx;
    Inc(LTabIdx);

    Inc(LY, Sc(CONTROL_HEIGHT + ROW_GAP));

    LLabel := TLabel.Create(Self);
    LLabel.Parent := Self;
    LLabel.Left := Sc(MARGIN);
    LLabel.Top := LY;
    LLabel.Caption := SLangDef('encrypt.new_confirm', '새 암호 확인');

    Inc(LY, Sc(LABEL_HEIGHT));

    FEdtNewConfirm := TPasswordEdit.Create(Self);
    FEdtNewConfirm.Parent := Self;
    FEdtNewConfirm.Left := Sc(MARGIN);
    FEdtNewConfirm.Top := LY;
    FEdtNewConfirm.Width := LCW - Sc(MARGIN) * 2;
    FEdtNewConfirm.TextHint := SLangDef('encrypt.hint.new_confirm', '새 암호 다시 입력');
    FEdtNewConfirm.TabStop := True;
    FEdtNewConfirm.TabOrder := LTabIdx;
    Inc(LTabIdx);

    Inc(LY, Sc(CONTROL_HEIGHT + ROW_GAP));
  end;

  Inc(LY, Sc(ROW_GAP));

  // Bottom panel with buttons
  FPanelBottom := TPanel.Create(Self);
  FPanelBottom.Parent := Self;
  FPanelBottom.Align := alNone;
  FPanelBottom.Left := 0;
  FPanelBottom.Top := LY;
  FPanelBottom.Width := LCW;
  FPanelBottom.Height := Sc(44);
  FPanelBottom.BorderEdges := [beTop];

  FBtnOK := TButton.Create(Self);
  FBtnOK.Parent := FPanelBottom;
  FBtnOK.Caption := SLangDef('common.ok', '확인');
  FBtnOK.Width := Sc(80);
  FBtnOK.Height := Sc(28);
  FBtnOK.Left := FPanelBottom.Width - Sc(80) * 2 - Sc(MARGIN) - Sc(8);
  FBtnOK.Top := Sc(8);
  FBtnOK.TabStop := True;
  FBtnOK.TabOrder := LTabIdx;
  Inc(LTabIdx);
  FBtnOK.Default := True;
  FBtnOK.OnClick := DoOK;

  FBtnCancel := TButton.Create(Self);
  FBtnCancel.Parent := FPanelBottom;
  FBtnCancel.Caption := SLangDef('common.cancel', '취소');
  FBtnCancel.Width := Sc(80);
  FBtnCancel.Height := Sc(28);
  FBtnCancel.Left := FPanelBottom.Width - Sc(80) - Sc(MARGIN);
  FBtnCancel.Top := Sc(8);
  FBtnCancel.Cancel := True;
  FBtnCancel.TabStop := True;
  FBtnCancel.TabOrder := LTabIdx;
  FBtnCancel.OnClick := DoCancel;

  ClientHeight := LY + FPanelBottom.Height;

  if FEdtPassword <> nil then
    ActiveControl := FEdtPassword;
end;

procedure TPasswordDialog.DoOK(Sender: TObject);
begin
  // Validate
  if FEdtPassword.Text = '' then
  begin
    TMessageDialog.Warning(SLangDef('encrypt.empty', '암호를 입력하세요.'));
    FEdtPassword.SetFocus;
    Exit;
  end;

  case FMode of
    pmOpen:
    begin
      FPassword := FEdtPassword.Text;
    end;

    pmCreate:
    begin
      if FEdtPassword.Text <> FEdtConfirm.Text then
      begin
        TMessageDialog.Warning(SLangDef('encrypt.mismatch', '암호가 일치하지 않습니다.'));
        FEdtConfirm.SetFocus;
        Exit;
      end;

      FPassword := FEdtPassword.Text;
    end;

    pmChange:
    begin
      if FEdtNewPassword.Text = '' then
      begin
        TMessageDialog.Warning(SLangDef('encrypt.empty', '암호를 입력하세요.'));
        FEdtNewPassword.SetFocus;
        Exit;
      end;

      if FEdtNewPassword.Text <> FEdtNewConfirm.Text then
      begin
        TMessageDialog.Warning(SLangDef('encrypt.mismatch', '암호가 일치하지 않습니다.'));
        FEdtNewConfirm.SetFocus;
        Exit;
      end;

      FPassword := FEdtPassword.Text;
      FNewPassword := FEdtNewPassword.Text;
    end;
  end;

  ModalResult := mrOk;
end;

procedure TPasswordDialog.DoCancel(Sender: TObject);
begin
  ModalResult := mrCancel;
end;

{$ENDREGION}

end.
