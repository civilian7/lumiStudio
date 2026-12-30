unit Vcl.MarkdownEditor;

{******************************************************************************
  TMarkdownEditor: a markdown WYSIWYG editor in which the markup is not visible while editing.
  It hosts a TWebView inside and runs a TipTap (ProseMirror) based web bundle (MDEDITOR_BUNDLE in
  Vcl.MarkdownEditor.res). Delphi and JS talk in one-line JSON (design §8), built and read with System.Json.
******************************************************************************}

interface

{$REGION 'uses'}
uses
  Vcl.EditTarget,
  Vcl.ActionTargets,
  System.SysUtils,   { TBytes: PNG bytes of TMarkdownImageEvent }
  System.Classes,
  System.UITypes,
  System.Async,
  Vcl.Controls,
  Vcl.Direct2D,
  { Warning: <c>the format kinds are not here but over there</c>. This unit has the whole web bundle embedded
    (2.1MB through a resource directive), so putting this unit in <c>uses</c> for that one enumeration <c>links the
    bundle too</c>, even in a program that never creates the WYSIWYG editor.
    <c>Vcl.MarkdownTypes</c> has neither resources nor dependencies. }
  Vcl.MarkdownTypes,
  Vcl.Edge;
{$ENDREGION}

type
  /// <summary>Kind of HTML to export.</summary>
  /// <remarks>
  ///   Warning: <c>mefNaver</c> is the <c>inline style</c> version, because most web editors, including Naver
  ///   SmartEditor, discard all <c>&lt;style&gt;</c>, external CSS and <c>class</c> from pasted HTML. So the look is
  ///   baked into the surviving <c>style</c> attributes.
  ///   Warning: <c>mefFile</c> is one document that opens on its own (includes <c>&lt;style&gt;</c>).
  /// </remarks>
  TMarkdownExportFormat = (
    mefFile,
    mefNaver
  );

  /// <summary><see cref="TMarkdownEditor.OnExportHtml"/>: the requested HTML has arrived.</summary>
  /// <param name="ASender">This component itself.</param>
  /// <param name="AFormat">The kind requested.</param>
  /// <param name="AHtml">Body HTML.</param>
  /// <param name="AImageCount">Number of images <c>taken out</c> in <c>mefNaver</c> (0 for the file version).</param>
  TMarkdownExportEvent = procedure(ASender: TObject; AFormat: TMarkdownExportFormat;
    const AHtml: string; AImageCount: Integer) of object;

  /// <summary>Table editing commands (<see cref="TMarkdownEditor.TableCommand"/>).</summary>
  /// <remarks>
  ///   Warning: <c><c>mdtMakeEditable</c> supports this component's table policy.</c> When a document is opened,
  ///   tables come in as <c>read-only nodes that hold the source text as is</c>, so that an untouched table does not
  ///   change by a single character on save. This command turns <c>only the one table the cursor points at</c> into
  ///   an editable structure, and from then on only that table is rewritten. The other tables go out as they were.
  ///   <para>Warning: except <c>mdtInsert</c>, the commands mean something only when the cursor is <c>inside an
  ///   editable table</c> (<see cref="TMarkdownEditor.IsInTable"/>). Called elsewhere they do nothing.</para>
  /// </remarks>
  TMarkdownTableCommand = (
    mdtInsert,
    mdtMakeEditable,
    mdtRowBefore,
    mdtRowAfter,
    mdtRowDelete,
    mdtColumnBefore,
    mdtColumnAfter,
    mdtColumnDelete,
    mdtDeleteTable,
    /// <summary>Returns the table being edited to read-only <c>with its current content</c>: the counterpart of
/// <c>mdtMakeEditable</c>.</summary>
    /// <remarks>
    ///   Warning: without this, a table turned editable stays that way, looks different from the other tables in the
    ///   document, and cannot be turned back.
    ///   Warning: <c>the save result does not change</c>: either way the same markdown goes out. This command reverts
    ///   "what you are handling now", not "what it is saved as".
    ///   Warning: add new values <c>at the end</c>. Inserting in the middle shifts the ordinals and changes the
    ///   meaning of saved values.
    /// </remarks>
    mdtEndEdit,
    /// <summary>Left-aligns the <c>whole column</c> that holds the cursor.</summary>
    /// <remarks>
    ///   Warning: <c>alignment is a property of a <u>column</u>, not a cell</c>: a markdown table can state it only
    ///   once per column in the single delimiter line (<c>| :--- | :---: |</c>), and there is no place to state it
    ///   per cell. So this command changes <c>every cell</c> of the column holding the cursor.
    ///   <para>Warning: <c>mdtAlignNone</c> is not "left" but <c>"unspecified"</c>: the delimiter line goes out as
    ///   plain <c>---</c>, so the source of an untouched column is preserved.</para>
    /// </remarks>
    mdtAlignLeft,
    /// <summary>Centers the whole column that holds the cursor.</summary>
    mdtAlignCenter,
    /// <summary>Right-aligns the whole column that holds the cursor.</summary>
    mdtAlignRight,
    /// <summary>Removes the alignment of the column that holds the cursor ("unspecified").</summary>
    mdtAlignNone
  );

  /// <summary><see cref="TMarkdownTableCommand"/> to the protocol's <c>command</c> string.</summary>
  TMarkdownTableCommandHelper = record helper for TMarkdownTableCommand
    /// <summary>Returns the <c>command</c> string of the page protocol (e.g. <c>addRowAfter</c>).</summary>
    function ToString: string;
  end;

  /// <summary>How to handle one file dropped on the editing area.</summary>
  /// <remarks>Warning: <c>the page is the single place that decides this</c> (<c>dropKindOf</c> in
  ///   <c>web\mdeditor\src\main.ts</c>). Neither this component nor the host app judges the extension again: two
  ///   copies would inevitably diverge.</remarks>
  TMarkdownDropKind = (
    mdkImage,
    mdkOther
  );

  /// <summary>One dragged and dropped file.</summary>
  TMarkdownDropItem = record
    /// <summary>How to handle this file (<see cref="TMarkdownDropKind"/>).</summary>
    Kind: TMarkdownDropKind;
    /// <summary>Original file name. <c>There is no path</c>: the browser does not give it.</summary>
    Name: string;
    /// <summary>Original byte count. Used to explain why when <see cref="Data"/> is empty.</summary>
    Size: Int64;
    /// <summary>Original bytes. Filled only when <see cref="Kind"/> is <c>mdkImage</c> and within the size limit;
    ///   otherwise the length is 0.</summary>
    Data: TArray<Byte>;
  end;

  /// <summary>Files were dropped on the editing area.</summary>
  /// <param name="ASender">The editor that raised the signal.</param>
  /// <param name="AItems">The dropped files, in the order the user dragged them.</param>
  TMarkdownDropEvent = procedure(ASender: TObject; const AItems: TArray<TMarkdownDropItem>) of object;

  /// <summary>The find result was updated.</summary>
  /// <param name="ASender">The editor that raised the signal.</param>
  /// <param name="AMatchCount">Number of matches in the whole document.</param>
  /// <param name="ACurrentIndex">Which one is highlighted now, <c>counting from 1</c>. 0 means none.</param>
  /// <remarks>Warning: it can fire not only right after find or replace is called but <c>every time the user
  ///   types</c> (typing changes the match count). It only comes <c>when the values change</c>.</remarks>
  TMarkdownFindResultEvent = procedure(ASender: TObject; AMatchCount, ACurrentIndex: Integer) of object;

  /// <summary>Something came up that must be told to the user in one line.</summary>
  /// <param name="ASender">The editor that raised the signal.</param>
  /// <param name="AText">One line to show as is (in Korean). Not empty.</param>
  /// <remarks>Warning: reports <c>an edit that was folded because markdown has no way to write it</c>: currently,
  ///   several paragraphs inside a table cell are folded into one line on save. Folding silently would look like
  ///   "it comes back after saving" and the user would read it as a fault.
  ///   <para>Warning: <c>the same text does not come repeatedly</c>: the page sends it only when the text
  ///   changes.</para>
  ///   <para>Warning: saving itself works even if this is not handled.</para></remarks>
  TMarkdownNoticeEvent = procedure(ASender: TObject; const AText: string) of object;

  /// <summary>Asks to put the <c>image</c> rendered by the page on the clipboard: "copy as image" of a box-drawing
