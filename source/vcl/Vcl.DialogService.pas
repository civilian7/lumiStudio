/// <summary>
///   The one place that shows standard dialogs. Called in one line without putting a component on the form.
/// </summary>
/// <remarks>
///   <para>The Delphi habit is to put a <c>TOpenDialog</c> on the form, but real code mostly creates and discards one
///   on the spot — within the repository alone the six lines <c>Create/try/properties/Execute/finally/Free</c> were
///   repeated more than thirty times. This reduces those six lines to one.</para>
///
///   <para>Warning: which implementation to use is also decided here in one place. File dialogs use the OS window
///   (IFileDialog) since it follows the theme properly; color, font, print and printer setup use our own
///   implementation since the OS window can only match brightness. Callers need not know the difference — if the
///   implementation changes, only this unit needs editing.</para>
/// </remarks>
unit Vcl.DialogService;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  Vcl.Graphics,
  Vcl.PrintDialog,
  Vcl.PrinterSetupDialog;
{$ENDREGION}

type
  /// <summary>Standard dialog entry points (all class functions).</summary>
  TDialogService = class
  public
    /// <summary>Picks one file.</summary>
    /// <param name="AFileName">On entry the name to show first (may be empty), on exit the picked path.</param>
    /// <param name="AFilter">Filter. All files if empty.</param>
    /// <param name="ADefaultExt">Default extension to add when typed without one.</param>
    /// <param name="ATitle">Window title. OS default if empty.</param>
    /// <param name="AInitialDir">Folder to show first. If empty the OS uses the last location.</param>
    /// <param name="AFilterIndex">Filter to select first (from 1). 0 is the first.</param>
    /// <returns>True if picked.</returns>
    class function OpenFile(var AFileName: string; const AFilter: string = '';
      const ADefaultExt: string = ''; const ATitle: string = '';
      const AInitialDir: string = ''; const AFilterIndex: Integer = 0): Boolean; static;

    /// <summary>Picks several files.</summary>
    /// <param name="AFileNames">Picked paths. Empty if canceled.</param>
    /// <param name="AFilter">Filter. All files if empty.</param>
    /// <param name="ATitle">Window title.</param>
    /// <param name="AInitialDir">Folder to show first.</param>
    /// <returns>True if at least one was picked.</returns>
    class function OpenFiles(out AFileNames: TArray<string>; const AFilter: string = '';
      const ATitle: string = ''; const AInitialDir: string = ''): Boolean; static;

    /// <summary>Gets a file name to save to.</summary>
    /// <param name="AFileName">On entry the suggested name, on exit the picked path.</param>
    /// <param name="AFilter">Filter. All files if empty.</param>
    /// <param name="ADefaultExt">Default extension to add when typed without one.</param>
    /// <param name="ATitle">Window title.</param>
    /// <param name="AInitialDir">Folder to show first.</param>
    /// <param name="AFilterIndex">Filter to select first (from 1). 0 is the first.</param>
    /// <returns>True if picked.</returns>
    class function SaveFile(var AFileName: string; const AFilter: string = '';
      const ADefaultExt: string = ''; const ATitle: string = '';
      const AInitialDir: string = ''; const AFilterIndex: Integer = 0): Boolean; static;

    /// <summary>Picks a color (own implementation — matches the theme completely).</summary>
    /// <param name="AColor">On entry the color to select first, on exit the picked color.</param>
    /// <returns>True if picked.</returns>
    class function SelectColor(var AColor: TColor): Boolean; overload; static;

    /// <summary>
    ///   Picks a color, also passing in and out the 16 custom color slots — the caller can keep them and pass them
    ///   next time to continue.
    /// </summary>
    /// <param name="AColor">On entry the color to select first, on exit the picked color.</param>
    /// <param name="ACustom">16 custom color slots. Colors added in the dialog come back reflected.</param>
    /// <returns>True if picked.</returns>
    class function SelectColor(var AColor: TColor;
      var ACustom: TArray<TColor>): Boolean; overload; static;

    /// <summary>Picks a font (own implementation — matches the theme completely).</summary>
    /// <param name="AFont">On entry the initial font; filled with the value when picked.</param>
    /// <returns>True if picked.</returns>
    class function SelectFont(AFont: TFont): Boolean; static;

    /// <summary>Gets print settings (own implementation — matches the theme completely).</summary>
    /// <param name="AMaxPage">Last page of the document. 0 means the page count is unknown.</param>
    /// <param name="AHasSelection">Whether there is a selection. False means "selection" cannot be chosen.</param>
    /// <returns>The values the user chose. <c>Confirmed = True</c> if Print was pressed.</returns>
    class function Print(AMaxPage: Integer = 0;
      AHasSelection: Boolean = False): TPrintResult; static;

    /// <summary>Gets printer settings (own implementation).</summary>
    /// <returns>Settings with Confirmed=True if the user applied them.</returns>
    class function PrinterSetup: TPrinterSetupResult; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  Vcl.Dialogs,
  System.Lang,
  Vcl.ColorDialog,
  Vcl.FontDialog,
  Vcl.CommonDialogs;
{$ENDREGION}

