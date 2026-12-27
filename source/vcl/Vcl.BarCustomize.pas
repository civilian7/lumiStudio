{ 도구 모음 <b>사용자 지정</b> 대화상자 — 밴드와 단추를 켜고 끄고 차례를 바꾼다.

  주의: <b>왜 대화상자인가</b>: 「보기 ▸ 도구 모음」은 <b>밴드 단위</b>로만 껐다 켠다.
  단추가 아흔 개인 앱에서 그 단위는 너무 굵다 — 쓰지 않는 단추 서넛을 치우려고 밴드를
  통째로 꺼야 한다. DevExpress BarManager 의
  Customize 가 하는 일을 같은 자리에 둔다.

  주의: <b>저장 열쇠는 <c>TBarItem.Name</c> 이다 — 캡션이 아니다.</b> 캡션은 번역되고 문구가
  바뀐다. 이름이 없는 항목(구분선·간격)은 <b>목록에 내지 않는다</b> — 사용자가 고를 것도
  아니고 되돌릴 때 가릴 수도 없다(<c>Vcl.BarContainer.SaveLayout</c> 과 같은 규칙).

  주의: <b>고르는 즉시 반영한다</b>. 「확인」에 모아 두면 켜고 끌 때마다 결과를 볼 수 없어,
  <b>한 번에 하나씩</b> 시험해 보는 이 작업과 맞지 않는다. 되돌릴 길은 「기본값으로」다.

  주의: <b>순서는 단추에만</b> 둔다. 밴드의 차례는 툴바에서 <b>끌어다 놓는</b> 것이 이미 되고,
  그쪽이 눈으로 보면서 하는 일이라 더 낫다. }
unit Vcl.BarCustomize;

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.WinControls,
  Vcl.Bar,            { TToolBar · TToolItem }
  Vcl.BarContainer,
  Vcl.Buttons,
  Vcl.Forms,
  Vcl.HtmlText,       { HtmlTextToPlain — 힌트는 마크업이라 그대로 낼 수 없다 }
  Vcl.ListBox,
  Vcl.Themes;          { cdCompact — 밀도 }
{$ENDREGION}

type
  /// <summary>도구 모음 사용자 지정 대화상자.</summary>
  /// <remarks>주의: <see cref="Execute"/> 로 띄웁니다 — 생성자를 직접 부르지 마십시오.</remarks>
  TBarCustomizeDialog = class(TReadyDialog)
  private
    FContainer: TBarContainer;
    FBandList: TListBox;
    FItemList: TListBox;
    FDownButton: TButton;
    FUpButton: TButton;
    /// <summary>목록을 채우는 중인가 — 그때 오는 신호는 사용자의 뜻이 아니다.</summary>
    FFilling: Boolean;
    function  CurrentBar: TToolBar;
    procedure BandChecked(ASender: TObject; AIndex: Integer);
    procedure BandSelected(ASender: TObject; AIndex: Integer);
    procedure FillBands;
    procedure FillItems;
    procedure ItemChecked(ASender: TObject; AIndex: Integer);
    procedure MoveClick(ASender: TObject);
    procedure ResetClick(ASender: TObject);
    procedure UpdateButtons;
  protected
    procedure CreateControls; override;
  public
    /// <summary>대화상자를 만듭니다. <see cref="Execute"/> 가 씁니다.</summary>
    /// <param name="AContainer">꾸밀 툴바 컨테이너.</param>
    constructor CreateFor(AContainer: TBarContainer); reintroduce;

    /// <summary>사용자 지정 대화상자를 띄웁니다.</summary>
    /// <param name="AContainer">꾸밀 툴바 컨테이너. <c>nil</c> 이면 아무 일도 하지 않습니다.</param>
    /// <returns>사용자가 <b>무엇이든 바꿨으면</b> True — 호스트가 <c>SaveLayout</c> 으로
    ///   저장할 자리입니다.</returns>
    /// <remarks>
    ///   주의: <b>바꾼 것은 즉시 반영됩니다</b> — 닫기는 「끝냈다」는 뜻일 뿐 「적용」이 아닙니다.
    ///   그래서 <b>취소 단추를 두지 않습니다</b>: 되돌릴 길은 「기본값으로」입니다.
    /// </remarks>
    class function Execute(AContainer: TBarContainer): Boolean;
  end;

