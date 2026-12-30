/// <summary>
///   Contracts by which general-purpose actions (view, navigate, find) ask a control to do work. A control implements
///   only the contracts it can take, and the action does not know the control kind.
/// </summary>
/// <remarks>
///   <para>Each contract has two methods: "can it be done now" and "do it". Commands come as one enumeration, so a
///   control answers <c>True</c> only for commands it knows and leaves the rest <c>False</c>. Then that command's
///   action greys out by itself.</para>
///   <para>Warning: the enumeration value names are stored in the form file as they are: do not rename or insert
///   between them, append at the end.</para>
/// </remarks>
unit Vcl.ActionTargets;

interface

{$REGION 'uses'}
uses
  Vcl.WinControls;
{$ENDREGION}

type
  /// <summary>View commands: zoom in/out/fit, expand/collapse all, refresh.</summary>
  TViewCommand = (
    vwNone,
    vwZoomIn,
    vwZoomOut,
    vwZoomReset,
    vwZoomFit,
    vwExpandAll,
    vwCollapseAll,
    vwRefresh
  );

  /// <summary>Navigation commands: first/previous/next/last (page, period), back/forward (history), today.</summary>
  TNavigateCommand = (
    nvNone,
    nvFirst,
    nvPrior,
    nvNext,
    nvLast,
    nvBack,
    nvForward,
    nvToday
  );

  /// <summary>Find commands: find (open input window), find next, find previous, replace, find from the start.</summary>
  TFindCommand = (
    fdNone,
    fdFind,
    fdFindNext,
    fdFindPrev,
    fdReplace,
    fdFindFirst
  );

  /// <summary>Character and paragraph formatting commands: bold, italic, underline, strikethrough, bullets,
///   alignment.</summary>
  TFormatCommand = (
    fmNone,
    fmBold,
    fmItalic,
    fmUnderline,
    fmStrikeOut,
    fmBullets,
    fmAlignLeft,
    fmAlignCenter,
    fmAlignRight
  );

  /// <summary>Contract of a control that takes formatting commands (editors and spreadsheets with formatting).</summary>
  IFormatTarget = interface
    ['{5B7D3E19-0C4A-4E62-9F38-A1D6C2B84E70}']
    /// <summary>Whether this command can be done now. False for formatting it does not know.</summary>
    /// <param name="ACommand">Command.</param>
    /// <returns>True if it can.</returns>
    function  CanFormat(ACommand: TFormatCommand): Boolean;
    /// <summary>Whether the format is already applied to the selection: the button looks pressed. False if
///   unknown.</summary>
    /// <param name="ACommand">Command.</param>
    /// <returns>True if applied.</returns>
    function  HasFormat(ACommand: TFormatCommand): Boolean;
    /// <summary>Applies the format. Removes it if already applied.</summary>
    /// <param name="ACommand">Command.</param>
    procedure ExecuteFormat(ACommand: TFormatCommand);
  end;

  /// <summary>Playback commands: play, pause, play/pause toggle, stop.</summary>
  TMediaCommand = (
    mdNone,
    mdPlay,
    mdPause,
    mdPlayPause,
    mdStop
  );

  /// <summary>Contract of a control that takes playback commands (video, camera, record playback).</summary>
  IMediaTarget = interface
    ['{4D8A2E65-1C9B-4F37-A6D0-7B5E3C9A2F14}']
    /// <summary>Whether this command can be done now (e.g. "play" is False while playing).</summary>
    /// <param name="ACommand">Command.</param>
    /// <returns>True if it can.</returns>
    function  CanMedia(ACommand: TMediaCommand): Boolean;
    /// <summary>Performs the command.</summary>
    /// <param name="ACommand">Command.</param>
    procedure ExecuteMedia(ACommand: TMediaCommand);
  end;

  /// <summary>File format to export.</summary>
  TExportFormat = (
    exNone,
    exCsv,
    exXlsx,
    exHtml,
    exPng,
    exSvg,
    exJson,
    exMarkdown
  );

  /// <summary>Contract of a control that exports its content to a file (grid, list, pivot, chart, image, ERD …).
