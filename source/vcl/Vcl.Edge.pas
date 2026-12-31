{$WARN SYMBOL_PLATFORM OFF}
unit Vcl.Edge;

{******************************************************************************
  TWebView — VCL hosting control based on lumiwebview.dll (WebView2).
  At runtime a native child HWND covers the surface; at design time / without WebView2 installed a D2D placeholder is
  shown.
  DLL import declarations are inline in the implementation section (no separate Api unit needed).
******************************************************************************}

interface

{$REGION 'uses'}
uses
  Vcl.ActionTargets,
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.UITypes,
  Winapi.Windows,
  Winapi.Messages,
  Winapi.ActiveX,   { IDropTarget·RegisterDragDrop — the way the host receives drops over the preview }
  Vcl.WinControls,
  Vcl.ExtCtrls,     { TTimer — upper limit when the first document signal does not come }
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.Style,
  Vcl.Bar,            { TPopupMenu — the context menu event passes the menu }
  Vcl.UIAProvider,
  Vcl.Color;
{$ENDREGION}

const
  /// <summary>Own-window notification that the web view is ready.</summary>
  /// <remarks>
  ///   Warning: the native callback only posts this message — the actual initialization is done by
  ///   <c>WMWebViewReady</c> (see its description).
  /// </remarks>
  WM_WEBVIEW_READY = WM_USER + $5C1;
  /// <summary>Own-window notification that a message the page sent with <c>window.chrome.webview.postMessage</c> (JS side) arrived.</summary>
  /// <remarks>
  ///   Warning: the native callback (<c>WV_MessageCB</c>) only copies the string to the heap and posts it with this
  ///   message — the actual <c>OnWebMessage</c> is raised by <c>WMWebViewMessage</c>
  ///   (same reason as <c>WM_WEBVIEW_READY</c>: no reentrancy).
  ///   <para>Warning: it is not because of threads. It arrives only on the thread that created the WebView (= main) —
  ///   see the record at <c>WV_MessageCB</c>.</para>
  /// </remarks>
  WM_WEBVIEW_MESSAGE = WM_USER + $5C2;
  /// <summary>Internal signal the document creation script sends on the first document's DOMContentLoaded — not passed to the app.</summary>
  WV_SHOWN_MESSAGE = '{"__sc":"shown"}';

