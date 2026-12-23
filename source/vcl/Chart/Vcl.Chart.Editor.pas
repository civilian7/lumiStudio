/// <summary>차트 에디터 다이얼로그 — TeeChart 풍으로 차트의 모든 설정을 탭으로 한 번에 편집한다.
/// 차트(배경색·축·범례·마진), 축(종류·범위), 계열(이름·색·선·마커·채움·방향), 3D(카메라·종횡비·깊이감).
/// 레이아웃은 .dfm 디자인, 한글 캡션은 런타임 할당. 축·계열을 오가며 고친 값은 폼이 들고 있다가
/// Apply 때만 figure 에 반영하고 차트를 다시 그린다 — 닫으면 버린다.</summary>
unit Vcl.Chart.Editor;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  Vcl.Canvas,
  System.Classes,
  System.SysUtils,
  Winapi.Windows,
  Vcl.Forms,
  Vcl.Controls,
  Vcl.Buttons,
  Vcl.CheckControls,
  Vcl.ColorButton,
  Vcl.ComboBox,
  Vcl.Edit,
  Vcl.Labels,
  Vcl.ListBox,
  Vcl.PageControl,
  Vcl.Panel,
  Vcl.RangeControls,
  Charting.Types,
  Charting.Trace,
  Charting.Figure,
  Vcl.Chart,
  Vcl.Color,
  System.Generics.Collections;
{$ENDREGION}

