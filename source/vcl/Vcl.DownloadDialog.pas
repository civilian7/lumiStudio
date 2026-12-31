/// <summary>
///   Determinate (%/speed/ETA) modal download dialog. Runs TDownloader on a worker thread and reflects progress into
///   the UI by timer polling (global Threading &amp; UI rule: UI access only on the main thread — the worker only
///   updates shared fields, the timer reads and draws).
///   The modal closes only when the worker is done (FDone), so the dialog is never freed before the worker.
/// </summary>
unit Vcl.DownloadDialog;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.SysUtils,
  System.Classes,
  Vcl.WinControls,
  Vcl.WinForms,
  Winapi.Messages,
  Winapi.Windows,
  Vcl.Forms;
{$ENDREGION}

type
  /// <summary>Modal download dialog.</summary>
  TDownloadDialog = class(TDialog)
  private
    const TIMER_ID = 1;
    const DLG_W = 400;
    const DLG_H = 170;
    const BAR_H = 6;
    const PAD = 20;
  private
    FBarPanel: TObject;       { TPanel — determinate fill }
    FCancel: Integer;         { Polled by the worker }
    FDone: Integer;           { Worker done flag }
    FErr: string;
    FFraction: Double;        { 0..1 — updated by the worker, read by the timer }
    FRecv: Int64;
    FResult: Integer;         { Ord(TDownloadResult) }
    FStartTick: Cardinal;
    FStatLabel: TObject;      { TLabel — speed/ETA }
    FTotal: Int64;

    procedure CancelClick(ASender: TObject);
    procedure UpdateStatLabel;
    procedure WMTimer(var AMsg: TWMTimer); message WM_TIMER;
  protected
    procedure CMDialogKey(var AMsg: TCMDialogKey); message CM_DIALOGKEY;
    procedure CreateWnd; override;
    procedure DestroyWnd; override;
  public
    /// <summary>Modal download. True on success (ddrCompleted), otherwise False + AError.</summary>
    /// <param name="ATitle">Caption title</param>
    /// <param name="AUrl">Download URL</param>
    /// <param name="ADestPath">Final save path</param>
    /// <param name="AExpectedSha256">Expected SHA256 — verification skipped if empty</param>
    /// <param name="AError">Failure reason</param>
    /// <returns>Whether successful</returns>
    class function Execute(const ATitle, AUrl, ADestPath, AExpectedSha256: string; out AError: string): Boolean; static;
    /// <summary>If closing is requested before the worker ends, requests download cancel, and allows closing only after the worker ends.</summary>
    function  CloseQuery: Boolean; override;
  end;

implementation

{$REGION 'uses'}
uses
  System.Types,
  System.Threading,
  Vcl.Labels,
  Vcl.Buttons,
  Vcl.Panel,
  System.Lang,
  Vcl.Style,
  Vcl.Themes,
  Vcl.Direct2D,
  System.Utils,
  Vcl.Downloader,
  Vcl.Color,
  Vcl.ControlEvents;
{$ENDREGION}

{$REGION 'TDownloadDialog'}

class function TDownloadDialog.Execute(const ATitle, AUrl, ADestPath, AExpectedSha256: string; out AError: string): Boolean;
var
  LDlg: TDownloadDialog;
  LBody: TPanel;
  LFileLbl: TLabel;
  LStatLbl: TLabel;
  LBar: TPanel;
  LCancelBtn: TButton;