resourcestring
  SBarCustomizeTitle = '도구 모음 사용자 지정';
  SBarCustomizeResetToDefaultCaption = '기본값으로';
  SBarCustomizeLeftCapCaption = '도구 모음';
  SBarCustomizeUpButtonHint = '고른 단추를 한 칸 앞으로 옮깁니다.';
  SBarCustomizeDownButtonHint = '고른 단추를 한 칸 뒤로 옮깁니다.';
  SBarCustomizeRightCapCaption = '단추';

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.UITypes,
  Vcl.WinForms,
  System.CommonStrings,
  Vcl.DialogFooter,
  Vcl.Labels,
  Vcl.Panel,
  System.Lang;
{$ENDREGION}

const
  { 96DPI 논리값 — 쓰는 자리에서 ScaleValue 로 올린다. }
  DIALOG_WIDTH = 560;
  DIALOG_HEIGHT = 420;
  COLUMN_GAP = 12;
  MOVE_BUTTON_WIDTH = 32;

{ 툴팁 문자열에서 <b>제목만</b> 뽑아 평문으로 돌려준다.

  주의: <b>힌트는 평문이 아니라 마크업이다</b>(<c>HintText</c> 가 만든다). 그대로 목록에 내면
  <c>&lt;b&gt;새로 만들기&lt;/b&gt;  &lt;right&gt;&lt;kbd&gt;Ctrl+N&lt;/kbd&gt;&lt;/right&gt;</c> 이
  <b>글자 그대로</b> 나온다.

  주의: <b>태그만 걷어서는 모자란다.</b> 힌트의 짜임이
  <c>제목 + &lt;right&gt;단축키&lt;/right&gt; + &lt;hr&gt; + 설명</c> 이라, 전부 평문으로 풀면
  「다시 읽기탐색기가 보고 있는 폴더를…」처럼 세 가지가 한 칸에 뭉친다. 목록에 설 이름은
  <b>제목뿐</b>이므로 단축키와 설명이 시작되는 자리에서 먼저 자른다. }
