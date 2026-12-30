{ 찾기·바꾸기 <b>대화상자</b> — 베이스가 주는 기본 화면.

  주의: <b>앱마다 이것을 다시 만들고 있었다.</b> 저장소에 다섯 벌이 있고(LumiMD·LumiSource 둘·
  SCStock·SCReport) 컴포넌트 저장소 안에만도 두 벌이다. 찾을 칸 하나, 바꿀 칸 하나,
  체크박스 몇 개, 단추 넉 대 — 매번 같은 것을 짓고 매번 같은 실수를 한다.

  주의: <b>동작은 여기 없다.</b> 무엇을 찾고 어떻게 바꾸는지는 <c>TEditorFindController</c>
  가 안다. 이 유닛은 <b>그 값을 받아 적는 칸</b>과 <b>누르면 부를 단추</b>뿐이다. 그래서
  같은 컨트롤러를 인라인 막대나 사이드바가 그대로 쓸 수 있다.

  주의: <b>모덜리스로 띄운다</b>(<c>Show</c>). 찾기 창은 띄워 둔 채로 본문을 고치는 것이 정상이라
  <c>ShowModal</c> 로 만들면 쓸 수 없다. 그래서 <b>부르는 쪽이 수명을 쥔다</b> — 창을 필드에
  들고 있다가 폼과 함께 버린다(<c>Execute</c> 를 두지 않은 까닭이다).

  주의: <b>고치려면 두 갈래</b>: 칸을 더하거나 배치를 바꾸려면 이 클래스를 상속해
  <c>CreateControls</c> 를 덮고, 찾는 방식을 바꾸려면 <c>TEditorFindController</c> 를 덮어
  <see cref="TEditorFindDialog.Controller"/> 로 넘긴다. }
unit Vcl.TextEditor.FindDialog;

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Buttons,
  Vcl.CheckControls,
  Vcl.ComboBox,
  Vcl.DialogFooter,
  Vcl.Edit,
  Vcl.Forms,
  Vcl.Labels,
  Vcl.TextEditor.Find;
{$ENDREGION}

type
  /// <summary>창이 무엇을 보여 줄 것인가.</summary>
  TFindDialogMode = (
    /// <summary>찾기만 — 바꿀 칸과 바꾸기 단추를 감춘다.</summary>
    sfmFind,
    /// <summary>찾기와 바꾸기.</summary>
    sfmReplace
  );

  TEditorFindDialog = class;

  /// <summary>찾기 창의 <b>종류</b> — 앱이 제 창으로 갈아 끼울 때 쓴다.</summary>
  /// <remarks>주의: <see cref="TCodeEditor.FindDialogClass"/> 에 넣으면 그 편집기가 이 종류로
  ///   창을 만든다. 파생은 <c>CreateFor</c> 를 그대로 물려받으므로 생성자를 다시 쓸 필요가 없다.</remarks>
  TEditorFindDialogClass = class of TEditorFindDialog;

  /// <summary>찾기·바꾸기 대화상자.</summary>
  TEditorFindDialog = class(TReadyDialog)
  private
    FBtnCount: TButton;
    FBtnNext: TButton;
    FBtnPrevious: TButton;
    FBtnReplace: TButton;
    FBtnReplaceAll: TButton;
    FChkCase: TCheckBox;
    FChkSelection: TCheckBox;
    FChkWholeWords: TCheckBox;
    FChkWrap: TCheckBox;
    FCmbEngine: TComboBox;
    FController: TEditorFindController;
    FEditFind: TEdit;
    FEditReplace: TEdit;
    FLblReplace: TLabel;
    FLblStatus: TLabel;
    FMode: TFindDialogMode;
    FOwnsController: Boolean;
    procedure CountClick(ASender: TObject);
    procedure NextClick(ASender: TObject);
    procedure PreviousClick(ASender: TObject);
    procedure ReplaceAllClick(ASender: TObject);
    procedure ReplaceClick(ASender: TObject);
    procedure StatusChanged(ASender: TObject; const AText: string; AFound: Boolean);
  protected
    procedure CreateControls; override;
    procedure DoClose(var AAction: TCloseAction); override;
    /// <summary>칸에 적힌 것을 컨트롤러로 옮긴다.</summary>
    /// <remarks>주의: <b>단추마다 부른다.</b> 체크박스가 바뀔 때만 옮기면, 글자를 치고 곧바로
    ///   <c>Enter</c> 를 누르는 흐름에서 <b>한 글자 전</b> 값으로 찾는다.</remarks>
    procedure PullFromControls; virtual;
    /// <summary>컨트롤러의 값을 칸에 적는다(창을 열 때).</summary>
    procedure PushToControls; virtual;
  public
    /// <summary>컨트롤러를 받아 만든다.</summary>
    /// <param name="AController">쓸 컨트롤러. <c>nil</c> 이면 창이 아무 일도 하지 않는다.</param>
    /// <param name="AMode">찾기만 보일지, 바꾸기까지 보일지.</param>
    /// <param name="AOwnsController">True 면 창이 없어질 때 컨트롤러도 버린다.</param>
    /// <remarks>
    ///   주의: <b>컨트롤러를 밖에서 받는 까닭</b>: 인라인 막대·사이드바가 <b>같은 것</b>을 써야
    ///   찾던 말과 옵션이 화면을 옮겨도 이어진다. 창이 제 것을 만들면 창을 닫을 때마다 잃는다.
    /// </remarks>
    constructor CreateFor(AController: TEditorFindController;
      AMode: TFindDialogMode = sfmReplace; AOwnsController: Boolean = False); reintroduce;
    destructor Destroy; override;

    /// <summary>창을 띄우고 찾을 칸에 포커스를 준다.</summary>
    /// <param name="AInitialText">찾을 칸에 미리 적을 글자(보통 편집기에서 고른 것). 비우면 그대로 둔다.</param>
    /// <remarks>주의: <b>모덜리스다</b> — 이 함수는 곧바로 돌아온다. 창은 부르는 쪽이 들고 있어야 한다.</remarks>
    procedure ShowFor(const AInitialText: string = '');

    /// <summary>쓰고 있는 컨트롤러.</summary>
    property Controller: TEditorFindController read FController;
    /// <summary>찾기만인가 바꾸기까지인가.</summary>
    property Mode: TFindDialogMode read FMode;
  end;

