/// <summary>
///   인쇄 대화상자 — Windows 인쇄 창의 배치를 우리 스택으로 옮긴 것.
///   프린터 선택·상태·인쇄 범위·매수를 한 화면에서 받습니다.
/// </summary>
/// <remarks>
///   <para>주의: OS 창(<c>TPrintDialog</c>)을 쓰지 않는 이유는 색·글꼴을 테마에 맞출 수 없기
///   때문입니다 — <c>Vcl.CommonDialogs</c> 유닛 머리말과 같은 이유입니다. 밝기 하나만 따라가는 창을
///   나머지 자체 대화상자 옆에 두면 그 창만 튄다.</para>
///
///   <para>배치는 Windows 인쇄 창을 그대로 따릅니다 — 위에 '프린터' 묶음(이름 콤보 + 속성
///   버튼 + 상태·종류·위치·설명 + 파일로 인쇄), 아래 왼쪽에 '인쇄 범위', 오른쪽에 '인쇄 매수'.
///   쓰던 사람이 다시 배우지 않아도 되게.</para>
///
///   <para>주의: '속성' 은 프린터 드라이버 창이 아니라 <c>TPrinterSetupDialog</c>(자체 구현)를
///   엽니다. 드라이버 창은 우리가 칠할 수 없고, 용지·방향·양면·색상은 이미 그쪽이 다룹니다.</para>
/// </remarks>
unit Vcl.PrintDialog;

interface

{$REGION 'uses'}
uses
  Vcl.PrinterSetupDialog,
  System.Classes,
  Vcl.WinControls,
  Vcl.Printers,
  Vcl.Buttons,
  Vcl.CheckControls,
  Vcl.ComboBox,
  Vcl.DialogFooter,
  Vcl.Edit,
  Vcl.Forms,       // TDialog — 자체 대화상자의 바탕
  Vcl.Labels,
  Vcl.Panel,
  Vcl.RangeControls,
  Vcl.Themes;      // cdCompact — 대화상자 밀도
{$ENDREGION}

