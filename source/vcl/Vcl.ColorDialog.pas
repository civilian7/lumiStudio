/// <summary>
///   Color selection dialog: our own implementation instead of the system <c>ChooseColor</c>.
/// </summary>
/// <remarks>
///   <para>Layout and behavior follow the Windows standard color dialog: 48 basic color cells, 16 custom color cells,
///   a hue×saturation plane and a luminance bar, HSL/RGB numeric input, [Add to Custom Colors].
///   The number ranges are the same too (hue 0 to 239, saturation and luminance 0 to 240), so familiar values show
///   as they are.</para>
///
///   <para>Warning: it was made because there is no way to fit the system dialog to the theme. DWM changes only the
///   caption bar, and the body is comdlg32's old template where uxtheme dark does not take effect (only brightness
///   follows). Even intercepting <c>WM_CTLCOLOR*</c> with a hook, buttons and group boxes are drawn by uxtheme
///   directly and it is half done. <see cref="Vcl.PrinterSetupDialog"/> went to its own implementation first for the
///   same reason.</para>
/// </remarks>
unit Vcl.ColorDialog;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.UITypes,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.Panel,
  Vcl.Labels,
  Vcl.Edit,
  Vcl.Buttons,
  Vcl.ColorPicker,
  Vcl.DialogFooter;
{$ENDREGION}

type
  /// <summary>Color selection dialog.</summary>
  TColorDialog = class(TReadyDialog)
  private
    FBasicGrid: TSwatchGrid;
    FCustomGrid: TSwatchGrid;
    FField: THueSatField;
    FBar: TLuminanceBar;
    { Warning: it is a sample grid (1×1), not a panel. As a <c>TPanel</c> no color appears:
      <c>DrawContainerFrame</c> resolves the background with <c>ResolveStyleColor(style.Bg, Color, …)</c>, and the
      style sheet background wins over <c>Color</c>, so however the color is assigned it is always painted with the
      theme background (white).
      Warning: <c>TPaintBox</c> cannot be used: that unit belongs to <c>FBControls.Widgets</c>, so referencing it
      from <c>FBControls</c> gives <c>E2199</c> (a unit overlapping two packages). The sample grid of the same
      package already draws exactly one solid cell, so it is used. }
    FPreview: TSwatchGrid;
    FBtnAdd: TButton;
    FFooter: TDialogFooter;

    FEditHue: TEdit;
    FEditSat: TEdit;
    FEditLum: TEdit;
    FEditRed: TEdit;
    FEditGreen: TEdit;
    FEditBlue: TEdit;

    FColor: TColor;
    FConfirmed: Boolean;
    /// <summary>Custom color cell to fill next: filled in rotation from the front, as in Windows.</summary>
    FCustomNext: Integer;
    /// <summary>Blocks re-entry during an update, because changing one value changes the rest.</summary>
    FUpdating: Boolean;

    procedure BuildContent;
    /// <summary>Reflects the current color in all displays (plane, bar, numbers, preview).</summary>
    procedure SyncFromColor(AKeepHueSat: Boolean = False);
    /// <summary>Rebuilds the current color from the HLS of the plane and bar.</summary>
    procedure SyncFromHLS;
    /// <summary>Reads a value from a number field. If empty or out of range, the default is used.</summary>
    function  ReadEdit(AEdit: TEdit; AMax: Integer; ADefault: Integer): Integer;

    procedure DoFieldChange(ASender: TObject);
    procedure DoBarChange(ASender: TObject);
    procedure DoBasicChange(ASender: TObject);
    procedure DoCustomChange(ASender: TObject);
    procedure DoGridDblClick(ASender: TObject);
    procedure DoHLSEdit(ASender: TObject);
    procedure DoRGBEdit(ASender: TObject);
    procedure DoAddCustom(ASender: TObject);
    procedure DoFooterClick(AButton: TDialogButton);
  protected
    procedure InitializeNewForm; override;
    procedure CreateControls; override;
  public
    /// <summary>
    ///   Chooses a color. When the user presses OK, <paramref name="AColor"/> holds the chosen color.
    /// </summary>
    /// <param name="AColor">On entry the initially selected color, on exit the chosen color.</param>
    /// <param name="ACustom">
    ///   16 custom color cells. If passed, they are shown filled, and colors added in the dialog are reflected on
    ///   return: the caller can keep them and pass them again next time to continue.
    /// </param>
    /// <returns>True if OK was pressed.</returns>
    class function Execute(var AColor: TColor;
      var ACustom: TArray<TColor>): Boolean; overload; static;
    /// <summary>Simple form that does not keep custom colors.</summary>
    /// <param name="AColor">On entry the initially selected color, on exit the chosen color.</param>
    /// <returns>True if OK was pressed.</returns>
    class function Execute(var AColor: TColor): Boolean; overload; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  Winapi.Windows,
  System.Lang,
  Vcl.Themes,
  Vcl.Color;
{$ENDREGION}

