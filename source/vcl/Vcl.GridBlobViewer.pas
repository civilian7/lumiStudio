/// <summary>
///   Shows the BLOB cell content of TGrid in a modal popup with a viewer matching the content kind
///   (image/text/binary). Appears centered on the parent form, and allows or blocks text editing depending on
///   read-only.
/// </summary>
unit Vcl.GridBlobViewer;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Vcl.WinForms;
{$ENDREGION}

type
  /// <summary>BLOB content kind.</summary>
  TBlobKind = (
    bkEmpty,
    bkImage,
    bkText,
    bkBinary
  );

/// <summary>
///   Guesses the kind of BLOB data by magic bytes and text detection.
/// </summary>
function DetectBlobKind(const AData: TBytes): TBlobKind;

/// <summary>
///   Shows the BLOB viewer modally. If it is text and AReadOnly=False, on OK after editing returns the new bytes
///   (UTF-8) in AOutData and returns True. Otherwise (image/binary/cancel/read-only) False.
/// </summary>
/// <param name="AOwner">Parent form to center on (screen center if nil).</param>
function ShowBlobViewer(AOwner: TCustomWinForm; const ATitle: string; const AData: TBytes; AReadOnly: Boolean; out AOutData: TBytes): Boolean;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows,
  System.ImageFiles,
  System.Lang,
  Vcl.Wic,
  Vcl.WicImageView,
  System.Types,
  System.UITypes,
  Vcl.WinControls,
  Vcl.ExtCtrls,
  Vcl.Forms,
  Vcl.Memo,
  Vcl.Panel,
  Vcl.Buttons,
  Vcl.Color;
{$ENDREGION}

{ 그림이 아닌 바이트가 글인지 아닌지 }
function TextOrBinary(const AData: TBytes): TBlobKind;
begin
  { 텍스트 판정 — 제어문자(탭/개행 제외) 비율이 낮으면 텍스트 }
  var LCtrl := 0;
  var LScan := Length(AData);
  if LScan > 4096 then
    LScan := 4096;   // 앞부분만 표본 검사

  for var I := 0 to LScan - 1 do
  begin
    var LB := AData[I];
    if (LB < 9) or ((LB > 13) and (LB < 32)) then
      Inc(LCtrl);
  end;

  if (LScan > 0) and (LCtrl * 100 div LScan < 10) then
    Result := bkText
  else
    Result := bkBinary;

  { 주의: 글로 보려면 올바른 UTF-8 이어야 한다. 제어문자가 적다는 것만으로 글로 보면, 다른 인코딩의 글이나
    압축·암호화된 바이트를 UTF-8 로 풀다가 예외가 나거나, 풀린 글을 다시 저장할 때 내용이 바뀐다.
    풀 수 없으면 바이트 그대로(헥스) 보인다. }
  if (Result = bkText) and
     (MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, PAnsiChar(@AData[0]), Length(AData), nil, 0) = 0) then
  begin
    Result := bkBinary;
  end;
end;

function DetectBlobKind(const AData: TBytes): TBlobKind;
begin
  if Length(AData) = 0 then
    Result := bkEmpty
  else if ImageFileKindOf(AData) <> ikUnknown then
    Result := bkImage
  else
    Result := TextOrBinary(AData);
end;

function BytesToHexDump(const AData: TBytes): string;
const
  HEXCH = '0123456789ABCDEF';
  HEX_DUMP_LIMIT = 256 * 1024;
begin
  { 주의: 보여 주는 양에 상한을 둔다. 한 줄이 16바이트라 100MB 면 줄이 600만 개다 — 통째로 글로 만들면 멈추거나
    메모리가 모자란다. 넘는 부분은 보이지 않고, 끝에 전체 크기를 적는다. }
  var LShown := Length(AData);
  if LShown > HEX_DUMP_LIMIT then
  begin
    LShown := HEX_DUMP_LIMIT;
  end;

  var LSB := TStringBuilder.Create;
  try
    var I := 0;
    while I < LShown do
    begin
      { 오프셋 }
      LSB.Append(IntToHex(I, 8));
      LSB.Append('  ');

      { 16바이트 hex }
      var LAscii := '';
      for var J := 0 to 15 do
      begin
        if I + J < Length(AData) then
        begin
          var LB := AData[I + J];
          LSB.Append(HEXCH[(LB shr 4) + 1]);
          LSB.Append(HEXCH[(LB and $0F) + 1]);
          LSB.Append(' ');
          if (LB >= 32) and (LB < 127) then
            LAscii := LAscii + Char(LB)
          else
            LAscii := LAscii + '.';
        end
        else
        begin
          LSB.Append('   ');
        end;
      end;

      LSB.Append(' ');
      LSB.Append(LAscii);
      LSB.AppendLine;
      Inc(I, 16);
    end;

    if LShown < Length(AData) then
    begin
      LSB.AppendLine;
      LSB.Append(Format('... %d / %d bytes', [LShown, Length(AData)]));
    end;

    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