function HintTitle(const AHint: string): string;
begin
  Result := AHint;

  var LLower := Result.ToLower;
  var LCut := Result.Length;

  { 넷 중 <b>가장 먼저</b> 나오는 자리에서 자른다 — 단축키가 없으면 <hr> 이, 설명이 없으면
    <right> 가 경계다. 어느 것도 없으면 제목만 있는 힌트라 그대로 쓴다. }
  for var LTag in ['<right', '<hr', '<br', #10] do
  begin
    var LAt := LLower.IndexOf(LTag);

    if (LAt >= 0) and (LAt < LCut) then
    begin
      LCut := LAt;
    end;
  end;

  Result := HtmlTextToPlain(Result.Substring(0, LCut)).Trim;
end;

{$REGION 'TBarCustomizeDialog'}

constructor TBarCustomizeDialog.CreateFor(AContainer: TBarContainer);
begin
  inherited CreateNew(nil);

  { 주의: 인자·크기·밀도는 생성자에서 — 이것이 끝나면 프레임워크가 CreateControls 를 부른다. }
  FContainer := AContainer;

  Width := ScaleValue(DIALOG_WIDTH);
  Height := ScaleValue(DIALOG_HEIGHT);
  Density := cdCompact;

  SetTitle(SRes(@SBarCustomizeTitle));
end;

class function TBarCustomizeDialog.Execute(AContainer: TBarContainer): Boolean;
begin
  Result := False;

  if not Assigned(AContainer) then
  begin
    Exit;
  end;

  var LBefore := AContainer.SaveLayout;
  var LForm := TBarCustomizeDialog.CreateFor(AContainer);
  try
    LForm.ShowModal;
  finally
    LForm.Free;
  end;

  { 주의: <b>바뀌었는지는 배치를 견줘서</b> 안다 — 켰다 껐다를 되풀이해 제자리로 돌아왔으면
    저장할 것이 없다. 대화상자 안에서 「변경됨」 표시를 들고 다니면 그것을 놓친다. }
  Result := AContainer.SaveLayout <> LBefore;
end;

procedure TBarCustomizeDialog.CreateControls;
begin
  { 주의: 단추 줄을 <b>먼저</b> 만든다 — 생성자가 alBottom 을 세우므로, 그 뒤에 만드는
    alClient 컨트롤이 남은 자리를 차지한다. 순서를 뒤집으면 본문이 푸터 자리까지 먹는다. }
  var LFooter := TDialogFooter.Create(Self, [dbOK]);
  LFooter.Density := cdCompact;
  LFooter.BtnOK.Caption := SRes(@SCommonClose);

  { 되돌리기는 <b>왼쪽</b>이다 — 창을 닫는 단추 옆에 두면 실수로 누른다. }
  if FContainer.DefaultLayout <> '' then
  begin
    LFooter.AddLeftButton(SRes(@SBarCustomizeResetToDefaultCaption), ResetClick);
  end;

  var LGap := ScaleValue(COLUMN_GAP);

  { ── 왼쪽: 도구 모음 ── }
  var LLeft := TPanel.Create(Self);
  LLeft.Parent := ContentPanel;
  LLeft.Align := alLeft;
  LLeft.Width := ScaleValue(180);

  var LLeftCap := TLabel.Create(Self);
  LLeftCap.Parent := LLeft;
  LLeftCap.Align := alTop;
  LLeftCap.Caption := SRes(@SBarCustomizeLeftCapCaption);
  LLeftCap.AutoSize := False;
  LLeftCap.Height := ScaleValue(20);

  FBandList := TListBox.Create(Self);
  FBandList.Parent := LLeft;
  FBandList.Align := alClient;
  FBandList.ShowCheckBoxes := True;
  { 여기서 고르는 것은 「보이는가」다 — 켜기/끄기가 스위치로 읽힌다. }
  FBandList.CheckStyle := lcsSwitch;
  FBandList.OnCheckClick := BandChecked;
  FBandList.OnSelect := BandSelected;

  { ── 가운데: 위/아래 단추 ── }
  { 주의: <b>양쪽에 틈을 둔다</b> — 폭을 <c>단추 + 한 틈</c> 으로 잡으면 단추의 <b>오른쪽 변이
    창 가장자리에 붙어</b> 잘린 것처럼 보인다. 왼쪽 틈은 목록과
    떼는 몫, 오른쪽 틈은 창 가장자리와 떼는 몫이라 둘 다 필요하다. }
  var LMid := TPanel.Create(Self);
  LMid.Parent := ContentPanel;
  LMid.Align := alRight;
  LMid.Width := ScaleValue(MOVE_BUTTON_WIDTH) + LGap * 2;

  { 주의: <b>글자 글리프(▲▼)가 아니라 아이콘이다.</b> 그 글자는 글꼴마다 크기·굵기가 달라
    <b>단추 가운데에 작게 찍히거나 잘려</b> 무엇을 누르는 것인지 흐려진다 — 나머지 화면이
    전부 SVG 아이콘인데 여기만 글자였다. }
  FUpButton := TButton.Create(Self);
  FUpButton.Parent := LMid;
  FUpButton.SetBounds(LGap, ScaleValue(28), ScaleValue(MOVE_BUTTON_WIDTH), ScaleValue(26));
  FUpButton.IconName := 'arrow-up';
  FUpButton.Hint := SRes(@SBarCustomizeUpButtonHint);
  FUpButton.Tag := -1;
  FUpButton.OnClick := MoveClick;

  FDownButton := TButton.Create(Self);
  FDownButton.Parent := LMid;
  FDownButton.SetBounds(LGap, ScaleValue(60), ScaleValue(MOVE_BUTTON_WIDTH), ScaleValue(26));
  FDownButton.IconName := 'arrow-down';
  FDownButton.Hint := SRes(@SBarCustomizeDownButtonHint);
  FDownButton.Tag := 1;
  FDownButton.OnClick := MoveClick;

  { ── 오른쪽: 고른 도구 모음의 단추 ── }
  var LRight := TPanel.Create(Self);
  LRight.Parent := ContentPanel;
  LRight.Align := alClient;
  LRight.AlignWithMargins := True;
  LRight.Margins.Left := LGap;
  LRight.Margins.Top := 0;
  LRight.Margins.Right := 0;
  LRight.Margins.Bottom := 0;

  var LRightCap := TLabel.Create(Self);
  LRightCap.Parent := LRight;
  LRightCap.Align := alTop;
  LRightCap.Caption := SRes(@SBarCustomizeRightCapCaption);
  LRightCap.AutoSize := False;
  LRightCap.Height := ScaleValue(20);

  FItemList := TListBox.Create(Self);
  FItemList.Parent := LRight;
  FItemList.Align := alClient;
  FItemList.ShowCheckBoxes := True;
  FItemList.CheckStyle := lcsSwitch;
  FItemList.OnCheckClick := ItemChecked;
  FItemList.OnSelect := BandSelected;

  { 주의: <b>탭 차례를 눈으로 읽는 차례에 맞춘다</b> — 「도구 모음 ▸ 단추 ▸ ▲▼」다.
    주의: 기본 차례는 <b>만든 차례</b>라, 위/아래 단추가 든 가운데 판을 먼저 만들므로
    그대로 두면 왼쪽 목록에서 Tab 을 누를 때 <b>오른쪽 목록을 건너뛰고 ▲ 로 간다</b>.
    주의: 만드는 차례를 바꾸지 않는 까닭: <c>alClient</c> 인 오른쪽 판은 <b>마지막에</b> 만들어야
    남은 자리를 차지한다(위 푸터의 같은 이유). 배치 차례와 탭 차례는 다른 것이므로 따로 적는다. }
  LRight.TabOrder := LMid.TabOrder;

  FillBands;
end;

function TBarCustomizeDialog.CurrentBar: TToolBar;
begin
  Result := nil;

  var LAt := FBandList.SelectedIndex;

  if (LAt < 0) or (LAt >= FBandList.Items.Count) then
  begin
    Exit;
  end;

  var LBand := TBarBand(FBandList.Items[LAt].Data);

  if Assigned(LBand) then
  begin
    Result := LBand.Bar;
  end;
end;

procedure TBarCustomizeDialog.FillBands;
begin
  FFilling := True;
  try
    FBandList.Items.Clear;

    for var I := 0 to FContainer.Bands.Count - 1 do
    begin
      var LBand := FContainer.Bands[I];

      { 식별자가 없는 밴드는 저장되지 않으므로 꾸밀 수도 없다(SaveLayout 과 같은 규칙). }
      if LBand.Key = '' then
      begin
        Continue;
      end;

      // 이름을 붙이지 않은 밴드(AddBand 만 한 것)는 식별자를 보인다 — 빈 줄로는 어느 툴바인지 알 수 없다.
      var LCaption := LBand.Caption;
      if LCaption = '' then
      begin
        LCaption := LBand.Key;
      end;

      var LItem := FBandList.Items.Add(LCaption);
      LItem.Checked := LBand.Visible;
      LItem.Data := LBand;
    end;

    if FBandList.Items.Count > 0 then
    begin
      FBandList.SelectedIndex := 0;
    end;
  finally
    FFilling := False;
  end;

  FillItems;
end;

procedure TBarCustomizeDialog.FillItems;
begin
  FFilling := True;
  try
    FItemList.Items.Clear;

    var LBar := CurrentBar;

    if Assigned(LBar) then
    begin
      { 주의: <c>ImageIndex</c> 는 <b>소유 바의</b> 이미지 리스트를 가리킨다 — 목록에 같은 것을 걸어야
        번호가 같은 그림을 짚는다. 밴드마다 다를 수 있으므로 채울 때마다 다시 건다.
        (SVG <c>IconName</c> 만 쓰는 바에서는 둘 다 nil·-1 이라 아무 일도 하지 않는다.) }
      FItemList.Images := LBar.Images;

      for var I := 0 to LBar.Items.Count - 1 do
      begin
        var LTool := LBar.Items[I];

        { 주의: 이름이 없는 것은 내지 않는다 — 구분선·간격이고, 저장할 열쇠도 없다(머리말 참조). }
        if LTool.Name = '' then
        begin
          Continue;
        end;

        { 주의: <b>힌트의 제목을 <u>먼저</u> 쓴다 — 캡션이 아니다.</b> 툴바의 캡션은 <b>좁은 자리에
          맞춘 표시</b>라 낱말이 아니라 기호일 수 있다(<c>```</c>·<c>—</c>). 목록은 그 단추가
          <b>무엇인지 읽는</b> 자리이므로, 사람이 읽으라고 쓴 힌트의 제목이 맞다.
          주의: 힌트가 없으면 캡션, 그것도 없으면 이름으로 내려간다 — 빈 줄은 내지 않는다. }
        var LText := HintTitle(LTool.Hint);

        if LText = '' then
        begin
          LText := LTool.GetDisplayCaption.Trim;
        end;

        if LText = '' then
        begin
          LText := LTool.Name;
        end;

        { 주의: <b>아이콘을 함께 낸다</b> — 목록에서 고른 줄이 툴바의 어느
          단추인지 <b>눈으로 맞춰야</b> 하는 창이다. 이름만 있으면 아흔 개 중에서 그 단추를
          찾느라 다시 툴바를 훑게 된다.
          주의: <c>GetDisplayIcon</c> 이다(<c>IconName</c> 이 아니라) — 캡션을 <c>GetDisplayCaption</c>
          으로 얻는 것과 같은 짝이라, <c>CommandName</c> 으로만 묶인 항목도 함께 따라온다. }
        var LItem := FItemList.Items.Add(LText, LTool.GetDisplayIcon);
        LItem.ImageIndex := LTool.ImageIndex;
        LItem.Checked := LTool.Visible;
        LItem.Data := LTool;
      end;
    end;

    if FItemList.Items.Count > 0 then
    begin
      FItemList.SelectedIndex := 0;
    end;
  finally
    FFilling := False;
  end;

  UpdateButtons;
end;

procedure TBarCustomizeDialog.BandChecked(ASender: TObject; AIndex: Integer);
begin
  if FFilling or (AIndex < 0) or (AIndex >= FBandList.Items.Count) then
  begin
    Exit;
  end;

  var LBand := TBarBand(FBandList.Items[AIndex].Data);

  if not Assigned(LBand) or not Assigned(LBand.Bar) then
  begin
    Exit;
  end;

  { 주의: 밴드째 감춘다 — 항목만 감추면 빈 밴드가 자리를 차지한 채 남는다. }
  FContainer.SetBandVisible(LBand.Bar, FBandList.Items[AIndex].Checked);
end;

procedure TBarCustomizeDialog.BandSelected(ASender: TObject; AIndex: Integer);
begin
  if FFilling then
  begin
    Exit;
  end;

  if ASender = FBandList then
  begin
    FillItems;

    Exit;
  end;

  UpdateButtons;
end;

procedure TBarCustomizeDialog.ItemChecked(ASender: TObject; AIndex: Integer);
begin
  if FFilling or (AIndex < 0) or (AIndex >= FItemList.Items.Count) then
  begin
    Exit;
  end;

  var LTool := TToolItem(FItemList.Items[AIndex].Data);

  if not Assigned(LTool) then
  begin
    Exit;
  end;

  { 세터가 툴바를 다시 그린다. 주의: 밴드 폭은 컨테이너가 정한다 — 다시 배치하지 않으면 켠 단추가 옛 폭에 잘리고 끈 자리가
    빈 채로 남는다(창 크기를 바꾸기 전까지). }
  LTool.Visible := FItemList.Items[AIndex].Checked;
  FContainer.Relayout;
end;

procedure TBarCustomizeDialog.MoveClick(ASender: TObject);
begin
  var LAt := FItemList.SelectedIndex;

  if (LAt < 0) or (LAt >= FItemList.Items.Count) then
  begin
    Exit;
  end;

  var LTool := TToolItem(FItemList.Items[LAt].Data);

  if not Assigned(LTool) then
  begin
    Exit;
  end;

  var LStep := TButton(ASender).Tag;
  var LNext := LAt + LStep;

  if (LNext < 0) or (LNext >= FItemList.Items.Count) then
  begin
    Exit;
  end;

  { 주의: <b>옮길 자리는 <u>이웃 항목의 실제 Index</u> 다</b> — 목록에는 이름 없는 항목
    (구분선·간격)이 빠져 있어, 목록의 칸 수와 컬렉션의 번호가 <b>같지 않다</b>.
    목록 번호로 옮기면 엉뚱한 자리로 간다. }
  var LNeighbour := TToolItem(FItemList.Items[LNext].Data);

  if not Assigned(LNeighbour) then
  begin
    Exit;
  end;

  LTool.Index := LNeighbour.Index;
  FContainer.Relayout;

  FillItems;
  FItemList.SelectedIndex := LNext;
  UpdateButtons;
end;

procedure TBarCustomizeDialog.ResetClick(ASender: TObject);
begin
  FContainer.RestoreDefaultLayout;
  FillBands;
end;

procedure TBarCustomizeDialog.UpdateButtons;
begin
  var LAt := FItemList.SelectedIndex;
  var LCount := FItemList.Items.Count;

  FUpButton.Enabled := (LAt > 0) and (LCount > 1);
  FDownButton.Enabled := (LAt >= 0) and (LAt < LCount - 1);
end;

{$ENDREGION}

var
  BarCustomizeResStrings: array[0..5] of TResStringItem;

initialization
  BarCustomizeResStrings[0].Res := @SBarCustomizeTitle; BarCustomizeResStrings[0].Name := 'SBarCustomizeTitle';
  BarCustomizeResStrings[1].Res := @SBarCustomizeResetToDefaultCaption; BarCustomizeResStrings[1].Name := 'SBarCustomizeResetToDefaultCaption';
  BarCustomizeResStrings[2].Res := @SBarCustomizeLeftCapCaption; BarCustomizeResStrings[2].Name := 'SBarCustomizeLeftCapCaption';
  BarCustomizeResStrings[3].Res := @SBarCustomizeUpButtonHint; BarCustomizeResStrings[3].Name := 'SBarCustomizeUpButtonHint';
  BarCustomizeResStrings[4].Res := @SBarCustomizeDownButtonHint; BarCustomizeResStrings[4].Name := 'SBarCustomizeDownButtonHint';
  BarCustomizeResStrings[5].Res := @SBarCustomizeRightCapCaption; BarCustomizeResStrings[5].Name := 'SBarCustomizeRightCapCaption';
  RegisterLangStrings('Vcl.BarCustomize', BarCustomizeResStrings);

finalization
  UnregisterLangStrings(BarCustomizeResStrings);

end.