type
  /// <summary>인쇄할 범위.</summary>
  TPrintDialogRange = (
    /// <summary>문서 전체.</summary>
    prAllPages,
    /// <summary>지정한 페이지 구간(<c>PageFrom</c>~<c>PageTo</c>).</summary>
    prPageRange,
    /// <summary>선택 영역만. 호출자가 선택을 넘겨 주지 않으면 고를 수 없습니다.</summary>
    prSelection,
    /// <summary>현재 페이지(<c>PageFrom = PageTo</c> = 현재 페이지). 호출자가 현재 페이지를 넘겨 주지 않으면 고를 수 없습니다.</summary>
    prCurrentPage,
    /// <summary>커서가 있는 줄부터 그 페이지 끝까지 — 반쯤 인쇄된 종이에 이어 찍을 때. 호출자가 허락할 때만 보입니다.</summary>
    prFromCursor
  );

  /// <summary>인쇄 대화상자가 돌려주는 값.</summary>
  TPrintResult = record
    /// <summary>인쇄를 눌렀으면 True. 취소면 나머지 필드는 의미가 없습니다.</summary>
    Confirmed: Boolean;
    /// <summary><c>Printer.Printers</c> 안의 인덱스. -1 이면 고르지 못했습니다.</summary>
    PrinterIndex: Integer;
    /// <summary>고른 프린터 이름.</summary>
    PrinterName: string;
    /// <summary>인쇄 범위.</summary>
    Range: TPrintDialogRange;
    /// <summary>시작 페이지(<c>Range</c> 가 <c>prPageRange</c>·<c>prCurrentPage</c> 일 때만).</summary>
    PageFrom: Integer;
    /// <summary>끝 페이지(<c>Range</c> 가 <c>prPageRange</c>·<c>prCurrentPage</c> 일 때만).</summary>
    PageTo: Integer;
    /// <summary>매수. 1 이상입니다.</summary>
    Copies: Integer;
    /// <summary>한 부씩 인쇄(collate).</summary>
    Collate: Boolean;
    /// <summary>인쇄 농도(%). 100 이 그대로입니다.</summary>
    InkLevel: Integer;
    /// <summary>파일로 인쇄.</summary>
    PrintToFile: Boolean;
    /// <summary>범위 안에서 홀수·짝수 페이지만 낼지. 「현재 페이지」 를 고르면 늘 <c>psAll</c> 입니다.</summary>
    PageSet: TPrintPageSet;
  end;

  /// <summary>테마를 따르는 인쇄 대화상자.</summary>
  TPrintDialog = class(TReadyDialog)
  private
    FBtnProps: TButton;
    FChkCollate: TCheckBox;
    FChkToFile: TCheckBox;
    FCmbPrinter: TComboBox;
    FEdtCopies: TEdit;
    FEdtFrom: TEdit;
    FEdtTo: TEdit;
    FFooter: TDialogFooter;
    FGrpCopies: TGroupBox;
    FGrpInk: TGroupBox;
    FGrpPrinter: TGroupBox;
    FGrpRange: TGroupBox;
    FLblComment: TLabel;
    FLblInk: TLabel;
    FLblLocation: TLabel;
    FLblStatus: TLabel;
    FLblType: TLabel;
    FRdoAll: TRadioButton;
    FRdoPages: TRadioButton;
    FRdoSelection: TRadioButton;
    FRdoCurrent: TRadioButton;
    FRdoFromCursor: TRadioButton;
    FCmbPageSet: TComboBox;
    FSldInk: TSlider;

    FCurrentPage: Integer;
    FHasSelection: Boolean;
    FMaxPage: Integer;
    FResult: TPrintResult;

    procedure BuildContent;
    /// <summary>고른 프린터의 상태·종류·위치·설명을 스풀러에서 읽어 채운다.</summary>
    procedure UpdatePrinterInfo;
    procedure CollectResult;
    procedure DoFooterClick(AButton: TDialogButton);
    procedure DoInkChange(ASender: TObject);
    procedure DoPrinterChange(ASender: TObject);
    procedure DoPropsClick(ASender: TObject);
    /// <summary>페이지 칸을 만지면 '페이지 지정' 이 저절로 켜진다(윈도우와 같은 동작).</summary>
    procedure DoPageEditChange(ASender: TObject);
    /// <summary>한 쪽만 찍는 「현재 페이지」 에서는 홀수·짝수를 고를 수 없게 한다.</summary>
    procedure DoRangeClick(ASender: TObject);
    procedure LoadPrinters;
    class function Ask(AMaxPage: Integer; AHasSelection: Boolean; ACurrentPage: Integer; AFromCursor: Boolean;
      AInkLevel: Integer; APageSet: TPrintPageSet): TPrintResult; static;
  protected
    procedure InitializeNewForm; override;
    procedure CreateControls; override;
  public
    /// <summary>인쇄 대화상자를 띄웁니다.</summary>
    /// <param name="AMaxPage">문서의 마지막 페이지. 0 이면 페이지 수를 모른다는 뜻입니다.</param>
    /// <param name="AHasSelection">
    ///   선택 영역이 있는지. False 면 '선택 영역' 을 고를 수 없게 막습니다 —
    ///   고를 수 있는데 아무 일도 안 일어나는 것보다 낫습니다.
    /// </param>
    /// <returns>사용자가 고른 값. 취소하면 <c>Confirmed = False</c>.</returns>
    class function Execute(AMaxPage: Integer = 0;
      AHasSelection: Boolean = False): TPrintResult; overload; static;
    /// <summary>현재 페이지·현재 줄부터도 고를 수 있는 인쇄 대화상자를 띄웁니다.</summary>
    /// <param name="AMaxPage">문서의 마지막 페이지. 0 이면 페이지 수를 모른다는 뜻입니다.</param>
    /// <param name="AHasSelection">선택 영역이 있는지.</param>
    /// <param name="ACurrentPage">현재 페이지(1부터). 0 이면 '현재 페이지' 를 고를 수 없습니다.</param>
    /// <param name="AFromCursor">True 면 '현재 줄부터' 를 보입니다. 호출자가 그 범위를 인쇄할 수 있을 때만 줍니다.</param>
    /// <param name="AInkLevel">농도의 처음 값(%).</param>
    /// <returns>사용자가 고른 값. 취소하면 <c>Confirmed = False</c>.</returns>
    /// <remarks>
    ///   주의: <c>AFromCursor</c> 에 기본값을 두지 않습니다. 셋째 값이 예전에는 농도였고 델파이용 SC 에서는 현재
    ///   페이지라, 정수 셋째 값까지만 준 호출이 컴파일되면 한쪽에서 뜻이 조용히 바뀝니다. 지금은 컴파일 오류가 납니다.
    /// </remarks>
    class function Execute(AMaxPage: Integer; AHasSelection: Boolean; ACurrentPage: Integer;
      AFromCursor: Boolean; AInkLevel: Integer = 100): TPrintResult; overload; static;
  end;

/// <summary>인쇄 대화상자를 띄워 어느 프린터로, 어떤 범위·매수로 보낼지 확인합니다.</summary>
/// <param name="AMaxPage">문서의 쪽 수(「끝」 칸의 처음 값). 모르면 0.</param>
/// <param name="AResult">고른 값 — 범위·매수·한 부씩은 호출자가 인쇄에 반영한다.</param>
/// <param name="AInkLevel">농도의 처음 값(%).</param>
/// <param name="ACurrentPage">현재 페이지(1부터). 0 이면 '현재 페이지' 를 고를 수 없다.</param>
/// <param name="APageSet">홀수·짝수의 처음 값.</param>
/// <returns>인쇄를 누르면 <c>True</c>, 취소하면 <c>False</c>.</returns>
/// <remarks>
///   고른 프린터를 <c>Vcl.Printers.Printer</c> 에 반영한 뒤 돌아온다 —
///   <c>TPrintJob.Print</c> 가 인쇄를 시작하기 전에 부른다.
/// </remarks>
function PrintConfirmPrinter(AMaxPage: Integer; out AResult: TPrintResult; AInkLevel: Integer = 100;
  ACurrentPage: Integer = 0; APageSet: TPrintPageSet = psAll): Boolean;

/// <summary>프린터 설정에서 고른 방향과 용지를 지금 고른 프린터(<c>Printer</c>)에 넣는다.</summary>
procedure ApplyPrinterSetup(const ASetup: TPrinterSetupResult);

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  Winapi.Windows,
  Winapi.WinSpool,
  Vcl.WinForms,
  Vcl.Direct2D,
  System.Lang;
{$ENDREGION}