resourcestring
  STextEditorFindDialogCaption = '찾기 및 바꾸기';
  STextEditorFindDialogTabFind = '찾기';
  STextEditorFindDialogLabelCaption = '찾을 말';
  STextEditorFindDialogEditFindTextHint = '찾을 말을 적으십시오';
  STextEditorFindDialogLblReplaceCaption = '바꿀 말';
  STextEditorFindDialogChkCaseCaption = '대소문자 구분(&C)';
  STextEditorFindDialogChkWholeWordsCaption = '단어 단위(&W)';
  STextEditorFindDialogChkWrapCaption = '끝에서 처음으로(&R)';
  STextEditorFindDialogChkSelectionCaption = '고른 자리에서만(&S)';
  STextEditorFindDialogLabel2Caption = '방식';
  STextEditorFindDialogModePlainText = '글자 그대로';
  STextEditorFindDialogModeUnescape = '이스케이프 풀기';
  STextEditorFindDialogModeRegex = '정규식';
  STextEditorFindDialogModeWildcard = '와일드카드';
  STextEditorFindDialogBtnNext = '다음 찾기';
  STextEditorFindDialogBtnPrevious = '이전 찾기';
  STextEditorFindDialogBtnCount = '모두 세기';
  STextEditorFindDialogBtnReplace = '바꾸기';
  STextEditorFindDialogBtnReplaceAll = '모두 바꾸기';
  STextEditorFindDialogMatchCountFormat = '%d 군데 있습니다.';

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  System.UITypes,
  Winapi.Windows,   { MulDiv — 96DPI 논리값을 지금 배율로 }
  Vcl.Themes,
  System.Lang;
{$ENDREGION}

const
  { 96DPI 기준 논리값 — 쓰는 자리에서 배율로 올린다. }
  DLG_W = 420;
  ROW_H = 26;
  GAP = 8;
  LABEL_W = 64;

{$REGION 'TEditorFindDialog'}

constructor TEditorFindDialog.CreateFor(AController: TEditorFindController;
  AMode: TFindDialogMode; AOwnsController: Boolean);
