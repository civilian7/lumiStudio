/// <summary>Quick-pick dialog for a 5-field cron expression.
/// Minute/hour/day/month/weekday each chosen in a combo + preset buttons + preview.</summary>
unit Vcl.CronBuilderDialog;

interface

uses
  System.UITypes,
  System.SysUtils,
  System.Classes,
  System.Types,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.UITypes,
  Winapi.Windows,
  Vcl.Labels,
  Vcl.Buttons,
  Vcl.ComboBox,
  Vcl.Forms,
  System.Lang,
  Vcl.Panel;

type
  /// <summary>Dialog that builds and previews a 5-field cron expression by picking minute, hour, day, month and weekday individually or applying a preset.</summary>
  TCronBuilderDialog = class(TReadyDialog)
  private
    FCboMinute: TComboBox;
    FCboHour: TComboBox;
    FCboDay: TComboBox;
    FCboMonth: TComboBox;
    FCboWeekday: TComboBox;
    FLblPreview: TLabel;
    FBtnOk, FBtnCancel: TButton;
    FFooter: TPanel;
    FResult: string;

    procedure FillCombos;
    procedure ApplyExpression(const ACron: string);
    function  CollectExpression: string;
    procedure UpdatePreview;
    procedure DoChange(Sender: TObject);
    procedure DoPreset(const ACron: string);
    procedure DoPresetMinutely(Sender: TObject);
    procedure DoPresetHourly(Sender: TObject);
    procedure DoPresetDaily9(Sender: TObject);
    procedure DoPresetWeekly(Sender: TObject);
    procedure DoPresetMonthly(Sender: TObject);
    procedure DoOk(Sender: TObject);
    procedure DoCancel(Sender: TObject);
  protected
    procedure CreateControls; override;
  public
    /// <summary>Shows the cron builder dialog. If the user presses OK, returns True + the resulting cron.</summary>
    class function Execute(const AInitial: string; out ACron: string): Boolean;
  end;

implementation

const
  DLG_W = 480;
  DLG_H = 360;
  MARGIN = 12;
  LABEL_W = 70;
  COMBO_W = 180;
  ROW_H = 32;
  BTN_W = 90;
  BTN_H = 28;
  FOOTER_H = 48;

class function TCronBuilderDialog.Execute(const AInitial: string; out ACron: string): Boolean;
var
  LDlg: TCronBuilderDialog;
begin
  Result := False;
  ACron := AInitial;
  LDlg := TCronBuilderDialog.CreateNew(Application);
  try
    LDlg.FillCombos;
    if AInitial <> '' then LDlg.ApplyExpression(AInitial)
    else
    begin
      LDlg.ApplyExpression('* * * * *');
    end;

    LDlg.UpdatePreview;
    if LDlg.ShowModal = mrOk then
    begin
      ACron := LDlg.FResult;
      Result := True;
    end;
  finally
    LDlg.Free;
  end;
end;

procedure TCronBuilderDialog.CreateControls;

  function AddRow(ATop: Integer; const ALabel: string; out ACombo: TComboBox): Integer;
  var
    LLab: TLabel;
  begin
    LLab := TLabel.Create(Self);
    LLab.Parent := ContentPanel;
    LLab.SetBounds(Sc(MARGIN), ATop + Sc(6), Sc(LABEL_W), Sc(20));
    LLab.Caption := ALabel;
    ACombo := TComboBox.Create(Self);
    ACombo.Parent := ContentPanel;
    ACombo.SetBounds(Sc(MARGIN) + Sc(LABEL_W), ATop, Sc(COMBO_W), Sc(26));
    ACombo.OnChange := DoChange;
    Result := ATop + Sc(ROW_H);
  end;

  function AddPresetBtn(ALeft, ATop: Integer; const ACaption: string; AHandler: TNotifyEvent): TButton;
  begin
    Result := TButton.Create(Self);
    Result.Parent := ContentPanel;
    Result.SetBounds(ALeft, ATop, Sc(80), Sc(24));
    Result.Caption := ACaption;
    Result.OnClick := AHandler;
  end;

var
  LY, LBx: Integer;
begin
  ClientWidth := Sc(DLG_W);
  ClientHeight := Sc(DLG_H);
  SetTitle(SLangDef('cron.title', 'Cron 표현식 빌더'));
  ContentPadding := 0;
  Font.Name := SLang('system.font');
  Font.Size := 9;

  { 풋터 }
  FFooter := TPanel.Create(Self);
  FFooter.Parent := ContentPanel;
  FFooter.Align := alBottom;
  FFooter.Height := Sc(FOOTER_H);
  FFooter.BorderEdges := [beTop];

  FBtnOk := TButton.Create(Self);
  FBtnOk.Parent := FFooter;
  FBtnOk.SetBounds(Sc(DLG_W) - Sc(BTN_W) * 2 - Sc(MARGIN) * 2, Sc(10), Sc(BTN_W), Sc(BTN_H));
  FBtnOk.Caption := SLangDef('common.ok', '확인');
  FBtnOk.Default := True;
  FBtnOk.OnClick := DoOk;

  FBtnCancel := TButton.Create(Self);
  FBtnCancel.Parent := FFooter;
  FBtnCancel.SetBounds(Sc(DLG_W) - Sc(BTN_W) - Sc(MARGIN), Sc(10), Sc(BTN_W), Sc(BTN_H));
  FBtnCancel.Caption := SLangDef('common.cancel', '취소');
  FBtnCancel.Cancel := True;
  FBtnCancel.OnClick := DoCancel;

  LY := Sc(MARGIN);
  LY := AddRow(LY, SLangDef('cron.minute', '분'),  FCboMinute);
  LY := AddRow(LY, SLangDef('cron.hour', '시'),    FCboHour);
  LY := AddRow(LY, SLangDef('cron.day', '일'),     FCboDay);
  LY := AddRow(LY, SLangDef('cron.month', '월'),   FCboMonth);
  LY := AddRow(LY, SLangDef('cron.weekday', '요일'), FCboWeekday);

  Inc(LY, Sc(4));

  { 프리셋 버튼 행 }
  LBx := Sc(MARGIN);
  AddPresetBtn(LBx, LY, SLangDef('cron.preset.minutely', '매분'), DoPresetMinutely); Inc(LBx, Sc(86));
  AddPresetBtn(LBx, LY, SLangDef('cron.preset.hourly', '매시'),   DoPresetHourly);   Inc(LBx, Sc(86));
  AddPresetBtn(LBx, LY, SLangDef('cron.preset.daily9', '매일 9시'),   DoPresetDaily9);   Inc(LBx, Sc(86));
  AddPresetBtn(LBx, LY, SLangDef('cron.preset.weekly', '월요일 9시'),   DoPresetWeekly);   Inc(LBx, Sc(86));
  AddPresetBtn(LBx, LY, SLangDef('cron.preset.monthly', '매월 1일'),  DoPresetMonthly);
  Inc(LY, Sc(32));

  { 미리보기 }
  FLblPreview := TLabel.Create(Self);
  FLblPreview.Parent := ContentPanel;
  FLblPreview.SetBounds(Sc(MARGIN), LY, Sc(DLG_W) - Sc(MARGIN) * 2, Sc(22));
  FLblPreview.Font.Style := [fsBold];
