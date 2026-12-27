/// <summary>프린터 설정 다이얼로그 — 시스템 다이얼로그 대신 자체 다크 테마 다이얼로그.
/// 프린터 / 용지 / 방향 / 매수 / 인쇄 범위 — 자주 쓰는 옵션만.
/// 고급 옵션 (드라이버 속성/양면/컬러)은 [속성...] 버튼으로 시스템 다이얼로그 호출.</summary>
unit Vcl.PrinterSetupDialog;

interface

uses
  System.SysUtils,
  System.Classes,
  Vcl.WinControls,
  Vcl.Printers,
  Vcl.Forms,
  Vcl.Panel,
  Vcl.Labels,
  Vcl.Edit,
  Vcl.CheckControls,
  Vcl.ComboBox,
  Vcl.DialogFooter;

type
  /// <summary>전체 페이지 또는 시작·끝 페이지로 지정한 구간.</summary>
  TPrinterRange = (prAll, prRange);
  /// <summary>단면 또는 긴 쪽·짧은 쪽 넘김 양면 인쇄.</summary>
  TPrinterDuplex = (pdSimplex, pdDuplexLong, pdDuplexShort);
  /// <summary>기본 색상 설정, 컬러 또는 흑백 인쇄.</summary>
  TPrinterColor = (pcDefault, pcColor, pcMono);

  /// <summary>사용자 확인 여부와 프린터, 용지, 방향, 매수, 페이지 범위, 양면 및 색상 설정.</summary>
  TPrinterSetupResult = record
    Confirmed: Boolean;
    PrinterIndex: Integer;       { -1 = 기본 프린터 }
    PrinterName: string;
    PaperSize: string;           { 'A4' / 'A3' / 'Letter' / 'Legal' / 'B5' }
    Orientation: TPrinterOrientation;  { poPortrait / poLandscape }
    Copies: Integer;
    Range: TPrinterRange;
    PageFrom: Integer;
    PageTo: Integer;
    Duplex: TPrinterDuplex;    { 단면/양면(긴쪽)/양면(짧은쪽) }
    Color: TPrinterColor;      { 기본/컬러/흑백 }
  end;

  /// <summary>저장된 기본값으로 시작해 인쇄 옵션을 선택하는 모달 다이얼로그. 확인 시 기본값 갱신.</summary>
  TPrinterSetupDialog = class(TReadyDialog)
  private
    FCmbPrinter: TComboBox;
    FCmbPaper: TComboBox;
    FCmbOrient: TComboBox;
    FCmbDuplex: TComboBox;
    FCmbColor: TComboBox;
    FEdtCopies: TEdit;
    FRdoAll: TRadioButton;
    FRdoRange: TRadioButton;
    FEdtFrom: TEdit;
    FEdtTo: TEdit;
    FFooter: TDialogFooter;

    FResult: TPrinterSetupResult;

    procedure BuildContent;
    procedure LoadPrinters;
    procedure LoadDefaults;
    procedure CollectResult;
    procedure DoFooterClick(AButton: TDialogButton);
  protected
    procedure InitializeNewForm; override;
    procedure CreateControls; override;
  public
    /// <summary>모달 표시. Result.Confirmed = True 면 사용자 적용.</summary>
    class function Execute: TPrinterSetupResult;
  end;

  /// <summary>설정값을 settings.json 에서 로드/저장 (기본값 영속화).</summary>
  TPrinterSetupDefaults = class
  public
    /// <summary>프린터 이름, 용지, 방향, 매수, 양면 및 색상 기본값을 읽어 전체 페이지 범위로 반환.</summary>
    /// <remarks>주의: PrinterIndex는 프린터 이름으로 조회하지 않아 0으로 남는다.</remarks>
    class function Load: TPrinterSetupResult; static;
    /// <summary>프린터 이름, 용지, 방향, 매수, 양면 및 색상 설정을 기본값으로 기록.</summary>
    /// <remarks>주의: 선택한 페이지 범위는 저장하지 않는다.</remarks>
    class procedure Save(const AResult: TPrinterSetupResult); static;
  end;

implementation

uses
  Vcl.WinForms,
  System.Settings,
  System.Lang,
  Vcl.Themes;

{ TPrinterSetupDefaults }

class function TPrinterSetupDefaults.Load: TPrinterSetupResult;
var
  LS: TAppConfig;
  LD, LC: Integer;