type
  /// <summary>Navigation completed event. ASuccess=True means success, AStatusCode is the HTTP status code.</summary>
  TWebViewNavCompletedEvent = procedure(ASender: TObject; ASuccess: Boolean; AStatusCode: Integer) of object;

  /// <summary>Document title change event.</summary>
  TWebViewTitleEvent = procedure(ASender: TObject; const ATitle: string) of object;

  /// <summary>Source URL change event.</summary>
  TWebViewSourceEvent = procedure(ASender: TObject; const AUri: string) of object;

  /// <summary>Message sent by the web page.</summary>
  /// <param name="AJson">The text as is if the page sent a string; its JSON if it sent an object, number and so on.</param>
  /// <remarks>Warning: called on the main thread — the DLL callback is not connected directly but passed via window message.</remarks>
  TWebViewMessageEvent = procedure(ASender: TObject; const AJson: string) of object;

  /// <summary>The host received a file dragged from outside — the full path comes.</summary>
  /// <remarks>Warning: different from a drop given by the page. The web's <c>File</c> object has only a name, no path.</remarks>
  TWebViewFilesEvent = procedure(ASender: TObject; const AFiles: TArray<string>) of object;

  /// <summary>The web view's process died.</summary>
  /// <param name="AKind">WebView2's <c>COREWEBVIEW2_PROCESS_FAILED_KIND</c>.
  ///   0=browser process, 1=renderer exited, 2=renderer unresponsive, 3=frame renderer, 4=other.</param>
  /// <remarks>
  ///   Warning: if you do not listen to this, the screen dies without a word. The native window vanishes and only the
  ///   placeholder this control drew there (the <c>TWebView</c> text) shows, so to the user it looks only like "the
  ///   preview does not work" — and nothing is left in the log.
  ///   Warning: it happens easily with large documents: when the renderer exhausts memory only that process dies.
  ///   Warning: it can be revived with <c>Reload</c> (renderer death is recoverable). When the browser process died (0)
  ///   the environment must be recreated, so it does not revive in place.
  /// </remarks>
  TWebViewProcessFailedEvent = procedure(ASender: TObject; AKind: Integer) of object;

  /// <summary>One set of printing/PDF baking settings.</summary>
  /// <remarks>
  ///   Warning: lengths are in inches (WebView2's unit). If you want to work in mm, the caller divides — changing units
  ///   here would put a calculation between the native side and this record and make a place to diverge.
  ///   Warning: 0 means "not specified", and there the WebView2 default applies.
  ///   Warning: only for margins is 0 meaningful ("no margin"), so <c>-1</c> is "not specified".
  /// </remarks>
  TWebViewPrintSettings = record
    Landscape: Boolean;
    /// <summary>Zoom ratio (1.0 = 100%). 0 is 1.0.</summary>
    Scale: Double;
    /// <summary>Paper width and height (inches). 0 is default (Letter).</summary>
    PageWidth: Double;
    PageHeight: Double;
    /// <summary>The four margins (inches). -1 means not specified.</summary>
    MarginTop: Double;
    MarginBottom: Double;
    MarginLeft: Double;
    MarginRight: Double;
    /// <summary>Whether to print background colors and backgrounds. Warning: must be True for code block and table shading to appear.</summary>
    PrintBackgrounds: Boolean;
    /// <summary>Whether to print header and footer (page number, date).</summary>
    /// <remarks>Warning: this is the only way to produce page numbers — Chromium does not support <c>@page</c> margin
    ///   boxes (<c>@top-center</c> etc.), so CSS cannot print page numbers.</remarks>
    HeaderAndFooter: Boolean;
    /// <summary>Header text. Document title if empty.</summary>
    HeaderTitle: string;
    /// <summary>Footer address. Current URI if empty.</summary>
    FooterUri: string;
    /// <summary>Printer name for printing without dialog. Default printer if empty.</summary>
    PrinterName: string;
    /// <summary>A set with every value "not specified" — start from here.</summary>
    class function Default: TWebViewPrintSettings; static;
  end;

  /// <summary>Printing/PDF baking finished.</summary>
  /// <remarks>Warning: called on the main thread. Warning: it does not come for printing with a dialog —
  ///   we do not know when the user will close it.</remarks>
  TWebViewPrintDoneEvent = procedure(ASender: TObject; ASuccess: Boolean) of object;

  /// <summary>
  ///   Event deciding whether the host takes a key pressed while the page has focus.
  /// </summary>
  /// <param name="ASender">This web view.</param>
  /// <param name="AKey">Virtual key code (<c>VK_*</c>; letters uppercase like <c>Ord('S')</c>).</param>
  /// <param name="AShift">Modifier keys held (<c>ssCtrl</c>, <c>ssShift</c>, <c>ssAlt</c>).</param>
  /// <param name="AForwardToHost">
  ///   Setting it to True means the page does not receive the key and <c>WM_KEYDOWN</c> is delivered to the root form's
  ///   window — warning: delivery only. The code handling the key must be on the form separately (see
  ///   <see cref="OnAcceleratorKey"/>).
  ///   It is always False on entry — untouched, the page takes it all as before.
  /// </param>
  /// <remarks>
  ///   Warning: do no work here; just set True and leave. This event is called synchronously in the middle of
  ///   WebView2's key event stack — the actual action happens later, after the native side posts <c>WM_KEYDOWN</c>
  ///   (<c>WM_SYSKEYDOWN</c> for Alt combinations) to the root window. Only the judgment is done here.
  ///   <para>
  ///   Warning: do not free forms or controls inside this handler (<c>Free</c>, <c>Release</c>, <c>Close</c>). If this
  ///   web view is inside, the place for the native code to return to disappears and execution continues on a freed
  ///   context (UAF). Modal dialogs are forbidden for the same reason — a modal loop on top of this stack keeps the key
  ///   event from returning, and if the form closes meanwhile the same accident happens.
  ///   </para>
  ///   <para>Warning: do not call <c>ExecuteScriptSync</c> either — it reenters the native pump
  ///   (see "why it is not blocked by code" of <see cref="OnAcceleratorKey"/> for the grounds).</para>
  /// </remarks>
  TWebViewAccelKeyEvent = procedure(ASender: TObject; AKey: Word;
    AShift: TShiftState; var AForwardToHost: Boolean) of object;

  /// <summary>Kind of permission the page requested.</summary>
  /// <remarks>
  ///   Warning: the order must equal WebView2's <c>COREWEBVIEW2_PERMISSION_KIND</c> — the native value is taken as the
  ///   ordinal as is. A value outside this list from the runtime comes as <c>wpkUnknown</c>.
  /// </remarks>
  TWebViewPermissionKind = (
    wpkUnknown,
    wpkMicrophone,
    wpkCamera,
    wpkGeolocation,
    wpkNotifications,
    wpkOtherSensors,
    wpkClipboardRead,
    wpkMultipleAutomaticDownloads,
    wpkFileReadWrite,
    wpkAutoplay,
    wpkLocalFonts,
    wpkMidiSystemExclusiveMessages,
    wpkWindowManagement
  );

  /// <summary>Answer to a permission request.</summary>
  TWebViewPermissionState = (
    /// <summary>The browser asks the user.</summary>
    wpsDefault,
    /// <summary>Allows without asking.</summary>
    wpsAllow,
    /// <summary>Denies without asking.</summary>
    wpsDeny
  );

  /// <summary>The page requested a permission — a chance to change the answer.</summary>
  /// <param name="AUri">Address of the requesting page.</param>
  /// <param name="AKind">Permission kind.</param>
  /// <param name="AUserInitiated">True if the request came from a user action (click etc.).</param>
  /// <param name="AState">
  ///   Holds the default judgment on entry — <c>wpsAllow</c> for our pages (<c>scres:</c>, <c>file:</c>,
  ///   <c>*.localhost</c>, loopback, hosts set with <see cref="TWebView.AddVirtualHost"/>), otherwise
  ///   <c>wpsDefault</c>. Untouched, it goes as is.
  /// </param>
  /// <remarks>
  ///   Warning: called synchronously on the WebView2 event stack — just judge and leave. Do not open a modal (to ask
  ///   the user, leave it <c>wpsDefault</c> and let the browser do it).
  /// </remarks>
  TWebViewPermissionEvent = procedure(ASender: TObject; const AUri: string;
    AKind: TWebViewPermissionKind; AUserInitiated: Boolean;
    var AState: TWebViewPermissionState) of object;

  /// <summary>Kind of JS dialog the page wants to open.</summary>
  TWebViewScriptDialogKind = (
    wdkAlert,
    wdkConfirm,
    wdkPrompt,
    wdkBeforeUnload
  );

  /// <summary>The page wants to open <c>alert</c>, <c>confirm</c>, <c>prompt</c> or <c>beforeunload</c>.</summary>
  /// <param name="AKind">Dialog kind.</param>
  /// <param name="AUri">Address of the opening page.</param>
  /// <param name="AMessage">Text the page gave.</param>
  /// <param name="AText">Input value of prompt. On entry, the default the page gave.</param>
  /// <param name="AAccept">True for OK. False on entry.</param>
  /// <param name="AHandled">
  ///   Set True to use this handler's answer. Left False, a platform dialog appears (on) or it is silently cancelled (off)
  ///   according to <see cref="TWebView.BuiltInScriptDialogs"/>.
  /// </param>
  /// <remarks>
  ///   Warning: called outside the WebView2 event stack — opening a modal here is fine. The page script is stopped
  ///   meanwhile.
  ///   Warning: if you opened a modal, do not touch this web view after returning — the window may have closed and the
  ///   web view been freed meanwhile. Return the answer only via the arguments.
  /// </remarks>
  TWebViewScriptDialogEvent = procedure(ASender: TObject; AKind: TWebViewScriptDialogKind;
    const AUri, AMessage: string; var AText: string; var AAccept: Boolean;
    var AHandled: Boolean) of object;

  /// <summary>What the place where the context menu was opened is.</summary>
  TWebViewContextTarget = (
    wctPage,
    wctImage,
    wctSelectedText,
    wctAudio,
    wctVideo
  );

  /// <summary>Information about the place where the context menu was requested.</summary>
  TWebViewContextMenuInfo = record
    /// <summary>Kind of the place opened.</summary>
    Target: TWebViewContextTarget;
    /// <summary>Opened over an input field.</summary>
    IsEditable: Boolean;
    /// <summary>Page address.</summary>
    PageUri: string;
    /// <summary>If opened over a link, its address; otherwise an empty string.</summary>
    LinkUri: string;
    /// <summary>If opened over an image or media, its address; otherwise an empty string.</summary>
    SourceUri: string;
    /// <summary>Selected text. Empty string if none.</summary>
    SelectionText: string;
  end;

  /// <summary>Just before showing the context menu — a chance to add or remove items, or handle it yourself.</summary>
  /// <param name="AInfo">Information about the place opened.</param>
  /// <param name="AMenu">
  ///   Menu to show. With <see cref="TWebView.BuiltInContextMenu"/> on, edit commands (undo, cut, copy, paste, select
  ///   all …) are already in it. Add an item and that item's <c>OnClick</c> is called. Warning: this menu is freed
  ///   after the handler ends and it is shown — do not hold a reference.
  /// </param>
  /// <param name="AHandled">Set True to not show the menu (the host handled it itself).</param>
  /// <remarks>Warning: an empty menu is not shown.</remarks>
  TWebViewContextMenuEvent = procedure(ASender: TObject;
    const AInfo: TWebViewContextMenuInfo; AMenu: TPopupMenu;
    var AHandled: Boolean) of object;

  /// <summary>WebView2 settings that can be turned on and off on one web view (<see cref="TWebView.SetSetting"/>).</summary>
  /// <remarks>
  ///   Warning: being an enumeration and not a name string is intentional — the native
  ///   <c>WebViewContext::SetSetting</c> silently discards unknown names (no exception, no log). Exposing the string as
  ///   is would let one typo become the defect "I set it and nothing happens", caught by neither compiler nor tests.
  ///   <para>Five of the six names the native side accepts are here. The sixth, <c>defaultBackgroundColor</c>, is a
  ///   color rather than a boolean, so it is separate — see <see cref="TWebView.DefaultBackgroundColor"/>.</para>
  /// </remarks>
  TWebViewSetting = (
    /// <summary>WebView2 (Chromium) default right-click menu. Native default off.</summary>
    /// <remarks>Warning: when on, this appears instead of the platform menu of <see cref="TWebView.BuiltInContextMenu"/>
    ///   (a browser menu including back, reload, print and inspect).</remarks>
    wvsContextMenus,
    /// <summary>F12 developer tools. Native default off.</summary>
    wvsDevTools,
    /// <summary>WebView2 (Chromium) default JS dialogs. Native default off.</summary>
    /// <remarks>Warning: when on, neither <see cref="TWebView.OnScriptDialog"/> nor platform dialogs come —
    ///   WebView2 raises that event only when the default dialogs are off.</remarks>
    wvsScriptDialogs,
    /// <summary>User zooms with Ctrl+wheel and Ctrl+±. WebView2 default on.</summary>
    wvsZoomControl,
    /// <summary>Status bar at the bottom left appearing when hovering a link. WebView2 default on.</summary>
    wvsStatusBar
  );

  /// <summary>Set of <see cref="TWebViewSetting"/>.</summary>
  TWebViewSettings = set of TWebViewSetting;

  /// <summary>Who decides the document's CSS <c>color-scheme</c>.</summary>
  TWebViewColorScheme = (
    /// <summary>Follows the app theme (default) - undecorated form controls and scrollbars get the same brightness as the app.</summary>
    pcsApp,
    /// <summary>The page decides - nothing is injected.</summary>
    pcsPage,
    /// <summary>Always light - for places needing white paper such as print preview.</summary>
    pcsLight,
    /// <summary>Always dark.</summary>
    pcsDark
  );

  /// <summary>Result of an extended command (request interception, cookies, scale, suspend).</summary>
  TWebViewResult = (
    /// <summary>Success ("sent" for asynchronous commands).</summary>
    wvrOk,
    /// <summary>WebView2 returned failure.</summary>
    wvrFailed,
    /// <summary>The web view is not ready yet.</summary>
    wvrNotReady,
    /// <summary>The installed WebView2 runtime or <c>lumiwebview.dll</c> does not know the feature.</summary>
    wvrNotSupported,
    /// <summary>Wrong argument.</summary>
    wvrInvalidArg
  );

  /// <summary>Kind of request to intercept — same order as WebView2's <c>COREWEBVIEW2_WEB_RESOURCE_CONTEXT</c>.</summary>
  TWebViewResourceContext = (
    /// <summary>All.</summary>
    wrcAll,
    /// <summary>Document (navigation).</summary>
    wrcDocument,
    /// <summary>Stylesheet.</summary>
    wrcStylesheet,
    /// <summary>Image.</summary>
    wrcImage,
    /// <summary>Media.</summary>
    wrcMedia,
    /// <summary>Font.</summary>
    wrcFont,
    /// <summary>Script.</summary>
    wrcScript,
    /// <summary>XMLHttpRequest.</summary>
    wrcXhr,
    /// <summary>fetch.</summary>
    wrcFetch,
    /// <summary>Text track.</summary>
    wrcTextTrack,
    /// <summary>EventSource.</summary>
    wrcEventSource,
    /// <summary>WebSocket.</summary>
    wrcWebSocket,
    /// <summary>Web app manifest.</summary>
    wrcManifest,
    /// <summary>Signed Exchange.</summary>
    wrcSignedExchange,
    /// <summary>ping.</summary>
    wrcPing,
    /// <summary>CSP violation report.</summary>
    wrcCspViolationReport,
    /// <summary>Other.</summary>
    wrcOther
  );

  /// <summary>Browsing data to delete — the order is the bit order of WebView2's <c>COREWEBVIEW2_BROWSING_DATA_KINDS</c>.</summary>
  TWebViewBrowsingDataKind = (
    /// <summary>File systems.</summary>
    bdkFileSystems,
    /// <summary>IndexedDB.</summary>
    bdkIndexedDb,
    /// <summary>localStorage.</summary>
    bdkLocalStorage,
    /// <summary>WebSQL.</summary>
    bdkWebSql,
    /// <summary>Cache Storage.</summary>
    bdkCacheStorage,
    /// <summary>All DOM storage.</summary>
    bdkAllDomStorage,
    /// <summary>Cookies.</summary>
    bdkCookies,
    /// <summary>All site data.</summary>
    bdkAllSite,
    /// <summary>Disk cache.</summary>
    bdkDiskCache,
    /// <summary>Download history.</summary>
    bdkDownloadHistory,
    /// <summary>Autofill.</summary>
    bdkGeneralAutofill,
    /// <summary>Saved passwords.</summary>
    bdkPasswordAutosave,
    /// <summary>Browsing history.</summary>
    bdkBrowsingHistory,
    /// <summary>Site settings.</summary>
    bdkSettings,
    /// <summary>All profile data.</summary>
    bdkAllProfile,
    /// <summary>Service workers.</summary>
    bdkServiceWorkers
  );
  /// <summary>Set of browsing data to delete. An empty set means "all".</summary>
  TWebViewBrowsingDataKinds = set of TWebViewBrowsingDataKind;

  /// <summary>Renderer memory target.</summary>
  TWebViewMemoryLevel = (
    /// <summary>Normal.</summary>
    wmlNormal,
    /// <summary>Low — to keep hidden web views light.</summary>
    wmlLow
  );

  /// <summary>One request caught by a filter — passed by <see cref="TWebView.OnWebResourceRequested"/>.</summary>
  /// <remarks>
  ///   Warning: valid only while the event runs. Methods that change headers or give a response work only inside it;
  ///   taking it outside and calling them touches a freed request.
  /// </remarks>
  TWebViewRequest = record
  private
    FHandle: Pointer;
    FUri: string;
    FMethod: string;
    FHeaders: string;
    FContext: TWebViewResourceContext;
  public
    /// <summary>Value of one header. Empty string if absent.</summary>
    /// <param name="AName">Header name (case ignored).</param>
    function HeaderValue(const AName: string): string;
    /// <summary>Adds or changes a header — the place to carry <c>Authorization</c> only to allowed origins.</summary>
    /// <returns>True if added.</returns>
    function SetHeader(const AName, AValue: string): Boolean;
    /// <summary>Removes a header.</summary>
    /// <returns>True if removed.</returns>
    function RemoveHeader(const AName: string): Boolean;
    /// <summary>Answers with this response without sending to the network.</summary>
    /// <param name="AStatusCode">HTTP status code.</param>
    /// <param name="AReason">Reason phrase (e.g. <c>OK</c>).</param>
    /// <param name="AHeaders">Headers as "Name: value" lines joined with CRLF.</param>
    /// <param name="ABody">Body bytes.</param>
    /// <returns>True if the response was set.</returns>
    function Respond(AStatusCode: Integer; const AReason, AHeaders: string;
      const ABody: TBytes): Boolean;
    /// <summary>Request address.</summary>
    property Uri: string read FUri;
    /// <summary>HTTP method.</summary>
    property Method: string read FMethod;
    /// <summary>Headers as "Name: value" lines joined with CRLF.</summary>
    property Headers: string read FHeaders;
    /// <summary>Kind of request.</summary>
    property Context: TWebViewResourceContext read FContext;
  end;

  /// <summary>Raised just before a request caught by a filter goes out.</summary>
  /// <param name="ARequest">Request — valid only during the event.</param>
  /// <param name="AHandled">True counts it as handled and skips the built-in serving (<c>scres://</c>).
  ///   A request given a response (<c>Respond</c>) counts as handled without setting it.</param>
  /// <remarks>
  ///   Warning: called synchronously on the WebView2 event stack — only change headers and leave right away.
  ///   Do not open modal windows or pump messages. Only filtered requests come, so set narrow filters.
  /// </remarks>
  TWebViewRequestEvent = procedure(ASender: TObject; const ARequest: TWebViewRequest;
    var AHandled: Boolean) of object;

  /// <summary>The status code of a filtered response arrived — the place to notice a session ended by 401.</summary>
  TWebViewResponseEvent = procedure(ASender: TObject; const AUri: string;
    AStatusCode: Integer) of object;

  /// <summary>Answer of an asynchronous extended command — the meaning of the value differs per command.</summary>
  TWebViewIntProc = reference to procedure(AValue: Integer);

  /// <summary>Answer of the cookie list. A negative <c>ACount</c> is failure.</summary>
  TWebViewCookiesProc = reference to procedure(ACount: Integer; const ACookies: string);

  /// <summary>
  ///   VCL control hosting lumiwebview.dll (WebView2 based) as a child HWND.
  ///   At design time or without the WebView2 runtime it shows a D2D placeholder.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TWebView = class(TCustomControl, IAccessibleControl, INavigateTarget, IViewTarget)
  private
    /// <summary>
    ///   Virtual hosts registered before ready. Kept one per line as <c>host=folder</c>.
    /// </summary>
    /// <remarks>
    ///   Warning: the native side accepts mappings only after the web view is made — creation is asynchronous, so
    ///   calling right after <c>Create</c> makes <c>WebViewContext::AddVirtualHost</c> silently discard it with
    ///   <c>if (!m_webview) return;</c>. Then the page opens but only the virtual host is missing, showing as an
    ///   unrelated symptom like "search does not work".
    ///   For the same reason as <c>FPendingUrl</c>, they are gathered here and set all at once in the ready callback.
    /// </remarks>
    FPendingHosts: TStringList;
    /// <summary>The web view was entrusted to a parking window while the window was destroyed — reattached when the new window stands.</summary>
    FParked: Boolean;
    /// <summary>Messages the page sent while parked — passed in order after reattaching.</summary>
    FParkedMessages: TStringList;
    /// <summary>Bytes of <see cref="SetArchiveMemory"/> called before ready. Applied when ready.</summary>
    /// <remarks>
    ///   Warning: same reason as <c>FPendingHosts</c> — <c>WebViewContext::SetArchiveMemory</c> is also valid only
    ///   after the web view is made. Gathered here and applied once in the ready callback.
    /// </remarks>
    FPendingArchive: TBytes;
    /// <summary>Password kept together with <see cref="FPendingArchive"/> (empty string if none).</summary>
    FPendingArchivePassword: string;
    /// <summary><see cref="SetArchiveMemory"/> has been called before ready.</summary>
    /// <remarks>
    ///   Warning: <c>Length &gt; 0</c> of <c>FPendingArchive</c> alone cannot tell "called with an empty array" from
    ///   "never called" — after ready an empty array must act as archive release
    ///   (<c>WebViewContext::SetArchiveMemory</c>), so whether it was called is kept separately.
    /// </remarks>
    FHasPendingArchive: Boolean;
    /// <summary><c>WV_CreateAsync</c> has not returned yet.</summary>
    /// <remarks>
    ///   Warning: the only mark separating "still creating" from "already destroyed". Both have <c>FWebView = nil</c>,
    ///   so that value alone cannot tell them apart, yet the former must receive the ready callback and the latter must
    ///   never receive it (calling a freed context is an AV). Without this flag it dies every time a window closes.
    /// </remarks>
    FCreating: Boolean;
    /// <summary>Depth of nested <see cref="ExecuteScriptSync"/> synchronous waits.</summary>
    /// <remarks>
    ///   Warning: a counter, not a Boolean. While waiting, the native pump may run other callbacks
    ///   (<c>WV_NavCompletedCB</c> etc.), and if their handler calls <c>ExecuteScriptSync</c> again, with a Boolean
    ///   flag the inner call ending would lower it and leave the outer wait unprotected. Greater than 0 means
    ///   reentering.
    ///   <para>Messages arriving while this is set are collected in <see cref="FDeferredMessages"/> and processed at
    ///   once right after it drops to 0.</para>
    /// </remarks>
    FSyncScriptDepth: Integer;
    /// <summary>Heap strings of messages that arrived while <see cref="FSyncScriptDepth"/> &gt; 0.</summary>
    /// <remarks>
    ///   Warning: they must not be posted again. The inner <c>PeekMessageW(PM_REMOVE)</c> loop of the native
    ///   <c>PumpWaitForEvent</c> never empties, so putting an arrived message straight back in the same queue is an
    ///   infinite loop (in a markdown editor, where messages keep coming while editing, this is not a rare condition but
    ///   the normal one). Only the pointers are kept in this list instead of the queue.
    ///   <para>The destruction path must also free remaining pointers (same reason as draining window messages) — see
    ///   <see cref="ClearDeferredMessages"/>.</para>
    /// </remarks>
    FDeferredMessages: TList<Pointer>;
    FAcceptHostFileDrop: Boolean;
    FAllowExternalDrop: Boolean;
    FBuiltInContextMenu: Boolean;
    FBuiltInScriptDialogs: Boolean;
    FPageColorScheme: TWebViewColorScheme;
    FPageTheme: Boolean;
    FPageThemeCss: string;
    FPageThemeScript: string;
    FShowBorder: Boolean;
    FDropTarget: IUnknown;
    FDefaultBackgroundColor: TColor;
    FPendingUrl: string;
    /// <summary>Text received by <see cref="NavigateToString"/> before ready. Shown when ready.</summary>
    /// <remarks>
    ///   Warning: it is not discarded for being before ready. If the parent is not visible yet, the web view's window is
    ///   not even made (VCL's <c>UpdateShowing</c>), so a dialog that loaded content before showing the window with
    ///   <c>ShowModal</c> would, if discarded, open with an empty web view — no exception, no log.
    ///   Same remedy as <c>FPendingUrl</c>.
    /// </remarks>
    FPendingHtml: string;
    /// <summary><see cref="NavigateToString"/> has been called.</summary>
    /// <remarks>Warning: empty text is a valid call too, so <c>Length</c> cannot separate it from "not called"
    ///   (same reason as <see cref="FHasPendingArchive"/>).</remarks>
    FHasPendingHtml: Boolean;
    FReady: Boolean;
    /// <summary>A web view born hidden has not been shown yet.</summary>
    FRevealPending: Boolean;
    /// <summary>Upper limit timer that shows it even if the signal does not come.</summary>
    FRevealTimer: TTimer;
    /// <summary>Settings whose value has been set with <see cref="SetSetting"/>.</summary>
    /// <remarks>
    ///   Warning: "what was turned on" and "what was decided" differ. Holding only what was turned on cannot tell
    ///   "decided off" from "never touched", so after the web view is ready the off instruction vanishes entirely. So
    ///   whether specified and the value are kept separately (same reason as <c>FHasPendingArchive</c>).
    /// </remarks>
    FSettingsAssigned: TWebViewSettings;
    /// <summary>Those of <see cref="FSettingsAssigned"/> set to True.</summary>
    FSettingsEnabled: TWebViewSettings;
    FUrl: string;
    FUserDataFolder: string;
    FWebView: Pointer;
    FZoomFactor: Double;

    FOnAcceleratorKey: TWebViewAccelKeyEvent;
    FOnContextMenu: TWebViewContextMenuEvent;
    FOnDocumentTitleChanged: TWebViewTitleEvent;
    FOnExternalFileDrop: TWebViewFilesEvent;
    FOnNavigationCompleted: TWebViewNavCompletedEvent;
    FOnPermissionRequested: TWebViewPermissionEvent;
    FOnPrintDone: TWebViewPrintDoneEvent;
    FOnProcessFailed: TWebViewProcessFailedEvent;
    FOnReady: TNotifyEvent;
    FOnScriptDialog: TWebViewScriptDialogEvent;
    FOnSourceChanged: TWebViewSourceEvent;
    FOnWebMessage: TWebViewMessageEvent;
    FOnWebResourceRequested: TWebViewRequestEvent;
    FOnWebResourceResponseReceived: TWebViewResponseEvent;
    /// <summary>Added request filters — <c>context=pattern</c> per line. Set again if the web view is reborn.</summary>
    FRequestFilters: TStringList;
    FResponseStatusFilter: Integer;
    /// <summary>DPI of the host window just before parking — if different on reattach, the raster scale is fitted to the new window. 0 = unknown.</summary>
    FParkedDpi: UINT;
    /// <summary>Position of the native web view in the form window (form window coordinates) — the native side is told only on change.</summary>
    FHostPlace: TRect;
    /// <summary>Visibility the native web view is set to now (after born-hidden ends).</summary>
    FHostShown: Boolean;

    /// <summary>Sets the request filters, request callback and response callback on a newly made native web view.</summary>
    procedure ApplyRequestHooks;
    /// <summary>Whether an extended command can be called now — if not, puts the reason in <c>AResult</c>.</summary>
    function  CanUseExtension(out AResult: TWebViewResult): Boolean;
    procedure SetOnWebResourceResponseReceived(const AValue: TWebViewResponseEvent);
    procedure SetResponseStatusFilter(AValue: Integer);

    /// <summary>Injects the current theme into the page — both from the next document (before first paint) and the current document (live).</summary>
    /// <remarks>
    ///   Warning: the remedy for "only the first screen of the web view has the wrong theme". Sending the theme only as
    ///   a message after <c>ready</c> leaves the page drawing meanwhile with its own CSS defaults (editor white, chat
    ///   black) — the root is "the theme is unknown at first paint".
    ///   <para>With the native document creation script, <c>--sc-*</c> and <c>color-scheme</c> are injected into
    ///   <c>:root</c> before page scripts, and the profile's color scheme (scrollbars, form controls,
    ///   <c>prefers-color-scheme</c>) is fitted to the app theme too.</para>
    /// </remarks>
    procedure ApplyPageTheme;
    procedure SetPageColorScheme(AValue: TWebViewColorScheme);
    procedure SetPageTheme(AValue: Boolean);
    procedure SetPageThemeCss(const AValue: string);
    procedure SetPageThemeScript(const AValue: string);
    /// <summary>Background color this web view uses — <see cref="DefaultBackgroundColor"/>, or the theme's <c>bg</c>.</summary>
    /// <remarks>Warning: passed to the native side as a creation argument (version 200). There is no global default
    ///   color — each web view has its own.</remarks>
    function  ResolveBackgroundColor: TColor;
    /// <summary>Frees all heap strings piled in <see cref="FDeferredMessages"/> and empties it.</summary>
    procedure ClearDeferredMessages;
    /// <summary>Takes <c>WM_WEBVIEW_MESSAGE</c>s left in the queue and frees the carried strings.</summary>
    /// <remarks>Warning: when a window is destroyed the queue is discarded wholesale and no one frees the heap strings
    ///   in <c>LParam</c>. The existing <c>WM_WEBVIEW_READY</c> has <c>LParam</c> 0 so there was no such worry, but
    ///   that logic does not hold for messages carrying a payload.</remarks>
    procedure DrainQueuedMessages;
    /// <summary>Just before parking, collects messages left in the queue into <see cref="FParkedMessages"/>.</summary>
    /// <remarks>Warning: when the HWND is destroyed the queue is discarded, losing messages and leaking heap strings.
    ///   If an already issued ready notification is discarded before processing, only <c>FReady</c> stays true and
    ///   initialization never runs on reattach, so it is reverted.</remarks>
    procedure HarvestQueuedMessages;
    function  GetURL: string;
    /// <summary>Releases the native web view in a safe order.</summary>
    /// <remarks>See the description in the implementation — the order is everything about this method.</remarks>
    procedure ReleaseWebView;
    function  GetWebViewRevealed: Boolean;
    procedure RevealTimerTick(ASender: TObject);
    procedure RevealWebView;
    procedure SetDefaultBackgroundColor(const AValue: TColor);
    procedure SetURL(const AValue: string);
    procedure SetUserDataFolder(const AValue: string);
    procedure SetAllowExternalDrop(AValue: Boolean);
    procedure SetShowBorder(AValue: Boolean);
    procedure SetAcceptHostFileDrop(AValue: Boolean);
    /// <summary>Removes drop targets from WebView2's child windows and sets ours.</summary>
    procedure InstallHostDropTarget;
    /// <summary>
    ///   Actual window to put the native web view on — the form window drawing this control.
    /// </summary>
    /// <remarks>
    ///   Warning: the control has no window and <c>Handle</c> is a message-only window — a web view made as its child
    ///   does not appear on screen. It is made as a child of the form window and follows this control's position.
    /// </remarks>
    function HostWindow: HWND;
    /// <summary>Fits the native web view to this control's position (form window coordinates) and visibility. Called on every paint.</summary>
    procedure SyncHostWindow;
    /// <summary>Does the same to this web view's native windows (children of the form window placed here).</summary>
    procedure ForEachNativeWindow(const AProc: TProc<HWND>);
    /// <summary>Removes the drop targets set.</summary>
    procedure RemoveHostDropTarget;
    /// <summary>Reports an external file drop the host received.</summary>
    procedure DoExternalFileDrop(const AFiles: TArray<string>);
    procedure SetZoomFactor(const AValue: Double);
    /// <summary>Receives the message arrival notification and raises <c>OnWebMessage</c>.</summary>
    /// <remarks>
    ///   Warning: <c>WV_MessageCB</c> sends the string it copied to the heap in <c>LParam</c> — here it is taken out
    ///   and freed, then <c>DoWebMessage</c> is called.
    ///   <para>Warning: this detour is for reentrancy, not threads. The callback comes on the main thread (see
    ///   <c>WV_MessageCB</c>), but on WebView2's own stack, so raising a VCL event inside it lets a user handler call
    ///   back into native code.</para>
    /// </remarks>
    procedure WMWebViewMessage(var AMessage: TMessage); message WM_WEBVIEW_MESSAGE;
    /// <summary>Receives the ready notification and does the actual initialization (size, zoom, virtual hosts, navigation).</summary>
    /// <param name="AMessage">Window message.</param>
    /// <remarks>
    ///   Warning: the place so as not to call back native code from inside a callback. The ready callback is called by
    ///   WebView2 on its own stack, so calling back functions like <c>WV_Navigate</c> inside it touches, depending on
    ///   release/reentrancy timing, an already invalidated context — however many guards, not all cases are blocked.
    ///   <para>Deferring by message means messages in the queue vanish when the window is destroyed, so the OS blocks it
    ///   for us. No timing for us to reason about.</para>
    /// </remarks>
    procedure WMWebViewReady(var AMessage: TMessage); message WM_WEBVIEW_READY;
    function  IsZoomFactorStored: Boolean;
  protected
    /// <summary>Passes focus into the page when entered by Tab.</summary>
    /// <remarks>
    ///   Warning: the direction of entry is passed as is — entering with Shift+Tab, the page's last element must be
    ///   focused first. Passing without direction (PROGRAMMATIC) always goes to the first element, making reverse tab
    ///   navigation awkward.
    /// </remarks>
    procedure DoEnter; override;
    /// <summary>When the page returns focus to the host, passes to the next/previous control.</summary>
    /// <remarks>
    ///   Warning: without this Tab is trapped inside the page — pressing Tab on the last element cannot get out. The
    ///   native <c>MoveFocusRequested</c> must be received and passed to VCL <c>SelectNext</c> to continue the form's
    ///   tab order.
    ///   Warning: without sibling tab stops that alone is not enough — if <c>Parent</c> is a wrapper with only this
    ///   control as child, like <c>TMarkdownEditor</c>, the only tab stop candidate inside <c>Parent</c> is itself, so
    ///   <c>TWinControl.FindNextControl</c> returns itself. Then pressing Tab goes back into the page, a focus trap —
    ///   it climbs ancestors one level at a time to find a really different candidate (see implementation).
    /// </remarks>
    procedure MoveFocusOut(AForward: Boolean);
    /// <summary>Creates the WebView2 instance asynchronously after the window handle is created.</summary>
    procedure CreateWnd; override;
    /// <summary>Releases the WebView2 instance before the window handle is destroyed.</summary>
    procedure DestroyWnd; override;
    /// <summary>Accelerator key event dispatcher. Returns True if the host takes it.</summary>
    /// <param name="AKey">Virtual key code.</param>
    /// <param name="AShift">Modifier keys held.</param>
    /// <returns>True for a key to pass to the host. Always False without a handler.</returns>
    /// <remarks>
    ///   Warning: the default False is intentional — see <see cref="OnAcceleratorKey"/> for the grounds.
    /// </remarks>
    function  DoAcceleratorKey(AKey: Word; AShift: TShiftState): Boolean; virtual;
    /// <summary>Context menu event dispatcher.</summary>
    /// <param name="AInfo">Information about the place opened.</param>
    /// <param name="AMenu">Menu to show (default items may already be in it).</param>
    /// <returns>True if the host handled it itself and the menu should not be shown.</returns>
    function  DoContextMenu(const AInfo: TWebViewContextMenuInfo; AMenu: TPopupMenu): Boolean; virtual;
    /// <summary>Document title change event dispatcher.</summary>
    procedure DoDocumentTitleChanged(const ATitle: string); virtual;
    /// <summary>Navigation completed event dispatcher.</summary>
    procedure DoNavigationCompleted(ASuccess: Boolean; AStatusCode: Integer); virtual;
    /// <summary>Draws the placeholder with D2D at design time or without WebView2.</summary>
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    /// <summary>Permission request event dispatcher. <c>AState</c> carries the default judgment.</summary>
    procedure DoPermissionRequested(const AUri: string; AKind: TWebViewPermissionKind;
      AUserInitiated: Boolean; var AState: TWebViewPermissionState); virtual;
    /// <summary>Web view ready event dispatcher.</summary>
    procedure DoReady; virtual;
    /// <summary>JS dialog dispatcher — True if the handler handled it.</summary>
    /// <remarks>Warning: returning False makes a platform dialog appear according to <see cref="BuiltInScriptDialogs"/>.</remarks>
    function  DoScriptDialog(AKind: TWebViewScriptDialogKind; const AUri, AMessage: string;
      var AText: string; var AAccept: Boolean): Boolean; virtual;
    /// <summary>Source URL change event dispatcher.</summary>
    procedure DoSourceChanged(const AUri: string); virtual;
    /// <summary>Web message received event dispatcher.</summary>
    procedure DoWebMessage(const AJson: string); virtual;
    /// <summary>Adjusts the native web view along on size change.</summary>
    procedure Resize; override;
    procedure ShowingChanged; override;
    /// <summary>When the theme changes, updates the web view background color to the new theme color.</summary>
    /// <remarks>
    ///   Warning: both the global and this instance are updated — fixing only the global leaves already open web views
    ///   holding the old theme color, which flashes once when the page is reopened
    ///   (precedent: <c>TWebBrowser.ThemeChanged</c>).
    /// </remarks>
    procedure ThemeChanged; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    // IAccessibleControl — WebView2 hosting container (role only, no patterns).
    // WebView2 holds its own UIA tree, so the inner document content is not exposed separately.
    function  UIARole: TUIARole;
    function  UIAName: string;
    function  UIAValue: string;
    function  UIAPatterns: TUIAPatterns;
    function  UIAEnabled: Boolean;
    procedure UIAInvoke;
    function  UIAToggleState: TUIAToggle;
    procedure UIAToggle;
    function  UIAReadOnly: Boolean;
    procedure UIASetValue(const AValue: string);
    function  UIAElements: TUIAElements;
    procedure UIAElementInvoke(const AId: Integer);
    procedure UIAElementSelect(const AId: Integer);
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean);
    function  UIASelected: Boolean;
    procedure UIASelectSelf;
    procedure UIAElementToggle(const AId: Integer);
    function  UIARange: TUIARange;
    procedure UIARangeSetValue(const AValue: Double);
    function  UIAExpanded: Boolean;
    procedure UIAExpandSelf(const AExpand: Boolean);

    /// <summary>Adds a filter of requests to intercept — only caught requests come to <see cref="OnWebResourceRequested"/>.</summary>
    /// <param name="AUriPattern">WebView2 wildcard (<c>*</c> 0 or more characters, <c>?</c> one character). E.g. <c>https://api.example.com/*</c>.</param>
    /// <param name="AContext">Request kind. <c>wrcAll</c> for all.</param>
    /// <returns>Result of setting. Before ready it is held, set when ready, and <c>wvrOk</c> returned.</returns>
    /// <remarks>
    ///   Warning: this control remembers the filters — they are set again if the web view is reborn by theme or parent
    ///   change.
    ///   Warning: the broader the filter, the more cost of crossing to this app per request. Set only the origins
    ///   headers are to be carried to.
    /// </remarks>
    function  AddRequestFilter(const AUriPattern: string;
      AContext: TWebViewResourceContext = wrcAll): TWebViewResult;
    /// <summary>Removes an added filter (same pattern, same kind).</summary>
    /// <returns>Result of removal. <c>wvrInvalidArg</c> if there is no such filter.</returns>
    function  RemoveRequestFilter(const AUriPattern: string;
      AContext: TWebViewResourceContext = wrcAll): TWebViewResult;
    /// <summary>Navigates with method, headers and body — screens opened by POST, a first navigation passing a token by header.</summary>
    /// <param name="AUrl">Address.</param>
    /// <param name="AMethod">HTTP method. <c>GET</c> if empty.</param>
    /// <param name="AHeaders">Headers as "Name: value" lines joined with CRLF.</param>
    /// <param name="ABody">Body bytes (nil if none).</param>
    /// <returns>Result of sending. <c>wvrNotReady</c> before ready — not deferred.</returns>
    function  NavigateWithRequest(const AUrl, AMethod, AHeaders: string;
      const ABody: TBytes): TWebViewResult;
    /// <summary>Adds or changes one cookie.</summary>
    /// <param name="AExpiresUnix">Expiry time (seconds since 1970). 0 is a session cookie.</param>
    function  AddCookie(const AName, AValue, ADomain, APath: string; AHttpOnly: Boolean = False;
      ASecure: Boolean = False; AExpiresUnix: Double = 0): TWebViewResult;
    /// <summary>Deletes cookies matching name, domain and path.</summary>
    /// <param name="APath">Empty means all paths of that name and domain.</param>
    /// <remarks>Warning: it does not wait for deletion — calling <see cref="GetCookies"/> right away may still show
    ///   them (asking once more they are gone). <see cref="DeleteAllCookies"/> likewise.</remarks>
    function  DeleteCookies(const AName, ADomain: string; const APath: string = ''): TWebViewResult;
    /// <summary>Deletes all cookies of this profile.</summary>
    /// <remarks>Warning: per profile — cookies of all web views using the same user data folder are deleted.</remarks>
    function  DeleteAllCookies: TWebViewResult;
    /// <summary>Deletes all cookies that would be sent to <c>AUri</c> — empties one origin without knowing names (logout).</summary>
    /// <param name="AOnDone">Called with the number deleted when done (negative on failure). On the main thread.</param>
    /// <returns>Result of sending — <c>AOnDone</c> comes only when <c>wvrOk</c>.</returns>
    function  DeleteCookiesForUri(const AUri: string;
      const AOnDone: TWebViewIntProc = nil): TWebViewResult;
    /// <summary>Gets the cookies that would be sent to <c>AUri</c> (including HttpOnly).</summary>
    /// <returns>Result of sending — <c>AOnDone</c> comes only when <c>wvrOk</c>.</returns>
    function  GetCookies(const AUri: string; const AOnDone: TWebViewCookiesProc): TWebViewResult;
    /// <summary>Deletes browsing data.</summary>
    /// <param name="AKinds">What to delete. An empty set means all.</param>
    /// <param name="AOnDone">Called with <c>1</c> (success) or <c>0</c> (failure) when done.</param>
    /// <param name="AStartUnix">Range start (seconds since 1970).</param>
    /// <param name="AEndUnix">Range end. If greater than <c>AStartUnix</c>, only that range is deleted.</param>
    /// <returns>Result of sending — <c>AOnDone</c> comes only when <c>wvrOk</c>.</returns>
    /// <remarks>Warning: per profile (same as <see cref="DeleteAllCookies"/>).</remarks>
    function  ClearBrowsingData(AKinds: TWebViewBrowsingDataKinds;
      const AOnDone: TWebViewIntProc = nil; AStartUnix: Double = 0;
      AEndUnix: Double = 0): TWebViewResult;
    /// <summary>Gets the raster scale the web view draws at (1.0 = 96 DPI).</summary>
    function  GetRasterizationScale(out AScale: Double): TWebViewResult;
    /// <summary>Sets the raster scale.</summary>
    /// <remarks>Warning: if left following the monitor scale (<see cref="SetDetectMonitorScaleChanges"/>), it is overwritten when the monitor changes.</remarks>
    function  SetRasterizationScale(AScale: Double): TWebViewResult;
    /// <summary>Sets whether the web view follows monitor scale changes itself (WebView2 default is to follow).</summary>
    function  SetDetectMonitorScaleChanges(ADetect: Boolean): TWebViewResult;
    /// <summary>Fits the raster scale to the current parent window's DPI.</summary>
    /// <remarks>
    ///   Warning: the web view follows only the monitor scale, so when moved to a window of different DPI (torn-off
    ///   window) it draws at the old scale. This control calls it itself when reattaching after parking. Changes
    ///   nothing if the scale is the same.
    /// </remarks>
    function  SyncRasterizationScale: TWebViewResult;
    /// <summary>Puts the renderer of a hidden web view to sleep — reduces CPU and memory of hidden tabs.</summary>
    /// <param name="AOnDone">Called with <c>1</c> (asleep) or <c>0</c> (could not sleep) when done.</param>
    /// <returns>Result of sending.</returns>
    /// <remarks>Warning: WebView2 puts only hidden web views to sleep, so the native side hides the web view and then
    ///   puts it to sleep — call only on hidden tabs. <see cref="Resume"/> reverts the hiding.</remarks>
    function  TrySuspend(const AOnDone: TWebViewIntProc = nil): TWebViewResult;
    /// <summary>Wakes the sleeping renderer and shows again the web view hidden to put it to sleep.</summary>
    function  Resume: TWebViewResult;
    /// <summary>Sets the renderer's memory target.</summary>
    /// <returns><c>wvrNotSupported</c> if the runtime has no <c>ICoreWebView2_19</c>.</returns>
    function  SetMemoryUsageTargetLevel(ALevel: TWebViewMemoryLevel): TWebViewResult;
    /// <summary>Lowest status code to pass to <see cref="OnWebResourceResponseReceived"/>. Default 400.</summary>
    property ResponseStatusFilter: Integer read FResponseStatusFilter write SetResponseStatusFilter;
    /// <summary>
    ///   Maps a local folder to be seen as <c>https://&lt;host&gt;/</c>.
    /// </summary>
    /// <param name="AHostName">Virtual host name (e.g. <c>help.myapp.local</c>).</param>
    /// <param name="AFolderPath">Absolute path of the folder the host points to.</param>
    /// <remarks>
    ///   Warning: why needed: opening the same file as <c>file:///</c> makes the browser treat it as an origin-less
    ///   document, blocking <c>fetch</c> and XHR — documents that must read their own files, like MkDocs and search
    ///   indexes, die entirely. Opened by virtual host, the same folder becomes a normal origin and works as on the web,
    ///   without going to the network.
    ///   <para>May be called before the web view is ready — applied automatically when ready.</para>
    ///   <para>Warning: registering the same host name again, the later one wins (WebView2 rule).</para>
    /// </remarks>
    procedure AddVirtualHost(const AHostName, AFolderPath: string);
    /// <summary>Returns whether going to the previous page is possible.</summary>
    function  CanGoBack: Boolean;
    /// <summary>Returns whether going to the next page is possible.</summary>
    function  CanGoForward: Boolean;
    /// <summary>Saves the currently shown page as a PDF file.</summary>
    /// <param name="AFileName">File path to write. Overwritten if it exists.</param>
    /// <param name="ALandscape">True is landscape.</param>
    /// <param name="AScale">Zoom ratio (1.0 = 100%).</param>
    /// <returns>True on success. False without a web view or before ready.</returns>
    /// <remarks>
    ///   Warning: synchronous — blocks up to 30 seconds (the native side waits so). Calling on the UI thread freezes
    ///   the window meanwhile, so the caller had better show "saving" first.
    ///   Warning: no header or page numbers are added — the URL and date header the browser adds does not suit a
    ///   document the app made. If needed, the app draws it itself with the page's <c>@page</c>.
    /// </remarks>
    function  PrintToPdf(const AFileName: string; ALandscape: Boolean = False;
      AScale: Double = 1.0): Boolean;
    /// <summary>Bakes the current page into PDF — does not wait.</summary>
    /// <param name="AFileName">File path to write.</param>
    /// <param name="ASettings">Paper, margins, background, header. Start from <c>TWebViewPrintSettings.Default</c>.</param>
    /// <returns>True if sent. False without a web view or before ready.</returns>
    /// <remarks>
    ///   Warning: True means "sent", not "baked" — the result comes only via <see cref="OnPrintDone"/>.
    ///   Warning: this replaces <c>PrintToPdf</c>. That one freezes the window up to 30 seconds, and if the user closes
    ///   the window while it pumps messages during those 30 seconds, the callback runs on a control being freed —
    ///   the same shape as making an "app that does not close".
    /// </remarks>
    function  PrintToPdfAsync(const AFileName: string;
      const ASettings: TWebViewPrintSettings): Boolean;
    /// <summary>Prints to a printer — the screen as is.</summary>
    /// <param name="AShowDialog">True shows the browser's print preview (the user chooses).
    ///   Then <paramref name="ASettings"/> is not used — the dialog holds its own settings.</param>
    /// <returns>True if sent. False if the runtime does not know the feature (so the caller can fall back to the old way).</returns>
    /// <remarks>Warning: paper, PDF and screen use the same CSS — there is no path for print results to differ from the screen.</remarks>
    function  Print(const ASettings: TWebViewPrintSettings;
      AShowDialog: Boolean = True): Boolean;
    /// <summary>Creates the window and web view now — to prepare beforehand even in invisible dock tabs or off screen.</summary>
    /// <remarks>The parent chain must be able to have a window (<c>Parent</c> must be set).</remarks>
    procedure EnsureCreated;
    /// <summary>Runs JavaScript asynchronously. Runs only when the web view is ready.</summary>
    procedure ExecuteScript(const AScript: string);
    /// <summary>Runs a script and waits for and returns the result.</summary>
    /// <param name="AScript">JavaScript expression to run.</param>
    /// <param name="AResult">
    ///   Warning: not a JSON-encoded result — if the result value is a string, the native side strips the outer quotes
    ///   and unescapes before returning (<c>WebViewContext::ExecuteScriptSync</c>). Numbers, booleans, <c>null</c> and
    ///   objects come as JSON as is.
    ///   Warning: an empty string result has length 0 and cannot be told from failure — for scripts that may return a
    ///   string, the caller should wrap with <c>JSON.stringify(...)</c> so that at least the two characters <c>""</c>
    ///   come (the wrapper does not wrap for you — to avoid double wrapping with scripts that already produce strings).
    /// </param>
    /// <param name="ATimeoutMs">False if it does not finish within this time.</param>
    /// <returns>
    ///   True on success. False also when truncated by overflowing the result buffer (4096 characters) — even then
    ///   <c>AResult</c> holds the truncated value (do not judge success by length alone).
    /// </returns>
    /// <remarks>
    ///   Warning: a synchronous wait that pumps messages — only on the UI thread and only for short queries.
    ///   Do not fetch things of unknown length such as a body with this; receive them with <see cref="OnWebMessage"/>.
    ///   Warning: the native side keeps pumping messages while waiting — so <c>WM_WEBVIEW_MESSAGE</c> may reenter in the
    ///   middle of this call. Putting it straight back in the queue (re-Post) never empties the inner loop of the
    ///   native pump, an infinite loop, so messages arriving while this call runs are deferred and
    ///   <see cref="OnWebMessage"/> is raised at once right after the call ends (see <c>WMWebViewMessage</c>).
    ///   <para>Warning: a remaining risk: if the form itself is destroyed while waiting (when the pump processes
    ///   <c>WM_CLOSE</c>), the native side may erase the context beneath this call stack. This method cannot block that
    ///   root risk — do not close the form during a synchronous wait.</para>
    /// </remarks>
    function  ExecuteScriptSync(const AScript: string; out AResult: string;
      ATimeoutMs: Cardinal = 3000): Boolean;
    /// <summary>Goes to the previous page.</summary>
    procedure GoBack;
    /// <summary>Whether a navigation command can be done (INavigateTarget).</summary>
    function  CanNavigate(ACommand: TNavigateCommand): Boolean;
    /// <summary>Performs a navigation command (INavigateTarget).</summary>
    procedure ExecuteNavigate(ACommand: TNavigateCommand);
    /// <summary>Whether the view command can be done (IViewTarget).</summary>
    function  CanView(ACommand: TViewCommand): Boolean;
    /// <summary>Performs the view command (IViewTarget).</summary>
    procedure ExecuteView(ACommand: TViewCommand);
    /// <summary>Goes to the next page.</summary>
    procedure GoForward;
    /// <summary>Returns True if the WebView2 runtime is installed, otherwise False.</summary>
    /// <remarks>
    ///   A <c>class function</c>, so it can be asked directly without an instance as <c>TWebView.IsRuntimeInstalled</c>
    ///   — used to judge installation before making a web view (even before the form is created).
    ///   <para>Warning: it is the first call touching <c>lumiwebview.dll</c> delayed, so if the DLL itself is not
    ///   deployed an exception may occur — this method swallows it and returns False. <see cref="TWebView.CreateWnd"/>
    ///   also calls this method as is to judge before creating the web view. If the place asking "not installed" died
    ///   by exception because of not being installed, the app could make no decision with this value.</para>
    ///   <para>Warning: it is also False if the ABI version number of <c>lumiwebview.dll</c> differs from this binding
    ///   (200) — making a web view with a DLL of the same name and different arguments silently corrupts the stack.
    ///   Then the version number is logged once (<c>TLog</c>, tag <c>WebView</c>).</para>
    ///   <para>Warning: that is, False means runtime not installed or lumiwebview.dll version mismatch (or DLL not
    ///   deployed) — the app must not, looking only at this value, tell the user to "install the WebView2 runtime". On a
    ///   PC with mismatched versions reinstalling the runtime does not fix it.</para>
    /// </remarks>
    class function IsRuntimeInstalled: Boolean;
    /// <summary>Navigates to the given URL. If the web view is not ready, navigates automatically once ready.</summary>
    procedure Navigate(const AUrl: string);
    /// <summary>Shows an HTML string as is.</summary>
    /// <param name="AHtml">Full HTML document to show.</param>
    /// <remarks>
    ///   Before the web view is ready the string is kept and shown once it is (a later Navigate or NavigateToString
    ///   replaces what waits).
    /// </remarks>
    procedure NavigateToString(const AHtml: string);
    /// <summary>Sends a string to the page (arrives in JS's <c>message</c> event).</summary>
    /// <param name="AJson">String to send to the page. The JS side receives it as is in <c>event.data</c> of the
    ///   <c>message</c> event.</param>
    /// <remarks>
    ///   Warning: ignored if the web view is not ready — there is no waiting slot.
    /// </remarks>
    procedure PostWebMessage(const AJson: string);
    /// <summary>Creates the WebView2 environment beforehand. It is for the speed of the first web view appearing.</summary>
    /// <param name="AUserDataFolder">
    ///   WebView2 user data folder. If empty, the default path this control uses (<c>&lt;home&gt;\SCWebView2</c>) as is.
    /// </param>
    /// <remarks>
    ///   Warning: without calling it the user sees the cost. Creating the WebView2 environment launches browser
    ///   processes and takes hundreds of ms to seconds, which would otherwise happen the moment the first editor opens.
    ///   So ① only the caption appears on an empty screen, ② the browser appears black, and ③ gets its color only after
    ///   it is fully up. Created at app start, that time passes while the user does other things.
    ///   <para>Warning: call it before creating forms, in the initialization of the <c>.fpr</c> — after
    ///   <c>InitTheme</c>, before <c>Application.CreateForm</c>. It is meaningful only if called before instances exist,
    ///   so it is a <c>class procedure</c>.</para>
    ///   <para>Warning: the folder set here becomes the folder of all web views afterwards. If there is a cached
    ///   environment, the native side does not use the folder passed to <c>WebView_Create</c> or
    ///   <c>WebView_CreateAsync</c> — both compute the folder and use it only without a cache
    ///   (<c>WebViewContext.cpp</c>). So there is only one environment per process, and after this call an individual
    ///   web view's <see cref="UserDataFolder"/> is silently dead. If the app specifies a folder, pass the same value
    ///   here too.</para>
    ///   <para>Warning: so an empty value is not passed to the native side as is. The native default for empty is
    ///   <c>&lt;dll&gt;\cache</c>, but this control's default is <c>&lt;home&gt;\SCWebView2</c>, so passing it as is
    ///   would move the data folder just by calling this method — cookies and local storage look entirely wiped, and
    ///   since the cause is "one line added for speed" no one suspects it. So an empty value is filled with the
    ///   control's default.</para>
    ///   <para>Warning: from the second call it does nothing (the native <c>g_envRequested</c> lets it through only
    ///   once) — calling several times is safe.</para>
    ///   <para>Warning: it may be the first call touching <c>lumiwebview.dll</c> delayed. Without the DLL an exception
    ///   occurs, so it is swallowed the same way as in <see cref="IsRuntimeInstalled"/> — the app must come up even if
    ///   pre-initialization fails (if it could not be made, the first web view just makes it).</para>
    /// </remarks>
    class procedure PreInitialize(const AUserDataFolder: string = '');
    /// <summary>Creates web view controllers beforehand (default 1, max 4).</summary>
    /// <param name="ACount">Number to prewarm. 0 empties the prewarmed ones.</param>
    /// <param name="AUserDataFolder">Data folder. If empty, the same default as <see cref="PreInitialize"/>.</param>
    /// <remarks>
    ///   Warning: it covers a different stretch from <see cref="PreInitialize"/>. That one does environment creation
    ///   beforehand, this one the controller creation after it.
    ///   Controller creation is more than half of the time an editor takes to appear — this is the share left however
    ///   much the page is trimmed.
    ///   <para>Call it when the app is idle (right after startup, idle time). Each prewarmed one uses browser process
    ///   memory, so keep only as many as needed.</para>
    ///   <para>Warning: without prewarmed ones it is made as usual — this call is purely for speed, and even if it fails
    ///   (including the DLL not deployed) behavior does not change.</para>
    /// </remarks>
    class procedure Prewarm(ACount: Integer = 1; const AUserDataFolder: string = '');
    /// <summary>Reloads the current page.</summary>
    procedure Reload;
    /// <summary>Uses zip bytes as the site root (not unpacked into files).</summary>
    /// <param name="AData">Whole zip bytes.</param>
    /// <param name="APassword">Give for a password-protected zip. Empty string if none.</param>
    /// <remarks>
    ///   Warning: the DLL copies the buffer internally, so the source may be freed after the call.
    ///   Warning: may be called before the handle is created — kept and applied after ready (same way as
    ///   <see cref="AddVirtualHost"/>).
    /// </remarks>
    procedure SetArchiveMemory(const AData: TBytes; const APassword: string = '');
    /// <summary>Turns cross-origin restriction (CORS, same-origin policy) on or off. Decided once for the whole process.</summary>
    /// <param name="AEnabled">True to turn on. The default is off (lumiwebview.dll's old behavior as is).</param>
    /// <returns>True if applied. False if the web view environment already exists (too late).</returns>
    /// <remarks>
    ///   Warning: before the first web view — call it in the <c>.fpr</c> before <see cref="PreInitialize"/>.
    ///   Browser arguments are decided once per environment and do not change until the process ends.
    ///   <para>Warning: when off, all web view pages of this app run without cross-origin restriction.
    ///   Apps showing external sites should turn it on. If our pages rely on it being off and it cannot be turned on,
    ///   make only the web views showing external sites separately with <c>TWebBrowser.Isolated</c>
    ///   (=<c>WebView_CreateIsolated</c>, a separate environment with restriction on).</para>
    ///   <para>Warning: if apps using the same user data folder have different values, the later app's environment
    ///   creation fails — an app changing the value also uses a separate <see cref="UserDataFolder"/>.</para>
    /// </remarks>
    class function SetWebSecurityEnabled(AEnabled: Boolean): Boolean;
    /// <summary>Additional CSS to inject together with the theme, before the first paint.</summary>
    /// <remarks>
    ///   If the page uses CSS variables of its own names, map them to <c>--sc-*</c> here - then the bundle's
    ///   defaults (usually colors fixed to one theme) do not show in the first paint.
    ///   Example: <c>:root{--md-bg:var(--sc-bg)}</c>.
    ///   Warning: write colors as <c>var(--sc-*)</c>, not as values - this text is not rebuilt when the theme
    ///   changes. The values change on the <c>--sc-*</c> side.
    ///   Warning: the injected sheet is appended after the page CSS, so for the same selector this one wins.
    /// </remarks>
    property PageThemeCss: string read FPageThemeCss write SetPageThemeCss;
    /// <summary>Body of page JS that runs every time the theme is applied - it receives the argument <c>dark</c> (boolean).</summary>
    /// <remarks>
    ///   Runs once before the first paint (at document creation), then again whenever the app theme changes. Use it
    ///   for pages that need the theme moved into page-specific attributes or classes (DOM attributes that
    ///   <see cref="PageThemeCss"/> cannot reach).
    ///   Warning: at document creation <c>&lt;html&gt;</c> and <c>&lt;body&gt;</c> may not exist yet - if missing,
    ///   wait for them with a <c>MutationObserver</c>.
    ///   Runtime exceptions and syntax errors stay within this body - the rest of the theme script (<c>--sc-*</c>,
    ///   <c>data-sc-theme</c>, the <c>sc-theme</c> event) and the first document signal still run.
    /// </remarks>
    property PageThemeScript: string read FPageThemeScript write SetPageThemeScript;
    /// <summary>Turns one WebView2 setting of this web view on or off.</summary>
    /// <param name="ASetting">The setting to change.</param>
    /// <param name="AEnabled">True to turn it on.</param>
    /// <remarks>
    ///   Warning: may be called before the web view is ready - the value is kept and applied once ready
    ///   (the same way as <see cref="AddVirtualHost"/>). The native
    ///   <c>WebViewContext::SetSetting</c> silently drops it if there is no web view.
    ///   <para>Warning: the defaults are decided by the native side - this control does not touch settings that
    ///   were not called. Which value is the default is noted on each item of
    ///   <see cref="TWebViewSetting"/>.</para>
    /// </remarks>
    procedure SetSetting(ASetting: TWebViewSetting; AEnabled: Boolean);
    /// <summary>Stops the current navigation.</summary>
    procedure Stop;
  published
    property Align;
    property Anchors;
    property PopupMenu;
    property TabStop;
    property Visible;

    /// <summary>Initial background color of this web view only. <c>clNone</c> uses the theme's <c>bg</c>.</summary>
    /// <remarks>
    ///   Warning: passed to the native side as a creation argument (lumiwebview.dll version 200) - the controller
    ///   takes on this color in the holding window before it is moved into this control's window, so it has this
    ///   color from the first frame.
    ///   <para>Warning: changing it after ready re-applies it to this web view right away.</para>
    /// </remarks>
    property DefaultBackgroundColor: TColor read FDefaultBackgroundColor write SetDefaultBackgroundColor default clNone;
    /// <summary>URL to navigate to. Navigates automatically once the web view is ready.</summary>
    property URL: string read GetURL write SetURL;
    /// <summary>Path of the WebView2 user data folder. Empty uses the default path.</summary>
    property UserDataFolder: string read FUserDataFolder write SetUserDataFolder;
    /// <summary>Whether the web view has been revealed on screen - after being created hidden, it has passed one of
