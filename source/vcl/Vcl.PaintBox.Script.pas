/// <summary>
///   TScriptPaintBox — 자바스크립트로 그리는 페인트 서피스.
///   스크립트가 <b>도형 목록</b>을 만들어 돌려주면 델파이가 D2D 로 그립니다.
/// </summary>
unit Vcl.PaintBox.Script;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.UITypes,
  Vcl.Direct2D,
  Vcl.PaintBox,
  Vcl.Color;
{$ENDREGION}

resourcestring
  SScriptRuntimeCreateFailed = '자바스크립트 런타임을 만들지 못했습니다 (lumiquickjs.dll 확인)';
  SScriptContextCreateFailed = '자바스크립트 컨텍스트를 만들지 못했습니다';
  SScriptUnknownError = '스크립트 실행 중 알 수 없는 오류';
  SScriptNoShapeArray = '스크립트가 도형 배열을 돌려주지 않았습니다';
  SScriptErrorPrefix = '스크립트 오류: ';

type
  /// <summary>스크립트 실행에 실패했을 때 발생하는 예외.</summary>
  EScriptPaintError = class(Exception);

  /// <summary>
  ///   스크립트로 그리는 페인트 서피스.
  ///
  ///   <see cref="Script"/> 에 넣은 자바스크립트가 <c>rect</c>·<c>circle</c>·<c>line</c>·
  ///   <c>text</c> 같은 함수를 부르면 그 호출이 도형 목록으로 쌓이고, 실행이 끝난 뒤
  ///   델파이가 그 목록을 D2D 로 그립니다.
  /// </summary>
  /// <remarks>
  ///   <para>
  ///     주의: 스크립트에서 <b>델파이로 되부르지 않습니다</b>. JS 가 그리기 함수를 직접 호출하게
  ///     하면 콜백이 렌더 도중에 끼어들어 D2D 상태(클립·변환)를 예측할 수 없게 만들고,
  ///     스크립트가 죽으면 그리다 만 화면이 남습니다. 목록을 다 받은 뒤 그리면 스크립트가
  ///     실패해도 화면은 이전 상태 그대로입니다.
  ///   </para>
  ///   <para>
  ///     주의: 스크립트는 <b>다시 그릴 때마다</b> 돕니다. 무거운 계산은 <c>Script</c> 안이 아니라
  ///     호스트에서 미리 해 두고 값만 넘기십시오.
  ///   </para>
  ///   <para>
  ///     실행에는 <c>lumiquickjs.dll</c> 이 필요합니다.
  ///   </para>
  /// </remarks>
  TScriptPaintBox = class(TPaintBox)
  private
    FLastError: string;
    FScript: TStrings;
    FShowErrors: Boolean;

    procedure DrawShapes(AD2D: TD2DCanvas; const AJson: string);
    procedure ScriptChanged(ASender: TObject);
    procedure SetScript(AValue: TStrings);
  protected
    /// <summary>
    ///   스크립트를 실행해 도형 목록(JSON)을 돌려줍니다. 실패하면 빈 문자열을 주고
    ///   <see cref="LastError"/> 에 사유를 남깁니다.
    /// </summary>
    /// <param name="AWidth">스크립트에 넘길 그리기 폭(px).</param>
    /// <param name="AHeight">그리기 높이(px).</param>
    function  RunScript(AWidth, AHeight: Integer): string; virtual;

    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   마지막 실행에서 난 오류 문구. 성공했으면 빈 문자열입니다.
    /// </summary>
    property LastError: string read FLastError;
  published
    /// <summary>
    ///   그릴 내용을 만드는 자바스크립트.
    ///
    ///   쓸 수 있는 함수: <c>rect(x,y,w,h,color[,alpha])</c> ·
    ///   <c>frame(x,y,w,h,color[,alpha][,width])</c> ·
    ///   <c>roundRect(x,y,w,h,r,color[,alpha])</c> · <c>circle(cx,cy,r,color[,alpha])</c> ·
    ///   <c>line(x1,y1,x2,y2,color[,alpha][,width])</c> · <c>text(x,y,s,color[,size])</c>.
    ///   색은 <c>"#RRGGBB"</c> 또는 정수(<c>0xRRGGBB</c>)입니다. 변수 <c>W</c>·<c>H</c> 로 그리기 크기를 압니다.
    /// </summary>
    property Script: TStrings read FScript write SetScript;

    /// <summary>
    ///   스크립트가 실패했을 때 화면에 오류 문구를 표시할지 여부(기본 True).
    ///   주의: 끄면 <b>빈 화면</b>만 남아 원인을 알 수 없습니다. 배포 화면에서만 끄십시오.
    /// </summary>
    property ShowErrors: Boolean read FShowErrors write FShowErrors default True;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  System.Json,
  System.JsonHelpers,
  System.Log,
  System.Script.QuickJS.Api,
  Vcl.Style,
  Vcl.Themes;
{$ENDREGION}