type
  /// <summary>편집기가 축 하나에 대해 들고 있는, 아직 figure 에 쓰지 않은 값.</summary>
  TChartEditorAxisState = record
    AxisType: TChartAxisType;
    AutoRange: Boolean;
    RangeMin: Double;
    RangeMax: Double;
    ShowLine: Boolean;
    LineColor: TChartColor;
    LineWidth: Double;
    ShowTicks: Boolean;
    TicksInner: Boolean;
    ShowMinorTicks: Boolean;
    TickLength: Double;
    ShowGrid: Boolean;
    ShowMinorGrid: Boolean;
    GridColor: TChartColor;
    GridStyle: TChartGridStyle;
    ShowLabels: Boolean;
    LabelColor: TChartColor;
    LabelFontSize: Double;
    LabelBold: Boolean;
    LabelAngle: Double;
    Title: string;
    TitleBold: Boolean;
    /// <summary>축의 지금 값을 담는다.</summary>
    class function From(AAxis: TChartAxisSpec): TChartEditorAxisState; static;
    /// <summary>담긴 값을 축에 쓴다. 바꾸지 않은 값은 그대로 다시 들어간다.</summary>
    procedure StoreTo(AAxis: TChartAxisSpec);
  end;

  /// <summary>편집기가 계열 하나에 대해 들고 있는, 아직 figure 에 쓰지 않은 값.</summary>
  TChartEditorTraceState = record
    Name: string;
    Visible: Boolean;
    Orientation: TChartOrientation;
    HAxis: TChartHAxis;
    VAxis: TChartVAxis;
    LineColor: TChartColor;
    LineWidth: Double;
    MarkerColor: TChartColor;
    MarkerSize: Double;
    FillColor: TChartColor;
    /// <summary>트레이스의 지금 값을 담는다.</summary>
    class function From(ATrace: TChartTrace): TChartEditorTraceState; static;
    /// <summary>담긴 값을 트레이스에 쓴다.</summary>
    procedure StoreTo(ATrace: TChartTrace);
  end;

  /// <summary>차트 설정 편집 다이얼로그. <see cref="Execute"/> 로 모달 실행.</summary>
  TChartEditorForm = class(TDialog)
    pgcMain: TPageControl;
    tsChart: TPageTabSheet;
    tsAxes: TPageTabSheet;
    tsSeries: TPageTabSheet;
    ts3D: TPageTabSheet;
    gbBg: TGroupBox;
    lblPaper: TLabel;
    pnlPaper: TColorButton;
    lblPlot: TLabel;
    pnlPlot: TColorButton;
    chkShowAxes: TCheckBox;
    chkShowLegend: TCheckBox;
    gbMargin: TGroupBox;
    chkAutoMargin: TCheckBox;
    lblML: TLabel;
    edtMLeft: TEdit;
    lblMT: TLabel;
    edtMTop: TEdit;
    lblMR: TLabel;
    edtMRight: TEdit;
    lblMB: TLabel;
    edtMBottom: TEdit;
    lblAxisSel: TLabel;
    cbxAxisSel: TComboBox;
    gbRange: TGroupBox;
    lblAxType: TLabel;
    cbxAxType: TComboBox;
    chkAxAuto: TCheckBox;
    lblAxMin: TLabel;
    edtAxMin: TEdit;
    lblAxMax: TLabel;
    edtAxMax: TEdit;
    gbAxLine: TGroupBox;
    chkAxShowLine: TCheckBox;
    lblAxLineColor: TLabel;
    pnlAxLineColor: TColorButton;
    lblAxLineWidth: TLabel;
    edtAxLineWidth: TEdit;
    gbAxTicks: TGroupBox;
    chkAxShowTicks: TCheckBox;
    chkAxTicksInner: TCheckBox;
    chkAxMinorTicks: TCheckBox;
    lblAxTickLen: TLabel;
    edtAxTickLen: TEdit;
    gbAxGrid: TGroupBox;
    chkAxShowGrid: TCheckBox;
    chkAxMinorGrid: TCheckBox;
    lblAxGridColor: TLabel;
    pnlAxGridColor: TColorButton;
    lblAxGridStyle: TLabel;
    cbxAxGridStyle: TComboBox;
    gbAxLabels: TGroupBox;
    chkAxShowLabels: TCheckBox;
    lblAxLabelColor: TLabel;
    pnlAxLabelColor: TColorButton;
    lblAxLabelSize: TLabel;
    edtAxLabelSize: TEdit;
    chkAxLabelBold: TCheckBox;
    lblAxLabelAngle: TLabel;
    edtAxLabelAngle: TEdit;
    gbAxTitle: TGroupBox;
    lblAxTitle: TLabel;
    edtAxTitle: TEdit;
    chkAxTitleBold: TCheckBox;
    lstSeries: TListBox;
    pnlSeries: TPanel;
    lblName: TLabel;
    edtName: TEdit;
    chkVisible: TCheckBox;
    lblOrient: TLabel;
    cbxOrient: TComboBox;
    lblHAxis: TLabel;
    cbxHAxis: TComboBox;
    lblVAxis: TLabel;
    cbxVAxis: TComboBox;
    gbLine: TGroupBox;
    lblLineColor: TLabel;
    pnlLineColor: TColorButton;
    lblLineWidth: TLabel;
    edtLineWidth: TEdit;
    gbMarker: TGroupBox;
    lblMarkerColor: TLabel;
    pnlMarkerColor: TColorButton;
    lblMarkerSize: TLabel;
    edtMarkerSize: TEdit;
    gbFill: TGroupBox;
    lblFillColor: TLabel;
    pnlFillColor: TColorButton;
    lblAz: TLabel;
    edtAz: TEdit;
    lblEl: TLabel;
    edtEl: TEdit;
    lblDist: TLabel;
    edtDist: TEdit;
    lblAspX: TLabel;
    edtAspX: TEdit;
    lblAspY: TLabel;
    edtAspY: TEdit;
    lblAspZ: TLabel;
    edtAspZ: TEdit;
    lblCue: TLabel;
    trkCue: TSlider;
    pnlButtons: TPanel;
    btnApply: TButton;
    btnClose: TButton;
    /// <summary>폼 생성 시 캡션·탭·라벨 등 한글 텍스트를 런타임에 채운다.</summary>
    procedure FormCreate(Sender: TObject);
    /// <summary>자동 마진 체크 상태에 따라 수동 마진 입력칸을 켜거나 끈다.</summary>
    procedure chkAutoMarginClick(Sender: TObject);
    /// <summary>축 범위 자동 체크 상태에 따라 최소·최대 입력칸을 켜거나 끈다.</summary>
    procedure chkAxAutoClick(Sender: TObject);
    /// <summary>현재 축 패널 값을 폼에 담아 두고 선택된 축(하단 X·상단 X·좌측 Y·우측 Y)을 불러온다.</summary>
    procedure cbxAxisSelChange(Sender: TObject);
    /// <summary>이전 계열의 패널 값을 폼에 담아 두고 새로 고른 계열을 패널에 불러온다. 선택이 없으면 패널을 비활성화한다.</summary>
    procedure lstSeriesClick(Sender: TObject);
    /// <summary>폼이 들고 있는 모든 축·계열 값과 패널 값을 figure 에 반영하고 차트를 다시 그린다.</summary>
    procedure btnApplyClick(Sender: TObject);
    /// <summary>폼을 닫는다. Apply 하지 않은 편집은 어느 축·계열의 것이든 버린다.</summary>
    procedure btnCloseClick(Sender: TObject);
  private
    FCurrentTrace: Integer;
    FCurAxis: Integer;
    FAxisStates: array[0..3] of TChartEditorAxisState;
    FTraceStates: TDictionary<Integer, TChartEditorTraceState>;
    function  AxisOf(AIndex: Integer): TChartAxisSpec;
    procedure LoadTraceToPanel(const AState: TChartEditorTraceState);
    procedure SavePanelToState(AIndex: Integer);
    procedure LoadAxisToPanel(const AState: TChartEditorAxisState);
    procedure SaveAxisFromPanel(var AState: TChartEditorAxisState);
    procedure SetSwatch(ASwatch: TColorButton; AColor: TChartColor);
    function  SwatchColor(ASwatch: TColorButton; AOld: TChartColor): TChartColor;
  protected
    FChart: TChart;
    FFigure: TChartFigure;
    /// <summary>figure 의 값을 폼에 담고 패널을 채운다.</summary>
    procedure LoadFromFigure;
    /// <summary>폼이 들고 있는 값을 figure 에 쓴다.</summary>
    procedure ApplyToFigure;
  public
    /// <summary>폼을 해제한다.</summary>
    destructor Destroy; override;
    /// <summary>차트 에디터를 모달로 띄운다. Apply 를 누르면 AChart 에 반영·리페인트된다.
    /// 닫기로 종료하면 True 를 반환한다.</summary>
    class function Execute(AChart: TChart): Boolean;
  end;