function ShowBlobViewer(AOwner: TCustomWinForm; const ATitle: string;
  const AData: TBytes; AReadOnly: Boolean; out AOutData: TBytes): Boolean;
begin
  Result := False;
  SetLength(AOutData, 0);

  var LKind := DetectBlobKind(AData);

  { 주의: 내용이 깨졌거나 이 PC 에 코덱이 없으면(HEIC·AVIF) WIC 가 크기는 알려 주면서 점은 풀지 못한다.
    크기만 보고 그림으로 띄우면 빈 화면이 나오므로, 그릴 수 있는지까지 보고 아니면 글이나 Hex 로 보인다. }
  if (LKind = bkImage) and not TWic.CanDecode(AData) then
  begin
    LKind := TextOrBinary(AData);
  end;

  var LEditable := (LKind = bkText) and (not AReadOnly);

  var LForm := TForm.CreateNew(Application);
  try
    LForm.Caption := ATitle;
    LForm.BorderStyle := bsSizeable;
    // 주의: CreateNew 가 이미 현재 DPI 로 올려 둔 폼이다 — 여기서 주는 값은 스케일되지 않으므로 직접 올린다.
    LForm.Width := LForm.Sc(640);
    LForm.Height := LForm.Sc(480);

    { 부모 폼 중앙 정렬 }
    if Assigned(AOwner) then
    begin
      LForm.Position := poDesigned;
      LForm.PopupMode := pmExplicit;
      LForm.PopupParent := AOwner;
      LForm.Left := AOwner.Left + (AOwner.Width - LForm.Width) div 2;
      LForm.Top := AOwner.Top + (AOwner.Height - LForm.Height) div 2;
    end
    else
    begin
      LForm.Position := poScreenCenter;
    end;

    { 하단 버튼 바 }
    var LBar := TPanel.Create(LForm);
    LBar.Parent := LForm;
    LBar.Align := alBottom;
    LBar.Height := LForm.Sc(48);

    var LMemo: TMemo := nil;

    if LEditable then
    begin
      var LBtnOk := TButton.Create(LForm);
      LBtnOk.Parent := LBar;
      LBtnOk.SetBounds(LForm.ClientWidth - LForm.Sc(220), LForm.Sc(10), LForm.Sc(100), LForm.Sc(28));
      LBtnOk.Anchors := [akTop, akRight];
      LBtnOk.Caption := SLang('common.ok');
      LBtnOk.ModalResult := mrOk;

      var LBtnCancel := TButton.Create(LForm);
      LBtnCancel.Parent := LBar;
      LBtnCancel.SetBounds(LForm.ClientWidth - LForm.Sc(112), LForm.Sc(10), LForm.Sc(100), LForm.Sc(28));
      LBtnCancel.Anchors := [akTop, akRight];
      LBtnCancel.Caption := SLang('common.cancel');
      LBtnCancel.ModalResult := mrCancel;
    end
    else
    begin
      var LBtnClose := TButton.Create(LForm);
      LBtnClose.Parent := LBar;
      LBtnClose.SetBounds(LForm.ClientWidth - LForm.Sc(112), LForm.Sc(10), LForm.Sc(100), LForm.Sc(28));
      LBtnClose.Anchors := [akTop, akRight];
      LBtnClose.Caption := SLang('common.close');
      LBtnClose.ModalResult := mrOk;
    end;

    { 본문 뷰어 }
    // 주의: 이미지는 WIC 로 그린다 — TImageBox(Vcl.ImageBox)는 lumiimage.dll(8.8MB)로 디코딩해, 쓰면 그리드를 쓰는
    //   모든 앱이 그 DLL 을 안고 간다.
    if LKind = bkImage then
    begin
      var LImg := TWicImageView.Create(LForm);
      LImg.Parent := LForm;
      LImg.Align := alClient;
      if not LImg.LoadFromBytes(AData) then
      begin
        LImg.Free;
        LKind := bkBinary;
      end;
    end;

    case LKind of
      bkImage:
        begin
          { 위에서 만들었다 }
        end;

      bkText:
        begin
          LMemo := TMemo.Create(LForm);
          LMemo.Parent := LForm;
          LMemo.Align := alClient;
          LMemo.ReadOnly := not LEditable;
          LMemo.Text := TEncoding.UTF8.GetString(AData);
        end;

      bkBinary:
        begin
          LMemo := TMemo.Create(LForm);
          LMemo.Parent := LForm;
          LMemo.Align := alClient;
          LMemo.ReadOnly := True;
          LMemo.Text := BytesToHexDump(AData);
        end;

      bkEmpty:
        begin
          LMemo := TMemo.Create(LForm);
          LMemo.Parent := LForm;
          LMemo.Align := alClient;
          LMemo.ReadOnly := True;
          LMemo.Text := SLang('blobviewer.empty');
        end;
    end;

    if LForm.ShowModal = mrOk then
    begin
      if LEditable and Assigned(LMemo) then
      begin
        AOutData := TEncoding.UTF8.GetBytes(LMemo.Text);
        Result := True;
      end;
    end;
  finally
    LForm.Free;
  end;
end;

end.