begin
  { 주의: <b>인자·크기를 먼저 정하고 나서 CreateControls 가 불린다</b>(TCustomForm 규약) —
    그래서 여기서 세운 값을 그쪽이 읽을 수 있다. }
  inherited CreateNew(nil);

  FController := AController;
  FMode := AMode;
  FOwnsController := AOwnsController;

  Width := ScaleValue(DLG_W);

  if AMode = sfmReplace then
  begin
    SetTitle(SRes(@STextEditorFindDialogCaption));
  end
  else
  begin
    SetTitle(SRes(@STextEditorFindDialogTabFind));
  end;

  if Assigned(FController) then
  begin
    FController.OnStatus := StatusChanged;
  end;
end;

destructor TEditorFindDialog.Destroy;
begin
  if Assigned(FController) then
  begin
    { 주의: <b>콜백을 먼저 끊는다</b> — 컨트롤러가 더 오래 살면 없어진 창의 라벨을 만진다. }
    FController.OnStatus := nil;

    if FOwnsController then
    begin
      FController.Free;
    end;
  end;

  inherited;
end;

procedure TEditorFindDialog.CreateControls;
begin
  var LGap := ScaleValue(GAP);
  var LRow := ScaleValue(ROW_H);
  var LLabelW := ScaleValue(LABEL_W);

  { ── 단추 ── 먼저 만든다: 단추 줄이 들어갈 폭이 창 폭을 정한다.
    주의: <b>푸터를 쓰되 기본 단추는 「닫기」 하나다.</b> 찾기 창의 단추는 <b>창을 닫지 않는</b>
      것들이라(다음·바꾸기) <c>dbOK</c> 의 자리가 아니다 — 그것들은 왼쪽 보조 단추로 간다. }
  var LFooter := TDialogFooter.Create(Self, [dbClose]);

  FBtnNext := LFooter.AddLeftButton(SRes(@STextEditorFindDialogBtnNext), NextClick);
  { 찾을 말을 적고 치는 Enter }
  FBtnNext.Default := True;
  FBtnPrevious := LFooter.AddLeftButton(SRes(@STextEditorFindDialogBtnPrevious), PreviousClick);
  FBtnCount := LFooter.AddLeftButton(SRes(@STextEditorFindDialogBtnCount), CountClick);

  if FMode = sfmReplace then
  begin
    FBtnReplace := LFooter.AddLeftButton(SRes(@STextEditorFindDialogBtnReplace), ReplaceClick);
    FBtnReplaceAll := LFooter.AddLeftButton(SRes(@STextEditorFindDialogBtnReplaceAll), ReplaceAllClick);
  end;

  { 주의: <b>단추가 다 들어가는 폭</b>. 푸터는 한 줄의 단추를 모두 같은 폭(가장 넓은 글자)으로 세우고, 넘치면 폭을 줄여
    글자를 자른다 — 바꾸기 창의 여섯 단추가 420 에 들어가지 않아 겹치고 「닫기」가 창 밖으로 나갔다. }
  var LButtonW := ScaleValue(88);
  var LButtonCount := 0;
  for var I := 0 to LFooter.ControlCount - 1 do
  begin
    if (LFooter.Controls[I] is TButton) and LFooter.Controls[I].Visible then
    begin
      Inc(LButtonCount);
      LButtonW := Max(LButtonW, TButton(LFooter.Controls[I]).PreferredWidth);
    end;
  end;
  var LPad := ScaleValue(ContentPadding);
  Width := Max(ScaleValue(DLG_W), LButtonCount * LButtonW + (LButtonCount - 1) * ScaleValue(10) +
    2 * (LPad + ContentPanel.Margins.Left) + (Width - ClientWidth));

  { 주의: <b>본문은 패널의 안쪽 여백 안에</b>. 좌표로 놓는 컨트롤에는 패널의 Padding 이 닿지 않는다 — 0 에 놓으면
    라벨이 테두리에 붙고 칸이 창 끝까지 나가며, 푸터가 「본문이 시작하는 자리」로 칸의 왼쪽 끝(라벨 뒤)을 재어
    단추 줄이 그만큼 안으로 밀렸다. }
  var LLeft := LPad;
  var LRight := ContentPanel.ClientWidth - LPad;
  var LWide := LRight - LLeft;
  var LY := LPad;

  { ── 찾을 말 ── }
  var LLabel := TLabel.Create(Self);
  LLabel.Parent := ContentPanel;
  LLabel.SetBounds(LLeft, LY + ScaleValue(4), LLabelW, LRow);
  LLabel.Caption := SRes(@STextEditorFindDialogLabelCaption);

  FEditFind := TEdit.Create(Self);
  FEditFind.Parent := ContentPanel;
  FEditFind.SetBounds(LLeft + LLabelW, LY, LWide - LLabelW, LRow);
  FEditFind.TextHint := SRes(@STextEditorFindDialogEditFindTextHint);

  Inc(LY, LRow + LGap);

  { ── 바꿀 말 ── }
  FLblReplace := TLabel.Create(Self);
  FLblReplace.Parent := ContentPanel;
  FLblReplace.SetBounds(LLeft, LY + ScaleValue(4), LLabelW, LRow);
  FLblReplace.Caption := SRes(@STextEditorFindDialogLblReplaceCaption);

  FEditReplace := TEdit.Create(Self);
  FEditReplace.Parent := ContentPanel;
  FEditReplace.SetBounds(LLeft + LLabelW, LY, LWide - LLabelW, LRow);

  { 주의: 찾기 전용이면 <b>감추고 자리도 거둔다</b> — 보이지 않는 빈 줄이 남으면 창이 이유 없이 크다. }
  FLblReplace.Visible := FMode = sfmReplace;
  FEditReplace.Visible := FMode = sfmReplace;

  if FMode = sfmReplace then
  begin
    Inc(LY, LRow + LGap);
  end;

  { ── 옵션 두 줄 ── }
  var LHalf := (LWide - LGap) div 2;

  FChkCase := TCheckBox.Create(Self);
  FChkCase.Parent := ContentPanel;
  FChkCase.SetBounds(LLeft, LY, LHalf, LRow);
  FChkCase.Caption := SRes(@STextEditorFindDialogChkCaseCaption);

  FChkWholeWords := TCheckBox.Create(Self);
  FChkWholeWords.Parent := ContentPanel;
  FChkWholeWords.SetBounds(LLeft + LHalf + LGap, LY, LHalf, LRow);
  FChkWholeWords.Caption := SRes(@STextEditorFindDialogChkWholeWordsCaption);

  Inc(LY, LRow);

  FChkWrap := TCheckBox.Create(Self);
  FChkWrap.Parent := ContentPanel;
  FChkWrap.SetBounds(LLeft, LY, LHalf, LRow);
  FChkWrap.Caption := SRes(@STextEditorFindDialogChkWrapCaption);

  FChkSelection := TCheckBox.Create(Self);
  FChkSelection.Parent := ContentPanel;
  FChkSelection.SetBounds(LLeft + LHalf + LGap, LY, LHalf, LRow);
  FChkSelection.Caption := SRes(@STextEditorFindDialogChkSelectionCaption);

  Inc(LY, LRow + LGap);

  { ── 찾는 방식 ── }
  var LLabel2 := TLabel.Create(Self);
  LLabel2.Parent := ContentPanel;
  LLabel2.SetBounds(LLeft, LY + ScaleValue(4), LLabelW, LRow);
  LLabel2.Caption := SRes(@STextEditorFindDialogLabel2Caption);

  FCmbEngine := TComboBox.Create(Self);
  FCmbEngine.Parent := ContentPanel;
  FCmbEngine.SetBounds(LLeft + LLabelW, LY, LHalf, LRow);
  FCmbEngine.Style := cbsDropDownList;
  FCmbEngine.Items.Add(SRes(@STextEditorFindDialogModePlainText));
  FCmbEngine.Items.Add(SRes(@STextEditorFindDialogModeUnescape));
  FCmbEngine.Items.Add(SRes(@STextEditorFindDialogModeRegex));
  FCmbEngine.Items.Add(SRes(@STextEditorFindDialogModeWildcard));
  FCmbEngine.ItemIndex := 0;

  Inc(LY, LRow + LGap);

  { ── 상태 한 줄 ── }
  FLblStatus := TLabel.Create(Self);
  FLblStatus.Parent := ContentPanel;
  FLblStatus.SetBounds(LLeft, LY, LWide, LRow);
  FLblStatus.AutoSize := False;
  FLblStatus.Caption := '';

  Inc(LY, LRow);

  { 주의: <b>창 높이를 본문에 맞춘다</b> — 본문 판은 alClient 라 제 높이를 정하지 못한다. 그대로 두면 창이 처음
    크기대로 남아 옵션 아래가 비었다. }
  ClientHeight := LY + LPad + LFooter.Height + ContentPanel.Margins.Bottom;

  PushToControls;