begin
  Result := Default(TPrinterSetupResult);
  LS := TAppConfig.Default;
  Result.PrinterName := LS.ReadString('printer.name', '');
  Result.PaperSize := LS.ReadString('printer.paperSize', 'A4');
  if SameText(LS.ReadString('printer.orientation', 'portrait'), 'landscape') then
    Result.Orientation := poLandscape
  else
    Result.Orientation := poPortrait;
  Result.Copies := LS.ReadInteger('printer.copies', 1);
  if Result.Copies < 1 then
  begin
    Result.Copies := 1;
  end;

  Result.Range := prAll;
  LD := LS.ReadInteger('printer.duplex', 0);
  if (LD >= 0) and (LD <= 2) then
  begin
    Result.Duplex := TPrinterDuplex(LD);
  end;

  LC := LS.ReadInteger('printer.color', 0);
  if (LC >= 0) and (LC <= 2) then
  begin
    Result.Color := TPrinterColor(LC);
  end;

end;

class procedure TPrinterSetupDefaults.Save(const AResult: TPrinterSetupResult);
var
  LS: TAppConfig;
begin
  LS := TAppConfig.Default;
  LS.WriteString('printer.name', AResult.PrinterName);
  LS.WriteString('printer.paperSize', AResult.PaperSize);
  if AResult.Orientation = poLandscape then
    LS.WriteString('printer.orientation', 'landscape')
  else
    LS.WriteString('printer.orientation', 'portrait');
  LS.WriteInteger('printer.copies', AResult.Copies);
  LS.WriteInteger('printer.duplex', Ord(AResult.Duplex));
  LS.WriteInteger('printer.color', Ord(AResult.Color));
end;

{ TPrinterSetupDialog }

procedure TPrinterSetupDialog.InitializeNewForm;
begin
  inherited;

  { 주의: 다이얼로그는 compact 밀도 — cdNormal 은 콤보·에디트에 type.body(14px)를 주는데
    pt 환산에서 10.5 가 11 로 반올림돼(≈14.67px) 라벨(9pt=12px)보다 확연히 커진다.
    compact 의 type.caption(12px)은 정확히 9pt 다. }
  Density := cdCompact;

  { 주의: Width/Height 는 테두리·캡션을 포함한 값이라 배치 계산(안쪽 기준)과 어긋난다 —
    안쪽 폭만 못 박고, 높이는 내용에서 계산한다(푸터 높이는 밀도를 따라 달라진다). }
  ClientWidth := 420;
  SetTitle(SLangDef('printer.dialog.title', '프린터 설정'));
end;

{ 주의: 화면은 여기서 짓는다 — <c>InitializeNewForm</c> 은 배율이 확정되기 전이다(그때 핸들이
  생기면 <c>CurrentPPI</c> 와 실제 스케일이 어긋난다). 여기서는 <c>Sc()</c> 가 정확하다. }
procedure TPrinterSetupDialog.CreateControls;
begin
  inherited;

  BuildContent;
  ClientHeight := FEdtTo.Top + FEdtTo.Height + Sc(14) + FFooter.Height;
  LoadPrinters;
  LoadDefaults;
end;

procedure TPrinterSetupDialog.BuildContent;
var
  LBody: TPanel;

  function MakeLabel(const ACaption: string; AY, AX: Integer): TLabel;
  begin
    Result := TLabel.Create(LBody);
    Result.Parent := LBody;
    Result.Caption := ACaption;
    Result.SetBounds(Sc(AX), Sc(AY + 4), Sc(80), Sc(20));
  end;

const
  CRowH = 32;
  CLeft = 20;
  CLabelW = 80;
  CCtrlX = 110;
  CCtrlW = 280;
var
  Y: Integer;