implementation

{$R *.form}

{$REGION 'uses'}
uses
  System.Math;
{$ENDREGION}

{$REGION '색 변환 헬퍼'}
// SCArgb($AARRGGBB) → VCL TColor($00BBGGRR)
function CPToTColor(AColor: TChartColor): TColor;
begin
  var LR := AColor.R;
  var LG := AColor.G;
  var LB := AColor.B;
  Result := TColor(LR or (LG shl 8) or (LB shl 16));
end;

// VCL TColor → TChartColor (불투명)
function TColorToCP(AColor: TColor): TChartColor;
begin
  var LRgb := ColorToRGB(AColor);
  var LR := LRgb and $FF;
  var LG := (LRgb shr 8) and $FF;
  var LB := (LRgb shr 16) and $FF;
  Result := SCArgb($FF000000 or Cardinal(LR shl 16) or Cardinal(LG shl 8) or Cardinal(LB));
end;
{$ENDREGION}

{ 편집 칸이 불러올 때 보인 글 그대로면 원래 값을 돌려준다 — 표시 형식('0.###' 등)으로 반올림한 값을
  되써 고정 범위·선 굵기가 바뀌지 않게 한다. }
function KeepFloat(const AText, AFormat: string; AOld: Double): Double;
begin
  if AText = FormatFloat(AFormat, AOld) then
  begin
    Exit(AOld);
  end;

  Result := StrToFloatDef(AText, AOld);
end;

{$REGION 'TChartEditorAxisState'}
class function TChartEditorAxisState.From(AAxis: TChartAxisSpec): TChartEditorAxisState;
begin
  Result.AxisType := AAxis.AxisType;
  Result.AutoRange := AAxis.AutoRange;
  Result.RangeMin := AAxis.RangeMin;
  Result.RangeMax := AAxis.RangeMax;
  Result.ShowLine := AAxis.ShowLine;
  Result.LineColor := AAxis.LineColor;
  Result.LineWidth := AAxis.LineWidth;
  Result.ShowTicks := AAxis.ShowTicks;
  Result.TicksInner := AAxis.TicksInner;
  Result.ShowMinorTicks := AAxis.ShowMinorTicks;
  Result.TickLength := AAxis.TickLength;
  Result.ShowGrid := AAxis.ShowGrid;
  Result.ShowMinorGrid := AAxis.ShowMinorGrid;
  Result.GridColor := AAxis.GridColor;
  Result.GridStyle := AAxis.GridStyle;
  Result.ShowLabels := AAxis.ShowLabels;
  Result.LabelColor := AAxis.LabelColor;
  Result.LabelFontSize := AAxis.LabelFontSize;
  Result.LabelBold := AAxis.LabelBold;
  Result.LabelAngle := AAxis.LabelAngle;
  Result.Title := AAxis.Title;
  Result.TitleBold := AAxis.TitleBold;
end;