const
  { 스크립트 앞에 붙는 준비 코드 — 그리기 함수는 도형을 배열에 쌓기만 한다. }
  SCRIPT_PRELUDE =
    'var __S=[];' +
    'function rect(x,y,w,h,c,a){__S.push({t:"rect",x:x,y:y,w:w,h:h,c:c,a:a});}' +
    'function frame(x,y,w,h,c,a,lw){__S.push({t:"frame",x:x,y:y,w:w,h:h,c:c,a:a,lw:lw});}' +
    'function roundRect(x,y,w,h,r,c,a){__S.push({t:"round",x:x,y:y,w:w,h:h,r:r,c:c,a:a});}' +
    'function circle(cx,cy,r,c,a){__S.push({t:"circle",x:cx,y:cy,r:r,c:c,a:a});}' +
    'function line(x1,y1,x2,y2,c,a,lw){__S.push({t:"line",x:x1,y:y1,x2:x2,y2:y2,c:c,a:a,lw:lw});}' +
    'function text(x,y,s,c,sz){__S.push({t:"text",x:x,y:y,s:""+s,c:c,sz:sz});}';

const
  { 한 번 그리는 스크립트의 실행 시간 한도(ms)와 메모리 한도(바이트). }
  SCRIPT_TIME_LIMIT_MS = 2000;
  SCRIPT_MEMORY_LIMIT = 64 * 1024 * 1024;

{ 데드라인(UInt64 틱)을 넘으면 1 — QuickJS 가 실행을 끊는다. }
function ScriptDeadlineHandler(ctx: PJSContext; opaque: Pointer): Integer; cdecl;
begin
  if TThread.GetTickCount64 >= PUInt64(opaque)^ then
  begin
    Result := 1;
  end
  else
  begin
    Result := 0;
  end;
end;

{ "#RRGGBB" 또는 숫자를 TColor 로. 델파이 TColor 는 $00BBGGRR 이라 R 과 B 를 뒤집는다. }
function ScriptColorToTColor(const AObj: TJsonObject; const AName: string;
  ADefault: TColor): TColor;
begin
  Result := ADefault;
  if (AObj = nil) or not AObj.Contains(AName) then
  begin
    Exit;
  end;

  { 주의: 숫자도 문자열과 같이 0xRRGGBB 로 읽는다 — 스크립트(JS·CSS) 관례가 그렇고, TColor 그대로 넣으면 0xFF0000 은
    파랑, "#FF0000" 은 빨강으로 같은 색이 둘로 갈렸다. }
  if (AObj.Types[AName] in [jdtInt, jdtLong, jdtULong, jdtFloat]) then
  begin
    var LRgb := Cardinal(AObj.L[AName]) and $FFFFFF;
    Exit(TColor(((LRgb and $FF) shl 16) or (LRgb and $FF00) or ((LRgb shr 16) and $FF)));
  end;

  var LText := AObj.S[AName].Trim;
  if LText = '' then
  begin
    Exit;
  end;

  if LText.StartsWith('#') then
  begin
    LText := LText.Substring(1);
  end;

  if Length(LText) <> 6 then
  begin
    Exit;
  end;

  var LRgb := 0;
  if not TryStrToInt('$' + LText, LRgb) then
  begin
    Exit;
  end;

  { 웹은 RRGGBB, TColor 는 BBGGRR — 바이트 순서가 반대다. }
  Result := TColor(((LRgb and $FF) shl 16) or (LRgb and $00FF00) or ((LRgb shr 16) and $FF));
end;

function JsonNum(AObj: TJsonObject; const AName: string; ADefault: Double): Double;
begin
  Result := ADefault;
  if (AObj <> nil) and AObj.Contains(AName) and
     (AObj.Types[AName] in [jdtInt, jdtLong, jdtULong, jdtFloat]) then
  begin
    Result := AObj.F[AName];
  end;
end;

{$REGION 'TScriptPaintBox'}

constructor TScriptPaintBox.Create(AOwner: TComponent);
begin
  inherited;

  FScript := TStringList.Create;
  TStringList(FScript).OnChange := ScriptChanged;
  FShowErrors := True;
