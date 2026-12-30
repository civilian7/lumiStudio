{ TextEditor.SCKeymapDialog: a window that changes the editor shortcuts command by command.

  Warning: <c>TEditorKeymapEditor</c> does the content. This window only holds it and adds OK/Cancel.
  An app that puts the table directly in its settings window uses that control without this window.

  Warning: applying is the caller's job. This window returns the "keymap name" as is and on OK changes only
  the global overrides. The app knows which editor to apply it to and where to save it. }
unit Vcl.TextEditor.KeymapDialog;

{$I Vcl.TextEditor.Defines.inc}

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.UITypes,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Forms,
  Vcl.DialogFooter,
  Vcl.TextEditor.KeymapEditor;
{$ENDREGION}

type
  /// <summary>A dialog that changes the editor shortcuts command by command.</summary>
  TEditorKeymapDialog = class(TReadyDialog)
  private
    FEditor: TEditorKeymapEditor;
    FFooter: TDialogFooter;

    procedure DoFooterClick(AButton: TDialogButton);
  protected
    procedure InitializeNewForm; override;
    procedure CreateControls; override;
  public
    /// <summary>The shortcut table inside.</summary>
    property Editor: TEditorKeymapEditor read FEditor;
    /// <summary>The button row below, for when the caller changes captions or adds buttons.</summary>
    property Footer: TDialogFooter read FFooter;

    /// <summary>Lets the user change the shortcut of each command, based on the given keymap.</summary>
    /// <param name="AKeymapName">Base keymap name. This window does not choose a keymap, so it comes back as is.</param>
    /// <returns>True if OK was pressed. Only then do the global overrides change.</returns>
    /// <remarks>
    ///   Warning: applying to an editor is the caller's job: call <c>EditorKeymapApply</c>.
    ///   So is saving (put <c>EditorKeymapOverrideText</c> into the app settings).
    ///   Warning: the overrides on entry are read from what is already loaded globally; the app is expected
    ///   to have put them there at startup with <c>EditorKeymapSetOverrideText</c>.
    /// </remarks>
    class function Execute(var AKeymapName: string): Boolean; static;
  end;

resourcestring
  SKmTitle = '편집기 단축키';

implementation

{$REGION 'uses'}
uses
  System.Lang;
{$ENDREGION}

const
  { 96DPI 기준 배치값 }
  CPad = 14;
  CBodyW = 560;
  CBodyH = 410;

{$REGION 'TEditorKeymapDialog'}

procedure TEditorKeymapDialog.InitializeNewForm;
begin
  inherited;

  Caption := SRes(@SKmTitle);

  { 주의: <b>뜰 자리.</b> TDialog 는 <c>-10000, -10000</c> 에 두었다가 <c>ShowModal</c> 에서
    <b>부른 창 가운데</b>로 옮긴다(<c>CenterOnHostForm</c>). 여기서 <c>poMainFormCenter</c> 를
    주면 띄울 때 VCL 이 메인 폼 가운데로 되옮겨 그것을 덮는다.
    주의: 주 창이 없으면 옮길 기준이 없을 수 있다 — 그대로 두면 <c>-10000</c> 에 떠 화면에 안 보인다
    (실측 2026-09-11: 창 목록에는 있는데 아무것도 안 떴다). 그때만 화면 가운데로. }
  if not Assigned(Application.MainForm) then
  begin
    Position := poScreenCenter;
  end;
end;

procedure TEditorKeymapDialog.CreateControls;
begin
  inherited;

  FEditor := AddControl<TEditorKeymapEditor>('kmEditor', '', CPad, CPad, CBodyW, CBodyH);

  { 단추 줄. 본문 아래에서 그만큼을 더해 창 높이를 잡는다. }
  FFooter := TDialogFooter.Create(Self, [dbOK, dbCancel]);
  FFooter.OnClick := DoFooterClick;

  ClientWidth := Sc(CBodyW + CPad * 2);
  ClientHeight := Sc(CBodyH + CPad * 2) + FFooter.Height;
end;

procedure TEditorKeymapDialog.DoFooterClick(AButton: TDialogButton);
begin
  if AButton = dbOK then
  begin
    FEditor.CommitOverrides;

    ModalResult := mrOk;

    Exit;
  end;

  ModalResult := mrCancel;
end;

class function TEditorKeymapDialog.Execute(var AKeymapName: string): Boolean;
begin
  var LDlg := TEditorKeymapDialog.CreateNew(nil);
  try
    { 주의: <b>받은 배치를 그대로 쓴다</b> — 고르는 일은 부르는 쪽(설정 창)의 몫이다.
      빈 이름은 <c>EditorKeymapApply</c> 가 기본 배치로 읽는다. }
    LDlg.FEditor.KeymapName := AKeymapName;
    LDlg.FEditor.LoadOverrides;

    Result := LDlg.ShowModal = mrOk;
  finally
    LDlg.Free;
  end;
end;

{$ENDREGION}

var
  KeymapDialogResStrings: array[0..0] of TResStringItem;

initialization
  KeymapDialogResStrings[0].Res := @SKmTitle; KeymapDialogResStrings[0].Name := 'SKmTitle';
  RegisterLangStrings('Vcl.TextEditor.KeymapDialog', KeymapDialogResStrings);

finalization
  UnregisterLangStrings(KeymapDialogResStrings);

end.