procedure TChartEditorAxisState.StoreTo(AAxis: TChartAxisSpec);
begin
  AAxis.AxisType := AxisType;
  if AutoRange then
  begin
    AAxis.AutoRange := True;
  end
  else
  begin
    AAxis.SetRange(RangeMin, RangeMax);
  end;

  AAxis.ShowLine := ShowLine;
  AAxis.LineColor := LineColor;
  AAxis.LineWidth := LineWidth;
  AAxis.ShowTicks := ShowTicks;
  AAxis.TicksInner := TicksInner;
  AAxis.ShowMinorTicks := ShowMinorTicks;
  AAxis.TickLength := TickLength;
  AAxis.ShowGrid := ShowGrid;
  AAxis.ShowMinorGrid := ShowMinorGrid;
  AAxis.GridColor := GridColor;
  AAxis.GridStyle := GridStyle;
  AAxis.ShowLabels := ShowLabels;
  AAxis.LabelColor := LabelColor;
  AAxis.LabelFontSize := LabelFontSize;
  AAxis.LabelBold := LabelBold;
  AAxis.LabelAngle := LabelAngle;
  AAxis.Title := Title;
  AAxis.TitleBold := TitleBold;
end;
{$ENDREGION}

{$REGION 'TChartEditorTraceState'}
class function TChartEditorTraceState.From(ATrace: TChartTrace): TChartEditorTraceState;
begin
  Result.Name := ATrace.Name;
  Result.Visible := ATrace.Visible;
  Result.Orientation := ATrace.Orientation;
  Result.HAxis := ATrace.HAxis;
  Result.VAxis := ATrace.VAxis;
  Result.LineColor := ATrace.Line.Color;
  Result.LineWidth := ATrace.Line.Width;
  Result.MarkerColor := ATrace.Marker.Color;
  Result.MarkerSize := ATrace.Marker.Size;
  Result.FillColor := ATrace.Fill.Color;
end;

procedure TChartEditorTraceState.StoreTo(ATrace: TChartTrace);
begin
  ATrace.Name := Name;
  ATrace.Visible := Visible;
  ATrace.Orientation := Orientation;
  ATrace.HAxis := HAxis;
  ATrace.VAxis := VAxis;
  ATrace.Line.Color := LineColor;
  ATrace.Line.Width := LineWidth;
  ATrace.Marker.Color := MarkerColor;
  ATrace.Marker.Size := MarkerSize;
  ATrace.Fill.Color := FillColor;
end;
{$ENDREGION}

{$REGION 'TChartEditorForm'}
destructor TChartEditorForm.Destroy;
begin
  FTraceStates.Free;
  inherited;
end;

function TChartEditorForm.AxisOf(AIndex: Integer): TChartAxisSpec;
begin
  case AIndex of
    1:
      begin
        Result := FFigure.Layout.XAxisTop;
      end;

    2:
      begin
        Result := FFigure.Layout.YAxis;
      end;

    3:
      begin
        Result := FFigure.Layout.YAxisRight;
      end;

  else
    begin
      Result := FFigure.Layout.XAxis;
    end;
  end;
end;

class function TChartEditorForm.Execute(AChart: TChart): Boolean;
begin
  if (AChart = nil) or (AChart.Figure = nil) then
  begin
    Result := False;
    Exit;
  end;

  var LForm := TChartEditorForm.Create(nil);
  try
    LForm.FChart := AChart;
    LForm.FFigure := AChart.Figure;
    LForm.LoadFromFigure;
    LForm.ShowModal;
    Result := True;
  finally
    LForm.Free;
  end;
end;