/// table.</summary>
  /// <param name="ASender">The editor that raised the signal.</param>
  /// <param name="APng">PNG bytes. If empty, rendering failed, so nothing is done.</param>
  /// <remarks>
  ///   <para>Warning: <c>the host is what touches the clipboard</c>, for the same reason as
  ///   <see cref="OnCopyText"/> (the browser clipboard API depends on permissions and focus). The page only
  ///   draws.</para>
  ///   <para>Warning: <c>a box-drawing table pasted as text gets misaligned</c>. It is laid out assuming a
  ///   fixed-pitch font and "Hangul = two columns", so a different font on the receiving side breaks it entirely; to
  ///   move it as seen it must be an image.</para>
  ///   <para>Warning: if not assigned, that button does nothing.</para>
  /// </remarks>
  TMarkdownImageEvent = procedure(ASender: TObject; const APng: TBytes) of object;

  /// <summary>The user clicked a link in the preview: just before it is opened in an external browser.</summary>
  /// <param name="ASender">The editor that raised the signal.</param>
  /// <param name="AUrl">Address written in the document. The editor has already filtered that it is <c>in a form
  ///   safe to open</c> (only http, https and mailto pass). It may be changed here.</param>
  /// <param name="AHandled">If set to True, the editor <c>does nothing</c>, meaning the consumer handled it. The
  ///   default is False, so left as is it opens in the system default browser.</param>
  /// <remarks>Warning: <c>this window does not go to that address</c>: turning the editor into a web page is
  ///   forbidden by design. Opening is always in an <c>external</c> browser.</remarks>
  TMarkdownOpenLinkEvent = procedure(ASender: TObject; var AUrl: string;
    var AHandled: Boolean) of object;

  /// <summary>Markdown WYSIWYG editor in which the markup is not visible while editing.</summary>
  /// <remarks>
  ///   Internally it shows a TipTap (ProseMirror) based page with <see cref="TWebView"/>
  ///   (<c>MDEDITOR_BUNDLE</c> in <c>Vcl.MarkdownEditor.res</c>).
  ///   <para>Warning: <c>notation is normalized in the round trip.</c> The file may change though the content is the
  ///   same: <c>_italic_</c> to <c>*italic*</c>, <c>+ list</c> to <c>- list</c>, setext headings to <c>#</c>,
  ///   reference link definitions disappear, and so on (the full table is in <c>web\mdeditor\README.md</c>). <c>Do
  ///   not use it for documents whose source must be preserved as is</c>; use <c>TCodeEditor</c> + preview
  ///   then.</para>
  ///   <para>Warning: for <c>reference-style images</c> (<c>![a][1]</c> + <c>[1]: url</c>), the definition block
  ///   disappears after saving: the image text itself (<c>![a][1]</c>) stays, but on reopening it is a reference
  ///   without a definition and the image is broken.</para>
  ///   <para>Warning: <c>table editing is hybrid.</c> When a document is opened, <c>all</c> tables come in as
  ///   read-only nodes that hold the source text as is, so an untouched table does not change by a single character
  ///   on save. Calling <c>mdtMakeEditable</c> of <see cref="TableCommand"/> turns <c>only that one table</c> into
  ///   an editable structure, and from then on only that table is rewritten.
  ///   <c>Column widths are not saved</c> (markdown syntax has no place for them): widths adjusted by dragging with
  ///   the mouse are recalculated from the content when the document is reopened.</para>
  ///   <para>Warning: <c>links do not open when clicked</c> (design §11). Turning off <c>openOnClick</c> was not
  ///   enough: that setting has no effect when not read-only, and what actually blocks is the
  ///   <c>preventDefault</c> with which the page intercepts the anchor click itself in the capture phase
  ///   (<c>main.ts</c>). Clicking a pasted link never turns the editor into a web page.</para>
  ///   <para>Warning: <c>inline HTML is not rendered</c> (the page opens with <c>html:false</c>). It is off on
  ///   purpose because untrusted documents (fields from outside) may be opened. Tags such as <c>&lt;b&gt;</c> and
  ///   <c>&lt;u&gt;</c> show on screen as literal text.</para>
  ///   <para>Warning: the page takes link URL input with <c>window.prompt</c>: if the host blocks script dialogs,
  ///   nothing happens, silently.</para>
  ///   <para>Warning: <c>the user can reload the page with F5 or Ctrl+R</c>: there is no setting to turn off
  ///   WebView2 accelerator keys (the <c>TWebView.SetSetting</c> family exposes only <c>contextMenus</c>,
  ///   <c>devTools</c>, <c>scriptDialogs</c>, <c>zoomControl</c>, <c>statusBar</c> and
  ///   <c>defaultBackgroundColor</c>, and has no accelerator key item). When a reload brings the page up again,
  ///   <c>ready</c> comes again and <c>HandleWebMessage</c> unconditionally pushes the current
  ///   <see cref="Markdown"/> back in. <c>However, up to ~200ms of typing just before the reload dies with the
  ///   page's debounce timer and is not reflected in the pushed value.</c> It does not mean that nothing at all is
  ///   lost.</para>
  ///   <para>Warning: <c>until the page is ready, a panel in the theme color covers the web view</c>, because in
  ///   Windows dark mode WebView2 inherits it and <c>paints the empty document black before our document
  ///   arrives</c>. The web view itself stays visible and is only covered from above: hiding it would keep the
  ///   window from being created and the page would not load at all. Even if <c>ready</c> does not come, the cover
  ///   is removed unconditionally after 8 seconds and a warning is logged.</para>
  ///   <para>Warning: <c>screenshot paste and image drag-and-drop only go as far as notifying</c>: the app creates
  ///   the file. A paste with an image on the clipboard is reported by <see cref="OnImagePasteRequest"/> and dropped
  ///   files by <see cref="OnDropFiles"/>; the app writes the file and then inserts it into the text with
  ///   <see cref="InsertImage"/>.
  ///   <c>If the app handles neither, nothing happens</c> (the page has already blocked the browser default action;
  ///   otherwise the image would be embedded in the file as a huge <c>data:</c> URL).</para>
  ///   <para>Warning: if <see cref="TWebView.IsRuntimeInstalled"/> is False (the WebView2 runtime is not installed),
  ///   editing is impossible: only an installation notice is drawn with D2D and <c>Enabled</c> goes False. There is
  ///   no fallback to a plain text editor.</para>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TMarkdownEditor = class(TCustomControl, IEditTarget, IUndoTarget, IFindTarget, IFormatTarget)
  private
    FAliveToken: IAliveToken;
    FBundleDir: string;
    FCanRedo: Boolean;
    FCanUndo: Boolean;
    { Holds the result of one synchronous round trip. FClipboardReceived distinguishes "there was a selection and it
      was actually received": an empty string cannot be told apart from an empty selection. }
    FClipboardReceived: Boolean;
    FClipboardText: string;
    FDocToken: Integer;
    FDocumentBaseUrl: string;
    FDocumentFolder: string;
    FFindCurrentIndex: Integer;
    FFindMatchCase: Boolean;
    FFindMatchCount: Integer;
    { The last searched text: FindNext/FindPrev send it again. Warning: it is not cleared even when the document is
      replaced: "what was being searched" is the user's intent, not a property of the document. }
    FFindText: string;
    FInClipboardRequest: Boolean;
    FInFlush: Boolean;
    FInitialized: Boolean;
    FInTable: Boolean;
    FLastSourceUri: string;
    FCaretColumn: Integer;
    FCaretLine: Integer;
    FHasSelection: Boolean;
    FLegacyBundleWarned: Boolean;
    FLoading: Boolean;
    FAllowExternalDrop: Boolean;
    FOutlineVisible: Boolean;
    FMarkdown: string;
    FModified: Boolean;
    FNoRuntime: Boolean;
    FOnRawTable: Boolean;
    FReadOnly: Boolean;
    FReady: Boolean;
    { Six code block syntax colors: a TColors.SysNone one is not sent (the page default stays).
      See the description of the published <c>SyntaxKeywordColor</c> for details. }
    FSyntaxAttributeColor: TColor;
    FSyntaxCommentColor: TColor;
    FBodyFontName: string;
    FBodyFontSize: Integer;
    FSyntaxKeywordColor: TColor;
    FSyntaxNameColor: TColor;
    FSyntaxNumberColor: TColor;
    FSyntaxStringColor: TColor;
    { Screen scale (%). 100 is the default; it goes to the web view's ZoomFactor. }
    { Place visible on screen now: the page reports it with viewPlace. Used when returning to the source view. }
    FActiveHeadingText: string;
    FActiveHeadingLevel: Integer;
    FActiveHeadingOrdinal: Integer;
    FActivePlaceRatio: Double;
    FZoomPercent: Integer;
    FWebView: TWebView;

    FOnAcceleratorKey: TWebViewAccelKeyEvent;
    FOnChange: TNotifyEvent;
    FOnContextMenu: TNotifyEvent;
    FOnCopyImage: TMarkdownImageEvent;
    FOnCopyText: TMarkdownNoticeEvent;
    FOnDocumentLoaded: TNotifyEvent;
    FOnDropFiles: TMarkdownDropEvent;
    FOnExportHtml: TMarkdownExportEvent;
    FOnRequestPaste: TNotifyEvent;
    FOnFindResult: TMarkdownFindResultEvent;
    FOnImagePasteRequest: TNotifyEvent;
    FOnNotice: TMarkdownNoticeEvent;
    FOnOpenLink: TMarkdownOpenLinkEvent;
    FOnOutlineClosed: TNotifyEvent;
    FOnReady: TNotifyEvent;

    /// <summary>Re-exposes the inner <see cref="TWebView.OnAcceleratorKey"/> as is, changing only <c>ASender</c> from
    ///   the inner web view to <c>Self</c> (the app must not need to know that there is a web view inside).</summary>
    procedure HandleAcceleratorKey(ASender: TObject; AKey: Word; AShift: TShiftState;
      var AForwardToHost: Boolean);
    /// <summary>Logs a navigation failure, and reverts if it ended on a URL outside the bundle (design §11).</summary>
    procedure HandleNavigationCompleted(ASender: TObject; ASuccess: Boolean; AStatusCode: Integer);
    /// <summary>Remembers the source URL in <see cref="FLastSourceUri"/> and reverts if it is outside the
/// bundle.</summary>
    /// <remarks>Warning: <see cref="FReady"/> is not touched here: on renavigation to the same URL (reload) or a
    ///   fragment move, this event either does not come at all (reload, per WebView2 rules) or comes with the JS
    ///   state still alive (fragment move). Setting <c>FReady := False</c> here anyway would, on a fragment move,
    ///   never get back to True, leaving the editor permanently unresponsive. Renavigation is handled entirely by
    ///   the <c>ready</c> branch of <c>HandleWebMessage</c>.</remarks>
    procedure HandleSourceChanged(ASender: TObject; const AUri: string);
    /// <summary>Receives the messages the page sends as <c>ready</c>, <c>changed</c>, <c>clipboardText</c> and
    ///   <c>editState</c>.</summary>
    /// <remarks>
    ///   Warning: <c>ready</c> pushes <see cref="Markdown"/> in again unconditionally. The point is not to
    ///   distinguish why the page came up anew (first load, §11 revert, BundleDir replacement, user reload). Judging
    ///   separately per entry path whether to push this time could miss a path (reload of the same URL).
    ///   <para>Warning: <c>changed</c> is discarded if its <c>docToken</c> <c>differs</c> from <c>FDocToken</c>. This
    ///   keeps a late <c>changed</c> of an already abandoned document from overwriting the <see cref="Markdown"/> of
    ///   the newly loaded one, when the host reentered and switched documents inside the synchronous wait opened by
    ///   <see cref="FlushPendingChanges"/> (while the message pump runs). The discarded content is logged with both
    ///   token values and the length for later diagnosis (there is no way to rescue more; see the
    ///   <see cref="FlushPendingChanges"/> XML doc).</para>
    ///   <para>Warning: if the <c>docToken</c> field itself <c>is absent</c> (an old bundle that does not know this
    ///   mark), it is not treated as a mismatch but <c>accepted</c>: otherwise merely pointing to an old
    ///   <c>BundleDir</c> would make a black hole where all typing silently disappears. A warning is logged each
    ///   time instead.</para>
    /// </remarks>
    procedure HandleWebMessage(ASender: TObject; const AJson: string);
    /// <summary>Whether <c>at least one</c> syntax color is set: if none is, nothing is sent to the page.</summary>
    function  HasSyntaxColors: Boolean;
    /// <summary>Changes one syntax color and, if ready, pushes it to the page again.</summary>
    procedure SetSyntaxColor(var AField: TColor; AValue: TColor);
    procedure SetSyntaxAttributeColor(AValue: TColor);
    procedure SetSyntaxCommentColor(AValue: TColor);
    procedure SetBodyFontName(const AValue: string);
    procedure SetBodyFontSize(AValue: Integer);
    procedure SetSyntaxKeywordColor(AValue: TColor);
    procedure SetSyntaxNameColor(AValue: TColor);
    procedure SetSyntaxNumberColor(AValue: TColor);
    procedure SetSyntaxStringColor(AValue: TColor);
    procedure SetZoomPercent(AValue: Integer);
    /// <summary>Whether the URL is inside the <c>mdedit.local</c> bundle (an empty string and about:blank are allowed as
/// the initial state).</summary>
    function  IsAllowedUri(const AUri: string): Boolean;
    /// <summary>Determines by <c>docToken</c> whether a message from the page belongs to the <c>document loaded
/// now</c>.</summary>
    /// <param name="AHasToken">Whether the message had a <c>docToken</c> field.</param>
    /// <param name="AToken">Its value (ignored if absent).</param>
    /// <param name="AWhat">Message description for the log (e.g. <c>changed(body length=12)</c>).</param>
    /// <remarks>Warning: if the field itself <c>is absent</c>, it is taken as an old bundle and <c>accepted</c>: see
    ///   the description of <see cref="HandleWebMessage"/>. It takes plain values rather than a <c>TJsonObject</c>
    ///   so that <c>System.Json</c> does not have to be raised into the <c>interface</c> <c>uses</c>.</remarks>
    function  IsCurrentDoc(AHasToken: Boolean; AToken: Integer; const AWhat: string): Boolean;
    /// <summary>Serves BundleDir first, otherwise the resource zip, and navigates to the same URL (design §7).</summary>
    procedure LoadBundle;
    /// <summary>Sends one <c>editCommand</c> to the page (<c>undo</c>, <c>redo</c>, <c>selectAll</c>).</summary>
    procedure PostEditCommand(const ACommand: string);
    /// <summary>Sends one <c>find</c> to the page, remembering the searched text and case sensitivity.</summary>
    function  PostFind(const AText: string; ABackward, AMatchCase: Boolean): Boolean;
    /// <summary>Sends one <c>replace</c> to the page. Common implementation of <see cref="ReplaceCurrent"/> and
    ///   <see cref="ReplaceAll"/>.</summary>
    function  PostReplace(const AText, AReplaceWith: string; AAll, AMatchCase: Boolean): Boolean;
    /// <summary>Sends one <c>setAssetsBase</c> to the page (the text is not sent again).</summary>
    procedure PushAssetsBase;
    /// <summary>Sends <c>setMarkdown</c> to the page, carrying the current <see cref="FReadOnly"/> and a new
    ///   <see cref="FDocToken"/>.</summary>
    procedure PushMarkdown(const AValue: string);
    /// <summary>Sends the current <see cref="FReadOnly"/> as one <c>setReadOnly</c> (the document is not sent
/// again).</summary>
    procedure PushReadOnly;
    /// <summary>Sends the font and syntax colors with <c>setTheme</c> (background and text colors are injected by the web
/// view as --sc-*). Does nothing before ready.</summary>
    procedure PushTheme;
    /// <summary>Calls <see cref="LoadBundle"/> again one tick later (avoids reentrancy from a native callback).</summary>
    procedure RedirectToBundle;
    /// <summary>Gets the markdown of the selection with a <c>synchronous round trip</c> and puts it on the Windows
    ///   clipboard. Common implementation of <see cref="CopyToClipboard"/> and <see cref="CutToClipboard"/>.</summary>
    /// <param name="ACut">If True, the page deletes the selection after sending it (cut).</param>
    function  RequestClipboardText(ACut: Boolean): Boolean;
    procedure SetBundleDir(const AValue: string);
    /// <summary>The asset base URL in effect now: <see cref="DocumentBaseUrl"/> if present, otherwise the virtual
    ///   host if there is a folder, otherwise an empty string.</summary>
    function  EffectiveAssetsBase: string;
    procedure SetDocumentBaseUrl(const AValue: string);
    /// <summary>Maps the folder of the document to a virtual host and remembers it (an empty value maps
    /// nothing).</summary>
    procedure SetDocumentFolder(const AValue: string);
    procedure SetMarkdown(const AValue: string);
    procedure SetModified(AValue: Boolean);
    /// <summary>Sends the current table of contents settings to the page (does nothing before ready).</summary>
    procedure PostOutlineVisible;
    procedure SetOutlineVisible(AValue: Boolean);
    procedure SetReadOnly(AValue: Boolean);
    function  GetAllowExternalDrop: Boolean;
    procedure SetAllowExternalDrop(AValue: Boolean);
    function  GetAcceptHostFileDrop: Boolean;
    procedure SetAcceptHostFileDrop(AValue: Boolean);
    function  GetOnExternalFileDrop: TWebViewFilesEvent;
    procedure SetOnExternalFileDrop(AValue: TWebViewFilesEvent);
  protected
    /// <summary>Checks once whether the runtime is installed and, if so, brings up the bundle.</summary>
    /// <remarks>
    ///   Warning: the installation check is done <c>exactly once here (at handle creation)</c>, never at design time
    ///   (<c>TWebView</c> itself also guards in <c>CreateWnd</c> for the same reason).
    /// </remarks>
    procedure CreateWnd; override;
    /// <summary>Dispatcher of the <see cref="OnAcceleratorKey"/> event.</summary>
    procedure DoAcceleratorKey(AKey: Word; AShift: TShiftState; var AForwardToHost: Boolean); virtual;
    /// <summary>Dispatcher of the <see cref="OnChange"/> event.</summary>
    procedure DoChange; virtual;
    /// <summary>Dispatcher of the <see cref="OnDropFiles"/> event.</summary>
    procedure DoDropFiles(const AItems: TArray<TMarkdownDropItem>); virtual;
    /// <summary>On receiving focus, passes it straight to the inner web view.</summary>
    /// <remarks>
    ///   Warning: <c>without this you cannot type even after calling <c>SetFocus</c>.</c> This control is a shell
    ///   holding the web view as a child, so if focus stays on the shell, key input does not reach the page. The
    ///   symptom is that typing right after starting the app writes nothing, and neither a build nor a review reveals
    ///   it (the first key goes to the menu bar).
    ///   <para><see cref="TWebView.DoEnter"/> takes over from there and passes focus to the element inside the page.
    ///   Before <c>ready</c> it quietly backs off, so the host usually calls <c>SetFocus</c> in
    ///   <see cref="OnReady"/>.</para>
    /// </remarks>
    procedure DoEnter; override;
    /// <summary>Dispatcher of the <see cref="OnContextMenu"/> event.</summary>
    procedure DoContextMenu; virtual;
    /// <summary>Dispatcher of the <see cref="OnExportHtml"/> event.</summary>
    procedure DoExportHtml(AFormat: TMarkdownExportFormat; const AHtml: string;
      AImageCount: Integer); virtual;
    /// <summary>Dispatcher of the <see cref="OnCopyText"/> event.</summary>
    procedure DoCopyText(const AText: string); virtual;
    /// <summary>Dispatcher of the <see cref="OnCopyImage"/> event.</summary>
    procedure DoCopyImage(const APng: TBytes); virtual;
    /// <summary>Dispatcher of the <see cref="OnDocumentLoaded"/> event.</summary>
    procedure DoDocumentLoaded; virtual;
    /// <summary>Dispatcher of the <see cref="OnRequestPaste"/> event.</summary>
    procedure DoRequestPaste; virtual;
    /// <summary>Dispatcher of the <see cref="OnFindResult"/> event.</summary>
    procedure DoFindResult(AMatchCount, ACurrentIndex: Integer); virtual;
    /// <summary>Dispatcher of the <see cref="OnImagePasteRequest"/> event.</summary>
    procedure DoImagePasteRequest; virtual;
    /// <summary>Dispatcher of the <see cref="OnNotice"/> event.</summary>
    procedure DoNotice(const AText: string); virtual;
    /// <summary>Dispatcher of the <see cref="OnOpenLink"/> event: if nobody handles it, opens in the system default
    ///   browser.</summary>
    procedure DoOpenLink(const AUrl: string); virtual;
    /// <summary>Dispatcher of the <see cref="OnOutlineClosed"/> event.</summary>
    procedure DoOutlineClosed; virtual;
    /// <summary>Dispatcher of the <see cref="OnReady"/> event.</summary>
    procedure DoReady; virtual;
    /// <summary>Draws the runtime-not-installed notice with D2D. When the editor is fine the child web view covers
    ///   everything, so there is nothing to draw here.</summary>
    procedure Paint; override;
  public
    /// <summary>Creates the inner <see cref="TWebView"/>, attaches it as a child and sets the callbacks.</summary>
    constructor Create(AOwner: TComponent); override;
    /// <summary>Cuts the callbacks into the inner web view first, then frees it.</summary>
    destructor Destroy; override;

    /// <summary>Moves the preview to <c>the place the host reports</c>.</summary>
    /// <param name="AHeadingText">Text of the heading just above the caret. If empty, only <paramref name="ARatio"/>
    /// is used.</param>
    /// <param name="AHeadingLevel">Level of that heading (1~6).</param>
    /// <param name="AHeadingOrdinal">Which one it is when several headings share (level, text), from 0.</param>
    /// <param name="ARatio">Approximate position in the document (0~1), used when the heading is not found.</param>
    /// <remarks>
    ///   Warning: <c>no line number is passed</c>: to turn a line into a position in the document, you would have to
    ///   assume that the host and page <c>split blocks by the same rules</c>, and on the day one side's rules change
    ///   that assumption jumps <c>to the wrong place without any error</c>. Headings are matched <c>by text</c>, so
    ///   no such assumption is made: when not found, it knows that and falls back to the proportional position.
    ///   <para>Warning: <c>call it after the document is loaded</c> (<see cref="OnDocumentLoaded"/>). Called before
    ///   ready it is <c>silently discarded</c>. There is no queue because a move executed late cannot tell how old
    ///   its position is.</para>
    ///   <para>Warning: does not take focus; only moves the place.</para>
    /// </remarks>
    procedure ScrollToPlace(const AHeadingText: string;
      AHeadingLevel, AHeadingOrdinal: Integer; ARatio: Double);
    /// <summary>Applies the given format (bold, italic, heading, list, link, code, quote) to the current cursor or
    ///   selection.</summary>
    /// <param name="AFormat">Format to apply.</param>
    /// <remarks>Does nothing before ready or while <see cref="ReadOnly"/>. The page checks the same condition once
    ///   more (double defense against races).</remarks>
    procedure ApplyFormat(AFormat: TMarkdownFormat);
    /// <summary>Puts the selection on the Windows clipboard as <c>markdown source</c>.</summary>
    /// <returns>True if actually put on the clipboard. False if the selection is empty, it is not ready, the
    /// synchronous round trip failed (old bundle etc.), or another synchronous round trip is already in
    /// progress.</returns>
    /// <remarks>
    ///   Warning: <c>the host (this component) handles the clipboard, not the page.</c> The page only serializes the
    ///   selection to markdown and returns it; putting it on the Windows clipboard happens here. <c>Do not look for
    ///   browser clipboard permission problems on this path</c>: that API is not used at all. The reason:
    ///   Chromium blocks <c>document.execCommand('paste')</c> for web content altogether, and the
    ///   <c>navigator.clipboard</c> family works only <c>when the document has focus</c> (otherwise
    ///   <c>NotAllowedError: Document is not focused</c>), while this method is called from an <c>app menu</c>, so
    ///   focus is not on the page at that moment.
    ///   <para>Warning: <c>what goes on the clipboard is markdown source</c> (text with the symbols visible, like
    ///   <c>**bold**</c>), not rich text or HTML. What this component edits is markdown, and that is also the useful
    ///   form when moving it to another app.</para>
    ///   <para>Warning: <c>to move content with formatting <u>inside</u> the editor, use <c>Ctrl+C</c>/<c>Ctrl+V</c>.
    ///   </c> The page (browser) handles those keys directly, so they do not take this round trip and exchange
    ///   ProseMirror's rich clipboard data as is. If what was copied with this method is put back with
    ///   <see cref="PasteFromClipboard"/>, <c>the markdown symbols go in as literal text</c> (see its
    ///   description).</para>
    ///   <para>Warning: <c>it is a synchronous round trip</c>: it uses the same <c>ExecuteScriptSync</c> path as
    ///   <see cref="FlushPendingChanges"/>, so <c>the message pump runs while waiting</c>. That trap (do not call it
    ///   where the form can be freed while waiting) applies here too: see the remaining risk described at
    ///   <see cref="FlushPendingChanges"/>.</para>
    ///   <para>Works during <see cref="ReadOnly"/> too: copying does not change the document.</para>
    /// </remarks>
    function  CopyToClipboard: Boolean;
    /// <summary>Puts the selection on the clipboard as <c>markdown source</c> and deletes it from the
/// document.</summary>
    /// <returns>True if actually put on the clipboard (only then is it deleted). During <see cref="ReadOnly"/> it
    ///   does nothing and returns False.</returns>
    /// <remarks>
    ///   What goes on the clipboard and who handles the clipboard are the same as in
    ///   <see cref="CopyToClipboard"/>.
    ///   <para>Warning: <c>the deletion is a page-side edit, so <see cref="Modified"/> is not set right away</c>:
    ///   as with an ordinary edit, it is reflected when the <c>changed</c> debounced by ~200ms follows
    ///   (<see cref="OnChange"/> fires then too). Saving the document right after this method returns may miss the
    ///   deletion: in such places call <see cref="FlushPendingChanges"/> first.</para>
    ///   <para>Warning: the page deletes <c>after sending</c>: if serialization or transfer fails, the selection
    ///   stays. The reverse order would create a state where it is neither on the clipboard nor in the document.
    ///   However, if <c>writing the clipboard fails after deletion</c> (another app locked the clipboard), or the
    ///   response arrives after this call because of the residual race of <c>ExecuteScriptSync</c> (see
    ///   <see cref="FlushPendingChanges"/>), <c>it can be deleted and still return False</c>; even then the user can
    ///   get it back with undo (<see cref="Undo"/>, <c>Ctrl+Z</c>).</para>
    /// </remarks>
    function  CutToClipboard: Boolean;
    /// <summary>Finds text in the body, <c>highlights</c> it and moves the selection there.</summary>
    /// <param name="AText">Text to find. An empty string is the same as <see cref="FindClear"/>.</param>
    /// <param name="ABackward">If True, searches backward (upward).</param>
    /// <param name="AMatchCase">If True, case sensitive.</param>
    /// <returns>True if sent to the page. False before <see cref="Ready"/> or without a web view.</returns>
    /// <remarks>
    ///   Warning: <c>it does not return whether it was found: this is asynchronous.</c> True means only that the
    ///   request was sent; the page reports how many were found with <see cref="OnFindResult"/> (and
    ///   <see cref="FindMatchCount"/> and <see cref="FindCurrentIndex"/> are updated then). Announcing "not found"
    ///   from this return value is <c>always wrong</c>.
    ///   <para>Warning: <c>calling again with the same <paramref name="AText"/> means next/previous</c>: that is how
    ///   <see cref="FindNext"/> and <see cref="FindPrev"/> are implemented. If the text or
    ///   <paramref name="AMatchCase"/> <c>differs</c>, it is a new search that takes the cursor position at that
    ///   moment as the reference and picks the first match after it, so the cursor does not jump around the document
    ///   while the search text is typed one character at a time.</para>
    ///   <para>Warning: <c>it does not change the document at all</c>: the highlight is a ProseMirror decoration,
    ///   left neither in the text nor in the undo history, so <see cref="Modified"/> is not set. Becoming modified by
    ///   merely searching cannot happen structurally. It does <c>move the selection (cursor)</c>, to show the found
    ///   place and make visible what a following <see cref="ReplaceCurrent"/> will replace.</para>
    ///   <para>Warning: works during <see cref="ReadOnly"/> too, since it does not change the document.</para>
    ///   <para>Warning: <c>text inside tables (<c>rawTable</c>) and images (<c>rawImage</c>) is not found</c>: both
    ///   are atomic nodes that hold the whole source in an attribute, so it is not body text.</para>
    /// </remarks>
    function  Find(const AText: string; ABackward, AMatchCase: Boolean): Boolean;
    /// <summary>Clears the find highlight. Does not touch the document.</summary>
    /// <returns>True if sent to the page.</returns>
    /// <remarks>Warning: be sure to call it when closing the find bar: otherwise the highlight stays and the user
    ///   reads it as something painted on the document.</remarks>
    function  FindClear: Boolean;
    /// <summary>Finds the <c>next</c> one for the last searched text.</summary>
    /// <returns>True if sent. False if nothing has been searched yet (there is no searched text).</returns>
    /// <remarks>Warning: the searched text <c>remains even when the document is replaced</c>, because it is the
    ///   user's intent, not a property of the document. The page-side reference point is set again at the cursor in
    ///   the new document, so in a new document it starts from the first match after the cursor.</remarks>
    function  FindNext: Boolean;
    /// <summary>Finds the <c>previous</c> one for the last searched text.</summary>
    /// <returns>The same contract as <see cref="FindNext"/>.</returns>
    function  FindPrev: Boolean;
    /// <summary>Collects the pending user edits right now.</summary>
    /// <returns>
    ///   True if <c>there is no edit left in this editor</c>: either it was collected or there was nothing to
    ///   collect. If there was a pending edit, it is already reflected in <see cref="Markdown"/> and
    ///   <see cref="OnChange"/> on return.
    ///   <c>True/False cannot tell whether there was something to collect</c>: if you need that, compare
    ///   <see cref="Markdown"/> or <see cref="Modified"/> before and after the call yourself.
    ///   <para>Warning: <c>the page not existing <u>yet</u> is not a failure</c>. If not <see cref="Ready"/>, there
    ///   is no web view, or it is being freed, <c>there was no JavaScript running in the page at all</c>, so there
    ///   can be no edit to collect: hence <c>True</c>. If it answered False, a host that reads it as "the pending
    ///   edit could not be collected" would <c>refuse to close forever</c>: with even one tab whose preview was
    ///   never opened, the app would not exit.</para>
    ///   <para>Warning: <c>if False, do not switch documents.</c> False means <c>it cannot be collected now</c>:
    ///   either (1) <c>reentrancy</c> (an outer call is already collecting the latest value) or (2) <c>the page could
    ///   not respond</c> (script failure, e.g. an old bundle without <c>window.__mdEditorFlush</c>; <u>the pending
    ///   edit is still alive in the page</u>). The caller cannot tell the two apart, and in case (2), going on to
    ///   <c>Markdown :=</c> a new document makes <c>setMarkdown</c> cancel the pending timer
    ///   (<c>sendChanged.cancel()</c> in <c>main.ts</c>) and <c>destroy the live edit</c>.
    ///   So there is one safe rule: <c>if False, abort the switch, and tell the user or retry later.</c> In case
    ///   (1), the price of postponing is one wasted step, but the price of pushing on in case (2) is <c>an
    ///   irreversible loss of edits</c>.</para>
    /// </returns>
    /// <remarks>
    ///   Warning: <c>why it is needed</c>: the page sends <c>changed</c> debounced by ~200ms (<c>debounce</c> in
    ///   <c>web\mdeditor\src\protocol.ts</c>). If the host replaces <see cref="Markdown"/> with a new document within
    ///   those 200ms, <c>setMarkdown</c> cancels the pending timer (<c>sendChanged.cancel()</c> in <c>main.ts</c>)
    ///   and <c>the last typing never reaches the host</c>. An editor with a synchronous <c>OnChange</c> has no such
    ///   window. <c>Always call this method first, just before changing the document to another</c>, to remove that
    ///   window.
    ///   <para>Warning: <c>call order contract (keep all of it, or edits are lost even though this method is
    ///   called)</c>:
    ///   <list type="number">
    ///   <item>Call it with <see cref="OnChange"/> <c>connected</c>: collected edits are reported only through
    ///     <c>OnChange</c>. Called <c>inside</c> a section that detached it with <c>OnChange := nil</c>, the value
    ///     goes into <see cref="Markdown"/> but the app is not notified, and it is then silently overwritten by the
    ///     other value that section assigns.</item>
    ///   <item><c>Right after</c> this call returns, assign <see cref="Markdown"/> := the new document. Moving the
    ///     call after <c>Markdown :=</c> makes it meaningless.</item>
    ///   <item><c>Do not call it inside</c> an <see cref="OnChange"/> handler: reentrancy is safely ignored
    ///     (below), but calling it there is itself a sign that the order is reversed.</item>
    ///   <item>Call it <c>only at the rare moments</c> of actually switching documents: each call costs at least one
    ///     synchronous script round trip. Do not call it on key input, selection change or paint paths.</item>
    ///   </list></para>
    ///   <para>Warning: <c>reentrancy is safely ignored</c>: if a flush is already in progress (other code calling
    ///   again while the pump runs, or a call inside the <c>OnChange</c> of the <c>changed</c> just collected), it
    ///   does nothing and returns False. It is safe because the outer call is already getting the latest
    ///   value.</para>
    ///   <para>Warning: <c>implementation</c>: it calls the page's <c>window.__mdEditorFlush()</c>
    ///   (<c>web\mdeditor\src\main.ts</c>) directly with <see cref="TWebView.ExecuteScriptSync"/>. That function,
    ///   <c>only when a pending debounce is actually set</c> (<c>pending()</c>), cancels it and sends the current
    ///   markdown <c>right here and now</c>, synchronously, on the ordinary <c>changed</c> channel
    ///   (<see cref="TWebView.OnWebMessage"/>); when nothing is pending it sends nothing. <c>Without this
    ///   condition</c> every call would reserialize the document in a round trip and write it back (notation such as
    ///   emphasis and list symbols changes; see the table of other normalizations in
    ///   <c>web\mdeditor\README.md</c>), <c>marking as modified even documents the user never touched</c>.
    ///   <see cref="TWebView"/> queues the messages that arrive while this synchronous call runs and processes them
    ///   on the normal path the moment the call ends (the tail of the outermost call, see the
    ///   <c>FSyncScriptDepth</c> description), so if there was a pending edit, <see cref="Markdown"/> and
    ///   <see cref="OnChange"/> are already up to date when this method returns. It <c>does not wait for the timer
    ///   to fire by itself</c>: sleeping with <c>Promise</c>+<c>setTimeout</c> until the debounce ends would give no
    ///   guarantee that the waiting time really acts as a barrier. The response itself is a small acknowledgment
    ///   string without the text (<c>'true'</c>), so it is unrelated to the 4096-character buffer limit of
    ///   <see cref="TWebView.ExecuteScriptSync"/> (the text goes on the <c>OnWebMessage</c> channel, which has no
    ///   length limit). Warning: when deciding the return value, the <c>Boolean</c> of <c>ExecuteScriptSync</c>
    ///   alone is not enough: if the script throws, WebView2 gives the string <c>"null"</c> (4 characters), which
    ///   also has length &gt; 0 and counts as <c>True</c>. So it also checks that the returned string is exactly
    ///   <c>'true'</c> (this is where the failure shows when an old bundle has no
    ///   <c>window.__mdEditorFlush</c>).</para>
    ///   <para>Warning: <c>preventing reentrancy contamination (docToken)</c>: <c>ExecuteScriptSync</c> <c>pumps
    ///   messages</c> while waiting (<c>WebViewContext::ExecuteScriptSync</c> takes and dispatches all messages of
    ///   the thread with <c>PumpWaitForEvent</c>, and that native implementation offers no way to stop it). In that
    ///   short gap another message can run app code and <c>the host can switch to another document</c>; then the
    ///   <c>changed</c> of the old document that this call was waiting for could arrive after the new document was
    ///   pushed and overwrite its content. So each <c>setMarkdown</c> to the page issues a new internal document
    ///   mark (<c>docToken</c>) and sends it along; the page keeps it as the mark of the document loaded now and
    ///   returns it with every <c>changed</c>, and a <c>changed</c> with a different mark is discarded. As a result,
    ///   even if the document is switched by reentrancy, the <c>contamination</c> where <c>content</c> of the old
    ///   document is written into the new one is structurally blocked.</para>
    ///   <para>Warning: <c>but what is discarded is not stale content but <u>real unsaved edits</u> of document
    ///   A</c>: as the price of preventing contamination, those edits <c>go nowhere and disappear</c>. The mark is
    ///   an opaque serial number used only inside the component, so even if the host were told on discard that "this
    ///   content belonged to document A", the app could not know which logical document it now tracks that A
    ///   corresponds to. <c>So there is only one practical way to prevent this loss: the call order contract above
    ///   (always call first, just before changing the document).</c> Called per the contract, the exposure window
    ///   narrows to the duration of this one synchronous call (about one script round trip). And <c>WebView2 does
    ///   not document a guaranteed relative order of the script completion event and the web message event</c>: if
    ///   the web message arrives <u>after</u> the inner pump loop has emptied the queue, this method can return
    ///   <c>True</c> having collected nothing, and the late <c>changed</c> is discarded for a <c>docToken</c>
    ///   mismatch. This is a low-probability residual race.</para>
    ///   <para>Warning: <c>the remaining risk</c>: this is in the end a synchronous wait in
    ///   <see cref="TWebView.ExecuteScriptSync"/>, and the risk that brings (the pump above) remains: if the pump
    ///   dispatches a form destruction message while waiting (e.g. <c>CM_RELEASE</c> of <c>TCustomForm.Release</c>),
    ///   an already freed control may be touched after returning. A <c>CloseQuery</c> defense does not cover
    ///   <c>Application.Terminate</c>, <c>WM_QUERYENDSESSION</c> or a parent calling <c>Free</c> on this form at an
    ///   arbitrary time: <c>do not use it where the form can be freed while this method runs (such as a structure
    ///   where the parent can delete the child at any time).</c></para>
    /// </remarks>
    function  FlushPendingChanges: Boolean;
    /// <summary>Inserts one image at the cursor (replaces the selection, if any).</summary>
    /// <param name="AMarkdown">Markdown source that stays in the file as is
    ///   (e.g. <c>![screenshot](note.assets/image-001.png)</c>). If empty, nothing happens.</param>
    /// <param name="ARelativePath">The <c>relative</c> path written in that markdown. The page builds the absolute
    ///   URL to display from <see cref="DocumentFolder"/>.</param>
    /// <param name="AAltText">Alternative text. <c>Do not leave it empty</c> (accessibility).</param>
    /// <returns>True if sent to the page. False during <see cref="ReadOnly"/> or before <see cref="Ready"/>.</returns>
    /// <remarks>
    ///   Warning: <c>this component does not create files.</c> Where and under what name to write the image is up to
    ///   the host app, which knows the document; here only the markdown pointing to an already created file is put
    ///   into the text.
    ///   <para>Warning: <c>it differs from <see cref="PasteFromClipboard"/>, which inserts as literal text: do not
    ///   swap them.</c> Putting <c>![alt](path)</c> through the <c>insertText</c> path makes the markdown serializer
    ///   escape <c>[</c> and <c>]</c>, leaving <c>!\[alt\](path)</c> in the file: not just an invisible image but <c>a
    ///   broken file</c>. That is why there is a separate image path.</para>
    ///   <para>Warning: <c>it is asynchronous</c>: <see cref="Markdown"/> and <see cref="OnChange"/> are updated by
    ///   the following <c>changed</c> (debounced by ~200ms).</para>
    /// </remarks>
    function  InsertImage(const AMarkdown, ARelativePath, AAltText: string): Boolean;
    /// <summary>Checks whether the WebView2 runtime is installed on this computer.</summary>
    /// <remarks>
    ///   It is a <c>class function</c>, so you can ask with <c>TMarkdownEditor.IsRuntimeInstalled</c> without an
    ///   editor instance: used when the app decides, before creating the editor (putting it on a form), whether to
    ///   show an installation notice first. Internally it just forwards
    ///   <see cref="TWebView.IsRuntimeInstalled"/> (its handling of the delayed load exception applies too: False
    ///   without an exception even if the DLL is missing).
    ///   <para>Warning: <c>this, <see cref="Ready"/> and <see cref="RuntimeMissing"/> answer different questions: do
    ///   not swap them.</c> This method asks "is the runtime installed on this computer" (OS state, independent of
    ///   instances). <see cref="RuntimeMissing"/> asks "did this particular instance actually fail to find the
    ///   runtime and so could not bring up the editor", and <see cref="Ready"/> asks "can that instance exchange
    ///   documents right now" (False while the page is loading even with the runtime present).</para>
    /// </remarks>
    class function IsRuntimeInstalled: Boolean;
    /// <summary>Inserts the Windows clipboard text at the cursor (replaces the selection, if any).</summary>
    /// <returns>True if the clipboard had text and it was sent to the page. False during <see cref="ReadOnly"/>,
    ///   before ready, or if the clipboard has no text.</returns>
    /// <remarks>
    ///   Warning: <c>the host (this component) reads the clipboard</c>; for the reason see
    ///   <see cref="CopyToClipboard"/>. The page only inserts the string it receives.
    ///   <para>Warning: <c>it goes in literally: it is not reinterpreted as markdown.</c> Pasting <c>**bold**</c>
    ///   shows the asterisks, not bold text. This keeps a stray <c>*</c> or <c>-</c> in the clipboard from turning
    ///   into formatting and <c>silently changing the text the user copied</c> (the same decision as the page's
    ///   <c>transformPastedText: false</c>). To move content with formatting inside the editor, use
    ///   <c>Ctrl+C</c>/<c>Ctrl+V</c>: the page (browser) handles that path directly and formatting is
    ///   preserved.</para>
    ///   <para>Multiline text goes in as one paragraph per line (inside a code block, the line breaks stay as is).
    ///   CRLF is converted to LF.</para>
    ///   <para>Warning: <c>it is asynchronous</c>: it only sends the message and returns. The change appears after
    ///   the page processes it, and <see cref="Markdown"/> and <see cref="OnChange"/> are updated by the following
    ///   <c>changed</c> (debounced by ~200ms).</para>
    /// </remarks>
    function  PasteFromClipboard: Boolean;
    /// <summary>Prints the document being edited: the browser's print preview appears.</summary>
    /// <returns>True if the print command was sent to the page. False before <see cref="Ready"/>.</returns>
    /// <remarks>
    ///   Warning: <c>the page is what actually calls printing</c> (<c>window.print()</c>); this method only sends the
    ///   command. So printer selection, paper, margins and preview are all handled by the <c>WebView2 (Edge) print
    ///   window</c>, and this component is not involved. The app need not show its own "printer setup" dialog.
    ///   <para>Warning: <c>the printed look is decided by the page's <c>@media print</c> rules</c>
    ///   (<c>web\mdeditor\src\style.css</c>). Editing chrome (find highlight, selection border) is left out, and code
    ///   block backgrounds and table borders are kept with <c>print-color-adjust: exact</c>: without it the browser
    ///   removes background colors entirely.</para>
    ///   <para>Warning: <c>True means "sent", not "the dialog appeared".</c> The browser shows the window and the
    ///   result does not come back to the host: there is no way to know. A very old WebView2 runtime has no print
    ///   preview at all and <c>window.print()</c> is <c>silently ignored with no exception or error</c>, and this
    ///   method is still True then. If such environments must be supported, there is another route through native
    ///   <c>ICoreWebView2_16.ShowPrintUI</c> (not in <c>lumiwebview.dll</c> now).</para>
    ///   <para>Warning: works during <see cref="ReadOnly"/> too: printing does not change the document
    ///   (treated like <see cref="SelectAll"/>).</para>
    ///   <para>Warning: <c>no collecting (<see cref="FlushPendingChanges"/>) is needed</c>: printing captures the
    ///   <c>page's screen</c> as is, not the <see cref="Markdown"/> held by the host. Just typed characters are
    ///   already on that screen.</para>
    /// </remarks>
    function  Print: Boolean;
    /// <summary>Redoes an undone edit.</summary>
    /// <remarks>Does nothing during <see cref="ReadOnly"/>. It is asynchronous
    ///   (see the same item of <see cref="PasteFromClipboard"/>).</remarks>
    procedure Redo;
    /// <summary>Replaces <c>all</c> matches in the whole document.</summary>
    /// <param name="AText">Text to find. If empty, nothing happens.</param>
    /// <param name="AReplaceWith">Text to put in. An empty string means delete.</param>
    /// <param name="AMatchCase">If True, case sensitive.</param>
    /// <returns>True if sent to the page. False during <see cref="ReadOnly"/> or before <see cref="Ready"/>.</returns>
    /// <remarks>
    ///   Warning: replaces in <c>one transaction</c>: a single undo (<see cref="Undo"/>) brings everything back.
    ///   <para>Warning: <c>it is asynchronous</c>: <see cref="Markdown"/> and <see cref="OnChange"/> are updated by
    ///   the following <c>changed</c> (debounced by ~200ms). If you save right after replacing, call
    ///   <see cref="FlushPendingChanges"/> first (the app's save gate already does so).</para>
    ///   <para>Warning: <c>it does not return how many were replaced.</c> If you need to know, read
    ///   <see cref="FindMatchCount"/> <c>before</c> calling: after replacing, the value is 0 (or, if the replacement
    ///   contains the searched text, that many).</para>
    /// </remarks>
    function  ReplaceAll(const AText, AReplaceWith: string; AMatchCase: Boolean): Boolean;
    /// <summary>Replaces the <c>one</c> highlighted now and moves on to the next.</summary>
    /// <param name="AText">Text to find. If empty, nothing happens.</param>
    /// <param name="AReplaceWith">Text to put in.</param>
    /// <param name="AMatchCase">If True, case sensitive.</param>
    /// <returns>The same contract as <see cref="ReplaceAll"/>.</returns>
    /// <remarks>
    ///   If nothing has been found yet, it finds first and then replaces the first one: there is no state where
    ///   pressing replace right away does nothing.
    ///   <para>Warning: <c>if the replacement contains the searched text, it goes round in place</c>
    ///   (e.g. <c>a</c> to <c>aa</c>). All editors behave so, so it is not blocked here;
    ///   <see cref="ReplaceAll"/> finishes in one pass and is unaffected.</para>
    ///   <para>Warning: the inserted text <c>inherits the formatting (marks)</c> of the replaced place: replacing
    ///   bold text leaves it bold.</para>
    /// </remarks>
    function  ReplaceCurrent(const AText, AReplaceWith: string; AMatchCase: Boolean): Boolean;
    /// <summary><c>Asks</c> for the current text to be converted to HTML: the result comes in
    ///   <see cref="OnExportHtml"/>.</summary>
    /// <param name="AFormat">Kind (<see cref="TMarkdownExportFormat"/>).</param>
    /// <remarks>Warning: if no handler is assigned, nothing happens. Works in read-only too: exporting does not
    ///   change the document.</remarks>
    procedure RequestExportHtml(AFormat: TMarkdownExportFormat);
    /// <summary>Saves what is visible now to a <c>PDF file</c>.</summary>
    /// <param name="AFileName">Path of the file to write.</param>
    /// <returns>True on success.</returns>
    /// <remarks>Warning: <c>it is synchronous and blocks up to 30 seconds</c> (<see cref="TWebView.PrintToPdf"/>).
    ///   Warning: <c>editing marks</c> such as find highlights do not appear: the page's <c>@media print</c> removes
    ///   them, and it goes out on a white background even with a dark theme.</remarks>
    function  ExportToPdf(const AFileName: string): Boolean;
    /// <summary>Deletes the selection: <c>the clipboard is not touched</c>.</summary>
    /// <remarks>
    ///   Warning: this is the whole difference from <see cref="CutToClipboard"/>: cut overwrites what is on the
    ///   clipboard, but this leaves it. It is for places that need deletion without losing what was copied
    ///   ("delete" in the edit menu).
    ///   Warning: does nothing during <see cref="ReadOnly"/>, or when nothing is selected.
    ///   It is asynchronous (see the same item of <see cref="PasteFromClipboard"/>).
    /// </remarks>
    procedure DeleteSelection;
    /// <summary>Selects the whole document.</summary>
    /// <remarks>Works during <see cref="ReadOnly"/> too: selecting does not change the document, and you must select
    ///   before copying.</remarks>
    procedure SelectAll;
    // IEditTarget: lets the standard edit actions of toolbars and menus reach this editor too.
    /// <summary>True if cut is possible.</summary>
    function  CanCut: Boolean;
    /// <summary>True if it can copy.</summary>
    function  CanCopy: Boolean;
    /// <summary>True if it can paste.</summary>
    function  CanPaste: Boolean;
    /// <summary>True if it can delete.</summary>
    function  CanDelete: Boolean;
    /// <summary>True if it can select all.</summary>
    function  CanSelectAll: Boolean;
    /// <summary>Cuts.</summary>
    procedure EditCut;
    /// <summary>Copies.</summary>
    procedure EditCopy;
    /// <summary>Pastes.</summary>
    procedure EditPaste;
    /// <summary>Deletes.</summary>
    procedure EditDelete;
    /// <summary>Selects all.</summary>
    procedure EditSelectAll;
    // IUndoTarget: CanUndo and CanRedo are properties, so the contract methods are connected under other names.
    function  IUndoTarget.CanUndo = UndoTargetCanUndo;
    function  IUndoTarget.CanRedo = UndoTargetCanRedo;
    /// <summary>True if there is an edit to undo.</summary>
    function  UndoTargetCanUndo: Boolean;
    /// <summary>True if there is an edit to redo.</summary>
    function  UndoTargetCanRedo: Boolean;
    /// <summary>Undoes the last edit.</summary>
    procedure EditUndo;
    /// <summary>Redoes the undone edit.</summary>
    procedure EditRedo;
    /// <summary>Whether the find command can be done (IFindTarget).</summary>
    function  CanFind(ACommand: TFindCommand): Boolean;
    /// <summary>Performs the find command (IFindTarget).</summary>
    procedure ExecuteFind(ACommand: TFindCommand);
    /// <summary>Whether the format command can be done (IFormatTarget). Underline and alignment, which markdown lacks,
/// are False.</summary>
    function  CanFormat(ACommand: TFormatCommand): Boolean;
    /// <summary>False: the page does not report the formatting at the cursor (IFormatTarget).</summary>
    function  HasFormat(ACommand: TFormatCommand): Boolean;
    /// <summary>Applies or removes formatting (IFormatTarget).</summary>
    procedure ExecuteFormat(ACommand: TFormatCommand);
    /// <summary>Inserts a table <c>of a given size</c> at the cursor.</summary>
    /// <param name="ARows">Number of rows <c>including</c> the header row (1~100; clipped if outside).</param>
    /// <param name="ACols">Number of columns (1~100; clipped if outside).</param>
    /// <remarks>
    ///   Warning: does the same as <c>TableCommand(mdtInsert)</c> but <c>the size can be set</c>: that one inserts at
    ///   the default size (3×3).
    ///   <para>Warning: <c>it is asynchronous</c>: it sends and returns. The result comes in
    ///   <see cref="OnChange"/>.</para>
    ///   <para>Warning: to ask the user for the size, use <c>PickTableSize</c> of <c>Vcl.TableSizePicker</c>: it
    ///   pops up an MS Word style grid.</para>
    /// </remarks>
    procedure InsertTable(ARows, ACols: Integer);
    /// <summary>Inserts at the cursor, <c>interpreting the markdown</c> (snippets and formatted fragments).</summary>
    /// <param name="AMarkdown">Markdown source to insert. If empty, nothing happens.</param>
    /// <returns>True if sent. False before ready or in read-only.</returns>
    /// <remarks>
    ///   Warning: <c>this is the exact opposite of <see cref="PasteFromClipboard"/> and <c>insertText</c>: do not
    ///   swap them.</c> Those insert the received text <c>literally</c> (so that a stray <c>**</c> in the clipboard is
    ///   not mistaken for formatting, which is right for them). This one receives <c>markdown made to be used as
    ///   formatting</c>, so interpreting it is right: a table must go in as a table and a list as a list, to show
    ///   immediately in place.
    ///   <para>Warning: inserted as literal text it <c>breaks the file</c> on save: the markdown serializer's
    ///   <c>esc()</c> escapes <c>|</c> and <c>[</c>, leaving the table full of <c>\|</c>
    ///   (the same kind as with <see cref="InsertImage"/>).</para>
    ///   <para>Warning: <c>it is asynchronous</c>: the result comes in <see cref="OnChange"/>.</para>
    /// </remarks>
    function  InsertMarkdown(const AMarkdown: string): Boolean;
    /// <summary>Inserts text <c>as one code block</c>.</summary>
    /// <param name="AText">Text to insert. Line breaks stay as <c>content</c> inside the code block.</param>
    /// <param name="ALanguage">Language name to write on the fence. <c>Leave empty if not sure</c>.</param>
    /// <returns>True if sent. False before ready, in read-only, or if the text is empty.</returns>
    /// <remarks>
    ///   Warning: <c>pasting as text cannot produce this</c>: that makes a paragraph per line and scatters the code
    ///   into the body. So there is a separate route.
    ///   <para>Warning: the language name must be one highlight.js knows to get highlighting. An unknown name is
    ///   drawn without highlighting, and a <c>wrong name</c> paints unrelated words in keyword color; so an empty
    ///   string when unknown is the right default.</para>
    ///   <para>Warning: <c>it is asynchronous</c>: the result comes in <see cref="OnChange"/>.</para>
    /// </remarks>
    function  InsertCodeBlock(const AText, ALanguage: string): Boolean;
    /// <summary>Runs one table command (insert table, edit table, add or delete rows and columns).</summary>
    /// <param name="ACommand">Command to run.</param>
    /// <remarks>
    ///   Does nothing before ready or during <see cref="ReadOnly"/>. The page checks the same condition once more
    ///   (double defense against races).
    ///   <para>Warning: <c>it is asynchronous</c>: it sends and returns. The result comes in
    ///   <see cref="OnChange"/>.</para>
    ///   <para>Warning: except <c>mdtInsert</c>, the commands mean something only when the cursor is <c>inside an
    ///   editable table</c> (<see cref="IsInTable"/>). <c>mdtMakeEditable</c> means something only when the cursor
    ///   points at a <c>read-only table</c> (<see cref="IsOnRawTable"/>). Called elsewhere they silently do nothing,
    ///   so the host must disable menus with those two properties to avoid "clicked but nothing happens".</para>
    ///   <para>Warning: <c>column widths are not saved.</c> Markdown syntax has no place to write widths, so widths
    ///   adjusted by dragging with the mouse are recalculated from the content when the document is reopened.</para>
    /// </remarks>
    procedure TableCommand(ACommand: TMarkdownTableCommand);
    /// <summary>Undoes the last edit.</summary>
    /// <remarks>Does nothing during <see cref="ReadOnly"/>. It is asynchronous
    ///   (see the same item of <see cref="PasteFromClipboard"/>).</remarks>
    procedure Undo;
    /// <summary>Whether there is something to <see cref="Redo"/> now (used to enable menus and toolbars).</summary>
    /// <remarks>
    ///   Warning: <c>it holds the value the page reported</c>: it does not ask; the page pushes it with
    ///   <c>editState</c> <c>only on change</c> (sending on every key input would make the host redraw menus
    ///   constantly). So it can differ from reality for a very short time.
    ///   <para>Warning: <c>before <see cref="Ready"/> it is always False</c>: that means "not known yet", not
    ///   "nothing to do". It is right that the menu is disabled meanwhile (if undo were enabled before the editor is
    ///   even up, clicking would do nothing).</para>
    /// </remarks>
    property CanRedo: Boolean read FCanRedo;
    /// <summary>Whether there is something to <see cref="Undo"/> now (used to enable menus and toolbars).</summary>
    /// <remarks>The same contract as <see cref="CanRedo"/>: see its description.</remarks>
    property CanUndo: Boolean read FCanUndo;
    /// <summary>Folder where the document being edited lives: the base for displaying <c>relative path images</c> in
    ///   the text. If an empty string, relative path images appear broken.</summary>
    /// <remarks>
    ///   Warning: <c>why it is needed</c>: the editor page runs from the bundle origin, so putting
    ///   <c>![](note.assets/a.png)</c> into <c>&lt;img src&gt;</c> as is looks for it <c>in the bundle</c> and always
    ///   fails: the file sits fine next to the document but only a broken image shows. Yet an absolute path cannot be
    ///   written in the markdown (that text stays in the file).
    ///   So this folder is mapped to a WebView2 virtual host, and <c>only the URL used on screen</c> is made absolute
    ///   with it. The text left in the file is always the relative path as is.
    ///   <para>Warning: <c>set it right after opening a document or "save as"</c>: set it <c>before</c> assigning
    ///   <see cref="Markdown"/> so that the document's images show from the start. Changing it later does not
    ///   recompute images already on screen (it takes effect at the next <see cref="Markdown"/> assignment).</para>
    ///   <para>Warning: the page can read only <c>under</c> this folder. The browser normalizes <c>..</c> in URLs
    ///   before it reaches the mapping, so it cannot escape the folder.</para>
    /// </remarks>
    property DocumentFolder: string read FDocumentFolder write SetDocumentFolder;
    /// <summary>URL to be the base of relative paths when the document came <c>from the web</c> (please end it with
    /// <c>/</c>).</summary>
    /// <remarks>
    ///   Warning: <c>a document opened by URL has no folder</c>: <see cref="DocumentFolder"/> is a device that maps a
    ///    local folder to a virtual host and cannot be used here. Left alone, all <c>relative path images</c> such as
    ///    <c>![](docs/a.png)</c> in that document <c>break</c>, even though they are fine on the origin server (e.g.
    ///    opening a GitHub README by URL).
    ///   <para>Warning: if this value is set, it is used <c>before</c> <see cref="DocumentFolder"/>.
    ///    A document cannot be a file and a web document at once, so the two never conflict.</para>
    ///   <para>Warning: <c>the text left in the file does not change</c>: absolutizing applies only to the URL used
    ///    on screen (the same convention as <see cref="DocumentFolder"/>).</para>
    /// </remarks>
    property DocumentBaseUrl: string read FDocumentBaseUrl write SetDocumentBaseUrl;
    /// <summary><c>Which one</c> is highlighted now, counting from 1. 0 means there is no current one.</summary>
    /// <remarks>The same contract as <see cref="FindMatchCount"/>: see its description.</remarks>
    property FindCurrentIndex: Integer read FFindCurrentIndex;
    /// <summary>Number the last find located in the document (used to draw "3 / 12" on the bar).</summary>
    /// <remarks>
    ///   Warning: <c>it holds the value the page reported</c>: the same structure as <see cref="CanUndo"/>, so <c>right
    ///   after</c> <see cref="Find"/> returns it is <c>still the old value</c>. The actual update is when
    ///   <see cref="OnFindResult"/> fires.
    ///   <para>Warning: the count changes when the user types, so this value changes too.</para>
    /// </remarks>
    property FindMatchCount: Integer read FFindMatchCount;
    /// <summary>Whether the cursor is inside an <c>editable</c> table (used to enable row and column
/// commands).</summary>
    /// <remarks>
    ///   Warning: <c>it holds the value the page reported</c>: the same contract as <see cref="CanUndo"/>, so the page
    ///   pushes it with <c>editState</c> <c>only on change</c>. However, this value changes <c>just by moving the
    ///   cursor</c>, so it comes not only when the document changes but also when the selection moves.
    ///   <para>Warning: <c>before <see cref="Ready"/> it is always False</c>: it means "not known yet", not "not in
    ///   a table".</para>
    /// </remarks>
    property IsInTable: Boolean read FInTable;
    /// <summary>Whether the cursor points at a <c>read-only table</c> (a table holding its source as is): the condition
    ///   for enabling <c>mdtMakeEditable</c>.</summary>
    /// <remarks>The same contract as <see cref="IsInTable"/>: see its description.
    ///   <para>Warning: the two are never True at once: a table is either read-only or editable.</para></remarks>
    property IsOnRawTable: Boolean read FOnRawTable;
    /// <summary>Whether <c>something is selected</c> now (not an empty cursor).</summary>
    /// <remarks>
    ///   Warning: the condition for enabling cut, copy and delete. The same contract as <see cref="IsInTable"/>, so
    ///   the page pushes it with <c>editState</c> <c>only on change</c>.
    ///   Warning: <c>with an old bundle it is always True</c>: that bundle does not send this value, so keeping it on
    ///   the blocking side (False) would lock the three forever and kill the whole menu.
    /// </remarks>
    property HasSelection: Boolean read FHasSelection;
    /// <summary>Line where the cursor is (from 1). <c>0 means not known yet</c>.</summary>
    /// <remarks>
    ///   Warning: <c>it is a screen line, not a markdown source line</c>: in an editor that edits what you see, the
    ///   "line" the user counts is the order of <c>blocks</c> such as paragraphs and list items. Giving source line
    ///   numbers would diverge from the screen in tables or code blocks and be more confusing.
    ///   Warning: the same contract as <see cref="IsInTable"/>, so it updates just by moving the cursor.
    /// </remarks>
    property CaretLine: Integer read FCaretLine;
    /// <summary>Which column the cursor is at within that block (from 1). <c>0 means not known yet</c>.</summary>
    property CaretColumn: Integer read FCaretColumn;
    /// <summary>Whether the editor is ready so that Markdown can be assigned.</summary>
    /// <remarks>
    ///   Warning: until the page completes the <c>ready</c> handshake this stays False even if
    ///   <see cref="RuntimeMissing"/> is False (the runtime exists): navigation and initialization are asynchronous,
    ///   so it takes time to become True. To tell "unusable because there is no runtime", look at
    ///   <see cref="RuntimeMissing"/> instead (waiting one tick right after the form shows is enough; no need to wait
    ///   for the page to load).
    /// </remarks>
    property Ready: Boolean read FReady;
    /// <summary>Whether the page has <c>not yet finished building</c> the pushed document.</summary>
    /// <remarks>
    ///   <para>It becomes True the moment <see cref="Markdown"/> is set, and when the page returns that document's
    ///   state it becomes False and <see cref="OnDocumentLoaded"/> fires.</para>
    ///   <para>Warning: <c>a long document takes several seconds here</c>, because parsing markdown and building the
    ///   document tree happens on the page side. The host UI <c>does not stop</c> meanwhile (the web view does the
    ///   work), so you can show a busy indicator, and you <c>should</c>: otherwise the user sees an empty editor for
    ///   a long while.</para>
    ///   <para>Warning: <c><u>do not wait</u> for this value to drop.</c> A wait loop pumps messages inside and causes
    ///   reentrancy. Use <see cref="OnDocumentLoaded"/>.</para>
    ///   <para>Warning: if the page cannot answer (bundle error, runtime problem), it <c>stays True forever</c>: the
    ///   side showing the indicator must also set a time limit.</para>
    /// </remarks>
    property Loading: Boolean read FLoading;
    /// <summary>Whether to show the document outline <c>inside</c> the editor.</summary>
    /// <remarks>
    ///   <para>Warning: <c>the page draws the outline; the host does not.</c> The page already has the document tree
    ///   and need not parse headings again, and scrolling to a clicked place and highlighting the section being viewed
    ///   work only there. If the host counted the source separately and exchanged "the Nth heading", it would rest on
    ///   <c>the assumption that both counts agree</c>, and the day one side's rule changes it would jump to the wrong
    ///   place <c>without any error</c>.</para>
    ///   <para>Warning: if set before ready, it is stored and sent when ready: setting it at the moment a tab opens is
    ///   not lost.</para>
    ///   <para>Warning: <c>it is per editor</c>. To use it as an app-wide setting, the host must set the same value on
    ///   all open editors.</para>
    /// </remarks>
    property OutlineVisible: Boolean read FOutlineVisible write SetOutlineVisible;
    /// <summary>Whether this instance could not find the WebView2 runtime and so could not bring up the
/// editor.</summary>
    /// <remarks>
    ///   Warning: <c>why it is needed</c>: with this value the app decides whether, on save, to write the file back as
    ///   is or to use the value the editor returned (without a runtime there is no page at all, so
    ///   <see cref="Markdown"/> stays fixed at the source that was read; the editor has no way to change it). If this
    ///   judgment is silently wrong, the user's file changes.
    ///   <para>Warning: <c>do not peek at the internal <c>Enabled</c>.</c> <c>CreateWnd</c> setting
    ///   <c>Enabled := False</c> when the runtime is not installed is an internal side effect for drawing the D2D
    ///   installation notice (see <see cref="Paint"/>), not a public contract: the app may change <c>Enabled</c> for
    ///   other reasons, and if the field name or drawing method changes, that workaround silently breaks. This
    ///   property is the public way to make that judgment.</para>
    ///   <para>Warning: <c>before the handle is created (before <c>CreateWnd</c> runs) it is always False</c>: that
    ///   does not mean "the runtime exists" but "not judged yet". Read it one tick (e.g. <c>PostMessage</c>) after
    ///   showing the form: right after the constructor there is no handle, so it is not settled yet.</para>
    ///   <para>At design time (<c>csDesigning</c>) no judgment is made at all, so it is always False.</para>
    /// </remarks>
    property RuntimeMissing: Boolean read FNoRuntime;
  published
    /// <summary>Folder to read the bundle from. If empty, package resources are used (default).</summary>
    /// <remarks>A door for reloading during development or replacing at run time.</remarks>
    property BundleDir: string read FBundleDir write SetBundleDir;
    /// <summary>Text of the <c>last heading</c> that passed the top of the screen. An empty string when looking above
/// it.</summary>
    /// <remarks>Warning: used to <c>move to the same section</c> when returning to the source view: the opposite
    ///   direction of <see cref="ScrollToPlace"/>, with the same rule (matched by text, not line number).
    ///   <para>Warning: it is the <c>scroll position, not the cursor</c>. What the user does in a preview is
    ///   <c>scrolling</c>, not moving the cursor, so using the section holding the cursor (<c>editState</c>) would
    ///   leave the value stuck. So the page pushes it with <c>viewPlace</c> <c>on every scroll</c>.</para>
    ///   <para>Warning: failing to find the heading is common, so look at <see cref="ActivePlaceRatio"/> too.</para></remarks>
    property ActiveHeadingText: string read FActiveHeadingText;
    /// <summary>Level of that heading (1~6). 0 if none.</summary>
    property ActiveHeadingLevel: Integer read FActiveHeadingLevel;
    /// <summary>Which one among the headings with the same (level, text) (from 0).</summary>
    property ActiveHeadingOrdinal: Integer read FActiveHeadingOrdinal;
    /// <summary><c>Ratio</c> (0~1) the preview is scrolled. Used when the heading is not found.</summary>
    /// <remarks>Warning: it comes along <c>even when there is a heading</c>: documents without headings, or viewing
    ///   above the first heading, are common, and leaving things as they are because it is unknown would leave the
    ///   screen at the wrong place.</remarks>
    property ActivePlaceRatio: Double read FActivePlaceRatio;
    /// <summary><c>Zoom ratio</c> (%) of the preview screen. Default 100.</summary>
    /// <remarks>
    ///   Warning: passed to the web view's <c>ZoomFactor</c> as is: the same as the browser's Ctrl+wheel zoom, so not
    ///   only text but images, tables and diagrams grow too.
    ///   <para>Warning: <c>it may be given before ready</c>: the web view holds the value and applies it when
    ///   created.</para>
    ///   <para>Warning: it does not go below 10: passing 0 would make the screen disappear, and the web view does not
    ///   filter that.</para>
    /// </remarks>
    property ZoomPercent: Integer read FZoomPercent write SetZoomPercent default 100;
    /// <summary>Font stack of the preview <c>body</c>. If empty, the page default is used.</summary>
    /// <remarks>
    ///   Warning: takes <c>a CSS <c>font-family</c> as is</c>: one name is fine, or a stack like
    ///   <c>'D2Coding', 'Malgun Gothic', sans-serif</c>.
    ///   Warning: <c>leaving it empty differs from giving a nonexistent name.</c> Empty keeps the page's fallback
    ///   fonts; a nonexistent name makes the browser look further and fall back to its own default font: listing just
    ///   one font without Hangul makes <c>only the Hangul come out in another font</c>.
    ///   Warning: it <c>does not apply</c> to code blocks: they must be fixed pitch.
    /// </remarks>
    property BodyFontName: string read FBodyFontName write SetBodyFontName;
    /// <summary>Font size of the preview body (<c>px</c>). 0 means the page default (14px).</summary>
    /// <remarks>Warning: it is <c>px</c>, not pt: all other sizes of the page are multiples (em) of this value, so
    ///   taking pt and converting would throw the multiples off.</remarks>
    property BodyFontSize: Integer read FBodyFontSize write SetBodyFontSize default 0;
    /// <summary>Color of <c>keywords</c> in code blocks. <c>TColors.SysNone</c> (default) uses the page's default
/// palette.</summary>
    /// <remarks>
    ///   Warning: <c>these six exist to match the colors of the source view and the preview</c>. The preview paints
    ///   with highlight.js tokens and the source view with editor highlight definitions; their palettes differ, so
    ///   left alone the same code looks two colors. The host <c>sends down its own colors</c> to make one side the
    ///   reference.
    ///   <para>Warning: <c>why six</c>: the page's highlight rules group dozens of highlight.js tokens into these six
    ///   kinds (<c>--md-syn-*</c>). Splitting finer needs the page rules split first.</para>
    ///   <para>Warning: <c>TColors.SysNone</c> is <c>not sent</c>: a consumer that gives no value uses the page's
    ///   default palette. Giving only some changes only those.</para>
    /// </remarks>
    property SyntaxKeywordColor: TColor read FSyntaxKeywordColor write SetSyntaxKeywordColor default TColors.SysNone;
    /// <summary>Color of <c>strings and regular expressions</c> in code blocks. See
/// <see cref="SyntaxKeywordColor"/>.</summary>
    property SyntaxStringColor: TColor read FSyntaxStringColor write SetSyntaxStringColor default TColors.SysNone;
    /// <summary>Color of <c>numbers, symbols and meta</c> in code blocks. See
/// <see cref="SyntaxKeywordColor"/>.</summary>
    property SyntaxNumberColor: TColor read FSyntaxNumberColor write SetSyntaxNumberColor default TColors.SysNone;
    /// <summary>Color of <c>comments</c> in code blocks. See <see cref="SyntaxKeywordColor"/>.</summary>
    property SyntaxCommentColor: TColor read FSyntaxCommentColor write SetSyntaxCommentColor default TColors.SysNone;
    /// <summary>Color of <c>function and class names</c> in code blocks. See <see cref="SyntaxKeywordColor"/>.</summary>
    property SyntaxNameColor: TColor read FSyntaxNameColor write SetSyntaxNameColor default TColors.SysNone;
    /// <summary>Color of <c>attribute, variable and tag names</c> in code blocks. See
/// <see cref="SyntaxKeywordColor"/>.</summary>
    property SyntaxAttributeColor: TColor read FSyntaxAttributeColor write SetSyntaxAttributeColor default TColors.SysNone;
    /// <summary>Content being edited (markdown).</summary>
    /// <remarks>
    ///   Warning: a value assigned before <see cref="Ready"/> is kept and applied the moment the page sends
    ///   <c>ready</c>.
    ///   <para>Warning: once the user edits even once (<see cref="OnChange"/> fires), this value always has LF line
    ///   breaks: the <c>changed</c> body the page returns is always LF (round-trip normalization). Even if you assigned
    ///   CRLF, it stays that value until edited.</para>
    ///   <para>Warning: it is <c>published</c> but <c>stored False</c>: it is run-time document content, so it was
    ///   kept from going wholesale into the <c>.dfm</c> when the form is saved. So <c>what you type in the object
    ///   inspector disappears when the form is reopened</c> (editing works, it just is not saved): it is a value the
    ///   app fills at run time, not a design-time value.</para>
    ///   <para>Warning: <c>assigning the same value again is not "doing nothing".</c> There is <c>no</c> same-value
    ///   guard: even with an equal value, <see cref="Modified"/> drops to False and <c>setMarkdown</c> goes to the
    ///   page again. That <c>setMarkdown</c> cancels the pending debounce (<c>sendChanged.cancel()</c> in
    ///   <c>main.ts</c>), so <c>typing not yet delivered, the cursor position and the undo history disappear</c>. Do
    ///   not reassign thinking it is the same value and therefore safe: if you must load it again, keep the contract of
    ///   calling <see cref="FlushPendingChanges"/> first.
    ///   <c>Why there is no guard</c>: skipping on an equal value would silently ignore an assignment meaning "restore
    ///   this document to the original content", so the app believes it restored while the user's edits remain on
    ///   screen. Either choice can surprise, so the <c>less silent one</c> (always act on the assignment) was kept and
    ///   its price is written here.</para>
    /// </remarks>
    property Markdown: string read FMarkdown write SetMarkdown stored False;
    /// <summary>True after the user edits. The app sets it to False when it saves.</summary>
    /// <remarks>Run-time state, so <c>stored False</c>: for the same reason as <see cref="Markdown"/>, a value set in
    ///   the designer is not left in the <c>.dfm</c>.</remarks>
    property Modified: Boolean read FModified write SetModified stored False;
    /// <summary>If True, editing is blocked.</summary>
    /// <remarks>
    ///   Sends just one <c>setReadOnly</c> message to the page: the document is not sent again, so the content being
    ///   typed, the cursor and the undo history are not touched.
    ///   <para>This value makes sense as a static form setting (e.g. placed as a read-only viewer), so unlike
    ///   <see cref="Markdown"/> and <see cref="Modified"/> it is saved to the <c>.dfm</c> with an ordinary
    ///   <c>default False</c>.</para>
    /// </remarks>
    property ReadOnly: Boolean read FReadOnly write SetReadOnly default False;

    /// <summary>Whether <c>the page receives</c> things dragged from outside (Windows Explorer, other apps). Default
/// True.</summary>
    /// <remarks>
    ///   Warning: re-exposes the inner <see cref="TWebView.AllowExternalDrop"/> as is: the app need not know there is
    ///   a web view inside.
    ///   Warning: <c>if turned off, the drop falls on the host window.</c> The <see cref="OnDropFiles"/> the page
    ///   gives is the browser's <c>File</c> object, which <c>has a name but no path</c>, while "open this file" needs
    ///   a path. Cases that need the <c>content</c>, like images, must leave it on.
    /// </remarks>
    property AllowExternalDrop: Boolean read GetAllowExternalDrop write SetAllowExternalDrop default True;

    /// <summary>Files dragged from outside are received <c>by the host directly</c> (full path). Default
/// False.</summary>
    /// <remarks>
    ///   Warning: re-exposes the inner <see cref="TWebView.AcceptHostFileDrop"/> as is.
    ///   Warning: <c>when on, the page's file drop is dead</c>: image insertion that came through
    ///   <see cref="OnDropFiles"/> no longer comes; instead a <c>path</c> comes through
    ///   <see cref="OnExternalFileDrop"/>. The host must also read images by path and handle them.
    /// </remarks>
    property AcceptHostFileDrop: Boolean read GetAcceptHostFileDrop write SetAcceptHostFileDrop default False;
    /// <summary>External file drop received by the host: the <c>full path</c> comes.</summary>
    property OnExternalFileDrop: TWebViewFilesEvent read GetOnExternalFileDrop write SetOnExternalFileDrop;

    /// <summary>Decides whether the host takes a key pressed while the editor (inner page) has focus.</summary>
    /// <param name="ASender">This component itself (<c>not the inner web view</c>: the app need not know there is a
    ///   web view inside).</param>
    /// <param name="AKey">Virtual key code (<c>VK_*</c>; letters in upper case as in <c>Ord('S')</c>).</param>
    /// <param name="AShift">Modifier keys pressed.</param>
    /// <param name="AForwardToHost">Set to True and the page does not get the key, and <c>WM_KEYDOWN</c> is delivered
    ///   to the root form window. Always False on entry.</param>
    /// <remarks>
    ///   Re-exposes the inner <see cref="TWebView.OnAcceleratorKey"/> as is, with exactly the same signature and
    ///   contract. While there is no <see cref="TWebView"/> yet (before creation, or not created because
    ///   <see cref="TWebView.IsRuntimeInstalled"/> is False), this event does not fire at all, since there is neither
    ///   a page nor a target to intercept keys then. Assigning it at any time (before creation or while running) is
    ///   safe: the value is just stored and used as of the time an actual key event arrives.
    ///   <para>Warning: <c>the default behavior is "take no key": leave it.</c> If you take keys this component uses
    ///   for editing by guessing (<c>Ctrl+B</c>, <c>I</c>, <c>C</c>, <c>V</c>, <c>X</c>, <c>Z</c>, <c>Y</c>, etc.),
    ///   WYSIWYG editing (bold, copy, paste, undo ...) silently dies. <c>The app decides what to take.</c></para>
    ///   <para>Warning: <c><c>AForwardToHost := True</c> alone is not enough.</c> That only keeps the page from
    ///   consuming the key and delivers <c>WM_KEYDOWN</c> to the root form window: <c>the form must separately have
    ///   code that actually handles the key</c> (a real <c>TAction.ShortCut</c>, or <c>KeyPreview</c> +
    ///   <c>OnKeyDown</c>). Warning: the <c>TCustomForm.IsShortCut</c> path (shortcut handling of menus and action
    ///   lists) is a <c>dead end</c>: if the key is consumed there, <c>OnKeyDown</c> is not called at all. For wiring,
    ///   follow the example in the XML doc of <see cref="TWebView.OnAcceleratorKey"/>.</para>
    ///   <para>Warning: <c>the handler runs synchronously in the middle of WebView2's key event stack.</c> Just set
    ///   <c>AForwardToHost</c> and leave at once: <c>inside it do not free forms or controls (<c>Free</c>,
    ///   <c>Release</c>, <c>Close</c>), show a modal dialog, or call <see cref="FlushPendingChanges"/>.</c> If the
    ///   form is freed there, the place the native code returns to is gone and execution continues on a freed context
    ///   (UAF); a modal loop or synchronous script call sits on top of this key event stack and creates the same
    ///   danger.</para>
    ///   <para>Warning: compare <c>AShift</c> <c>as a whole set</c>, as in <c>AShift = [ssCtrl]</c>, rather than
    ///   <c>ssCtrl in AShift</c>: looking only with <c>in</c> also intercepts combinations like
    ///   <c>Ctrl+Shift+S</c>.</para>
    /// </remarks>
    property OnAcceleratorKey: TWebViewAccelKeyEvent read FOnAcceleratorKey write FOnAcceleratorKey;
    /// <summary>Called when the editing page reports that the text changed. <see cref="Markdown"/> already holds the new
/// value.</summary>
    /// <remarks>Warning: not called when code assigns <c>Markdown</c>: it reacts only to changes sent by the
    /// page.</remarks>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    /// <summary>Files were dropped on the editing area (or its page).</summary>
    /// <param name="ASender">This component itself.</param>
    /// <param name="AItems">The dropped files. Only those whose <c>Kind</c> is <c>mdkImage</c> carry bytes in
    ///   <c>Data</c>.</param>
    /// <remarks>
    ///   Warning: <c>this component does nothing: the app decides whether to insert.</c> Where to write the file
    ///   (next to the document or in a temp folder) and how to handle an unsaved document can only be answered by the
    ///   side that knows the document. The app creates the file and then inserts it with <see cref="InsertImage"/>.
    ///   <para>Warning: <c>do not silently discard <c>mdkOther</c>.</c> The user dragged and dropped, and if nothing
    ///   happens reads it as a fault: at least leave it in the status line.</para>
    ///   <para>Warning: <c>Kind</c> may be <c>mdkImage</c> while <c>Data</c> is empty: the size limit (8MB) was
    ///   exceeded or it could not be read. <c>Size</c> lets you report that fact.</para>
    ///   <para>Warning: <c>this handler runs on the page message processing stack</c>: showing a modal dialog inside
    ///   is fine (web messages are deferred into window messages, so this is not a native callback stack like
    ///   <see cref="OnAcceleratorKey"/>). However, the message pump runs meanwhile, so on return check that this
    ///   editor and form are still alive.</para>
    /// </remarks>
    property OnDropFiles: TMarkdownDropEvent read FOnDropFiles write FOnDropFiles;
    /// <summary>The <c>right button</c> was pressed in the body: the app shows its own popup menu.</summary>
    /// <param name="ASender">This component itself.</param>
    /// <remarks>
    ///   Warning: <c>no coordinates come: use <c>Mouse.CursorPos</c>.</c> Converting the page's CSS px to screen
    ///   coordinates requires accounting for DPI and the web view zoom together, and if off, the menu appears in the
    ///   wrong place. The signal came because that spot was just pressed, so the mouse position is always the answer.
    ///   Warning: this signal means the page <c>has already blocked the browser's default menu</c>: if not assigned,
    ///   the right button does nothing.
    /// </remarks>
    property OnContextMenu: TNotifyEvent read FOnContextMenu write FOnContextMenu;
    /// <summary>The page asks to <c>put this text on the clipboard</c> (the code block's "copy").</summary>
    /// <remarks>Warning: the <c>host</c> is what touches the clipboard: the browser clipboard API depends on
    ///   permissions and focus. If not assigned, that button does nothing.</remarks>
    property OnCopyText: TMarkdownNoticeEvent read FOnCopyText write FOnCopyText;
    /// <summary>The page asks to <c>put this image on the clipboard</c> ("copy as image" of a box-drawing
/// table).</summary>
    /// <remarks>Warning: for details see <see cref="TMarkdownImageEvent"/>.</remarks>
    property OnCopyImage: TMarkdownImageEvent read FOnCopyImage write FOnCopyImage;
    /// <summary>The page <c>has finished building</c> the pushed document (<see cref="Loading"/> drops to
/// False).</summary>
    /// <remarks>
    ///   <para>This is the place to <c>take down</c> the busy indicator. For a long document it comes several seconds
    ///   after <see cref="Markdown"/> is set.</para>
    ///   <para>Warning: it comes <c>every time a document is pushed</c>: not only on opening a file but also on revert
    ///   and reload.</para>
    ///   <para>Warning: <c>it does not come if the page cannot answer.</c> Showing an indicator relying only on this
    ///   signal leaves it up forever, so the side showing it must <c>also set a time limit</c>.</para>
    ///   <para>Warning: differs from <see cref="OnReady"/>: that one is the <c>editor</c> becoming ready for the first
    ///   time, this one is <c>one document</c> being loaded.</para>
    /// </remarks>
    property OnDocumentLoaded: TNotifyEvent read FOnDocumentLoaded write FOnDocumentLoaded;
    /// <summary>The page asks to paste <c>at the current cursor position</c> (the code block's "paste").</summary>
    /// <remarks>Warning: the page has already moved the cursor: the host just handles it the same way as the menu's
    ///   "paste".</remarks>
    property OnRequestPaste: TNotifyEvent read FOnRequestPaste write FOnRequestPaste;
    /// <summary>The HTML requested by <see cref="RequestExportHtml"/> has arrived.</summary>
    /// <remarks>
    ///   Warning: <c>it is asynchronous</c>: request and arrival are separate. Converting the body to HTML in the page
    ///   is not something the host should wait for synchronously (a large document would freeze the window meanwhile),
    ///   and <c>ExecuteScriptSync</c> has a short result buffer that cannot hold text the length of the body.
    ///   Warning: if <c>AImageCount</c> is not 0, <c>images were removed</c>: tell the user.
    /// </remarks>
    property OnExportHtml: TMarkdownExportEvent read FOnExportHtml write FOnExportHtml;
    /// <summary>The find result was updated: <see cref="FindMatchCount"/> and <see cref="FindCurrentIndex"/> take new
    ///   values at this point.</summary>
    /// <remarks>
    ///   Warning: <c>there is no other way to know the result.</c> <see cref="Find"/> is asynchronous and returns only
    ///   "sent": this is the one place to tell the user "found N" or "none".
    ///   <para>Warning: <c>it fires even without calling find</c>: while a query is alive, typing changes the count,
    ///   so it reports again each time (only when the values change).</para>
    ///   <para>Warning: when the document is replaced (assigning <see cref="Markdown"/>), it fires once with count 0,
    ///   so that the host does not keep holding the old document's count.</para>
    /// </remarks>
    property OnFindResult: TMarkdownFindResultEvent read FOnFindResult write FOnFindResult;
    /// <summary>The user pasted a <c>clipboard holding an image</c>: the app takes over and handles it.</summary>
    /// <param name="ASender">This component itself.</param>
    /// <remarks>
    ///   Warning: <c>no bytes come: read them from the Windows clipboard directly.</c> The point of this design is not
    ///   to carry a bitmap of several MB as a page-to-host message. This signal means the page has already blocked the
    ///   browser's default paste (which plants a huge <c>data:</c> URL in the body), so <c>if the app does not handle
    ///   it, pasting does nothing</c>.
    ///   <para>Warning: <c>it does not come for text paste</c>: if the clipboard also has <c>text/plain</c>, the page
    ///   does not intercept and lets it pass as an ordinary paste (so that text is not lost when text and image are
    ///   carried together, as with Excel cells).</para>
    ///   <para>Warning: does not fire during <see cref="ReadOnly"/>.</para>
    /// </remarks>
    property OnImagePasteRequest: TNotifyEvent read FOnImagePasteRequest write FOnImagePasteRequest;
    /// <summary>Something came up that must be told to the user in one line (a status bar spot).</summary>
    /// <param name="ASender">This component itself.</param>
    /// <remarks>Warning: see the description of <see cref="TMarkdownNoticeEvent"/>: currently it reports <c>an edit
    ///   folded because markdown has no way to write it</c> (several paragraphs inside a table cell). Saving itself
    ///   works even if this is not handled.</remarks>
    property OnNotice: TMarkdownNoticeEvent read FOnNotice write FOnNotice;
    /// <summary>When the user <c>clicks a link</c> in the preview: comes just before opening.</summary>
    /// <remarks>
    ///   Warning: <c>need not be assigned</c>: left alone it opens in a new tab of the system default browser. To
    ///   block it or handle it in the app, set <c>AHandled := True</c>.
    ///   <para>Warning: <c>this window does not go to that address.</c> Turning the editor into a web page by clicking
    ///    a link is forbidden by design, and that stays with this feature.</para>
    ///   <para>Warning: <c>only safe forms come</c>: addresses other than <c>http</c>, <c>https</c> and <c>mailto</c>
    ///    are <c>discarded first</c> by the editor (documents come from outside, so passing <c>javascript:</c> or
    ///    <c>file:</c> as is would be a channel for a document to make this program do anything).</para>
    /// </remarks>
    property OnOpenLink: TMarkdownOpenLinkEvent read FOnOpenLink write FOnOpenLink;
    /// <summary>When the user closed the outline with the <c>close button of the outline panel</c>.</summary>
    /// <remarks>
    ///   Warning: <c>not handling this makes the menu look broken.</c> The check of "show outline" reflects a flag the
    ///    host holds, and if it closes only in the page, that flag stays on: the screen has no outline but the menu
    ///    shows it on, and the next click on "outline" becomes <c>turning it off</c>, so nothing happens.
    ///   <para>Warning: when this event comes, <see cref="OutlineVisible"/> is <c>already False</c>. Nothing is sent
    ///    back, so the app only has to adjust its own state.</para>
    /// </remarks>
    property OnOutlineClosed: TNotifyEvent read FOnOutlineClosed write FOnOutlineClosed;
    /// <summary>When the editor is ready and Markdown can be assigned.</summary>
    property OnReady: TNotifyEvent read FOnReady write FOnReady;

  public
    function AutomationKind: TAutomationKind; override;
  end;

implementation

{ 채팅 화면 자산과 같은 이유(SCAIChat.pas) — 경로 의존을 없애려 BPL 에 내장한다. }
// 주의: 경로 없이 이름만 적는다 — Vcl.MarkdownViewer 의 같은 지시어 주석 참조.
{$R res\Vcl.MarkdownEditor.res}

{$REGION 'uses'}
uses
  { 주의: System.SysUtils 는 <b>인터페이스부</b>에 있다(TBytes) — 여기 다시 적으면 E2004 다. }
  System.IOUtils,
  System.Math,        { EnsureRange — 표 크기의 상·하한 }
  System.NetEncoding,
  Winapi.Windows,
  Vcl.Clipbrd,
  Vcl.WinControls,
  System.Json,
  System.JsonHelpers,
  System.Log,
  Vcl.Style,
  Vcl.Themes,
  System.Utils,
  System.ShellExecute,
  Vcl.Color;         { ShellOpen — 링크를 바깥 브라우저로 넘긴다 }
{$ENDREGION}

const
  // BundleDir(개발용 폴더) 경로 — WebView2 의 SetVirtualHostNameToFolderMapping 이
  // 이 호스트를 폴더에 붙인다.
  //
  // 주의: <b>접미어 `.localhost` 를 떼지 말 것 — 2초가 걸려 있다.</b> WebView2 는 가상 호스트
  //   가로채기를 걸어 두어도 그 앞에서 <b>이름 해석을 먼저 기다린다</b>. `.local` 은 mDNS,
  //   단일 라벨은 LLMNR/NetBIOS 로 가는데 둘 다 응답이 없어 2초 타임아웃을 다 채우고,
  //   그러고 나서 가로채기가 이긴다 — 페이지는 멀쩡히 뜨므로 「원래 느린 것」으로 보인다.
  //   실측(같은 페이지): mdedit.local 2021ms · mdedit.localhost 96ms.
  //   근거와 다른 후보(.invalid 등)의 실측은 dll\webview\src\WebViewContext.h 참조.
  MDEDITOR_HOST = 'mdedit.localhost';
  MDEDITOR_ORIGIN = 'https://mdedit.localhost';
  MDEDITOR_URL = 'https://mdedit.localhost/index.html';
  { 번들의 테마 변수를 웹뷰가 첫 칠 전에 심는 --sc-* 로 잇는다(TWebView.PageThemeCss). }
  MDEDITOR_PAGE_THEME_CSS = '''
    :root{--md-bg:var(--sc-bg);--md-text:var(--sc-text);--md-border:var(--sc-border);--md-accent:var(--sc-accent);}
    ''';

  // 주의: 리소스(zip) 번들 경로 — <b>호스트를 마음대로 정할 수 없다.</b> 네이티브가 zip 을
  //   서빙하는 자리는 AddWebResourceRequestedFilter 로 못박혀 있고
  //   (dll\webview\src\WebViewContext.cpp 의 EnsureResourceHandler, SetArchiveMemory 가
  //   그것을 켠다), 그 밖의 호스트는 <b>가로채지 않아 그대로 DNS 로 나간다</b>.
  //   주의: 여기를 다른 호스트(예: mdedit.local)로 두면 기본 구성(리소스 번들)이
  //   ERR_NAME_NOT_RESOLVED 로 <b>한 번도 뜨지 못한다</b>. 빌드도 리뷰도 잡지 못한다 —
  //   띄워 보기 전에는 드러나지 않는다.
  //   주의: <b>스킴이 https 가 아닌 것이 핵심이다.</b> https 로 서빙하면 가로채기 전에 호스트
  //   이름 해석을 먼저 기다려 <b>2초</b>를 문다(https://local 2119ms · scres://local 199ms).
  //   값은 네이티브의 LOCAL_URL_PREFIX(WebViewContext.h)와 <b>짝</b>이다 — 한쪽만 고치면 위의
  //   ERR 증상이 그대로 재현된다. 구형 'https://local' 도 네이티브가 아직 받지만 2초를 문다.
  //   주의: 경로의 첫 조각은 <b>드라이브 문자 자리</b>다(LocalUrlToFilePath 가 {접두}/{드라이브}/{경로}
  //   로 푼다). zip 조회는 그 드라이브 접두를 떼어 내고 상대경로로 맞춰 보므로(ZipArchive.ReadFile
  //   의 "c:/app/x" → "app/x" 폴백) 어떤 글자를 써도 zip 안의 index.html 에 닿는다.
  MDEDITOR_ARCHIVE_ORIGIN = 'scres://local';
  MDEDITOR_ARCHIVE_URL = 'scres://local/z/index.html';

  { 문서가 놓인 폴더를 붙이는 가상 호스트 — 본문의 <b>상대 경로 이미지</b>를 화면에 보여주려고
    쓴다(DocumentFolder 참조). 번들 호스트와 <b>반드시 달라야 한다</b>: 같은 호스트에 두 폴더를
    매핑할 수 없고, 섞으면 문서 폴더의 파일이 번들 경로를 가릴 수도 있다.
    주의: 여기도 `.localhost` 다 — 이유는 MDEDITOR_HOST 주석 참조. index.html 의 CSP `img-src` 에
    같은 이름이 적혀 있으니 둘을 함께 고쳐야 한다(안 고치면 그림만 조용히 차단된다). }
  MDEDITOR_ASSETS_HOST = 'mdassets.localhost';
  MDEDITOR_ASSETS_BASE = 'https://mdassets.localhost/';

  MDEDITOR_RESOURCE = 'MDEDITOR_BUNDLE';
  // web\mdeditor\src\main.ts 의 window.__mdEditorFlush() — 대기 중인 changed 디바운스가
  // 실제로 걸려 있을 때만 즉시 취소하고 현재 마크다운을 그 자리에서 보통의 changed
  // 채널로 내보낸다(대기 중이 아니면 아무것도 안 보낸다 — 재직렬화가 손대지 않은
  // 문서를 "수정됨"으로 만드는 것을 막는다). 반환값은 성공 시 항상 문자열 'true' 다
  // (JSON.stringify(true)) — 본문은 changed 를 타므로 이 값 자체는 길이와 무관하다.
  MDEDITOR_FLUSH_SCRIPT = 'window.__mdEditorFlush()';

  // web\mdeditor\src\main.ts 의 window.__mdEditorClipboard(cut) — 선택 영역을 마크다운으로
  // 직렬화해 clipboardText 로 보내고, cut 이면 그 선택을 지운다. 선택이 비면 아무것도 보내지
  // 않는다(빈 값으로 사용자의 클립보드를 덮지 않으려고).
  // 주의: 메시지(PostWebMessage)가 아니라 스크립트인 이유: 복사·잘라내기는 「보내고 잊는」 명령이
  //   아니라 응답을 받아야 하는 조회인데, PostWebMessage 채널에는 그 자리에서 기다릴 방법이
  //   없다. FlushPendingChanges 가 쓰는 것과 같은 구조다.
  MDEDITOR_CLIPBOARD_SCRIPT = 'window.__mdEditorClipboard(%s)';

  // 두 동기 진입점(__mdEditorFlush·__mdEditorClipboard)이 공통으로 돌려주는 성공값
  // (JSON.stringify(true)). 주의: 스크립트가 예외를 던지면 WebView2 는 문자열 'null' 을 주므로
  //   ExecuteScriptSync 의 Boolean 만으로는 실패를 가릴 수 없다 — 이 값과 비교해야 한다.
  MDEDITOR_SCRIPT_OK = 'true';

  { <see cref="TMarkdownEditor.InsertTable"/> 가 받는 한 변의 상한.
    주의: 페이지도 같은 상한으로 한 번 더 자른다(<c>editableTable.ts</c> 의 <c>MAX_TABLE_SIDE</c>) —
    둘 다 <b>바깥에서 오는 값</b>을 다루므로 한쪽만 믿지 않는다. }
  MDEDITOR_TABLE_MAX_SIDE = 100;

{ changed 는 항상 LF 로 오지만(web\mdeditor\README.md 계약), FMarkdown 은 호스트가
  TStrings.Text(CRLF)로 대입했을 수 있다 — 개행을 맞춘 뒤에만 비교해야 "불러오기만 해도
  수정됨" 이 되는 문제를 피한다. }
function NormalizeLineEndings(const AValue: string): string;
begin
  Result := AValue.Replace(#13#10, #10, [rfReplaceAll]).Replace(#13, #10, [rfReplaceAll]);
end;

{ dropFiles 메시지의 items 배열을 레코드 배열로 푼다.
  주의: base64 를 여기서 바이트로 되돌린다 — 앱이 인코딩을 알 이유가 없다.
  주의: 알 수 없는 kind 는 mdkOther 로 떨어뜨린다: 페이지가 새 갈래를 먼저 알게 되는 조합(앱만
    낡은 경우)에서도 「모르는 것은 그림이 아니다」로 안전하게 끝난다. }
function ParseDropItems(AArray: TJsonArray): TArray<TMarkdownDropItem>;
begin
  Result := nil;

  if not Assigned(AArray) then
  begin
    Exit;
  end;

  SetLength(Result, AArray.Count);

  for var I := 0 to AArray.Count - 1 do
  begin
    Result[I].Kind := mdkOther;
    Result[I].Name := '';
    Result[I].Size := 0;
    Result[I].Data := nil;

    { 주의: 객체가 아닌 원소를 O[] 로 꺼내면 캐스트 예외가 난다 — 페이지가 잘못 보냈다고 앱을
      세우지 않는다(우리가 만든 페이지지만, 낡은 번들을 물릴 수 있다). }
    if AArray.Types[I] <> jdtObject then
    begin
      Continue;
    end;

    var LItem := AArray.O[I];

    Result[I].Name := LItem.Str('name');
    Result[I].Size := LItem.Long('size', 0);
    Result[I].Data := nil;

    if LItem.Str('kind') <> 'image' then
    begin
      Continue;
    end;

    Result[I].Kind := mdkImage;

    var LData := LItem.Str('data');

    if LData = '' then
    begin
      // 상한을 넘었거나 페이지가 읽지 못한 것 — Size 는 실려 있으므로 앱이 사유를 알린다.
      Continue;
    end;

    try
      Result[I].Data := TNetEncoding.Base64.DecodeStringToBytes(LData);
    except
      on E: Exception do
      begin
        TLog.Instance.Warn(Format('마크다운 편집기: 끌어다 놓은 파일의 base64 를 풀지 못했다: %s (%s: %s)',
          [Result[I].Name, E.ClassName, E.Message]), 'MarkdownEditor');
      end;
    end;
  end;
end;

function ColorToHexColor(AColor: TColor): string;
begin
  var LRGB := ColorToRGB(AColor);
  Result := Format('#%.2x%.2x%.2x', [GetRValue(LRGB), GetGValue(LRGB), GetBValue(LRGB)]);
end;

{$REGION 'TMarkdownTableCommandHelper'}

function TMarkdownTableCommandHelper.ToString: string;
begin
  case Self of
    mdtInsert: Result := 'insert';
    mdtMakeEditable: Result := 'edit';
    mdtRowBefore: Result := 'addRowBefore';
    mdtRowAfter: Result := 'addRowAfter';
    mdtRowDelete: Result := 'deleteRow';
    mdtColumnBefore: Result := 'addColumnBefore';
    mdtColumnAfter: Result := 'addColumnAfter';
    mdtColumnDelete: Result := 'deleteColumn';
    mdtDeleteTable: Result := 'deleteTable';
    mdtEndEdit: Result := 'endEdit';
    mdtAlignLeft: Result := 'alignLeft';
    mdtAlignCenter: Result := 'alignCenter';
    mdtAlignRight: Result := 'alignRight';
    mdtAlignNone: Result := 'alignNone';
  else
    Result := '';
  end;
end;

{$ENDREGION}

{$REGION 'TMarkdownEditor'}

constructor TMarkdownEditor.Create(AOwner: TComponent);
begin
  inherited;

  FAliveToken := TAsync.NewAliveToken;

  { 주의: 구문 색은 <b>지정 없음</b>으로 시작한다 — 페이지의 기본 팔레트를 그대로 쓴다.
    주의: <c>TColors.SysNone</c> 은 0 이 아니므로 <b>여기서 세우지 않으면 검정으로 태어난다</b>. }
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

  // 번들의 --md-* 를 웹뷰가 문서 생성 시점에 넣는 --sc-* 로 잇는다 — setTheme 은 더 이상 색을 보내지 않는다.
  FWebView.PageThemeCss := MDEDITOR_PAGE_THEME_CSS;

  { 웹뷰 자신의 기본값과 맞춰 둔다 — 이 필드가 프로퍼티의 진실원본이다. }
  FAllowExternalDrop := FWebView.AllowExternalDrop;

  FWebView.OnAcceleratorKey := HandleAcceleratorKey;
  FWebView.OnNavigationCompleted := HandleNavigationCompleted;
  FWebView.OnSourceChanged := HandleSourceChanged;
  FWebView.OnWebMessage := HandleWebMessage;

  { 팔레트에서 끌지 않고 눌러 놓으면 생성자의 크기가 그대로 쓰인다 — 0×0 이면 폼에서 보이지 않는다. }
  Width := 480;
  Height := 320;
end;

destructor TMarkdownEditor.Destroy;
begin
  // 주의: 가장 먼저 내린다 — RedirectToBundle 이 미뤄 둔 LoadBundle 호출이 이 시점 이후에
  //   돌면 이 값만 보고 물러난다(PostAlive 가 확인해 준다).
  FAliveToken.Alive := False;

  // 주의: 소유자 체인이 FWebView 를 대신 해제하기 전에 콜백부터 끊는다 — 파괴 도중
  //   자식이 신호를 한 번 더 쏘는 사고를 막는다(전역 CLAUDE.md 의 이벤트 함정).
  if Assigned(FWebView) then
  begin
    FWebView.OnAcceleratorKey := nil;
    FWebView.OnNavigationCompleted := nil;
    FWebView.OnSourceChanged := nil;
    FWebView.OnWebMessage := nil;
  end;

  inherited;
end;

procedure TMarkdownEditor.ApplyFormat(AFormat: TMarkdownFormat);
begin
  if not FReady or FReadOnly or not Assigned(FWebView) then
  begin
    Exit;
  end;

  var LMsg := TJsonObject.Create;
  try
    LMsg.S['type'] := 'applyFormat';
    LMsg.S['format'] := AFormat.ToString;
    FWebView.PostWebMessage(LMsg.ToJSON);
  finally
    LMsg.Free;
  end;
end;

function TMarkdownEditor.CopyToClipboard: Boolean;
begin
  Result := RequestClipboardText(False);
end;

procedure TMarkdownEditor.CreateWnd;
begin
  inherited;

  if csDesigning in ComponentState then
  begin
    Exit;
  end;

  if FInitialized then
  begin
    Exit;
  end;

  FInitialized := True;

  // IsRuntimeInstalled(class function) 는 lumiwebview.dll 이 없어도 예외 없이 False 를
  // 돌려준다(Vcl.Edge.pas 의 같은 이유 참조) — 여기서 따로 try..except 로 감쌀 필요가 없다.
  if not IsRuntimeInstalled then
  begin
    FNoRuntime := True;
    FreeAndNil(FWebView);
    Enabled := False;
    Invalidate;

    Exit;
  end;

  LoadBundle;
end;

function TMarkdownEditor.CutToClipboard: Boolean;
begin
  Result := False;

  if FReadOnly then
  begin
    Exit;
  end;

  Result := RequestClipboardText(True);
end;

procedure TMarkdownEditor.DeleteSelection;
begin
  if FReadOnly then
  begin
    Exit;
  end;

  PostEditCommand('delete');
end;

procedure TMarkdownEditor.DoAcceleratorKey(AKey: Word; AShift: TShiftState; var AForwardToHost: Boolean);
begin
  if Assigned(FOnAcceleratorKey) then
  begin
    FOnAcceleratorKey(Self, AKey, AShift, AForwardToHost);
  end;
end;

procedure TMarkdownEditor.DoChange;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;
end;

procedure TMarkdownEditor.DoDropFiles(const AItems: TArray<TMarkdownDropItem>);
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if Assigned(FOnDropFiles) then
  begin
    FOnDropFiles(Self, AItems);
  end;
end;

procedure TMarkdownEditor.DoEnter;
begin
  inherited;

  { 안의 다른 컨트롤(도구 막대의 칸)이 받았으면 뺏지 않는다 }
  if (csDestroying in ComponentState) or not Assigned(FWebView) or not Focused then
  begin
    Exit;
  end;

  { CanFocus 를 먼저 묻는다 — 숨겨진 탭 안에 있으면 SetFocus 가 예외를 낸다. }
  if FWebView.CanFocus then
  begin
    FWebView.SetFocus;
  end;
end;

procedure TMarkdownEditor.DoFindResult(AMatchCount, ACurrentIndex: Integer);
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if Assigned(FOnFindResult) then
  begin
    FOnFindResult(Self, AMatchCount, ACurrentIndex);
  end;
end;

function TMarkdownEditor.ExportToPdf(const AFileName: string): Boolean;
begin
  Result := Assigned(FWebView) and FWebView.PrintToPdf(AFileName);
end;

procedure TMarkdownEditor.RequestExportHtml(AFormat: TMarkdownExportFormat);
begin
  { 주의: ReadOnly 를 보지 않는다 — 내보내기는 문서를 바꾸지 않는다(SelectAll·찾기와 같은 취급). }
  if not FReady or not Assigned(FWebView) then
  begin
    Exit;
  end;

  var LFormat := 'file';

  if AFormat = mefNaver then
  begin
    LFormat := 'naver';
  end;

  var LMsg := TJsonObject.Create;
  try
    LMsg.S['type'] := 'exportHtml';
    LMsg.S['format'] := LFormat;
    FWebView.PostWebMessage(LMsg.ToJSON);
  finally
    LMsg.Free;
  end;
end;

procedure TMarkdownEditor.DoExportHtml(AFormat: TMarkdownExportFormat; const AHtml: string;
  AImageCount: Integer);
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if Assigned(FOnExportHtml) then
  begin
    FOnExportHtml(Self, AFormat, AHtml, AImageCount);
  end;
end;

procedure TMarkdownEditor.DoCopyText(const AText: string);
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if Assigned(FOnCopyText) then
  begin
    FOnCopyText(Self, AText);
  end;
end;

procedure TMarkdownEditor.DoCopyImage(const APng: TBytes);
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if Length(APng) = 0 then
  begin
    Exit;
  end;

  if Assigned(FOnCopyImage) then
  begin
    FOnCopyImage(Self, APng);
  end;
end;

procedure TMarkdownEditor.DoDocumentLoaded;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if Assigned(FOnDocumentLoaded) then
  begin
    FOnDocumentLoaded(Self);
  end;
end;

procedure TMarkdownEditor.DoRequestPaste;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if Assigned(FOnRequestPaste) then
  begin
    FOnRequestPaste(Self);
  end;
end;

procedure TMarkdownEditor.DoContextMenu;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if Assigned(FOnContextMenu) then
  begin
    FOnContextMenu(Self);
  end;
end;

procedure TMarkdownEditor.DoImagePasteRequest;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if Assigned(FOnImagePasteRequest) then
  begin
    FOnImagePasteRequest(Self);
  end;
end;

procedure TMarkdownEditor.DoNotice(const AText: string);
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if Assigned(FOnNotice) then
  begin
    FOnNotice(Self, AText);
  end;
end;

{ 주의: <b>페이지가 준 주소를 그대로 열지 않는다.</b> 문서는 바깥에서 들어오고, 그 안의 링크는
  문서를 쓴 사람이 정한다 — <c>javascript:</c>·<c>file:</c>·<c>ms-msdt:</c> 따위를 그대로
  ShellExecute 로 넘기면 <b>문서 한 장이 이 프로그램에게 무엇이든 시킬 수 있는 통로</b>가 된다.
  주의: 그래서 <b>허용 목록</b>이다(막을 것을 세는 방식은 새 스킴이 생길 때마다 뚫린다).
  주의: 스킴이 없는 상대 주소(`note.md`·`#절`)는 문서 안의 자리를 가리키는 것이라 여기서 열 것이
  없다 — 조용히 물러난다. }
function MdIsOpenableUrl(const AUrl: string): Boolean;
begin
  var LUrl := AUrl.Trim.ToLowerInvariant;

  Result := LUrl.StartsWith('http://') or LUrl.StartsWith('https://') or
    LUrl.StartsWith('mailto:');
end;

procedure TMarkdownEditor.DoOpenLink(const AUrl: string);
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if not MdIsOpenableUrl(AUrl) then
  begin
    TLog.Instance.Warn(Format('열 수 없는 링크를 걸렀습니다: %s', [AUrl]), 'MDEDIT');

    Exit;
  end;

  var LUrl := AUrl.Trim;
  var LHandled := False;

  if Assigned(FOnOpenLink) then
  begin
    FOnOpenLink(Self, LUrl, LHandled);
  end;

  if LHandled or (LUrl = '') then
  begin
    Exit;
  end;

  { 주의: 소비자가 주소를 바꿨을 수 있다 — 다시 판정한다. }
  if not MdIsOpenableUrl(LUrl) then
  begin
    Exit;
  end;

  System.ShellExecute.ShellOpen(LUrl);
end;

procedure TMarkdownEditor.DoOutlineClosed;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if Assigned(FOnOutlineClosed) then
  begin
    FOnOutlineClosed(Self);
  end;
end;

procedure TMarkdownEditor.DoReady;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if Assigned(FOnReady) then
  begin
    FOnReady(Self);
  end;
end;

function TMarkdownEditor.Find(const AText: string; ABackward, AMatchCase: Boolean): Boolean;
begin
  Result := PostFind(AText, ABackward, AMatchCase);
end;

function TMarkdownEditor.FindClear: Boolean;
begin
  Result := False;

  if not FReady or not Assigned(FWebView) then
  begin
    Exit;
  end;

  { 주의: 찾던 말도 함께 버린다 — 그러지 않으면 막대를 닫은 뒤 F3 이 지워진 강조를 되살린다. }
  FFindText := '';

  var LMsg := TJsonObject.Create;
  try
    LMsg.S['type'] := 'findClear';
    FWebView.PostWebMessage(LMsg.ToJSON);
  finally
    LMsg.Free;
  end;

  Result := True;
end;

function TMarkdownEditor.FindNext: Boolean;
begin
  Result := PostFind(FFindText, False, FFindMatchCase);
end;

function TMarkdownEditor.FindPrev: Boolean;
begin
  Result := PostFind(FFindText, True, FFindMatchCase);
end;

function TMarkdownEditor.FlushPendingChanges: Boolean;
begin
  Result := False;

  // 주의: <b>페이지가 없는 것과 거두지 못한 것은 다르다</b>.
  //   준비 전·웹뷰 없음·해제 중에는 <b>페이지에서 돌던 자바스크립트 자체가 없었다</b> —
  //   대기 중인 편집이 있을 수 없으므로 「거둘 것 없음 = True」다. False 로 답하면 그것을
  //   「못 거뒀다」로 읽은 호스트(CloseQuery)가 <b>닫기를 영영 거절</b>한다 — 미리보기를
  //   한 번도 열지 않은 탭이 하나만 있어도 앱이 종료되지 않는다.
  if (csDestroying in ComponentState) or not FReady or not Assigned(FWebView) then
  begin
    Exit(True);
  end;

  // 주의: 재진입 가드 — 펌프가 도는 동안 다른 코드가 다시 부르는 경우, 그리고 이 호출이
  //   거둔 changed 의 OnChange 안에서 다시 부르는 경우 둘 다 여기서 막는다. 이쪽은
  //   <b>지금은 거둘 수 없다</b>이므로 False 가 맞다.
  if FInFlush or FInClipboardRequest then
  begin
    Exit;
  end;

  FInFlush := True;
  try
    // window.__mdEditorFlush() 가 대기 중인 debounce 를 즉시 취소하고 현재 값을
    // 그 자리에서 changed 로 내보낸다 — 그 메시지는 이 호출이 끝나는 순간(Vcl.Edge
    // 의 FSyncScriptDepth 가 0 으로 내려가는 시점) HandleWebMessage 로 정상 처리되므로,
    // 이 함수가 반환한 뒤에는 Markdown/OnChange 가 이미 최신이다. 본문은 그 changed
    // 채널을 타므로 LResult 로 받는 것은 확인값뿐이다.
    // 주의: 단순히 ExecuteScriptSync 의 Bool 만 보면 안 된다 — 그 값은 "돌아온 문자열의
    //   길이" 만 본다. 스크립트가 예외를 던지면 WebView2 가 null(문자열 "null", 4자)
    //   을 주는데 그것도 길이 > 0 이라 True 로 잡힌다(낡은 번들 등으로 __mdEditorFlush
    //   자체가 없을 때 이 경로를 탄다). 그래서 실제로 돌아온 값이 정확히 'true' 인지도
    //   함께 확인한다.
    var LResult: string;
    Result := FWebView.ExecuteScriptSync(MDEDITOR_FLUSH_SCRIPT, LResult) and (LResult = MDEDITOR_SCRIPT_OK);
  finally
    FInFlush := False;
  end;
end;

procedure TMarkdownEditor.HandleAcceleratorKey(ASender: TObject; AKey: Word; AShift: TShiftState;
  var AForwardToHost: Boolean);
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  // 주의: ASender 를 FWebView(내부 웹뷰)가 아니라 Self 로 바꿔 준다 — 앱은 편집기 안에
  //   웹뷰가 있다는 사실을 몰라도 된다. 판정 자체는 DoAcceleratorKey 에 그대로 넘긴다.
  DoAcceleratorKey(AKey, AShift, AForwardToHost);
end;

procedure TMarkdownEditor.HandleNavigationCompleted(ASender: TObject; ASuccess: Boolean; AStatusCode: Integer);
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if not ASuccess then
  begin
    TLog.Instance.Warn(Format('마크다운 편집기: 탐색 실패(상태 코드 %d)', [AStatusCode]), 'MarkdownEditor');

    Exit;
  end;

  // OnNavigationCompleted 는 URL 을 실어 주지 않는다 — HandleSourceChanged 가 기억해 둔
  // 마지막 소스로 판단한다.
  if not IsAllowedUri(FLastSourceUri) then
  begin
    TLog.Instance.Warn(Format('마크다운 편집기: 번들 밖 URL 로 탐색이 끝나 되돌린다: %s',
      [FLastSourceUri]), 'MarkdownEditor');
    RedirectToBundle;
  end;
end;

procedure TMarkdownEditor.HandleSourceChanged(ASender: TObject; const AUri: string);
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  FLastSourceUri := AUri;

  if not IsAllowedUri(AUri) then
  begin
    // 설계 §11 — 붙여넣은 링크를 눌러 편집기가 웹 페이지로 바뀌면 안 된다.
    TLog.Instance.Warn(Format('마크다운 편집기: 번들 밖 URL 로 이동을 시도해 되돌린다: %s',
      [AUri]), 'MarkdownEditor');
    RedirectToBundle;
  end;
end;

procedure TMarkdownEditor.HandleWebMessage(ASender: TObject; const AJson: string);
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  var LObj := TJsonHelper.TryParseObj(AJson);

  if not Assigned(LObj) then
  begin
    TLog.Instance.Warn('마크다운 편집기: 메시지 파싱 실패(잘못된 JSON) — 무시한다', 'MarkdownEditor');

    Exit;
  end;

  try
    var LType := LObj.Str('type');

    if LType = 'ready' then
    begin
      FReady := True;

      { 주의: 기동 구간 계측. WebView2 몫 밖의 기동 시간이 어디로 가는지는 페이지 안에서만
        잴 수 있다(main.ts 의 bootTimings).
        Debug 레벨이라 릴리스 기본 설정에서는 기록되지 않는다. }
      var LTimings := LObj.PathObj('timings');

      if Assigned(LTimings) then
      begin
        TLog.Instance.Debug('마크다운 편집기 기동 구간: ' + LTimings.ToJSON, 'MarkdownEditor');
      end;

      PushTheme;

      // 주의: 조건 없이 민다 — 최초 로드든, §11 되돌리기든, BundleDir 교체든, 사용자가
      //   F5 로 새로고침했든(SourceChanged 가 오지 않는 경로라 다른 신호로는 못 잡는다)
      //   페이지의 JS 상태가 방금 초기화됐다는 사실은 같다. "이번엔 밀어야 하나" 를
      //   진입로별로 따지던 이전 설계가 새로고침 경로 하나를 빠뜨려 원래 결함이
      //   재현됐다 — ready 자체를 유일한 합류점으로 삼는다.
      PushMarkdown(FMarkdown);

      { 주의: 같은 이유로 목차 설정도 여기서 한 번 보낸다 — 준비 전에 넣어 둔 값은
        보관만 돼 있다. 빠뜨리면 「켜 두었는데 새 탭에서만 안 나온다」가 된다. }
      PostOutlineVisible;

      DoReady;
    end
    else
    if LType = 'changed' then
    begin
      var LText := LObj.Str('text');

      if not IsCurrentDoc(LObj.Contains('docToken'), LObj.Int('docToken', -1),
        Format('changed(버린 본문 길이=%d)', [Length(LText)])) then
      begin
        Exit;
      end;

      if NormalizeLineEndings(LText) <> NormalizeLineEndings(FMarkdown) then
      begin
        FModified := True;
      end;

      // 주의: 페이지에서 온 값을 SetMarkdown 으로 되쏘지 않는다 — 필드에 직접 대입한다.
      //   되쏘면 changed 처리 중 setMarkdown 을 보내는 셈이라 무한 왕복이 된다.
      FMarkdown := LText;
      DoChange;
    end
    else
    if LType = 'clipboardText' then
    begin
      // 주의: 우리가 연 동기 왕복(RequestClipboardText) 안에서만 받는다. 이 메시지는 그 왕복의
      //   응답으로만 나오는데, WebView2 는 스크립트 완료와 웹 메시지의 상대 순서를 보장하지
      //   않으므로(FlushPendingChanges XML doc 참조) 호출이 끝난 <b>뒤에</b> 도착할 수 있다 —
      //   그것을 그대로 받아 두면 다음 복사가 「지난 선택」을 클립보드에 넣는다.
      if not FInClipboardRequest then
      begin
        TLog.Instance.Warn('마크다운 편집기: 요청하지 않은 clipboardText 가 도착해 버린다 ' +
          '— 동기 왕복이 끝난 뒤 늦게 온 응답으로 보인다', 'MarkdownEditor');

        Exit;
      end;

      if not IsCurrentDoc(LObj.Contains('docToken'), LObj.Int('docToken', -1),
        'clipboardText') then
      begin
        Exit;
      end;

      FClipboardText := LObj.Str('text');
      FClipboardReceived := True;
    end
    else
    if LType = 'editState' then
    begin
      if not IsCurrentDoc(LObj.Contains('docToken'), LObj.Int('docToken', -1),
        'editState') then
      begin
        Exit;
      end;

      FCanUndo := LObj.Bool('canUndo', False);
      FCanRedo := LObj.Bool('canRedo', False);
      { 주의: 기본값 False 가 「낡은 번들」의 답이기도 하다 — 이 두 필드를 모르는 번들에서는
        표 명령이 계속 잠긴 채로 남는다(눌러도 아무 일이 없는 것보다 낫다). }
      FInTable := LObj.Bool('inTable', False);
      FOnRawTable := LObj.Bool('onRawTable', False);
      { 주의: 기본값을 True 로 둔다 — 이 필드를 모르는 <b>낡은 번들</b>에서는 잘라내기·복사·삭제가
        늘 켜진 채로 남는다. False 로 두면 그 번들에서 셋이 <b>영영 잠겨</b>
        메뉴가 통째로 죽는다 — 모르는 것은 막는 쪽보다 두는 쪽이 덜 해롭다. }
      FHasSelection := LObj.Bool('hasSelection', True);
      { 주의: 0 이 「모른다」다 — 낡은 번들은 이 값을 보내지 않는다. 1 부터가 진짜 자리이므로
        호스트는 0 을 보고 「아직 알 수 없음」으로 다룰 수 있다. }
      FCaretLine := LObj.Int('line', 0);
      FCaretColumn := LObj.Int('column', 0);

      { 주의: <b>문서가 다 실렸다는 신호를 여기서 읽는다.</b> 페이지는 setMarkdown 을 처리한 <b>뒤</b>
        이 상태를 한 번 밀어 준다 — 그것이 도착했다는 것은 파싱·문서 트리 세우기가 끝났다는
        뜻이다. 위의 IsCurrentDoc 이 이미 <b>이 문서 것인지</b>를 걸렀다.
        주의: 신호를 <b>따로 만들지 않은 이유</b>: 프로토콜에 메시지를 하나 더 두면 낡은 번들에서
        영영 오지 않아 표시가 남는다. editState 는 <b>모든 번들이</b> 보낸다. }
      if FLoading then
      begin
        FLoading := False;

        DoDocumentLoaded;
      end;
    end
    else
    if LType = 'viewPlace' then
    begin
      if not IsCurrentDoc(LObj.Contains('docToken'), LObj.Int('docToken', -1),
        'viewPlace') then
      begin
        Exit;
      end;

      { 주의: <b>지금 보고 있는 자리</b> — 소비자가 소스 화면으로 돌아갈 때 그 자리를 잇는 데 쓴다.
        페이지가 <b>스크롤할 때마다</b> 민다(까닭은 <see cref="ActiveHeadingText"/>).
        주의: <c>PathObj</c> 로 꺼낸다: <c>O['heading']</c> 은 없으면 <b>만들어 붙이므로</b>
        「없음」이 「빈 객체」가 되어 오류 처리가 사라진다(System.Json 의 함정).
        주의: 없으면 비운다 — 첫 제목보다 위를 보고 있다는 뜻이고, 옛 값을 남기면 그 자리로
        잘못 옮긴다. 그때는 비율만 남는다. }
      var LHead := LObj.PathObj('heading');

      if Assigned(LHead) then
      begin
        FActiveHeadingText := LHead.Str('text', '');
        FActiveHeadingLevel := LHead.Int('level', 0);
        FActiveHeadingOrdinal := LHead.Int('ordinal', 0);
      end
      else
      begin
        FActiveHeadingText := '';
        FActiveHeadingLevel := 0;
        FActiveHeadingOrdinal := 0;
      end;

      FActivePlaceRatio := LObj.Float('ratio', 0);
    end
    else
    if LType = 'openLink' then
    begin
      { 주의: docToken 을 보지 않는다 — 이것은 문서의 상태가 아니라 <b>사용자가 방금 누른 것</b>이라
        낡을 수 없다. 문서가 갈리는 사이에 도착해도 사용자가 그때 본 링크가 맞다. }
      DoOpenLink(LObj.Str('url'));
    end
    else
    if LType = 'exportedHtml' then
    begin
      if not IsCurrentDoc(LObj.Contains('docToken'), LObj.Int('docToken', -1),
        'exportedHtml') then
      begin
        Exit;
      end;

      var LExportFormat := mefFile;

      if LObj.Str('format') = 'naver' then
      begin
        LExportFormat := mefNaver;
      end;

      DoExportHtml(LExportFormat, LObj.Str('html'),
        LObj.Int('imageCount', 0));
    end
    else
    if LType = 'copyText' then
    begin
      if not IsCurrentDoc(LObj.Contains('docToken'), LObj.Int('docToken', -1),
        'copyText') then
      begin
        Exit;
      end;

      DoCopyText(LObj.Str('text'));
    end
    else
    if LType = 'copyImage' then
    begin
      if not IsCurrentDoc(LObj.Contains('docToken'), LObj.Int('docToken', -1),
        'copyImage') then
      begin
        Exit;
      end;

      { 주의: <b>디코드 실패를 예외로 올리지 않는다.</b> 이 글은 페이지가 보낸 것이라 믿을 만하지만,
        바깥에서 온 문자열로 예외를 내면 사용자에게는 <b>단추를 눌렀더니 오류 창</b>이 된다.
        못 읽으면 조용히 물러난다 — 클립보드가 그대로일 뿐 문서는 멀쩡하다. }
      var LPng: TBytes := nil;

      try
        LPng := TNetEncoding.Base64.DecodeStringToBytes(LObj.Str('png'));
      except
        on E: Exception do
        begin
          TLog.Instance.Warn(Format('이미지 복사: base64 를 풀지 못했습니다 (%s: %s)',
            [E.ClassName, E.Message]), 'MDEditor');

          Exit;
        end;
      end;

      DoCopyImage(LPng);
    end
    else
    if LType = 'requestPaste' then
    begin
      if not IsCurrentDoc(LObj.Contains('docToken'), LObj.Int('docToken', -1),
        'requestPaste') then
      begin
        Exit;
      end;

      DoRequestPaste;
    end
    else
    if LType = 'contextMenu' then
    begin
      if not IsCurrentDoc(LObj.Contains('docToken'), LObj.Int('docToken', -1),
        'contextMenu') then
      begin
        Exit;
      end;

      DoContextMenu;
    end
    else
    if LType = 'outlineClosed' then
    begin
      { 주의: <b>깃발만 내리고 되돌려 보내지 않는다</b> — 페이지는 이미 닫았다. 여기서
        <c>OutlineVisible := False</c> 로 세터를 타면 setOutline 을 한 번 더 쏘게 되는데,
        같은 일을 두 번 하는 왕복은 상태가 어긋날 자리를 하나 더 만들 뿐이다. }
      FOutlineVisible := False;

      DoOutlineClosed;
    end
    else
    if LType = 'notice' then
    begin
      var LNotice := LObj.Str('text');

      if not IsCurrentDoc(LObj.Contains('docToken'), LObj.Int('docToken', -1),
        'notice') then
      begin
        Exit;
      end;

      { 빈 글은 보내지 않기로 한 계약이지만, 낡은/손상된 번들이 보내도 사용자에게 빈 줄을
        띄우지는 않는다. }
      if LNotice <> '' then
      begin
        DoNotice(LNotice);
      end;
    end
    else
    if LType = 'findResult' then
    begin
      if not IsCurrentDoc(LObj.Contains('docToken'), LObj.Int('docToken', -1),
        'findResult') then
      begin
        Exit;
      end;

      FFindMatchCount := LObj.Int('count', 0);
      FFindCurrentIndex := LObj.Int('current', 0);

      { 주의: <c>editState</c> 와 달리 이벤트를 쏜다 — 이 값을 물어볼 수 있는 자리가 없기
        때문이다. 실행취소는 유휴마다 되물으면 되지만(메뉴가 잠기고 풀리는 것뿐), 「찾은
        것이 없습니다」는 <b>부른 그 순간</b> 알려야 뜻이 있다. }
      DoFindResult(FFindMatchCount, FFindCurrentIndex);
    end
    else
    if LType = 'imagePasteRequest' then
    begin
      if not IsCurrentDoc(LObj.Contains('docToken'), LObj.Int('docToken', -1),
        'imagePasteRequest') then
      begin
        Exit;
      end;

      { 주의: 페이지는 이미 브라우저 기본 붙여넣기를 막았다 — 앱이 처리하지 않으면 붙여넣기는
        아무 일도 일어나지 않는다. 그 계약은 OnImagePasteRequest 의 XML doc 에 적어 두었다. }
      DoImagePasteRequest;
    end
    else
    if LType = 'dropFiles' then
    begin
      if not IsCurrentDoc(LObj.Contains('docToken'), LObj.Int('docToken', -1),
        'dropFiles') then
      begin
        Exit;
      end;

      DoDropFiles(ParseDropItems(LObj.PathArr('items')));
    end;
  finally
    LObj.Free;
  end;
end;

function TMarkdownEditor.InsertImage(const AMarkdown, ARelativePath, AAltText: string): Boolean;
begin
  Result := False;

  if FReadOnly or not FReady or not Assigned(FWebView) or (AMarkdown = '') then
  begin
    Exit;
  end;

  var LMsg := TJsonObject.Create;
  try
    LMsg.S['type'] := 'insertImage';
    LMsg.S['markdown'] := AMarkdown;
    LMsg.S['alt'] := AAltText;
    LMsg.S['src'] := ARelativePath;
    FWebView.PostWebMessage(LMsg.ToJSON);
  finally
    LMsg.Free;
  end;

  Result := True;
end;

function TMarkdownEditor.IsAllowedUri(const AUri: string): Boolean;
begin
  // 주의: 번들 출처가 둘이다(상수 주석 참조) — BundleDir 은 mdedit.local, 리소스 zip 은
  //   네이티브가 못박은 https://local. 둘 다 「우리 번들 안」으로 인정해야 한다.
  Result := (AUri = '') or SameText(AUri, 'about:blank')
    or SameText(AUri, MDEDITOR_ORIGIN) or AUri.StartsWith(MDEDITOR_ORIGIN + '/', True)
    or SameText(AUri, MDEDITOR_ARCHIVE_ORIGIN) or AUri.StartsWith(MDEDITOR_ARCHIVE_ORIGIN + '/', True);
end;

function TMarkdownEditor.IsCurrentDoc(AHasToken: Boolean; AToken: Integer; const AWhat: string): Boolean;
begin
  Result := True;

  // 주의: 없는 것과 틀린 것을 가른다.
  //   - docToken 자체가 없다 = 이 표식을 모르는 낡은 번들(BundleDir 로 옛 dist 를
  //     물렸을 때)이다. 「불일치」로 처리하면 그 번들에서 오는 모든 메시지가 영원히
  //     버려져 편집기가 소리 없는 블랙홀이 된다 — 조용한 전면 소실은 이따금의 오염보다
  //     나쁘다. 경고만 남기고 받아들인다.
  //   - docToken 이 있는데 FDocToken 과 다르다 = 진짜 재진입 오염(FlushPendingChanges
  //     XML doc 의 「그래도 남는 위험」 참조)이다. 이 경우는 버린다 — 다만 changed 에서
  //     버려지는 내용은 "낡은 문서의 잔재"가 아니라 문서 A 에 대한 **진짜 미저장 편집**
  //     이다. 구조상 구할 길이 없다: 이 토큰이 어느 논리적 문서에 대응하는지는 컴포넌트
  //     내부에만 있는 불투명한 일련번호라 호스트에 알려도 무엇을 구했는지 알 방법이
  //     없다(호출 순서 계약 — flush 직후 바로 Markdown := 새값 — 이 유일한 실질적
  //     방어다). 최소한 사후 진단이 가능하도록 두 토큰 값과 무엇을 버렸는지를 남긴다.
  if not AHasToken then
  begin
    // 주의: 번들마다 한 번만 남긴다 — changed 는 타이핑 내내 ~200ms 마다 오므로, 매번 찍으면
    //   이 한 줄이 로그를 덮어 정작 봐야 할 것이 묻힌다. 사실은 「이 번들이 낡았다」
    //   하나뿐이라 되풀이할 이유도 없다.
    if not FLegacyBundleWarned then
    begin
      FLegacyBundleWarned := True;

      TLog.Instance.Warn('마크다운 편집기: 페이지 메시지에 docToken 이 없다 — 낡은 번들로 보고 ' +
        '그대로 받아들인다(재빌드 권장). 이 경고는 번들마다 한 번만 남긴다', 'MarkdownEditor');
    end;

    Exit;
  end;

  if AToken <> FDocToken then
  begin
    TLog.Instance.Warn(Format('마크다운 편집기: 지난 문서의 %s 를 버린다(받은 토큰=%d, 현재 토큰=%d)',
      [AWhat, AToken, FDocToken]), 'MarkdownEditor');

    Result := False;
  end;
end;

class function TMarkdownEditor.IsRuntimeInstalled: Boolean;
begin
  Result := TWebView.IsRuntimeInstalled;
end;

procedure TMarkdownEditor.LoadBundle;
begin
  // 새 탐색이니 페이지의 ready 핸드셰이크를 다시 기다린다. FMarkdown 자체는 건드리지
  // 않는다 — ready 가 오면 HandleWebMessage 가 그 값을 무조건 다시 밀어 넣는다.
  FReady := False;

  // 새 페이지에는 실행취소 이력이 없다 — 옛 페이지의 값을 들고 있으면 편집기가 뜨기도
  // 전에 메뉴가 켜져 있다가 눌러도 아무 일이 안 일어난다. 찾아 둔 개수도 같다.
  FCanUndo := False;
  FCanRedo := False;
  FInTable := False;
  FOnRawTable := False;
  { 새 페이지에는 고른 것이 없다. }
  FHasSelection := False;
  FFindMatchCount := 0;
  FFindCurrentIndex := 0;

  // 번들이 바뀌면 「낡은 번들」 경고를 다시 낼 자격이 생긴다 — 새로 문 번들이 옛것인지는
  // 별개의 사실이다(BundleDir 를 갈아 끼우며 개발할 때 이 구분이 필요하다).
  FLegacyBundleWarned := False;

  var LIndexPath := '';

  if FBundleDir <> '' then
  begin
    LIndexPath := TPath.Combine(FBundleDir, 'index.html');
  end;

  // 주의: 두 경로는 <b>서로 다른 호스트</b>로 간다 — 하나로 모으고 싶지만 네이티브가 zip 을
  //   https://local/* 에서만 서빙한다(상수 주석 참조). 그래서 어느 쪽으로 갔는지에 따라
  //   탐색 URL 을 고른다.
  var LUrl := MDEDITOR_ARCHIVE_URL;

  if (LIndexPath <> '') and TFile.Exists(LIndexPath) then
  begin
    FWebView.AddVirtualHost(MDEDITOR_HOST, FBundleDir);

    LUrl := MDEDITOR_URL;
  end
  else
  begin
    if LIndexPath <> '' then
    begin
      // BundleDir 을 지정했는데 index.html 이 없다 — 조용히 리소스로 떨어지면 오타를
      // 냈을 때 "왜 옛 번들이 뜨는지" 알 길이 없다.
      TLog.Instance.Warn(Format('마크다운 편집기: BundleDir 에서 index.html 을 찾지 못해 ' +
        '패키지 리소스로 대체한다: %s', [LIndexPath]), 'MarkdownEditor');
    end;

    try
      var LStream := TResourceStream.Create(FindClassHInstance(TMarkdownEditor), MDEDITOR_RESOURCE, RT_RCDATA);
      try
        var LBytes: TBytes;
        SetLength(LBytes, LStream.Size);

        if LStream.Size > 0 then
        begin
          LStream.ReadBuffer(LBytes[0], LStream.Size);
        end;

        // DLL 이 버퍼를 내부 복사하므로(Vcl.Edge.SetArchiveMemory 설명) 곧바로 해제해도 된다.
        FWebView.SetArchiveMemory(LBytes);
      finally
        LStream.Free;
      end;
    except
      on E: Exception do
      begin
        TLog.Instance.Error(Format('마크다운 편집기: 번들 리소스를 읽지 못했다: %s: %s',
          [E.ClassName, E.Message]), 'MarkdownEditor');

        Exit;
      end;
    end;
  end;

  FWebView.Navigate(LUrl);
end;

procedure TMarkdownEditor.Paint;
begin
  if not FNoRuntime then
  begin
    Exit;
  end;

  if not BeginD2DPaint then
  begin
    Exit;
  end;

  try
    { 둥근 모서리 바깥을 부모색으로 먼저 덮는다 — 안 덮으면 네 귀퉁이에 직전 내용이 남는다
      (스타일이 Radius 를 주지 않으면 각진 사각이라 아무 일도 없다). }
    D2D.Clear(ParentBgColor);

    var LStyle := ResolvedStyle(ssNormal);
    StyleFillBox(ClientRect, LStyle, Theme('bg.input'));

    D2D.SetFont(Font.Name, Font.Size);

    var LPad := MulDiv(16, CurrentPPI, 96);

    // 주의: ATrimming 기본값(True)은 좁은 폭에서 안내문을 말줄임(…)으로 잘라 버린다 —
    //   여기서는 전부 읽혀야 하는 문구라 False 로 줄바꿈만 시킨다.
    D2D.DrawTextRect(ClientRect,
      'WebView2 런타임이 설치되어 있지 않아 마크다운 편집기를 사용할 수 없습니다.' + sLineBreak +
      'Microsoft Edge WebView2 런타임을 설치한 뒤 앱을 다시 시작하세요.',
      taCenter, Theme('text.secondary'), 1.0, LPad, False);

    StyleDrawBorder(ClientRect, LStyle, Theme('border'));
  finally
    D2D.EndDraw;
  end;
end;

function TMarkdownEditor.InsertMarkdown(const AMarkdown: string): Boolean;
begin
  Result := False;

  if FReadOnly or not FReady or not Assigned(FWebView) or (AMarkdown = '') then
  begin
    Exit;
  end;

  var LMsg := TJsonObject.Create;
  try
    LMsg.S['type'] := 'insertMarkdown';
    LMsg.S['text'] := AMarkdown;

    FWebView.PostWebMessage(LMsg.ToJSON);
  finally
    LMsg.Free;
  end;

  Result := True;
end;

function TMarkdownEditor.InsertCodeBlock(const AText, ALanguage: string): Boolean;
begin
  Result := False;

  if FReadOnly or not FReady or not Assigned(FWebView) or (AText = '') then
  begin
    Exit;
  end;

  var LMsg := TJsonObject.Create;
  try
    LMsg.S['type'] := 'insertCodeBlock';
    LMsg.S['text'] := AText;

    { 주의: <b>비어 있으면 아예 넣지 않는다</b> — 빈 문자열을 실으면 페이지가 그것을 언어 이름으로
      받아 ```(빈 이름) 이 된다. 「모른다」는 <b>키가 없는 것</b>으로 말한다. }
    if ALanguage <> '' then
    begin
      LMsg.S['language'] := ALanguage;
    end;

    FWebView.PostWebMessage(LMsg.ToJSON);
  finally
    LMsg.Free;
  end;

  Result := True;
end;

function TMarkdownEditor.PasteFromClipboard: Boolean;
begin
  Result := False;

  if FReadOnly or not FReady or not Assigned(FWebView) then
  begin
    Exit;
  end;

  var LText := '';

  { 주의: 클립보드는 프로세스 사이의 공유 자원이라 다른 앱이 잠가 두면 열기가 실패한다
    (Clipbrd 가 EClipboardException 을 던진다). 흔하지는 않지만 정상 실행 중에 일어날 수
    있는 일이라 예외로 앱을 세우지 않고, 붙여넣기 한 번을 포기하고 로그를 남긴다. }
  try
    if Clipboard.HasFormat(CF_UNICODETEXT) then
    begin
      LText := Clipboard.AsText;
    end;
  except
    on E: Exception do
    begin
      TLog.Instance.Warn(Format('마크다운 편집기: 클립보드를 읽지 못했다: %s: %s',
        [E.ClassName, E.Message]), 'MarkdownEditor');

      Exit;
    end;
  end;

  if LText = '' then
  begin
    Exit;
  end;

  var LMsg := TJsonObject.Create;
  try
    LMsg.S['type'] := 'insertText';
    LMsg.S['text'] := LText;
    FWebView.PostWebMessage(LMsg.ToJSON);
  finally
    LMsg.Free;
  end;

  Result := True;
end;

procedure TMarkdownEditor.PostEditCommand(const ACommand: string);
begin
  if not FReady or not Assigned(FWebView) then
  begin
    Exit;
  end;

  var LMsg := TJsonObject.Create;
  try
    LMsg.S['type'] := 'editCommand';
    LMsg.S['command'] := ACommand;
    FWebView.PostWebMessage(LMsg.ToJSON);
  finally
    LMsg.Free;
  end;
end;

function TMarkdownEditor.PostFind(const AText: string; ABackward, AMatchCase: Boolean): Boolean;
begin
  Result := False;

  { 주의: ReadOnly 를 보지 않는다 — 찾기는 문서를 바꾸지 않는다(SelectAll 과 같은 취급). }
  if not FReady or not Assigned(FWebView) then
  begin
    Exit;
  end;

  { 찾을 말이 없으면 「지우기」다 — 사용자가 입력칸을 비운 순간 강조가 남아 있으면 안 된다. }
  if AText = '' then
  begin
    Result := FindClear;

    Exit;
  end;

  { 주의: FindNext/FindPrev 가 다시 쓸 수 있게 기억한다. 페이지도 같은 값을 들고 있다가 「같은
    말이면 한 칸 이동, 다르면 새 검색」을 가른다 — 그 판정은 페이지 한 곳에만 둔다. }
  FFindText := AText;
  FFindMatchCase := AMatchCase;

  var LMsg := TJsonObject.Create;
  try
    LMsg.S['type'] := 'find';
    LMsg.S['text'] := AText;
    LMsg.B['backward'] := ABackward;
    LMsg.B['matchCase'] := AMatchCase;
    FWebView.PostWebMessage(LMsg.ToJSON);
  finally
    LMsg.Free;
  end;

  Result := True;
end;

function TMarkdownEditor.PostReplace(const AText, AReplaceWith: string; AAll, AMatchCase: Boolean): Boolean;
begin
  Result := False;

  if FReadOnly or not FReady or not Assigned(FWebView) or (AText = '') then
  begin
    Exit;
  end;

  { 바꾸기도 「찾던 말」을 세운다 — 바꾼 뒤 F3 이 같은 말로 이어지게. }
  FFindText := AText;
  FFindMatchCase := AMatchCase;

  var LMsg := TJsonObject.Create;
  try
    LMsg.S['type'] := 'replace';
    LMsg.S['text'] := AText;
    LMsg.S['with'] := AReplaceWith;
    LMsg.B['all'] := AAll;
    LMsg.B['matchCase'] := AMatchCase;
    FWebView.PostWebMessage(LMsg.ToJSON);
  finally
    LMsg.Free;
  end;

  Result := True;
end;

function TMarkdownEditor.Print: Boolean;
begin
  { 주의: PostEditCommand 는 준비 전이면 조용히 나간다 — 그러면 앱이 「눌렀는데 아무 일도 없다」를
    설명할 수 없다. 같은 조건을 여기서 한 번 보고 돌려준다(CopyToClipboard 와 같은 계약).
    주의: ReadOnly 는 보지 않는다 — 인쇄는 문서를 바꾸지 않는다. }
  Result := FReady and Assigned(FWebView);

  if not Result then
  begin
    Exit;
  end;

  PostEditCommand('print');
end;

function TMarkdownEditor.EffectiveAssetsBase: string;
begin
  { 주의: <b>웹에서 온 문서가 우선</b>이다 — <see cref="DocumentBaseUrl"/> 이 서 있으면 문서 자체가
    원격에 있다는 뜻이고, 그때 상대 경로는 <b>그 서버</b>를 가리킨다. 로컬 폴더 매핑을
    함께 걸어 둘 이유가 없다(둘이 동시에 뜻을 가지는 문서는 없다). }
  if FDocumentBaseUrl <> '' then
  begin
    Exit(FDocumentBaseUrl);
  end;

  if FDocumentFolder <> '' then
  begin
    Exit(MDEDITOR_ASSETS_BASE);
  end;

  Result := '';
end;

procedure TMarkdownEditor.PushAssetsBase;
begin
  if not Assigned(FWebView) then
  begin
    Exit;
  end;

  var LMsg := TJsonObject.Create;
  try
    LMsg.S['type'] := 'setAssetsBase';
    LMsg.S['assetsBase'] := EffectiveAssetsBase;

    FWebView.PostWebMessage(LMsg.ToJSON);
  finally
    LMsg.Free;
  end;
end;

procedure TMarkdownEditor.PushMarkdown(const AValue: string);
begin
  if not Assigned(FWebView) then
  begin
    Exit;
  end;

  // 새 문서가 실리면 실행취소 이력도 갈린다 — 페이지가 곧 editState 로 진짜 값을 밀어
  // 주지만, 그때까지는 「모른다」에 해당하는 False 로 둔다(메뉴가 잠겨 있는 편이 맞다).
  FCanUndo := False;
  FCanRedo := False;

  { 커서 자리도 옛 문서 것이다 — 새 문서에서 커서가 어디에 놓일지는 페이지가 알려 준다. }
  FHasSelection := False;
  FInTable := False;
  FOnRawTable := False;

  { 주의: 보고 있던 자리도 옛 문서 것이다 — 새 문서는 첫머리에서 시작한다. 페이지도 곧
    viewPlace 를 밀어 주지만, 그 사이에 소스로 돌아가면 <b>옛 문서의 절</b>로 옮긴다. }
  FActiveHeadingText := '';
  FActiveHeadingLevel := 0;
  FActiveHeadingOrdinal := 0;
  FActivePlaceRatio := 0;

  { 주의: 찾아 둔 개수도 옛 문서 것이다. 페이지가 곧 findResult(0)를 보내 주지만, 그 사이에
    호스트가 이 값을 읽으면 새 문서에 대해 옛 개수를 답한다.
    주의: FFindText 는 비우지 않는다 — 찾던 말은 문서가 아니라 사용자에게 속한다(선언부 주석). }
  FFindMatchCount := 0;
  FFindCurrentIndex := 0;

  // 주의: 페이지의 편집기 내용을 다시 세우는 모든 자리(문서 전환·§11 되돌리기·재로드)는
  //   이 함수를 거친다 — 그래서 여기서 새 토큰을 발급하는 것이 "새 문서가 실렸다"를
  //   가리키는 유일한 지점이 된다. HandleWebMessage 가 이 값과 다른 changed 를 버린다.
  Inc(FDocToken);

  { 주의: <b>여기부터가 「세우는 중」이다.</b> 긴 문서는 페이지가 파싱해 문서 트리를 세우는 데
    몇 초가 걸리는데, 그동안 화면에는 <b>아무 일도 일어나지 않는 것처럼</b> 보인다.
    이 값을 내려 주는 곳은 editState 를 받는 자리 한 곳뿐이다(HandleWebMessage). }
  FLoading := True;

  var LMsg := TJsonObject.Create;
  try
    LMsg.S['type'] := 'setMarkdown';
    LMsg.S['text'] := AValue;
    LMsg.B['readOnly'] := FReadOnly;
    LMsg.I['docToken'] := FDocToken;

    { 주의: 기준을 모르면 빈 값을 보낸다 — 페이지는 그때 상대 경로를 손대지 않는다(상대 경로
      이미지는 깨져 보인다). 아는데도 안 보내면 방금 연 문서의 그림만 깨진다. }
    LMsg.S['assetsBase'] := EffectiveAssetsBase;

    FWebView.PostWebMessage(LMsg.ToJSON);
  finally
    LMsg.Free;
  end;
end;

procedure TMarkdownEditor.PushReadOnly;
begin
  if not Assigned(FWebView) then
  begin
    Exit;
  end;

  var LMsg := TJsonObject.Create;
  try
    LMsg.S['type'] := 'setReadOnly';
    LMsg.B['readOnly'] := FReadOnly;
    FWebView.PostWebMessage(LMsg.ToJSON);
  finally
    LMsg.Free;
  end;
end;

{ 구문 색 하나를 JSON 에 싣는다 — <c>TColors.SysNone</c> 이면 넣지 않는다(페이지의 기본값이 산다). }
procedure AddSyntaxColor(ASyntax: TJsonObject; const AName: string; AColor: TColor);
begin
  if AColor = TColors.SysNone then
  begin
    Exit;
  end;

  ASyntax.S[AName] := ColorToHexColor(AColor);
end;

function TMarkdownEditor.HasSyntaxColors: Boolean;
begin
  Result := (FSyntaxKeywordColor <> TColors.SysNone) or (FSyntaxStringColor <> TColors.SysNone) or
    (FSyntaxNumberColor <> TColors.SysNone) or (FSyntaxCommentColor <> TColors.SysNone) or
    (FSyntaxNameColor <> TColors.SysNone) or (FSyntaxAttributeColor <> TColors.SysNone);
end;

procedure TMarkdownEditor.SetSyntaxColor(var AField: TColor; AValue: TColor);
begin
  if AField = AValue then
  begin
    Exit;
  end;

  AField := AValue;

  { 준비 전이면 PushTheme 가 알아서 물러난다 — ready 때 다시 밀린다. }
  PushTheme;
end;

procedure TMarkdownEditor.SetSyntaxAttributeColor(AValue: TColor);
begin
  SetSyntaxColor(FSyntaxAttributeColor, AValue);
end;

procedure TMarkdownEditor.SetSyntaxCommentColor(AValue: TColor);
begin
  SetSyntaxColor(FSyntaxCommentColor, AValue);
end;

procedure TMarkdownEditor.SetBodyFontName(const AValue: string);
begin
  if FBodyFontName = AValue then
  begin
    Exit;
  end;

  FBodyFontName := AValue;

  { 주의: 테마와 <b>같은 메시지</b>로 나간다 — 두 벌을 두면 어느 것이 나중에 도착하는지에 따라
    화면이 달라진다. 아직 준비 전이면 PushTheme 가 조용히 물러나고, 준비되는 순간 한 번
    더 불린다(OnReady 경로). }
  PushTheme;
end;

procedure TMarkdownEditor.SetBodyFontSize(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FBodyFontSize = AValue then
  begin
    Exit;
  end;

  FBodyFontSize := AValue;

  PushTheme;
end;

procedure TMarkdownEditor.SetSyntaxKeywordColor(AValue: TColor);
begin
  SetSyntaxColor(FSyntaxKeywordColor, AValue);
end;

procedure TMarkdownEditor.SetSyntaxNameColor(AValue: TColor);
begin
  SetSyntaxColor(FSyntaxNameColor, AValue);
end;

procedure TMarkdownEditor.SetSyntaxNumberColor(AValue: TColor);
begin
  SetSyntaxColor(FSyntaxNumberColor, AValue);
end;

procedure TMarkdownEditor.SetSyntaxStringColor(AValue: TColor);
begin
  SetSyntaxColor(FSyntaxStringColor, AValue);
end;

procedure TMarkdownEditor.SetZoomPercent(AValue: Integer);
begin
  { 주의: 0 이하를 그대로 넘기면 <b>화면이 사라진다</b> — 웹뷰의 배율은 0 을 거르지 않는다. }
  if AValue < 10 then
  begin
    AValue := 10;
  end;

  if FZoomPercent = AValue then
  begin
    Exit;
  end;

  FZoomPercent := AValue;

  if Assigned(FWebView) then
  begin
    { 주의: <b>준비 전에 줘도 된다</b> — 웹뷰가 값을 들고 있다가 만들어질 때 스스로 먹인다
      (TWebView.SetZoomFactor / ready 처리). }
    FWebView.ZoomFactor := AValue / 100;
  end;
end;

procedure TMarkdownEditor.ScrollToPlace(const AHeadingText: string;
  AHeadingLevel, AHeadingOrdinal: Integer; ARatio: Double);
begin
  if not FReady or not Assigned(FWebView) then
  begin
    { 주의: 대기열을 만들지 않는다 — 부르는 쪽이 <b>문서가 실린 뒤</b>(OnDocumentLoaded) 부르는
      것이 계약이다. 여기서 미뤄 두면 「언제 적 위치인지」를 아무도 모르게 된다. }
    Exit;
  end;

  var LMsg := TJsonObject.Create;
  try
    LMsg.S['type'] := 'scrollTo';

    { 주의: <c>O['heading']</c> 는 <b>없으면 만들어 붙인다</b> — 제목이 있을 때만 만진다(System.Json 함정). }
    if AHeadingText <> '' then
    begin
      var LHead := LMsg.O['heading'];

      LHead.S['text'] := AHeadingText;
      LHead.I['level'] := AHeadingLevel;
      LHead.I['ordinal'] := AHeadingOrdinal;
    end;

    LMsg.F['ratio'] := ARatio;
    FWebView.PostWebMessage(LMsg.ToJSON);
  finally
    LMsg.Free;
  end;
end;

procedure TMarkdownEditor.PushTheme;
begin
  if not FReady or not Assigned(FWebView) then
  begin
    Exit;
  end;

  var LMsg := TJsonObject.Create;
  try
    LMsg.S['type'] := 'setTheme';
    { 주의: <b>준 것만 싣는다</b> — 빈 값을 실으면 페이지가 CSS 변수를 <b>무효</b>로 만들어,
      <c>style.css</c> 의 대체 글꼴이 아니라 <b>브라우저 기본 글꼴</b>로 떨어진다.
      「안 준 것」과 「빈 값」은 다르다(아래 구문 색과 같은 규칙). }
    if FBodyFontName <> '' then
    begin
      LMsg.S['fontFamily'] := FBodyFontName;
    end;

    if FBodyFontSize > 0 then
    begin
      LMsg.I['fontSize'] := FBodyFontSize;
    end;

    { 주의: 코드 블록 구문 색 — <b>준 것만</b> 싣는다(published 의 SyntaxKeywordColor 설명 참조).
      하나도 주지 않았으면 <c>syntax</c> 자체를 만들지 않아 페이지가 제 기본값을 그대로 쓴다.
      주의: <c>O['syntax']</c> 는 읽기처럼 보이지만 <b>없으면 만들어 붙인다</b> — 그래서 넣을
      것이 있을 때만 만진다(System.Json 의 함정). }
    if HasSyntaxColors then
    begin
      var LSyn := LMsg.O['syntax'];

      AddSyntaxColor(LSyn, 'keyword', FSyntaxKeywordColor);
      AddSyntaxColor(LSyn, 'string', FSyntaxStringColor);
      AddSyntaxColor(LSyn, 'number', FSyntaxNumberColor);
      AddSyntaxColor(LSyn, 'comment', FSyntaxCommentColor);
      AddSyntaxColor(LSyn, 'name', FSyntaxNameColor);
      AddSyntaxColor(LSyn, 'attr', FSyntaxAttributeColor);
    end;

    FWebView.PostWebMessage(LMsg.ToJSON);
  finally
    LMsg.Free;
  end;
end;

procedure TMarkdownEditor.RedirectToBundle;
begin
  { 주의: OnSourceChanged/OnNavigationCompleted 는 WebView2 콜백의 스택 위에서 불린다 —
    그 안에서 곧바로 네이티브를 되부르면 재진입이다(Vcl.Edge.pas 의 WMWebViewReady
    설명과 같은 계열: 콜백 스택 안에서 네이티브를 되부르지 않는다). 실행을 한 틱
    미루되, 클로저가 Self 를 그대로 캡처하면 그 사이 컴포넌트가 해제됐을 때 해제된
    메모리를 읽는다 — RemoveQueuedEvents(nil) 로는 못 막는다(RTL 판정이 nil 에서
    항상 거짓이라 no-op, System.Async.pas 설명 참조). 생존 토큰으로 감싼 PostAlive 를
    쓴다: LoadBundle 은 이미 이 클래스의 메서드라 Alive 가 False 로 내려간 뒤에는
    호출 자체가 걸러진다. }
  TAsync.PostAlive(FAliveToken, LoadBundle);
end;

procedure TMarkdownEditor.Redo;
begin
  if FReadOnly then
  begin
    Exit;
  end;

  PostEditCommand('redo');
end;

function TMarkdownEditor.ReplaceAll(const AText, AReplaceWith: string; AMatchCase: Boolean): Boolean;
begin
  Result := PostReplace(AText, AReplaceWith, True, AMatchCase);
end;

function TMarkdownEditor.ReplaceCurrent(const AText, AReplaceWith: string; AMatchCase: Boolean): Boolean;
begin
  Result := PostReplace(AText, AReplaceWith, False, AMatchCase);
end;

function TMarkdownEditor.RequestClipboardText(ACut: Boolean): Boolean;
begin
  Result := False;

  // 주의: 동기 왕복이 이미 진행 중이면 물러난다 — FlushPendingChanges 의 재진입 가드와 같은
  //   이유다(그 XML doc 참조). 특히 이 왕복이 거둔 changed 의 OnChange 안에서 다시
  //   들어오는 경로가 실제로 성립한다.
  if FInClipboardRequest or FInFlush or (csDestroying in ComponentState) or not FReady
    or not Assigned(FWebView) then
  begin
    Exit;
  end;

  var LArg := 'false';

  if ACut then
  begin
    LArg := 'true';
  end;

  FClipboardText := '';
  FClipboardReceived := False;
  FInClipboardRequest := True;
  try
    { 페이지가 선택 영역을 마크다운으로 직렬화해 clipboardText 로 보낸다. 그 메시지는 이
      호출이 끝나는 순간(Vcl.Edge 의 FSyncScriptDepth 가 0 으로 내려가는 시점) 정상 경로로
      HandleWebMessage 를 타므로, 아래로 내려왔을 때는 FClipboardText 가 이미 채워져 있다.
      주의: 본문을 스크립트 반환값으로 받지 않는 이유: ExecuteScriptSync 의 버퍼가 4096자다 —
      「모두 선택 → 복사」면 그 자리에서 잘린다. 반환값은 확인용 'true' 뿐이다. }
    var LResult: string;

    if not (FWebView.ExecuteScriptSync(Format(MDEDITOR_CLIPBOARD_SCRIPT, [LArg]), LResult)
      and (LResult = MDEDITOR_SCRIPT_OK)) then
    begin
      Exit;
    end;
  finally
    FInClipboardRequest := False;
  end;

  // 주의: 선택이 비어 있으면 페이지가 아무것도 보내지 않는다 — 그때는 클립보드를 건드리지
  //   않는다. 빈 값으로 덮으면 사용자가 다른 곳에서 복사해 둔 것이 사라진다.
  if not FClipboardReceived then
  begin
    Exit;
  end;

  // 읽기와 같은 이유로 감싼다(PasteFromClipboard 주석 참조) — 다른 앱이 클립보드를 잠갔을
  // 때 예외로 앱을 세우지 않는다.
  try
    Clipboard.AsText := FClipboardText;
  except
    on E: Exception do
    begin
      TLog.Instance.Warn(Format('마크다운 편집기: 클립보드에 넣지 못했다: %s: %s',
        [E.ClassName, E.Message]), 'MarkdownEditor');

      Exit;
    end;
  end;

  Result := True;
end;

procedure TMarkdownEditor.SetOutlineVisible(AValue: Boolean);
begin
  if FOutlineVisible = AValue then
  begin
    Exit;
  end;

  FOutlineVisible := AValue;

  PostOutlineVisible;
end;

procedure TMarkdownEditor.PostOutlineVisible;
begin
  { 주의: 준비 전이면 보내지 않는다 — 최초 로드 뒤 WMWebViewReady 가 지금 값으로 한 번 보낸다.
    그래야 탭을 여는 순간 설정을 넣어도 놓치지 않는다(ReadOnly 와 같은 규약). }
  if not FReady or not Assigned(FWebView) then
  begin
    Exit;
  end;

  var LMsg := TJsonObject.Create;
  try
    LMsg.S['type'] := 'setOutline';
    LMsg.B['visible'] := FOutlineVisible;
    FWebView.PostWebMessage(LMsg.ToJSON);
  finally
    LMsg.Free;
  end;
end;

procedure TMarkdownEditor.SelectAll;
begin
  PostEditCommand('selectAll');
end;

procedure TMarkdownEditor.SetBundleDir(const AValue: string);
begin
  if FBundleDir = AValue then
  begin
    Exit;
  end;

  FBundleDir := AValue;

  // 최초 초기화(CreateWnd) 전이면 필드만 갱신 — 그 초기화가 최신 값으로 처음 로드한다.
  if FInitialized and not FNoRuntime then
  begin
    LoadBundle;
  end;
end;

procedure TMarkdownEditor.SetDocumentBaseUrl(const AValue: string);
begin
  if FDocumentBaseUrl = AValue then
  begin
    Exit;
  end;

  FDocumentBaseUrl := AValue;

  if FReady then
  begin
    PushAssetsBase;
  end;
end;

procedure TMarkdownEditor.SetDocumentFolder(const AValue: string);
begin
  if FDocumentFolder = AValue then
  begin
    Exit;
  end;

  FDocumentFolder := AValue;

  if not Assigned(FWebView) then
  begin
    Exit;
  end;

  { 주의: 같은 호스트 이름으로 다시 부르면 매핑이 «교체»된다(SetVirtualHostNameToFolderMapping
    규정) — 문서를 「다른 이름으로 저장」해 폴더가 바뀌어도 호스트 이름은 그대로 두면 된다.
    주의: 웹뷰가 아직 준비 전이면 TWebView 가 보관해 두었다가 준비되는 순간 걸어 준다.
    주의: 빈 값에는 매핑할 것이 없다(해제하는 export 는 없다 — 다음 매핑이 덮어쓴다). }
  if FDocumentFolder <> '' then
  begin
    FWebView.AddVirtualHost(MDEDITOR_ASSETS_HOST, FDocumentFolder);
  end;

  { 주의: 준비된 뒤에 폴더가 바뀌는 자리가 실제로 있다 — 새 문서에 그림을 붙여넣으면 앱이 그
    자리에서 「다른 이름으로 저장」을 받고, 그때 처음 폴더가 생긴다. 여기서 알려 주지 않으면
    페이지는 기준이 빈 채로 남아 <b>방금 넣은 그림만 깨져 보인다</b>. 본문을 다시 보내는 것으로
    해결하면 대기 중인 타이핑·실행취소 이력이 날아가므로 전용 메시지로 간다. }
  if FReady then
  begin
    PushAssetsBase;
  end;
end;

procedure TMarkdownEditor.SetMarkdown(const AValue: string);
begin
  FMarkdown := AValue;
  FModified := False;

  if not FReady then
  begin
    Exit;
  end;

  PushMarkdown(AValue);
end;

procedure TMarkdownEditor.SetModified(AValue: Boolean);
begin
  FModified := AValue;
end;

function TMarkdownEditor.GetAcceptHostFileDrop: Boolean;
begin
  Result := Assigned(FWebView) and FWebView.AcceptHostFileDrop;
end;

procedure TMarkdownEditor.SetAcceptHostFileDrop(AValue: Boolean);
begin
  if Assigned(FWebView) then
  begin
    FWebView.AcceptHostFileDrop := AValue;
  end;
end;

function TMarkdownEditor.GetOnExternalFileDrop: TWebViewFilesEvent;
begin
  Result := nil;

  if Assigned(FWebView) then
  begin
    Result := FWebView.OnExternalFileDrop;
  end;
end;

procedure TMarkdownEditor.SetOnExternalFileDrop(AValue: TWebViewFilesEvent);
begin
  if Assigned(FWebView) then
  begin
    FWebView.OnExternalFileDrop := AValue;
  end;
end;

function TMarkdownEditor.GetAllowExternalDrop: Boolean;
begin
  Result := FAllowExternalDrop;
end;

procedure TMarkdownEditor.SetAllowExternalDrop(AValue: Boolean);
begin
  FAllowExternalDrop := AValue;

  { 주의: 웹뷰는 CreateWnd 에서 만들어진다 — 그 전에 정해질 수 있으므로 값은 여기 두고,
    만들어질 때 CreateWebView 가 다시 입힌다. }
  if Assigned(FWebView) then
  begin
    FWebView.AllowExternalDrop := AValue;
  end;
end;
procedure TMarkdownEditor.SetReadOnly(AValue: Boolean);
begin
  if FReadOnly = AValue then
  begin
    Exit;
  end;

  FReadOnly := AValue;

  // 주의: Ready 전이면 아무것도 보내지 않는다 — 최초 setMarkdown 에 readOnly 가 함께
  //   실린다(PushMarkdown 참조). 여기서 보내 봐야 페이지에 받을 문서가 아직 없다.
  if FReady then
  begin
    PushReadOnly;
  end;
end;

procedure TMarkdownEditor.InsertTable(ARows, ACols: Integer);
begin
  if not FReady or FReadOnly or not Assigned(FWebView) then
  begin
    Exit;
  end;

  { 페이지도 한 번 더 자른다(둘 다 바깥에서 오는 값을 믿지 않는다) — 여기서 먼저 자르는
    것은 「보낸 것과 만들어진 것이 다르다」를 없애기 위해서다. }
  var LRows := EnsureRange(ARows, 1, MDEDITOR_TABLE_MAX_SIDE);
  var LCols := EnsureRange(ACols, 1, MDEDITOR_TABLE_MAX_SIDE);

  var LMsg := TJsonObject.Create;
  try
    LMsg.S['type'] := 'tableCommand';
    LMsg.S['command'] := mdtInsert.ToString;
    LMsg.I['rows'] := LRows;
    LMsg.I['cols'] := LCols;
    FWebView.PostWebMessage(LMsg.ToJSON);
  finally
    LMsg.Free;
  end;
end;

procedure TMarkdownEditor.TableCommand(ACommand: TMarkdownTableCommand);
begin
  { ApplyFormat 과 같은 관문이다 — 준비 전이나 읽기 전용이면 보내지 않는다(페이지도 한 번
    더 확인한다). 주의: 커서가 표 안인지는 <b>여기서 보지 않는다</b>: 그 판단의 근거는 페이지가
    밀어 준 값이라 언제나 조금 낡았고, 실제로 할 수 있는지는 페이지가 그 자리에서 안다. }
  if not FReady or FReadOnly or not Assigned(FWebView) then
  begin
    Exit;
  end;

  var LMsg := TJsonObject.Create;
  try
    LMsg.S['type'] := 'tableCommand';
    LMsg.S['command'] := ACommand.ToString;
    FWebView.PostWebMessage(LMsg.ToJSON);
  finally
    LMsg.Free;
  end;
end;

procedure TMarkdownEditor.Undo;
begin
  if FReadOnly then
  begin
    Exit;
  end;

  PostEditCommand('undo');
end;

{$ENDREGION}

{$REGION 'TMarkdownEditor (편집·실행 취소·찾기)'}
function TMarkdownEditor.CanCut: Boolean;
begin
  Result := HasSelection and not ReadOnly;
end;

function TMarkdownEditor.CanCopy: Boolean;
begin
  Result := HasSelection;
end;

function TMarkdownEditor.CanPaste: Boolean;
begin
  Result := not ReadOnly;
end;

function TMarkdownEditor.CanDelete: Boolean;
begin
  Result := HasSelection and not ReadOnly;
end;

function TMarkdownEditor.CanSelectAll: Boolean;
begin
  Result := True;
end;

procedure TMarkdownEditor.EditCut;
begin
  CutToClipboard;
end;

procedure TMarkdownEditor.EditCopy;
begin
  CopyToClipboard;
end;

procedure TMarkdownEditor.EditPaste;
begin
  PasteFromClipboard;
end;

procedure TMarkdownEditor.EditDelete;
begin
  DeleteSelection;
end;

procedure TMarkdownEditor.EditSelectAll;
begin
  SelectAll;
end;

function TMarkdownEditor.UndoTargetCanUndo: Boolean;
begin
  Result := CanUndo and not ReadOnly;
end;

function TMarkdownEditor.UndoTargetCanRedo: Boolean;
begin
  Result := CanRedo and not ReadOnly;
end;

procedure TMarkdownEditor.EditUndo;
begin
  Undo;
end;

procedure TMarkdownEditor.EditRedo;
begin
  Redo;
end;

function TMarkdownEditor.CanFind(ACommand: TFindCommand): Boolean;
begin
  { 찾기 입력은 앱이 붙이는 찾기 막대가 맡는다 — 여기서는 걸린 결과 사이를 오간다. }
  Result := (ACommand in [fdFindNext, fdFindPrev]) and (FindMatchCount > 0);
end;

procedure TMarkdownEditor.ExecuteFind(ACommand: TFindCommand);
begin
  case ACommand of
    fdFindNext:
      FindNext;
    fdFindPrev:
      FindPrev;
  end;
end;

function TMarkdownEditor.CanFormat(ACommand: TFormatCommand): Boolean;
begin
  Result := (ACommand in [fmBold, fmItalic, fmStrikeOut, fmBullets]) and FReady and not FReadOnly;
end;

function TMarkdownEditor.HasFormat(ACommand: TFormatCommand): Boolean;
begin
  Result := False;
end;

procedure TMarkdownEditor.ExecuteFormat(ACommand: TFormatCommand);
begin
  case ACommand of
    fmBold:
      ApplyFormat(mdfBold);
    fmItalic:
      ApplyFormat(mdfItalic);
    fmStrikeOut:
      ApplyFormat(mdfStrike);
    fmBullets:
      ApplyFormat(mdfBulletList);
  end;
end;
{$ENDREGION}

function TMarkdownEditor.AutomationKind: TAutomationKind;
begin
  Result := akDocument;
end;

end.
