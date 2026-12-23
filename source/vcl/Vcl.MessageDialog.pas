/// <summary>
///   테마 연동 메시지 다이얼로그. <c>Application.MessageBox</c> / <c>MessageDlg</c> 를 대체합니다.
/// </summary>
/// <remarks>
///   <para>실제 창은 <see cref="TTaskDialog"/> 가 그린다 — 이 유닛은 메시지 상자 모양으로
///   쓰기 쉽게 감싼 얇은 층이다. 아이콘 색은 <c>status.warning</c>/<c>status.danger</c> 토큰에서
///   오므로 테마를 따른다.</para>
///
///   <para>메시지 본문은 TaskDialog 의 <i>Content</i>(작은 글씨) 자리에 넣는다 — 메시지 상자
///   모양을 지키기 위해서다. 큰 글씨 주 지시문이 필요하면 <see cref="TTaskDialog"/> 를
///   직접 쓰거나 <c>Show</c> 의 제목 인자를 활용한다.</para>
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
  ///   메시지 다이얼로그 종류
  /// </summary>
  TMsgKind = (
    mkInfo,
    mkWarning,
    mkError,
    mkConfirm
  );

  /// <summary>
  ///   테마 연동 메시지 다이얼로그. 인스턴스를 만들지 않고 클래스 메서드로만 씁니다.
  /// </summary>
  TMessageDialog = class
  public
    /// <summary>
    ///   확인 다이얼로그 (Yes/No 버튼)
    /// </summary>
    /// <param name="AText">질문 본문.</param>
    /// <returns>예를 골랐으면 True.</returns>
    class function Confirm(const AText: string): Boolean;

    /// <summary>
    ///   에러 메시지 (OK 버튼)
    /// </summary>
    /// <param name="AText">메시지 본문.</param>
    class procedure Error(const AText: string);

    /// <summary>
    ///   기존 호환: Yes/No 다이얼로그 (True=Yes)
    /// </summary>
    /// <param name="AText">질문 본문.</param>
    /// <param name="ACaption">쓰이지 않습니다(호환용).</param>
    /// <returns>예를 골랐으면 True.</returns>
    class function Execute(const AText: string; const ACaption: string = ''): Boolean;

    /// <summary>
    ///   정보 메시지 (OK 버튼)
    /// </summary>
    /// <param name="AText">메시지 본문.</param>
    class procedure Info(const AText: string);

    /// <summary>
    ///   메시지 다이얼로그를 표시합니다.
    /// </summary>
    /// <param name="AText">메시지 텍스트. <b>주 지시문(큰 글씨)</b>으로 나갑니다.</param>
    /// <param name="AKind">메시지 종류 (아이콘 결정).</param>
    /// <param name="AButtons">표시할 버튼 집합</param>
    /// <returns>사용자가 선택한 ModalResult</returns>
    /// <remarks>
    ///   주의: 종류 이름('경고'·'오류'…)을 제목으로 만들어 넣지 않습니다 — 그 자리는 메시지의
    ///   것이고 종류는 아이콘이 이미 말합니다. 캡션바에는 <c>Application.Title</c> 이 갑니다.
    /// </remarks>
    class function Show(const AText: string; AKind: TMsgKind = mkInfo;
      AButtons: TMsgDlgButtons = [mbOK]): Integer; overload;

    /// <summary>
    ///   제목 줄을 따로 두고 메시지 다이얼로그를 표시합니다.
    /// </summary>
    /// <param name="ATitle">
    ///   <b>주 지시문(큰 글씨)</b>. 창 제목(캡션바)이 아닙니다 — 캡션바에는 언제나
    ///   <c>Application.Title</c> 이 갑니다.
    /// </param>
    /// <param name="AText">메시지 본문(작은 글씨). <c>ATitle</c> 아래에 붙습니다.</param>
    /// <param name="AKind">메시지 종류 (아이콘 결정).</param>
    /// <param name="AButtons">표시할 버튼 집합.</param>
    /// <returns>사용자가 선택한 ModalResult</returns>
    /// <remarks>
    ///   주의: <c>ATitle</c> 은 <b>캡션바가 아니라 큰 글씨</b>다. Windows TaskDialog 에서 큰 글씨는
    ///   "무엇을 알리는가" 를 담는 자리이고, 캡션은 좁아 잘리기 쉬워 그 자리가 아니다.
    ///   요약이 필요 없으면 <see cref="Show(string,TMsgKind,TMsgDlgButtons)"/> 를 써서
    ///   메시지 자체를 큰 글씨로 올린다.
    /// </remarks>
    class function Show(const ATitle, AText: string; AKind: TMsgKind;
      AButtons: TMsgDlgButtons): Integer; overload;

    /// <summary>
    ///   경고 메시지 (OK 버튼)
    /// </summary>
    /// <param name="AText">메시지 본문.</param>
    class procedure Warning(const AText: string);

    /// <summary>
    ///   Yes/No/Cancel 다이얼로그
    /// </summary>
    /// <param name="AText">질문 본문.</param>
    /// <returns>mrYes / mrNo / mrCancel</returns>
    class function YesNoCancel(const AText: string): Integer;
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