const
  { 전부 96DPI 논리값 — 다이얼로그가 Scaled 라 표시할 때 배율이 붙는다. }
  { 주의: Width/Height 가 아니라 ClientWidth/ClientHeight 로 잡는다 — 앞엣것은 테두리·캡션을
    포함한 값이라 그만큼 안쪽이 좁아진다. 그 차이 때문에 오른쪽 그룹이 잘려 있었다.
    주의: 높이는 상수로 두지 않는다 — 푸터 높이가 밀도에 따라 달라져서, 숫자를 박아 두면
    밀도가 바뀔 때마다 아래가 잘린다. BuildContent 뒤에 실제 내용에서 계산한다. }
  CDLG_W      = 500;
  CPAD        = 12;   // 창 가장자리 ~ 그룹 상자
  CGRP_PAD    = 12;   // 그룹 상자 안쪽 여백
  CROW_H      = 24;   // 정보 줄 높이
  CCTRL_H     = 24;
  CLBL_W      = 56;   // '상태:' 같은 머리말 폭
  CGRP_TOP    = 24;   // 그룹 상자 캡션 아래 첫 줄
  CGRP_ROW    = 28;   // 그룹 상자 안 라디오/체크 줄 간격
  { 아래 두 그룹의 폭 — 범위 쪽이 '페이지 지정 처음[] 끝[]' 을 한 줄에 담아야 해서 넓다.
    합이 안쪽 폭(CDLG_W - CPAD*2)에서 사이 간격 12 를 뺀 값과 정확히 같아야 한다. }
  CGRP_RANGE_W  = 320;
  CGRP_COPIES_W = 144;
  CGRP_BOT_H    = 118;   // 아래 두 그룹의 높이(3줄 + 여백)
  CGRP_INK_H    = 60;    // 농도 묶음 높이
  CINK_STEP     = 5;
  CGRP_PRN_H    = 160;   // 프린터 묶음 높이(콤보 + 정보 4줄)

{$REGION 'TPrintDialog'}

procedure TPrintDialog.InitializeNewForm;
begin
  inherited;

  { 주의: 프린터 설정 대화상자와 같은 이유로 compact — cdNormal 은 콤보·에디트 글자를
    라벨보다 크게 만든다(TPrinterSetupDialog.InitializeNewForm 주석 참조). }
  Density := cdCompact;

  ClientWidth := CDLG_W;
  SetTitle(SLangDef('print.dialog.title', '인쇄'));
end;

{ 주의: 화면은 여기서 짓는다 — <c>InitializeNewForm</c> 은 배율이 확정되기 전이다(그때 핸들이
  생기면 <c>CurrentPPI</c> 와 실제 스케일이 어긋난다). 여기서는 <c>Sc()</c> 가 정확하다. }
procedure TPrintDialog.CreateControls;
begin
  inherited;

  BuildContent;

  { 내용 맨 아래 + 여백 + 푸터 = 안쪽 높이. 푸터는 이미 제 밀도로 크기를 잡은 뒤다. }
  ClientHeight := FGrpInk.Top + FGrpInk.Height + Sc(CPAD) + FFooter.Height;
  LoadPrinters;
  UpdatePrinterInfo;
end;

procedure TPrintDialog.BuildContent;
var
  LBody: TPanel;

  { 그룹 상자 안의 머리말 — '상태:' 처럼 값 왼쪽에 붙는 고정 문구. }
  function MakeCaption(AParent: TGroupBox; const ACaption: string; AX, AY: Integer): TLabel;
  begin
    Result := TLabel.Create(AParent);
    Result.Parent := AParent;
    Result.Caption := ACaption;
    Result.SetBounds(Sc(AX), Sc(AY), Sc(CLBL_W), Sc(20));
  end;

  { 그 오른쪽에 붙는 값 — 스풀러에서 읽어 채운다. }
  function MakeValue(AParent: TGroupBox; AX, AY, AW: Integer): TLabel;
  begin
    Result := TLabel.Create(AParent);
    Result.Parent := AParent;
    Result.Caption := '';
    Result.SetBounds(Sc(AX), Sc(AY), Sc(AW), Sc(20));
  end;

