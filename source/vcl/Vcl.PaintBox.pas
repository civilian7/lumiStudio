/// <summary>
///   User D2D paint surface. Platform D2D version of VCL TPaintBox.
/// </summary>
unit Vcl.PaintBox;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.UITypes,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Graphics,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.UIAProvider;
{$ENDREGION}

resourcestring
  SPaintBoxOffscreenRenderFailed = '페인트박스 오프스크린 렌더에 실패했습니다 (D2D 렌더타깃 없음)';
  SPaintBoxPixelReadFailed = '페인트박스 픽셀을 읽어오지 못했습니다 (ID2D1DeviceContext 없음)';

type
  /// <summary>Exception reporting render or export failure of TPaintBox.</summary>
  EPaintBoxError = class(Exception);

  /// <summary>
  ///   D2D paint event: the method version <c>attached in the designer</c>.
  /// </summary>
  /// <remarks>
  ///   To hang a lambda in code, wrap it with <c>MapEvent</c> (<c>Vcl.ControlEvents.TD2DPaintProc</c>) and assign it to
  ///   <c>OnPaint</c>.
  /// </remarks>
  TPaintBoxPaintEvent = procedure(ASender: TObject; AD2D: TD2DCanvas) of object;

  /// <summary>
  ///   User-defined D2D rendering surface. Counterpart of VCL TPaintBox.
  ///   You can draw directly through the D2D canvas in the OnPaint handler.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TPaintBox = class(TCustomControl, IAccessibleControl)
  private
    FOnPaint: TPaintBoxPaintEvent;

    procedure DrawContent(AD2D: TD2DCanvas);
  protected
    function  UsesStyleFont: Boolean; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    constructor Create(AOwner: TComponent); override;
    function  WantsDesignFrame: Boolean; override;

    /// <summary>
    ///   Copies the current picture to the clipboard. Without <c>OnPaint</c>, only the background is copied.
    /// </summary>
    /// <exception cref="EPaintBoxError">If off-screen rendering or pixel reading fails</exception>
    procedure CopyToClipboard;

    /// <summary>
    ///   Renders the current picture into a bitmap at the same size as on screen and returns it.
    ///   <c>The caller must free the returned bitmap</c>.
    /// </summary>
    /// <returns>32-bit bitmap. nil if the control size is 0 or less.</returns>
    /// <exception cref="EPaintBoxError">If off-screen rendering or pixel reading fails</exception>
    function  RenderToBitmap: TBitmap;

    /// <summary>
    ///   Saves the current picture to a file. PNG if the extension is <c>.png</c>, otherwise BMP.
    /// </summary>
    /// <param name="AFileName">Path to save to. The parent folder must already exist.</param>
    /// <exception cref="EPaintBoxError">If off-screen rendering or pixel reading fails</exception>
    procedure SaveToFile(const AFileName: string);

    // IAccessibleControl: UIA custom drawing surface (Pane).
    function  UIARole: TUIARole;
    function  UIAName: string;
    function  UIAValue: string;
    function  UIAPatterns: TUIAPatterns;
    function  UIAEnabled: Boolean;
    procedure UIAInvoke;
    function  UIAToggleState: TUIAToggle;
    procedure UIAToggle;
    function  UIAReadOnly: Boolean;
    procedure UIASetValue(const AValue: string);
    function  UIAElements: TUIAElements;
    procedure UIAElementInvoke(const AId: Integer);
    procedure UIAElementSelect(const AId: Integer);
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean);
    function  UIASelected: Boolean;
    procedure UIASelectSelf;
    procedure UIAElementToggle(const AId: Integer);
    function  UIARange: TUIARange;
    procedure UIARangeSetValue(const AValue: Double);
    function  UIAExpanded: Boolean;
    procedure UIAExpandSelf(const AExpand: Boolean);


  published
    { Re-exposes inherited properties: they must be published, not public, to show in the Object Inspector and be saved
      in the .dfm. }
    property Align;
    property AlignWithMargins;
    property Anchors;
    property Color;
    property Constraints;
    property Enabled;
    property Hint;
    property ParentShowHint;
    property ShowHint;
    property Visible;
    property Width;
    property Height;
    property OnClick;
    property OnMouseDown;
    property OnMouseMove;
    property OnMouseUp;
    property OnResize;
    /// <summary>
    ///   D2D rendering event. Draw directly with the <c>AD2D</c> canvas.
    ///   Can be attached in the designer and is saved to the form file.
    /// </summary>
    property OnPaint: TPaintBoxPaintEvent read FOnPaint write FOnPaint;
  end;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  Win32.Graphics.Direct2D.Common,
  Vcl.CanvasFrame,
  Vcl.Clipbrd,
  Vcl.Wic,
  System.Lang,
  Vcl.Style,
  Vcl.Themes;
{$ENDREGION}

{$REGION 'TPaintBox'}

constructor TPaintBox.Create(AOwner: TComponent);
begin
  inherited;

  Width  := 105;
  Height := 105;
end;

function TPaintBox.WantsDesignFrame: Boolean;
begin
  Result := not Assigned(FOnPaint);
end;

{ 화면과 내보내기가 <b>같은 코드</b>로 그리도록 한 곳에 모은다. 두 벌로 나뉘면 한쪽만
  고쳐져 "화면과 저장 결과가 다르다"가 된다. }
