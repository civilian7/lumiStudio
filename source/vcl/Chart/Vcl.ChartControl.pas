/// <summary>Base of chart controls: draws the picture on a surface in physical px with 96DPI coordinates and keeps
/// it, and draws the things that follow the mouse (tooltip, crosshair) on top separately. The whole picture is not
/// redrawn every time the mouse moves.</summary>
unit Vcl.ChartControl;

interface

{$REGION 'uses'}
uses
  System.Types,
  System.Classes,
  System.SysUtils,
  System.UITypes,
  Vcl.Controls,
  Vcl.Graphics,
  Vcl.Canvas,
  Vcl.Direct2D;
{$ENDREGION}

type
  /// <summary>Chart control that keeps its picture. A descendant draws the picture in PaintGround and what is on top of
/// it in PaintOver.</summary>
  /// <remarks>Call Invalidate when the picture changes, and InvalidateOver when only what is on top changes.</remarks>
  TChartControl = class(TCustomControl)
  private
    FSurface: TD2DBitmapCanvas;
    FGround: TArray<Cardinal>;
    FGroundWidth: Integer;
    FGroundHeight: Integer;
    FIsGroundStale: Boolean;
    FIsOverOnly: Boolean;
    function FitSurface: Boolean;
  protected
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    /// <summary>The picture. Paint the background too. Positions are in 96DPI px.</summary>
    procedure PaintGround(const ACanvas: TCanvasBase; AWidth, AHeight: Single); virtual; abstract;
    /// <summary>What is placed on the picture. Draw on the surface that already has the kept picture.</summary>
    procedure PaintOver(const ACanvas: TCanvasBase; AWidth, AHeight: Single); virtual;
    /// <summary>Whether there is something to place on the picture now. None by default.</summary>
    function HasOver: Boolean; virtual;
    /// <summary>Whether there is a picture to draw. If not, it is only painted with GroundColor.</summary>
    function HasPicture: Boolean; virtual;
    /// <summary>Whether the picture has changed without Invalidate (for a control that learns of data changes only when
/// drawing).</summary>
    function NeedsGround: Boolean; virtual;
    /// <summary>Color to paint when there is no picture or the surface could not be created.</summary>
    function GroundColor: TColor; virtual;
  public
    function SurfaceColor: TColor; override;
  protected
    /// <summary>Keeps the picture and redraws only what is on top of it.</summary>
    procedure InvalidateOver;
    /// <summary>Discards the surface: when the DPI changes, it is created anew at the next drawing.</summary>
    procedure DropSurface;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    /// <summary>Makes the picture be redrawn.</summary>
    procedure Invalidate; override;
  end;

implementation

{$REGION 'uses'}
uses
  Charting.Types;
{$ENDREGION}

{$REGION 'TChartControl'}
constructor TChartControl.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FIsGroundStale := True;
end;

destructor TChartControl.Destroy;
begin
  FreeAndNil(FSurface);
  inherited;
end;

procedure TChartControl.PaintOver(const ACanvas: TCanvasBase; AWidth, AHeight: Single);
begin
end;

function TChartControl.HasOver: Boolean;
begin
  Result := False;
end;

function TChartControl.HasPicture: Boolean;
begin
  Result := True;
end;

function TChartControl.NeedsGround: Boolean;
begin
  Result := False;
end;

function TChartControl.GroundColor: TColor;
begin
  Result := PlainColor;
end;

function TChartControl.SurfaceColor: TColor;
begin
  Result := GroundColor;
end;

procedure TChartControl.Invalidate;
begin
  if not FIsOverOnly then
  begin
    FIsGroundStale := True;
  end;

  inherited;
end;

procedure TChartControl.InvalidateOver;
begin
  FIsOverOnly := True;
  try
    Invalidate;
  finally
    FIsOverOnly := False;
  end;
end;

procedure TChartControl.DropSurface;
begin
  FreeAndNil(FSurface);
  FIsGroundStale := True;
end;