///   </summary>
  /// <remarks>Differs from print "to file" (PDF or image of baked pages): this one writes the data itself in a
  ///   table or picture format.</remarks>
  IExportTarget = interface
    ['{9B2D6F41-5E8A-4C73-B1F9-3A7C5D2E8F60}']
    /// <summary>Whether it can export in this format. False for formats it cannot write or if there is no
///   content.</summary>
    /// <param name="AFormat">Format.</param>
    /// <returns>True if it can.</returns>
    function  CanExport(AFormat: TExportFormat): Boolean;
    /// <summary>Writes to a file.</summary>
    /// <param name="AFormat">Format.</param>
    /// <param name="AFileName">Path to write.</param>
    procedure ExportFile(AFormat: TExportFormat; const AFileName: string);
  end;

  /// <summary>Content commands: clear, rotate, flip. Unlike view commands, they change the content
///   itself.</summary>
  TContentCommand = (
    ccNone,
    ccClear,
    ccRotateLeft,
    ccRotateRight,
    ccFlipHorizontal,
    ccFlipVertical
  );

  /// <summary>Contract of a control that takes content commands (image, log, signature, whiteboard, stock chart
///   drawing).</summary>
  IContentTarget = interface
    ['{3F7A1C58-9D2E-4B46-8A05-6C1E4B9D7F23}']
    /// <summary>Whether this command can be done now (e.g. "clear" is False if there is nothing to clear).</summary>
    /// <param name="ACommand">Command.</param>
    /// <returns>True if it can.</returns>
    function  CanContent(ACommand: TContentCommand): Boolean;
    /// <summary>Performs the command.</summary>
    /// <param name="ACommand">Command.</param>
    procedure ExecuteContent(ACommand: TContentCommand);
  end;

  /// <summary>Contract of a control that takes view commands.</summary>
  IViewTarget = interface
    ['{8A3F5C21-4B7E-4D19-9C60-1E2D7B5A3F48}']
    /// <summary>Whether this command can be done now. False for commands it does not know.</summary>
    /// <param name="ACommand">Command.</param>
    /// <returns>True if it can.</returns>
    function  CanView(ACommand: TViewCommand): Boolean;
    /// <summary>Performs the command.</summary>
    /// <param name="ACommand">Command.</param>
    procedure ExecuteView(ACommand: TViewCommand);
  end;

  /// <summary>Contract of a control that takes navigation commands.</summary>
  INavigateTarget = interface
    ['{2C9E7A13-6F4B-4A58-8D21-5B3E9C7F1A06}']
    /// <summary>Whether this command can be done now (e.g. "previous" is False on the first page).</summary>
    /// <param name="ACommand">Command.</param>
    /// <returns>True if it can.</returns>
    function  CanNavigate(ACommand: TNavigateCommand): Boolean;
    /// <summary>Performs the command.</summary>
    /// <param name="ACommand">Command.</param>
    procedure ExecuteNavigate(ACommand: TNavigateCommand);
  end;

  /// <summary>Contract of a control that takes find commands.</summary>
  IFindTarget = interface
    ['{6E1B4D97-3A2C-4F85-B07E-9D4C2A6B8E31}']
    /// <summary>Whether this command can be done now.</summary>
    /// <param name="ACommand">Command.</param>
    /// <returns>True if it can.</returns>
    function  CanFind(ACommand: TFindCommand): Boolean;
    /// <summary>Performs the command.</summary>
    /// <param name="ACommand">Command.</param>
    procedure ExecuteFind(ACommand: TFindCommand);
  end;

/// <summary>Finds a control implementing the contract: walks up from the start control to its parents.</summary>
/// <remarks>Even when focus is on an inner child of a control (an internal editor and so on), it finds the control
///   holding it.</remarks>
/// <param name="AControl">Start control. nil gives nil.</param>
/// <param name="AIID">Contract to find.</param>
/// <returns>The found control. nil if none.</returns>
function FindActionTarget(AControl: TControl; const AIID: TGUID): TControl;

implementation

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

function FindActionTarget(AControl: TControl; const AIID: TGUID): TControl;
begin
  Result := AControl;
  while Assigned(Result) do
  begin
    if Supports(Result, AIID) then
    begin
      Exit;
    end;

    Result := Result.Parent;
  end;
end;

end.
