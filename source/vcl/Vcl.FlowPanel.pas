/// <summary>
///   자동 흐름 배치 컨테이너. VCL TFlowPanel 대응 SC D2D 버전.
/// </summary>
unit Vcl.FlowPanel;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.UITypes,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Container,
  Vcl.Direct2D,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>
  ///   흐름 방향.
  /// </summary>
  TFlowDirection = (
    fdLeftToRight,
    fdTopToBottom
  );

  /// <summary>
  ///   자동 흐름 배치 컨테이너. VCL TFlowPanel 대응.
  ///   자식 컨트롤을 행 또는 열 방향으로 자동 배치합니다.
  ///   테두리(ShowBorder/BorderColor/CornerRadius/BorderEdges)는 base 에서 관리합니다.
  /// </summary>
  TCustomFlowPanel = class(TCustomContainer)
  private
    FAutoWrap: Boolean;
    FFlowStyle: TFlowDirection;
    FHSpacing: Integer;
    FVSpacing: Integer;

    procedure SetFlowStyle(AValue: TFlowDirection);
    procedure SetAutoWrap(AValue: Boolean);
    procedure SetHSpacing(AValue: Integer);
    procedure SetVSpacing(AValue: Integer);
    function  IsPaddingStored: Boolean;
    function  ZeroPaddingSides: Integer;
    procedure ReadZeroPaddingSides(AReader: TReader);
    procedure WriteZeroPaddingSides(AWriter: TWriter);
  protected
    /// <summary>0 인 Padding 변을 <c>ZeroPaddingSides</c>(비트: 왼·위·오른·아래)로 적는다.</summary>
    procedure DefineProperties(AFiler: TFiler); override;
    procedure AlignControls(AControl: TControl; var ARect: TRect); override;
  public
    constructor Create(AOwner: TComponent); override;

  published
    { 주의: 상속 프로퍼티 재노출 — <b>published</b> 여야 한다. <b>public</b> 이면 코드로는
      쓸 수 있어도 오브젝트 인스펙터에 안 보이고 .dfm 에도 저장되지 않는다(디자이너에서
      Padding 을 줄 수 없다). 생성자 기본값은 (8,8,8,8) 이라 그대로면 Padding 을 쓰지 않는다.
      주의: TPadding 의 각 변은 published default 가 0 이라 0 인 변은 .dfm 에 남지 않는다 —
      읽으면 생성자의 8 이 되살아나므로 0 인 변은 ZeroPaddingSides 로 따로 적는다. }
    property Align;
    property AlignWithMargins;
    property Anchors;
    property Color;
    property Constraints;
    property Enabled;
    property Font;
    property Height;
    property Hint;
    property Margins;
    property Padding stored IsPaddingStored;
    property ParentShowHint;
    property ShowHint;
    property Visible;
    property Width;

    property OnClick;
    property OnMouseDown;
    property OnMouseEnter;
    property OnMouseLeave;
    property OnMouseMove;
    property OnMouseUp;
    property OnResize;
    /// <summary>
    ///   흐름 방향 (기본 fdLeftToRight). 좌→우 행 우선 또는 상→하 열 우선.
    /// </summary>
    property FlowStyle: TFlowDirection read FFlowStyle write SetFlowStyle default fdLeftToRight;
    /// <summary>
    ///   자동 줄바꿈 여부 (기본 True). 자식이 경계를 넘으면 다음 행/열로 넘깁니다.
    /// </summary>
    property AutoWrap: Boolean read FAutoWrap write SetAutoWrap default True;
    /// <summary>
    ///   자식 간 수평 간격 (96DPI 논리값, 기본 6).
    /// </summary>
    property HSpacing: Integer read FHSpacing write SetHSpacing default 6;
    /// <summary>
    ///   자식 간 수직 간격 (96DPI 논리값, 기본 6).
    /// </summary>
    property VSpacing: Integer read FVSpacing write SetVSpacing default 6;
  end;

  [ComponentPlatforms(pfidWindows)]
  TFlowPanel = class(TCustomFlowPanel)
  end;

implementation

{$REGION 'uses'}
uses
  System.Math;
{$ENDREGION}

{$REGION 'TFlowPanel'}

function TCustomFlowPanel.IsPaddingStored: Boolean;
begin
  Result := StoredUnlessDefault(Self, (Padding.Left = 8) and (Padding.Top = 8) and
    (Padding.Right = 8) and (Padding.Bottom = 8));
end;

function TCustomFlowPanel.ZeroPaddingSides: Integer;
begin
  Result := 0;
  if Padding.Left = 0 then
    Result := Result or 1;
  if Padding.Top = 0 then
    Result := Result or 2;
  if Padding.Right = 0 then
    Result := Result or 4;
  if Padding.Bottom = 0 then
    Result := Result or 8;
