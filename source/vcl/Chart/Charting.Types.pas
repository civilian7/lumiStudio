/// <summary>Common Chart types: exception base, color, axis type, tick record, NoRefCount base.</summary>
unit Charting.Types;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>Exception base of all Chart modules.</summary>
  EChartError = class(Exception);

  /// <summary>Color: AARRGGBB. Alpha is built in, so no separate alpha parameter is used.
  ///   <para>It is an alias of <c>TColorArgb</c>: when the canvas abstraction layer was promoted to controls, the two
  ///   trees came to use the same color representation, and only the name was kept as Chart domain vocabulary.
  ///   Build it from a raw value with <c>Argb($AARRGGBB)</c>, and from a VCL color with <c>ToArgb</c>.</para></summary>
  TChartColor = Vcl.Canvas.TColorArgb;

  /// <summary>Axis scale type.</summary>
  TChartAxisType = (
    cpatLinear,
    cpatLog,
    cpatDate,
    cpatCategory
  );

  /// <summary>Unit abbreviation of axis tick values (K/M/B). cptuAuto chooses by size.</summary>
  TChartTickUnit = (
    cptuNone,
    cptuAuto,
    cptuThousand,
    cptuMillion,
    cptuBillion
  );

  /// <summary>Legend position (relative to a plot area corner).</summary>
  TChartLegendPosition = (
    cplpTopLeft,
    cplpTopRight,
    cplpBottomLeft,
    cplpBottomRight
  );

  /// <summary>Direction of legend items.</summary>
  TChartLegendOrientation = (
    cploHorizontal,
    cploVertical
  );

  /// <summary>Horizontal text alignment relative to the anchor (AX). Shared by the canvas <c>DrawText</c> and the model
  ///   (annotation/title alignment).
  ///   <para>It is an alias of <c>TAlignment</c> (for the same reason as <c>TChartColor</c>). Member names such as
  ///   <c>ctaLeft</c> can still be used through the constant aliases below.</para></summary>
  TChartTextAlign = System.Classes.TAlignment;

const
  { enumeration member aliases: Chart call sites (100 or so) use these names. The values are the same as staXxx. }
  ctaLeft = System.Classes.taLeftJustify;
  ctaCenter = System.Classes.taCenter;
  ctaRight = System.Classes.taRightJustify;

type

  /// <summary>One axis tick: domain value, display label, major/minor flag.</summary>
  TChartTick = record
    Value: Double;
    Text: string;
    IsMinor: Boolean;
  end;

  /// <summary>Warning hook signature: the app or demo connects it to its own logger (System.Log and so on).</summary>
  TChartWarnProc = reference to procedure(const AMessage: string);

var
  /// <summary>Internal Chart warning hook (may be nil). "Silent failure" points such as an unregistered renderer or a
  /// fallback for an unrecognized type report through ChartWarn. If not set, logged to the common logger (System.Log)
  /// in the 'Chart' category.</summary>
  GWarnProc: TChartWarnProc = nil;

/// <summary>Sends an internal warning: calls GWarnProc, and if not set logs a warning to the common logger
/// (System.Log). It may be called repeatedly on the render hot path, so the call site is responsible for suppressing
/// duplicates (use ChartWarnOnce on repeating paths).</summary>
procedure ChartWarn(const AMessage: string);

/// <summary>Warning that fires only once per key: prevents log floods on repeating paths (WM_PAINT, render frame
/// loop). It does not fire again for the same AKey for the lifetime of the process. Main thread only.</summary>
procedure ChartWarnOnce(const AKey, AMessage: string);

implementation

{$REGION 'uses'}
uses
  System.Generics.Collections,
  System.Log,
  System.TypInfo;
{$ENDREGION}

const
  TextAlignAliases: array[0..2] of TEnumAlias = (
    (Name: 'ctaLeft'; Value: Ord(ctaLeft)),
    (Name: 'ctaCenter'; Value: Ord(ctaCenter)),
    (Name: 'ctaRight'; Value: Ord(ctaRight))
  );

var
  GWarnedKeys: TDictionary<string, Boolean>;

procedure ChartWarn(const AMessage: string);
begin
  // 앱이 훅을 지정했으면 그쪽 우선 — 호스트가 자체 로거로 가져갈 수 있게 유지한다.
  if Assigned(GWarnProc) then
  begin
    GWarnProc(AMessage);
    Exit;
  end;

  // 기본 경로는 공통 로거(System.Log) — OutputDebugString 만 쓰면 릴리스 빌드에서는 경고가
  // 아무 데도 남지 않는다.
  TLog.Instance.Warn(AMessage, 'Chart');
end;

procedure ChartWarnOnce(const AKey, AMessage: string);
begin
  // 차트는 여러 스레드에서 그려진다. 경고는 잠금을 푼 뒤에 낸다: 앱의 훅이 다시 차트를 부를 수 있다.
  TMonitor.Enter(GWarnedKeys);
  try
    if not GWarnedKeys.TryAdd(AKey, True) then
    begin
      Exit;
    end;
  finally
    TMonitor.Exit(GWarnedKeys);
  end;

  ChartWarn(AMessage);
end;

initialization
  GWarnedKeys := TDictionary<string, Boolean>.Create;
  RegisterEnumAliases(TypeInfo(TChartTextAlign), TextAlignAliases);

finalization
  UnregisterEnumAliases(TypeInfo(TChartTextAlign), TextAlignAliases);
  FreeAndNil(GWarnedKeys);

end.
