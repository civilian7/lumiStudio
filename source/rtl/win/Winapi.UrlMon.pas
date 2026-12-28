unit Winapi.UrlMon;

{ the platform's mode, written here: the RTL's units (in their own modes) are built with these units }
{$mode unleashed}

{ Delphi's Winapi.UrlMon: downloads and links through the URL monikers. The functions are not in the metadata win32gen
  reads, so they are declared here; the interfaces (IBindStatusCallback, IBinding, ...) are those of Winapi.ActiveX. }

interface

uses
  Winapi.Windows,
  export Win32.System.Com,
  export Win32.System.Com.Urlmon;

const
  UrlMonLib = 'urlmon.dll';

  { BINDF: what GetBindInfo asks for }
  BINDF_ASYNCHRONOUS = $00000001;
  BINDF_ASYNCSTORAGE = $00000002;
  BINDF_NOPROGRESSIVERENDERING = $00000004;
  BINDF_OFFLINEOPERATION = $00000008;
  BINDF_GETNEWESTVERSION = $00000010;
  BINDF_NOWRITECACHE = $00000020;
  BINDF_NEEDFILE = $00000040;
  BINDF_PULLDATA = $00000080;
  BINDF_IGNORESECURITYPROBLEM = $00000100;
  BINDF_RESYNCHRONIZE = $00000200;
  BINDF_HYPERLINK = $00000400;
  BINDF_NO_UI = $00000800;
  BINDF_SILENTOPERATION = $00001000;
  BINDF_PRAGMA_NO_CACHE = $00002000;
  BINDF_FREE_THREADED = $00010000;
  BINDF_DIRECT_READ = $00020000;
  BINDF_FORMS_SUBMIT = $00040000;
  BINDF_GETFROMCACHE_IF_NET_FAIL = $00080000;

  { BSCF: what OnDataAvailable tells }
  BSCF_FIRSTDATANOTIFICATION = 1;
  BSCF_INTERMEDIATEDATANOTIFICATION = 2;
  BSCF_LASTDATANOTIFICATION = 4;
  BSCF_DATAFULLYAVAILABLE = 8;
  BSCF_AVAILABLEDATASIZEUNKNOWN = 16;

  { BINDVERB }
  BINDVERB_GET = 0;
  BINDVERB_POST = 1;
  BINDVERB_PUT = 2;
  BINDVERB_CUSTOM = 3;

  { OnProgress' ulStatusCode }
  BINDSTATUS_FINDINGRESOURCE = 1;
  BINDSTATUS_CONNECTING = 2;
  BINDSTATUS_REDIRECTING = 3;
  BINDSTATUS_BEGINDOWNLOADDATA = 4;
  BINDSTATUS_DOWNLOADINGDATA = 5;
  BINDSTATUS_ENDDOWNLOADDATA = 6;
  BINDSTATUS_BEGINDOWNLOADCOMPONENTS = 7;
  BINDSTATUS_INSTALLINGCOMPONENTS = 8;
  BINDSTATUS_ENDDOWNLOADCOMPONENTS = 9;
  BINDSTATUS_USINGCACHEDCOPY = 10;
  BINDSTATUS_SENDINGREQUEST = 11;
  BINDSTATUS_CLASSIDAVAILABLE = 12;
  BINDSTATUS_MIMETYPEAVAILABLE = 13;
  BINDSTATUS_CACHEFILENAMEAVAILABLE = 14;
  BINDSTATUS_BEGINSYNCOPERATION = 15;
  BINDSTATUS_ENDSYNCOPERATION = 16;

  URLOSTRM_USECACHEDCOPY_ONLY = 1;
  URLOSTRM_USECACHEDCOPY = 2;
  URLOSTRM_GETNEWESTVERSION = 3;

  URLMON_OPTION_USERAGENT = $10000001;
  URLMON_OPTION_USERAGENT_REFRESH = $10000002;

  MKSYS_URLMONIKER = 6;

  { what a download fails with }
  INET_E_INVALID_URL = HRESULT($800C0002);
  INET_E_NO_SESSION = HRESULT($800C0003);
  INET_E_CANNOT_CONNECT = HRESULT($800C0004);
  INET_E_RESOURCE_NOT_FOUND = HRESULT($800C0005);
  INET_E_OBJECT_NOT_FOUND = HRESULT($800C0006);
  INET_E_DATA_NOT_AVAILABLE = HRESULT($800C0007);
  INET_E_DOWNLOAD_FAILURE = HRESULT($800C0008);
  INET_E_AUTHENTICATION_REQUIRED = HRESULT($800C0009);
  INET_E_NO_VALID_MEDIA = HRESULT($800C000A);
  INET_E_CONNECTION_TIMEOUT = HRESULT($800C000B);
  INET_E_INVALID_REQUEST = HRESULT($800C000C);
  INET_E_UNKNOWN_PROTOCOL = HRESULT($800C000D);
  INET_E_SECURITY_PROBLEM = HRESULT($800C000E);
  INET_E_CANNOT_LOAD_DATA = HRESULT($800C000F);
  INET_E_CANNOT_INSTANTIATE_OBJECT = HRESULT($800C0010);

type
  BINDINFO = Win32.System.Com.BINDINFO;
  _tagBINDINFO = BINDINFO;
  TBindInfo = BINDINFO;
  PBindInfo = ^TBindInfo;

{ Downloads what URL names into FileName; StatusCB may be nil. }
function URLDownloadToFile(Caller: IUnknown; URL, FileName: PWideChar; Reserved: DWORD; StatusCB:
  IBindStatusCallback): HRESULT; stdcall;
function URLDownloadToFileA(Caller: IUnknown; URL, FileName: PAnsiChar; Reserved: DWORD; StatusCB:
  IBindStatusCallback): HRESULT; stdcall;
function URLDownloadToFileW(Caller: IUnknown; URL, FileName: PWideChar; Reserved: DWORD; StatusCB:
  IBindStatusCallback): HRESULT; stdcall;
{ Downloads into the cache of the system and writes the file's name into FileName, a buffer of FileNameSize
  characters. }
function URLDownloadToCacheFile(Caller: IUnknown; URL: PWideChar; FileName: PWideChar; FileNameSize: DWORD; Reserved:
  DWORD; StatusCB: IBindStatusCallback): HRESULT; stdcall;
function URLDownloadToCacheFileA(Caller: IUnknown; URL: PAnsiChar; FileName: PAnsiChar; FileNameSize: DWORD; Reserved:
  DWORD; StatusCB: IBindStatusCallback): HRESULT; stdcall;
function URLDownloadToCacheFileW(Caller: IUnknown; URL: PWideChar; FileName: PWideChar; FileNameSize: DWORD; Reserved:
  DWORD; StatusCB: IBindStatusCallback): HRESULT; stdcall;
function URLOpenBlockingStream(Caller: IUnknown; URL: PWideChar; out Stream: IStream; Reserved: DWORD; StatusCB:
  IBindStatusCallback): HRESULT; stdcall;
function URLOpenBlockingStreamA(Caller: IUnknown; URL: PAnsiChar; out Stream: IStream; Reserved: DWORD; StatusCB:
  IBindStatusCallback): HRESULT; stdcall;
function URLOpenBlockingStreamW(Caller: IUnknown; URL: PWideChar; out Stream: IStream; Reserved: DWORD; StatusCB:
  IBindStatusCallback): HRESULT; stdcall;
function URLOpenStream(Caller: IUnknown; URL: PWideChar; Reserved: DWORD; StatusCB: IBindStatusCallback): HRESULT;
  stdcall;
function URLOpenStreamA(Caller: IUnknown; URL: PAnsiChar; Reserved: DWORD; StatusCB: IBindStatusCallback): HRESULT;
  stdcall;
function URLOpenStreamW(Caller: IUnknown; URL: PWideChar; Reserved: DWORD; StatusCB: IBindStatusCallback): HRESULT;
  stdcall;
function URLOpenPullStream(Caller: IUnknown; URL: PWideChar; Reserved: DWORD; StatusCB: IBindStatusCallback): HRESULT;
  stdcall;
function URLOpenPullStreamA(Caller: IUnknown; URL: PAnsiChar; Reserved: DWORD; StatusCB: IBindStatusCallback):
  HRESULT; stdcall;
function URLOpenPullStreamW(Caller: IUnknown; URL: PWideChar; Reserved: DWORD; StatusCB: IBindStatusCallback):
  HRESULT; stdcall;
function IsValidURL(BindCtx: IBindCtx; URL: PWideChar; Reserved: DWORD): HRESULT; stdcall;
function CreateURLMoniker(MonikerContext: IMoniker; URL: PWideChar; out Moniker: IMoniker): HRESULT; stdcall;
function ObtainUserAgentString(Option: DWORD; UserAgent: PAnsiChar; var Size: DWORD): HRESULT; stdcall;
function UrlMkSetSessionOption(Option: DWORD; Buffer: Pointer; BufferLength, Reserved: DWORD): HRESULT; stdcall;
function UrlMkGetSessionOption(Option: DWORD; Buffer: Pointer; BufferLength: DWORD; out Written: DWORD; Reserved:
  DWORD): HRESULT; stdcall;
function FindMimeFromData(BindCtx: IBindCtx; URL: PWideChar; Buffer: Pointer; BufferSize: DWORD; MimeProposed:
  PWideChar; MimeFlags: DWORD; out MimeOut: PWideChar; Reserved: DWORD): HRESULT; stdcall;
function RegisterBindStatusCallback(BindCtx: IBindCtx; StatusCB: IBindStatusCallback; out Previous:
  IBindStatusCallback; Reserved: DWORD): HRESULT; stdcall;
function RevokeBindStatusCallback(BindCtx: IBindCtx; StatusCB: IBindStatusCallback): HRESULT; stdcall;
function HlinkGoBack(Caller: IUnknown): HRESULT; stdcall;
function HlinkGoForward(Caller: IUnknown): HRESULT; stdcall;
function HlinkNavigateString(Caller: IUnknown; Target: PWideChar): HRESULT; stdcall;
function HlinkSimpleNavigateToString(Target, Location, TargetFrameName: PWideChar; Caller: IUnknown; BindCtx:
  IBindCtx; StatusCB: IBindStatusCallback; HlinkFlags, Reserved: DWORD): HRESULT; stdcall;

implementation

function URLDownloadToFile(Caller: IUnknown; URL, FileName: PWideChar; Reserved: DWORD; StatusCB:
  IBindStatusCallback): HRESULT; stdcall; external UrlMonLib name 'URLDownloadToFileW';
function URLDownloadToFileA(Caller: IUnknown; URL, FileName: PAnsiChar; Reserved: DWORD; StatusCB:
  IBindStatusCallback): HRESULT; stdcall; external UrlMonLib name 'URLDownloadToFileA';
function URLDownloadToFileW(Caller: IUnknown; URL, FileName: PWideChar; Reserved: DWORD; StatusCB:
  IBindStatusCallback): HRESULT; stdcall; external UrlMonLib name 'URLDownloadToFileW';
function URLDownloadToCacheFile(Caller: IUnknown; URL: PWideChar; FileName: PWideChar; FileNameSize: DWORD; Reserved:
  DWORD; StatusCB: IBindStatusCallback): HRESULT; stdcall; external UrlMonLib name 'URLDownloadToCacheFileW';
function URLDownloadToCacheFileA(Caller: IUnknown; URL: PAnsiChar; FileName: PAnsiChar; FileNameSize: DWORD; Reserved:
  DWORD; StatusCB: IBindStatusCallback): HRESULT; stdcall; external UrlMonLib name 'URLDownloadToCacheFileA';
function URLDownloadToCacheFileW(Caller: IUnknown; URL: PWideChar; FileName: PWideChar; FileNameSize: DWORD; Reserved:
  DWORD; StatusCB: IBindStatusCallback): HRESULT; stdcall; external UrlMonLib name 'URLDownloadToCacheFileW';
function URLOpenBlockingStream(Caller: IUnknown; URL: PWideChar; out Stream: IStream; Reserved: DWORD; StatusCB:
  IBindStatusCallback): HRESULT; stdcall; external UrlMonLib name 'URLOpenBlockingStreamW';
function URLOpenBlockingStreamA(Caller: IUnknown; URL: PAnsiChar; out Stream: IStream; Reserved: DWORD; StatusCB:
  IBindStatusCallback): HRESULT; stdcall; external UrlMonLib name 'URLOpenBlockingStreamA';
function URLOpenBlockingStreamW(Caller: IUnknown; URL: PWideChar; out Stream: IStream; Reserved: DWORD; StatusCB:
  IBindStatusCallback): HRESULT; stdcall; external UrlMonLib name 'URLOpenBlockingStreamW';
function URLOpenStream(Caller: IUnknown; URL: PWideChar; Reserved: DWORD; StatusCB: IBindStatusCallback): HRESULT;
  stdcall; external UrlMonLib name 'URLOpenStreamW';
function URLOpenStreamA(Caller: IUnknown; URL: PAnsiChar; Reserved: DWORD; StatusCB: IBindStatusCallback): HRESULT;
  stdcall; external UrlMonLib name 'URLOpenStreamA';
function URLOpenStreamW(Caller: IUnknown; URL: PWideChar; Reserved: DWORD; StatusCB: IBindStatusCallback): HRESULT;
  stdcall; external UrlMonLib name 'URLOpenStreamW';
function URLOpenPullStream(Caller: IUnknown; URL: PWideChar; Reserved: DWORD; StatusCB: IBindStatusCallback): HRESULT;
  stdcall; external UrlMonLib name 'URLOpenPullStreamW';
function URLOpenPullStreamA(Caller: IUnknown; URL: PAnsiChar; Reserved: DWORD; StatusCB: IBindStatusCallback):
  HRESULT; stdcall; external UrlMonLib name 'URLOpenPullStreamA';
function URLOpenPullStreamW(Caller: IUnknown; URL: PWideChar; Reserved: DWORD; StatusCB: IBindStatusCallback):
  HRESULT; stdcall; external UrlMonLib name 'URLOpenPullStreamW';
function IsValidURL(BindCtx: IBindCtx; URL: PWideChar; Reserved: DWORD): HRESULT; stdcall; external UrlMonLib name
  'IsValidURL';
function CreateURLMoniker(MonikerContext: IMoniker; URL: PWideChar; out Moniker: IMoniker): HRESULT; stdcall; external
  UrlMonLib name 'CreateURLMoniker';
function ObtainUserAgentString(Option: DWORD; UserAgent: PAnsiChar; var Size: DWORD): HRESULT; stdcall; external
  UrlMonLib name 'ObtainUserAgentString';
function UrlMkSetSessionOption(Option: DWORD; Buffer: Pointer; BufferLength, Reserved: DWORD): HRESULT; stdcall;
  external UrlMonLib name 'UrlMkSetSessionOption';
function UrlMkGetSessionOption(Option: DWORD; Buffer: Pointer; BufferLength: DWORD; out Written: DWORD; Reserved:
  DWORD): HRESULT; stdcall; external UrlMonLib name 'UrlMkGetSessionOption';
function FindMimeFromData(BindCtx: IBindCtx; URL: PWideChar; Buffer: Pointer; BufferSize: DWORD; MimeProposed:
  PWideChar; MimeFlags: DWORD; out MimeOut: PWideChar; Reserved: DWORD): HRESULT; stdcall; external UrlMonLib name
  'FindMimeFromData';
function RegisterBindStatusCallback(BindCtx: IBindCtx; StatusCB: IBindStatusCallback; out Previous:
  IBindStatusCallback; Reserved: DWORD): HRESULT; stdcall; external UrlMonLib name 'RegisterBindStatusCallback';
function RevokeBindStatusCallback(BindCtx: IBindCtx; StatusCB: IBindStatusCallback): HRESULT; stdcall; external
  UrlMonLib name 'RevokeBindStatusCallback';
function HlinkGoBack(Caller: IUnknown): HRESULT; stdcall; external UrlMonLib name 'HlinkGoBack';
function HlinkGoForward(Caller: IUnknown): HRESULT; stdcall; external UrlMonLib name 'HlinkGoForward';
function HlinkNavigateString(Caller: IUnknown; Target: PWideChar): HRESULT; stdcall; external UrlMonLib name
  'HlinkNavigateString';
function HlinkSimpleNavigateToString(Target, Location, TargetFrameName: PWideChar; Caller: IUnknown; BindCtx:
  IBindCtx; StatusCB: IBindStatusCallback; HlinkFlags, Reserved: DWORD): HRESULT; stdcall; external UrlMonLib name
  'HlinkSimpleNavigateToString';

end.
