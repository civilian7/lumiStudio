unit Vcl.Dock.Types;

{
  SC 도킹 컴포넌트 — 공용 타입.

  컨트롤·VCL 비의존(System.* 만 사용). 레이아웃 계산기(Vcl.Dock.Layout)와 매니저·사이트·
  플로팅이 공유하는 열거형/레코드를 모은다. VCL 을 끌어들이지 않아야 순수 계산 계층이
  단위테스트 가능하게 유지된다.

  설계: LumiReport/docs/design/25-sc-docking-component.md §2
}

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  /// <summary>
  ///   드롭 대상 영역. 드래그 중인 패널을 기준 리프의 어느 쪽에 붙일지 나타낸다.
  ///   daCenter 는 분할이 아니라 <b>탭으로 합류</b>를 뜻한다(탭 도킹).
  /// </summary>
  TDockArea = (
    daNone,
    daLeft,
    daRight,
    daTop,
    daBottom,
    daCenter
  );

  /// <summary>
  ///   드롭 대상 영역의 집합. 패널이 <b>어디에 붙을 수 있는지</b>를 제한하는 데 쓴다.
  /// </summary>
  TDockAreas = set of TDockArea;

  /// <summary>분할 방향. doHorizontal = 자식이 좌→우로 배열(수직 분할선).</summary>
  TDockOrientation = (
    doHorizontal,
    doVertical
  );

  /// <summary>크기 표기 종류. CSS grid 관례를 따른다('200px' / '30%' / '1fr').</summary>
  TDockSizeKind = (
    dskPixel,
    dskPercent,
    dskFraction
  );

  /// <summary>
  ///   분할 축 방향의 크기 지정. 고정(px) → 비율(%) → 나머지 가중분배(fr) 순으로 배분된다.
  /// </summary>
  TDockSize = record
    Kind: TDockSizeKind;
    Value: Double;

    /// <summary>'200px' / '30%' / '1fr' 표기를 파싱한다. 실패하면 False.</summary>
    class function TryParse(const AText: string; out ASize: TDockSize): Boolean; static;
    /// <summary>파싱 가능한 표기로 되돌린다(직렬화용).</summary>
    function  ToString: string;
    /// <summary>px 고정 크기를 만든다.</summary>
    class function Pixel(AValue: Double): TDockSize; static;
    /// <summary>백분율 크기를 만든다(0~100).</summary>
    class function Percent(AValue: Double): TDockSize; static;
    /// <summary>나머지 공간 가중치를 만든다.</summary>
    class function Fraction(AValue: Double): TDockSize; static;
  end;

  /// <summary>도킹 레이아웃 관련 오류의 공통 베이스.</summary>
  EDockError = class(Exception);

const
  /// <summary>
  ///   실제로 도킹 가능한 네 방향 + 탭 합류. <c>daNone</c> 은 "대상 없음" 신호라 제외한다.
  /// </summary>
  DOCK_ALL_AREAS: TDockAreas = [daLeft, daRight, daTop, daBottom, daCenter];

/// <summary>분할 방향에 대한 표시 문자열(직렬화용).</summary>
function DockOrientationToStr(AValue: TDockOrientation): string;
/// <summary>표시 문자열 → 분할 방향. 미인식이면 doHorizontal.</summary>
function DockStrToOrientation(const AText: string): TDockOrientation;
/// <summary>도킹 영역에 대한 표시 문자열(직렬화용): none/left/right/top/bottom/center.</summary>
function DockAreaToStr(AValue: TDockArea): string;
/// <summary>표시 문자열 → 도킹 영역. 미인식이면 daNone.</summary>
function DockStrToArea(const AText: string): TDockArea;

implementation

const
  // TDockArea 의 선언 순서와 같아야 한다.
  DOCK_AREA_NAMES: array[TDockArea] of string = (
    'none',
    'left',
    'right',
    'top',
    'bottom',
    'center'
  );

{$REGION 'TDockSize'}

class function TDockSize.TryParse(const AText: string; out ASize: TDockSize): Boolean;
begin
  Result := False;
  ASize := Default(TDockSize);

  var LText := Trim(AText).ToLower;
  if LText = '' then
  begin
    Exit;
  end;

  var LNumText := '';
  if LText.EndsWith('px') then
  begin
    ASize.Kind := dskPixel;
    LNumText := Copy(LText, 1, Length(LText) - 2);
  end
  else
  if LText.EndsWith('fr') then
  begin
    ASize.Kind := dskFraction;
    LNumText := Copy(LText, 1, Length(LText) - 2);
  end
  else
  if LText.EndsWith('%') then
  begin
    ASize.Kind := dskPercent;
    LNumText := Copy(LText, 1, Length(LText) - 1);
  end
  else
  begin
    // 단위 없는 순수 숫자는 px 로 본다(관대한 해석).
    ASize.Kind := dskPixel;
    LNumText := LText;
  end;

  var LValue: Double;
  if not TryStrToFloat(Trim(LNumText), LValue, TFormatSettings.Invariant) then
  begin
    Exit;
  end;

  // 음수 크기는 의미가 없다.
  if LValue < 0 then
  begin
    Exit;
  end;

  ASize.Value := LValue;
  Result := True;
end;

function TDockSize.ToString: string;
begin
  case Kind of
    dskPixel:
      begin
        Result := Format('%gpx', [Value], TFormatSettings.Invariant);
      end;
    dskPercent:
      begin
        Result := Format('%g%%', [Value], TFormatSettings.Invariant);
      end;
  else
    Result := Format('%gfr', [Value], TFormatSettings.Invariant);
  end;
end;

class function TDockSize.Pixel(AValue: Double): TDockSize;
begin
  Result.Kind := dskPixel;
  Result.Value := AValue;
end;

class function TDockSize.Percent(AValue: Double): TDockSize;
begin
  Result.Kind := dskPercent;
  Result.Value := AValue;
end;

class function TDockSize.Fraction(AValue: Double): TDockSize;
begin
  Result.Kind := dskFraction;
  Result.Value := AValue;
end;

{$ENDREGION}

function DockOrientationToStr(AValue: TDockOrientation): string;
begin
  if AValue = doVertical then
  begin
    Result := 'vertical';
  end
  else
  begin
    Result := 'horizontal';
  end;
end;

function DockStrToOrientation(const AText: string): TDockOrientation;
begin
  if SameText(Trim(AText), 'vertical') then
  begin
    Result := doVertical;
  end
  else
  begin
    Result := doHorizontal;
  end;
end;

function DockAreaToStr(AValue: TDockArea): string;
begin
  Result := DOCK_AREA_NAMES[AValue];
end;

function DockStrToArea(const AText: string): TDockArea;
begin
  Result := daNone;
  var LText := Trim(AText);
  for var LArea := Low(TDockArea) to High(TDockArea) do
  begin
    if SameText(LText, DOCK_AREA_NAMES[LArea]) then
    begin
      Exit(LArea);
    end;
  end;
end;

end.
