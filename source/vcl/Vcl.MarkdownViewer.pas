unit Vcl.MarkdownViewer;

{******************************************************************************
  TMarkdownViewer: a markdown <c>render-only</c> viewer.
  It hosts a TWebView inside and runs a markdown-it based web bundle (MDVIEW_BUNDLE in
  Vcl.MarkdownViewer.res). The host and JS talk in one-line JSON, built and read with System.Json.

  Warning: <c>having no editing API is the definition of this control.</c> Not only ApplyFormat, Undo, TableCommand
    and InsertImage, but <c>not even ReadOnly</c> exists: a lock that can be turned off will be turned off some day.
    There is no channel to return the document to the host, so "the preview modifies the document" is structurally
    impossible. If editing is needed, there is TMarkdownEditor separately (leave that one as is).

  Warning: <c>the host does not ask the page.</c> ExecuteScriptSync is not used: with even one synchronous round
    trip, a dead page would <c>stall the host right there</c> ("the app cannot be closed when the preview dies").
    Printing and export must also be shaped as "send a request and receive the result by event".
******************************************************************************}

interface

{$REGION 'uses'}
uses
  System.SysUtils,   { TBytes: image sent by the page }
  System.Classes,
  System.Types,   { TPoint: screen coordinates of a link hover }
  System.UITypes,
  Vcl.WinControls,   { alClient }
  System.Async,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.Edge;
{$ENDREGION}

type
  /// <summary>One outline line: one heading the page returns after drawing.</summary>
  TMdHeading = record
    /// <summary>Heading level 1~6.</summary>
    Level: Integer;
    /// <summary>Heading text (plain text with markup stripped).</summary>
    Text: string;
    /// <summary>Source line number (from 0). Used when going back to the source editor.</summary>
    Line: Integer;
    /// <summary>Anchor id inside the document.</summary>
    Id: string;
  end;

  /// <summary>One transclusion slot: the text that <c>![[document]]</c> points to.</summary>
  /// <remarks>
  ///   Warning: <c>the page cannot read files.</c> This bundle is meant not to go outside (design §2), so to pull
  ///   content in, <c>the host must read and hand it over</c>. The host also chooses what to read: if path resolution
  ///   were in two places, they would diverge some day.
  ///   Warning: <see cref="Target"/> must be <c>exactly as written</c> in the source. The page does not know paths and
  ///   searches the package by the characters it parsed.
  /// </remarks>
  TMdEmbed = record
    /// <summary>Target exactly as written in the source ("회의록" · "회의록#다음 안건").</summary>
    Target: string;
    /// <summary>Markdown to expand at that place.</summary>
    Markdown: string;
  end;

  TMdEmbeds = TArray<TMdEmbed>;

  /// <summary>One <c>same-color span</c> within a chunk of code.</summary>
  TMdCodeRun = record
    /// <summary>Number of characters in the span (UTF-16 units: Delphi <c>string</c> and JavaScript count
/// alike).</summary>
    Len: Integer;
    /// <summary>Color kind: one of <c>keyword</c>, <c>string</c>, <c>number</c>, <c>comment</c>, <c>name</c> and
    ///   <c>attr</c>. If empty, not painted (body color).</summary>
    /// <remarks>Warning: the kinds' colors are set by the six <c>Syntax*Color</c>: the names pair with those
    ///   six.</remarks>
    Kind: string;
  end;

  /// <summary>One code block the host has already colored: the page draws with this instead of highlight.js.</summary>
  /// <remarks>
  ///   Warning: <c>why the host colors</c>: the source view and preview must be <c>the same down to tokens</c>.
  ///   Two engines (editor highlight definitions, highlight.js) cut the same code differently, so matching colors
  ///   still paints different words. The only way is for both screens to use one engine's result.
  ///   Warning: <see cref="Code"/> is the <c>key</c> the page uses to find the pair: it must be <c>identical to the
  ///   character</c> to the content markdown-it makes for that block (<c>#10</c> between lines, one <c>#10</c> at the
  ///   end).
  /// </remarks>
  TMdCodeBlock = record
    Code: string;
    Runs: TArray<TMdCodeRun>;
  end;

  TMdCodeBlocks = TArray<TMdCodeBlock>;

  /// <summary>A link in the body was clicked. <c>The page does not open it itself</c>: the host decides.</summary>
  /// <param name="AHref">Address clicked. Wiki links start with <c>sc-wiki:</c>.</param>
  /// <param name="AKind">One of <c>external</c>, <c>file</c>, <c>wiki</c>.</param>
  /// <param name="ACtrl">Whether <c>Ctrl</c> was held while clicking.</param>
  /// <remarks>Warning: <c>anchor</c> (<c>#heading</c>) does not come this far: <c>the page itself</c> scrolls to
  ///   the place. Only the page knows which element it is, so there is no reason to go through the host.</remarks>
  TMdLinkEvent = procedure(ASender: TObject; const AHref, AKind: string; ACtrl: Boolean) of object;

  /// <summary>The mouse rested briefly on a document link (wiki or file): the place to show the beginning of that
/// document.</summary>
  /// <param name="AHref">href of the link. <c>An empty string means the mouse left the link</c> (take down what was
  ///   shown).</param>
  /// <param name="AKind"><c>file</c>, <c>wiki</c>. An empty string when left.</param>
  /// <param name="AScreenPos">Mouse position (screen coordinates).</param>
  /// <remarks>Warning: does not come for outside addresses or anchors: they are not documents the app can
  ///   preview.</remarks>
  TMdLinkHoverEvent = procedure(ASender: TObject; const AHref, AKind: string; const AScreenPos: TPoint) of object;
  /// <summary>The find result was updated.</summary>
  /// <param name="AMatchCount">Number of matches in the whole document.</param>
  /// <param name="ACurrentIndex">Which one is highlighted now, <c>counting from 1</c>. 0 means none.</param>
  TMdFindResultEvent = procedure(ASender: TObject; AMatchCount, ACurrentIndex: Integer) of object;

  /// <summary>Something came up that must be told to the user in one line (one line in Korean to show as is).</summary>
  TMdNoticeEvent = procedure(ASender: TObject; const AText: string) of object;

  /// <summary>Asks to put the <c>image</c> rendered by the page on the clipboard: "copy as image" of a box-drawing