end;

procedure TEditorFindDialog.DoClose(var AAction: TCloseAction);
begin
  { 주의: <b>닫을 때 강조를 지운다</b> — 편집기 안에 남으면 사용자가 지울 길이 없다. }
  if Assigned(FController) then
  begin
    FController.ClearHighlight;
  end;

  { 주의: 모덜리스라 <b>숨기기만</b> 한다 — 부르는 쪽이 같은 창을 다시 띄운다(찾던 말이 남는다). }
  AAction := caHide;

  inherited;
end;

procedure TEditorFindDialog.PullFromControls;
begin
  if not Assigned(FController) then
  begin
    Exit;
  end;

  FController.FindText := FEditFind.Text;
  FController.ReplaceText := FEditReplace.Text;
  FController.CaseSensitive := FChkCase.Checked;
  FController.WholeWords := FChkWholeWords.Checked;
  FController.WrapAround := FChkWrap.Checked;

  if FChkSelection.Checked then
  begin
    FController.Scope := sfsSelection;
  end
  else
  begin
    FController.Scope := sfsDocument;
  end;

  if FCmbEngine.ItemIndex >= 0 then
  begin
    FController.Engine := TFindEngine(FCmbEngine.ItemIndex);
  end;
end;

procedure TEditorFindDialog.PushToControls;
begin
  if not Assigned(FController) then
  begin
    Exit;
  end;

  FEditFind.Text := FController.FindText;
  FEditReplace.Text := FController.ReplaceText;
  FChkCase.Checked := FController.CaseSensitive;
  FChkWholeWords.Checked := FController.WholeWords;
  FChkWrap.Checked := FController.WrapAround;
  FChkSelection.Checked := FController.Scope = sfsSelection;
  FCmbEngine.ItemIndex := Ord(FController.Engine);
