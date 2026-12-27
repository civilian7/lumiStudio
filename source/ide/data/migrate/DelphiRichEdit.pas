unit DelphiRichEdit;

{ Delphi's TRichEdit for a converted project: Windows' own rich edit window, on a control of the platform. lumi migrate
  puts it into the project; it is the project's from then on.

  The window lies over the form's drawing: a control of the form that overlaps it is behind it. The style sheet does not
  reach it: Font and Color do. }

interface

uses
  Winapi.Windows, Winapi.Messages, System.Classes, System.SysUtils, System.Types, System.UITypes, Vcl.Graphics, Vcl.Direct2D,
  Vcl.Base.Controls, Vcl.Base.Forms, Vcl.Controls;

type
  TCustomRichEdit = class;

  TAttributeType = (atSelected, atDefaultText);
  TConsistentAttribute = (caBold, caColor, caFace, caItalic, caSize, caStrikeOut, caUnderline, caProtected);
  TConsistentAttributes = set of TConsistentAttribute;
  { Delphi calls the first ssNone, as a TScrollStyle's: here code means that one }
  TSubscriptStyle = (ssPlain, ssSubscript, ssSuperscript);
  TNumberingStyle = (nsNone, nsBullet);
  TSearchType = (stWholeWord, stMatchCase);
  TSearchTypes = set of TSearchType;

  { the format of the selected text, or what new text gets }
  TTextAttributes = class(TPersistent)
  private
    FEdit: TCustomRichEdit;
    FKind: TAttributeType;
    function GetColor: TColor;
    procedure SetColor(AValue: TColor);
    function GetHeight: Integer;
    procedure SetHeight(AValue: Integer);
    function GetName: TFontName;
    procedure SetName(const AValue: TFontName);
    function GetProtected: Boolean;
    procedure SetProtected(AValue: Boolean);
    function GetSize: Integer;
    procedure SetSize(AValue: Integer);
    function GetStyle: TFontStyles;
    procedure SetStyle(AValue: TFontStyles);
    function GetSubscript: TSubscriptStyle;
    procedure SetSubscript(AValue: TSubscriptStyle);
    function GetConsistent: TConsistentAttributes;
  public
    constructor Create(AOwner: TCustomRichEdit; AKind: TAttributeType);
    procedure Assign(ASource: TPersistent); override;
    property Color: TColor read GetColor write SetColor;
    property ConsistentAttributes: TConsistentAttributes read GetConsistent;
    property Height: Integer read GetHeight write SetHeight;
    property Name: TFontName read GetName write SetName;
    property Protected: Boolean read GetProtected write SetProtected;
    { in points }
    property Size: Integer read GetSize write SetSize;
    property Style: TFontStyles read GetStyle write SetStyle;
    property SubscriptStyle: TSubscriptStyle read GetSubscript write SetSubscript;
  end;

  { the format of the selected paragraphs; sizes in points }
  TParaAttributes = class(TPersistent)
  private
    FEdit: TCustomRichEdit;
    function GetAlignment: TAlignment;
    procedure SetAlignment(AValue: TAlignment);
    function GetFirstIndent: Integer;
    procedure SetFirstIndent(AValue: Integer);
    function GetLeftIndent: Integer;
    procedure SetLeftIndent(AValue: Integer);
    function GetRightIndent: Integer;
    procedure SetRightIndent(AValue: Integer);
    function GetNumbering: TNumberingStyle;
    procedure SetNumbering(AValue: TNumberingStyle);
    function GetTab(AIndex: Integer): Integer;
    procedure SetTab(AIndex, AValue: Integer);
    function GetTabCount: Integer;
    procedure SetTabCount(AValue: Integer);
  public
    constructor Create(AOwner: TCustomRichEdit);
    procedure Assign(ASource: TPersistent); override;
    property Alignment: TAlignment read GetAlignment write SetAlignment;
    property FirstIndent: Integer read GetFirstIndent write SetFirstIndent;
    property LeftIndent: Integer read GetLeftIndent write SetLeftIndent;
    property Numbering: TNumberingStyle read GetNumbering write SetNumbering;
    property RightIndent: Integer read GetRightIndent write SetRightIndent;
    property Tab[AIndex: Integer]: Integer read GetTab write SetTab;
    property TabCount: Integer read GetTabCount write SetTabCount;
  end;

  TCustomRichEdit = class(TCustomControl)
  private
    FHost, FWindow: HWND;
    FHostParent: HWND;
    FOldProc: Pointer;
    FPlace: TRect;
    FIsShown: Boolean;
    FSelAttributes, FDefAttributes: TTextAttributes;
    FParagraph: TParaAttributes;
    FLines: TStrings;
    FColor: TColor;
    FMaxLength: Integer;
    FPlainText, FReadOnly, FWantTabs, FWantReturns, FWordWrap, FHideSelection, FHideScrollBars: Boolean;
    FScrollBars: System.UITypes.TScrollStyle;
    FAlignment: TAlignment;
    FBorderStyle: TFormBorderStyle;
    FOnChange, FOnSelectionChange: TNotifyEvent;
    procedure NeedWindow;
    procedure SyncWindow;
    procedure ApplyFont;
    function GetWindow: HWND;
    function GetText: string;
    procedure SetText(const AValue: string);
    procedure SetLines(AValue: TStrings);
    function GetSelText: string;
    procedure SetSelText(const AValue: string);
    function GetCaretPos: TPoint;
    procedure SetCaretPos(const AValue: TPoint);
    function GetModified: Boolean;
    procedure SetModified(AValue: Boolean);
    function GetCanUndo: Boolean;
    procedure SetAlignment(AValue: TAlignment);
    procedure SetBackColor(AValue: TColor);
    procedure SetBorderStyle(AValue: TFormBorderStyle);
    procedure SetHideScrollBars(AValue: Boolean);
    procedure SetHideSelection(AValue: Boolean);
    procedure SetMaxLength(AValue: Integer);
    procedure SetReadOnly(AValue: Boolean);
    procedure SetScrollBars(AValue: System.UITypes.TScrollStyle);
    procedure SetWordWrap(AValue: Boolean);
    procedure SetSelAttributes(AValue: TTextAttributes);
    procedure SetDefAttributes(AValue: TTextAttributes);
    procedure CMFontChanged(var AMsg: TMessage); message CM_FONTCHANGED;
    { a message for the edit's window; True: it is done with }
    function EditMessage(AMessage: Cardinal; AWide: WPARAM; ALong: LPARAM): Boolean;
    procedure HostCommand(ACode: Integer);
    function Ask(AMessage: Cardinal; AWide: WPARAM = 0; ALong: LPARAM = 0): LRESULT;
  protected
    { virtual, as Delphi's are: a library's rich edit has its own }
    function GetSelStart: Integer; virtual;
    procedure SetSelStart(AValue: Integer); virtual;
    function GetSelLength: Integer; virtual;
    procedure SetSelLength(AValue: Integer); virtual;
    procedure Change; virtual;
    procedure SelectionChange; virtual;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure DoEnter; override;
    procedure DoExit; override;
    procedure EnabledChanged; override;
    procedure VisibleChanged; override;
    procedure Resize; override;
    procedure Loaded; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure Clear;
    procedure ClearSelection;
    procedure ClearUndo;
    procedure CopyToClipboard;
    procedure CutToClipboard;
    procedure PasteFromClipboard;
    procedure SelectAll;
    procedure Undo;
    { where AText is, from AStart on within ALength characters; -1: nowhere }
    function FindText(const AText: string; AStart, ALength: Integer; AOptions: TSearchTypes): Integer;
    function GetSelTextBuf(ABuffer: PChar; ASize: Integer): Integer;
    { a message to the edit's window, as EM_LINESCROLL }
    function Perform(AMessage: Cardinal; AWide: WPARAM; ALong: LPARAM): LRESULT; reintroduce; overload;
    function Perform(AMessage: Cardinal; AWide: WPARAM; const AText: string): LRESULT; reintroduce; overload;
    { the edit's window }
    property Handle: HWND read GetWindow;
    property Alignment: TAlignment read FAlignment write SetAlignment default taLeftJustify;
    { bsNone or bsSingle }
    property BorderStyle: TFormBorderStyle read FBorderStyle write SetBorderStyle default bsSingle;
    property CanUndo: Boolean read GetCanUndo;
    property CaretPos: TPoint read GetCaretPos write SetCaretPos;
    property Color: TColor read FColor write SetBackColor default clWindow;
    property DefAttributes: TTextAttributes read FDefAttributes write SetDefAttributes;
    property HideScrollBars: Boolean read FHideScrollBars write SetHideScrollBars default True;
    property HideSelection: Boolean read FHideSelection write SetHideSelection default True;
    property Lines: TStrings read FLines write SetLines;
    property MaxLength: Integer read FMaxLength write SetMaxLength default 0;
    property Modified: Boolean read GetModified write SetModified;
    property Paragraph: TParaAttributes read FParagraph;
    { files are plain text, not RTF }
    property PlainText: Boolean read FPlainText write FPlainText default False;
    property ReadOnly: Boolean read FReadOnly write SetReadOnly default False;
    property ScrollBars: System.UITypes.TScrollStyle read FScrollBars write SetScrollBars default System.UITypes.TScrollStyle.ssNone;
    property SelAttributes: TTextAttributes read FSelAttributes write SetSelAttributes;
    property SelLength: Integer read GetSelLength write SetSelLength;
    property SelStart: Integer read GetSelStart write SetSelStart;
    property SelText: string read GetSelText write SetSelText;
    property Text: string read GetText write SetText;
    property WantReturns: Boolean read FWantReturns write FWantReturns default True;
    property WantTabs: Boolean read FWantTabs write FWantTabs default False;
    property WordWrap: Boolean read FWordWrap write SetWordWrap default True;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    property OnSelectionChange: TNotifyEvent read FOnSelectionChange write FOnSelectionChange;
  end;

  TRichEdit = class(TCustomRichEdit)
  published
    property Align;
    property Alignment;
    property Anchors;
    property BorderStyle;
    property Color;
    property Constraints;
    property Cursor;
    property Enabled;
    property Font;
    property HideScrollBars;
    property HideSelection;
    property Hint;
    property MaxLength;
    property ParentFont;
    property PlainText;
    property PopupMenu;
    property ReadOnly;
    property ScrollBars;
    property ShowHint;
    property TabOrder;
    property TabStop;
    property Visible;
    property WantReturns;
    property WantTabs;
    property WordWrap;
    { after what the text depends on }
    property Lines;
    property OnChange;
    property OnClick;
    property OnContextPopup;
    property OnDblClick;
    property OnEnter;
    property OnExit;
    property OnKeyDown;
    property OnKeyPress;
    property OnKeyUp;
    property OnMouseDown;
    property OnMouseMove;
    property OnMouseUp;
    property OnSelectionChange;
  end;

implementation

const
  HostClass = 'LumiRichEditHost';
  EditClass = 'RICHEDIT50W';

  EM_EXGETSEL = WM_USER + 52;
  EM_EXLIMITTEXT = WM_USER + 53;
  EM_EXSETSEL = WM_USER + 55;
  EM_GETCHARFORMAT = WM_USER + 58;
  EM_GETPARAFORMAT = WM_USER + 61;
  EM_GETSELTEXT = WM_USER + 62;
  EM_SETBKGNDCOLOR = WM_USER + 67;
  EM_SETCHARFORMAT = WM_USER + 68;
  EM_SETEVENTMASK = WM_USER + 69;
  EM_SETPARAFORMAT = WM_USER + 71;
  EM_SETTARGETDEVICE = WM_USER + 72;
  EM_STREAMIN = WM_USER + 73;
  EM_STREAMOUT = WM_USER + 74;
  EM_EXLINEFROMCHAR = WM_USER + 54;
  EM_FINDTEXTEXW = WM_USER + 124;
  ENM_CHANGE = 1;
  ENM_SELCHANGE = $80000;
  EN_SELCHANGE = $702;
  SCF_SELECTION = 1;
  SCF_DEFAULT = 0;
  SF_RTF = 2;
  CFM_BOLD = 1;
  CFM_ITALIC = 2;
  CFM_UNDERLINE = 4;
  CFM_STRIKEOUT = 8;
  CFM_PROTECTED = $10;
  CFM_SUBSCRIPT = $30000;
  CFE_SUBSCRIPT = $10000;
  CFE_SUPERSCRIPT = $20000;
  CFM_CHARSET = $8000000;
  CFM_FACE = $20000000;
  CFM_COLOR = $40000000;
  CFM_SIZE = $80000000;
  CFE_AUTOCOLOR = $40000000;
  PFM_STARTINDENT = 1;
  PFM_RIGHTINDENT = 2;
  PFM_OFFSET = 4;
  PFM_ALIGNMENT = 8;
  PFM_TABSTOPS = $10;
  PFM_NUMBERING = $20;
  { a point is 20 twips }
  Twips = 20;

type
  { richedit.h is packed by 4 }
  {$PACKRECORDS 4}
  TRange = record
    First, Last: Integer;
  end;
  TCharacterFormat = record
    Size, Mask, Effects: Cardinal;
    Height, Offset: Integer;
    TextColor: Cardinal;
    CharSet, PitchAndFamily: Byte;
    FaceName: array[0..31] of WideChar;
    Weight: Word;
    Spacing: SmallInt;
    BackColor, Language, Reserved: Cardinal;
    StyleNumber: SmallInt;
    Kerning: Word;
    UnderlineType, Animation, Author, UnderlineColor: Byte;
  end;
  TParagraphFormat = record
    Size, Mask: Cardinal;
    Numbering, Effects: Word;
    StartIndent, RightIndent, Offset: Integer;
    Alignment: Word;
    TabCount: SmallInt;
    Tabs: array[0..31] of Integer;
  end;
  TEditStream = record
    Cookie: NativeUInt;
    Error: Cardinal;
    Callback: Pointer;
  end;
  TFindText = record
    Range: TRange;
    Text: PWideChar;
    Found: TRange;
  end;
  TNotifyHeader = record
    From: HWND;
    Id: NativeUInt;
    Code: Integer;
  end;
  PNotifyHeader = ^TNotifyHeader;
  {$PACKRECORDS DEFAULT}

  { the lines as the window shows them, as in Delphi }
  TRichLines = class(TStrings)
  private
    FEdit: TCustomRichEdit;
  protected
    function Get(AIndex: Integer): string; override;
    function GetCount: Integer; override;
    function GetTextStr: string; override;
    procedure Put(AIndex: Integer; const AText: string); override;
    procedure SetTextStr(const AValue: string); override;
    procedure SetUpdateState(AIsUpdating: Boolean); override;
  public
    function Add(const AText: string): Integer; override;
    procedure Clear; override;
    procedure Delete(AIndex: Integer); override;
    procedure Insert(AIndex: Integer; const AText: string); override;
    procedure LoadFromStream(AStream: TStream; AEncoding: TEncoding); override;
    procedure SaveToStream(AStream: TStream; AEncoding: TEncoding); override;
  end;

var
  RichLibrary: HMODULE;
  IsHostRegistered: Boolean;

function EditOf(AHost: HWND): TCustomRichEdit;
begin
  Result := TCustomRichEdit(Pointer(GetWindowLongPtrW(AHost, GWLP_USERDATA)));
end;

function HostProc(AWindow: HWND; AMessage: UINT; AWide: WPARAM; ALong: LPARAM): LRESULT; stdcall;
begin
  var Edit := EditOf(AWindow);
  if Assigned(Edit) then
    case AMessage of
      WM_COMMAND:
        if HWND(ALong) = Edit.FWindow then
        begin
          Edit.HostCommand(HiWord(AWide));
          Exit(0);
        end;
      WM_NOTIFY:
        if (PNotifyHeader(ALong).From = Edit.FWindow) and (PNotifyHeader(ALong).Code = EN_SELCHANGE) then
        begin
          Edit.HostCommand(EN_SELCHANGE);
          Exit(0);
        end;
      { the form's window went, and these with it }
      WM_NCDESTROY:
        begin
          Edit.FHost := 0;
          Edit.FWindow := 0;
          Edit.FHostParent := 0;
          Edit.FIsShown := False;
        end;
    end;
  Result := DefWindowProcW(AWindow, AMessage, AWide, ALong);
end;

function EditProc(AWindow: HWND; AMessage: UINT; AWide: WPARAM; ALong: LPARAM): LRESULT; stdcall;
begin
  var Edit := EditOf(GetAncestor(AWindow, GA_PARENT));
  if Edit = nil then
    Exit(DefWindowProcW(AWindow, AMessage, AWide, ALong));
  var Old := Edit.FOldProc;
  if Edit.EditMessage(AMessage, AWide, ALong) then
    Exit(0);
  Result := CallWindowProcW(Old, AWindow, AMessage, AWide, ALong);
end;

function ReadStream(ACookie: NativeUInt; ABuffer: PByte; ACount: Integer; var ADone: Integer): Cardinal; stdcall;
begin
  ADone := TStream(Pointer(ACookie)).Read(ABuffer^, ACount);
  Result := 0;
end;

function WriteStream(ACookie: NativeUInt; ABuffer: PByte; ACount: Integer; var ADone: Integer): Cardinal; stdcall;
begin
  ADone := TStream(Pointer(ACookie)).Write(ABuffer^, ACount);
  Result := 0;
end;

function PressedKeys: TShiftState;
begin
  Result := [];
  if GetKeyState(VK_SHIFT) < 0 then
    Include(Result, ssShift);
  if GetKeyState(VK_CONTROL) < 0 then
    Include(Result, ssCtrl);
  if GetKeyState(VK_MENU) < 0 then
    Include(Result, ssAlt);
end;

{ ---- TTextAttributes ---- }

constructor TTextAttributes.Create(AOwner: TCustomRichEdit; AKind: TAttributeType);
begin
  inherited Create;
  FEdit := AOwner;
  FKind := AKind;
end;

function FormatOf(AEdit: TCustomRichEdit; AKind: TAttributeType): TCharacterFormat;
begin
  Result := Default(TCharacterFormat);
  Result.Size := SizeOf(Result);
  AEdit.Ask(EM_GETCHARFORMAT, if AKind = atSelected then SCF_SELECTION else SCF_DEFAULT, LPARAM(@Result));
end;

procedure SetFormat(AEdit: TCustomRichEdit; AKind: TAttributeType; var AFormat: TCharacterFormat);
begin
  AFormat.Size := SizeOf(AFormat);
  AEdit.Ask(EM_SETCHARFORMAT, if AKind = atSelected then SCF_SELECTION else SCF_DEFAULT, LPARAM(@AFormat));
end;

function TTextAttributes.GetColor: TColor;
begin
  var Format := FormatOf(FEdit, FKind);
  Result := if Format.Effects and CFE_AUTOCOLOR <> 0 then clWindowText else TColor(Format.TextColor);
end;

procedure TTextAttributes.SetColor(AValue: TColor);
begin
  var Format := Default(TCharacterFormat);
  Format.Mask := CFM_COLOR;
  if (AValue = clWindowText) or (AValue = clDefault) then
    Format.Effects := CFE_AUTOCOLOR
  else
    Format.TextColor := ColorToRGB(AValue);
  SetFormat(FEdit, FKind, Format);
end;

function TTextAttributes.GetHeight: Integer;
begin
  Result := -MulDiv(Size, 96, 72);
end;

procedure TTextAttributes.SetHeight(AValue: Integer);
begin
  Size := MulDiv(Abs(AValue), 72, 96);
end;

function TTextAttributes.GetName: TFontName;
begin
  var Format := FormatOf(FEdit, FKind);
  Result := PWideChar(@Format.FaceName[0]);
end;

procedure TTextAttributes.SetName(const AValue: TFontName);
begin
  var Format := Default(TCharacterFormat);
  Format.Mask := CFM_FACE or CFM_CHARSET;
  Format.CharSet := DEFAULT_CHARSET;
  var Name: string := AValue;
  for var I := 1 to Length(Name) do
    if I < 32 then
      Format.FaceName[I - 1] := Name[I];
  SetFormat(FEdit, FKind, Format);
end;

function TTextAttributes.GetProtected: Boolean;
begin
  Result := FormatOf(FEdit, FKind).Effects and CFM_PROTECTED <> 0;
end;

procedure TTextAttributes.SetProtected(AValue: Boolean);
begin
  var Format := Default(TCharacterFormat);
  Format.Mask := CFM_PROTECTED;
  if AValue then
    Format.Effects := CFM_PROTECTED;
  SetFormat(FEdit, FKind, Format);
end;

function TTextAttributes.GetSize: Integer;
begin
  Result := FormatOf(FEdit, FKind).Height div Twips;
end;

procedure TTextAttributes.SetSize(AValue: Integer);
begin
  var Format := Default(TCharacterFormat);
  Format.Mask := CFM_SIZE;
  Format.Height := AValue * Twips;
  SetFormat(FEdit, FKind, Format);
end;

function TTextAttributes.GetStyle: TFontStyles;
begin
  Result := [];
  var Effects := FormatOf(FEdit, FKind).Effects;
  if Effects and CFM_BOLD <> 0 then
    Include(Result, fsBold);
  if Effects and CFM_ITALIC <> 0 then
    Include(Result, fsItalic);
  if Effects and CFM_UNDERLINE <> 0 then
    Include(Result, fsUnderline);
  if Effects and CFM_STRIKEOUT <> 0 then
    Include(Result, fsStrikeOut);
end;

procedure TTextAttributes.SetStyle(AValue: TFontStyles);
begin
  var Format := Default(TCharacterFormat);
  Format.Mask := CFM_BOLD or CFM_ITALIC or CFM_UNDERLINE or CFM_STRIKEOUT;
  if fsBold in AValue then
    Format.Effects := Format.Effects or CFM_BOLD;
  if fsItalic in AValue then
    Format.Effects := Format.Effects or CFM_ITALIC;
  if fsUnderline in AValue then
    Format.Effects := Format.Effects or CFM_UNDERLINE;
  if fsStrikeOut in AValue then
    Format.Effects := Format.Effects or CFM_STRIKEOUT;
  SetFormat(FEdit, FKind, Format);
end;

function TTextAttributes.GetSubscript: TSubscriptStyle;
begin
  var Effects := FormatOf(FEdit, FKind).Effects;
  Result := if Effects and CFE_SUBSCRIPT <> 0 then TSubscriptStyle.ssSubscript else
    if Effects and CFE_SUPERSCRIPT <> 0 then TSubscriptStyle.ssSuperscript else TSubscriptStyle.ssPlain;
end;

procedure TTextAttributes.SetSubscript(AValue: TSubscriptStyle);
begin
  var Format := Default(TCharacterFormat);
  Format.Mask := CFM_SUBSCRIPT;
  if AValue = TSubscriptStyle.ssSubscript then
    Format.Effects := CFE_SUBSCRIPT
  else if AValue = TSubscriptStyle.ssSuperscript then
    Format.Effects := CFE_SUPERSCRIPT;
  SetFormat(FEdit, FKind, Format);
end;

function TTextAttributes.GetConsistent: TConsistentAttributes;
begin
  Result := [];
  var Mask := FormatOf(FEdit, FKind).Mask;
  if Mask and CFM_BOLD <> 0 then
    Include(Result, caBold);
  if Mask and CFM_COLOR <> 0 then
    Include(Result, caColor);
  if Mask and CFM_FACE <> 0 then
    Include(Result, caFace);
  if Mask and CFM_ITALIC <> 0 then
    Include(Result, caItalic);
  if Mask and CFM_SIZE <> 0 then
    Include(Result, caSize);
  if Mask and CFM_STRIKEOUT <> 0 then
    Include(Result, caStrikeOut);
  if Mask and CFM_UNDERLINE <> 0 then
    Include(Result, caUnderline);
  if Mask and CFM_PROTECTED <> 0 then
    Include(Result, caProtected);
end;

procedure TTextAttributes.Assign(ASource: TPersistent);
begin
  if ASource is TFont then
  begin
    var Font := TFont(ASource);
    Color := Font.Color;
    Name := Font.Name;
    Size := Font.Size;
    Style := Font.Style;
  end
  else if ASource is TTextAttributes then
  begin
    var Format := FormatOf(TTextAttributes(ASource).FEdit, TTextAttributes(ASource).FKind);
    SetFormat(FEdit, FKind, Format);
  end
  else
    inherited;
end;

{ ---- TParaAttributes ---- }

function ParagraphOf(AEdit: TCustomRichEdit): TParagraphFormat;
begin
  Result := Default(TParagraphFormat);
  Result.Size := SizeOf(Result);
  AEdit.Ask(EM_GETPARAFORMAT, 0, LPARAM(@Result));
end;

procedure SetParagraph(AEdit: TCustomRichEdit; var AFormat: TParagraphFormat; AMask: Cardinal);
begin
  AFormat.Size := SizeOf(AFormat);
  AFormat.Mask := AMask;
  AEdit.Ask(EM_SETPARAFORMAT, 0, LPARAM(@AFormat));
end;

constructor TParaAttributes.Create(AOwner: TCustomRichEdit);
begin
  inherited Create;
  FEdit := AOwner;
end;

procedure TParaAttributes.Assign(ASource: TPersistent);
begin
  if ASource is TParaAttributes then
  begin
    var Format := ParagraphOf(TParaAttributes(ASource).FEdit);
    SetParagraph(FEdit, Format, PFM_STARTINDENT or PFM_RIGHTINDENT or PFM_OFFSET or PFM_ALIGNMENT or PFM_TABSTOPS or PFM_NUMBERING);
  end
  else
    inherited;
end;

function TParaAttributes.GetAlignment: TAlignment;
begin
  Result := case ParagraphOf(FEdit).Alignment of 2: taRightJustify; 3: taCenter else taLeftJustify;
end;

procedure TParaAttributes.SetAlignment(AValue: TAlignment);
begin
  var Format := Default(TParagraphFormat);
  Format.Alignment := if AValue = taRightJustify then 2 else if AValue = taCenter then 3 else 1;
  SetParagraph(FEdit, Format, PFM_ALIGNMENT);
end;

function TParaAttributes.GetFirstIndent: Integer;
begin
  Result := ParagraphOf(FEdit).StartIndent div Twips;
end;

procedure TParaAttributes.SetFirstIndent(AValue: Integer);
begin
  var Format := Default(TParagraphFormat);
  Format.StartIndent := AValue * Twips;
  SetParagraph(FEdit, Format, PFM_STARTINDENT);
end;

function TParaAttributes.GetLeftIndent: Integer;
begin
  Result := ParagraphOf(FEdit).Offset div Twips;
end;

procedure TParaAttributes.SetLeftIndent(AValue: Integer);
begin
  var Format := Default(TParagraphFormat);
  Format.Offset := AValue * Twips;
  SetParagraph(FEdit, Format, PFM_OFFSET);
end;

function TParaAttributes.GetRightIndent: Integer;
begin
  Result := ParagraphOf(FEdit).RightIndent div Twips;
end;

procedure TParaAttributes.SetRightIndent(AValue: Integer);
begin
  var Format := Default(TParagraphFormat);
  Format.RightIndent := AValue * Twips;
  SetParagraph(FEdit, Format, PFM_RIGHTINDENT);
end;

function TParaAttributes.GetNumbering: TNumberingStyle;
begin
  Result := if ParagraphOf(FEdit).Numbering = 0 then nsNone else nsBullet;
end;

procedure TParaAttributes.SetNumbering(AValue: TNumberingStyle);
begin
  var Format := Default(TParagraphFormat);
  Format.Numbering := Ord(AValue);
  Format.Offset := if AValue = nsNone then 0 else 10 * Twips;
  SetParagraph(FEdit, Format, PFM_NUMBERING or PFM_OFFSET);
end;

function TParaAttributes.GetTab(AIndex: Integer): Integer;
begin
  Result := if (AIndex >= 0) and (AIndex < 32) then (ParagraphOf(FEdit).Tabs[AIndex] and $FFFFFF) div Twips else 0;
end;

procedure TParaAttributes.SetTab(AIndex, AValue: Integer);
begin
  if (AIndex < 0) or (AIndex > 31) then
    Exit;
  var Format := ParagraphOf(FEdit);
  Format.Tabs[AIndex] := AValue * Twips;
  if Format.TabCount <= AIndex then
    Format.TabCount := AIndex + 1;
  SetParagraph(FEdit, Format, PFM_TABSTOPS);
end;

function TParaAttributes.GetTabCount: Integer;
begin
  Result := ParagraphOf(FEdit).TabCount;
end;

procedure TParaAttributes.SetTabCount(AValue: Integer);
begin
  var Format := ParagraphOf(FEdit);
  Format.TabCount := AValue;
  SetParagraph(FEdit, Format, PFM_TABSTOPS);
end;

{ ---- TCustomRichEdit ---- }

constructor TCustomRichEdit.Create(AOwner: TComponent);
begin
  inherited;
  FSelAttributes := TTextAttributes.Create(Self, atSelected);
  FDefAttributes := TTextAttributes.Create(Self, atDefaultText);
  FParagraph := TParaAttributes.Create(Self);
  var Made := TRichLines.Create;
  Made.FEdit := Self;
  FLines := Made;
  FBorderStyle := bsSingle;
  FColor := clWindow;
  FWantReturns := True;
  FWordWrap := True;
  FHideSelection := True;
  FHideScrollBars := True;
  FScrollBars := System.UITypes.TScrollStyle.ssNone;
  TabStop := True;
  Width := 185;
  Height := 89;
end;

destructor TCustomRichEdit.Destroy;
begin
  if FHost <> 0 then
  begin
    SetWindowLongPtrW(FHost, GWLP_USERDATA, 0);
    DestroyWindow(FHost);
  end;
  FHost := 0;
  FWindow := 0;
  FLines.Free;
  FParagraph.Free;
  FDefAttributes.Free;
  FSelAttributes.Free;
  inherited;
end;

{ the window is made when something needs it; without a form's window it waits under none }
procedure TCustomRichEdit.NeedWindow;
begin
  if (FWindow <> 0) or (csDestroying in ComponentState) then
    Exit;
  if RichLibrary = 0 then
    RichLibrary := LoadLibraryW('Msftedit.dll');
  if not IsHostRegistered then
  begin
    var Kind := Default(TWndClassExW);
    Kind.cbSize := SizeOf(Kind);
    Kind.lpfnWndProc := @HostProc;
    Kind.hInstance := HInstance;
    Kind.lpszClassName := HostClass;
    RegisterClassExW(Kind);
    IsHostRegistered := True;
  end;
  var Form := WindowControl;
  FHostParent := if Assigned(Form) and (Form.Handle <> 0) then Form.Handle else HWND_MESSAGE;
  FHost := CreateWindowExW(0, HostClass, nil, WS_CHILD or WS_CLIPCHILDREN or WS_CLIPSIBLINGS, 0, 0, Max(1, Round(Width)), Max(1, Round(Height)),
    FHostParent, 0, HInstance, nil);
  SetWindowLongPtrW(FHost, GWLP_USERDATA, NativeInt(Pointer(Self)));
  FIsShown := False;
  FPlace := Rect(-1, -1, -1, -1);

  var Style: Cardinal := WS_CHILD or WS_VISIBLE or ES_MULTILINE or ES_AUTOVSCROLL;
  if FScrollBars in [System.UITypes.TScrollStyle.ssVertical, System.UITypes.TScrollStyle.ssBoth] then
    Style := Style or WS_VSCROLL;
  if FScrollBars in [System.UITypes.TScrollStyle.ssHorizontal, System.UITypes.TScrollStyle.ssBoth] then
    Style := Style or WS_HSCROLL;
  if not FWordWrap then
    Style := Style or ES_AUTOHSCROLL;
  if not FHideSelection then
    Style := Style or ES_NOHIDESEL;
  if not FHideScrollBars then
    Style := Style or $2000; { ES_DISABLENOSCROLL }
  if FReadOnly then
    Style := Style or ES_READONLY;
  FWindow := CreateWindowExW(0, EditClass, nil, Style, 0, 0, Max(1, Round(Width)), Max(1, Round(Height)), FHost, 0, HInstance, nil);
  if FWindow = 0 then
    RaiseLastOSError;
  FOldProc := Pointer(SetWindowLongPtrW(FWindow, GWLP_WNDPROC, NativeInt(@EditProc)));
  { Delphi's limit is 64K at first, 2 GB when MaxLength is 0 and more is loaded }
  SendMessageW(FWindow, EM_EXLIMITTEXT, 0, if FMaxLength > 0 then FMaxLength else MaxInt - 1);
  if not FWordWrap then
    SendMessageW(FWindow, EM_SETTARGETDEVICE, 0, 1);
  SendMessageW(FWindow, EM_SETBKGNDCOLOR, 0, ColorToRGB(FColor));
  EnableWindow(FWindow, Enabled);
  ApplyFont;
  if FAlignment <> taLeftJustify then
    FParagraph.Alignment := FAlignment;
  SendMessageW(FWindow, EM_SETEVENTMASK, 0, ENM_CHANGE or ENM_SELCHANGE);
  SyncWindow;
end;

function TCustomRichEdit.GetWindow: HWND;
begin
  NeedWindow;
  Result := FWindow;
end;

function TCustomRichEdit.Ask(AMessage: Cardinal; AWide: WPARAM; ALong: LPARAM): LRESULT;
begin
  NeedWindow;
  Result := SendMessageW(FWindow, AMessage, AWide, ALong);
end;

function TCustomRichEdit.Perform(AMessage: Cardinal; AWide: WPARAM; ALong: LPARAM): LRESULT;
begin
  Result := Ask(AMessage, AWide, ALong);
end;

function TCustomRichEdit.Perform(AMessage: Cardinal; AWide: WPARAM; const AText: string): LRESULT;
begin
  Result := Ask(AMessage, AWide, LPARAM(PWideChar(AText)));
end;

{ the window over the control's place, or hidden with it }
procedure TCustomRichEdit.SyncWindow;
begin
  if (FHost = 0) or (csDesigning in ComponentState) then
    Exit;
  var Form := WindowControl;
  var Under: HWND := if Assigned(Form) then Form.Handle else 0;
  if (Under <> 0) and (Under <> FHostParent) then
  begin
    Winapi.Windows.SetParent(FHost, Under);
    FHostParent := Under;
  end;
  var IsShown := (Under <> 0) and Showing and Visible;
  if IsShown then
  begin
    var Top := ClientToScreen(Point(0, 0));
    var Bottom := ClientToScreen(Point(Round(Width), Round(Height)));
    Winapi.Windows.ScreenToClient(Under, Top);
    Winapi.Windows.ScreenToClient(Under, Bottom);
    var Place := Rect(Top.X, Top.Y, Bottom.X, Bottom.Y);
    { the border is the form's drawing }
    if FBorderStyle <> bsNone then
      InflateRect(Place, -1, -1);
    if Place <> FPlace then
    begin
      SetWindowPos(FHost, HWND_TOP, Place.Left, Place.Top, Max(1, Place.Width), Max(1, Place.Height), SWP_NOACTIVATE);
      SetWindowPos(FWindow, 0, 0, 0, Max(1, Place.Width), Max(1, Place.Height), SWP_NOACTIVATE or SWP_NOZORDER);
      FPlace := Place;
    end;
  end;
  if IsShown <> FIsShown then
  begin
    ShowWindow(FHost, if IsShown then SW_SHOWNOACTIVATE else SW_HIDE);
    FIsShown := IsShown;
  end;
end;

procedure TCustomRichEdit.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  ACanvas.Clear(ColorToRGB(FColor));
  if csDesigning in ComponentState then
  begin
    ACanvas.SetFont(Font.Name, Font.Size);
    ACanvas.DrawTextRect(ClientRect, Text, taLeftJustify, ColorToRGB(Font.Color));
    Exit;
  end;
  if FBorderStyle <> bsNone then
    ACanvas.DrawRect(ClientRect, ColorToRGB(clBtnShadow));
  NeedWindow;
  SyncWindow;
end;

procedure TCustomRichEdit.Resize;
begin
  inherited;
  SyncWindow;
end;

procedure TCustomRichEdit.VisibleChanged;
begin
  inherited;
  SyncWindow;
end;

procedure TCustomRichEdit.EnabledChanged;
begin
  inherited;
  if FWindow <> 0 then
    EnableWindow(FWindow, Enabled);
end;

procedure TCustomRichEdit.Loaded;
begin
  inherited;
  if FWindow <> 0 then
  begin
    ApplyFont;
    Modified := False;
  end;
end;

procedure TCustomRichEdit.CMFontChanged(var AMsg: TMessage);
begin
  inherited;
  if (FWindow <> 0) and not (csLoading in ComponentState) then
    ApplyFont;
end;

procedure TCustomRichEdit.ApplyFont;
begin
  FDefAttributes.Assign(Font);
end;

procedure TCustomRichEdit.DoEnter;
begin
  inherited;
  NeedWindow;
  SyncWindow;
  if GetFocus <> FWindow then
    Winapi.Windows.SetFocus(FWindow);
end;

procedure TCustomRichEdit.DoExit;
begin
  { the keyboard goes back to the form's window: the next control reads it there }
  if (FWindow <> 0) and (GetFocus = FWindow) then
  begin
    var Form := WindowControl;
    if Assigned(Form) and (Form.Handle <> 0) then
      Winapi.Windows.SetFocus(Form.Handle);
  end;
  inherited;
end;

function TCustomRichEdit.EditMessage(AMessage: Cardinal; AWide: WPARAM; ALong: LPARAM): Boolean;

  function Button: TMouseButton;
  begin
    Result := if (AMessage = WM_RBUTTONDOWN) or (AMessage = WM_RBUTTONUP) then mbRight else mbLeft;
  end;

begin
  Result := False;
  case AMessage of
    WM_SETFOCUS:
      if not Focused then
        SetFocus;
    WM_KEYDOWN, WM_SYSKEYDOWN:
      begin
        var Key := Word(AWide);
        KeyDown(Key, PressedKeys);
        if Key = 0 then
          Exit(True);
        var Form := WindowControl;
        if (Key = VK_TAB) and not FWantTabs and (GetKeyState(VK_CONTROL) >= 0) and Assigned(Form) then
        begin
          Form.FocusNext(GetKeyState(VK_SHIFT) < 0);
          Exit(True);
        end;
        if ((Key = VK_ESCAPE) or ((Key = VK_RETURN) and not FWantReturns)) and Assigned(Form) and Form.DialogKey(Key) then
          Exit(True);
      end;
    WM_KEYUP, WM_SYSKEYUP:
      begin
        var Key := Word(AWide);
        KeyUp(Key, PressedKeys);
        Result := Key = 0;
      end;
    WM_CHAR:
      begin
        if (AWide = VK_TAB) and not FWantTabs then
          Exit(True);
        if (AWide = VK_RETURN) and not FWantReturns then
          Exit(True);
        if Assigned(OnKeyPress) then
        begin
          var Letter := Char(AWide);
          OnKeyPress(Self, Letter);
          if Letter = #0 then
            Exit(True);
          { another letter in its place }
          if Letter <> Char(AWide) then
          begin
            CallWindowProcW(FOldProc, FWindow, WM_CHAR, Ord(Letter), ALong);
            Exit(True);
          end;
        end;
      end;
    WM_LBUTTONDOWN, WM_RBUTTONDOWN:
      MouseDown(Button, PressedKeys, SmallInt(LoWord(ALong)), SmallInt(HiWord(ALong)));
    WM_LBUTTONUP:
      begin
        MouseUp(Button, PressedKeys, SmallInt(LoWord(ALong)), SmallInt(HiWord(ALong)));
        Click;
      end;
    WM_RBUTTONUP:
      MouseUp(Button, PressedKeys, SmallInt(LoWord(ALong)), SmallInt(HiWord(ALong)));
    WM_LBUTTONDBLCLK:
      if Assigned(OnDblClick) then
        OnDblClick(Self);
    WM_MOUSEMOVE:
      MouseMove(PressedKeys, SmallInt(LoWord(ALong)), SmallInt(HiWord(ALong)));
    WM_CONTEXTMENU:
      begin
        var Place := Point(SmallInt(LoWord(ALong)), SmallInt(HiWord(ALong)));
        Winapi.Windows.ScreenToClient(FWindow, Place);
        ContextPopup(Place.X, Place.Y, Result);
      end;
  end;
end;

procedure TCustomRichEdit.HostCommand(ACode: Integer);
begin
  if [csLoading, csDestroying] * ComponentState <> [] then
    Exit;
  if ACode = EN_CHANGE then
    Change
  else if ACode = EN_SELCHANGE then
    SelectionChange;
end;

procedure TCustomRichEdit.Change;
begin
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TCustomRichEdit.SelectionChange;
begin
  if Assigned(FOnSelectionChange) then
    FOnSelectionChange(Self);
end;

function TCustomRichEdit.GetText: string;
begin
  var Count := Ask(WM_GETTEXTLENGTH);
  SetLength(Result, Count);
  if Count > 0 then
    SetLength(Result, Ask(WM_GETTEXT, Count + 1, LPARAM(PWideChar(Result))));
end;

{ RTF as text is read as RTF, unless the text is plain }
procedure TCustomRichEdit.SetText(const AValue: string);
begin
  if not FPlainText and AValue.StartsWith('{\rtf') then
  begin
    var Stream := autofree TStringStream.Create(AValue, TEncoding.Default);
    FLines.LoadFromStream(Stream);
    Exit;
  end;
  Ask(WM_SETTEXT, 0, LPARAM(PWideChar(AValue)));
end;

procedure TCustomRichEdit.SetLines(AValue: TStrings);
begin
  FLines.Assign(AValue);
end;

function SelectionOf(AEdit: TCustomRichEdit): TRange;
begin
  AEdit.Ask(EM_EXGETSEL, 0, LPARAM(@Result));
end;

procedure SelectIn(AEdit: TCustomRichEdit; AFirst, ALast: Integer);
begin
  var Range: TRange;
  Range.First := AFirst;
  Range.Last := ALast;
  AEdit.Ask(EM_EXSETSEL, 0, LPARAM(@Range));
end;

function TCustomRichEdit.GetSelStart: Integer;
begin
  Result := SelectionOf(Self).First;
end;

procedure TCustomRichEdit.SetSelStart(AValue: Integer);
begin
  SelectIn(Self, AValue, AValue);
end;

function TCustomRichEdit.GetSelLength: Integer;
begin
  var Range := SelectionOf(Self);
  Result := Range.Last - Range.First;
end;

procedure TCustomRichEdit.SetSelLength(AValue: Integer);
begin
  var First := SelStart;
  SelectIn(Self, First, First + AValue);
  Ask(EM_SCROLLCARET);
end;

function TCustomRichEdit.GetSelText: string;
begin
  var Count := SelLength;
  SetLength(Result, Count);
  if Count > 0 then
    SetLength(Result, Ask(EM_GETSELTEXT, 0, LPARAM(PWideChar(Result))));
end;

procedure TCustomRichEdit.SetSelText(const AValue: string);
begin
  Ask(EM_REPLACESEL, 1, LPARAM(PWideChar(AValue)));
end;

function TCustomRichEdit.GetCaretPos: TPoint;
begin
  var Last := SelectionOf(Self).Last;
  Result.Y := Ask(EM_EXLINEFROMCHAR, 0, Last);
  Result.X := Last - Ask(EM_LINEINDEX, Result.Y);
end;

procedure TCustomRichEdit.SetCaretPos(const AValue: TPoint);
begin
  SelStart := Ask(EM_LINEINDEX, AValue.Y) + AValue.X;
end;

function TCustomRichEdit.GetModified: Boolean;
begin
  Result := (FWindow <> 0) and (Ask(EM_GETMODIFY) <> 0);
end;

procedure TCustomRichEdit.SetModified(AValue: Boolean);
begin
  Ask(EM_SETMODIFY, Ord(AValue));
end;

function TCustomRichEdit.GetCanUndo: Boolean;
begin
  Result := (FWindow <> 0) and (Ask(EM_CANUNDO) <> 0);
end;

procedure TCustomRichEdit.SetAlignment(AValue: TAlignment);
begin
  FAlignment := AValue;
  if FWindow <> 0 then
    FParagraph.Alignment := AValue;
end;

procedure TCustomRichEdit.SetBorderStyle(AValue: TFormBorderStyle);
begin
  FBorderStyle := AValue;
  SyncWindow;
  Invalidate;
end;

procedure TCustomRichEdit.SetBackColor(AValue: TColor);
begin
  FColor := AValue;
  if FWindow <> 0 then
    Ask(EM_SETBKGNDCOLOR, 0, ColorToRGB(AValue));
  Invalidate;
end;

{ what only a new window takes: its text goes over with its formats }
procedure MakeAgain(AEdit: TCustomRichEdit);
begin
  if AEdit.FHost = 0 then
    Exit;
  var Kept := autofree TMemoryStream.Create;
  var WasPlain := AEdit.FPlainText;
  var Range := SelectionOf(AEdit);
  AEdit.FPlainText := False;
  try
    AEdit.FLines.SaveToStream(Kept);
    SetWindowLongPtrW(AEdit.FHost, GWLP_USERDATA, 0);
    DestroyWindow(AEdit.FHost);
    AEdit.FHost := 0;
    AEdit.FWindow := 0;
    Kept.Position := 0;
    AEdit.FLines.LoadFromStream(Kept);
    SelectIn(AEdit, Range.First, Range.Last);
  finally
    AEdit.FPlainText := WasPlain;
  end;
end;

procedure TCustomRichEdit.SetHideScrollBars(AValue: Boolean);
begin
  if FHideScrollBars = AValue then
    Exit;
  FHideScrollBars := AValue;
  MakeAgain(Self);
end;

procedure TCustomRichEdit.SetHideSelection(AValue: Boolean);
begin
  if FHideSelection = AValue then
    Exit;
  FHideSelection := AValue;
  MakeAgain(Self);
end;

procedure TCustomRichEdit.SetScrollBars(AValue: System.UITypes.TScrollStyle);
begin
  if FScrollBars = AValue then
    Exit;
  FScrollBars := AValue;
  MakeAgain(Self);
end;

procedure TCustomRichEdit.SetMaxLength(AValue: Integer);
begin
  FMaxLength := AValue;
  if FWindow <> 0 then
    Ask(EM_EXLIMITTEXT, 0, if AValue > 0 then AValue else MaxInt - 1);
end;

procedure TCustomRichEdit.SetReadOnly(AValue: Boolean);
begin
  FReadOnly := AValue;
  if FWindow <> 0 then
    Ask(EM_SETREADONLY, Ord(AValue));
end;

procedure TCustomRichEdit.SetWordWrap(AValue: Boolean);
begin
  FWordWrap := AValue;
  if FWindow <> 0 then
    Ask(EM_SETTARGETDEVICE, 0, Ord(not AValue));
end;

procedure TCustomRichEdit.SetSelAttributes(AValue: TTextAttributes);
begin
  FSelAttributes.Assign(AValue);
end;

procedure TCustomRichEdit.SetDefAttributes(AValue: TTextAttributes);
begin
  FDefAttributes.Assign(AValue);
end;

procedure TCustomRichEdit.Clear;
begin
  Text := '';
end;

procedure TCustomRichEdit.ClearSelection;
begin
  Ask(WM_CLEAR);
end;

procedure TCustomRichEdit.ClearUndo;
begin
  Ask(EM_EMPTYUNDOBUFFER);
end;

procedure TCustomRichEdit.CopyToClipboard;
begin
  Ask(WM_COPY);
end;

procedure TCustomRichEdit.CutToClipboard;
begin
  Ask(WM_CUT);
end;

procedure TCustomRichEdit.PasteFromClipboard;
begin
  Ask(WM_PASTE);
end;

procedure TCustomRichEdit.SelectAll;
begin
  SelectIn(Self, 0, -1);
end;

procedure TCustomRichEdit.Undo;
begin
  Ask(WM_UNDO);
end;

function TCustomRichEdit.FindText(const AText: string; AStart, ALength: Integer; AOptions: TSearchTypes): Integer;
begin
  var Search := Default(TFindText);
  Search.Range.First := AStart;
  Search.Range.Last := AStart + ALength;
  Search.Text := PWideChar(AText);
  { downwards }
  var Flags := 1;
  if stWholeWord in AOptions then
    Flags := Flags or 2;
  if stMatchCase in AOptions then
    Flags := Flags or 4;
  Result := Ask(EM_FINDTEXTEXW, Flags, LPARAM(@Search));
end;

function TCustomRichEdit.GetSelTextBuf(ABuffer: PChar; ASize: Integer): Integer;
begin
  var Chosen := SelText;
  StrLCopy(ABuffer, PChar(Chosen), ASize - 1);
  Result := StrLen(ABuffer);
end;

{ ---- TRichLines ---- }

function TRichLines.GetCount: Integer;
begin
  Result := FEdit.Ask(EM_GETLINECOUNT);
  { the empty line after the last break is none }
  if (Result > 0) and (FEdit.Ask(EM_LINELENGTH, FEdit.Ask(EM_LINEINDEX, Result - 1)) = 0) then
    Dec(Result);
end;

function TRichLines.Get(AIndex: Integer): string;
begin
  Result := '';
  var Size := FEdit.Ask(EM_LINELENGTH, FEdit.Ask(EM_LINEINDEX, AIndex));
  if Size <= 0 then
    Exit;
  { the buffer's first word is its size }
  var Buffer: TArray<WideChar>;
  SetLength(Buffer, Size + 2);
  Buffer[0] := WideChar(Min(Size + 1, $FFFF));
  var Count := FEdit.Ask(EM_GETLINE, AIndex, LPARAM(@Buffer[0]));
  while (Count > 0) and CharInSet(Buffer[Count - 1], [#13, #10, #11]) do
    Dec(Count);
  SetString(Result, PWideChar(@Buffer[0]), Count);
end;

procedure TRichLines.Put(AIndex: Integer; const AText: string);
begin
  var First := FEdit.Ask(EM_LINEINDEX, AIndex);
  if First < 0 then
    Exit;
  SelectIn(FEdit, First, First + FEdit.Ask(EM_LINELENGTH, First));
  FEdit.SelText := AText;
end;

function TRichLines.Add(const AText: string): Integer;
begin
  Result := GetCount;
  Insert(Result, AText);
end;

{ a line after the last one ends that first: it takes the format that is current there, as in Delphi }
procedure TRichLines.Insert(AIndex: Integer; const AText: string);
begin
  if AIndex < 0 then
    Exit;
  var First := FEdit.Ask(EM_LINEINDEX, AIndex);
  if First >= 0 then
  begin
    SelectIn(FEdit, First, First);
    FEdit.SelText := AText + #13;
    Exit;
  end;
  First := FEdit.Ask(EM_LINEINDEX, AIndex - 1);
  if First < 0 then
    Exit;
  First := First + FEdit.Ask(EM_LINELENGTH, First);
  SelectIn(FEdit, First, First);
  FEdit.SelText := #13 + AText;
end;

procedure TRichLines.Delete(AIndex: Integer);
begin
  var First := FEdit.Ask(EM_LINEINDEX, AIndex);
  if (AIndex < 0) or (First < 0) then
    Exit;
  var Last := FEdit.Ask(EM_LINEINDEX, AIndex + 1);
  if Last < 0 then
    Last := First + FEdit.Ask(EM_LINELENGTH, First);
  SelectIn(FEdit, First, Last);
  FEdit.SelText := '';
end;

procedure TRichLines.Clear;
begin
  FEdit.Clear;
end;

function TRichLines.GetTextStr: string;
begin
  Result := FEdit.Text;
end;

procedure TRichLines.SetTextStr(const AValue: string);
begin
  FEdit.Text := AValue;
end;

procedure TRichLines.SetUpdateState(AIsUpdating: Boolean);
begin
  FEdit.Ask(WM_SETREDRAW, Ord(not AIsUpdating));
  if not AIsUpdating then
    InvalidateRect(FEdit.FWindow, nil, True);
end;

procedure TRichLines.LoadFromStream(AStream: TStream; AEncoding: TEncoding);
begin
  { RTF says so itself; anything else is text, whatever PlainText says }
  var Start := AStream.Position;
  var Mark: array[0..4] of AnsiChar;
  FillChar(Mark, SizeOf(Mark), 0);
  AStream.Read(Mark, SizeOf(Mark));
  AStream.Position := Start;
  if FEdit.FPlainText or (Mark <> '{\rtf') then
  begin
    inherited;
    Exit;
  end;
  var Stream := Default(TEditStream);
  Stream.Cookie := NativeUInt(Pointer(AStream));
  Stream.Callback := @ReadStream;
  FEdit.Ask(EM_STREAMIN, SF_RTF, LPARAM(@Stream));
end;

procedure TRichLines.SaveToStream(AStream: TStream; AEncoding: TEncoding);
begin
  if FEdit.FPlainText then
  begin
    inherited;
    Exit;
  end;
  var Stream := Default(TEditStream);
  Stream.Cookie := NativeUInt(Pointer(AStream));
  Stream.Callback := @WriteStream;
  FEdit.Ask(EM_STREAMOUT, SF_RTF, LPARAM(@Stream));
end;

initialization
  RegisterClasses([TRichEdit]);

end.