begin
  LBody := TPanel.Create(Self);
  LBody.Parent := Self;
  LBody.Align := alClient;
  { Footer 가 alBottom 으로 영역 자동 제외 — 추가 Margins 불필요 }

  Y := 14;
  MakeLabel(SLangDef('printer.field.printer', '프린터'), Y, CLeft);
  FCmbPrinter := TComboBox.Create(LBody);
  FCmbPrinter.Parent := LBody;
  FCmbPrinter.SetBounds(Sc(CCtrlX), Sc(Y), Sc(CCtrlW), Sc(24));

  Y := Y + CRowH;
  MakeLabel(SLangDef('printer.field.paper', '용지'), Y, CLeft);
  FCmbPaper := TComboBox.Create(LBody);
  FCmbPaper.Parent := LBody;
  FCmbPaper.SetBounds(Sc(CCtrlX), Sc(Y), Sc(CCtrlW), Sc(24));
  FCmbPaper.AddItem('A4', 'A4');
  FCmbPaper.AddItem('A3', 'A3');
  FCmbPaper.AddItem('A5', 'A5');
  FCmbPaper.AddItem('B5', 'B5');
  FCmbPaper.AddItem('Letter', 'Letter');
  FCmbPaper.AddItem('Legal', 'Legal');

  Y := Y + CRowH;
  MakeLabel(SLangDef('printer.field.orientation', '방향'), Y, CLeft);
  FCmbOrient := TComboBox.Create(LBody);
  FCmbOrient.Parent := LBody;
  FCmbOrient.SetBounds(Sc(CCtrlX), Sc(Y), Sc(CCtrlW), Sc(24));
  FCmbOrient.AddItem(SLangDef('printer.orient.portrait', '세로'), 'portrait');
  FCmbOrient.AddItem(SLangDef('printer.orient.landscape', '가로'), 'landscape');

  Y := Y + CRowH;
  MakeLabel(SLangDef('printer.field.duplex', '양면 인쇄'), Y, CLeft);
  FCmbDuplex := TComboBox.Create(LBody);
  FCmbDuplex.Parent := LBody;
  FCmbDuplex.SetBounds(Sc(CCtrlX), Sc(Y), Sc(CCtrlW), Sc(24));
  FCmbDuplex.AddItem(SLangDef('printer.duplex.simplex', '단면'), 'simplex');
  FCmbDuplex.AddItem(SLangDef('printer.duplex.long', '양면 (긴 쪽)'), 'long');
  FCmbDuplex.AddItem(SLangDef('printer.duplex.short', '양면 (짧은 쪽)'), 'short');

  Y := Y + CRowH;
  MakeLabel(SLangDef('printer.field.color', '색상'), Y, CLeft);
  FCmbColor := TComboBox.Create(LBody);
  FCmbColor.Parent := LBody;
  FCmbColor.SetBounds(Sc(CCtrlX), Sc(Y), Sc(CCtrlW), Sc(24));
  FCmbColor.AddItem(SLangDef('printer.color.default', '기본'), 'default');
  FCmbColor.AddItem(SLangDef('printer.color.color', '컬러'), 'color');
  FCmbColor.AddItem(SLangDef('printer.color.mono', '흑백'), 'mono');

  Y := Y + CRowH;
  MakeLabel(SLangDef('printer.field.copies', '매수'), Y, CLeft);
  FEdtCopies := TEdit.Create(LBody);
  FEdtCopies.Parent := LBody;
  FEdtCopies.SetBounds(Sc(CCtrlX), Sc(Y), Sc(CCtrlW), Sc(24));
  FEdtCopies.Text := '1';

  Y := Y + CRowH;
  MakeLabel(SLangDef('printer.field.range', '범위'), Y, CLeft);
  FRdoAll := TRadioButton.Create(LBody);
  FRdoAll.Parent := LBody;
  FRdoAll.Caption := SLangDef('printer.range.all', '모두');
  FRdoAll.SetBounds(Sc(CCtrlX), Sc(Y + 2), Sc(80), Sc(22));
  FRdoAll.Checked := True;

  FRdoRange := TRadioButton.Create(LBody);
  FRdoRange.Parent := LBody;
  FRdoRange.Caption := SLangDef('printer.range.pages', '페이지');
  FRdoRange.SetBounds(Sc(CCtrlX + 86), Sc(Y + 2), Sc(70), Sc(22));

  { From ~ To 입력 — 라디오 다음, 합계 폭이 CCtrlW 안에 들어가도록 }
  FEdtFrom := TEdit.Create(LBody);
  FEdtFrom.Parent := LBody;
  FEdtFrom.SetBounds(Sc(CCtrlX + 158), Sc(Y), Sc(52), Sc(24));
  FEdtFrom.Text := '1';

  MakeLabel('~', Y, CCtrlX + 214).SetBounds(Sc(CCtrlX + 214), Sc(Y + 4), Sc(14), Sc(20));

  FEdtTo := TEdit.Create(LBody);
  FEdtTo.Parent := LBody;
  FEdtTo.SetBounds(Sc(CCtrlX + 228), Sc(Y), Sc(52), Sc(24));  { CCtrlX+CCtrlW=110+280=390, 228+52=280 }
  FEdtTo.Text := '1';

  { 푸터 }
  FFooter := TDialogFooter.Create(Self, [dbOK, dbCancel]);
  FFooter.OnClick := DoFooterClick;
end;

