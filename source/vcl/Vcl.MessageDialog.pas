/// <summary>
///   Themed message dialog. Replaces <c>Application.MessageBox</c> / <c>MessageDlg</c>.
/// </summary>
/// <remarks>
///   <para>The actual window is drawn by <see cref="TTaskDialog"/>: this unit is a thin layer wrapping it for easy use
///   in message box form. Icon colors come from the <c>status.warning</c>/<c>status.danger</c> tokens, so they follow
///   the theme.</para>
///
///   <para>The message body goes into the <i>Content</i> (small text) slot of TaskDialog, to keep the message box
///   look. If you need a large main instruction, use <see cref="TTaskDialog"/> directly or use the title argument of
///   <c>Show</c>.</para>
/// </remarks>
unit Vcl.MessageDialog;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  Vcl.Dialogs;
{$ENDREGION}

type
  /// <summary>
  ///   Kinds of message dialog
  /// </summary>
  TMsgKind = (
    mkInfo,
    mkWarning,
    mkError,
    mkConfirm
  );

  /// <summary>
  ///   Themed message dialog. Used only through class methods; no instance is created.
  /// </summary>
  /// <remarks>
  ///   Those taking <c>ATimeout</c> (ms) <c>close by themselves</c> after that time (0 means never). The result then is
  ///   <c>TD_TIMEOUT</c>, different from any button, and <c>Confirm</c> is <c>False</c>. The remaining time shows in
  ///   the window, and pressing a key or clicking in that window stops the count (<c>TDialog.Timeout</c>).
  /// </remarks>
  TMessageDialog = class
  public
    /// <summary>
    ///   Confirmation dialog (Yes/No buttons)
    /// </summary>
    /// <param name="AText">Question text.</param>
    /// <returns>True if yes was chosen.</returns>
    class function Confirm(const AText: string): Boolean; overload;

    /// <summary>
    ///   Confirmation dialog that closes by itself
    /// </summary>
    /// <param name="AText">Question text.</param>
    /// <param name="ATimeout">Time until it closes (ms).</param>
    /// <returns>True if the user chose yes. False if the time runs out.</returns>
    class function Confirm(const AText: string; ATimeout: Integer): Boolean; overload;

    /// <summary>
    ///   Error message (OK button)
    /// </summary>
    /// <param name="AText">Message body.</param>
    class procedure Error(const AText: string); overload;

    /// <summary>Error message that closes by itself.</summary>
    /// <param name="AText">Message body.</param>
    /// <param name="ATimeout">Time until it closes (ms).</param>
    /// <returns><c>mrOk</c>. <c>TD_TIMEOUT</c> if closed because time ran out.</returns>
    class function Error(const AText: string; ATimeout: Integer): Integer; overload;

    /// <summary>
    ///   Legacy compatibility: Yes/No dialog (True=Yes)
    /// </summary>
    /// <param name="AText">Question text.</param>
    /// <param name="ACaption">Not used (for compatibility).</param>
    /// <returns>True if yes was chosen.</returns>
    class function Execute(const AText: string; const ACaption: string = ''): Boolean;

    /// <summary>
    ///   Information message (OK button)
    /// </summary>
    /// <param name="AText">Message body.</param>
    class procedure Info(const AText: string); overload;

    /// <summary>Information message that closes by itself.</summary>
    /// <param name="AText">Message body.</param>
    /// <param name="ATimeout">Time until it closes (ms).</param>
    /// <returns><c>mrOk</c>. <c>TD_TIMEOUT</c> if closed because time ran out.</returns>
    class function Info(const AText: string; ATimeout: Integer): Integer; overload;

    /// <summary>
    ///   Shows a message dialog.
    /// </summary>
    /// <param name="AText">Message text. Goes out as the <c>main instruction (large text)</c>.</param>
    /// <param name="AKind">Message kind (decides the icon).</param>
    /// <param name="AButtons">Set of buttons to show</param>
    /// <returns>ModalResult chosen by the user</returns>
    /// <remarks>
    ///   Warning: the kind name ('경고', '오류' …) is not made into a title: that place belongs to the message and the
    ///   icon already says the kind. The caption bar gets <c>Application.Title</c>.
    /// </remarks>
    class function Show(const AText: string; AKind: TMsgKind = mkInfo;
      AButtons: TMsgDlgButtons = [mbOK]): Integer; overload;

    /// <summary>
    ///   Shows a message dialog with a separate title line.
    /// </summary>
    /// <param name="ATitle">
    ///   <c>Main instruction (large text)</c>. Not the window title (caption bar): the caption bar always gets
    ///   <c>Application.Title</c>.
    /// </param>
    /// <param name="AText">Message body (small text). Placed below <c>ATitle</c>.</param>
    /// <param name="AKind">Message kind (decides the icon).</param>
    /// <param name="AButtons">Set of buttons to show.</param>
    /// <returns>ModalResult chosen by the user</returns>
    /// <remarks>
    ///   Warning: <c>ATitle</c> is <c>large text, not the caption bar</c>. In a Windows TaskDialog the large text is the
    ///   place for "what is being told", and the caption is narrow and easily cut off, so it is not the place for it.
    ///   If no summary is needed, use <see cref="Show(string,TMsgKind,TMsgDlgButtons)"/> to put the message itself in
    ///   large text.
    /// </remarks>
    class function Show(const ATitle, AText: string; AKind: TMsgKind;
      AButtons: TMsgDlgButtons): Integer; overload;

    /// <summary>Message dialog that closes by itself.</summary>
    /// <param name="AText">Message text.</param>
    /// <param name="AKind">Message kind (decides the icon).</param>
    /// <param name="AButtons">Set of buttons to show.</param>
    /// <param name="ATimeout">Time until it closes (ms). 0 means it does not close.</param>
    /// <returns>ModalResult chosen by the user. <c>TD_TIMEOUT</c> if closed because time ran out.</returns>
    class function Show(const AText: string; AKind: TMsgKind; AButtons: TMsgDlgButtons;
      ATimeout: Integer): Integer; overload;

    /// <summary>Message dialog with a separate title line that closes by itself.</summary>
    /// <param name="ATitle">Main instruction (large text).</param>
    /// <param name="AText">Message body (small text).</param>
    /// <param name="AKind">Message kind (decides the icon).</param>
    /// <param name="AButtons">Set of buttons to show.</param>
    /// <param name="ATimeout">Time until it closes (ms). 0 means it does not close.</param>
    /// <returns>ModalResult chosen by the user. <c>TD_TIMEOUT</c> if closed because time ran out.</returns>
    class function Show(const ATitle, AText: string; AKind: TMsgKind; AButtons: TMsgDlgButtons;
      ATimeout: Integer): Integer; overload;

    /// <summary>
    ///   Warning message (OK button)
    /// </summary>
    /// <param name="AText">Message body.</param>
    class procedure Warning(const AText: string); overload;

    /// <summary>Warning message that closes by itself.</summary>
    /// <param name="AText">Message body.</param>
    /// <param name="ATimeout">Time until it closes (ms).</param>
    /// <returns><c>mrOk</c>. <c>TD_TIMEOUT</c> if closed because time ran out.</returns>
    class function Warning(const AText: string; ATimeout: Integer): Integer; overload;

    /// <summary>
    ///   Yes/No/Cancel dialog
    /// </summary>
    /// <param name="AText">Question text.</param>
    /// <returns>mrYes / mrNo / mrCancel</returns>
    class function YesNoCancel(const AText: string): Integer; overload;

    /// <summary>Yes/No/Cancel dialog that closes by itself.</summary>
    /// <param name="AText">Question text.</param>
    /// <param name="ATimeout">Time until it closes (ms).</param>
    /// <returns>mrYes / mrNo / mrCancel. <c>TD_TIMEOUT</c> if closed because time ran out.</returns>
    class function YesNoCancel(const AText: string; ATimeout: Integer): Integer; overload;
  end;