procedure TChartEditorForm.FormCreate(Sender: TObject);
begin
  Caption := '차트 편집';
  tsChart.Caption := '차트';
  tsAxes.Caption := '축';
  tsSeries.Caption := '계열';
  ts3D.Caption := '3D';

  gbBg.Caption := '배경색';
  lblPaper.Caption := 'Paper (전체)';
  lblPlot.Caption := 'Plot (영역)';
  chkShowAxes.Caption := '축 표시';
  chkShowLegend.Caption := '범례 표시';
  gbMargin.Caption := '여백 (px)';
  chkAutoMargin.Caption := '자동 여백';
  lblML.Caption := '좌';
  lblMT.Caption := '상';
  lblMR.Caption := '우';
  lblMB.Caption := '하';

  lblAxisSel.Caption := '축 선택';
  gbRange.Caption := '범위';
  lblAxType.Caption := '종류';
  chkAxAuto.Caption := '자동 범위';
  lblAxMin.Caption := '최소';
  lblAxMax.Caption := '최대';
  gbAxLine.Caption := '축선';
  chkAxShowLine.Caption := '표시';
  lblAxLineColor.Caption := '색';
  lblAxLineWidth.Caption := '두께';
  gbAxTicks.Caption := '틱';
  chkAxShowTicks.Caption := '표시';
  chkAxTicksInner.Caption := '안쪽(Inner)';
  chkAxMinorTicks.Caption := '보조 틱';
  lblAxTickLen.Caption := '길이';
  gbAxGrid.Caption := '격자';
  chkAxShowGrid.Caption := '표시';
  chkAxMinorGrid.Caption := '보조 격자';
  lblAxGridColor.Caption := '색';
  lblAxGridStyle.Caption := '스타일';
  gbAxLabels.Caption := '라벨';
  chkAxShowLabels.Caption := '표시';
  lblAxLabelColor.Caption := '색';
  lblAxLabelSize.Caption := '크기';
  chkAxLabelBold.Caption := '굵게';
  lblAxLabelAngle.Caption := '각도°';
  gbAxTitle.Caption := '제목';
  lblAxTitle.Caption := '제목';
  chkAxTitleBold.Caption := '굵게';

  lblName.Caption := '이름';
  chkVisible.Caption := '표시';
  lblOrient.Caption := '방향';
  lblHAxis.Caption := '수평축';
  lblVAxis.Caption := '수직축';
  gbLine.Caption := '선';
  gbMarker.Caption := '마커';
  gbFill.Caption := '채우기';
  lblLineColor.Caption := '색';
  lblLineWidth.Caption := '두께';
  lblMarkerColor.Caption := '색';
  lblMarkerSize.Caption := '크기';
  lblFillColor.Caption := '색';

  lblAz.Caption := '방위각(°)';
  lblEl.Caption := '고도각(°)';
  lblDist.Caption := '거리';
  lblAspX.Caption := 'Aspect X';
  lblAspY.Caption := 'Aspect Y';
  lblAspZ.Caption := 'Aspect Z';
  lblCue.Caption := '깊이 효과';

  btnApply.Caption := '적용';
  btnClose.Caption := '닫기';

  cbxAxisSel.Items.Clear;
  cbxAxisSel.Items.Add('하단 X');
  cbxAxisSel.Items.Add('상단 X');
  cbxAxisSel.Items.Add('좌측 Y');
  cbxAxisSel.Items.Add('우측 Y');
  cbxAxType.Items.CommaText := 'Linear,Log,Date,Category';
  cbxAxGridStyle.Items.Clear;
  cbxAxGridStyle.Items.Add('실선');
  cbxAxGridStyle.Items.Add('파선');
  cbxAxGridStyle.Items.Add('점선');
  cbxOrient.Items.Clear;
  cbxOrient.Items.Add('세로 (Vertical)');
  cbxOrient.Items.Add('가로 (Horizontal)');
  cbxHAxis.Items.Clear;
  cbxHAxis.Items.Add('하단');
  cbxHAxis.Items.Add('상단');
  cbxVAxis.Items.Clear;
  cbxVAxis.Items.Add('좌측');
  cbxVAxis.Items.Add('우측');
end;

procedure TChartEditorForm.SetSwatch(ASwatch: TColorButton; AColor: TChartColor);
begin
  ASwatch.Color := CPToTColor(AColor);
end;

function TChartEditorForm.SwatchColor(ASwatch: TColorButton; AOld: TChartColor): TChartColor;
begin
  { 주의: 견본은 RGB 만 든다 — 바꾸지 않은 색은 알파까지 그대로 두고(폭포 차트의 투명 받침, 반투명 영역 채움),
    바꾼 색도 원래 알파를 잇는다. 원래가 완전 투명이면 고른 색이 보이도록 불투명으로 한다. }
  if ASwatch.Color = CPToTColor(AOld) then
  begin
    Exit(AOld);
  end;

  Result := TColorToCP(ASwatch.Color);
  if AOld.A > 0 then
  begin
    Result := TColorArgb.FromValue((Cardinal(AOld.A) shl 24) or (Result.Value and $00FFFFFF));
  end;
end;

