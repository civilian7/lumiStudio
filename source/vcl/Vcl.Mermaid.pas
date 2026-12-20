/// <summary>
///   <c>lumimermaid.dll</c>(merman — 헤드리스 Rust mermaid) 바인딩. mermaid 원문을 브라우저 없이 그림(32bpp PBGRA)으로 굽는다.
/// </summary>
/// <remarks>
///   주의: DLL 은 <b>지연 로드</b>한다 — mermaid 를 안 쓰는 앱이 DLL 이 없다고 죽으면 안 된다. 정적 <c>external</c> 이면
///   로더가 진입점보다 먼저 DLL 을 찾아 <b>모달 대화상자로 프로세스가 붙잡힌다</b>. <see cref="TMermaid.Available"/>
///   로 확인한 뒤 쓴다(<see cref="TMermaid.Render"/> 는 스스로 확인한다).
///   <para>주의: <see cref="TMermaid.Render"/> 는 <b>어느 스레드에서든</b> 불러도 된다 — DLL 에 전역 가변 상태가 없다.
///   한 장에 수십~수백 ms 가 들므로 UI 스레드에서 부르지 말고 워커에서 부른다.</para>
///   <para>지원 범위는 merman 0.8.0(mermaid 12.1) — 순서도·시퀀스·클래스·상태·ER·간트·파이·마인드맵·타임라인 등 37종,
///   배치 엔진 dagre·Cytoscape·ELK. 라이선스 고지는 <c>dll\mermaid\VENDOR.md</c>.</para>
/// </remarks>
unit Vcl.Mermaid;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

const
  /// <summary>네이티브 엔진 DLL 이름. 64비트 전용.</summary>
  SC_MERMAID_DLL = 'lumimermaid.dll';

type
  /// <summary>굽기 결과.</summary>
  TMermaidStatus = (
    /// <summary>그렸다 — <c>Pixels</c> 에 그림이 있다.</summary>
    smsOk,
    /// <summary>원문에 다이어그램이 없다(빈 글·주석뿐).</summary>
    smsNoDiagram,
    /// <summary>해석·배치·그리기 실패 — <c>Message</c> 에 까닭(문법 오류 등).</summary>
    smsError,
    /// <summary>DLL 을 쓸 수 없다 — <c>Message</c> 에 까닭.</summary>
    smsUnavailable
  );

  /// <summary>굽기 옵션. <see cref="TMermaidOptions.Default"/> 로 시작해 바꾼다.</summary>
  TMermaidOptions = record
    /// <summary>mermaid 테마 — <c>default</c>·<c>dark</c>·<c>neutral</c>·<c>forest</c>·<c>base</c>. 원문 안의 설정이 이긴다.</summary>
    Theme: string;
    /// <summary>글꼴 가족(CSS 목록). 비우면 mermaid 기본.</summary>
    FontFamily: string;
    /// <summary>배율 — 화면 DPI / 96 을 넣으면 그 화면의 픽셀로 굽는다.</summary>
    Scale: Single;
    /// <summary>결과 그림의 최대 폭(px). 넘으면 비율을 지켜 줄인다.</summary>
    MaxWidth: Integer;
    /// <summary>결과 그림의 최대 높이(px).</summary>
    MaxHeight: Integer;
    /// <summary>바탕색(CSS). 비우면 투명.</summary>
    Background: string;
    /// <summary>글자 크기(CSS px, 96DPI 기준). 0 이면 mermaid 기본(16px).</summary>
    /// <remarks>주의: 노드·간격이 글자 크기에서 나오므로 이것만 바꿔도 그림 전체가 비례해 줄어든다. 본문 옆에 놓을 때는 본문
    ///   글자 크기를 준다 — 16px 그대로면 본문보다 커 보인다.</remarks>
    FontSize: Integer;
    /// <summary>글자 폭을 DirectWrite(실제 글꼴)로 잴 것인가. 기본 True.</summary>
    /// <remarks>주의: 끄면 merman 의 「글꼴과 무관한 고정 폭」으로 잰다 — 한글 폭을 넉넉히 잡아 상자·마름모가 브라우저의 mermaid.js
    ///   보다 커진다. 켜면 Edge(웹 미리보기)와 같은 DirectWrite 로 재 그 차이가 줄어든다.</remarks>
    MeasureText: Boolean;
    /// <summary>기본값 — <c>default</c> 테마, 배율 1, 최대 4096×8192, 투명 바탕, mermaid 기본 글자 크기, DirectWrite 측정.</summary>
    class function Default: TMermaidOptions; static;
    /// <summary>옵션을 DLL 이 받는 JSON 으로.</summary>
    function ToJson: string;
  end;

  /// <summary>구운 그림 한 장 — 어느 스레드에도 묶이지 않는 값이다.</summary>
  TMermaidImage = record
    /// <summary>결과.</summary>
    Status: TMermaidStatus;
    /// <summary>그림 폭(px).</summary>
    Width: Integer;
    /// <summary>그림 높이(px).</summary>
    Height: Integer;
    /// <summary>32bpp PBGRA, 행 패딩 없음(<c>GUID_WICPixelFormat32bppPBGRA</c>·D2D 비트맵과 같은 배치).</summary>
    Pixels: TArray<Cardinal>;
    /// <summary>실패 까닭. 성공이면 빈 글.</summary>
    Message: string;
  end;

  /// <summary>mermaid 굽기. 인스턴스를 만들지 않는다.</summary>
  TMermaid = class sealed
  public
    /// <summary>DLL 을 (필요하면) 로드하고 진입점이 모두 확보됐는지.</summary>
    /// <returns>쓸 수 있으면 True. 실패는 기억해 두고 다시 시도하지 않는다.</returns>
    class function Available: Boolean; static;
    /// <summary>DLL 로드에 실패한 까닭(성공했거나 시도 전이면 빈 글).</summary>
    class function LoadError: string; static;
    /// <summary>mermaid 원문을 그림으로 굽는다.</summary>
    /// <param name="ASource">울타리 안의 원문(<c>```mermaid</c> 줄은 빼고).</param>
    /// <param name="AOptions">굽기 옵션.</param>
    /// <returns>결과. 예외를 던지지 않는다 — 실패는 <c>Status</c>·<c>Message</c> 로 돌려준다.</returns>
    class function Render(const ASource: string; const AOptions: TMermaidOptions): TMermaidImage; static;
    /// <summary>DLL 이 감싼 엔진의 판 글(예: <c>lumimermaid 0.1.0 (merman 0.8.0)</c>). 쓸 수 없으면 빈 글.</summary>
    class function Version: string; static;
  end;