end;

procedure TEditorFindDialog.ShowFor(const AInitialText: string);
begin
  if (AInitialText <> '') and Assigned(FEditFind) then
  begin
    FEditFind.Text := AInitialText;
  end;

  { 주의: <b>여는 순간 이미 찾아 둔다.</b> 칸에 글자만 넣고 두면 <c>MatchCount</c> 가 0 이고
    강조도 없다 — 단어을 고르고 <c>Ctrl+F</c> 를 누른 사람은 <b>그 자리들이 이미 칠해져
    있기를</b> 기대한다. 단추를 눌러야 비로소 찾는 것은 한 박자 늦다.
    주의: 커서는 옮기지 않는다 — <c>CountAll</c> 은 자리만 모은다. }
  PullFromControls;

  if Assigned(FController) and (FController.FindText <> '') then
  begin
    CountClick(Self);
  end;

  Show;

  if Assigned(FEditFind) and FEditFind.CanFocus then
  begin
    FEditFind.SetFocus;
  end;
end;

procedure TEditorFindDialog.StatusChanged(ASender: TObject; const AText: string; AFound: Boolean);
begin
  if not Assigned(FLblStatus) then
  begin
    Exit;
  end;

  FLblStatus.Caption := AText;

  { 주의: 못 찾은 것은 <b>색으로</b>도 알린다 — 같은 자리에 같은 모양으로 글자만 바뀌면 눈이 놓친다. }
  if AFound then
  begin
    FLblStatus.Font.Color := Theme('text.secondary');
  end
  else
  begin
    FLblStatus.Font.Color := Theme('status.danger');
  end;
end;

procedure TEditorFindDialog.NextClick(ASender: TObject);
begin
  PullFromControls;

  if Assigned(FController) then
  begin
    FController.FindNext;
  end;
end;

procedure TEditorFindDialog.PreviousClick(ASender: TObject);
begin
  PullFromControls;

  if Assigned(FController) then
  begin
    FController.FindPrevious;
  end;
end;

procedure TEditorFindDialog.ReplaceClick(ASender: TObject);
begin
  PullFromControls;

  if Assigned(FController) then
  begin
    FController.ReplaceCurrent;
  end;
end;

