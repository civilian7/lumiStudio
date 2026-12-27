unit Winapi.UxTheme;

{ the platform's mode, written here: the RTL's units (in their own modes) are built with these units }
{$mode unleashed}

{ Delphi's Winapi.UxTheme: the generated Win32.* units passed on (tools\win32gen); Delphi's names and
  parameter forms come from Win32.Delphi. Visual styles: OpenThemeData, DrawThemeBackground, MARGINS. }

interface

uses
  Winapi.Windows,
  export Win32.UI.Controls,
  export Win32.Delphi;

type
  { Delphi's (not made in Win32.Delphi: Vcl.WinControls has a TMargins class) }
  TMargins = MARGINS;
  PMargins = ^MARGINS;

  { a buffer of BeginBufferedPaint: what the generated functions take and answer }
  HPAINTBUFFER = NativeInt;

{ Uxtheme.h's macro: the buffer (or prc of it) opaque, whatever GDI left in its fourth byte }
function BufferedPaintMakeOpaque(hBufferedPaint: HPAINTBUFFER; prc: PRect): HRESULT; overload;
function BufferedPaintMakeOpaque(hBufferedPaint: HPAINTBUFFER; const prc: TRect): HRESULT; overload;

implementation

function BufferedPaintMakeOpaque(hBufferedPaint: HPAINTBUFFER; prc: PRect): HRESULT;
begin
  Result := BufferedPaintSetAlpha(hBufferedPaint, prc, 255);
end;

function BufferedPaintMakeOpaque(hBufferedPaint: HPAINTBUFFER; const prc: TRect): HRESULT;
begin
  Result := BufferedPaintSetAlpha(hBufferedPaint, @prc, 255);
end;

end.