resourcestring
  SMermaidEntryMissingFormat = '%s 에 진입점 %s 이(가) 없습니다.';
  SMermaidLoadFailedFormat = '%s 을(를) 로드하지 못했습니다(오류 %d). 배포 경로를 확인하십시오.';
  SMermaidBadImage = '그림 크기가 맞지 않습니다(%dx%d, %d 바이트).';
  SMermaidBadArgs = 'mermaid 원문이나 옵션을 넘기지 못했습니다.';

implementation

{$REGION 'uses'}
uses
  System.SyncObjs,
  System.Math,
  Winapi.Windows,
  Winapi.D2D1,
  Vcl.Direct2D,   { TD2DCanvas.DWriteFactory — 글자 폭을 그리기와 같은 DirectWrite 로 잰다 }
  System.DllLoader,
  System.Json,
  System.Lang;
{$ENDREGION}

const
  LOAD_LIBRARY_SEARCH_DEFAULT_DIRS = $00001000;

{ 엔진 DLL 을 현재 폴더를 보지 않고 읽는다.
  주의: 이름만 넘긴 LoadLibrary 는 PATH 보다 현재 폴더를 먼저 본다 — 문서를 연 폴더에 같은 이름의 DLL 이 있으면 그것을
  읽었다. 앱 폴더·System32 를 먼저 보고, 없으면 FB_DLL·PATH 의 절대 경로(TDllLoader.ResolvePath)로 읽는다. }
function LoadEngineDll(const AName: string): HMODULE;
begin
  Result := LoadLibraryEx(PChar(AName), 0, LOAD_LIBRARY_SEARCH_DEFAULT_DIRS);
  if Result <> 0 then
  begin
    Exit;
  end;

  var LPath := TDllLoader.ResolvePath(AName);
  if LPath <> '' then
  begin
    Result := LoadLibraryEx(PChar(LPath), 0, LOAD_WITH_ALTERED_SEARCH_PATH);
  end;
end;