const
  { 96DPI 기준 배치값 }
  CPad = 16;
  CGap = 8;
  CLabelH = 18;
  CRowH = 26;
  { 주의: 값은 0~255(색상만 0~239)라 세 자리면 충분하다 — 칸을 줄여 그만큼을 라벨에 준다.
    '색상(&E):' 같은 한글 라벨은 44 에 안 들어가 말줄임표가 붙는다(좁은 라벨은 조용히 잘린다). }
  CEditW = 40;
  CNumLblW = 60;
  CFieldW = 176;
  CFieldH = 190;
  CBarW = 32;

  { Windows 기본 색 48종 — 6행 8열, 색상별로 진한 것에서 옅은 것 순. }
  CBasicColors: array[0..47] of TColor = (
    $000000FF, $0000FFFF, $0000FF80, $0000FF00, $0080FF00, $00FFFF00, $00FF8000, $00FF0000,
    $000080FF, $0000C0FF, $0000C080, $0000C000, $0060C000, $00C0C000, $00C06000, $00C00000,
    $000000C0, $000080C0, $00008080, $00008000, $00408000, $00808000, $00804000, $00800000,
    $00000080, $00004080, $00004040, $00004000, $00204000, $00404000, $00402000, $00400000,
    $00000040, $00002040, $00002020, $00002000, $00102000, $00202000, $00201000, $00200000,
    $00FFFFFF, $00E0E0E0, $00C0C0C0, $00A0A0A0, $00808080, $00505050, $00303030, $00000000
  );

{ TColorDialog }

procedure TColorDialog.InitializeNewForm;
begin
  inherited;

  Caption := SLangDef('color.dialog.title', '색');
  FColor := clBlack;
  FCustomNext := 0;
end;

{ 주의: 화면은 여기서 짓는다 — <c>InitializeNewForm</c> 은 배율이 확정되기 전이다(그때 핸들이
  생기면 <c>CurrentPPI</c> 와 실제 스케일이 어긋난다). 여기서는 <c>Sc()</c> 가 정확하다. }
procedure TColorDialog.CreateControls;
begin
  inherited;

  BuildContent;
end;

procedure TColorDialog.BuildContent;

  function Sc(AValue: Integer): Integer;
  begin
    Result := MulDiv(AValue, CurrentPPI, 96);
  end;

  function MakeLabel(AParent: TWinControl; const ACaption: string; AX, AY, AW: Integer): TLabel;
  begin
    Result := TLabel.Create(Self);
    Result.Parent := AParent;
    Result.SetBounds(AX, AY, AW, Sc(CLabelH));
    Result.Caption := ACaption;
  end;

  { 주의: 숫자 칸에 지움 단추(×)를 두지 않는다 — 이 칸들은 <b>비울 수 없는</b> 값이고(0~240),
    비우면 곧바로 기본값으로 되돌아간다. 지울 수 없는 것에 지움 단추를 붙이면 누를 때마다
    아무 일도 안 일어나는 단추가 된다. }
  function MakeEdit(AParent: TWinControl; AX, AY: Integer; AOnChange: TNotifyEvent): TEdit;
  begin
    Result := TEdit.Create(Self);
    Result.Parent := AParent;
    Result.SetBounds(AX, AY, Sc(CEditW), Sc(24));
    Result.NumbersOnly := True;
    Result.ShowClearButton := False;
    Result.OnChange := AOnChange;
  end;

