/// <summary>
///   Theme-aware input dialog. Replaces InputQuery.
/// </summary>
unit Vcl.InputBox;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Vcl.WinControls,
  Vcl.WinForms;
{$ENDREGION}

type
  /// <summary>
  ///   Theme-aware input dialog
  /// </summary>
  TInputBox = class
  public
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
    ///   Initial value (changed to the result)
    /// </param>
    /// <returns>
    ///   True if OK
    /// </returns>
    class function Show(const ATitle, APrompt: string; var AValue: string): Boolean; overload;
    /// <summary>
    ///   Shows an input box. Giving <paramref name="APasswordChar"/> takes input masked.
    /// </summary>
    /// <param name="ATitle">Dialog title.</param>
    /// <param name="APrompt">Input field label.</param>
    /// <param name="AValue">Initial value (changed to the result).</param>
    /// <param name="APasswordChar">Mask character. <c>#0</c> means no masking.</param>
    /// <returns>True if OK.</returns>
    class function Show(const ATitle, APrompt: string; var AValue: string;
      APasswordChar: Char): Boolean; overload;
  end;

implementation

{$REGION 'uses'}
uses
  Vcl.Labels,
  Vcl.Edit,
  Vcl.DialogFooter,
  Vcl.Forms,
  System.Lang,
  Vcl.Panel,
  Vcl.Themes,
  Vcl.ControlEvents;
{$ENDREGION}

const
  DLG_WIDTH = 400;
  MARGIN = 16;
  LABEL_HEIGHT = 18;
  LABEL_GAP = 4;
  EDIT_HEIGHT = 28;
  FOOTER_HEIGHT = 48;

{$REGION 'TInputBox'}

class function TInputBox.Show(const ATitle, APrompt: string; var AValue: string): Boolean;
begin
  Result := Show(ATitle, APrompt, AValue, #0);
end;

class function TInputBox.Show(const ATitle, APrompt: string; var AValue: string;
  APasswordChar: Char): Boolean;
var
  LDlg: TDialog;
  LContent: TPanel;
  LLabel: TLabel;
  LEdit: TEdit;
  LFooter: TDialogFooter;
  LY: Integer;
begin
  LDlg := TReadyDialog.CreateNew(Application);
  try
    LDlg.HandleNeeded;
    // 주의: CreateNew 가 이미 DPI 를 맞춘 창이다 — 여기서 주는 좌표는 스케일되지 않으므로 논리값을 직접 올린다.
    LDlg.ClientWidth := LDlg.Sc(DLG_WIDTH);
    LDlg.SetTitle(ATitle);

    LContent := LDlg.ContentPanel;
    LDlg.ContentPadding := 0;
    var LInnerWidth := LContent.ClientWidth - LDlg.Sc(MARGIN) * 2;
    LY := LDlg.Sc(MARGIN);

    { 라벨 }
    LLabel := TLabel.Create(LDlg);
    LLabel.Parent := LContent;
    LLabel.SetBounds(LDlg.Sc(MARGIN), LY, LInnerWidth, LDlg.Sc(LABEL_HEIGHT));
    LLabel.Caption := APrompt;

    Inc(LY, LDlg.Sc(LABEL_HEIGHT) + LDlg.Sc(LABEL_GAP));

    { 에디트 }
    LEdit := TEdit.Create(LDlg);
    LEdit.Parent := LContent;
    LEdit.SetBounds(LDlg.Sc(MARGIN), LY, LInnerWidth, LDlg.Sc(EDIT_HEIGHT));
    LEdit.Text := AValue;
    LEdit.PasswordChar := APasswordChar;
    LEdit.TabOrder := 0;

    Inc(LY, LDlg.Sc(EDIT_HEIGHT) + LDlg.Sc(MARGIN));

    { 푸터 }
    LFooter := TDialogFooter.Create(LContent, [dbOK, dbCancel]);
    LFooter.OnClick := MapEvent(LFooter,
      procedure(AButton: TDialogButton)
      begin
        case AButton of
          dbOK:     LDlg.ModalResult := mrOk;
          dbCancel: LDlg.ModalResult := mrCancel;
        end;
      end);

    { 다이얼로그 높이 계산 }
    LDlg.ClientHeight := LDlg.CaptionBarHeight + 2 + LY + LFooter.Height;

    Result := LDlg.ShowModal = mrOk;
    if Result then
      AValue := LEdit.Text;
  finally
    LDlg.Free;
  end;
end;

{$ENDREGION}

end.