end;

destructor TScriptPaintBox.Destroy;
begin
  { 주의: 알림을 먼저 끊는다 — 해제 중 OnChange 가 돌면 이미 사라진 필드를 만진다. }
  TStringList(FScript).OnChange := nil;
  FreeAndNil(FScript);

  inherited;
end;

procedure TScriptPaintBox.SetScript(AValue: TStrings);
begin
  { 주의: 참조를 갈아끼우지 않고 Assign — 대입하면 소유자가 둘이 되어 이중 해제가 난다. }
  FScript.Assign(AValue);
end;

procedure TScriptPaintBox.ScriptChanged(ASender: TObject);
begin
  Invalidate;
end;

function TScriptPaintBox.RunScript(AWidth, AHeight: Integer): string;
begin
  Result := '';
  FLastError := '';

  if FScript.Count = 0 then
  begin
    Exit;
  end;

  var LRt := JS_NewRuntime;
  if LRt = nil then
  begin
    FLastError := SRes(@SScriptRuntimeCreateFailed);
    Exit;
  end;

  try
    { 주의: 실행 시간·메모리에 한도를 건다 — 페인트마다 UI 스레드에서 도는데, 끝나지 않는 루프 하나면 앱(설계 중이면 IDE)이
      영영 멈췄다. 한도에 걸리면 예외로 끝나 LastError 에 남는다. }
    var LDeadline: UInt64 := TThread.GetTickCount64 + SCRIPT_TIME_LIMIT_MS;
    JS_SetInterruptHandler(LRt, ScriptDeadlineHandler, @LDeadline);
    JS_SetMemoryLimit(LRt, SCRIPT_MEMORY_LIMIT);

    var LCtx := JS_NewContext(LRt);
    if LCtx = nil then
    begin
      FLastError := SRes(@SScriptContextCreateFailed);
      Exit;
    end;

    try
      { 크기는 숫자라 Format 으로 주입해도 안전하다. 사용자 스크립트 본문은 '%' 가 모듈로
        연산자로 쓰일 수 있으므로 <b>연결</b>해 붙인다(Format 을 태우면 포맷 지정자로 오인된다). }
      var LInject := Format('var W=%d,H=%d;', [AWidth, AHeight]);

      var LScript :=
        '(function(){' + LInject + SCRIPT_PRELUDE +
        FScript.Text + ';return JSON.stringify(__S);})()';

      var LUtf8 := UTF8String(LScript);
      var LRet := JS_Eval(LCtx, PAnsiChar(LUtf8), NativeUInt(Length(LUtf8)), 'paintbox.js',
        JS_EVAL_TYPE_GLOBAL);
      try
        if JS_IsException_(LRet) then
        begin
          var LExc := JS_GetException(LCtx);
          try
            var LEPtr := JS_ToCString(LCtx, LExc);
            if LEPtr <> nil then
            begin
              try
                FLastError := string(UTF8String(LEPtr));
              finally
                JS_FreeCString(LCtx, LEPtr);
              end;
            end
            else
            begin
              FLastError := SRes(@SScriptUnknownError);
            end;
          finally
            JS_FreeValue(LCtx, LExc);
          end;

          TLog.Instance.Warn(Format('스크립트 페인트박스 실행 실패: %s', [FLastError]), 'PaintBox');
          Exit;
        end;

        var LPtr := JS_ToCString(LCtx, LRet);
        if LPtr <> nil then
        begin
          try
            Result := string(UTF8String(LPtr));
          finally
            JS_FreeCString(LCtx, LPtr);
          end;
        end;
      finally
        JS_FreeValue(LCtx, LRet);
      end;
    finally
      JS_FreeContext(LCtx);
    end;
  finally
    JS_FreeRuntime(LRt);
  end;
end;