implementation

{$REGION 'uses'}
uses
  Vcl.WinForms,
  Vcl.TaskDialog;
{$ENDREGION}

{$REGION 'Standalone'}

function KindToIcon(AKind: TMsgKind): TTaskDialogIcon;
begin
  case AKind of
    mkWarning:
      begin
        Result := tdiWarning;
      end;

    mkError:
      begin
        Result := tdiError;
      end;

    mkConfirm:
      begin
        Result := tdiQuestion;
      end;
  else
    Result := tdiInfo;
  end;
end;

/// <summary>VCL 의 버튼 집합을 TaskDialog 버튼 집합으로 옮긴다(대응 없는 항목은 버린다).</summary>
function ToTaskButtons(AButtons: TMsgDlgButtons): TTaskDialogButtons;
begin
  Result := [];

  if mbOK in AButtons then
  begin
    Include(Result, tdbOK);
  end;

  if mbYes in AButtons then
  begin
    Include(Result, tdbYes);
  end;

  if mbNo in AButtons then
  begin
    Include(Result, tdbNo);
  end;

  if mbCancel in AButtons then
  begin
    Include(Result, tdbCancel);
  end;

  if mbRetry in AButtons then
  begin
    Include(Result, tdbRetry);
  end;

  if mbClose in AButtons then
  begin
    Include(Result, tdbClose);
  end;

  { 하나도 못 옮겼으면 최소한 확인 버튼은 둔다 — 닫을 방법이 없는 창을 만들지 않기 위해. }
  if Result = [] then
  begin
    Result := [tdbOK];
  end;