procedure TChartEditorForm.LoadFromFigure;
begin
  var LLayout := FFigure.Layout;

  // 차트 탭
  SetSwatch(pnlPaper, LLayout.PaperColor);
  SetSwatch(pnlPlot, LLayout.PlotColor);
  chkShowAxes.Checked := LLayout.ShowAxes;
  chkShowLegend.Checked := LLayout.ShowLegend;
  chkAutoMargin.Checked := LLayout.AutoMargin;
  edtMLeft.Text := FormatFloat('0.#', LLayout.Margin.Left);
  edtMTop.Text := FormatFloat('0.#', LLayout.Margin.Top);
  edtMRight.Text := FormatFloat('0.#', LLayout.Margin.Right);
  edtMBottom.Text := FormatFloat('0.#', LLayout.Margin.Bottom);
  chkAutoMarginClick(nil);

  // 축 탭 — 네 축의 지금 값을 폼에 담고, 선택기 기본 X 를 패널에 로드
  for var I := Low(FAxisStates) to High(FAxisStates) do
  begin
    FAxisStates[I] := TChartEditorAxisState.From(AxisOf(I));
  end;

  cbxAxisSel.ItemIndex := 0;
  FCurAxis := 0;
  LoadAxisToPanel(FAxisStates[FCurAxis]);

  if FTraceStates = nil then
  begin
    FTraceStates := TDictionary<Integer, TChartEditorTraceState>.Create;
  end;

  FTraceStates.Clear;

  // 계열 탭 — 트레이스 목록
  lstSeries.Clear;
  for var I := 0 to FFigure.Data.Count - 1 do
  begin
    var LName := FFigure.Data[I].Name;
    if LName = '' then
    begin
      LName := Format('[%d] %s', [I, FFigure.Data[I].TraceType]);
    end;

    lstSeries.Add(LName);
  end;

  lstSeries.Invalidate;

  FCurrentTrace := -1;
  if FFigure.Data.Count > 0 then
  begin
    lstSeries.SelectedIndex := 0;
    lstSeriesClick(nil);
  end
  else
  begin
    pnlSeries.Enabled := False;
  end;

  // 3D 탭
  var LScene := LLayout.Scene3D;
  edtAz.Text := FormatFloat('0.#', RadToDeg(LScene.Camera.Azimuth));
  edtEl.Text := FormatFloat('0.#', RadToDeg(LScene.Camera.Elevation));
  edtDist.Text := FormatFloat('0.##', LScene.Camera.Distance);
  edtAspX.Text := FormatFloat('0.##', LScene.AspectX);
  edtAspY.Text := FormatFloat('0.##', LScene.AspectY);
  edtAspZ.Text := FormatFloat('0.##', LScene.AspectZ);
  trkCue.Position := Round(LScene.DepthCue * 100);
  { 주의: TPageTabSheet 에는 TabVisible 이 없다 — 탭을 <b>감추는</b> 개념 자체가 없다.
    감추려면 탭 바 히트테스트·스크롤·인덱스 계산까지 손대는 베이스 변경이 되므로,
    여기서는 내용을 <b>비활성</b>으로 둔다(3D 가 아닌 그림에서 3D 탭이 회색으로 보인다). }
  ts3D.Enabled := FChart.Is3DScene;
end;

procedure TChartEditorForm.LoadTraceToPanel(const AState: TChartEditorTraceState);
begin
  edtName.Text := AState.Name;
  chkVisible.Checked := AState.Visible;
  cbxOrient.ItemIndex := Ord(AState.Orientation);
  cbxHAxis.ItemIndex := Ord(AState.HAxis);
  cbxVAxis.ItemIndex := Ord(AState.VAxis);
  SetSwatch(pnlLineColor, AState.LineColor);
  edtLineWidth.Text := FormatFloat('0.#', AState.LineWidth);
  SetSwatch(pnlMarkerColor, AState.MarkerColor);
  edtMarkerSize.Text := FormatFloat('0.#', AState.MarkerSize);
  SetSwatch(pnlFillColor, AState.FillColor);
end;

procedure TChartEditorForm.SavePanelToState(AIndex: Integer);
begin
  var LState: TChartEditorTraceState;
  if (AIndex < 0) or (FTraceStates = nil) or not FTraceStates.TryGetValue(AIndex, LState) then
  begin
    Exit;
  end;

  LState.Name := edtName.Text;
  LState.Visible := chkVisible.Checked;
  if cbxOrient.ItemIndex >= 0 then
  begin
    LState.Orientation := TChartOrientation(cbxOrient.ItemIndex);
  end;

  if cbxHAxis.ItemIndex >= 0 then
  begin
    LState.HAxis := TChartHAxis(cbxHAxis.ItemIndex);
  end;

  if cbxVAxis.ItemIndex >= 0 then
  begin
    LState.VAxis := TChartVAxis(cbxVAxis.ItemIndex);
  end;

  LState.LineColor := SwatchColor(pnlLineColor, LState.LineColor);
  LState.LineWidth := KeepFloat(edtLineWidth.Text, '0.#', LState.LineWidth);
  LState.MarkerColor := SwatchColor(pnlMarkerColor, LState.MarkerColor);
  LState.MarkerSize := KeepFloat(edtMarkerSize.Text, '0.#', LState.MarkerSize);
  LState.FillColor := SwatchColor(pnlFillColor, LState.FillColor);
  FTraceStates[AIndex] := LState;