begin
  var LBody := TPanel.Create(Self);
  LBody.Parent := Self;
  LBody.Align := alClient;

  var LX := Sc(CPad);
  var LY := Sc(CPad);

  { ── 왼쪽: 기본 색 / 사용자 지정 색 ── }
  MakeLabel(LBody, SLangDef('color.basic', '기본 색(&B):'), LX, LY, Sc(200));
  LY := LY + Sc(CLabelH + 4);

  FBasicGrid := TSwatchGrid.Create(Self);
  FBasicGrid.Parent := LBody;
  FBasicGrid.SetGrid(8, 6);
  FBasicGrid.Colors := TArray<TColor>.Create(
    CBasicColors[0], CBasicColors[1], CBasicColors[2], CBasicColors[3],
    CBasicColors[4], CBasicColors[5], CBasicColors[6], CBasicColors[7],
    CBasicColors[8], CBasicColors[9], CBasicColors[10], CBasicColors[11],
    CBasicColors[12], CBasicColors[13], CBasicColors[14], CBasicColors[15],
    CBasicColors[16], CBasicColors[17], CBasicColors[18], CBasicColors[19],
    CBasicColors[20], CBasicColors[21], CBasicColors[22], CBasicColors[23],
    CBasicColors[24], CBasicColors[25], CBasicColors[26], CBasicColors[27],
    CBasicColors[28], CBasicColors[29], CBasicColors[30], CBasicColors[31],
    CBasicColors[32], CBasicColors[33], CBasicColors[34], CBasicColors[35],
    CBasicColors[36], CBasicColors[37], CBasicColors[38], CBasicColors[39],
    CBasicColors[40], CBasicColors[41], CBasicColors[42], CBasicColors[43],
    CBasicColors[44], CBasicColors[45], CBasicColors[46], CBasicColors[47]);
  FBasicGrid.Left := LX;
  FBasicGrid.Top := LY;
  FBasicGrid.OnChange := DoBasicChange;
  FBasicGrid.OnDblClick := DoGridDblClick;

  LY := LY + FBasicGrid.Height + Sc(CGap * 2);

  MakeLabel(LBody, SLangDef('color.custom', '사용자 지정 색(&C):'), LX, LY, Sc(200));
  LY := LY + Sc(CLabelH + 4);

  FCustomGrid := TSwatchGrid.Create(Self);
  FCustomGrid.Parent := LBody;
  FCustomGrid.SetGrid(8, 2);
  FCustomGrid.Left := LX;
  FCustomGrid.Top := LY;
  FCustomGrid.OnChange := DoCustomChange;
  FCustomGrid.OnDblClick := DoGridDblClick;

  LY := LY + FCustomGrid.Height + Sc(CGap);

  FBtnAdd := TButton.Create(Self);
  FBtnAdd.Parent := LBody;
  FBtnAdd.Caption := SLangDef('color.add', '사용자 지정 색에 추가(&A)');
  FBtnAdd.SetBounds(LX, LY, FBasicGrid.Width, Sc(28));
  FBtnAdd.OnClick := DoAddCustom;

  var LLeftBottom := LY + FBtnAdd.Height;

  { ── 오른쪽: 색상 평면 + 명도 바 ── }
  var LRightX := LX + FBasicGrid.Width + Sc(CPad + CGap);
  var LTop := Sc(CPad + CLabelH + 4);

  { 주의: <b>오른쪽 칸의 폭은 아래 <u>숫자 줄</u>이 정한다.</b> 창 너비를 그 줄 끝(<c>LVal2X +
    CEditW</c>)으로 잡으므로, 평면 폭을 <c>CFieldW</c> 상수로 박아 두면 명도 바 오른쪽에
    쓸모없는 빈 자리가 넓게 남는다.
    주의: 평면을 그 폭에 맞춰 늘린다 — 색을 고르는 면이 넓을수록 정확히 집을 수 있으므로
    남는 자리를 여기에 주는 것이 맞다. <c>CFieldW</c> 는 <b>최소 폭</b>이다. }
  var LNumbersW := Sc(64 + CGap) + Sc(CNumLblW) + Sc(CEditW + CGap * 2) +
    Sc(CNumLblW) + Sc(CEditW);
  var LFieldW := Max(Sc(CFieldW), LNumbersW - Sc(CGap) - Sc(CBarW));

  FField := THueSatField.Create(Self);
  FField.Parent := LBody;
  FField.SetBounds(LRightX, LTop, LFieldW, Sc(CFieldH));
  FField.OnChange := DoFieldChange;

  FBar := TLuminanceBar.Create(Self);
  FBar.Parent := LBody;
  FBar.SetBounds(LRightX + FField.Width + Sc(CGap), LTop, Sc(CBarW), Sc(CFieldH));
  FBar.OnChange := DoBarChange;

  { ── 오른쪽 아래: 미리보기 + 숫자 ── }
  var LNumY := LTop + FField.Height + Sc(CGap);

  FPreview := TSwatchGrid.Create(Self);
  FPreview.Parent := LBody;
  FPreview.SetGrid(1, 1);
  { 주의: <c>SetGrid</c> 가 칸 수에 맞춰 크기를 다시 잡으므로 <b>그 뒤에</b> 자리를 지정한다. }
  FPreview.SetBounds(LRightX, LNumY, Sc(64), Sc(CRowH * 2));
  { 보여 주기만 하는 자리다 — 눌러도 고를 것이 없다. }
  FPreview.Enabled := False;

  var LColX := LRightX + Sc(64 + CGap);
  var LValX := LColX + Sc(CNumLblW);

  MakeLabel(LBody, SLangDef('color.hue', '색상(&E):'), LColX, LNumY + Sc(4), Sc(CNumLblW));
  FEditHue := MakeEdit(LBody, LValX, LNumY, DoHLSEdit);

  MakeLabel(LBody, SLangDef('color.sat', '채도(&S):'), LColX, LNumY + Sc(CRowH + 4), Sc(CNumLblW));
  FEditSat := MakeEdit(LBody, LValX, LNumY + Sc(CRowH), DoHLSEdit);

  MakeLabel(LBody, SLangDef('color.lum', '명도(&L):'), LColX, LNumY + Sc(CRowH * 2 + 4), Sc(CNumLblW));
  FEditLum := MakeEdit(LBody, LValX, LNumY + Sc(CRowH * 2), DoHLSEdit);

  var LCol2X := LValX + Sc(CEditW + CGap * 2);
  var LVal2X := LCol2X + Sc(CNumLblW);

  MakeLabel(LBody, SLangDef('color.red', '빨강(&R):'), LCol2X, LNumY + Sc(4), Sc(CNumLblW));
  FEditRed := MakeEdit(LBody, LVal2X, LNumY, DoRGBEdit);

  MakeLabel(LBody, SLangDef('color.green', '녹색(&G):'), LCol2X, LNumY + Sc(CRowH + 4), Sc(CNumLblW));
  FEditGreen := MakeEdit(LBody, LVal2X, LNumY + Sc(CRowH), DoRGBEdit);

  MakeLabel(LBody, SLangDef('color.blue', '파랑(&U):'), LCol2X, LNumY + Sc(CRowH * 2 + 4), Sc(CNumLblW));
  FEditBlue := MakeEdit(LBody, LVal2X, LNumY + Sc(CRowH * 2), DoRGBEdit);

  { ── 푸터 ── }
  FFooter := TDialogFooter.Create(Self, [dbOK, dbCancel]);
  FFooter.Parent := Self;
  FFooter.OnClick := DoFooterClick;

  { 창 크기 — 내용이 실제로 차지한 만큼 }
  var LRightBottom := LNumY + Sc(CRowH * 3);
  var LContentBottom := Max(LLeftBottom, LRightBottom);
  { 평면·바 줄과 숫자 줄 중 <b>더 오른쪽</b>이 창 폭을 정한다 — 한쪽만 보면 상수가 바뀔 때
    다시 어긋난다. }
  var LContentRight := Max(FBar.Left + FBar.Width, LVal2X + Sc(CEditW));

  ClientWidth := LContentRight + Sc(CPad);
  ClientHeight := LContentBottom + Sc(CPad) + FFooter.Height;