begin
  LBody := TPanel.Create(Self);
  LBody.Parent := Self;
  LBody.Align := alClient;   { 푸터가 alBottom 으로 제 영역을 빼 간다 }

  { ---- 프린터 묶음 ---- }
  FGrpPrinter := TGroupBox.Create(LBody);
  FGrpPrinter.Parent := LBody;
  FGrpPrinter.Caption := SLangDef('print.group.printer', '프린터');
  FGrpPrinter.SetBounds(Sc(CPAD), Sc(CPAD), Sc(CDLG_W - CPAD * 2), Sc(CGRP_PRN_H));

  { 주의: 96DPI 논리값으로 센다 — 아래 SetBounds 가 Sc() 로 올리므로, 여기서 이미 올라간
    <c>FGrpPrinter.Width</c> 를 쓰면 두 번 곱해진다. }
  var LInnerW := CDLG_W - CPAD * 2 - CGRP_PAD * 2;
  var LY := 22;

  MakeCaption(FGrpPrinter, SLangDef('print.field.name', '이름'), CGRP_PAD, LY + 4);

  { 속성 버튼은 오른쪽 끝에 붙이고, 콤보는 그 앞까지 늘린다. }
  var LPropsW := 76;
  FBtnProps := TButton.Create(FGrpPrinter);
  FBtnProps.Parent := FGrpPrinter;
  FBtnProps.Caption := SLangDef('print.button.props', '속성');
  FBtnProps.SetBounds(Sc(CGRP_PAD + LInnerW - LPropsW), Sc(LY), Sc(LPropsW), Sc(CCTRL_H));
  FBtnProps.OnClick := DoPropsClick;

  FCmbPrinter := TComboBox.Create(FGrpPrinter);
  FCmbPrinter.Parent := FGrpPrinter;
  FCmbPrinter.SetBounds(Sc(CGRP_PAD + CLBL_W), Sc(LY), Sc(LInnerW - CLBL_W - LPropsW - 8), Sc(CCTRL_H));
  FCmbPrinter.OnChange := DoPrinterChange;

  var LValX := CGRP_PAD + CLBL_W;
  var LValW := LInnerW - CLBL_W;

  LY := LY + CROW_H + 8;
  MakeCaption(FGrpPrinter, SLangDef('print.field.status', '상태'), CGRP_PAD, LY);
  FLblStatus := MakeValue(FGrpPrinter, LValX, LY, LValW);

  LY := LY + CROW_H;
  MakeCaption(FGrpPrinter, SLangDef('print.field.type', '종류'), CGRP_PAD, LY);
  FLblType := MakeValue(FGrpPrinter, LValX, LY, LValW);

  LY := LY + CROW_H;
  MakeCaption(FGrpPrinter, SLangDef('print.field.location', '위치'), CGRP_PAD, LY);
  FLblLocation := MakeValue(FGrpPrinter, LValX, LY, LValW);

  LY := LY + CROW_H;
  MakeCaption(FGrpPrinter, SLangDef('print.field.comment', '설명'), CGRP_PAD, LY);
  { 설명 줄 오른쪽은 '파일로 인쇄' 가 차지한다 — 윈도우와 같은 자리. }
  FChkToFile := TCheckBox.Create(FGrpPrinter);
  FChkToFile.Parent := FGrpPrinter;
  FChkToFile.Caption := SLangDef('print.field.tofile', '파일로 인쇄');
  FChkToFile.SetBounds(Sc(CGRP_PAD + LInnerW - 110), Sc(LY - 2), Sc(110), Sc(22));
  { 주의: 감춘다 — 인쇄 경로(VCL TPrinter·XPS 인쇄 작업)에 출력 파일을 지정하는 길이 없어, 체크해도 종이로 나갔다.
    PDF 로 남기려면 「Microsoft Print to PDF」 프린터를 고르거나 미리보기의 내보내기를 쓴다. }
  FChkToFile.Visible := False;

  FLblComment := MakeValue(FGrpPrinter, LValX, LY, LValW - 118);

  { ---- 인쇄 범위 ----
    라디오 셋을 세로로 쌓고, '페이지 지정' 줄 오른쪽에 처음/끝 칸을 붙인다(윈도우와 같다). }
  { 위와 같은 이유로 논리값이다 — 프린터 묶음 아래 12px. }
  var LGrpY := CPAD + CGRP_PRN_H + 12;

  FGrpRange := TGroupBox.Create(LBody);
  FGrpRange.Parent := LBody;
  FGrpRange.Caption := SLangDef('print.group.range', '인쇄 범위');
  FGrpRange.SetBounds(Sc(CPAD), Sc(LGrpY), Sc(CGRP_RANGE_W), Sc(CGRP_BOT_H));

  var LRangeW := CGRP_RANGE_W - CGRP_PAD * 2;
  var LRy := CGRP_TOP;

  { 오른쪽 칸 — 첫 줄은 '현재 페이지', 셋째 줄은 '현재 줄부터'. 왼쪽 라디오는 그 앞까지만. }
  var LHalfW := 140;
  var LRightX := CGRP_PAD + 150;
  FRdoAll := TRadioButton.Create(FGrpRange);
  FRdoAll.Parent := FGrpRange;
  FRdoAll.Caption := SLangDef('print.range.all', '모두');
  FRdoAll.SetBounds(Sc(CGRP_PAD), Sc(LRy), Sc(LHalfW), Sc(22));
  FRdoAll.Checked := True;
  FRdoAll.OnClick := DoRangeClick;
  FRdoCurrent := TRadioButton.Create(FGrpRange);
  FRdoCurrent.Parent := FGrpRange;
  FRdoCurrent.Caption := SLangDef('print.range.current', '현재 페이지');
  FRdoCurrent.SetBounds(Sc(LRightX), Sc(LRy), Sc(LRangeW - LRightX + CGRP_PAD), Sc(22));
  FRdoCurrent.OnClick := DoRangeClick;

  LRy := LRy + CGRP_ROW;
  FRdoPages := TRadioButton.Create(FGrpRange);
  FRdoPages.Parent := FGrpRange;
  FRdoPages.Caption := SLangDef('print.range.pages', '페이지 지정');
  { 주의: 글자가 들어갈 만큼 넉넉히 준다 — 라디오·라벨은 좁으면 조용히 말줄임표가 붙는다.
    '페이지 지정' 은 라디오 동그라미 몫까지 있어야 해서 112 다. 합계는 아래 주석 참조. }
  FRdoPages.SetBounds(Sc(CGRP_PAD), Sc(LRy), Sc(112), Sc(22));
  FRdoPages.OnClick := DoRangeClick;

  var LFromLbl := TLabel.Create(FGrpRange);
  LFromLbl.Parent := FGrpRange;
  LFromLbl.Caption := SLangDef('print.range.from', '처음');
  LFromLbl.SetBounds(Sc(CGRP_PAD + 118), Sc(LRy + 3), Sc(32), Sc(20));

  FEdtFrom := TEdit.Create(FGrpRange);
  FEdtFrom.Parent := FGrpRange;
  FEdtFrom.SetBounds(Sc(CGRP_PAD + 152), Sc(LRy), Sc(46), Sc(CCTRL_H));
  FEdtFrom.Text := '1';
  FEdtFrom.OnChange := DoPageEditChange;

  var LToLbl := TLabel.Create(FGrpRange);
  LToLbl.Parent := FGrpRange;
  LToLbl.Caption := SLangDef('print.range.to', '끝');
  LToLbl.SetBounds(Sc(CGRP_PAD + 204), Sc(LRy + 3), Sc(24), Sc(20));

  FEdtTo := TEdit.Create(FGrpRange);
  FEdtTo.Parent := FGrpRange;
  FEdtTo.SetBounds(Sc(CGRP_PAD + 230), Sc(LRy), Sc(46), Sc(CCTRL_H));   { 230+46=276 < 안쪽 폭 296 }
  FEdtTo.Text := '1';
  FEdtTo.OnChange := DoPageEditChange;

  { 선택 영역 — 호출자가 선택을 넘겨 줬을 때만 고를 수 있다. }
  LRy := LRy + CGRP_ROW;
  FRdoSelection := TRadioButton.Create(FGrpRange);
  FRdoSelection.Parent := FGrpRange;
  FRdoSelection.Caption := SLangDef('print.range.selection', '선택 영역');
  FRdoSelection.SetBounds(Sc(CGRP_PAD), Sc(LRy), Sc(LHalfW), Sc(22));
  FRdoSelection.OnClick := DoRangeClick;
  FRdoFromCursor := TRadioButton.Create(FGrpRange);
  FRdoFromCursor.Parent := FGrpRange;
  FRdoFromCursor.Caption := SLangDef('print.range.fromcursor', '현재 줄부터');
  FRdoFromCursor.SetBounds(Sc(LRightX), Sc(LRy), Sc(LRangeW - LRightX + CGRP_PAD), Sc(22));
  FRdoFromCursor.OnClick := DoRangeClick;

  { ---- 인쇄 매수 ---- }
  FGrpCopies := TGroupBox.Create(LBody);
  FGrpCopies.Parent := LBody;
  FGrpCopies.Caption := SLangDef('print.group.copies', '인쇄 매수');
  FGrpCopies.SetBounds(Sc(CPAD + CGRP_RANGE_W + 12), Sc(LGrpY), Sc(CGRP_COPIES_W), Sc(CGRP_BOT_H));

  var LCopiesLbl := TLabel.Create(FGrpCopies);
  LCopiesLbl.Parent := FGrpCopies;
  LCopiesLbl.Caption := SLangDef('print.field.copies', '매수');
  LCopiesLbl.SetBounds(Sc(CGRP_PAD), Sc(CGRP_TOP + 3), Sc(36), Sc(20));

  FEdtCopies := TEdit.Create(FGrpCopies);
  FEdtCopies.Parent := FGrpCopies;
  FEdtCopies.SetBounds(Sc(CGRP_PAD + 40), Sc(CGRP_TOP), Sc(56), Sc(CCTRL_H));
  FEdtCopies.Text := '1';

  { 둘째 줄 — 범위 안에서 홀수·짝수만(양면을 손으로 뒤집어 찍을 때). }
  FCmbPageSet := TComboBox.Create(FGrpCopies);
  FCmbPageSet.Parent := FGrpCopies;
  FCmbPageSet.Style := csDropDownList;
  FCmbPageSet.Items.Add(SLangDef('print.set.all', '모든 페이지'));
  FCmbPageSet.Items.Add(SLangDef('print.set.odd', '홀수 페이지'));
  FCmbPageSet.Items.Add(SLangDef('print.set.even', '짝수 페이지'));
  FCmbPageSet.ItemIndex := 0;
  FCmbPageSet.SetBounds(Sc(CGRP_PAD), Sc(CGRP_TOP + CGRP_ROW), Sc(CGRP_COPIES_W - CGRP_PAD * 2), Sc(CCTRL_H));

  FChkCollate := TCheckBox.Create(FGrpCopies);
  FChkCollate.Parent := FGrpCopies;
  FChkCollate.Caption := SLangDef('print.field.collate', '한 부씩 인쇄');
  FChkCollate.SetBounds(Sc(CGRP_PAD), Sc(CGRP_TOP + CGRP_ROW * 2), Sc(CGRP_COPIES_W - CGRP_PAD * 2), Sc(22));
  FChkCollate.Checked := True;

  { ---- 농도 ---- }
  FGrpInk := TGroupBox.Create(LBody);
  FGrpInk.Parent := LBody;
  FGrpInk.Caption := SLangDef('print.group.ink', '농도');
  FGrpInk.SetBounds(Sc(CPAD), Sc(LGrpY + CGRP_BOT_H + 12), Sc(CDLG_W - CPAD * 2), Sc(CGRP_INK_H));

  MakeCaption(FGrpInk, SLangDef('print.ink.light', '연하게'), CGRP_PAD, CGRP_TOP + 3);
  FSldInk := TSlider.Create(FGrpInk);
  FSldInk.Parent := FGrpInk;
  FSldInk.SetBounds(Sc(CGRP_PAD + CLBL_W), Sc(CGRP_TOP), Sc(LInnerW - CLBL_W * 2 - 56), Sc(CCTRL_H));
  FSldInk.Min := INK_LEVEL_MIN;
  FSldInk.Max := INK_LEVEL_MAX;
  FSldInk.Position := 100;
  FSldInk.OnChange := DoInkChange;
  MakeCaption(FGrpInk, SLangDef('print.ink.dark', '진하게'), CGRP_PAD + LInnerW - CLBL_W - 48, CGRP_TOP + 3);
  FLblInk := MakeValue(FGrpInk, CGRP_PAD + LInnerW - 44, CGRP_TOP + 3, 44);
  FLblInk.Alignment := taRightJustify;
  DoInkChange(nil);

  FFooter := TDialogFooter.Create(Self, [dbOK, dbCancel]);
  FFooter.OnClick := DoFooterClick;

  { 먼저 만든 「속성」이 아니라 프린터 칸에서 시작한다 — 뜨자마자 누른 Enter 가 인쇄여야 한다. }
  FBtnProps.TabOrder := FCmbPrinter.TabOrder;
  ActiveControl := FCmbPrinter;