function TChartControl.FitSurface: Boolean;
begin
  // CurrentTarget 이 없으면 앞의 EndDraw 가 실패해 버려진 면이다 — 새로 만들어야 다시 그려진다
  if (FSurface <> nil) and (FSurface.BitmapWidth = ClientWidth) and (FSurface.BitmapHeight = ClientHeight) and
    (FSurface.Dpi = CurrentPPI) and Assigned(FSurface.CurrentTarget) then
  begin
    Exit(True);
  end;

  FreeAndNil(FSurface);
  FIsGroundStale := True;
  try
    FSurface := TD2DBitmapCanvas.Create(ClientWidth, ClientHeight, CurrentPPI);
  except
    // 면을 못 만들었다고(드라이버, 자원) 그리는 중에 예외를 내보내면 WM_PAINT 가 끝없이 다시 온다.
    // 바탕만 칠하고, 다음에 그릴 때 다시 만든다.
    on E: Exception do
    begin
      ChartWarnOnce('chart-surface', Format('차트가 그릴 면을 만들지 못했습니다: %s: %s', [E.ClassName, E.Message]));
      Exit(False);
    end;
  end;

  Result := True;
end;

procedure TChartControl.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  if (ClientWidth <= 0) or (ClientHeight <= 0) then
  begin
    Exit;
  end;

  if not HasPicture or not FitSurface then
  begin
    ACanvas.FillRect(ClientRect, GroundColor);
    Exit;
  end;

  // 그리는 쪽은 96DPI 의 자리로 그리고, 면이 물리 px 로 키운다(글, 선, 여백이 모두 또렷하다)
  var LWidth: Single := ClientWidth * 96 / CurrentPPI;
  var LHeight: Single := ClientHeight * 96 / CurrentPPI;
  var LCount := ClientWidth * ClientHeight;

  if FIsGroundStale or NeedsGround or (Length(FGround) <> LCount) or (FGroundWidth <> ClientWidth) or
    (FGroundHeight <> ClientHeight) then
  begin
    if not FSurface.BeginDraw then
    begin
      ACanvas.FillRect(ClientRect, GroundColor);
      Exit;
    end;

    try
      PaintGround(FSurface, LWidth, LHeight);
    finally
      FSurface.EndDraw;
    end;

    SetLength(FGround, LCount);
    if not FSurface.CopyPixelsTo(PByte(FGround), ClientWidth * 4) then
    begin
      FGround := nil;
      Exit;
    end;

    FGroundWidth := ClientWidth;
    FGroundHeight := ClientHeight;
    FIsGroundStale := False;
  end;

  var LPixels := FGround;
  if HasOver then
  begin
    // 간직한 그림을 면에 다시 놓고 그 위에 그린다. 투명한 면에 따로 그려 겹치면 글이 흐려진다.
    if not FSurface.BeginDraw then
    begin
      Exit;
    end;

    try
      var LKept := FSurface.CreateBitmapFromBuffer(@FGround[0], ClientWidth, ClientHeight);
      if LKept <> nil then
      begin
        // 면의 자리는 96DPI 다: 물리 px 그대로 놓이도록 그만큼 줄인다
        FSurface.PushTransform(TMatrix.Scaling(96 / CurrentPPI, 96 / CurrentPPI));
        try
          FSurface.DrawBitmap(LKept, ClientRect, 1.0, bqNearest);
        finally
          FSurface.PopTransform;
        end;
      end;

      PaintOver(FSurface, LWidth, LHeight);
    finally
      FSurface.EndDraw;
    end;

    LPixels := nil;
    SetLength(LPixels, LCount);
    if not FSurface.CopyPixelsTo(PByte(LPixels), ClientWidth * 4) then
    begin
      Exit;
    end;
  end;

  var LPicture := ACanvas.CreateBitmapFromBuffer(@LPixels[0], ClientWidth, ClientHeight);
  if LPicture <> nil then
  begin
    ACanvas.DrawBitmap(LPicture, ClientRect, 1.0, bqNearest);
  end;
end;
{$ENDREGION}

end.