{ 필터를 비워 두면 OS 창이 아무것도 못 고르게 되는 게 아니라 확장자 칸이 비어 어색하다 —
  "모든 파일" 을 기본으로 준다. }
function DefaultFilter(const AFilter: string): string;
begin
  if AFilter <> '' then
  begin
    Exit(AFilter);
  end;

  Result := SLangDef('dialog.filter.all', '모든 파일') + ' (*.*)|*.*';
end;

class function TDialogService.OpenFile(var AFileName: string; const AFilter: string;
  const ADefaultExt: string; const ATitle: string; const AInitialDir: string;
  const AFilterIndex: Integer): Boolean;
begin
  var LDlg := TOpenDialog.Create(nil);
  try
    LDlg.Filter := DefaultFilter(AFilter);
    LDlg.DefaultExt := ADefaultExt;
    LDlg.FileName := AFileName;
    LDlg.InitialDir := AInitialDir;
    if AFilterIndex > 0 then
    begin
      LDlg.FilterIndex := AFilterIndex;
    end;

    if ATitle <> '' then
    begin
      LDlg.Title := ATitle;
    end;

    Result := LDlg.Execute;
    if Result then
    begin
      AFileName := LDlg.FileName;
    end;
  finally
    LDlg.Free;
  end;
end;

class function TDialogService.OpenFiles(out AFileNames: TArray<string>;
  const AFilter: string; const ATitle: string; const AInitialDir: string): Boolean;
begin
  AFileNames := nil;

  var LDlg := TOpenDialog.Create(nil);
  try
    LDlg.Filter := DefaultFilter(AFilter);
    LDlg.InitialDir := AInitialDir;
    LDlg.Options := LDlg.Options + [ofAllowMultiSelect];
    if ATitle <> '' then
    begin
      LDlg.Title := ATitle;
    end;

    Result := LDlg.Execute;
    if Result then
    begin
      SetLength(AFileNames, LDlg.Files.Count);
      for var I := 0 to LDlg.Files.Count - 1 do
      begin
        AFileNames[I] := LDlg.Files[I];
      end;
    end;
  finally
    LDlg.Free;
  end;
end;

class function TDialogService.SaveFile(var AFileName: string; const AFilter: string;
  const ADefaultExt: string; const ATitle: string; const AInitialDir: string;
  const AFilterIndex: Integer): Boolean;
begin
  var LDlg := TSaveDialog.Create(nil);
  try
    LDlg.Filter := DefaultFilter(AFilter);
    LDlg.DefaultExt := ADefaultExt;
    LDlg.FileName := AFileName;
    LDlg.InitialDir := AInitialDir;
    LDlg.Options := LDlg.Options + [ofOverwritePrompt];
    if AFilterIndex > 0 then
    begin
      LDlg.FilterIndex := AFilterIndex;
    end;

    if ATitle <> '' then
    begin
      LDlg.Title := ATitle;
    end;

    Result := LDlg.Execute;
    if Result then
    begin
      AFileName := LDlg.FileName;
    end;
  finally
    LDlg.Free;
  end;
end;

class function TDialogService.SelectColor(var AColor: TColor): Boolean;
begin
  Result := TColorDialog.Execute(AColor);
end;

class function TDialogService.SelectColor(var AColor: TColor;
  var ACustom: TArray<TColor>): Boolean;
begin
  Result := TColorDialog.Execute(AColor, ACustom);
end;

class function TDialogService.SelectFont(AFont: TFont): Boolean;
begin
  if AFont = nil then
  begin
    Exit(False);
  end;

  Result := Vcl.FontDialog.TFontDialog.Execute(AFont);
end;

class function TDialogService.Print(AMaxPage: Integer; AHasSelection: Boolean): TPrintResult;
begin
  Result := TPrintDialog.Execute(AMaxPage, AHasSelection);
end;

class function TDialogService.PrinterSetup: TPrinterSetupResult;
begin
  Result := TPrinterSetupDialog.Execute;
end;

end.
