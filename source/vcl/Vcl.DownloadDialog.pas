/// <summary>
///   확정형(%/속도/ETA) 모달 다운로드 다이얼로그. 워커 스레드에서 TDownloader 를
///   구동하고, 진행률은 타이머 폴링으로 UI 에 반영한다(전역 Threading & UI 규칙:
///   UI 접근은 메인 스레드만 — 워커는 공유 필드만 갱신, 타이머가 읽어 그린다).
///   모달은 워커 완료(FDone) 시에만 닫히므로 다이얼로그가 워커보다 먼저 해제되지 않는다.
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
  /// <summary>모달 다운로드 다이얼로그.</summary>
  TDownloadDialog = class(TDialog)
  private
    const TIMER_ID = 1;
    const DLG_W = 400;
    const DLG_H = 170;
    const BAR_H = 6;
    const PAD = 20;
  private
    FBarPanel: TObject;       { TPanel — 확정형 fill }
    FCancel: Integer;         { 워커가 폴링 }
    FDone: Integer;           { 워커 완료 플래그 }
    FErr: string;
    FFraction: Double;        { 0..1 — 워커 갱신, 타이머 읽음 }
    FRecv: Int64;
    FResult: Integer;         { Ord(TDownloadResult) }
    FStartTick: Cardinal;
    FStatLabel: TObject;      { TLabel — 속도/ETA }
    FTotal: Int64;

    procedure CancelClick(ASender: TObject);
    procedure UpdateStatLabel;
    procedure WMTimer(var AMsg: TWMTimer); message WM_TIMER;
  protected
    procedure CMDialogKey(var AMsg: TCMDialogKey); message CM_DIALOGKEY;
    procedure CreateWnd; override;
    procedure DestroyWnd; override;
  public
    /// <summary>모달 다운로드. 성공(ddrCompleted) 시 True, 그 외 False + AError.</summary>
    /// <param name="ATitle">캡션 제목</param>
    /// <param name="AUrl">다운로드 URL</param>
    /// <param name="ADestPath">최종 저장 경로</param>
    /// <param name="AExpectedSha256">기대 SHA256 — 빈 문자열이면 검증 skip</param>
    /// <param name="AError">실패 사유</param>
    /// <returns>성공 여부</returns>
    class function Execute(const ATitle, AUrl, ADestPath, AExpectedSha256: string; out AError: string): Boolean; static;
    /// <summary>워커가 끝나기 전에 닫기를 요청하면 다운로드 취소를 요청하고, 워커가 끝난 뒤에만 닫기를 허용한다.</summary>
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