end;

procedure TPrintDialog.LoadPrinters;
begin
  FCmbPrinter.ClearItems;

  var LDefIdx := 0;
  try
    for var I := 0 to Printer.Printers.Count - 1 do
    begin
      FCmbPrinter.AddItem(Printer.Printers[I], Printer.Printers[I]);
      if I = Printer.PrinterIndex then
      begin
        LDefIdx := I;
      end;
    end;
  except
    { 프린터가 하나도 없거나 스풀러가 죽어 있을 수 있다 — 빈 목록으로 둔다.
      여기서 예외를 올리면 인쇄를 부른 앱이 통째로 선다. }
  end;

  if FCmbPrinter.Count > 0 then
  begin
    FCmbPrinter.ItemIndex := LDefIdx;
  end;
end;

procedure TPrintDialog.UpdatePrinterInfo;
begin
  FLblStatus.Caption := '';
  FLblType.Caption := '';
  FLblLocation.Caption := '';
  FLblComment.Caption := '';

  if FCmbPrinter.ItemIndex < 0 then
  begin
    FLblStatus.Caption := SLangDef('print.status.noprinter', '설치된 프린터가 없습니다');
    Exit;
  end;

  var LName := FCmbPrinter.Items[FCmbPrinter.ItemIndex];

  { 스풀러에서 PRINTER_INFO_2 를 읽는다 — 종류(드라이버)·위치·설명·상태가 전부 여기 있다.
    두 번 부르는 관용구: 처음은 필요한 바이트 수를 물어보고, 두 번째에 실제로 채운다. }
  var LHandle: THandle := 0;
  if not OpenPrinter(PChar(LName), LHandle, nil) then
  begin
    FLblStatus.Caption := SLangDef('print.status.unknown', '상태를 읽을 수 없습니다');
    Exit;
  end;

  try
    var LNeeded: DWORD := 0;
    GetPrinter(LHandle, 2, nil, 0, @LNeeded);
    if LNeeded = 0 then
    begin
      Exit;
    end;

    var LBuf: TBytes;
    SetLength(LBuf, LNeeded);
    if not GetPrinter(LHandle, 2, @LBuf[0], LNeeded, @LNeeded) then
    begin
      Exit;
    end;

    var LInfo := PPrinterInfo2(@LBuf[0]);

    if LInfo.pDriverName <> nil then
    begin
      FLblType.Caption := LInfo.pDriverName;
    end;

    if LInfo.pLocation <> nil then
    begin
      FLblLocation.Caption := LInfo.pLocation;
    end;

    if LInfo.pComment <> nil then
    begin
      FLblComment.Caption := LInfo.pComment;
    end;

    { 상태 — 0 이면 '준비됨'. 그 밖은 흔한 것만 골라 말로 바꾼다(비트마스크라 여러 개가
      겹칠 수 있지만, 사람에게는 가장 급한 하나만 보여 주는 편이 읽힌다). }
    if (LInfo.Status and PRINTER_STATUS_OFFLINE) <> 0 then
    begin
      FLblStatus.Caption := SLangDef('print.status.offline', '오프라인');
    end
    else
    if (LInfo.Status and PRINTER_STATUS_ERROR) <> 0 then
    begin
      FLblStatus.Caption := SLangDef('print.status.error', '오류');
    end
    else
    if (LInfo.Status and PRINTER_STATUS_PAPER_OUT) <> 0 then
    begin
      FLblStatus.Caption := SLangDef('print.status.paperout', '용지 없음');
    end
    else
    if (LInfo.Status and PRINTER_STATUS_PAPER_JAM) <> 0 then
    begin
      FLblStatus.Caption := SLangDef('print.status.paperjam', '용지 걸림');
    end
    else
    if (LInfo.Status and PRINTER_STATUS_PAUSED) <> 0 then
    begin
      FLblStatus.Caption := SLangDef('print.status.paused', '일시 중지됨');
    end
    else
    begin
      FLblStatus.Caption := Format(SLangDef('print.status.ready', '준비됨 (대기 문서 %d개)'),
        [LInfo.cJobs]);
    end;
  finally
    ClosePrinter(LHandle);
  end;
