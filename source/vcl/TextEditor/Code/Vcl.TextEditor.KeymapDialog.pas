{ TextEditor.SCKeymapDialog — 편집기 단축키를 명령별로 고치는 창.

  주의: <b>내용은 <c>TEditorKeymapEditor</c> 가 한다</b> — 이 창은 그것을 담고 확인/취소를 붙일
  뿐이다. 설정 창 안에 표를 바로 넣는 앱은 이 창 없이 그 컨트롤을 쓴다.

  주의: <b>얹는 것은 부른 쪽이 한다.</b> 이 창은 「배치 이름」을 그대로 돌려주고 확인에서 전역 재정의만
  바꾼다 — 어느 편집기에 얹을지, 어디에 저장할지는 앱이 안다. }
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
  /// <summary>편집기 단축키를 명령별로 고치는 대화상자.</summary>
  TEditorKeymapDialog = class(TDialog)
  private
    FEditor: TEditorKeymapEditor;
    FFooter: TDialogFooter;

    procedure DoFooterClick(AButton: TDialogButton);
  protected
    procedure InitializeNewForm; override;
    procedure CreateControls; override;
  public
    /// <summary>안에 든 단축키 표.</summary>
    property Editor: TEditorKeymapEditor read FEditor;
    /// <summary>아래 단추 줄 — 부르는 쪽이 캡션을 바꾸거나 단추를 덧붙일 때.</summary>
    property Footer: TDialogFooter read FFooter;

    /// <summary>받은 배치를 기준으로 명령별 단축키를 고치게 합니다.</summary>
    /// <param name="AKeymapName">기준 배치 이름. 이 창은 배치를 고르지 않으므로 그대로 돌아온다.</param>
    /// <returns>확인을 눌렀으면 True. 그때만 전역 재정의가 바뀐다.</returns>
    /// <remarks>
    ///   주의: <b>편집기에 얹는 것은 부른 쪽의 몫이다</b> — <c>SCEditorKeymapApply</c> 를 부른다.
    ///   저장도 마찬가지다(<c>SCEditorKeymapOverrideText</c> 를 앱 설정에 넣는다).
    ///   주의: 들어갈 때의 재정의는 <b>전역에 이미 실려 있는 것</b>을 읽어 온다 — 앱이 기동에서
    ///   <c>SCEditorKeymapSetOverrideText</c> 로 넣어 두었을 것이다.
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
      빈 이름은 <c>SCEditorKeymapApply</c> 가 기본 배치로 읽는다. }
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
  SCRegisterResStrings('Vcl.TextEditor.KeymapDialog', KeymapDialogResStrings);

finalization
  SCUnregisterResStrings(KeymapDialogResStrings);

end.