end;

function TColorDialog.ReadEdit(AEdit: TEdit; AMax: Integer; ADefault: Integer): Integer;
begin
  Result := StrToIntDef(Trim(AEdit.Text), ADefault);
  Result := EnsureRange(Result, 0, AMax);
end;

procedure TColorDialog.SyncFromColor(AKeepHueSat: Boolean);
begin
  if FUpdating then
  begin
    Exit;
  end;

  FUpdating := True;
  try
    var LHLS := ColorToHLS(FColor);

    { 주의: 회색(채도 0)은 색상이 정의되지 않는다 — 0 으로 떨어뜨리면 평면의 십자선이 왼쪽 끝으로
      튄다. 그럴 땐 지금 보고 있던 색상·채도를 그대로 둔다(Windows 와 같은 감각). }
    if not AKeepHueSat then
    begin
      FField.SetHueSat(LHLS.Hue, LHLS.Sat);
      FBar.Hue := LHLS.Hue;
      FBar.Sat := LHLS.Sat;
    end;

    FBar.Lum := LHLS.Lum;

    FEditHue.Text := IntToStr(LHLS.Hue);
    FEditSat.Text := IntToStr(LHLS.Sat);
    FEditLum.Text := IntToStr(LHLS.Lum);

    var LRGB := ColorToRGB(FColor);
    FEditRed.Text := IntToStr(GetRValue(LRGB));
    FEditGreen.Text := IntToStr(GetGValue(LRGB));
    FEditBlue.Text := IntToStr(GetBValue(LRGB));

    { 주의: <b>고른 자리 표시가 지금 색을 따라간다.</b> 격자에서 고를 때만 표시를 고치면,
      평면·바·숫자로 색을 바꿀 때 <b>옛 칸에 테두리가 그대로 남아</b> 지금 색과
      다른 칸을 가리킨다.
      주의: <c>SelectColor</c> 는 <b>없으면 -1 로 지운다</b> — 두 격자에 각각 물으면 어느 쪽에도
      없는 색일 때 양쪽이 함께 비고, 한쪽에 있으면 그쪽만 표시된다. 두 격자의 표시는 이렇게
      <b>각자</b> 유지되며, 한쪽이 남의 상태를 지우지 않는다. }
    FBasicGrid.SelectColor(FColor);
    FCustomGrid.SelectColor(FColor);

    FPreview.Colors := TArray<TColor>.Create(FColor);
  finally
    FUpdating := False;
  end;