end;

procedure TChartEditorForm.ApplyToFigure;
begin
  var LLayout := FFigure.Layout;

  // 차트 탭
  LLayout.PaperColor := SwatchColor(pnlPaper, LLayout.PaperColor);
  LLayout.PlotColor := SwatchColor(pnlPlot, LLayout.PlotColor);
  LLayout.ShowAxes := chkShowAxes.Checked;
  LLayout.ShowLegend := chkShowLegend.Checked;
  LLayout.AutoMargin := chkAutoMargin.Checked;
  var LMargin := LLayout.Margin;
  LMargin.Left := KeepFloat(edtMLeft.Text, '0.#', LMargin.Left);
  LMargin.Top := KeepFloat(edtMTop.Text, '0.#', LMargin.Top);
  LMargin.Right := KeepFloat(edtMRight.Text, '0.#', LMargin.Right);
  LMargin.Bottom := KeepFloat(edtMBottom.Text, '0.#', LMargin.Bottom);
  LLayout.Margin := LMargin;

  // 축 탭 — 현재 패널 내용을 담은 뒤 네 축 모두 쓴다
  SaveAxisFromPanel(FAxisStates[FCurAxis]);
  for var I := Low(FAxisStates) to High(FAxisStates) do
  begin
    FAxisStates[I].StoreTo(AxisOf(I));
  end;

  // 계열 탭 — 현재 패널 내용을 담은 뒤 손댄 계열 모두 쓴다
  SavePanelToState(FCurrentTrace);
  for var LPair in FTraceStates do
  begin
    if LPair.Key < FFigure.Data.Count then
    begin
      LPair.Value.StoreTo(FFigure.Data[LPair.Key]);
    end;
  end;

  // 3D 탭
  var LScene := LLayout.Scene3D;
  if edtAz.Text <> FormatFloat('0.#', RadToDeg(LScene.Camera.Azimuth)) then
  begin
    LScene.Camera.Azimuth := DegToRad(StrToFloatDef(edtAz.Text, RadToDeg(LScene.Camera.Azimuth)));
  end;

  if edtEl.Text <> FormatFloat('0.#', RadToDeg(LScene.Camera.Elevation)) then
  begin
    LScene.Camera.Elevation := DegToRad(StrToFloatDef(edtEl.Text, RadToDeg(LScene.Camera.Elevation)));
  end;
  LScene.Camera.Distance := KeepFloat(edtDist.Text, '0.##', LScene.Camera.Distance);
  LScene.AspectX := KeepFloat(edtAspX.Text, '0.##', LScene.AspectX);
  LScene.AspectY := KeepFloat(edtAspY.Text, '0.##', LScene.AspectY);
  LScene.AspectZ := KeepFloat(edtAspZ.Text, '0.##', LScene.AspectZ);
  LScene.DepthCue := trkCue.Position / 100;
  LLayout.Scene3D := LScene;

  FChart.Invalidate;
end;

procedure TChartEditorForm.chkAutoMarginClick(Sender: TObject);
begin
  var LEnabled := not chkAutoMargin.Checked;
  edtMLeft.Enabled := LEnabled;
  edtMTop.Enabled := LEnabled;
  edtMRight.Enabled := LEnabled;
  edtMBottom.Enabled := LEnabled;
end;

procedure TChartEditorForm.chkAxAutoClick(Sender: TObject);
begin
  var LEnabled := not chkAxAuto.Checked;
  edtAxMin.Enabled := LEnabled;
  edtAxMax.Enabled := LEnabled;
end;

procedure TChartEditorForm.cbxAxisSelChange(Sender: TObject);
begin
  // 현재 축 패널을 폼에 담은 뒤 선택 축 로드 (하단 X/상단 X/좌측 Y/우측 Y) — figure 에는 Apply 때만 쓴다
  SaveAxisFromPanel(FAxisStates[FCurAxis]);
  FCurAxis := EnsureRange(cbxAxisSel.ItemIndex, Low(FAxisStates), High(FAxisStates));
  LoadAxisToPanel(FAxisStates[FCurAxis]);
end;