/// the first document signal, a navigation failure or the time limit.</summary>
    property WebViewRevealed: Boolean read GetWebViewRevealed;
    /// <summary>Whether the page receives things dragged in from outside (Windows Explorer, other apps). Default True.</summary>
    /// <remarks>
    ///   Warning: with False the drop falls to the host window. WebView2 declines external drops, so a drop there
    ///   is received by the drop target the host registered (<c>DragAcceptFiles</c>, <c>IDropTarget</c>) -
    ///   the host gets the file paths as they are.
    ///   <para>Warning: left alone (True), the page receives it as an HTML5 <c>drop</c>, and the web <c>File</c>
    ///   object has only a name and no path (browser security model). That is right if you need the contents, as
    ///   with a picture; if you need the path, as in "open this file", turn this off.</para>
    ///   <para>Warning: silently ignored if the runtime is too old to have <c>ICoreWebView2Controller4</c>
    ///   (1.0.1293.44 or later is needed) - then the page receives the drop.</para>
    /// </remarks>
    property AllowExternalDrop: Boolean read FAllowExternalDrop write SetAllowExternalDrop default True;
    /// <summary>Whether right click shows the platform edit menu (undo, cut, copy, paste, select all ...). Default True.</summary>
    /// <remarks>
    ///   Warning: WebView2's default menu is kept off, so turning this off means right click shows nothing and
    ///   there is no way to copy with the mouse.
    ///   <para>Only the edit commands that are possible at that spot are shown. Browser-looking items such as back,
    ///   reload, print and inspect are not included. To add more, use <see cref="OnContextMenu"/>.</para>
    ///   <para>Warning: if the page calls <c>preventDefault</c> on <c>contextmenu</c> (an editor with its own menu),
    ///   this menu does not show - the page's menu wins.</para>
    ///   <para>Warning: in a web view where <c>SetSetting(wvsContextMenus, True)</c> turned on Chromium's default
    ///   menu, that one shows regardless of this value.</para>
    /// </remarks>
    property BuiltInContextMenu: Boolean read FBuiltInContextMenu write FBuiltInContextMenu default True;
    /// <summary>Whether the page's <c>alert</c>, <c>confirm</c> and <c>prompt</c> are shown as platform dialogs. Default True.</summary>
    /// <remarks>
    ///   Warning: the default dialogs are kept off, so turning this off makes them silently disappear -
    ///   <c>alert</c> just passes and <c>confirm</c> is always False.
    ///   <para>Warning: <c>beforeunload</c> ("leave this page?") leaves without asking - protecting unsaved changes
    ///   is the host app's job, so if the page asked again the same question would be asked twice.</para>
    ///   <para>When False they are cancelled silently. If <see cref="OnScriptDialog"/> handles it, that comes
    ///   first.</para>
    /// </remarks>
    property BuiltInScriptDialogs: Boolean read FBuiltInScriptDialogs write FBuiltInScriptDialogs default True;
    /// <summary>Whether to inject the app theme into the page. Default True.</summary>
    /// <remarks>
    ///   When on, every document receives the following before its first paint, and when the theme changes the
    ///   documents already open follow right away (<c>sc-theme</c> event on <c>window</c>):
    ///   <para>(1) <c>--sc-*</c> on <c>:root</c> - all theme colors (<c>--sc-bg</c>, <c>--sc-text-link</c> ...),
    ///   <c>--sc-font</c>, <c>--sc-font-mono</c>, <c>--sc-font-size</c>, and sizes (<c>--sc-radius-sm</c>,
    ///   <c>--sc-spacing-md</c>, <c>--sc-control-height-md</c>, <c>--sc-type-body</c> ..., 96 DPI logical px).</para>
    ///   <para>(2) A base layer <c>@layer sc-base</c> - selection, focus ring, checkbox accent color and font.
    ///   It always loses to whatever the page CSS sets (layer rules). It only fills the gaps.</para>
    ///   <para>(3) <c>html[data-sc-theme]</c> = <c>light</c>/<c>dark</c>, and the profile's color scheme
    ///   (<c>prefers-color-scheme</c>, scrollbars, form controls).</para>
    ///   <para>Warning: <c>color-scheme</c> follows the app theme by default - see <see cref="PageColorScheme"/>.
    ///   Set pages that paint a white background themselves without setting a text color to <c>pcsLight</c>.</para>
    ///   <para>(4) platform scrollbars (<c>::-webkit-scrollbar</c>) - in the base layer, so the page can override them.</para>
    ///   <para>Warning: printing is light - under <c>@media print</c> it is <c>color-scheme:light</c>.</para>
    ///   <para>Warning: turn this off for web views that show external sites - there is no reason to inject our
    ///   variables into someone else's page, and <c>color-scheme</c> changes that site's default look.</para>
    ///   <para>Warning: turning it off on an already created web view stops injection from the next document. The
    ///   document already open stays as it is.</para>
    ///   <para>Even when off, the first document signal (<c>{"__sc":"shown"}</c>) is still installed - a web view
    ///   created hidden is revealed by it.</para>
    /// </remarks>
    property PageTheme: Boolean read FPageTheme write SetPageTheme default True;
    /// <summary>Who decides the document's <c>color-scheme</c>. By default it follows the app theme (<c>pcsApp</c>).</summary>
    /// <remarks>A page that paints a white background itself without setting a text color gets faint text in a dark
    ///   app - set such places to <c>pcsLight</c>. Has no effect if <see cref="PageTheme"/> is off.</remarks>
    property PageColorScheme: TWebViewColorScheme read FPageColorScheme write SetPageColorScheme default pcsApp;
    /// <summary>Whether to draw a border. Default True.</summary>
    /// <remarks>
    ///   Warning: this border is visible only when there is no native view - once the web view is up, its child
    ///   window covers the client area. But it shows before the view is up and while resizing, so on a screen
    ///   without borders the line appears and disappears.
    ///   Warning: turn it off where the content takes over completely (a place without chrome, like a document
    ///   viewer). Where the control is dragged from the palette, it is better left on - that way the designer
    ///   shows where the control is.
    /// </remarks>
    property ShowBorder: Boolean read FShowBorder write SetShowBorder default True;
    /// <summary>
    ///   The host receives files dragged in from outside itself (full paths). Default False.
    /// </summary>
    /// <remarks>
    ///   Warning: <c>AllowExternalDrop := False</c> does not work for this. It does not unregister WebView2's drop
    ///   target, it only refuses, and OLE stops walking up to ancestors at a window that has a target, so it never
    ///   reaches the host - every drop over the preview just dies.
    ///   So this property removes the drop target of the WebView2 child window and installs ours.
    ///   <para>Warning: drops inside the page stop working - do not turn it on if a feature handles files dropped
    ///   on the page (inserting pictures and so on). When on, the host receives the path through
    ///   <see cref="OnExternalFileDrop"/> and handles it itself.</para>
    ///   <para>Warning: this code relies on the internal window structure of WebView2. If the runtime recreates its
    ///   windows the registration is lost, so it is reinstalled every time a navigation completes. If it still gets
    ///   overtaken, turn this property off.</para>
    /// </remarks>
    property AcceptHostFileDrop: Boolean read FAcceptHostFileDrop write SetAcceptHostFileDrop default False;
    /// <summary>The host received a file dragged in from outside - the full path is given.</summary>
    /// <remarks>Warning: raised only when <see cref="AcceptHostFileDrop"/> is on.</remarks>
    property OnExternalFileDrop: TWebViewFilesEvent read FOnExternalFileDrop write FOnExternalFileDrop;
    /// <summary>Page zoom factor. 1.0 = 100%. Applied after the web view is created.</summary>
    property ZoomFactor: Double read FZoomFactor write SetZoomFactor stored IsZoomFactorStored;

    /// <summary>
    ///   Raised when a key is pressed while the page has focus. For a key the host should take, set
    ///   <c>AForwardToHost</c> to True.
    /// </summary>
    /// <remarks>
    ///   Warning: why this hook is needed: WebView2 receives all keys through its own child HWND and passes them
    ///   to the page. So while focus is inside an editor, host shortcuts such as <c>Ctrl+S</c> do not reach the
    ///   form - a shortcut set on a menu is not triggered, and with the build and tests green an "editor you cannot
    ///   save from the keyboard" is silently finished. This event is the only way to get those keys back.
    ///   <para>
    ///   Warning: without a handler no key is taken (the page consumes everything). This is the default because a
    ///   key the host takes is removed from the page entirely by the native <c>put_Handled(TRUE)</c>. The control
    ///   cannot know which keys belong to the host, so guessing a plausible default list would silently kill
    ///   <c>Ctrl+B</c>, <c>Ctrl+C</c> and <c>Ctrl+Z</c> in a WYSIWYG editor. Only the host knows its shortcuts, so
    ///   the host provides the list.
    ///   </para>
    ///   <para>
    ///   Warning: taking a key alone does nothing - the form must have separate code that actually handles it. This
    ///   hook only removes the key from the page and delivers it to the form. The answer to "I set True, why does
    ///   nothing happen" is usually that there is no receiver. The receiver is one of four:
    ///   </para>
    ///   <para>
    ///   (1) a real <c>TAction.ShortCut</c> in a <c>TActionList</c> owned by the form -
    ///   <c>TCustomWinForm.IsShortCut</c> scans only <c>TCustomActionList</c>.
    ///   (2) the form's <c>OnShortCut</c>. (3) <c>Application.OnShortCut</c> (<c>TCommandManager</c> uses this for
    ///   global scope commands). (4) If none of the three above consumes it, the message is dispatched as it is and
    ///   the root form's <c>OnKeyDown</c> is called - the message goes to that form's own window, so
    ///   <c>KeyPreview</c> is not needed.
    ///   </para>
    ///   <para>
    ///   Warning: if (1) to (3) consume it, <c>OnKeyDown</c> is not called (<c>IsMenuKey</c> does <c>Exit</c>
    ///   there, so <c>TranslateMessage</c>/<c>DispatchMessage</c> are skipped altogether). If you hook both and try
    ///   to handle it on both sides, one of them is dead code.
    ///   Warning: also, the shortcuts of <c>TMenuBar</c> and <c>TMenuItem</c> are not on this path - they derive
    ///   from <c>TCollectionItem</c>, so they match neither the VCL <c>Menu</c> (<c>TMainMenu</c>) that
    ///   <c>TCustomWinForm.IsShortCut</c> looks at nor <c>TCustomActionList</c>. Apps built with platform menus give the
    ///   item an <c>Action</c> so it is received through the ActionList, or use (4).
    ///   </para>
    ///   <para>Warning: <c>Tab</c> and <c>Shift+Tab</c> do not need to be taken with this hook - focus moving out of
    ///   the page is handled separately by <c>MoveFocusRequested</c>.</para>
    ///   <para>
    ///   Warning: why this is not blocked in code: calling <c>ExecuteScriptSync</c>, modals or freeing inside the
    ///   handler is forbidden, as written on <see cref="TWebViewAccelKeyEvent"/>, but there is no code guard. Only
    ///   <c>ExecuteScriptSync</c> could be blocked (modals and <c>Free</c> cannot be caught with a flag), and
    ///   blocking just that one gives the illusion that the rest is blocked. The ways to block it are also bad:
    ///   quietly returning False is indistinguishable from an "empty result" for the caller, and raising an
    ///   exception unwinds through native C++ frames, which is worse than what it was meant to prevent. So it is
    ///   one rule, stated in the documentation.
    ///   </para>
    /// </remarks>
    /// <example>
    ///   <code>
    ///   // (1) Choose the keys to take. Only decide, then leave.
    ///   procedure TForm1.WebAccelKey(ASender: TObject; AKey: Word;
    ///     AShift: TShiftState; var AForwardToHost: Boolean);
    ///   begin
    ///     if (AShift = [ssCtrl]) and (AKey = Ord('S')) then
    ///     begin
    ///       AForwardToHost := True;
    ///     end;
    ///   end;
    ///
    ///   // (2) Without a receiver, (1) does nothing.
    ///   //    The form's ActionList receives it with actSave.ShortCut := TextToShortCut('Ctrl+S'),
    ///   //    or the root form's OnKeyDown receives it as below (KeyPreview not needed).
    ///   procedure TForm1.FormKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
    ///   begin
    ///     if (AShift = [ssCtrl]) and (AKey = Ord('S')) then
    ///     begin
    ///       AKey := 0;
    ///       SaveDocument;
    ///     end;
    ///   end;
    ///   </code>
    /// </example>
    property OnAcceleratorKey: TWebViewAccelKeyEvent read FOnAcceleratorKey write FOnAcceleratorKey;
    /// <summary>Raised right before the context menu is shown - you can add items or handle it yourself.</summary>
    /// <remarks>Warning: for the menu's lifetime and arguments see <see cref="TWebViewContextMenuEvent"/>.</remarks>
    property OnContextMenu: TWebViewContextMenuEvent read FOnContextMenu write FOnContextMenu;
    /// <summary>Raised when the document title changes.</summary>
    property OnDocumentTitleChanged: TWebViewTitleEvent read FOnDocumentTitleChanged write FOnDocumentTitleChanged;
    /// <summary>Raised when a navigation completes.</summary>
    property OnNavigationCompleted: TWebViewNavCompletedEvent read FOnNavigationCompleted write FOnNavigationCompleted;
    /// <summary>Raised when the page requests a permission such as camera, microphone, location or clipboard read.</summary>
    /// <remarks>
    ///   Warning: the default decision allows only our own pages; for other origins the browser asks the user.
    ///   For the scope of the decision and the handler rules see <see cref="TWebViewPermissionEvent"/>.
    /// </remarks>
    property OnPermissionRequested: TWebViewPermissionEvent read FOnPermissionRequested write FOnPermissionRequested;
    /// <summary>The web view is ready - navigation and script now take effect right away.</summary>
    /// <remarks>
    ///   Warning: without this signal every app was making its own cover. With no way to know readiness from
    ///   outside, the only workaround was "hide it until the first <c>OnNavigationCompleted</c>", and that cover is
    ///   never removed if no navigation ever succeeds.
    ///   Warning: it comes after the pending navigation has run - calling <c>Navigate</c> in this handler wins (it
    ///   replaces the earlier one).
    ///   Warning: ready does not happen only once: when the window is recreated by a theme or parent change, the web
    ///   view is created again and this event comes again.
    /// </remarks>
    property OnReady: TNotifyEvent read FOnReady write FOnReady;
    /// <summary>Raised when the page is about to show <c>alert</c>, <c>confirm</c>, <c>prompt</c> or <c>beforeunload</c>.</summary>
    /// <remarks>Warning: if not handled, <see cref="BuiltInScriptDialogs"/> decides. For the arguments see
    ///   <see cref="TWebViewScriptDialogEvent"/>.</remarks>
    property OnScriptDialog: TWebViewScriptDialogEvent read FOnScriptDialog write FOnScriptDialog;
    /// <summary>Printing or PDF generation finished - the answer to <see cref="PrintToPdfAsync"/> and <see cref="Print"/>.</summary>
    /// <remarks>Warning: not raised for printing that showed a dialog (we do not know when it will be closed).</remarks>
    property OnPrintDone: TWebViewPrintDoneEvent read FOnPrintDone write FOnPrintDone;
    /// <summary>The web view's process died - if you do not listen, the screen dies silently.</summary>
    property OnProcessFailed: TWebViewProcessFailedEvent read FOnProcessFailed write FOnProcessFailed;
    /// <summary>Raised when the source URL changes.</summary>
    property OnSourceChanged: TWebViewSourceEvent read FOnSourceChanged write FOnSourceChanged;
    /// <summary>Raised when the page sends a message (<c>window.chrome.webview.postMessage</c> on the JS side).</summary>
    /// <remarks>Warning: called on the main thread - the DLL callback is not passed straight through but forwarded
    /// as a window message.</remarks>
    property OnWebMessage: TWebViewMessageEvent read FOnWebMessage write FOnWebMessage;
    /// <summary>Raised right before a request that matched a filter set with <see cref="AddRequestFilter"/> goes out.</summary>
    /// <remarks>Warning: called synchronously - for the rules see <see cref="TWebViewRequestEvent"/>.</remarks>
    property OnWebResourceRequested: TWebViewRequestEvent read FOnWebResourceRequested write FOnWebResourceRequested;
    /// <summary>A response arrived whose status code is <see cref="ResponseStatusFilter"/> or higher.</summary>
    /// <remarks>Warning: if this event is unassigned, the native side does not observe responses at all - because
    /// the event would come for every response.</remarks>
    property OnWebResourceResponseReceived: TWebViewResponseEvent read FOnWebResourceResponseReceived write SetOnWebResourceResponseReceived;
  end;

/// <summary>Script that injects the app theme into a page - built from the current theme.</summary>
/// <param name="AExtraCss">CSS to append after the theme sheet (same meaning as <see cref="TWebView.PageThemeCss"/>).</param>
/// <param name="AScheme">Who decides the document's <c>color-scheme</c> (<see cref="TWebView.PageColorScheme"/>).</param>
/// <param name="AExtraJs">
///   Body of JS that runs every time the theme is applied (at document creation and on theme switches). It receives
///   the argument <c>dark</c> (boolean). At document creation <c>&lt;html&gt;</c> and <c>&lt;body&gt;</c> may not
///   exist yet.
///   Runtime exceptions and syntax errors stay within this body - the rest of the theme script and the first
///   document signal still run.
/// </param>
/// <returns>
///   JS that can be installed as a document creation script or pushed into an open document with
///   <c>ExecuteScript</c>. It puts <c>--sc-*</c> (all theme colors, fonts, sizes) on <c>:root</c>, adds the base
///   layer <c>@layer sc-base</c> that fills gaps, sets <c>html[data-sc-theme]</c> and fires the <c>sc-theme</c>
///   event on <c>window</c>. The first document signal (<c>{"__sc":"shown"}</c>) is appended at the end.
/// </returns>
/// <remarks>
///   Warning: <see cref="TWebView"/> installs this itself. It is public so that hosts that call the DLL directly
///   (<c>TWebBrowser</c>) use the same shape - with two copies only one would get fixed.
///   Warning: it must be rebuilt when the theme changes (colors are baked in as values).
/// </remarks>
function WebViewPageThemeScript(const AExtraCss: string; AScheme: TWebViewColorScheme;
  const AExtraJs: string = ''): string;

/// <summary>WebView2 color scheme value matching the current theme (1 = LIGHT, 2 = DARK).</summary>
function WebViewPreferredColorScheme: Integer;

resourcestring
  SWebViewAbiMismatchFormat = 'lumiwebview.dll 버전이 맞지 않아 웹뷰를 만들지 않았습니다(DLL %d, 필요 %d) — 같은 버전으로 다시 배포하십시오';
  SWebViewRevealTimedOut = '첫 문서 신호가 상한 안에 오지 않아 웹뷰를 그냥 드러냈습니다';
  SWebViewCleanupFailedFormat = '웹뷰 보조 폴더를 정리하지 못했습니다: %s (%s)';
  SWebViewProcessDiedFormat = '웹뷰 프로세스가 죽었다 (kind=%d)';
  SWebViewReadyNotificationDiscardedDuringDispose = '해체 중에 도착한 웹뷰 준비 통보를 버렸다';
  SWebViewCrossOriginSettingFailedFormat = '교차 출처 제한 설정을 넘기지 못했다 (%s: %s)';
  SWebViewMenuUndo = '실행 취소';
  SWebViewMenuRedo = '다시 실행';
  SWebViewMenuCut = '잘라내기';
  SWebViewMenuCopy = '복사';
  SWebViewMenuPaste = '붙여넣기';
  SWebViewMenuSelectAll = '모두 선택';
  SWebViewMenuCopyLink = '링크 주소 복사';
  SWebViewMenuCopyImage = '이미지 복사';

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  System.Types,      { Point — 인라인 확장 }
  Winapi.ShellAPI,   { DragQueryFile — CF_HDROP 에서 경로 꺼내기 }
  { 주의: <c>Vcl.WinForms</c> 를 들이면 <c>TMonitor</c> 가 <b>가려진다</b> — 그쪽의 <c>TMonitor</c> 는
    화면(모니터) 클래스라 <c>Enter</c>·<c>Exit</c> 가 없고, 이 유닛의 잠금이 통째로
    <c>E2003 Undeclared identifier: 'Enter'</c> 로 터진다. 그래서 잠금은
    <c>System.TMonitor</c> 로 한정해 적는다. }
  Vcl.WinForms,         { Application.Terminated — 앱이 끝나는 중인지 }
  System.Log,             { 프로세스가 죽었다는 것은 <b>어디엔가는 남아야</b> 한다 }
  Vcl.Themes,
  Vcl.TaskDialog,      { 페이지의 alert·confirm 을 SC 대화상자로 }
  Vcl.InputDialog,     { 페이지의 prompt 를 SC 입력 창으로 }
  System.Lang,
  System.DllLoader;
{$ENDREGION}

const
  /// <summary>첫 문서 신호가 끝내 안 와도 웹뷰를 드러내는 상한(밀리초).</summary>
  WV_REVEAL_TIMEOUT_MS = 8000;

{ ---- lumiwebview.dll 임포트 (implementation-level, 패키지 유닛 충돌 방지) ---- }

const
  WEBVIEW_DLL = 'lumiwebview.dll';   // 32/64 동일명(32비트는 dll\win32 배포)

type
  { 콜백 타입 — 모두 stdcall }
  TWVReadyCB = procedure(AWebView: Pointer; AUserData: Pointer); stdcall;
  TWVNavCompletedCB = procedure(AWebView: Pointer; AIsSuccess: Integer; AHttpStatusCode: Integer; AUserData: Pointer); stdcall;
  TWVTitleCB = procedure(AWebView: Pointer; ATitle: PWideChar; AUserData: Pointer); stdcall;
  TWVSourceCB = procedure(AWebView: Pointer; AIsNewDocument: Integer; AUserData: Pointer); stdcall;
  { AReason: 1 = 다음(Tab), 2 = 이전(Shift+Tab) }
  TWVMoveFocusCB = procedure(AWebView: Pointer; AReason: Integer; AUserData: Pointer); stdcall;
  TWVMessageCB = procedure(AWebView: Pointer; AMessageJson: PWideChar; AUserData: Pointer); stdcall;
  { accelerator 키 — WebViewLib.h 의 WebViewAccelKeyCB 를 그대로 옮긴 것.
    주의: 인자 여섯 개·UINT·int 셋·반환 int 를 하나라도 바꾸면 스택이 어긋난다(컴파일은 통과한다).
    주의: 반환값: 1 = 호스트로 넘김(네이티브가 put_Handled(TRUE) 후 루트 창에 WM_KEYDOWN —
      Alt 조합이면 WM_SYSKEYDOWN — 을 Post),
      0 = WebView2/페이지가 처리(네이티브는 put_Handled 를 아예 부르지 않는다). }
  TWVAccelKeyCB = function(AWebView: Pointer; AVirtualKey: UINT;
    AIsCtrl, AIsShift, AIsAlt: Integer; AUserData: Pointer): Integer; stdcall;

const
  /// <summary>이 바인딩이 맞춰 쓴 lumiwebview.dll 의 ABI 판 번호(WebViewLib.cpp 의 WEBVIEWLIB_VERSION).</summary>
  WV_ABI_VERSION = 200;
  /// <summary>숨겨서 낳기(WebViewLib.h 의 WEBVIEW_CREATE_START_HIDDEN).</summary>
  WV_CREATE_START_HIDDEN = $1;

{ 판 번호 — 주의: 옛 DLL 에도 있는 export 라 판 번호를 가르기 전에 불러도 안전하다. }
function  WV_GetVersion: Integer; stdcall;
  external WEBVIEW_DLL name 'WebView_GetVersion' delayed;

{ 사전 초기화 / 전역 설정 — WebViewLib.h 의 선언을 그대로 옮긴 것.
  주의: WebView_PreInitialize 는 <b>웹뷰 핸들을 받지 않는다</b>(전역이다).
  주의: 인자 하나만 어긋나도 컴파일은 통과하고 호출하는 순간 스택이 틀어진다. }
procedure WV_PreInitialize(AUserDataFolder: PWideChar); stdcall;
  external WEBVIEW_DLL name 'WebView_PreInitialize' delayed;
procedure WV_Prewarm(ACount: Integer; AUserDataFolder: PWideChar); stdcall;
  external WEBVIEW_DLL name 'WebView_Prewarm' delayed;
function  WV_SetWebSecurityEnabled(AEnabled: Integer): Integer; stdcall;
  external WEBVIEW_DLL name 'WebView_SetWebSecurityEnabled' delayed;

{ 인스턴스 설정 — AValue 는 참거짓 0/1, 단 'defaultBackgroundColor' 만 $AARRGGBB. }
procedure WV_SetSetting(AWebView: Pointer; ASettingName: PWideChar; AValue: Integer); stdcall;
  external WEBVIEW_DLL name 'WebView_SetSetting' delayed;

{ 생명주기 — 주의: 판 200: 배경색(ABgArgb, $AARRGGBB)과 플래그(WV_CREATE_START_HIDDEN)를 생성 인자로 받는다. }
function  WV_CreateAsync(AParentHwnd: HWND; AX, AY, AW, AH: Integer; AUserDataFolder: PWideChar;
  ABgArgb: Integer; AFlags: Integer; AReadyCb: TWVReadyCB; AUserData: Pointer): Pointer; stdcall;
  external WEBVIEW_DLL name 'WebView_CreateAsync' delayed;
function  WV_IsReady(AWebView: Pointer): Integer; stdcall;
  external WEBVIEW_DLL name 'WebView_IsReady' delayed;
procedure WV_Destroy(AWebView: Pointer); stdcall;
  external WEBVIEW_DLL name 'WebView_Destroy' delayed;
{ 주의: <b>앱이 끝나는 중임을 DLL 에 알린다</b> — 이 뒤로 <c>WV_Destroy</c> 는 COM 을 정중히
  풀지 않고 참조를 <b>떼어 버린다</b>. 컨트롤러를 정상 해제하면 브라우저 프로세스와 IPC
  왕복이 인스턴스마다 수백 ms 씩 들어, 탭이 여럿이면 창이 사라진 뒤로도 프로세스가 한참
  남는다. 브라우저·렌더러 프로세스는 kill-on-close Job 이 거둔다. }
procedure WV_BeginShutdown; stdcall;
  external WEBVIEW_DLL name 'WebView_BeginShutdown' delayed;
function  WV_IsRuntimeInstalled: Integer; stdcall;
  external WEBVIEW_DLL name 'WebView_IsRuntimeInstalled' delayed;

{ 창 관리 }
procedure WV_Resize(AWebView: Pointer; AX, AY, AW, AH: Integer); stdcall;
  external WEBVIEW_DLL name 'WebView_Resize' delayed;
{ 보관·되붙이기 — 호스트 창이 사라지기 전에 WV_Park, 새 창이 서면 WV_Reparent.
  주의: WV_Reparent 는 옮기기 전의 보임 상태를 되살린다. }