begin
  AError := '';
  LDlg := TDownloadDialog.CreateNew(Application);
  try
    { 주의: CreateNew 가 이미 화면 배율에 맞춰 둔 폼이다(TCustomForm.CreateNew) — 여기서 주는
      크기·좌표는 VCL 이 더 올려 주지 않으므로 96DPI 논리값을 Sc 로 올린다. }
    LDlg.Width := LDlg.Sc(DLG_W);
    LDlg.Height := LDlg.Sc(DLG_H);
    LDlg.FormStyle := fsStayOnTop;
    LDlg.SetTitle(ATitle);
    LDlg.KeyPreview := True;
    LDlg.FCancel := 0;
    LDlg.FDone := 0;
    LDlg.FFraction := 0;
    LDlg.FRecv := 0;
    LDlg.FTotal := -1;
    LDlg.FResult := Ord(ddrFailed);

    LBody := LDlg.ContentPanel;

    LFileLbl := TLabel.Create(LDlg);
    LFileLbl.Parent := LBody;
    LFileLbl.SetBounds(LDlg.Sc(PAD), LDlg.Sc(PAD), LDlg.Sc(DLG_W - PAD * 2), LDlg.Sc(18));
    LFileLbl.Caption := ExtractFileName(ADestPath);

    LBar := TPanel.Create(LDlg);
    LBar.Parent := LBody;
    LBar.SetBounds(LDlg.Sc(PAD), LDlg.Sc(PAD + 26), LDlg.Sc(DLG_W - PAD * 2), LDlg.Sc(BAR_H));
    LDlg.FBarPanel := LBar;
    LBar.OnPaint := MapEvent(LBar,
      procedure(ASender: TObject; AD2D: TD2DCanvas)
      var
        LW: Integer;
        LFill: Integer;
      begin
        if AD2D = nil then
          Exit;

        LW := LBar.ClientWidth;
        var LTrackColor: TColor;
        ResolveStyleColor(LDlg.ResolvedPartStyle('item', ssNormal).Bg, Theme('border'), LTrackColor);
        AD2D.FillRect(Rect(0, 0, LW, LBar.ClientHeight), LTrackColor);
        LFill := Round(LW * LDlg.FFraction);
        if LFill > 0 then
        begin
          var LFillColor: TColor;
          ResolveStyleColor(LDlg.ResolvedPartStyle('item', ssChecked).Bg, Theme('accent'), LFillColor);
          AD2D.FillRect(Rect(0, 0, LFill, LBar.ClientHeight), LFillColor);
        end;
      end);

    LStatLbl := TLabel.Create(LDlg);
    LStatLbl.Parent := LBody;
    LStatLbl.SetBounds(LDlg.Sc(PAD), LDlg.Sc(PAD + 26 + BAR_H + 8), LDlg.Sc(DLG_W - PAD * 2), LDlg.Sc(18));
    LStatLbl.Caption := '';
    LDlg.FStatLabel := LStatLbl;

    LCancelBtn := TButton.Create(LDlg);
    LCancelBtn.Parent := LBody;
    LCancelBtn.Caption := SLangDef('common.cancel', '취소');
    LCancelBtn.SetBounds(LDlg.Sc(DLG_W - PAD - 96), LDlg.Sc(DLG_H - 56), LDlg.Sc(96), LDlg.Sc(28));
    LCancelBtn.OnClick := LDlg.CancelClick;

    { 워커 스레드에서 다운로드 — UI 접근 금지, 공유 필드만 갱신 }
    TTask.Run(
      procedure
      var
        LErr: string;
        LRes: TDownloadResult;
      begin
        { Download 가 예외(디스크풀·연결끊김 등)를 던지면 완료로 오인되지 않게 기본 실패값을 먼저 둔다. }
        LDlg.FResult := -1;
        try
          try
            LRes := TDownloader.Download(AUrl, ADestPath, AExpectedSha256,
              procedure(ABytesReceived, ATotalBytes: Int64)
              begin
                LDlg.FRecv := ABytesReceived;
                LDlg.FTotal := ATotalBytes;
                if ATotalBytes > 0 then
                  LDlg.FFraction := ABytesReceived / ATotalBytes;
              end,
              @LDlg.FCancel, LErr);

            LDlg.FErr := LErr;
            LDlg.FResult := Ord(LRes);
          except
            on E: Exception do
              LDlg.FErr := E.Message;
          end;
        finally
          { FDone 은 반드시 설정한다 — 안 그러면 CloseQuery 가 영원히 닫기를 거부해 다이얼로그가 잠긴다. }
          InterlockedExchange(LDlg.FDone, 1);
        end;
      end);

    LDlg.ShowModal;

    { 주의: <c>CloseQuery</c> 가 완료 전에는 닫기를 거부하지만, <b>앱 종료는 그것을 묻지 않고</b> 모달 루프를
      푼다. 그대로 해제하면 워커가 해제된 폼의 필드에 쓴다. 취소를 알리고 워커가 끝나기를 기다린다. }
    if LDlg.FDone = 0 then
    begin
      InterlockedExchange(LDlg.FCancel, 1);
      while LDlg.FDone = 0 do
      begin
        CheckSynchronize(20);
      end;
    end;

    AError := LDlg.FErr;
    Result := LDlg.FResult = Ord(ddrCompleted);
  finally
    LDlg.Free;
  end;
