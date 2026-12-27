unit Winapi.Messages;

{ the platform's mode, written here: the RTL's units (in their own modes) are built with these units }
{$mode unleashed}

{ Delphi's Winapi.Messages: the message constants of the platform's Windows API (Win32.*, generated from
  Microsoft's metadata) and the message records (TWMKey, TWMSize, ...), which the metadata has not - the VCL's
  layout: Msg, the word parameter's fields, the long parameter's, Result. The records came from the Free Pascal
  RTL's messages.inc (LGPL with the static linking exception, as the rest of sourcetlpc). }

interface

uses
  System.Internal.SharedTypes,
  export Win32.UI.WindowsAndMessaging,
  export Win32.UI.Controls,
  Winapi.Windows;

type
     HALFLRESULT   = WORD;     // in win64, these remain 16-bit. the extra room is unused.
     HALFPARAM     = WORD;
     HALFPARAMBOOL = WORDBOOL;

     // define a type for a field that only takes space if 64-bit.
     TDWordFiller = System.Internal.SharedTypes.TDWordFiller;


     { the platform: sharedtypes declares it (classes takes it, Winapi.Messages passes it): one type }
     PMessage = System.Internal.SharedTypes.PMessage;
     TMessage = System.Internal.SharedTypes.TMessage;

    TWMSize = record
      Msg: UINT;
      MsgFiller : TDwordFiller;
      SizeType : WPARAM;
      Width : HALFPARAM;
      Height : HALFPARAM;
      LParamfiller : TDWordFiller;
      Result : LRESULT;
    End;

    TWMNoParams = record
      Msg : UINT;
      Unusedw : WPARAM;
      Unusedl : LPARAM;
      Result : LRESULT;
    end;

    TWMCancelMode    = TWMNoParams;
    TWMNCDestroy     = TWMNoParams;
    TWMDestroy       = TWMNoParams;
    TWMClose         = TWMNoParams;
    TWMQueryUIState  = TWMNoParams;

    TWMPaste         = TWMNoParams;
    TWMCut 	     = TWMNoParams;
    TWMCopy	     = TWMNoParams;

    TWMUIState = record
      Msg : UINT;
      MsgFiller : TDwordFiller;
      Action : Word;
      Flags : Word;
      WParamFiller : TDwordFiller;
      Unused  : LParam;
      unused2 : LResult;
    end;

    TWMChangeUIState = TWMUIState;
    TWMUpdateUIState = TWMUIState;

    TWMKey = record
      Msg: UINT;
      MsgFiller : TDwordFiller;
      CharCode: Word;
      Unused: Word;
      WParamFiller : TDwordFiller;
      KeyData: Longint;
      LParamFiller : TDwordFiller;
      Result: LRESULT;
    end;

    TWMKeyDown    = TWMKey;
    TWMKeyUp      = TWMKey;
    TWMChar       = TWMKey;
    TWMSysChar    = TWMKey;
    TWMSysKeyDown = TWMKey;
    TWMSysKeyUp   = TWMKey;

    TWMMenuChar = record
      Msg: UINT;
      MsgFiller : TDwordFiller;
      User: AnsiChar;
      MenuFlag: Word;
      WParamFiller : TDwordFiller;
      Menu: HMENU;
      Result: LRESULT;
    end;

    TWMGetDlgCode     = TWMNoParams;
    TWMFontChange     = TWMNoParams;
    TWMGetFont        = TWMNoParams;
    TWMSysColorChange = TWMNoParams;
    TWMQueryDragIcon  = TWMNoParams;

    TWMScroll = record
      Msg : UINT;
      MsgFiller : TDwordFiller;
      ScrollCode : HALFPARAM;
      Pos : HALFPARAM;
      WparamFiller : TDwordFiller;
      ScrollBar : HWND;
      Result : LRESULT;
    end;

    TWMHScroll = TWMScroll;
    TWMVScroll = TWMScroll;

    TWMGetText = record
      Msg : UINT;
      MsgFiller : TDwordFiller;
      TextMax : WPARAM;
      Text : PAnsiChar;
      Result : LRESULT;
    end;

    TWMGetTextLength = TWMNoParams;

    TWMKillFocus = record
       Msg : UINT;
       MsgFiller : TDwordFiller;
       FocusedWnd : HWND;
       UnUsed : LPARAM;
       Result : LRESULT;
    end;

    TWMSetCursor = record
      Msg : UINT;
      MsgFiller : TDwordFiller;
      CursorWnd : HWND;
      HitTest : HALFPARAM;
      MouseMsg : HALFPARAM;
      LParamFiller : TDwordFiller;
      Result : LRESULT;
    end;

    TWMSetFocus = record
      Msg : UINT;
      MsgFiller : TDwordFiller;
      FocusedWnd : HWND;
      Unused : LPARAM;
      Result : LRESULT;
    end;

    TWMSetFont = record
      Msg : UINT;
      MsgFiller : TDwordFiller;
      Font : HFONT;
      Redraw : HALFPARAMBOOL;
      Unused : HALFPARAM;
      LParamFiller : TDwordFiller;
      Result : LRESULT;
    end;

    TWMShowWindow = record
      Msg : UINT;
      MsgFiller : TDwordFiller;
      Show : HALFPARAMBOOL;
      Unused : HALFPARAM;
      WParamFiller : TDwordFiller;
      Status : LPARAM;
      Result : LRESULT;
    end;

    TWMEraseBkgnd = record
      Msg : UINT;
      MsgFiller : TDwordFiller;
      DC : HDC;
      Unused : LPARAM;
      Result : LRESULT;
    end;

    TWMNCHitTest = record
      Msg : UINT;
      MsgFiller : TDwordFiller;
      Unused : WParam;
      case Integer of
        0: (XPos : Smallint;YPos : Smallint);
        1: ( Pos : TSmallPoint;LParamFiller:TDwordFiller;Result: LRESULT);
    end;

    TWMMouse = record
      Msg : UINT;
      MsgFiller : TDwordFiller;
      Keys : WParam;
      case Integer of
        0: (XPos : Smallint;YPos : Smallint);
        1: (Pos : TSmallPoint;LParamFiller:TDwordFiller;Result : LRESULT);
    end;

    TWMLButtonDblClk  = TWMMouse;
    TWMLButtonDown    = TWMMouse;
    TWMLButtonUp      = TWMMouse;
    TWMMButtonDblClk  = TWMMouse;
    TWMMButtonDown    = TWMMouse;
    TWMMButtonUp      = TWMMouse;

    TWMMouseWheel = record
      Msg : UINT;
      MsgFiller : TDwordFiller;
      Keys : SmallInt;
      WheelDelta : SmallInt;
      WParamFiller : TDwordFiller;
      case Integer of
        0: (XPos : Smallint;YPos : Smallint);
        1: (Pos : TSmallPoint;LParamFiller:TDwordFiller;Result : LRESULT);
    end;

    TWMNCHitMessage = record
      Msg : UINT;
      MsgFiller : TDwordFiller;
      HitTest : Longint;
      WParamFiller : TDwordFiller;
      XCursor : Smallint;
      YCursor : Smallint;
      LParamFiller : TDwordFiller;
      Result : LRESULT;
    end;

    TWMNCLButtonDblClk  = TWMNCHitMessage;
    TWMNCLButtonDown    = TWMNCHitMessage;
    TWMNCLButtonUp      = TWMNCHitMessage;
    TWMNCMButtonDblClk  = TWMNCHitMessage;
    TWMNCMButtonDown    = TWMNCHitMessage;
    TWMNCMButtonUp      = TWMNCHitMessage;
    TWMNCMouseMove      = TWMNCHitMessage;
    TWMRButtonDblClk    = TWMMouse;
    TWMRButtonDown      = TWMMouse;
    TWMRButtonUp        = TWMMouse;
    TWMMouseMove        = TWMMouse;

    TWMPaint = record
      Msg : UINT;
      MsgFiller : TDwordFiller;
      DC : HDC;
      Unused : Longint;
      LParamFiller : TDwordFiller;
      Result : LRESULT;
    end;

    TWMCommand = record
      Msg : UINT;
      MsgFiller : TDwordFiller;
      ItemID : Word;
      NotifyCode : Word;
      WParamFiller : TDwordFiller;
      Ctl : HWND;
      Result : LRESULT;
    end;

    TWMNotify = record
      Msg : UINT;
      MsgFiller : TDwordFiller;
      IDCtrl : Longint;
      WParamFiller : TDwordFiller;
      NMHdr : PNMHdr;
      Result : LRESULT;
    end;

    TWMPrint = record
      Msg : UINT;
      MsgFiller : TDwordFiller;
      DC : HDC;
      Flags : Cardinal;
      LParamFiller : TDwordFiller;
      Result : LRESULT;
    end;

    TWMPrintClient = TWMPrint;

    TWMWinIniChange = record
      Msg : UINT;
      MsgFiller : TDwordFiller;
      Unused : WParam;
      Section : PAnsiChar;
      Result : LRESULT;
    end;

    TWMContextMenu = record
      Msg : UINT;
      MsgFiller : TDwordFiller;
      hWnd : HWND;
      case Integer of
        0: (XPos : Smallint;YPos : Smallint);
        1: (Pos : TSmallPoint; LParamFiller : TDwordFiller;Result : LRESULT);
    end;

    TWMNCCalcSize = record
      Msg : UINT;
      MsgFiller : TDwordFiller;
      CalcValidRects : BOOL;
      WParamFiller : TDwordFiller;
      CalcSize_Params : PNCCalcSizeParams;
      Result : LRESULT;
    end;

    TWMCharToItem = record
      Msg : UINT;
      MsgFiller : TDwordFiller;
      Key : Word;
      CaretPos : Word;
      WParamFiller : TDwordFiller;
      ListBox: HWND;
      Result : LRESULT;
    end;

    TWMVKeyToItem = TWMCharToItem;

    TWMParentNotify = record
      Msg : UINT;
      MsgFiller : TDwordFiller;
      case Word of // moves into union to simply alignment rules.
        WM_CREATE, WM_DESTROY: (Event : word;ChildID : Word; WParamFiller : TDwordFiller;ChildWnd : HWnd);
        WM_LBUTTONDOWN, WM_MBUTTONDOWN, WM_RBUTTONDOWN: (dummy:word;Value : Word; WParamFiller2 : TDwordFiller;XPos : Smallint;YPos : Smallint);
        0: (dummy2:word;Value1 : Word; WParamFiller3 : TDwordFiller;Value2 : Longint; LParamFiller : TDwordFiller;Result : LRESULT);
    end;

    TWMSysCommand = record
      Msg : UINT;
      MsgFiller : TDwordFiller;
      case CmdType : WParam of
        SC_HOTKEY: (ActivateWnd : HWND);
        SC_KEYMENU: (Key : Word);
        SC_CLOSE, SC_HSCROLL, SC_MAXIMIZE, SC_MINIMIZE, SC_MOUSEMENU, SC_MOVE,
        SC_NEXTWINDOW, SC_PREVWINDOW, SC_RESTORE, SC_SCREENSAVE, SC_SIZE,
        SC_TASKLIST, SC_VSCROLL: (XPos : Smallint; YPos : Smallint; LParamFiller : TDwordFiller;Result : LRESULT);
    end;

    TWMMove = record
      Msg : UINT;
      MsgFiller : TDwordFiller;
      Unused : WParam;
      case Integer of
        0: (XPos : Smallint;YPos : Smallint);
        1: (Pos : TSmallPoint; LParamFiller : TDwordFiller;Result : LRESULT);
    end;

    TWMWindowPosMsg = record
      Msg : UINT;
      MsgFiller : TDwordFiller;
      Unused : WParam;
      WindowPos : PWindowPos;
      Result : LRESULT;
    end;

    TWMWindowPosChanged  = TWMWindowPosMsg;
    TWMWindowPosChanging = TWMWindowPosMsg;

    TWMCompareItem = record
      Msg : UINT;
      MsgFiller : TDwordFiller;
      Ctl : HWnd;
      CompareItemStruct : PCompareItemStruct;
      Result : LRESULT;
    end;

    TWMDeleteItem = record
      Msg : UINT;
      MsgFiller : TDwordFiller;
      Ctl : HWND;
      DeleteItemStruct : PDeleteItemStruct;
      Result : LRESULT;
    end;

    TWMDrawItem = record
      Msg : UINT;
      MsgFiller : TDwordFiller;
      Ctl : HWND;
      DrawItemStruct : PDrawItemStruct;
      Result : LRESULT;
    end;

    TWMMeasureItem = record
      Msg : UINT;
      MsgFiller : TDwordFiller;
      IDCtl : HWnd;
      MeasureItemStruct : PMeasureItemStruct;
      Result : LRESULT
    end;

    TWMNCCreate = record
      Msg : UINT;
      MsgFiller : TDwordFiller;
      Unused : WParam;
      CreateStruct : PCreateStruct;
      Result : LRESULT;
    end;

    TWMInitMenuPopup = record
      Msg : UINT;
      MsgFiller : TDwordFiller;
      MenuPopup : HMENU;
      Pos : Smallint;
      SystemMenu : WordBool;
      LParamFiller : TDwordFiller;
      Result : LRESULT;
    end;

    TWMMenuSelect = record
      Msg : UINT;
      MsgFiller : TDwordFiller;
      IDItem : Word;
      MenuFlag : Word;
      WParamFiller : TDwordFiller;
      Menu: HMENU;
      Result : LRESULT;
    end;

    TWMActivate = record
      Msg : UINT;
      MsgFiller : TDwordFiller;
      Active : Word;
      Minimized : WordBool;
      WParamFiller : TDwordFiller;
      ActiveWindow : HWND;
      Result : LRESULT;
    end;

    TWMQueryEndSession = record
      Msg : UINT;
      MsgFiller : TDwordFiller;
      Source : Longint;
      WParamFiller : TDwordFiller;
      Unused : LParam;
      Result : LRESULT;
    end;

    TWMMDIActivate = record
      Msg : UINT;
      MsgFiller : TDwordFiller;
      case Integer of
        0: (ChildWnd : HWND);
        1: (DeactiveWnd : HWND;ActiveWnd : HWND;Result: LRESULT);
    end;

    TWMNextDlgCtl = record
      Msg : UINT;
      MsgFiller : TDwordFiller;
      CtlFocus : Longint;
      WParamFiller : TDwordFiller;
      Handle : WordBool;
      Unused : Word;
      LParamFiller : TDwordFiller;
      Result : LRESULT;
    end;

    TWMHelp = record
      Msg : UINT;
      MsgFiller : TDwordFiller;
      Unused : WParam;
      HelpInfo : PHelpInfo;
      Result : LRESULT;
    end;

    TWMGetMinMaxInfo = record
      Msg : UINT;
      MsgFiller : TDwordFiller;
      Unused : WParam;
      MinMaxInfo : PMinMaxInfo;
      Result : LRESULT;
    end;

    TWMSettingChange = record
      Msg : UINT;
      MsgFiller : TDwordFiller;
      Flag : Integer;
      WParamFiller : TDwordFiller;
      Section : PAnsiChar;
      Result : LRESULT;
    end;

    TWMCreate = record
      Msg : UINT;
      MsgFiller : TDwordFiller;
      Unused : WParam;
      CreateStruct : PCreateStruct;
      Result : LRESULT;
    end;

    TWMCtlColor = record
      Msg : UINT;
      MsgFiller : TDwordFiller;
      ChildDC : HDC;
      ChildWnd : HWND;
      Result : LRESULT;
    end;

    TWMCtlColorScrollbar = TWMCtlColor;
    TWMCtlColorStatic    = TWMCtlColor;
    TWMCtlColorBtn       = TWMCtlColor;
    TWMCtlColorListbox   = TWMCtlColor;
    TWMCtlColorMsgbox    = TWMCtlColor;
    TWMCtlColorDlg       = TWMCtlColor;
    TWMCtlColorEdit      = TWMCtlColor;

    TWMInitDialog = record
      Msg : UINT;
      MsgFiller : TDwordFiller;
      Focus : HWND;
      InitParam : Longint;
      LParamFiller : TDwordFiller;
      Result : LRESULT;
    end;

    TWMNCPaint = record
      Msg : UINT;
      MsgFiller : TDwordFiller;
      RGN : HRGN;
      Unused : LPARAM;
      Result : LRESULT;
    end;

    TWMSetText = record
      Msg : UINT;
      MsgFiller : TDwordFiller;
      Unused : WParam;
      Text : PAnsiChar;
      Result : LRESULT;
    end;

    TWMSizeClipboard = record
      Msg: UINT;
      MsgFiller : TDwordFiller;
      Viewer: HWND;
      RC: THandle;
      Result: LRESULT;
    end;

    TWMSpoolerStatus = record
      Msg: UINT;
      MsgFiller: TDwordFiller;
      JobStatus: WPARAM;
      JobsLeft : word;
      Unused   : word;
      LParamFiller : TDwordFiller;
      Result: LRESULT;
    end;

    TWMStyleChange = record
      Msg: UINT;
      MsgFiller : TDwordFiller;
      StyleType: LPARAM;
      StyleStruct: PStyleStruct;
      Result: LRESULT;
    end;

    TWMStyleChanged = TWMStyleChange;
    TWMStyleChanging = TWMStyleChange;


    TWMSysDeadChar = record
      Msg: UINT;
      MsgFiller : TDwordFiller;
      CharCode: WPARAM;
      KeyData: LPARAM;
      Result: LRESULT;
    end;

    TWMSystemError = record
      Msg: UINT;
      MsgFiller : TDwordFiller;
      ErrSpec: WPARAM;
      Unused: LPARAM;
      Result: LRESULT;
    end;

    TWMTimeChange = TWMNoParams;

    TWMTimer = record
      Msg: UINT;
      MsgFiller : TDwordFiller;
      TimerID: WPARAM;
      TimerProc: TFarProc;
      Result: LRESULT;
    end;

    TWMUndo = TWMNoParams;

    TWMVScrollClipboard = record
      Msg: UINT;
      MsgFiller : TDwordFiller;
      Viewer: HWND;
      ScollCode: word;
      ThumbPos: word;
      LParamFiller : TDwordFiller;
      Result: LRESULT;
    end;

    TWMDisplayChange = record
      Msg: UINT;
      MsgFiller : TDwordFiller;
      BitsPerPixel: WParam;
      Width: Word;
      Height: Word;
      LParamFiller : TDwordFiller;
      Result: LRESULT;
    end;

    TWMDropFiles = record
      Msg: UINT;
      MsgFiller : TDwordFiller;
      Drop: THANDLE;
      Unused: LPARAM;
      Result: LRESULT;
    end;

    TWMEnable = record
      Msg: UINT;
      MsgFiller : TDwordFiller;
      Enabled: BOOL;
      WParamFiller : TDwordFiller;
      Unused: LPARAM;
      Result: LRESULT;
    end;

    TWMMouseActivate = record
      Msg: UINT;
      MsgFiller : TDwordFiller;
      TopLevel: HWND;
      HitTestCode: Word;
      MouseMsg: Word;
      LParamFiller : TDwordFiller;
      Result: LRESULT;
    end;

    TWMEndSession = record
      Msg: UINT;
      MsgFiller : TDwordFiller;
      EndSession: BOOL;
      WParamFiller : TDwordFiller;
      Unused: LPARAM;
      Result: LRESULT;
    end;

    TWMActivateApp = record
      Msg: UINT;
      MsgFiller : TDwordFiller;
      Active: BOOL;
      WParamFiller : TDwordFiller;
      ThreadId: LPARAM;
      Result: LRESULT;
    end;

  { WM_DPICHANGED: the new DPI and the window's suggested place }
  TWMDpi = record
    Msg: Cardinal;
    MsgFiller: TDWordFiller;
    YDpi: Word;
    XDpi: Word;
    WParamFiller: TDWordFiller;
    ScaledRect: PRect;
    Result: LRESULT;
  end;

  TWMNCActivate = record
    Msg: Cardinal;
    MsgFiller: TDWordFiller;
    Active: BOOL;
    ActiveFiller: TDWordFiller;
    Unused: LPARAM;
    Result: LRESULT;
  end;

{ Delphi's: SendMessage with a text, a record to read, or a record to fill as the long parameter }
function SendTextMessage(Handle: HWND; Msg: UINT; WParam: WPARAM; const AText: string): LRESULT;
function SendStructMessage(Handle: HWND; Msg: UINT; WParam: WPARAM; const AStruct): LRESULT;
function SendGetStructMessage(Handle: HWND; Msg: UINT; WParam: WPARAM; var AStruct; Unused: Boolean = False): LRESULT;

implementation

function SendTextMessage(Handle: HWND; Msg: UINT; WParam: WPARAM; const AText: string): LRESULT;
begin
  Result := SendMessage(Handle, Msg, WParam, LPARAM(PChar(AText)));
end;

function SendStructMessage(Handle: HWND; Msg: UINT; WParam: WPARAM; const AStruct): LRESULT;
begin
  Result := SendMessage(Handle, Msg, WParam, LPARAM(@AStruct));
end;

function SendGetStructMessage(Handle: HWND; Msg: UINT; WParam: WPARAM; var AStruct; Unused: Boolean): LRESULT;
begin
  Result := SendMessage(Handle, Msg, WParam, LPARAM(@AStruct));
end;

end.
