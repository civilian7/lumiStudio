/// <summary>
///   Signature dialog: takes a signature on a large area instead of a small signature pad.
///   The strokes taken are moved as is to the caller's pad.
/// </summary>
/// <remarks>
///   Warning: a signature pad embedded in a form cannot be given much room, so writing gets mangled easily. This
///   window shows the same <see cref="Vcl.SignaturePad.TSignaturePad"/> large, takes input the same way and returns
///   the result as vectors, so the shape stays the same when copied into a small pad.
/// </remarks>
unit Vcl.SignatureDialog;

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.WinControls,
  Vcl.Buttons,
  Vcl.DialogFooter,
  Vcl.Forms,            // TDialog: the base of our own dialogs
  Vcl.SignaturePad,
  Vcl.Themes;           // cdCompact: dialog density
{$ENDREGION}

type
  /// <summary>Dialog taking a signature on a large area.</summary>
  TSignatureDialog = class(TReadyDialog)
  private
    FPad: TSignaturePad;
    FFooter: TDialogFooter;

    procedure BuildContent;
    procedure DoFooterClick(AButton: TDialogButton);
    procedure ClearClick(ASender: TObject);
    procedure UndoClick(ASender: TObject);
    procedure PadChanged(ASender: TObject);
  protected
    procedure InitializeNewForm; override;
    procedure CreateControls; override;
  public
    /// <summary>
    ///   Shows the signature window and moves the strokes received to <paramref name="APad"/>.
    /// </summary>
    /// <param name="APad">Pad to receive the result. Opens with its current strokes filled in.</param>
    /// <returns>True if OK was pressed. On cancel the pad is left as is.</returns>
    /// <remarks>
    ///   Warning: cancelling changes nothing: even if erased in the window, the original signature remains.
    ///   To erase it, erase it directly in the pad.
    /// </remarks>
    class function Execute(APad: TSignaturePad): Boolean; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  Vcl.WinForms,
  System.Lang;
{$ENDREGION}

const
  CDLG_W   = 560;   // 96DPI 논리 폭
  CPAD     = 12;
  CPAD_H   = 260;   // 서명 칸 높이 — 손으로 쓰기에 넉넉한 정도

{$REGION 'TSignatureDialog'}

procedure TSignatureDialog.InitializeNewForm;
begin
  inherited;

  { 다른 자체 대화상자와 같은 밀도 — 한 앱 안에서 창마다 여백이 다르면 바로 티가 난다. }
  Density := cdCompact;

  { 96DPI 논리 폭 — 폼 베이스(CreateNew)가 배율에 맞춰 올린다. }
  ClientWidth := CDLG_W;
  SetTitle(SLangDef('signature.dialog.title', '서명'));
end;

procedure TSignatureDialog.CreateControls;
begin
  inherited;

  BuildContent;

  { 내용 맨 아래 + 여백 + 푸터. 푸터는 이미 제 밀도로 크기를 잡은 뒤다. }
  ClientHeight := FPad.Top + FPad.Height + Sc(CPAD) + FFooter.Height;
end;

procedure TSignatureDialog.BuildContent;
begin
  FPad := TSignaturePad.Create(Self);
  FPad.Parent := Self;   { Parent 를 가장 먼저 — 핸들이 필요한 호출이 그 뒤에 온다 }
  FPad.SetBounds(Sc(CPAD), Sc(CPAD), Sc(CDLG_W - CPAD * 2), Sc(CPAD_H));
  FPad.GuideText := SLangDef('signature.dialog.guide', '여기에 마우스나 펜으로 서명하세요');
  FPad.OnChange := PadChanged;
  { 주의: 창 안의 패드에는 펼치기 단추를 두지 않는다 — 오른쪽 위에서 시작한 획이 같은 창을 한 겹 더 띄웠고, 겹칠 때마다
    굵기가 1.5배씩 불었다. }
  FPad.ShowExpandButton := False;

  { 소유자가 TWinControl 이면 생성자가 Parent 까지 잡는다(Vcl.DialogFooter 규약). }
  FFooter := TDialogFooter.Create(Self, [dbOK, dbCancel]);
  FFooter.OnClick := DoFooterClick;

  { 주의: 지우기·되돌리기는 푸터 <b>왼쪽</b>에 얹는다 — 폼에 직접 만들면 크기·테두리가 푸터
    버튼과 어긋나고 세로 자리도 따로 먹는다. 푸터가 밀도에 맞춰 잡아 준다. }
  FFooter.AddLeftButton(SLangDef('signature.dialog.clear', '지우기'), ClearClick);
  FFooter.AddLeftButton(SLangDef('signature.dialog.undo', '되돌리기'), UndoClick);

  PadChanged(nil);
end;

procedure TSignatureDialog.ClearClick(ASender: TObject);
begin
  FPad.Clear;
end;

procedure TSignatureDialog.UndoClick(ASender: TObject);
begin
  FPad.Undo;
end;

procedure TSignatureDialog.PadChanged(ASender: TObject);
begin
  { 비어 있으면 확인을 막는다 — 빈 서명을 받아 두면 나중에 "서명했다"고 잘못 읽힌다.
    주의: 안내 문구를 따로 두지 않는다 — 빈 칸에는 패드 자신의 GuideText 가 있고, 확인이
      꺼져 있는 것만으로 "아직 못 누른다"가 읽힌다. 한 줄을 더 두면 그만큼 창만 길어진다. }
  FFooter.BtnOK.Enabled := not FPad.IsEmpty;
end;

procedure TSignatureDialog.DoFooterClick(AButton: TDialogButton);
begin
  if AButton = dbOK then
  begin
    ModalResult := mrOk;
    Exit;
  end;

  ModalResult := mrCancel;
end;

class function TSignatureDialog.Execute(APad: TSignaturePad): Boolean;
begin
  Result := False;
  if not Assigned(APad) then
  begin
    Exit;
  end;

  var LDlg := TSignatureDialog.CreateNew(Application);
  try
    { 지금 서명을 창으로 옮겨 이어 그릴 수 있게 한다 — 벡터라 크기가 달라도 그대로 옮는다. }
    var LStream := TMemoryStream.Create;
    try
      APad.SaveToStream(LStream);
      LStream.Position := 0;
      LDlg.FPad.LoadFromStream(LStream);
    finally
      LStream.Free;
    end;

    { 큰 칸에 맞춰 굵기도 함께 키운다 — 작은 패드의 굵기를 그대로 쓰면 실처럼 가늘다. }
    LDlg.FPad.PenWidth := APad.PenWidth * 1.5;
    LDlg.FPad.PenColor := APad.PenColor;
    LDlg.FPad.VariableWidth := APad.VariableWidth;
    { 주의: 읽기 전용 패드는 크게 보기만 한다 — 창 패드가 편집 가능하고 확인이 되돌려 쓰면 보관된 서명이 바뀌었다. }
    LDlg.FPad.ReadOnly := APad.ReadOnly;

    LDlg.ApplyFormTheme;
    if (LDlg.ShowModal <> mrOk) or APad.ReadOnly then
    begin
      Exit;
    end;

    { 주의: 확인일 때만 옮긴다. 취소하면 원래 서명이 그대로 남아야 한다. }
    var LBack := TMemoryStream.Create;
    try
      LDlg.FPad.SaveToStream(LBack);
      LBack.Position := 0;
      APad.LoadFromStream(LBack);
    finally
      LBack.Free;
    end;

    Result := True;
  finally
    LDlg.Free;
  end;
end;

{$ENDREGION}

end.