end;

{ 용지 이름 → DEVMODE 용지 번호. 모르는 이름은 0(바꾸지 않는다). }
function PaperCodeOf(const AName: string): SmallInt;
begin
  Result := 0;
  if SameText(AName, 'A4') then
  begin
    Result := DMPAPER_A4;
  end
  else
  if SameText(AName, 'A3') then
  begin
    Result := DMPAPER_A3;
  end
  else
  if SameText(AName, 'Letter') then
  begin
    Result := DMPAPER_LETTER;
  end
  else
  if SameText(AName, 'Legal') then
  begin
    Result := DMPAPER_LEGAL;
  end
  else
  if SameText(AName, 'B5') then
  begin
    Result := DMPAPER_B5;
  end;
end;

procedure ApplyPrinterSetup(const ASetup: TPrinterSetupResult);
begin
  if Printer.Printers.Count = 0 then
  begin
    Exit;
  end;

  Printer.Orientation := ASetup.Orientation;

  var LCode := PaperCodeOf(ASetup.PaperSize);
  if LCode = 0 then
  begin
    Exit;
  end;

  { 용지는 VCL 프로퍼티가 없다 — 프린터의 DEVMODE 를 직접 고쳐 다시 넣는다(지금 고른 프린터에). }
  var LDevice, LDriver, LPort: array[0..MAX_PATH] of Char;
  var LMode: THandle;
  Printer.GetPrinter(LDevice, LDriver, LPort, LMode);
  if LMode = 0 then
  begin
    Exit;
  end;

  var LDev := PDeviceMode(GlobalLock(LMode));
  if LDev = nil then
  begin
    Exit;
  end;

  try
    LDev^.dmFields := LDev^.dmFields or DM_PAPERSIZE;
    LDev^.dmPaperSize := LCode;
  finally
    GlobalUnlock(LMode);
  end;

  Printer.SetPrinter(LDevice, LDriver, LPort, LMode);