end;

procedure TDownloadDialog.UpdateStatLabel;
var
  LElapsed: Double;
  LSpeed: Double;
  LEtaSec: Integer;
  LMsg: string;
begin
  if FStatLabel = nil then
    Exit;

  LElapsed := (GetTickCount - FStartTick) / 1000.0;
  if LElapsed < 0.001 then
    LElapsed := 0.001;

  LSpeed := FRecv / LElapsed;  { bytes/sec, 누적 평균 }

  if FTotal > 0 then
    LMsg := Format('%s / %s', [FormatHumanBytes(FRecv), FormatHumanBytes(FTotal)])
  else
    LMsg := FormatHumanBytes(FRecv);

  if LSpeed > 0 then
    LMsg := LMsg + Format(' · %s/s', [FormatHumanBytes(Round(LSpeed))]);

  if (FTotal > 0) and (LSpeed > 0) then
  begin
    LEtaSec := Round((FTotal - FRecv) / LSpeed);
    if LEtaSec < 0 then
      LEtaSec := 0;

    LMsg := LMsg + Format(' · %s %d:%.2d',
      [SLangDef('download.remaining', '남은'), LEtaSec div 60, LEtaSec mod 60]);
  end;

  TLabel(FStatLabel).Caption := LMsg;
end;

procedure TDownloadDialog.WMTimer(var AMsg: TWMTimer);
begin
  if AMsg.TimerID <> TIMER_ID then
  begin
    inherited;

    Exit;
  end;

  if FBarPanel <> nil then
    TPanel(FBarPanel).Invalidate;

  UpdateStatLabel;

  if (FDone <> 0) and (ModalResult = mrNone) then
    ModalResult := mrOk;
end;

procedure TDownloadDialog.CancelClick(ASender: TObject);
begin
  InterlockedExchange(FCancel, 1);
  if FStatLabel <> nil then
    TLabel(FStatLabel).Caption := SLangDef('common.cancelling', '취소 중...');
end;

function TDownloadDialog.CloseQuery: Boolean;
begin
  { 타이틀바 X / Alt+F4 로 다운로드 진행 중 닫으면 워커가 아직 LDlg 필드를 쓰는 중에 다이얼로그가
    Free 되어 UAF. 완료(FDone) 전에는 즉시 닫지 않고 취소만 신호한다. 워커 완료 시 WMTimer 가
    ModalResult 를 설정해 정상적으로 닫힌다. }
  if FDone = 0 then
  begin
    InterlockedExchange(FCancel, 1);
    if FStatLabel <> nil then
    begin
      TLabel(FStatLabel).Caption := SLangDef('common.cancelling', '취소 중...');
    end;

    Result := False;
    Exit;
  end;

  Result := True;
end;

procedure TDownloadDialog.CMDialogKey(var AMsg: TCMDialogKey);
begin
  { ESC 가 모달을 즉시 닫지 않게 — 워커 취소만 신호하고 완료(WMTimer) 시 닫힌다 }
  if AMsg.CharCode = VK_ESCAPE then
  begin
    InterlockedExchange(FCancel, 1);
    AMsg.Result := 1;
    Exit;
  end;

  inherited;
end;

procedure TDownloadDialog.CreateWnd;
begin
  inherited;

  FStartTick := GetTickCount;
  SetTimer(Handle, TIMER_ID, 100, nil);
end;

procedure TDownloadDialog.DestroyWnd;
begin
  KillTimer(Handle, TIMER_ID);

  inherited;
end;

{$ENDREGION}

end.