end;

procedure TColorDialog.SyncFromHLS;
begin
  var LHLS: THLS;
  LHLS.Hue := FField.Hue;
  LHLS.Sat := FField.Sat;
  LHLS.Lum := FBar.Lum;

  FColor := HLSToColor(LHLS);
  SyncFromColor(True);
end;

procedure TColorDialog.DoFieldChange(ASender: TObject);
begin
  if FUpdating then
  begin
    Exit;
  end;

  FBar.Hue := FField.Hue;
  FBar.Sat := FField.Sat;

  { 주의: <b>명도가 끝(0·240)에 있으면 평면을 눌러도 검정·흰색만 나온다.</b> 색상·채도만 바뀌고
    명도는 그대로이기 때문인데, 사용자에게는 <b>고른 색이 반영되지 않는</b> 것으로 보인다
    (들어올 때 색이 검정이면 평면이 통째로 죽은 것처럼 보인다).
    주의: <b>그때만</b> 가운데로 올린다 — 명도가 중간 어디쯤이면 사용자가 정한 밝기이므로
    건드리지 않는다. }
  if (FBar.Lum <= 0) or (FBar.Lum >= HLS_MAX) then
  begin
    FBar.Lum := HLS_MAX div 2;
  end;

  SyncFromHLS;
end;

procedure TColorDialog.DoBarChange(ASender: TObject);
begin
  if FUpdating then
  begin
    Exit;
  end;

  SyncFromHLS;
end;

procedure TColorDialog.DoBasicChange(ASender: TObject);
begin
  if FUpdating then
  begin
    Exit;
  end;

  var LColor := FBasicGrid.SelectedColor;
  if LColor = clNone then
  begin
    Exit;
  end;

  FColor := LColor;
  SyncFromColor;
end;

procedure TColorDialog.DoCustomChange(ASender: TObject);
begin
  if FUpdating then
  begin
    Exit;
  end;

  var LColor := FCustomGrid.SelectedColor;
  if LColor = clNone then
  begin
    Exit;
  end;

  FColor := LColor;
  SyncFromColor;
end;

procedure TColorDialog.DoGridDblClick(ASender: TObject);
begin
  { 칸을 두 번 누르면 그대로 확정 — Windows 와 같다. }
  FConfirmed := True;
  ModalResult := mrOk;
end;