end;

{$ENDREGION}

{$REGION 'TMessageDialog'}

class function TMessageDialog.Confirm(const AText: string): Boolean;
begin
  Result := Show(AText, mkConfirm, [mbYes, mbNo]) = mrYes;
end;

class function TMessageDialog.Confirm(const AText: string; ATimeout: Integer): Boolean;
begin
  Result := Show(AText, mkConfirm, [mbYes, mbNo], ATimeout) = mrYes;
end;

class function TMessageDialog.Error(const AText: string; ATimeout: Integer): Integer;
begin
  Result := Show(AText, mkError, [mbOK], ATimeout);
end;

class function TMessageDialog.Info(const AText: string; ATimeout: Integer): Integer;
begin
  Result := Show(AText, mkInfo, [mbOK], ATimeout);
end;

class function TMessageDialog.Warning(const AText: string; ATimeout: Integer): Integer;
begin
  Result := Show(AText, mkWarning, [mbOK], ATimeout);
end;

class function TMessageDialog.YesNoCancel(const AText: string; ATimeout: Integer): Integer;
begin
  Result := Show(AText, mkConfirm, [mbYes, mbNo, mbCancel], ATimeout);
end;

class function TMessageDialog.Show(const AText: string; AKind: TMsgKind; AButtons: TMsgDlgButtons;
  ATimeout: Integer): Integer;
begin
  Result := Show('', AText, AKind, AButtons, ATimeout);
end;

class procedure TMessageDialog.Error(const AText: string);
begin
  Show(AText, mkError, [mbOK]);
end;

class function TMessageDialog.Execute(const AText, ACaption: string): Boolean;
begin
  Result := Confirm(AText);
end;

class procedure TMessageDialog.Info(const AText: string);
begin
  Show(AText, mkInfo, [mbOK]);
end;

class function TMessageDialog.Show(const AText: string; AKind: TMsgKind;
  AButtons: TMsgDlgButtons): Integer;
begin
  { 주의: 종류 이름('경고'·'오류'…)을 제목으로 만들어 넘기지 않는다 — 그 자리는 메시지의
    것이고, 종류는 아이콘이 이미 말한다. }
  Result := Show('', AText, AKind, AButtons);
end;

class function TMessageDialog.Show(const ATitle, AText: string; AKind: TMsgKind;
  AButtons: TMsgDlgButtons): Integer;
begin
  Result := Show(ATitle, AText, AKind, AButtons, 0);
end;

class function TMessageDialog.Show(const ATitle, AText: string; AKind: TMsgKind;
  AButtons: TMsgDlgButtons; ATimeout: Integer): Integer;
begin
  var LDlg := TTaskDialog.CreateNew(Application);
  try
    { 캡션바에는 프로그램 이름을 둔다 — Windows TaskDialog 규약이다. 캡션은 좁아
      잘리기 쉽고, 스크린리더도 주 지시문을 먼저 읽는다. }
    LDlg.SetTitle(Application.Title);

    { 주의: 제목을 줬으면 그것이 주 지시문(큰 글씨)이고 본문이 그 아래에 붙는다. 안 줬으면
      메시지 자체가 주 지시문이다 — ShowInfoMessage·ConfirmYesNo 과 같은 규칙이다. }
    if ATitle = '' then
    begin
      LDlg.Instruction := AText;
      LDlg.Content := '';
    end
    else
    begin
      LDlg.Instruction := ATitle;
      LDlg.Content := AText;
    end;

    LDlg.Icon := KindToIcon(AKind);
    LDlg.Buttons := ToTaskButtons(AButtons);
    LDlg.Timeout := ATimeout;

    { 확인 질문은 '예'가 기본, 그 외에는 '확인'이 기본. }
    if tdbYes in LDlg.Buttons then
    begin
      LDlg.DefaultButton := tdbYes;
    end;

    Result := LDlg.Execute;
  finally
    LDlg.Free;
  end;
end;

class procedure TMessageDialog.Warning(const AText: string);
begin
  Show(AText, mkWarning, [mbOK]);
end;

class function TMessageDialog.YesNoCancel(const AText: string): Integer;
begin
  Result := Show(AText, mkConfirm, [mbYes, mbNo, mbCancel]);
end;

{$ENDREGION}

end.
