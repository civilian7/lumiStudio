/// <summary>
///   Common interfaces for workspace tabs.
///   Replaces per-tab-type `is TXxxTab` branches with `Supports(Tab, IXxx)`, removing the Workspace's
///   dependency on tab types. Adding a new tab type does not require touching the Workspace.
///   Interface roles:
///     - ITabDocument    : file lifetime (FilePath/Modified/Save/Reload/CanClose)
///     - ITabExecutable  : executable tab (SQL/Python/Script — Execute method)
///     - ITabPrintable   : tab that can print / export to PDF
///     - ITabSearchable  : tab that supports editor Ctrl+F search
///     - ITabCancelable  : tab whose execution can be stopped (ESC kills the worker)
///   Each tab class implements them directly (`TXxxTab = class(TPageTabSheet, ITabDocument)`).
///   If a default implementation is needed, use the implements directive on TPageTabSheet.
/// </summary>
unit Vcl.TabDocument;

interface

type
  /// <summary>
  ///   Interface for file/document lifetime. Common operations such as save, reload and modified state.
  /// </summary>
  ITabDocument = interface
    ['{5A2D7F3E-8C6B-4E9A-9F4D-1B2C3D4E5F60}']
    /// <summary>Returns the file path linked to the tab. An empty string if no file is linked.</summary>
    function GetFilePath: string;
    /// <summary>Returns whether there are unsaved changes.</summary>
    function GetModified: Boolean;
    /// <summary>Returns the document title to show in the tab list.</summary>
    function GetTitle: string;
    /// <summary>
    ///   Saves the tab. Delegates to SaveAs if FilePath is empty.
    /// </summary>
    procedure Save;
    /// <summary>
    ///   Saves under another name. The caller gets the path through a dialog and passes it in.
    /// </summary>
    procedure SaveAs(const APath: string);
    /// <summary>
    ///   Reads the file from disk again and discards the changes.
    /// </summary>
    procedure Reload;
    /// <summary>
    ///   Decides whether the tab can be closed safely. If Modified, shows a confirmation dialog to the user and
    ///   returns True/False. The implementer decides about saving (call Save or discard).
    /// </summary>
    function CanClose: Boolean;
    /// <summary>File path linked to the tab. An empty string if no file is linked.</summary>
    property FilePath: string read GetFilePath;
    /// <summary>Whether there are unsaved changes.</summary>
    property Modified: Boolean read GetModified;
    /// <summary>Document title to show in the tab list.</summary>
    property Title: string read GetTitle;
  end;

  /// <summary>
  ///   An executable tab: running SQL queries, Python cells, scripts and so on.
  /// </summary>
  ITabExecutable = interface
    ['{6B3E8A4F-9D7C-5F0B-A054-2C3D4E5F6071}']
    /// <summary>
    ///   The default execute action of the current tab (default F5 / Ctrl+Enter binding).
    /// </summary>
    procedure Execute;
    /// <summary>
    ///   Whether it can run now (combined check of connection state, absence of syntax errors and so on).
    /// </summary>
    function CanExecute: Boolean;
  end;

  /// <summary>
  ///   A tab that can print / export to PDF.
  /// </summary>
  ITabPrintable = interface
    ['{7C4F9B50-AE8D-6A1C-B165-3D4E5F607182}']
    /// <summary>Saves the tab's content as a PDF to the path given by the caller.</summary>
    procedure ExportPdf(const APath: string);
    /// <summary>Whether the content of the current tab can be printed.</summary>
    function CanPrint: Boolean;
    /// <summary>
    ///   Whether printing is possible — the same as CanPrint (CanPrint is an alias to avoid a possible compiler
    ///   conflict).
    /// </summary>
    function IsPrintable: Boolean;
    /// <summary>
    ///   Shows the print dialog and prints if the user confirms. The implementation handles PrintDialog/PrintSetup.
    /// </summary>
    procedure Print;
  end;

  /// <summary>
  ///   A tab that supports Ctrl+F find/replace.
  /// </summary>
  ITabSearchable = interface
    ['{8D50AC61-BF9E-7B2D-C276-4E5F60718293}']
    /// <summary>Shows the UI for finding text in the editor of the current tab.</summary>
    procedure ShowFind;
    /// <summary>Shows the UI for replacing found text in the editor of the current tab.</summary>
    procedure ShowReplace;
  end;

  /// <summary>
  ///   A tab whose execution can be stopped, for example by killing the worker process when ESC is pressed.
  /// </summary>
  ITabCancelable = interface
    ['{9E61BD72-C0AF-8C3E-D387-5F607182A3A4}']
    /// <summary>
    ///   Stops the task that is running now. A no-op if nothing is running.
    /// </summary>
    procedure CancelExecution;
    /// <summary>
    ///   Whether it is running now.
    /// </summary>
    function IsExecuting: Boolean;
  end;

implementation

end.