type
  // dll\mermaid\src\lib.rs 의 ScMermaidImage 와 같은 배치(repr(C)).
  TNativeMermaidImage = record
    Pixels: PByte;
    Len: NativeUInt;
    Width: Cardinal;
    Height: Cardinal;
    Message: PAnsiChar;
  end;
  PNativeMermaidImage = ^TNativeMermaidImage;

  // lib.rs 의 ScMermaidMeasureFn.
  TMermaidMeasureFunc = function(AUser: Pointer; AText: PByte; ATextLen: NativeUInt; AFamily: PByte;
    AFamilyLen: NativeUInt; ASizePx: Double; ABold, AItalic: Integer; AOutWidth, AOutHeight: PDouble): Integer; cdecl;

  TMermaidRenderFunc = function(ASource: PByte; ASourceLen: NativeUInt; AOptions: PByte; AOptionsLen: NativeUInt;
    AMeasure: TMermaidMeasureFunc; AUser: Pointer; AOut: PNativeMermaidImage): Integer; cdecl;
  TMermaidFreeProc = procedure(AImage: PNativeMermaidImage); cdecl;
  TMermaidVersionFunc = function: PAnsiChar; cdecl;

const
  SC_MERMAID_OK = 0;
  SC_MERMAID_NO_DIAGRAM = 1;

var
  GHandle: HMODULE = 0;
  GTried: Boolean = False;
  GAvailable: Boolean = False;
  GLoadError: string = '';
  GLock: TCriticalSection = nil;
  GRender: TMermaidRenderFunc = nil;
  GFree: TMermaidFreeProc = nil;
  GVersion: TMermaidVersionFunc = nil;