/// table.</summary>
  /// <remarks>Warning: the <c>host</c> is what touches the clipboard. The page only hands over bytes.</remarks>
  TMdImageEvent = procedure(ASender: TObject; const APng: TBytes) of object;

  /// <summary>Kind of HTML to export.</summary>
  /// <remarks>Warning: <c>mdefNaver</c> is the version with the look baked entirely into <c>style="…"</c>, because
  ///   SmartEditor discards <c>&lt;style&gt;</c>. The rules are in the page's <c>exportHtml.ts</c>.
  ///   <para>Warning: <c>mdefDoc</c> is <c>the version for moving into a word processor</c> (Hangul, Word). It is the
  ///   same HTML as <c>mdefFile</c>, but with <c>diagrams (<c>&lt;svg&gt;</c>) baked into images</c> and replaced by
  ///   <c>&lt;img src="data:image/png;base64,…"&gt;</c>: a word processor has no way to take SVG, and left alone
  ///   <c>that spot stays blank</c>.</para>
  ///   <para>Warning: <c>mdefFile</c> deliberately does <c>not</c> bake: it is an <c>.html</c> a browser opens, so
  ///   keeping it vector is better (sharp when zoomed and small).</para>
  ///   <para>Warning: the <c>page</c> does the baking. The host rasterizer cannot draw SVG <c>&lt;text&gt;</c>, so
  ///   <c>all labels drop out</c>. Whoever drew it should bake it.</para></remarks>
  TMdExportFormat = (
    mdefFile,
    mdefNaver,
    mdefDoc
  );

  /// <summary><see cref="TMarkdownViewer.OnExportHtml"/>: the requested HTML has arrived.</summary>
  /// <param name="AFormat">The kind requested.</param>
  /// <param name="AHtml">Whole document HTML (the file version starts from <c>&lt;!doctype&gt;</c>).</param>
  /// <param name="AImageCount">Number of images <c>replaced with placeholders</c> in the Naver version. 0 for the
  ///   file version.</param>
  TMdExportEvent = procedure(ASender: TObject; AFormat: TMdExportFormat;
    const AHtml: string; AImageCount: Integer) of object;

  /// <summary>Printing or PDF baking has finished.</summary>
  /// <remarks>Warning: <c>does not come for printing that showed a dialog</c>: there is no knowing when the user will
  ///   close it.</remarks>
  TMdPrintDoneEvent = procedure(ASender: TObject; ASuccess: Boolean) of object;

  /// <summary>The "편집" button of a flowchart in the preview was clicked.</summary>
  /// <param name="ALine">Opening fence line of the block (source, from 0).</param>
  /// <param name="ASource">Source of the block. The receiver <c>compares it with the text read at that line</c> to
  ///   avoid opening the wrong block while the screen lagged behind.</param>
  TMdEditBlockEvent = procedure(ASender: TObject; ALine: Integer; const ASource: string) of object;

  /// <summary>Position of one <c>top-level block</c> visible on the preview screen.</summary>
  /// <remarks>Warning: the line is the page's <c>data-line</c>: the page counts it <c>with the front matter
  ///   removed</c>, so in a document with front matter it differs from the source line by that many lines. The
  ///   pairing side adjusts.</remarks>
  TMdBlockPosition = record
    /// <summary>Start line of the block (from 0).</summary>
    Line: Integer;
    /// <summary>The line <c>after</c> the last line the block takes.</summary>
    LineEnd: Integer;
    /// <summary>Top edge in client px of this control. Negative if it crosses above the screen.</summary>
    Top: Integer;
    /// <summary>Bottom edge in client px of this control. Exceeds the height if it crosses below the screen.</summary>
    Bottom: Integer;
  end;

  TMdBlockPositions = TArray<TMdBlockPosition>;

  /// <summary><see cref="TMarkdownViewer.OnBlockPositions"/>: the positions of the visible blocks changed.</summary>
  /// <param name="ABlocks">In order from the top. An empty array if no block is visible.</param>
  TMdBlockPositionsEvent = procedure(ASender: TObject; const ABlocks: TMdBlockPositions) of object;

  /// <summary>Panel that puts an <c>error notice</c> on top of the web view.</summary>
  /// <remarks>
  ///   The web view covers the first paint itself (<c>TWebView</c> shows only after the first document is drawn):
  ///   this panel only reports bundle load and ready failures. <c>It does not hide the web view</c>: VCL does not
  ///   create the window of a control with <c>Visible = False</c>, so WebView2 would never be born.
  /// </remarks>
  TMarkdownViewerCover = class(TCustomControl)
  private
    FTitle: string;
    FDetail: string;
  protected
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    /// <summary>Large text to write on the cover.</summary>
    /// <remarks>Warning: <c>this spot is the error screen.</c> Removing the cover on failure would reveal <c>the
    ///   Chromium error page</c> underneath: not something the user should see, and it exposes our internal address
    ///   (<c>scres://…</c>) as is.</remarks>
    property Title: string read FTitle write FTitle;
    /// <summary>Reason to write small under the title. One line a person can copy down and report.</summary>
    property Detail: string read FDetail write FDetail;
  end;

  /// <summary>Markdown render-only viewer.</summary>
  /// <remarks>Warning: there is no editing API: see the unit header.</remarks>
  TMarkdownViewer = class(TCustomControl)
  private
    FAliveToken: IAliveToken;
    /// <summary>Development bundle folder. If empty, package resources are used.</summary>
    FBundleDir: string;
    /// <summary>Code blocks colored by the host: filled by <see cref="SetCodeBlocks"/>.</summary>
    FCodeBlocks: TMdCodeBlocks;
    /// <summary>Whether <see cref="SetCodeBlocks"/> has been called even once: from then on the page leaves code
    ///   highlighting to the <c>host only</c>.</summary>
    FHostCodeHighlight: Boolean;
    /// <summary>Transclusion package: filled by <see cref="SetEmbeds"/>.</summary>
    FEmbeds: TMdEmbeds;
    /// <summary>HTML to put above the body: filled by <see cref="SetHeaderHtml"/>.</summary>
    FHeaderHtml: string;
    FHeadings: TArray<TMdHeading>;
    FInitialized: Boolean;
    FMarkdown: string;
    FNoRuntime: Boolean;
    FReady: Boolean;
    /// <summary>Render request number: the basis for discarding late responses (design §2 rule ②).</summary>
    FRevision: Integer;
    FWebView: TWebView;

    { ── View settings. They can be set even before the page is up, so <c>the fields are the source of truth</c>.
         When ready arrives, the values are pushed again all at once (<see cref="PushState"/>). ── }
    FActiveHeadingLevel: Integer;
    FActiveHeadingOrdinal: Integer;
    FActiveHeadingText: string;
    FActivePlaceRatio: Double;
    /// <summary>Panel covering the web view: visible only until the first <c>ready</c>.</summary>
    FCover: TMarkdownViewerCover;
    /// <summary><c>Generation</c> of the cover: keeps a late time limit from removing another's generation.</summary>
    FCoverSeq: Integer;
    FBlockEditButtons: Boolean;
    FBodyFontName: string;
    FBodyFontSize: Integer;
    FDocumentBaseUrl: string;
    FDocumentFolder: string;
    FHasSelection: Boolean;
    FOutlineVisible: Boolean;
    FPageWidthMm: Integer;
    FShowBorder: Boolean;
    /// <summary>Print and PDF settings: paper, margins, background, header. Filled by the caller.</summary>
    FPrintSettings: TWebViewPrintSettings;
    FReportBlockPositions: Boolean;
    // Markdown notation colors: kind names and colors in the same order (SetMarkupColors).
    FMarkupColors: TArray<TColor>;
    FMarkupKinds: TArray<string>;
    FSyntaxAttributeColor: TColor;
    FSyntaxCommentColor: TColor;
    FSyntaxKeywordColor: TColor;
    FSyntaxNameColor: TColor;
    FSyntaxNumberColor: TColor;
    FSyntaxStringColor: TColor;
    FZoomPercent: Integer;

    FOnBlockPositions: TMdBlockPositionsEvent;
    FOnContextMenu: TNotifyEvent;
    FOnCopyImage: TMdImageEvent;
    FOnCopyText: TMdNoticeEvent;
    FOnDocumentLoaded: TNotifyEvent;
    FOnEditBlock: TMdEditBlockEvent;
    FOnExportHtml: TMdExportEvent;
    FOnFindResult: TMdFindResultEvent;
    FOnLinkClick: TMdLinkEvent;
    FOnLinkHover: TMdLinkHoverEvent;
    FOnNotice: TMdNoticeEvent;
    FOnOutlineClosed: TNotifyEvent;
    FOnPrintDone: TMdPrintDoneEvent;
    FOnReady: TNotifyEvent;
    function  GetAcceptHostFileDrop: Boolean;
    function  GetOnAcceleratorKey: TWebViewAccelKeyEvent;
    function  GetOnExternalFileDrop: TWebViewFilesEvent;
    procedure HandleNavigationCompleted(ASender: TObject; ASuccess: Boolean; AStatusCode: Integer);
    procedure HandlePrintDone(ASender: TObject; ASuccess: Boolean);
    procedure HandleProcessFailed(ASender: TObject; AKind: Integer);
    procedure HandleWebMessage(ASender: TObject; const AJson: string);
    procedure LoadBundle;
    procedure PostAssetsBase;
    procedure PostBlockEdit;
    procedure PostBlockReport;
    procedure PostOutlineVisible;
    procedure PostRender;
    /// <summary>Sets a watch that puts up the error screen if ready does not come in time.</summary>
    procedure ArmReadyWatchdog;
    /// <summary>Turns the cover into an <c>error screen</c>: does not remove it but writes the reason.</summary>
    /// <param name="ATitle">One-line large text. What happened.</param>
    /// <param name="ADetail">Reason to write small. May be empty.</param>
    procedure ShowCoverError(const ATitle, ADetail: string);
    /// <summary>Removes the error screen and cancels the watch.</summary>
    procedure HideCover;
    procedure PostTypography;
    /// <summary>The page just came up: pushes <c>all</c> the held state again.</summary>
    /// <remarks>Warning: this is why messages are not queued. Queued, values changed in between would be <c>overwritten
    ///   by old ones</c>; sending only the current values once here avoids that.</remarks>
    procedure PushState;
    procedure SetAcceptHostFileDrop(AValue: Boolean);
    procedure SetBlockEditButtons(AValue: Boolean);
    procedure SetBodyFontName(const AValue: string);
    procedure SetBodyFontSize(AValue: Integer);
    procedure SetBundleDir(const AValue: string);
    procedure SetDocumentBaseUrl(const AValue: string);
    procedure SetDocumentFolder(const AValue: string);
    procedure SetMarkdown(const AValue: string);
    procedure SetOnAcceleratorKey(AValue: TWebViewAccelKeyEvent);
    procedure SetOnExternalFileDrop(AValue: TWebViewFilesEvent);
    procedure SetOutlineVisible(AValue: Boolean);
    procedure SetPageWidthMm(AValue: Integer);
    procedure SetReportBlockPositions(AValue: Boolean);
    procedure SetShowBorder(AValue: Boolean);
    { The six colors do the same job: keep the value and send typography to the page again.
      Warning: a property setter must be a <c>dedicated method</c> (it cannot point at one shared one), so there are
        six, but their bodies are gathered in the single <c>SetSyntaxColor</c>. }
    procedure SetSyntaxAttributeColor(AValue: TColor);
    procedure SetSyntaxColor(var AField: TColor; AValue: TColor);
    procedure SetSyntaxCommentColor(AValue: TColor);
    procedure SetSyntaxKeywordColor(AValue: TColor);
    procedure SetSyntaxNameColor(AValue: TColor);
    procedure SetSyntaxNumberColor(AValue: TColor);
    procedure SetSyntaxStringColor(AValue: TColor);
    procedure SetZoomPercent(AValue: Integer);
  protected
    procedure CreateWnd; override;
    /// <summary>The page has drawn the whole document: called after <see cref="Headings"/> is filled.</summary>
    procedure DoDocumentLoaded; virtual;
    procedure DoLinkClick(const AHref, AKind: string; ACtrl: Boolean); virtual;
    /// <summary>Hovering over or leaving a link: raises <see cref="OnLinkHover"/>.</summary>
    procedure DoLinkHover(const AHref, AKind: string; const AScreenPos: TPoint); virtual;
    /// <summary>One line to tell the user: falls to the log if there is no listener.</summary>
    procedure DoNotice(const AText: string); virtual;
    procedure DoReady; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Keeps updated the values used to move the <c>source editor</c> to the place visible now.</summary>
    /// <remarks>Warning: the page sends it on every scroll: there is no need to ask (design §2 rule ①).</remarks>
    property ActiveHeadingLevel: Integer read FActiveHeadingLevel;
    /// <summary>Which one (from 1) the last heading past the preview top edge is among headings with the same level and
/// text. 0 if no heading has passed the top edge.</summary>
    property ActiveHeadingOrdinal: Integer read FActiveHeadingOrdinal;
    /// <summary>Text of the last heading past the preview top edge with leading and trailing spaces removed. An empty
/// string if no heading has passed the top edge.</summary>
    property ActiveHeadingText: string read FActiveHeadingText;
    /// <summary>Position of the current screen top within the whole document (0~1).</summary>
    property ActivePlaceRatio: Double read FActivePlaceRatio;

    /// <summary>Puts in the transclusion package: the texts that <c>![[document]]</c> expands.</summary>
    /// <param name="AValue">Target to markdown. If empty, nothing is transcluded (they stay as links).</param>
    /// <remarks>
    ///   Warning: <c>put it in <u>before</u> <see cref="Markdown"/>.</c> Setting the body sends a render at once, so
    ///   putting it in afterward draws <c>that round without transclusion</c> and attaches it only at the next render:
    ///   while typing, that one beat looks like flicker.
    ///   Warning: <c>no render is fired here</c>: body and package must go out <c>at once</c> (design §2 rule ②), and
    ///   if each fired a render, the same round would be drawn twice.
    /// </remarks>
    procedure SetEmbeds(const AValue: TMdEmbeds);

    /// <summary>Puts in code block colors <c>colored by the host</c>.</summary>
    /// <param name="AValue">Content and color spans per block. May be empty.</param>
    /// <remarks>
    ///   Warning: <c>once called, the page no longer uses highlight.js.</c> Blocks not in the package are <c>not
    ///   colored</c>: if the page colored on its own the blocks the host did not color, the two screens would diverge
    ///   again. Apps that do not call it are colored with highlight.js.
    ///   Warning: like <see cref="SetEmbeds"/>, put it in <c>before</c> <see cref="Markdown"/>; no render is fired
    ///   here. If only colors changed while the body is the same, call <see cref="Rerender"/>.
    /// </remarks>
    procedure SetCodeBlocks(const AValue: TMdCodeBlocks);
    /// <summary>Puts in HTML to place <c>above</c> the body: e.g. a property table the app made from front
/// matter.</summary>
    /// <param name="AHtml">HTML fragment. If empty, nothing is placed.</param>
    /// <remarks>
    ///   Warning: the page removes front matter before drawing (<c>frontMatter.ts</c>), so this is the only way to
    ///   fill that place. The page does not parse YAML: it must receive what the same parser as the app's property tab
    ///   made, so that both screens show the same values.
    ///   Warning: <c>it passes the same sanitizer as the body</c>: scripts and event attributes are discarded.
    ///   Warning: like <see cref="SetEmbeds"/>, put it in <c>before</c> <see cref="Markdown"/>; no render is fired
    ///   here.
    /// </remarks>
    procedure SetHeaderHtml(const AHtml: string);
    /// <summary>Redraws even though the body is the same: when only the package (transclusion, code colors)
/// changed.</summary>
    /// <remarks>Warning: the <see cref="Markdown"/> setter filters out the same value, so it does not redraw by that
    ///   route.</remarks>
    procedure Rerender;

    /// <summary>Finds text in the body and highlights it.</summary>
    /// <returns>True if sent. False if the page is not ready yet.</returns>
    /// <remarks>Warning: the result <c>comes back</c> through <see cref="OnFindResult"/>: it is not waited for
    ///   here.</remarks>
    function  Find(const AText: string; ABackward, AMatchCase: Boolean): Boolean;
    /// <summary>Clears the find highlight.</summary>
    procedure FindClear;
    /// <summary>Asks the page to put the selected text on the clipboard.</summary>
    /// <returns>True if asked.</returns>
    /// <remarks>Warning: it is the <c>host</c> receiving <see cref="OnCopyText"/> that actually puts it on the
    ///   clipboard: the page has no clipboard permission.</remarks>
    function  CopyToClipboard: Boolean;
    /// <summary>Asks the page to bake the currently drawn screen into HTML.</summary>
    /// <returns>True if asked. False if the page is not ready yet.</returns>
    /// <remarks>Warning: <c>the result comes <u>later</u> through <see cref="OnExportHtml"/></c>: it is not waited
    ///   for here (design §2 rule ①). The caller should announce "working" first and write the file inside that event.
    ///   Warning: <c>it takes <u>what is drawn</u>, not the source</c>: mermaid and Graphviz pictures and KaTeX math
    ///   exist only through DOM post-processing, so reparsing the source would <c>turn them all back into code
    ///   blocks</c>.</remarks>
    function  ExportHtml(AFormat: TMdExportFormat): Boolean;
    /// <summary>Prints the visible screen: the page calls <c>window.print()</c>.</summary>
    /// <returns>True if sent. False if the page is not ready yet.</returns>
    /// <remarks>Warning: <c>True means "sent", not "the dialog appeared"</c>: the browser shows the window and the
    ///   result does not come back to us (design §2 rule ①).</remarks>
    function  Print(AShowDialog: Boolean = True): Boolean;
    /// <summary>Bakes the visible screen into a PDF file.</summary>
    /// <remarks>Warning: <c>blocks up to 30 seconds</c> (<c>TWebView.PrintToPdf</c>): the window is frozen meanwhile.
    ///   This is the <c>only synchronous round trip</c> left in this control, to be changed to asynchronous in stage 6
    ///   of the design. Until then the caller must announce "saving" first.</remarks>
    function  PrintToPdf(const AFileName: string): Boolean;
    /// <summary>Selects the whole body.</summary>
    procedure SelectAll;
    /// <summary>Aligns to a place by heading and ratio: when coming from the source to the preview.</summary>
    /// <remarks>Warning: the heading wins if present, otherwise the ratio is used. The heading is more accurate, but
    ///   some documents or places have no heading.</remarks>
    procedure ScrollToPlace(const AHeadingText: string; AHeadingLevel, AHeadingOrdinal: Integer;
      ARatio: Double);
    /// <summary>Moves to a source line number: to the nearest of the blocks with <c>data-line</c>.</summary>
    procedure ScrollToLine(ALine: Integer);

    /// <summary>Reads the bundle again and brings the page up from scratch.</summary>
    /// <remarks>Warning: does not touch <see cref="Markdown"/>: when <c>ready</c> comes again, that value is redrawn
    ///   automatically.</remarks>
    procedure Reload;

    /// <summary>Development bundle folder (where <c>index.html</c> is). If empty, package resources are used.</summary>
    /// <remarks>Warning: if not found, it <c>does not silently fall back to resources</c> but logs: otherwise after a
    ///   typo there would be no way to know why the old bundle shows.</remarks>
    property BundleDir: string read FBundleDir write SetBundleDir;
    /// <summary>Outline of the last drawn document. Valid after <see cref="OnDocumentLoaded"/>.</summary>
    property Headings: TArray<TMdHeading> read FHeadings;
    /// <summary>Markdown source to draw.</summary>
    /// <remarks>
    ///   Warning: <c>there is no channel to get it back</c>: reading gives <c>the last value put in</c> as is. What the
    ///   page drew and how <c>does not affect</c> this value. That is the basis of this control's safety: there is no
    ///   path for the screen to modify the document.
    /// </remarks>
    property Markdown: string read FMarkdown write SetMarkdown;
    /// <summary>Whether the page could not be brought up because there is no WebView2 runtime.</summary>
    /// <remarks>Warning: if this is True, <see cref="Ready"/> is False forever. Even in that state the host <c>must
    ///   carry on with what it was doing</c>: a document must not fail to open because there is no runtime.</remarks>
    property RuntimeMissing: Boolean read FNoRuntime;
    /// <summary>Whether the page has sent <c>ready</c>.</summary>
    property Ready: Boolean read FReady;

    /// <summary>Whether to accept files dragged from outside. If accepted, <see cref="OnExternalFileDrop"/>.</summary>
    property AcceptHostFileDrop: Boolean read GetAcceptHostFileDrop write SetAcceptHostFileDrop;
    /// <summary>Whether to put an "편집" button on flowchart pictures. Clicking it raises