procedure TChartEditorForm.LoadAxisToPanel(const AState: TChartEditorAxisState);
begin
  cbxAxType.ItemIndex := Ord(AState.AxisType);
  chkAxAuto.Checked := AState.AutoRange;
  edtAxMin.Text := FormatFloat('0.###', AState.RangeMin);
  edtAxMax.Text := FormatFloat('0.###', AState.RangeMax);

  chkAxShowLine.Checked := AState.ShowLine;
  SetSwatch(pnlAxLineColor, AState.LineColor);
  edtAxLineWidth.Text := FormatFloat('0.#', AState.LineWidth);

  chkAxShowTicks.Checked := AState.ShowTicks;
  chkAxTicksInner.Checked := AState.TicksInner;
  chkAxMinorTicks.Checked := AState.ShowMinorTicks;
  edtAxTickLen.Text := FormatFloat('0.#', AState.TickLength);

  chkAxShowGrid.Checked := AState.ShowGrid;
  chkAxMinorGrid.Checked := AState.ShowMinorGrid;
  SetSwatch(pnlAxGridColor, AState.GridColor);
  cbxAxGridStyle.ItemIndex := Ord(AState.GridStyle);

  chkAxShowLabels.Checked := AState.ShowLabels;
  SetSwatch(pnlAxLabelColor, AState.LabelColor);
  edtAxLabelSize.Text := FormatFloat('0.#', AState.LabelFontSize);
  chkAxLabelBold.Checked := AState.LabelBold;
  edtAxLabelAngle.Text := FormatFloat('0.#', AState.LabelAngle);

  edtAxTitle.Text := AState.Title;
  chkAxTitleBold.Checked := AState.TitleBold;

  chkAxAutoClick(nil);
end;

procedure TChartEditorForm.SaveAxisFromPanel(var AState: TChartEditorAxisState);
begin
  AState.AxisType := TChartAxisType(Max(0, cbxAxType.ItemIndex));
  AState.AutoRange := chkAxAuto.Checked;
  if not AState.AutoRange then
  begin
    AState.RangeMin := KeepFloat(edtAxMin.Text, '0.###', AState.RangeMin);
    AState.RangeMax := KeepFloat(edtAxMax.Text, '0.###', AState.RangeMax);
  end;

  AState.ShowLine := chkAxShowLine.Checked;
  AState.LineColor := SwatchColor(pnlAxLineColor, AState.LineColor);
  AState.LineWidth := KeepFloat(edtAxLineWidth.Text, '0.#', AState.LineWidth);

  AState.ShowTicks := chkAxShowTicks.Checked;
  AState.TicksInner := chkAxTicksInner.Checked;
  AState.ShowMinorTicks := chkAxMinorTicks.Checked;
  AState.TickLength := KeepFloat(edtAxTickLen.Text, '0.#', AState.TickLength);

  AState.ShowGrid := chkAxShowGrid.Checked;
  AState.ShowMinorGrid := chkAxMinorGrid.Checked;
  AState.GridColor := SwatchColor(pnlAxGridColor, AState.GridColor);
  if cbxAxGridStyle.ItemIndex >= 0 then
  begin
    AState.GridStyle := TChartGridStyle(cbxAxGridStyle.ItemIndex);
  end;

  AState.ShowLabels := chkAxShowLabels.Checked;
  AState.LabelColor := SwatchColor(pnlAxLabelColor, AState.LabelColor);
  AState.LabelFontSize := KeepFloat(edtAxLabelSize.Text, '0.#', AState.LabelFontSize);
  AState.LabelBold := chkAxLabelBold.Checked;
  AState.LabelAngle := KeepFloat(edtAxLabelAngle.Text, '0.#', AState.LabelAngle);

  AState.Title := edtAxTitle.Text;
  AState.TitleBold := chkAxTitleBold.Checked;
end;

procedure TChartEditorForm.lstSeriesClick(Sender: TObject);
begin
  // 이전 선택분을 폼에 담은 뒤 새 선택 로드 — figure 에는 Apply 때만 쓴다
  SavePanelToState(FCurrentTrace);

  var LIdx := lstSeries.SelectedIndex;
  if (LIdx < 0) or (LIdx >= FFigure.Data.Count) then
  begin
    FCurrentTrace := -1;
    pnlSeries.Enabled := False;
    Exit;
  end;

  pnlSeries.Enabled := True;
  FCurrentTrace := LIdx;
  var LState: TChartEditorTraceState;
  if not FTraceStates.TryGetValue(LIdx, LState) then
  begin
    LState := TChartEditorTraceState.From(FFigure.Data[LIdx]);
    FTraceStates.Add(LIdx, LState);
  end;

  LoadTraceToPanel(LState);
end;

procedure TChartEditorForm.btnApplyClick(Sender: TObject);
begin
  ApplyToFigure;
end;

procedure TChartEditorForm.btnCloseClick(Sender: TObject);
begin
  Close;
end;
{$ENDREGION}

end.