procedure TScriptPaintBox.DrawShapes(AD2D: TD2DCanvas; const AJson: string);
begin
  if AJson = '' then
  begin
    Exit;
  end;

  var LRoot := TJsonHelper.TryParseArr(AJson);
  if LRoot = nil then
  begin
    FreeAndNil(LRoot);
    FLastError := SRes(@SScriptNoShapeArray);
    Exit;
  end;

  try
    var LDefault := Theme('accent');
    var LTextColor: TColor;
    SCResolveColor(ResolvedStyle(ssNormal).Fg, Theme('text'), LTextColor);

    for var LI := 0 to LRoot.Count - 1 do
    begin
      if (LRoot.Types[LI] <> jdtObject) then
      begin
        Continue;
      end;

      var LObj := LRoot.O[LI];
      var LKind := LObj.Str('t');

      var LX := Round(JsonNum(LObj, 'x', 0));
      var LY := Round(JsonNum(LObj, 'y', 0));
      var LW := Round(JsonNum(LObj, 'w', 0));
      var LH := Round(JsonNum(LObj, 'h', 0));
      var LAlpha := JsonNum(LObj, 'a', 1.0);
      var LLineW := JsonNum(LObj, 'lw', 1.0);
      var LColor := ScriptColorToTColor(LObj, 'c', LDefault);

      if LKind = 'rect' then
      begin
        AD2D.FillRect(Rect(LX, LY, LX + LW, LY + LH), LColor, LAlpha);
      end
      else
      if LKind = 'frame' then
      begin
        AD2D.DrawRect(Rect(LX, LY, LX + LW, LY + LH), LColor, LAlpha, LLineW);
      end
      else
      if LKind = 'round' then
      begin
        AD2D.FillRoundRect(Rect(LX, LY, LX + LW, LY + LH),
          Round(JsonNum(LObj, 'r', 4)), LColor, LAlpha);
      end
      else
      if LKind = 'circle' then
      begin
        AD2D.FillCircle(LX, LY, Round(JsonNum(LObj, 'r', 4)), LColor, LAlpha);
      end
      else
      if LKind = 'line' then
      begin
        AD2D.DrawLine(LX, LY, Round(JsonNum(LObj, 'x2', 0)), Round(JsonNum(LObj, 'y2', 0)),
          LColor, LAlpha, LLineW);
      end
      else
      if LKind = 'text' then
      begin
        var LSize := JsonNum(LObj, 'sz', 0);
        if LSize > 0 then
        begin
          AD2D.SetFont(Font.Name, LSize);
        end;

        AD2D.DrawText(LObj.Str('s'), LX, LY,
          ScriptColorToTColor(LObj, 'c', LTextColor));

        if LSize > 0 then
        begin
          AD2D.SetFont(Font.Name, Font.Size);   // 다음 도형이 이 크기를 물려받지 않게 되돌린다
        end;
      end;
    end;
  finally
    LRoot.Free;
  end;
end;

procedure TScriptPaintBox.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 시트가 값을 주면 그것을, 없으면 기존 테마 토큰 그대로(무회귀). }
  var LBg: TColor;
  SCResolveColor(ResolvedStyle(ssNormal).Bg, Theme('bg'), LBg);
  ACanvas.Clear(LBg);
  ACanvas.SetFont(Font.Name, Font.Size);

  { 주의: 스크립트를 먼저 다 돌린 뒤에 그린다. 실행 중 그리면 실패했을 때 그리다 만 화면이 남는다. }
  var LJson := RunScript(Width, Height);

  if FLastError = '' then
  begin
    DrawShapes(ACanvas, LJson);
  end;

  { OnPaint 도 그대로 살려 둔다 — 스크립트 위에 델파이로 덧그릴 수 있다. }
  if Assigned(OnPaint) then
  begin
    OnPaint(Self, ACanvas);
  end;

  if (FLastError <> '') and FShowErrors then
  begin
    ACanvas.DrawTextRect(ClientRect, SRes(@SScriptErrorPrefix) + FLastError, taCenter,
      Theme('status.danger'));
  end;
end;

{$ENDREGION}

{$REGION 'resource strings'}

{ in vclscript, a package of its own: it registers its strings itself }
var
  GResStrings: array[0..4] of TResStringItem;

procedure RegisterResStrings;
begin
  GResStrings[0].Res := @SScriptRuntimeCreateFailed; GResStrings[0].Name := 'SScriptRuntimeCreateFailed';
  GResStrings[1].Res := @SScriptContextCreateFailed; GResStrings[1].Name := 'SScriptContextCreateFailed';
  GResStrings[2].Res := @SScriptUnknownError; GResStrings[2].Name := 'SScriptUnknownError';
  GResStrings[3].Res := @SScriptNoShapeArray; GResStrings[3].Name := 'SScriptNoShapeArray';
  GResStrings[4].Res := @SScriptErrorPrefix; GResStrings[4].Name := 'SScriptErrorPrefix';
  SCRegisterResStrings('Vcl.PaintBox.Script', GResStrings);
end;

{$ENDREGION}

initialization
  RegisterResStrings;

finalization
  SCUnregisterResStrings(GResStrings);

end.