procedure TPrinterSetupDialog.LoadPrinters;
begin
  FCmbPrinter.ClearItems;

  { 주의: <b>기본 프린터 번호는 따로, 먼저 읽는다.</b> VCL 의 <c>Printer.PrinterIndex</c> 는
    게터 안에서 기본 프린터를 잡는데, 기본이 없으면 <b>EPrinter 를 던진다</b>.
    이것을 <u>루프 안에서</u>(바퀴마다 <c>Printers[Printer.PrinterIndex]</c> 로
    이름을 꺼내 비교하며) 읽으면 첫 바퀴에서 예외가 나 <b>목록이 채워지다 만
    채</b> 빈 except 로 빠지고, 사용자는 프린터가 하나만 보이는 인쇄 설정을 본다.
    번호를 못 읽는 것과 목록을 못 채우는 것은 <b>서로 다른 실패</b>이므로 갈라 둔다. }
  var LDefIdx := 0;
  var LCurrent := -1;
  try
    LCurrent := Printer.PrinterIndex;
  except
    { 기본 프린터가 없다 — 목록은 그대로 채우고 첫 항목을 고른다. }
  end;

  try
    for var I := 0 to Printer.Printers.Count - 1 do
    begin
      FCmbPrinter.AddItem(Printer.Printers[I], Printer.Printers[I]);

      if I = LCurrent then
      begin
        LDefIdx := I;
      end;
    end;
  except
    { 스풀러가 죽었거나 드라이버가 깨지면 열거 자체가 실패한다. 여기서 예외를 올리면
      인쇄 설정을 <b>열지도 못하므로</b> 삼키고 빈 목록으로 연다(아래 Count 검사). }
  end;

  if FCmbPrinter.Count > 0 then
  begin
    FCmbPrinter.ItemIndex := LDefIdx;
  end;
end;

procedure TPrinterSetupDialog.LoadDefaults;
var
  LDef: TPrinterSetupResult;
  I: Integer;
begin
  LDef := TPrinterSetupDefaults.Load;

  { 저장된 프린터 이름 검색 }
  if LDef.PrinterName <> '' then
    for I := 0 to FCmbPrinter.Count - 1 do
      if FCmbPrinter.Item[I].Value = LDef.PrinterName then
      begin
        FCmbPrinter.ItemIndex := I;
        Break;
      end;

  { 용지 }
  for I := 0 to FCmbPaper.Count - 1 do
    if FCmbPaper.Item[I].Value = LDef.PaperSize then
    begin
      FCmbPaper.ItemIndex := I;
      Break;
    end;

  { 방향 }
  if LDef.Orientation = poLandscape then
    FCmbOrient.ItemIndex := 1
  else
    FCmbOrient.ItemIndex := 0;

  FCmbDuplex.ItemIndex := Ord(LDef.Duplex);
  FCmbColor.ItemIndex := Ord(LDef.Color);

  FEdtCopies.Text := IntToStr(LDef.Copies);
end;

procedure TPrinterSetupDialog.CollectResult;
begin
  FResult := Default(TPrinterSetupResult);
  FResult.Confirmed := True;
  if FCmbPrinter.ItemIndex >= 0 then
  begin
    FResult.PrinterIndex := FCmbPrinter.ItemIndex;
    FResult.PrinterName := FCmbPrinter.Item[FCmbPrinter.ItemIndex].Value;
  end
  else
    FResult.PrinterIndex := -1;

  if FCmbPaper.ItemIndex >= 0 then
    FResult.PaperSize := FCmbPaper.Item[FCmbPaper.ItemIndex].Value
  else
    FResult.PaperSize := 'A4';

  if FCmbOrient.ItemIndex = 1 then
    FResult.Orientation := poLandscape
  else
    FResult.Orientation := poPortrait;

  if FCmbDuplex.ItemIndex >= 0 then
    FResult.Duplex := TPrinterDuplex(FCmbDuplex.ItemIndex);
  if FCmbColor.ItemIndex >= 0 then
    FResult.Color := TPrinterColor(FCmbColor.ItemIndex);

  FResult.Copies := StrToIntDef(FEdtCopies.Text, 1);
  if FResult.Copies < 1 then
  begin
    FResult.Copies := 1;
  end;

  if FRdoRange.Checked then
  begin
    FResult.Range := prRange;
    FResult.PageFrom := StrToIntDef(FEdtFrom.Text, 1);
    FResult.PageTo := StrToIntDef(FEdtTo.Text, FResult.PageFrom);
  end
  else
    FResult.Range := prAll;
end;

procedure TPrinterSetupDialog.DoFooterClick(AButton: TDialogButton);
begin
  case AButton of
    dbOK:
      begin
        CollectResult;
        TPrinterSetupDefaults.Save(FResult);
        ModalResult := mrOk;
      end;
    dbCancel:
      ModalResult := mrCancel;
  end;
end;


class function TPrinterSetupDialog.Execute: TPrinterSetupResult;
var
  LDlg: TPrinterSetupDialog;
begin
  Result := Default(TPrinterSetupResult);
  LDlg := TPrinterSetupDialog.CreateNew(Application);
  try
    LDlg.ApplyFormTheme;
    if LDlg.ShowModal = mrOk then
      Result := LDlg.FResult;
  finally
    LDlg.Free;
  end;
end;

end.
