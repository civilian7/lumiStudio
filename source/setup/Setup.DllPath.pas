unit Setup.DllPath;

{
  Inno Setup
  Copyright (C) 1997-2024 Jordan Russell
  Portions by Martijn Laan
  For conditions of distribution and use, see LICENSE-InnoSetup.txt.

  Altered for lumi: SafeDLLPath.pas without the checks for Windows before 10.
}

{ DLLs are loaded from System32 alone, not from the folder the installer lies in (Downloads). First in the program's
  uses, so that it runs before any unit that loads one. What the program links to statically is loaded before this:
  the test (tests\installer\setup.py) checks that those are Windows' KnownDLLs. }

interface

implementation

{$REGION 'uses'}
uses
  Winapi.Windows;
{$ENDREGION}

const
  LoadLibrarySearchSystem32 = $00000800;
  SafeSearchMode = $00000001;
  SafeSearchPermanent = $00008000;

function SetDefaultDllDirectories(AFlags: DWORD): BOOL; stdcall; external kernel32;
function SetSearchPathMode(AFlags: DWORD): BOOL; stdcall; external kernel32;

initialization
  SetDefaultDllDirectories(LoadLibrarySearchSystem32);
  SetSearchPathMode(SafeSearchMode or SafeSearchPermanent);
end.