procedure WV_Park(AWebView: Pointer); stdcall;
  external WEBVIEW_DLL name 'WebView_Park' delayed;
procedure WV_Reparent(AWebView: Pointer; ANewParent: HWND); stdcall;
  external WEBVIEW_DLL name 'WebView_Reparent' delayed;
procedure WV_SetVisible(AWebView: Pointer; AVisible: Integer); stdcall;
  external WEBVIEW_DLL name 'WebView_SetVisible' delayed;
{ 포커스. WV_MoveFocus 의 AReason: 0=프로그램적, 1=다음(Tab), 2=이전(Shift+Tab). }
procedure WV_MoveFocus(AWebView: Pointer; AReason: Integer); stdcall;
  external WEBVIEW_DLL name 'WebView_MoveFocus' delayed;
procedure WV_SetMoveFocusRequestedCallback(AWebView: Pointer; ACb: TWVMoveFocusCB; AUserData: Pointer); stdcall;
  external WEBVIEW_DLL name 'WebView_SetMoveFocusRequestedCallback' delayed;

{ 탐색 }
function  WV_Navigate(AWebView: Pointer; AUrl: PWideChar): Integer; stdcall;
  external WEBVIEW_DLL name 'WebView_Navigate' delayed;
procedure WV_GoBack(AWebView: Pointer); stdcall;
  external WEBVIEW_DLL name 'WebView_GoBack' delayed;
procedure WV_GoForward(AWebView: Pointer); stdcall;
  external WEBVIEW_DLL name 'WebView_GoForward' delayed;
procedure WV_Reload(AWebView: Pointer); stdcall;
  external WEBVIEW_DLL name 'WebView_Reload' delayed;
procedure WV_Stop(AWebView: Pointer); stdcall;
  external WEBVIEW_DLL name 'WebView_Stop' delayed;
function  WV_CanGoBack(AWebView: Pointer): Integer; stdcall;
  external WEBVIEW_DLL name 'WebView_CanGoBack' delayed;
function  WV_CanGoForward(AWebView: Pointer): Integer; stdcall;
  external WEBVIEW_DLL name 'WebView_CanGoForward' delayed;