/// <see cref="OnEditBlock"/>.</summary>
    /// <remarks>Warning: off by default: what the button does (open a window and edit the source) is decided by the
    ///   app, so apps that do not turn it on get no button that does nothing.</remarks>
    property BlockEditButtons: Boolean read FBlockEditButtons write SetBlockEditButtons default False;
    /// <summary>Body font name. If empty, the page default.</summary>
    property BodyFontName: string read FBodyFontName write SetBodyFontName;
    /// <summary>Body font size (px). 0 means the page default.</summary>
    property BodyFontSize: Integer read FBodyFontSize write SetBodyFontSize;
    /// <summary>Base address of a document from the web: relative path images point to that server.</summary>
    /// <remarks>Warning: if this is set, <see cref="DocumentFolder"/> <c>has no meaning</c>. It means the document is
    ///   remote, and no document has both bases meaningful at once.</remarks>
    property DocumentBaseUrl: string read FDocumentBaseUrl write SetDocumentBaseUrl;
    /// <summary>Folder where the document lives: relative path images are shown by mapping it to a virtual
/// host.</summary>
    property DocumentFolder: string read FDocumentFolder write SetDocumentFolder;
    /// <summary>Whether there is selected text now.</summary>
    property HasSelection: Boolean read FHasSelection;
    /// <summary>Whether to show the outline panel.</summary>
    property OutlineVisible: Boolean read FOutlineVisible write SetOutlineVisible;
    /// <summary>Width of the column the text sits in (mm). <c>0</c> (default) uses the window width as is.</summary>
    /// <remarks>
    ///   Warning: it is <c>the width the text sits in, not the paper width</c>: A4 portrait is 210mm, and with 20mm
    ///   margins on each side it is <c>170</c>. It is for previewing on screen the line length on paper, so an app with
    ///   separate margin settings passes the value with them <c>subtracted</c>.
    ///   <para>Warning: if the window is narrower, the window width wins: text is not cut off in a narrow
    ///   window.</para>
    /// </remarks>
    property PageWidthMm: Integer read FPageWidthMm write SetPageWidthMm;
    /// <summary>Whether to receive the positions of the visible top-level blocks through
/// <see cref="OnBlockPositions"/>. <c>Default False</c>.</summary>
    /// <remarks>
    ///   Warning: when on, the page sends on every scroll, resize and render completion (bundled to one per frame,
    ///   identical ones filtered). <c>When off, the page neither measures nor sends</c>: apps that do not use it pay
    ///   nothing.
    ///   <para>Warning: it exists to draw the band linking source blocks and preview blocks in side-by-side
    ///   view.</para>
    /// </remarks>
    property ReportBlockPositions: Boolean read FReportBlockPositions write SetReportBlockPositions default False;
    /// <summary>
    ///   Sets the markdown notation colors all at once: to paint the preview in the same colors as the source editor.
    /// </summary>
    /// <param name="AKinds">Kind names. <c>h1</c>~<c>h6</c>, <c>bold</c>, <c>italic</c>, <c>strike</c>,
    ///   <c>link</c>, <c>quote</c>, <c>inlineCodeBg</c>, <c>codeBlockBg</c> (the last two are background
    ///   colors).</param>
    /// <param name="AColors">Colors in the same order. With <c>clNone</c> or <c>TColors.SysNone</c> that kind uses the
    ///   page default.</param>
    /// <remarks>Warning: they are taken at once to send the web view only one message. Unknown kind names are ignored
    ///   by the page.</remarks>
    procedure SetMarkupColors(const AKinds: TArray<string>; const AColors: TArray<TColor>);
    /// <summary>Color for attribute names and variables in code blocks. <c>TColors.SysNone</c> means the page
/// default.</summary>
    property SyntaxAttributeColor: TColor read FSyntaxAttributeColor write SetSyntaxAttributeColor;
    /// <summary>Color for comments in code blocks. <c>TColors.SysNone</c> means the page default.</summary>
    property SyntaxCommentColor: TColor read FSyntaxCommentColor write SetSyntaxCommentColor;
    /// <summary>Color for keywords and data types in code blocks. <c>TColors.SysNone</c> means the page
/// default.</summary>
    property SyntaxKeywordColor: TColor read FSyntaxKeywordColor write SetSyntaxKeywordColor;
    /// <summary>Color for function and class names in code blocks. <c>TColors.SysNone</c> means the page
/// default.</summary>
    property SyntaxNameColor: TColor read FSyntaxNameColor write SetSyntaxNameColor;
    /// <summary>Color for numeric literals and operators in code blocks. <c>TColors.SysNone</c> means the page
/// default.</summary>
    property SyntaxNumberColor: TColor read FSyntaxNumberColor write SetSyntaxNumberColor;
    /// <summary>Color for strings and regular expressions in code blocks. <c>TColors.SysNone</c> means the page
/// default.</summary>
    property SyntaxStringColor: TColor read FSyntaxStringColor write SetSyntaxStringColor;
    /// <summary>Zoom ratio (%). 100 is the default.</summary>
    property ZoomPercent: Integer read FZoomPercent write SetZoomPercent;

    /// <summary>Keys intercepted by the web view: the host picks those to take back.</summary>
    property OnAcceleratorKey: TWebViewAccelKeyEvent read GetOnAcceleratorKey write SetOnAcceleratorKey;
    /// <summary>The positions of the visible top-level blocks changed: comes only while
/// <see cref="ReportBlockPositions"/> is on.</summary>
    property OnBlockPositions: TMdBlockPositionsEvent read FOnBlockPositions write FOnBlockPositions;
    /// <summary>The right button was pressed in the body: the <c>host</c> shows the menu.</summary>
    property OnContextMenu: TNotifyEvent read FOnContextMenu write FOnContextMenu;
    /// <summary>Asks to put the image rendered by the page on the clipboard.</summary>
    property OnCopyImage: TMdImageEvent read FOnCopyImage write FOnCopyImage;
    /// <summary>Asks to put the selected text on the clipboard.</summary>
    property OnCopyText: TMdNoticeEvent read FOnCopyText write FOnCopyText;
    /// <summary>Received the render response of the current document and updated <see cref="Headings"/>.</summary>
    /// <remarks>Warning: it also comes for a render failure response. The failure is reported through
    ///   <see cref="OnNotice"/>.</remarks>
    property OnDocumentLoaded: TNotifyEvent read FOnDocumentLoaded write FOnDocumentLoaded;
    /// <summary>The "편집" button of a flowchart was clicked: only apps that turned on <see cref="BlockEditButtons"/>
/// receive it.</summary>
    property OnEditBlock: TMdEditBlockEvent read FOnEditBlock write FOnEditBlock;
    /// <summary>Whether to draw a border around. <c>Default False</c>.</summary>
    /// <remarks>
    ///   Warning: <c>it is turned off and on rather than removed</c>: it may be needed depending on the place, so it is
    ///   a switch.
    ///   Warning: <c>why the default is False</c>: this control is a <c>chromeless</c> screen that takes a whole
    ///   document, and the source editor placed side by side has no border for the same reason. Drawing on only one
    ///   side would make a line <c>appear and disappear</c> when switching screens.
    ///   Warning: once the native web view is up its child window covers it and it is not visible, but <c>before it is
    ///   up and while</c> <c>resizing</c> it shows: that flicker catches the eye.
    /// </remarks>
    property ShowBorder: Boolean read FShowBorder write SetShowBorder default False;

    /// <summary>Print and PDF settings: paper, margins, background, header, page numbers.</summary>
    /// <remarks>Warning: <c><c>HeaderAndFooter</c> is the only way to get page numbers</c>: Chromium does not support
    ///   the margin boxes of <c>@page</c>, so CSS cannot print them.</remarks>
    property PrintSettings: TWebViewPrintSettings read FPrintSettings write FPrintSettings;

    /// <summary>The requested HTML has arrived: the answer to <see cref="ExportHtml"/>.</summary>
    property OnExportHtml: TMdExportEvent read FOnExportHtml write FOnExportHtml;
    /// <summary>Files dragged from outside: this is <c>opening</c>, not inserting.</summary>
    property OnExternalFileDrop: TWebViewFilesEvent read GetOnExternalFileDrop write SetOnExternalFileDrop;
    /// <summary>Receives, as the answer to <see cref="Find"/>, the match count and the index of the currently highlighted
/// match. The index is from 1, 0 if none.</summary>
    property OnFindResult: TMdFindResultEvent read FOnFindResult write FOnFindResult;
    /// <summary>Passes the address, kind and <c>Ctrl</c> state of a clicked link to the host. For anchors inside the
/// document, the page scrolls there itself.</summary>
    property OnLinkClick: TMdLinkEvent read FOnLinkClick write FOnLinkClick;
    /// <summary>The mouse rested on or left a document link: the spot for Obsidian's "page preview".</summary>
    property OnLinkHover: TMdLinkHoverEvent read FOnLinkHover write FOnLinkHover;
    /// <summary>Receives one line to tell the user about things like a render failure. Without a handler it is
/// logged.</summary>
    property OnNotice: TMdNoticeEvent read FOnNotice write FOnNotice;
    /// <summary>The user closed the outline panel.</summary>
    property OnOutlineClosed: TNotifyEvent read FOnOutlineClosed write FOnOutlineClosed;
    /// <summary>Printing or PDF baking finished: the answer to <see cref="Print"/> and <see cref="PrintToPdf"/>.</summary>
    property OnPrintDone: TMdPrintDoneEvent read FOnPrintDone write FOnPrintDone;
    /// <summary>The page reported ready, and the viewer settings and body render request were sent.</summary>
    property OnReady: TNotifyEvent read FOnReady write FOnReady;

  public
    function AutomationKind: TAutomationKind; override;
  end;

/// <summary>Bytes of the page bundle (archive). An empty array if not embedded.</summary>
/// <remarks>
///   Warning: <c>the bundle holds pages other than the preview too</c> (a math editor etc.). To show one in <c>another
///   web view</c>, that web view must also be loaded with the same archive: an archive attaches per web view. This
///   function and <see cref="MdViewPageUrl"/> are the way.
///   <para>Warning: it is exposed so that the host does not <c>copy</c> the resource name and address rules. Copied,
///   they would silently drift when the bundle structure changes.</para>
/// </remarks>
function MdViewBundleBytes: TBytes;

/// <summary>Address that opens one page inside the bundle.</summary>
/// <param name="APageFile">File name relative to the bundle root (e.g. <c>math.html</c>).</param>
function MdViewPageUrl(const APageFile: string): string;