// CSS 글꼴 목록의 첫 실제 이름 — 일반 이름(sans-serif 등)이면 Segoe UI. DirectWrite 가 한글은 스스로 대체 글꼴을 찾는다.
function FirstFontFamily(const ACssList: string): string;
begin
  for var LPart in ACssList.Split([',']) do
  begin
    var LName := LPart.Trim.DeQuotedString('"').DeQuotedString('''').Trim;

    if (LName = '') or SameText(LName, 'sans-serif') or SameText(LName, 'serif') or SameText(LName, 'monospace') or
      SameText(LName, 'system-ui') or SameText(LName, 'cursive') or SameText(LName, 'fantasy') then
    begin
      Continue;
    end;

    Exit(LName);
  end;

  Result := 'Segoe UI';
end;

// 길이로 준 UTF-8 조각(널 종단 아님)을 문자열로.
function Utf8Slice(AData: PByte; ALen: NativeUInt): string;
var
  LRaw: UTF8String;
begin
  if (AData = nil) or (ALen = 0) then
  begin
    Exit('');
  end;

  SetString(LRaw, PAnsiChar(AData), ALen);
  Result := string(LRaw);
end;

// merman 이 부르는 글자 재기 — 브라우저(Edge)와 같은 DirectWrite 로 잰다. 굽기를 부른 그 스레드(워커)에서 불린다.
function MeasureText(AUser: Pointer; AText: PByte; ATextLen: NativeUInt; AFamily: PByte; AFamilyLen: NativeUInt;
  ASizePx: Double; ABold, AItalic: Integer; AOutWidth, AOutHeight: PDouble): Integer; cdecl;
begin
  Result := 0;

  try
    var LText := Utf8Slice(AText, ATextLen);
    var LFamily := Utf8Slice(AFamily, AFamilyLen);

    var LWeight := DWRITE_FONT_WEIGHT_NORMAL;
    // 주의: 굵은 라벨은 Semibold 로 잰다 — 이 라이브러리의 굵기 규칙(check-ui-rules R5: Bold 700 금지)을 따른다. SVG 는 700 으로
    //   그려지므로 굵은 라벨(클래스 이름 등)은 폭이 몇 px 덜 잡힐 수 있다. 일반 라벨은 영향이 없다.
    if ABold <> 0 then
    begin
      LWeight := DWRITE_FONT_WEIGHT_SEMI_BOLD;
    end;

    var LStyle := DWRITE_FONT_STYLE_NORMAL;
    if AItalic <> 0 then
    begin
      LStyle := DWRITE_FONT_STYLE_ITALIC;
    end;

    // 주의: 공유 팩터리는 스레드에서 써도 안전하다(DWRITE_FACTORY_TYPE_SHARED). 그리기와 같은 것을 써야 잰 값과 그린 값이 맞는다.
    var LFactory := TD2DCanvas.DWriteFactory;
    var LFormat: IDWriteTextFormat;

    // CSS px 는 96DPI 의 DIP 와 같다 — 그대로 넘긴다(배율은 래스터화가 곱한다).
    if not Assigned(LFactory) or Failed(LFactory.CreateTextFormat(PWideChar(FirstFontFamily(LFamily)), nil, LWeight,
      LStyle, DWRITE_FONT_STRETCH_NORMAL, ASizePx, 'ko-kr', LFormat)) then
    begin
      Exit;
    end;

    var LLayout: IDWriteTextLayout;

    if Failed(LFactory.CreateTextLayout(PWideChar(LText), Length(LText), LFormat, 100000, 100000, LLayout)) then
    begin
      Exit;
    end;

    var LMetrics: TDwriteTextMetrics;

    if Failed(LLayout.GetMetrics(LMetrics)) then
    begin
      Exit;
    end;

    AOutWidth^ := LMetrics.widthIncludingTrailingWhitespace;
    AOutHeight^ := LMetrics.height;
    Result := 1;
  except
    // 주의: Rust 의 콜 스택으로 델파이 예외를 흘려보내면 정의되지 않은 동작이다 — 0 을 돌려주면 merman 이 제 고정 폭으로 잰다.
    on Exception do
    begin
      Result := 0;
    end;
  end;
end;

function LoadEntry(const AName: string; out AAddr: Pointer): Boolean;
begin
  AAddr := GetProcAddress(GHandle, PChar(AName));
  Result := Assigned(AAddr);

  if not Result then
  begin
    GLoadError := SRes(@SMermaidEntryMissingFormat, [SC_MERMAID_DLL, AName]);
  end;
end;

{$REGION 'TMermaidOptions'}
class function TMermaidOptions.Default: TMermaidOptions;
begin
  Result.Theme := 'default';
  Result.FontFamily := '';
  Result.Scale := 1.0;
  Result.MaxWidth := 4096;
  Result.MaxHeight := 8192;
  Result.Background := '';
  Result.FontSize := 0;
  Result.MeasureText := True;
end;

function TMermaidOptions.ToJson: string;
begin
  var LRoot := TJsonObject.Create;
  try
    var LConfig := LRoot.O['config'];
    LConfig.S['theme'] := Theme;

    if FontFamily <> '' then
    begin
      LConfig.S['fontFamily'] := FontFamily;
      // 주의: 테마 변수에도 넣는다 — 다이어그램 종류에 따라 fontFamily 대신 themeVariables.fontFamily 를 읽는다.
      LConfig.O['themeVariables'].S['fontFamily'] := FontFamily;
    end;

    if FontSize > 0 then
    begin
      // 주의: 둘 다 넣는다 — 순서도·클래스는 themeVariables.fontSize(CSS 글)를, 시퀀스·간트 등은 숫자 fontSize 를 읽는다.
      LConfig.I['fontSize'] := FontSize;
      LConfig.O['themeVariables'].S['fontSize'] := IntToStr(FontSize) + 'px';
    end;

    LRoot.F['scale'] := Scale;
    LRoot.I['maxWidth'] := MaxWidth;
    LRoot.I['maxHeight'] := MaxHeight;

    if Background <> '' then
    begin
      LRoot.S['background'] := Background;
    end;

    Result := LRoot.ToJSON;
  finally
    LRoot.Free;
  end;
end;
{$ENDREGION}

{$REGION 'TMermaid'}
class function TMermaid.Available: Boolean;
begin
  // GTried 는 진입점을 다 찾은 뒤에만 참이 된다 — 락 밖 빠른 경로에서도 GAvailable 이 완결된 값이다(SCHwp.Api 와 같은 순서).
  if GTried then
  begin
    Exit(GAvailable);
  end;

  GLock.Enter;
  try
    if GTried then
    begin
      Exit(GAvailable);
    end;

    GHandle := LoadEngineDll(SC_MERMAID_DLL);

    if GHandle = 0 then
    begin
      GLoadError := SRes(@SMermaidLoadFailedFormat, [SC_MERMAID_DLL, GetLastError]);
      GAvailable := False;
      GTried := True;

      Exit(False);
    end;

    // 주의: 하나라도 없으면 전부 실패로 굳힌다 — 반쪽 로드 상태로 쓰이면 nil 포인터 호출로 엉뚱한 자리에서 AV 가 난다.
    Result :=
      LoadEntry('sc_mermaid_render', Pointer(@GRender)) and
      LoadEntry('sc_mermaid_free', Pointer(@GFree)) and
      LoadEntry('sc_mermaid_version', Pointer(@GVersion));

    if not Result then
    begin
      GRender := nil;
      GFree := nil;
      GVersion := nil;
      FreeLibrary(GHandle);
      GHandle := 0;
    end;

    GAvailable := Result;
    GTried := True;
  finally
    GLock.Leave;
  end;
end;

class function TMermaid.LoadError: string;
begin
  Result := GLoadError;
end;

class function TMermaid.Render(const ASource: string; const AOptions: TMermaidOptions): TMermaidImage;
begin
  Result := Default(TMermaidImage);

  if not Available then
  begin
    Result.Status := smsUnavailable;
    Result.Message := GLoadError;

    Exit;
  end;

  var LSource := TEncoding.UTF8.GetBytes(ASource);
  var LOptions := TEncoding.UTF8.GetBytes(AOptions.ToJson);
  var LOut := Default(TNativeMermaidImage);
  var LMeasure: TMermaidMeasureFunc := nil;

  if AOptions.MeasureText then
  begin
    LMeasure := MeasureText;
  end;

  var LStatus := GRender(PByte(LSource), Length(LSource), PByte(LOptions), Length(LOptions), LMeasure, nil, @LOut);

  try
    case LStatus of
      SC_MERMAID_OK:
      begin
        Result.Status := smsOk;
        Result.Width := Integer(LOut.Width);
        Result.Height := Integer(LOut.Height);
        { 주의: 크기를 64비트로 먼저 맞춰 본다 — Width*Height 를 Integer 로 곱하면 큰 그림에서 넘쳐 SetLength 가
          예외를 내, 「예외를 던지지 않는다」는 약속을 깼다. 어긋나면 까닭을 Message 에 싣는다. }
        var LCount: UInt64 := UInt64(LOut.Width) * LOut.Height;
        if (LCount = 0) or (LCount > UInt64(MaxInt div SizeOf(Cardinal))) or
           (UInt64(LOut.Len) <> LCount * SizeOf(Cardinal)) or not Assigned(LOut.Pixels) then
        begin
          Result.Status := smsError;
          Result.Message := SRes(@SMermaidBadImage, [Int64(LOut.Width), Int64(LOut.Height), Int64(LOut.Len)]);
        end
        else
        begin
          try
            SetLength(Result.Pixels, Integer(LCount));
            Move(LOut.Pixels^, Result.Pixels[0], LOut.Len);
          except
            on E: Exception do
            begin
              Result.Status := smsError;
              Result.Pixels := nil;
              Result.Message := E.Message;
            end;
          end;
        end;
      end;
      SC_MERMAID_NO_DIAGRAM:
      begin
        Result.Status := smsNoDiagram;
      end;
    else
      begin
        Result.Status := smsError;

        if Assigned(LOut.Message) then
        begin
          Result.Message := UTF8ToString(LOut.Message);
        end
        else
        begin
          Result.Message := SRes(@SMermaidBadArgs);
        end;
      end;
    end;
  finally
    GFree(@LOut);
  end;
end;

class function TMermaid.Version: string;
begin
  if not Available then
  begin
    Exit('');
  end;

  Result := UTF8ToString(GVersion);
end;
{$ENDREGION}

{$REGION 'resource strings'}

{ in vclmermaid, a package of its own: it registers its strings itself }
var
  GResStrings: array[0..3] of TResStringItem;

procedure RegisterResStrings;
begin
  GResStrings[0].Res := @SMermaidEntryMissingFormat; GResStrings[0].Name := 'SMermaidEntryMissingFormat';
  GResStrings[1].Res := @SMermaidLoadFailedFormat; GResStrings[1].Name := 'SMermaidLoadFailedFormat';
  GResStrings[2].Res := @SMermaidBadImage; GResStrings[2].Name := 'SMermaidBadImage';
  GResStrings[3].Res := @SMermaidBadArgs; GResStrings[3].Name := 'SMermaidBadArgs';
  SCRegisterResStrings('Vcl.Mermaid', GResStrings);
end;

{$ENDREGION}

initialization
  GLock := TCriticalSection.Create;
  RegisterResStrings;

finalization
  SCUnregisterResStrings(GResStrings);
  // 주의: DLL 은 해제하지 않는다 — 언로드 시점에 워커가 굽는 중일 수 있고, 프로세스 종료 때 OS 가 회수한다.
  //   GAvailable·GTried 를 FreeAndNil(GLock) 보다 먼저 세운다 — 종료 뒤 호출이 락 밖 빠른 경로로 False 를 받게(SCHwp.Api 참조).
  GAvailable := False;
  GTried := True;
  // 주의: 함수 포인터는 비우지 않는다 — 굽던 워커가 돌아와 finally 의 GFree 를 nil 로 불러 종료 중에 AV 가 났다.
  //   DLL 이 그대로 매핑돼 있으니 포인터는 끝까지 유효하다.
  FreeAndNil(GLock);

end.