end;

procedure TPrintDialog.DoInkChange(ASender: TObject);
begin
  { 끌면 5% 씩 — 가운데(100%)로 되돌리기 쉽다 }
  var LLevel := Round(FSldInk.Position / CINK_STEP) * CINK_STEP;
  if FSldInk.Position <> LLevel then
  begin
    FSldInk.Position := LLevel;
  end;

  FLblInk.Caption := Format('%d%%', [LLevel]);
end;

procedure TPrintDialog.DoPrinterChange(ASender: TObject);
begin
  UpdatePrinterInfo;
end;

procedure TPrintDialog.DoPropsClick(ASender: TObject);
begin
  { 주의: 드라이버 창이 아니라 자체 프린터 설정을 연다 — 용지·방향·양면·색상은 그쪽이 다루고,
    드라이버 창은 우리가 칠할 수 없다. }
  { 주의: 고른 용지·방향을 프린터에 반영한다 — 설정 창은 고른 값을 저장만 해서, 「가로」 를 골라도 세로로 나갔다. }
  var LSetup := TPrinterSetupDialog.Execute;
  if LSetup.Confirmed then
  begin
    ApplyPrinterSetup(LSetup);
    UpdatePrinterInfo;
  end;
end;

procedure TPrintDialog.DoPageEditChange(ASender: TObject);
begin
  { 페이지 칸에 손을 대면 '페이지 지정' 을 켜 준다 — 숫자를 고쳐 놓고 왜 전부 나오냐고
    묻게 되는 자리다(윈도우 인쇄 창도 같게 동작한다). }
  if not FRdoPages.Checked then
  begin
    FRdoPages.Checked := True;
  end;

  DoRangeClick(FRdoPages);
end;

procedure TPrintDialog.DoRangeClick(ASender: TObject);
begin
  FCmbPageSet.Enabled := not FRdoCurrent.Checked;
end;