resourcestring
  SMarkdownViewerBundleReadFailedFormat = '마크다운 번들을 읽지 못했습니다: %s';
  SMarkdownViewerNoWebView2Runtime = '마크다운 뷰어: WebView2 런타임이 없어 미리보기를 띄우지 못한다';
  SMarkdownViewerPageReady = '마크다운 뷰어: 페이지 ready';
  SMarkdownViewerBundleProbeSucceeded = '마크다운 뷰어: 번들 탐색 성공';
  SMarkdownViewerBundleProbeFailedFormat = '마크다운 뷰어: 번들 탐색에 실패했다(HTTP %d)';
  SMarkdownViewerMessageParseFailedIgnored = '마크다운 뷰어: 메시지 파싱 실패(잘못된 JSON) — 무시한다';
  SMarkdownViewerDrawImageFailedFormat = '마크다운 뷰어: 그림을 그리지 못했다 — %s (기준 폴더 «%s»)';
  SMarkdownViewerPageRenderFailedFormat = '마크다운 뷰어: 페이지가 그리다 실패했다: %s';
  SMarkdownViewerDocumentRenderFailed = '이 문서를 그리지 못했습니다';
  SMarkdownViewerRenderDoneFormat = '마크다운 뷰어: 그리기 끝(rev %d · 제목 %d · 원문 %d 자)';
  SMarkdownViewerImageBase64DecodeFailedFormat = '마크다운 뷰어: 그림 base64 를 풀지 못했다: %s: %s';
  SMarkdownViewerMessageHandlerExceptionFormat = '마크다운 뷰어: 메시지 처리 중 예외 — 채널은 유지합니다 (%s: %s)';
  SMarkdownViewerBundleLoadBytesFormat = '마크다운 뷰어: 번들 %d 바이트를 웹뷰에 싣는다';
  SMarkdownViewerBundleResourceReadFailedFormat = '마크다운 뷰어: 번들 리소스를 읽지 못했다: %s: %s';
  SMarkdownViewerEngineReadFailed = '미리보기 엔진을 읽지 못했습니다';
  SMarkdownViewerReinstallHint = '설치가 온전하지 않을 수 있습니다. 프로그램을 다시 설치해 보십시오.';
  SMarkdownViewerImageBaseFormat = '마크다운 뷰어: 그림 기준 — 폴더 «%s» 주소 «%s»';
  SMarkdownViewerPreviewLaunchFailed = '미리보기를 띄우지 못했습니다';
  SMarkdownViewerEngineCrashedReopenHint = '미리보기 엔진이 멈췄습니다. 문서를 다시 열어 주십시오.';
  SMarkdownViewerReloadingAfterCrash = '미리보기가 멈춰 다시 불러옵니다.';
  SMarkdownViewerRenderFailedNoticeFormat = '미리보기를 그리지 못했습니다: %s';
  SMarkdownViewerBundleDirIndexNotFoundFormat = '마크다운 뷰어: BundleDir 에서 index.html 을 찾지 못해 패키지 리소스로 대체한다: %s';
  SMarkdownViewerReadyTimeoutFormat = '마크다운 뷰어: %d ms 안에 ready 가 오지 않았다 — 번들 로드나 페이지 스크립트가 실패했을 수 있다';
  SMarkdownViewerEngineTimeoutDetail = '화면 엔진이 제때 응답하지 않았습니다. 문서를 닫았다 다시 열어 보십시오. 되풀이되면 로그를 함께 알려 주십시오.';

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  System.NetEncoding,   { System.Internal.Base64 — 페이지가 보낸 그림 }
  System.Math,      { Max — 오류 화면의 자리 계산 }
  Winapi.Windows,   { RT_RCDATA · GetRValue }
  Vcl.Color,
  System.Json,
  System.JsonHelpers,
  System.Log,
  Vcl.Themes,
  System.Lang;
{$ENDREGION}

// 주의: 경로 없이 이름만 적는다 — build-packages 가 src 의 .res 를 DCU 폴더로 복사하므로 DCU 만 링크하는
//   앱도 찾는다. `..\res\` 처럼 소스 기준 상대경로를 적으면 앱마다 라이브러리 소스 트리를 -R 로 넣어야 했다.
{$R res\Vcl.MarkdownViewer.res}