end;

procedure TCustomFlowPanel.DefineProperties(AFiler: TFiler);
begin
  inherited;

  AFiler.DefineProperty('ZeroPaddingSides', ReadZeroPaddingSides, WriteZeroPaddingSides,
    IsPaddingStored and (ZeroPaddingSides <> 0));
end;

procedure TCustomFlowPanel.ReadZeroPaddingSides(AReader: TReader);
var
  LSides: Integer;
begin
  LSides := AReader.ReadInteger;
  if LSides and 1 <> 0 then
    Padding.Left := 0;
  if LSides and 2 <> 0 then
    Padding.Top := 0;
  if LSides and 4 <> 0 then
    Padding.Right := 0;
  if LSides and 8 <> 0 then
    Padding.Bottom := 0;
end;

procedure TCustomFlowPanel.WriteZeroPaddingSides(AWriter: TWriter);
begin
  AWriter.WriteInteger(ZeroPaddingSides);
end;

constructor TCustomFlowPanel.Create(AOwner: TComponent);
begin
  inherited;

  FFlowStyle := fdLeftToRight;
  FAutoWrap  := True;
  FHSpacing  := 6;
  FVSpacing  := 6;

  { 기본 안쪽 여백 — 표준 VCL TPadding(0 이 기본)을 그대로 두면 자식이 테두리에 바로
    붙어 보인다. AlignControls 가 Padding.Left/Top/Right/Bottom 을 읽어 적용하므로
    값만 채운다 — DPI 스케일은 TControl.ChangeScale 이 Padding 을 자동으로 처리한다. }
  Padding.SetBounds(8, 8, 8, 8);

  Width  := 185;
  Height := 105;
end;

procedure TCustomFlowPanel.AlignControls(AControl: TControl; var ARect: TRect);
var
  LHS: Integer;
  LVS: Integer;
  LX: Integer;
  LY: Integer;
  LMaxLine: Integer;
begin
  LHS := MulDiv(FHSpacing, CurrentPPI, 96);
  LVS := MulDiv(FVSpacing, CurrentPPI, 96);

  var LBounds := ClientRect;
  Inc(LBounds.Left,   Padding.Left);
  Inc(LBounds.Top,    Padding.Top);
  Dec(LBounds.Right,  Padding.Right);
  Dec(LBounds.Bottom, Padding.Bottom);

  LX := LBounds.Left;
  LY := LBounds.Top;
  LMaxLine := 0;

  for var I := 0 to ControlCount - 1 do
  begin
    var LCtrl := Controls[I];

    if not LCtrl.Visible then
    begin
      Continue;
    end;

    if LCtrl.Align <> alNone then
    begin
      Continue;
    end;

    if FFlowStyle = fdLeftToRight then
    begin
      { 줄바꿈 필요 여부 }
      if FAutoWrap and (LX > LBounds.Left) and (LX + LCtrl.Width > LBounds.Right) then
      begin
        LX := LBounds.Left;
        Inc(LY, LMaxLine + LVS);
        LMaxLine := 0;
      end;

      LCtrl.SetBounds(LX, LY, LCtrl.Width, LCtrl.Height);
      Inc(LX, LCtrl.Width + LHS);
      LMaxLine := Max(LMaxLine, LCtrl.Height);
    end
    else
    begin
      { fdTopToBottom: 열 방향 }
      if FAutoWrap and (LY > LBounds.Top) and (LY + LCtrl.Height > LBounds.Bottom) then
      begin
        LY := LBounds.Top;
        Inc(LX, LMaxLine + LHS);
        LMaxLine := 0;
      end;

      LCtrl.SetBounds(LX, LY, LCtrl.Width, LCtrl.Height);
      Inc(LY, LCtrl.Height + LVS);
      LMaxLine := Max(LMaxLine, LCtrl.Width);
    end;
  end;

  inherited;
end;

procedure TCustomFlowPanel.SetFlowStyle(AValue: TFlowDirection);
begin
  if FFlowStyle <> AValue then
  begin
    FFlowStyle := AValue;
    Realign;
  end;
end;

procedure TCustomFlowPanel.SetAutoWrap(AValue: Boolean);
begin
  if FAutoWrap <> AValue then
  begin
    FAutoWrap := AValue;
    Realign;
  end;
end;

procedure TCustomFlowPanel.SetHSpacing(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FHSpacing <> AValue then
  begin
    FHSpacing := AValue;
    Realign;
  end;
end;

procedure TCustomFlowPanel.SetVSpacing(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FVSpacing <> AValue then
  begin
    FVSpacing := AValue;
    Realign;
  end;
end;

{$ENDREGION}

initialization
  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TFlowPanel]);

end.