procedure TPrintDialog.CollectResult;
begin
  FResult := Default(TPrintResult);
  FResult.Confirmed := True;
  FResult.PrinterIndex := FCmbPrinter.ItemIndex;
  if FResult.PrinterIndex >= 0 then
  begin
    FResult.PrinterName := FCmbPrinter.Items[FResult.PrinterIndex];
  end;

  FResult.Copies := StrToIntDef(FEdtCopies.Text, 1);
  if FResult.Copies < 1 then
  begin
    FResult.Copies := 1;
  end;

  FResult.Collate := FChkCollate.Checked;
  FResult.InkLevel := Round(FSldInk.Position);
  FResult.PrintToFile := FChkToFile.Checked;
  { 현재 페이지가 짝수인데 「홀수 페이지」 가 남아 있으면 한 장도 안 나온다. }
  if (FCmbPageSet.ItemIndex > 0) and not FRdoCurrent.Checked then
  begin
    FResult.PageSet := TPrintPageSet(FCmbPageSet.ItemIndex);
  end;

  if FRdoPages.Checked then
  begin
    FResult.Range := prPageRange;
    FResult.PageFrom := StrToIntDef(FEdtFrom.Text, 1);
    FResult.PageTo := StrToIntDef(FEdtTo.Text, FResult.PageFrom);

    if FResult.PageFrom < 1 then
    begin
      FResult.PageFrom := 1;
    end;

    { 거꾸로 넣었으면 바로잡는다 — 그대로 넘기면 한 장도 안 나온다. }
    if FResult.PageTo < FResult.PageFrom then
    begin
      FResult.PageTo := FResult.PageFrom;
    end;

    if (FMaxPage > 0) and (FResult.PageTo > FMaxPage) then
    begin
      FResult.PageTo := FMaxPage;
    end;
  end
  else
  if FRdoSelection.Checked then
  begin
    FResult.Range := prSelection;
  end
  else
  if FRdoCurrent.Checked then
  begin
    FResult.Range := prCurrentPage;
    FResult.PageFrom := FCurrentPage;
    FResult.PageTo := FCurrentPage;
  end
  else
  if FRdoFromCursor.Checked then
  begin
    FResult.Range := prFromCursor;
  end
  else
  begin
    FResult.Range := prAllPages;
  end;
end;

procedure TPrintDialog.DoFooterClick(AButton: TDialogButton);
begin
  case AButton of
    dbOK:
      begin
        CollectResult;
        ModalResult := mrOk;
      end;

    dbCancel:
      begin
        ModalResult := mrCancel;
      end;
  end;
end;

class function TPrintDialog.Execute(AMaxPage: Integer; AHasSelection: Boolean): TPrintResult;
begin
  Result := Ask(AMaxPage, AHasSelection, 0, False, 100, psAll);
end;

class function TPrintDialog.Execute(AMaxPage: Integer; AHasSelection: Boolean; ACurrentPage: Integer;
  AFromCursor: Boolean; AInkLevel: Integer): TPrintResult;
begin
  Result := Ask(AMaxPage, AHasSelection, ACurrentPage, AFromCursor, AInkLevel, psAll);
end;

class function TPrintDialog.Ask(AMaxPage: Integer; AHasSelection: Boolean; ACurrentPage: Integer; AFromCursor: Boolean;
  AInkLevel: Integer; APageSet: TPrintPageSet): TPrintResult;
begin
  Result := Default(TPrintResult);
  Result.PrinterIndex := -1;

  var LDlg := TPrintDialog.CreateNew(Application);
  try
    LDlg.FMaxPage := AMaxPage;
    LDlg.FHasSelection := AHasSelection;

    { 선택 영역이 없으면 고를 수 없게 — 눌리는데 아무 일도 안 일어나는 항목을 두지 않는다. }
    LDlg.FRdoSelection.Enabled := AHasSelection;
    LDlg.FCurrentPage := ACurrentPage;
    LDlg.FRdoCurrent.Enabled := ACurrentPage > 0;
    { 이어 찍기는 문서 쪽이 그 범위를 그릴 수 있어야 한다 — 못 하는 호출자에게는 아예 보이지 않는다. }
    LDlg.FRdoFromCursor.Visible := AFromCursor;
    LDlg.FCmbPageSet.ItemIndex := Ord(APageSet);
    LDlg.FSldInk.Position := if AInkLevel = 0 then 100 else AInkLevel;

    if AMaxPage > 0 then
    begin
      { 처음 값이다 — 사용자가 손댄 것처럼 「페이지 지정」 을 켜지 않는다 }
      LDlg.FEdtTo.OnChange := nil;
      LDlg.FEdtTo.Text := IntToStr(AMaxPage);
      LDlg.FEdtTo.OnChange := LDlg.DoPageEditChange;
    end;

    LDlg.ApplyFormTheme;
    if LDlg.ShowModal = mrOk then
    begin
      Result := LDlg.FResult;
    end;
  finally
    LDlg.Free;
  end;
end;

{$ENDREGION}

{ 주의: 인쇄 잡(TPrintJob.Print)이 인쇄 직전에 부른다. 고른 프린터를 여기서 Printer 에
  반영한다 — 대화상자는 고른 값을 돌려줄 뿐 프린터를 바꾸지 않는다. }
function PrintConfirmPrinter(AMaxPage: Integer; out AResult: TPrintResult; AInkLevel: Integer = 100;
  ACurrentPage: Integer = 0; APageSet: TPrintPageSet = psAll): Boolean;
begin
  var LResult := TPrintDialog.Ask(AMaxPage, False, ACurrentPage, False, AInkLevel, APageSet);
  AResult := LResult;
  Result := LResult.Confirmed;

  if Result and (LResult.PrinterIndex >= 0) and
    (LResult.PrinterIndex < Printer.Printers.Count) then
  begin
    Printer.PrinterIndex := LResult.PrinterIndex;
  end;
end;

initialization
  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TPrintDialog]);

end.