procedure TColorDialog.DoHLSEdit(ASender: TObject);
begin
  if FUpdating then
  begin
    Exit;
  end;

  var LHLS: THLS;
  LHLS.Hue := ReadEdit(FEditHue, HLS_HUE_MAX, FField.Hue);
  LHLS.Sat := ReadEdit(FEditSat, HLS_MAX, FField.Sat);
  LHLS.Lum := ReadEdit(FEditLum, HLS_MAX, FBar.Lum);

  FUpdating := True;
  try
    FField.SetHueSat(LHLS.Hue, LHLS.Sat);
    FBar.Hue := LHLS.Hue;
    FBar.Sat := LHLS.Sat;
    FBar.Lum := LHLS.Lum;
  finally
    FUpdating := False;
  end;

  FColor := HLSToColor(LHLS);

  { 숫자 칸은 사용자가 치는 중이라 다시 쓰지 않는다 — 나머지만 맞춘다. }
  var LRGB := ColorToRGB(FColor);
  FUpdating := True;
  try
    FEditRed.Text := IntToStr(GetRValue(LRGB));
    FEditGreen.Text := IntToStr(GetGValue(LRGB));
    FEditBlue.Text := IntToStr(GetBValue(LRGB));
    FPreview.Colors := TArray<TColor>.Create(FColor);
  finally
    FUpdating := False;
  end;
end;

procedure TColorDialog.DoRGBEdit(ASender: TObject);
begin
  if FUpdating then
  begin
    Exit;
  end;

  var LRGB := ColorToRGB(FColor);
  var LR := ReadEdit(FEditRed, 255, GetRValue(LRGB));
  var LG := ReadEdit(FEditGreen, 255, GetGValue(LRGB));
  var LB := ReadEdit(FEditBlue, 255, GetBValue(LRGB));

  FColor := TColor(RGB(LR, LG, LB));

  var LHLS := ColorToHLS(FColor);
  FUpdating := True;
  try
    FField.SetHueSat(LHLS.Hue, LHLS.Sat);
    FBar.Hue := LHLS.Hue;
    FBar.Sat := LHLS.Sat;
    FBar.Lum := LHLS.Lum;

    FEditHue.Text := IntToStr(LHLS.Hue);
    FEditSat.Text := IntToStr(LHLS.Sat);
    FEditLum.Text := IntToStr(LHLS.Lum);

    FPreview.Colors := TArray<TColor>.Create(FColor);
  finally
    FUpdating := False;
  end;
end;

{ 사용자 지정 색을 16칸으로 채운다. 주의: 빈 칸은 clNone 이다 — SetLength 의 0 은 검정이라, 처음 「추가」 를 누르면
  검은 칸 15개가 생기고 확인하면 그 검정들까지 돌려줬다. }
function PadCustom(const AColors: TArray<TColor>): TArray<TColor>;
begin
  Result := AColors;
  var LOld := Length(Result);
  if LOld < 16 then
  begin
    SetLength(Result, 16);
    for var I := LOld to 15 do
    begin
      Result[I] := clNone;
    end;
  end;
end;

procedure TColorDialog.DoAddCustom(ASender: TObject);
begin
  var LColors := PadCustom(FCustomGrid.Colors);
  LColors[FCustomNext] := FColor;
  FCustomGrid.Colors := LColors;
  FCustomGrid.ItemIndex := FCustomNext;
  FBasicGrid.ItemIndex := -1;

  { 다음 칸으로 — 16칸을 다 쓰면 처음으로 돌아간다(Windows 와 같다). }
  FCustomNext := (FCustomNext + 1) mod 16;
end;

procedure TColorDialog.DoFooterClick(AButton: TDialogButton);
begin
  FConfirmed := AButton = dbOK;
  if FConfirmed then
  begin
    ModalResult := mrOk;
  end
  else
  begin
    ModalResult := mrCancel;
  end;
end;

class function TColorDialog.Execute(var AColor: TColor;
  var ACustom: TArray<TColor>): Boolean;
begin
  var LDlg := TColorDialog.CreateNew(nil);
  try
    LDlg.FColor := AColor;

    if Length(ACustom) > 0 then
    begin
      LDlg.FCustomGrid.Colors := PadCustom(Copy(ACustom));
    end;

    { 처음 색이 기본 색 칸에 있으면 그 칸을 골라 둔다 — 어디서 왔는지 보인다. }
    LDlg.FBasicGrid.SelectColor(AColor);
    LDlg.SyncFromColor;

    Result := LDlg.ShowModal = mrOk;
    if Result then
    begin
      AColor := LDlg.FColor;
      ACustom := LDlg.FCustomGrid.Colors;
    end;
  finally
    LDlg.Free;
  end;
end;

class function TColorDialog.Execute(var AColor: TColor): Boolean;
begin
  var LCustom: TArray<TColor> := nil;
  Result := Execute(AColor, LCustom);
end;

end.