function  WV_GetSource(AWebView: Pointer; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall;
  external WEBVIEW_DLL name 'WebView_GetSource' delayed;

{ 가상 호스트 — 로컬 폴더를 https 호스트처럼 보이게 한다 }
procedure WV_AddVirtualHost(AWebView: Pointer; AHostName, AFolderPath: PWideChar); stdcall;
  external WEBVIEW_DLL name 'WebView_AddVirtualHost' delayed;
procedure WV_NavigateToString(AWebView: Pointer; AHtml: PWideChar); stdcall;
  external WEBVIEW_DLL name 'WebView_NavigateToString' delayed;

{ 아카이브 — zip 을 메모리에서 그대로 서빙(가상 호스트의 대안). 헤더 주석:
  "In-memory zip — 버퍼는 내부 복사(무-디스크)". }
procedure WV_SetArchiveMemory(AWebView: Pointer; AData: Pointer; ALen: Integer;
  APassword: PWideChar); stdcall;
  external WEBVIEW_DLL name 'WebView_SetArchiveMemory' delayed;


{ 줌 }
procedure WV_SetZoomFactor(AWebView: Pointer; AZoom: Double); stdcall;
  external WEBVIEW_DLL name 'WebView_SetZoomFactor' delayed;

{ 바깥에서 끌어온 것을 WebView2 가 받을지. 0 이면 사양해 호스트 창의 드롭 대상으로 넘긴다. }
procedure WV_SetAllowExternalDrop(AWebView: Pointer; AAllow: Integer); stdcall;
  external WEBVIEW_DLL name 'WebView_SetAllowExternalDrop' delayed;

{ 스크립트 }
procedure WV_ExecuteScript(AWebView: Pointer; AScript: PWideChar); stdcall;
  external WEBVIEW_DLL name 'WebView_ExecuteScript' delayed;
function  WV_ExecuteScriptSync(AWebView: Pointer; AScript: PWideChar;
  AResultBuf: PWideChar; AResultBufLen: Integer; ATimeoutMs: DWORD): Integer; stdcall;
  external WEBVIEW_DLL name 'WebView_ExecuteScriptSync' delayed;

{ PDF — 지금 페이지를 파일로. 주의: 동기다(네이티브가 최대 30초 기다린다). }
function  WV_PrintToPdf(AWebView: Pointer; AFilePath: PWideChar;
  AOrientation: Integer; AScaleFactor: Double; AHeaderFooter: Integer): Integer; stdcall;
  external WEBVIEW_DLL name 'WebView_PrintToPdf' delayed;

{ 네이티브의 인쇄 설정 — <b>필드 차례와 형이 WebViewLib.h 와 한 글자도 달라서는 안 된다</b>.
  주의: <c>StructSize</c> 를 채워 보낸다: 이 구조체는 앞으로 늘어나고, 뒤에 붙은 필드는 보낸 쪽이
    알고 있을 때만 DLL 이 읽는다. 옛 exe 와 새 DLL 이 섞이는 조합은 실제로 생긴다. }
type
  TWVPrintSettings = record
    StructSize: Integer;
    Orientation: Integer;
    ScaleFactor: Double;
    PageWidth: Double;
    PageHeight: Double;
    MarginTop: Double;
    MarginBottom: Double;
    MarginLeft: Double;
    MarginRight: Double;
    PrintBackgrounds: Integer;
    HeaderAndFooter: Integer;
    HeaderTitle: PWideChar;
    FooterUri: PWideChar;
    PrinterName: PWideChar;
  end;
  PWVPrintSettings = ^TWVPrintSettings;

  TWVPrintDoneCB = procedure(ASuccess: Integer; AUserData: Pointer); stdcall;

function  WV_PrintToPdfEx(AWebView: Pointer; AFilePath: PWideChar;
  ASettings: PWVPrintSettings; ACb: TWVPrintDoneCB; AUserData: Pointer): Integer; stdcall;
  external WEBVIEW_DLL name 'WebView_PrintToPdfEx' delayed;

function  WV_Print(AWebView: Pointer; ASettings: PWVPrintSettings; AShowDialog: Integer;
  ACb: TWVPrintDoneCB; AUserData: Pointer): Integer; stdcall;
  external WEBVIEW_DLL name 'WebView_Print' delayed;

{ 메시지 — 델파이 ↔ 페이지 양방향 통신 }
procedure WV_SetMessageCallback(AWebView: Pointer; ACb: TWVMessageCB; AUserData: Pointer); stdcall;
  external WEBVIEW_DLL name 'WebView_SetMessageCallback' delayed;

{ 프로세스가 죽었다 — 인자 셋을 하나라도 바꾸면 스택이 어긋난다(컴파일은 통과한다). }
type
  TWVProcessFailedCB = procedure(AWebView: Pointer; AKind: Integer; AUserData: Pointer); stdcall;

procedure WV_SetProcessFailedCallback(AWebView: Pointer; ACb: TWVProcessFailedCB; AUserData: Pointer); stdcall;
  external WEBVIEW_DLL name 'WebView_SetProcessFailedCallback' delayed;
procedure WV_PostWebMessage(AWebView: Pointer; AJson: PWideChar); stdcall;
  external WEBVIEW_DLL name 'WebView_PostWebMessage' delayed;

{ 이벤트 콜백 등록 }
procedure WV_SetNavigationCompletedCallback(AWebView: Pointer; ACb: TWVNavCompletedCB; AUserData: Pointer); stdcall;
  external WEBVIEW_DLL name 'WebView_SetNavigationCompletedCallback' delayed;
procedure WV_SetDocumentTitleChangedCallback(AWebView: Pointer; ACb: TWVTitleCB; AUserData: Pointer); stdcall;
  external WEBVIEW_DLL name 'WebView_SetDocumentTitleChangedCallback' delayed;
procedure WV_SetSourceChangedCallback(AWebView: Pointer; ACb: TWVSourceCB; AUserData: Pointer); stdcall;
  external WEBVIEW_DLL name 'WebView_SetSourceChangedCallback' delayed;
{ accelerator 키 — 주의: 이것을 걸지 않으면 페이지에 포커스가 있을 때 호스트 단축키가 통째로 사라진다. }
procedure WV_SetAcceleratorKeyCallback(AWebView: Pointer; ACb: TWVAccelKeyCB; AUserData: Pointer); stdcall;
  external WEBVIEW_DLL name 'WebView_SetAcceleratorKeyCallback' delayed;

{ 권한 · 스크립트 대화상자 · 컨텍스트 메뉴 — WebViewLib.h 를 그대로 옮긴 것.
  주의: <b>레코드의 필드 차례·형이 C 구조체와 한 글자도 달라서는 안 된다</b>(정렬도 기본값 그대로 둔다 —
  packed 로 만들면 포인터 자리가 어긋난다). 틀려도 컴파일은 통과하고 엉뚱한 메모리를 읽는다. }
type
  TWVPermissionCB = procedure(AWebView: Pointer; AUri: PWideChar; AKind: Integer;
    AIsUserInitiated: Integer; AState: PInteger; AUserData: Pointer); stdcall;

  TWVScriptDialogCB = function(AWebView: Pointer; AKind: Integer; AUri, AMessage, ADefaultText: PWideChar;
    AResultBuf: PWideChar; AResultBufLen: Integer; AUserData: Pointer): Integer; stdcall;

  TWVContextMenuItem = record
    CommandId: Integer;
    Kind: Integer;
    IsEnabled: Integer;
    IsChecked: Integer;
    Name: PWideChar;
    LabelText: PWideChar;
    Shortcut: PWideChar;
  end;
  PWVContextMenuItem = ^TWVContextMenuItem;

  TWVContextMenuInfo = record
    StructSize: Integer;
    X: Integer;
    Y: Integer;
    TargetKind: Integer;
    IsEditable: Integer;
    PageUri: PWideChar;
    LinkUri: PWideChar;
    SourceUri: PWideChar;
    SelectionText: PWideChar;
    ItemCount: Integer;
    Items: PWVContextMenuItem;
  end;
  PWVContextMenuInfo = ^TWVContextMenuInfo;

  TWVContextMenuCB = function(AWebView: Pointer; AInfo: PWVContextMenuInfo;
    AUserData: Pointer): Integer; stdcall;

const
  WV_MENU_NONE = -1;
  WV_MENU_DEFAULT = -2;
  WV_MENU_ITEM_KIND_COMMAND = 0;

procedure WV_SetPermissionRequestedCallback(AWebView: Pointer; ACb: TWVPermissionCB; AUserData: Pointer); stdcall;
  external WEBVIEW_DLL name 'WebView_SetPermissionRequestedCallback' delayed;
procedure WV_SetScriptDialogCallback(AWebView: Pointer; ACb: TWVScriptDialogCB; AUserData: Pointer); stdcall;
  external WEBVIEW_DLL name 'WebView_SetScriptDialogCallback' delayed;
procedure WV_SetContextMenuCallback(AWebView: Pointer; ACb: TWVContextMenuCB; AUserData: Pointer); stdcall;
  external WEBVIEW_DLL name 'WebView_SetContextMenuCallback' delayed;

{ 첫 칠 테마 — WebViewLib.h 의 WebView_SetDocumentCreatedScript·WebView_SetPreferredColorScheme.
  AScheme: 0 = AUTO · 1 = LIGHT · 2 = DARK. }
procedure WV_SetDocumentCreatedScript(AWebView: Pointer; AScript: PWideChar); stdcall;
  external WEBVIEW_DLL name 'WebView_SetDocumentCreatedScript' delayed;
procedure WV_SetPreferredColorScheme(AWebView: Pointer; AScheme: Integer); stdcall;
  external WEBVIEW_DLL name 'WebView_SetPreferredColorScheme' delayed;

{ 확장 API(API 수준 1) — WebViewLib.h 의 「확장 API」 절.
  주의: 판 200 DLL 에 <b>덧붙인</b> export 라 WV_CheckAbi 로는 갈리지 않는다. 부르기 전에 WV_ExtAvailable 을
  본다 — 낡은 DLL 에서 부르면 delayed 해석이 예외로 터진다. }
const
  WV_RESULT_OK = 1;
  WV_RESULT_FAILED = 0;
  WV_RESULT_NOT_READY = -1;
  WV_RESULT_NOT_SUPPORTED = -2;
  WV_RESULT_INVALID_ARG = -3;
  WV_RESPONSE_STATUS_DEFAULT = 400;

type
  { WebViewLib.h 의 WebViewWebRequestInfo. 주의: StructSize 를 먼저 본다 — 뒤로 늘어난다. }
  TWVWebRequestInfo = record
    StructSize: Integer;
    Request: Pointer;
    Uri: PWideChar;
    Method: PWideChar;
    Headers: PWideChar;
    ResourceContext: Integer;
  end;
  PWVWebRequestInfo = ^TWVWebRequestInfo;

  TWVWebRequestCB = function(AWebView: Pointer; AInfo: PWVWebRequestInfo; AUserData: Pointer): Integer; stdcall;
  TWVWebResponseCB = procedure(AWebView: Pointer; AUri: PWideChar; AStatusCode: Integer; AUserData: Pointer); stdcall;
  TWVResultCB = procedure(AWebView: Pointer; AResult: Integer; AUserData: Pointer); stdcall;
  TWVCookiesCB = procedure(AWebView: Pointer; AResult: Integer; ACookies: PWideChar; AUserData: Pointer); stdcall;

function WV_AddRequestFilter(AWebView: Pointer; APattern: PWideChar; AContext: Integer): Integer; stdcall;
  external WEBVIEW_DLL name 'WebView_AddRequestFilter' delayed;
function WV_RemoveRequestFilter(AWebView: Pointer; APattern: PWideChar; AContext: Integer): Integer; stdcall;
  external WEBVIEW_DLL name 'WebView_RemoveRequestFilter' delayed;
procedure WV_SetWebResourceRequestedCallback(AWebView: Pointer; ACb: TWVWebRequestCB; AUserData: Pointer); stdcall;
  external WEBVIEW_DLL name 'WebView_SetWebResourceRequestedCallback' delayed;
function WV_RequestSetHeader(ARequest: Pointer; AName, AValue: PWideChar): Integer; stdcall;
  external WEBVIEW_DLL name 'WebView_RequestSetHeader' delayed;
function WV_RequestRemoveHeader(ARequest: Pointer; AName: PWideChar): Integer; stdcall;
  external WEBVIEW_DLL name 'WebView_RequestRemoveHeader' delayed;
function WV_RequestSetResponse(ARequest: Pointer; AStatusCode: Integer; AReason, AHeaders: PWideChar;
  ABody: Pointer; ABodyLen: Integer): Integer; stdcall;
  external WEBVIEW_DLL name 'WebView_RequestSetResponse' delayed;
function WV_SetWebResourceResponseReceivedCallback(AWebView: Pointer; AMinStatus: Integer;
  ACb: TWVWebResponseCB; AUserData: Pointer): Integer; stdcall;
  external WEBVIEW_DLL name 'WebView_SetWebResourceResponseReceivedCallback' delayed;
function WV_NavigateWithRequest(AWebView: Pointer; AUri, AMethod, AHeaders: PWideChar;
  ABody: Pointer; ABodyLen: Integer): Integer; stdcall;
  external WEBVIEW_DLL name 'WebView_NavigateWithRequest' delayed;
function WV_AddCookie(AWebView: Pointer; AName, AValue, ADomain, APath: PWideChar;
  AIsHttpOnly, AIsSecure: Integer; AExpiresUnix: Double): Integer; stdcall;
  external WEBVIEW_DLL name 'WebView_AddCookie' delayed;
function WV_DeleteCookies(AWebView: Pointer; AName, ADomain, APath: PWideChar): Integer; stdcall;
  external WEBVIEW_DLL name 'WebView_DeleteCookies' delayed;
function WV_DeleteAllCookies(AWebView: Pointer): Integer; stdcall;
  external WEBVIEW_DLL name 'WebView_DeleteAllCookies' delayed;
function WV_DeleteCookiesForUri(AWebView: Pointer; AUri: PWideChar; ACb: TWVResultCB;
  AUserData: Pointer): Integer; stdcall;
  external WEBVIEW_DLL name 'WebView_DeleteCookiesForUri' delayed;
function WV_GetCookies(AWebView: Pointer; AUri: PWideChar; ACb: TWVCookiesCB;
  AUserData: Pointer): Integer; stdcall;
  external WEBVIEW_DLL name 'WebView_GetCookies' delayed;
function WV_ClearBrowsingData(AWebView: Pointer; AKinds: Integer; AStartUnix, AEndUnix: Double;
  ACb: TWVResultCB; AUserData: Pointer): Integer; stdcall;
  external WEBVIEW_DLL name 'WebView_ClearBrowsingData' delayed;
function WV_GetRasterizationScale(AWebView: Pointer; out AScale: Double): Integer; stdcall;
  external WEBVIEW_DLL name 'WebView_GetRasterizationScale' delayed;
function WV_SetRasterizationScale(AWebView: Pointer; AScale: Double): Integer; stdcall;
  external WEBVIEW_DLL name 'WebView_SetRasterizationScale' delayed;
function WV_SetShouldDetectMonitorScaleChanges(AWebView: Pointer; ADetect: Integer): Integer; stdcall;
  external WEBVIEW_DLL name 'WebView_SetShouldDetectMonitorScaleChanges' delayed;
function WV_SyncRasterizationScale(AWebView: Pointer): Integer; stdcall;
  external WEBVIEW_DLL name 'WebView_SyncRasterizationScale' delayed;
function WV_TrySuspend(AWebView: Pointer; ACb: TWVResultCB; AUserData: Pointer): Integer; stdcall;
  external WEBVIEW_DLL name 'WebView_TrySuspend' delayed;
function WV_Resume(AWebView: Pointer): Integer; stdcall;
  external WEBVIEW_DLL name 'WebView_Resume' delayed;
function WV_SetMemoryUsageTargetLevel(AWebView: Pointer; ALevel: Integer): Integer; stdcall;
  external WEBVIEW_DLL name 'WebView_SetMemoryUsageTargetLevel' delayed;

var
  { -1 = 아직 모름, 0 = 맞지 않음, 1 = 맞음 }
  GWVAbiOk: Integer = -1;

/// <summary>불러온 lumiwebview.dll 의 ABI 판 번호가 이 바인딩과 같은가.</summary>
/// <remarks>주의: 이름이 같고 인자가 다른 DLL 이 섞이면 컴파일도 실행도 조용히 통과하고 스택만 틀어진다.
///   다르면 웹뷰를 만들지 않는다.
///   주의: 이 확인이 통과하면 이 유닛이 임포트한 export 는 전부 있다 — 그래서 export 마다 「옛 DLL 인가」를
///   따로 묻지 않는다.</remarks>
function WV_CheckAbi: Boolean;
begin
  if GWVAbiOk < 0 then
  begin
    GWVAbiOk := 0;
    var LVersion := WV_GetVersion;

    if LVersion = WV_ABI_VERSION then
    begin
      GWVAbiOk := 1;
    end
    else
    begin
      TLog.Instance.Error(SRes(@SWebViewAbiMismatchFormat, [LVersion, WV_ABI_VERSION]), 'WebView');
    end;
  end;

  Result := GWVAbiOk = 1;
end;

/// <summary>JS 문자열 리터럴(큰따옴표)로 감싼다.</summary>
function WV_JsString(const AText: string): string;
begin
  var LBuilder := TStringBuilder.Create(Length(AText) + 16);
  try
    LBuilder.Append('"');

    for var LCh in AText do
    begin
      case LCh of
        '"':
          begin
            LBuilder.Append('\"');
          end;
        '\':
          begin
            LBuilder.Append('\\');
          end;
        #10:
          begin
            LBuilder.Append('\n');
          end;
        #13:
          begin
            LBuilder.Append('\r');
          end;
        '<':
          begin
            // </script> 가 섞여도 문자열이 끊기지 않게 한다.
            LBuilder.Append('<');
          end;
      else
        begin
          LBuilder.Append(LCh);
        end;
      end;
    end;

    LBuilder.Append('"');
    Result := LBuilder.ToString;
  finally
    LBuilder.Free;
  end;
end;

/// <summary>글꼴 목록(<c>Cascadia Mono, Consolas</c>)을 CSS <c>font-family</c> 값으로 — 이름마다 따옴표.</summary>
function WV_CssFontList(const AFamilies: string): string;
begin
  Result := '';

  for var LPart in AFamilies.Split([',']) do
  begin
    var LName := LPart.Trim.DeQuotedString('"').DeQuotedString('''');

    if LName = '' then
    begin
      Continue;
    end;

    if Result <> '' then
    begin
      Result := Result + ',';
    end;

    Result := Result + '"' + LName.Replace('"', '') + '"';
  end;
end;

/// <summary>TColor → <c>#rrggbb</c>.</summary>
function WV_CssColor(AColor: TColor): string;
begin
  var LRgb := ColorToRGB(AColor);
  Result := Format('#%.2x%.2x%.2x', [GetRValue(LRgb), GetGValue(LRgb), GetBValue(LRgb)]);
end;

const
  { 문서가 만들어질 때(페이지 스크립트보다 먼저) 도는 테마 심기.
    %s 셋 = 페이지 JS 본문(문자열 리터럴) · CSS 문자열 · 어두움(true/false).
    주의: 페이지 JS 본문은 <b>문자열로 받아 <c>new Function</c> 으로</b> 짓는다 - 원문을 그대로 박으면
      그 안의 문법 오류 하나가 IIFE 전체를 죽여 테마와 첫 문서 신호까지 함께 사라진다.
    주의: <b>구성 가능한 스타일시트(adoptedStyleSheets)</b>로 심는다 — 문서가 막 생긴 때라
      <c>&lt;html&gt;</c> 이 아직 없어 <c>&lt;style&gt;</c> 을 붙일 자리가 없다. 문서 객체는 이미 있다.
    주의: 그 시트는 페이지 CSS 뒤에 붙어 같은 선택자면 이긴다 — 번들의 <c>:root</c> 기본값을 덮는 것이 목적이다.
    주의: <c>data-sc-theme</c> 은 <c>&lt;html&gt;</c> 이 생기는 순간 붙인다(MutationObserver) —
      <c>readystatechange</c> 를 기다리면 첫 인라인 스크립트·첫 칠 때 아직 없다.
    주의: <c>__scApplyTheme</c> 을 남겨 두어 테마가 바뀌면 떠 있는 문서에 같은 함수로 민다.
    주의: 첫 문서 신호(<c>WV_SHOWN_SCRIPT</c>)는 이 뒤에 붙는다. }
  WV_PAGE_THEME_SCRIPT = '''
    (function(){
      var extra = null;
      try { extra = new Function('dark', %s); } catch (e) { extra = null; }
      var apply = function(css, dark){
        try {
          var sheet = window.__scThemeSheet;
          if (!sheet) {
            sheet = new CSSStyleSheet();
            window.__scThemeSheet = sheet;
            document.adoptedStyleSheets = document.adoptedStyleSheets.concat([sheet]);
          }
          sheet.replaceSync(css);
        } catch (e) {}
        var mark = function(){
          var root = document.documentElement;
          if (root) { root.setAttribute('data-sc-theme', dark ? 'dark' : 'light'); }
        };
        if (document.documentElement) {
          mark();
        } else {
          new MutationObserver(function(records, observer){
            if (document.documentElement) { mark(); observer.disconnect(); }
          }).observe(document, { childList: true });
        }
        window.__scTheme = { dark: dark };
        try { if (extra) { extra(dark); } } catch (e) {}
        try { window.dispatchEvent(new CustomEvent('sc-theme', { detail: { dark: dark } })); } catch (e) {}
      };
      window.__scApplyTheme = apply;
      apply(%s, %s);
    })();
    ''';

  { 첫 문서 신호 - 숨겨 태어난 TWebView 를 드러낸다. 테마 스크립트와 따로 둔다:
    주의: <c>PageTheme = False</c> 여도 이것만은 걸어야 한다 - 빠지면 성공한 탐색도 상한 타이머(8초)까지 숨는다.
    주의: <b>문자열</b>로 보낸다 - 네이티브가 <c>TryGetWebMessageAsString</c> 만 쓰므로
      객체로 보내면 조용히 버려진다(신호가 오지 않아 상한 타이머로만 드러났다). }
  WV_SHOWN_SCRIPT = '''
    (function(){
      if (window.__scShownHooked) { return; }
      window.__scShownHooked = true;
      var shown = function(){
        try { window.chrome.webview.postMessage('{"__sc":"shown"}'); } catch (e) {}
      };
      if (document.readyState === 'loading') {
        document.addEventListener('DOMContentLoaded', shown, { once: true });
      } else {
        shown();
      }
    })();
    ''';

const
  WV_SCROLLBAR_TOKENS: array[0..2] of string = (
    'scrollbar.thumb',
    'scrollbar.thumb.hover',
    'scrollbar.thumb.pressed'
  );

  { 96DPI 기준 논리 px 로 내보내는 치수 — WebView 가 장치 배율을 스스로 곱하므로 그대로 px 다. }
  WV_PX_METRICS: array[0..19] of string = (
    'spacing.xs',
    'spacing.sm',
    'spacing.md',
    'spacing.lg',
    'spacing.xl',
    'radius.sm',
    'radius.md',
    'radius.lg',
    'radius.full',
    'control.height.sm',
    'control.height.md',
    'control.height.lg',
    'type.caption',
    'type.body',
    'type.body.large',
    'type.subtitle',
    'type.title',
    'type.title.large',
    'type.display',
    'hit.min'
  );

  { 주의: <b>기본 레이어(sc-base)</b> — 페이지가 정하지 않은 자리만 SC 모양으로 채운다.
    레이어 안의 규칙은 레이어 밖(페이지 CSS)에 <b>명시도·순서와 상관없이 진다</b>. 그래서 번들이
    직접 정한 모양은 그대로 두고, 빈자리(선택 영역·포커스 링·스크롤바·체크박스 색·글꼴)만 메운다.
    주의: <b>바탕색을 알아야 하는 것은 넣지 않는다</b> — 글자색·링크색·폼 컨트롤 색은 페이지 바탕과
    짝이라, 흰 바탕을 직접 칠한 페이지에 다크 글자색을 얹으면 글자가 사라진다. 선택 영역은
    배경·글자를 한 쌍으로 주므로 바탕과 무관하다.
    주의: <b><c>scrollbar-color</c> 를 넣지 않는다</b> — 크로미움은 그것이 정해지면 페이지의
    <c>::-webkit-scrollbar</c> 꾸밈을 <b>통째로 무시</b>한다. 다른 속성이라 레이어로도 막히지 않아,
    마크다운 뷰어·AI 채팅의 얇은 SC 모양 스크롤바가 화살표 달린 기본 스크롤바로 바뀐다.
    주의: <b>스크롤바는 이 레이어가 맡는다</b> - 규격은 네이티브의 <c>TScrollBarMetrics</c> 를
    따르되 <b>얇은 띠만</b> 옮긴다(띠 8·썸 4, 썸 위에 얹거나 끌면 6).
    주의: 네이티브는 호버하면 띠가 17 로 넓어져 내용 위에 겹치지만 <c>::-webkit-scrollbar</c> 는 겹쳐 그릴 수
    없다 — 넓히면 그만큼 내용이 밀려 매번 리플로우된다. 그래서 띠는 8 로 고정하고, 8 안에 들어가지
    않는 <b>화살표는 두지 않는다</b>.
    페이지 규칙이 레이어를 이기므로 특별한 스크롤바가 필요한 페이지는 덮으면 된다. }
  WV_BASE_LAYER_CSS = '''
    @layer sc-base{
    html{font-family:var(--sc-font);accent-color:var(--sc-accent);}
    ::selection{background-color:var(--sc-selection);color:var(--sc-selection-text);}
    :focus-visible{outline:2px solid var(--sc-border-focus);outline-offset:1px;}
    code,kbd,pre,samp{font-family:var(--sc-font-mono);}
    button,input,select,textarea{font:inherit;border-radius:var(--sc-radius-sm);}
    ::-webkit-scrollbar{width:8px;height:8px;}
    ::-webkit-scrollbar-track{background:transparent;}
    ::-webkit-scrollbar-thumb{background-color:var(--sc-scrollbar-thumb);background-clip:content-box;border:solid transparent;border-width:1px 2px;border-radius:9999px;}
    ::-webkit-scrollbar-thumb:horizontal{border-width:2px 1px;}
    ::-webkit-scrollbar-thumb:hover,::-webkit-scrollbar-thumb:active{background-color:var(--sc-scrollbar-thumb-hover);border-width:1px;}
    ::-webkit-scrollbar-button{display:none;}
    ::-webkit-scrollbar-corner{background:transparent;}
    }
    ''';

function WebViewPageThemeScript(const AExtraCss: string; AScheme: TWebViewColorScheme;
  const AExtraJs: string): string;
begin
  var LDark := IsDarkTheme;
  var LBuilder := TStringBuilder.Create(2048);
  try
    LBuilder.Append(':root{');

    for var LKey in ThemeColorKeys do
    begin
      LBuilder.Append('--sc-').Append(LKey.Replace('.', '-')).Append(':')
        .Append(WV_CssColor(Theme(LKey))).Append(';');
    end;

    { 스크롤바 토큰은 테마 파일에 없고 대체값으로만 풀리는 경우가 많아 위 열거에 빠진다 -
      기본 레이어의 스크롤바가 var() 로 읽으므로 풀린 값을 따로 낸다. }
    for var LKey in WV_SCROLLBAR_TOKENS do
    begin
      LBuilder.Append('--sc-').Append(LKey.Replace('.', '-')).Append(':')
        .Append(WV_CssColor(Theme(LKey))).Append(';');
    end;

    LBuilder.Append('--sc-font:').Append(WV_CssFontList(ThemeMetricStr('font.family', 'Segoe UI'))).Append(';');
    LBuilder.Append('--sc-font-mono:').Append(WV_CssFontList(ThemeMetricStr('font.family.mono', 'Consolas'))).Append(';');
    LBuilder.Append('--sc-font-size:').Append(ThemeMetricStr('font.size', '9')).Append('pt;');

    for var LKey in WV_PX_METRICS do
    begin
      LBuilder.Append('--sc-').Append(LKey.Replace('.', '-')).Append(':')
        .Append(IntToStr(ThemeMetric(LKey, 0))).Append('px;');
    end;

    LBuilder.Append('}');

    { 주의: 구성표는 기본으로 심는다 - 안 심으면 「흰 종이 옆 검은 스크롤바」가 난다.
      예외가 필요한 자리는 PageColorScheme 으로 고른다. }
    case AScheme of
      pcsApp:
        begin
          if LDark then
          begin
            LBuilder.Append(':root{color-scheme:dark;}');
          end
          else
          begin
            LBuilder.Append(':root{color-scheme:light;}');
          end;
        end;
      pcsLight:
        begin
          LBuilder.Append(':root{color-scheme:light;}');
        end;
      pcsDark:
        begin
          LBuilder.Append(':root{color-scheme:dark;}');
        end;
      pcsPage:
        begin
          // 심지 않는다 - 페이지가 정한다.
        end;
    end;

    { 인쇄는 밝게 - 다크 테마 앱에서 찍어도 검은 종이가 나오지 않게. }
    LBuilder.Append('@media print{:root{color-scheme:light;}}');
    LBuilder.Append(WV_BASE_LAYER_CSS);
    LBuilder.Append(AExtraCss);

    var LDarkText := 'false';

    if LDark then
    begin
      LDarkText := 'true';
    end;

    Result := Format(WV_PAGE_THEME_SCRIPT, [WV_JsString(AExtraJs), WV_JsString(LBuilder.ToString), LDarkText])
      + WV_SHOWN_SCRIPT;
  finally
    LBuilder.Free;
  end;
end;

function WebViewPreferredColorScheme: Integer;
begin
  Result := 1;

  if IsDarkTheme then
  begin
    Result := 2;
  end;
end;

{$REGION 'TWebViewDropTarget'}

{ WebView2 자식 창에 대신 걸어 두는 드롭 대상.
  주의: <b>왜 필요한가.</b> <c>put_AllowExternalDrop(FALSE)</c> 는 WebView2 의 드롭 대상을 남겨 둔 채
  <b>거절만</b> 한다. OLE 는 대상이 있는 창에서 조상 탐색을 멈추므로, 그 상태로는 호스트의
  드롭 대상까지 아예 오지 않는다. 그래서 WebView2 의 등록을 <b>걷어내고</b>
  그 자리에 이것을 건다.
  주의: 소유자는 약한 참조다 — 컨트롤이 먼저 사라져도 이 객체는 OLE 가 놓아줄 때까지 산다. }
type
  { 주의: <c>Winapi.Ole2</c> 를 <b>uses 하지 않는다</b> — 그 유닛은 <c>IDropTarget</c>·<c>IDataObject</c> 를
    <b>class</b> 로 선언해 <c>Winapi.ActiveX</c> 의 인터페이스를 가린다(E2205·E2010).
    필요한 <c>RegisterDragDrop</c>·<c>OleInitialize</c>·<c>ReleaseStgMedium</c> 은 ActiveX 에 다 있다. }
  TWebViewDropTarget = class(TInterfacedObject, IDropTarget)
  private
    [weak] FOwner: TWebView;
    FEffect: Longint;
    function HasFiles(const ADataObj: IDataObject): Boolean;
    function FilesOf(const ADataObj: IDataObject): TArray<string>;
  public
    constructor Create(AOwner: TWebView);
    procedure Detach;
    function DragEnter(const ADataObj: IDataObject; AKeyState: Longint;
      APt: TPoint; var AEffect: Longint): HResult; stdcall;
    function DragOver(AKeyState: Longint; APt: TPoint;
      var AEffect: Longint): HResult; stdcall;
    function DragLeave: HResult; stdcall;
    function Drop(const ADataObj: IDataObject; AKeyState: Longint; APt: TPoint;
      var AEffect: Longint): HResult; stdcall;
  end;

constructor TWebViewDropTarget.Create(AOwner: TWebView);
begin
  inherited Create;

  FOwner := AOwner;
  FEffect := DROPEFFECT_NONE;
end;

procedure TWebViewDropTarget.Detach;
begin
  FOwner := nil;
end;

function TWebViewDropTarget.HasFiles(const ADataObj: IDataObject): Boolean;
begin
  Result := False;

  if not Assigned(ADataObj) then
  begin
    Exit;
  end;

  var LFmt: TFormatEtc;
  FillChar(LFmt, SizeOf(LFmt), 0);
  LFmt.cfFormat := CF_HDROP;
  LFmt.dwAspect := DVASPECT_CONTENT;
  LFmt.lindex := -1;
  LFmt.tymed := TYMED_HGLOBAL;

  Result := ADataObj.QueryGetData(LFmt) = S_OK;
end;

function TWebViewDropTarget.FilesOf(const ADataObj: IDataObject): TArray<string>;
begin
  Result := nil;

  var LFmt: TFormatEtc;
  FillChar(LFmt, SizeOf(LFmt), 0);
  LFmt.cfFormat := CF_HDROP;
  LFmt.dwAspect := DVASPECT_CONTENT;
  LFmt.lindex := -1;
  LFmt.tymed := TYMED_HGLOBAL;

  var LMedium: TStgMedium;
  FillChar(LMedium, SizeOf(LMedium), 0);

  if ADataObj.GetData(LFmt, LMedium) <> S_OK then
  begin
    Exit;
  end;

  try
    var LDrop := HDROP(LMedium.hGlobal);
    var LCount := DragQueryFile(LDrop, $FFFFFFFF, nil, 0);

    for var I := 0 to LCount - 1 do
    begin
      { 길이를 먼저 묻고 그만큼만 잡는다 — MAX_PATH 로 잡으면 긴 경로에서 잘린다. }
      var LLen := DragQueryFile(LDrop, I, nil, 0);
      if LLen = 0 then
      begin
        Continue;
      end;

      var LName: string;
      SetLength(LName, LLen);
      DragQueryFile(LDrop, I, PChar(LName), LLen + 1);

      Result := Result + [LName];
    end;
  finally
    { 주의: <c>ReleaseStgMedium</c> 이다 — <c>DragFinish</c> 는 <c>WM_DROPFILES</c> 로 받은 것에만 쓴다.
      여기서 HDROP 은 데이터 객체의 소유물이라 그쪽 규칙으로 놓아야 한다. }
    ReleaseStgMedium(LMedium);
  end;
end;

function TWebViewDropTarget.DragEnter(const ADataObj: IDataObject; AKeyState: Longint;
  APt: TPoint; var AEffect: Longint): HResult;
begin
  FEffect := DROPEFFECT_NONE;

  if Assigned(FOwner) and HasFiles(ADataObj) then
  begin
    FEffect := DROPEFFECT_COPY;
  end;

  AEffect := FEffect;
  Result := S_OK;
end;

function TWebViewDropTarget.DragOver(AKeyState: Longint; APt: TPoint;
  var AEffect: Longint): HResult;
begin
  AEffect := FEffect;
  Result := S_OK;
end;

function TWebViewDropTarget.DragLeave: HResult;
begin
  FEffect := DROPEFFECT_NONE;
  Result := S_OK;
end;

function TWebViewDropTarget.Drop(const ADataObj: IDataObject; AKeyState: Longint;
  APt: TPoint; var AEffect: Longint): HResult;
begin
  AEffect := DROPEFFECT_NONE;
  Result := S_OK;

  if not Assigned(FOwner) then
  begin
    Exit;
  end;

  var LFiles := FilesOf(ADataObj);
  if Length(LFiles) = 0 then
  begin
    Exit;
  end;

  AEffect := DROPEFFECT_COPY;
  FOwner.DoExternalFileDrop(LFiles);
end;

{$ENDREGION}

{ ---- 네이티브로 넘길 값 변환 ---- }

const
  /// <summary><see cref="TWebViewSetting"/> → 네이티브가 알아듣는 이름.</summary>
  /// <remarks>주의: <c>WebViewContext::SetSetting</c> 의 비교 문자열과 <b>한 글자도 다르면
  ///   안 된다</b> — 모르는 이름은 조용히 버려진다.</remarks>
  WEBVIEW_SETTING_NAMES: array[TWebViewSetting] of string = (
    'contextMenus',
    'devTools',
    'scriptDialogs',
    'zoomControl',
    'statusBar'
  );

  /// <summary>색을 int 로 실어 보내는 설정 이름(참거짓이 아니다).</summary>
  WEBVIEW_SETTING_BGCOLOR = 'defaultBackgroundColor';

/// <summary><c>TColor</c> 를 네이티브가 받는 <c>$AARRGGBB</c> 로 바꾼다.</summary>
/// <remarks>
///   주의: <b>바이트 순서가 반대다</b> — <c>TColor</c> 는 <c>$00BBGGRR</c>, WebView2 의
///   <c>COREWEBVIEW2_COLOR</c> 는 <c>$AARRGGBB</c>. 그대로 넘기면 <b>빨강과 파랑이
///   뒤바뀐 채</b> 그럴듯하게 칠해져 눈으로 잡기 어렵다.
///   주의: 알파를 채우지 않으면 0(완전 투명)이 되어 <b>배경색을 지정한 의미가 사라진다</b> —
///   깜빡임이 그대로 보인다.
///   <para>같은 변환이 <c>web\src\SCWebBrowser.pas</c> 의 <c>ColorToWebArgb</c> 에 있다 —
///   그 유닛은 다른 패키지(FBWeb)라 여기서 부를 수 없어 같은 식을 둔다.</para>
/// </remarks>
function WebViewColorToArgb(AColor: TColor): Integer;
begin
  // 시스템 색 상수(clWindow 등)를 실제 RGB 로 먼저 푼다.
  var LRgb: Cardinal := Cardinal(ColorToRGB(AColor));
  var LArgb: Cardinal := $FF000000 or ((LRgb and $0000FF) shl 16) or
    (LRgb and $00FF00) or ((LRgb and $FF0000) shr 16);

  Result := Integer(LArgb);
end;

const
  /// <summary>기본 폴더 이름. 둘째 프로세스부터 쓰는 곁방은 여기에 <c>-alt</c> 를 붙인 <b>이웃</b> 폴더다.</summary>
  /// <remarks>주의: 곁방을 기본 폴더 <b>안</b>에 두지 않는다 — 그 안은 WebView2 가 제 구조를 놓는
  ///   자리라, 남의 폴더를 끼워 두면 훗날 그쪽이 통째로 훑을 때 무슨 일이 날지 알 수 없다.</remarks>
  WEBVIEW_UDF_DIR = 'SCWebView2';

  /// <summary>기본 폴더의 임자를 가리는 이름. <c>Local\</c> — 로그온 세션 안에서만 견준다.</summary>
  WEBVIEW_UDF_LOCK = 'Local\SCWebView2-UserData';

var
  /// <summary>기본 폴더를 잡은 자물쇠. <b>프로세스가 끝날 때까지 놓지 않는다</b>(닫지 않는다).</summary>
  GUdfLock: THandle = 0;

  /// <summary>이 프로세스가 쓸 폴더 — 한 번 정해지면 바뀌지 않는다.</summary>
  GUdfPath: string = '';

/// <summary>그 번호의 프로세스가 아직 살아 있는가.</summary>
function WebViewProcessAlive(APid: Cardinal): Boolean;
const
  // Winapi.Windows 에 없다(Vista 부터 있는 값). 가장 약한 권한이라 남의 프로세스도 열린다.
  QUERY_LIMITED = $1000;
begin
  var LProcess := OpenProcess(QUERY_LIMITED, False, APid);

  if LProcess = 0 then
  begin
    // 접근이 거부된 것은 <b>살아 있다</b>는 뜻이다 — 다른 계정의 프로세스일 뿐이다.
    Result := GetLastError = ERROR_ACCESS_DENIED;
    Exit;
  end;

  try
    var LExitCode: DWORD := 0;

    Result := GetExitCodeProcess(LProcess, LExitCode) and (LExitCode = STILL_ACTIVE);
  finally
    CloseHandle(LProcess);
  end;
end;

/// <summary>임자가 죽은 곁방을 치운다. <b>기본 폴더를 잡은 프로세스만</b> 부른다.</summary>
/// <remarks>
///   주의: 기본 폴더를 잡았다는 것은 <b>다른 웹뷰 프로세스가 없다</b>는 뜻이라, 남아 있는
///   곁방은 모두 주인 없는 것이다. 그래도 번호를 한 번 더 확인한다 — 우리가 자물쇠를 잡는
///   순간과 치우는 순간 사이에 새 프로세스가 곁방을 만들 수 있다.
/// </remarks>
procedure WebViewSweepAltFolders(const ARoot: string);
begin
  if not TDirectory.Exists(ARoot) then
  begin
    Exit;
  end;

  for var LDir in TDirectory.GetDirectories(ARoot) do
  begin
    var LPid := StrToIntDef(TPath.GetFileName(LDir), 0);

    if (LPid > 0) and not WebViewProcessAlive(Cardinal(LPid)) then
    begin
      try
        TDirectory.Delete(LDir, True);
      except
        on E: Exception do
        begin
          // 치우기는 <b>덤</b>이다 — 못 지워도 웹뷰는 그대로 뜬다(다음에 다시 시도한다).
          TLog.Instance.Warn(SRes(@SWebViewCleanupFailedFormat, [LDir, E.Message]), 'WebView');
        end;
      end;
    end;
  end;
end;

/// <summary>사용자 데이터 폴더 기본값. 비어 있으면 이 경로를 쓴다.</summary>
/// <remarks>
///   주의: <b>사전 초기화와 컨트롤이 같은 값을 써야 한다.</b> 네이티브의 빈 값 기본은
///   <c>&lt;dll&gt;\cache</c> 라 이 컨트롤의 기본과 다른데, 캐시된 환경이 있으면
///   <c>CreateAsync</c> 가 넘어온 폴더를 무시하므로 — 둘이 갈리면 <c>PreInitialize</c> 를
///   부른 것만으로 <b>데이터 폴더가 조용히 옮겨간다</b>(로그인·로컬 저장이 날아간 것처럼 보인다).
///   <para>
///   주의: <b>프로세스마다 다른 폴더를 쓴다</b>. WebView2 는 <b>데이터 폴더 하나에
///   브라우저 프로세스 하나</b>를 두고 그것을 <b>여러 앱 프로세스가 함께</b> 쓴다. 그런데
///   우리는 그 브라우저 프로세스를 <c>KILL_ON_JOB_CLOSE</c> Job 에 묶어 둔다(좀비 방지 —
///   <c>WebViewContext.cpp</c> 의 <c>BindBrowserProcessToKillJob</c>). 둘이 겹치면
///   <b>같은 앱을 둘 띄웠다가 하나를 닫는 순간 남은 쪽의 화면이 통째로 죽는다</b>
///   그래서 <b>먼저 뜬 프로세스만</b> 기본 폴더를 쓰고, 뒤에 뜬 것은 곁방
///   (<c>SCWebView2-alt\&lt;프로세스번호&gt;</c>)을 쓴다 — 폴더가 다르면 브라우저 프로세스도
///   갈라져 서로의 수명에 닿지 않는다.
///   </para>
///   <para>주의: <b>먼저 뜬 쪽이 기본 폴더를 그대로 쓰는 것</b>이 중요하다. 프로세스마다 새 폴더를
///   주면 페이지가 저장한 것(로그인·설정)이 <b>켤 때마다 사라진다</b>. 곁방은 둘 이상을
///   동시에 띄웠을 때만 생기고, 임자가 죽으면 다음 실행이 치운다.</para>
///   <para>주의: <c>UserDataFolder</c> 를 <b>직접 지정한</b> 앱은 이 가름을 받지 않는다 — 그쪽은
///   폴더를 스스로 정한 것이므로 같은 대비도 스스로 해야 한다.</para>
/// </remarks>
function WebViewDefaultUserDataFolder: string;
begin
  if GUdfPath <> '' then
  begin
    Exit(GUdfPath);
  end;

  var LBase := TPath.Combine(TPath.GetHomePath, WEBVIEW_UDF_DIR);
  var LAltRoot := TPath.Combine(TPath.GetHomePath, WEBVIEW_UDF_DIR + '-alt');

  GUdfLock := CreateMutex(nil, True, WEBVIEW_UDF_LOCK);

  if (GUdfLock <> 0) and (GetLastError = ERROR_ALREADY_EXISTS) then
  begin
    // 주의: 이름을 붙들지 <b>않는다</b> — 우리가 핸들을 들고 있으면 먼저 뜬 쪽이 죽은 뒤에도
    //   이름이 남아, 그 다음에 뜨는 프로세스까지 곁방으로 밀린다.
    CloseHandle(GUdfLock);
    GUdfLock := 0;

    GUdfPath := TPath.Combine(LAltRoot, UIntToStr(GetCurrentProcessId));
  end
  else
  begin
    WebViewSweepAltFolders(LAltRoot);

    GUdfPath := LBase;
  end;

  Result := GUdfPath;
end;

{ ---- 살아 있는 인스턴스 명부 ---- }

var
  /// <summary>지금 살아 있는 <c>TWebView</c> 들.</summary>
  /// <remarks>
  ///   주의: <b>콜백이 준 포인터를 역참조하기 <u>전에</u> 확인하려면 이것뿐이다.</b>
  ///   WebView2 는 비동기라 콜백이 큐에 남는데, 그 사이 창이 닫히면 컨트롤이 이미
  ///   <b>해제된 메모리</b>가 된다. 그때 <c>Assigned</c>·<c>ComponentState</c>·필드 값
  ///   무엇을 봐도 소용없다 — <b>보는 행위 자체가 해제된 메모리를 읽는 것</b>이라
  ///   결과가 쓰레기이고 그대로 AV 로 간다 — 가드를 몇 겹 넣어도 가드가 죽은 객체를 읽는다.
  ///   <para>명부는 <b>포인터 값만 견준다</b> — 해제된 객체를 만지지 않는다.</para>
  /// </remarks>
  GLiveViews: TList<Pointer> = nil;

  /// <summary>명부 보호.</summary>
  /// <remarks>
  ///   주의: 콜백은 실측상 메인 스레드로만 온다(<c>WV_MessageCB</c> 의 기록 참조). 이 자물쇠는
  ///   그 사실을 <b>모르던 때</b> 넣은 것이고, 지금은 값싼 보험으로 남겨 둔다 — 명부는
  ///   생성·소멸 때만 건드려 경합이 없다. 「스레드 보장이 없다」는 근거로 읽지 말 것.
  /// </remarks>
  GLiveLock: TObject = nil;

procedure WV_Register(AView: Pointer);
begin
  if not Assigned(GLiveLock) or not Assigned(GLiveViews) then
  begin
    Exit;
  end;

  System.TMonitor.Enter(GLiveLock);
  try
    if GLiveViews.IndexOf(AView) < 0 then
    begin
      GLiveViews.Add(AView);
    end;
  finally
    System.TMonitor.Exit(GLiveLock);
  end;
end;

procedure WV_Unregister(AView: Pointer);
begin
  if not Assigned(GLiveLock) or not Assigned(GLiveViews) then
  begin
    Exit;
  end;

  System.TMonitor.Enter(GLiveLock);
  try
    GLiveViews.Remove(AView);
  finally
    System.TMonitor.Exit(GLiveLock);
  end;
end;

function WV_IsLive(AView: Pointer): Boolean;
begin
  // 주의: 종료 중이면 명부가 이미 없다 — 그때는 <b>살아 있지 않다</b>고 답한다.
  //   여기서 죽으면 앱이 닫히는 순간마다 오류 상자가 뜬다.
  if (AView = nil) or not Assigned(GLiveLock) or not Assigned(GLiveViews) then
  begin
    Exit(False);
  end;

  System.TMonitor.Enter(GLiveLock);
  try
    Result := GLiveViews.IndexOf(AView) >= 0;
  finally
    System.TMonitor.Exit(GLiveLock);
  end;
end;

{ ---- 단위-수준 콜백 (stdcall, 메서드 아님) ---- }

/// <summary>콜백이 들고 온 웹뷰가 <b>아직 살아 있는지</b> 확인한다.</summary>
/// <param name="AWebView">콜백이 넘겨준 네이티브 핸들.</param>
/// <param name="AUserData">콜백에 실어 둔 컨트롤 포인터.</param>
/// <param name="ASelf">확인에 성공하면 그 컨트롤.</param>
/// <returns>만져도 되면 True.</returns>
/// <remarks>
///   주의: <b>명부 확인이 먼저다</b> — 그 전에는 <c>AUserData</c> 를 <b>절대 역참조하지
///   않는다</b>(<see cref="GLiveViews"/> 설명 참조).
/// </remarks>
function WV_LiveSelf(AWebView, AUserData: Pointer; out ASelf: TWebView): Boolean;
begin
  ASelf := nil;

  if (AWebView = nil) or not WV_IsLive(AUserData) then
  begin
    Exit(False);
  end;

  var LSelf := TWebView(AUserData);

  if csDestroying in LSelf.ComponentState then
  begin
    Exit(False);
  end;

  // 이미 창이 파괴됐거나 그 사이 다시 만들어진 다른 인스턴스면 만지지 않는다.
  if LSelf.FWebView <> AWebView then
  begin
    Exit(False);
  end;

  ASelf := LSelf;
  Result := True;
end;

{ 주의: 명부부터 본다 — 통과하기 전에는 AUserData 를 역참조하지 않는다(다른 콜백과 같은 규약). }
procedure WV_ProcessFailedCB(AWebView: Pointer; AKind: Integer; AUserData: Pointer); stdcall;
begin
  if (AWebView = nil) or not WV_IsLive(AUserData) then
  begin
    Exit;
  end;

  var LSelf := TWebView(AUserData);

  if (LSelf.FWebView <> AWebView) or (csDestroying in LSelf.ComponentState) then
  begin
    Exit;
  end;

  { 주의: <b>듣는 이가 없어도 로그는 남긴다.</b> 이 신호를 아무도 안 받으면 화면이 말없이 죽고,
    쓰는 사람에게는 「미리보기가 안 된다」로만 보인다 — 그때 붙잡을 단서가 이 한 줄뿐이다. }
  TLog.Instance.Error(SRes(@SWebViewProcessDiedFormat, [AKind]), 'WebView');

  if Assigned(LSelf.FOnProcessFailed) then
  begin
    LSelf.FOnProcessFailed(LSelf, AKind);
  end;
end;

procedure WV_ReadyCB(AWebView: Pointer; AUserData: Pointer); stdcall;
begin
  // 주의: <b>명부부터</b> — 이 확인을 통과하기 전에는 AUserData 를 역참조하지 않는다.
  if (AWebView = nil) or not WV_IsLive(AUserData) then
  begin
    Exit;
  end;

  var LSelf := TWebView(AUserData);

  if csDestroying in LSelf.ComponentState then
  begin
    Exit;
  end;

  // 주의: <b>준비 콜백만 판별이 다르다.</b> <c>WV_CreateAsync</c> 가 돌아오기 전에 불릴 수
  //   있어 그때 <c>FWebView</c> 는 아직 비어 있다 — 그래서 「같다」만 보면 정상 경로를
  //   막는다. 그렇다고 「비었어도 통과」로 두면 <b>파괴된 뒤에도 통과</b>해 해제된
  //   컨텍스트를 부른다(둘 다 nil 이다). <c>FCreating</c> 이 그 둘을 가른다.
  if LSelf.FWebView <> AWebView then
  begin
    if not (LSelf.FCreating and (LSelf.FWebView = nil)) then
    begin
      Exit;
    end;
  end;

  // 주의: 창이 이미 파괴됐으면 핸들이 없다 — 알릴 곳도 없다.
  if not LSelf.HandleAllocated then
  begin
    Exit;
  end;

  LSelf.FReady := True;

  { 주의: <b>여기서 네이티브를 되부르지 않는다.</b> 알리기만 하고 나간다 —
    실제 초기화는 <c>WMWebViewReady</c> 가 한다(그 설명 참조).
    <c>Post</c> 이므로 이 콜백은 즉시 반환하고, 창이 파괴되면 큐의 메시지도
    함께 사라져 <b>OS 가 타이밍을 대신 막아 준다</b>. }
  PostMessage(LSelf.Handle, WM_WEBVIEW_READY, 0, 0);
end;

procedure WV_NavCompletedCB(AWebView: Pointer; AIsSuccess: Integer; AHttpStatusCode: Integer; AUserData: Pointer); stdcall;
begin
  var LSelf: TWebView;
  if not WV_LiveSelf(AWebView, AUserData, LSelf) then
  begin
    Exit;
  end;

  LSelf.DoNavigationCompleted(AIsSuccess <> 0, AHttpStatusCode);
end;

procedure WV_TitleCB(AWebView: Pointer; ATitle: PWideChar; AUserData: Pointer); stdcall;
begin
  var LSelf: TWebView;
  if not WV_LiveSelf(AWebView, AUserData, LSelf) then
  begin
    Exit;
  end;

  var LTitle: string := '';

  if ATitle <> nil then
  begin
    LTitle := string(ATitle);
  end;

  LSelf.DoDocumentTitleChanged(LTitle);
end;

type
  { TWinControl.SelectNext 가 protected 라 열어 쓰는 크래커. }
  TEdgeWinControlAccess = class(TWinControl);

procedure WV_MoveFocusCB(AWebView: Pointer; AReason: Integer; AUserData: Pointer); stdcall;
begin
  var LSelf: TWebView;
  if not WV_LiveSelf(AWebView, AUserData, LSelf) then
  begin
    Exit;
  end;

  { 1 = 다음(Tab), 2 = 이전(Shift+Tab). 그 밖(프로그램적)은 넘길 방향이 없다. }
  if AReason = 1 then
  begin
    LSelf.MoveFocusOut(True);
  end
  else
  if AReason = 2 then
  begin
    LSelf.MoveFocusOut(False);
  end;
end;

procedure WV_SourceCB(AWebView: Pointer; AIsNewDocument: Integer; AUserData: Pointer); stdcall;
begin
  // 주의: 이 콜백은 <b>네이티브를 되부른다</b>(WV_GetSource) — 가드가 특히 중요하다.
  var LSelf: TWebView;
  if not WV_LiveSelf(AWebView, AUserData, LSelf) then
  begin
    Exit;
  end;

  { 현재 소스 URL 읽기 }
  var LLen := WV_GetSource(AWebView, nil, 0);
  var LUri: string := '';

  if LLen > 0 then
  begin
    SetLength(LUri, LLen);
    WV_GetSource(AWebView, PWideChar(LUri), LLen + 1);
  end;

  LSelf.DoSourceChanged(LUri);
end;

procedure WV_MessageCB(AWebView: Pointer; AMessageJson: PWideChar; AUserData: Pointer); stdcall;
begin
  if AMessageJson = nil then
  begin
    Exit;
  end;

  var LSelf: TWebView;
  if not WV_LiveSelf(AWebView, AUserData, LSelf) then
  begin
    Exit;
  end;

  if not LSelf.HandleAllocated then
  begin
    // 주의: 보관 중이면 모아 둔다 - 도킹 판을 옮기는 찰나에 페이지가 보낸 것을 잃지 않게.
    if LSelf.FParked then
    begin
      LSelf.FParkedMessages.Add(AMessageJson);
    end;

    Exit;
  end;

  { 주의: 여기서 VCL 을 만지지 않고, 문자열을 힙에 복사해 창 메시지로만 넘긴다
    (WV_ReadyCB 관례와 동일). WMWebViewMessage 가 꺼내 해제하고 OnWebMessage 를 낸다.

    주의: <b>까닭은 스레드가 아니라 재진입이다.</b> 콜백은 다른 스레드에서
    오지 <b>않는다</b> — lumiwebview.dll 은 스레드를 하나도 만들지
    않고(dll/webview/src 전체에 std::thread·CreateThread 가 없다), 콜백은 WebView2 의
    COM 이벤트 핸들러 안에서 <b>그대로</b> 불린다. WebView2 는 STA라 환경·컨트롤러를 만든
    스레드에서만 이벤트를 낸다 = 우리가 WebView_CreateAsync 를 부른 메인 스레드다.
    실측(콜백 11종 518회): Message 440 · AcceleratorKey 21 · HistoryChanged 18 ·
    DocumentTitleChanged 11 · NavigationStarting/Completed 각 8 · ContentLoading 8 ·
    Ready/SourceChanged/DownloadStarting/NewWindowRequested 각 1 — <b>비메인 0회</b>.
    (메시지는 8~3,592자로 크기를 바꿔 가며 쐈다.)
    그러니 이 우회를 「스레드 마샬링」으로 읽지 말 것. 남는 까닭은 WebView2 가 <b>자기
    스택 위에서</b> 부른다는 것이고, 그 안에서 사용자 이벤트를 내면 핸들러가 네이티브를
    되부를 수 있다(WMWebViewReady 주석의 재진입 사고와 같은 뿌리).
    주의: 그래도 IsMultiThread 를 켜지 않는다 — 켤 까닭이 없다(비메인 호출이 없다). }
  var LCopy := StrNew(AMessageJson);

  // 주의: Post 가 실패하면(그 사이 창이 사라졌거나 스레드 메시지 큐가 가득 찼거나) 아무도
  //   해제하지 않는다 — 실패 시 여기서 바로 해제해 새는 것을 막는다.
  //   주의: 전체 네임스페이스로 부른다 — 이 유닛에는 같은 이름의 컨트롤 메서드가 있었다.
  if not Winapi.Windows.PostMessage(LSelf.Handle, WM_WEBVIEW_MESSAGE, 0, LPARAM(LCopy)) then
  begin
    StrDispose(LCopy);
  end;
end;

function WV_AccelKeyCB(AWebView: Pointer; AVirtualKey: UINT;
  AIsCtrl, AIsShift, AIsAlt: Integer; AUserData: Pointer): Integer; stdcall;
begin
  // 주의: 죽었으면 0 — 「WebView2 가 알아서 하라」가 안전한 답이다. 컨트롤이 이미 없는데
  //   호스트로 넘기라고 답하면 네이티브가 사라진 창에 WM_KEYDOWN 을 던진다.
  Result := 0;

  var LSelf: TWebView;
  if not WV_LiveSelf(AWebView, AUserData, LSelf) then
  begin
    Exit;
  end;

  { 주의: <b>이 콜백은 WebView2 의 키 이벤트 스택 위에서 동기로 불린다</b> — 다른 콜백들처럼
    창 메시지로 미룰 수 없다. 「이 키를 가져갈지」를 <b>지금 여기서</b> 답해야 네이티브가
    put_Handled 를 세울 수 있기 때문이다(늦게 답하면 키는 이미 페이지가 먹은 뒤다).
    그래서 사용자 핸들러가 이 스택 위에서 돈다 — ExecuteScriptSync 같은 재진입 기계나
    모달·해제를 핸들러 안에서 부르면 안 된다(이벤트 타입의 주석 참조).
    주의: 실제 동작은 여기서 하지 않는다. 네이티브가 루트 창에 WM_KEYDOWN 을 <b>Post</b> 할
    뿐이라 이 스택은 곧바로 풀리고, 그 키를 <b>받는 쪽</b>(ActionList 단축키·OnShortCut·
    OnKeyDown)이 나중에 처리한다 — 받는 쪽이 없으면 아무 일도 일어나지 않는다
    (OnAcceleratorKey 의 설명 참조). }
  var LShift: TShiftState := [];

  if AIsCtrl <> 0 then
  begin
    Include(LShift, ssCtrl);
  end;

  if AIsShift <> 0 then
  begin
    Include(LShift, ssShift);
  end;

  if AIsAlt <> 0 then
  begin
    Include(LShift, ssAlt);
  end;

  if LSelf.DoAcceleratorKey(Word(AVirtualKey), LShift) then
  begin
    Result := 1;
  end;
end;

procedure WV_PermissionCB(AWebView: Pointer; AUri: PWideChar; AKind: Integer;
  AIsUserInitiated: Integer; AState: PInteger; AUserData: Pointer); stdcall;
begin
  // 주의: 죽었으면 건드리지 않는다 — 네이티브의 기본 판정이 그대로 간다.
  var LSelf: TWebView;
  if (AState = nil) or not WV_LiveSelf(AWebView, AUserData, LSelf) then
  begin
    Exit;
  end;

  var LKind := wpkUnknown;

  if (AKind >= Ord(Low(TWebViewPermissionKind))) and (AKind <= Ord(High(TWebViewPermissionKind))) then
  begin
    LKind := TWebViewPermissionKind(AKind);
  end;

  var LState := wpsDefault;

  if (AState^ >= Ord(Low(TWebViewPermissionState))) and (AState^ <= Ord(High(TWebViewPermissionState))) then
  begin
    LState := TWebViewPermissionState(AState^);
  end;

  LSelf.DoPermissionRequested(string(AUri), LKind, AIsUserInitiated <> 0, LState);
  AState^ := Ord(LState);
end;

function WV_ScriptDialogCB(AWebView: Pointer; AKind: Integer; AUri, AMessage, ADefaultText: PWideChar;
  AResultBuf: PWideChar; AResultBufLen: Integer; AUserData: Pointer): Integer; stdcall;
begin
  // 주의: 죽었으면 취소(조용히 사라짐).
  Result := 0;

  var LSelf: TWebView;
  if not WV_LiveSelf(AWebView, AUserData, LSelf) then
  begin
    Exit;
  end;

  if (AKind < Ord(Low(TWebViewScriptDialogKind))) or (AKind > Ord(High(TWebViewScriptDialogKind))) then
  begin
    Exit;
  end;

  var LKind := TWebViewScriptDialogKind(AKind);
  var LMessage := string(AMessage);
  var LText := string(ADefaultText);
  var LAccept := False;

  if not LSelf.DoScriptDialog(LKind, string(AUri), LMessage, LText, LAccept) then
  begin
    if not LSelf.BuiltInScriptDialogs then
    begin
      Exit;
    end;

    { 주의: <b>모달이 끝난 뒤로는 LSelf 를 만지지 않는다</b> — 그 사이 창이 닫혀 해제됐을 수 있다.
      대화상자에 넘기는 것(AHost)은 여는 순간 위치를 잡는 데만 쓰인다. }
    case LKind of
      wdkAlert:
        begin
          ShowInfoMessage(LMessage, LSelf);
          LAccept := True;
        end;
      wdkConfirm:
        begin
          LAccept := ConfirmYesNo(LMessage, '', '', LSelf);
        end;
      wdkPrompt:
        begin
          LAccept := InputQuery(Application.Title, LMessage, LText);
        end;
      wdkBeforeUnload:
        begin
          { 묻지 않고 나간다 — 근거는 BuiltInScriptDialogs 의 설명. }
          LAccept := True;
        end;
    end;
  end;

  if not LAccept then
  begin
    Exit;
  end;

  if (LKind = wdkPrompt) and (AResultBuf <> nil) and (AResultBufLen > 0) then
  begin
    StrPLCopy(AResultBuf, LText, AResultBufLen - 1);
  end;

  Result := 1;
end;

/// <summary>메뉴 항목을 누르면 그 명령 번호를 적는 클릭 처리기를 만든다.</summary>
/// <remarks>주의: <b>루프 안에서 익명 메서드를 바로 만들지 않는다</b> — 루프 변수를 캡처하면 모든
///   항목이 <b>마지막</b> 값을 적는다. 인자로 받은 값은 호출마다 따로 캡처된다.
///   주의: <c>AChosen</c> 은 부른 쪽의 지역 변수다 — 팝업은 모달이라 클릭이 그 변수가 사는 동안 온다.</remarks>
function WV_MakeMenuPick(AChosen: PInteger; ACommandId: Integer): TMenuClickEvent;
begin
  Result :=
    procedure(ASender: TObject)
    begin
      AChosen^ := ACommandId;
    end;
end;

/// <summary>WebView2 가 준 기본 항목에서 <b>편집 명령만</b> 골라 SC 메뉴에 싣는다.</summary>
/// <remarks>
///   주의: 이름(<c>Name</c>)으로 고른다 — 로캘과 무관한 식별자다. 글자(<c>Label</c>)는 런타임 언어를
///   따르므로 앱 언어와 어긋날 수 있어 쓰지 않고, 캡션은 우리 것을 쓴다.
///   주의: WebView2 가 싣지 않은 항목은 만들지 않는다 — 그 자리에서 할 수 없는 명령이라는 뜻이다.
/// </remarks>
const
  { 싣는 차례 그대로다. 같은 무리 번호끼리 붙고, 무리가 바뀌는 자리에 구분선이 들어간다. }
  WV_EDIT_ITEM_NAMES: array[0..7] of string = (
    'undo',
    'redo',
    'cut',
    'copy',
    'paste',
    'selectAll',
    'copyLinkLocation',
    'copyImage'
  );
  WV_EDIT_ITEM_GROUPS: array[0..7] of Integer = (
    0,
    0,
    1,
    1,
    1,
    2,
    3,
    3
  );

function WV_EditItemCaption(AIndex: Integer): string;
begin
  case AIndex of
    0:
      begin
        Result := SRes(@SWebViewMenuUndo);
      end;
    1:
      begin
        Result := SRes(@SWebViewMenuRedo);
      end;
    2:
      begin
        Result := SRes(@SWebViewMenuCut);
      end;
    3:
      begin
        Result := SRes(@SWebViewMenuCopy);
      end;
    4:
      begin
        Result := SRes(@SWebViewMenuPaste);
      end;
    5:
      begin
        Result := SRes(@SWebViewMenuSelectAll);
      end;
    6:
      begin
        Result := SRes(@SWebViewMenuCopyLink);
      end;
  else
    begin
      Result := SRes(@SWebViewMenuCopyImage);
    end;
  end;
end;

procedure WV_AddEditItems(AMenu: TPopupMenu; AInfo: PWVContextMenuInfo; AChosen: PInteger);
begin
  var LLastGroup := -1;

  for var LEntry := Low(WV_EDIT_ITEM_NAMES) to High(WV_EDIT_ITEM_NAMES) do
  begin
    var LSrc := AInfo^.Items;

    for var I := 0 to AInfo^.ItemCount - 1 do
    begin
      if (LSrc^.Kind = WV_MENU_ITEM_KIND_COMMAND) and
        SameStr(string(LSrc^.Name), WV_EDIT_ITEM_NAMES[LEntry]) then
      begin
        if (LLastGroup >= 0) and (WV_EDIT_ITEM_GROUPS[LEntry] <> LLastGroup) then
        begin
          AMenu.AddSeparator;
        end;

        LLastGroup := WV_EDIT_ITEM_GROUPS[LEntry];

        var LItem := AMenu.AddItem(WV_EditItemCaption(LEntry),
          WV_MakeMenuPick(AChosen, LSrc^.CommandId), string(LSrc^.Shortcut));
        LItem.Enabled := LSrc^.IsEnabled <> 0;

        Break;
      end;

      Inc(LSrc);
    end;
  end;
end;

function WV_ContextMenuCB(AWebView: Pointer; AInfo: PWVContextMenuInfo;
  AUserData: Pointer): Integer; stdcall;
var
  LChosen: Integer;   { 클릭 처리기가 포인터로 적는다 — 모달 팝업 동안 살아 있어야 한다 }
begin
  Result := WV_MENU_NONE;

  var LSelf: TWebView;
  if (AInfo = nil) or not WV_LiveSelf(AWebView, AUserData, LSelf) then
  begin
    Exit;
  end;

  var LInfo: TWebViewContextMenuInfo;
  LInfo.Target := wctPage;

  if (AInfo^.TargetKind >= Ord(Low(TWebViewContextTarget))) and
    (AInfo^.TargetKind <= Ord(High(TWebViewContextTarget))) then
  begin
    LInfo.Target := TWebViewContextTarget(AInfo^.TargetKind);
  end;

  LInfo.IsEditable := AInfo^.IsEditable <> 0;
  LInfo.PageUri := string(AInfo^.PageUri);
  LInfo.LinkUri := string(AInfo^.LinkUri);
  LInfo.SourceUri := string(AInfo^.SourceUri);
  LInfo.SelectionText := string(AInfo^.SelectionText);

  { 주의: 크로미움 기본 메뉴를 켠 웹뷰는 그쪽이 이긴다(wvsContextMenus 설명). }
  var LUseBuiltIn := LSelf.BuiltInContextMenu and not (wvsContextMenus in LSelf.FSettingsEnabled);

  LChosen := WV_MENU_NONE;

  var LMenu := TPopupMenu.Create(nil);
  try
    if LUseBuiltIn then
    begin
      WV_AddEditItems(LMenu, AInfo, @LChosen);
    end;

    if LSelf.DoContextMenu(LInfo, LMenu) then
    begin
      Exit;
    end;

    if LMenu.Items.Count = 0 then
    begin
      if not LUseBuiltIn then
      begin
        Result := WV_MENU_DEFAULT;
      end;

      Exit;
    end;

    { 마우스로 열었으면 커서 자리, 키보드(메뉴 키·Shift+F10)로 열었으면 WebView2 가 준 자리. }
    var LPos: TPoint;
    GetCursorPos(LPos);

    var LScreenRect := TRect.Create(LSelf.ClientToScreen(Point(0, 0)),
      LSelf.ClientWidth, LSelf.ClientHeight);

    if not LScreenRect.Contains(LPos) then
    begin
      LPos := LSelf.ClientToScreen(Point(AInfo^.X, AInfo^.Y));
    end;

    { 주의: <b>여기서부터 LSelf 를 만지지 않는다</b> — 팝업은 모달이고 그 사이 창이 닫힐 수 있다. }
    LMenu.Popup(LPos.X, LPos.Y);
  finally
    LMenu.Free;
  end;

  Result := LChosen;
end;

{$REGION 'Extension API'}

var
  { 확장 API 수준. -1 = 아직 모름. }
  GWVExtLevel: Integer = -1;

/// <summary>불러온 DLL 이 확장 API(수준 1)를 아는가.</summary>
/// <remarks>주의: export 이름으로 확인한다 — 판 번호(200)는 덧붙인 export 를 가르지 못한다.
///   DLL 이 아직 올라오지 않았으면 판정을 미룬다(기억하지 않는다).</remarks>
function WV_ExtAvailable: Boolean;
type
  TWVGetApiLevel = function: Integer; stdcall;
begin
  if GWVExtLevel < 0 then
  begin
    var LModule := GetModuleHandle(WEBVIEW_DLL);

    if LModule = 0 then
    begin
      Exit(False);
    end;

    GWVExtLevel := 0;
    var LProc := GetProcAddress(LModule, 'WebView_GetApiLevel');

    if LProc <> nil then
    begin
      GWVExtLevel := TWVGetApiLevel(LProc)();
    end;
  end;

  Result := GWVExtLevel >= 1;
end;

function WV_ToResult(ACode: Integer): TWebViewResult;
begin
  case ACode of
    WV_RESULT_OK:            Result := wvrOk;
    WV_RESULT_NOT_READY:     Result := wvrNotReady;
    WV_RESULT_NOT_SUPPORTED: Result := wvrNotSupported;
    WV_RESULT_INVALID_ARG:   Result := wvrInvalidArg;
  else
    Result := wvrFailed;
  end;
end;

function WV_BytesPtr(const ABytes: TBytes): Pointer;
begin
  Result := nil;

  if Length(ABytes) > 0 then
  begin
    Result := @ABytes[0];
  end;
end;

type
  /// <summary>비동기 확장 명령 한 건의 답을 들고 간다 — 네이티브 콜백이 한 번 부르고 놓는다.</summary>
  TWVAsyncReply = class
  private
    FView: Pointer;
    FIntProc: TWebViewIntProc;
    FCookiesProc: TWebViewCookiesProc;
  public
    constructor Create(AView: Pointer; const AIntProc: TWebViewIntProc;
      const ACookiesProc: TWebViewCookiesProc);
  end;

constructor TWVAsyncReply.Create(AView: Pointer; const AIntProc: TWebViewIntProc;
  const ACookiesProc: TWebViewCookiesProc);
begin
  inherited Create;
  FView := AView;
  FIntProc := AIntProc;
  FCookiesProc := ACookiesProc;
end;

{ 주의: 컨트롤이 그 사이 죽었으면 답을 넘기지 않고 놓기만 한다 — 답이 붙잡은 것이 이미 해제됐을 수 있다. }
procedure WV_AsyncResultCB(AWebView: Pointer; AResult: Integer; AUserData: Pointer); stdcall;
begin
  var LReply := TWVAsyncReply(AUserData);

  if LReply = nil then
  begin
    Exit;
  end;

  try
    if Assigned(LReply.FIntProc) and WV_IsLive(LReply.FView) then
    begin
      LReply.FIntProc(AResult);
    end;
  except
    on E: Exception do
    begin
      TLog.Instance.Error(E.Message, 'WebView');
    end;
  end;

  LReply.Free;
end;

procedure WV_AsyncCookiesCB(AWebView: Pointer; AResult: Integer; ACookies: PWideChar;
  AUserData: Pointer); stdcall;
begin
  var LReply := TWVAsyncReply(AUserData);

  if LReply = nil then
  begin
    Exit;
  end;

  try
    if Assigned(LReply.FCookiesProc) and WV_IsLive(LReply.FView) then
    begin
      LReply.FCookiesProc(AResult, string(ACookies));
    end;
  except
    on E: Exception do
    begin
      TLog.Instance.Error(E.Message, 'WebView');
    end;
  end;

  LReply.Free;
end;

{ 주의: WebView2 이벤트 스택 위에서 동기로 불린다 — 예외를 네이티브 프레임으로 흘리지 않는다. }
function WV_WebRequestCB(AWebView: Pointer; AInfo: PWVWebRequestInfo; AUserData: Pointer): Integer; stdcall;
begin
  Result := 0;

  var LSelf: TWebView;
  if (AInfo = nil) or (AInfo.StructSize < SizeOf(TWVWebRequestInfo)) or
     not WV_LiveSelf(AWebView, AUserData, LSelf) then
  begin
    Exit;
  end;

  if not Assigned(LSelf.FOnWebResourceRequested) then
  begin
    Exit;
  end;

  var LRequest := Default(TWebViewRequest);
  LRequest.FHandle := AInfo.Request;
  LRequest.FUri := string(AInfo.Uri);
  LRequest.FMethod := string(AInfo.Method);
  LRequest.FHeaders := string(AInfo.Headers);
  LRequest.FContext := wrcOther;

  if (AInfo.ResourceContext >= Ord(Low(TWebViewResourceContext))) and
     (AInfo.ResourceContext <= Ord(High(TWebViewResourceContext))) then
  begin
    LRequest.FContext := TWebViewResourceContext(AInfo.ResourceContext);
  end;

  var LHandled := False;

  try
    LSelf.FOnWebResourceRequested(LSelf, LRequest, LHandled);
  except
    on E: Exception do
    begin
      TLog.Instance.Error(E.Message, 'WebView');
    end;
  end;

  Result := Ord(LHandled);
end;

procedure WV_WebResponseCB(AWebView: Pointer; AUri: PWideChar; AStatusCode: Integer;
  AUserData: Pointer); stdcall;
begin
  var LSelf: TWebView;
  if not WV_LiveSelf(AWebView, AUserData, LSelf) then
  begin
    Exit;
  end;

  if not Assigned(LSelf.FOnWebResourceResponseReceived) then
  begin
    Exit;
  end;

  try
    LSelf.FOnWebResourceResponseReceived(LSelf, string(AUri), AStatusCode);
  except
    on E: Exception do
    begin
      TLog.Instance.Error(E.Message, 'WebView');
    end;
  end;
end;

{ TWebViewRequest }

function TWebViewRequest.HeaderValue(const AName: string): string;
begin
  Result := '';

  for var LLine in FHeaders.Split([#13#10]) do
  begin
    var LPos := Pos(':', LLine);

    if (LPos > 1) and SameText(Trim(Copy(LLine, 1, LPos - 1)), AName) then
    begin
      Exit(Trim(Copy(LLine, LPos + 1, MaxInt)));
    end;
  end;
end;

function TWebViewRequest.SetHeader(const AName, AValue: string): Boolean;
begin
  Result := (FHandle <> nil) and
    (WV_RequestSetHeader(FHandle, PWideChar(AName), PWideChar(AValue)) = WV_RESULT_OK);
end;

function TWebViewRequest.RemoveHeader(const AName: string): Boolean;
begin
  Result := (FHandle <> nil) and (WV_RequestRemoveHeader(FHandle, PWideChar(AName)) = WV_RESULT_OK);
end;

function TWebViewRequest.Respond(AStatusCode: Integer; const AReason, AHeaders: string;
  const ABody: TBytes): Boolean;
begin
  Result := (FHandle <> nil) and
    (WV_RequestSetResponse(FHandle, AStatusCode, PWideChar(AReason), PWideChar(AHeaders),
      WV_BytesPtr(ABody), Length(ABody)) = WV_RESULT_OK);
end;

{$ENDREGION}

{$REGION 'TWebView'}

function TWebView.IsZoomFactorStored: Boolean;
begin
  Result := Abs(FZoomFactor - 1) > 1E-9;
end;

constructor TWebView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  { 주의: WebView2 는 자기 자식 HWND 를 이 컨트롤의 Handle 아래에 붙이는데, 그 창은 VCL 탭
    순회에 없다. 그래서 호스트가 탭을 받아 DoEnter 에서 자식에게 넘긴다. }
  TabStop := True;
  FShowBorder := True;
  FBuiltInContextMenu := True;
  FBuiltInScriptDialogs := True;
  FPageTheme := True;
  FPageColorScheme := pcsApp;
  FZoomFactor := 1.0;
  { WebView2 의 기본값과 같게 — 켜 두면 페이지가 드롭을 받는다. }
  FAllowExternalDrop := True;
  // clNone = 「이 웹뷰만의 색은 없다」 — 전역 기본값(테마색)을 따른다.
  FDefaultBackgroundColor := clNone;
  FPendingHosts := TStringList.Create;
  FParkedMessages := TStringList.Create;
  FRequestFilters := TStringList.Create;
  FResponseStatusFilter := WV_RESPONSE_STATUS_DEFAULT;
  FDeferredMessages := TList<Pointer>.Create;
  Width := 400;
  Height := 300;

  // 주의: 명부에 올린다 — 콜백이 이 포인터의 생사를 <b>역참조 없이</b> 판별한다.
  WV_Register(Self);
end;

procedure TWebView.DoEnter;
begin
  inherited;

  { 아직 만들어지지 않았으면(비동기 생성) 넘길 곳이 없다 — 호스트가 그대로 들고 있는다. }
  if not FReady or (FWebView = nil) then
  begin
    Exit;
  end;

  { Shift 가 눌린 채 들어왔으면 역방향 — 페이지의 마지막 요소부터 잡는다. }
  var LReason := 1;
  if GetKeyState(VK_SHIFT) < 0 then
  begin
    LReason := 2;
  end;

  WV_MoveFocus(FWebView, LReason);
end;

procedure TWebView.MoveFocusOut(AForward: Boolean);
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  { 주의: <c>TMarkdownEditor</c> 처럼 이 컨트롤 하나만 자식으로 두는 래퍼가 Parent 면,
    그 Parent 안의 탭스톱 후보가 자기 자신뿐이라 FindNextControl 이 자기 자신을
    그대로 돌려준다(RTL 실측 — TWinControl.FindNextControl 은 후보 목록이 하나뿐이면
    그 하나에서 곧바로 멈춘다). 그러면 SelectNext 가 그 자신에 SetFocus 를 걸어
    Tab 을 눌러도 다시 페이지로 들어가는 포커스 트랩이 된다.
    주의: <c>TWinControl.FindNextControl</c>/<c>SelectNext</c> 는 protected 라 크래커로
    연다. <c>CheckParent=False</c> 로 불러 Parent 의 <b>후손 전체</b>(자식뿐 아니라
    손자까지 재귀적으로 평평하게 편) 탭 순서에서 찾는다 — <c>SelectNext</c> 내부가
    쓰는 것과 같은 인자다(<c>SelectNext(CurControl, GoForward, CheckTabStop)</c> 는
    <c>FindNextControl(CurControl, GoForward, CheckTabStop, not CheckTabStop)</c> 를
    부른다).
    주의: 찾은 후보가 자기 자신이거나 자기 자손이면(즉 여전히 이 웹뷰 안이면) 진짜
    이동이 아니므로, 조상으로 한 단계 올라가 그 조상의 탭 순서에서 다시 찾는다 —
    매 단계 CurControl 은 계속 Self 로 준다(자신은 그 조상의 재귀적 탭 순서에도
    그대로 나타나므로, 거기서부터 다음 후보를 이어서 찾을 수 있다). 폼까지
    올라가도 못 찾으면 폼 전체에 다른 탭스톱 후보가 없다는 뜻이라 그대로 둔다. }
  var LContainer := Parent;

  while Assigned(LContainer) do
  begin
    var LNext := TEdgeWinControlAccess(LContainer).FindNextControl(Self, AForward, True, False);

    if Assigned(LNext) and not Self.ContainsControl(LNext) then
    begin
      LNext.SetFocus;

      Exit;
    end;

    LContainer := LContainer.Parent;
  end;
end;

destructor TWebView.Destroy;
begin
  // 주의: <b>가장 먼저 명부에서 뺀다.</b> 이 아래 어느 지점에서든 콜백이 끼어들 수 있고,
  //   그때 이 객체는 이미 «해체 중»이다 — 명부에서 빠져 있어야 콜백이 만지지 않는다.
  WV_Unregister(Self);

  { 방어적 해제 — 정상 경로는 DestroyWnd 에서 이미 해제되지만,
    핸들 미생성 등으로 누락된 경우를 대비해 한 번 더 정리(같은 순서 규칙을 쓴다).
    FDeferredMessages 에 남은 포인터도 이 안에서 해제된다(ClearDeferredMessages). }
  ReleaseWebView;

  { 주의: 조상의 소멸자가 창을 없애며 DestroyWnd 로 ReleaseWebView 를 한 번 더 부른다 — 해제한 목록을 비우지 않게 nil 로 둔다. }
  FreeAndNil(FPendingHosts);
  FreeAndNil(FParkedMessages);
  FreeAndNil(FDeferredMessages);
  FreeAndNil(FRequestFilters);

  inherited Destroy;
end;

function TWebView.ResolveBackgroundColor: TColor;
begin
  Result := FDefaultBackgroundColor;

  // 주의: 색을 짐작하지 않는다 — 다크 테마에서 흰 깜빡임은 라이트 테마의 검은 깜빡임과
  //   똑같이 나쁘다. 테마가 답을 갖고 있으므로 그것을 읽는다.
  if Result = clNone then
  begin
    Result := Theme('bg');
  end;
end;

procedure TWebView.ApplyPageTheme;
begin
  if FWebView = nil then
  begin
    Exit;
  end;

  if not FPageTheme then
  begin
    // 테마는 빼도 첫 문서 신호는 남긴다 - 없으면 성공한 탐색도 상한 타이머까지 숨는다.
    WV_SetDocumentCreatedScript(FWebView, PWideChar(WV_SHOWN_SCRIPT));
    Exit;
  end;

  var LScript := WebViewPageThemeScript(FPageThemeCss, FPageColorScheme, FPageThemeScript);
  WV_SetDocumentCreatedScript(FWebView, PWideChar(LScript));
  WV_SetPreferredColorScheme(FWebView, WebViewPreferredColorScheme);

  { 떠 있는 문서는 문서 생성 스크립트를 다시 돌리지 않는다 — 같은 스크립트를 한 번 더 민다
    (시트를 창에 들고 있어 새로 붙이지 않고 내용만 바꾼다). }
  if FReady then
  begin
    WV_ExecuteScript(FWebView, PWideChar(LScript));
  end;
end;

procedure TWebView.ThemeChanged;
begin
  inherited;

  if csDesigning in ComponentState then
  begin
    Exit;
  end;

  // DLL 이 없으면 여기서 예외가 나 테마 전환이 통째로 깨진다 — 배경색 하나 때문에.
  if not IsRuntimeInstalled then
  begin
    Exit;
  end;

  { 이미 살아 있는 이 웹뷰의 콘텐츠 이전 배경을 지금 갱신한다 — 페이지를 다시 여는 사이
    옛 테마색이 번쩍이는 것을 막는다. 앞으로 태어날 웹뷰는 생성 인자로 제 색을 받는다. }
  if FReady and (FWebView <> nil) then
  begin
    WV_SetSetting(FWebView, PWideChar(string(WEBVIEW_SETTING_BGCOLOR)),
      WebViewColorToArgb(ResolveBackgroundColor));
  end;

  ApplyPageTheme;
end;

procedure TWebView.ClearDeferredMessages;
begin
  if not Assigned(FDeferredMessages) then
  begin
    Exit;
  end;

  for var LPtr in FDeferredMessages do
  begin
    StrDispose(PWideChar(LPtr));
  end;

  FDeferredMessages.Clear;
end;

procedure TWebView.DrainQueuedMessages;
begin
  if not HandleAllocated then
  begin
    Exit;
  end;

  var LMsg: TMsg;

  while PeekMessage(LMsg, Handle, WM_WEBVIEW_MESSAGE, WM_WEBVIEW_MESSAGE, PM_REMOVE) do
  begin
    StrDispose(PWideChar(LMsg.LParam));
  end;

  { 주의: <b>준비 통보도 함께 비운다.</b> 이것을 남겨 두면 <c>WV_Destroy</c> 내부 메시지 펌프가
    그것을 디스패치해 <b>해체 중인</b> 컨트롤 위에서 <c>WMWebViewReady</c> 가 돈다 —
    바로 위 메시지 큐에 대해 이 함수가 막으려던 것과 <b>정확히 같은 사고</b>인데
    준비 통보에도 해당한다. LParam 이 0 이라 버릴 것은 없고 걷어내기만 하면 된다. }
  while PeekMessage(LMsg, Handle, WM_WEBVIEW_READY, WM_WEBVIEW_READY, PM_REMOVE) do
  begin
    { 버린다 — 웹뷰는 이미 놓였으므로 적용할 대상이 없다. }
  end;
end;

procedure TWebView.HarvestQueuedMessages;
begin
  if not HandleAllocated then
  begin
    Exit;
  end;

  var LMsg: TMsg;

  while PeekMessage(LMsg, Handle, WM_WEBVIEW_MESSAGE, WM_WEBVIEW_MESSAGE, PM_REMOVE) do
  begin
    var LPtr := PWideChar(LMsg.LParam);

    if LPtr <> nil then
    begin
      FParkedMessages.Add(string(LPtr));
      StrDispose(LPtr);
    end;
  end;

  while PeekMessage(LMsg, Handle, WM_WEBVIEW_READY, WM_WEBVIEW_READY, PM_REMOVE) do
  begin
    FReady := False;
  end;
end;

procedure TWebView.AddVirtualHost(const AHostName, AFolderPath: string);
begin
  if (AHostName = '') or (AFolderPath = '') then
  begin
    Exit;
  end;

  if FReady and (FWebView <> nil) then
  begin
    WV_AddVirtualHost(FWebView, PWideChar(AHostName), PWideChar(AFolderPath));

    Exit;
  end;

  // 아직 웹뷰가 없다 — 준비 콜백이 걸어 준다(필드 설명 참조).
  FPendingHosts.Values[AHostName] := AFolderPath;
end;

procedure TWebView.NavigateToString(const AHtml: string);
begin
  if (FWebView = nil) or not FReady then
  begin
    { 준비되면 <see cref="WMWebViewReady"/> 가 띄운다. 주의: 뒤에 온 지시가 이긴다 —
      보류 중이던 URL 을 지우지 않으면 준비된 순간 <b>둘 다</b> 탐색해 먼저 것이 깜빡인다. }
    FPendingHtml := AHtml;
    FHasPendingHtml := True;
    FPendingUrl := '';

    Exit;
  end;

  WV_NavigateToString(FWebView, PWideChar(AHtml));
end;

procedure TWebView.PostWebMessage(const AJson: string);
begin
  if (FWebView = nil) or not FReady then
  begin
    Exit;
  end;

  WV_PostWebMessage(FWebView, PWideChar(AJson));
end;

procedure TWebView.EnsureCreated;
begin
  HandleNeeded;
end;

procedure TWebView.CreateWnd;
begin
  inherited;

  if csDesigning in ComponentState then
  begin
    Exit;
  end;

  if FWebView <> nil then
  begin
    if FParked then
    begin
      FParked := False;
      WV_Reparent(FWebView, HostWindow);
      FHostPlace := Rect(0, 0, 0, 0);
      SyncHostWindow;

      // 떼어 낸 창처럼 DPI 가 다른 창으로 되붙었으면 웹뷰는 옛 배율로 그린다 — 새 창에 맞춘다.
      if (FParkedDpi <> 0) and (GetDpiForWindow(Handle) <> FParkedDpi) then
      begin
        SyncRasterizationScale;
      end;

      FParkedDpi := 0;

      if FReady then
      begin
        InstallHostDropTarget;
      end
      else
      if WV_IsReady(FWebView) <> 0 then
      begin
        // 보관 중에 준비가 끝났다 - 그때는 알릴 창이 없어 준비 콜백이 그냥 지나갔다(WV_ReadyCB).
        // WParam 1 - FReady 는 WMWebViewReady 가 세운다(그 사이 호출이 보류 경로로 가도록).
        PostMessage(Handle, WM_WEBVIEW_READY, 1, 0);
      end;

      for var LJson in FParkedMessages do
      begin
        // WMWebViewMessage 가 StrDispose 로 해제한다 - StrNew 와 짝이다.
        PostMessage(Handle, WM_WEBVIEW_MESSAGE, 0, LPARAM(StrNew(PWideChar(LJson))));
      end;

      FParkedMessages.Clear;
    end;

    Exit;
  end;

  { lumiwebview.dll 의 첫 호출 — delayed 로드. DLL 미배포/로드 실패 시 예외가 폼 생성까지
    전파되지 않도록 IsRuntimeInstalled 안에서 가드한다(그 안에서 False 로 돌아온다 —
    이 경우 webview 없이 D2D 플레이스홀더만 표시). }
  if not IsRuntimeInstalled then
  begin
    Exit;
  end;

  var LUDF := FUserDataFolder;

  if LUDF = '' then
  begin
    LUDF := WebViewDefaultUserDataFolder;
  end;

  var LColor := ResolveBackgroundColor;

  // 주의: 생성 <b>전에</b> 세운다 — 준비 콜백이 이 호출 안에서 불릴 수 있고, 그때
  //   FWebView 는 아직 비어 있다(WV_ReadyCB 의 설명 참조).
  FCreating := True;
  try
    // 주의: 색은 <b>인스턴스 인자</b>로 넘긴다 — 네이티브가 보관 창에서 낳아 색을 정한 뒤 이 창으로 옮긴다.
    //   숨겨서 낳는다 — 첫 문서가 칠해지기 전의 빈 흰 면이 보이지 않게 한다.
    FRevealPending := True;
    FHostPlace := Rect(0, 0, 0, 0);
    FHostShown := True;
    FWebView := WV_CreateAsync(HostWindow, 0, 0, ClientWidth, ClientHeight,
      PWideChar(LUDF), WebViewColorToArgb(LColor), WV_CREATE_START_HIDDEN, WV_ReadyCB, Self);
  finally
    FCreating := False;
  end;

  if FWebView <> nil then
  begin
    WV_SetNavigationCompletedCallback(FWebView, WV_NavCompletedCB, Self);
    WV_SetDocumentTitleChangedCallback(FWebView, WV_TitleCB, Self);
    WV_SetSourceChangedCallback(FWebView, WV_SourceCB, Self);
    WV_SetMoveFocusRequestedCallback(FWebView, WV_MoveFocusCB, Self);
    WV_SetMessageCallback(FWebView, WV_MessageCB, Self);
    // 주의: <c>OnAcceleratorKey</c> 가 비어 있어도 건다 — 콜백은 그때 0 을 돌려주어 지금까지와
    //   똑같이 동작하고, 이벤트를 <b>나중에</b>(런타임에) 붙여도 곧바로 살아난다.
    WV_SetAcceleratorKeyCallback(FWebView, WV_AccelKeyCB, Self);

    { 주의: <b>이벤트가 비어 있어도 건다.</b> 프로세스가 죽으면 네이티브 창이 사라지고 이
      컨트롤이 그리던 자리표만 남는데, 이 콜백이 없으면 <b>로그에도 아무것도 남지 않는다</b> —
      쓰는 사람에게는 「미리보기가 안 된다」로만 보인다. 콜백 안에서 먼저 로그를 남긴다. }
    WV_SetProcessFailedCallback(FWebView, WV_ProcessFailedCB, Self);

    { 주의: 셋 다 <b>이벤트가 비어 있어도 건다</b> — 기본 동작(권한 판정·SC 대화상자·편집 메뉴)이
      이 콜백 안에 있다. 권한 콜백은 핸들러가 없으면 네이티브 판정을 그대로 돌려준다. }
    WV_SetPermissionRequestedCallback(FWebView, WV_PermissionCB, Self);
    WV_SetScriptDialogCallback(FWebView, WV_ScriptDialogCB, Self);
    WV_SetContextMenuCallback(FWebView, WV_ContextMenuCB, Self);
    ApplyRequestHooks;

    { 주의: <b>생성 완료보다 먼저 넘긴다</b> — 네이티브가 들고 있다가 컨트롤러가 생기는 자리에서
      첫 탐색보다 먼저 건다. 준비 뒤에 넘기면 첫 문서는 이미 기본색으로 칠해진 뒤다. }
    ApplyPageTheme;

    { 주의: 기본값(허용)이 아닐 때만 부른다 — 창은 테마·부모 변경으로 <b>다시 만들어지므로</b>
      여기가 그 설정이 실제로 살아나는 자리다. }
    if not FAllowExternalDrop then
    begin
      WV_SetAllowExternalDrop(FWebView, 0);
    end;

    if FRevealPending then
    begin
      if not Assigned(FRevealTimer) then
      begin
        FRevealTimer := TTimer.Create(Self);
        FRevealTimer.OnTimer := RevealTimerTick;
      end;

      FRevealTimer.Interval := WV_REVEAL_TIMEOUT_MS;
      FRevealTimer.Enabled := True;
    end;
  end
  else
  begin
    // 만들지 못했으면 드러낼 것이 없다.
    FRevealPending := False;
  end;
end;

procedure TWebView.DestroyWnd;
begin
  { 주의: 부모가 바뀌는 것뿐이면 웹뷰를 부수지 않고 보관 창에 맡긴다. 여기서
    통째로 부수면 도킹 판을 띄우거나 되붙일 때마다 가상 호스트·아카이브·문서를 잃고 첫 칠 깜빡임이 난다.
    진짜 파괴(csDestroying)일 때만 놓는다. }
  if (FWebView <> nil) and not (csDestroying in ComponentState) then
  begin
    // 우리 드롭 대상이 없으면 건드리지 않는다 - 하위 창의 WebView2 자체 드롭 등록을 걷으면 되붙인 뒤 페이지 드롭이 죽는다.
    if Assigned(FDropTarget) then
    begin
      RemoveHostDropTarget;
    end;

    // 먼저 세운다 - 거두는 사이에 도착하는 콜백도 보관 경로로 간다.
    FParked := True;
    FParkedDpi := GetDpiForWindow(Handle);
    WV_Park(FWebView);
    HarvestQueuedMessages;
  end
  else
  begin
    // 주의: 큐 드레인은 ReleaseWebView 안, 콜백을 끊은 직후·WV_Destroy 전에 한다(그 설명 참조).
    //   여기서 먼저 하면 드레인과 콜백 차단 사이에 새 메시지가 낄 틈이 생긴다.
    ReleaseWebView;
  end;

  inherited;
end;

procedure TWebView.WMWebViewMessage(var AMessage: TMessage);
begin
  inherited;

  var LPtr := PWideChar(AMessage.LParam);

  if LPtr = nil then
  begin
    Exit;
  end;

  if FSyncScriptDepth > 0 then
  begin
    // 주의: ExecuteScriptSync 가 도는 동안 재진입했다(FSyncScriptDepth 설명 참조).
    //   다시 Post 하면 네이티브 펌프의 안쪽 루프가 곧바로 다시 꺼내 무한 루프가
    //   된다 — 큐 대신 FDeferredMessages 에 모아 뒀다가 그 호출이 끝난 뒤 처리한다.
    FDeferredMessages.Add(LPtr);

    Exit;
  end;

  var LJson: string := LPtr;
  StrDispose(LPtr);

  DoWebMessage(LJson);
end;

procedure TWebView.WMWebViewReady(var AMessage: TMessage);
begin
  inherited;

  if AMessage.WParam = 1 then
  begin
    FReady := True;
  end;

  // 주의: <b>해체 중이면 아무것도 하지 않는다.</b> 메시지가 도착한 시점에
  //   이 객체가 살아 있다고 믿으면 안 된다 — <c>WV_Destroy</c> 안에서 COM 이 메시지를
  //   펌핑하므로 <b>소멸자가 도는 중에</b> 이 자리로 재진입할 수 있다(같은 유닛의
  //   <c>ReleaseWebView</c> 주석이 그 재진입을 이미 기록하고 있다).
  //   주의: <b>막았다는 사실을 남긴다</b> — 이 경로는 재현이 어렵고(갤러리 전수 순회 한 번에
  //   많아야 한 번), 다음에 같은 자리에서 터지면 이 한 줄이 유일한 단서다.
  if csDestroying in ComponentState then
  begin
    TLog.Instance.Warn(SRes(@SWebViewReadyNotificationDiscardedDuringDispose), 'WebView');

    Exit;
  end;

  // 웹뷰 자체는 그 사이 놓였을 수 있다.
  if FWebView = nil then
  begin
    Exit;
  end;

  { 컨트롤러 준비 완료 — 현재 크기로 동기화(생성~준비 사이 리사이즈 대비) }
  SyncHostWindow;

  { 주의: 자식 창은 <b>지금</b>에야 있다 — 생성은 비동기라 CreateWnd 시점에는 아직 없다. }
  InstallHostDropTarget;

  { 줌 배율 적용 — 기본값(1.0) 이 아닌 경우에만 }
  if FZoomFactor <> 1.0 then
  begin
    WV_SetZoomFactor(FWebView, FZoomFactor);
  end;

  { 준비 전에 지정된 설정 적용 — 정한 것만 건드린다(FSettingsAssigned 의 설명 참조). }
  for var LSetting := Low(TWebViewSetting) to High(TWebViewSetting) do
  begin
    if LSetting in FSettingsAssigned then
    begin
      WV_SetSetting(FWebView, PWideChar(WEBVIEW_SETTING_NAMES[LSetting]),
        Ord(LSetting in FSettingsEnabled));
    end;
  end;

  { 생성 뒤 준비 전에 DefaultBackgroundColor 가 바뀌었으면 그 세터는 입힐 웹뷰가 없어
    넘어갔다 — 여기서 받아 준다(생성 때 넘긴 색과 같으면 같은 값을 한 번 더 넣을 뿐이다). }
  if FDefaultBackgroundColor <> clNone then
  begin
    WV_SetSetting(FWebView, PWideChar(string(WEBVIEW_SETTING_BGCOLOR)),
      WebViewColorToArgb(FDefaultBackgroundColor));
  end;

  { 주의: 가상 호스트를 <b>탐색보다 먼저</b> 건다 — 순서가 뒤집히면 <b>첫 페이지만</b>
    매핑 없이 열려, 그 페이지의 CSS·검색이 죽은 채로 보인다. 새로고침하면 멀쩡해지므로
    「가끔 그런다」로 보여 원인을 찾기 어렵다. }
  if Assigned(FPendingHosts) then
  begin
    for var I := 0 to FPendingHosts.Count - 1 do
    begin
      WV_AddVirtualHost(FWebView,
        PWideChar(FPendingHosts.Names[I]),
        PWideChar(FPendingHosts.ValueFromIndex[I]));
    end;

    FPendingHosts.Clear;
  end;

  { 준비 전에 보관해 둔 SetArchiveMemory 호출을 적용한다(FPendingHosts 와 같은 이유 —
    탐색보다 먼저 걸어야 첫 페이지부터 정상 서빙된다).
    주의: 빈 배열도 유효한 호출이다 — 「호출된 적이 있다」는 Length 가 아니라
    FHasPendingArchive 로 판단한다(그렇지 않으면 준비 전 빈 배열 호출이 조용히
    버려져, 준비 후 빈 배열 호출과 뜻이 달라진다). }
  if FHasPendingArchive then
  begin
    var LData: Pointer := nil;

    if Length(FPendingArchive) > 0 then
    begin
      LData := @FPendingArchive[0];
    end;

    WV_SetArchiveMemory(FWebView, LData, Length(FPendingArchive), PWideChar(FPendingArchivePassword));
    FPendingArchive := nil;
    FPendingArchivePassword := '';
    FHasPendingArchive := False;
  end;

  { 준비 전에 받은 글이 있으면 그것이 먼저다 — 마지막 지시가 그것이었다는 뜻이고,
    보류될 때 FPendingUrl 을 지웠으므로 둘이 함께 차 있는 일은 없다. }
  if FHasPendingHtml then
  begin
    var LHtml := FPendingHtml;
    FPendingHtml := '';
    FHasPendingHtml := False;
    WV_NavigateToString(FWebView, PWideChar(LHtml));
  end
  else
  { 대기 중인 URL 또는 마지막으로 설정한 URL 탐색 }
  if FPendingUrl <> '' then
  begin
    var LUrl := FPendingUrl;
    FPendingUrl := '';
    WV_Navigate(FWebView, PWideChar(LUrl));
  end
  else
  if FUrl <> '' then
  begin
    WV_Navigate(FWebView, PWideChar(FUrl));
  end;

  DoReady;
end;

function TWebView.GetWebViewRevealed: Boolean;
begin
  Result := (FWebView <> nil) and FReady and not FRevealPending;
end;

procedure TWebView.RevealTimerTick(ASender: TObject);
begin
  // 주의: 신호가 끝내 안 오는 페이지(스크립트 차단·오류)도 영영 숨어 있지는 않게 한다.
  TLog.Instance.Debug(SRes(@SWebViewRevealTimedOut), 'WebView');
  RevealWebView;
end;

procedure TWebView.RevealWebView;
begin
  if Assigned(FRevealTimer) then
  begin
    FRevealTimer.Enabled := False;
  end;

  if not FRevealPending then
  begin
    Exit;
  end;

  FRevealPending := False;

  if FWebView <> nil then
  begin
    // 숨겨진 탭 안에서 드러나면 보이게 하지 않는다 — 그릴 때 SyncHostWindow 가 보일 때 켠다.
    FHostShown := Showing and Visible;
    WV_SetVisible(FWebView, Ord(FHostShown));
  end;
end;

procedure TWebView.ReleaseWebView;
begin
  // 주의: <b>지우기 전에 먼저 끊는다.</b> <c>WV_Destroy</c> 안에서 COM 이 해제되며
  //   메시지가 펌핑되고, 그때 <b>대기 중이던 준비 콜백이 같은 스레드로 재진입</b>한다.
  //   「부르고 나서 nil 로 만들기」 순서면 그 콜백이 <c>FWebView</c> 를 아직
  //   유효한 값으로 보고 통과해, <b>해체 중인 컨텍스트</b>에 <c>WV_Navigate</c> 를
  //   걸어 AV 로 간다(명부 가드로도 막지 못한다).
  //   주의: 락으로는 막을 수 없다. 재진입은 <b>같은 스레드</b>에서 일어나므로 락이 그대로
  //   통과한다 — 순서를 바꾸는 것만이 처방이다.
  FParked := False;

  if Assigned(FParkedMessages) then
  begin
    FParkedMessages.Clear;
  end;

  { 드롭 대상을 먼저 거둔다 — 창이 사라진 뒤에 걷어내려 하면 짚을 창이 없다. }
  RemoveHostDropTarget;

  var LView := FWebView;

  FWebView := nil;
  FReady := False;
  FRevealPending := False;

  if Assigned(FRevealTimer) then
  begin
    FRevealTimer.Enabled := False;
  end;

  FCreating := False;
  FPendingUrl := '';
  FPendingHtml := '';
  FHasPendingHtml := False;

  if LView <> nil then
  begin
    // 주의: 순서가 3단계 전부다 — ①콜백을 먼저 끊어야 이 뒤로 새 메시지가 안 들어오고,
    //   ②그 다음 이미 큐에 쌓인 것을 비워야 ③WV_Destroy 내부 메시지 펌프가 그것을
    //   디스패치해 파괴 중 OnWebMessage 를 내는 사고를 막는다. 드레인을 먼저 하면
    //   그 사이 들어온 새 메시지가 새고, WV_Destroy 를 먼저 하면 큐에 남은 메시지가
    //   파괴 중에 디스패치된다 — 이 순서만 둘 다를 막는다.
    WV_SetMessageCallback(LView, nil, nil);
    // 주의: accel 콜백도 함께 끊는다. WV_Destroy 내부 펌프가 키 이벤트를 태우면 이 콜백이
    //   <b>해체 중인</b> 컨트롤 위에서 동기로 불린다 — WV_LiveSelf 가 막아 주기는 하지만
    //   (FWebView 는 이미 nil), 끊어 두면 그 경로 자체가 없어진다.
    WV_SetAcceleratorKeyCallback(LView, nil, nil);
    { 주의: 대화상자·메뉴는 네이티브가 메시지로 미뤄 두었다가 부른다 — 끊어 두면 파괴 뒤에 도착한
      것이 이 컨트롤을 찾지 않는다(네이티브는 콜백이 없으면 조용히 취소한다). }
    WV_SetPermissionRequestedCallback(LView, nil, nil);
    WV_SetScriptDialogCallback(LView, nil, nil);
    WV_SetContextMenuCallback(LView, nil, nil);

    if WV_ExtAvailable then
    begin
      WV_SetWebResourceRequestedCallback(LView, nil, nil);
      WV_SetWebResourceResponseReceivedCallback(LView, 0, nil, nil);
    end;

    DrainQueuedMessages;

    { 주의: <b>앱이 끝나는 중이면 빠른 해체로 바꾼다</b>. 정상 해제는 인스턴스마다 브라우저 프로세스와 IPC 왕복을 하는데,
      탭이 여럿이면 그것이 쌓여 창이 사라진 뒤로도 프로세스가 한참 남는다.
      주의: <b>한 번만 부르면 된다</b> — DLL 쪽은 전역 플래그다. 여러 번 불러도 무해하므로
      「처음인가」를 따로 세지 않는다. }
    if Application.Terminated then
    begin
      WV_BeginShutdown;
    end;

    WV_Destroy(LView);
  end
  else
  begin
    { 주의: 뷰가 없어도 드레인한다. 콜백 스레드가 WV_LiveSelf 를 통과한 직후 메인 스레드가
      위의 FWebView := nil 을 지나가는 좁은 경합에서, 그 Post 는 앞선 드레인 <b>뒤에</b>
      착지한다. 그러면 두 번째 ReleaseWebView(소멸자 경로)는 LView 가 nil 이라 드레인을
      통째로 건너뛰고, 그 힙 문자열은 큐가 버려질 때 샌다.
      큐가 비어 있으면 무비용이므로 조건 밖에서도 부른다. }
    DrainQueuedMessages;
  end;

  // ExecuteScriptSync 재진입 동안 모아 둔 것이 남아 있으면(정상 흐름이면 이미
  // 비어 있다) 여기서도 해제한다 — 드레인과 같은 이유.
  ClearDeferredMessages;
end;

function TWebView.DoAcceleratorKey(AKey: Word; AShift: TShiftState): Boolean;
begin
  // 주의: 핸들러가 없으면 False — 페이지가 그대로 먹는다(OnAcceleratorKey 의 근거 참조).
  Result := False;

  if Assigned(FOnAcceleratorKey) then
  begin
    FOnAcceleratorKey(Self, AKey, AShift, Result);
  end;
end;

function TWebView.DoContextMenu(const AInfo: TWebViewContextMenuInfo; AMenu: TPopupMenu): Boolean;
begin
  Result := False;

  if Assigned(FOnContextMenu) then
  begin
    FOnContextMenu(Self, AInfo, AMenu, Result);
  end;
end;

procedure TWebView.DoDocumentTitleChanged(const ATitle: string);
begin
  if Assigned(FOnDocumentTitleChanged) then
  begin
    FOnDocumentTitleChanged(Self, ATitle);
  end;
end;

procedure TWebView.DoNavigationCompleted(ASuccess: Boolean; AStatusCode: Integer);
begin
  // 실패한 탐색은 신호를 보낼 문서가 없다 — 기다리지 않고 드러낸다.
  if not ASuccess then
  begin
    RevealWebView;
  end;

  { 주의: <b>탐색이 끝날 때마다 다시 건다.</b> WebView2 는 렌더러 창을 <b>다시 만들기도</b> 하는데
    (탐색·프로세스 복구), 그러면 우리 등록이 조용히 사라진다 — 어제는 되던 드롭이 오늘은 안 되고
    오류도 로그도 남지 않는다. 이미 걸려 있으면 걷어내고 다시 걸므로 여러 번 불려도 안전하다. }
  InstallHostDropTarget;

  if Assigned(FOnNavigationCompleted) then
  begin
    FOnNavigationCompleted(Self, ASuccess, AStatusCode);
  end;
end;

procedure TWebView.DoPermissionRequested(const AUri: string; AKind: TWebViewPermissionKind;
  AUserInitiated: Boolean; var AState: TWebViewPermissionState);
begin
  if Assigned(FOnPermissionRequested) then
  begin
    FOnPermissionRequested(Self, AUri, AKind, AUserInitiated, AState);
  end;
end;

procedure TWebView.DoReady;
begin
  if Assigned(FOnReady) then
  begin
    FOnReady(Self);
  end;
end;

function TWebView.DoScriptDialog(AKind: TWebViewScriptDialogKind; const AUri, AMessage: string;
  var AText: string; var AAccept: Boolean): Boolean;
begin
  Result := False;

  if Assigned(FOnScriptDialog) then
  begin
    FOnScriptDialog(Self, AKind, AUri, AMessage, AText, AAccept, Result);
  end;
end;

procedure TWebView.DoSourceChanged(const AUri: string);
begin
  if Assigned(FOnSourceChanged) then
  begin
    FOnSourceChanged(Self, AUri);
  end;
end;

procedure TWebView.DoWebMessage(const AJson: string);
begin
  // 주의: 내부 신호는 앱에 넘기지 않는다 — 앱의 메시지 처리기가 모르는 JSON 을 받게 된다.
  //   ExecuteScriptSync 중에 미뤄 둔 메시지도 이 길로 나가므로 WMWebViewMessage 가 아니라 여기서 가른다.
  if AJson = WV_SHOWN_MESSAGE then
  begin
    RevealWebView;

    Exit;
  end;

  if Assigned(FOnWebMessage) then
  begin
    FOnWebMessage(Self, AJson);
  end;
end;

function TWebView.CanUseExtension(out AResult: TWebViewResult): Boolean;
begin
  Result := False;

  if FWebView = nil then
  begin
    AResult := wvrNotReady;

    Exit;
  end;

  if not WV_ExtAvailable then
  begin
    AResult := wvrNotSupported;

    Exit;
  end;

  AResult := wvrOk;
  Result := True;
end;

procedure TWebView.ApplyRequestHooks;
begin
  if (FWebView = nil) or not WV_ExtAvailable then
  begin
    Exit;
  end;

  { 주의: 요청 콜백은 이벤트가 비어 있어도 건다 — 필터가 없으면 네이티브가 아무것도 건네지 않고,
    이벤트를 나중에 붙여도 곧바로 산다. 응답 관찰은 모든 응답에 오므로 이벤트가 있을 때만 건다. }
  WV_SetWebResourceRequestedCallback(FWebView, WV_WebRequestCB, Self);

  for var I := 0 to FRequestFilters.Count - 1 do
  begin
    WV_AddRequestFilter(FWebView, PWideChar(FRequestFilters.ValueFromIndex[I]),
      StrToIntDef(FRequestFilters.Names[I], 0));
  end;

  if Assigned(FOnWebResourceResponseReceived) then
  begin
    WV_SetWebResourceResponseReceivedCallback(FWebView, FResponseStatusFilter, WV_WebResponseCB, Self);
  end;
end;

function TWebView.AddRequestFilter(const AUriPattern: string;
  AContext: TWebViewResourceContext): TWebViewResult;
begin
  if AUriPattern = '' then
  begin
    Exit(wvrInvalidArg);
  end;

  FRequestFilters.Add(IntToStr(Ord(AContext)) + '=' + AUriPattern);

  if FWebView = nil then
  begin
    Exit(wvrOk);
  end;

  if not WV_ExtAvailable then
  begin
    Exit(wvrNotSupported);
  end;

  Result := WV_ToResult(WV_AddRequestFilter(FWebView, PWideChar(AUriPattern), Ord(AContext)));
end;

function TWebView.RemoveRequestFilter(const AUriPattern: string;
  AContext: TWebViewResourceContext): TWebViewResult;
begin
  var LIndex := FRequestFilters.IndexOf(IntToStr(Ord(AContext)) + '=' + AUriPattern);

  if LIndex < 0 then
  begin
    Exit(wvrInvalidArg);
  end;

  FRequestFilters.Delete(LIndex);

  if FWebView = nil then
  begin
    Exit(wvrOk);
  end;

  if not WV_ExtAvailable then
  begin
    Exit(wvrNotSupported);
  end;

  Result := WV_ToResult(WV_RemoveRequestFilter(FWebView, PWideChar(AUriPattern), Ord(AContext)));
end;

procedure TWebView.SetOnWebResourceResponseReceived(const AValue: TWebViewResponseEvent);
begin
  FOnWebResourceResponseReceived := AValue;

  if (FWebView = nil) or not WV_ExtAvailable then
  begin
    Exit;
  end;

  if Assigned(AValue) then
  begin
    WV_SetWebResourceResponseReceivedCallback(FWebView, FResponseStatusFilter, WV_WebResponseCB, Self);
  end
  else
  begin
    WV_SetWebResourceResponseReceivedCallback(FWebView, 0, nil, nil);
  end;
end;

procedure TWebView.SetResponseStatusFilter(AValue: Integer);
begin
  if FResponseStatusFilter = AValue then
  begin
    Exit;
  end;

  FResponseStatusFilter := AValue;

  if Assigned(FOnWebResourceResponseReceived) and (FWebView <> nil) and WV_ExtAvailable then
  begin
    WV_SetWebResourceResponseReceivedCallback(FWebView, FResponseStatusFilter, WV_WebResponseCB, Self);
  end;
end;

function TWebView.NavigateWithRequest(const AUrl, AMethod, AHeaders: string;
  const ABody: TBytes): TWebViewResult;
begin
  if not CanUseExtension(Result) then
  begin
    Exit;
  end;

  Result := WV_ToResult(WV_NavigateWithRequest(FWebView, PWideChar(AUrl), PWideChar(AMethod),
    PWideChar(AHeaders), WV_BytesPtr(ABody), Length(ABody)));
end;

function TWebView.AddCookie(const AName, AValue, ADomain, APath: string; AHttpOnly: Boolean;
  ASecure: Boolean; AExpiresUnix: Double): TWebViewResult;
begin
  if not CanUseExtension(Result) then
  begin
    Exit;
  end;

  Result := WV_ToResult(WV_AddCookie(FWebView, PWideChar(AName), PWideChar(AValue), PWideChar(ADomain),
    PWideChar(APath), Ord(AHttpOnly), Ord(ASecure), AExpiresUnix));
end;

function TWebView.DeleteCookies(const AName, ADomain, APath: string): TWebViewResult;
begin
  if not CanUseExtension(Result) then
  begin
    Exit;
  end;

  Result := WV_ToResult(WV_DeleteCookies(FWebView, PWideChar(AName), PWideChar(ADomain), PWideChar(APath)));
end;

function TWebView.DeleteAllCookies: TWebViewResult;
begin
  if not CanUseExtension(Result) then
  begin
    Exit;
  end;

  Result := WV_ToResult(WV_DeleteAllCookies(FWebView));
end;

function TWebView.DeleteCookiesForUri(const AUri: string; const AOnDone: TWebViewIntProc): TWebViewResult;
begin
  if not CanUseExtension(Result) then
  begin
    Exit;
  end;

  var LReply := TWVAsyncReply.Create(Self, AOnDone, nil);
  Result := WV_ToResult(WV_DeleteCookiesForUri(FWebView, PWideChar(AUri), WV_AsyncResultCB, LReply));

  // 주의: 보내지 못했으면 네이티브가 답하지 않는다 — 여기서 놓는다.
  if Result <> wvrOk then
  begin
    LReply.Free;
  end;
end;

function TWebView.GetCookies(const AUri: string; const AOnDone: TWebViewCookiesProc): TWebViewResult;
begin
  if not Assigned(AOnDone) then
  begin
    Exit(wvrInvalidArg);
  end;

  if not CanUseExtension(Result) then
  begin
    Exit;
  end;

  var LReply := TWVAsyncReply.Create(Self, nil, AOnDone);
  Result := WV_ToResult(WV_GetCookies(FWebView, PWideChar(AUri), WV_AsyncCookiesCB, LReply));

  if Result <> wvrOk then
  begin
    LReply.Free;
  end;
end;

function TWebView.ClearBrowsingData(AKinds: TWebViewBrowsingDataKinds; const AOnDone: TWebViewIntProc;
  AStartUnix: Double; AEndUnix: Double): TWebViewResult;
begin
  if not CanUseExtension(Result) then
  begin
    Exit;
  end;

  var LBits := 0;

  for var LKind := Low(TWebViewBrowsingDataKind) to High(TWebViewBrowsingDataKind) do
  begin
    if LKind in AKinds then
    begin
      LBits := LBits or (1 shl Ord(LKind));
    end;
  end;

  var LReply := TWVAsyncReply.Create(Self, AOnDone, nil);
  Result := WV_ToResult(WV_ClearBrowsingData(FWebView, LBits, AStartUnix, AEndUnix, WV_AsyncResultCB, LReply));

  if Result <> wvrOk then
  begin
    LReply.Free;
  end;
end;

function TWebView.GetRasterizationScale(out AScale: Double): TWebViewResult;
begin
  AScale := 0;

  if not CanUseExtension(Result) then
  begin
    Exit;
  end;

  Result := WV_ToResult(WV_GetRasterizationScale(FWebView, AScale));
end;

function TWebView.SetRasterizationScale(AScale: Double): TWebViewResult;
begin
  if not CanUseExtension(Result) then
  begin
    Exit;
  end;

  Result := WV_ToResult(WV_SetRasterizationScale(FWebView, AScale));
end;

function TWebView.SetDetectMonitorScaleChanges(ADetect: Boolean): TWebViewResult;
begin
  if not CanUseExtension(Result) then
  begin
    Exit;
  end;

  Result := WV_ToResult(WV_SetShouldDetectMonitorScaleChanges(FWebView, Ord(ADetect)));
end;

function TWebView.SyncRasterizationScale: TWebViewResult;
begin
  if not CanUseExtension(Result) then
  begin
    Exit;
  end;

  Result := WV_ToResult(WV_SyncRasterizationScale(FWebView));
end;

function TWebView.TrySuspend(const AOnDone: TWebViewIntProc): TWebViewResult;
begin
  if not CanUseExtension(Result) then
  begin
    Exit;
  end;

  var LReply := TWVAsyncReply.Create(Self, AOnDone, nil);
  Result := WV_ToResult(WV_TrySuspend(FWebView, WV_AsyncResultCB, LReply));

  if Result <> wvrOk then
  begin
    LReply.Free;
  end;
end;

function TWebView.Resume: TWebViewResult;
begin
  if not CanUseExtension(Result) then
  begin
    Exit;
  end;

  Result := WV_ToResult(WV_Resume(FWebView));
end;

function TWebView.SetMemoryUsageTargetLevel(ALevel: TWebViewMemoryLevel): TWebViewResult;
begin
  if not CanUseExtension(Result) then
  begin
    Exit;
  end;

  Result := WV_ToResult(WV_SetMemoryUsageTargetLevel(FWebView, Ord(ALevel)));
end;

function TWebView.GetURL: string;
begin
  Result := FUrl;
end;

function TWebView.CanGoBack: Boolean;
begin
  if (FWebView <> nil) and FReady then
  begin
    Result := WV_CanGoBack(FWebView) <> 0;
  end
  else
  begin
    Result := False;
  end;
end;

function TWebView.CanGoForward: Boolean;
begin
  if (FWebView <> nil) and FReady then
  begin
    Result := WV_CanGoForward(FWebView) <> 0;
  end
  else
  begin
    Result := False;
  end;
end;

procedure TWebView.ExecuteScript(const AScript: string);
begin
  if (FWebView <> nil) and FReady then
  begin
    WV_ExecuteScript(FWebView, PWideChar(AScript));
  end;
end;

function TWebView.PrintToPdf(const AFileName: string; ALandscape: Boolean;
  AScale: Double): Boolean;
begin
  Result := False;

  if (FWebView = nil) or not FReady then
  begin
    Exit;
  end;

  { 주의: IfThen 을 쓰지 않는다 — System.Utils 의 동명 레코드가 RTL 함수를 가려 타입 캐스트로 파싱될
    수 있다(전역 지침의 함정). 분기가 한 줄이라 if 문이 더 짧기도 하다. }
  var LOrientation := 0;

  if ALandscape then
  begin
    LOrientation := 1;
  end;

  { 마지막 인자 0 = 머리글·쪽번호 없음(선언부 설명 참조). }
  Result := WV_PrintToPdf(FWebView, PWideChar(AFileName), LOrientation, AScale, 0) = 1;
end;

{ 네이티브가 부르는 완료 콜백. 주의: 명부부터 본다 — 통과하기 전에는 AUserData 를 역참조하지 않는다.
  주의: 굽는 데 몇 초가 걸리고 그 사이 창이 닫힐 수 있다. 네이티브 쪽에도 생존 표식이 있지만
    <b>양쪽에 둔다</b>: 한쪽만 두면 반대 방향 경합이 남는다. }
procedure WV_PrintDoneCB(ASuccess: Integer; AUserData: Pointer); stdcall;
begin
  if not WV_IsLive(AUserData) then
  begin
    Exit;
  end;

  var LSelf := TWebView(AUserData);

  if csDestroying in LSelf.ComponentState then
  begin
    Exit;
  end;

  if Assigned(LSelf.FOnPrintDone) then
  begin
    LSelf.FOnPrintDone(LSelf, ASuccess = 1);
  end;
end;

{ 델파이 레코드를 네이티브 레코드로 옮긴다. 주의: 문자열은 <b>부르는 쪽의 지역 변수</b>에 잡아
  두어야 한다 — <c>PWideChar</c> 만 넘기면 임시 문자열이 호출 전에 사라질 수 있다.
  그래서 out 인자로 함께 돌려준다. }
procedure FillPrintSettings(const ASrc: TWebViewPrintSettings; out ADst: TWVPrintSettings;
  out AHeader, AFooter, APrinter: string);
begin
  AHeader := ASrc.HeaderTitle;
  AFooter := ASrc.FooterUri;
  APrinter := ASrc.PrinterName;

  ADst := Default(TWVPrintSettings);
  ADst.StructSize := SizeOf(TWVPrintSettings);
  ADst.ScaleFactor := ASrc.Scale;
  ADst.PageWidth := ASrc.PageWidth;
  ADst.PageHeight := ASrc.PageHeight;
  ADst.MarginTop := ASrc.MarginTop;
  ADst.MarginBottom := ASrc.MarginBottom;
  ADst.MarginLeft := ASrc.MarginLeft;
  ADst.MarginRight := ASrc.MarginRight;

  if ASrc.Landscape then
  begin
    ADst.Orientation := 1;
  end;

  if ASrc.PrintBackgrounds then
  begin
    ADst.PrintBackgrounds := 1;
  end;

  if ASrc.HeaderAndFooter then
  begin
    ADst.HeaderAndFooter := 1;
  end;

  if AHeader <> '' then
  begin
    ADst.HeaderTitle := PWideChar(AHeader);
  end;

  if AFooter <> '' then
  begin
    ADst.FooterUri := PWideChar(AFooter);
  end;

  if APrinter <> '' then
  begin
    ADst.PrinterName := PWideChar(APrinter);
  end;
end;

class function TWebViewPrintSettings.Default: TWebViewPrintSettings;
begin
  Result := System.Default(TWebViewPrintSettings);
  Result.Scale := 1.0;

  { 주의: <b>배경은 켜고 시작한다</b> — 끄면 코드 블록 바탕색과 표 머리글 음영이 통째로 사라지고,
    그것이 「인쇄가 무너진다」로 겪히는 가장 흔한 모습이다. }
  Result.PrintBackgrounds := True;

  { 주의: 여백은 <b>-1 이 「정하지 않음」</b>이다 — 0 은 「여백 없음」이라는 뜻이 있는 값이다. }
  Result.MarginTop := -1;
  Result.MarginBottom := -1;
  Result.MarginLeft := -1;
  Result.MarginRight := -1;
end;

function TWebView.PrintToPdfAsync(const AFileName: string;
  const ASettings: TWebViewPrintSettings): Boolean;
begin
  Result := False;

  if (FWebView = nil) or not FReady then
  begin
    Exit;
  end;

  var LNative: TWVPrintSettings;
  var LHeader: string;
  var LFooter: string;
  var LPrinter: string;

  FillPrintSettings(ASettings, LNative, LHeader, LFooter, LPrinter);

  Result := WV_PrintToPdfEx(FWebView, PWideChar(AFileName), @LNative,
    WV_PrintDoneCB, Pointer(Self)) = 1;
end;

function TWebView.Print(const ASettings: TWebViewPrintSettings;
  AShowDialog: Boolean): Boolean;
begin
  Result := False;

  if (FWebView = nil) or not FReady then
  begin
    Exit;
  end;

  var LNative: TWVPrintSettings;
  var LHeader: string;
  var LFooter: string;
  var LPrinter: string;

  FillPrintSettings(ASettings, LNative, LHeader, LFooter, LPrinter);

  var LDialog := 0;

  if AShowDialog then
  begin
    LDialog := 1;
  end;

  Result := WV_Print(FWebView, @LNative, LDialog, WV_PrintDoneCB, Pointer(Self)) = 1;
end;

function TWebView.ExecuteScriptSync(const AScript: string; out AResult: string;
  ATimeoutMs: Cardinal): Boolean;
const
  // 짧은 조회 전용 — 본문처럼 긴 값은 이 길이에서 잘린다(XML doc 참조).
  RESULT_BUF_LEN = 4096;
begin
  AResult := '';

  if (FWebView = nil) or not FReady then
  begin
    Exit(False);
  end;

  var LBuf: string;
  SetLength(LBuf, RESULT_BUF_LEN);

  var LNeeded: Integer;

  // 주의: 대기 중 재진입하는 메시지를 뒤로 미룬다(FSyncScriptDepth 설명 참조). 카운터라
  //   중첩 호출(대기 중 다른 콜백이 ExecuteScriptSync 를 다시 부르는 경우)에도 안전하다.
  Inc(FSyncScriptDepth);
  try
    LNeeded := WV_ExecuteScriptSync(FWebView, PWideChar(AScript), PWideChar(LBuf),
      RESULT_BUF_LEN, ATimeoutMs);
  finally
    Dec(FSyncScriptDepth);
  end;

  if LNeeded > 0 then
  begin
    AResult := PWideChar(LBuf);
  end;

  // 주의: 네이티브는 타임아웃과 「정상적인 빈 결과」를 구분해 주지 않는다 — 둘 다 길이 0 이다
  //   (호출자가 JSON.stringify 로 감싸면 빈 문자열도 최소 "" 두 글자가 와 0 이 되지 않는다).
  // 주의: 버퍼(RESULT_BUF_LEN)를 넘쳐 잘렸으면 — AResult 는 채워도 — 성공으로 보지 않는다.
  // 주의: 동기 대기 중 폼이 파괴되면(펌프가 WM_CLOSE 를 태울 때) WV_Destroy 가 이 호출
  //   스택 아래에서 컨텍스트를 지울 수 있다 — 이 가드는 OnWebMessage 재진입만 막을
  //   뿐, 그 근본 위험은 남는다(기존 위험. 이 함수만으로는 못 없앤다).
  Result := (LNeeded > 0) and (LNeeded < RESULT_BUF_LEN);

  { 주의: 가장 바깥 호출이 끝났을 때만 미뤄 둔 메시지를 흘려보낸다 — 중첩 호출 중간에 내보내면
    안쪽 호출이 아직 대기 중인데 OnWebMessage 가 먼저 나가게 된다.
    주의: <b>목록을 지역 배열로 스냅샷하고 필드를 먼저 비운다.</b> DoWebMessage 는 사용자
    핸들러를 그대로 부르는데, 그 핸들러가 이 컨트롤이나 폼을 해제하면 <b>다음 반복의 루프
    조건 FDeferredMessages.Count 자체가 해제된 객체 접근</b>이 된다. 스냅샷을 돌면 루프가
    Self 를 한 번도 만지지 않는다.
    주의: 그리고 이 블록이 함수의 <b>맨 끝</b>이어야 한다 — 뒤에 Self 를 읽는 코드가 남아 있으면
    같은 이유로 해제된 객체를 만진다. Result 계산을 위로 올린 것이 그래서다.
    주의: 예외로 빠져나가면 미뤄 둔 것이 여기서 나가지 못한다(새지는 않는다 —
    ClearDeferredMessages 가 회수한다). finally 로 감싸지 않는 것은 의도다: 예외 되감기
    도중에 사용자 이벤트를 내는 것이 더 나쁘다. }
  if FSyncScriptDepth = 0 then
  begin
    var LPending := FDeferredMessages.ToArray;
    FDeferredMessages.Clear;

    for var LPtr in LPending do
    begin
      var LRaw := PWideChar(LPtr);
      var LJson: string := LRaw;
      StrDispose(LRaw);

      DoWebMessage(LJson);
    end;
  end;
end;

procedure TWebView.GoBack;
begin
  if (FWebView <> nil) and FReady then
  begin
    WV_GoBack(FWebView);
  end;
end;

procedure TWebView.GoForward;
begin
  if (FWebView <> nil) and FReady then
  begin
    WV_GoForward(FWebView);
  end;
end;

class function TWebView.IsRuntimeInstalled: Boolean;
begin
  try
    // 주의: 판 번호가 다른 DLL 은 「없는 것」과 같이 다룬다 — 인자가 바뀐 생성 함수를 부르면 스택이 틀어진다.
    Result := (WV_IsRuntimeInstalled <> 0) and WV_CheckAbi;
  except
    // lumiwebview.dll 미배포 시 delayed 로드가 예외를 던진다 — "설치 여부를 묻는"
    // 메서드이므로 그 예외 자체가 곧 "미설치"라는 답이다. 삼키지 않으면 정상적인
    // 미설치 상황에서 이 조회를 부른 앱이 죽는다(CreateWnd 의 같은 가드와 이유가 같다).
    Result := False;
  end;
end;

class procedure TWebView.PreInitialize(const AUserDataFolder: string);
begin
  var LFolder := AUserDataFolder;

  if LFolder = '' then
  begin
    // 주의: 네이티브의 빈 값 기본(<dll>\cache)에 맡기지 않는다 — 컨트롤의 기본과 갈리면
    //   PreInitialize 를 부른 것만으로 데이터 폴더가 옮겨간다(그 함수의 설명 참조).
    LFolder := WebViewDefaultUserDataFolder;
  end;

  try
    WV_PreInitialize(PWideChar(LFolder));
  except
    // lumiwebview.dll 미배포 시 delayed 로드가 예외를 던진다. 사전 초기화는 <b>속도</b>를
    // 위한 것일 뿐이므로 실패해도 앱은 그대로 떠야 한다 — 못 만들었으면
    // 첫 웹뷰가 만들 뿐이다(IsRuntimeInstalled 와 같은 이유).
    Exit;
  end;
end;

class procedure TWebView.Prewarm(ACount: Integer; const AUserDataFolder: string);
begin
  var LFolder := AUserDataFolder;

  if LFolder = '' then
  begin
    // PreInitialize 와 같은 이유 — 폴더가 갈리면 데이터가 옮겨간 것처럼 보인다.
    LFolder := WebViewDefaultUserDataFolder;
  end;

  try
    WV_Prewarm(ACount, PWideChar(LFolder));
  except
    // DLL 미배포. 예열은 속도를 위한 것일 뿐이라 실패해도 앱은 그대로 뜬다.
    Exit;
  end;
end;

class function TWebView.SetWebSecurityEnabled(AEnabled: Boolean): Boolean;
begin
  try
    Result := WV_SetWebSecurityEnabled(Ord(AEnabled)) <> 0;
  except
    on E: Exception do
    begin
      // DLL 이 없거나 이 export 가 없는 옛 DLL 이다 — 웹뷰 자체가 못 뜨거나 옛 동작(끔)으로 뜬다.
      TLog.Instance.Warn(SRes(@SWebViewCrossOriginSettingFailedFormat, [E.ClassName, E.Message]), 'WebView');
      Result := False;
    end;
  end;
end;

procedure TWebView.SetSetting(ASetting: TWebViewSetting; AEnabled: Boolean);
begin
  Include(FSettingsAssigned, ASetting);

  if AEnabled then
  begin
    Include(FSettingsEnabled, ASetting);
  end
  else
  begin
    Exclude(FSettingsEnabled, ASetting);
  end;

  // 준비 전이면 보관만 한다 — WMWebViewReady 가 한꺼번에 적용한다.
  if FReady and (FWebView <> nil) then
  begin
    WV_SetSetting(FWebView, PWideChar(WEBVIEW_SETTING_NAMES[ASetting]), Ord(AEnabled));
  end;
end;

procedure TWebView.SetDefaultBackgroundColor(const AValue: TColor);
begin
  if FDefaultBackgroundColor = AValue then
  begin
    Exit;
  end;

  FDefaultBackgroundColor := AValue;

  // clNone 으로 되돌리는 것은 「테마색을 따르겠다」는 뜻이다 — 이미 만들어진 컨트롤러에는
  // 다음 테마 전환(ThemeChanged) 또는 다음 생성부터 적용된다.
  if FReady and (FWebView <> nil) and (FDefaultBackgroundColor <> clNone) then
  begin
    WV_SetSetting(FWebView, PWideChar(string(WEBVIEW_SETTING_BGCOLOR)),
      WebViewColorToArgb(FDefaultBackgroundColor));
  end;
end;

procedure TWebView.Navigate(const AUrl: string);
begin
  FUrl := AUrl;

  if FReady and (FWebView <> nil) then
  begin
    WV_Navigate(FWebView, PWideChar(AUrl));
  end
  else
  begin
    FPendingUrl := AUrl;

    { 뒤에 온 지시가 이긴다(NavigateToString 과 짝). }
    FPendingHtml := '';
    FHasPendingHtml := False;
  end;
end;

procedure TWebView.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 폼이 그린 뒤에 네이티브 웹뷰가 따라온다 — 자리가 바뀌는 모든 변경은 그림을 부른다. }
  SyncHostWindow;

  { 둥근 모서리 바깥을 부모색으로 먼저 덮는다 — 안 덮으면 네 귀퉁이에 직전 내용이 남는다
    (스타일이 Radius 를 주지 않으면 각진 사각이라 아무 일도 없다). }
  D2D.Clear(ParentBgColor);

  var LStyle := ResolvedStyle(ssNormal);
  // 주의: 자리표와 웹뷰 배경이 같은 색이어야 숨겨서 낳은 웹뷰가 드러나는 순간 색이 바뀌지 않는다.
  StyleFillBox(ClientRect, LStyle, ResolveBackgroundColor);

  { 주의: <b>이름표는 <u>디자이너에서만</u> 그린다.</b> 이 그림은 폼 디자이너에서
    「여기가 웹뷰 자리」를 알리려는 것이다. 런타임에 그리면 평소에는 WebView2 의 자식 창이
    그 위를 덮어 보이지 않다가,
    <b>웹뷰가 태어나지 못한 바로 그때</b> — 사용자가 무엇이 잘못됐는지 가장 알고 싶은
    그때 — 흰 판 가운데에 <c>TWebView</c> 와 내부 주소로 드러난다.

    주의: 클래스 이름은 사용자의 말이 아니고, 내부 주소는
      보여 줄 것이 아니다. 게다가 「오류」라는 말이 없어 <b>고장인지조차 알 수 없다</b>.

    주의: 런타임에는 <b>바탕만</b> 칠한다 — 무엇을 대신 보여 줄지는 <b>얹어 쓰는 쪽</b>이
      안다(마크다운 뷰어는 덮개에 우리 오류 화면을 세운다). 컨트롤이 제 사정을 글로
      적어 내면 앱마다 다른 말을 해야 할 자리를 컴포넌트가 가로채는 셈이다. }
  if csDesigning in ComponentState then
  begin
    D2D.SetFont(Font.Name, Font.Size);

    var LCR := ClientRect;

    if FUrl <> '' then
    begin
      var LMid := LCR.CenterPoint.Y;
      D2D.DrawTextRect(Rect(LCR.Left, LCR.Top, LCR.Right, LMid),
        'TWebView', taCenter, Theme('text.secondary'));
      D2D.DrawTextRect(Rect(LCR.Left, LMid, LCR.Right, LCR.Bottom),
        FUrl, taCenter, Theme('text.secondary'));
    end
    else
    begin
      D2D.DrawTextRect(LCR, 'TWebView', taCenter, Theme('text.secondary'));
    end;
  end;

  if FShowBorder then
  begin
    StyleDrawBorder(ClientRect, LStyle, Theme('border'));
  end;
end;

procedure TWebView.SetPageColorScheme(AValue: TWebViewColorScheme);
begin
  if FPageColorScheme = AValue then
  begin
    Exit;
  end;

  FPageColorScheme := AValue;
  ApplyPageTheme;
end;

procedure TWebView.SetPageTheme(AValue: Boolean);
begin
  if FPageTheme = AValue then
  begin
    Exit;
  end;

  FPageTheme := AValue;
  ApplyPageTheme;
end;

procedure TWebView.SetPageThemeCss(const AValue: string);
begin
  if SameStr(FPageThemeCss, AValue) then
  begin
    Exit;
  end;

  FPageThemeCss := AValue;
  ApplyPageTheme;
end;

procedure TWebView.SetPageThemeScript(const AValue: string);
begin
  if SameStr(FPageThemeScript, AValue) then
  begin
    Exit;
  end;

  FPageThemeScript := AValue;
  ApplyPageTheme;
end;

procedure TWebView.SetShowBorder(AValue: Boolean);
begin
  if FShowBorder = AValue then
  begin
    Exit;
  end;

  FShowBorder := AValue;
  Invalidate;
end;

procedure TWebView.Reload;
begin
  if (FWebView <> nil) and FReady then
  begin
    WV_Reload(FWebView);
  end;
end;

procedure TWebView.SetArchiveMemory(const AData: TBytes; const APassword: string);
begin
  if FReady and (FWebView <> nil) then
  begin
    var LData: Pointer := nil;

    if Length(AData) > 0 then
    begin
      LData := @AData[0];
    end;

    WV_SetArchiveMemory(FWebView, LData, Length(AData), PWideChar(APassword));

    Exit;
  end;

  // 아직 웹뷰가 없다 — 준비 콜백이 적용해 준다(AddVirtualHost/FPendingHosts 와 같은 이유).
  // 주의: 빈 배열([])도 유효한 호출이다 — 준비된 뒤 아카이브를 해제하라는 뜻이므로 그대로 둔다.
  FPendingArchive := AData;
  FPendingArchivePassword := APassword;
  FHasPendingArchive := True;
end;

procedure TWebView.Resize;
begin
  inherited;

  SyncHostWindow;
end;

function TWebView.HostWindow: HWND;
begin
  var LWindow := WindowControl;

  if Assigned(LWindow) then
  begin
    Result := LWindow.Handle;
  end
  else
  begin
    Result := Handle;
  end;
end;

{ 주의: 숨겨진 컨트롤은 그려지지도 크기가 바뀌지도 않는다 — 여기서 맞추지 않으면 탭이 닫힌 뒤에도 네이티브 창이
  남아 다른 탭을 덮는다. }
procedure TWebView.ShowingChanged;
begin
  inherited;
  SyncHostWindow;
end;

procedure TWebView.SyncHostWindow;
begin
  if (FWebView = nil) or (csDesigning in ComponentState) then
  begin
    Exit;
  end;

  var LHost := HostWindow;
  var LShown := Showing and Visible;

  if LShown and (LHost <> 0) then
  begin
    var LOrigin := ClientToScreen(Point(0, 0));
    var LCorner := ClientToScreen(Point(ClientWidth, ClientHeight));

    Winapi.Windows.ScreenToClient(LHost, LOrigin);
    Winapi.Windows.ScreenToClient(LHost, LCorner);

    var LPlace := Rect(LOrigin.X, LOrigin.Y, LCorner.X, LCorner.Y);

    if not EqualRect(LPlace, FHostPlace) then
    begin
      FHostPlace := LPlace;
      WV_Resize(FWebView, LPlace.Left, LPlace.Top, Max(1, LPlace.Right - LPlace.Left),
        Max(1, LPlace.Bottom - LPlace.Top));
    end;
  end;

  // 숨겨서 낳기가 끝나기 전에는 보임을 건드리지 않는다 — 드러내는 일은 RevealWebView 몫이다.
  if (LShown <> FHostShown) and not FRevealPending then
  begin
    FHostShown := LShown;
    WV_SetVisible(FWebView, Ord(LShown));
  end;
end;

procedure TWebView.SetURL(const AValue: string);
begin
  if FUrl = AValue then
  begin
    Exit;
  end;

  Navigate(AValue);
end;

procedure TWebView.SetUserDataFolder(const AValue: string);
begin
  FUserDataFolder := AValue;
end;

{ 창 하나와 그 자손 전부에 같은 일을 한다 — WebView2 는 자식 창을 여러 겹 만들고,
  OLE 는 <b>커서 아래 가장 깊은 창</b>의 대상을 찾으므로 한 겹만 걸면 빗나간다. }
procedure ForEachDescendant(AParent: HWND; const AProc: TProc<HWND>);
begin
  var LChild := GetWindow(AParent, GW_CHILD);

  while LChild <> 0 do
  begin
    AProc(LChild);
    ForEachDescendant(LChild, AProc);

    LChild := GetWindow(LChild, GW_HWNDNEXT);
  end;
end;

procedure TWebView.ForEachNativeWindow(const AProc: TProc<HWND>);
begin
  var LHost := HostWindow;

  if (LHost = 0) or EqualRect(FHostPlace, Rect(0, 0, 0, 0)) then
  begin
    Exit;
  end;

  // 폼 창의 직계 자식 중 우리 자리에 놓인 것이 이 웹뷰의 최상위 창이다(같은 폼의 다른 웹뷰와 가른다).
  var LChild := GetWindow(LHost, GW_CHILD);

  while LChild <> 0 do
  begin
    var LRect: TRect;

    GetWindowRect(LChild, LRect);
    Winapi.Windows.ScreenToClient(LHost, LRect.TopLeft);
    Winapi.Windows.ScreenToClient(LHost, LRect.BottomRight);

    if EqualRect(LRect, FHostPlace) then
    begin
      AProc(LChild);
      ForEachDescendant(LChild, AProc);
    end;

    LChild := GetWindow(LChild, GW_HWNDNEXT);
  end;
end;

procedure TWebView.InstallHostDropTarget;
begin
  if not FAcceptHostFileDrop or not HandleAllocated then
  begin
    Exit;
  end;

  { 주의: <c>RegisterDragDrop</c> 은 <b>OLE</b> 초기화를 요구한다(CoInitialize 만으로는 부족하다).
    이미 되어 있으면 S_FALSE 를 주고 아무 일도 하지 않으므로 그냥 부른다. }
  OleInitialize(nil);

  if not Assigned(FDropTarget) then
  begin
    FDropTarget := TWebViewDropTarget.Create(Self);
  end;

  var LTarget := FDropTarget as IDropTarget;

  ForEachNativeWindow(
    procedure(AWnd: HWND)
    begin
      { 이미 걸려 있던 것(WebView2 의 것이든 우리 것이든)을 걷어내고 다시 건다 —
        RegisterDragDrop 은 이미 등록된 창에 DRAGDROP_E_ALREADYREGISTERED 를 준다. }
      RevokeDragDrop(AWnd);
      RegisterDragDrop(AWnd, LTarget);
    end);
end;

procedure TWebView.RemoveHostDropTarget;
begin
  if HandleAllocated then
  begin
    ForEachNativeWindow(
      procedure(AWnd: HWND)
      begin
        RevokeDragDrop(AWnd);
      end);
  end;

  { 주의: 참조를 놓기 전에 소유자 고리를 끊는다 — OLE 가 아직 붙들고 있을 수 있고,
    그때 이 컨트롤은 이미 사라졌을 수 있다. }
  if Assigned(FDropTarget) then
  begin
    TWebViewDropTarget(FDropTarget as TObject).Detach;
    FDropTarget := nil;
  end;
end;

procedure TWebView.DoExternalFileDrop(const AFiles: TArray<string>);
begin
  if Assigned(FOnExternalFileDrop) then
  begin
    FOnExternalFileDrop(Self, AFiles);
  end;
end;

procedure TWebView.SetAcceptHostFileDrop(AValue: Boolean);
begin
  if FAcceptHostFileDrop = AValue then
  begin
    Exit;
  end;

  FAcceptHostFileDrop := AValue;

  if AValue then
  begin
    InstallHostDropTarget;
  end
  else
  begin
    RemoveHostDropTarget;
  end;
end;

procedure TWebView.SetAllowExternalDrop(AValue: Boolean);begin
  if FAllowExternalDrop = AValue then
  begin
    Exit;
  end;

  FAllowExternalDrop := AValue;

  { 웹뷰가 아직 없으면 값만 들고 있는다 — CreateWnd 가 만들어질 때 다시 입힌다. }
  if FWebView <> nil then
  begin
    WV_SetAllowExternalDrop(FWebView, Ord(AValue));
  end;
end;

procedure TWebView.SetZoomFactor(const AValue: Double);
begin
  if FZoomFactor = AValue then
  begin
    Exit;
  end;

  FZoomFactor := AValue;

  if (FWebView <> nil) and FReady then
  begin
    WV_SetZoomFactor(FWebView, FZoomFactor);
  end;
end;

procedure TWebView.Stop;
begin
  if (FWebView <> nil) and FReady then
  begin
    WV_Stop(FWebView);
  end;
end;

function TWebView.UIARole: TUIARole;
begin
  Result := urDocument;
end;

function TWebView.UIAName: string;
begin
  Result := FUrl;
  if Result = '' then
  begin
    Result := Hint;
  end;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TWebView.UIAValue: string;
begin
  Result := '';
end;

function TWebView.UIAPatterns: TUIAPatterns;
begin
  Result := [];
end;

function TWebView.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TWebView.UIAInvoke;
begin
  // Invoke 패턴 미지원(no-op).
end;

function TWebView.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TWebView.UIAToggle;
begin
  // Toggle 패턴 미지원(no-op).
end;

function TWebView.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TWebView.UIASetValue(const AValue: string);
begin
  // Value 패턴 미지원(no-op).
end;

function TWebView.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TWebView.UIAElementInvoke(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음(WebView2 자체 UIA 트리 사용).
end;

procedure TWebView.UIAElementSelect(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure TWebView.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 단일요소 — 확장/축소 개념 없음(no-op).
end;

function TWebView.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TWebView.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TWebView.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TWebView.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TWebView.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TWebView.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TWebView.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

{$REGION 'TWebView (INavigateTarget·IViewTarget)'}
function TWebView.CanNavigate(ACommand: TNavigateCommand): Boolean;
begin
  case ACommand of
    nvBack:
      Result := CanGoBack;
    nvForward:
      Result := CanGoForward;
  else
    Result := False;
  end;
end;

procedure TWebView.ExecuteNavigate(ACommand: TNavigateCommand);
begin
  case ACommand of
    nvBack:
      GoBack;
    nvForward:
      GoForward;
  end;
end;

function TWebView.CanView(ACommand: TViewCommand): Boolean;
begin
  Result := ACommand = vwRefresh;
end;

procedure TWebView.ExecuteView(ACommand: TViewCommand);
begin
  if ACommand = vwRefresh then
  begin
    Reload;
  end;
end;
{$ENDREGION}

{$REGION 'resource strings'}

{ its strings, registered here as every unit does }
var
  GResStrings: array[0..13] of TResStringItem;

procedure RegisterResStrings;
begin
  GResStrings[0].Res := @SWebViewAbiMismatchFormat; GResStrings[0].Name := 'SWebViewAbiMismatchFormat';
  GResStrings[1].Res := @SWebViewRevealTimedOut; GResStrings[1].Name := 'SWebViewRevealTimedOut';
  GResStrings[2].Res := @SWebViewCleanupFailedFormat; GResStrings[2].Name := 'SWebViewCleanupFailedFormat';
  GResStrings[3].Res := @SWebViewProcessDiedFormat; GResStrings[3].Name := 'SWebViewProcessDiedFormat';
  GResStrings[4].Res := @SWebViewReadyNotificationDiscardedDuringDispose; GResStrings[4].Name := 'SWebViewReadyNotificationDiscardedDuringDispose';
  GResStrings[5].Res := @SWebViewCrossOriginSettingFailedFormat; GResStrings[5].Name := 'SWebViewCrossOriginSettingFailedFormat';
  GResStrings[6].Res := @SWebViewMenuUndo; GResStrings[6].Name := 'SWebViewMenuUndo';
  GResStrings[7].Res := @SWebViewMenuRedo; GResStrings[7].Name := 'SWebViewMenuRedo';
  GResStrings[8].Res := @SWebViewMenuCut; GResStrings[8].Name := 'SWebViewMenuCut';
  GResStrings[9].Res := @SWebViewMenuCopy; GResStrings[9].Name := 'SWebViewMenuCopy';
  GResStrings[10].Res := @SWebViewMenuPaste; GResStrings[10].Name := 'SWebViewMenuPaste';
  GResStrings[11].Res := @SWebViewMenuSelectAll; GResStrings[11].Name := 'SWebViewMenuSelectAll';
  GResStrings[12].Res := @SWebViewMenuCopyLink; GResStrings[12].Name := 'SWebViewMenuCopyLink';
  GResStrings[13].Res := @SWebViewMenuCopyImage; GResStrings[13].Name := 'SWebViewMenuCopyImage';
  RegisterLangStrings('Vcl.Edge', GResStrings);
end;

{$ENDREGION}

initialization
  // 이 모듈(BPL)의 지연 임포트도 DLL 폴백을 받게 한다 — 훅 자리는 모듈마다 따로다(System.DllLoader.InstallFallbackAt).
  TDllLoader.InstallFallbackAt(pfnDliFailureHook);
  GLiveLock := TObject.Create;
  GLiveViews := TList<Pointer>.Create;
  RegisterResStrings;

finalization
  UnregisterLangStrings(GResStrings);
  TDllLoader.UninstallFallbackAt(pfnDliFailureHook);
  // 주의: 명부를 먼저 비운다 — 이 뒤에 오는 콜백은 「살아 있지 않다」로 판별돼 나간다.
  FreeAndNil(GLiveViews);
  FreeAndNil(GLiveLock);

end.
