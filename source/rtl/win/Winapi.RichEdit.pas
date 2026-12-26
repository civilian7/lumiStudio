unit Winapi.RichEdit;

{ the platform's mode, written here: the RTL's units (in their own modes) are built with these units }
{$mode unleashed}

{ Delphi's Winapi.RichEdit: the rich edit window's messages and structures, generated from Microsoft's metadata
  (Win32.UI.Controls.RichEdit, tools\win32gen) and passed on; Delphi's names of them (TFormatRange, TCharFormat2)
  come from Win32.Delphi. Here: the constants of richedit.h the metadata does not have, and Delphi's own names.

  The structures have the layout the window itself reads (richedit.h as C++ compiles it). TCharFormat2's wWeight and
  sSpacing are two bytes further than in Delphi's record, which has them where the window does not look. }

interface

uses
  Winapi.Windows,
  export Win32.UI.Controls.RichEdit,
  export Win32.Delphi;

const
  SES_NOXLTSYMBOLRANGE = 32;

  { EM_SETWORDBREAKPROC's actions }
  WB_CLASSIFY = 3;
  WB_MOVEWORDLEFT = 4;
  WB_MOVEWORDRIGHT = 5;
  WB_LEFTBREAK = 6;
  WB_RIGHTBREAK = 7;

  { the bits of a character's word break class }
  WBF_CLASS = $0F;
  WBF_ISWHITE = $10;
  WBF_BREAKLINE = $20;
  WBF_BREAKAFTER = $40;

  { Delphi's: EM_FINDTEXT's flags are the find dialog's (FR_WHOLEWORD, FR_MATCHCASE) }
  FT_WHOLEWORD = 2;
  FT_MATCHCASE = 4;

  { CHARFORMAT2's bUnderlineType }
  CFU_UNDERLINENONE = 0;
  CFU_UNDERLINE = 1;
  CFU_UNDERLINEWORD = 2;
  CFU_UNDERLINEDOUBLE = 3;
  CFU_UNDERLINEDOTTED = 4;
  CFU_INVERT = $FE;
  CFU_CF1UNDERLINE = $FF;

  { PARAFORMAT2's wEffects: the masks' upper word }
  PFE_RTLPARA = Cardinal(PFM_RTLPARA) shr 16;
  PFE_KEEP = Cardinal(PFM_KEEP) shr 16;
  PFE_KEEPNEXT = Cardinal(PFM_KEEPNEXT) shr 16;
  PFE_PAGEBREAKBEFORE = Cardinal(PFM_PAGEBREAKBEFORE) shr 16;
  PFE_NOLINENUMBER = Cardinal(PFM_NOLINENUMBER) shr 16;
  PFE_NOWIDOWCONTROL = Cardinal(PFM_NOWIDOWCONTROL) shr 16;
  PFE_DONOTHYPHEN = Cardinal(PFM_DONOTHYPHEN) shr 16;
  PFE_SIDEBYSIDE = Cardinal(PFM_SIDEBYSIDE) shr 16;
  PFE_TABLECELL = $4000;
  PFE_TABLECELLEND = $8000;
  PFE_TABLEROW = $C000;

  { the character that stands for an embedded object }
  WCH_EMBEDDING = $FFFC;

type
  { the generated name has a _ behind: FindText is the find dialog's function }
  FINDTEXTW = FINDTEXTW_;
  FINDTEXT = FINDTEXTW;
  _CHARFORMAT2A = CHARFORMAT2A;
  _CHARFORMAT2W = CHARFORMAT2W;
  TEditStreamCallBack = EDITSTREAMCALLBACK;
  TReqSize = REQRESIZE;
  PReqSize = ^TReqSize;
  TEndDropFiles = ENDROPFILES;

  { Delphi's: WM_NOTIFY as the rich edit window sends it }
  TWMNotifyRE = record
    Msg: Cardinal;
    IDCtrl: WPARAM;
    case Integer of
      0: (NMHdr: PNMHdr);
      1: (ENProtected: PENProtected);
      2: (ENSaveClipBoard: PENSaveClipboard);
      3: (ENLink: PENLink);
      4: (ReqSize: PReqSize;
          Result: LRESULT);
  end;

{ Delphi's: EM_GETTEXTEX into a string that is long enough; it becomes as long as the text }
function SendEMGetTextExMessage(hWnd: HWND; Msg: UINT; const wParam: TGetTextEx; var lParam: string): LRESULT;

implementation

function SendEMGetTextExMessage(hWnd: HWND; Msg: UINT; const wParam: TGetTextEx; var lParam: string): LRESULT;
begin
  Result := SendMessageW(hWnd, Msg, Winapi.Windows.WPARAM(@wParam), Winapi.Windows.LPARAM(PChar(lParam)));
  SetLength(lParam, Result);
end;

end.
