unit Winapi.CommCtrl;

{ the platform's mode, written here: the RTL's units (in their own modes) are built with these units }
{$mode unleashed}

{ Delphi's Winapi.CommCtrl: the generated Win32.* units passed on (tools\win32gen); Delphi's names and
  parameter forms come from Win32.Delphi. The common controls: image lists, list views, tree views. }

interface

uses
  Winapi.Windows,
  export Win32.UI.Controls,
  { the window subclass helpers (SetWindowSubclass, DefSubclassProc: comctl32, the metadata puts them in Shell) }
  export Win32.UI.Shell,
  export Win32.Delphi;

const
  { commctrl.h's, not in the metadata: given as an item's text, the control asks for the text when it shows it
    (TTN_GETDISPINFO, LVN_GETDISPINFO, TVN_GETDISPINFO) }
  LPSTR_TEXTCALLBACKA = PAnsiChar(-1);
  LPSTR_TEXTCALLBACKW = PWideChar(-1);
  LPSTR_TEXTCALLBACK = LPSTR_TEXTCALLBACKW;

implementation

end.