procedure TEditorFindDialog.ReplaceAllClick(ASender: TObject);
begin
  PullFromControls;

  if Assigned(FController) then
  begin
    FController.ReplaceAll;
  end;
end;

procedure TEditorFindDialog.CountClick(ASender: TObject);
begin
  PullFromControls;

  if not Assigned(FController) then
  begin
    Exit;
  end;

  var LCount := FController.CountAll;

  StatusChanged(Self, SRes(@STextEditorFindDialogMatchCountFormat, [LCount]), LCount > 0);
end;

{$ENDREGION}

var
  FindDialogResStrings: array[0..19] of TResStringItem;

initialization
  FindDialogResStrings[0].Res := @STextEditorFindDialogCaption; FindDialogResStrings[0].Name := 'STextEditorFindDialogCaption';
  FindDialogResStrings[1].Res := @STextEditorFindDialogTabFind; FindDialogResStrings[1].Name := 'STextEditorFindDialogTabFind';
  FindDialogResStrings[2].Res := @STextEditorFindDialogLabelCaption; FindDialogResStrings[2].Name := 'STextEditorFindDialogLabelCaption';
  FindDialogResStrings[3].Res := @STextEditorFindDialogEditFindTextHint; FindDialogResStrings[3].Name := 'STextEditorFindDialogEditFindTextHint';
  FindDialogResStrings[4].Res := @STextEditorFindDialogLblReplaceCaption; FindDialogResStrings[4].Name := 'STextEditorFindDialogLblReplaceCaption';
  FindDialogResStrings[5].Res := @STextEditorFindDialogChkCaseCaption; FindDialogResStrings[5].Name := 'STextEditorFindDialogChkCaseCaption';
  FindDialogResStrings[6].Res := @STextEditorFindDialogChkWholeWordsCaption; FindDialogResStrings[6].Name := 'STextEditorFindDialogChkWholeWordsCaption';
  FindDialogResStrings[7].Res := @STextEditorFindDialogChkWrapCaption; FindDialogResStrings[7].Name := 'STextEditorFindDialogChkWrapCaption';
  FindDialogResStrings[8].Res := @STextEditorFindDialogChkSelectionCaption; FindDialogResStrings[8].Name := 'STextEditorFindDialogChkSelectionCaption';
  FindDialogResStrings[9].Res := @STextEditorFindDialogLabel2Caption; FindDialogResStrings[9].Name := 'STextEditorFindDialogLabel2Caption';
  FindDialogResStrings[10].Res := @STextEditorFindDialogModePlainText; FindDialogResStrings[10].Name := 'STextEditorFindDialogModePlainText';
  FindDialogResStrings[11].Res := @STextEditorFindDialogModeUnescape; FindDialogResStrings[11].Name := 'STextEditorFindDialogModeUnescape';
  FindDialogResStrings[12].Res := @STextEditorFindDialogModeRegex; FindDialogResStrings[12].Name := 'STextEditorFindDialogModeRegex';
  FindDialogResStrings[13].Res := @STextEditorFindDialogModeWildcard; FindDialogResStrings[13].Name := 'STextEditorFindDialogModeWildcard';
  FindDialogResStrings[14].Res := @STextEditorFindDialogBtnNext; FindDialogResStrings[14].Name := 'STextEditorFindDialogBtnNext';
  FindDialogResStrings[15].Res := @STextEditorFindDialogBtnPrevious; FindDialogResStrings[15].Name := 'STextEditorFindDialogBtnPrevious';
  FindDialogResStrings[16].Res := @STextEditorFindDialogBtnCount; FindDialogResStrings[16].Name := 'STextEditorFindDialogBtnCount';
  FindDialogResStrings[17].Res := @STextEditorFindDialogBtnReplace; FindDialogResStrings[17].Name := 'STextEditorFindDialogBtnReplace';
  FindDialogResStrings[18].Res := @STextEditorFindDialogBtnReplaceAll; FindDialogResStrings[18].Name := 'STextEditorFindDialogBtnReplaceAll';
  FindDialogResStrings[19].Res := @STextEditorFindDialogMatchCountFormat; FindDialogResStrings[19].Name := 'STextEditorFindDialogMatchCountFormat';
  RegisterLangStrings('Vcl.TextEditor.FindDialog', FindDialogResStrings);

finalization
  UnregisterLangStrings(FindDialogResStrings);

end.
