unit Vcl.Dock.Types;

{
  SC docking component — common types.

  No dependency on controls or VCL (uses only System.*). Gathers enumerations/records shared by the layout calculator
  (Vcl.Dock.Layout), manager, site and floating. VCL must not be pulled in so that the pure computation layer stays
  unit-testable.

  Design: LumiReport/docs/design/25-sc-docking-component.md §2
}

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  /// <summary>
  ///   Drop target area. Indicates which side of the reference leaf the dragged panel is attached to.
  ///   daCenter means not a split but joining as a tab (tab docking).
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
  ///   Set of drop target areas. Used to restrict where a panel can attach.
  /// </summary>
  TDockAreas = set of TDockArea;

  /// <summary>Split direction. doHorizontal = children arranged left to right (vertical split line).</summary>
  TDockOrientation = (
    doHorizontal,
    doVertical
  );

  /// <summary>Size notation kind. Follows CSS grid conventions ('200px' / '30%' / '1fr').</summary>
  TDockSizeKind = (
    dskPixel,
    dskPercent,
    dskFraction
  );

  /// <summary>
  ///   Size specification along the split axis. Distributed in order: fixed (px) → ratio (%) → weighted remainder (fr).
  /// </summary>
  TDockSize = record
    Kind: TDockSizeKind;
    Value: Double;

    /// <summary>Parses '200px' / '30%' / '1fr' notation. False on failure.</summary>
    class function TryParse(const AText: string; out ASize: TDockSize): Boolean; static;
    /// <summary>Turns back into parseable notation (for serialization).</summary>
    function  ToString: string;
    /// <summary>Makes a fixed px size.</summary>
    class function Pixel(AValue: Double): TDockSize; static;
    /// <summary>Makes a percentage size (0~100).</summary>
    class function Percent(AValue: Double): TDockSize; static;
    /// <summary>Makes a weight of the remaining space.</summary>
    class function Fraction(AValue: Double): TDockSize; static;
  end;

  /// <summary>Common base of docking layout errors.</summary>
  EDockError = class(Exception);

const
  /// <summary>
  ///   The four actually dockable directions + joining as a tab. <c>daNone</c> is excluded as it signals "no target".
  /// </summary>
  DOCK_ALL_AREAS: TDockAreas = [daLeft, daRight, daTop, daBottom, daCenter];

/// <summary>Display string for a split direction (for serialization).</summary>
function DockOrientationToStr(AValue: TDockOrientation): string;
/// <summary>Display string → split direction. doHorizontal if unrecognized.</summary>
function DockStrToOrientation(const AText: string): TDockOrientation;
/// <summary>Display string for a docking area (for serialization): none/left/right/top/bottom/center.</summary>
function DockAreaToStr(AValue: TDockArea): string;
/// <summary>Display string → docking area. daNone if unrecognized.</summary>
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
