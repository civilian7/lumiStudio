/// <summary>
///   Automatic flow layout container. Platform D2D version of VCL TFlowPanel.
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
  ///   Flow direction.
  /// </summary>
  TFlowDirection = (
    fdLeftToRight,
    fdTopToBottom
  );

  /// <summary>
  ///   Automatic flow layout container. Counterpart of VCL TFlowPanel.
  ///   Places child controls automatically in rows or columns.
  ///   The border (ShowBorder/BorderColor/CornerRadius/BorderEdges) is managed by the base.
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
    /// <summary>Records the Padding sides that are 0 in <c>ZeroPaddingSides</c> (bits: left, top, right, bottom).</summary>
    procedure DefineProperties(AFiler: TFiler); override;
    procedure AlignControls(AControl: TControl; var ARect: TRect); override;
  public
    constructor Create(AOwner: TComponent); override;

  published
    { Warning: re-exposed inherited property - it must be published. As public it can be used in code but does not show
      in the object inspector and is not saved in .dfm (Padding cannot be given in the designer). The constructor
      default is (8,8,8,8), so leaving it means not using Padding.
      Warning: the published default of each TPadding side is 0, so a side of 0 is not left in .dfm - reading would
      bring back the constructor's 8, so sides of 0 are recorded separately in ZeroPaddingSides. }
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
    ///   Flow direction (default fdLeftToRight). Left-to-right rows first or top-to-bottom columns first.
    /// </summary>
    property FlowStyle: TFlowDirection read FFlowStyle write SetFlowStyle default fdLeftToRight;
    /// <summary>
    ///   Automatic wrapping (default True). A child that would cross the boundary goes to the next row or column.
    /// </summary>
    property AutoWrap: Boolean read FAutoWrap write SetAutoWrap default True;
    /// <summary>
    ///   Horizontal gap between children (96 DPI logical value, default 6).
    /// </summary>
    property HSpacing: Integer read FHSpacing write SetHSpacing default 6;
    /// <summary>
    ///   Vertical gap between children (96 DPI logical value, default 6).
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