end;

procedure TCronBuilderDialog.FillCombos;

  procedure FillRange(ACombo: TComboBox; AMin, AMax: Integer; const AExtras: array of string);
  begin
    ACombo.ClearItems;
    ACombo.AddItem('*', '');
    for var V in AExtras do
      ACombo.AddItem(V, '');

    for var I := AMin to AMax do
      ACombo.AddItem(IntToStr(I), '');
  end;

begin
  FillRange(FCboMinute, 0, 59, ['*/5', '*/10', '*/15', '*/30']);
  FillRange(FCboHour,   0, 23, ['*/2', '*/6', '*/12']);
  FillRange(FCboDay,    1, 31, []);
  FillRange(FCboMonth,  1, 12, []);

  FCboWeekday.ClearItems;
  FCboWeekday.AddItem('*', '');
  FCboWeekday.AddItem('1', '');  // Mon
  FCboWeekday.AddItem('2', '');
  FCboWeekday.AddItem('3', '');
  FCboWeekday.AddItem('4', '');
  FCboWeekday.AddItem('5', '');
  FCboWeekday.AddItem('6', '');
  FCboWeekday.AddItem('0', '');  // Sun
  FCboWeekday.AddItem('1-5', '');
  FCboWeekday.AddItem('6,0', '');
end;

procedure TCronBuilderDialog.ApplyExpression(const ACron: string);

  procedure SetByText(ACombo: TComboBox; const AText: string);
  begin
    for var I := 0 to ACombo.Count - 1 do
      if ACombo.Item[I].Name = AText then
      begin
        ACombo.ItemIndex := I;
        Exit;
      end;
    { 일치 없으면 첫 번째 (*) }
    ACombo.ItemIndex := 0;
  end;

var
  LParts: TArray<string>;
begin
  LParts := ACron.Trim.Split([' ', #9], TStringSplitOptions.ExcludeEmpty);
  if Length(LParts) <> 5 then
  begin
    Exit;
  end;

  SetByText(FCboMinute,  LParts[0]);
  SetByText(FCboHour,    LParts[1]);
  SetByText(FCboDay,     LParts[2]);
  SetByText(FCboMonth,   LParts[3]);
  SetByText(FCboWeekday, LParts[4]);
end;

function TCronBuilderDialog.CollectExpression: string;

  function Pick(ACombo: TComboBox): string;
  begin
    if ACombo.ItemIndex < 0 then
      Result := '*'
    else
      Result := ACombo.Item[ACombo.ItemIndex].Name;
  end;

begin
  Result := Format('%s %s %s %s %s', [
    Pick(FCboMinute), Pick(FCboHour), Pick(FCboDay),
    Pick(FCboMonth), Pick(FCboWeekday)]);
end;

procedure TCronBuilderDialog.UpdatePreview;
begin
  FResult := CollectExpression;
  FLblPreview.Caption := SLangDef('cron.preview', '결과:') + ' ' + FResult;
end;

procedure TCronBuilderDialog.DoChange(Sender: TObject);
begin
  UpdatePreview;
end;

procedure TCronBuilderDialog.DoPreset(const ACron: string);
begin
  ApplyExpression(ACron);
  UpdatePreview;
end;

procedure TCronBuilderDialog.DoPresetMinutely(Sender: TObject);
begin
  DoPreset('* * * * *');
end;

procedure TCronBuilderDialog.DoPresetHourly(Sender: TObject);
begin
  DoPreset('0 * * * *');
end;

procedure TCronBuilderDialog.DoPresetDaily9(Sender: TObject);
begin
  DoPreset('0 9 * * *');
end;

procedure TCronBuilderDialog.DoPresetWeekly(Sender: TObject);
begin
  DoPreset('0 9 * * 1');
end;

procedure TCronBuilderDialog.DoPresetMonthly(Sender: TObject);
begin
  DoPreset('0 9 1 * *');
end;

procedure TCronBuilderDialog.DoOk(Sender: TObject);
begin
  FResult := CollectExpression;
  ModalResult := mrOk;
end;

procedure TCronBuilderDialog.DoCancel(Sender: TObject);
begin
  ModalResult := mrCancel;
end;

end.