procedure TPaintBox.DrawContent(AD2D: TD2DCanvas);
begin
  { 주의: 오프스크린은 투명으로 시작한다. 여기서 배경을 깔지 않으면 내보낸 그림만 배경이 비어
    화면과 달라진다. }
  { 시트가 값을 주면 그것을, 없으면 기존 테마 토큰 그대로(무회귀). }
  var LBg: TColor;
  ResolveStyleColor(ResolvedStyle(ssNormal).Bg, Theme('bg'), LBg);
  AD2D.Clear(LBg);

  if Assigned(FOnPaint) then
  begin
    FOnPaint(Self, AD2D);
  end;
end;

function TPaintBox.UsesStyleFont: Boolean;
begin
  { OnPaint 가 글꼴을 스스로 정한다 — 글꼴 덮어쓰기를 받으면 사용자가 정한 글꼴·크기가 사라진다 }
  Result := False;
end;

procedure TPaintBox.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  DrawContent(ACanvas);
end;

function TPaintBox.RenderToBitmap: TBitmap;
begin
  Result := nil;
  if (Width <= 0) or (Height <= 0) then
  begin
    Exit;
  end;

  var LBitmap := D2D.SnapshotToBitmap(Width, Height,
    procedure(ACanvas: TD2DCanvas)
    begin
      { OnPaint 가 Canvas(GDI)로 그린 것도 창이 아니라 이 그림에 얹는다 }
      var LPlace := Default(D2D_MATRIX_3X2_F);
      LPlace.m11 := 1;
      LPlace.m22 := 1;
      var LOuter: TPaintingFrame;
      CanvasGround.BeginFrame(ACanvas.CurrentTarget, LPlace, Width, Height, 1, LOuter);
      try
        DrawContent(ACanvas);
      finally
        CanvasGround.EndFrame(LOuter);
      end;
    end);

  if LBitmap = nil then
  begin
    raise EPaintBoxError.Create(SRes(@SPaintBoxOffscreenRenderFailed));
  end;

  var LBuffer: TArray<Cardinal>;
  var LW := 0;
  var LH := 0;

  { 주의: 픽셀 읽기는 EndOffscreen 이후에만 유효하다 — SnapshotToBitmap 이 이미 닫아 준 뒤다. }
  if not D2D.BitmapToBuffer(LBitmap, LBuffer, LW, LH) then
  begin
    raise EPaintBoxError.Create(SRes(@SPaintBoxPixelReadFailed));
  end;

  Result := TBitmap.Create;
  try
    Result.PixelFormat := pf32bit;
    Result.SetSize(LW, LH);

    for var Y := 0 to LH - 1 do
    begin
      var LRow := PCardinal(Result.ScanLine[Y]);
      Move(LBuffer[Y * LW], LRow^, LW * SizeOf(Cardinal));
    end;
  except
    Result.Free;
    raise;
  end;
end;

procedure TPaintBox.CopyToClipboard;
begin
  var LBmp := RenderToBitmap;
  if LBmp = nil then
  begin
    Exit;
  end;

  try
    Clipboard.Assign(LBmp);
  finally
    LBmp.Free;
  end;
end;

procedure TPaintBox.SaveToFile(const AFileName: string);
begin
  var LBmp := RenderToBitmap;
  if LBmp = nil then
  begin
    Exit;
  end;

  try
    if SameText(TPath.GetExtension(AFileName), '.png') then
    begin
      { PNG 은 WIC 로 쓴다 — OS 코덱이라 lumiimage.dll 이 없어도 동작하고,
        TPngImage(순수 파스칼 zlib)보다 몇 배 빠르다(graphics\test\WicBench). }
      TWic.SaveToFile(LBmp, AFileName, wfPng);
    end
    else
    begin
      LBmp.SaveToFile(AFileName);
    end;
  finally
    LBmp.Free;
  end;
end;

function TPaintBox.UIARole: TUIARole;
begin
  Result := urPane;
end;

function TPaintBox.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TPaintBox.UIAValue: string;
begin
  Result := '';
end;

function TPaintBox.UIAPatterns: TUIAPatterns;
begin
  Result := [];
end;

function TPaintBox.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TPaintBox.UIAInvoke;
begin
  // 커스텀 드로잉 표면 — Invoke 패턴 미지원(무동작).
end;

function TPaintBox.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TPaintBox.UIAToggle;
begin
  // Toggle 패턴 미지원 — 무동작.
end;

function TPaintBox.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TPaintBox.UIASetValue(const AValue: string);
begin
  // Value 패턴 미지원 — 무동작.
end;

function TPaintBox.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TPaintBox.UIAElementInvoke(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TPaintBox.UIAElementSelect(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TPaintBox.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 확장/축소 개념 없음(no-op).
end;

function TPaintBox.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TPaintBox.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TPaintBox.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TPaintBox.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TPaintBox.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TPaintBox.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TPaintBox.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

var
  PaintBoxResStrings: array[0..1] of TResStringItem;

initialization
  PaintBoxResStrings[0].Res := @SPaintBoxOffscreenRenderFailed; PaintBoxResStrings[0].Name := 'SPaintBoxOffscreenRenderFailed';
  PaintBoxResStrings[1].Res := @SPaintBoxPixelReadFailed; PaintBoxResStrings[1].Name := 'SPaintBoxPixelReadFailed';
  RegisterLangStrings('Vcl.PaintBox', PaintBoxResStrings);
  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TPaintBox]);

finalization
  UnregisterLangStrings(PaintBoxResStrings);

end.