const
  { 주의: <b>스킴이 https 가 아닌 것이 핵심이다.</b> https 로 서빙하면 가로채기 전에 호스트 이름
    해석을 먼저 기다려 <b>2초</b>를 문다(편집기 실측: https://local 2119ms · scres://local 199ms).
    값은 네이티브의 LOCAL_URL_PREFIX(dll\webview\src\WebViewContext.h)와 <b>짝</b>이다 —
    한쪽만 고치면 ERR_NAME_NOT_RESOLVED 로 페이지가 한 번도 뜨지 못한다.
    주의: 경로의 첫 조각은 <b>드라이브 문자 자리</b>다(LocalUrlToFilePath 가 「접두」/「드라이브」/「경로」
    로 푼다 — 주의: 중괄호 주석 안에서는 닫는 중괄호를 쓸 수 없어 홑낫표로 적는다).
    아카이브 조회는 그 접두를 떼고 상대경로로 맞추므로 어떤 글자를 써도 닿는다. }
  MDVIEW_ARCHIVE_URL = 'scres://local/z/index.html';

  { 개발용 폴더 번들을 매핑할 가상 호스트.
    주의: <c>.localhost</c> 여야 한다 — <c>.local</c> 은 mDNS, 단일 라벨은 LLMNR/NetBIOS 로 가서
    응답이 없는 2초 타임아웃을 다 채운 뒤에야 가로채기가 이긴다(편집기 실측: 2021ms 대 96ms).
    페이지는 멀쩡히 뜨므로 「원래 느린 것」으로 보여 원인을 찾기 어렵다. }
  MDVIEW_HOST = 'mdview.localhost';
  MDVIEW_URL = 'https://mdview.localhost/index.html';
  { 번들의 테마 변수를 웹뷰가 첫 칠 전에 심는 --sc-* 로 잇는다(TWebView.PageThemeCss). }
  MDVIEW_PAGE_THEME_CSS = '''
    :root{--md-bg:var(--sc-bg);--md-text:var(--sc-text);--md-border:var(--sc-border);--md-accent:var(--sc-accent);}
    ''';

  { 문서가 놓인 폴더를 붙이는 가상 호스트 — 본문의 <b>상대 경로 그림</b>을 보여 주려고 쓴다.
    주의: 번들 호스트와 <b>반드시 달라야 한다</b>: 같은 호스트에 두 폴더를 매핑할 수 없고, 섞으면
      문서 폴더의 파일이 번들 경로를 가릴 수도 있다.
    주의: <c>index.html</c> 의 CSP <c>img-src</c> 에 같은 이름이 적혀 있다 — 둘을 <b>함께</b>
      고쳐야 한다. 한쪽만 고치면 그림만 조용히 차단된다. }
  MDVIEW_ASSETS_HOST = 'mdassets.localhost';
  MDVIEW_ASSETS_BASE = 'https://mdassets.localhost/';

  MDVIEW_RESOURCE = 'MDVIEW_BUNDLE';

  { 주의: 덮개를 걷는 시간 상한. 편집기와 같은 값을 쓴다 — 두 벌로 두면 한쪽만 고쳐진다. }
  MDVIEW_COVER_TIMEOUT_MS = 8000;

{ 번들 아카이브의 뿌리 주소 — <c>MDVIEW_ARCHIVE_URL</c> 에서 파일 이름만 뗀 것이다.
  주의: 두 값을 따로 적지 않는다: 한쪽만 고치면 미리보기는 뜨는데 다른 페이지만 404 가 된다. }
function ArchiveRoot: string;
begin
  Result := MDVIEW_ARCHIVE_URL.Substring(0, MDVIEW_ARCHIVE_URL.LastIndexOf('/') + 1);
end;

function MdViewPageUrl(const APageFile: string): string;
begin
  Result := ArchiveRoot + APageFile;
end;

function MdViewBundleBytes: TBytes;
begin
  Result := nil;

  try
    var LStream := TResourceStream.Create(FindClassHInstance(TMarkdownViewer), MDVIEW_RESOURCE, RT_RCDATA);
    try
      SetLength(Result, LStream.Size);

      if LStream.Size > 0 then
      begin
        LStream.ReadBuffer(Result[0], LStream.Size);
      end;
    finally
      LStream.Free;
    end;
  except
    on E: Exception do
    begin
      { 리소스가 없으면 그 기능만 없는 것처럼 물러난다 — 부르는 쪽이 빈 배열을 보고 판단한다. }
      TLog.Instance.Warn(SRes(@SMarkdownViewerBundleReadFailedFormat, [E.Message]),
        'MarkdownViewer');

      Result := nil;
    end;
  end;
end;

{ 델파이 색을 CSS 색으로. <c>TColors.SysNone</c>(= clNone)이면 빈 문자열을 내어 페이지가
  <b>제 기본값</b>을 쓰게 한다 — 검정으로 떨어뜨리면 어두운 테마에서 글자가 사라진다. }
function ColorToHexColor(AColor: TColor): string;
begin
  if AColor = TColors.SysNone then
  begin
    Exit('');
  end;

  var LRGB := ColorToRGB(AColor);

  Result := Format('#%.2x%.2x%.2x', [GetRValue(LRGB), GetGValue(LRGB), GetBValue(LRGB)]);
end;

{ 한 줄 JSON 을 페이지로 보내고 <b>객체를 해제한다</b> — 모든 송신이 이 자리를 지난다.

  주의: <b>준비 전이면 버린다.</b> 큐에 쌓아 두지 않는 까닭: 준비되면 호스트가 상태(자산 기준·
    글꼴·목차·본문)를 <c>PushState</c> 로 <b>처음부터 다시</b> 보내므로, 쌓아 둔 것은 그때
    이미 낡은 값이다. 쌓아 두면 그 낡은 값이 새 값을 <b>덮는다</b>.

  주의: <b>메서드가 아니라 유닛 함수</b>인 까닭: 인자 형이 <c>TJsonObject</c> 라 메서드로 두면
    <c>System.Json</c> 을 <b>interface</b> uses 에 올려야 한다. 그러면 이 유닛을 쓰는 모든 곳이
    그것을 함께 들이고, <c>System.Value</c> 와 같이 쓰는 유닛에서 <c>IValue</c> 가 가려진다
    (C:\works\CLAUDE.md 의 실측). 구현부에만 두는 편이 값이 싸다. }
procedure PostJson(AWebView: TWebView; AMsg: TJsonObject; AReady: Boolean);
begin
  try
    if AReady and Assigned(AWebView) then
    begin
      AWebView.PostWebMessage(AMsg.ToJSON);
    end;
  finally
    AMsg.Free;
  end;
end;

{$REGION 'TMarkdownViewerCover'}

procedure TMarkdownViewerCover.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  D2D.Clear(Theme('bg'));

  if FTitle = '' then
  begin
    Exit;
  end;

  { 좁은 판에서도 읽히게 좌우를 넉넉히 비운다. }
  var LPad := MulDiv(32, CurrentPPI, 96);
  var LWidth := Max(MulDiv(160, CurrentPPI, 96), ClientWidth - LPad * 2);
  var LLeft := (ClientWidth - LWidth) div 2;

  D2D.SetFont('', 12, False, False);

  var LTitleH := Round(D2D.TextHeightForWidth(FTitle, LWidth) + D2D.TextHeight('가') * 0.4);

  D2D.SetFont('', 9, False, False);

  var LDetailH := 0;

  if FDetail <> '' then
  begin
    LDetailH := Round(D2D.TextHeightForWidth(FDetail, LWidth) + D2D.TextHeight('가') * 0.6);
  end;

  { 가운데에 놓는다 — 위에 붙이면 넓은 창에서 외따로 떠 보인다. }
  var LTop := Max(LPad, (ClientHeight - LTitleH - LDetailH) div 2);

  D2D.SetFont('', 12, False, False);
  D2D.DrawTextRect(Rect(LLeft, LTop, LLeft + LWidth, LTop + LTitleH), FTitle,
    taCenter, Theme('text'), 1.0, 0, False);

  if FDetail <> '' then
  begin
    D2D.SetFont('', 9, False, False);
    D2D.DrawTextRect(Rect(LLeft, LTop + LTitleH, LLeft + LWidth, LTop + LTitleH + LDetailH),
      FDetail, taCenter, Theme('text.secondary'), 1.0, 0, False);
  end;
end;

{$ENDREGION}

{$REGION 'TMarkdownViewer'}

constructor TMarkdownViewer.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  FAliveToken := TAsync.NewAliveToken;

  { 주의: 인쇄 기본값 — 배경 켬·여백 「정하지 않음」. 까닭은 그 레코드의 설명에. }
  FPrintSettings := TWebViewPrintSettings.Default;

  { 주의: 색 여섯의 기본은 <c>SysNone</c> 이다 — 「정하지 않음」이라는 뜻이고, 그때 페이지가
    <b>제 기본값</b>을 쓴다. 검정으로 두면 어두운 테마에서 코드가 사라진다. }
  FSyntaxAttributeColor := TColors.SysNone;
  FSyntaxCommentColor := TColors.SysNone;
  FSyntaxKeywordColor := TColors.SysNone;
  FSyntaxNameColor := TColors.SysNone;
  FSyntaxNumberColor := TColors.SysNone;
  FSyntaxStringColor := TColors.SysNone;
  FZoomPercent := 100;

  FWebView := TWebView.Create(Self);
  FWebView.Parent := Self;
  FWebView.Align := alClient;

  { 번들 기본값(글자 #1a1a1a 등)은 밝은 테마에 고정돼 있어 --md-* 를 --sc-* 로 잇는다.
    --sc-* 는 웹뷰의 문서 생성 스크립트가 넣는다(setTheme 은 더 이상 색을 보내지 않는다). }
  FWebView.PageThemeCss := MDVIEW_PAGE_THEME_CSS;

  FWebView.ShowBorder := FShowBorder;

  { 주의: <b>링크 위의 상태 띠를 끈다.</b> 크로미움은 링크에 마우스를 올리면 왼쪽 아래에 그
    주소를 띄우는데, 우리 페이지의 주소는 <c>scres://local/z/index.html#…</c> 다 —
    사용자에게 <b>뜻이 없고</b> 내부 구조를 드러낸다.
    주의: 브라우저에서는 「어디로 가는지 미리 보여 주는」 쓸모가 있지만, 여기서는 <b>링크를
      우리가 가로채</b> 호스트가 열지 웹뷰가 항해하지 않는다 — 그 주소는 갈 곳이 아니다. }
  FWebView.SetSetting(wvsStatusBar, False);
  FWebView.OnNavigationCompleted := HandleNavigationCompleted;
  FWebView.OnWebMessage := HandleWebMessage;
  FWebView.OnPrintDone := HandlePrintDone;
  FWebView.OnProcessFailed := HandleProcessFailed;
end;

destructor TMarkdownViewer.Destroy;
begin
  { 주의: <b>가장 먼저 내린다.</b> 늦게 도착하는 비동기 콜백이 이 값만 보고 물러난다.
    주의: <b>여기서 페이지를 기다리지 않는다.</b> 동기 스크립트 호출을 소멸 경로에 두는 순간
    「닫히지 않는다」가 되돌아온다 — 이 컨트롤이 존재하는 이유가 바로 그것이다. }
  FAliveToken.Alive := False;

  { 주의: 소유자 체인이 FWebView 를 대신 해제하기 전에 콜백부터 끊는다 — 파괴 도중 자식이
    신호를 한 번 더 쏘는 사고를 막는다(전역 CLAUDE.md 의 이벤트 함정). }
  if Assigned(FWebView) then
  begin
    FWebView.OnNavigationCompleted := nil;
    FWebView.OnWebMessage := nil;
    FWebView.OnPrintDone := nil;
    FWebView.OnProcessFailed := nil;
  end;

  inherited;
end;

procedure TMarkdownViewer.CreateWnd;
begin
  inherited;

  if csDesigning in ComponentState then
  begin
    Exit;
  end;

  // 부모가 바뀌어도 웹뷰가 페이지를 들고 있다가 다시 붙으므로 다시 싣지 않는다 — 싣으면 두 번 로드된다.
  if FInitialized then
  begin
    Exit;
  end;

  FInitialized := True;

  { 주의: IsRuntimeInstalled 는 lumiwebview.dll 이 없어도 예외 없이 False 를 돌려준다 —
    따로 try..except 로 감쌀 필요가 없다. }
  if not TWebView.IsRuntimeInstalled then
  begin
    FNoRuntime := True;

    TLog.Instance.Warn(SRes(@SMarkdownViewerNoWebView2Runtime), 'MarkdownViewer');

    Exit;
  end;

  LoadBundle;
end;

procedure TMarkdownViewer.DoDocumentLoaded;
begin
  if Assigned(FOnDocumentLoaded) then
  begin
    FOnDocumentLoaded(Self);
  end;
end;

procedure TMarkdownViewer.DoLinkClick(const AHref, AKind: string; ACtrl: Boolean);
begin
  if Assigned(FOnLinkClick) then
  begin
    FOnLinkClick(Self, AHref, AKind, ACtrl);
  end;
end;

procedure TMarkdownViewer.DoLinkHover(const AHref, AKind: string; const AScreenPos: TPoint);
begin
  if Assigned(FOnLinkHover) then
  begin
    FOnLinkHover(Self, AHref, AKind, AScreenPos);
  end;
end;

procedure TMarkdownViewer.DoNotice(const AText: string);
begin
  if Assigned(FOnNotice) then
  begin
    FOnNotice(Self, AText);

    Exit;
  end;

  { 알릴 곳이 없어도 <b>어딘가에는 남긴다</b> — 조용히 사라지면 무엇이 일어났는지 알 길이 없다. }
  TLog.Instance.Info(AText, 'MarkdownViewer');
end;

procedure TMarkdownViewer.DoReady;
begin
  { 주의: <b>성공도 남긴다.</b> 실패만 찍어 두면 「실패 기록이 없다」가 <b>잘 됐다</b>인지
    <b>여기까지 오지도 못했다</b>인지 가르지 못한다(미리보기가 빈 채인데 로그도
    비어 있는 경우). 한 줄이 그 갈림을 없앤다. }
  TLog.Instance.Debug(SRes(@SMarkdownViewerPageReady), 'MarkdownViewer');

  if Assigned(FOnReady) then
  begin
    FOnReady(Self);
  end;
end;

procedure TMarkdownViewer.HandleNavigationCompleted(ASender: TObject; ASuccess: Boolean;
  AStatusCode: Integer);
begin
  if ASuccess then
  begin
    TLog.Instance.Debug(SRes(@SMarkdownViewerBundleProbeSucceeded), 'MarkdownViewer');

    Exit;
  end;

  { 주의: 탐색이 실패하면 <c>ready</c> 가 영영 오지 않는다 — 그 사실을 남긴다. 화면에는 빈 판이
    보일 뿐이라 로그가 없으면 「왜 아무것도 안 나오는지」를 알 길이 없다. }
  TLog.Instance.Error(SRes(@SMarkdownViewerBundleProbeFailedFormat, [AStatusCode]), 'MarkdownViewer');
end;

procedure TMarkdownViewer.HandleWebMessage(ASender: TObject; const AJson: string);
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  var LObj := TJsonHelper.TryParseObj(AJson);

  if not Assigned(LObj) then
  begin
    TLog.Instance.Warn(SRes(@SMarkdownViewerMessageParseFailedIgnored), 'MarkdownViewer');

    Exit;
  end;

  { 주의: <b>앱이 던진 예외가 여기서 밖으로 나가면 안 된다.</b> 이 메서드는 <b>WebView2 의
    콜백 스택 위</b>에서 돈다 — 그 위로 예외를 올리면 크로미움의 메시지 통로가 그 자리에서
    끊기고, 그러면 페이지는 멀쩡히 그리는데 <b>호스트가 아무것도 듣지 못한다</b>. 화면에는
    「미리보기가 멈췄다」로 보이고 로그에는 한 줄도 남지 않는다.
    주의: <b>우리 코드만의 문제가 아니다</b>: <c>openLink</c>·<c>dropFiles</c>·<c>rendered</c> 는
      전부 <b>앱의 이벤트 핸들러</b>를 부른다. 그쪽에서 무엇이 터질지 이 컨트롤은 모른다.
    주의: 삼키지 않는다 — 로그에 남긴다. 여기서 다시 던지면 통로가 끊기므로 <b>여기서 멈춘다</b>. }
  try
   try
    var LType := LObj.Str('type');

    if LType = 'ready' then
    begin
      FReady := True;

      { 페이지가 새로 섰다 — 들고 있던 것을 <b>전부</b> 다시 민다. }
      PushState;
      DoReady;

      Exit;
    end;

    { 주의: <b>그리지 못한 그림은 로그로 남긴다.</b> 화면에는 깨진 아이콘 하나뿐이라 주소가
      틀린 것인지·파일이 없는 것인지·기준 폴더가 안 잡힌 것인지 <b>가릴 길이 없다</b>.
      여기 남은 주소 한 줄이면 곧바로 갈린다. }
    if LType = 'imageFailed' then
    begin
      TLog.Instance.Warn(SRes(@SMarkdownViewerDrawImageFailedFormat, [LObj.Str('src'), FDocumentFolder]), 'MarkdownViewer');

      Exit;
    end;

    if LType = 'rendered' then
    begin
      { 주의: <b>늦게 온 응답은 버린다</b>(설계 §2 규칙 ②). 렌더는 비동기(mermaid 청크)라
        옛 판이 새 판보다 늦게 끝날 수 있고, 그대로 받으면 <b>목차가 한 박자 옛 문서를
        가리킨다</b>. 페이지 쪽에도 같은 규칙이 있지만 <b>양쪽에 둔다</b> — 한쪽만 두면
        반대 방향 경합이 남는다. }
      if LObj.Int('revision', -1) <> FRevision then
      begin
        Exit;
      end;

      { 주의: <b>실패한 까닭을 버리지 않는다.</b> 페이지는 렌더가 터지면 <c>rendered</c> 에
        <c>error</c> 를 실어 보낸다(그쪽 <c>catch</c> 가 「조용히 죽지 않는다」고 적어 두었다).
        <b>여기서 읽지 않으면</b> 호스트는 「잘 그렸다」로 넘어가고, 화면은 비어 있고, 로그에도
        한 줄이 없어 <b>무엇이 잘못됐는지 알 길이 없다</b>.
        주의: 페이지가 절반, 호스트가 절반인 배선은 한쪽만 이어 두면 <b>이은 쪽의 수고가 통째로
          사라진다</b> — 테마 배선 다섯 가닥과 같은 모양이다. }
      var LError := LObj.Str('error');

      if LError <> '' then
      begin
        TLog.Instance.Error(SRes(@SMarkdownViewerPageRenderFailedFormat, [LError]),
          'MarkdownViewer');

        DoNotice(SRes(@SMarkdownViewerRenderFailedNoticeFormat, [LError]));

        { 화면에도 남긴다 — 상태줄 한 줄은 지나가고, 사용자는 <b>빈 판</b>을 보게 된다. }
        ShowCoverError(SRes(@SMarkdownViewerDocumentRenderFailed), LError);
      end;

      var LList := LObj.PathArr('headings');

      { 주의: <b>성공도 적는다</b>. <c>error</c> 가 있을 때만 적으면, 「미리보기가 안 보인다」의
        절반인 <b>그리기가 아예 끝나지 않은</b> 경우에 로그에는 <c>ready</c> 까지만 남아
        <b>페이지가 죽은 것인지 보낼 글이 없던 것인지</b> 가릴 수 없다. 제목 0 · 글자 0 도 뜻이 있는 값이다. }
      var LHeadCount := 0;

      if Assigned(LList) then
      begin
        LHeadCount := LList.Count;
      end;

      TLog.Instance.Debug(SRes(@SMarkdownViewerRenderDoneFormat, [FRevision, LHeadCount, Length(FMarkdown)]), 'MarkdownViewer');

      if Assigned(LList) then
      begin
        SetLength(FHeadings, LList.Count);

        for var I := 0 to LList.Count - 1 do
        begin
          var LItem := LList.O[I];

          FHeadings[I].Level := LItem.Int('level', 1);
          FHeadings[I].Text := LItem.Str('text');
          FHeadings[I].Line := LItem.Int('line', 0);
          FHeadings[I].Id := LItem.Str('id');
        end;
      end
      else
      begin
        SetLength(FHeadings, 0);
      end;

      DoDocumentLoaded;

      Exit;
    end;

    if LType = 'openLink' then
    begin
      DoLinkClick(LObj.Str('href'), LObj.Str('kind'),
        LObj.Bool('ctrl', False));

      Exit;
    end;

    if LType = 'linkHover' then
    begin
      // 주의: 페이지는 웹뷰 안의 장치 픽셀로 보낸다 — 웹뷰가 이 컨트롤의 클라이언트를 채우므로 그대로 옮긴다.
      var LAt := ClientToScreen(Point(LObj.Int('x', 0), LObj.Int('y', 0)));
      DoLinkHover(LObj.Str('href'), LObj.Str('kind'), LAt);

      Exit;
    end;

    if LType = 'viewPlace' then
    begin
      { 지금 보이는 자리. 미리보기 → 소스로 넘어갈 때 이 값으로 맞춘다. }
      FActivePlaceRatio := LObj.Float('ratio', 0);
      FActiveHeadingText := LObj.Str('headingText');
      FActiveHeadingLevel := LObj.Int('headingLevel', 0);
      FActiveHeadingOrdinal := LObj.Int('headingOrdinal', 0);
      FHasSelection := LObj.Bool('hasSelection', False);

      Exit;
    end;

    if LType = 'findResult' then
    begin
      if Assigned(FOnFindResult) then
      begin
        FOnFindResult(Self, LObj.Int('matchCount', 0),
          LObj.Int('currentIndex', 0));
      end;

      Exit;
    end;

    if LType = 'contextMenu' then
    begin
      FHasSelection := LObj.Bool('hasSelection', False);

      if Assigned(FOnContextMenu) then
      begin
        FOnContextMenu(Self);
      end;

      Exit;
    end;

    if LType = 'copyText' then
    begin
      { 주의: 클립보드에 넣는 것은 <b>호스트</b>다 — 페이지에는 그 권한이 없다. }
      if Assigned(FOnCopyText) then
      begin
        FOnCopyText(Self, LObj.Str('text'));
      end;

      Exit;
    end;

    if LType = 'copyImage' then
    begin
      if Assigned(FOnCopyImage) then
      begin
        var LPng := LObj.Str('png');

        try
          FOnCopyImage(Self, TNetEncoding.Base64.DecodeStringToBytes(LPng));
        except
          on E: Exception do
          begin
            { 주의: 삼키지 않고 남긴다 — 그림이 조용히 안 붙으면 「복사가 안 된다」로만 겪힌다. }
            TLog.Instance.Warn(SRes(@SMarkdownViewerImageBase64DecodeFailedFormat, [E.ClassName, E.Message]), 'MarkdownViewer');
          end;
        end;
      end;

      Exit;
    end;

    if LType = 'exportedHtml' then
    begin
      if Assigned(FOnExportHtml) then
      begin
        var LFormat := mdefFile;
        var LFlavor := LObj.Str('flavor');

        if LFlavor = 'naver' then
        begin
          LFormat := mdefNaver;
        end
        else
        if LFlavor = 'doc' then
        begin
          LFormat := mdefDoc;
        end;

        FOnExportHtml(Self, LFormat, LObj.Str('html'),
          LObj.Int('imageCount', 0));
      end;

      Exit;
    end;

    if LType = 'outlineClosed' then
    begin
      { 사용자가 판을 닫았다 — 우리 값도 따라 내려야 다음 토글이 맞는다. }
      FOutlineVisible := False;

      if Assigned(FOnOutlineClosed) then
      begin
        FOnOutlineClosed(Self);
      end;

      Exit;
    end;

    if LType = 'blockPositions' then
    begin
      { 주의: 꺼진 뒤에 늦게 도착한 것은 버린다 — 끈 앱이 받을 까닭이 없다. }
      if not FReportBlockPositions or not Assigned(FOnBlockPositions) then
      begin
        Exit;
      end;

      var LBlocks: TMdBlockPositions := nil;
      var LList := LObj.PathArr('blocks');

      if Assigned(LList) then
      begin
        SetLength(LBlocks, LList.Count);

        { 주의: 페이지는 <b>웹뷰 안</b>의 좌표를 준다 — 테두리를 켜면 웹뷰가 그만큼 안쪽에 서므로 이 컨트롤의 좌표로 옮긴다. }
        for var I := 0 to LList.Count - 1 do
        begin
          var LItem := LList.A[I];

          LBlocks[I].Line := LItem.I[0];
          LBlocks[I].LineEnd := LItem.I[1];
          LBlocks[I].Top := LItem.I[2] + FWebView.Top;
          LBlocks[I].Bottom := LItem.I[3] + FWebView.Top;
        end;
      end;

      FOnBlockPositions(Self, LBlocks);

      Exit;
    end;

    if LType = 'editBlock' then
    begin
      if Assigned(FOnEditBlock) then
      begin
        FOnEditBlock(Self, LObj.Int('line', -1), LObj.Str('source'));
      end;

      Exit;
    end;

    if LType = 'notice' then
    begin
      DoNotice(LObj.Str('text'));

      Exit;
    end;

    { 주의: 모르는 갈래는 <b>조용히 버린다</b> — 페이지가 호스트보다 앞서 나갈 수 있고(개발 중
      번들을 갈아 끼울 때), 그때마다 경고를 쏟으면 로그가 못 쓰게 된다. }
   except
     on E: Exception do
     begin
       TLog.Instance.Error(SRes(@SMarkdownViewerMessageHandlerExceptionFormat, [E.ClassName, E.Message]), 'MarkdownViewer');
     end;
   end;
  finally
    LObj.Free;
  end;
end;

procedure TMarkdownViewer.LoadBundle;
begin
  // 다시 싣는 것이니 지난번 오류 화면은 걷는다 — 남으면 새 페이지를 가린다.
  HideCover;
  ArmReadyWatchdog;

  { 새 탐색이니 페이지의 ready 핸드셰이크를 다시 기다린다. FMarkdown 은 건드리지 않는다 —
    ready 가 오면 HandleWebMessage 가 그 값을 다시 밀어 넣는다. }
  FReady := False;
  SetLength(FHeadings, 0);

  var LUrl := MDVIEW_ARCHIVE_URL;

  if FBundleDir <> '' then
  begin
    var LIndexPath := TPath.Combine(FBundleDir, 'index.html');

    if TFile.Exists(LIndexPath) then
    begin
      FWebView.AddVirtualHost(MDVIEW_HOST, FBundleDir);
      LUrl := MDVIEW_URL;
    end
    else
    begin
      { 주의: 조용히 리소스로 떨어지지 않는다 — 오타를 냈을 때 「왜 옛 번들이 뜨는지」 알 길이 없다. }
      TLog.Instance.Warn(SRes(@SMarkdownViewerBundleDirIndexNotFoundFormat, [LIndexPath]), 'MarkdownViewer');
    end;
  end;

  if LUrl = MDVIEW_ARCHIVE_URL then
  begin
    try
      var LStream := TResourceStream.Create(FindClassHInstance(TMarkdownViewer), MDVIEW_RESOURCE, RT_RCDATA);
      try
        var LBytes: TBytes;
        SetLength(LBytes, LStream.Size);

        if LStream.Size > 0 then
        begin
          LStream.ReadBuffer(LBytes[0], LStream.Size);
        end;

        { 주의: <b>번들이 실제로 실렸는지를 남긴다.</b> 여기서 크기가 0 이면 리소스가 안 박힌
          것이고, 크기는 멀쩡한데 뒤이어 「탐색 성공」이 없으면 <b>네이티브가 아카이브를
          못 푼 것</b>이다 — 그쪽은 실패해도 조용히 버리므로(ZipArchive.OpenMemory 가
          false 면 m_archive 를 reset 한다) 이 두 줄 사이가 유일한 갈림이다.
          주의: 뷰어가 <b>탭마다</b> 만들어지므로 이 줄의 <b>개수</b>가 곧 웹뷰 수다 — 뒤쪽
            탭부터 실패하는 모양이면 자원 고갈이 드러난다. }
        TLog.Instance.Debug(SRes(@SMarkdownViewerBundleLoadBytesFormat, [LStream.Size]), 'MarkdownViewer');

        { DLL 이 버퍼를 내부 복사하므로 곧바로 해제해도 된다(Vcl.Edge.SetArchiveMemory 설명). }
        FWebView.SetArchiveMemory(LBytes);
      finally
        LStream.Free;
      end;
    except
      on E: Exception do
      begin
        TLog.Instance.Error(SRes(@SMarkdownViewerBundleResourceReadFailedFormat, [E.ClassName, E.Message]), 'MarkdownViewer');

        { 주의: 여기서 그냥 나가면 <b>덮개만 남은 빈 판</b>이 되고, 8초 뒤 상한이 걷으면 그 밑에서
          크로미움 오류 페이지가 나온다. 우리 화면으로 말한다. }
        ShowCoverError(SRes(@SMarkdownViewerEngineReadFailed),
          SRes(@SMarkdownViewerReinstallHint));

        Exit;
      end;
    end;
  end;

  FWebView.Navigate(LUrl);
end;
function TMarkdownViewer.CopyToClipboard: Boolean;
begin
  Result := FReady;

  if not Result then
  begin
    Exit;
  end;

  var LMsg := TJsonObject.Create;
  LMsg.S['type'] := 'copySelection';
  PostJson(FWebView, LMsg, FReady);
end;

function TMarkdownViewer.ExportHtml(AFormat: TMdExportFormat): Boolean;
begin
  Result := FReady;

  if not Result then
  begin
    Exit;
  end;

  var LMsg := TJsonObject.Create;
  LMsg.S['type'] := 'exportHtml';

  case AFormat of
    mdefNaver:
    begin
      LMsg.S['flavor'] := 'naver';
    end;

    mdefDoc:
    begin
      LMsg.S['flavor'] := 'doc';
    end;
  else
    LMsg.S['flavor'] := 'file';
  end;

  PostJson(FWebView, LMsg, FReady);
end;

function TMarkdownViewer.Find(const AText: string; ABackward, AMatchCase: Boolean): Boolean;
begin
  Result := FReady;

  if not Result then
  begin
    Exit;
  end;

  var LMsg := TJsonObject.Create;
  LMsg.S['type'] := 'find';
  LMsg.S['text'] := AText;
  LMsg.B['matchCase'] := AMatchCase;

  { -1 = 이전 · 1 = 다음. 글자가 바뀌었을 때는 호스트가 같은 글자로 다시 부르므로
    페이지가 「제자리에서 다시 세기」를 스스로 판단한다. }
  if ABackward then
  begin
    LMsg.I['step'] := -1;
  end
  else
  begin
    LMsg.I['step'] := 1;
  end;

  PostJson(FWebView, LMsg, FReady);
end;

procedure TMarkdownViewer.FindClear;
begin
  var LMsg := TJsonObject.Create;
  LMsg.S['type'] := 'findClear';
  PostJson(FWebView, LMsg, FReady);
end;

function TMarkdownViewer.GetAcceptHostFileDrop: Boolean;
begin
  Result := FWebView.AllowExternalDrop;
end;

function TMarkdownViewer.GetOnAcceleratorKey: TWebViewAccelKeyEvent;
begin
  Result := FWebView.OnAcceleratorKey;
end;

function TMarkdownViewer.GetOnExternalFileDrop: TWebViewFilesEvent;
begin
  Result := FWebView.OnExternalFileDrop;
end;

{ 문서 폴더를 가상 호스트에 매핑하고 그 기준을 페이지에 알린다.
  주의: <b>웹에서 온 문서가 우선</b>이다 — DocumentBaseUrl 이 서 있으면 문서 자체가 원격에 있고,
    그때 상대 경로는 그 서버를 가리킨다. 로컬 폴더 매핑을 함께 걸 이유가 없다. }
procedure TMarkdownViewer.PostAssetsBase;
begin
  var LBase := FDocumentBaseUrl;

  if (LBase = '') and (FDocumentFolder <> '') then
  begin
    { 주의: 같은 호스트 이름으로 다시 부르면 매핑이 «교체»된다 — 문서를 바꿀 때마다 불러도 된다. }
    FWebView.AddVirtualHost(MDVIEW_ASSETS_HOST, FDocumentFolder);
    LBase := MDVIEW_ASSETS_BASE;
  end;

  { 그림이 안 보일 때 <b>가장 먼저 봐야 할 두 값</b>이다 — 기준이 비어 있으면 상대 경로
    그림은 번들 쪽을 가리켜 전부 깨진다. }
  TLog.Instance.Debug(SRes(@SMarkdownViewerImageBaseFormat, [FDocumentFolder, LBase]), 'MarkdownViewer');

  var LMsg := TJsonObject.Create;
  LMsg.S['type'] := 'setAssetsBase';
  LMsg.S['base'] := LBase;
  PostJson(FWebView, LMsg, FReady);
end;

procedure TMarkdownViewer.PostBlockEdit;
begin
  var LMsg := TJsonObject.Create;
  LMsg.S['type'] := 'setBlockEdit';
  LMsg.B['enabled'] := FBlockEditButtons;
  PostJson(FWebView, LMsg, FReady);
end;

procedure TMarkdownViewer.PostBlockReport;
begin
  var LMsg := TJsonObject.Create;
  LMsg.S['type'] := 'setBlockReport';
  LMsg.B['enabled'] := FReportBlockPositions;
  PostJson(FWebView, LMsg, FReady);
end;

procedure TMarkdownViewer.PostOutlineVisible;
begin
  var LMsg := TJsonObject.Create;
  LMsg.S['type'] := 'setOutline';
  LMsg.B['visible'] := FOutlineVisible;
  PostJson(FWebView, LMsg, FReady);
end;

procedure TMarkdownViewer.ArmReadyWatchdog;
begin
  if (csDesigning in ComponentState) or (csDestroying in ComponentState) then
  begin
    Exit;
  end;

  Inc(FCoverSeq);

  var LSeq := FCoverSeq;
  var LToken := FAliveToken;

  { 주의: <b>시간 상한을 둔다.</b> <c>ready</c> 가 끝내 오지 않으면(번들 로드 실패·페이지 스크립트
    오류) 빈 판만 보이는 앱이 된다 — 그것이 결함을 가리는 가장 나쁜 모양이다. }
  TAsync.Delay(MDVIEW_COVER_TIMEOUT_MS,
    procedure
    begin
      { 주의: Self 를 만지기 전에 생존부터 본다 — 이 예약은 취소할 수 없다. }
      if not LToken.Alive then
      begin
        Exit;
      end;

      { 그 사이 ready 가 왔거나 다시 로드했으면 이 예약은 남의 세대 것이다. }
      if LSeq <> FCoverSeq then
      begin
        Exit;
      end;

      TLog.Instance.Warn(SRes(@SMarkdownViewerReadyTimeoutFormat, [MDVIEW_COVER_TIMEOUT_MS]),
        'MarkdownViewer');

      { 주의: 걷지 않고 우리 화면으로 말한다 — 웹뷰를 드러내면 크로미움 오류 페이지가 우리 내부
        주소(scres://…)를 그대로 보여 준다. }
      ShowCoverError(SRes(@SMarkdownViewerPreviewLaunchFailed),
        SRes(@SMarkdownViewerEngineTimeoutDetail));
    end);
end;

procedure TMarkdownViewer.ShowCoverError(const ATitle, ADetail: string);
begin
  if (csDesigning in ComponentState) or (csDestroying in ComponentState) then
  begin
    Exit;
  end;

  if not Assigned(FCover) then
  begin
    var LCover := TMarkdownViewerCover.Create(Self);

    // Parent 를 가장 먼저 — 그 뒤 설정들이 창 핸들을 요구한다.
    LCover.Parent := Self;
    LCover.Align := alClient;

    FCover := LCover;
  end;

  // 세대를 올려 둔다 — 대기 중인 감시가 이 화면을 되풀이해 세우지 않게.
  Inc(FCoverSeq);

  FCover.Title := ATitle;
  FCover.Detail := ADetail;
  FCover.Visible := True;

  // VCL 이 모든 창 컨트롤에 WS_CLIPSIBLINGS 를 주므로 위로 올려 두면 웹뷰가 이 자리를 침범하지 못한다.
  FCover.BringToFront;
  FCover.Invalidate;
end;

procedure TMarkdownViewer.HideCover;
begin
  // 먼저 세대를 올린다 — 예약해 둔 감시가 자기 세대가 아님을 보고 물러난다.
  Inc(FCoverSeq);

  if Assigned(FCover) then
  begin
    FCover.Visible := False;
  end;
end;

procedure TMarkdownViewer.PostTypography;
begin
  var LMsg := TJsonObject.Create;
  LMsg.S['type'] := 'setTypography';
  LMsg.S['bodyFont'] := FBodyFontName;
  LMsg.I['bodySize'] := FBodyFontSize;
  LMsg.I['pageWidthMm'] := FPageWidthMm;

  { 주의: <c>zoomPercent</c> 를 싣지 않는다 — 확대는 <b>웹뷰의 네이티브 ZoomFactor</b> 가 한다
    (<c>SetZoomPercent</c> 참조). 페이지에는 이 값을 <b>읽는 규칙이 없다</b>. }

  var LSyntax := LMsg.O['syntax'];
  LSyntax.S['keyword'] := ColorToHexColor(FSyntaxKeywordColor);
  LSyntax.S['string'] := ColorToHexColor(FSyntaxStringColor);
  LSyntax.S['number'] := ColorToHexColor(FSyntaxNumberColor);
  LSyntax.S['comment'] := ColorToHexColor(FSyntaxCommentColor);
  LSyntax.S['name'] := ColorToHexColor(FSyntaxNameColor);
  LSyntax.S['attribute'] := ColorToHexColor(FSyntaxAttributeColor);

  // 주의: 색 없음은 싣지 않는다 — 빠진 갈래는 페이지가 변수를 지워 style.css 의 기본값이 이긴다.
  var LMarkup := LMsg.O['markup'];

  for var I := 0 to System.Math.Min(High(FMarkupKinds), High(FMarkupColors)) do
  begin
    if (FMarkupColors[I] <> clNone) and (FMarkupColors[I] <> TColors.SysNone) then
    begin
      LMarkup.S[FMarkupKinds[I]] := ColorToHexColor(FMarkupColors[I]);
    end;
  end;

  PostJson(FWebView, LMsg, FReady);
end;

procedure TMarkdownViewer.SetMarkupColors(const AKinds: TArray<string>; const AColors: TArray<TColor>);
begin
  FMarkupKinds := Copy(AKinds);
  FMarkupColors := Copy(AColors);
  PostTypography;
end;

procedure TMarkdownViewer.ScrollToLine(ALine: Integer);
begin
  var LMsg := TJsonObject.Create;
  LMsg.S['type'] := 'scrollToLine';
  LMsg.I['line'] := ALine;
  PostJson(FWebView, LMsg, FReady);
end;

procedure TMarkdownViewer.ScrollToPlace(const AHeadingText: string;
  AHeadingLevel, AHeadingOrdinal: Integer; ARatio: Double);
begin
  var LMsg := TJsonObject.Create;
  LMsg.S['type'] := 'scrollToPlace';
  LMsg.S['headingText'] := AHeadingText;
  LMsg.I['headingLevel'] := AHeadingLevel;
  LMsg.I['headingOrdinal'] := AHeadingOrdinal;
  LMsg.F['ratio'] := ARatio;
  PostJson(FWebView, LMsg, FReady);
end;

procedure TMarkdownViewer.SelectAll;
begin
  var LMsg := TJsonObject.Create;
  LMsg.S['type'] := 'selectAll';
  PostJson(FWebView, LMsg, FReady);
end;

procedure TMarkdownViewer.SetAcceptHostFileDrop(AValue: Boolean);
begin
  FWebView.AllowExternalDrop := AValue;
end;

procedure TMarkdownViewer.SetReportBlockPositions(AValue: Boolean);
begin
  if FReportBlockPositions = AValue then
  begin
    Exit;
  end;

  FReportBlockPositions := AValue;
  { 주의: 페이지가 아직 서지 않았으면 보내지 않는다(PostJson) — ready 때 PushState 가 이 값을 다시 민다. }
  PostBlockReport;
end;

procedure TMarkdownViewer.SetBlockEditButtons(AValue: Boolean);
begin
  if FBlockEditButtons = AValue then
  begin
    Exit;
  end;

  FBlockEditButtons := AValue;
  PostBlockEdit;
  { 주의: 이미 그려진 문서에는 단추가 없다 — 다시 그려야 붙는다. }
  PostRender;
end;

procedure TMarkdownViewer.SetBodyFontName(const AValue: string);
begin
  if FBodyFontName = AValue then
  begin
    Exit;
  end;

  FBodyFontName := AValue;
  PostTypography;
end;

procedure TMarkdownViewer.SetBodyFontSize(AValue: Integer);
begin
  if FBodyFontSize = AValue then
  begin
    Exit;
  end;

  FBodyFontSize := AValue;
  PostTypography;
end;

procedure TMarkdownViewer.SetPageWidthMm(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FPageWidthMm = AValue then
  begin
    Exit;
  end;

  FPageWidthMm := AValue;
  PostTypography;
end;

procedure TMarkdownViewer.SetDocumentBaseUrl(const AValue: string);
begin
  if FDocumentBaseUrl = AValue then
  begin
    Exit;
  end;

  FDocumentBaseUrl := AValue;
  PostAssetsBase;
end;

procedure TMarkdownViewer.SetDocumentFolder(const AValue: string);
begin
  if FDocumentFolder = AValue then
  begin
    Exit;
  end;

  FDocumentFolder := AValue;
  PostAssetsBase;
end;

procedure TMarkdownViewer.SetOnAcceleratorKey(AValue: TWebViewAccelKeyEvent);
begin
  FWebView.OnAcceleratorKey := AValue;
end;

procedure TMarkdownViewer.SetOnExternalFileDrop(AValue: TWebViewFilesEvent);
begin
  FWebView.OnExternalFileDrop := AValue;
end;

procedure TMarkdownViewer.SetOutlineVisible(AValue: Boolean);
begin
  if FOutlineVisible = AValue then
  begin
    Exit;
  end;

  FOutlineVisible := AValue;
  PostOutlineVisible;
end;

procedure TMarkdownViewer.SetSyntaxAttributeColor(AValue: TColor);
begin
  SetSyntaxColor(FSyntaxAttributeColor, AValue);
end;

procedure TMarkdownViewer.SetSyntaxColor(var AField: TColor; AValue: TColor);
begin
  if AField = AValue then
  begin
    Exit;
  end;

  AField := AValue;
  PostTypography;
end;

procedure TMarkdownViewer.SetSyntaxCommentColor(AValue: TColor);
begin
  SetSyntaxColor(FSyntaxCommentColor, AValue);
end;

procedure TMarkdownViewer.SetSyntaxKeywordColor(AValue: TColor);
begin
  SetSyntaxColor(FSyntaxKeywordColor, AValue);
end;

procedure TMarkdownViewer.SetSyntaxNameColor(AValue: TColor);
begin
  SetSyntaxColor(FSyntaxNameColor, AValue);
end;

procedure TMarkdownViewer.SetSyntaxNumberColor(AValue: TColor);
begin
  SetSyntaxColor(FSyntaxNumberColor, AValue);
end;

procedure TMarkdownViewer.SetSyntaxStringColor(AValue: TColor);
begin
  SetSyntaxColor(FSyntaxStringColor, AValue);
end;

procedure TMarkdownViewer.SetZoomPercent(AValue: Integer);
begin
  { 주의: 0 이나 음수는 받지 않는다 — 0 을 그대로 ZoomFactor 로 넘기면 화면이 사라진다. }
  if AValue < 10 then
  begin
    AValue := 10;
  end;

  if FZoomPercent = AValue then
  begin
    Exit;
  end;

  FZoomPercent := AValue;

  { 주의: <b>웹뷰의 네이티브 확대를 쓴다.</b> 이 값을 <c>setTypography</c> 로 페이지에 보내도
    <b>페이지에 읽는 규칙이 없어</b> 확대가 듣지 않는다.
    주의: CSS 로 흉내 내지 않는 까닭: <c>em</c> 기반 여백은 글자 크기를 키우면 따라오지만
    <b>그림은 제 크기로 남는다</b>. 네이티브 확대는 그림·표 선 두께까지 함께 키운다. }
  if Assigned(FWebView) then
  begin
    FWebView.ZoomFactor := FZoomPercent / 100;
  end;
end;

function TMarkdownViewer.Print(AShowDialog: Boolean): Boolean;
begin
  Result := False;

  if not FReady then
  begin
    Exit;
  end;

  { 주의: <b>네이티브 인쇄를 먼저 쓴다.</b> 페이지의 <c>window.print()</c> 와 같은 미리보기가 뜨지만
    이쪽은 <b>설정을 줄 수 있고 결과도 돌아온다</b>(대화상자 없는 인쇄). }
  Result := FWebView.Print(FPrintSettings, AShowDialog);

  if Result then
  begin
    Exit;
  end;

  { 주의: <b>물러설 길을 둔다.</b> <c>WebView_Print</c> 는 <c>ICoreWebView2_16</c> 이 있어야 하고,
    오래된 WebView2 런타임에는 없다. 그때는 페이지에 시켜서라도 <b>인쇄는 되게</b> 한다 —
    설정은 못 주지만 아무 일도 일어나지 않는 것보다 낫다. }
  var LMsg := TJsonObject.Create;
  LMsg.S['type'] := 'print';
  PostJson(FWebView, LMsg, FReady);
  Result := True;
end;

function TMarkdownViewer.PrintToPdf(const AFileName: string): Boolean;
begin
  Result := FReady and FWebView.PrintToPdfAsync(AFileName, FPrintSettings);
end;

procedure TMarkdownViewer.HandleProcessFailed(ASender: TObject; AKind: Integer);
begin
  { 주의: <b>죽은 채로 두지 않는다.</b> 프로세스가 죽으면 네이티브 창이 사라지고 그 자리에
    <c>TWebView</c> 자리표가 드러난다 — 쓰는 사람에게는 「미리보기가 안 된다」로만 보인다.
    주의: <b>큰 문서에서 잘 난다</b>: 렌더러가 메모리를 다 쓰면 그 프로세스만 죽는다.
    주의: <b>페이지가 죽었으므로 우리가 아는 것도 함께 버린다</b> — <c>Ready</c> 를 내려야 그 뒤에
      오는 명령들이 <b>아무도 듣지 않는 자리</b>로 나가지 않는다. }
  FReady := False;

  { 주의: <b>브라우저 프로세스(0)가 죽은 것은 이 자리에서 되살릴 수 없다</b> — 환경을 통째로 다시
    만들어야 한다. 그때는 알리기만 하고 물러난다(다시 살리려면 컨트롤을 다시 만들어야 한다). }
  if AKind = 0 then
  begin
    DoNotice(SRes(@SMarkdownViewerEngineCrashedReopenHint));

    Exit;
  end;

  { 주의: 렌더러가 죽은 것은 <b>되살릴 수 있다</b>. 다시 읽으면 <c>ready</c> 가 오고, 그때
    <c>PushState</c> 가 들고 있던 본문을 다시 민다 — 사용자가 할 일이 없다. }
  DoNotice(SRes(@SMarkdownViewerReloadingAfterCrash));
  Reload;
end;

procedure TMarkdownViewer.HandlePrintDone(ASender: TObject; ASuccess: Boolean);
begin
  if Assigned(FOnPrintDone) then
  begin
    FOnPrintDone(Self, ASuccess);
  end;
end;

procedure TMarkdownViewer.SetShowBorder(AValue: Boolean);
begin
  if FShowBorder = AValue then
  begin
    Exit;
  end;

  FShowBorder := AValue;

  if Assigned(FWebView) then
  begin
    FWebView.ShowBorder := AValue;
  end;
end;

procedure TMarkdownViewer.SetHeaderHtml(const AHtml: string);
begin
  FHeaderHtml := AHtml;
end;

procedure TMarkdownViewer.SetEmbeds(const AValue: TMdEmbeds);
begin
  FEmbeds := AValue;
end;

procedure TMarkdownViewer.SetCodeBlocks(const AValue: TMdCodeBlocks);
begin
  FCodeBlocks := AValue;
  FHostCodeHighlight := True;
end;

procedure TMarkdownViewer.Rerender;
begin
  PostRender;
end;

procedure TMarkdownViewer.PushState;
begin
  { 주의: 차례가 있다: 자산 기준 → 타이포그래피 → 목차 → <b>본문</b>. 본문이 마지막이라야
    그릴 때 이미 글꼴·그림 기준이 서 있다 — 먼저 그리면 한 번 그린 뒤 다시 그리게 된다.
    색은 보내지 않는다 — 웹뷰가 문서 생성 시점에 --sc-* 변수로 심고 테마 전환도 스스로 따른다. }
  PostAssetsBase;
  PostTypography;
  PostOutlineVisible;
  { 주의: 단추 켜기는 <b>그리기보다 먼저</b>다 — 페이지는 그리는 그 판에만 단추를 붙인다. }
  PostBlockEdit;
  PostBlockReport;
  PostRender;

  // ready 가 왔으니 감시를 취소한다.
  HideCover;
end;

procedure TMarkdownViewer.PostRender;
begin
  if not FReady then
  begin
    Exit;
  end;

  Inc(FRevision);

  var LMsg := TJsonObject.Create;
  try
    LMsg.S['type'] := 'render';
    LMsg.S['markdown'] := FMarkdown;
    LMsg.I['revision'] := FRevision;

    // 주의: 비어 있으면 넣지 않는다 — 대부분의 앱·문서에는 없고, 타자마다 나가는 메시지다.
    if FHeaderHtml <> '' then
    begin
      LMsg.S['headerHtml'] := FHeaderHtml;
    end;

    { 주의: <b>끌어온 글을 <u>같은 메시지에</u> 싣는다.</b> 따로 보내면 본문과 끌어온 글의 판이
      어긋나 — 늦게 닿은 꾸러미로 옛 본문이 그려진다. 한 판은 한 번에 간다.
      주의: 비어 있으면 아예 넣지 않는다: 대부분의 문서에는 임베드가 없고, 빈 객체라도 매 렌더마다
        JSON 에 실리면 타자마다 나가는 메시지가 그만큼 커진다. }
    if Length(FEmbeds) > 0 then
    begin
      var LBag := LMsg.O['embeds'];

      for var LOne in FEmbeds do
      begin
        LBag.S[LOne.Target] := LOne.Markdown;
      end;
    end;

    { 주의: 코드 색도 <b>같은 메시지에</b> 싣는다 — 끌어오기와 같은 까닭(판이 어긋나지 않게).
      주의: 호스트가 맡기로 했으면 <b>빈 배열이라도</b> 싣는다 — 「없음」이 곧 「칠하지 말라」다.
        배열이 아예 없으면 페이지는 highlight.js 로 칠한다.
      주의: 구간은 <c>[글자 수, 갈래]</c> 짝의 배열로 줄인다 — 타자마다 나가는 메시지다. }
    if FHostCodeHighlight then
    begin
      var LBlocks := LMsg.A['codeBlocks'];

      for var LBlock in FCodeBlocks do
      begin
        var LJsonBlock := LBlocks.AddObject;

        LJsonBlock.S['code'] := LBlock.Code;

        var LRuns := LJsonBlock.A['runs'];

        for var LRun in LBlock.Runs do
        begin
          var LPair := LRuns.AddArray;

          LPair.Add(LRun.Len);
          LPair.Add(LRun.Kind);
        end;
      end;
    end;

    { 주의: <b>보내고 잊는다.</b> 응답을 기다리지 않으므로 페이지가 죽어도 여기서 멈추지 않는다 —
      결과는 <c>rendered</c> 로 돌아온다(설계 §2 규칙 ①). }
    FWebView.PostWebMessage(LMsg.ToJSON);
  finally
    LMsg.Free;
  end;
end;

procedure TMarkdownViewer.Reload;
begin
  if FNoRuntime or not FInitialized then
  begin
    Exit;
  end;

  LoadBundle;
end;

procedure TMarkdownViewer.SetBundleDir(const AValue: string);
begin
  if FBundleDir = AValue then
  begin
    Exit;
  end;

  FBundleDir := AValue;

  { 아직 웹뷰가 서기 전이면 값만 둔다 — CreateWnd 가 이 값으로 처음 로드한다. }
  if FInitialized and not FNoRuntime then
  begin
    LoadBundle;
  end;
end;

procedure TMarkdownViewer.SetMarkdown(const AValue: string);
begin
  if FMarkdown = AValue then
  begin
    Exit;
  end;

  FMarkdown := AValue;

  { 아직 준비 전이면 보내지 않는다 — <c>ready</c> 가 오면 이 값을 그때 민다. }
  PostRender;
end;

{$ENDREGION}

{$REGION 'resource strings'}

{ its strings, registered here as every unit does }
var
  GResStrings: array[0..23] of TResStringItem;

procedure RegisterResStrings;
begin
  GResStrings[0].Res := @SMarkdownViewerBundleReadFailedFormat; GResStrings[0].Name := 'SMarkdownViewerBundleReadFailedFormat';
  GResStrings[1].Res := @SMarkdownViewerNoWebView2Runtime; GResStrings[1].Name := 'SMarkdownViewerNoWebView2Runtime';
  GResStrings[2].Res := @SMarkdownViewerPageReady; GResStrings[2].Name := 'SMarkdownViewerPageReady';
  GResStrings[3].Res := @SMarkdownViewerBundleProbeSucceeded; GResStrings[3].Name := 'SMarkdownViewerBundleProbeSucceeded';
  GResStrings[4].Res := @SMarkdownViewerBundleProbeFailedFormat; GResStrings[4].Name := 'SMarkdownViewerBundleProbeFailedFormat';
  GResStrings[5].Res := @SMarkdownViewerMessageParseFailedIgnored; GResStrings[5].Name := 'SMarkdownViewerMessageParseFailedIgnored';
  GResStrings[6].Res := @SMarkdownViewerDrawImageFailedFormat; GResStrings[6].Name := 'SMarkdownViewerDrawImageFailedFormat';
  GResStrings[7].Res := @SMarkdownViewerPageRenderFailedFormat; GResStrings[7].Name := 'SMarkdownViewerPageRenderFailedFormat';
  GResStrings[8].Res := @SMarkdownViewerDocumentRenderFailed; GResStrings[8].Name := 'SMarkdownViewerDocumentRenderFailed';
  GResStrings[9].Res := @SMarkdownViewerRenderDoneFormat; GResStrings[9].Name := 'SMarkdownViewerRenderDoneFormat';
  GResStrings[10].Res := @SMarkdownViewerImageBase64DecodeFailedFormat; GResStrings[10].Name := 'SMarkdownViewerImageBase64DecodeFailedFormat';
  GResStrings[11].Res := @SMarkdownViewerMessageHandlerExceptionFormat; GResStrings[11].Name := 'SMarkdownViewerMessageHandlerExceptionFormat';
  GResStrings[12].Res := @SMarkdownViewerBundleLoadBytesFormat; GResStrings[12].Name := 'SMarkdownViewerBundleLoadBytesFormat';
  GResStrings[13].Res := @SMarkdownViewerBundleResourceReadFailedFormat; GResStrings[13].Name := 'SMarkdownViewerBundleResourceReadFailedFormat';
  GResStrings[14].Res := @SMarkdownViewerEngineReadFailed; GResStrings[14].Name := 'SMarkdownViewerEngineReadFailed';
  GResStrings[15].Res := @SMarkdownViewerReinstallHint; GResStrings[15].Name := 'SMarkdownViewerReinstallHint';
  GResStrings[16].Res := @SMarkdownViewerImageBaseFormat; GResStrings[16].Name := 'SMarkdownViewerImageBaseFormat';
  GResStrings[17].Res := @SMarkdownViewerPreviewLaunchFailed; GResStrings[17].Name := 'SMarkdownViewerPreviewLaunchFailed';
  GResStrings[18].Res := @SMarkdownViewerEngineCrashedReopenHint; GResStrings[18].Name := 'SMarkdownViewerEngineCrashedReopenHint';
  GResStrings[19].Res := @SMarkdownViewerReloadingAfterCrash; GResStrings[19].Name := 'SMarkdownViewerReloadingAfterCrash';
  GResStrings[20].Res := @SMarkdownViewerRenderFailedNoticeFormat; GResStrings[20].Name := 'SMarkdownViewerRenderFailedNoticeFormat';
  GResStrings[21].Res := @SMarkdownViewerBundleDirIndexNotFoundFormat; GResStrings[21].Name := 'SMarkdownViewerBundleDirIndexNotFoundFormat';
  GResStrings[22].Res := @SMarkdownViewerReadyTimeoutFormat; GResStrings[22].Name := 'SMarkdownViewerReadyTimeoutFormat';
  GResStrings[23].Res := @SMarkdownViewerEngineTimeoutDetail; GResStrings[23].Name := 'SMarkdownViewerEngineTimeoutDetail';
  RegisterLangStrings('Vcl.MarkdownViewer', GResStrings);
end;

{$ENDREGION}

function TMarkdownViewer.AutomationKind: TAutomationKind;
begin
  Result := akDocument;
end;

initialization
  RegisterResStrings;

finalization
  UnregisterLangStrings(GResStrings);

end.
