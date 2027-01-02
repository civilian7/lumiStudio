{

    This file is part of the Free Pascal run time library.
    Copyright (c) 1999-2000 by Florian Klaempfl
    member of the Free Pascal development team

    SysUtils unit for win32

    See the file COPYING.FPC, included in this distribution,
    for details about the copyright.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

 **********************************************************************}
unit System.SysUtils;

{$MODE objfpc}
{$modeswitch implicitgenerics}
{$modeswitch anonymousfunctions}
{$modeswitch functionreferences}

interface

{$MODESWITCH OUT}
{$MODESWITCH UNICODESTRINGS}
{$modeswitch typehelpers}
{$modeswitch advancedrecords}

{$IFDEF MSWINDOWS}
uses
  System.Internal.WinRtl; { the platform: the Windows API from its Win32.* bindings, not FPCs windows unit }

{$DEFINE HAS_SLEEP}
{$DEFINE HAS_OSERROR}
{$DEFINE HAS_OSCONFIG}
{$DEFINE HAS_OSUSERDIR}
{$DEFINE HAS_CREATEGUID}
{$DEFINE HAS_LOCALTIMEZONEOFFSET}
{$DEFINE HAS_GETTICKCOUNT}
{$DEFINE HAS_GETTICKCOUNT64}
{$DEFINE HAS_FILEDATETIME}
{$DEFINE OS_FILESETDATEBYNAME}
{$DEFINE HAS_FILEGETDATETIMEINFO}

{$DEFINE HAS_INVALIDHANDLE}
const
  INVALID_HANDLE_VALUE = System.Internal.WinRtl.INVALID_HANDLE_VALUE;

// this target has an fileflush implementation, don't include dummy
{$DEFINE SYSUTILS_HAS_FILEFLUSH_IMPL}

{ used OS file system APIs use unicodestring }
{$define SYSUTILS_HAS_UNICODESTR_FILEUTIL_IMPL}
{ OS has an ansistring/single byte environment variable API }
{$define SYSUTILS_HAS_ANSISTR_ENVVAR_IMPL}
{ OS has a unicodestring/two byte environment variable API }
{$define SYSUTILS_HAS_UNICODESTR_ENVVAR_IMPL}
{$ELSE}
{$I System.SysUtils.LinuxH.inc}
{$ENDIF}

{ Include platform independent interface part }
{
    This file is part of the Free Pascal run time library.
    Copyright (c) 1999-2000 by Florian Klaempfl
    member of the Free Pascal development team

    See the file COPYING.FPC, included in this distribution,
    for details about the copyright.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

 **********************************************************************}
{$MACRO ON}
{$define SYSUTILS_GENERIC:=}
{$define SYSUTILS_SPECIALIZE:=}
{$define SYSUTILS_GENERIC_PARAMS_T:=<T>}
{$DEFINE SUT:=sysutils}
{$DEFINE BU:=baseunix}

{ Using inlining for small system functions/wrappers }
{$inline on}
{$define SYSUTILSINLINE}

  { Read internationalization settings }
  {
    This file is part of the Free Pascal run time library.
    Copyright (c) 1999-2000 by the Free Pascal development team

    International settings for Sysutils unit.

    See the file COPYING.FPC, included in this distribution,
    for details about the copyright.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

 **********************************************************************}

{
  All the variables presented here must be set by the InitInternational
  routine. They must be set to match the 'local' settings, although
  most have an initial value.


  These routines are OS-dependent.
}

{ ---------------------------------------------------------------------
    Upper/lowercase translations
  ---------------------------------------------------------------------}

type
  TMonthNameArray = array[1..12] of string;
  TWeekNameArray = array[1..7] of string;

  { TFormatSettings }

  TFormatSettings = record
    CurrencyFormat: Byte;
    NegCurrFormat: Byte;
    ThousandSeparator: Char;
    DecimalSeparator: Char;
    CurrencyDecimals: Byte;
    DateSeparator: Char;
    TimeSeparator: Char;
    ListSeparator: Char;
    CurrencyString: string;
    ShortDateFormat: string;
    LongDateFormat: string;
    TimeAMString: string;
    TimePMString: string;
    ShortTimeFormat: string;
    LongTimeFormat: string;
    ShortMonthNames: TMonthNameArray;
    LongMonthNames: TMonthNameArray;
    ShortDayNames: TWeekNameArray;
    LongDayNames: TWeekNameArray;
    TwoDigitYearCenturyWindow: Word;
    class function Invariant : TFormatSettings; static;
    class function Create: TFormatSettings; overload; static; inline;
    //  class function Create(Locale: TLocaleID): TFormatSettings; overload; platform; static;
    class function Create(const LocaleName: string): TFormatSettings; overload; static;
  end;

  TInitFormatSettingsHook = Procedure(const aLocale : string; var aSettings : TFormatSettings);

var
  DefaultFormatSettings : TFormatSettings = (
    CurrencyFormat: 1;
    NegCurrFormat: 5;
    ThousandSeparator: ',';
    DecimalSeparator: '.';
    CurrencyDecimals: 2;
    DateSeparator: '-';
    TimeSeparator: ':';
    ListSeparator: ',';
    CurrencyString: '$';
    ShortDateFormat: 'd/m/y';
    LongDateFormat: 'dd" "mmmm" "yyyy';
    TimeAMString: 'AM';
    TimePMString: 'PM';
    ShortTimeFormat: 'hh:nn';
    LongTimeFormat: 'hh:nn:ss';
    ShortMonthNames: ('Jan','Feb','Mar','Apr','May','Jun',
                      'Jul','Aug','Sep','Oct','Nov','Dec');
    LongMonthNames: ('January','February','March','April','May','June',
                     'July','August','September','October','November','December');
    ShortDayNames: ('Sun','Mon','Tue','Wed','Thu','Fri','Sat');
    LongDayNames:  ('Sunday','Monday','Tuesday','Wednesday','Thursday','Friday','Saturday');
    TwoDigitYearCenturyWindow: 50;
  );


  FormatSettings : TFormatSettings absolute DefaultFormatSettings;
  InitFormatSettingsHook : TInitFormatSettingsHook;

{ ---------------------------------------------------------------------
    Date formatting settings
  ---------------------------------------------------------------------}

Var

   { Character to be put between date, month and year }
   DateSeparator: AnsiChar absolute DefaultFormatSettings.DateSeparator deprecated;

   { Format used for short date notation }
   ShortDateFormat: string absolute DefaultFormatSettings.ShortDateFormat deprecated;

   { Format used for long date notation }
   LongDateFormat: string absolute DefaultFormatSettings.LongDateFormat deprecated;


   { Short names of months. }
   ShortMonthNames: TMonthNameArray absolute DefaultFormatSettings.ShortMonthNames deprecated;

   { Long names of months. }
   LongMonthNames: TMonthNameArray absolute DefaultFormatSettings.LongMonthNames deprecated;

   { Short names of days }
   ShortDayNames: TWeekNameArray absolute DefaultFormatSettings.ShortDayNames deprecated;

   { Full names of days }
   LongDayNames: TWeekNameArray absolute DefaultFormatSettings.LongDayNames deprecated;

   { Format used for short time notation }
   ShortTimeFormat: string absolute DefaultFormatSettings.ShortTimeFormat deprecated;

   { Format used for long time notation }
   LongTimeFormat: string absolute DefaultFormatSettings.LongTimeFormat deprecated;

   { Character to be put between hours and minutes }
   TimeSeparator: AnsiChar absolute DefaultFormatSettings.TimeSeparator deprecated;

   { String to indicate AM time when using 12 hour clock. }
   TimeAMString: string absolute DefaultFormatSettings.TimeAMString deprecated;

   { String to indicate PM time when using 12 hour clock. }
   TimePMString: string absolute DefaultFormatSettings.TimePMString deprecated;



{ ---------------------------------------------------------------------
    Number formatting constants
  ---------------------------------------------------------------------}


  { Character that comes between integer and fractional part of a number }
  DecimalSeparator : AnsiChar absolute DefaultFormatSettings.DecimalSeparator deprecated;

  { Character that is put every 3 numbers in a currency }
  ThousandSeparator : AnsiChar absolute DefaultFormatSettings.ThousandSeparator deprecated;

  { Number of decimals to use when formatting a currency.  }
  CurrencyDecimals : Byte absolute DefaultFormatSettings.CurrencyDecimals deprecated;

  { Format to use when formatting currency :
    0 = $1
    1 = 1$
    2 = $ 1
    3 = 1 $
    4 = Currency string replaces decimal indicator. e.g. 1$50
   }
  CurrencyFormat : Byte absolute DefaultFormatSettings.CurrencyFormat deprecated;

  { Same as above, only for negative currencies:
    0 = ($1)
    1 = -$1
    2 = $-1
    3 = $1-
    4 = (1$)
    5 = -1$
    6 = 1-$
    7 = 1$-
    8 = -1 $
    9 = -$ 1
    10 = $ 1-
   }
  NegCurrFormat : Byte absolute DefaultFormatSettings.NegCurrFormat deprecated;

  { Currency notation. Default is $ for dollars. }
  CurrencyString : String absolute DefaultFormatSettings.CurrencyString deprecated;

  ListSeparator: AnsiChar absolute DefaultFormatSettings.ListSeparator deprecated;

type
  TSysLocale = record
    { Delphi compat fields}
    DefaultLCID,
    PriLangID,
    SubLangID  : Integer;

    case byte of
      { win32 names }
      1 : (FarEast: boolean; MiddleEast: Boolean);
      { real meaning }
      2 : (MBCS : boolean; RightToLeft: Boolean);
  end;

var
  SysLocale : TSysLocale;

  { Read date & Time function declarations }
  {
    This file is part of the Free Pascal run time library.
    Copyright (c) 1999-2000 by Michael Van Canneyt
    member of the Free Pascal development team

    See the file COPYING.FPC, included in this distribution,
    for details about the copyright.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

 **********************************************************************}

Type TExecuteFlags = Set of ( ExecInheritsHandles);

{ OS handling utilities }

{$ifdef HAS_OSERROR}
Function GetLastOSError : Integer;
{$endif}
Procedure RaiseLastOSError;overload;
Procedure RaiseLastOSError(LastError: Integer);overload;
procedure CheckOSError(LastError: Integer);platform;{$ifdef SYSTEMINLINE}inline;{$endif}

Function GetEnvironmentVariable(Const EnvVar : AnsiString) : AnsiString; overload;
Function GetEnvironmentVariable(Const EnvVar : UnicodeString) : UnicodeString; overload;
Function GetEnvironmentString(Index : Integer) : RTLString;
Function GetEnvironmentVariableCount : Integer;
{$IFDEF HAS_SLEEP}
procedure Sleep(milliseconds: Cardinal);
{$ENDIF}
function ExecuteProcess(Const Path: RawByteString; Const ComLine: RawByteString;Flags:TExecuteFlags=[]):integer;
function ExecuteProcess(Const Path: RawByteString; Const ComLine: Array of RawByteString;Flags:TExecuteFlags=[]):integer;
function ExecuteProcess(Const Path: UnicodeString; Const ComLine: UnicodeString;Flags:TExecuteFlags=[]):integer;
function ExecuteProcess(Const Path: UnicodeString; Const ComLine: Array of UnicodeString;Flags:TExecuteFlags=[]):integer;

Function GetTempDir(Global : Boolean) : String;
Function GetTempDir : String;
{ overload: Winapi.Windows' GetTempFileName (the W function) is found beside these }
Function GetTempFileName(Const Dir,Prefix : String) : String; overload;
Function GetTempFileName : String; overload;
Function GetAppConfigDir(Global : Boolean) : String;
Function GetAppConfigFile(Global : Boolean) : String;
Function GetAppConfigFile(Global : Boolean; SubDir : Boolean) : String;
Function GetUserDir : String;
Function VendorName : String;
Function ApplicationName : String;

Const
  ConfigExtension : String = '.cfg';
  SysConfigDir    : String = '';

Type
  TGetVendorNameEvent  = Function : String;
  TGetAppNameEvent  = Function : String;
  TGetTempDirEvent  = Function (Global : Boolean) : String;
  TGetTempFileEvent = Function (Const Dir,Prefix : String) : String;

Type
  TEventType = (etCustom,etInfo,etWarning,etError,etDebug);
  TEventTypes = Set of TEventType;

Var
  OnGetVendorName      : TGetVendorNameEvent;
  OnGetApplicationName : TGetAppNameEvent;
  OnGetTempDir         : TGetTempDirEvent;
  OnGetTempFile        : TGetTempFileEvent;

  {
    *********************************************************************
    Copyright (C) 1997, 1998 Gertjan Schouten

    See the file COPYING.FPC, included in this distribution,
    for details about the copyright.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

 **********************************************************************

    System Utilities For Free Pascal
}


type
  PDayTable = ^TDayTable;
  TDayTable = array[1..12] of Word;
  TFormatDateTimeOption = (fdoInterval);
  TFormatDateTimeOptions =  set of TFormatDateTimeOption;

const
   HoursPerDay = 24;
   MinsPerHour = 60;
   SecsPerMin  = 60;
   MSecsPerSec = 1000;

   MinsPerDay  = HoursPerDay * MinsPerHour;
   SecsPerHour = SecsPerMin * MinsPerHour;
   SecsPerDay  = MinsPerDay * SecsPerMin;
   MSecsPerDay = SecsPerDay * MSecsPerSec;

{TDateTime holds the date as the number of days since 30 Dec 1899, known as
Microsoft Excel epoch}
   JulianEpoch = TDateTime(-2415018.5);
   UnixEpoch = JulianEpoch + TDateTime(2440587.5);

   DateDelta = 693594;        // Days between 1/1/0001 and 12/31/1899
   UnixDateDelta = Trunc(UnixEpoch); //25569


   { True=Leapyear }
   MonthDays: array [Boolean] of TDayTable =
     ((31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31),
      (31, 29, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31));

var
   TwoDigitYearCenturyWindow : word absolute DefaultFormatSettings.TwoDigitYearCenturyWindow;
                             { Threshold to be subtracted from year before
                               age-detection.}

   {  date time formatting characters:
      c      : shortdateformat + ' ' + longtimeformat
      d      : day of month
      dd     : day of month (leading zero)
      ddd    : day of week (abbreviation)
      dddd   : day of week (full)
      ddddd  : shortdateformat
      dddddd : longdateformat
      m      : month. If preceded by h or hh specifiers, then minutes.
      mm     : month. If preceded by h or hh specifiers, then minutes (leading zero).
      mmm    : month (abbreviation)
      mmmm   : month (full)
      y      : year (two digits)
      yy     : year (two digits)
      yyyy   : year (four digits, with century)
      h      : hour
      hh     : hour (leading zero)
      [h]    : hours including the hours of the full days, also: [hh]
               Only available if fdoInterval is specified in options argument to FormatDateTime.
      n      : minute
      nn     : minute (leading zero)
      [n]    : minutes including the minutes of the full hours and days,
               also: [nn] (or [m] or [mm] if in time part of the format string)
               Only available if fdoInterval is specified in options argument to FormatDateTime.
      s      : second
      ss     : second (leading zero)
      [s]    : seconds (including the seconds of the full minutes, hours and days.
               also: [ss].
               Only available if fdoInterval is specified in options argument to FormatDateTime.
      t      : shorttimeformat
      tt     : longtimeformat
      am/pm  : use 12 hour clock and display am and pm accordingly
      a/p    : use 12 hour clock and display a and p accordingly
      /      : insert date separator
      :      : insert time separator
      "xx"   : literal text
      'xx'   : literal text
   }

type
{ windows isn't defined in 2.0.2 (FK) }
   { Win32/Win64 reuses the struct from the Windows unit }
{$DEFINE HAS_SYSTEMTIME}

{$IFNDEF HAS_SYSTEMTIME}
   TSystemTime = record
     case integer of
       0: (Year, Month, Day, DayOfWeek: word;
           Hour, Minute, Second, MilliSecond: word);
       // Win32 compatibility
       1: (wYear, wMonth, wDay, wDayOfWeek: word;
           wHour, wMinute, wSecond, wMilliseconds: word);
   end;
{$ENDIF}

   TTimeStamp = record
      Time: longint;   { Number of milliseconds since midnight }
      Date: longint;   { One plus number of days since 1/1/0001 }
   end ;


function DateTimeToTimeStamp(DateTime: TDateTime): TTimeStamp;
function TimeStampToDateTime(const TimeStamp: TTimeStamp): TDateTime;
function MSecsToTimeStamp(MSecs: Comp): TTimeStamp;
function MSecsToTimeStamp(MSecs: Int64): TTimeStamp;
{ Delphi passes a Double here (its Comp is a real type); FPC's Comp on Win64 takes no Double }
function MSecsToTimeStamp(MSecs: Double): TTimeStamp;
function TimeStampToMSecs(const TimeStamp: TTimeStamp): Int64;
function TryEncodeDate(Year, Month, Day: Word; out Date: TDateTime): Boolean;
function TryEncodeTime(Hour, Min, Sec, MSec: Word; out Time: TDateTime): Boolean;
function EncodeDate(Year, Month, Day :word): TDateTime;
function EncodeTime(Hour, Minute, Second, MilliSecond:word): TDateTime;
function ComposeDateTime(Date,Time : TDateTime) : TDateTime;
procedure DecodeDate(Date: TDateTime; out Year, Month, Day: word);
function DecodeDateFully(const DateTime: TDateTime; out Year, Month, Day, DOW: Word): Boolean;
procedure DecodeTime(Time: TDateTime; out Hour, Minute, Second, MilliSecond: word);
procedure DateTimeToSystemTime(DateTime: TDateTime; out SystemTime: TSystemTime);
function SystemTimeToDateTime(const SystemTime: TSystemTime): TDateTime;
function DayOfWeek(DateTime: TDateTime): integer;
function Date: TDateTime;
function Time: TDateTime;
function Now: TDateTime;
function NowUTC: TDateTime;
function IncMonth(const DateTime: TDateTime; NumberOfMonths: integer = 1 ): TDateTime;
procedure IncAMonth(var Year, Month, Day: Word; NumberOfMonths: Integer = 1);
function IsLeapYear(Year: Word): boolean;
function DateToStr(Date: TDateTime): string;
function DateToStr(Date: TDateTime; const FormatSettings: TFormatSettings): string;
function TimeToStr(Time: TDateTime): string;
function TimeToStr(Time: TDateTime; const FormatSettings: TFormatSettings): string;
function DateTimeToStr(DateTime: TDateTime; ForceTimeIfZero : Boolean = False): string;
function DateTimeToStr(DateTime: TDateTime; const FormatSettings: TFormatSettings; ForceTimeIfZero : Boolean = False): string;
function StrToDate(const S: ShortString): TDateTime;                  {$ifdef SYSUTILSINLINE}inline;{$endif}
function StrToDate(const S: String): TDateTime;                   {$ifdef SYSUTILSINLINE}inline;{$endif}
function StrToDate(const S: ShortString; separator : Char): TDateTime;{$ifdef SYSUTILSINLINE}inline;{$endif}
function StrToDate(const S: String; separator : Char): TDateTime; {$ifdef SYSUTILSINLINE}inline;{$endif}
function StrToDate(const S: String; FormatSettings : TFormatSettings): TDateTime;
function StrToTime(const S: Shortstring): TDateTime;                  {$ifdef SYSUTILSINLINE}inline;{$endif}
function StrToTime(const S: String): TDateTime;                   {$ifdef SYSUTILSINLINE}inline;{$endif}
function StrToTime(const S: ShortString; separator : Char): TDateTime;{$ifdef SYSUTILSINLINE}inline;{$endif}
function StrToTime(const S: String; separator : Char): TDateTime; {$ifdef SYSUTILSINLINE}inline;{$endif}
function StrToTime(const S: String; FormatSettings : TFormatSettings): TDateTime;
function StrToDate(const S: ShortString; const useformat : string; separator : Char = #0): TDateTime;{$ifdef SYSUTILSINLINE}inline;{$endif}
function StrToDate(const S: String; const useformat : string; separator : Char = #0): TDateTime;{$ifdef SYSUTILSINLINE}inline;{$endif}
function StrToTime(const S: PChar; Len : integer; separator : Char = #0): TDateTime;
function StrToDate(const S: PChar; Len : integer; const useformat : string; separator : Char = #0): TDateTime;
function StrToDateTime(const S: String): TDateTime;
function StrToDateTime(const s: ShortString; const FormatSettings : TFormatSettings): TDateTime;
function StrToDateTime(const s: String; const FormatSettings : TFormatSettings): TDateTime;
function FormatDateTime(const FormatStr: string; DateTime: TDateTime; Options : TFormatDateTimeOptions = []): string;
function FormatDateTime(const FormatStr: string; DateTime: TDateTime; const FormatSettings: TFormatSettings; Options : TFormatDateTimeOptions = []): string;
procedure DateTimeToString(out Result: string; const FormatStr: string; const DateTime: TDateTime; Options : TFormatDateTimeOptions = []);
procedure DateTimeToString(out Result: string; const FormatStr: string; const DateTime: TDateTime; const FormatSettings: TFormatSettings; Options : TFormatDateTimeOptions = []);
Function DateTimeToFileDate(DateTime : TDateTime) : int64;
Function UniversalToFileDate(DateTime : TDateTime) : int64;
Function FileDateToDateTime (Filedate : Int64) :TDateTime;
Function FileDateToUniversal (Filedate : Int64) :TDateTime;
function TryStrToDate(const S: ShortString; out Value: TDateTime): Boolean;                         {$ifdef SYSUTILSINLINE}inline;{$endif}
function TryStrToDate(const S: String; out Value: TDateTime): Boolean;                         {$ifdef SYSUTILSINLINE}inline;{$endif}
function TryStrToDate(const S: ShortString; out Value: TDateTime; separator : Char): Boolean;
function TryStrToDate(const S: String; out Value: TDateTime; separator : Char): Boolean;
function TryStrToTime(const S: ShortString; out Value: TDateTime): Boolean;                         {$ifdef SYSUTILSINLINE}inline;{$endif}
function TryStrToTime(const S: String; out Value: TDateTime): Boolean;                         {$ifdef SYSUTILSINLINE}inline;{$endif}
function TryStrToTime(const S: ShortString; out Value: TDateTime; separator : Char): Boolean;
function TryStrToTime(const S: String; out Value: TDateTime; separator : Char): Boolean;
function TryStrToDate(const S: ShortString; out Value: TDateTime;  const useformat : string; separator : Char = #0): Boolean;
function TryStrToDate(const S: String; out Value: TDateTime; const useformat : string; separator : Char = #0): Boolean;
function TryStrToDateTime(const S: ShortString; out Value: TDateTime): Boolean;
function TryStrToDateTime(const S : String; out Value: TDateTime): Boolean;

function TryStrToDate(const S: string; out Value: TDateTime; const FormatSettings: TFormatSettings): Boolean;
function TryStrToTime(const S: string; out Value: TDateTime; const FormatSettings: TFormatSettings): Boolean;
function TryStrToDateTime(const S: string; out Value: TDateTime; const FormatSettings: TFormatSettings): Boolean;

function StrToDateDef(const S: ShortString; const Defvalue : TDateTime): TDateTime;                   {$ifdef SYSUTILSINLINE}inline;{$endif}
function StrToDateDef(const S: ShortString; const Defvalue : TDateTime; separator : AnsiChar): TDateTime; {$ifdef SYSUTILSINLINE}inline;{$endif}
function StrToTimeDef(const S: ShortString; const Defvalue : TDateTime): TDateTime;                   {$ifdef SYSUTILSINLINE}inline;{$endif}
function StrToTimeDef(const S: ShortString; const Defvalue : TDateTime; separator : AnsiChar): TDateTime; {$ifdef SYSUTILSINLINE}inline;{$endif}
function StrToDateTimeDef(const S: ShortString; const Defvalue : TDateTime): TDateTime;               {$ifdef SYSUTILSINLINE}inline;{$endif}

function StrToDateDef(const S: String; const Defvalue : TDateTime): TDateTime;                   {$ifdef SYSUTILSINLINE}inline;{$endif}
function StrToDateDef(const S: String; const Defvalue : TDateTime; separator : Char): TDateTime; {$ifdef SYSUTILSINLINE}inline;{$endif}
function StrToTimeDef(const S: String; const Defvalue : TDateTime): TDateTime;                   {$ifdef SYSUTILSINLINE}inline;{$endif}
function StrToTimeDef(const S: String; const Defvalue : TDateTime; separator : Char): TDateTime; {$ifdef SYSUTILSINLINE}inline;{$endif}
function StrToDateTimeDef(const S: String; const Defvalue : TDateTime): TDateTime;               {$ifdef SYSUTILSINLINE}inline;{$endif}
function StrToDateTimeDef(const S: String; const Defvalue : TDateTime; const FormatSettings: TFormatSettings): TDateTime;               {$ifdef SYSUTILSINLINE}inline;{$endif}
function StrToDateDef(const S: String; const Defvalue : TDateTime; const FormatSettings: TFormatSettings): TDateTime;
function StrToTimeDef(const S: String; const Defvalue : TDateTime; const FormatSettings: TFormatSettings): TDateTime;

function CurrentYear:Word;
{ FPC Extra }
Procedure GetLocalTime(var SystemTime: TSystemTime);
function GetUniversalTime(var SystemTime: TSystemTime): Boolean;

procedure ReplaceTime(var dati:TDateTime; NewTime : TDateTime); inline;
procedure ReplaceDate(var DateTime: TDateTime; const NewDate: TDateTime); inline;

function GetLocalTimeOffset: Integer;
{ The offset east of UTC, in seconds, at an unambiguous UTC instant. }
function GetLocalTimeZoneInfo(const UTC: TDateTime; out OffsetSeconds: Int64;
  out IsDST: Boolean; out ZoneName: string): Boolean;
function GetLocalTimeOffset(const DateTime: TDateTime; const InputIsUTC: Boolean; out Offset: Integer): Boolean;
function GetLocalTimeOffset(const DateTime: TDateTime; const InputIsUTC: Boolean; out Offset: Integer; out IsDST : Boolean): Boolean;
function GetLocalTimeOffset(const DateTime: TDateTime; const InputIsUTC: Boolean = False): Integer;

{ UTC <-> Local time }
Function UniversalTimeToLocal(UT: TDateTime): TDateTime;
Function UniversalTimeToLocal(UT: TDateTime; TZOffset : Integer): TDateTime;
Function LocalTimeToUniversal(LT: TDateTime): TDateTime;
Function LocalTimeToUniversal(LT: TDateTime; TZOffset: Integer): TDateTime;

function GetTickCount: LongWord; deprecated 'Use GetTickCount64 instead';
function GetTickCount64: QWord;

type
  TGrowCollectionFunc = function(OldCapacity, NewCount: NativeInt): NativeInt;
var
  GrowCollectionFunc: TGrowCollectionFunc = nil;

function GrowCollection(OldCapacity, NewCount: NativeInt): NativeInt;
function SetGrowCollectionFunc(const Value: TGrowCollectionFunc): TGrowCollectionFunc;

  { Read String Handling functions declaration }
  {
    *********************************************************************
    Copyright (C) 1997, 1998 Gertjan Schouten

    See the file COPYING.FPC, included in this distribution,
    for details about the copyright.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

 **********************************************************************

    System Utilities For Free Pascal
}

{==============================================================================}
{   standard functions                                                         }
{==============================================================================}

type
   PString = ObjPas.PString;
   TLocaleOptions = (loInvariantLocale, loUserLocale);

   { For FloatToText }
   TFloatFormat = (ffGeneral, ffExponent, ffFixed, ffNumber, ffCurrency);
   TFloatValue = (fvExtended, fvCurrency, fvSingle, fvReal, fvDouble, fvComp);
   TReplaceFlags = set of (rfReplaceAll, rfIgnoreCase);

   TFloatRec = Record
      Exponent: Integer;
      Negative: Boolean;
      Digits: Array[0..18] Of AnsiChar;
   End;

const
  { For floattodatetime and VariantToDate }
  MinDateTime: TDateTime =  -693593.99999999; { 01/01/0001 12:00:00.000 AM }
  MaxDateTime: TDateTime =  2958465.99999999;  { 12/31/9999 11:59:59.999 PM }

{$if defined(FPC_HAS_TYPE_EXTENDED) or defined(FPC_HAS_TYPE_FLOAT128)}
  MinCurrency: Currency = -922337203685477.5808;
  MaxCurrency: Currency =  922337203685477.5807;
{$else}
  MinCurrency: Currency = -922337203685477.0000;
  MaxCurrency: Currency =  922337203685477.0000;
{$endif}

Const
  LeadBytes: set of AnsiChar = [];
  EmptyStr : string = '';
  NullStr : PString = @EmptyStr;

  EmptyWideStr : WideString = '';
//  NullWideStr : PWideString = @EmptyWideStr;

Var TrueBoolStrs,
    FalseBoolStrs : Array of String;

// declaring this breaks delphi compatibility and e.g. tw3721.pp
// function NewStr(Const S: ShortString): PShortString; overload;
function NewStr(const S: string): PString; overload;
procedure DisposeStr(S: PString); overload;
procedure DisposeStr(S: PShortString); overload;
procedure AssignStr(var P: PString; const S: string); {$ifdef SYSUTILSINLINE}inline;{$endif}
procedure AppendStr(var Dest: String; const S: string);{$ifdef SYSUTILSINLINE}inline;{$endif}
function UpperCase(const s: ansistring): ansistring; overload;
function UpperCase(const s: ansistring; LocaleOptions: TLocaleOptions): ansistring; overload;{$ifdef SYSUTILSINLINE}inline;{$endif}
function LowerCase(const s: ansistring): ansistring; overload;
function LowerCase(const s: ansistring; LocaleOptions: TLocaleOptions): ansistring; overload;{$ifdef SYSUTILSINLINE}inline;{$endif}
{ the compiler can't decide else if it should use the AnsiChar or the ansistring
  version for a variant }
function LowerCase(const V: variant): string; overload;{$ifdef SYSUTILSINLINE}inline;{$endif}
function CompareStr(const S1, S2: string): Integer; overload;
function CompareStr(const S1, S2: string; LocaleOptions: TLocaleOptions): Integer; overload;{$ifdef SYSUTILSINLINE}inline;{$endif}
function CompareMemRange(P1, P2: Pointer; Length: PtrUInt): integer;{$ifdef SYSUTILSINLINE}inline;{$endif}
function CompareMem(P1, P2: Pointer; Length: PtrUInt): Boolean;{$ifdef SYSUTILSINLINE}inline;{$endif}
function CompareText(const S1, S2: string): Integer; overload; {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
function CompareText(const S1, S2: string; LocaleOptions: TLocaleOptions): Integer; overload;{$ifdef SYSUTILSINLINE}inline;{$endif}
function SameText(const s1,s2:String):Boolean; overload;{$ifdef SYSUTILSINLINE}inline;{$endif}
function SameText(const s1,s2:String; LocaleOptions: TLocaleOptions):Boolean; overload;{$ifdef SYSUTILSINLINE}inline;{$endif}
function SameStr(const s1,s2:String):Boolean; overload;{$ifdef SYSUTILSINLINE}inline;{$endif}
function SameStr(const s1,s2:String; LocaleOptions: TLocaleOptions):Boolean; overload;{$ifdef SYSUTILSINLINE}inline;{$endif}

function AnsiUpperCase(const s: string): string;{$ifdef SYSUTILSINLINE}inline;{$endif}
function AnsiLowerCase(const s: string): string;{$ifdef SYSUTILSINLINE}inline;{$endif}
function AnsiCompareStr(const S1, S2: string): Integer;{$ifdef SYSUTILSINLINE}inline;{$endif}
function AnsiCompareText(const S1, S2: string): Integer;{$ifdef SYSUTILSINLINE}inline;{$endif}
function AnsiSameText(const s1,s2:String):Boolean;{$ifdef SYSUTILSINLINE}inline;{$endif}
function AnsiSameStr(const s1,s2:String):Boolean;{$ifdef SYSUTILSINLINE}inline;{$endif}
function AnsiStrComp(S1, S2: PAnsiChar): Integer; overload;{$ifdef SYSUTILSINLINE}inline;{$endif}
function AnsiStrComp(S1, S2: PWideChar): Integer; overload;
function AnsiStrIComp(S1, S2: PAnsiChar): Integer; overload;{$ifdef SYSUTILSINLINE}inline;{$endif}
function AnsiStrIComp(S1, S2: PWideChar): Integer; overload;
function AnsiStrLComp(S1, S2: PAnsiChar; MaxLen: SizeUInt): Integer; overload;{$ifdef SYSUTILSINLINE}inline;{$endif}
function AnsiStrLComp(S1, S2: PWideChar; MaxLen: SizeUInt): Integer; overload;
function AnsiStrLIComp(S1, S2: PAnsiChar; MaxLen: SizeUInt): Integer; overload;{$ifdef SYSUTILSINLINE}inline;{$endif}
function AnsiStrLIComp(S1, S2: PWideChar; MaxLen: SizeUInt): Integer; overload;
function AnsiStrLower(Str: PAnsiChar): PAnsiChar; overload;{$ifdef SYSUTILSINLINE}inline;{$endif}
function AnsiStrLower(Str: PWideChar): PWideChar; overload;
function AnsiStrUpper(Str: PAnsiChar): PAnsiChar; overload;{$ifdef SYSUTILSINLINE}inline;{$endif}
function AnsiStrUpper(Str: PWideChar): PWideChar; overload;
function AnsiLastChar(const S: AnsiString): PAnsiChar;
function AnsiLastChar(const S: UnicodeString): PWideChar;
function AnsiStrLastChar(Str: PAnsiChar): PAnsiChar; overload;
function AnsiStrLastChar(Str: PWideChar): PWideChar; overload;

function Trim(const S: ansistring): ansistring; {$ifdef SYSUTILSINLINE}inline;{$endif}
function TrimLeft(const S: ansistring): ansistring; {$ifdef SYSUTILSINLINE}inline;{$endif}
function TrimRight(const S: ansistring): ansistring; {$ifdef SYSUTILSINLINE}inline;{$endif}
function QuotedStr(const S: string): string; {$ifdef SYSUTILSINLINE}inline;{$endif}
function AnsiQuotedStr(const S: string; Quote: Char): string;
function AnsiDequotedStr(const S: string; AQuote: Char): string;
function AnsiExtractQuotedStr(var Src: PAnsiChar; Quote: AnsiChar): Ansistring;
function AnsiExtractQuotedStr(var Src: PWideChar; Quote: WideChar): Widestring;
function AnsiExtractQuotedStr(var Src: PWideChar; Quote: AnsiChar): Widestring;
function AdjustLineBreaks(const S: string): string;
function AdjustLineBreaks(const S: string; Style: TTextLineBreakStyle): string;
function IsValidIdent(const Ident: string; AllowDots: Boolean = False; StrictDots: Boolean = False): Boolean;
function IntToStr(Value: Longint): string; {$ifdef SYSUTILSINLINE}inline;{$ENDIF}
function IntToStr(Value: Int64): string; {$ifdef SYSUTILSINLINE}inline;{$ENDIF}
function IntToStr(Value: QWord): string; {$ifdef SYSUTILSINLINE}inline;{$ENDIF}
function UIntToStr(Value: Int64): string; {$ifdef SYSUTILSINLINE}inline;{$ENDIF}
function UIntToStr(Value: QWord): string; {$ifdef SYSUTILSINLINE}inline;{$ENDIF}
function UIntToStr(Value: Cardinal): string; {$ifdef SYSUTILSINLINE}inline;{$ENDIF}
function IntToHex(Value: Longint; Digits: integer): string;
function IntToHex(Value: Int64; Digits: integer): string;
function IntToHex(Value: QWord; Digits: integer): string; {$ifdef SYSUTILSINLINE}inline;{$ENDIF}
function IntToHex(Value: Int8): string; {$ifdef SYSUTILSINLINE}inline;{$ENDIF}
function IntToHex(Value: UInt8): string; {$ifdef SYSUTILSINLINE}inline;{$ENDIF}
function IntToHex(Value: Int16): string; {$ifdef SYSUTILSINLINE}inline;{$ENDIF}
function IntToHex(Value: UInt16): string; {$ifdef SYSUTILSINLINE}inline;{$ENDIF}
function IntToHex(Value: Int32): string; {$ifdef SYSUTILSINLINE}inline;{$ENDIF}
function IntToHex(Value: UInt32): string; {$ifdef SYSUTILSINLINE}inline;{$ENDIF}
function IntToHex(Value: Int64): string; {$ifdef SYSUTILSINLINE}inline;{$ENDIF}
function IntToHex(Value: UInt64): string; {$ifdef SYSUTILSINLINE}inline;{$ENDIF}
function StrToInt(const s: string): Longint;
function StrToDWord(const s: string): DWord;
function StrToUInt(const s: string): Cardinal;
function StrToInt64(const s: string): int64;
function StrToQWord(const s: string): QWord;
function StrToUInt64(const s: string): UInt64; inline;
function TryStrToInt(const s: string; Out i : Longint) : boolean;
function TryStrToDWord(const s: string; Out D : DWord) : boolean;
function TryStrToUInt(const s: string; out C: Cardinal): Boolean;
function TryStrToInt64(const s: string; Out i : int64) : boolean;
function TryStrToQWord(const s: string; Out Q : QWord) : boolean;
function TryStrToUInt64(const s: string; Out u : UInt64) : boolean; inline;
function StrToIntDef(const S: string; Default: Longint): Longint;
function StrToDWordDef(const S: string; Default: DWord): DWord;
function StrToUIntDef(const S: string; Default: Cardinal): Cardinal;
function StrToInt64Def(const S: string; Default: int64): int64;
function StrToQWordDef(const S: string; Default: QWord): QWord;
function StrToUInt64Def(const S: string; Default: UInt64): UInt64; inline;
function LoadStr(Ident: integer): string;{$ifdef SYSUTILSINLINE}inline;{$ENDIF}
// function FmtLoadStr(Ident: integer; const Args: array of const): string;
{ Fmt with its %d, %s, %.2f places filled from Args.
  Unlike Delphi: a Double is rounded as the number you see - 1.005 with two decimals is 1.01 (Delphi rounds the
  binary value: 1.00). For a number that is shown; for one that is kept use FloatToStoredStr. }
Function Format (Const Fmt : AnsiString; const Args : Array of const) : AnsiString;
Function Format (Const Fmt : Ansistring; const Args: array of const; const FormatSettings: TFormatSettings): Ansistring;
Function FormatBuf (Var Buffer; BufLen : Cardinal; Const Fmt; fmtLen : Cardinal; Const Args : Array of const) : Cardinal;
Function FormatBuf (Var Buffer; BufLen : Cardinal; Const Fmt; fmtLen : Cardinal; Const Args : Array of const; Const FormatSettings: TFormatSettings) : Cardinal;
Function StrFmt(Buffer,Fmt : PChar; Const args: Array of const) : PChar;
Function StrFmt(Buffer,Fmt : PChar; Const Args: Array of const; Const FormatSettings: TFormatSettings): PChar;
Function StrLFmt(Buffer : PChar; Maxlen : Cardinal;Fmt : PChar; Const args: Array of const) : PChar;
Function StrLFmt(Buffer : PChar; Maxlen : Cardinal;Fmt : PChar; Const args: Array of const; Const FormatSettings: TFormatSettings) : PChar;
Procedure FmtStr(Var Res: String; Const Fmt : String; Const args: Array of const);
Procedure FmtStr(Var Res: string; const Fmt : string; Const args: Array of const; Const FormatSettings: TFormatSettings);
{$ifdef FPC_HAS_TYPE_EXTENDED}
{ Value as text in format (ffFixed, ffNumber, ...). Digits: the number of decimals.
  Unlike Delphi: a Double is rounded as the number you see - 1.005 with two decimals is 1.01 (Delphi rounds the
  binary value: 1.00). For a number that is shown; for one that is kept use FloatToStoredStr. }
Function FloatToStrF(Value: Extended; format: TFloatFormat; Precision, Digits: Integer): String;
Function FloatToStrF(Value: Extended; format: TFloatFormat; Precision, Digits: Integer; Const FormatSettings: TFormatSettings): String;
{$endif FPC_HAS_TYPE_EXTENDED}
Function FloatToStrF(Value: Double; format: TFloatFormat; Precision, Digits: Integer): String;
Function FloatToStrF(Value: Double; format: TFloatFormat; Precision, Digits: Integer; Const FormatSettings: TFormatSettings): String;
Function FloatToStrF(Value: Single; format: TFloatFormat; Precision, Digits: Integer): String;
Function FloatToStrF(Value: Single; format: TFloatFormat; Precision, Digits: Integer; Const FormatSettings: TFormatSettings): String;
Function FloatToStrF(Value: Comp; format: TFloatFormat; Precision, Digits: Integer): String;
Function FloatToStrF(Value: Comp; format: TFloatFormat; Precision, Digits: Integer; Const FormatSettings: TFormatSettings): String;
Function FloatToStrF(Value: Currency; format: TFloatFormat; Precision, Digits: Integer): String;
Function FloatToStrF(Value: Currency; format: TFloatFormat; Precision, Digits: Integer; Const FormatSettings: TFormatSettings): String;
Function CurrToStrF(Value: Currency; Format: TFloatFormat; Digits: Integer): string;
Function CurrToStrF(Value: Currency; Format: TFloatFormat; Digits: Integer; Const FormatSettings: TFormatSettings): string;
{$ifdef FPC_HAS_TYPE_EXTENDED}
Function FloatToStr(Value: Extended): String;
Function FloatToStr(Value: Extended; Const FormatSettings: TFormatSettings): String;
{$endif FPC_HAS_TYPE_EXTENDED}
Function FloatToStr(Value: Double): String;
Function FloatToStr(Value: Double; Const FormatSettings: TFormatSettings): String;
Function FloatToStr(Value: Single): String;
Function FloatToStr(Value: Single; Const FormatSettings: TFormatSettings): String;
Function FloatToStr(Value: Currency): String;
Function FloatToStr(Value: Currency; Const FormatSettings: TFormatSettings): String;
Function FloatToStr(Value: Comp): String;
Function FloatToStr(Value: Comp; Const FormatSettings: TFormatSettings): String;
{ beyond Delphi: the text of a number that is kept (a file, the registry) and not shown: the fewest digits that read back
  as the same bits, where FloatToStr stops at 15 digits; -0 keeps its sign. Nan and the infinities are FloatToStr's }
Function FloatToStoredStr(const Value: Double): String;
Function FloatToStoredStr(const Value: Double; Const FormatSettings: TFormatSettings): String;
Function StrToFloat(Const S : String) : Extended;
Function StrToFloat(Const S : String; Const FormatSettings: TFormatSettings) : Extended;
Function StrToFloatDef(Const S: String; Const Default: Extended): Extended;
Function StrToFloatDef(Const S: String; Const Default: Extended; Const FormatSettings: TFormatSettings): Extended;
Function TryStrToFloat(Const S : String; Out Value: Single): Boolean;
Function TryStrToFloat(Const S : String; Out Value: Single; Const FormatSettings: TFormatSettings): Boolean;
Function TryStrToFloat(Const S : String; Out Value: Double): Boolean;
Function TryStrToFloat(Const S : String; Out Value: Double; Const FormatSettings: TFormatSettings): Boolean;
{$ifdef FPC_HAS_TYPE_EXTENDED}
Function TryStrToFloat(Const S : String; Out Value: Extended): Boolean;
Function TryStrToFloat(Const S : String; Out Value: Extended; Const FormatSettings: TFormatSettings): Boolean;
{$endif FPC_HAS_TYPE_EXTENDED}
Function TextToFloat(Buffer: PChar; Out Value: Extended): Boolean;
Function TextToFloat(Buffer: PChar; Out Value: Extended; Const FormatSettings: TFormatSettings): Boolean;
Function TextToFloat(Buffer: PChar; Out Value; ValueType: TFloatValue): Boolean;
Function TextToFloat(Buffer: PChar; Out Value; ValueType: TFloatValue; Const FormatSettings: TFormatSettings): Boolean;
{$IF SIZEOF(CHAR)=2}
Function TextToFloat(Buffer: PAnsiChar; Out Value; ValueType: TFloatValue): Boolean;
Function TextToFloat(Buffer: PAnsiChar; Out Value; ValueType: TFloatValue; Const FormatSettings: TFormatSettings): Boolean;
{$ENDIF}
Function FloatToText(Buffer: PWideChar; Value: Extended; format: TFloatFormat; Precision, Digits: Integer): Longint;
Function FloatToText(Buffer: PWideChar; Value: Extended; format: TFloatFormat; Precision, Digits: Integer; Const FormatSettings: TFormatSettings): Longint;
Function FloatToText(Buffer: PAnsiChar; Value: Extended; format: TFloatFormat; Precision, Digits: Integer): Longint;
Function FloatToText(Buffer: PAnsiChar; Value: Extended; format: TFloatFormat; Precision, Digits: Integer; Const FormatSettings: TFormatSettings): Longint;
Function FloatToDateTime (Const Value : Extended) : TDateTime;
{ The amount nearest to Value, computed from its exact value (halves to even). An assignment of a Double variable
  to a Currency multiplies as a Double first: 100000000000001 becomes 100000000000000.9984. }
Function FloatToCurr (Const Value : Extended) : Currency;
function TryFloatToCurr(const Value: Extended; var AResult: Currency): Boolean;
{ The Double nearest to an amount. FloatToAmount gives the amount back when it is whole or below 549755813888 (2^39);
  above that a Double has no room for four decimals and may give another (CurrFitsFloat). }
function CurrToFloat(const Value: Currency): Double;
{ The amount a Double stands for: the one with the fewest digits, 15 or more, that is written as this Double. Above
  549755813888 (2^39) several amounts are the same Double, and FloatToCurr gives the one nearest to its binary value:
  8069863259336.4004 for 8069863259336.4. Below it, and for a Double that is no amount, the result is that of
  FloatToCurr; an EConvertError when Value is out of range. }
function FloatToAmount(const Value: Double): Currency;
{ Whether FloatToAmount(CurrToFloat(Value)) is Value }
function CurrFitsFloat(const Value: Currency): Boolean;
{ For a decimal text S that has also been read as the Double Value: True, and the amount, only when S is an amount (at
  most four decimals, within a Currency) that Value does not give back. Answers from Value alone for nearly all. }
function TryCurrBeyondFloat(const S: string; const Value: Double; out AResult: Currency;
  const FormatSettings: TFormatSettings): Boolean;

Function CurrToStr(Value: Currency): string;
Function CurrToStr(Value: Currency; Const FormatSettings: TFormatSettings): string;
function StrToCurr(const S: string): Currency;
function StrToCurr(const S: string; Const FormatSettings: TFormatSettings): Currency;
function TryStrToCurr(const S: string;Out Value : Currency): Boolean;
function TryStrToCurr(const S: string;Out Value : Currency; Const FormatSettings: TFormatSettings): Boolean;
function StrToCurrDef(const S: string; Default : Currency): Currency;
function StrToCurrDef(const S: string; Default : Currency; Const FormatSettings: TFormatSettings): Currency;

Function FloatToTextFmt(Buffer: PChar; Value: Extended; format: PChar; const FormatSettings : TFormatSettings): Integer;
Function FloatToTextFmt(Buffer: PChar; Value: Extended; format: PChar): Integer;
Procedure FloatToDecimal(Out Result: TFloatRec; const Value; ValueType: TFloatValue; Precision, Decimals : integer);
Procedure FloatToDecimal(Out Result: TFloatRec; Value: Extended; Precision, Decimals : integer);
{ Value as text by a format string (#,##0.00).
  Unlike Delphi: a Double is rounded as the number you see - 1.005 with two decimals is 1.01 (Delphi rounds the
  binary value: 1.00). For a number that is shown; for one that is kept use FloatToStoredStr. }
Function FormatFloat(Const Format : String; Value : Extended) : String;
Function FormatFloat(Const Format : String; Value : Extended; Const FormatSettings: TFormatSettings) : String;

function FormatCurr(const Format: string; Value: Currency): string;
Function FormatCurr(const Format: string; Value: Currency; Const FormatSettings: TFormatSettings): string;

{ A decimal number by a format of FormatFloat, to its last digit: ADigits (no point, no sign) times ten to AExponent.
  FormatCurr, FormatBCD and TDecimal.Format write with it.
  Halves are rounded away from zero, by the digits given: 1.005 with 0.00 is 1.01, as FormatFloat writes it.
  The section is that of the number before it is rounded: -0.004 with 0.00;(0.00) is (0.00). Without a section of its
  own a number rounded to nothing has no sign: 0.00. An empty format writes all the digits, never an exponent. }
function FormatDecimalDigits(const AFormat, ADigits: string; AExponent: Integer; ANegative: Boolean;
  const ASettings: TFormatSettings): string; overload;
{ the same, with ACount digits at ADigits }
function FormatDecimalDigits(const AFormat: string; ADigits: PChar; ACount, AExponent: Integer; ANegative: Boolean;
  const ASettings: TFormatSettings): string; overload;

function StrToBool(const S: string): Boolean;
function StrToBool(const S: string; Const FormatSettings: TFormatSettings): Boolean;
function BoolToStr(B: Boolean;UseBoolStrs:Boolean=False): string;
function BoolToStr(B: Boolean;const TrueS,FalseS:string): string; inline;
function StrToBoolDef(const S: string; Default: Boolean): Boolean;
function StrToBoolDef(const S: string; Default: Boolean; Const FormatSettings: TFormatSettings): Boolean;
function TryStrToBool(const S: string; out Value: Boolean): Boolean;
function TryStrToBool(const S: string; out Value: Boolean; Const FormatSettings: TFormatSettings): Boolean;

function LastDelimiter(const Delimiters, S: string): SizeInt;
function StringReplace(const S, OldPattern, NewPattern: Ansistring;  Flags: TReplaceFlags; Out aCount : Integer): ansistring;
function StringReplace(const S, OldPattern, NewPattern: Ansistring;  Flags: TReplaceFlags): ansistring;
Function IsDelimiter(const Delimiters, S: string; Index: SizeInt): Boolean;

function SScanf(const s: string; const fmt : string;const Pointers : array of Pointer) : Integer;

{// MBCS Functions. No MBCS yet, so mostly these are calls to the regular counterparts.}
Type
  TMbcsByteType = (mbSingleByte, mbLeadByte, mbTrailByte);

Function ByteType(const S: string; Index: SizeUInt): TMbcsByteType;
Function StrByteType(Str: PAnsiChar; Index: SizeUInt): TMbcsByteType; overload;
{ The PWideChar versions are over UTF-16: a pair of surrogates is one character. Index is that of the first
  character from 1, as in Delphi; StrCharLength is in bytes, 2 or 4. }
Function StrByteType(Str: PWideChar; Index: Cardinal): TMbcsByteType; overload;
Function ByteToCharLen(const S: string; MaxLen: SizeInt): SizeInt;
Function CharToByteLen(const S: string; MaxLen: SizeInt): SizeInt;
Function ByteToCharIndex(const S: string; Index: SizeInt): SizeInt;
Function StrCharLength(const Str: PAnsiChar): SizeInt; overload;
Function StrCharLength(const Str: PWideChar): Integer; overload;
function StrNextChar(const Str: PAnsiChar): PAnsiChar; overload;
function StrNextChar(const Str: PWideChar): PWideChar; overload;
function IsLeadChar(C: AnsiChar): Boolean; inline; overload;
function IsLeadChar(B: Byte): Boolean; inline; overload;


const
  SwitchChars = ['/','-'];

Type
  TSysCharSet = Set of AnsiChar;
  PSysCharSet = ^TSysCharSet;

  TCmdLineSwitchType = (clstValueNextParam, clstValueAppended);
  TCmdLineSwitchTypes = Set of TCmdLineSwitchType;

Function FindCmdLineSwitch(const Switch: string; const Chars: TSysCharSet; IgnoreCase: Boolean): Boolean;
Function FindCmdLineSwitch(const Switch: string; IgnoreCase: Boolean): Boolean;
Function FindCmdLineSwitch(const Switch: string): Boolean;
function FindCmdLineSwitch(const Switch: string; var Value: string; IgnoreCase: Boolean = True; const SwitchTypes: TCmdLineSwitchTypes = [clstValueNextParam, clstValueAppended]): Boolean;

function WrapText(const Line, BreakStr: string; const BreakChars: TSysCharSet;  MaxCol: Integer): string;
function WrapText(const Line: string; MaxCol: Integer): string;


{==============================================================================}
{   extra functions                                                            }
{==============================================================================}

function LeftStr(const S: string; Count: integer): string;
function RightStr(const S: string; Count: integer): string;
function BCDToInt(Value: integer): integer;

Type
  {==============================================================================}
  {   TStringBuilder                                                             }
  {==============================================================================}

  // Ansi version implementation

{$MACRO ON}
{$UNDEF SBUNICODE}
{$define SBChar:=AnsiChar}
{$define SBString:=AnsiString}
{$define TSBCharArray:=Array of SBChar}
{$define PSBChar:=PAnsiChar}
{$define SBRAWString:=RawByteString}
{$define TGenericStringBuilder:=TAnsiStringBuilder}

{$i System.SysUtils.StringBuilderH.inc}
{$undef SBChar}
{$undef SBString}
{$undef TSBCharArray}
{$undef PSBChar}
{$undef SBRAWString}
{$undef TGenericStringBuilder}

// Unicode version implementation

{$define SBUNICODE}
{$define SBChar:=WideChar}
{$define SBString:=UnicodeString}
{$define TSBCharArray:=Array of SBChar}
{$define PSBChar:=PWideChar}
{$define SBRAWString:=UnicodeString}
{$define TGenericStringBuilder:=TUnicodeStringBuilder}
{$i System.SysUtils.StringBuilderH.inc}
{$undef SBChar}
{$undef SBString}
{$undef TSBCharArray}
{$undef PSBChar}
{$undef SBRAWString}
{$undef TGenericStringBuilder}
{$undef SBUNICODE}

Type
{$IF SIZEOF(CHAR)=1}
  TStringBuilder = TAnsiStringBuilder;
{$ELSE}
  TStringBuilder = TUnicodeStringBuilder;
{$ENDIF}

function SafeFormat (const Fmt: AnsiString;const Args: array of const; const FormatSettings: TFormatSettings): UTF8String; overload;
function SafeFormat (const Fmt: AnsiString;const Args: array of const): UTF8String; overload;

type
   TProc = reference to procedure;
   TProc<T1> = reference to procedure(Arg1: T1);
   TProc<T1, T2> = reference to procedure(Arg1: T1; Arg2: T2);
   TProc<T1, T2, T3> = reference to procedure(Arg1: T1; Arg2: T2; Arg3: T3);
   TProc<T1, T2, T3, T4> = reference to procedure(Arg1: T1; Arg2: T2; Arg3: T3; Arg4: T4);

   TFunc<TResult> = reference to function: TResult;
   TFunc<T1, TResult> = reference to function(Arg1: T1): TResult;
   TFunc<T1, T2, TResult> = reference to function(Arg1: T1; Arg2: T2): TResult;
   TFunc<T1, T2, T3, TResult> = reference to function(Arg1: T1; Arg2: T2; Arg3: T3): TResult;
   TFunc<T1, T2, T3, T4, TResult> = reference to function(Arg1: T1; Arg2: T2; Arg3: T3; Arg4: T4): TResult;

   TPredicate<T> = reference to function(Arg1: T): Boolean;

type
   { some helpful data types }

   THandle = System.THandle;

   { a module is System's pointer-sized one, not the API binding's (elsewhere than Windows a THandle is 32 bits) }
   HMODULE = System.HMODULE;

   { Delphi's unit has the name, and code qualifies it (System.SysUtils.TBytes): System's type, not another one }
   TBytes = System.TBytes;

   TProcedure = procedure;

   TFileName = type string;

   TIntegerSet = Set of 0..SizeOf(Integer)*8-1;

   LongRec = packed record
      case Integer of
        0 : (Lo,Hi : Word);
        1 : (Bytes : Array[0..3] of Byte);
   end;

   WordRec = packed record
     Lo,Hi : Byte;
   end;

   Int64Rec = packed record
      case integer of
        0 : (Lo,Hi : Cardinal);
        1 : (Words : Array[0..3] of Word);
        2 : (Bytes : Array[0..7] of Byte);
   end;

   Int128Rec = System.Int128Rec;

   OWordRec = packed record
      case integer of
        0 : (Lo,Hi : QWord);
        1 : (DWords : Array[0..3] of DWord);
        2 : (Words : Array[0..7] of Word);
        3 : (Bytes : Array[0..15] of Byte);
   end;

   PByteArray = ^TByteArray;
   TByteArray = Array[0..32767] of Byte;

   PWordarray = ^TWordArray;
   TWordArray = array[0..16383] of Word;

   { exceptions }
   Exception = class(TObject)
    private
      fmessage : string;
      fhelpcontext : longint;
      fdiagnosticcontext: TObject;
      fstackinfo: Pointer;
      finnerexception: Exception;
      class procedure TakeHandledException(E: Exception); static;
      procedure SetDiagnosticContext(Value: TObject);
      function GetStackTrace: string;
    public
      { Delphi's stack trace hooks: a crash reporter installs them. The
        argument of GetExceptionStackInfoProc is the exception record in
        Delphi; it is nil here. }
      class var GetExceptionStackInfoProc: function(P: Pointer): Pointer;
      class var GetStackInfoStringProc: function(Info: Pointer): string;
      class var CleanUpStackInfoProc: procedure(Info: Pointer);
      procedure AfterConstruction; override;
      property StackTrace: string read GetStackTrace;
      property StackInfo: Pointer read fstackinfo;
      destructor Destroy; override;
      constructor Create(const msg : string);
      constructor CreateFmt(const msg : string; const args : array of const);
      constructor CreateRes(ResString: PResStringRec);
      constructor CreateResFmt(ResString: PResStringRec; const Args: array of const);
      constructor CreateHelp(const Msg: string; AHelpContext: Longint);
      constructor CreateFmtHelp(const Msg: string; const Args: array of const;
        AHelpContext: Longint);
      constructor CreateResHelp(ResString: PResStringRec; AHelpContext: Longint);
      constructor CreateResFmtHelp(ResString: PResStringRec; const Args: array of const;
        AHelpContext: Longint);
      Function ToString : RTLString; override;

      { The first cause: the innermost of the InnerExceptions, or the exception itself. }
      function GetBaseException : Exception;virtual;
      property BaseException: Exception read GetBaseException;
      { What was being handled when RaiseOuterException raised this one; nil otherwise. Freed with this exception. }
      property InnerException: Exception read finnerexception;
      { In an except block: raises E with the exception being handled as its InnerException. Outside of one, a plain raise. }
      class procedure RaiseOuterException(E: Exception); static;
      class procedure ThrowOuterException(E: Exception); static;

      property HelpContext : longint read fhelpcontext write fhelpcontext;
      property Message : string read fmessage write fmessage;
      { Owned by the exception, including after AcquireExceptionObject. }
      property DiagnosticContext: TObject read fdiagnosticcontext write SetDiagnosticContext;
   end;

   ExceptClass = class of Exception;

   EExternal = class(Exception)
   { OS-provided exception record is stored on stack and has very limited lifetime.
     Therefore store a complete copy. }
{$IFDEF MSWINDOWS}
   private
     FExceptionRecord: TExceptionRecord;
     function GetExceptionRecord: PExceptionRecord;
   public
     property ExceptionRecord : PExceptionRecord read GetExceptionRecord;
{$ENDIF}
   end;

   { integer math exceptions }
   EIntError    = Class(EExternal);
   EDivByZero   = Class(EIntError);
   ERangeError  = Class(EIntError);
   EIntOverflow = Class(EIntError);

   { General math errors }
   EMathError  = Class(EExternal);
   EInvalidOp  = Class(EMathError);
   EZeroDivide = Class(EMathError);
   EOverflow   = Class(EMathError);
   EUnderflow  = Class(EMathError);

   { Run-time and I/O Errors }
   EInOutError = class(Exception)
     public
       ErrorCode : Integer;
   end;

   EHeapMemoryError = class(Exception)
     procedure FreeInstance;override;
   end;

   EHeapException = EHeapMemoryError;

   EExternalException = class(EExternal);
   EInvalidPointer  = Class(EHeapMemoryError);
   EOutOfMemory     = Class(EHeapMemoryError);
   EInvalidCast = Class(Exception);
   EVariantError = Class(Exception)
     ErrCode : longint;
     Constructor CreateCode(Code : Longint);
   end;

   EAccessViolation = Class(EExternal);
   EBusError = Class(EAccessViolation);
   EPrivilege = class(EExternal);
   EStackOverflow = class(EExternal);
   EControlC = class(EExternal);

   { String conversion errors }
   EConvertError = class(Exception);
   EFormatError = class(Exception);

   { Other errors }
   EAbort           = Class(Exception);
   EAbstractError   = Class(Exception);
   EAssertionFailed = Class(Exception);
   EObjectCheck     = Class(Exception);
   EThreadError     = Class(Exception);
   ESigQuit         = Class(Exception);

   EPropReadOnly = class(Exception);
   EPropWriteOnly = class(Exception);

   EIntfCastError = class(Exception);
   EInvalidContainer = class(Exception);
   EInvalidInsert = class(Exception);

   EPackageError = class(Exception);
   ECFError = class(Exception);

   EOSError = class(Exception)
   public
     ErrorCode: Longint;
   end;

   ESafecallException = class(Exception);
   ENoThreadSupport = Class(Exception);
   ENoWideStringSupport = Class(Exception);
   ENoDynLibsSupport = class(Exception);

   EProgrammerNotFound = class(Exception);

   EMonitor = class(Exception);
   EMonitorLockException = class(EMonitor);
   ENoMonitorSupportException = class(EMonitor);

   EObjectDisposed = class(Exception);

   ENotImplemented = class(Exception);

   EArgumentException = class(Exception);
   EArgumentOutOfRangeException = class(EArgumentException);
   EArgumentNilException = class(EArgumentException);

   EPathTooLongException = class(Exception);
   ENotSupportedException = class(Exception);
   EDirectoryNotFoundException = class(Exception);
   EFileNotFoundException = class(Exception);
   EPathNotFoundException = class(Exception);

   EInOutArgumentException = class(EArgumentException)
   public
     Path: string;
     constructor Create(const aMsg, aPath: string); overload;
     constructor CreateRes(ResStringRec: PResStringRec; const aPath: string); overload;
     constructor CreateFmt(const fmt : string;  const args : array of const; const aPath : String); overload;
   end;

   EInvalidOpException = class(Exception);

   ENoConstructException = class(Exception);
   EListError = Class(Exception);

   EOperationCancelled = class(Exception);

   { Exception handling routines }
   function ExceptObject: TObject;
   function ExceptAddr: CodePointer;
   { The address to look the line of an exception up with (BackTraceStrFunc). Line lookup takes a return address,
     whose line is the one before it; a hardware exception's address is the instruction itself, which may be the
     first of its line }
   function ExceptionLineAddress(ExceptObject: TObject; ExceptAddr: CodePointer): CodePointer;
   function ExceptFrameCount: Longint;
   function ExceptFrames: PCodePointer;
   function ExceptionErrorMessage(ExceptObject: TObject; ExceptAddr: Pointer;
                                  Buffer: PAnsiChar; Size: Integer): Integer;
   procedure ShowException(ExceptObject: TObject; ExceptAddr: Pointer);
   procedure Abort;
   procedure OutOfMemoryError;
   procedure ListIndexError(aIndex,aMax: Integer; aObj: TObject);
   function ListIndexErrorMsg(aIndex, aMaxIndex: SizeInt; const aListObjName: string): string; overload;
   function ListIndexErrorMsg(aIndex, aMaxIndex: SizeInt; aListObj: TObject): string; overload;
   procedure RangeIndexError(aIndex, aMaxIndex: SizeInt; aListObj: TObject);

Type
   TBeepHandler = Procedure;

Var
   OnBeep : TBeephandler = Nil;

   procedure Beep;
   function SysErrorMessage(ErrorCode: Integer): String;

Type
   TCreateGUIDFunc = Function(Out GUID : TGUID) : Integer;

Var
   OnCreateGUID : TCreateGUIDFunc = Nil;
   Function CreateGUID(out GUID : TGUID) : Integer;

type
  TTerminateProc = Function: Boolean;

  procedure AddTerminateProc(TermProc: TTerminateProc);
  function CallTerminateProcs: Boolean;

SYSUTILS_GENERIC function IfThen<T>(val:boolean;const iftrue:T; const iffalse:T) :T; inline; overload;
SYSUTILS_GENERIC function Exchange<T>(var target:T; const newvalue:T) :T; inline;
SYSUTILS_GENERIC function Extract<T>(var from: T) :T;inline;overload;
SYSUTILS_GENERIC procedure Swap<T>(var lhs,rhs: T);inline;overload;

Var
   OnShowException : Procedure (Msg : ShortString);

Const
   HexDisplayPrefix : string = '$';

const
// commenting is VP fix. These idents are in a different unit there.
  PathDelim={System.}DirectorySeparator;
  DriveDelim={System.}DriveSeparator;
  PathSep={System.}PathSeparator;
  MAX_PATH={System.}MaxPathLen;

Type
   TFileRec=FileRec;
   TTextRec=TextRec;


  { Read PAnsiChar handling functions declaration }
  {
    *********************************************************************
    Copyright (C) 1997, 1998 Gertjan Schouten

    See the file COPYING.FPC, included in this distribution,
    for details about the copyright.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

 **********************************************************************

    System Utilities For Free Pascal
}

{ shared with strings unit }
function StrLen(p:PAnsiChar):sizeint;external name 'FPC_PCHAR_LENGTH';overload;
function StrCopy(dest,source : PAnsiChar) : PAnsiChar;overload;
function StrLCopy(dest,source : PAnsiChar;maxlen : SizeInt) : PAnsiChar;overload;
function StrECopy(dest,source : PAnsiChar) : PAnsiChar;
function StrEnd(p : PAnsiChar) : PAnsiChar;
function StrCat(dest,source : PAnsiChar) : PAnsiChar;
function StrComp(str1,str2 : PAnsiChar) : SizeInt; {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
function StrLComp(str1,str2 : PAnsiChar;l : SizeInt) : SizeInt;
function StrIComp(str1,str2 : PAnsiChar) : SizeInt;
function StrMove(dest,source : PAnsiChar;l : SizeInt) : PAnsiChar; overload;
function StrLCat(dest,source : PAnsiChar;l : SizeInt) : PAnsiChar;
function StrScan(p : PAnsiChar;c : AnsiChar) : PAnsiChar; overload;
function StrRScan(p : PAnsiChar;c : AnsiChar) : PAnsiChar;
function StrLower(p : PAnsiChar) : PAnsiChar;
function StrUpper(p : PAnsiChar) : PAnsiChar;
function StrLIComp(str1,str2 : PAnsiChar;l : SizeInt) : SizeInt;
function StrPos(str1,str2 : PAnsiChar) : PAnsiChar;
function TextPos(Str,SubStr : PAnsiChar) : PAnsiChar;
function StrNew(p : PAnsiChar) : PAnsiChar; overload;

{ Different from strings unit - ansistrings or different behaviour }
function StrPas(Str: PAnsiChar): string;overload;
function StrPCopy(Dest: PAnsiChar; Const Source: RawByteString): PAnsiChar;overload;
function StrPLCopy(Dest: PAnsiChar; Const Source: RawByteString; MaxLen: SizeUInt): PAnsiChar;overload;
{ A buffer of Size 8-bit characters. StrAlloc, as Delphi's, is one of Size PChar characters (WideStrAlloc). }
function AnsiStrAlloc(Size: cardinal): PAnsiChar;
procedure StrDispose(Str: PAnsiChar);
function StrBufSize(Str: PAnsiChar): Cardinal;

  { MCBS functions }
  {
    *********************************************************************
    Copyright (C) 2002 by Florian Klaempfl

    See the file COPYING.FPC, included in this distribution,
    for details about the copyright.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

 **********************************************************************}

function AnsiCompareFileName(const S1, S2 : string) : SizeInt;
Function SameFileName(const S1, S2: string): Boolean;
function AnsiLowerCaseFileName(const s : string) : string;
function AnsiUpperCaseFileName(const s : string) : string;
function AnsiPos(const substr,s : string) : SizeInt;
function AnsiStrPos(str,substr : PAnsiChar) : PAnsiChar; overload;
function AnsiStrPos(Str, SubStr: PWideChar): PWideChar; overload;
function AnsiStrRScan(Str : PAnsiChar;Chr : AnsiChar) : PAnsiChar; overload;
function AnsiStrRScan(Str: PWideChar; Chr: WideChar): PWideChar; overload;
function AnsiStrScan(Str : PAnsiChar;Chr: AnsiChar) : PAnsiChar; overload;
function AnsiStrScan(Str : PWideChar;Chr: WideChar) : PWideChar; overload; inline;
function HashName(Name: PAnsiChar): LongWord;

function BytesOf(const Val: RawByteString): TBytes;
function BytesOf(const Val: AnsiChar): TBytes;

Function CharInSet(Ch: AnsiChar;Const CSet : TSysCharSet) : Boolean; inline;
  {
    *********************************************************************
    Copyright (C) 2012 Paul Ishenin,
    member of the Free Pascal Development Team

    See the file COPYING.FPC, included in this distribution,
    for details about the copyright.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.
    *********************************************************************
}

function CodePageToCodePageName(cp: TSystemCodePage): AnsiString;
function CodePageNameToCodePage(const cpname: AnsiString): TSystemCodePage;

  { wide string functions }
  {
    *********************************************************************
    Copyright (C) 2002 by Florian Klaempfl

    See the file COPYING.FPC, included in this distribution,
    for details about the copyright.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.
    *********************************************************************
}

function Trim(const S: widestring): widestring;{$ifdef SYSUTILSINLINE}inline;{$endif}
function TrimLeft(const S: widestring): widestring;{$ifdef SYSUTILSINLINE}inline;{$endif}
function TrimRight(const S: widestring): widestring;{$ifdef SYSUTILSINLINE}inline;{$endif}

function WideUpperCase(const s : WideString) : WideString;{$ifdef SYSUTILSINLINE}inline;{$endif}
function WideLowerCase(const s : WideString) : WideString;{$ifdef SYSUTILSINLINE}inline;{$endif}
function WideCompareStr(const s1, s2 : WideString) : PtrInt;{$ifdef SYSUTILSINLINE}inline;{$endif}
function WideSameStr(const s1, s2 : WideString) : Boolean;{$ifdef SYSUTILSINLINE}inline;{$endif}
function WideCompareText(const s1, s2 : WideString) : PtrInt;{$ifdef SYSUTILSINLINE}inline;{$endif}
function WideSameText(const s1, s2 : WideString) : Boolean;{$ifdef SYSUTILSINLINE}inline;{$endif}

Function WideFormat (Const Fmt : WideString; const Args : Array of const) : WideString;
Function WideFormat (Const Fmt : WideString; const Args : Array of const; Const FormatSettings: TFormatSettings) : WideString;
Function WideFormatBuf (Var Buffer; BufLen : Cardinal; Const Fmt; fmtLen : Cardinal; Const Args : Array of const) : Cardinal;
Function WideFormatBuf (Var Buffer; BufLen : Cardinal; Const Fmt; fmtLen : Cardinal; Const Args : Array of const; Const FormatSettings: TFormatSettings) : Cardinal;
Procedure WideFmtStr(Var Res: WideString; Const Fmt : WideString; Const args: Array of const);
Procedure WideFmtStr(Var Res: WideString; Const Fmt : WideString; Const args: Array of const; Const FormatSettings: TFormatSettings);

function StrLen(p: pwidechar): sizeint; external name 'FPC_PWIDECHAR_LENGTH'; overload;

function StrCopy(Dest, Source: PWideChar): PWideChar; overload;
function StrLCopy(Dest,Source: PWideChar; MaxLen: SizeInt): PWideChar; overload;
Function CharInSet(Ch:WideChar;Const CSet : TSysCharSet) : Boolean;
function WideStringReplace(const S, OldPattern, NewPattern: WideString;  Flags: TReplaceFlags): WideString;
function WideStringReplace(const S, OldPattern, NewPattern: WideString;  Flags: TReplaceFlags; Out aCount : Integer): WideString;
function IsLeadChar(Ch: WideChar): Boolean; inline; overload;

  { unicode string functions }
  {
    *********************************************************************
    Copyright (C) 2002 by Florian Klaempfl

    See the file COPYING.FPC, included in this distribution,
    for details about the copyright.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.
    *********************************************************************
}

type
  TUnicodeCharArray = array of UnicodeChar;

function Trim(const S: unicodestring): unicodestring; {$ifdef SYSUTILSINLINE}inline;{$endif}
function TrimLeft(const S: unicodestring): unicodestring; {$ifdef SYSUTILSINLINE}inline;{$endif}
function TrimRight(const S: unicodestring): unicodestring; {$ifdef SYSUTILSINLINE}inline;{$endif}

function UpperCase(const s: UnicodeString): UnicodeString; overload;
function LowerCase(const s: UnicodeString): UnicodeString; overload;
{ Delphi has none for a Char, which goes there as a string: A..Z only. Without this one the LowerCase of the System unit takes
  it, which knows the case of every letter, unlike UpperCase. }
function LowerCase(c: UnicodeChar): UnicodeString; overload;

function UnicodeUpperCase(const s : UnicodeString) : UnicodeString;{$ifdef SYSUTILSINLINE}inline;{$endif}
function UnicodeLowerCase(const s : UnicodeString) : UnicodeString;{$ifdef SYSUTILSINLINE}inline;{$endif}
function UnicodeCompareStr(const s1, s2 : UnicodeString) : PtrInt;{$ifdef SYSUTILSINLINE}inline;{$endif}
function UnicodeSameStr(const s1, s2 : UnicodeString) : Boolean;{$ifdef SYSUTILSINLINE}inline;{$endif}
function UnicodeCompareText(const s1, s2 : UnicodeString) : PtrInt;{$ifdef SYSUTILSINLINE}inline;{$endif}
function UnicodeSameText(const s1, s2 : UnicodeString) : Boolean;
{ Every character of the range is printable ASCII ($20..$7E).  Such text
  compares, uppercases and searches by ASCII rules under every locale
  (checked against CompareStringW and LCMapStringW on Win64 for every such
  character and pair, tr-TR and az-Latn included), so the case-insensitive
  routines need no locale call for it. }
function UnicodeIsPlainAscii(P: PWideChar; Len: SizeInt): Boolean;
{ AnsiSameText of two ranges of Len characters: plain-ASCII ranges by ASCII
  case folding, anything else through the locale (widestringmanager). }
function UnicodeSameTextBuffer(P1, P2: PWideChar; Len: SizeInt): Boolean;

Function UnicodeFormat (Const Fmt : UnicodeString; const Args : Array of const) : UnicodeString;
Function UnicodeFormat (Const Fmt : UnicodeString; const Args : Array of const; Const FormatSettings: TFormatSettings) : UnicodeString;
{ In the product Unicode RTL an ordinary SysUtils.Format call must keep the
  Delphi String ABI.  The explicit AnsiString overload remains available for
  callers that deliberately format byte strings. }
Function Format (Const Fmt : UnicodeString; const Args : Array of const) : UnicodeString;
Function Format (Const Fmt : UnicodeString; const Args : Array of const; Const FormatSettings: TFormatSettings) : UnicodeString;
Function UnicodeFormatBuf (Var Buffer; BufLen : Cardinal; Const Fmt; fmtLen : Cardinal; Const Args : Array of const) : Cardinal;
Function UnicodeFormatBuf (Var Buffer; BufLen : Cardinal; Const Fmt; fmtLen : Cardinal; Const Args : Array of const; Const FormatSettings: TFormatSettings) : Cardinal;
Procedure UnicodeFmtStr(Var Res: UnicodeString; Const Fmt : UnicodeString; Const args: Array of const);
Procedure UnicodeFmtStr(Var Res: UnicodeString; Const Fmt : UnicodeString; Const args: Array of const; Const FormatSettings: TFormatSettings);

function StrMove(dest,source : PWideChar;l : SizeInt) : PWideChar; overload;
function StrPLCopy(Dest: PWideChar; const Source: UnicodeString; MaxLen: SizeUInt): PWideChar; overload;
function StrPCopy(Dest: PWideChar; const Source: UnicodeString): PWideChar; overload;
function StrScan(P: PWideChar; C: WideChar): PWideChar; overload;
function strnew(p : PWideChar) : PWideChar; overload;

function StrPas(Str: PWideChar): UnicodeString;overload;

function strecopy(dest,source : pwidechar) : pwidechar;
function strend(p : pwidechar) : pwidechar;
function strcat(dest,source : pwidechar) : pwidechar;
function strcomp(str1,str2 : pwidechar) : SizeInt;
function strlcomp(str1,str2 : pwidechar;l : SizeInt) : SizeInt;
function stricomp(str1,str2 : pwidechar) : SizeInt;
function strlcat(dest,source : pwidechar;l : SizeInt) : pwidechar;
function strrscan(p : pwidechar;c : widechar) : pwidechar;
function strlower(p : pwidechar) : pwidechar;
function strupper(p : pwidechar) : pwidechar;
function strlicomp(str1,str2 : pwidechar;l : SizeInt) : SizeInt;
function strpos(str1,str2 : pwidechar) : pwidechar;
function TextPos(Str,SubStr : PWideChar) : PWideChar; overload;

{ Size and StrBufSize are in characters }
function WideStrAlloc(size: cardinal): pwidechar;
function StrAlloc(Size: cardinal): PChar;
function StrBufSize(str: pwidechar): Cardinal;
procedure StrDispose(str: pwidechar);


function BytesOf(const Val: UnicodeString): TBytes; overload;
{ Delphi's: the UTF-8 text of A up to its first zero byte (a C buffer) }
function UTF8ArrayToString(const A: array of Byte): UnicodeString;
function BytesOf(const Val: WideChar): TBytes; overload;
function StringOf(const Bytes: TBytes): UnicodeString;
function WideBytesOf(const Value: UnicodeString): TBytes;
function WideStringOf(const Value: TBytes): UnicodeString;
function ByteLength(const S: UnicodeString): Integer;
function UnicodeStringReplace(const S, OldPattern, NewPattern: UnicodeString;  Flags: TReplaceFlags): UnicodeString;
function UnicodeStringReplace(const S, OldPattern, NewPattern: UnicodeString;  Flags: TReplaceFlags; Out aCount : Integer): UnicodeString;
function StringReplace(const S, OldPattern, NewPattern: UnicodeString;  Flags: TReplaceFlags): UnicodeString;
function StringReplace(const S, OldPattern, NewPattern: UnicodeString;  Flags: TReplaceFlags; Out aCount : Integer): UnicodeString;
// Needed to avoid "cannot determine overload"
function StringReplace(const S : UnicodeString; OldPattern, NewPattern: WideChar;  Flags: TReplaceFlags): UnicodeString;
  {
    *********************************************************************
    Copyright (C) 2012 Paul Ishenin,
    member of the Free Pascal Development Team

    See the file COPYING.FPC, included in this distribution,
    for details about the copyright.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.
    *********************************************************************
}

type
  EEncodingError = class(Exception);

  { TEncoding }

  TEncoding = class
  strict private
    type
      TStandardEncoding = (
        seAnsi,
        seAscii,
        seUnicode,
        seBigEndianUnicode,
        seUTF7,
        seUTF8);
      TCreateEncodingProc = function: TEncoding; // "case Se of" or the like is simpler but would link all encodings into the executable.
    Class Var
      FStandardEncodings: array[TStandardEncoding] of TEncoding;
      FSystemEncodingsList: TEncoding;
      FStandardEncodingsGone: Boolean;
    var
      FNext: TEncoding;
    class function GetStandard(Se: TStandardEncoding; Ctr: TCreateEncodingProc): TEncoding; static;
    class function CreateANSI: TEncoding; static;
    class function GetANSI: TEncoding; static; inline;
    class function CreateASCII: TEncoding; static;
    class function GetASCII: TEncoding; static; inline;
    class function CreateBigEndianUnicode: TEncoding; static;
    class function GetBigEndianUnicode: TEncoding; static; inline;
    class function GetDefault: TEncoding; static;
    class function GetSystemEncoding: TEncoding; static;
    class function CreateUnicode: TEncoding; static;
    class function GetUnicode: TEncoding; static; inline;
    class function CreateUTF7: TEncoding; static;
    class function GetUTF7: TEncoding; static; inline;
    class function CreateUTF8: TEncoding; static;
    class function GetUTF8: TEncoding; static; inline;

    class destructor Destroy;
  strict protected
    FIsSingleByte: Boolean;
    FMaxCharSize: Integer;
    function GetByteCount(Chars: PUnicodeChar; CharCount: Integer): Integer; overload; virtual; abstract;
    function GetBytes(Chars: PUnicodeChar; CharCount: Integer; Bytes: PByte; ByteCount: Integer): Integer; overload; virtual; abstract;
    function GetCharCount(Bytes: PByte; ByteCount: Integer): Integer; overload; virtual; abstract;
    function GetChars(Bytes: PByte; ByteCount: Integer; Chars: PUnicodeChar; CharCount: Integer): Integer; overload; virtual; abstract;
    function GetAnsiBytes(Chars: PAnsiChar; CharCount: Integer): TBytes; virtual; abstract;
    function GetAnsiString(Bytes: PByte; ByteCount: Integer): ansistring; virtual; abstract;
    function GetCodePage: Cardinal; virtual; abstract;
    function GetEncodingName: UnicodeString; virtual; abstract;
    { Delphi's: the IANA charset name of CodePage }
    function GetMIMEName: UnicodeString; virtual;
  public
    function Clone: TEncoding; virtual;
    class function Convert(Source, Destination: TEncoding; const Bytes: TBytes): TBytes; overload;
    class function Convert(Source, Destination: TEncoding; const Bytes: TBytes; StartIndex, Count: Integer): TBytes; overload;
    class function IsStandardEncoding(AEncoding: TEncoding): Boolean; static;
    class function GetBufferEncoding(const Buffer: TBytes; var AEncoding: TEncoding): Integer; overload; static;
    class function GetBufferEncoding(const Buffer: TBytes; var AEncoding: TEncoding;
      ADefaultEncoding: TEncoding): Integer; overload; static;
    function GetByteCount(const Chars: TUnicodeCharArray): Integer; overload;
    function GetByteCount(const Chars: TUnicodeCharArray; CharIndex, CharCount: Integer): Integer; overload;
    function GetByteCount(const S: UnicodeString): Integer; overload;
    function GetByteCount(const S: UnicodeString; CharIndex, CharCount: Integer): Integer; overload;
    function GetBytes(const Chars: TUnicodeCharArray): TBytes; overload;
    function GetBytes(const Chars: TUnicodeCharArray; CharIndex, CharCount: Integer): TBytes; overload;
    function GetBytes(const Chars: TUnicodeCharArray; CharIndex, CharCount: Integer;
      const Bytes: TBytes; ByteIndex: Integer): Integer; overload;
    function GetBytes(const S: UnicodeString): TBytes; overload;
    function GetBytes(const S: UnicodeString; CharIndex, CharCount: Integer;
      const Bytes: TBytes; ByteIndex: Integer): Integer; overload;
    function GetCharCount(const Bytes: TBytes): Integer; overload;
    function GetCharCount(const Bytes: TBytes; ByteIndex, ByteCount: Integer): Integer; overload;
    function GetChars(const Bytes: TBytes): TUnicodeCharArray; overload;
    function GetChars(const Bytes: TBytes; ByteIndex, ByteCount: Integer): TUnicodeCharArray; overload;
    function GetChars(const Bytes: TBytes; ByteIndex, ByteCount: Integer;
      const Chars: TUnicodeCharArray; CharIndex: Integer): Integer; overload;
    class function GetEncoding(CodePage: Integer): TEncoding; overload; static;
    class function GetEncoding(const EncodingName: UnicodeString): TEncoding; overload; static;
    function GetMaxByteCount(CharCount: Integer): Integer; virtual; abstract;
    function GetMaxCharCount(ByteCount: Integer): Integer; virtual; abstract;
    function GetPreamble: TBytes; virtual; abstract;
    function GetString(const Bytes: TBytes): UnicodeString; overload;
    function GetString(const Bytes: TBytes; ByteIndex, ByteCount: Integer): UnicodeString; overload;
    function GetAnsiBytes(const S: Ansistring): TBytes; overload;
    function GetAnsiBytes(const S: Ansistring; CharIndex, CharCount: Integer): TBytes; overload;
    function GetAnsiString(const Bytes: TBytes): ansistring; overload;
    function GetAnsiString(const Bytes: TBytes; ByteIndex, ByteCount:  Integer):ansistring; overload;

    property CodePage: Cardinal read GetCodePage;
    property EncodingName: UnicodeString read GetEncodingName;
    property MIMEName: UnicodeString read GetMIMEName;
    property IsSingleByte: Boolean read FIsSingleByte;

    class property ANSI: TEncoding read GetANSI;
    class property ASCII: TEncoding read GetASCII;
    class property BigEndianUnicode: TEncoding read GetBigEndianUnicode;
    class property Default: TEncoding read GetDefault;
    class property SystemEncoding: TEncoding read GetSystemEncoding;
    class property Unicode: TEncoding read GetUnicode;
    class property UTF7: TEncoding read GetUTF7;
    class property UTF8: TEncoding read GetUTF8;
  end;

  { TMBCSEncoding }

  TMBCSEncoding = class(TEncoding)
  strict private
    FCodePage: Integer;
    FMBToWCharFlags: Integer;
    FWCharToMBFlags: Integer;
    procedure ConvertToBytes(Chars: PUnicodeChar; CharCount: Integer; out Value: RawByteString);
    procedure ConvertToChars(Bytes: PByte; ByteCount: Integer; out Value: UnicodeString);
  strict protected
    function GetByteCount(Chars: PUnicodeChar; CharCount: Integer): Integer; overload; override;
    function GetBytes(Chars: PUnicodeChar; CharCount: Integer; Bytes: PByte; ByteCount: Integer): Integer; overload; override;
    function GetCharCount(Bytes: PByte; ByteCount: Integer): Integer; overload; override;
    function GetChars(Bytes: PByte; ByteCount: Integer; Chars: PUnicodeChar; CharCount: Integer): Integer; overload; override;
    function GetAnsiBytes(Chars: PAnsiChar; CharCount: Integer): TBytes; override;
    function GetAnsiString(Bytes: PByte; ByteCount: Integer): ansistring; override;
    function GetCodePage: Cardinal; override;
    function GetEncodingName: UnicodeString; override;
  public
    constructor Create; overload; virtual;
    constructor Create(ACodePage: Integer); overload; virtual;
    constructor Create(ACodePage, MBToWCharFlags, WCharToMBFlags: Integer); overload; virtual;
    function Clone: TEncoding; override;
    function GetMaxByteCount(CharCount: Integer): Integer; override;
    function GetMaxCharCount(ByteCount: Integer): Integer; override;
    function GetPreamble: TBytes; override;
  end;

  { TUTF7Encoding }

  TUTF7Encoding = class(TMBCSEncoding)
  public
    constructor Create; override;
    function Clone: TEncoding; override;
    function GetMaxByteCount(CharCount: Integer): Integer; override;
    function GetMaxCharCount(ByteCount: Integer): Integer; override;
  end;

  { TUTF8Encoding }

  TUTF8Encoding = class(TUTF7Encoding)
  private
    FNoPreamble: Boolean;
  strict protected
    function GetByteCount(Chars: PUnicodeChar; CharCount: Integer): Integer; overload; override;
    function GetBytes(Chars: PUnicodeChar; CharCount: Integer; Bytes: PByte; ByteCount: Integer): Integer; overload; override;
    function GetCharCount(Bytes: PByte; ByteCount: Integer): Integer; overload; override;
    function GetChars(Bytes: PByte; ByteCount: Integer; Chars: PUnicodeChar; CharCount: Integer): Integer; overload; override;
  public
    constructor Create; override;
    { Delphi's: False makes GetPreamble empty (UTF-8 without a BOM) }
    constructor Create(AEncoderShouldEmitUTF8Identifier: Boolean); overload;
    function Clone: TEncoding; override;
    function GetMaxByteCount(CharCount: Integer): Integer; override;
    function GetMaxCharCount(ByteCount: Integer): Integer; override;
    function GetPreamble: TBytes; override;
  end;

  { TUnicodeEncoding }

  TUnicodeEncoding = class(TEncoding)
  strict protected
    function GetByteCount(Chars: PUnicodeChar; CharCount: Integer): Integer; overload; override;
    function GetBytes(Chars: PUnicodeChar; CharCount: Integer; Bytes: PByte; ByteCount: Integer): Integer; overload; override;
    function GetCharCount(Bytes: PByte; ByteCount: Integer): Integer; overload; override;
    function GetChars(Bytes: PByte; ByteCount: Integer; Chars: PUnicodeChar; CharCount: Integer): Integer; overload; override;
    function GetAnsiBytes(Chars: PAnsiChar; CharCount: Integer): TBytes; override;
    function GetAnsiString(Bytes: PByte; ByteCount: Integer): ansistring; override;
    function GetCodePage: Cardinal; override;
    function GetEncodingName: UnicodeString; override;
  public
    constructor Create; virtual;
    function Clone: TEncoding; override;
    function GetMaxByteCount(CharCount: Integer): Integer; override;
    function GetMaxCharCount(ByteCount: Integer): Integer; override;
    function GetPreamble: TBytes; override;
  end;

  { TBigEndianUnicodeEncoding }

  TBigEndianUnicodeEncoding = class(TUnicodeEncoding)
  strict protected
    procedure Swap(var B: TBytes);
    function GetBytes(Chars: PUnicodeChar; CharCount: Integer; Bytes: PByte; ByteCount: Integer): Integer; overload; override;
    function GetChars(Bytes: PByte; ByteCount: Integer; Chars: PUnicodeChar; CharCount: Integer): Integer; overload; override;
    function GetAnsiBytes(Chars: PAnsiChar; CharCount: Integer): TBytes; override;
    function GetAnsiString(Bytes: PByte; ByteCount: Integer): ansistring; override;
    function GetCodePage: Cardinal; override;
    function GetEncodingName: UnicodeString; override;
  public
    function Clone: TEncoding; override;
    function GetPreamble: TBytes; override;
  end;

{$macro on}
{$define PathStr:=UnicodeString}
{$define PathPChar:=PUnicodeChar}
  { Read filename handling functions declaration }
  {$i System.SysUtils.FileNameH.inc}
{$define PathStr:=RawByteString}
{$define PathPChar:=PAnsiChar}
  { Read filename handling functions declaration }
  {$i System.SysUtils.FileNameH.inc}
{$undef PathStr}
{$undef PathPChar}

  { Read other file handling function declarations }
  {
    This file is part of the Free Pascal run time library.
    Copyright (c) 1999-2000 by the Free Pascal development team

    File utility calls

    See the file COPYING.FPC, included in this distribution,
    for details about the copyright.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

 **********************************************************************}

Type


  // Some operating systems need FindHandle to be a Pointer

{$IFDEF MSWINDOWS}
  // Some operating systems need extra find data.
    {$define SEARCHREC_USEFINDDATA}
    {$define SYMLINKREC_USEFINDDATA}
    TFindData = TWin32FindDataW;
{$ELSE}
  { Linux: a search is a pointer to the open folder; the times of TDateTimeInfoRec, in seconds since 1970 }
    {$define FINDHANDLE_IS_POINTER}
    TFindData = record
      CreationTime, LastAccessTime, LastWriteTime: Int64;
    end;
{$ENDIF}
{$ifdef netware_clib}
    TFindData = TNetwareFindData;
    {$define SEARCHREC_USEFINDDATA}
{$endif}
{$ifdef netware_libc}
    TFindData = TNetwareLibcFindData;
    {$define SEARCHREC_USEFINDDATA}
{$endif}

  // The actual unicode search record

  { TUnicodeSearchRec }

  TUnicodeSearchRec = Record
    Time : Int64 deprecated 'use TimeStamp instead';
    Size : Int64;
    Attr : Longint;
    Name : UnicodeString;
    ExcludeAttr : Longint;
    FindHandle : {$ifdef FINDHANDLE_IS_POINTER}Pointer{$else}THandle{$endif};
{$ifdef SEARCHREC_USEFINDDATA}
    FindData : TFindData;
{$endif}
  private
    function GetTimeStamp: TDateTime;
    function GetTimeStampUTC: TDateTime;
  public
    Function IsDirectory : Boolean; inline;
    function IsCurrentOrParentDir: Boolean; inline;
    property TimeStamp: TDateTime read GetTimeStamp;
    property TimeStampUTC: TDateTime read GetTimeStampUTC;
  end;

  { TRawbyteSearchRec }

  TRawbyteSearchRec = Record
    Time : Int64 deprecated 'use TimeStamp instead';
    Size : Int64;
    Attr : Longint;
    Name : RawByteString;
    ExcludeAttr : Longint;
    FindHandle : {$ifdef FINDHANDLE_IS_POINTER}Pointer{$else}THandle{$endif};
{$IFDEF SEARCHREC_USEFINDDATA}
    FindData : TFindData;
{$ENDIF}
  private
    function GetTimeStamp: TDateTime;
    function GetTimeStampUTC: TDateTime;
  public
    Function IsDirectory : Boolean; inline;
    function IsCurrentOrParentDir: Boolean; inline;
    property TimeStamp: TDateTime read GetTimeStamp;
    property TimeStampUTC: TDateTime read GetTimeStampUTC;
  end;

  TSearchRec = TUnicodeSearchRec;

  TUnicodeSymLinkRec = Record
    TargetName : UnicodeString;
    Attr : Longint;
    Size : Int64;
{$ifdef SYMLINKREC_USEFINDDATA}
    FindData : TFindData;
{$endif}
  private
    function GetTimeStamp: TDateTime;
  public
    property TimeStamp: TDateTime read GetTimeStamp;
  end;

  TRawbyteSymLinkRec = Record
    TargetName : RawByteString;
    Size : Int64;
    Attr : Longint;
{$IFDEF SYMLINKREC_USEFINDDATA}
    FindData : TFindData;
{$ENDIF}
  private
    function GetTimeStamp: TDateTime;
  public
    property TimeStamp: TDateTime read GetTimeStamp;
  end;

  TSymLinkRec = TUnicodeSymLinkRec;

  { TDateTimeInfoRec }

  TDateTimeInfoRec = record
  private
    Data: TFindData platform;

    function GetCreationTime: TDateTime;
    function GetLastAccessTime: TDateTime;
    function GetTimeStamp: TDateTime;
  public
    property CreationTime: TDateTime read GetCreationTime;
    property LastAccessTime: TDateTime read GetLastAccessTime;
    property TimeStamp: TDateTime read GetTimeStamp;
  end;

Const
  { File attributes }
  faReadOnly   = $00000001;
  faHidden     = $00000002 platform;
  faSysFile    = $00000004 platform;
  faVolumeId   = $00000008 platform deprecated;
  faDirectory  = $00000010;
  faArchive    = $00000020;
  faNormal     = $00000080;
  faTemporary  = $00000100 platform;
  faSymLink    = $00000400 platform;
  faCompressed = $00000800 platform;
  faEncrypted  = $00004000 platform;
  faVirtual    = $00010000 platform;
  faAnyFile    = $000001FF;


  { File open modes }
  fmOpenRead       = $0000;
  fmOpenWrite      = $0001;
  fmOpenReadWrite  = $0002;
  { Share modes}
  fmShareCompat    = $0000;
  fmShareExclusive = $0010;
  fmShareDenyWrite = $0020;
  fmShareDenyRead  = $0030;
  fmShareDenyNone  = $0040;
  // internal to FPC
  fmShareNoLocking = $0080;

  { File seek origins }
  fsFromBeginning = 0;
  fsFromCurrent   = 1;
  fsFromEnd       = 2;

  { File errors }
  feInvalidHandle = THandle(-1);  //return value on FileOpen error

Type
  TFileSearchOption = (sfoImplicitCurrentDir,sfoStripQuotes);
  TFileSearchOptions = set of TFileSearchOption;

Function FileOpen (Const FileName : unicodestring; Mode : Integer) : THandle;
Function FileCreate (Const FileName : UnicodeString) : THandle;
Function FileCreate (Const FileName : UnicodeString; Rights : Integer) : THandle;
Function FileCreate (Const FileName : UnicodeString; ShareMode : Integer; Rights : Integer) : THandle;
Function FileAge (Const FileName : UnicodeString): Int64;
Function FileExists (Const FileName : UnicodeString; FollowLink : Boolean = True) : Boolean;
Function DirectoryExists (Const Directory : UnicodeString; FollowLink : Boolean = True) : Boolean;
Function FileSetDate (Const FileName : UnicodeString;Age : Int64) : Longint;
Function FileSetDate (Const FileName : UnicodeString;const FileDateTime : TDateTime) : Longint;
Function FileSetDateUTC (Const FileName : UnicodeString;const FileDateTimeUTC : TDateTime) : Longint;
Function FileGetAttr (Const FileName : UnicodeString) : Longint;
Function FileSetAttr (Const Filename : UnicodeString; Attr: longint) : Longint;
Function DeleteFile (Const FileName : UnicodeString) : Boolean;
Function RenameFile (Const OldName, NewName : UnicodeString) : Boolean;
Function FindFirst (Const Path : UnicodeString; Attr : Longint; out Rslt : TUnicodeSearchRec) : Longint;
Function FindNext (Var Rslt : TUnicodeSearchRec) : Longint;
Procedure FindClose (Var F : TUnicodeSearchrec);
Function FileSearch (Const Name, DirList : UnicodeString; Options : TFileSearchoptions = [sfoImplicitCurrentDir]) : UnicodeString;
Function FileSearch (Const Name, DirList : UnicodeString; ImplicitCurrentDir : Boolean) : UnicodeString;
Function ExeSearch  (Const Name : UnicodeString; Const DirList : UnicodeString = '') : UnicodeString;
Function FileIsReadOnly(const FileName : UnicodeString): Boolean;
function FileAge(const FileName: UnicodeString; out FileDateTime: TDateTime; FollowLink: Boolean = True): Boolean;
function FileAgeUTC(const FileName: UnicodeString; out FileDateTimeUTC: TDateTime; FollowLink: Boolean = True): Boolean;
function FileGetDateTimeInfo(const FileName: string; out DateTime: TDateTimeInfoRec; FollowLink: Boolean = True): Boolean;
function FileGetSymLinkTarget(const FileName: UnicodeString; out SymLinkRec: TUnicodeSymLinkRec): Boolean;
function FileGetSymLinkTarget(const FileName: UnicodeString; out TargetName: UnicodeString): Boolean; inline;

Function FileOpen (Const FileName : RawByteString; Mode : Integer) : THandle;
Function FileCreate (Const FileName : RawByteString) : THandle;
Function FileCreate (Const FileName : RawByteString; Rights : Integer) : THandle;
Function FileCreate (Const FileName : RawByteString; ShareMode : Integer; Rights : Integer) : THandle;
Function FileExists (Const FileName : RawByteString; FollowLink : Boolean = True) : Boolean;
Function DirectoryExists (Const Directory : RawByteString; FollowLink: Boolean = True) : Boolean;
Function FileSetDate (Const FileName : RawByteString;Age : Int64) : Longint;
Function FileSetDate (Const FileName : RawByteString;const FileDateTime : TDateTime) : Longint;
Function FileSetDateUTC (Const FileName : RawByteString;const FileDateTimeUTC : TDateTime) : Longint;
Function FileGetAttr (Const FileName : RawByteString) : Longint;
Function FileSetAttr (Const Filename : RawByteString; Attr: longint) : Longint;
Function DeleteFile (Const FileName : RawByteString) : Boolean;
Function RenameFile (Const OldName, NewName : RawByteString) : Boolean;
Function FindFirst (Const Path : RawByteString; Attr : Longint; out Rslt : TRawByteSearchRec) : Longint;
Function FileSearch (Const Name, DirList : RawByteString; Options : TFileSearchoptions = [sfoImplicitCurrentDir]) : RawByteString;
Function FileSearch (Const Name, DirList : RawByteString; ImplicitCurrentDir : Boolean) : RawByteString;
Function ExeSearch  (Const Name : RawByteString; Const DirList : RawByteString = '') : RawByteString;
Function FileIsReadOnly(const FileName: RawByteString): Boolean;
function FileAge(const FileName: RawByteString; out FileDateTime: TDateTime; FollowLink: Boolean = True): Boolean;
function FileAgeUTC(const FileName: RawByteString; out FileDateTimeUTC: TDateTime; FollowLink: Boolean = True): Boolean;
Function FileAge (Const FileName : RawByteString): Int64;
function FileGetSymLinkTarget(const FileName: RawByteString; out SymLinkRec: TRawbyteSymLinkRec): Boolean;
function FileGetSymLinkTarget(const FileName: RawByteString; out TargetName: RawByteString): Boolean; inline;

Function FileRead (Handle : THandle; out Buffer; Count : longint) : Longint;
Function FileWrite (Handle : THandle; const Buffer; Count : Longint) : Longint;
Function FileSeek (Handle : THandle; FOffset, Origin: Longint) : Longint;
Function FileSeek (Handle : THandle; FOffset: Int64; Origin: Longint) : Int64;
function FileFlush(Handle: THandle): Boolean;
Procedure FileClose (Handle : THandle);
Function FileTruncate (Handle : THandle;Size: Int64) : boolean;
Function FindNext (Var Rslt : TRawByteSearchRec) : Longint;
Procedure FindClose (Var F : TRawByteSearchrec);
Function FileGetDate (Handle : THandle) : Int64;
Function FileGetDate (Handle : THandle; out FileDateTime: TDateTime) : Boolean;
Function FileGetDateUTC (Handle : THandle; out FileDateTimeUTC: TDateTime) : Boolean;
Function FileSetDate (Handle : THandle;Age : Int64) : Longint;
Function FileSetDate (Handle : THandle; const FileDateTime: TDateTime) : Longint;
Function FileSetDateUTC (Handle : THandle; const FileDateTimeUTC: TDateTime) : Longint;
Function GetFileHandle(var f : File):THandle;
Function GetFileHandle(var f : Text):THandle;

Function GetFileContents(Const aFileName : RawByteString) : TBytes;
Function GetFileContents(Const aFileName : UnicodeString) : TBytes;
Function GetFileContents(Const aHandle : THandle) : TBytes;
Function GetFileAsString(Const aFileName : RawByteString) : RawByteString;
Function GetFileAsString(Const aFileName : RawByteString; aEncoding : TEncoding) : RawByteString;
Function GetFileAsString(Const aFileName : UnicodeString) : UnicodeString;
Function GetFileAsString(Const aFileName : UnicodeString; aEncoding : TEncoding) : UnicodeString;

Function IsFileNameCaseSensitive(Const aFileName : RawByteString) : Boolean;
Function IsFileNameCaseSensitive(Const aFileName : UnicodeString) : Boolean;

Function IsFileNameCasePreserving(Const aFileName : RawByteString) : Boolean;
Function IsFileNameCasePreserving(Const aFileName : UnicodeString) : Boolean;

  { Read disk function declarations }
  {
    This file is part of the Free Pascal run time library.
    Copyright (c) 1999-2000 by the Free Pascal development team

    Disk functions from Delphi's sysutils.pas

    See the file COPYING.FPC, included in this distribution,
    for details about the copyright.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

 **********************************************************************}

Function  DiskFree(drive: byte) : int64;
Function  DiskSize(drive: byte) : int64;
Function GetCurrentDir : UnicodeString;

Function SetCurrentDir (Const NewDir : RawByteString) : Boolean;
Function CreateDir (Const NewDir : RawByteString) : Boolean;
Function RemoveDir (Const Dir : RawByteString) : Boolean;
Function ForceDirectories(Const Dir: RawByteString): Boolean;
Function GetDriveIDFromLetter(Const ADrive : RawByteString) : Byte;

Function SetCurrentDir (Const NewDir : UnicodeString) : Boolean;
Function CreateDir (Const NewDir : UnicodeString) : Boolean;
Function RemoveDir (Const Dir : UnicodeString) : Boolean;
Function ForceDirectories(Const Dir: UnicodeString): Boolean;
Function GetDriveIDFromLetter(Const ADrive : UnicodeString) : Byte;

  { read thread handling }
  {
    This file is part of the Free Pascal run time library.
    Copyright (c) 1999-2001 by the Free Pascal development team

    See the file COPYING.FPC, included in this distribution,
    for details about the copyright.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

 **********************************************************************}


type
   IReadWriteSync = interface
{$ifdef FPC_HAS_FEATURE_THREADING}
     ['{7B108C52-1D8F-4CDB-9CDF-57E071193D3F}']
     procedure BeginRead;
     procedure EndRead;
     function BeginWrite : boolean;
     procedure EndWrite;
{$endif FPC_HAS_FEATURE_THREADING}
   end;

   TSimpleRWSync = class(TInterfacedObject,IReadWriteSync)
{$ifdef FPC_HAS_FEATURE_THREADING}
   private
      crit : TRtlCriticalSection;
   public
      constructor Create; virtual;
      destructor  Destroy; override;
      function Beginwrite : boolean;
      procedure Endwrite;
      procedure Beginread;
      procedure Endread;
{$endif FPC_HAS_FEATURE_THREADING}
   end;

   TMultiReadExclusiveWriteSynchronizer = class(TInterfacedObject,IReadWriteSync)
{$ifdef FPC_HAS_FEATURE_THREADING}
   private
     fThreadList: array [0..15] of Pointer;
     freaderqueue: peventstate;
     fwritelock : TRtlCriticalSection;
     fwaitingwriterlock: prtlevent;
     fWriterThreadID: TThreadID;
     fRevisionLevel: cardinal;
     fwriterequests: cardinal;
     factivethreads: cardinal;
   protected
     function ThreadIDtoIndex( aThreadID: TThreadID ): integer; inline;
     function GetThreadInfo(AutoCreate: Boolean): Pointer;
     procedure RemoveThread(AThreadInfo: Pointer);
   public
     constructor Create; virtual;
     destructor  Destroy; override;
     function Beginwrite : boolean;
     procedure Endwrite;
     procedure Beginread;
     procedure Endread;
     property RevisionLevel: cardinal read fRevisionLevel;
     property WriterThreadID: TThreadID read fWriterThreadID;
{$endif FPC_HAS_FEATURE_THREADING}
   end;

   TMREWException = class(Exception);

  { Type Helpers}
  
Type
  TStringArray = Array of string;
  TAnsiStringArray = Array of Ansistring;
  TUnicodeStringArray = Array of UnicodeString;
  TWideStringArray = Array of WideString;
  TShortStringArray = Array of ShortString;
  TAnsiCharArray = Array of AnsiChar;
  TWideCharArray = Array of WideChar;
  TCharArray = Array of Char;
  TEndian = ObjPas.TEndian;
  TByteBitIndex = 0..7;
  TShortIntBitIndex = 0..7;
  TWordBitIndex = 0..15;
  TSmallIntBitIndex = 0..15;
  TCardinalBitIndex = 0..31;
{$if sizeof(Integer)=2}
  TIntegerBitIndex = 0..15;
{$elseif sizeof(Integer)=4}
  TIntegerBitIndex = 0..31;
{$else}
  {$fatal Unsupported Integer type size}
{$endif}
  TLongIntBitIndex = 0..31;
  TQwordBitIndex = 0..63;
  TInt64BitIndex = 0..63;
  TNativeUIntBitIndex = TQWordBitIndex;
  TNativeIntBitIndex = TInt64BitIndex;


Const
  CPUEndian = TEndian.Little;

Type
  TGuidHelper = record helper for TGUID
    Class Function Create(const Data; DataEndian: TEndian = CPUEndian): TGUID; overload; static; inline;
    Class Function Create(const B: TBytes; DataEndian: TEndian = CPUEndian): TGUID; overload; static; inline;
    Class Function Create(const B: TBytes; AStartIndex: Cardinal; DataEndian: TEndian = CPUEndian): TGUID; overload; static;
    Class Function Create(const S: string): TGUID; overload; static;
    Class Function Create(A: Integer; B: SmallInt; C: SmallInt; const D: TBytes): TGUID; overload; static;
    Class Function Create(A: Integer; B: SmallInt; C: SmallInt; D, E, F, G, H, I, J, K: Byte): TGUID; overload; static;
    Class Function Create(A: Cardinal; B: Word; C: Word; D, E, F, G, H, I, J, K: Byte): TGUID; overload; static;
    Class Function NewGuid: TGUID; static;
    Function ToByteArray(DataEndian: TEndian = CPUEndian): TBytes;
    Function ToString(SkipBrackets: Boolean = False): string;
  end;


  TCompareOption = system.TCompareOption;
  TCompareOptions = system.TCompareOptions;

{$SCOPEDENUMS ON}
  TStringSplitOptions = (None, ExcludeEmpty, ExcludeLastEmpty);
{$SCOPEDENUMS OFF}

  { TAnsiStringHelper }

  TAnsiStringHelper = Type Helper for AnsiString
  Private
    Function GetChar(AIndex : SizeInt) : AnsiChar;
    Function GetLength : SizeInt;
  public
    const Empty = '';
    // Methods
    Class Function Compare(const A: AnsiString; const B: AnsiString): Integer; overload; static; //inline;
    Class Function Compare(const A: AnsiString; const B: AnsiString; IgnoreCase: Boolean): Integer; overload; static; //inline; //deprecated 'Use same with TCompareOptions';
    Class Function Compare(const A: AnsiString; const B: AnsiString; Options: TCompareOptions): Integer; overload; static; // inline;
    Class Function Compare(const A: AnsiString; IndexA: SizeInt; const B: AnsiString; IndexB: SizeInt; ALen: SizeInt): Integer; overload; static; // inline;
    Class Function Compare(const A: AnsiString; IndexA: SizeInt; const B: AnsiString; IndexB: SizeInt; ALen: SizeInt; IgnoreCase: Boolean): Integer; overload; static; // inline; //deprecated 'Use same with TCompareOptions';
    Class Function Compare(const A: AnsiString; IndexA: SizeInt; const B: AnsiString; IndexB: SizeInt; ALen: SizeInt; Options: TCompareOptions): Integer; overload; static;//  inline;
    Class Function CompareOrdinal(const A: AnsiString; const B: AnsiString): Integer; overload; static;
    Class Function CompareOrdinal(const A: AnsiString; IndexA: SizeInt; const B: AnsiString; IndexB: SizeInt; ALen: SizeInt): Integer; overload; static;
    Class Function CompareText(const A: AnsiString; const B: AnsiString): Integer; static; inline;
    Class Function Copy(const Str: AnsiString): AnsiString; inline; static;
    Class Function Create(AChar: AnsiChar; ACount: SizeInt): AnsiString; overload; inline; static;
    Class Function Create(const AValue: array of AnsiChar): AnsiString; overload; static;
    Class Function Create(const AValue: array of AnsiChar; StartIndex: SizeInt; ALen: SizeInt): AnsiString; overload; static;
    Class Function EndsText(const ASubText, AText: AnsiString): Boolean; static;
    Class Function StartsText(const ASubText, AText: AnsiString): Boolean; static;
    Class Function Equals(const a: AnsiString; const b: AnsiString): Boolean; overload; static;
    Class Function Format(const AFormat: AnsiString; const args: array of const): AnsiString; overload; static;
    Class Function IsNullOrEmpty(const AValue: AnsiString): Boolean; static;
    Class Function IsNullOrWhiteSpace(const AValue: AnsiString): Boolean; static;
    Class Function Join(const Separator: AnsiString; const Values: array of const): AnsiString; overload; static;
    Class Function Join(const Separator: AnsiString; const Values: array of AnsiString): AnsiString; overload; static;
    Class Function Join(const Separator: AnsiString; const Values: array of AnsiString; StartIndex: SizeInt; ACount: SizeInt): AnsiString; overload; static;
    Class Function LowerCase(const S: AnsiString): AnsiString; overload; static; inline;
    Class Function Parse(const AValue: Boolean): AnsiString; overload; static; inline;
    Class Function Parse(const AValue: Extended): AnsiString; overload; static;inline;
    Class Function Parse(const AValue: Int64): AnsiString; overload; static; inline;
    Class Function Parse(const AValue: Integer): AnsiString; overload; static; inline;
    Class Function ToBoolean(const S: AnsiString): Boolean; overload; static; inline;
    Class Function ToDouble(const S: AnsiString): Double; overload; static; inline;
    Class Function ToExtended(const S: AnsiString): Extended; overload; static; inline;
    Class Function ToInt64(const S: AnsiString): Int64; overload; static; inline;
    Class Function ToInteger(const S: AnsiString): Integer; overload; static; inline;
    Class Function ToSingle(const S: AnsiString): Single; overload; static; inline;
    Class Function UpperCase(const S: AnsiString): AnsiString; overload; static; inline;
    Function CompareTo(const B: AnsiString): Integer;
    Function Contains(const AValue: AnsiString; IgnoreCase: Boolean = False): Boolean;
    procedure CopyTo(SourceIndex: SizeInt; var destination: array of AnsiChar; DestinationIndex: SizeInt; ACount: SizeInt);
    Function CountChar(const C: AnsiChar): SizeInt;
    Function DeQuotedString: AnsiString; overload;
    Function DeQuotedString(const AQuoteChar: AnsiChar): AnsiString; overload;
    Function EndsWith(const AValue: AnsiString): Boolean; overload; inline;
    Function EndsWith(const AValue: AnsiString; IgnoreCase: Boolean): Boolean; overload;
    Function Equals(const AValue: AnsiString; IgnoreCase: Boolean = False): Boolean; overload;
    Function Format(const args: array of const): AnsiString; overload;
    Function GetHashCode: Integer;
    Function IndexOf(AValue: AnsiChar): SizeInt; overload; inline;
    Function IndexOf(const AValue: AnsiString): SizeInt; overload; inline;
    Function IndexOf(AValue: AnsiChar; StartIndex: SizeInt): SizeInt; overload;
    Function IndexOf(const AValue: AnsiString; StartIndex: SizeInt): SizeInt; overload;
    Function IndexOf(AValue: AnsiChar; StartIndex: SizeInt; ACount: SizeInt): SizeInt; overload;
    Function IndexOf(const AValue: AnsiString; StartIndex: SizeInt; ACount: SizeInt): SizeInt; overload;
    Function IndexOfUnQuoted(const AValue: AnsiString; StartQuote, EndQuote: AnsiChar; StartIndex: SizeInt = 0): SizeInt; overload;
    Function IndexOfAny(const AnyOf: array of AnsiChar): SizeInt; overload;
    Function IndexOfAny(const AnyOf: array of AnsiChar; StartIndex: SizeInt): SizeInt; overload;
    Function IndexOfAny(const AnyOf: array of AnsiChar; StartIndex: SizeInt; ACount: SizeInt): SizeInt; overload;
    Function IndexOfAny(const AnyOf: array of AnsiString): SizeInt; overload;
    Function IndexOfAny(const AnyOf: array of AnsiString; StartIndex: SizeInt): SizeInt; overload;
    Function IndexOfAny(const AnyOf: array of AnsiString; StartIndex: SizeInt; ACount: SizeInt): SizeInt; overload;
    Function IndexOfAny(const AnyOf: array of AnsiString; StartIndex: SizeInt; ACount: SizeInt; Out AMatch : SizeInt): SizeInt; overload;
    Function IndexOfAnyUnquoted(const AnyOf: array of AnsiChar; StartQuote, EndQuote: AnsiChar): SizeInt; overload;
    Function IndexOfAnyUnquoted(const AnyOf: array of AnsiChar; StartQuote, EndQuote: AnsiChar; StartIndex: SizeInt): SizeInt; overload;
    Function IndexOfAnyUnquoted(const AnyOf: array of AnsiChar; StartQuote, EndQuote: AnsiChar; StartIndex: SizeInt; ACount: SizeInt): SizeInt; overload;
    function IndexOfAnyUnquoted(const AnyOf: array of AnsiString; StartQuote, EndQuote: AnsiChar; StartIndex: SizeInt; Out Matched: SizeInt): SizeInt; overload;
    Function Insert(StartIndex: SizeInt; const AValue: AnsiString): AnsiString;
    Function IsDelimiter(const Delimiters: AnsiString; Index: SizeInt): Boolean;
    Function IsEmpty: Boolean;
    Function LastDelimiter(const Delims: AnsiString): SizeInt;
    Function LastIndexOf(AValue: AnsiChar): SizeInt; overload;
    Function LastIndexOf(const AValue: AnsiString): SizeInt; overload;
    Function LastIndexOf(AValue: AnsiChar; AStartIndex: SizeInt): SizeInt; overload;
    Function LastIndexOf(const AValue: AnsiString; AStartIndex: SizeInt): SizeInt; overload;
    Function LastIndexOf(AValue: AnsiChar; AStartIndex: SizeInt; ACount: SizeInt): SizeInt; overload;
    Function LastIndexOf(const AValue: AnsiString; AStartIndex: SizeInt; ACount: SizeInt): SizeInt; overload;
    Function LastIndexOfAny(const AnyOf: array of AnsiChar): SizeInt; overload;
    Function LastIndexOfAny(const AnyOf: array of AnsiChar; AStartIndex: SizeInt): SizeInt; overload;
    Function LastIndexOfAny(const AnyOf: array of AnsiChar; AStartIndex: SizeInt; ACount: SizeInt): SizeInt; overload;
    Function PadLeft(ATotalWidth: SizeInt): AnsiString; overload; inline;
    Function PadLeft(ATotalWidth: SizeInt; PaddingChar: AnsiChar): AnsiString; overload; inline;
    Function PadRight(ATotalWidth: SizeInt): AnsiString; overload; inline;
    Function PadRight(ATotalWidth: SizeInt; PaddingChar: AnsiChar): AnsiString; overload; inline;
    Function QuotedString: AnsiString; overload;
    Function QuotedString(const AQuoteChar: AnsiChar): AnsiString; overload;
    Function Remove(StartIndex: SizeInt): AnsiString; overload; inline;
    Function Remove(StartIndex: SizeInt; ACount: SizeInt): AnsiString; overload; inline;
    Function Replace(OldChar: AnsiChar; NewChar: AnsiChar): AnsiString; overload;
    Function Replace(OldChar: AnsiChar; NewChar: AnsiChar; ReplaceFlags: TReplaceFlags): AnsiString; overload;
    Function Replace(const OldValue: AnsiString; const NewValue: AnsiString): AnsiString; overload;
    Function Replace(const OldValue: AnsiString; const NewValue: AnsiString; ReplaceFlags: TReplaceFlags): AnsiString; overload;
    Function Split(const Separators: array of AnsiChar): TAnsiStringArray; overload;
    Function Split(const Separators: array of AnsiChar; ACount: SizeInt): TAnsiStringArray; overload;
    Function Split(const Separators: array of AnsiChar; Options: TStringSplitOptions): TAnsiStringArray; overload;
    Function Split(const Separators: array of AnsiChar; ACount: SizeInt; Options: TStringSplitOptions): TAnsiStringArray; overload;
    Function Split(const Separators: array of AnsiString): TAnsiStringArray; overload;
    Function Split(const Separators: array of AnsiString; ACount: SizeInt): TAnsiStringArray; overload;
    Function Split(const Separators: array of AnsiString; Options: TStringSplitOptions): TAnsiStringArray; overload;
    Function Split(const Separators: array of AnsiString; ACount: SizeInt; Options: TStringSplitOptions): TAnsiStringArray; overload;
    Function Split(const Separators: array of AnsiChar; AQuote: AnsiChar): TAnsiStringArray; overload;
    Function Split(const Separators: array of AnsiChar; AQuoteStart, AQuoteEnd: AnsiChar): TAnsiStringArray; overload;
    Function Split(const Separators: array of AnsiChar; AQuoteStart, AQuoteEnd: AnsiChar; Options: TStringSplitOptions): TAnsiStringArray; overload;
    Function Split(const Separators: array of AnsiChar; AQuoteStart, AQuoteEnd: AnsiChar; ACount: SizeInt): TAnsiStringArray; overload;
    Function Split(const Separators: array of AnsiChar; AQuoteStart, AQuoteEnd: AnsiChar; ACount: SizeInt; Options: TStringSplitOptions): TAnsiStringArray; overload;
    Function Split(const Separators: array of AnsiString; AQuote: AnsiChar): TAnsiStringArray; overload;
    Function Split(const Separators: array of AnsiString; AQuoteStart, AQuoteEnd: AnsiChar): TAnsiStringArray; overload;
    Function Split(const Separators: array of AnsiString; AQuoteStart, AQuoteEnd: AnsiChar; Options: TStringSplitOptions): TAnsiStringArray; overload;
    Function Split(const Separators: array of AnsiString; AQuoteStart, AQuoteEnd: AnsiChar; ACount: SizeInt): TAnsiStringArray; overload;
    Function Split(const Separators: array of AnsiString; AQuoteStart, AQuoteEnd: AnsiChar; ACount: SizeInt; Options: TStringSplitOptions): TAnsiStringArray; overload;
    Function StartsWith(const AValue: AnsiString): Boolean; overload; inline;
    Function StartsWith(const AValue: AnsiString; IgnoreCase: Boolean): Boolean; overload;
    Function Substring(AStartIndex: SizeInt): AnsiString; overload;
    Function Substring(AStartIndex: SizeInt; ALen: SizeInt): AnsiString; overload;
    Function ToBoolean: Boolean; overload; inline;
    Function ToInteger: Integer; overload; inline;
    Function ToInt64: Int64; overload; inline;
    Function ToSingle: Single; overload; inline;
    Function ToDouble: Double; overload; inline;
    Function ToExtended: Extended; overload; inline;
    Function ToCharArray: TCharArray; overload;
    Function ToCharArray(AStartIndex: SizeInt; ALen: SizeInt): TCharArray; overload;
    Function ToLower: AnsiString; overload; inline;
    Function ToLowerInvariant: AnsiString;
    Function ToUpper: AnsiString; overload; inline;
    Function ToUpperInvariant: AnsiString; inline;
    Function Trim: AnsiString; overload;
    Function TrimLeft: AnsiString; overload;
    Function TrimRight: AnsiString; overload;
    Function Trim(const ATrimChars: array of AnsiChar): AnsiString; overload;
    Function TrimLeft(const ATrimChars: array of AnsiChar): AnsiString; overload;
    Function TrimRight(const ATrimChars: array of AnsiChar): AnsiString; overload;
    Function TrimEnd(const ATrimChars: array of AnsiChar): AnsiString; deprecated 'Use TrimRight';
    Function TrimStart(const ATrimChars: array of AnsiChar): AnsiString; deprecated 'Use TrimLeft';
    { beyond Delphi }
    Function IsAscii: Boolean;
    Function ToInteger(ADefault: Integer): Integer; overload;
    Function ToInt64(ADefault: Int64): Int64; overload;
    Function ToDouble(ADefault: Double): Double; overload;
    Function TryToInteger(out AValue: Integer): Boolean;
    Function TryToInt64(out AValue: Int64): Boolean;
    Function TryToDouble(out AValue: Double): Boolean;
    Function IndexOf(const AValue: AnsiString; IgnoreCase: Boolean): SizeInt; overload;
    Function LastIndexOf(const AValue: AnsiString; IgnoreCase: Boolean): SizeInt; overload;
    Function EqualsText(const AValue: AnsiString): Boolean;
    Function IsOneOf(const AValues: array of AnsiString; IgnoreCase: Boolean = False): Boolean;
    Function Left(ACount: SizeInt): AnsiString;
    Function Right(ACount: SizeInt): AnsiString;
    Function Replicate(ACount: SizeInt): AnsiString;
    Function SplitLines: TAnsiStringArray;
    Function Truncate(AMaxLength: SizeInt; const AEllipsis: AnsiString = '...'): AnsiString;
    property Chars[AIndex: SizeInt]: AnsiChar read GetChar;
    property Length: SizeInt read GetLength;
  end;



  TCurrencyHelper = type helper for Currency
  public
    { constants, as Delphi: Currency.MaxValue needs no value (the properties did) }
    const
      MaxValue: Currency =  922337203685477.5807;
      MinValue: Currency = -922337203685477.5807;

    function Ceil: Int64; inline;
    function Floor: Int64; inline;
    function Frac: Currency; inline;
    class function Parse(const S: string; const AFormatSettings: TFormatSettings): Currency; overload; static;
    class function Parse(const S: string): Currency; overload; inline; static;
    class function Size: Integer; inline; static;
    function ToString(const AFormatSettings: TFormatSettings): string; overload; inline;
    function ToString: string; overload; inline;
    class function ToString(const Value: Currency; const AFormatSettings: TFormatSettings): string; overload; inline; static;
    class function ToString(const Value: Currency): string; overload; inline; static;
    function Trunc: Int64; inline;
    class function TryParse(const S: string; out Value: Currency; const AFormatSettings: TFormatSettings): Boolean; overload; inline; static;
    class function TryParse(const S: string; out Value: Currency): Boolean; overload; inline; static;
  end;

  { TWideStringHelper }

  TWideStringHelper = Type Helper for WideString
  Private
    Function GetChar(AIndex : SizeInt) : WideChar;
    Function GetLength : SizeInt;
  public
    const Empty = '';
    // Methods
    Class Function Compare(const A: WideString; const B: WideString): Integer; overload; static; //inline;
    Class Function Compare(const A: WideString; const B: WideString; IgnoreCase: Boolean): Integer; overload; static; //inline; //deprecated 'Use same with TCompareOptions';
    Class Function Compare(const A: WideString; const B: WideString; Options: TCompareOptions): Integer; overload; static; // inline;
    Class Function Compare(const A: WideString; IndexA: SizeInt; const B: WideString; IndexB: SizeInt; ALen: SizeInt): Integer; overload; static; // inline;
    Class Function Compare(const A: WideString; IndexA: SizeInt; const B: WideString; IndexB: SizeInt; ALen: SizeInt; IgnoreCase: Boolean): Integer; overload; static; // inline; //deprecated 'Use same with TCompareOptions';
    Class Function Compare(const A: WideString; IndexA: SizeInt; const B: WideString; IndexB: SizeInt; ALen: SizeInt; Options: TCompareOptions): Integer; overload; static;//  inline;
    Class Function CompareOrdinal(const A: WideString; const B: WideString): Integer; overload; static;
    Class Function CompareOrdinal(const A: WideString; IndexA: SizeInt; const B: WideString; IndexB: SizeInt; ALen: SizeInt): Integer; overload; static;
    Class Function CompareText(const A: WideString; const B: WideString): Integer; static; inline;
    Class Function Copy(const Str: WideString): WideString; inline; static;
    Class Function Create(AChar: WideChar; ACount: SizeInt): WideString; overload; inline; static;
    Class Function Create(const AValue: array of WideChar): WideString; overload; static;
    Class Function Create(const AValue: array of WideChar; StartIndex: SizeInt; ALen: SizeInt): WideString; overload; static;
    Class Function EndsText(const ASubText, AText: WideString): Boolean; static;
    Class Function StartsText(const ASubText, AText: WideString): Boolean; static;
    Class Function Equals(const a: WideString; const b: WideString): Boolean; overload; static;
    Class Function Format(const AFormat: WideString; const args: array of const): WideString; overload; static;
    Class Function IsNullOrEmpty(const AValue: WideString): Boolean; static;
    Class Function IsNullOrWhiteSpace(const AValue: WideString): Boolean; static;
    Class Function Join(const Separator: WideString; const Values: array of const): WideString; overload; static;
    Class Function Join(const Separator: WideString; const Values: array of WideString): WideString; overload; static;
    Class Function Join(const Separator: WideString; const Values: array of WideString; StartIndex: SizeInt; ACount: SizeInt): WideString; overload; static;
    Class Function LowerCase(const S: WideString): WideString; overload; static; inline;
    Class Function Parse(const AValue: Boolean): WideString; overload; static; inline;
    Class Function Parse(const AValue: Extended): WideString; overload; static;inline;
    Class Function Parse(const AValue: Int64): WideString; overload; static; inline;
    Class Function Parse(const AValue: Integer): WideString; overload; static; inline;
    Class Function ToBoolean(const S: WideString): Boolean; overload; static; inline;
    Class Function ToDouble(const S: WideString): Double; overload; static; inline;
    Class Function ToExtended(const S: WideString): Extended; overload; static; inline;
    Class Function ToInt64(const S: WideString): Int64; overload; static; inline;
    Class Function ToInteger(const S: WideString): Integer; overload; static; inline;
    Class Function ToSingle(const S: WideString): Single; overload; static; inline;
    Class Function UpperCase(const S: WideString): WideString; overload; static; inline;
    Function CompareTo(const B: WideString): Integer;
    Function Contains(const AValue: WideString; IgnoreCase: Boolean = False): Boolean;
    procedure CopyTo(SourceIndex: SizeInt; var destination: array of WideChar; DestinationIndex: SizeInt; ACount: SizeInt);
    Function CountChar(const C: WideChar): SizeInt;
    Function DeQuotedString: WideString; overload;
    Function DeQuotedString(const AQuoteChar: WideChar): WideString; overload;
    Function EndsWith(const AValue: WideString): Boolean; overload; inline;
    Function EndsWith(const AValue: WideString; IgnoreCase: Boolean): Boolean; overload;
    Function Equals(const AValue: WideString; IgnoreCase: Boolean = False): Boolean; overload;
    Function Format(const args: array of const): WideString; overload;
    Function GetHashCode: Integer;
    Function IndexOf(AValue: WideChar): SizeInt; overload; inline;
    Function IndexOf(const AValue: WideString): SizeInt; overload; inline;
    Function IndexOf(AValue: WideChar; StartIndex: SizeInt): SizeInt; overload;
    Function IndexOf(const AValue: WideString; StartIndex: SizeInt): SizeInt; overload;
    Function IndexOf(AValue: WideChar; StartIndex: SizeInt; ACount: SizeInt): SizeInt; overload;
    Function IndexOf(const AValue: WideString; StartIndex: SizeInt; ACount: SizeInt): SizeInt; overload;
    Function IndexOfUnQuoted(const AValue: WideString; StartQuote, EndQuote: WideChar; StartIndex: SizeInt = 0): SizeInt; overload;
    Function IndexOfAny(const AnyOf: array of WideChar): SizeInt; overload;
    Function IndexOfAny(const AnyOf: array of WideChar; StartIndex: SizeInt): SizeInt; overload;
    Function IndexOfAny(const AnyOf: array of WideChar; StartIndex: SizeInt; ACount: SizeInt): SizeInt; overload;
    Function IndexOfAny(const AnyOf: array of WideString): SizeInt; overload;
    Function IndexOfAny(const AnyOf: array of WideString; StartIndex: SizeInt): SizeInt; overload;
    Function IndexOfAny(const AnyOf: array of WideString; StartIndex: SizeInt; ACount: SizeInt): SizeInt; overload;
    Function IndexOfAny(const AnyOf: array of WideString; StartIndex: SizeInt; ACount: SizeInt; Out AMatch : SizeInt): SizeInt; overload;
    Function IndexOfAnyUnquoted(const AnyOf: array of WideChar; StartQuote, EndQuote: WideChar): SizeInt; overload;
    Function IndexOfAnyUnquoted(const AnyOf: array of WideChar; StartQuote, EndQuote: WideChar; StartIndex: SizeInt): SizeInt; overload;
    Function IndexOfAnyUnquoted(const AnyOf: array of WideChar; StartQuote, EndQuote: WideChar; StartIndex: SizeInt; ACount: SizeInt): SizeInt; overload;
    function IndexOfAnyUnquoted(const AnyOf: array of WideString; StartQuote, EndQuote: WideChar; StartIndex: SizeInt; Out Matched: SizeInt): SizeInt; overload;
    Function Insert(StartIndex: SizeInt; const AValue: WideString): WideString;
    Function IsDelimiter(const Delimiters: WideString; Index: SizeInt): Boolean;
    Function IsEmpty: Boolean;
    Function LastDelimiter(const Delims: WideString): SizeInt;
    Function LastIndexOf(AValue: WideChar): SizeInt; overload;
    Function LastIndexOf(const AValue: WideString): SizeInt; overload;
    Function LastIndexOf(AValue: WideChar; AStartIndex: SizeInt): SizeInt; overload;
    Function LastIndexOf(const AValue: WideString; AStartIndex: SizeInt): SizeInt; overload;
    Function LastIndexOf(AValue: WideChar; AStartIndex: SizeInt; ACount: SizeInt): SizeInt; overload;
    Function LastIndexOf(const AValue: WideString; AStartIndex: SizeInt; ACount: SizeInt): SizeInt; overload;
    Function LastIndexOfAny(const AnyOf: array of WideChar): SizeInt; overload;
    Function LastIndexOfAny(const AnyOf: array of WideChar; AStartIndex: SizeInt): SizeInt; overload;
    Function LastIndexOfAny(const AnyOf: array of WideChar; AStartIndex: SizeInt; ACount: SizeInt): SizeInt; overload;
    Function PadLeft(ATotalWidth: SizeInt): WideString; overload; inline;
    Function PadLeft(ATotalWidth: SizeInt; PaddingChar: WideChar): WideString; overload; inline;
    Function PadRight(ATotalWidth: SizeInt): WideString; overload; inline;
    Function PadRight(ATotalWidth: SizeInt; PaddingChar: WideChar): WideString; overload; inline;
    Function QuotedString: WideString; overload;
    Function QuotedString(const AQuoteChar: WideChar): WideString; overload;
    Function Remove(StartIndex: SizeInt): WideString; overload; inline;
    Function Remove(StartIndex: SizeInt; ACount: SizeInt): WideString; overload; inline;
    Function Replace(OldChar: WideChar; NewChar: WideChar): WideString; overload;
    Function Replace(OldChar: WideChar; NewChar: WideChar; ReplaceFlags: TReplaceFlags): WideString; overload;
    Function Replace(const OldValue: WideString; const NewValue: WideString): WideString; overload;
    Function Replace(const OldValue: WideString; const NewValue: WideString; ReplaceFlags: TReplaceFlags): WideString; overload;
    Function Split(const Separators: array of WideChar): TWideStringArray; overload;
    Function Split(const Separators: array of WideChar; ACount: SizeInt): TWideStringArray; overload;
    Function Split(const Separators: array of WideChar; Options: TStringSplitOptions): TWideStringArray; overload;
    Function Split(const Separators: array of WideChar; ACount: SizeInt; Options: TStringSplitOptions): TWideStringArray; overload;
    Function Split(const Separators: array of WideString): TWideStringArray; overload;
    Function Split(const Separators: array of WideString; ACount: SizeInt): TWideStringArray; overload;
    Function Split(const Separators: array of WideString; Options: TStringSplitOptions): TWideStringArray; overload;
    Function Split(const Separators: array of WideString; ACount: SizeInt; Options: TStringSplitOptions): TWideStringArray; overload;
    Function Split(const Separators: array of WideChar; AQuote: WideChar): TWideStringArray; overload;
    Function Split(const Separators: array of WideChar; AQuoteStart, AQuoteEnd: WideChar): TWideStringArray; overload;
    Function Split(const Separators: array of WideChar; AQuoteStart, AQuoteEnd: WideChar; Options: TStringSplitOptions): TWideStringArray; overload;
    Function Split(const Separators: array of WideChar; AQuoteStart, AQuoteEnd: WideChar; ACount: SizeInt): TWideStringArray; overload;
    Function Split(const Separators: array of WideChar; AQuoteStart, AQuoteEnd: WideChar; ACount: SizeInt; Options: TStringSplitOptions): TWideStringArray; overload;
    Function Split(const Separators: array of WideString; AQuote: WideChar): TWideStringArray; overload;
    Function Split(const Separators: array of WideString; AQuoteStart, AQuoteEnd: WideChar): TWideStringArray; overload;
    Function Split(const Separators: array of WideString; AQuoteStart, AQuoteEnd: WideChar; Options: TStringSplitOptions): TWideStringArray; overload;
    Function Split(const Separators: array of WideString; AQuoteStart, AQuoteEnd: WideChar; ACount: SizeInt): TWideStringArray; overload;
    Function Split(const Separators: array of WideString; AQuoteStart, AQuoteEnd: WideChar; ACount: SizeInt; Options: TStringSplitOptions): TWideStringArray; overload;
    Function StartsWith(const AValue: WideString): Boolean; overload; inline;
    Function StartsWith(const AValue: WideString; IgnoreCase: Boolean): Boolean; overload;
    Function Substring(AStartIndex: SizeInt): WideString; overload;
    Function Substring(AStartIndex: SizeInt; ALen: SizeInt): WideString; overload;
    Function ToBoolean: Boolean; overload; inline;
    Function ToInteger: Integer; overload; inline;
    Function ToInt64: Int64; overload; inline;
    Function ToSingle: Single; overload; inline;
    Function ToDouble: Double; overload; inline;
    Function ToExtended: Extended; overload; inline;
    Function ToCharArray: TCharArray; overload;
    Function ToCharArray(AStartIndex: SizeInt; ALen: SizeInt): TCharArray; overload;
    Function ToLower: WideString; overload; inline;
    Function ToLowerInvariant: WideString;
    Function ToUpper: WideString; overload; inline;
    Function ToUpperInvariant: WideString; inline;
    Function Trim: WideString; overload;
    Function TrimLeft: WideString; overload;
    Function TrimRight: WideString; overload;
    Function Trim(const ATrimChars: array of WideChar): WideString; overload;
    Function TrimLeft(const ATrimChars: array of WideChar): WideString; overload;
    Function TrimRight(const ATrimChars: array of WideChar): WideString; overload;
    Function TrimEnd(const ATrimChars: array of WideChar): WideString; deprecated 'Use TrimRight';
    Function TrimStart(const ATrimChars: array of WideChar): WideString; deprecated 'Use TrimLeft';
    { beyond Delphi }
    Function IsAscii: Boolean;
    Function ToInteger(ADefault: Integer): Integer; overload;
    Function ToInt64(ADefault: Int64): Int64; overload;
    Function ToDouble(ADefault: Double): Double; overload;
    Function TryToInteger(out AValue: Integer): Boolean;
    Function TryToInt64(out AValue: Int64): Boolean;
    Function TryToDouble(out AValue: Double): Boolean;
    Function IndexOf(const AValue: WideString; IgnoreCase: Boolean): SizeInt; overload;
    Function LastIndexOf(const AValue: WideString; IgnoreCase: Boolean): SizeInt; overload;
    Function EqualsText(const AValue: WideString): Boolean;
    Function IsOneOf(const AValues: array of WideString; IgnoreCase: Boolean = False): Boolean;
    Function Left(ACount: SizeInt): WideString;
    Function Right(ACount: SizeInt): WideString;
    Function Replicate(ACount: SizeInt): WideString;
    Function SplitLines: TWideStringArray;
    Function Truncate(AMaxLength: SizeInt; const AEllipsis: WideString = #$2026): WideString;
    property Chars[AIndex: SizeInt]: WideChar read GetChar;
    property Length: SizeInt read GetLength;
  end;

  { TUnicodeStringHelper }

  TUnicodeStringHelper = Type Helper for UnicodeString
  Private
    Function GetChar(AIndex : SizeInt) : UnicodeChar;
    Function GetLength : SizeInt;
  public
    const Empty = '';
    // Methods
    Class Function Compare(const A: UnicodeString; const B: UnicodeString): Integer; overload; static; //inline;
    Class Function Compare(const A: UnicodeString; const B: UnicodeString; IgnoreCase: Boolean): Integer; overload; static; //inline; //deprecated 'Use same with TCompareOptions';
    Class Function Compare(const A: UnicodeString; const B: UnicodeString; Options: TCompareOptions): Integer; overload; static; // inline;
    Class Function Compare(const A: UnicodeString; IndexA: SizeInt; const B: UnicodeString; IndexB: SizeInt; ALen: SizeInt): Integer; overload; static; // inline;
    Class Function Compare(const A: UnicodeString; IndexA: SizeInt; const B: UnicodeString; IndexB: SizeInt; ALen: SizeInt; IgnoreCase: Boolean): Integer; overload; static; // inline; //deprecated 'Use same with TCompareOptions';
    Class Function Compare(const A: UnicodeString; IndexA: SizeInt; const B: UnicodeString; IndexB: SizeInt; ALen: SizeInt; Options: TCompareOptions): Integer; overload; static;//  inline;
    Class Function CompareOrdinal(const A: UnicodeString; const B: UnicodeString): Integer; overload; static;
    Class Function CompareOrdinal(const A: UnicodeString; IndexA: SizeInt; const B: UnicodeString; IndexB: SizeInt; ALen: SizeInt): Integer; overload; static;
    Class Function CompareText(const A: UnicodeString; const B: UnicodeString): Integer; static; inline;
    Class Function Copy(const Str: UnicodeString): UnicodeString; inline; static;
    Class Function Create(AChar: UnicodeChar; ACount: SizeInt): UnicodeString; overload; inline; static;
    Class Function Create(const AValue: array of UnicodeChar): UnicodeString; overload; static;
    Class Function Create(const AValue: array of UnicodeChar; StartIndex: SizeInt; ALen: SizeInt): UnicodeString; overload; static;
    Class Function EndsText(const ASubText, AText: UnicodeString): Boolean; static;
    Class Function StartsText(const ASubText, AText: UnicodeString): Boolean; static;
    Class Function Equals(const a: UnicodeString; const b: UnicodeString): Boolean; overload; static;
    Class Function Format(const AFormat: UnicodeString; const args: array of const): UnicodeString; overload; static;
    Class Function IsNullOrEmpty(const AValue: UnicodeString): Boolean; static;
    Class Function IsNullOrWhiteSpace(const AValue: UnicodeString): Boolean; static;
    Class Function Join(const Separator: UnicodeString; const Values: array of const): UnicodeString; overload; static;
    Class Function Join(const Separator: UnicodeString; const Values: array of UnicodeString): UnicodeString; overload; static;
    Class Function Join(const Separator: UnicodeString; const Values: array of UnicodeString; StartIndex: SizeInt; ACount: SizeInt): UnicodeString; overload; static;
    Class Function LowerCase(const S: UnicodeString): UnicodeString; overload; static; inline;
    Class Function Parse(const AValue: Boolean): UnicodeString; overload; static; inline;
    Class Function Parse(const AValue: Extended): UnicodeString; overload; static;inline;
    Class Function Parse(const AValue: Int64): UnicodeString; overload; static; inline;
    Class Function Parse(const AValue: Integer): UnicodeString; overload; static; inline;
    Class Function ToBoolean(const S: UnicodeString): Boolean; overload; static; inline;
    Class Function ToDouble(const S: UnicodeString): Double; overload; static; inline;
    Class Function ToExtended(const S: UnicodeString): Extended; overload; static; inline;
    Class Function ToInt64(const S: UnicodeString): Int64; overload; static; inline;
    Class Function ToInteger(const S: UnicodeString): Integer; overload; static; inline;
    Class Function ToSingle(const S: UnicodeString): Single; overload; static; inline;
    Class Function UpperCase(const S: UnicodeString): UnicodeString; overload; static; inline;
    Function CompareTo(const B: UnicodeString): Integer;
    Function Contains(const AValue: UnicodeString; IgnoreCase: Boolean = False): Boolean;
    procedure CopyTo(SourceIndex: SizeInt; var destination: array of UnicodeChar; DestinationIndex: SizeInt; ACount: SizeInt);
    Function CountChar(const C: UnicodeChar): SizeInt;
    Function DeQuotedString: UnicodeString; overload;
    Function DeQuotedString(const AQuoteChar: UnicodeChar): UnicodeString; overload;
    Function EndsWith(const AValue: UnicodeString): Boolean; overload; inline;
    Function EndsWith(const AValue: UnicodeString; IgnoreCase: Boolean): Boolean; overload;
    Function Equals(const AValue: UnicodeString; IgnoreCase: Boolean = False): Boolean; overload;
    Function Format(const args: array of const): UnicodeString; overload;
    Function GetHashCode: Integer;
    Function IndexOf(AValue: UnicodeChar): SizeInt; overload; inline;
    Function IndexOf(const AValue: UnicodeString): SizeInt; overload; inline;
    Function IndexOf(AValue: UnicodeChar; StartIndex: SizeInt): SizeInt; overload;
    Function IndexOf(const AValue: UnicodeString; StartIndex: SizeInt): SizeInt; overload;
    Function IndexOf(AValue: UnicodeChar; StartIndex: SizeInt; ACount: SizeInt): SizeInt; overload;
    Function IndexOf(const AValue: UnicodeString; StartIndex: SizeInt; ACount: SizeInt): SizeInt; overload;
    Function IndexOfUnQuoted(const AValue: UnicodeString; StartQuote, EndQuote: UnicodeChar; StartIndex: SizeInt = 0): SizeInt; overload;
    Function IndexOfAny(const AnyOf: array of UnicodeChar): SizeInt; overload;
    Function IndexOfAny(const AnyOf: array of UnicodeChar; StartIndex: SizeInt): SizeInt; overload;
    Function IndexOfAny(const AnyOf: array of UnicodeChar; StartIndex: SizeInt; ACount: SizeInt): SizeInt; overload;
    Function IndexOfAny(const AnyOf: array of UnicodeString): SizeInt; overload;
    Function IndexOfAny(const AnyOf: array of UnicodeString; StartIndex: SizeInt): SizeInt; overload;
    Function IndexOfAny(const AnyOf: array of UnicodeString; StartIndex: SizeInt; ACount: SizeInt): SizeInt; overload;
    Function IndexOfAny(const AnyOf: array of UnicodeString; StartIndex: SizeInt; ACount: SizeInt; Out AMatch : SizeInt): SizeInt; overload;
    Function IndexOfAnyUnquoted(const AnyOf: array of UnicodeChar; StartQuote, EndQuote: UnicodeChar): SizeInt; overload;
    Function IndexOfAnyUnquoted(const AnyOf: array of UnicodeChar; StartQuote, EndQuote: UnicodeChar; StartIndex: SizeInt): SizeInt; overload;
    Function IndexOfAnyUnquoted(const AnyOf: array of UnicodeChar; StartQuote, EndQuote: UnicodeChar; StartIndex: SizeInt; ACount: SizeInt): SizeInt; overload;
    function IndexOfAnyUnquoted(const AnyOf: array of UnicodeString; StartQuote, EndQuote: UnicodeChar; StartIndex: SizeInt; Out Matched: SizeInt): SizeInt; overload;
    Function Insert(StartIndex: SizeInt; const AValue: UnicodeString): UnicodeString;
    Function IsDelimiter(const Delimiters: UnicodeString; Index: SizeInt): Boolean;
    Function IsEmpty: Boolean;
    Function LastDelimiter(const Delims: UnicodeString): SizeInt;
    Function LastIndexOf(AValue: UnicodeChar): SizeInt; overload;
    Function LastIndexOf(const AValue: UnicodeString): SizeInt; overload;
    Function LastIndexOf(AValue: UnicodeChar; AStartIndex: SizeInt): SizeInt; overload;
    Function LastIndexOf(const AValue: UnicodeString; AStartIndex: SizeInt): SizeInt; overload;
    Function LastIndexOf(AValue: UnicodeChar; AStartIndex: SizeInt; ACount: SizeInt): SizeInt; overload;
    Function LastIndexOf(const AValue: UnicodeString; AStartIndex: SizeInt; ACount: SizeInt): SizeInt; overload;
    Function LastIndexOfAny(const AnyOf: array of UnicodeChar): SizeInt; overload;
    Function LastIndexOfAny(const AnyOf: array of UnicodeChar; AStartIndex: SizeInt): SizeInt; overload;
    Function LastIndexOfAny(const AnyOf: array of UnicodeChar; AStartIndex: SizeInt; ACount: SizeInt): SizeInt; overload;
    Function PadLeft(ATotalWidth: SizeInt): UnicodeString; overload; inline;
    Function PadLeft(ATotalWidth: SizeInt; PaddingChar: UnicodeChar): UnicodeString; overload; inline;
    Function PadRight(ATotalWidth: SizeInt): UnicodeString; overload; inline;
    Function PadRight(ATotalWidth: SizeInt; PaddingChar: UnicodeChar): UnicodeString; overload; inline;
    Function QuotedString: UnicodeString; overload;
    Function QuotedString(const AQuoteChar: UnicodeChar): UnicodeString; overload;
    Function Remove(StartIndex: SizeInt): UnicodeString; overload; inline;
    Function Remove(StartIndex: SizeInt; ACount: SizeInt): UnicodeString; overload; inline;
    Function Replace(OldChar: UnicodeChar; NewChar: UnicodeChar): UnicodeString; overload;
    Function Replace(OldChar: UnicodeChar; NewChar: UnicodeChar; ReplaceFlags: TReplaceFlags): UnicodeString; overload;
    Function Replace(const OldValue: UnicodeString; const NewValue: UnicodeString): UnicodeString; overload;
    Function Replace(const OldValue: UnicodeString; const NewValue: UnicodeString; ReplaceFlags: TReplaceFlags): UnicodeString; overload;
    Function Split(const Separators: array of UnicodeChar): TUnicodeStringArray; overload;
    Function Split(const Separators: array of UnicodeChar; ACount: SizeInt): TUnicodeStringArray; overload;
    Function Split(const Separators: array of UnicodeChar; Options: TStringSplitOptions): TUnicodeStringArray; overload;
    Function Split(const Separators: array of UnicodeChar; ACount: SizeInt; Options: TStringSplitOptions): TUnicodeStringArray; overload;
    Function Split(const Separators: array of UnicodeString): TUnicodeStringArray; overload;
    Function Split(const Separators: array of UnicodeString; ACount: SizeInt): TUnicodeStringArray; overload;
    Function Split(const Separators: array of UnicodeString; Options: TStringSplitOptions): TUnicodeStringArray; overload;
    Function Split(const Separators: array of UnicodeString; ACount: SizeInt; Options: TStringSplitOptions): TUnicodeStringArray; overload;
    Function Split(const Separators: array of UnicodeChar; AQuote: UnicodeChar): TUnicodeStringArray; overload;
    Function Split(const Separators: array of UnicodeChar; AQuoteStart, AQuoteEnd: UnicodeChar): TUnicodeStringArray; overload;
    Function Split(const Separators: array of UnicodeChar; AQuoteStart, AQuoteEnd: UnicodeChar; Options: TStringSplitOptions): TUnicodeStringArray; overload;
    Function Split(const Separators: array of UnicodeChar; AQuoteStart, AQuoteEnd: UnicodeChar; ACount: SizeInt): TUnicodeStringArray; overload;
    Function Split(const Separators: array of UnicodeChar; AQuoteStart, AQuoteEnd: UnicodeChar; ACount: SizeInt; Options: TStringSplitOptions): TUnicodeStringArray; overload;
    Function Split(const Separators: array of UnicodeString; AQuote: UnicodeChar): TUnicodeStringArray; overload;
    Function Split(const Separators: array of UnicodeString; AQuoteStart, AQuoteEnd: UnicodeChar): TUnicodeStringArray; overload;
    Function Split(const Separators: array of UnicodeString; AQuoteStart, AQuoteEnd: UnicodeChar; Options: TStringSplitOptions): TUnicodeStringArray; overload;
    Function Split(const Separators: array of UnicodeString; AQuoteStart, AQuoteEnd: UnicodeChar; ACount: SizeInt): TUnicodeStringArray; overload;
    Function Split(const Separators: array of UnicodeString; AQuoteStart, AQuoteEnd: UnicodeChar; ACount: SizeInt; Options: TStringSplitOptions): TUnicodeStringArray; overload;
    Function StartsWith(const AValue: UnicodeString): Boolean; overload; inline;
    Function StartsWith(const AValue: UnicodeString; IgnoreCase: Boolean): Boolean; overload;
    Function Substring(AStartIndex: SizeInt): UnicodeString; overload;
    Function Substring(AStartIndex: SizeInt; ALen: SizeInt): UnicodeString; overload;
    Function ToBoolean: Boolean; overload; inline;
    Function ToInteger: Integer; overload; inline;
    Function ToInt64: Int64; overload; inline;
    Function ToSingle: Single; overload; inline;
    Function ToDouble: Double; overload; inline;
    Function ToExtended: Extended; overload; inline;
    Function ToCharArray: TCharArray; overload;
    Function ToCharArray(AStartIndex: SizeInt; ALen: SizeInt): TCharArray; overload;
    Function ToLower: UnicodeString; overload; inline;
    Function ToLowerInvariant: UnicodeString;
    Function ToUpper: UnicodeString; overload; inline;
    Function ToUpperInvariant: UnicodeString; inline;
    Function Trim: UnicodeString; overload;
    Function TrimLeft: UnicodeString; overload;
    Function TrimRight: UnicodeString; overload;
    Function Trim(const ATrimChars: array of UnicodeChar): UnicodeString; overload;
    Function TrimLeft(const ATrimChars: array of UnicodeChar): UnicodeString; overload;
    Function TrimRight(const ATrimChars: array of UnicodeChar): UnicodeString; overload;
    Function TrimEnd(const ATrimChars: array of UnicodeChar): UnicodeString; deprecated 'Use TrimRight';
    Function TrimStart(const ATrimChars: array of UnicodeChar): UnicodeString; deprecated 'Use TrimLeft';
    { beyond Delphi }
    Function IsAscii: Boolean;
    Function ToInteger(ADefault: Integer): Integer; overload;
    Function ToInt64(ADefault: Int64): Int64; overload;
    Function ToDouble(ADefault: Double): Double; overload;
    Function TryToInteger(out AValue: Integer): Boolean;
    Function TryToInt64(out AValue: Int64): Boolean;
    Function TryToDouble(out AValue: Double): Boolean;
    Function IndexOf(const AValue: UnicodeString; IgnoreCase: Boolean): SizeInt; overload;
    Function LastIndexOf(const AValue: UnicodeString; IgnoreCase: Boolean): SizeInt; overload;
    Function EqualsText(const AValue: UnicodeString): Boolean;
    Function IsOneOf(const AValues: array of UnicodeString; IgnoreCase: Boolean = False): Boolean;
    Function Left(ACount: SizeInt): UnicodeString;
    Function Right(ACount: SizeInt): UnicodeString;
    Function Replicate(ACount: SizeInt): UnicodeString;
    Function SplitLines: TUnicodeStringArray;
    Function Truncate(AMaxLength: SizeInt; const AEllipsis: UnicodeString = #$2026): UnicodeString;
    property Chars[AIndex: SizeInt]: UnicodeChar read GetChar;
    property Length: SizeInt read GetLength;
  end;

    { TShortStringHelper }

    TShortStringHelper = Type Helper for ShortString
    Private
      Function GetChar(AIndex : SizeInt) : AnsiChar;
      Function GetLength : SizeInt;
    public
      const Empty = '';
      // Methods
      Class Function Compare(const A: ShortString; const B: ShortString): Integer; overload; static; //inline;
      Class Function Compare(const A: ShortString; const B: ShortString; IgnoreCase: Boolean): Integer; overload; static; //inline; //deprecated 'Use same with TCompareOptions';
      Class Function Compare(const A: ShortString; const B: ShortString; Options: TCompareOptions): Integer; overload; static; // inline;
      Class Function Compare(const A: ShortString; IndexA: SizeInt; const B: ShortString; IndexB: SizeInt; ALen: SizeInt): Integer; overload; static; // inline;
      Class Function Compare(const A: ShortString; IndexA: SizeInt; const B: ShortString; IndexB: SizeInt; ALen: SizeInt; IgnoreCase: Boolean): Integer; overload; static; // inline; //deprecated 'Use same with TCompareOptions';
      Class Function Compare(const A: ShortString; IndexA: SizeInt; const B: ShortString; IndexB: SizeInt; ALen: SizeInt; Options: TCompareOptions): Integer; overload; static;//  inline;
      Class Function CompareOrdinal(const A: ShortString; const B: ShortString): Integer; overload; static;
      Class Function CompareOrdinal(const A: ShortString; IndexA: SizeInt; const B: ShortString; IndexB: SizeInt; ALen: SizeInt): Integer; overload; static;
      Class Function CompareText(const A: ShortString; const B: ShortString): Integer; static; inline;
      Class Function Copy(const Str: ShortString): ShortString; inline; static;
      Class Function Create(AChar: AnsiChar; ACount: SizeInt): ShortString; overload; inline; static;
      Class Function Create(const AValue: array of AnsiChar): ShortString; overload; static;
      Class Function Create(const AValue: array of AnsiChar; StartIndex: SizeInt; ALen: SizeInt): ShortString; overload; static;
      Class Function EndsText(const ASubText, AText: ShortString): Boolean; static;
      Class Function StartsText(const ASubText, AText: ShortString): Boolean; static;
      Class Function Equals(const a: ShortString; const b: ShortString): Boolean; overload; static;
      Class Function Format(const AFormat: ShortString; const args: array of const): ShortString; overload; static;
      Class Function IsNullOrEmpty(const AValue: ShortString): Boolean; static;
      Class Function IsNullOrWhiteSpace(const AValue: ShortString): Boolean; static;
      Class Function Join(const Separator: ShortString; const Values: array of const): ShortString; overload; static;
      Class Function Join(const Separator: ShortString; const Values: array of ShortString): ShortString; overload; static;
      Class Function Join(const Separator: ShortString; const Values: array of ShortString; StartIndex: SizeInt; ACount: SizeInt): ShortString; overload; static;
      Class Function LowerCase(const S: ShortString): ShortString; overload; static; inline;
      Class Function Parse(const AValue: Boolean): ShortString; overload; static; inline;
      Class Function Parse(const AValue: Extended): ShortString; overload; static;inline;
      Class Function Parse(const AValue: Int64): ShortString; overload; static; inline;
      Class Function Parse(const AValue: Integer): ShortString; overload; static; inline;
      Class Function ToBoolean(const S: ShortString): Boolean; overload; static; inline;
      Class Function ToDouble(const S: ShortString): Double; overload; static; inline;
      Class Function ToExtended(const S: ShortString): Extended; overload; static; inline;
      Class Function ToInt64(const S: ShortString): Int64; overload; static; inline;
      Class Function ToInteger(const S: ShortString): Integer; overload; static; inline;
      Class Function ToSingle(const S: ShortString): Single; overload; static; inline;
      Class Function UpperCase(const S: ShortString): ShortString; overload; static; inline;
      Function CompareTo(const B: ShortString): Integer;
      Function Contains(const AValue: ShortString; IgnoreCase: Boolean = False): Boolean;
      procedure CopyTo(SourceIndex: SizeInt; var destination: array of AnsiChar; DestinationIndex: SizeInt; ACount: SizeInt);
      Function CountChar(const C: AnsiChar): SizeInt;
      Function DeQuotedString: ShortString; overload;
      Function DeQuotedString(const AQuoteChar: AnsiChar): ShortString; overload;
      Function EndsWith(const AValue: ShortString): Boolean; overload; inline;
      Function EndsWith(const AValue: ShortString; IgnoreCase: Boolean): Boolean; overload;
      Function Equals(const AValue: ShortString; IgnoreCase: Boolean = False): Boolean; overload;
      Function Format(const args: array of const): ShortString; overload;
      Function GetHashCode: Integer;
      Function IndexOf(AValue: AnsiChar): SizeInt; overload; inline;
      Function IndexOf(const AValue: ShortString): SizeInt; overload; inline;
      Function IndexOf(AValue: AnsiChar; StartIndex: SizeInt): SizeInt; overload;
      Function IndexOf(const AValue: ShortString; StartIndex: SizeInt): SizeInt; overload;
      Function IndexOf(AValue: AnsiChar; StartIndex: SizeInt; ACount: SizeInt): SizeInt; overload;
      Function IndexOf(const AValue: ShortString; StartIndex: SizeInt; ACount: SizeInt): SizeInt; overload;
      Function IndexOfUnQuoted(const AValue: ShortString; StartQuote, EndQuote: AnsiChar; StartIndex: SizeInt = 0): SizeInt; overload;
      Function IndexOfAny(const AnyOf: array of AnsiChar): SizeInt; overload;
      Function IndexOfAny(const AnyOf: array of AnsiChar; StartIndex: SizeInt): SizeInt; overload;
      Function IndexOfAny(const AnyOf: array of AnsiChar; StartIndex: SizeInt; ACount: SizeInt): SizeInt; overload;
      Function IndexOfAny(const AnyOf: array of ShortString): SizeInt; overload;
      Function IndexOfAny(const AnyOf: array of ShortString; StartIndex: SizeInt): SizeInt; overload;
      Function IndexOfAny(const AnyOf: array of ShortString; StartIndex: SizeInt; ACount: SizeInt): SizeInt; overload;
      Function IndexOfAny(const AnyOf: array of ShortString; StartIndex: SizeInt; ACount: SizeInt; Out AMatch : SizeInt): SizeInt; overload;
      Function IndexOfAnyUnquoted(const AnyOf: array of AnsiChar; StartQuote, EndQuote: AnsiChar): SizeInt; overload;
      Function IndexOfAnyUnquoted(const AnyOf: array of AnsiChar; StartQuote, EndQuote: AnsiChar; StartIndex: SizeInt): SizeInt; overload;
      Function IndexOfAnyUnquoted(const AnyOf: array of AnsiChar; StartQuote, EndQuote: AnsiChar; StartIndex: SizeInt; ACount: SizeInt): SizeInt; overload;
      function IndexOfAnyUnquoted(const AnyOf: array of ShortString; StartQuote, EndQuote: AnsiChar; StartIndex: SizeInt; Out Matched: SizeInt): SizeInt; overload;
      Function Insert(StartIndex: SizeInt; const AValue: ShortString): ShortString;
      Function IsDelimiter(const Delimiters: ShortString; Index: SizeInt): Boolean;
      Function IsEmpty: Boolean;
      Function LastDelimiter(const Delims: ShortString): SizeInt;
      Function LastIndexOf(AValue: AnsiChar): SizeInt; overload;
      Function LastIndexOf(const AValue: ShortString): SizeInt; overload;
      Function LastIndexOf(AValue: AnsiChar; AStartIndex: SizeInt): SizeInt; overload;
      Function LastIndexOf(const AValue: ShortString; AStartIndex: SizeInt): SizeInt; overload;
      Function LastIndexOf(AValue: AnsiChar; AStartIndex: SizeInt; ACount: SizeInt): SizeInt; overload;
      Function LastIndexOf(const AValue: ShortString; AStartIndex: SizeInt; ACount: SizeInt): SizeInt; overload;
      Function LastIndexOfAny(const AnyOf: array of AnsiChar): SizeInt; overload;
      Function LastIndexOfAny(const AnyOf: array of AnsiChar; AStartIndex: SizeInt): SizeInt; overload;
      Function LastIndexOfAny(const AnyOf: array of AnsiChar; AStartIndex: SizeInt; ACount: SizeInt): SizeInt; overload;
      Function PadLeft(ATotalWidth: SizeInt): ShortString; overload; inline;
      Function PadLeft(ATotalWidth: SizeInt; PaddingChar: AnsiChar): ShortString; overload; inline;
      Function PadRight(ATotalWidth: SizeInt): ShortString; overload; inline;
      Function PadRight(ATotalWidth: SizeInt; PaddingChar: AnsiChar): ShortString; overload; inline;
      Function QuotedString: ShortString; overload;
      Function QuotedString(const AQuoteChar: AnsiChar): ShortString; overload;
      Function Remove(StartIndex: SizeInt): ShortString; overload; inline;
      Function Remove(StartIndex: SizeInt; ACount: SizeInt): ShortString; overload; inline;
      Function Replace(OldChar: AnsiChar; NewChar: AnsiChar): ShortString; overload;
      Function Replace(OldChar: AnsiChar; NewChar: AnsiChar; ReplaceFlags: TReplaceFlags): ShortString; overload;
      Function Replace(const OldValue: ShortString; const NewValue: ShortString): ShortString; overload;
      Function Replace(const OldValue: ShortString; const NewValue: ShortString; ReplaceFlags: TReplaceFlags): ShortString; overload;
      Function Split(const Separators: array of AnsiChar): TShortStringArray; overload;
      Function Split(const Separators: array of AnsiChar; ACount: SizeInt): TShortStringArray; overload;
      Function Split(const Separators: array of AnsiChar; Options: TStringSplitOptions): TShortStringArray; overload;
      Function Split(const Separators: array of AnsiChar; ACount: SizeInt; Options: TStringSplitOptions): TShortStringArray; overload;
      Function Split(const Separators: array of ShortString): TShortStringArray; overload;
      Function Split(const Separators: array of ShortString; ACount: SizeInt): TShortStringArray; overload;
      Function Split(const Separators: array of ShortString; Options: TStringSplitOptions): TShortStringArray; overload;
      Function Split(const Separators: array of ShortString; ACount: SizeInt; Options: TStringSplitOptions): TShortStringArray; overload;
      Function Split(const Separators: array of AnsiChar; AQuote: AnsiChar): TShortStringArray; overload;
      Function Split(const Separators: array of AnsiChar; AQuoteStart, AQuoteEnd: AnsiChar): TShortStringArray; overload;
      Function Split(const Separators: array of AnsiChar; AQuoteStart, AQuoteEnd: AnsiChar; Options: TStringSplitOptions): TShortStringArray; overload;
      Function Split(const Separators: array of AnsiChar; AQuoteStart, AQuoteEnd: AnsiChar; ACount: SizeInt): TShortStringArray; overload;
      Function Split(const Separators: array of AnsiChar; AQuoteStart, AQuoteEnd: AnsiChar; ACount: SizeInt; Options: TStringSplitOptions): TShortStringArray; overload;
      Function Split(const Separators: array of ShortString; AQuote: AnsiChar): TShortStringArray; overload;
      Function Split(const Separators: array of ShortString; AQuoteStart, AQuoteEnd: AnsiChar): TShortStringArray; overload;
      Function Split(const Separators: array of ShortString; AQuoteStart, AQuoteEnd: AnsiChar; Options: TStringSplitOptions): TShortStringArray; overload;
      Function Split(const Separators: array of ShortString; AQuoteStart, AQuoteEnd: AnsiChar; ACount: SizeInt): TShortStringArray; overload;
      Function Split(const Separators: array of ShortString; AQuoteStart, AQuoteEnd: AnsiChar; ACount: SizeInt; Options: TStringSplitOptions): TShortStringArray; overload;
      Function StartsWith(const AValue: ShortString): Boolean; overload; inline;
      Function StartsWith(const AValue: ShortString; IgnoreCase: Boolean): Boolean; overload;
      Function Substring(AStartIndex: SizeInt): ShortString; overload;
      Function Substring(AStartIndex: SizeInt; ALen: SizeInt): ShortString; overload;
      Function ToBoolean: Boolean; overload; inline;
      Function ToInteger: Integer; overload; inline;
      Function ToInt64: Int64; overload; inline;
      Function ToSingle: Single; overload; inline;
      Function ToDouble: Double; overload; inline;
      Function ToExtended: Extended; overload; inline;
      Function ToCharArray: TCharArray; overload;
      Function ToCharArray(AStartIndex: SizeInt; ALen: SizeInt): TCharArray; overload;
      Function ToLower: ShortString; overload; inline;
      Function ToLowerInvariant: ShortString;
      Function ToUpper: ShortString; overload; inline;
      Function ToUpperInvariant: ShortString; inline;
      Function Trim: ShortString; overload;
      Function TrimLeft: ShortString; overload;
      Function TrimRight: ShortString; overload;
      Function Trim(const ATrimChars: array of AnsiChar): ShortString; overload;
      Function TrimLeft(const ATrimChars: array of AnsiChar): ShortString; overload;
      Function TrimRight(const ATrimChars: array of AnsiChar): ShortString; overload;
      Function TrimEnd(const ATrimChars: array of AnsiChar): ShortString; deprecated 'Use TrimRight';
      Function TrimStart(const ATrimChars: array of AnsiChar): ShortString; deprecated 'Use TrimLeft';
      { beyond Delphi }
      Function IsAscii: Boolean;
      Function ToInteger(ADefault: Integer): Integer; overload;
      Function ToInt64(ADefault: Int64): Int64; overload;
      Function ToDouble(ADefault: Double): Double; overload;
      Function TryToInteger(out AValue: Integer): Boolean;
      Function TryToInt64(out AValue: Int64): Boolean;
      Function TryToDouble(out AValue: Double): Boolean;
      Function IndexOf(const AValue: ShortString; IgnoreCase: Boolean): SizeInt; overload;
      Function LastIndexOf(const AValue: ShortString; IgnoreCase: Boolean): SizeInt; overload;
      Function EqualsText(const AValue: ShortString): Boolean;
      Function IsOneOf(const AValues: array of ShortString; IgnoreCase: Boolean = False): Boolean;
      Function Left(ACount: SizeInt): ShortString;
      Function Right(ACount: SizeInt): ShortString;
      Function Replicate(ACount: SizeInt): ShortString;
      Function SplitLines: TShortStringArray;
      Function Truncate(AMaxLength: SizeInt; const AEllipsis: ShortString = '...'): ShortString;
      property Chars[AIndex: SizeInt]: AnsiChar read GetChar;
      property Length: SizeInt read GetLength;
    end;

{$IF SIZEOF(CHAR)=2}
  TStringHelper = Type helper(TUnicodeStringHelper) for UnicodeString
  end;
{$ELSE}
  TStringHelper = Type helper(TAnsiStringHelper) for ansistring
  end;
{$ENDIF}

  { how RoundDecimal and the float helpers' Round settle the dropped digits (the names of Java's RoundingMode):
    drHalfUp halves away from zero (2.5 -> 3, -2.5 -> -3, the default), drHalfDown halves toward zero,
    drHalfEven halves to the even digit (banker's, 2.5 -> 2, 3.5 -> 4), drUp away from zero, drDown toward
    zero (truncate), drCeiling toward +infinity, drFloor toward -infinity }
  TDecimalRounding = (drHalfUp, drHalfDown, drHalfEven, drUp, drDown, drCeiling, drFloor);

  TSingleHelper = Type Helper for Single
  Private
    Class Function RoundTripText(const AValue: Single; const AFormatSettings: TFormatSettings): string; static;
    Class Function ShortestDigits(const AValue: Single; out ADigits: ShortString; out ADecimalPoint: Integer): Boolean; static;
    Function GetB(AIndex: Cardinal): Byte;
    Function GetW(AIndex: Cardinal): Word;
    Function GetE: QWord; inline;
    Function GetF: QWord; inline;
    Function GetS: Boolean; inline;
    procedure SetB(AIndex: Cardinal; const AValue: Byte);
    procedure SetW(AIndex: Cardinal; const AValue: Word);
    procedure SetE(AValue: QWord);
    procedure SetF(AValue: QWord);
    procedure SetS(AValue: Boolean);
  public
{$push}
{$R-}
{$Q-}
    const
      Epsilon          : Single = 1.4012984643248170709e-45;
      MaxValue         : Single = 340282346638528859811704183484516925440.0;
      MinValue         : Single = -340282346638528859811704183484516925440.0;
      PositiveInfinity : Single = 1.0/0.0;
      NegativeInfinity : Single = -1.0/0.0;
      NaN              : Single = 0.0/0.0;
{$POP}
    Class Function IsNan(const AValue: Single): Boolean; overload; inline; static;
    Class Function IsInfinity(const AValue: Single): Boolean; overload; inline; static;
    Class Function IsNegativeInfinity(const AValue: Single): Boolean; overload; inline; static;
    Class Function IsPositiveInfinity(const AValue: Single): Boolean; overload; inline; static;
    Class Function Parse(const AString: string): Single; overload; inline; static;
    Class Function Parse(const AString: string; const AFormatSettings: TFormatSettings): Single; overload; inline; static;
    Class Function Size: Integer; inline; static;
    Class Function ToString(const AValue: Single): string; overload; inline; static;
    Class Function ToString(const AValue: Single; const AFormatSettings: TFormatSettings): string; overload; inline; static;
    Class Function ToString(const AValue: Single; const AFormat: TFloatFormat; const APrecision, ADigits: Integer): string; overload; inline; static;
    Class Function ToString(const AValue: Single; const AFormat: TFloatFormat; const APrecision, ADigits: Integer;
                               const AFormatSettings: TFormatSettings): string; overload; inline; static;
    Class Function TryParse(const AString: string; out AValue: Single): Boolean; overload; inline; static;
    Class Function TryParse(const AString: string; out AValue: Single; const AFormatSettings: TFormatSettings): Boolean; overload; inline; static;

    Procedure BuildUp(const ASignFlag: Boolean; const AMantissa: QWord; const AExponent: Integer);
    Function Exponent: Integer;
    Function Fraction: Extended;
    Function IsInfinity: Boolean; overload; inline;
    Function IsNan: Boolean; overload; inline;
    Function IsNegativeInfinity: Boolean; overload; inline;
    Function IsPositiveInfinity: Boolean; overload; inline;
    Function Mantissa: QWord;
    Function SpecialType: TFloatSpecial;
    Function ToString(const AFormat: TFloatFormat; const APrecision, ADigits: Integer): string; overload; inline;
    Function ToString(const AFormat: TFloatFormat; const APrecision, ADigits: Integer; const AFormatSettings: TFormatSettings): string; overload; inline;
    Function ToString(const AFormatSettings: TFormatSettings): string; overload; inline;
    Function ToString: string; overload; inline;

    { beyond Delphi }
    Function IsZero(const AEpsilon: Single = 0): Boolean;
    Function SameValue(const AValue: Single; const AEpsilon: Single = 0): Boolean;
    Function Round(ADecimals: Integer = 0): Single; overload;
    Function Round(ADecimals: Integer; AMode: TDecimalRounding): Single; overload;
    property Bytes [AIndex: Cardinal]: Byte read GetB write SetB;
    property Words[AIndex: Cardinal]: Word read GetW write SetW;
    property Sign: Boolean read GetS write SetS;
    property Exp: QWord read GetE write SetE;
    property Frac: QWord read GetF write SetF;
  end;

  TDoubleHelper = Type Helper for Double
  private
    Class Function RoundTripText(const AValue: Double; const AFormatSettings: TFormatSettings): string; static;
    Class Function ShortestDigits(const AValue: Double; out ADigits: ShortString; out ADecimalPoint: Integer): Boolean; static;
    Function GetB(AIndex: Cardinal): Byte;
    Function GetW(AIndex: Cardinal): Word;
    Function GetE: QWord; inline;
    Function GetF: QWord; inline;
    Function GetS: Boolean; inline;
    procedure SetB(AIndex: Cardinal; const AValue: Byte);
    procedure SetW(AIndex: Cardinal; const AValue: Word);
    procedure SetE(AValue: QWord);
    procedure SetF(AValue: QWord);
    procedure SetS(AValue: Boolean);
  public
    const
    {$push}
    {$R-}
    {$Q-}
      Epsilon          : Double = 4.9406564584124654418e-324;
      MaxValue         : Double = 1.7976931348623157081e+308;
      MinValue         : Double = -1.7976931348623157081e+308;
      PositiveInfinity : Double = 1.0/0.0;
      NegativeInfinity : Double = -1.0/0.0;
      NaN              : Double = 0.0/0.0;
    {$POP}
    Class Function IsInfinity(const AValue: Double): Boolean; overload; inline; static;
    Class Function IsNan(const AValue: Double): Boolean; overload; inline; static;
    Class Function IsNegativeInfinity(const AValue: Double): Boolean; overload; inline; static;
    Class Function IsPositiveInfinity(const AValue: Double): Boolean; overload; inline; static;
    Class Function Parse(const AString: string): Double; overload; inline; static;
    Class Function Parse(const AString: string; const AFormatSettings: TFormatSettings): Double; overload; inline; static;
    Class Function Size: Integer; inline; static;
    Class Function ToString(const AValue: Double): string; overload; inline; static;
    Class Function ToString(const AValue: Double; const AFormat: TFloatFormat; const APrecision, ADigits: Integer): string; overload; inline; static;
    Class Function ToString(const AValue: Double; const AFormat: TFloatFormat; const APrecision, ADigits: Integer;  const AFormatSettings: TFormatSettings): string; overload; inline; static;
    Class Function ToString(const AValue: Double; const AFormatSettings: TFormatSettings): string; overload; inline; static;
    Class Function TryParse(const AString: string; out AValue: Double): Boolean; overload; inline; static;
    Class Function TryParse(const AString: string; out AValue: Double; const AFormatSettings: TFormatSettings): Boolean; overload; inline; static;

    Procedure BuildUp(const ASignFlag: Boolean; const AMantissa: QWord; const AExponent: Integer);
    Function Exponent: Integer;
    Function Fraction: Extended;
    Function IsInfinity: Boolean; overload; inline;
    Function IsNan: Boolean; overload; inline;
    Function IsNegativeInfinity: Boolean; overload; inline;
    Function IsPositiveInfinity: Boolean; overload; inline;
    Function Mantissa: QWord;
    Function SpecialType: TFloatSpecial;
    Function ToString(const AFormat: TFloatFormat; const APrecision, ADigits: Integer): string; overload; inline;
    Function ToString(const AFormat: TFloatFormat; const APrecision, ADigits: Integer; const AFormatSettings: TFormatSettings): string; overload; inline;
    Function ToString(const AFormatSettings: TFormatSettings): string; overload; inline;
    Function ToString: string; overload; inline;

    { beyond Delphi }
    Function IsZero(const AEpsilon: Double = 0): Boolean;
    Function SameValue(const AValue: Double; const AEpsilon: Double = 0): Boolean;
    Function Round(ADecimals: Integer = 0): Double; overload;
    Function Round(ADecimals: Integer; AMode: TDecimalRounding): Double; overload;
    property Bytes [AIndex: Cardinal]: Byte read GetB write SetB;  // 0..7
    property Words [AIndex: Cardinal]: Word read GetW write SetW; // 0..3
    property Sign: Boolean read GetS write SetS;
    property Exp: QWord read GetE write SetE;
    property Frac: QWord read GetF write SetF;
  end;

  TRealHelper = Type Helper(TDoubleHelper) for Real
  end;

{$ifdef FPC_HAS_TYPE_EXTENDED}
  TExtendedHelper = Type Helper for Extended
  private
    Class Function RoundTripText(const AValue: Extended; const AFormatSettings: TFormatSettings): string; static;
    Class Function ShortestDigits(const AValue: Extended; out ADigits: ShortString; out ADecimalPoint: Integer): Boolean; static;
    Function GetB(AIndex: Cardinal): Byte;
    Function GetW(AIndex: Cardinal): Word;
    Function GetE: QWord; inline;
    Function GetF: QWord; inline;
    Function GetS: Boolean; inline;
    procedure SetB(AIndex: Cardinal; const AValue: Byte);
    procedure SetW(AIndex: Cardinal; const AValue: Word);
    procedure SetE(AValue: QWord);
    procedure SetF(AValue: QWord);
    procedure SetS(AValue: Boolean);
  public
    {$push}
    {$R-}
    {$Q-}
    const
      Epsilon           : Extended = 3.64519953188247460253e-4951;
      MaxValue          : Extended = 1.18973149535723176505e+4932;
      MinValue          : Extended = -1.18973149535723176505e+4932;
      PositiveInfinity  : Extended = 1.0/0.0;
      NegativeInfinity  : Extended = -1.0/0.0;
      NaN               : Extended = 0.0/0.0;
    {$POP}
    Class Function ToString(const AValue: Extended): string; overload; inline; static;
    Class Function ToString(const AValue: Extended; const AFormatSettings: TFormatSettings): string; overload; inline; static;
    Class Function ToString(const AValue: Extended; const AFormat: TFloatFormat; const APrecision, ADigits: Integer): string; overload; inline; static;
    Class Function ToString(const AValue: Extended; const AFormat: TFloatFormat; const APrecision, ADigits: Integer; const AFormatSettings: TFormatSettings): string; overload; inline; static;
    Class Function Parse(const AString: string): Extended; overload; inline; static;
    Class Function Parse(const AString: string; const AFormatSettings: TFormatSettings): Extended; overload; inline; static;
    Class Function TryParse(const AString: string; out AValue: Extended): Boolean; overload; inline; static;
    Class Function TryParse(const AString: string; out AValue: Extended; const AFormatSettings: TFormatSettings): Boolean; overload; inline; static;
    Class Function IsNan(const AValue: Extended): Boolean; overload; inline; static;
    Class Function IsInfinity(const AValue: Extended): Boolean; overload; inline; static;
    Class Function IsNegativeInfinity(const AValue: Extended): Boolean; overload; inline; static;
    Class Function IsPositiveInfinity(const AValue: Extended): Boolean; overload; inline; static;
    Class Function Size: Integer; inline; static;

    procedure BuildUp(const ASignFlag: Boolean; const AMantissa: QWord; Const AExponent: Integer);
    Function Exponent: Integer;
    Function Fraction: Extended;
    Function IsInfinity: Boolean; overload; inline;
    Function IsNan: Boolean; overload; inline;
    Function IsNegativeInfinity: Boolean; overload; inline;
    Function IsPositiveInfinity: Boolean; overload; inline;
    Function Mantissa: QWord;
    Function SpecialType: TFloatSpecial;
    Function ToString(const AFormat: TFloatFormat; const APrecision, ADigits: Integer): string; overload; inline;
    Function ToString(const AFormat: TFloatFormat; const APrecision, ADigits: Integer;  const AFormatSettings: TFormatSettings): string; overload; inline;
    Function ToString(const AFormatSettings: TFormatSettings): string; overload; inline;
    Function ToString: string; overload; inline;

    { beyond Delphi }
    Function IsZero(const AEpsilon: Extended = 0): Boolean;
    Function SameValue(const AValue: Extended; const AEpsilon: Extended = 0): Boolean;
    Function Round(ADecimals: Integer = 0): Extended; overload;
    Function Round(ADecimals: Integer; AMode: TDecimalRounding): Extended; overload;
    property Bytes [AIndex: Cardinal]: Byte read GetB write SetB;
    property Words [AIndex: Cardinal]: Word read GetW write SetW;
    property Sign: Boolean read GetS write SetS;
    property Exp: QWord read GetE write SetE;
    property Frac: QWord read GetF write SetF;
  end;
{$ENDIF FPC_HAS_TYPE_EXTENDED}

  nibble           = 0..15;
  TNibbleBitIndex  = 0..3;

  // TByteBitIndex is already defined
  TByteNibbleIndex = 0..1;

  TByteOverlay = bitpacked record case integer of     // for fast extraction of bits
    0: (AsBit:    bitpacked array[TByteBitIndex]    of boolean);
    1: (AsNibble: bitpacked array[TByteNibbleIndex] of nibble);
    2: (AsByte:   byte);
  end;

  TByteHelper = Type Helper for Byte
  const
    MaxValue  = High(byte);
    MinValue  = Low(byte);
    MaxBit    = High(TByteBitIndex);
    MinBit    = Low(TByteBitIndex);
    MaxNibble = High(TByteNibbleIndex);
    MinNibble = Low(TByteNibbleIndex);
  public
    { beyond Delphi }
    Function Clamp(const AMin, AMax: Byte): Byte; inline;
    Function InRange(const AMin, AMax: Byte): Boolean; inline;
    Function IsEven: Boolean; inline;
    Function IsOdd: Boolean; inline;
    Class Function Parse(const AString: string): Byte; inline; static;
    Class Function Size: Integer; inline; static;
    Class Function ToString(const AValue: Byte): string; overload; inline; static;
    Class Function TryParse(const AString: string; out AValue: Byte): Boolean; inline; static;
  protected
    function  GetBit(const aIndex: TByteBitIndex): boolean; inline;
    procedure PutBit(const aIndex: TByteBitIndex; const aNewValue: boolean); inline;
    function  GetNibble(const aIndex: TByteNibbleIndex): nibble; inline;
    procedure PutNibble(const aIndex: TByteNibbleIndex; const aNewValue: nibble); inline;
  public
    Function ToBoolean: Boolean; inline;
    Function ToDouble: Double; inline;
    Function ToExtended: Extended; inline;
    Function ToBinString:string;
    Function ToHexString(const AMinDigits: Integer): string; overload; inline;
    Function ToHexString: string; overload; inline;
    Function ToSingle: Single; inline;
    Function ToString: string; overload; inline;
    Function SetBit(const Index: TByteBitIndex) : Byte; inline;
    Function ClearBit(const Index: TByteBitIndex) : Byte; inline;
    Function ToggleBit(const Index: TByteBitIndex) : Byte; inline;
    Function TestBit(const Index:TByteBitIndex):Boolean; inline;
    procedure Clear; inline;
    function  HighestSetBitPos: int8; inline;
    function  LowestSetBitPos: int8; inline;
    function  SetBitsCount: byte; inline;
    property  Bits [aIndex: TByteBitIndex]: boolean   read GetBit    write PutBit;
    property  Nibbles [aIndex: TByteNibbleIndex]: nibble read GetNibble write PutNibble;
  end;

  // TShortIntBitIndex is already defined

  TShortIntNibbleIndex = TByteNibbleIndex;

  TShortIntOverlay = TByteOverlay;

  TShortIntHelper = Type Helper for ShortInt
  const
    MaxValue  = High(shortint);
    MinValue  = Low(shortint);
    MaxBit    = High(TShortIntBitIndex);
    MinBit    = Low(TShortIntBitIndex);
    MaxNibble = High(TShortIntNibbleIndex);
    MinNibble = Low(TShortIntNibbleIndex);
  public
    { beyond Delphi }
    Function Clamp(const AMin, AMax: ShortInt): ShortInt; inline;
    Function InRange(const AMin, AMax: ShortInt): Boolean; inline;
    Function IsEven: Boolean; inline;
    Function IsOdd: Boolean; inline;
    Class Function Parse(const AString: string): ShortInt; inline; static;
    Class Function Size: Integer; inline; static;
    Class Function ToString(const AValue: ShortInt): string; overload; inline; static;
    Class Function TryParse(const AString: string; out AValue: ShortInt): Boolean; inline; static;
  protected
    function  GetBit(const aIndex: TShortIntBitIndex): boolean; inline;
    procedure PutBit(const aIndex: TShortIntBitIndex; const aNewValue: boolean); inline;
    function  GetNibble(const aIndex: TShortIntNibbleIndex): nibble; inline;
    procedure PutNibble(const aIndex: TShortIntNibbleIndex; const aNewValue: nibble); inline;
  public
    Function ToBoolean: Boolean; inline;
    Function ToDouble: Double; inline;
    Function ToExtended: Extended; inline;
    Function ToBinString:string; inline;
    Function ToHexString(const AMinDigits: Integer): string; overload; inline;
    Function ToHexString: string; overload; inline;
    Function ToSingle: Single; inline;
    Function ToString: string; overload; inline;
    Function SetBit(const Index: TShortIntBitIndex): Shortint; inline;
    Function ClearBit(const Index: TShortIntBitIndex): Shortint; inline;
    Function ToggleBit(const Index: TShortIntBitIndex): Shortint; inline;
    Function TestBit(const Index:TShortIntBitIndex):Boolean;
    procedure Clear; inline;
    function  HighestSetBitPos: int8; inline;
    function  LowestSetBitPos: int8; inline;
    function  SetBitsCount: byte; inline;
    property  Bits [aIndex: TShortIntBitIndex]: boolean   read GetBit    write PutBit;
    property  Nibbles [aIndex: TShortIntNibbleIndex]: nibble read GetNibble write PutNibble;
  end;

  // TWordBitIndex is already defined
  TWordByteIndex   = 0..1;
  TWordNibbleIndex = 0..3;

  TWordOverlay = bitpacked record case integer of     // for fast extraction of bytes and bits
    0: (AsBit:    bitpacked array[TWordBitIndex]    of boolean);
    1: (AsNibble: bitpacked array[TWordNibbleIndex] of nibble);
    2: (AsByte:             array[TWordByteIndex]   of byte);
    3: (AsWord:             word);
    // recursive overlay:
    4: (AsByteOverlay:      array[TWordByteIndex]   of TByteOverlay);
  end;

  TWordHelper = Type Helper for Word
  const
    MaxValue  = High(word);
    MinValue  = Low(word);
    MaxBit    = High(TWordBitIndex);
    MinBit    = Low(TWordBitIndex);
    MaxNibble = High(TWordNibbleIndex);
    MinNibble = Low(TWordNibbleIndex);
    MaxByte   = High(TWordByteIndex);
    MinByte   = Low(TWordByteIndex);
  public
    { beyond Delphi }
    Function Clamp(const AMin, AMax: Word): Word; inline;
    Function InRange(const AMin, AMax: Word): Boolean; inline;
    Function IsEven: Boolean; inline;
    Function IsOdd: Boolean; inline;
    Class Function Parse(const AString: string): Word; inline; static;
    Class Function Size: Integer; inline; static;
    Class Function ToString(const AValue: Word): string; overload; inline; static;
    Class Function TryParse(const AString: string; out AValue: Word): Boolean; inline; static;
  protected
    function  GetBit(const aIndex: TWordBitIndex): boolean; inline;
    procedure PutBit(const aIndex: TWordBitIndex; const aNewValue: boolean); inline;
    function  GetNibble(const aIndex: TWordNibbleIndex): nibble; inline;
    procedure PutNibble(const aIndex: TWordNibbleIndex; const aNewValue: nibble); inline;
    function  GetByte(const aIndex: TWordByteIndex): byte;
    procedure PutByte(const aIndex: TWordByteIndex; const aNewValue: byte);
  public
    Function ToBoolean: Boolean; inline;
    Function ToDouble: Double; inline;
    Function ToExtended: Extended; inline;
    Function ToBinString:string; inline;
    Function ToHexString(const AMinDigits: Integer): string; overload; inline;
    Function ToHexString: string; overload; inline;
    Function ToSingle: Single; inline;
    Function ToString: string; overload; inline;
    Function SetBit(const Index: TWordBitIndex) : Word; inline;
    Function ClearBit(const Index: TWordBitIndex) : Word; inline;
    Function ToggleBit(const Index: TWordBitIndex) : Word; inline;
    Function TestBit(const Index:TWordBitIndex):Boolean; inline;
    procedure Clear; inline;
    function  HighestSetBitPos: int8; inline;
    function  LowestSetBitPos: int8; inline;
    function  SetBitsCount: byte; inline;
    property  Bits [aIndex: TWordBitIndex]: boolean   read GetBit  write PutBit;
    property  Nibbles [aIndex: TWordNibbleIndex]: nibble read GetNibble write PutNibble;
    property  Bytes [aIndex: TWordByteIndex]: byte     read GetByte write PutByte;
  end;

  // TSmallIntBitIndex is already defined
  TSmallIntByteIndex   = TWordByteIndex;
  TSmallIntNibbleIndex = TWordNibbleIndex;

  TSmallIntOverlay = TWordOverlay;

  TSmallIntHelper = Type Helper for SmallInt
  const
    MaxValue  = High(SmallInt);
    MinValue  = Low(SmallInt);
    MaxBit    = High(TSmallIntBitIndex);
    MinBit    = Low(TSmallIntBitIndex);
    MaxNibble = High(TSmallIntNibbleIndex);
    MinNibble = Low(TSmallIntNibbleIndex);
    MaxByte   = High(TSmallIntByteIndex);
    MinByte   = Low(TSmallIntByteIndex);
  public
    { beyond Delphi }
    Function Clamp(const AMin, AMax: SmallInt): SmallInt; inline;
    Function InRange(const AMin, AMax: SmallInt): Boolean; inline;
    Function IsEven: Boolean; inline;
    Function IsOdd: Boolean; inline;
    Class Function Parse(const AString: string): SmallInt; inline; static;
    Class Function Size: Integer; inline; static;
    Class Function ToString(const AValue: SmallInt): string; overload; inline; static;
    Class Function TryParse(const AString: string; out AValue: SmallInt): Boolean; inline; static;
  protected
    function  GetBit(const aIndex: TSmallIntBitIndex): boolean; inline;
    procedure PutBit(const aIndex: TSmallIntBitIndex; const aNewValue: boolean); inline;
    function  GetNibble(const aIndex: TSmallIntNibbleIndex): nibble; inline;
    procedure PutNibble(const aIndex: TSmallIntNibbleIndex; const aNewValue: nibble); inline;
    function  GetByte(const aIndex: TSmallIntByteIndex): byte;
    procedure PutByte(const aIndex: TSmallIntByteIndex; const aNewValue: byte);
  public
    Function ToString: string; overload; inline;
    Function ToBoolean: Boolean; inline;
    Function ToBinString:string; inline;
    Function ToHexString: string; overload; inline;
    Function ToHexString(const AMinDigits: Integer): string; overload; inline;
    Function ToSingle: Single; inline;
    Function ToDouble: Double; inline;
    Function ToExtended: Extended; inline;
    Function SetBit(const Index: TSmallIntBitIndex) : Smallint; inline;
    Function ClearBit(const Index: TSmallIntBitIndex) : Smallint; inline;
    Function ToggleBit(const Index: TSmallIntBitIndex) : Smallint; inline;
    Function TestBit(const Index:TSmallIntBitIndex):Boolean;
    procedure Clear; inline;
    function  HighestSetBitPos: int8; inline;
    function  LowestSetBitPos: int8; inline;
    function  SetBitsCount: byte; inline;
    property  Bits [aIndex: TSmallIntBitIndex]: boolean   read GetBit  write PutBit;
    property  Nibbles [aIndex: TSmallIntNibbleIndex]: nibble read GetNibble write PutNibble;
    property  Bytes [aIndex: TSmallIntByteIndex]: byte     read GetByte write PutByte;
  end;

  TDwordBitIndex    = TCardinalBitIndex;
  TDwordNibbleIndex = 0..7;
  TDwordByteIndex   = 0..3;
  TDwordWordIndex   = 0..1;

  TDwordOverlay = bitpacked record case integer of     // for fast extraction of words, bytes and bits
    0: (AsBit:    bitpacked array[TDwordBitIndex]    of boolean);
    1: (AsNibble: bitpacked array[TDwordNibbleIndex] of nibble);
    2: (AsByte:             array[TDwordByteIndex]   of byte);
    3: (AsWord:             array[TDwordWordIndex]   of word);
    4: (AsDword:            dword);
    // recursive overlays:
    5: (AsByteOverlay:      array[TDwordByteIndex]   of TByteOverlay);
    6: (AsWordOverlay:      array[TDwordWordIndex]   of TWordOverlay);
  end;

  // TCardinalBitIndex is already defined
  TCardinalNibbleIndex = TDwordNibbleIndex;
  TCardinalByteIndex   = TDwordByteIndex;
  TCardinalWordIndex   = TDwordWordIndex;

  TCardinalOverlay = TDwordOverlay;

  TCardinalHelper = Type Helper for Cardinal { for LongWord Type too }
  const
    MaxValue  = High(Cardinal);
    MinValue  = Low(Cardinal);
    MaxBit    = High(TCardinalBitIndex);
    MinBit    = Low(TCardinalBitIndex);
    MaxNibble = High(TCardinalNibbleIndex);
    MinNibble = Low(TCardinalNibbleIndex);
    MaxByte   = High(TCardinalByteIndex);
    MinByte   = Low(TCardinalByteIndex);
    MaxWord   = High(TCardinalWordIndex);
    MinWord   = Low(TCardinalWordIndex);
  public
    { beyond Delphi }
    Function Clamp(const AMin, AMax: Cardinal): Cardinal; inline;
    Function InRange(const AMin, AMax: Cardinal): Boolean; inline;
    Function IsEven: Boolean; inline;
    Function IsOdd: Boolean; inline;
    Class Function Parse(const AString: string): Cardinal; inline; static;
    Class Function Size: Integer; inline; static;
    Class Function ToString(const AValue: Cardinal): string; overload; inline; static;
    Class Function TryParse(const AString: string; out AValue: Cardinal): Boolean; inline; static;
  protected
    function  GetBit(const aIndex: TCardinalBitIndex): boolean; inline;
    procedure PutBit(const aIndex: TCardinalBitIndex; const aNewValue: boolean); inline;
    function  GetNibble(const aIndex: TCardinalNibbleIndex): nibble; inline;
    procedure PutNibble(const aIndex: TCardinalNibbleIndex; const aNewValue: nibble); inline;
    function  GetByte(const aIndex: TCardinalByteIndex): byte;
    procedure PutByte(const aIndex: TCardinalByteIndex; const aNewValue: byte);
    function  GetWord(const aIndex: TCardinalWordIndex): word;
    procedure PutWord(const aIndex: TCardinalWordIndex; const aNewValue: word);
  public
    Function ToBoolean: Boolean; inline;
    Function ToDouble: Double; inline;
    Function ToExtended: Extended; inline;
    Function ToBinString:string; inline;
    Function ToHexString(const AMinDigits: Integer): string; overload; inline;
    Function ToHexString: string; overload; inline;
    Function ToSingle: Single; inline;
    Function ToString: string; overload; inline;
    Function SetBit(const Index: TCardinalBitIndex) : Cardinal; inline;
    Function ClearBit(const Index: TCardinalBitIndex) : Cardinal; inline;
    Function ToggleBit(const Index: TCardinalBitIndex) : Cardinal; inline;
    Function TestBit(const Index:TCardinalBitIndex):Boolean; inline;
    procedure Clear; inline;
    function  HighestSetBitPos: int8; inline;
    function  LowestSetBitPos: int8; inline;
    function  SetBitsCount: byte; inline;
    property  Bits   [aIndex: TCardinalBitIndex]: boolean   read GetBit    write PutBit;
    property  Nibbles[aIndex: TCardinalNibbleIndex]: nibble read GetNibble write PutNibble;
    property  Bytes  [aIndex: TCardinalByteIndex]: byte     read GetByte   write PutByte;
    property  Words  [aIndex: TCardinalWordIndex]: word     read GetWord   write PutWord;
  end;

  // TIntegerBitIndex is already defined
{$if sizeof(Integer)=2}
  TIntegerNibbleIndex = TWordNibbleIndex;
  TIntegerByteIndex   = TWordByteIndex;

  TIntegerOverlay = TWordOverlay;
{$elseif sizeof(Integer)=4}
  TIntegerNibbleIndex = TDwordNibbleIndex;
  TIntegerByteIndex   = TDwordByteIndex;
  TIntegerWordIndex   = TDwordWordIndex;

  TIntegerOverlay = TDwordOverlay;
{$else}
  {$fatal Unsupported Integer type size}
{$endif}

  TIntegerHelper = Type Helper for Integer
  const
    MaxValue  = High(integer);
    MinValue  = Low(integer);
    MaxBit    = High(TIntegerBitIndex);
    MinBit    = Low(TIntegerBitIndex);
    MaxNibble = High(TIntegerNibbleIndex);
    MinNibble = Low(TIntegerNibbleIndex);
    MaxByte   = High(TIntegerByteIndex);
    MinByte   = Low(TIntegerByteIndex);
{$if sizeof(Integer)>=4}
    MaxWord   = High(TIntegerWordIndex);
    MinWord   = Low(TIntegerWordIndex);
{$endif}
  public
    { beyond Delphi }
    Function Clamp(const AMin, AMax: Integer): Integer; inline;
    Function InRange(const AMin, AMax: Integer): Boolean; inline;
    Function IsEven: Boolean; inline;
    Function IsOdd: Boolean; inline;
    Class Function Size: Integer; inline; static;
    Class Function ToString(const AValue: Integer): string; overload; inline; static;
    Class Function Parse(const AString: string): Integer; inline; static;
    Class Function TryParse(const AString: string; out AValue: Integer): Boolean; inline; static;
  protected
    function  GetBit(const aIndex: TIntegerBitIndex): boolean; inline;
    procedure PutBit(const aIndex: TIntegerBitIndex; const aNewValue: boolean); inline;
    function  GetNibble(const aIndex: TIntegerNibbleIndex): nibble; inline;
    procedure PutNibble(const aIndex: TIntegerNibbleIndex; const aNewValue: nibble); inline;
    function  GetByte(const aIndex: TIntegerByteIndex): byte;
    procedure PutByte(const aIndex: TIntegerByteIndex; const aNewValue: byte);
{$if sizeof(Integer)>=4}
    function  GetWord(const aIndex: TIntegerWordIndex): word;
    procedure PutWord(const aIndex: TIntegerWordIndex; const aNewValue: word);
{$endif}
  public
    Function ToBoolean: Boolean; inline;
    Function ToDouble: Double; inline;
    Function ToExtended: Extended; inline;
    Function ToBinString:string; inline;
    Function ToHexString(const AMinDigits: Integer): string; overload; inline;
    Function ToHexString: string; overload; inline;
    Function ToSingle: Single; inline;
    Function ToString: string; overload; inline;
    Function SetBit(const Index: TIntegerBitIndex) : Integer; inline;
    Function ClearBit(const Index: TIntegerBitIndex) : Integer; inline;
    Function ToggleBit(const Index: TIntegerBitIndex) : Integer; inline;
    Function TestBit(const Index:TIntegerBitIndex):Boolean; inline;
    procedure Clear; inline;
    function  HighestSetBitPos: int8; inline;
    function  LowestSetBitPos: int8; inline;
    function  SetBitsCount: byte; inline;
    property  Bits   [aIndex: TIntegerBitIndex]: boolean    read GetBit    write PutBit;
    property  Nibbles[aIndex: TIntegerNibbleIndex]: nibble  read GetNibble write PutNibble;
    property  Bytes  [aIndex: TIntegerByteIndex]:  byte     read GetByte   write PutByte;
{$if sizeof(Integer)>=4}
    property  Words  [aIndex: TIntegerWordIndex]:  word     read GetWord   write PutWord;
{$endif}
  end;

  // TLongIntBitIndex is already defined
  TLongIntNibbleIndex = TDwordNibbleIndex;
  TLongIntByteIndex   = TDwordByteIndex;
  TLongIntWordIndex   = TDwordWordIndex;

  TLongIntOverlay = TDwordOverlay;

  TLongIntHelper = Type Helper for LongInt
  const
    MaxValue  = High(LongInt);
    MinValue  = Low(LongInt);
    MaxBit    = High(TLongIntBitIndex);
    MinBit    = Low(TLongIntBitIndex);
    MaxNibble = High(TLongIntNibbleIndex);
    MinNibble = Low(TLongIntNibbleIndex);
    MaxByte   = High(TLongIntByteIndex);
    MinByte   = Low(TLongIntByteIndex);
    MaxWord   = High(TLongIntWordIndex);
    MinWord   = Low(TLongIntWordIndex);
  public
    { beyond Delphi }
    Function Clamp(const AMin, AMax: LongInt): LongInt; inline;
    Function InRange(const AMin, AMax: LongInt): Boolean; inline;
    Function IsEven: Boolean; inline;
    Function IsOdd: Boolean; inline;
    Class Function Size: Integer; inline; static;
    Class Function ToString(const AValue: LongInt): string; overload; inline; static;
    Class Function Parse(const AString: string): LongInt; inline; static;
    Class Function TryParse(const AString: string; out AValue: LongInt): Boolean; inline; static;
  protected
    function  GetBit(const aIndex: TLongIntBitIndex): boolean; inline;
    procedure PutBit(const aIndex: TLongIntBitIndex; const aNewValue: boolean); inline;
    function  GetNibble(const aIndex: TLongIntNibbleIndex): nibble; inline;
    procedure PutNibble(const aIndex: TLongIntNibbleIndex; const aNewValue: nibble); inline;
    function  GetByte(const aIndex: TLongIntByteIndex): byte;
    procedure PutByte(const aIndex: TLongIntByteIndex; const aNewValue: byte);
    function  GetWord(const aIndex: TLongIntWordIndex): word;
    procedure PutWord(const aIndex: TLongIntWordIndex; const aNewValue: word);
  public
    Function ToBoolean: Boolean; inline;
    Function ToDouble: Double; inline;
    Function ToExtended: Extended; inline;
    Function ToBinString:string; inline;
    Function ToHexString(const AMinDigits: Integer): string; overload; inline;
    Function ToHexString: string; overload; inline;
    Function ToSingle: Single; inline;
    Function ToString: string; overload; inline;
    Function SetBit(const Index: TLongIntBitIndex) : LongInt; inline;
    Function ClearBit(const Index: TLongIntBitIndex) : LongInt; inline;
    Function ToggleBit(const Index: TLongIntBitIndex) : LongInt; inline;
    Function TestBit(const Index:TLongIntBitIndex):Boolean; inline;
    procedure Clear; inline;
    function  HighestSetBitPos: int8; inline;
    function  LowestSetBitPos: int8; inline;
    function  SetBitsCount: byte; inline;
    property  Bits   [aIndex: TLongIntBitIndex]: boolean    read GetBit    write PutBit;
    property  Nibbles[aIndex: TLongIntNibbleIndex]: nibble  read GetNibble write PutNibble;
    property  Bytes  [aIndex: TLongIntByteIndex]:  byte     read GetByte   write PutByte;
    property  Words  [aIndex: TLongIntWordIndex]:  word     read GetWord   write PutWord;
  end;

  // TQwordBitIndex is already defined
  TQwordNibbleIndex = 0..15;
  TQwordByteIndex   = 0..7;
  TQwordWordIndex   = 0..3;
  TQwordDwordIndex  = 0..1;

  TQwordOverlay = bitpacked record case integer of     // for fast extraction of longwords, words, bytes and bits
    0: (AsBit:    bitpacked array[TQwordBitIndex]    of boolean);
    1: (AsNibble: bitpacked array[TQwordNibbleIndex] of nibble);
    2: (AsByte:             array[TQwordByteIndex]   of byte);
    3: (AsWord:             array[TQwordWordIndex]   of word);
    4: (AsDword:            array[TQwordDwordIndex]  of dword);
    5: (AsQword:            qword);
    // recursive overlays:
    6: (AsByteOverlay:      array[TQwordByteIndex]   of TByteOverlay);
    7: (AsWordOverlay:      array[TQwordWordIndex]   of TWordOverlay);
    8: (AsDwordOverlay:     array[TQwordDwordIndex]  of TDwordOverlay);
  end;

  TQWordHelper = Type Helper for QWord
  const
    MaxValue  = High(qword);
    MinValue  = Low(qword);
    MaxBit    = High(TQwordBitIndex);
    MinBit    = Low(TQwordBitIndex);
    MaxNibble = High(TQwordNibbleIndex);
    MinNibble = Low(TQwordNibbleIndex);
    MaxByte   = High(TQwordByteIndex);
    MinByte   = Low(TQwordByteIndex);
    MaxWord   = High(TQwordWordIndex);
    MinWord   = Low(TQwordWordIndex);
    MaxDword  = High(TQwordDwordIndex);
    MinDword  = Low(TQwordDwordIndex);
  public
    { beyond Delphi }
    Function Clamp(const AMin, AMax: QWord): QWord; inline;
    Function InRange(const AMin, AMax: QWord): Boolean; inline;
    Function IsEven: Boolean; inline;
    Function IsOdd: Boolean; inline;
    Class Function Parse(const AString: string): Qword; inline; static;
    Class Function Size: Integer; inline; static;
    Class Function ToString(const AValue: Qword): string; overload; inline; static;
    Class Function TryParse(const AString: string; out AValue: Qword): Boolean; inline; static;
  protected
    function  GetBit(const aIndex: TQwordBitIndex): boolean; inline;
    procedure PutBit(const aIndex: TQwordBitIndex; const aNewValue: boolean); inline;
    function  GetNibble(const aIndex: TQwordNibbleIndex): nibble; inline;
    procedure PutNibble(const aIndex: TQwordNibbleIndex; const aNewValue: nibble); inline;
    function  GetByte(const aIndex: TQwordByteIndex): byte;
    procedure PutByte(const aIndex: TQwordByteIndex; const aNewValue: byte);
    function  GetWord(const aIndex: TQwordWordIndex): word;
    procedure PutWord(const aIndex: TQwordWordIndex; const aNewValue: word);
    function  GetDword(const aIndex: TQwordDwordIndex): dword;
    procedure PutDword(const aIndex: TQwordDwordIndex; const aNewValue: dword);
  public
    Function ToBoolean: Boolean; inline;
    Function ToDouble: Double; inline;
    Function ToExtended: Extended; inline;
    Function ToBinString:string; inline;
    Function ToHexString(const AMinDigits: Integer): string; overload; inline;
    Function ToHexString: string; overload; inline;
    Function ToSingle: Single; inline;
    Function ToString: string; overload; inline;
    Function SetBit(const Index: TQwordBitIndex): Qword; inline;
    Function ClearBit(const Index: TQwordBitIndex): Qword; inline;
    Function ToggleBit(const Index: TQwordBitIndex): Qword; inline;
    Function TestBit(const Index:TQwordBitIndex): Boolean; inline;
    procedure Clear; inline;
    function  HighestSetBitPos: int8; inline;
    function  LowestSetBitPos: int8; inline;
    function  SetBitsCount: byte; inline;
    property  Bits   [aIndex: TQwordBitIndex]: boolean   read GetBit    write PutBit;
    property  Nibbles[aIndex: TQwordNibbleIndex]: nibble read GetNibble write PutNibble;
    property  Bytes  [aIndex: TQwordByteIndex]: byte     read GetByte   write PutByte;
    property  Words  [aIndex: TQwordWordIndex]: word     read GetWord   write PutWord;
    property  DWords [aIndex: TQwordDwordIndex]: dword   read GetDWord  write PutDWord;
  end;

  // TInt64BitIndex is already defined
  TInt64NibbleIndex = TQwordNibbleIndex;
  TInt64ByteIndex   = TQwordByteIndex;
  TInt64WordIndex   = TQwordWordIndex;
  TInt64DwordIndex  = TQwordDwordIndex;

  TInt64Overlay = TQwordOverlay;

  TInt64Helper = Type Helper for Int64
  const
    MaxValue  = High(int64);
    MinValue  = Low(int64);
    MaxBit    = High(TInt64BitIndex);
    MinBit    = Low(TInt64BitIndex);
    MaxNibble = High(TInt64NibbleIndex);
    MinNibble = Low(TInt64NibbleIndex);
    MaxByte   = High(TInt64ByteIndex);
    MinByte   = Low(TInt64ByteIndex);
    MaxWord   = High(TInt64WordIndex);
    MinWord   = Low(TInt64WordIndex);
    MaxDword  = High(TInt64DwordIndex);
    MinDword  = Low(TInt64DwordIndex);
  public
    { beyond Delphi }
    Function Clamp(const AMin, AMax: Int64): Int64; inline;
    Function InRange(const AMin, AMax: Int64): Boolean; inline;
    Function IsEven: Boolean; inline;
    Function IsOdd: Boolean; inline;
    Class Function Parse(const AString: string): Int64; inline; static;
    Class Function Size: Integer; inline; static;
    Class Function ToString(const AValue: Int64): string; overload; inline; static;
    Class Function TryParse(const AString: string; out AValue: Int64): Boolean; inline; static;
  protected
    function  GetBit(const aIndex: TInt64BitIndex): boolean; inline;
    procedure PutBit(const aIndex: TInt64BitIndex; const aNewValue: boolean); inline;
    function  GetNibble(const aIndex: TInt64NibbleIndex): nibble; inline;
    procedure PutNibble(const aIndex: TInt64NibbleIndex; const aNewValue: nibble); inline;
    function  GetByte(const aIndex: TInt64ByteIndex): byte;
    procedure PutByte(const aIndex: TInt64ByteIndex; const aNewValue: byte);
    function  GetWord(const aIndex: TInt64WordIndex): word;
    procedure PutWord(const aIndex: TInt64WordIndex; const aNewValue: word);
    function  GetDword(const aIndex: TInt64DwordIndex): dword;
    procedure PutDword(const aIndex: TInt64DwordIndex; const aNewValue: dword);
  public
    Function ToBoolean: Boolean; inline;
    Function ToDouble: Double; inline;
    Function ToExtended: Extended; inline;
    Function ToBinString:string; inline;
    Function ToHexString(const AMinDigits: Integer): string; overload; inline;
    Function ToHexString: string; overload; inline;
    Function ToSingle: Single; inline;
    Function ToString: string; overload; inline;
    Function SetBit(const Index: TInt64BitIndex) : Int64; inline;
    Function ClearBit(const Index: TInt64BitIndex) : Int64; inline;
    Function ToggleBit(const Index: TInt64BitIndex) : Int64; inline;
    Function TestBit(const Index: TInt64BitIndex): Boolean; inline;
    procedure Clear; inline;
    function  HighestSetBitPos: int8; inline;
    function  LowestSetBitPos: int8; inline;
    function  SetBitsCount: byte; inline;
    property  Bits   [aIndex: TInt64BitIndex]: boolean   read GetBit    write PutBit;
    property  Nibbles[aIndex: TInt64NibbleIndex]: nibble read GetNibble write PutNibble;
    property  Bytes  [aIndex: TInt64ByteIndex]: byte     read GetByte   write PutByte;
    property  Words  [aIndex: TInt64WordIndex]: word     read GetWord   write PutWord;
    property  DWords [aIndex: TInt64DwordIndex]: dword   read GetDWord  write PutDWord;
  end;

  // TNativeIntBitIndex is already defined
  {$if sizeof(NativeInt)=2}
    TNativeIntNibbleIndex = TSmallIntNibbleIndex;
    TNativeIntByteIndex   = TSmallIntByteIndex;
    TNativeIntOverlay     = TSmallIntOverlay;
  {$elseif sizeof(NativeInt)=4}
    TNativeIntNibbleIndex = TLongIntNibbleIndex;
    TNativeIntByteIndex   = TLongIntByteIndex;
    TNativeIntWordIndex   = TLongIntWordIndex;
    TNativeIntOverlay     = TLongIntOverlay;
  {$elseif sizeof(NativeInt)=8}
    TNativeIntNibbleIndex = TInt64NibbleIndex;
    TNativeIntByteIndex   = TInt64ByteIndex;
    TNativeIntWordIndex   = TInt64WordIndex;
    TNativeIntDwordIndex  = TInt64DWordIndex;
    TNativeIntOverlay     = TInt64Overlay;
  {$else}
    {$fatal Unsupported NativeInt type size}
  {$endif}

  TNativeIntHelper = Type Helper for NativeInt
  const
    MaxValue  = High(NativeInt);
    MinValue  = Low(NativeInt);
    MaxBit    = High(TNativeIntBitIndex);
    MinBit    = Low(TNativeIntBitIndex);
    MaxNibble = High(TNativeIntNibbleIndex);
    MinNibble = Low(TNativeIntNibbleIndex);
    // NativeInt on cpu16 has 2 bytes, so no need for cpu16 check because we always need MaxByte and MinByte
    MaxByte   = High(TNativeIntByteIndex);
    MinByte   = Low(TNativeIntByteIndex);
    {$if sizeof(NativeInt)>=4}
    MaxWord   = High(TNativeIntWordIndex);
    MinWord   = Low(TNativeIntWordIndex);
    {$endif}
    {$ifdef sizeof(NativeInt)>=8}
    MaxDword  = High(TNativeIntDwordIndex);
    MinDword  = Low(TNativeIntDwordIndex);
    {$endif}
  public
    { beyond Delphi }
    Function Clamp(const AMin, AMax: NativeInt): NativeInt; inline;
    Function InRange(const AMin, AMax: NativeInt): Boolean; inline;
    Function IsEven: Boolean; inline;
    Function IsOdd: Boolean; inline;
    Class Function Parse(const AString: string): NativeInt; inline; static;
    Class Function Size: Integer; inline; static;
    Class Function ToString(const AValue: NativeInt): string; overload; inline; static;
    Class Function TryParse(const AString: string; out AValue: NativeInt): Boolean; inline; static;
  protected
    function  GetBit(const aIndex: TNativeIntBitIndex): boolean; inline;
    procedure PutBit(const aIndex: TNativeIntBitIndex; const aNewValue: boolean); inline;
    function  GetNibble(const aIndex: TNativeIntNibbleIndex): nibble; inline;
    procedure PutNibble(const aIndex: TNativeIntNibbleIndex; const aNewValue: nibble); inline;
    // NativeInt on cpu16 has 2 bytes, so no need for cpu16 check because we always need GetByte and PutByte
    function  GetByte(const aIndex: TNativeIntByteIndex): byte;
    procedure PutByte(const aIndex: TNativeIntByteIndex; const aNewValue: byte);
    {$if sizeof(NativeInt)>=4}
    function  GetWord(const aIndex: TNativeIntWordIndex): word;
    procedure PutWord(const aIndex: TNativeIntWordIndex; const aNewValue: word);
    {$endif}
    {$if sizeof(NativeInt)>=8}
    function  GetDword(const aIndex: TNativeIntDwordIndex): dword;
    procedure PutDword(const aIndex: TNativeIntDwordIndex; const aNewValue: dword);
    {$endif}
  public
    Function ToBoolean: Boolean; inline;
    Function ToDouble: Double; inline;
    Function ToExtended: Extended; inline;
    Function ToBinString:string; inline;
    Function ToHexString(const AMinDigits: Integer): string; overload; inline;
    Function ToHexString: string; overload; inline;
    Function ToSingle: Single; inline;
    Function ToString: string; overload; inline;
    Function SetBit(const Index: TNativeIntBitIndex) : NativeInt; inline;
    Function ClearBit(const Index: TNativeIntBitIndex) : NativeInt; inline;
    Function ToggleBit(const Index: TNativeIntBitIndex) : NativeInt; inline;
    Function TestBit(const Index:TNativeIntBitIndex):Boolean; inline;
    procedure Clear; inline;
    function  HighestSetBitPos: int8; inline;
    function  LowestSetBitPos: int8; inline;
    function  SetBitsCount: byte; inline;
    property  Bits [aIndex: TNativeIntBitIndex]: boolean   read GetBit    write PutBit;
    property  Nibbles [aIndex: TNativeIntNibbleIndex]: nibble read GetNibble write PutNibble;
    // NativeInt on cpu16 has 2 bytes, so no need for cpu16 check because we always need Byte[]
    property  Bytes [aIndex: TNativeIntByteIndex]: byte     read GetByte   write PutByte;
    {$if sizeof(NativeInt)>=4}
    property  Words [aIndex: TNativeIntWordIndex]: word     read GetWord   write PutWord;
    {$endif}
    {$if sizeof(NativeInt)>=8}
    property  DWords [aIndex: TNativeIntDwordIndex]: dword   read GetDWord  write PutDWord;
    {$endif}
  end;

  // TNativeUIntBitIndex is already defined
  {$if sizeof(NativeUInt)=2}
    TNativeUIntNibbleIndex = TWordNibbleIndex;
    TNativeUIntByteIndex   = TWordByteIndex;
    TNativeUIntOverlay     = TWordOverlay;
  {$elseif sizeof(NativeUInt)=4}
    TNativeUIntNibbleIndex = TDwordNibbleIndex;
    TNativeUIntByteIndex   = TDwordByteIndex;
    TNativeUIntWordIndex   = TDwordWordIndex;
    TNativeUIntOverlay     = TDwordOverlay;
  {$elseif sizeof(NativeUInt)=8}
    TNativeUIntNibbleIndex = TQwordNibbleIndex;
    TNativeUIntByteIndex   = TQwordByteIndex;
    TNativeUIntWordIndex   = TQwordWordIndex;
    TNativeUIntDwordIndex  = TQwordDWordIndex;
    TNativeUIntOverlay     = TQwordOverlay;
  {$else}
    {$fatal Unsupported NativeUInt type size}
  {$endif}

  TNativeUIntHelper = Type Helper for NativeUInt
  const
    MaxValue  = High(NativeUInt);
    MinValue  = 0;
    MaxBit    = High(TNativeUIntBitIndex);
    MinBit    = Low(TNativeUIntBitIndex);
    MaxNibble = High(TNativeUIntNibbleIndex);
    MinNibble = Low(TNativeUIntNibbleIndex);
    // NativeInt on cpu16 has 2 bytes, so no need for cpu16 check because we always need MaxByte and MinByte
    MaxByte   = High(TNativeUIntByteIndex);
    MinByte   = Low(TNativeUIntByteIndex);
    {$if sizeof(NativeUInt)>=4}
    MaxWord   = High(TNativeUIntWordIndex);
    MinWord   = Low(TNativeUIntWordIndex);
    {$endif}
    {$if sizeof(NativeUInt)>=8}
    MaxDword  = High(TNativeUIntDwordIndex);
    MinDword  = Low(TNativeUIntDwordIndex);
    {$endif}
  public
    { beyond Delphi }
    Function Clamp(const AMin, AMax: NativeUInt): NativeUInt; inline;
    Function InRange(const AMin, AMax: NativeUInt): Boolean; inline;
    Function IsEven: Boolean; inline;
    Function IsOdd: Boolean; inline;
    Class Function Parse(const AString: string): NativeUInt; inline; static;
    Class Function Size: Integer; inline; static;
    Class Function ToString(const AValue: NativeUInt): string; overload; inline; static;
    Class Function TryParse(const AString: string; out AValue: NativeUInt): Boolean; inline; static;
  protected
    function  GetBit(const aIndex: TNativeUIntBitIndex): boolean; inline;
    procedure PutBit(const aIndex: TNativeUIntBitIndex; const aNewValue: boolean); inline;
    function  GetNibble(const aIndex: TNativeUIntNibbleIndex): nibble; inline;
    procedure PutNibble(const aIndex: TNativeUIntNibbleIndex; const aNewValue: nibble); inline;
    // NativeInt on cpu16 has 2 bytes, so no need for cpu16 check because we always need GetByte and PutByte
    function  GetByte(const aIndex: TNativeUIntByteIndex): byte;
    procedure PutByte(const aIndex: TNativeUIntByteIndex; const aNewValue: byte);
    {$if sizeof(NativeUInt)>=4}
    function  GetWord(const aIndex: TNativeUIntWordIndex): word;
    procedure PutWord(const aIndex: TNativeUIntWordIndex; const aNewValue: word);
    {$endif}
    {$if sizeof(NativeUInt)>=8}
    function  GetDword(const aIndex: TNativeUIntDwordIndex): dword;
    procedure PutDword(const aIndex: TNativeUIntDwordIndex; const aNewValue: dword);
    {$endif}
  public
    Function ToBoolean: Boolean; inline;
    Function ToDouble: Double; inline;
    Function ToExtended: Extended; inline;
    Function ToBinString:string; inline;
    Function ToHexString(const AMinDigits: Integer): string; overload; inline;
    Function ToHexString: string; overload; inline;
    Function ToSingle: Single; inline;
    Function ToString: string; overload; inline;
    Function SetBit(const Index: TNativeUIntBitIndex) : NativeUint; inline;
    Function ClearBit(const Index: TNativeUIntBitIndex): NativeUint; inline;
    Function ToggleBit(const Index: TNativeUIntBitIndex) : NativeUint; inline;
    Function TestBit(const Index:TNativeUIntBitIndex) :Boolean; inline;
    procedure Clear; inline;
    function  HighestSetBitPos: int8; inline;
    function  LowestSetBitPos: int8; inline;
    function  SetBitsCount: byte; inline;
    property  Bits [aIndex: TNativeUIntBitIndex]: boolean   read GetBit    write PutBit;
    property  Nibbles [aIndex: TNativeUIntNibbleIndex]: nibble read GetNibble write PutNibble;
    // NativeInt on cpu16 has 2 bytes, so no need for cpu16 check because we always need Byte[]
    property  Bytes [aIndex: TNativeUIntByteIndex]: byte     read GetByte   write PutByte;
    {$if sizeof(NativeUInt)>=4}
    property  Words [aIndex: TNativeUIntWordIndex]: word     read GetWord   write PutWord;
    {$endif}
    {$if sizeof(NativeUInt)>=8}
    property  DWords [aIndex: TNativeUIntDwordIndex]: dword   read GetDWord  write PutDWord;
    {$endif}
  end;

  {$SCOPEDENUMS ON}
    TUseBoolStrs = (False, True);
  {$SCOPEDENUMS OFF}

  TBooleanHelper = Type Helper for Boolean
  public
    Class Function Parse(const S: string): Boolean; inline; static;
    Class Function Size: Integer; inline; static;
    Class Function ToString(const AValue: Boolean; UseBoolStrs: TUseBoolStrs = TUseBoolStrs.False): string; overload; inline; static;
    Class Function TryToParse(const S: string; out AValue: Boolean): Boolean; inline; static;
  Public
    Function ToInteger: Integer; inline;
    Function ToString(UseBoolStrs: TUseBoolStrs = TUseBoolStrs.False): string; overload; inline;
  end;

  TBoolean8Helper = Type Helper for Boolean8
  public
    Class Function Parse(const S: string): Boolean; inline; static;
    Class Function Size: Integer; inline; static;
    Class Function ToString(const AValue: Boolean; UseBoolStrs: TUseBoolStrs = TUseBoolStrs.False): string; overload; inline; static;
    Class Function TryToParse(const S: string; out AValue: Boolean): Boolean; inline; static;
  Public
    Function ToInteger: Integer; inline;
    Function ToString(UseBoolStrs: TUseBoolStrs = TUseBoolStrs.False): string; overload; inline;
  end;

  TBoolean16Helper = Type Helper for Boolean16
  public
    Class Function Parse(const S: string): Boolean; inline; static;
    Class Function Size: Integer; inline; static;
    Class Function ToString(const AValue: Boolean; UseBoolStrs: TUseBoolStrs = TUseBoolStrs.False): string; overload; inline; static;
    Class Function TryToParse(const S: string; out AValue: Boolean): Boolean; inline; static;
  Public
    Function ToInteger: Integer; inline;
    Function ToString(UseBoolStrs: TUseBoolStrs = TUseBoolStrs.False): string; overload; inline;
  end;

  TBoolean32Helper = Type Helper for Boolean32
  public
    Class Function Parse(const S: string): Boolean; inline; static;
    Class Function Size: Integer; inline; static;
    Class Function ToString(const AValue: Boolean; UseBoolStrs: TUseBoolStrs = TUseBoolStrs.False): string; overload; inline; static;
    Class Function TryToParse(const S: string; out AValue: Boolean): Boolean; inline; static;
  Public
    Function ToInteger: Integer; inline;
    Function ToString(UseBoolStrs: TUseBoolStrs = TUseBoolStrs.False): string; overload; inline;
  end;

  TBoolean64Helper = Type Helper for Boolean64
  public
    Class Function Parse(const S: string): Boolean; inline; static;
    Class Function Size: Integer; inline; static;
    Class Function ToString(const AValue: Boolean; UseBoolStrs: TUseBoolStrs = TUseBoolStrs.False): string; overload; inline; static;
    Class Function TryToParse(const S: string; out AValue: Boolean): Boolean; inline; static;
  Public
    Function ToInteger: Integer; inline;
    Function ToString(UseBoolStrs: TUseBoolStrs = TUseBoolStrs.False): string; overload; inline;
  end;

  TByteBoolHelper = Type Helper for ByteBool
  public
    Class Function Parse(const S: string): Boolean; inline; static;
    Class Function Size: Integer; inline; static;
    Class Function ToString(const AValue: Boolean; UseBoolStrs: TUseBoolStrs = TUseBoolStrs.False): string; overload; inline; static;
    Class Function TryToParse(const S: string; out AValue: Boolean): Boolean; inline; static;
  Public
    Function ToInteger: Integer; inline;
    Function ToString(UseBoolStrs: TUseBoolStrs = TUseBoolStrs.False): string; overload; inline;
  end;

  TWordBoolHelper = Type Helper for WordBool
  public
    Class Function Parse(const S: string): Boolean; inline; static;
    Class Function Size: Integer; inline; static;
    Class Function ToString(const AValue: Boolean; UseBoolStrs: TUseBoolStrs = TUseBoolStrs.False): string; overload; inline; static;
    Class Function TryToParse(const S: string; out AValue: Boolean): Boolean; inline; static;
  Public
    Function ToInteger: Integer; inline;
    Function ToString(UseBoolStrs: TUseBoolStrs = TUseBoolStrs.False): string; overload; inline;
  end;

  TLongBoolHelper = Type Helper for LongBool
  public
    Class Function Parse(const S: string): Boolean; inline; static;
    Class Function Size: Integer; inline; static;
    Class Function ToString(const AValue: Boolean; UseBoolStrs: TUseBoolStrs = TUseBoolStrs.False): string; overload; inline; static;
    Class Function TryToParse(const S: string; out AValue: Boolean): Boolean; inline; static;
  public
    Function ToInteger: Integer; inline;
    Function ToString(UseBoolStrs: TUseBoolStrs = TUseBoolStrs.False): string; overload; inline;
  end;

  TQWordBoolHelper = Type Helper for QWordBool
  public
    Class Function Parse(const S: string): Boolean; inline; static;
    Class Function Size: Integer; inline; static;
    Class Function ToString(const AValue: Boolean; UseBoolStrs: TUseBoolStrs = TUseBoolStrs.False): string; overload; inline; static;
    Class Function TryToParse(const S: string; out AValue: Boolean): Boolean; inline; static;
  public
    Function ToInteger: Integer; inline;
    Function ToString(UseBoolStrs: TUseBoolStrs = TUseBoolStrs.False): string; overload; inline;
  end;

  {$IFDEF CPULLVM}
  // LLVM does not allow the constref use.
  procedure FreeAndNil(var obj);
  {$else}
  procedure FreeAndNil(constref obj : TObject);
  {$ENDIF}
  procedure FreeMemAndNil(var p);

  { interface handling }
  {
    *********************************************************************
    Copyright (C) 2002 Peter Vreman,
    member of the Free Pascal Development Team

    See the file COPYING.FPC, included in this distribution,
    for details about the copyright.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.
    *********************************************************************
}

const
  GUID_NULL: TGuid = '{00000000-0000-0000-0000-000000000000}';

function Supports(const Instance: IInterface; const AClass: TClass; out Obj): Boolean; overload;
function Supports(const Instance: IInterface; const IID: TGUID; out Intf): Boolean; overload;
function Supports(const Instance: TObject; const IID: TGUID; out Intf): Boolean; overload;
function Supports(const Instance: TObject; const IID: Shortstring; out Intf): Boolean; overload;

function Supports(const Instance: IInterface; const AClass: TClass): Boolean; overload;
function Supports(const Instance: IInterface; const IID: TGUID): Boolean; overload;
function Supports(const Instance: TObject; const IID: TGUID): Boolean; overload;
function Supports(const Instance: TObject; const IID: Shortstring): Boolean; overload;

function Supports(const AClass: TClass; const IID: TGUID): Boolean; overload;
function Supports(const AClass: TClass; const IID: Shortstring): Boolean; overload;

//function CreateGUID(out Guid: TGUID): HResult;
function TryStringToGUID(const S: string; out Guid: TGUID): Boolean;
function StringToGUID(const S: string): TGUID;
function GUIDToString(const GUID: TGUID): string;
function IsEqualGUID(const guid1, guid2: TGUID): Boolean;
function GuidCase(const GUID: TGUID; const List: array of TGuid): Integer;

{$IFDEF FPC_HAS_FEATURE_UNICODESTRINGS}
  { strange Delphi thing }
  type

  TMarshaller = record
  private type
    { Descendants of TDeferBase are stored in-place inside TDeferQueueNode.Mem.
      First node is built into TState and uses StaticStore. }
    PDeferQueueNode = ^TDeferQueueNode;
    TDeferQueueNode = record
      Used, Alloc: Int32;
      Next: PDeferQueueNode;
    case Cardinal of
      0: (Mem: array[0 .. 0] of Byte);
      1: (StaticStore: array[0 .. 15] of Pointer); { Also aligns variable part on SizeOf(Pointer). }
    end;

    TState = class(TInterfacedObject, IInterface)
      DeferHead: TDeferQueueNode;
      DeferTail: PDeferQueueNode;
      constructor Create;
      destructor Destroy; override;
      procedure Flush;
      procedure FlushQueue;
      procedure ClearQueue;
      procedure NotePointerChanged(OldPtr, NewPtr: TPtrWrapper);
    end;

    { Deferred operation (performed by Done). }
    PDeferBase = ^TDeferBase;
    TDeferBase = object
      constructor Init;
      destructor Done; virtual; abstract;
      procedure NotePointerChanged(OldPtr, NewPtr: TPtrWrapper); virtual;
    end;

    PDeferFreeMem = ^TDeferFreeMem;
    TDeferFreeMem = object(TDeferBase)
      P: TPtrWrapper;
      destructor Done; virtual;
      procedure NotePointerChanged(OldPtr, NewPtr: TPtrWrapper); virtual;
    end;

    TUnfixProc = procedure(Ptr: TPtrWrapper);

    { Not required if there is a way to take an address of a generic procedure specialization... }
    SYSUTILS_GENERIC TAddressableUnfixArraySpecialization<T> = record
      class procedure UnfixArray(ArrPtr: TPtrWrapper); static;
    end;

    PDeferUnfix = ^TDeferUnfix;
    TDeferUnfix = object(TDeferBase)
      Unfix: TUnfixProc;
      P: TPtrWrapper;
      destructor Done; virtual;
    end;

    PDeferMoveToSBAndFree = ^TDeferMoveToSBAndFree;
    TDeferMoveToSBAndFree = object(TDeferBase)
      Src: TPtrWrapper;
      SB: TUnicodeStringBuilder;
      MaxLen: SizeInt;
      destructor Done; virtual;
    end;

    function PushDefer(InstanceSize: SizeInt): PDeferBase;

  var
    FState: TState;
    FStateLife: IInterface;

  public
    procedure Flush;

    function AllocMem(Size: SizeInt): TPtrWrapper;
    function ReallocMem(OldPtr: TPtrWrapper; NewSize: NativeInt): TPtrWrapper;

    function AllocStringAsAnsi(const Str: UnicodeString): TPtrWrapper; inline;
    function AllocStringAsAnsi(const Str: UnicodeString; CodePage: Word): TPtrWrapper; inline;
    function AllocStringAsUnicode(const Str: UnicodeString): TPtrWrapper;
    function AllocStringAsUtf8(const Str: UnicodeString): TPtrWrapper; inline;

    function AsAnsi(const S: UnicodeString): TPtrWrapper; inline;
    function AsAnsi(S: PUnicodeChar): TPtrWrapper; inline;
    function AsAnsi(const S: UnicodeString; CodePage: Word): TPtrWrapper; inline;
    function AsAnsi(S: PUnicodeChar; CodePage: Word): TPtrWrapper; inline;

    function AsUtf8(const S: UnicodeString): TPtrWrapper; inline;
    function AsUtf8(S: PUnicodeChar): TPtrWrapper; inline;
  private
    function AllocStringAsAnsi(S: PUnicodeChar; Len: SizeInt; CodePage: Word): TPtrWrapper;

  public
    { No clue what's it, let it be a synonym of FixArray for now... }
    function AsRaw(const B: TBytes): TPtrWrapper; inline;

    SYSUTILS_GENERIC function FixArray<T>(const Arr: SYSUTILS_SPECIALIZE TArray<T>): TPtrWrapper;
    function FixString(var Str: UnicodeString): TPtrWrapper;
    function UnsafeFixString(const Str: UnicodeString): TPtrWrapper;

    function InString(SB: TUnicodeStringBuilder; MaxLen: SizeInt): TPtrWrapper;
    function OutString(const S: UnicodeString): TPtrWrapper; inline;
    function InOutString(SB: TUnicodeStringBuilder; MaxLen: SizeInt): TPtrWrapper;
  end;
{$ENDIF}

  function SafeLoadLibrary(const FileName: AnsiString;
    ErrorMode: DWord = SEM_NOOPENFILEERRORBOX): HMODULE; overload;
{$IFDEF FPC_HAS_FEATURE_UNICODESTRINGS}
  function SafeLoadLibrary(const FileName: UnicodeString;
    ErrorMode: DWord = SEM_NOOPENFILEERRORBOX): HMODULE; overload;
{$ENDIF}

  function GetModuleName(Module: HMODULE): string;

{ some packages and unit related constants for compatibility }

const
  pfExeModule = $00000000;
  pfNeverBuild = $00000001;
  pfDesignOnly = $00000002;
  pfRunOnly = $00000004;
  pfIgnoreDupUnits = $00000008;
  pfPackageModule = $40000000;
  pfModuleTypeMask = $C0000000;
  pfV3Produced =  $00000000;
  pfProducerUndefined = $04000000;
  pfBCB4Produced = $08000000;
  pfDelphi4Produced = $0C000000;
  pfLibraryModule = $80000000;
  pfProducerMask = $0C000000;

const
  ufMainUnit     = $01;
  ufPackageUnit  = $02;
  ufWeakUnit     = $04;
  ufOrgWeakUnit  = $08;
  ufImplicitUnit = $10;

  ufWeakPackageUnit = ufPackageUnit or ufWeakUnit;

Type
  TUTF8StringDynArray = Array of UTF8String;

Function ArrayOfConstToStr(const Args: array of const ; aSeparator : Char = ','; aQuoteBegin : Char = '"'; aQuoteEnd : Char = '"') : UTF8String;
Function ArrayOfConstToStrArray(const Args: array of const) : TUTF8StringDynArray;

{ Delphi compatibility }

Type

  { TOSVersion }

  TOSVersion = record
  public type
    TArchitecture = (arIntelX86, arIntelX64, arARM32, arARM64, arIntelX16, arXTensa, arAVR, arM68k, arPowerPC, arPower64,
                     arMips, arMipsel, arMips64, arMips64el, arJVM, arWasm32, arSparc, arSparc64, arRiscV32, arRiscV64, arZ80,
                     arLoongArch64, arOther);

    TPlatform = (pfWindows, pfMacOS, pfiOS, pfAndroid, pfWinRT, pfLinux,
                 pfGo32v2, pfOS2, pfFreeBSD, pfBeos, pfNetBSD, pfAmiga,
                 pfAtari, pfSolaris, pfQNX, pfNetware, pfOpenBSD, pfWDosX,
                 pfPalmos, pfMacOSClassic, pfDarwin, pfEMX, pfWatcom,
                 pfMorphos, pfNetwLibC, pfWinCE, pfGBA, pfNDS, pfEmbedded,
                 pfSymbian, pfHaiku, pfIPhoneSim, pfAIX, pfJava,
                 pfNativeNT, pfMSDos, pfWII, pfAROS, pfDragonFly, pfWin16,
                 pfFreeRTOS, pfZXSpectrum, pfMSXDOS, pfAmstradCPC,
                 pfSinclairQL, pfWasi, pfOther);
    TDelphiPlatform = TPlatform.pfWindows..TPlatform.pfLinux;
  public const
    AllArchitectures = [Low(TArchitecture) .. High(TArchitecture)];
    AllPlatforms = [Low(TPlatform) .. High(TPlatform)];
  private
    class var FFull : string;
    class var FArchitecture: TArchitecture;
    class var FBuild: Integer;
    class var FMajor: Integer;
    class var FMinor: Integer;
    class var FName: string;
    class var FPlatform: TPlatform;
    class var FServicePackMajor: Integer;
    class var FServicePackMinor: Integer;
    class constructor Create;
  public
    class function Check(AMajor: Integer): Boolean; overload; static; inline;
    class function Check(AMajor, AMinor: Integer): Boolean; overload; static; inline;
    class function Check(AMajor, AMinor, AServicePackMajor: Integer): Boolean; overload; static; inline;
    class function ToString: string; static;
    class property Architecture: TArchitecture read FArchitecture;
    class property Build: Integer read FBuild;
    class property Major: Integer read FMajor;
    class property Minor: Integer read FMinor;
    class property Name: string read FName;
    class property Platform: TPlatform read FPlatform;
    class property ServicePackMajor: Integer read FServicePackMajor;
    class property ServicePackMinor: Integer read FServicePackMinor;
  end;

  TArchitectures = set of TOSVersion.TArchitecture;
  TPlatforms = set of TOSVersion.TPlatform;
  TDelphiPlatforms = set of TOSVersion.TDelphiPlatform;

  Function GetCompiledArchitecture : TOSVersion.TArchitecture;
  Function GetCompiledPlatform : TOSVersion.TPlatform;

{$IFNDEF HAS_INVALIDHANDLE}
const
  INVALID_HANDLE_VALUE = DWORD(-1);
{$ENDIF}

type
{$IFDEF MSWINDOWS}
  TSystemTime = System.Internal.WinRtl.TSystemTime;
{$ELSE}
  TSystemTime = System.Internal.SharedTypes.TSystemTime;
{$ENDIF}

  EWin32Error = class(Exception)
  public
    ErrorCode : DWORD;
  end;


Var
  Win32Platform : Longint;
  Win32MajorVersion,
  Win32MinorVersion,
  Win32BuildNumber   : dword;
  Win32CSDVersion    : ShortString;   // CSD record is 128 bytes only?

const
  MaxEraCount = 7;

var
  EraNames: array [1..MaxEraCount] of String;
  EraYearOffsets: array [1..MaxEraCount] of Integer;

{$IFDEF MSWINDOWS}
var
  GetDiskFreeSpaceEx: function(Directory: PWideChar; var FreeAvailable, TotalSpace: TLargeInteger;
    TotalFree: PLargeInteger): BOOL; stdcall = @System.Internal.WinRtl.GetDiskFreeSpaceExW;
{$ENDIF}
{ Compatibility with Delphi }
function Win32Check(res:boolean):boolean;inline;
function WinCheck(res:boolean):boolean;
function CheckWin32Version(Major,Minor : Integer ): Boolean;
function CheckWin32Version(Major : Integer): Boolean;
Procedure RaiseLastWin32Error;

function GetFileVersion(const AFileName: Ansistring): Cardinal;
function GetFileVersion(const AFileName: UnicodeString): Cardinal;

{ Dynamic package (Delphi BPL equivalent) support.

  A package DLL exports its unit initialization/finalization table under
  the well-known name 'INITFINAL' (see pkgutil.export_package_initfinal in
  the compiler). LoadPackage loads the DLL and runs the initialization of
  the units the package contains; UnloadPackage runs their finalization,
  notifies the registered module-unload procs (Classes uses this to drop
  classes registered from the departing image), frees the DLL and notifies
  once more with handle 0, which reclaims what a package unmapped as a
  dependency left behind (see the comment in UnloadPackage).

  Delphi's unload contract applies unchanged: before UnloadPackage free
  every instance created from the package and let no reference -- string
  literals included -- outlive the image. Packages shared between the host
  and other packages must be pinned (linked at load time or loaded
  explicitly), otherwise FreeLibrary unmaps them together with the last
  dynamic referrer.

  One consequence of the second notification is worth spelling out: a package
  that calls AddModuleUnloadProc and forgets the matching RemoveModuleUnloadProc
  in its finalization now dies immediately, because that round jumps through
  the leftover code pointer *after* FreeLibrary has unmapped it. The same
  package used to survive its own unload and fault at the next one instead.
  Dying at the violation is the better behaviour, but it is a real change for
  code that was getting away with the bug. }

type
  TModuleUnloadProc = procedure(Module: HMODULE);

{ Something to know of a program that is ending, when its windows and most of its units are gone: to ExitNoteProc
  (System.Log's file, when the program links it), the error output of a console program and a debugger }
procedure WriteExitNote(const Text: string);
var
  ExitNoteProc: procedure(const Text: string) = nil;
  { The last thing this unit does as the program ends, after the units that use it }
  ExitLastProc: procedure = nil;

procedure AddModuleUnloadProc(Proc: TModuleUnloadProc);
procedure RemoveModuleUnloadProc(Proc: TModuleUnloadProc);
procedure InitializePackage(Module: HMODULE);
procedure FinalizePackage(Module: HMODULE);
function LoadPackage(const Name: string): HMODULE;
procedure UnloadPackage(Module: HMODULE);
{ Delphi's: the module (the program or a package) whose image holds AClass - where its form file's resource is }
function FindClassHInstance(AClass: TClass): HMODULE;
{$IFNDEF MSWINDOWS}
{ The module whose image holds Address (on Windows it is System's). Here the program is 0, as HInstance is, and so is
  an address of no module }
function FindHInstance(Address: Pointer): HMODULE;
{ The handle of a library that is loaded already, by its file name or path; 0 when it is not }
function GetModuleHandle(const ModuleName: string): HMODULE;
{ For those told of a module's unloading: P lies in Module's image, or in none that is still there }
function IsStaleModuleAddress(P: Pointer; Module: HMODULE): Boolean;
{$ENDIF}
{ Delphi's: the module whose resources AInstance's are (a language's resource module there; here AInstance) }
function FindResourceHInstance(AInstance: HMODULE): HMODULE;
{ The module the program's own resources and window classes belong to: the program, also in the code of a package - or
  the library that brings its own RTL, where MainInstance is 0 (as in Delphi) and the program is somebody else's }
function ProgramInstance: HMODULE;

procedure GetFormatSettings;
procedure GetLocaleFormatSettings(LCID: Integer; var FormatSettings: TFormatSettings); platform;
{ Delphi's: a value of a locale (GetLocaleInfo's LOCALE_ constants) as text, or its first character; Def when the
  locale has no such value }
function GetLocaleStr(LID, LT: Longint; const Def: string): string;
function GetLocaleChar(LID, LT: Longint; Def: Char): Char;


{ AValue rounded to ADecimals places (negative: tens, hundreds..) on the decimal value it shows - the shortest
  text that reads back - so 1.005 is 1.01 and 2.675 is 2.68 as a person and Excel's ROUND expect, not the
  1.00499.. of its binary form; AMode settles the dropped digits }
function RoundDecimal(const AValue: Double; ADecimals: Integer; AMode: TDecimalRounding = drHalfUp): Double; overload;
function RoundDecimal(const AValue: Single; ADecimals: Integer; AMode: TDecimalRounding = drHalfUp): Single; overload;

{ Delphi's: P (a block, an object) meant to outlive the program's end - a library's lasting object kept for threads
  that may still use it - is not in the leak report of a program run from the IDE (LUMI_LEAKS); False: the report
  does not track it (none, or allocated before it started) }
function RegisterExpectedMemoryLeak(P: Pointer): Boolean;
function UnregisterExpectedMemoryLeak(P: Pointer): Boolean;
{ the same for all this thread allocates between the two (an object and all it holds); nested }
procedure BeginExpectedMemoryLeaks;
procedure EndExpectedMemoryLeaks;

implementation

  uses
    SysConst,
    System.Internal.FloatText,
{$IFDEF MSWINDOWS}
    System.Internal.WinDirs,
    System.Internal.LeakTrack;
{$ELSE}
    { cthreads first: threads work in every program, as on Windows - what uses this unit need not name it.
      cwstring: the string manager (iconv, the C library's collation) }
    cthreads, baseunix, unix, unixtype, unixutil, unixcp, linux, errors, dl, cwstring, System.Internal.LinuxMonitor;
{$ENDIF}

{$IFDEF MSWINDOWS}
function RegisterExpectedMemoryLeak(P: Pointer): Boolean;
begin
  Result := ExpectLeak(P, True);
end;

function UnregisterExpectedMemoryLeak(P: Pointer): Boolean;
begin
  Result := ExpectLeak(P, False);
end;

procedure BeginExpectedMemoryLeaks;
begin
  ExpectLeaks(True);
end;

procedure EndExpectedMemoryLeaks;
begin
  ExpectLeaks(False);
end;
{$ELSE}
{$I System.SysUtils.LeakLinux.inc}
{$ENDIF}


{$IFDEF MSWINDOWS}
var
  FindExInfoDefaults : TFINDEX_INFO_LEVELS = FindExInfoStandard;
  FindFirstAdditionalFlags : DWord = 0;
{$ENDIF}

function WinCheck(res:boolean):boolean;
  begin
    if not res then
      RaiseLastOSError;
    result:=res;
  end;


function Win32Check(res:boolean):boolean;inline;
  begin
    result:=WinCheck(res);
  end;


procedure RaiseLastWin32Error;
  begin
    RaiseLastOSError;
  end;


{ Package support }

const
  { same limit as maxunits in rtl/inc/system.inc }
  PkgMaxUnits = 1024;

type
  { mirrors TInitFinalRec/TInitFinalTable in rtl/inc/system.inc -- the
    layout of the table the compiler emits and packages export as
    'INITFINAL'. Duplicated here because the system unit keeps its copy
    in the implementation section. }
  TPkgInitFinalRec = record
    InitProc,
    FinalProc : TProcedure;
    UnitName : ^ShortString;
  end;
  TPkgInitFinalTable = record
    TableCount,
    InitCount : PtrUInt;
    Procs : array[1..PkgMaxUnits] of TPkgInitFinalRec;
  end;
  PPkgInitFinalTable = ^TPkgInitFinalTable;

var
  ModuleUnloadProcs : array of TModuleUnloadProc;

procedure AddModuleUnloadProc(Proc: TModuleUnloadProc);
  begin
    SetLength(ModuleUnloadProcs,Length(ModuleUnloadProcs)+1);
    ModuleUnloadProcs[High(ModuleUnloadProcs)]:=Proc;
  end;


procedure RemoveModuleUnloadProc(Proc: TModuleUnloadProc);
  var
    i,j : sizeint;
  begin
    for i:=High(ModuleUnloadProcs) downto 0 do
      if ModuleUnloadProcs[i]=Proc then
        begin
          for j:=i to High(ModuleUnloadProcs)-1 do
            ModuleUnloadProcs[j]:=ModuleUnloadProcs[j+1];
          SetLength(ModuleUnloadProcs,Length(ModuleUnloadProcs)-1);
        end;
  end;


{$IFDEF MSWINDOWS}
function GetPkgInitFinalTable(Module: HMODULE): PPkgInitFinalTable;
  begin
    Result:=PPkgInitFinalTable(GetProcAddress(Module,'INITFINAL'));
    if Result=nil then
      raise EPackageError.CreateFmt('Module %x does not export INITFINAL - not a package',[PtrUInt(Module)]);
  end;


{ The thread variables of Module's units get their place in the threads' blocks. The program's own table names only
  the units the program uses, so those of a package loaded while it runs - and of a linked package's unit the
  program does not use - had none: each of them was the program's first thread variable (two of them set to 1 and
  2 both read 2; a string among them was an access violation). Every unit that has some exports its list as
  THREADVARLIST_$<unit>; System gives the places (RegisterUnitThreadvars), in the room it keeps in every block. }
procedure RegisterModuleThreadvars(Module: HMODULE);
{$if declared(RegisterUnitThreadvars)}
  const
    ListPrefix : PAnsiChar = 'THREADVARLIST_$';
    ListPrefixLength = 15;
  type
    { System's ltvInitEntry: where the variable's offset is kept, and its size }
    PThreadvarEntry = ^TThreadvarEntry;
    TThreadvarEntry = record
      Offset : PLongWord;
      Size : LongInt;
    end;
  var
    base,optional,directory : PByte;
    exportRva : LongWord;
    names : PLongWord;
    i : LongWord;
    name : PAnsiChar;
    table : PThreadvarEntry;
    path : array[0..MAX_PATH] of WideChar;
  begin
    base:=PByte(Pointer(Module));
    { as ImportedModules: the data directory's first entry }
    optional:=base+PLongInt(base+$3C)^+24;
    if PWord(optional)^=$20B then
      exportRva:=PLongWord(optional+112)^
    else
      exportRva:=PLongWord(optional+96)^;
    if exportRva=0 then
      Exit;
    directory:=base+exportRva;
    names:=PLongWord(base+PLongWord(directory+32)^);
    if PLongWord(directory+24)^=0 then
      Exit;
    for i:=0 to PLongWord(directory+24)^-1 do
      begin
        name:=PAnsiChar(base+names[i]);
        if (name^<>'T') or (StrLComp(name,ListPrefix,ListPrefixLength)<>0) then
          Continue;
        table:=PThreadvarEntry(GetProcAddress(Module,name));
        { no variable in it; or placed already - a place given here is never the block's first, the program's own }
        if (table=nil) or (table^.Offset=nil) or (table^.Offset^<>0) then
          Continue;
        if not RegisterUnitThreadvars(table) then
          begin
            path[GetModuleFileNameW(Module,@path[0],MAX_PATH)]:=#0;
            raise EPackageError.CreateFmt('No room left for the thread variables of %s (%s)',
              [ExtractFileName(string(UnicodeString(PWideChar(@path[0])))),string(AnsiString(name+ListPrefixLength))]);
          end;
      end;
  end;
{$else}
  begin
  end;
{$endif}
{$ELSE}
{$I System.SysUtils.ModuleImageLinux.inc}
{$ENDIF}


{ The string constants of Module's units, before the units are initialized: the values of the WideString ones, which
  exist only once they are set, and those that follow a resourcestring, which from now on follow SetResourceStrings
  as the program's do, like the module's resourcestrings themselves. Units the program uses itself are left as they
  are. The package exports the tables; a toolchain without the routines did not make them. }
procedure InitializeModuleStrings(Module: HMODULE);
{$if declared(RegisterResourceStringTables)}
  begin
    { only where a WideString is COM's, whose constants have no value until set }
{$if declared(InitializeWideConstants)}
    InitializeWideConstants(GetProcAddress(Module,'FPC_WIDEINITTABLES'));
{$endif}
    RegisterResourceStringTables(GetProcAddress(Module,'FPC_RESOURCESTRINGTABLES'),
      GetProcAddress(Module,'FPC_RESSTRINITTABLES'));
  end;
{$else}
  begin
  end;
{$endif}


{ and after they are finalized: the strings are the image's own again }
procedure ReleaseModuleStrings(Module: HMODULE);
{$if declared(RegisterResourceStringTables)}
  begin
    UnregisterResourceStringTables(GetProcAddress(Module,'FPC_RESOURCESTRINGTABLES'));
  end;
{$else}
  begin
  end;
{$endif}


{$IFDEF MSWINDOWS}
{ The exit procedures a going module added (AddExitProc) run now, as its end, and leave the list: left there, the
  program's end called into an image that was gone (a console host that loaded and unloaded a package requiring
  vcl: an access violation as it ended). }
procedure RunModuleExitProcs(Module: HMODULE);
{$if declared(RunExitProcsIn)}
  var
    base : PByte;
  begin
    base:=PByte(Pointer(Module));
    { the optional header's SizeOfImage }
    RunExitProcsIn(base,base+PLongWord(base+PLongInt(base+$3C)^+24+56)^);
  end;
{$else}
  begin
  end;
{$endif}
{$ENDIF}


procedure InitializePackage(Module: HMODULE);
  var
    t : PPkgInitFinalTable;
    i : PtrUInt;
  begin
    t:=GetPkgInitFinalTable(Module);
    RegisterModuleThreadvars(Module);
    if t^.InitCount=0 then
      InitializeModuleStrings(Module);
    { resume after InitCount so initializing twice is harmless }
    i:=t^.InitCount;
    try
      while i<t^.TableCount do
        begin
          inc(i);
          if assigned(t^.Procs[i].InitProc) then
            t^.Procs[i].InitProc();
          t^.InitCount:=i;
        end;
    except
      { roll back the part that did initialize, then let the error out }
      FinalizePackage(Module);
      raise;
    end;
  end;


procedure FinalizePackage(Module: HMODULE);
  var
    t : PPkgInitFinalTable;
  begin
    t:=GetPkgInitFinalTable(Module);
    while t^.InitCount>0 do
      begin
        { decrement first: a Halt inside the finalization code must not
          re-enter this entry (same rule as FinalizeUnits) }
        dec(t^.InitCount);
        if assigned(t^.Procs[t^.InitCount+1].FinalProc) then
          t^.Procs[t^.InitCount+1].FinalProc();
      end;
    ReleaseModuleStrings(Module);
  end;


{ Required packages.

  A package's table lists its own units only. A package the program links is initialized by the program (the
  units it uses); one that came in only because a loaded package requires it has no such help, and LoadPackage
  initializes it here, before the packages that need it - as Delphi's InitializePackage does. A package the
  program's import table names is the program's: running its whole table again would initialize units twice. But the
  program initializes only the units it uses, and a loaded package may use the others (System.Holiday's global object
  was nil in a calendar made by a loaded package, 2026-12-23): InitializeProgramPackage. }

type
  TModuleList = array of HMODULE;

  { a required package initialized here, and the loaded packages that need it }
  TPkgRequired = record
    Module : HMODULE;
    Users : TModuleList;
  end;

var
  { in the order they were initialized }
  PkgRequired : array of TPkgRequired;


function ModuleListHas(const List: TModuleList; Module: HMODULE): Boolean;
  var
    i : sizeint;
  begin
    for i:=0 to High(List) do
      if List[i]=Module then
        Exit(True);
    Result:=False;
  end;


procedure AddModule(var List: TModuleList; Module: HMODULE);
  begin
    SetLength(List,Length(List)+1);
    List[High(List)]:=Module;
  end;


{$IFDEF MSWINDOWS}
{ the files a module's import table names }
function ImportedNames(Module: HMODULE): TStringArray;
  var
    base,optional,descriptor : PByte;
    importRva,nameRva : LongWord;
  begin
    Result:=nil;
    base:=PByte(Pointer(Module));
    { past the DOS header's e_lfanew: signature (4), file header (20), the optional header }
    optional:=base+PLongInt(base+$3C)^+24;
    { the data directory's second entry; where it starts differs between PE32+ and PE32 }
    if PWord(optional)^=$20B then
      importRva:=PLongWord(optional+120)^
    else
      importRva:=PLongWord(optional+104)^;
    if importRva=0 then
      Exit;
    descriptor:=base+importRva;
    repeat
      nameRva:=PLongWord(descriptor+12)^;
      if nameRva=0 then
        Break;
      SetLength(Result,Length(Result)+1);
      Result[High(Result)]:=string(AnsiString(PAnsiChar(base+nameRva)));
      Inc(descriptor,20);
    until False;
  end;


{ the loaded modules a module's import table names }
function ImportedModules(Module: HMODULE): TModuleList;
  var
    names : TStringArray;
    imported : HMODULE;
    i : SizeInt;
  begin
    Result:=nil;
    names:=ImportedNames(Module);
    for i:=0 to High(names) do
      begin
        imported:=GetModuleHandleW(PWideChar(UnicodeString(names[i])));
        if imported<>0 then
          AddModule(Result,imported);
      end;
  end;


{ Why Windows did not find a module of FileName although the file is there: "sales.fpl, which stock.fpl needs, was not
  found". '' when all it needs is found, or the file itself is not. The files are only mapped, nothing in them runs. }
function MissingImport(const FileName: string; var Seen: string): string;
  const
    { LOAD_LIBRARY_AS_IMAGE_RESOURCE: laid out as an image, its imports not loaded; the handle's low bits are flags }
    MapAsImage = $20;
  var
    mapped : HMODULE;
    names : TStringArray;
    place : string;
    found : HMODULE;
    i : SizeInt;
  begin
    Result:='';
    mapped:=LoadLibraryExW(PWideChar(UnicodeString(FileName)),0,MapAsImage);
    if mapped=0 then
      Exit;
    try
      names:=ImportedNames(HMODULE(PtrUInt(mapped) and not PtrUInt(3)));
    finally
      FreeLibrary(mapped);
    end;
    for i:=0 to High(names) do
      begin
        { loaded, looked at already, or an API set (a name of Windows' without a file) }
        if (GetModuleHandleW(PWideChar(UnicodeString(names[i])))<>0) or
          (Pos('|'+LowerCase(names[i])+'|',Seen)>0) or
          SameText(Copy(names[i],1,7),'api-ms-') or SameText(Copy(names[i],1,7),'ext-ms-') then
          Continue;
        Seen:=Seen+LowerCase(names[i])+'|';
        place:=names[i];
        found:=LoadLibraryExW(PWideChar(UnicodeString(place)),0,MapAsImage);
        { beside the package that needs it, as LoadPackage looks }
        if (found=0) and (ExtractFilePath(FileName)<>'') and FileExists(ExtractFilePath(FileName)+names[i]) then
          begin
            place:=ExtractFilePath(FileName)+names[i];
            found:=LoadLibraryExW(PWideChar(UnicodeString(place)),0,MapAsImage);
          end;
        if found=0 then
          begin
            if (GetLastError=ERROR_MOD_NOT_FOUND) or (GetLastError=ERROR_FILE_NOT_FOUND) then
              Exit(Format('%s, which %s needs, was not found',[names[i],ExtractFileName(FileName)]));
            Continue;
          end;
        FreeLibrary(found);
        Result:=MissingImport(place,Seen);
        if Result<>'' then
          Exit;
      end;
  end;


{ does the mapped image export AName? The export table's names are sorted. }
function ExportsName(Base: PByte; Name: PAnsiChar): Boolean;
  var
    directory,names : PByte;
    rva : LongWord;
    low,high,middle : SizeInt;
    order : SizeInt;
  begin
    Result:=False;
    { the data directory's first entry (PE32+) }
    rva:=PLongWord(Base+PLongInt(Base+$3C)^+24+112)^;
    if rva=0 then
      Exit;
    directory:=Base+rva;
    names:=Base+PLongWord(directory+32)^;
    low:=0;
    high:=SizeInt(PLongWord(directory+24)^)-1;
    while low<=high do
      begin
        middle:=(low+high) div 2;
        order:=StrComp(PAnsiChar(Base+PLongWord(names+middle*4)^),Name);
        if order=0 then
          Exit(True);
        if order<0 then
          low:=middle+1
        else
          high:=middle-1;
      end;
  end;


function SearchPathW(Path,FileName,Extension: PWideChar; Size: LongWord; Buffer: PWideChar;
  out FilePart: PWideChar): LongWord; stdcall; external 'kernel32.dll' name 'SearchPathW';

{ the file Windows takes for a module's name: the loaded one, else the first on its way }
function ModuleFile(const Name: string): string;
  var
    path : array[0..MAX_PATH] of WideChar;
    filePart : PWideChar;
    module : HMODULE;
    len : LongWord;
  begin
    module:=GetModuleHandleW(PWideChar(UnicodeString(Name)));
    if module<>0 then
      len:=GetModuleFileNameW(module,@path[0],MAX_PATH)
    else
      len:=SearchPathW(nil,PWideChar(UnicodeString(Name)),nil,MAX_PATH,@path[0],filePart);
    if (len=0) or (len>=MAX_PATH) then
      Exit(Name);
    path[len]:=#0;
    Result:=string(UnicodeString(PWideChar(@path[0])));
  end;


{ Why Windows did not find a procedure for FileName although every file is there: "C:\App\stock.fpl has no <name>, which
  sales.fpl needs" - two packages not built together, or an old copy first on the way. '' when none is missing. The files
  are only mapped, as in MissingImport; of what they need in turn, the packages are looked at. }
function MissingProcedure(const FileName: string; var Seen: string): string;
  const
    MapAsImage = $20;
  var
    mapped,needed : HMODULE;
    base,neededBase,optional,descriptor,thunk : PByte;
    importRva,thunkRva : LongWord;
    name : string;
  begin
    Result:='';
    mapped:=LoadLibraryExW(PWideChar(UnicodeString(FileName)),0,MapAsImage);
    if mapped=0 then
      Exit;
    try
      { the handle's low bits are flags }
      base:=PByte(PtrUInt(mapped) and not PtrUInt(3));
      optional:=base+PLongInt(base+$3C)^+24;
      importRva:=PLongWord(optional+120)^;
      if (PWord(optional)^<>$20B) or (importRva=0) then
        Exit;
      descriptor:=base+importRva;
      while (Result='') and (PLongWord(descriptor+12)^<>0) do
        begin
          name:=string(AnsiString(PAnsiChar(base+PLongWord(descriptor+12)^)));
          thunkRva:=PLongWord(descriptor)^;
          Inc(descriptor,20);
          { an API set is a name of Windows' without a file }
          if (thunkRva=0) or SameText(Copy(name,1,7),'api-ms-') or SameText(Copy(name,1,7),'ext-ms-') then
            Continue;
          needed:=LoadLibraryExW(PWideChar(UnicodeString(name)),0,MapAsImage);
          if needed=0 then
            Continue;
          try
            neededBase:=PByte(PtrUInt(needed) and not PtrUInt(3));
            if PWord(neededBase+PLongInt(neededBase+$3C)^+24)^<>$20B then
              Continue;
            thunk:=base+thunkRva;
            while PUInt64(thunk)^<>0 do
              begin
                { by its name (the high bit: by a number); two bytes of hint come before it }
                if (PUInt64(thunk)^ shr 63=0) and not ExportsName(neededBase,PAnsiChar(base+PUInt64(thunk)^+2)) then
                  Exit(Format('%s has no %s, which %s needs',[ModuleFile(name),string(AnsiString(PAnsiChar(base+PUInt64(thunk)^+2))),
                    ExtractFileName(FileName)]));
                Inc(thunk,8);
              end;
            if ExportsName(neededBase,'INITFINAL') and (GetModuleHandleW(PWideChar(UnicodeString(name)))=0) and
              (Pos('|'+LowerCase(name)+'|',Seen)=0) then
              begin
                Seen:=Seen+LowerCase(name)+'|';
                Result:=MissingProcedure(name,Seen);
              end;
          finally
            FreeLibrary(needed);
          end;
        end;
    finally
      FreeLibrary(mapped);
    end;
  end;
{$ELSE}
{ the loaded libraries a module's dynamic section names; 0 is the program }
function ImportedModules(Module: HMODULE): TModuleList;
  var
    tables : TElfTables;
    entry : PElfDyn;
    imported : Pointer;
  begin
    Result:=nil;
    tables:=ReadElfTables(Module);
    entry:=PElfDyn(tables.Map^.l_ld);
    while entry^.Tag<>ELF_DT_NULL do
      begin
        if entry^.Tag=ELF_DT_NEEDED then
          begin
            imported:=dlopen(tables.Strings+entry^.Value,RTLD_NOW or RTLD_NOLOAD);
            if imported<>nil then
              begin
                dlclose(imported);
                AddModule(Result,HMODULE(imported));
              end;
          end;
        Inc(entry);
      end;
  end;
{$ENDIF}


type
  { a package of the program, and the entries of its table initialized here }
  TProgramPackage = record
    Module : HMODULE;
    Entries : array of PtrUInt;
  end;

var
  ProgramPackages : array of TProgramPackage;
  { how many LoadPackage calls no UnloadPackage has undone }
  LoadedPackages : SizeInt = 0;


{ the program's own table (System's EntryInformation) }
function ProgramInitFinalTable: PPkgInitFinalTable; external name 'FPC_PROGRAMINITFINALTABLE';


function TableHasUnit(Table: PPkgInitFinalTable; const Name: ShortString): Boolean;
  var
    i : PtrUInt;
  begin
    for i:=1 to Table^.TableCount do
      if (Table^.Procs[i].UnitName<>nil) and SameText(Table^.Procs[i].UnitName^,Name) then
        Exit(True);
    Result:=False;
  end;


{ At the program's end, before its own units are finalized: what InitializeProgramPackage initialized, the last first.
  With a package still loaded nothing is done: it may use them until the process ends. }
procedure FinalizeProgramPackages;
  var
    t : PPkgInitFinalTable;
    p,i : SizeInt;
  begin
    if LoadedPackages>0 then
      Exit;
    for p:=High(ProgramPackages) downto 0 do
      begin
        t:=GetPkgInitFinalTable(ProgramPackages[p].Module);
        for i:=High(ProgramPackages[p].Entries) downto 0 do
          if assigned(t^.Procs[ProgramPackages[p].Entries[i]].FinalProc) then
            t^.Procs[ProgramPackages[p].Entries[i]].FinalProc();
      end;
    ProgramPackages:=nil;
  end;


{ The units of a package of the program that the program does not use, in the package's order. Once: the package stays
  loaded, so they stay initialized as the program's units do - a unit that hooks ExitProc (lnfodwrf) and is initialized
  again over its old variables chains the hook to itself. }
procedure InitializeProgramPackage(Module: HMODULE);
  var
    t,own : PPkgInitFinalTable;
    i : PtrUInt;
    at,p : SizeInt;
  begin
    for p:=0 to High(ProgramPackages) do
      if ProgramPackages[p].Module=Module then
        Exit;
    own:=ProgramInitFinalTable;
    if own=nil then
      Exit;
    t:=GetPkgInitFinalTable(Module);
    RegisterModuleThreadvars(Module);
    InitializeModuleStrings(Module);
    if ProgramPackages=nil then
      AddExitProc(@FinalizeProgramPackages);
    at:=Length(ProgramPackages);
    SetLength(ProgramPackages,at+1);
    ProgramPackages[at].Module:=Module;
    for i:=1 to t^.TableCount do
      if (t^.Procs[i].UnitName<>nil) and not TableHasUnit(own,t^.Procs[i].UnitName^) then
        begin
          if assigned(t^.Procs[i].InitProc) then
            t^.Procs[i].InitProc();
          SetLength(ProgramPackages[at].Entries,Length(ProgramPackages[at].Entries)+1);
          ProgramPackages[at].Entries[High(ProgramPackages[at].Entries)]:=i;
        end;
  end;


procedure InitializeRequired(Module,User: HMODULE; const ProgramImports: TModuleList; var Visited: TModuleList);
  var
    required : TModuleList;
    i,j : sizeint;
    dependency : HMODULE;
  begin
    required:=ImportedModules(Module);
    for i:=0 to High(required) do
      begin
        dependency:=required[i];
        { not a package (a Windows or a plain library), or seen }
        if ModuleListHas(Visited,dependency) or (GetProcAddress(dependency,'INITFINAL')=nil) then
          Continue;
        AddModule(Visited,dependency);
        InitializeRequired(dependency,User,ProgramImports,Visited);
        if ModuleListHas(ProgramImports,dependency) then
          begin
            InitializeProgramPackage(dependency);
            Continue;
          end;
        InitializePackage(dependency);
        j:=0;
        while (j<=High(PkgRequired)) and (PkgRequired[j].Module<>dependency) do
          Inc(j);
        if j>High(PkgRequired) then
          begin
            SetLength(PkgRequired,j+1);
            PkgRequired[j].Module:=dependency;
            PkgRequired[j].Users:=nil;
          end;
        AddModule(PkgRequired[j].Users,User);
      end;
  end;


{ User unloads: the required packages nothing else needs are finalized, the last initialized first }
procedure ReleaseRequired(User: HMODULE);
  var
    i,j,k : sizeint;
    gone : HMODULE;
    left : TModuleList;
  begin
    for i:=High(PkgRequired) downto 0 do
      begin
        if not ModuleListHas(PkgRequired[i].Users,User) then
          Continue;
        left:=nil;
        for j:=0 to High(PkgRequired[i].Users) do
          if PkgRequired[i].Users[j]<>User then
            AddModule(left,PkgRequired[i].Users[j]);
        PkgRequired[i].Users:=left;
        if left<>nil then
          Continue;
        gone:=PkgRequired[i].Module;
        for k:=i to High(PkgRequired)-1 do
          PkgRequired[k]:=PkgRequired[k+1];
        SetLength(PkgRequired,Length(PkgRequired)-1);
        RunModuleExitProcs(gone);
        FinalizePackage(gone);
        for k:=High(ModuleUnloadProcs) downto 0 do
          ModuleUnloadProcs[k](gone);
      end;
  end;


{$IFDEF MSWINDOWS}
procedure WriteExitNote(const Text: string);
  begin
    try
      if Assigned(ExitNoteProc) then
        ExitNoteProc(Text);
    except
      { the end of the program goes on }
    end;
    try
      if IsConsole then
        begin
          WriteLn(StdErr,Text);
          Flush(StdErr);
        end;
    except
    end;
    OutputDebugStringW(PWideChar(UnicodeString(Text)));
  end;


function LoadPackage(const Name: string): HMODULE;
  var
    visited : TModuleList;
    j : sizeint;
    error : LongWord;
    reason,seen : string;
  begin
    Result:=LoadLibraryW(PWideChar(UnicodeString(Name)));
    { the packages it needs may be beside it (a design package and its run-time one, built into one folder): Windows
      looks there when told to, instead of in the program's folder }
    if (Result=0) and (GetLastError=ERROR_MOD_NOT_FOUND) and (ExtractFileDrive(Name)<>'') then
      Result:=LoadLibraryExW(PWideChar(UnicodeString(Name)),0,LOAD_WITH_ALTERED_SEARCH_PATH);
    if Result=0 then
      begin
        error:=GetLastError;
        reason:='';
        { Windows says the same whether the package or one it needs is not there. And with a file missing and a procedure
          missing at once it says the one or the other, by which it came to first (it loads on several threads): so for
          both the files are looked at, and what is said was found there }
        if (error=ERROR_MOD_NOT_FOUND) or (error=ERROR_PROC_NOT_FOUND) then
          begin
            seen:='|';
            reason:=MissingImport(Name,seen);
          end;
        if (reason='') and (error=ERROR_PROC_NOT_FOUND) then
          begin
            seen:='|';
            reason:=MissingProcedure(Name,seen);
          end;
        if reason='' then
          reason:=SysErrorMessage(error);
        raise EPackageError.CreateFmt('Could not load package %s: %s',[Name,reason]);
      end;
    { A program without the runtime packages has a run-time library of its own; the package's (rtl.fpl) would be a second
      one, which nobody started: an access violation in its first unit }
    if FindClassHInstance(Exception)=GetModuleHandleW(nil) then
      begin
        FreeLibrary(Result);
        raise EPackageError.CreateFmt('Could not load package %s: the program has its own copy of the run-time library. '+
          'Build it with "runtimePackages": true',[Name]);
      end;
    try
      visited:=nil;
      AddModule(visited,Result);
      InitializeRequired(Result,Result,ImportedModules(GetModuleHandleW(nil)),visited);
      InitializePackage(Result);
      { loaded by name, it is held by itself too: a package that requires it and is unloaded first does not
        finalize it (see UnloadPackage) }
      j:=0;
      while (j<=High(PkgRequired)) and (PkgRequired[j].Module<>Result) do
        Inc(j);
      if j>High(PkgRequired) then
        begin
          SetLength(PkgRequired,j+1);
          PkgRequired[j].Module:=Result;
          PkgRequired[j].Users:=nil;
        end;
      AddModule(PkgRequired[j].Users,Result);
      Inc(LoadedPackages);
    except
      RunModuleExitProcs(Result);
      ReleaseRequired(Result);
      FreeLibrary(Result);
      raise;
    end;
  end;
{$ELSE}
{$I System.SysUtils.PackageLinux.inc}
{$ENDIF}


function FindClassHInstance(AClass: TClass): HMODULE;
{$ifdef MSWINDOWS}
  var
    Module: HMODULE;
  begin
    Result:=0;
    if (AClass<>nil) and GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS or
      GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,PWideChar(Pointer(AClass)),Module) then
      Result:=Module;
  end;
{$else}
  begin
    Result:=FindHInstance(Pointer(AClass));
  end;
{$endif}


function FindResourceHInstance(AInstance: HMODULE): HMODULE;
  begin
    Result:=AInstance;
  end;


function ProgramInstance: HMODULE;
  var
    Manager: TResourceManager;
  begin
    GetResourceManager(Manager);
    Result:=Manager.HINSTANCEFunc();
  end;


procedure UnloadPackage(Module: HMODULE);
  var
    i,j,k : sizeint;
    left : TModuleList;
    needed : boolean;
  begin
    if LoadedPackages>0 then
      Dec(LoadedPackages);
    { A loaded package that requires this one still needs it: its units stay initialized and its classes
      registered, and it goes when that package does (ReleaseRequired). Before, unloading it - or the package
      that requires it, whichever came first - finalized units that were still in use. }
    needed:=false;
    j:=0;
    while (j<=High(PkgRequired)) and (PkgRequired[j].Module<>Module) do
      Inc(j);
    if j<=High(PkgRequired) then
      begin
        left:=nil;
        for k:=0 to High(PkgRequired[j].Users) do
          if PkgRequired[j].Users[k]<>Module then
            AddModule(left,PkgRequired[j].Users[k]);
        PkgRequired[j].Users:=left;
        needed:=left<>nil;
        if not needed then
          begin
            for k:=j to High(PkgRequired)-1 do
              PkgRequired[k]:=PkgRequired[k+1];
            SetLength(PkgRequired,Length(PkgRequired)-1);
          end;
      end;
    if not needed then
      begin
        { its exit procedures, then the contained units' finalization, while the image is intact... }
        RunModuleExitProcs(Module);
        FinalizePackage(Module);
        { ...then let subscribers drop what still points into the image
          (Classes unregisters the departing image's classes here) }
        for i:=High(ModuleUnloadProcs) downto 0 do
          ModuleUnloadProcs[i](Module);
      end;
    ReleaseRequired(Module);
    FreeLibrary(Module);
    { Notify a second time with a handle that can match no image. FreeLibrary
      above dropped the reference counts of everything this package requires,
      so a required package held by nothing else was just unmapped -- without a
      module unload notification of its own. Its entries were still mapped and
      committed during the first round, so neither an ownership nor a staleness
      test could select them, and they would linger pointing into an unmapped
      image: RegisterClass registers the whole ancestor chain, so registering a
      class from the departing package also registers ancestors owned by the
      package it requires, and GetClass dereferences those entries (ClassNameIs
      reads the VMT).

      Handle 0 belongs to no loaded image, so no ownership test can select a
      live class and effectively only the staleness check decides. (On a
      region that is already free VirtualQuery leaves AllocationBase
      undefined -- 0 in practice -- so an ownership test may happen to match
      there as well, but that is precisely the memory the staleness check
      drops anyway.) A live class always sits in a mapped, committed image,
      and a dependency another loaded package still references stays mapped,
      so both survive. Subscribers that only compare against the passed
      handle are simply a no-op here.

      Deliberate deviation: Delphi's UnloadPackage notifies only before
      FreeLibrary. This fork accepts the difference because it exists to
      support a common runtime package with design-time packages requiring it,
      which is exactly the shape that produces these cross-image ancestors.
      Without the second round the dangling entries are reclaimed only when
      some later unload happens to run the sweep while the image is still
      unmapped, leaving an access violation open until then. }
    for i:=High(ModuleUnloadProcs) downto 0 do
      ModuleUnloadProcs[i](0);
  end;


{$IFDEF MSWINDOWS}
function CheckWin32Version(Major : Integer): Boolean;
  begin
    Result:=CheckWin32Version(Major,0)
  end;


function CheckWin32Version(Major,Minor: Integer): Boolean;
  begin
    Result:=(Win32MajorVersion>dword(Major)) or
            ((Win32MajorVersion=dword(Major)) and (Win32MinorVersion>=dword(Minor)));
  end;


function GetFileVersion(const AFileName:Ansistring):Cardinal;
  var
    { useful only as long as we don't need to touch different stack pages }
    buf : array[0..3071] of byte;
    bufp : pointer;
    valsize,
    size : DWORD;
    valrec : PVSFixedFileInfo;
  begin
    result:=Cardinal(-1);
    size:=GetFileVersionInfoSizeA(PAnsiChar(AFileName),nil);
    bufp:=@buf;
    if size>sizeof(buf) then
      bufp:=getmem(size);
    if GetFileVersionInfoA(PAnsiChar(AFileName),0,size,bufp) then
      if VerQueryValue(bufp,'\',valrec,valsize) then
        result:=valrec^.dwFileVersionMS;
    if bufp<>@buf then
      freemem(bufp);
  end;

function GetFileVersion(const AFileName:UnicodeString):Cardinal;
  var
    { useful only as long as we don't need to touch different stack pages }
    buf : array[0..3071] of byte;
    bufp : pointer;
    valsize,
    size : DWORD;
    valrec : PVSFixedFileInfo;
  begin
    result:=Cardinal(-1);
    size:=GetFileVersionInfoSizeW(PUnicodeChar(AFileName),nil);
    bufp:=@buf;
    if size>sizeof(buf) then
      bufp:=getmem(size);
    if GetFileVersionInfoW(PUnicodeChar(AFileName),0,size,bufp) then
      if VerQueryValue(bufp,'\',valrec,valsize) then
        result:=valrec^.dwFileVersionMS;
    if bufp<>@buf then
      freemem(bufp);
  end;
{$ENDIF}

{$define HASCREATEGUID}
{$define HASEXPANDUNCFILENAME}

{$DEFINE FPC_NOGENERICANSIROUTINES}

{$IFDEF MSWINDOWS}
{$DEFINE FPC_FEXPAND_UNC} (* UNC paths are supported *)
{$DEFINE FPC_FEXPAND_DRIVES} (* Full paths begin with drive specification *)
{$ELSE}
{$DEFINE FPC_FEXPAND_TILDE} (* ~ is the home folder *)
{$DEFINE OS_FILEISREADONLY} (* by the access rights, not an attribute *)
{$ENDIF}

function ConvertEraYearString(Count ,Year,Month,Day : integer) : string; forward;
function ConvertEraString(Count ,Year,Month,Day : integer) : string; forward;
{ Include platform independent implementation part }
{
    This file is part of the Free Pascal run time library.
    Copyright (c) 1999-2000 by Florian Klaempfl
    member of the Free Pascal development team

    See the file COPYING.FPC, included in this distribution,
    for details about the copyright.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

 **********************************************************************}

  { MCBS functions }
  {
    *********************************************************************
    Copyright (C) 2002 by Florian Klaempfl

    See the file COPYING.FPC, included in this distribution,
    for details about the copyright.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

 **********************************************************************}

Function AnsiCompareFileName(const S1, S2: string): SizeInt;

begin
  If FileNameCaseSensitive then
    Result:=AnsiCompareStr(S1,S2) // Compare case sensitive
  else
    Result:=AnsiCompareText(S1,S2); // Compare case insensitive. No MBCS yet.
end;

Function SameFileName(const S1, S2: string): Boolean;

begin
  Result:=AnsiCompareFileName(S1,S2)=0;
end;

Function AnsiLowerCaseFileName(const S: string): string;

begin
  Result:=AnsiLowerCase(S); // No locale support or MBCS yet.
end;

Function AnsiUpperCaseFileName(const S: string): string;

begin
  Result:=AnsiUpperCase(S); // No locale support or MBCS yet.
end;

Function AnsiPos(const Substr, S: string): SizeInt;

begin
  Result:=Pos(Substr,S); // No MBCS yet.
end;

Function AnsiStrPos(Str, SubStr: PAnsiChar): PAnsiChar;

begin
  Result:=StrPos(Str,Substr);
end;

function AnsiStrPos(Str, SubStr: PWideChar): PWideChar;
begin
  Result := StrPos(Str, SubStr);
end;

function AnsiStrRScan(Str: PWideChar; Chr: WideChar): PWideChar;
begin
  Result := StrRScan(Str, Chr);
end;

Function AnsiStrRScan(Str: PAnsiChar; Chr: AnsiChar): PAnsiChar;

begin
  Result:=StrRScan(Str,Chr);
end;

Function AnsiStrScan(Str: PAnsiChar; Chr: AnsiChar): PAnsiChar;

begin
  Result:=StrScan(Str,Chr);
end;

Function AnsiStrScan(Str: PWideChar; Chr: WideChar): PWideChar;
begin
  Result:=StrScan(Str,Chr);
end;

Function HashName(Name: PAnsiChar): LongWord;
Var
  thehash,g : LongWord;
  I : SizeInt;
begin
  thehash:=0;
  For I:=0 to StrLen(Name)-1 do { 0 terminated }
    begin
      thehash:=thehash shl 4;
      inc(theHash,Ord(UpCase(Name[i])));
      g:=thehash and LongWord($f shl 28);
      if g<>0 then
        begin
          thehash:=thehash xor (g shr 24);
          thehash:=thehash xor g;
        end;
    end;
  If theHash=0 then
    HashName:=$ffffffff
  else
    HashName:=TheHash;
end;

function BytesOf(const Val: RawByteString): TBytes;
var
  Len:Integer;
begin
  Len:=Length(Val);
  SetLength(Result,Len);
  if Len>0 then
    Move(Val[1],Result[0],Len);
end;

function BytesOf(const Val: AnsiChar): TBytes;
begin
  SetLength(Result,1);
  Result[0]:=Byte(Val);
end;

Function CharInSet(Ch:AnsiChar;Const CSet : TSysCharSet) : Boolean; inline;
begin
  result:=ch in CSet;
end;
  {
  This file is in the public domain.
}

{
  This codepage information is based on what is documented at
    1. http://wiki.whatwg.org/wiki/Web_Encodings
    2. http://msdn.microsoft.com/en-us/library/windows/desktop/dd317756(v=vs.85).aspx

    This file only uses bare facts and API information from the above pages
    rather than descriptions or code, neither of which are copyrightable.
}

type
  TCodePageHashEntry = record
    hash: LongWord;
    cp: TSystemCodePage;
    name: PAnsiChar;
  end;
const
  { this array contains many labels for the same codepage.
    all labels are stored in lowercase and each record has a
    hash value for the fast search. hash value was get using
    SysUtils.HashName() function }
  CodePageHashes: array[0..421] of TCodePageHashEntry = (
    (hash: $000004F1; cp: 28591; name: 'l1'),
    (hash: $000004F2; cp: 28592; name: 'l2'),
    (hash: $000004F3; cp: 28593; name: 'l3'),
    (hash: $000004F4; cp: 28594; name: 'l4'),
    (hash: $000004F5; cp: 28599; name: 'l5'),
    (hash: $000004F9; cp: 28605; name: 'l9'),
    (hash: $000005A3; cp: 20127; name: 'us'),
    (hash: $00003767; cp: 437; name: '437'),
    (hash: $00004B6B; cp: 936; name: 'gbk'),
    (hash: $00004E76; cp: 20105; name: 'irv'),
    (hash: $00005039; cp: 20866; name: 'koi'),
    (hash: $000051DB; cp: 3021; name: 'mik'),
    (hash: $00046DA5; cp: 950; name: 'big5'),
    (hash: $000503C8; cp: 20866; name: 'koi8'),
    (hash: $00057EE3; cp: 932; name: 'sjis'),
    (hash: $00270BA4; cp: 50225; name: 'iso-2022-kr-7bit'),
    (hash: $00277BA4; cp: 51949; name: 'iso-2022-kr-8bit'),
    (hash: $003CB225; cp: 21866; name: 'koi8-ru'),
    (hash: $004677D9; cp: 20127; name: 'ascii'),
    (hash: $004811B2; cp: 936; name: 'cn-gb'),
    (hash: $00483367; cp: 37; name: 'cp037'),
    (hash: $004835A3; cp: 20273; name: 'cp273'),
    (hash: $004835A8; cp: 20278; name: 'cp278'),
    (hash: $004835B0; cp: 20280; name: 'cp280'),
    (hash: $004835B4; cp: 20284; name: 'cp284'),
    (hash: $004835B5; cp: 20285; name: 'cp285'),
    (hash: $004835C0; cp: 20290; name: 'cp290'),
    (hash: $004835C7; cp: 20297; name: 'cp297'),
    (hash: $00483697; cp: 20127; name: 'cp367'),
    (hash: $00483750; cp: 20420; name: 'cp420'),
    (hash: $00483753; cp: 20423; name: 'cp423'),
    (hash: $00483754; cp: 20424; name: 'cp424'),
    (hash: $00483767; cp: 437; name: 'cp437'),
    (hash: $00483830; cp: 500; name: 'cp500'),
    (hash: $00483B49; cp: 28591; name: 'cp819'),
    (hash: $00483B80; cp: 850; name: 'cp850'),
    (hash: $00483B82; cp: 852; name: 'cp852'),
    (hash: $00483B85; cp: 855; name: 'cp855'),
    (hash: $00483B86; cp: 856; name: 'cp856'),
    (hash: $00483B87; cp: 857; name: 'cp857'),
    (hash: $00483B88; cp: 858; name: 'cp858'),
    (hash: $00483B90; cp: 860; name: 'cp860'),
    (hash: $00483B91; cp: 861; name: 'cp861'),
    (hash: $00483B92; cp: 862; name: 'cp862'),
    (hash: $00483B93; cp: 863; name: 'cp863'),
    (hash: $00483B94; cp: 864; name: 'cp864'),
    (hash: $00483B95; cp: 865; name: 'cp865'),
    (hash: $00483B96; cp: 866; name: 'cp866'),
    (hash: $00483B99; cp: 869; name: 'cp869'),
    (hash: $00483BA0; cp: 870; name: 'cp870'),
    (hash: $00483BA1; cp: 20871; name: 'cp871'),
    (hash: $00483BA5; cp: 875; name: 'cp875'),
    (hash: $00483BB0; cp: 20880; name: 'cp880'),
    (hash: $00483C35; cp: 20905; name: 'cp905'),
    (hash: $00483C60; cp: 50930; name: 'cp930'),
    (hash: $00483C63; cp: 50933; name: 'cp933'),
    (hash: $00483C65; cp: 50935; name: 'cp935'),
    (hash: $00483C67; cp: 50937; name: 'cp937'),
    (hash: $00483C69; cp: 50939; name: 'cp939'),
    (hash: $004C699B; cp: 28597; name: 'greek'),
    (hash: $004F3C52; cp: 1361; name: 'johab'),
    (hash: $00503CD2; cp: 20866; name: 'koi8r'),
    (hash: $00598602; cp: 1200; name: 'ucs-2'),
    (hash: $005A8907; cp: 65000; name: 'utf-7'),
    (hash: $005A8908; cp: 65001; name: 'utf-8'),
    (hash: $005B1A93; cp: 51932; name: 'x-euc'),
    (hash: $005B1D45; cp: 20105; name: 'x-ia5'),
    (hash: $00764A5F; cp: 858; name: 'pc-multilingual-850+euro'),
    (hash: $00768961; cp: 949; name: 'ksc5601'),
    (hash: $00BF6421; cp: 28591; name: 'iso-8859-1'),
    (hash: $00BF6422; cp: 28592; name: 'iso-8859-2'),
    (hash: $00BF6423; cp: 28593; name: 'iso-8859-3'),
    (hash: $00BF6424; cp: 28594; name: 'iso-8859-4'),
    (hash: $00BF6425; cp: 28595; name: 'iso-8859-5'),
    (hash: $00BF6426; cp: 28596; name: 'iso-8859-6'),
    (hash: $00BF6427; cp: 28597; name: 'iso-8859-7'),
    (hash: $00BF6428; cp: 28598; name: 'iso-8859-8'),
    (hash: $00BF6429; cp: 28599; name: 'iso-8859-9'),
    (hash: $013BD70C; cp: 28598; name: 'logical'),
    (hash: $014A28F8; cp: 28597; name: 'elot_928'),
    (hash: $0160D951; cp: 949; name: 'ks-c-5601'),
    (hash: $0161DA43; cp: 20000; name: 'x-chinese-cns'),
    (hash: $016EFA43; cp: 20000; name: 'x-chinese_cns'),
    (hash: $01834030; cp: 1250; name: 'x-cp1250'),
    (hash: $01834031; cp: 1251; name: 'x-cp1251'),
    (hash: $01A96440; cp: 51932; name: 'x-euc-jp'),
    (hash: $01A964CE; cp: 51936; name: 'x-euc-cn'),
    (hash: $01AA71F1; cp: 29001; name: 'x-europa'),
    (hash: $01B43A77; cp: 949; name: 'csksc56011987'),
    (hash: $01B45C05; cp: 51932; name: 'extended_unix_code_packed_format_for_japanese'),
    (hash: $01B59A95; cp: 51932; name: 'cseucpkdfmtjapanese'),
    (hash: $01E1EC10; cp: 28591; name: 'iso-ir-100'),
    (hash: $01E1EC11; cp: 28592; name: 'iso-ir-101'),
    (hash: $01E1EC19; cp: 28593; name: 'iso-ir-109'),
    (hash: $01E1EC48; cp: 28598; name: 'iso-ir-138'),
    (hash: $01E1EC54; cp: 28595; name: 'iso-ir-144'),
    (hash: $01E1EC58; cp: 28599; name: 'iso-ir-148'),
    (hash: $01E1EC59; cp: 949; name: 'iso-ir-149'),
    (hash: $01E1EC60; cp: 28594; name: 'iso-ir-110'),
    (hash: $01E1EC76; cp: 28597; name: 'iso-ir-126'),
    (hash: $01E1EC77; cp: 28596; name: 'iso-ir-127'),
    (hash: $01F4A887; cp: 65000; name: 'unicode-1-1-utf-7'),
    (hash: $01F4A888; cp: 65001; name: 'unicode-1-1-utf-8'),
    (hash: $02014ABE; cp: 10010; name: 'x-mac-romanian'),
    (hash: $021564C5; cp: 10029; name: 'x-mac-ce'),
    (hash: $021B2870; cp: 50221; name: 'csiso2022jp'),
    (hash: $021B2982; cp: 50225; name: 'csiso2022kr'),
    (hash: $021E1E08; cp: 936; name: 'iso-ir-58'),
    (hash: $022F03D8; cp: 20127; name: 'ansi_x3.4-1968'),
    (hash: $022F03F6; cp: 20127; name: 'ansi_x3.4-1986'),
    (hash: $026BE397; cp: 65000; name: 'csunicode11utf7'),
    (hash: $0278D191; cp: 20108; name: 'ns_4551-1'),
    (hash: $0287A808; cp: 10081; name: 'x-mac-turkish'),
    (hash: $028E6912; cp: 20423; name: 'ebcdic-cp-gr'),
    (hash: $028E6915; cp: 20424; name: 'ebcdic-cp-he'),
    (hash: $028E6933; cp: 20871; name: 'ebcdic-cp-is'),
    (hash: $028E6934; cp: 20280; name: 'ebcdic-cp-it'),
    (hash: $028E695B; cp: 20277; name: 'ebcdic-cp-dk'),
    (hash: $028E6962; cp: 20285; name: 'ebcdic-cp-gb'),
    (hash: $028E6962; cp: 20297; name: 'ebcdic-cp-fr'),
    (hash: $028E6973; cp: 20284; name: 'ebcdic-cp-es'),
    (hash: $028E6979; cp: 20278; name: 'ebcdic-cp-fi'),
    (hash: $028E69A1; cp: 37; name: 'ebcdic-cp-ca'),
    (hash: $028E69A8; cp: 500; name: 'ebcdic-cp-ch'),
    (hash: $028E69B5; cp: 500; name: 'ebcdic-cp-be'),
    (hash: $028E6A14; cp: 37; name: 'ebcdic-cp-wt'),
    (hash: $028E6A35; cp: 870; name: 'ebcdic-cp-yu'),
    (hash: $028E6A42; cp: 20905; name: 'ebcdic-cp-tr'),
    (hash: $028E6A73; cp: 37; name: 'ebcdic-cp-us'),
    (hash: $028E6AA5; cp: 20278; name: 'ebcdic-cp-se'),
    (hash: $028E6AFC; cp: 37; name: 'ebcdic-cp-nl'),
    (hash: $028E6AFF; cp: 20277; name: 'ebcdic-cp-no'),
    (hash: $0297DC23; cp: 20127; name: 'iso646-us'),
    (hash: $029F3787; cp: 437; name: 'cspc8codepage437'),
    (hash: $02A0AB5F; cp: 20924; name: 'ebcdic-latin9--euro'),
    (hash: $02B16815; cp: 950; name: 'x-x-big5'),
    (hash: $02BBC681; cp: 28591; name: 'iso8859-1'),
    (hash: $02BBC682; cp: 28592; name: 'iso8859-2'),
    (hash: $02BF6451; cp: 28591; name: 'iso_8859-1'),
    (hash: $02BF6452; cp: 28592; name: 'iso_8859-2'),
    (hash: $02BF6453; cp: 28593; name: 'iso_8859-3'),
    (hash: $02BF6454; cp: 28594; name: 'iso_8859-4'),
    (hash: $02BF6455; cp: 28595; name: 'iso_8859-5'),
    (hash: $02BF6456; cp: 28596; name: 'iso_8859-6'),
    (hash: $02BF6457; cp: 28597; name: 'iso_8859-7'),
    (hash: $02BF6458; cp: 28598; name: 'iso_8859-8'),
    (hash: $02BF6459; cp: 28599; name: 'iso_8859-9'),
    (hash: $02F4A387; cp: 65000; name: 'unicode-2-0-utf-7'),
    (hash: $02F4A388; cp: 65001; name: 'unicode-2-0-utf-8'),
    (hash: $0392D9A1; cp: 949; name: 'ks_c_5601'),
    (hash: $03A4C608; cp: 20107; name: 'x-ia5-swedish'),
    (hash: $03D38725; cp: 1201; name: 'unicodefffe'),
    (hash: $040BC5DE; cp: 20106; name: 'x-ia5-german'),
    (hash: $041D4FDE; cp: 20002; name: 'x_chinese-eten'),
    (hash: $0429DBD3; cp: 20106; name: 'din_66003'),
    (hash: $044EF491; cp: 28591; name: 'csisolatin1'),
    (hash: $044EF492; cp: 28592; name: 'csisolatin2'),
    (hash: $044EF493; cp: 28593; name: 'csisolatin3'),
    (hash: $044EF494; cp: 28594; name: 'csisolatin4'),
    (hash: $044EF495; cp: 28599; name: 'csisolatin5'),
    (hash: $044EF499; cp: 28605; name: 'csisolatin9'),
    (hash: $04514E25; cp: 10001; name: 'x-mac-japanese'),
    (hash: $04567C3E; cp: 10003; name: 'x-mac-korean'),
    (hash: $046656D3; cp: 28596; name: 'arabic'),
    (hash: $047B63C7; cp: 10005; name: 'x-mac-hebrew'),
    (hash: $04834355; cp: 21025; name: 'cp1025'),
    (hash: $04834356; cp: 1026; name: 'cp1026'),
    (hash: $04834586; cp: 1256; name: 'cp1256'),
    (hash: $04836351; cp: 3021; name: 'cp3021'),
    (hash: $04876DA5; cp: 950; name: 'csbig5'),
    (hash: $049FE4CA; cp: 932; name: 'windows-31j'),
    (hash: $049FE934; cp: 874; name: 'windows-874'),
    (hash: $04A8276B; cp: 28597; name: 'csisolatingreek'),
    (hash: $04A9617E; cp: 51936; name: 'euc-cn'),
    (hash: $04A961F0; cp: 20932; name: 'euc-jp'),
    (hash: $04A961F0; cp: 51932; name: 'euc-jp'),
    (hash: $04A96202; cp: 51949; name: 'euc-kr'),
    (hash: $04B55642; cp: 936; name: 'gb2312'),
    (hash: $04BA715E; cp: 20106; name: 'german'),
    (hash: $04C699E8; cp: 28597; name: 'greek8'),
    (hash: $04C976A7; cp: 28598; name: 'hebrew'),
    (hash: $04D443B3; cp: 10004; name: 'x-mac-arabic'),
    (hash: $04D70367; cp: 37; name: 'ibm037'),
    (hash: $04D705A3; cp: 20273; name: 'ibm273'),
    (hash: $04D705A7; cp: 20277; name: 'ibm277'),
    (hash: $04D705A8; cp: 20278; name: 'ibm278'),
    (hash: $04D705B0; cp: 20280; name: 'ibm280'),
    (hash: $04D705B4; cp: 20284; name: 'ibm284'),
    (hash: $04D705B5; cp: 20285; name: 'ibm285'),
    (hash: $04D705C0; cp: 20290; name: 'ibm290'),
    (hash: $04D705C7; cp: 20297; name: 'ibm297'),
    (hash: $04D70697; cp: 20127; name: 'ibm367'),
    (hash: $04D70750; cp: 20420; name: 'ibm420'),
    (hash: $04D70753; cp: 20423; name: 'ibm423'),
    (hash: $04D70754; cp: 20424; name: 'ibm424'),
    (hash: $04D70767; cp: 437; name: 'ibm437'),
    (hash: $04D70830; cp: 500; name: 'ibm500'),
    (hash: $04D70A67; cp: 737; name: 'ibm737'),
    (hash: $04D70AA5; cp: 775; name: 'ibm775'),
    (hash: $04D70B49; cp: 28591; name: 'ibm819'),
    (hash: $04D70B80; cp: 850; name: 'ibm850'),
    (hash: $04D70B82; cp: 852; name: 'ibm852'),
    (hash: $04D70B85; cp: 855; name: 'ibm855'),
    (hash: $04D70B87; cp: 857; name: 'ibm857'),
    (hash: $04D70B90; cp: 860; name: 'ibm860'),
    (hash: $04D70B91; cp: 861; name: 'ibm861'),
    (hash: $04D70B92; cp: 862; name: 'ibm862'),
    (hash: $04D70B93; cp: 863; name: 'ibm863'),
    (hash: $04D70B94; cp: 864; name: 'ibm864'),
    (hash: $04D70B95; cp: 865; name: 'ibm865'),
    (hash: $04D70B96; cp: 866; name: 'ibm866'),
    (hash: $04D70B99; cp: 869; name: 'ibm869'),
    (hash: $04D70BA0; cp: 870; name: 'ibm870'),
    (hash: $04D70BA1; cp: 20871; name: 'ibm871'),
    (hash: $04D70BB0; cp: 20880; name: 'ibm880'),
    (hash: $04D70C35; cp: 20905; name: 'ibm905'),
    (hash: $0503CB22; cp: 20866; name: 'koi8-r'),
    (hash: $0503CB25; cp: 21866; name: 'koi8-u'),
    (hash: $0504695E; cp: 949; name: 'korean'),
    (hash: $05068E11; cp: 28591; name: 'latin1'),
    (hash: $05068E12; cp: 28592; name: 'latin2'),
    (hash: $05068E13; cp: 28593; name: 'latin3'),
    (hash: $05068E14; cp: 28594; name: 'latin4'),
    (hash: $05068E15; cp: 28599; name: 'latin5'),
    (hash: $05068E19; cp: 28605; name: 'latin9'),
    (hash: $050E3671; cp: 20127; name: 'iso_646.irv:1991'),
    (hash: $0523E96E; cp: 10082; name: 'x-mac-croatian'),
    (hash: $0546BAF8; cp: 28593; name: 'iso_8859-3:1988'),
    (hash: $0552C200; cp: 936; name: 'csgb231280'),
    (hash: $05564100; cp: 936; name: 'gb231280'),
    (hash: $0556BAF8; cp: 28594; name: 'iso_8859-4:1988'),
    (hash: $05610890; cp: 936; name: 'gb_2312-80'),
    (hash: $05641BE0; cp: 936; name: 'gb2312-80'),
    (hash: $0566BAF7; cp: 28591; name: 'iso_8859-1:1987'),
    (hash: $05673E49; cp: 10021; name: 'x-mac-thai'),
    (hash: $0576BAF7; cp: 28592; name: 'iso_8859-2:1987'),
    (hash: $057BD3F0; cp: 50220; name: 'iso-2022-jp'),
    (hash: $057BD3F0; cp: 50222; name: 'iso-2022-jp'),
    (hash: $057BD402; cp: 50225; name: 'iso-2022-kr'),
    (hash: $0586BAF7; cp: 28597; name: 'iso_8859-7:1987'),
    (hash: $0596BAF8; cp: 28598; name: 'iso_8859-8:1988'),
    (hash: $05A6BAF8; cp: 28595; name: 'iso_8859-5:1988'),
    (hash: $05A89046; cp: 1200; name: 'utf-16'),
    (hash: $05A89062; cp: 12000; name: 'utf-32'),
    (hash: $05AE895C; cp: 28598; name: 'visual'),
    (hash: $05B16379; cp: 1252; name: 'x-ansi'),
    (hash: $05B27EE3; cp: 932; name: 'x-sjis'),
    (hash: $05B6BAF7; cp: 28596; name: 'iso_8859-6:1987'),
    (hash: $05E6BAF9; cp: 28599; name: 'iso_8859-9:1989'),
    (hash: $06167279; cp: 20127; name: 'us-ascii'),
    (hash: $06168C31; cp: 949; name: 'ks-c5601'),
    (hash: $061D4F8E; cp: 20002; name: 'x-chinese-eten'),
    (hash: $061D8E42; cp: 932; name: 'x-ms-cp932'),
    (hash: $064748CB; cp: 10006; name: 'x-mac-greek'),
    (hash: $0650F60F; cp: 1148; name: 'ebcdic-international-500+euro'),
    (hash: $06AC1195; cp: 870; name: 'ebcdic-cp-roece'),
    (hash: $07028889; cp: 20838; name: 'ibm-thai'),
    (hash: $07033884; cp: 20924; name: 'ibm00924'),
    (hash: $07033F58; cp: 858; name: 'ibm00858'),
    (hash: $070340A0; cp: 1140; name: 'ibm01140'),
    (hash: $070340A1; cp: 1141; name: 'ibm01141'),
    (hash: $070340A2; cp: 1142; name: 'ibm01142'),
    (hash: $070340A3; cp: 1143; name: 'ibm01143'),
    (hash: $070340A4; cp: 1144; name: 'ibm01144'),
    (hash: $070340A5; cp: 1145; name: 'ibm01145'),
    (hash: $070340A6; cp: 1146; name: 'ibm01146'),
    (hash: $070340A7; cp: 1147; name: 'ibm01147'),
    (hash: $070340A8; cp: 1148; name: 'ibm01148'),
    (hash: $070340A9; cp: 1149; name: 'ibm01149'),
    (hash: $070347A7; cp: 1047; name: 'ibm01047'),
    (hash: $070C5E7E; cp: 10017; name: 'x-mac-ukrainian'),
    (hash: $07781011; cp: 57008; name: 'x-iscii-ka'),
    (hash: $07781025; cp: 57010; name: 'x-iscii-gu'),
    (hash: $07781065; cp: 57002; name: 'x-iscii-de'),
    (hash: $07781083; cp: 57006; name: 'x-iscii-as'),
    (hash: $07781085; cp: 57003; name: 'x-iscii-be'),
    (hash: $077811A2; cp: 57007; name: 'x-iscii-or'),
    (hash: $077811F1; cp: 57009; name: 'x-iscii-ma'),
    (hash: $07781361; cp: 57004; name: 'x-iscii-ta'),
    (hash: $07781365; cp: 57005; name: 'x-iscii-te'),
    (hash: $077813A1; cp: 57011; name: 'x-iscii-pa'),
    (hash: $07928C31; cp: 949; name: 'ksc_5601'),
    (hash: $07B552C2; cp: 936; name: 'csgb2312'),
    (hash: $07B9EE1E; cp: 20108; name: 'norwegian'),
    (hash: $07CE2A35; cp: 936; name: 'chinese'),
    (hash: $07D70123; cp: 20273; name: 'csibm273'),
    (hash: $07D70127; cp: 20277; name: 'csibm277'),
    (hash: $07D70128; cp: 20278; name: 'csibm278'),
    (hash: $07D70130; cp: 20280; name: 'csibm280'),
    (hash: $07D70134; cp: 20284; name: 'csibm284'),
    (hash: $07D70135; cp: 20285; name: 'csibm285'),
    (hash: $07D70140; cp: 20290; name: 'csibm290'),
    (hash: $07D70147; cp: 20297; name: 'csibm297'),
    (hash: $07D703D0; cp: 20420; name: 'csibm420'),
    (hash: $07D703D3; cp: 20423; name: 'csibm423'),
    (hash: $07D703D4; cp: 20424; name: 'csibm424'),
    (hash: $07D707E7; cp: 37; name: 'csibm037'),
    (hash: $07D708B5; cp: 20905; name: 'csibm905'),
    (hash: $07D70CB0; cp: 500; name: 'csibm500'),
    (hash: $07D70F20; cp: 870; name: 'csibm870'),
    (hash: $07D70F21; cp: 20871; name: 'csibm871'),
    (hash: $07D70F30; cp: 20880; name: 'csibm880'),
    (hash: $07E3E528; cp: 10000; name: 'macintosh'),
    (hash: $080AD2EF; cp: 1142; name: 'ebcdic-no-277+euro'),
    (hash: $081112EF; cp: 1142; name: 'ebcdic-dk-277+euro'),
    (hash: $08116DE5; cp: 950; name: 'cn-big5'),
    (hash: $081400D4; cp: 28596; name: 'ecma-114'),
    (hash: $081400D8; cp: 28597; name: 'ecma-118'),
    (hash: $08196A23; cp: 950; name: 'big5-hkscs'),
    (hash: $081EB2EF; cp: 1143; name: 'ebcdic-se-278+euro'),
    (hash: $0821E1E6; cp: 20127; name: 'iso-ir-6'),
    (hash: $08220E58; cp: 708; name: 'asmo-708'),
    (hash: $082372EF; cp: 1143; name: 'ebcdic-fi-278+euro'),
    (hash: $08333BC8; cp: 858; name: 'cp00858'),
    (hash: $08333C14; cp: 20924; name: 'cp00924'),
    (hash: $08334430; cp: 1140; name: 'cp01140'),
    (hash: $08334431; cp: 1141; name: 'cp01141'),
    (hash: $08334432; cp: 1142; name: 'cp01142'),
    (hash: $08334433; cp: 1143; name: 'cp01143'),
    (hash: $08334434; cp: 1144; name: 'cp01144'),
    (hash: $08334435; cp: 1145; name: 'cp01145'),
    (hash: $08334436; cp: 1146; name: 'cp01146'),
    (hash: $08334437; cp: 1147; name: 'cp01147'),
    (hash: $08334438; cp: 1148; name: 'cp01148'),
    (hash: $08334439; cp: 1149; name: 'cp01149'),
    (hash: $08351847; cp: 21027; name: 'x-cp21027'),
    (hash: $08356769; cp: 20949; name: 'x-cp20949'),
    (hash: $08356776; cp: 20936; name: 'x-cp20936'),
    (hash: $08356821; cp: 20001; name: 'x-cp20001'),
    (hash: $08356823; cp: 20003; name: 'x-cp20003'),
    (hash: $08356824; cp: 20004; name: 'x-cp20004'),
    (hash: $08356825; cp: 20005; name: 'x-cp20005'),
    (hash: $08356E81; cp: 20261; name: 'x-cp20261'),
    (hash: $08356E89; cp: 20269; name: 'x-cp20269'),
    (hash: $08386E47; cp: 50227; name: 'x-cp50227'),
    (hash: $08386E49; cp: 50229; name: 'x-cp50229'),
    (hash: $08767799; cp: 20127; name: 'csascii'),
    (hash: $087A9842; cp: 51949; name: 'cseuckr'),
    (hash: $08803C92; cp: 20866; name: 'cskoi8r'),
    (hash: $08904FC5; cp: 1201; name: 'utf-16be'),
    (hash: $089050A5; cp: 1200; name: 'utf-16le'),
    (hash: $089063C5; cp: 12001; name: 'utf-32be'),
    (hash: $08B7920F; cp: 1149; name: 'ebcdic-is-871+euro'),
    (hash: $08B98E28; cp: 20107; name: 'swedish'),
    (hash: $08D1B2EF; cp: 1141; name: 'ebcdic-de-273+euro'),
    (hash: $08E60900; cp: 874; name: 'tis-620'),
    (hash: $08E69B71; cp: 20420; name: 'ebcdic-cp-ar1'),
    (hash: $08F94B01; cp: 50931; name: 'x-ebcdic-japaneseanduscanada'),
    (hash: $093F67C9; cp: 932; name: 'ms_kanji'),
    (hash: $09460A10; cp: 720; name: 'dos-720'),
    (hash: $09460BD2; cp: 862; name: 'dos-862'),
    (hash: $09460BE4; cp: 874; name: 'dos-874'),
    (hash: $09546E83; cp: 10079; name: 'x-mac-icelandic'),
    (hash: $096928A1; cp: 20290; name: 'ebcdic-jp-kana'),
    (hash: $09A782EF; cp: 1144; name: 'ebcdic-it-280+euro'),
    (hash: $09E13833; cp: 20880; name: 'ebcdic-cyrillic'),
    (hash: $09E392EF; cp: 1145; name: 'ebcdic-es-284+euro'),
    (hash: $09F2E2EF; cp: 1146; name: 'ebcdic-gb-285+euro'),
    (hash: $09FE6CC0; cp: 1250; name: 'windows-1250'),
    (hash: $09FE6CC1; cp: 1251; name: 'windows-1251'),
    (hash: $09FE6CC2; cp: 1252; name: 'windows-1252'),
    (hash: $09FE6CC3; cp: 1253; name: 'windows-1253'),
    (hash: $09FE6CC4; cp: 1254; name: 'windows-1254'),
    (hash: $09FE6CC5; cp: 1255; name: 'windows-1255'),
    (hash: $09FE6CC6; cp: 1256; name: 'windows-1256'),
    (hash: $09FE6CC7; cp: 1257; name: 'windows-1257'),
    (hash: $09FE6CC8; cp: 1258; name: 'windows-1258'),
    (hash: $0A196127; cp: 949; name: 'ks_c_5601-1987'),
    (hash: $0A196129; cp: 949; name: 'ks_c_5601-1989'),
    (hash: $0A22B993; cp: 28596; name: 'csisolatinarabic'),
    (hash: $0A2D83D5; cp: 1200; name: 'unicode'),
    (hash: $0A6B6127; cp: 949; name: 'ks_c_5601_1987'),
    (hash: $0A835A13; cp: 28595; name: 'csisolatincyrillic'),
    (hash: $0A8D99E7; cp: 28598; name: 'csisolatinhebrew'),
    (hash: $0AF1E70E; cp: 20108; name: 'x-ia5-norwegian'),
    (hash: $0B2DF3F2; cp: 1200; name: 'iso-10646-ucs-2'),
    (hash: $0B548B52; cp: 52936; name: 'hz-gb-2312'),
    (hash: $0B54B320; cp: 54936; name: 'gb18030'),
    (hash: $0B84A337; cp: 65000; name: 'x-unicode-2-0-utf-7'),
    (hash: $0B84A338; cp: 65001; name: 'x-unicode-2-0-utf-8'),
    (hash: $0BB469EF; cp: 1140; name: 'ebcdic-us-37+euro'),
    (hash: $0BD40277; cp: 50225; name: 'iso-2022-kr-7'),
    (hash: $0BD40278; cp: 51949; name: 'iso-2022-kr-8'),
    (hash: $0BD48170; cp: 936; name: 'csiso58gb231280'),
    (hash: $0BF64240; cp: 28600; name: 'iso-8859-10'),
    (hash: $0BF64241; cp: 874; name: 'iso-8859-11'),
    (hash: $0BF64243; cp: 28603; name: 'iso-8859-13'),
    (hash: $0BF64244; cp: 28604; name: 'iso-8859-14'),
    (hash: $0BF64245; cp: 28605; name: 'iso-8859-15'),
    (hash: $0BF64246; cp: 28606; name: 'iso-8859-16'),
    (hash: $0BF64565; cp: 28605; name: 'iso_8859-15'),
    (hash: $0C367B24; cp: 10002; name: 'x-mac-chinesetrad'),
    (hash: $0C369150; cp: 10008; name: 'x-mac-chinesesimp'),
    (hash: $0C7974E3; cp: 10007; name: 'x-mac-cyrillic'),
    (hash: $0C84A837; cp: 65000; name: 'x-unicode-1-1-utf-7'),
    (hash: $0C84A838; cp: 65001; name: 'x-unicode-1-1-utf-8'),
    (hash: $0CDF0693; cp: 932; name: 'csshiftjis'),
    (hash: $0D3F1D23; cp: 51932; name: 'iso-2022-jpeuc'),
    (hash: $0D4F7882; cp: 20107; name: 'sen_850200_b'),
    (hash: $0D700B26; cp: 1026; name: 'csibm1026'),
    (hash: $0D704316; cp: 1026; name: 'ibm1026'),
    (hash: $0D72C429; cp: 20838; name: 'csibmthai'),
    (hash: $0D773C00; cp: 1140; name: 'ccsid01140'),
    (hash: $0D773C01; cp: 1141; name: 'ccsid01141'),
    (hash: $0D773C02; cp: 1142; name: 'ccsid01142'),
    (hash: $0D773C03; cp: 1143; name: 'ccsid01143'),
    (hash: $0D773C04; cp: 1144; name: 'ccsid01144'),
    (hash: $0D773C05; cp: 1145; name: 'ccsid01145'),
    (hash: $0D773C06; cp: 1146; name: 'ccsid01146'),
    (hash: $0D773C07; cp: 1147; name: 'ccsid01147'),
    (hash: $0D773C08; cp: 1148; name: 'ccsid01148'),
    (hash: $0D773C09; cp: 1149; name: 'ccsid01149'),
    (hash: $0D7743F8; cp: 858; name: 'ccsid00858'),
    (hash: $0D774424; cp: 20924; name: 'ccsid00924'),
    (hash: $0DB74923; cp: 932; name: 'shift-jis'),
    (hash: $0DBA6923; cp: 932; name: 'shift_jis'),
    (hash: $0DC4D87A; cp: 932; name: 'cswindows31j'),
    (hash: $0E12E2EF; cp: 1147; name: 'ebcdic-fr-297+euro'),
    (hash: $0E373294; cp: 20833; name: 'x-ebcdic-koreanextended'),
    (hash: $0E58CBFC; cp: 28598; name: 'iso-8859-8 visual'),
    (hash: $0E6E1453; cp: 28595; name: 'cyrillic'),
    (hash: $0F642BA9; cp: 38598; name: 'iso-8859-8-i')
);

type
  TCodePageEntry = record
    cp: TSystemCodePage;
    name: PAnsiChar;
  end;
const
  { this array contains only one name for one codepage.
    it is stored in codepage order and is used to search
    a codepage name by codepage number }
  CodePageNames: array[0..155] of TCodePageEntry = (
    (cp: 37; name: 'ibm037'),
    (cp: 437; name: 'ibm437'),
    (cp: 500; name: 'IBM500'),
    (cp: 708; name: 'asmo-708'),
    (cp: 720; name: 'DOS-720'),
    (cp: 737; name: 'ibm737'),
    (cp: 775; name: 'ibm775'),
    (cp: 850; name: 'ibm850'),
    (cp: 852; name: 'ibm852'),
    (cp: 855; name: 'IBM855'),
    (cp: 856; name: 'cp856'),
    (cp: 857; name: 'ibm857'),
    (cp: 858; name: 'ibm00858'),
    (cp: 860; name: 'IBM860'),
    (cp: 861; name: 'ibm861'),
    (cp: 862; name: 'DOS-862'),
    (cp: 863; name: 'IBM863'),
    (cp: 864; name: 'IBM864'),
    (cp: 865; name: 'IBM865'),
    (cp: 866; name: 'cp866'),
    (cp: 869; name: 'ibm869'),
    (cp: 870; name: 'IBM870'),
    (cp: 874; name: 'windows-874'),
    (cp: 875; name: 'cp875'),
    (cp: 932; name: 'shift_jis'),
    (cp: 936; name: 'gb2312'),
    (cp: 949; name: 'ks_c_5601-1987'),
    (cp: 950; name: 'big5'),
    (cp: 1026; name: 'ibm1026'),
    (cp: 1047; name: 'ibm01047'),
    (cp: 1140; name: 'ibm01140'),
    (cp: 1141; name: 'IBM01141'),
    (cp: 1142; name: 'IBM01142'),
    (cp: 1143; name: 'IBM01143'),
    (cp: 1144; name: 'IBM01144'),
    (cp: 1145; name: 'ibm01145'),
    (cp: 1146; name: 'ibm01146'),
    (cp: 1147; name: 'ibm01147'),
    (cp: 1148; name: 'IBM01148'),
    (cp: 1149; name: 'IBM01149'),
    (cp: 1200; name: 'utf-16'),
    (cp: 1201; name: 'unicodefffe'),
    (cp: 1250; name: 'windows-1250'),
    (cp: 1251; name: 'windows-1251'),
    (cp: 1252; name: 'windows-1252'),
    (cp: 1253; name: 'windows-1253'),
    (cp: 1254; name: 'windows-1254'),
    (cp: 1255; name: 'windows-1255'),
    (cp: 1256; name: 'windows-1256'),
    (cp: 1257; name: 'windows-1257'),
    (cp: 1258; name: 'windows-1258'),
    (cp: 1361; name: 'Johab'),
    (cp: 3021; name: 'MIK'),
    (cp: 10000; name: 'macintosh'),
    (cp: 10001; name: 'x-mac-japanese'),
    (cp: 10002; name: 'x-mac-chinesetrad'),
    (cp: 10003; name: 'x-mac-korean'),
    (cp: 10004; name: 'x-mac-arabic'),
    (cp: 10005; name: 'x-mac-hebrew'),
    (cp: 10006; name: 'x-mac-greek'),
    (cp: 10007; name: 'x-mac-cyrillic'),
    (cp: 10008; name: 'x-mac-chinesesimp'),
    (cp: 10010; name: 'x-mac-romanian'),
    (cp: 10017; name: 'x-mac-ukrainian'),
    (cp: 10021; name: 'x-mac-thai'),
    (cp: 10029; name: 'x-mac-ce'),
    (cp: 10079; name: 'x-mac-icelandic'),
    (cp: 10081; name: 'x-mac-turkish'),
    (cp: 10082; name: 'x-mac-croatian'),
    (cp: 12000; name: 'utf-32'),
    (cp: 12001; name: 'utf-32BE'),
    (cp: 20000; name: 'x-Chinese_CNS'),
    (cp: 20000; name: 'x-chinese-cns'),
    (cp: 20001; name: 'x-cp20001'),
    (cp: 20002; name: 'x_Chinese-Eten'),
    (cp: 20002; name: 'x-chinese-eten'),
    (cp: 20003; name: 'x-cp20003'),
    (cp: 20004; name: 'x-cp20004'),
    (cp: 20005; name: 'x-cp20005'),
    (cp: 20105; name: 'x-IA5'),
    (cp: 20106; name: 'x-ia5-german'),
    (cp: 20107; name: 'x-IA5-Swedish'),
    (cp: 20108; name: 'x-IA5-Norwegian'),
    (cp: 20127; name: 'us-ascii'),
    (cp: 20261; name: 'x-cp20261'),
    (cp: 20269; name: 'x-cp20269'),
    (cp: 20273; name: 'ibm273'),
    (cp: 20277; name: 'ibm277'),
    (cp: 20278; name: 'ibm278'),
    (cp: 20280; name: 'ibm280'),
    (cp: 20284; name: 'ibm284'),
    (cp: 20285; name: 'IBM285'),
    (cp: 20290; name: 'IBM290'),
    (cp: 20297; name: 'IBM297'),
    (cp: 20420; name: 'ibm420'),
    (cp: 20423; name: 'ibm423'),
    (cp: 20424; name: 'IBM424'),
    (cp: 20833; name: 'x-EBCDIC-KoreanExtended'),
    (cp: 20838; name: 'ibm-thai'),
    (cp: 20866; name: 'koi8-r'),
    (cp: 20871; name: 'ibm871'),
    (cp: 20880; name: 'ibm880'),
    (cp: 20905; name: 'ibm905'),
    (cp: 20924; name: 'IBM00924'),
    (cp: 20932; name: 'EUC-JP'),
    (cp: 20936; name: 'x-cp20936'),
    (cp: 20949; name: 'x-cp20949'),
    (cp: 21025; name: 'cp1025'),
    (cp: 21027; name: 'x-cp21027'),
    (cp: 21866; name: 'koi8-u'),
    (cp: 28591; name: 'iso-8859-1'),
    (cp: 28592; name: 'iso-8859-2'),
    (cp: 28593; name: 'iso-8859-3'),
    (cp: 28594; name: 'iso-8859-4'),
    (cp: 28595; name: 'iso-8859-5'),
    (cp: 28596; name: 'iso-8859-6'),
    (cp: 28597; name: 'iso-8859-7'),
    (cp: 28598; name: 'iso-8859-8'),
    (cp: 28599; name: 'iso-8859-9'),
    (cp: 28600; name: 'iso-8859-10'),
    (cp: 28601; name: 'iso-8859-11'),
    (cp: 28603; name: 'iso-8859-13'),
    (cp: 28604; name: 'iso-8859-14'),
    (cp: 28605; name: 'iso-8859-15'),
    (cp: 28606; name: 'iso-8859-16'),
    (cp: 29001; name: 'x-Europa'),
    (cp: 38598; name: 'iso-8859-8-i'),
    (cp: 50220; name: 'iso-2022-jp'),
    (cp: 50221; name: 'csISO2022JP'),
    (cp: 50222; name: 'iso-2022-jp'),
    (cp: 50225; name: 'iso-2022-kr'),
    (cp: 50227; name: 'x-cp50227'),
    (cp: 50229; name: 'x-cp50229'),
    (cp: 50930; name: 'cp930'),
    (cp: 50931; name: 'x-ebcdic-japaneseanduscanada'),
    (cp: 50933; name: 'cp933'),
    (cp: 50935; name: 'cp935'),
    (cp: 50937; name: 'cp937'),
    (cp: 50939; name: 'cp939'),
    (cp: 51932; name: 'euc-jp'),
    (cp: 51936; name: 'euc-cn'),
    (cp: 51949; name: 'euc-kr'),
    (cp: 52936; name: 'hz-gb-2312'),
    (cp: 54936; name: 'gb18030'),
    (cp: 57002; name: 'x-iscii-de'),
    (cp: 57003; name: 'x-iscii-be'),
    (cp: 57004; name: 'x-iscii-ta'),
    (cp: 57005; name: 'x-iscii-te'),
    (cp: 57006; name: 'x-iscii-as'),
    (cp: 57007; name: 'x-iscii-or'),
    (cp: 57008; name: 'x-iscii-ka'),
    (cp: 57009; name: 'x-iscii-ma'),
    (cp: 57010; name: 'x-iscii-gu'),
    (cp: 57011; name: 'x-iscii-pa'),
    (cp: 65000; name: 'utf-7'),
    (cp: 65001; name: 'utf-8')
  );

function CodePageToCodePageName(cp: TSystemCodePage): AnsiString;
var
  FoundCp: TSystemCodePage;
  L, H, I: Integer;
begin
  L := Low(CodePageNames);
  H := High(CodePageNames);
  while L <= H do
  begin
    I := (L + H) shr 1;
    FoundCp := CodePageNames[I].cp;
    if FoundCp = cp then
    begin
      Exit(CodePageNames[I].name);
      Break;
    end;
    if cp > FoundCp then
      L := I + 1
    else
      H := I - 1;
  end;
  Result := '';
end;

function CodePageNameToCodePage(const cpname: AnsiString): TSystemCodePage;
var
  SearchName: AnsiString;
  SearchHash, FoundHash: LongWord;
  L, H, I: Integer;
begin
  SearchName := LowerCase(cpname);
  SearchHash := HashName(PAnsiChar(SearchName));
  L := Low(CodePageHashes);
  H := High(CodePageHashes);
  while L <= H do
  begin
    I := (L + H) shr 1;
    FoundHash := CodePageHashes[I].hash;
    if FoundHash = SearchHash then
    begin
      // search down since hashes can repeat in table
      while (I > Low(CodePageHashes)) and (CodePageHashes[Pred(I)].hash = FoundHash) do
        Dec(I);
      while (I <= High(CodePageHashes)) and (CodePageHashes[I].hash = FoundHash) do
      begin
        if SearchName = CodePageHashes[I].name then
          Exit(CodePageHashes[I].cp);
        Inc(I);
      end;
      Break;
    end;
    if SearchHash > FoundHash then
      L := I + 1
    else
      H := I - 1;
  end;
  Result := $FFFF;
end;

{$macro on}
{$define PathStr:=UnicodeString}
{$define PathPChar:=PUnicodeChar}
{$define SYSUTILSUNICODE}
  { Read filename handling functions implementation }
  {$i System.SysUtils.FileName.inc}
  { Read disk function implementations }
  {$i System.SysUtils.Disk.inc}
{$undef SYSUTILSUNICODE}
{$define PathStr:=RawByteString}
{$define PathPChar:=PAnsiChar}
  { Read filename handling functions implementation }
  {$i System.SysUtils.FileName.inc}
  { Read disk function implementations }
  {$i System.SysUtils.Disk.inc}
{$undef PathStr}
{$undef PathPChar}

  { Read file utility functions implementation }
  {
    This file is part of the Free Pascal run time library.
    Copyright (c) 2012 by the Free Pascal development team

    File utility calls

    See the file COPYING.FPC, included in this distribution,
    for details about the copyright.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

 **********************************************************************}



{$ifndef SYSUTILS_HAS_UNICODESTR_FILEUTIL_IMPL}
Function FileOpen (Const FileName : unicodestring; Mode : Integer) : THandle;
begin
  Result:=FileOpen(ToSingleByteFileSystemEncodedFileName(FileName),Mode);
end;


Function FileCreate (Const FileName : UnicodeString) : THandle;
begin
  Result:=FileCreate(ToSingleByteFileSystemEncodedFileName(FileName));
end;


Function FileCreate (Const FileName : UnicodeString; Rights : Integer) : THandle;
begin
  Result:=FileCreate(ToSingleByteFileSystemEncodedFileName(FileName),Rights);
end;


Function FileCreate (Const FileName : UnicodeString; ShareMode : Integer; Rights : Integer) : THandle;
begin
  Result:=FileCreate(ToSingleByteFileSystemEncodedFileName(FileName),ShareMode,Rights);
end;


Function FileAge (Const FileName : UnicodeString): Int64;
begin
  Result:=FileAge(ToSingleByteFileSystemEncodedFileName(FileName));
end;


Function FileExists (Const FileName : UnicodeString; FollowLink : Boolean) : Boolean;
begin
  Result:=FileExists(ToSingleByteFileSystemEncodedFileName(FileName), FollowLink);
end;


Function DirectoryExists (Const Directory : UnicodeString; FollowLink : Boolean) : Boolean;
begin
  Result:=DirectoryExists(ToSingleByteFileSystemEncodedFileName(Directory), FollowLink);
end;


Function FileGetAttr (Const FileName : UnicodeString) : Longint;
begin
  Result:=FileGetAttr(ToSingleByteFileSystemEncodedFileName(FileName));
end;


Function FileSetAttr (Const Filename : UnicodeString; Attr: longint) : Longint;
begin
  Result:=FileSetAttr(ToSingleByteFileSystemEncodedFileName(FileName),Attr);
end;


Function DeleteFile (Const FileName : UnicodeString) : Boolean;
begin
  Result:=DeleteFile(ToSingleByteFileSystemEncodedFileName(FileName));
end;


Function RenameFile (Const OldName, NewName : UnicodeString) : Boolean;

begin
  Result:=RenameFile(ToSingleByteFileSystemEncodedFileName(OldName),
                     ToSingleByteFileSystemEncodedFileName(NewName));
end;

{$ifdef OS_FILEISREADONLY}
Function FileIsReadOnly(const FileName: UnicodeString): Boolean;
begin
  Result:=FileIsReadOnly(ToSingleByteFileSystemEncodedFileName(FileName));
end;
{$endif}


{$ifdef OS_FILESETDATEBYNAME}
Function FileSetDate (Const FileName : UnicodeString;Age : Int64) : Longint;
begin
  Result:=FileSetDate(ToSingleByteFileSystemEncodedFileName(FileName),Age);
end;
{$endif}


function FileAge(const FileName: RawByteString; out FileDateTime: TDateTime; FollowLink: Boolean = True): Boolean;
Var
  Info : TRawByteSearchRec;
  A : Integer;
begin
  for A:=1 to Length(FileName) do
    if CharInSet(FileName[A],['?','*']) then
      Exit(False);
  A:=0;
  if not FollowLink then
    A:=A or faSymLink;
  Result:=FindFirst(FileName,A,Info)=0;
  if Result then
    begin
      FileDateTime:=FileDatetoDateTime(Info.Time);
      FindClose(Info);
    end;
end;


function FileAgeUTC(const FileName: RawByteString; out FileDateTimeUTC: TDateTime; FollowLink: Boolean = True): Boolean;
Var
  Info : TRawByteSearchRec;
  A : Integer;
begin
  for A:=1 to Length(FileName) do
    if CharInSet(FileName[A],['?','*']) then
      Exit(False);
  A:=0;
  if not FollowLink then
    A:=A or faSymLink;
  Result:=FindFirst(FileName,A,Info)=0;
  if Result then
    begin
      FileDateTimeUTC:=FileDateToUniversal(Info.Time);
      FindClose(Info);
    end;
end;


Function FileAge(const FileName: UnicodeString; out FileDateTime: TDateTime; FollowLink: Boolean = True): Boolean;
begin
  Result:=FileAge(ToSingleByteFileSystemEncodedFileName(FileName),FileDateTime,FollowLink);
end;


Function FileAgeUTC(const FileName: UnicodeString; out FileDateTimeUTC: TDateTime; FollowLink: Boolean = True): Boolean;
begin
  Result:=FileAgeUTC(ToSingleByteFileSystemEncodedFileName(FileName),FileDateTimeUTC,FollowLink);
end;


function FileGetSymLinkTarget(const FileName: UnicodeString; out SymLinkRec: TUnicodeSymLinkRec): Boolean;
var
  sr: TRawbyteSymLinkRec;
begin
  Result := FileGetSymLinkTarget(ToSingleByteFileSystemEncodedFileName(FileName), sr);
  if Result then
    begin
      SymLinkRec.TargetName := UnicodeString(sr.TargetName);
      SymLinkRec.Size := sr.Size;
      SymLinkRec.Attr := sr.Attr;
{$ifdef SYMLINKREC_USEFINDDATA}
      SymLinkRec.FindData := sr.FindData;
{$endif}
    end;
end;


Function FileSearch (Const Name, DirList : UnicodeString; Options : TFileSearchoptions = [sfoImplicitCurrentDir]) : UnicodeString;
begin
  Result:=UnicodeString(FileSearch(ToSingleByteFileSystemEncodedFileName(Name),
                                   ToSingleByteFileSystemEncodedFileName(Dirlist),Options));
end;


Function FileSearch (Const Name, DirList : UnicodeString; ImplicitCurrentDir : Boolean) : UnicodeString;
begin
  Result:=UnicodeString(FileSearch(ToSingleByteFileSystemEncodedFileName(Name),
                                   ToSingleByteFileSystemEncodedFileName(DirList),ImplicitCurrentDir));
end;


Function ExeSearch (Const Name : UnicodeString; Const DirList : UnicodeString ='' ) : UnicodeString;
begin
  Result:=UnicodeString(ExeSearch(ToSingleByteFileSystemEncodedFileName(Name),
                                  ToSingleByteFileSystemEncodedFileName(Dirlist)));
end;



Function FileSearch (Const Name, DirList : RawByteString; Options : TFileSearchoptions = [sfoImplicitCurrentDir]) : RawByteString;
Var
  I : longint;
  Temp : RawByteString;
begin
  Result:=Name;
  temp:=SetDirSeparators(DirList);
  // Start with checking the file in the current directory
  If (sfoImplicitCurrentDir in Options) and (Result <> '') and FileExists(Result) Then
    exit;
  while True do begin
    If Temp = '' then
      Break; // No more directories to search - fail
    I:=pos(PathSeparator,Temp);
    If I<>0 then
      begin
        Result:=Copy (Temp,1,i-1);
        system.Delete(Temp,1,I);
      end
    else
      begin
        Result:=Temp;
        Temp:='';
      end;
    If Result<>'' then
      begin
      If (sfoStripQuotes in Options) and (Result[1]='"') and (Result[Length(Result)]='"') then
        Result:=Copy(Result,2,Length(Result)-2);
      if (Result<>'') then
        Result:=IncludeTrailingPathDelimiter(Result)+name;
      end;
    If (Result <> '') and FileExists(Result) Then
      exit;
  end;
  Result:='';
end;


Function FileSearch (Const Name, DirList : RawByteString; ImplicitCurrentDir : Boolean) : RawByteString;
begin
  if ImplicitCurrentDir then
    Result:=FileSearch(Name,DirList,[sfoImplicitCurrentDir])
  else
    Result:=FileSearch(Name,DirList,[]);
end;


Function ExeSearch (Const Name : RawByteString; Const DirList : RawByteString ='' ) : RawByteString;
Var
  D : RawByteString;
  O : TFileSearchOptions;
begin
  D:=DirList;
  if (D='') then
    D:=GetEnvironmentVariable('PATH');
  O:=[sfoImplicitCurrentDir,sfoStripQuotes];
  Result := FileSearch(Name, D, O);
end;

{$endif}

{$ifndef SYSUTILS_HAS_ANSISTR_FILEUTIL_IMPL}
Function FileOpen (Const FileName : rawbytestring; Mode : Integer) : THandle;
begin
  Result:=FileOpen(UnicodeString(FileName),Mode);
end;


Function FileCreate (Const FileName : RawByteString) : THandle;
begin
  Result:=FileCreate(UnicodeString(FileName));
end;


Function FileCreate (Const FileName : RawByteString; Rights : Integer) : THandle;
begin
  Result:=FileCreate(UnicodeString(FileName),Rights);
end;


Function FileCreate (Const FileName : RawByteString; ShareMode : Integer; Rights : Integer) : THandle;
begin
  Result:=FileCreate(UnicodeString(FileName),ShareMode,Rights);
end;


Function FileAge (Const FileName : RawByteString): Int64;
begin
  Result:=FileAge(UnicodeString(FileName));
end;


Function FileExists (Const FileName : RawByteString; FollowLink : Boolean) : Boolean;
begin
  Result:=FileExists(UnicodeString(FileName), FollowLink);
end;


Function DirectoryExists (Const Directory : RawByteString; FollowLink : Boolean) : Boolean;
begin
  Result:=DirectoryExists(UnicodeString(Directory), FollowLink);
end;


Function FileGetAttr (Const FileName : RawByteString) : Longint;
begin
  Result:=FileGetAttr(unicodestring(FileName));
end;


Function FileSetAttr (Const Filename : RawByteString; Attr: longint) : Longint;
begin
  Result:=FileSetAttr(unicodestring(FileName),Attr);
end;


Function DeleteFile (Const FileName : RawByteString) : Boolean;
begin
  Result:=DeleteFile(UnicodeString(FileName));
end;


Function RenameFile (Const OldName, NewName : RawByteString) : Boolean;
begin
  Result:=RenameFile(UnicodeString(OldName),UnicodeString(NewName));
end;

{$ifdef OS_FILEISREADONLY}
Function FileIsReadOnly(const FileName: RawByteString): Boolean;
begin
  Result:=FileIsReadOnly(UnicodeString(FileName));
end;
{$endif}

{$ifdef OS_FILESETDATEBYNAME}
Function FileSetDate (Const FileName : RawByteString;Age : Int64) : Longint;
begin
  Result:=FileSetDate(UnicodeString(FileName),Age);
end;
{$endif}


function FileAge(const FileName: UnicodeString; out FileDateTime: TDateTime; FollowLink: Boolean = True): Boolean;
Var
  Info : TUnicodeSearchRec;
  A : Integer;

begin
  for A:=1 to Length(FileName) do
    if CharInSet(FileName[A],['?','*']) then
      Exit(False);
  A:=0;
  if not FollowLink then
    A:=A or faSymLink;
  Result:=FindFirst(FileName,A,Info)=0;
  if Result then
    begin
      FileDateTime:=Info.TimeStamp;
      FindClose(Info);
    end;
end;


function FileAgeUTC(const FileName: UnicodeString; out FileDateTimeUTC: TDateTime; FollowLink: Boolean = True): Boolean;
Var
  Info : TUnicodeSearchRec;
  A : Integer;

begin
  for A:=1 to Length(FileName) do
    if CharInSet(FileName[A],['?','*']) then
      Exit(False);
  A:=0;
  if not FollowLink then
    A:=A or faSymLink;
  Result:=FindFirst(FileName,A,Info)=0;
  if Result then
    begin
      FileDateTimeUTC:=Info.TimeStampUTC;
      FindClose(Info);
    end;
end;


Function FileAge(const FileName: RawbyteString; out FileDateTime: TDateTime; FollowLink: Boolean = True): Boolean;
begin
  Result:=FileAge(UnicodeString(FileName),FileDateTime,FollowLink);
end;


function FileAgeUTC(const FileName: RawByteString; out FileDateTimeUTC: TDateTime; FollowLink: Boolean = True): Boolean;
begin
  Result:=FileAgeUTC(UnicodeString(FileName),FileDateTimeUTC,FollowLink);
end;


function FileGetSymLinkTarget(const FileName: RawByteString; out SymLinkRec: TRawbyteSymLinkRec): Boolean;
var
  sr: TUnicodeSymLinkRec;
begin
  Result := FileGetSymLinkTarget(UnicodeString(FileName), sr);
  if Result then
    begin
      SymLinkRec.TargetName := ToSingleByteFileSystemEncodedFileName(sr.TargetName);
      SymLinkRec.Size := sr.Size;
      SymLinkRec.Attr := sr.Attr;
{$ifdef SYMLINKREC_USEFINDDATA}
      SymLinkRec.FindData := sr.FindData;
{$endif}
    end;
end;


Function FileSearch (Const Name, DirList : UnicodeString; Options : TFileSearchoptions = [sfoImplicitCurrentDir]) : UnicodeString;
Var
  I : longint;
  Temp : UnicodeString;
begin
  Result:=Name;
  temp:=SetDirSeparators(DirList);
  // Start with checking the file in the current directory
  If (sfoImplicitCurrentDir in Options) and (Result <> '') and FileExists(Result) Then
    exit;
  while True do begin
    If Temp = '' then
      Break; // No more directories to search - fail
    I:=pos(PathSeparator,Temp);
    If I<>0 then
      begin
        Result:=Copy (Temp,1,i-1);
        system.Delete(Temp,1,I);
      end
    else
      begin
        Result:=Temp;
        Temp:='';
      end;
    If Result<>'' then
      begin
      If (sfoStripQuotes in Options) and (Result[1]='"') and (Result[Length(Result)]='"') then
        Result:=Copy(Result,2,Length(Result)-2);
      if (Result<>'') then
        Result:=IncludeTrailingPathDelimiter(Result)+name;
      end;
    If (Result <> '') and FileExists(Result) Then
      exit;
  end;
  Result:='';
end;


Function FileSearch (Const Name, DirList : RawbyteString; Options : TFileSearchoptions = [sfoImplicitCurrentDir]) : RawByteString;
begin
  Result:=ToSingleByteFileSystemEncodedFileName(FileSearch(unicodestring(name),unicodestring(dirlist),options));
end;


Function FileSearch (Const Name, DirList : RawbyteString; ImplicitCurrentDir : Boolean) : RawByteString;
begin
  Result:=ToSingleByteFileSystemEncodedFileName(FileSearch(unicodestring(name),unicodestring(dirlist),ImplicitCurrentDir));
end;


Function FileSearch (Const Name, DirList : UnicodeString; ImplicitCurrentDir : Boolean) : UnicodeString;
begin
  if ImplicitCurrentDir then
    Result:=FileSearch(Name,DirList,[sfoImplicitCurrentDir])
  else
    Result:=FileSearch(Name,DirList,[]);
end;


Function ExeSearch (Const Name : UnicodeString; Const DirList : UnicodeString ='' ) : UnicodeString;
Var
  D : UnicodeString;
  O : TFileSearchOptions;
begin
  D:=DirList;
  if (D='') then
    D:=UnicodeString(GetEnvironmentVariable('PATH'));
  O:=[sfoImplicitCurrentDir,sfoStripQuotes];
  Result := FileSearch(Name, D, O);
end;


Function ExeSearch (Const Name : RawbyteString; Const DirList : RawbyteString ='' ) : RawByteString;
begin
  Result:=ToSingleByteFileSystemEncodedFileName(ExeSearch(unicodestring(name),unicodestring(dirlist)));
end;
{$endif}


function FileGetSymLinkTarget(const FileName: UnicodeString; out TargetName: UnicodeString): Boolean;
var
  sr: TUnicodeSymLinkRec;
begin
  Result := FileGetSymLinkTarget(FileName, sr);
  if Result then
    TargetName := sr.TargetName;
end;


function FileGetSymLinkTarget(const FileName: RawByteString; out TargetName: RawByteString): Boolean;
var
  sr: TRawbyteSymLinkRec;
begin
  Result := FileGetSymLinkTarget(FileName, sr);
  if Result then
    TargetName := sr.TargetName;
end;


Function GetFileHandle(var f : File):THandle;
begin
  Result:=filerec(f).handle;
end;


Function GetFileHandle(var f : Text):THandle;
begin
  Result:=textrec(f).handle;
end;


{ FindFirst/FindNext. In order to avoid having to duplicate most code in th
  OS-specific implementations, we let those implementations fill in all
  fields of TRawbyte/UnicodeSearchRec, except for the name. That field is
  filled in by the OS-independent wrappers, which also takes care of setting
  the appropriate code page if applicable.
}

type
  TAbstractSearchRec = Record
    Time : Int64;
    Size : Int64;
    Attr : Longint;
    { this will be assigned by the generic code; it is actually either a
      rawbytestring or unicodestring; keep it a reference-counted type
      so that -gt doesn't overwrite it, the field name should be
      indication enough that you should not touch it }
    Name_do_not_touch : RawByteString;
    ExcludeAttr : Longint;
    FindHandle : {$ifdef FINDHANDLE_IS_POINTER}Pointer{$else}THandle{$endif};
  {$ifdef SEARCHREC_USEFINDDATA}
    FindData : TFindData;
  {$endif}
  end;


{$ifdef SYSUTILS_HAS_ANSISTR_FILEUTIL_IMPL}
Function InternalFindFirst (Const Path : RawByteString; Attr : Longint; out Rslt : TAbstractSearchRec; var Name: RawByteString) : Longint; forward;
Function InternalFindNext (var Rslt : TAbstractSearchRec; var Name : RawByteString) : Longint; forward;
{$endif SYSUTILS_HAS_ANSISTR_FILEUTIL_IMPL}

{$ifdef SYSUTILS_HAS_UNICODESTR_FILEUTIL_IMPL}
Function InternalFindFirst (Const Path : UnicodeString; Attr : Longint; out Rslt : TAbstractSearchRec; var Name: UnicodeString) : Longint; forward;
Function InternalFindNext (var Rslt : TAbstractSearchRec; var Name : UnicodeString) : Longint; forward;
{$endif SYSUTILS_HAS_UNICODESTR_FILEUTIL_IMPL}

procedure InternalFindClose(var Handle: {$ifdef FINDHANDLE_IS_POINTER}Pointer{$else}THandle{$endif}{$ifdef SEARCHREC_USEFINDDATA};var FindData: TFindData{$endif}); forward;


{$ifndef SYSUTILS_HAS_ANSISTR_FILEUTIL_IMPL}
Function FindFirst (Const Path : RawByteString; Attr : Longint; out Rslt : TRawByteSearchRec) : Longint;
var
  Name: UnicodeString;
begin
  Result:=InternalFindFirst(UnicodeString(Path),Attr,TAbstractSearchRec(Rslt),Name);
  if Result=0 then
    widestringmanager.Unicode2AnsiMoveProc(PUnicodeChar(Name),Rslt.Name,DefaultRTLFileSystemCodePage,length(Name));
end;


Function FindNext (Var Rslt : TRawByteSearchRec) : Longint;
var
  Name: UnicodeString;
begin
  Result:=InternalFindNext(TAbstractSearchRec(Rslt),Name);
  if Result=0 then
    widestringmanager.Unicode2AnsiMoveProc(PUnicodeChar(Name),Rslt.Name,DefaultRTLFileSystemCodePage,length(Name));
end;

{$else not SYSUTILS_HAS_ANSISTR_FILEUTIL_IMPL}

Function FindFirst (Const Path : RawByteString; Attr : Longint; out Rslt : TRawByteSearchRec) : Longint;
begin
  Result:=InternalFindFirst(Path,Attr,TAbstractSearchRec(Rslt),Rslt.Name);
  if Result=0 then
    SetCodePage(Rslt.Name,DefaultRTLFileSystemCodePage);
end;


Function FindNext (Var Rslt : TRawByteSearchRec) : Longint;
begin
  Result:=InternalFindNext(TAbstractSearchRec(Rslt),Rslt.Name);
  if Result=0 then
    SetCodePage(Rslt.Name,DefaultRTLFileSystemCodePage);
end;

{$endif not SYSUTILS_HAS_ANSISTR_FILEUTIL_IMPL}


{$ifndef SYSUTILS_HAS_UNICODESTR_FILEUTIL_IMPL}
Function FindFirst (Const Path : UnicodeString; Attr : Longint; out Rslt : TUnicodeSearchRec) : Longint;
var
  Name: RawByteString;
begin
  Result:=InternalFindFirst(ToSingleByteFileSystemEncodedFileName(Path),Attr,TAbstractSearchRec(Rslt),Name);
  if Result=0 then
    Rslt.Name:=UnicodeString(Name);
end;


Function FindNext (Var Rslt : TUnicodeSearchRec) : Longint;
var
  Name: RawByteString;
begin
  Result:=InternalFindNext(TAbstractSearchRec(Rslt),Name);
  if Result=0 then
    Rslt.Name:=UnicodeString(Name);
end;

{$else not SYSUTILS_HAS_UNICODESTR_FILEUTIL_IMPL}

Function FindFirst (Const Path : UnicodeString; Attr : Longint; out Rslt : TUnicodeSearchRec) : Longint;
begin
  Result:=InternalFindFirst(Path,Attr,TAbstractSearchRec(Rslt),Rslt.Name);
end;


Function FindNext (Var Rslt : TUnicodeSearchRec) : Longint;
begin
  Result:=InternalFindNext(TAbstractSearchRec(Rslt),Rslt.Name);
end;

{$endif not SYSUTILS_HAS_UNICODESTR_FILEUTIL_IMPL}

Procedure FindClose(Var f: TRawByteSearchRec);
begin
  InternalFindClose(f.FindHandle{$ifdef SEARCHREC_USEFINDDATA},f.FindData{$endif});
end;


Procedure FindClose(Var f: TUnicodeSearchRec);
begin
  InternalFindClose(f.FindHandle{$ifdef SEARCHREC_USEFINDDATA},f.FindData{$endif});
end;


{$IFDEF MSWINDOWS}
function FindDataTimeToDateTime(constref aFileTime: FILETIME; out aResult: TDateTime): Boolean;
var
  st, lt: TSystemTime;
begin
  Result := FileTimeToSystemTime(aFileTime, st);
  if Result then begin
    if SystemTimeToTzSpecificLocalTime(Nil, st, lt) then
      aResult := SystemTimeToDateTime(lt)
    else
      aResult := SystemTimeToDateTime(st);
  end;
end;

function FindDataTimeToUTC(constref aFileTime: FILETIME; out aResult: TDateTime): Boolean;
var
  st: TSystemTime;
begin
  Result := FileTimeToSystemTime(aFileTime, st);
  if Result then
    aResult := SystemTimeToDateTime(st);
end;

{ TDateTimeInfoRec }


function TDateTimeInfoRec.GetCreationTime: TDateTime;
begin
    FindDataTimeToDateTime(Data.ftCreationTime,Result)
end;

function TDateTimeInfoRec.GetLastAccessTime: TDateTime;
begin
    FindDataTimeToDateTime(Data.ftLastAccessTime,Result)
end;

function TDateTimeInfoRec.GetTimeStamp: TDateTime;
begin
    FindDataTimeToDateTime(Data.ftLastWriteTime,Result)
end;
{$ELSE}
{$I System.SysUtils.TimeInfoLinux.inc}
{$ENDIF}

{ TUnicodeSearchRec }

function TUnicodeSearchRec.GetTimeStamp: TDateTime;
begin
{$if declared(FindDataTimeToDateTime)}
  if not FindDataTimeToDateTime(FindData.ftLastWriteTime, Result) then
{$endif}
    Result := FileDateToDateTime(Time);
end;

function TUnicodeSearchRec.GetTimeStampUTC: TDateTime;
begin
{$if declared(FindDataTimeToUTC)}
  if not FindDataTimeToUTC(FindData.ftLastWriteTime, Result) then
{$endif}
    Result := FileDateToUniversal(Time);
end;

function TUnicodeSearchRec.IsDirectory: Boolean;
begin
  Result:=(Attr and faDirectory)<>0;
end;

function TUnicodeSearchRec.IsCurrentOrParentDir: Boolean;
begin
  Result:=IsDirectory and ((Name='.') or (Name='..'));
end;

{ TRawbyteSearchRec }

function TRawbyteSearchRec.GetTimeStamp: TDateTime;
begin
{$if declared(FindDataTimeToDateTime)}
  if not FindDataTimeToDateTime(FindData.ftLastWriteTime, Result) then
{$endif}
    Result := FileDateToDateTime(Time);
end;

function TRawbyteSearchRec.GetTimeStampUTC: TDateTime;
begin
{$if declared(FindDataTimeToDateTime)}
  if not FindDataTimeToUTC(FindData.ftLastWriteTime, Result) then
{$endif}
    Result := FileDateToUniversal(Time);
end;

function TRawbyteSearchRec.IsDirectory: Boolean;
begin
  Result:=(Attr and faDirectory)<>0;
end;

function TRawbyteSearchRec.IsCurrentOrParentDir: Boolean;
begin
  Result:=IsDirectory and ((Name='.') or (Name='..'));
end;

{ TUnicodeSymLinkRec }

function TUnicodeSymLinkRec.GetTimeStamp: TDateTime;
begin
{$if declared(FindDataTimeToDateTime)}
  if not FindDataTimeToDateTime(FindData.ftLastWriteTime, Result) then
{$endif}
    Result := 0;
end;

{ TRawbyteSymLinkRec }

function TRawbyteSymLinkRec.GetTimeStamp: TDateTime;
begin
{$if declared(FindDataTimeToDateTime)}
  if not FindDataTimeToDateTime(FindData.ftLastWriteTime, Result) then
{$endif}
    Result := 0;
end;


{$ifndef SYSUTILS_HAS_FILEFLUSH_IMPL}
function FileFlush(Handle: THandle): Boolean;
begin
  Result:= False;
end;
{$endif}

Function GetFileContents(Const aFileName : RawByteString) : TBytes;

Var
  H : Thandle;

begin
  H:=FileOpen(aFileName,fmOpenRead or fmShareDenyWrite);
  if H<0 then
    Raise EFileNotFoundException.Create(SFileNotFound);
  try
    Result:=GetFileContents(H);
  finally
    FileClose(H);
  end;
end;

Function GetFileContents(Const aFileName : UnicodeString) : TBytes;

Var
  H : Thandle;

begin
  H:=FileOpen(aFileName,fmOpenRead or fmShareDenyWrite);
  if H<0 then
    Raise EFileNotFoundException.Create(SFileNotFound);
  try
    Result:=GetFileContents(H);
  finally
    FileClose(H);
  end;
end;

Function GetFileContents(Const aHandle : THandle) : TBytes;

Var
  aLen,aOffset,aRead : Int64;
  aBuf : PByte;

begin
  aLen:=FileSeek(aHandle,0,fsFromEnd);
  if aLen<0 then
    Raise EInOutError.Create(SSeekFailed);
  if FileSeek(aHandle,0,fsFromBeginning)<0 then
    Raise EInOutError.Create(SSeekFailed);
  SetLength(Result,aLen);
  if aLen=0 then
    Exit;
  aOffset:=0;
  Repeat
    aBuf:=@Result[aOffset];
    aRead:=FileRead(aHandle,aBuf^,aLen-aOffset);
    aOffset:=aOffset+aRead;
  Until (aOffset>=aLen) or (aRead<=0);
  if aRead<0 then
    RaiseLastOSError;
end;

Function GetFileAsString(Const aFileName : RawByteString; aEncoding : TEncoding) : RawByteString;

begin
  Result:=aEncoding.GetAnsiString(GetFileContents(aFileName));
end;

Function GetFileAsString(Const aFileName : RawByteString) : RawByteString;

begin
  Result:=GetFileAsString(aFileName,TEncoding.SystemEncoding);
end;

Function GetFileAsString(Const aFileName : UnicodeString) : UnicodeString;
begin
  Result:=GetFileAsString(aFileName, TEncoding.Unicode);
end;

Function GetFileAsString(Const aFileName : UnicodeString; aEncoding : TEncoding) : UnicodeString;
begin
  Result:=aEncoding.GetString(GetFileContents(aFileName))
end;

{$IFNDEF HAS_FILEDATETIME}
Function FileGetDate (Handle : THandle; out FileDateTime: TDateTime) : Boolean;
Var
  aDate : Int64;
begin
  aDate:=FileGetDate(Handle);
  Result:=aDate>=0;
  if Result then
    FileDateTime:=FileDateToDateTime(aDate);
end;

Function FileGetDateUTC (Handle : THandle; out FileDateTimeUTC: TDateTime) : Boolean;
Var
  aDate : Int64;
begin
  aDate:=FileGetDate(Handle);
  Result:=aDate>=0;
  if Result then
    FileDateTimeUTC:=FileDateToUniversal(aDate);
end;

Function FileSetDate (Handle : THandle; const FileDateTime: TDateTime) : Longint;
begin
  Result := FileSetDate(Handle,DateTimeToFileDate(FileDateTime));
end;

Function FileSetDateUTC (Handle : THandle; const FileDateTimeUTC: TDateTime) : Longint;
begin
  Result := FileSetDate(Handle,UniversalToFileDate(FileDateTimeUTC));
end;


Function FileSetDate (Const FileName : UnicodeString;const FileDateTime : TDateTime) : Longint;
begin
  Result:=FileSetDate(FileName,DateTimeToFileDate(FileDateTime));
end;

Function FileSetDateUTC (Const FileName : UnicodeString;const FileDateTimeUTC : TDateTime) : Longint;
begin
  Result:=FileSetDate(FileName,UniversalToFileDate(FileDateTimeUTC));
end;

{$ENDIF}

Function FileSetDate (Const FileName : RawByteString;const FileDateTime : TDateTime) : Longint;
begin
  Result:=FileSetDate(UnicodeString(FileName),FileDateTime);
end;

Function FileSetDateUTC (Const FileName : RawByteString;const FileDateTimeUTC : TDateTime) : Longint;
begin
  Result:=FileSetDateUTC(UnicodeString(FileName),FileDateTimeUTC);
end;

{$IFNDEF HAS_ISFILENAMECASESENSITIVE}
Function IsFileNameCaseSensitive(Const aFileName : RawByteString) : Boolean;
begin
  Result:=FileNameCaseSensitive;
end;

Function IsFileNameCaseSensitive(Const aFileName : UnicodeString) : Boolean;
begin
  Result:=FileNameCaseSensitive;
end;
{$ENDIF HAS_ISFILENAMECASESENSITIVE}

{$IFNDEF HAS_ISFILENAMECASEPRESERVING}
Function IsFileNameCasePreserving(Const aFileName : RawByteString) : Boolean;
begin
  Result:=FileNameCasePreserving;
end;

Function IsFileNameCasePreserving(Const aFileName : UnicodeString) : Boolean;
begin
  Result:=FileNameCasePreserving;
end;
{$ENDIF HAS_ISFILENAMECASEPRESERVING}

{$IFNDEF HAS_FILEGETDATETIMEINFO}
function FileGetDateTimeInfo(const FileName: string;
  out DateTime: TDateTimeInfoRec; FollowLink: Boolean = True): Boolean;

var
  Info : TSearchRec;

begin
  Result:=FindFirst(FileName,0,Info)=0;
  if Result then
     begin
     DateTime.data:=Info;
     FindClose(Info);
     end;
end;
{$ENDIF}

  { variant error codes }
  {$i System.SysUtils.VarError.inc}

  { Type helpers}
  
{ ---------------------------------------------------------------------
  TGUIDHelper
  ---------------------------------------------------------------------}

Procedure NotImplemented(S : String);

begin
  Raise Exception.Create('Not yet implemented : '+S);
end;

Class Function TGUIDHelper.Create(const Data; DataEndian: TEndian = CPUEndian): TGUID; overload; static; inline;

begin
  Result:=Create(Data,DataEndian=TEndian.Big)
end;

Class Function TGUIDHelper.Create(const B: TBytes; DataEndian: TEndian = CPUEndian): TGUID; overload; static; inline;

begin
  Result:=Create(B,0,DataEndian);
end;

Class Function TGUIDHelper.Create(const B: TBytes; AStartIndex: Cardinal; DataEndian: TEndian = CPUEndian): TGUID; overload; static;

begin
  if ((System.Length(B)-AStartIndex)<16) then
    raise EArgumentException.Create('The length of a GUID array must be at least 16');
  Result:=Create(B,AStartIndex,DataEndian=TEndian.Big);
end;

Class Function TGUIDHelper.Create(const S: string): TGUID; overload; static;

begin
  Result:=StringToGUID(S);
end;

Class Function TGUIDHelper.Create(A: Integer; B: SmallInt; C: SmallInt; const D: TBytes): TGUID; overload; static;

begin
  if (System.Length(D)<>8) then
    raise EArgumentException.Create('The length of a GUID array must be 8');
  Result:=Create(Cardinal(A),Word(B),Word(C),D[0],D[1],D[2],D[3],D[4],D[5],D[6],D[7]);
end;

Class Function TGUIDHelper.Create(A: Integer; B: SmallInt; C: SmallInt; D, E, F, G, H, I, J, K: Byte): TGUID; overload; static;

begin
  Result:=Create(Cardinal(A),Word(B),Word(C),D,E,F,G,H,I,J,K);
end;

Class Function TGUIDHelper.Create(A: Cardinal; B: Word; C: Word; D, E, F, G, H, I, J, K: Byte): TGUID; overload; static;

begin
  Result.D1 := Cardinal(A);
  Result.D2 := Word(B);
  Result.D3 := Word(C);
  Result.D4[0] := D;
  Result.D4[1] := E;
  Result.D4[2] := F;
  Result.D4[3] := G;
  Result.D4[4] := H;
  Result.D4[5] := I;
  Result.D4[6] := J;
  Result.D4[7] := K;
end;

Class Function TGUIDHelper.NewGuid: TGUID; static;

begin
  CreateGUID(Result)
end;

Function TGUIDHelper.ToByteArray(DataEndian: TEndian = CPUEndian): TBytes;

begin
  SetLength(Result, 16);
  if DataEndian<>CPUEndian then
    begin
    PCardinal(@Result[0])^ := SwapEndian(D1);
    PWord(@Result[4])^ := SwapEndian(D2);
    PWord(@Result[6])^ := SwapEndian(D3);
    Move(D4, Result[8], 8);
    end
  else
    Move(D1, Result[0], SizeOf(Self));

end;

Function TGUIDHelper.ToString(SkipBrackets : Boolean = False): string;

begin
  Result:=GuidToString(Self);
  If SkipBrackets then
    Result:=Copy(Result,2,Length(Result)-2);
end;

{$define TStringHelper:=TAnsiStringHelper}
{$define TStringChar:=AnsiChar}
{$define TStringType:=AnsiString}
{$define PTStringChar:=PAnsiChar}
{$define TSHStringArray:=TAnsiStringArray}
{$define IS_ANSISTRINGHELPER}
{$i System.SysUtils.HelperString.inc}
{$undef TStringHelper}
{$undef TStringChar}
{$undef TStringType}
{$undef PTStringChar}
{$undef TSHStringArray}
{$undef IS_ANSISTRINGHELPER}

{$define TStringHelper:=TWideStringHelper}
{$define TStringChar:=WideChar}
{$define TStringType:=WideString}
{$define PTStringChar:=PWideChar}
{$define TSHStringArray:=TWideStringArray}
{$define IS_WIDESTRINGHELPER}
{$i System.SysUtils.HelperString.inc}
{$undef TStringHelper}
{$undef TStringChar}
{$undef TStringType}
{$undef PTStringChar}
{$undef TSHStringArray}
{$undef IS_WIDESTRINGHELPER}

{$define TStringHelper:=TUnicodeStringHelper}
{$define TStringChar:=UnicodeChar}
{$define TStringType:=UnicodeString}
{$define PTStringChar:=PUnicodeChar}
{$define TSHStringArray:=TUnicodeStringArray}
{$define IS_UNICODESTRINGHELPER}
{$i System.SysUtils.HelperString.inc}
{$undef TStringHelper}
{$undef TStringChar}
{$undef TStringType}
{$undef PTStringChar}
{$undef TSHStringArray}
{$undef IS_UNICODESTRINGHELPER}

{$define TStringHelper:=TShortStringHelper}
{$define TStringChar:=AnsiChar}
{$define TStringType:=ShortString}
{$define IS_SHORTSTRINGHELPER}
{$define PTStringChar:=PAnsiChar}
{$define TSHStringArray:=TShortStringArray}
{$i System.SysUtils.HelperString.inc}
{$undef TStringHelper}
{$undef TStringChar}
{$undef TStringType}
{$undef PTStringChar}
{$undef TSHStringArray}
{$undef IS_SHORTSTRINGHELPER}


{ ---------------------------------------------------------------------
  TCurrencyHelper
  ---------------------------------------------------------------------}
function TCurrencyHelper.Ceil: Int64;
begin
  Result:=System.Trunc(Self);
  if Currency(Result)<Self then
    Result:=Result+1;
end;

function TCurrencyHelper.Floor: Int64;
begin
  Result:=System.Trunc(Self);
  if Currency(Result)>Self then
    Result:=Result-1;
end;

function TCurrencyHelper.Frac: Currency;
begin
  Result:=System.Frac(Self);
end;

class function TCurrencyHelper.Parse(const S: string; const AFormatSettings: TFormatSettings): Currency;
begin
  Result:=StrToCurr(S, AFormatSettings);
end;

class function TCurrencyHelper.Parse(const S: string): Currency;
begin
  Result:=StrToCurr(S);
end;

class function TCurrencyHelper.Size: Integer;
begin
  Result:=SizeOf(Currency);
end;

function TCurrencyHelper.ToString(const AFormatSettings: TFormatSettings): string;
begin
  Result:=CurrToStr(Self, AFormatSettings);
end;

function TCurrencyHelper.ToString: string;
begin
  Result:=CurrToStr(Self);
end;

class function TCurrencyHelper.ToString(const Value: Currency; const AFormatSettings: TFormatSettings): string;
begin
  Result:=CurrToStr(Value, AFormatSettings);
end;

class function TCurrencyHelper.ToString(const Value: Currency): string;
begin
  Result:=CurrToStr(Value);
end;

function TCurrencyHelper.Trunc: Int64;
begin
  Result:=System.Trunc(Self);
end;

class function TCurrencyHelper.TryParse(const S: string; out Value: Currency; const AFormatSettings: TFormatSettings): Boolean;
begin
  Result:=True;
  try
    Value:=StrToCurr(S, AFormatSettings);
  except
    on E: Exception do
      Result:=False;
  end;
end;

class function TCurrencyHelper.TryParse(const S: string; out Value: Currency): Boolean;
begin
  Result:=True;
  try
    Value:=StrToCurr(S);
  except
    on E: Exception do
      Result:=False;
  end;
end;

{ ---------------------------------------------------------------------
  TSingleHelper
  ---------------------------------------------------------------------}

{$MACRO ON}

{$define TFLOATHELPER:=TSingleHelper}
{$define FLOATTYPE:=Single}
{$define TFloatRec:=TSingleRec}
{$i System.SysUtils.HelperFloat.inc}
{$UNDEF TFloatRec}

{ ---------------------------------------------------------------------
  TDoubleHelper
  ---------------------------------------------------------------------}
{$define TFLOATHELPER:=TDoubleHelper}
{$define FLOATTYPE:=Double}
{$define TFloatRec:=TDoubleRec}
{$i System.SysUtils.HelperFloat.inc}
{$UNDEF TFloatRec}

{ ---------------------------------------------------------------------
  TExtendedHelper
  ---------------------------------------------------------------------}

{$ifdef FPC_HAS_TYPE_EXTENDED}
{$define TFLOATHELPER:=TExtendedHelper}
{$define FLOATTYPE:=Extended}
{$define TFloatRec:=TExtended80Rec}
{$i System.SysUtils.HelperFloat.inc}
{$UNDEF TFloatRec}
{$ENDIF FPC_HAS_TYPE_EXTENDED}

{ ---------------------------------------------------------------------
  RoundDecimal
  ---------------------------------------------------------------------}

{ the shortest digits rounded at ADecimals places by AMode; False when nothing is dropped }
function RoundDigits(var ADigits: ShortString; var ADecimalPoint: Integer; ANegative: Boolean;
  ADecimals: Integer; AMode: TDecimalRounding): Boolean;
var
  LKeep, I: Integer;
  LFirstDropped: AnsiChar;
  LMoreDropped, LUp, LOddLast: Boolean;
begin
  LKeep:=ADecimalPoint+ADecimals;
  if LKeep>=Length(ADigits) then
    Exit(False);
  Result:=True;
  if LKeep<0 then
    begin
    { below the first kept place: the dropped part starts with a zero and is not zero }
    LFirstDropped:='0';
    LMoreDropped:=True;
    ADigits:='';
    ADecimalPoint:=-ADecimals;
    LKeep:=0;
    end
  else
    begin
    LFirstDropped:=ADigits[LKeep+1];
    LMoreDropped:=Length(ADigits)>LKeep+1;
    SetLength(ADigits,LKeep);
    end;
  LOddLast:=(LKeep>0) and Odd(Ord(ADigits[LKeep]));
  case AMode of
    drHalfUp: LUp:=LFirstDropped>='5';
    drHalfDown: LUp:=(LFirstDropped>'5') or ((LFirstDropped='5') and LMoreDropped);
    drHalfEven: LUp:=(LFirstDropped>'5') or ((LFirstDropped='5') and (LMoreDropped or LOddLast));
    drUp: LUp:=True;
    drDown: LUp:=False;
    drCeiling: LUp:=not ANegative;
  else
    LUp:=ANegative;
  end;
  if LUp then
    begin
    I:=LKeep;
    while (I>0) and (ADigits[I]='9') do
      begin
      ADigits[I]:='0';
      Dec(I);
      end;
    if I>0 then
      Inc(ADigits[I])
    else
      begin
      ADigits:='1'+ADigits;
      Inc(ADecimalPoint);
      end;
    end;
end;

{ ADigits, at most 18 of them, as a whole number; the value is that * 10^(ADecimalPoint-Length(ADigits)) }
function DigitsWhole(const ADigits: ShortString): UInt64;
var
  I: Integer;
begin
  Result:=0;
  for I:=1 to Length(ADigits) do
    Result:=Result*10+UInt64(Ord(ADigits[I])-Ord('0'));
end;

const
  RoundPowersOfTen: array[0..22] of Double = (1E0, 1E1, 1E2, 1E3, 1E4, 1E5, 1E6, 1E7, 1E8, 1E9, 1E10, 1E11, 1E12,
    1E13, 1E14, 1E15, 1E16, 1E17, 1E18, 1E19, 1E20, 1E21, 1E22);

{ near a deciding place: round the shown digits themselves (apart, so the fast path carries no string temporary
  to finalize) }
function RoundDecimalDigits(const AValue: Double; ADecimals: Integer; AMode: TDecimalRounding;
  ANegative: Boolean): Double; noinline;
var
  LDigits: ShortString;
  LPoint: Integer;
begin
  AValue.ShortestDigits(AValue,LDigits,LPoint);
  if not RoundDigits(LDigits,LPoint,ANegative,ADecimals,AMode) then
    Exit(AValue);
  if LDigits='' then
    Exit(0);
  Result:=ScaledToDouble(DigitsWhole(LDigits),LPoint-Length(LDigits));
  if ANegative then
    Result:=-Result;
end;

function RoundDecimal(const AValue: Double; ADecimals: Integer; AMode: TDecimalRounding): Double;
var
  LScaled, LWhole, LFraction, LMargin, LRounded: Double;
  LNegative, LUp, LDirected: Boolean;
  LBits: UInt64;
begin
  LBits:=PUInt64(@AValue)^;
  if (LBits shl 1=0) or (LBits shr 52 and $7FF=$7FF) then
    Exit(AValue); { zeros, NaN, infinities }
  LNegative:=LBits shr 63<>0;
  { fast path: the value scaled to the kept place is a correctly rounded product; away from the places where
    one rounding could flip the decision (a half for the half modes, a whole for the directed ones) it decides
    as the decimal value does, and the kept integer divided by an exact power of ten is the correctly rounded
    result - the same number the text would read back as }
  if (ADecimals>=-22) and (ADecimals<=22) then
    begin
    if ADecimals>=0 then
      LScaled:=Abs(AValue)*RoundPowersOfTen[ADecimals]
    else
      LScaled:=Abs(AValue)/RoundPowersOfTen[-ADecimals];
    if LScaled>=4503599627370496.0 then
      Exit(AValue); { 2^52: no digit at or beyond the place }
    LWhole:=Trunc(LScaled); { below 2^52: exact, one instruction where Int is a call }
    LFraction:=LScaled-LWhole;
    LMargin:=LScaled*1E-15+1E-300;
    LDirected:=AMode in [drUp,drDown,drCeiling,drFloor];
    if (LFraction=0) or
       (LDirected and (LFraction>LMargin) and (LFraction<1-LMargin)) or
       (not LDirected and (Abs(LFraction-0.5)>LMargin)) then
      begin
      if LFraction=0 then
        LUp:=False
      else
        case AMode of
          drHalfUp, drHalfDown, drHalfEven: LUp:=LFraction>0.5;
          drUp: LUp:=True;
          drDown: LUp:=False;
          drCeiling: LUp:=not LNegative;
        else
          LUp:=LNegative;
        end;
      LRounded:=LWhole+Ord(LUp); { no branch: on mixed data it goes either way half the time }
      if ADecimals>=0 then
        Result:=LRounded/RoundPowersOfTen[ADecimals]
      else
        Result:=LRounded*RoundPowersOfTen[-ADecimals];
      if LNegative then
        Result:=-Result;
      Exit;
      end;
    end;
  Result:=RoundDecimalDigits(AValue,ADecimals,AMode,LNegative);
end;

{ Single always takes the digit path: its shown digits are shorter than the double the fast path would scale }
function RoundDecimal(const AValue: Single; ADecimals: Integer; AMode: TDecimalRounding): Single;
var
  LDigits: ShortString;
  LPoint: Integer;
begin
  if not AValue.ShortestDigits(AValue,LDigits,LPoint) then
    Exit(AValue);
  if (AValue=0) or not RoundDigits(LDigits,LPoint,AValue<0,ADecimals,AMode) then
    Exit(AValue);
  if LDigits='' then
    Exit(0);
  Result:=ScaledToSingle(DigitsWhole(LDigits),LPoint-Length(LDigits));
  if AValue<0 then
    Result:=-Result;
end;

{ ---------------------------------------------------------------------
  TByteHelper
  ---------------------------------------------------------------------}

{$define TORDINALHELPER:=TByteHelper}
{$define TORDINALTYPE:=Byte}
{$define TORDINALBITINDEX:=TByteBitIndex}
{$define TORDINALNIBBLEINDEX:=TByteNibbleIndex}
{$define TORDINALOVERLAY:=TByteOverlay}
{$define TORDINALTYPESIZE1}
{$i System.SysUtils.HelperOrdinal.inc}
{$undef TORDINALTYPESIZE1}

{ ---------------------------------------------------------------------
  TShortintHelper
  ---------------------------------------------------------------------}

{$define TORDINALHELPER:=TShortIntHelper}
{$define TORDINALTYPE:=ShortInt}
{$define TORDINALBITINDEX:=TShortIntBitIndex}
{$define TORDINALNIBBLEINDEX:=TShortIntNibbleIndex}
{$define TORDINALOVERLAY:=TShortIntOverlay}
{$define TORDINALTYPESIZE1}
{$i System.SysUtils.HelperOrdinal.inc}
{$undef TORDINALTYPESIZE1}

{ ---------------------------------------------------------------------
  TSmallintHelper
  ---------------------------------------------------------------------}

{$define TORDINALHELPER:=TSmallIntHelper}
{$define TORDINALTYPE:=SmallInt}
{$define TORDINALBITINDEX:=TSmallIntBitIndex}
{$define TORDINALNIBBLEINDEX:=TSmallIntNibbleIndex}
{$define TORDINALBYTEINDEX:=TWordByteIndex}
{$define TORDINALOVERLAY:=TWordOverlay}
{$define TORDINALTYPESIZE2}
{$i System.SysUtils.HelperOrdinal.inc}
{$undef TORDINALTYPESIZE2}

{ ---------------------------------------------------------------------
  TWordHelper
  ---------------------------------------------------------------------}

{$define TORDINALHELPER:=TWordHelper}
{$define TORDINALTYPE:=Word}
{$define TORDINALBITINDEX:=TWordBitIndex}
{$define TORDINALNIBBLEINDEX:=TWordNibbleIndex}
{$define TORDINALBYTEINDEX:=TWordByteIndex}
{$define TORDINALOVERLAY:=TWordOverlay}
{$define TORDINALTYPESIZE2}
{$i System.SysUtils.HelperOrdinal.inc}
{$undef TORDINALTYPESIZE2}

{ ---------------------------------------------------------------------
  TCardinalHelper
  ---------------------------------------------------------------------}

{$define TORDINALHELPER:=TCardinalHelper}
{$define TORDINALTYPE:=Cardinal}
{$define TORDINALBITINDEX:=TCardinalBitIndex}
{$define TORDINALNIBBLEINDEX:=TCardinalNibbleIndex}
{$define TORDINALBYTEINDEX:=TCardinalByteIndex}
{$define TORDINALWORDINDEX:=TCardinalWordIndex}
{$define TORDINALOVERLAY:=TDwordOverlay}
{$define TORDINALTYPESIZE4}
{$i System.SysUtils.HelperOrdinal.inc}
{$undef TORDINALTYPESIZE4}

{ ---------------------------------------------------------------------
  TIntegerHelper
  ---------------------------------------------------------------------}

{$define TORDINALHELPER:=TIntegerHelper}
{$define TORDINALTYPE:=Integer}
{$define TORDINALBITINDEX:=TIntegerBitIndex}
{$define TORDINALNIBBLEINDEX:=TIntegerNibbleIndex}
{$define TORDINALBYTEINDEX:=TIntegerByteIndex}
{$define TORDINALWORDINDEX:=TIntegerWordIndex}
{$if sizeof(Integer)=2}
  {$define TORDINALOVERLAY:=TWordOverlay}
  {$define TORDINALTYPESIZE2}
{$elseif sizeof(Integer)=4}
  {$define TORDINALOVERLAY:=TDwordOverlay}
  {$define TORDINALTYPESIZE4}
{$else}
  {$fatal Unsupported Integer type size}
{$endif}
{$i System.SysUtils.HelperOrdinal.inc}
{$undef TORDINALTYPESIZE2}
{$undef TORDINALTYPESIZE4}

{ ---------------------------------------------------------------------
  TLongIntHelper
  ---------------------------------------------------------------------}

{$define TORDINALHELPER:=TLongIntHelper}
{$define TORDINALTYPE:=LongInt}
{$define TORDINALBITINDEX:=TLongIntBitIndex}
{$define TORDINALNIBBLEINDEX:=TLongIntNibbleIndex}
{$define TORDINALBYTEINDEX:=TLongIntByteIndex}
{$define TORDINALWORDINDEX:=TLongIntWordIndex}
{$define TORDINALOVERLAY:=TDwordOverlay}
{$define TORDINALTYPESIZE4}
{$i System.SysUtils.HelperOrdinal.inc}
{$undef TORDINALTYPESIZE4}

{ ---------------------------------------------------------------------
  TInt64Helper
  ---------------------------------------------------------------------}

{$define TORDINALHELPER:=TInt64Helper}
{$define TORDINALTYPE:=Int64}
{$define TORDINALBITINDEX:=TInt64BitIndex}
{$define TORDINALNIBBLEINDEX:=TInt64NibbleIndex}
{$define TORDINALBYTEINDEX:=TInt64ByteIndex}
{$define TORDINALWORDINDEX:=TInt64WordIndex}
{$define TORDINALDWORDINDEX:=TInt64DWordIndex}
{$define TORDINALOVERLAY:=TQwordOverlay}
{$define TORDINALTYPESIZE8}
{$i System.SysUtils.HelperOrdinal.inc}
{$undef TORDINALTYPESIZE8}

{ ---------------------------------------------------------------------
  TQWordHelper
  ---------------------------------------------------------------------}

{$define TORDINALHELPER:=TQWordHelper}
{$define TORDINALTYPE:=QWord}
{$define TORDINALBITINDEX:=TQwordBitIndex}
{$define TORDINALNIBBLEINDEX:=TQwordNibbleIndex}
{$define TORDINALBYTEINDEX:=TQwordByteIndex}
{$define TORDINALWORDINDEX:=TQWordWordIndex}
{$define TORDINALDWORDINDEX:=TQWordDWordIndex}
{$define TORDINALOVERLAY:=TQwordOverlay}
{$define TORDINALTYPESIZE8}
{$i System.SysUtils.HelperOrdinal.inc}
{$undef TORDINALTYPESIZE8}

{ ---------------------------------------------------------------------
  TNativeIntHelper
  ---------------------------------------------------------------------}

{$define TORDINALHELPER:=TNativeIntHelper}
{$define TORDINALTYPE:=NativeInt}
{$define TORDINALBITINDEX:=TNativeIntBitIndex}
{$if sizeof(NativeInt)=2}
  {$define TORDINALNIBBLEINDEX:=TSmallIntNibbleIndex}
  {$define TORDINALBYTEINDEX:=TSmallIntByteIndex}
  {$define TORDINALOVERLAY:=TSmallIntOverlay}
  {$define TORDINALTYPESIZE2}
{$elseif sizeof(NativeInt)=4}
  {$define TORDINALNIBBLEINDEX:=TLongIntNibbleIndex}
  {$define TORDINALBYTEINDEX:=TLongIntByteIndex}
  {$define TORDINALWORDINDEX:=TLongIntWordIndex}
  {$define TORDINALOVERLAY:=TLongIntOverlay}
  {$define TORDINALTYPESIZE4}
{$elseif sizeof(NativeInt)=8}
  {$define TORDINALNIBBLEINDEX:=TInt64NibbleIndex}
  {$define TORDINALBYTEINDEX:=TInt64ByteIndex}
  {$define TORDINALWORDINDEX:=TInt64WordIndex}
  {$define TORDINALDWORDINDEX:=TInt64DWordIndex}
  {$define TORDINALOVERLAY:=TInt64Overlay}
  {$define TORDINALTYPESIZE8}
{$else}
  {$fatal Unsupported NativeInt type size}
{$endif}
{$i System.SysUtils.HelperOrdinal.inc}
{$undef TORDINALTYPESIZE2}
{$undef TORDINALTYPESIZE4}
{$undef TORDINALTYPESIZE8}

{ ---------------------------------------------------------------------
  TNativeUIntHelper
  ---------------------------------------------------------------------}

{$define TORDINALHELPER:=TNativeUIntHelper}
{$define TORDINALTYPE:=NativeUInt}
{$define TORDINALBITINDEX:=TNativeUIntBitIndex}
{$if sizeof(NativeUInt)=2}
  {$define TORDINALNIBBLEINDEX:=TWordNibbleIndex}
  {$define TORDINALBYTEINDEX:=TWordByteIndex}
  {$define TORDINALOVERLAY:=TWordOverlay}
  {$define TORDINALTYPESIZE2}
{$elseif sizeof(NativeUInt)=4}
  {$define TORDINALNIBBLEINDEX:=TDwordNibbleIndex}
  {$define TORDINALBYTEINDEX:=TDwordByteIndex}
  {$define TORDINALWORDINDEX:=TDwordWordIndex}
  {$define TORDINALOVERLAY:=TDwordOverlay}
  {$define TORDINALTYPESIZE4}
{$elseif sizeof(NativeUInt)=8}
  {$define TORDINALNIBBLEINDEX:=TQwordNibbleIndex}
  {$define TORDINALBYTEINDEX:=TQwordByteIndex}
  {$define TORDINALWORDINDEX:=TQwordWordIndex}
  {$define TORDINALDWORDINDEX:=TQwordDWordIndex}
  {$define TORDINALOVERLAY:=TQwordOverlay}
  {$define TORDINALTYPESIZE8}
{$else}
  {$fatal Unsupported NativeUInt type size}
{$endif}
{$i System.SysUtils.HelperOrdinal.inc}
{$undef TORDINALTYPESIZE2}
{$undef TORDINALTYPESIZE4}
{$undef TORDINALTYPESIZE8}

{ ---------------------------------------------------------------------
  TBooleanHelper
  ---------------------------------------------------------------------}

{$define TBOOLHELPER:=TBooleanHelper}
{$define TBOOLTYPE:=Boolean}
{$i System.SysUtils.HelperBoolean.inc}

{ ---------------------------------------------------------------------
  TBoolean8Helper
  ---------------------------------------------------------------------}

{$define TBOOLHELPER:=TBoolean8Helper}
{$define TBOOLTYPE:=Boolean8}
{$i System.SysUtils.HelperBoolean.inc}

{ ---------------------------------------------------------------------
  TBoolean16Helper
  ---------------------------------------------------------------------}

{$define TBOOLHELPER:=TBoolean16Helper}
{$define TBOOLTYPE:=Boolean16}
{$i System.SysUtils.HelperBoolean.inc}

{ ---------------------------------------------------------------------
  TBoolean32Helper
  ---------------------------------------------------------------------}

{$define TBOOLHELPER:=TBoolean32Helper}
{$define TBOOLTYPE:=Boolean32}
{$i System.SysUtils.HelperBoolean.inc}

{ ---------------------------------------------------------------------
  TBoolean64Helper
  ---------------------------------------------------------------------}

{$define TBOOLHELPER:=TBoolean64Helper}
{$define TBOOLTYPE:=Boolean64}
{$i System.SysUtils.HelperBoolean.inc}

{ ---------------------------------------------------------------------
  TByteBoolHelper
  ---------------------------------------------------------------------}

{$define TBOOLHELPER:=TByteBoolHelper}
{$define TBOOLTYPE:=ByteBool}
{$i System.SysUtils.HelperBoolean.inc}

{ ---------------------------------------------------------------------
  TWordBoolHelper
  ---------------------------------------------------------------------}

{$define TBOOLHELPER:=TWordBoolHelper}
{$define TBOOLTYPE:=WordBool}
{$i System.SysUtils.HelperBoolean.inc}

{ ---------------------------------------------------------------------
  TLongBoolHelper
  ---------------------------------------------------------------------}


{$define TBOOLHELPER:=TLongBoolHelper}
{$define TBOOLTYPE:=LongBool}
{$i System.SysUtils.HelperBoolean.inc}

{ ---------------------------------------------------------------------
  TQWordBoolHelper
  ---------------------------------------------------------------------}

{$define TBOOLHELPER:=TQWordBoolHelper}
{$define TBOOLTYPE:=QWordBool}
{$i System.SysUtils.HelperBoolean.inc}

{$IFDEF FPC_HAS_FEATURE_UNICODESTRINGS}
  { strange Delphi thing }
  
constructor TMarshaller.TState.Create;
begin
  inherited Create;
  DeferHead.Alloc := sizeof(TDeferQueueNode.StaticStore);
  DeferTail := @DeferHead;
end;

destructor TMarshaller.TState.Destroy;
begin
  Flush;
  inherited Destroy;
end;

procedure TMarshaller.TState.Flush;
begin
  try
    FlushQueue;
  finally
    ClearQueue;
  end;
end;

procedure TMarshaller.TState.FlushQueue;
var
  Qn: PDeferQueueNode;
  D: PDeferBase;
  Pos: SizeInt;
begin
  Qn := @DeferHead;
  repeat
    Pos := 0;
    while Pos < Qn^.Used do
    begin
      Pointer(D) := Pointer(PByte(Qn^.Mem)) + Pos;
      Pos := Pos + SizeOf(D^); { This is runtime SizeOf of the actual instance that accesses VMT. }
      D^.Done;
    end;
    Qn := Qn^.Next;
  until not Assigned(Qn);
end;

procedure TMarshaller.TState.ClearQueue;
var
  Qn, Nx: PDeferQueueNode;
begin
  Qn := DeferHead.Next;
  DeferHead.Next := nil;
  DeferHead.Used := 0;
  while Assigned(Qn) do
  begin
    Nx := Qn^.Next;
    System.FreeMem(Qn);
    Qn := Nx;
  end;
end;

procedure TMarshaller.TState.NotePointerChanged(OldPtr, NewPtr: TPtrWrapper);
var
  Qn: PDeferQueueNode;
  D: PDeferBase;
  Pos: SizeInt;
begin
  Qn := @DeferHead;
  repeat
    Pos := 0;
    while Pos < Qn^.Used do
    begin
      Pointer(D) := Pointer(PByte(Qn^.Mem)) + Pos;
      Pos := Pos + SizeOf(D^); { This is runtime SizeOf of the actual instance that accesses VMT. }
      D^.NotePointerChanged(OldPtr, NewPtr);
    end;
    Qn := Qn^.Next;
  until not Assigned(Qn);
end;

constructor TMarshaller.TDeferBase.Init;
begin
end;

procedure TMarshaller.TDeferBase.NotePointerChanged(OldPtr, NewPtr: TPtrWrapper);
begin
end;

destructor TMarshaller.TDeferFreeMem.Done;
begin
  TMarshal.FreeMem(P);
  P := TPtrWrapper.NilValue;
end;

procedure TMarshaller.TDeferFreeMem.NotePointerChanged(OldPtr, NewPtr: TPtrWrapper);
begin
  if P = OldPtr then
    P := NewPtr;
end;

class procedure TMarshaller.TAddressableUnfixArraySpecialization SYSUTILS_GENERIC_PARAMS_T.UnfixArray(ArrPtr: TPtrWrapper);
begin
  TMarshal.SYSUTILS_SPECIALIZE UnfixArray<T>(ArrPtr);
end;

destructor TMarshaller.TDeferUnfix.Done;
begin
  if Assigned(P.Value) then
    Unfix(P);
  P := TPtrWrapper.NilValue;
end;

destructor TMarshaller.TDeferMoveToSBAndFree.Done;
begin
  try
    if Assigned(SB) then
    begin
      SB.Clear;
      SB.Append(TMarshal.ReadStringAsUnicodeUpTo(Src, MaxLen));
    end;
  finally
    TMarshal.FreeMem(Src);
    Src := TPtrWrapper.NilValue;
  end;
end;

function TMarshaller.PushDefer(InstanceSize: SizeInt): PDeferBase;
var
  Qn: PDeferQueueNode;
  Alloc: SizeInt;
begin
  { Careful: FState starts uninitialized, Assigned(FStateLife) must be used rather than Assigned(FState). }
  if not Assigned(FStateLife) then
  begin
    FState := TState.Create;
    FStateLife := FState;
  end;
  Qn := FState.DeferTail;
  if InstanceSize <= Qn^.Alloc - Qn^.Used then
  begin
    { Enough space. }
    Result := Pointer(PByte(Qn^.Mem)) + Qn^.Used;
    Qn^.Used := Qn^.Used + InstanceSize;
  end else
  begin
    { Not enough space; allocate new node. }
    Alloc := InstanceSize + Qn^.Alloc + SizeInt(SizeUint(Qn^.Alloc) div 2);
    Qn := GetMem(SizeOf(TDeferQueueNode) - SizeOf(TDeferQueueNode.StaticStore) + Alloc);
    Qn^.Used := InstanceSize;
    Qn^.Alloc := Alloc;
    Qn^.Next := nil;
    FState.DeferTail^.Next := Qn;
    FState.DeferTail := Qn;
    Result := Pointer(PByte(Qn^.Mem));
  end;
end;

procedure TMarshaller.Flush;
begin
  if Assigned(FStateLife) then
    FState.Flush;
end;

function TMarshaller.AllocMem(Size: SizeInt): TPtrWrapper;
var
  D: PDeferFreeMem;
begin
  Pointer(D) := PushDefer(SizeOf(TDeferFreeMem));
  D^.Init;
  Result := TMarshal.AllocMem(Size);
  D^.P := Result;
end;

function TMarshaller.ReallocMem(OldPtr: TPtrWrapper; NewSize: NativeInt): TPtrWrapper;
begin
  if not Assigned(OldPtr.Value) then
    Exit(AllocMem(NewSize));
  Result := TMarshal.ReallocMem(OldPtr, NewSize);
  if (Result <> OldPtr) and Assigned(FStateLife) then
    FState.NotePointerChanged(OldPtr, Result);
end;

function TMarshaller.AllocStringAsAnsi(const Str: UnicodeString): TPtrWrapper;
begin
  Result := AllocStringAsAnsi(PUnicodeChar(Pointer(Str)), Length(Str), DefaultSystemCodePage);
end;

function TMarshaller.AllocStringAsAnsi(const Str: UnicodeString; CodePage: Word): TPtrWrapper;
begin
  Result := AllocStringAsAnsi(PUnicodeChar(Pointer(Str)), Length(Str), CodePage);
end;

function TMarshaller.AllocStringAsUnicode(const Str: UnicodeString): TPtrWrapper;
var
  D: PDeferFreeMem;
begin
  Pointer(D) := PushDefer(SizeOf(TDeferFreeMem));
  D^.Init;
  Result := TMarshal.AllocStringAsUnicode(Str);
  D^.P := Result;
end;

function TMarshaller.AllocStringAsUtf8(const Str: UnicodeString): TPtrWrapper;
begin
  Result := AllocStringAsAnsi(Str, CP_UTF8);
end;

function TMarshaller.AsAnsi(const S: UnicodeString): TPtrWrapper;
begin
  Result := AllocStringAsAnsi(PUnicodeChar(Pointer(S)), Length(S), DefaultSystemCodePage);
end;

function TMarshaller.AsAnsi(S: PUnicodeChar): TPtrWrapper;
begin
  Result := AllocStringAsAnsi(S, Length(S), DefaultSystemCodePage);
end;

function TMarshaller.AsAnsi(const S: UnicodeString; CodePage: Word): TPtrWrapper;
begin
  Result := AllocStringAsAnsi(PUnicodeChar(Pointer(S)), Length(S), CodePage);
end;

function TMarshaller.AsAnsi(S: PUnicodeChar; CodePage: Word): TPtrWrapper;
begin
  Result := AllocStringAsAnsi(S, Length(S), CodePage);
end;

function TMarshaller.AsUtf8(const S: UnicodeString): TPtrWrapper;
begin
  Result := AllocStringAsAnsi(PUnicodeChar(Pointer(S)), Length(S), CP_UTF8);
end;

function TMarshaller.AsUtf8(S: PUnicodeChar): TPtrWrapper;
begin
  Result := AllocStringAsAnsi(S, Length(S), CP_UTF8);
end;

function TMarshaller.AllocStringAsAnsi(S: PUnicodeChar; Len: SizeInt; CodePage: Word): TPtrWrapper;
var
  D: PDeferFreeMem;
begin
  Pointer(D) := PushDefer(SizeOf(TDeferFreeMem));
  D^.Init;
  Result := TMarshal.AllocStringAsAnsi(S, Len, CodePage);
  D^.P := Result;
end;

function TMarshaller.AsRaw(const B: TBytes): TPtrWrapper;
begin
  Result := SYSUTILS_SPECIALIZE FixArray<Byte>(B);
end;

SYSUTILS_GENERIC function TMarshaller.FixArray<T>(const Arr: SYSUTILS_SPECIALIZE TArray<T>): TPtrWrapper;
type
  TUnfixArraySpecialization = SYSUTILS_SPECIALIZE TAddressableUnfixArraySpecialization<T>;
var
  D: PDeferUnfix;
begin
  Pointer(D) := PushDefer(SizeOf(TDeferUnfix));
  D^.Init;
  Result := TMarshal.SYSUTILS_SPECIALIZE FixArray<T>(Arr);
  D^.Unfix := @TUnfixArraySpecialization.UnfixArray;
  D^.P := Result;
end;

function TMarshaller.FixString(var Str: UnicodeString): TPtrWrapper;
var
  D: PDeferUnfix;
begin
  Pointer(D) := PushDefer(SizeOf(TDeferUnfix));
  D^.Init;
  Result := TMarshal.FixString(Str);
  D^.Unfix := @TMarshal.UnfixString;
  D^.P := Result;
end;

function TMarshaller.UnsafeFixString(const Str: UnicodeString): TPtrWrapper;
var
  D: PDeferUnfix;
begin
  Pointer(D) := PushDefer(SizeOf(TDeferUnfix));
  D^.Init;
  Result := TMarshal.UnsafeFixString(Str);
  D^.Unfix := @TMarshal.UnfixString;
  D^.P := Result;
end;

function TMarshaller.InString(SB: TUnicodeStringBuilder; MaxLen: SizeInt): TPtrWrapper;
var
  D: PDeferMoveToSBAndFree;
begin
  Pointer(D) := PushDefer(SizeOf(TDeferMoveToSBAndFree));
  D^.Init;
  Result := TMarshal.AllocMem((MaxLen + 1) * SizeOf(UnicodeChar));
  D^.Src := Result;
  D^.SB := SB;
  D^.MaxLen := MaxLen;
end;

function TMarshaller.OutString(const S: UnicodeString): TPtrWrapper;
var
  TS: UnicodeString;
begin
  TS := S;
  Result := FixString(TS);
end;

function TMarshaller.InOutString(SB: TUnicodeStringBuilder; MaxLen: SizeInt): TPtrWrapper;
var
  D: PDeferMoveToSBAndFree;
  NCopy: SizeInt;
begin
  Pointer(D) := PushDefer(SizeOf(TDeferMoveToSBAndFree));
  D^.Init;
  Result := TMarshal.AllocMem((MaxLen + 1) * SizeOf(UnicodeChar));
  D^.Src := Result;
  NCopy := SB.Length;
  if MaxLen < NCopy then
    NCopy := MaxLen;
  TMarshal.WriteStringAsUnicode(Result, SB.ToString(0, NCopy), NCopy);
  D^.SB := SB;
  D^.MaxLen := MaxLen;
end;
{$ENDIF}

  {$ifndef OS_FILEISREADONLY}
  Function FileIsReadOnly(const FileName: RawByteString): Boolean;
  begin
    Result := (FileGetAttr(FileName) and faReadOnly) <> 0;
  end;


  Function FileIsReadOnly(const FileName: UnicodeString): Boolean;
  begin
    Result := (FileGetAttr(FileName) and faReadOnly) <> 0;
  end;
  {$endif OS_FILEISREADONLY}


  {$ifndef OS_FILESETDATEBYNAME}
  Function FileSetDate (Const FileName : RawByteString;Age : Int64) : Longint;
  Var
    fd : THandle;
  begin
    { at least windows requires fmOpenWrite here }
    fd:=FileOpen(FileName,fmOpenWrite);
    If (Fd<>feInvalidHandle) then
      try
        Result:=FileSetDate(fd,Age);
      finally
        FileClose(fd);
      end
    else
  {$ifdef HAS_OSERROR}
      Result:=GetLastOSError;
  {$else}
      Result:=-1;
  {$endif}
  end;


  Function FileSetDate (Const FileName : UnicodeString;Age : Int64) : Longint;
  Var
    fd : THandle;
  begin
    { at least windows requires fmOpenWrite here }
    fd:=FileOpen(FileName,fmOpenWrite);
    If (Fd<>feInvalidHandle) then
      try
        Result:=FileSetDate(fd,Age);
      finally
        FileClose(fd);
      end
    else
  {$ifdef HAS_OSERROR}
      Result:=GetLastOSError;
  {$else}
      Result:=-1;
  {$endif}
  end;
  {$endif}

  { Read String Handling functions implementation }
  
{
    *********************************************************************
    Copyright (C) 1997, 1998 Gertjan Schouten

    See the file COPYING.FPC, included in this distribution,
    for details about the copyright.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

 **********************************************************************

    System Utilities For Free Pascal
}

{   NewStr creates a new PString and assigns S to it
    if length(s) = 0 NewStr returns Nil   }

function NewStr(const S: string): PString;
begin
  if (S='') then
   Result:=nil
  else
   begin
     new(result);
     if (Result<>nil) then
       Result^:=s;
   end;
end;

{$ifdef dummy}
{ declaring this breaks delphi compatibility and e.g. tw3721.pp }
FUNCTION NewStr (Const S: ShortString): PShortString;
VAR P: PShortString;
BEGIN
   If (S = '') Then
     P := Nil
    Else
     Begin               { Return nil }
     GetMem(P, Length(S) + 1);                        { Allocate memory }
     If (P<>Nil) Then P^ := S;                        { Hold string }
     End;
   NewStr := P;                                       { Return result }
END;
{$endif dummy}

{   DisposeStr frees the memory occupied by S   }

procedure DisposeStr(S: PString);
begin
  if S <> Nil then
   begin
     dispose(s);
     S:=nil;
   end;
end;

PROCEDURE DisposeStr (S: PShortString);
BEGIN
   If (S <> Nil) Then FreeMem(S, Length(S^) + 1);     { Release memory }
END;


{   AssignStr assigns S to P^   }

procedure AssignStr(var P: PString; const S: string);
begin
  P^ := s;
end ;

{   AppendStr appends S to Dest   }

procedure AppendStr(var Dest: String; const S: string);
begin
Dest := Dest + S;
end ;

function IsLeadChar(C: AnsiChar): Boolean; inline;

begin
  Result:=C in LeadBytes;
end;

function IsLeadChar(B: Byte): Boolean; inline;


begin
  Result:=AnsiChar(B) in LeadBytes;
end;

Function InternalChangeCase(Const S : AnsiString; const Chars: TSysCharSet; const Adjustment: Longint): AnsiString;
  var
    i : Integer;
    P : PAnsiChar;
    Unique : Boolean;
  begin
    Result := S;
    if Result='' then
      exit;
    Unique:=false;
    P:=PAnsiChar(Result);
    for i:=1 to Length(Result) do
      begin
        if CharInSet(P^,Chars) then
          begin
            if not Unique then
              begin
                UniqueString(Result);
                p:=@Result[i];
                Unique:=true;
              end;
            P^:=AnsiChar(Ord(P^)+Adjustment);
          end;
        Inc(P);
      end;
  end;


{   UpperCase returns a copy of S where all lowercase characters ( from a to z )
    have been converted to uppercase   }
Function UpperCase(Const S : AnsiString) : AnsiString;
  begin
    Result:=InternalChangeCase(S,['a'..'z'],-32);
  end;


function UpperCase(const s: ansistring; LocaleOptions: TLocaleOptions): ansistring; overload;{$ifdef SYSUTILSINLINE}inline;{$endif}
  begin
    case LocaleOptions of
      loInvariantLocale: Result:=UpperCase(s);
      loUserLocale: Result:=AnsiUpperCase(s);
    end;
  end;

{   LowerCase returns a copy of S where all uppercase characters ( from A to Z )
    have been converted to lowercase  }
Function Lowercase(Const S : AnsiString) : AnsiString;
  begin
    Result:=InternalChangeCase(S,['A'..'Z'],32);
  end;


function LowerCase(const s: ansistring; LocaleOptions: TLocaleOptions): ansistring; overload;{$ifdef SYSUTILSINLINE}inline;{$endif}
  begin
    case LocaleOptions of
      loInvariantLocale: Result:=LowerCase(s);
      loUserLocale: Result:=AnsiLowerCase(s);
    end;
  end;


function LowerCase(const V: variant): string; overload;{$ifdef SYSUTILSINLINE}inline;{$endif}
  begin
    result:=LowerCase(widestring(V));
  {ELSE}
    result:=LowerCase(ansistring(V));
  end;


{   CompareStr compares S1 and S2, the result is the based on
    subtraction of the ascii values of the characters in S1 and S2
    case     result
    S1 < S2  < 0
    S1 > S2  > 0
    S1 = S2  = 0     }

{$IF SIZEOF(SIZEINT)>SIZEOF(INTEGER)}
Function DoCapSizeInt(SI : SizeInt) : Integer; inline;

begin
  if (SI<0) then
    result:=-1
  else if (SI>0) then
    result:=1
  else
    result:=0;
end;
{$DEFINE CAPSIZEINT:=DoCapSizeInt}
{$ELSE}
{$DEFINE CAPSIZEINT:=}
{$ENDIF}

function CompareStr(const S1, S2: string): Integer;
begin
  Result:=CAPSIZEINT(UnicodeCompareStr(S1,S2));
end;

function CompareStr(const S1, S2: string; LocaleOptions: TLocaleOptions): Integer; overload;{$ifdef SYSUTILSINLINE}inline;{$endif}
begin
  case LocaleOptions of
    loInvariantLocale: Result:=CompareStr(S1,S2);
    loUserLocale: Result:=AnsiCompareStr(S1,S2);
  end;
end;

{   CompareMemRange returns the result of comparison of Length bytes at P1 and P2
    case       result
    P1 < P2    < 0
    P1 > P2    > 0
    P1 = P2    = 0    }

function CompareMemRange(P1, P2: Pointer; Length: PtrUInt): integer;{$ifdef SYSUTILSINLINE}inline;{$endif}
begin
  If P1=P2 then
    Result:=0
  else
    Result:=CompareByte(P1^,P2^,Length);
end;

function CompareMem(P1, P2: Pointer; Length: PtrUInt): Boolean;{$ifdef SYSUTILSINLINE}inline;{$endif}
begin
  if P1=P2 then
    Result:=True
  else
    Result:=CompareByte(P1^,P2^,Length)=0;
end;


{   CompareText compares S1 and S2, the result is the based on
    subtraction of the ascii values of characters in S1 and S2
    comparison is case-insensitive
    case     result
    S1 < S2  < 0
    S1 > S2  > 0
    S1 = S2  = 0     }

{$push}{$asmmode intel}
function CompareText(const S1, S2: string): Integer; overload; assembler; nostackframe; {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
asm
  cmp rcx,rdx
  je @@TextSame
  xor r8d,r8d
  xor r9d,r9d
  test rcx,rcx
  jz @@TextLengthB
  mov r8,[rcx-8]
@@TextLengthB:
  test rdx,rdx
  jz @@TextMin
  mov r9,[rdx-8]
@@TextMin:
  xor r11d,r11d
  cmp r8,r9
  je @@TextCount
  jb @@TextLess
  mov r8,r9
  mov r11d,1
  jmp @@TextCount
@@TextLess:
  mov r11d,-1
@@TextCount:
  test r8,r8
  jz @@TextLengthResult
  cmp r8,8
  jb @@TextPairCount
  movdqu xmm4,[rip+@@TextLower]
  movdqu xmm5,[rip+@@TextUpper]
@@TextVector:
  movdqu xmm0,[rcx]
  movdqu xmm1,[rdx]
  movdqa xmm2,xmm0
  pcmpeqw xmm2,xmm1
  pmovmskb eax,xmm2
  cmp eax,65535
  je @@TextAdvanceVector
  { Signed word comparisons leave every non-ASCII UTF16 code unit unchanged. }
  movdqa xmm2,xmm0
  pcmpgtw xmm2,xmm4
  movdqa xmm3,xmm5
  pcmpgtw xmm3,xmm0
  pand xmm2,xmm3
  psrlw xmm2,15
  psllw xmm2,5
  pxor xmm0,xmm2
  movdqa xmm2,xmm1
  pcmpgtw xmm2,xmm4
  movdqa xmm3,xmm5
  pcmpgtw xmm3,xmm1
  pand xmm2,xmm3
  psrlw xmm2,15
  psllw xmm2,5
  pxor xmm1,xmm2
  pcmpeqw xmm0,xmm1
  pmovmskb eax,xmm0
  cmp eax,65535
  je @@TextAdvanceVector
  not eax
  and eax,65535
  bsf eax,eax
  shr eax,1
  movzx r10d,word ptr [rcx+rax*2]
  movzx r9d,word ptr [rdx+rax*2]
  mov eax,r10d
  jmp @@TextDifference
@@TextAdvanceVector:
  add rcx,16
  add rdx,16
  sub r8,8
  cmp r8,8
  jae @@TextVector
  test r8,r8
  jz @@TextLengthResult
@@TextPairCount:
  cmp r8,2
  jb @@TextScalar
@@TextPair:
  mov eax,dword ptr [rcx]
  mov r9d,dword ptr [rdx]
  cmp eax,r9d
  jne @@TextPairDifference
  add rcx,4
  add rdx,4
  sub r8,2
  cmp r8,2
  jae @@TextPair
  test r8,r8
  jz @@TextLengthResult
@@TextScalar:
  movzx eax,word ptr [rcx]
  movzx r9d,word ptr [rdx]
  cmp eax,r9d
  je @@TextAdvanceScalar
@@TextDifference:
  lea r10d,[eax-97]
  cmp r10d,25
  ja @@TextFirstReady
  sub eax,32
@@TextFirstReady:
  lea r10d,[r9d-97]
  cmp r10d,25
  ja @@TextSecondReady
  sub r9d,32
@@TextSecondReady:
  sub eax,r9d
  jnz @@TextReturn
@@TextAdvanceScalar:
  add rcx,2
  add rdx,2
  dec r8
  jnz @@TextScalar
@@TextLengthResult:
  mov eax,r11d
@@TextReturn:
  ret
@@TextSame:
  xor eax,eax
  ret
@@TextPairDifference:
  movzx eax,ax
  movzx r9d,r9w
  cmp eax,r9d
  je @@TextAdvanceScalar
  jmp @@TextDifference
  align 32
@@TextLower:
  dq $0060006000600060,$0060006000600060
@@TextUpper:
  dq $007B007B007B007B,$007B007B007B007B
end;
{$pop}


function CompareText(const S1, S2: string; LocaleOptions: TLocaleOptions): Integer; overload;{$ifdef SYSUTILSINLINE}inline;{$endif}

begin
  case LocaleOptions of
    loInvariantLocale: Result:=CompareText(S1,S2);
    loUserLocale: Result:=AnsiCompareText(S1,S2);
  end;
end;

{$push}{$asmmode intel}
{ The inline caller checks equal lengths and identity. This equality-only
  leaf receives the count once and needs no string headers or ordering. }
function SameTextContents(A, B: Pointer; Count: SizeInt): Boolean; assembler; nostackframe; {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
asm
  test r8,r8
  jz @@SameTrue
  cmp r8,8
  jb @@SamePairCount
  { Ordinary early mismatches need only the first UTF16 code unit. }
  movzx eax,word ptr [rcx]
  movzx r9d,word ptr [rdx]
  xor r9d,eax
  jz @@SameVectorPrepare
  cmp r9d,32
  jne @@SameFalse
  or eax,32
  sub eax,97
  cmp eax,25
  ja @@SameFalse
@@SameVectorPrepare:
  movdqu xmm4,[rip+@@SameLower]
  movdqu xmm5,[rip+@@SameUpper]
@@SameVector:
  movdqu xmm0,[rcx]
  movdqu xmm1,[rdx]
  movdqa xmm2,xmm0
  pcmpeqw xmm2,xmm1
  pmovmskb eax,xmm2
  cmp eax,65535
  je @@SameAdvanceVector
  movdqa xmm2,xmm0
  pcmpgtw xmm2,xmm4
  movdqa xmm3,xmm5
  pcmpgtw xmm3,xmm0
  pand xmm2,xmm3
  psrlw xmm2,15
  psllw xmm2,5
  pxor xmm0,xmm2
  movdqa xmm2,xmm1
  pcmpgtw xmm2,xmm4
  movdqa xmm3,xmm5
  pcmpgtw xmm3,xmm1
  pand xmm2,xmm3
  psrlw xmm2,15
  psllw xmm2,5
  pxor xmm1,xmm2
  pcmpeqw xmm0,xmm1
  pmovmskb eax,xmm0
  cmp eax,65535
  jne @@SameFalse
@@SameAdvanceVector:
  add rcx,16
  add rdx,16
  sub r8,8
  cmp r8,8
  jae @@SameVector
  test r8,r8
  jz @@SameTrue
@@SamePairCount:
  cmp r8,2
  jb @@SameTail
@@SamePair:
  mov eax,dword ptr [rcx]
  mov r9d,dword ptr [rdx]
  cmp eax,r9d
  je @@SameAdvancePair
  xor r9d,eax
  test r9w,r9w
  jz @@SameHigh
  cmp r9w,32
  jne @@SameFalse
  movzx r10d,ax
  or r10d,32
  sub r10d,97
  cmp r10d,25
  ja @@SameFalse
@@SameHigh:
  shr r9d,16
  jz @@SameAdvancePair
  cmp r9d,32
  jne @@SameFalse
  shr eax,16
  or eax,32
  sub eax,97
  cmp eax,25
  ja @@SameFalse
@@SameAdvancePair:
  add rcx,4
  add rdx,4
  sub r8,2
  cmp r8,2
  jae @@SamePair
  test r8,r8
  jz @@SameTrue
@@SameTail:
  movzx eax,word ptr [rcx]
  movzx r9d,word ptr [rdx]
  xor r9d,eax
  jz @@SameTrue
  cmp r9d,32
  jne @@SameFalse
  or eax,32
  sub eax,97
  cmp eax,25
  ja @@SameFalse
@@SameTrue:
  mov eax,1
  ret
@@SameFalse:
  xor eax,eax
  ret
  align 32
@@SameLower:
  dq $0060006000600060,$0060006000600060
@@SameUpper:
  dq $007B007B007B007B,$007B007B007B007B
end;
{$pop}

function SameText(const s1,s2:String):Boolean; overload;{$ifdef SYSUTILSINLINE}inline;{$endif}
var Count: SizeInt;
begin
  Count:=Length(s1);
  Result:=(Count=Length(s2)) and ((Pointer(s1)=Pointer(s2)) or
    SameTextContents(Pointer(s1),Pointer(s2),Count));
end;

function SameText(const s1,s2:String; LocaleOptions: TLocaleOptions):Boolean; overload;{$ifdef SYSUTILSINLINE}inline;{$endif}

begin
  case LocaleOptions of
    loInvariantLocale: Result:=SameText(S1,S2);
    loUserLocale: Result:=AnsiSameText(S1,S2);
  end;
end;

function SameStr(const s1,s2:String):Boolean; overload;{$ifdef SYSUTILSINLINE}inline;{$endif}

begin
 Result:=(Length(s1)=Length(s2)) and (CompareStr(S1,S2)=0);
end;

function SameStr(const s1,s2:String; LocaleOptions: TLocaleOptions):Boolean; overload;{$ifdef SYSUTILSINLINE}inline;{$endif}

begin
  case LocaleOptions of
    loInvariantLocale: Result:=SameStr(S1,S2);
    loUserLocale: Result:=AnsiSameStr(S1,S2);
  end;
end;

{$ifndef FPC_NOGENERICANSIROUTINES}
{==============================================================================}
{   Ansi string functions                                                      }
{   these functions rely on the character set loaded by the OS                 }
{==============================================================================}

type
  TCaseTranslationTable = array[0..255] of AnsiChar;

var
  { Tables with upper and lowercase forms of character sets.
    MUST be initialized with the correct code-pages }
  UpperCaseTable: TCaseTranslationTable;
  LowerCaseTable: TCaseTranslationTable;

function GenericAnsiUpperCase(const s: ansistring): ansistring;
  var
    len, i: integer;
begin
  len := length(s);
  SetLength(result, len);
  for i := 1 to len do
     result[i] := UpperCaseTable[ord(s[i])];
end;


function GenericAnsiLowerCase(const s: ansistring): ansistring;
  var
    len, i: integer;
begin
  len := length(s);
  SetLength(result, len);
  for i := 1 to len do
     result[i] := LowerCaseTable[ord(s[i])];
end;


function GenericAnsiCompareStr(const S1, S2: ansistring): PtrInt;
  Var
    I,L1,L2 : SizeInt;
begin
  Result:=0;
  L1:=Length(S1);
  L2:=Length(S2);
  I:=1;
  While (Result=0) and ((I<=L1) and (I<=L2)) do
    begin
    Result:=Ord(S1[I])-Ord(S2[I]); //!! Must be replaced by ansi characters !!
    Inc(I);
    end;
  If Result=0 Then
    Result:=L1-L2;
end;

function GenericAnsiCompareText(const S1, S2: ansistring): PtrInt;
  Var
    I,L1,L2 : SizeInt;
begin
  Result:=0;
  L1:=Length(S1);
  L2:=Length(S2);
  I:=1;
  While (Result=0) and ((I<=L1) and (I<=L2)) do
    begin
    Result:=Ord(LowerCaseTable[Ord(S1[I])])-Ord(LowerCaseTable[Ord(S2[I])]); //!! Must be replaced by ansi characters !!
    Inc(I);
    end;
  If Result=0 Then
    Result:=L1-L2;
end;

function GenericAnsiStrComp(S1, S2: PAnsiChar): PtrInt;

begin
  Result:=0;
  If S1=Nil then
    begin
      If S2=Nil Then Exit;
      result:=-1;
      exit;
    end;
  If S2=Nil then
    begin
      Result:=1;
      exit;
    end;
  While (Result=0) and (S1^<>#0) and (S2^<>#0) do begin
    Result:=Ord(S1^)-Ord(S2^); //!! Must be replaced by ansi characters !!
    Inc(S1);
    Inc(S2);
  end;
  if (Result=0) and (S1^<>S2^) then // loop ended because exactly one has #0
    if S1^=#0 then // shorter string is smaller
      result:=-1
    else
      result:=1;
end;


function GenericAnsiStrIComp(S1, S2: PAnsiChar): PtrInt;

begin
  Result:=0;
  If S1=Nil then
    begin
    If S2=Nil Then Exit;
    result:=-1;
    exit;
    end;
  If S2=Nil then
    begin
    Result:=1;
    exit;
    end;
  While (Result=0) and (S1^<>#0) and (S2^<>#0) do begin
    Result:=Ord(LowerCaseTable[Ord(S1[0])])-Ord(LowerCaseTable[Ord(S2[0])]); //!! Must be replaced by ansi characters !!
    Inc(S1);
    Inc(S2);
  end;
  if (Result=0) and (s1[0]<>s2[0]) then //length(s1)<>length(s2)
    if s1[0]=#0 then
      Result:=-1 //s1 shorter than s2
    else
      Result:=1; //s1 longer than s2
end;


function GenericAnsiStrLComp(S1, S2: PAnsiChar; MaxLen: PtrUInt): PtrInt;

Var I : PtrUInt;

begin
  Result:=0;
  If MaxLen=0 then exit;
  If S1=Nil then
    begin
    If S2=Nil Then Exit;
    result:=-1;
    exit;
    end;
  If S2=Nil then
    begin
    Result:=1;
    exit;
    end;
  I:=0;
  Repeat
    Result:=Ord(S1[0])-Ord(S2[0]); //!! Must be replaced by ansi characters !!
    Inc(S1);
    Inc(S2);
    Inc(I);
  Until (Result<>0) or (I=MaxLen)
end;


function GenericAnsiStrLIComp(S1, S2: PAnsiChar; MaxLen: PtrUInt): PtrInt;

Var I : PtrUInt;

begin
  Result:=0;
  If MaxLen=0 then exit;
  If S1=Nil then
    begin
    If S2=Nil Then Exit;
    result:=-1;
    exit;
    end;
  If S2=Nil then
    begin
    Result:=1;
    exit;
    end;
  I:=0;
  Repeat
    Result:=Ord(LowerCaseTable[Ord(S1[0])])-Ord(LowerCaseTable[Ord(S2[0])]); //!! Must be replaced by ansi characters !!
    Inc(S1);
    Inc(S2);
    Inc(I);
  Until (Result<>0) or (I=MaxLen)
end;


function GenericAnsiStrLower(Str: PAnsiChar): PAnsiChar;
begin
result := Str;
if Str <> Nil then begin
   while Str^ <> #0 do begin
      Str^ := LowerCaseTable[byte(Str^)];
      Str := Str + 1;
      end;
   end;
end;


function GenericAnsiStrUpper(Str: PAnsiChar): PAnsiChar;
begin
result := Str;
if Str <> Nil then begin
   while Str^ <> #0 do begin
      Str^ := UpperCaseTable[byte(Str^)];
      Str := Str + 1;
      end ;
   end ;
end ;
{$endif FPC_NOGENERICANSIROUTINES}

function AnsiSameText(const s1,s2:String):Boolean;{$ifdef SYSUTILSINLINE}inline;{$endif}

begin
 { the plain-ASCII fast path of UnicodeSameText; the locale for the rest }
 AnsiSameText:=UnicodeSameText(S1,S2);
end;

function AnsiSameStr(const s1,s2:String):Boolean;{$ifdef SYSUTILSINLINE}inline;{$endif}

begin
  AnsiSameStr:=AnsiCompareStr(S1,S2)=0;
end;

function AnsiLastChar(const S: AnsiString): PAnsiChar;

begin
  //!! No multibyte yet, so we return the last one.
  result:=StrEnd(PAnsiChar(pointer(S)));  // strend checks for nil
  Dec(Result);
end ;

function AnsiLastChar(const S: UnicodeString): PWideChar;

begin
  //!! No multibyte yet, so we return the last one.
  result:=StrEnd(PWideChar(Pointer(S)));  // strend checks for nil
  Dec(Result);
end ;

function AnsiStrLastChar(Str: PAnsiChar): PAnsiChar;
begin
  //!! No multibyte yet, so we return the last one.
  result:=StrEnd(Str);
  Dec(Result);
end ;

{ the last character: the first half of a surrogate pair; the #0 of an empty text (Delphi points before it) }
function AnsiStrLastChar(Str: PWideChar): PWideChar;
begin
  Result := Str;
  if (Str = nil) or (Str^ = #0) then
    Exit;
  Result := Str + StrLen(Str) - 1;
  if (Result > Str) and (Ord(Result^) >= $DC00) and (Ord(Result^) <= $DFFF) and
    (Ord((Result - 1)^) >= $D800) and (Ord((Result - 1)^) <= $DBFF) then
    Dec(Result);
end;

{ at most AMaxLen characters of a text that may end before them }
function LeadingText(AText: PWideChar; AMaxLen: SizeUInt): UnicodeString;
var
  TextLength: SizeUInt;
begin
  TextLength := 0;
  if AText <> nil then
    while (TextLength < AMaxLen) and (AText[TextLength] <> #0) do
      Inc(TextLength);
  SetString(Result, AText, TextLength);
end;

function AnsiStrComp(S1, S2: PWideChar): Integer;
begin
  Result := AnsiCompareStr(UnicodeString(S1), UnicodeString(S2));
end;

function AnsiStrIComp(S1, S2: PWideChar): Integer;
begin
  Result := AnsiCompareText(UnicodeString(S1), UnicodeString(S2));
end;

function AnsiStrLComp(S1, S2: PWideChar; MaxLen: SizeUInt): Integer;
begin
  Result := AnsiCompareStr(LeadingText(S1, MaxLen), LeadingText(S2, MaxLen));
end;

function AnsiStrLIComp(S1, S2: PWideChar; MaxLen: SizeUInt): Integer;
begin
  Result := AnsiCompareText(LeadingText(S1, MaxLen), LeadingText(S2, MaxLen));
end;

{ in place: the case of a letter does not change the length }
function AnsiStrLower(Str: PWideChar): PWideChar;
var
  Lowered: UnicodeString;
begin
  Result := Str;
  if Str = nil then
    Exit;
  Lowered := AnsiLowerCase(UnicodeString(Str));
  Move(Pointer(Lowered)^, Str^, Length(Lowered) * SizeOf(WideChar));
end;

function AnsiStrUpper(Str: PWideChar): PWideChar;
var
  Raised: UnicodeString;
begin
  Result := Str;
  if Str = nil then
    Exit;
  Raised := AnsiUpperCase(UnicodeString(Str));
  Move(Pointer(Raised)^, Str^, Length(Raised) * SizeOf(WideChar));
end;


function AnsiUpperCase(const s: string): string;{$ifdef SYSUTILSINLINE}inline;{$endif}
  begin
    result:=widestringmanager.UpperUnicodeStringProc(s);
  end;


function AnsiLowerCase(const s: string): string;{$ifdef SYSUTILSINLINE}inline;{$endif}
  begin
    result:=widestringmanager.LowerUnicodeStringProc(s);
  end;


function AnsiCompareStr(const S1, S2: string): integer;{$ifdef SYSUTILSINLINE}inline;{$endif}
  begin
    // CAPSIZEINT is no-op if Sizeof(Sizeint)<=SizeOF(Integer)
    result:=CAPSIZEINT(widestringmanager.CompareUnicodeStringProc(s1,s2,[]));
  end;


function AnsiCompareText(const S1, S2: string): integer;{$ifdef SYSUTILSINLINE}inline;{$endif}
  begin
    // CAPSIZEINT is no-op if Sizeof(Sizeint)<=SizeOF(Integer)
    result:=CAPSIZEINT(widestringmanager.CompareUnicodeStringProc(s1,s2,[coIgnoreCase]));
  end;


function AnsiStrComp(S1, S2: PAnsiChar): integer;{$ifdef SYSUTILSINLINE}inline;{$endif}
  begin
    // CAPSIZEINT is no-op if Sizeof(Sizeint)<=SizeOF(Integer)
    result:=CAPSIZEINT(widestringmanager.StrCompAnsiStringProc(s1,s2));
  end;


function AnsiStrIComp(S1, S2: PAnsiChar): integer;{$ifdef SYSUTILSINLINE}inline;{$endif}
  begin
    // CAPSIZEINT is no-op if Sizeof(Sizeint)<=SizeOF(Integer)
    result:=CAPSIZEINT(widestringmanager.StrICompAnsiStringProc(s1,s2));
  end;


function AnsiStrLComp(S1, S2: PAnsiChar; MaxLen: SizeUInt): Integer;{$ifdef SYSUTILSINLINE}inline;{$endif}
  begin
    // CAPSIZEINT is no-op if Sizeof(Sizeint)<=SizeOF(Integer)
    result:=CAPSIZEINT(widestringmanager.StrLCompAnsiStringProc(s1,s2,maxlen));
  end;


function AnsiStrLIComp(S1, S2: PAnsiChar; MaxLen: SizeUint): Integer;{$ifdef SYSUTILSINLINE}inline;{$endif}
  begin
    // CAPSIZEINT is no-op if Sizeof(Sizeint)<=SizeOF(Integer)
    result:=CAPSIZEINT(widestringmanager.StrLICompAnsiStringProc(s1,s2,maxlen));
  end;


function AnsiStrLower(Str: PAnsiChar): PAnsiChar;{$ifdef SYSUTILSINLINE}inline;{$endif}
  begin
    result:=widestringmanager.StrLowerAnsiStringProc(Str);
  end;


function AnsiStrUpper(Str: PAnsiChar): PAnsiChar;{$ifdef SYSUTILSINLINE}inline;{$endif}
  begin
    result:=widestringmanager.StrUpperAnsiStringProc(Str);
  end;


{==============================================================================}
{  End of Ansi functions                                                       }
{==============================================================================}

{   Trim returns a copy of S with blanks characters on the left and right stripped off   }

function Trim(const S: ansistring; mode: TTrimMode): ansistring;
var
  start, ed, ns: SizeInt;
begin
  start := 1;
  ns := Length(S);
  ed := ns;
  if mode <> TTrimMode.Right then
    while (start <= ed) and (S[start] <= ' ') do
      inc(start);
  if mode <> TTrimMode.Left then
    while (start <= ed) and (S[ed] <= ' ') do
      dec(ed);
  if (start = 1) and (ed = ns) then
    Result := S
  else
    Result := Copy(S, start, ed - start + 1);
end;

function Trim(const S: ansistring): ansistring;
begin
  result := Trim(S, TTrimMode.Both);
end ;

{   TrimLeft returns a copy of S with all blank characters on the left stripped off  }

function TrimLeft(const S: ansistring): ansistring;
begin
  result := Trim(S, TTrimMode.Left);
end ;

{   TrimRight returns a copy of S with all blank characters on the right stripped off  }

function TrimRight(const S: ansistring): ansistring;
begin
  result := Trim(S, TTrimMode.Right);
end ;

{   QuotedStr returns S quoted left and right and every single quote in S
    replaced by two quotes   }

function QuotedStr(const S: string): string;
begin
result := AnsiQuotedStr(s, '''');
end ;

{   AnsiQuotedStr returns S quoted left and right by Quote,
    and every single occurance of Quote replaced by two   }

function AnsiQuotedStr(const S: string; Quote: Char): string;
var i, j, count: integer;
begin
result := '' + Quote;
count := length(s);
i := 0;
j := 0;
while i < count do begin
   i := i + 1;
   if S[i] = Quote then begin
      result := result + copy(S, 1 + j, i - j) + Quote;
      j := i;
      end ;
   end ;
if i <> j then
   result := result + copy(S, 1 + j, i - j);
result := result + Quote;
end ;

{   AnsiExtractQuotedStr returns a copy of Src with quote characters
    deleted to the left and right and double occurances
    of Quote replaced by a single Quote   }

function AnsiExtractQuotedStr(var Src: PWideChar; Quote: WideChar): Widestring;

var
  P,Q,R: PWideChar;
begin
 result:='';
 if Src=Nil then exit;
 P := Src;
 Q := StrEnd(P);
 if P=Q then
   exit;
 if P^<>quote then
   exit(strpas(P));
 inc(p);
 setlength(result,(Q-P)+1);
 R:=@Result[1];
 while P <> Q do
   begin
     R^:=P^;
     inc(R);
     if (P^ = Quote) then
       begin
         P := P + 1;
         if (p^ <> Quote) then
          begin
            dec(R);
            break;
          end;
       end;
     P := P + 1;
   end ;
 src:=p;
 SetLength(result, (R-PWideChar(@Result[1])));
end ;

function AnsiExtractQuotedStr(var  Src: PAnsiChar; Quote: AnsiChar): Ansistring;
var
  P,Q,R: PAnsiChar;
begin
 result:='';
 if Src=Nil then exit;
 P := Src;
 Q := StrEnd(P);
 if P=Q then
   exit;
 if P^<>quote then
   exit(strpas(P));
 inc(p);
 setlength(result,(Q-P)+1);
 R:=@Result[1];
 while P <> Q do
   begin
     R^:=P^;
     inc(R);
     if (P^ = Quote) then
       begin
         P := P + 1;
         if (p^ <> Quote) then
          begin
            dec(R);
            break;
          end;
       end;
     P := P + 1;
   end ;
 src:=p;
 SetLength(result, (R-PAnsiChar(@Result[1])));
end ;

function AnsiExtractQuotedStr(var Src: PWideChar; Quote: AnsiChar): Widestring;
begin
  Result:=AnsiExtractQuotedStr(Src,WideChar(Quote));
end;

{  Change CRLF, CR or LF with the default for the current platform  }

function AdjustLineBreaks(const S: string): string;

begin
  Result:=AdjustLineBreaks(S,DefaultTextLineBreakStyle);
end;

{  Change CRLF, CR or LF with the indicated style }

function AdjustLineBreaks(const S: string; Style: TTextLineBreakStyle): string;
var
  Sp,Se,SLiteralStart,SLiteralEnd,Rp: PChar;
begin
  Result:='';
  repeat { Does two iterations, first is prepass, second fills the result with data and is distinguished by Assigned(Pointer(Result)). }
    Rp:=Pointer(Result);
    Sp:=PChar(S); { Readable #0 for empty string. }
    Se:=Sp+Length(S);
    SLiteralStart:=Sp;
    repeat
      while (Sp<Se) and not (Sp^ in [#13,#10]) do
        Inc(Sp);
      SLiteralEnd:=Sp; { Save position before consuming line ending. }
      if Sp^=#10 then { These accesses rely on terminating #0. }
        begin
          Inc(Sp);
          if Style=tlbsLF then
            continue;
        end
      else if Sp^=#13 then
        if Sp[1]=#10 then
          begin
            Inc(Sp,2);
            if Style=tlbsCRLF then
              continue;
          end
        else
          begin
            Inc(Sp);
            if Style=tlbsCR then
              continue;
          end;
      if Assigned(Pointer(Result)) then
        Move(SLiteralStart^,Rp^,Pointer(SLiteralEnd)-Pointer(SLiteralStart)); { Byte difference to avoid signed div 2 on char = widechar. }
      Inc(Pointer(Rp),Pointer(SLiteralEnd)-Pointer(SLiteralStart)); { Again, byte difference. }
      if SLiteralEnd=Sp then
        break;
      SLiteralStart:=Sp;
      Inc(Rp,1+ord(Style=tlbsCRLF));
      if Assigned(Pointer(Result)) then
        begin
          if Style=tlbsCRLF then
            Rp[-2]:=#13;
          if Style=tlbsCR then
            Rp[-1]:=#13
          else
            Rp[-1]:=#10;
        end;
    until false;
    if Assigned(Pointer(Result)) then { Second pass finished. }
      break;
    if SLiteralStart=PChar(S) then { String is unchanged. }
      Exit(S);
    SetLength(Result,SizeUint(Pointer(Rp)-Pointer(Result)) div SizeOf(Char)); { Prepare second pass. }
  until false;
end;


{   IsValidIdent returns true if the first character of Ident is in:
    'A' to 'Z', 'a' to 'z' or '_' and the following characters are
    on of: 'A' to 'Z', 'a' to 'z', '0'..'9' or '_'    }

function IsValidIdent(const Ident: string; AllowDots: Boolean = False; StrictDots: Boolean = False): Boolean;
const
  Alpha = ['A'..'Z', 'a'..'z', '_'];
  AlphaNum = Alpha + ['0'..'9'];
  Dot = '.';
var
  First: Boolean;
  I, Len: Integer;
begin
  Len := Length(Ident);
  if Len < 1 then
    Exit(False);
  First := True;
  for I := 1 to Len do
  begin
    if First then
    begin
      Result := Ident[I] in Alpha;
      First := False;
    end
    else if AllowDots and (Ident[I] = Dot) then
    begin
      if StrictDots then
      begin
        Result := I < Len;
        First := True;
      end;
    end
    else
      Result := Ident[I] in AlphaNum;
    if not Result then
      Break;
  end;
end;

{   IntToStr returns a string representing the value of Value    }

type
  TDecimalDigitPair = packed array[0..1] of Char;
  PDecimalDigitPair = ^TDecimalDigitPair;

const
  DecimalDigitPairs: array[0..99] of TDecimalDigitPair = (
    ('0','0'),('0','1'),('0','2'),('0','3'),('0','4'),
    ('0','5'),('0','6'),('0','7'),('0','8'),('0','9'),
    ('1','0'),('1','1'),('1','2'),('1','3'),('1','4'),
    ('1','5'),('1','6'),('1','7'),('1','8'),('1','9'),
    ('2','0'),('2','1'),('2','2'),('2','3'),('2','4'),
    ('2','5'),('2','6'),('2','7'),('2','8'),('2','9'),
    ('3','0'),('3','1'),('3','2'),('3','3'),('3','4'),
    ('3','5'),('3','6'),('3','7'),('3','8'),('3','9'),
    ('4','0'),('4','1'),('4','2'),('4','3'),('4','4'),
    ('4','5'),('4','6'),('4','7'),('4','8'),('4','9'),
    ('5','0'),('5','1'),('5','2'),('5','3'),('5','4'),
    ('5','5'),('5','6'),('5','7'),('5','8'),('5','9'),
    ('6','0'),('6','1'),('6','2'),('6','3'),('6','4'),
    ('6','5'),('6','6'),('6','7'),('6','8'),('6','9'),
    ('7','0'),('7','1'),('7','2'),('7','3'),('7','4'),
    ('7','5'),('7','6'),('7','7'),('7','8'),('7','9'),
    ('8','0'),('8','1'),('8','2'),('8','3'),('8','4'),
    ('8','5'),('8','6'),('8','7'),('8','8'),('8','9'),
    ('9','0'),('9','1'),('9','2'),('9','3'),('9','4'),
    ('9','5'),('9','6'),('9','7'),('9','8'),('9','9')
  );

function DecimalString32(Value: Cardinal; Negative: Boolean): string;
var
  DigitCount, ResultLength, WriteIndex: Integer;
  P: PChar;
  Quotient, Remainder: Cardinal;
begin
  if Value>=10000 then
    if Value>=1000000 then
      if Value>=100000000 then
        DigitCount:=9+Ord(Value>=1000000000)
      else
        DigitCount:=7+Ord(Value>=10000000)
    else
      DigitCount:=5+Ord(Value>=100000)
  else if Value>=100 then
    DigitCount:=3+Ord(Value>=1000)
  else
    DigitCount:=1+Ord(Value>=10);
  ResultLength:=DigitCount+Ord(Negative);
  SetLength(Result,ResultLength);
  P:=PChar(Result);
  if Negative then
    P[0]:='-';
  WriteIndex:=ResultLength;
  while Value>=100 do
    begin
    Quotient:=Value div 100;
    Remainder:=Value-Quotient*100;
    Dec(WriteIndex,2);
    PDecimalDigitPair(@P[WriteIndex])^:=DecimalDigitPairs[Remainder];
    Value:=Quotient;
    end;
  if Value>=10 then
    begin
    Dec(WriteIndex,2);
    PDecimalDigitPair(@P[WriteIndex])^:=DecimalDigitPairs[Value];
    end
  else
    begin
    Dec(WriteIndex);
    P[WriteIndex]:=Char(Ord('0')+Value);
    end;
end;

function DecimalString64(Value: QWord; Negative: Boolean): string;
const
  ChunkBase = Cardinal(100000000);
var
  Chunk, ChunkQuotient, Remainder: Cardinal;
  DigitCount, ResultLength, WriteIndex: Integer;
  P: PChar;
  Quotient: QWord;
begin
  if Value<=High(Cardinal) then
    exit(DecimalString32(Cardinal(Value),Negative));

  if Value>=1000000000000000 then
    if Value>=1000000000000000000 then
      if Value>=10000000000000000000 then
        DigitCount:=20
      else
        DigitCount:=19
    else if Value>=10000000000000000 then
      DigitCount:=17+Ord(Value>=100000000000000000)
    else
      DigitCount:=16
  else if Value>=1000000000000 then
    if Value>=100000000000000 then
      DigitCount:=15
    else
      DigitCount:=13+Ord(Value>=10000000000000)
  else if Value>=10000000000 then
    DigitCount:=11+Ord(Value>=100000000000)
  else
    DigitCount:=10;
  ResultLength:=DigitCount+Ord(Negative);
  SetLength(Result,ResultLength);
  P:=PChar(Result);
  if Negative then
    P[0]:='-';
  WriteIndex:=ResultLength;
  while Value>High(Cardinal) do
    begin
    Quotient:=Value div ChunkBase;
    Chunk:=Cardinal(Value-Quotient*ChunkBase);
    ChunkQuotient:=Chunk div 100;
    Remainder:=Chunk-ChunkQuotient*100;
    Dec(WriteIndex,2);
    PDecimalDigitPair(@P[WriteIndex])^:=DecimalDigitPairs[Remainder];
    Chunk:=ChunkQuotient;
    ChunkQuotient:=Chunk div 100;
    Remainder:=Chunk-ChunkQuotient*100;
    Dec(WriteIndex,2);
    PDecimalDigitPair(@P[WriteIndex])^:=DecimalDigitPairs[Remainder];
    Chunk:=ChunkQuotient;
    ChunkQuotient:=Chunk div 100;
    Remainder:=Chunk-ChunkQuotient*100;
    Dec(WriteIndex,2);
    PDecimalDigitPair(@P[WriteIndex])^:=DecimalDigitPairs[Remainder];
    Chunk:=ChunkQuotient;
    Remainder:=Chunk;
    Dec(WriteIndex,2);
    PDecimalDigitPair(@P[WriteIndex])^:=DecimalDigitPairs[Remainder];
    Value:=Quotient;
    end;

  Chunk:=Cardinal(Value);
  while Chunk>=100 do
    begin
    ChunkQuotient:=Chunk div 100;
    Remainder:=Chunk-ChunkQuotient*100;
    Dec(WriteIndex,2);
    PDecimalDigitPair(@P[WriteIndex])^:=DecimalDigitPairs[Remainder];
    Chunk:=ChunkQuotient;
    end;
  if Chunk>=10 then
    begin
    Dec(WriteIndex,2);
    PDecimalDigitPair(@P[WriteIndex])^:=DecimalDigitPairs[Chunk];
    end
  else
    begin
    Dec(WriteIndex);
    P[WriteIndex]:=Char(Ord('0')+Chunk);
    end;
end;

function IntToStr(Value: Longint): string;
begin
  if Value<0 then
    Result:=DecimalString32(Cardinal(-(Int64(Value)+1))+1,True)
  else
    Result:=DecimalString32(Value,False);
end ;


function IntToStr(Value: int64): string;
begin
  if Value<0 then
    Result:=DecimalString64(QWord(-(Value+1))+1,True)
  else
    Result:=DecimalString64(Value,False);
end ;

function IntToStr(Value: QWord): string;
begin
  Result:=DecimalString64(Value,False);
end ;

function UIntToStr(Value: Int64): string;
begin
  Result:=UIntToStr(QWord(Value));
end;

function UIntToStr(Value: QWord): string;

begin
  result:=IntTostr(Value);
end;

function UIntToStr(Value: Cardinal): string;

begin
  Result:=DecimalString32(Value,False);
end;

{   IntToHex returns a string representing the hexadecimal value of Value   }

const HexPairs:array[0..255] of Cardinal=(
  $00300030,$00310030,$00320030,$00330030,$00340030,$00350030,$00360030,$00370030,
  $00380030,$00390030,$00410030,$00420030,$00430030,$00440030,$00450030,$00460030,
  $00300031,$00310031,$00320031,$00330031,$00340031,$00350031,$00360031,$00370031,
  $00380031,$00390031,$00410031,$00420031,$00430031,$00440031,$00450031,$00460031,
  $00300032,$00310032,$00320032,$00330032,$00340032,$00350032,$00360032,$00370032,
  $00380032,$00390032,$00410032,$00420032,$00430032,$00440032,$00450032,$00460032,
  $00300033,$00310033,$00320033,$00330033,$00340033,$00350033,$00360033,$00370033,
  $00380033,$00390033,$00410033,$00420033,$00430033,$00440033,$00450033,$00460033,
  $00300034,$00310034,$00320034,$00330034,$00340034,$00350034,$00360034,$00370034,
  $00380034,$00390034,$00410034,$00420034,$00430034,$00440034,$00450034,$00460034,
  $00300035,$00310035,$00320035,$00330035,$00340035,$00350035,$00360035,$00370035,
  $00380035,$00390035,$00410035,$00420035,$00430035,$00440035,$00450035,$00460035,
  $00300036,$00310036,$00320036,$00330036,$00340036,$00350036,$00360036,$00370036,
  $00380036,$00390036,$00410036,$00420036,$00430036,$00440036,$00450036,$00460036,
  $00300037,$00310037,$00320037,$00330037,$00340037,$00350037,$00360037,$00370037,
  $00380037,$00390037,$00410037,$00420037,$00430037,$00440037,$00450037,$00460037,
  $00300038,$00310038,$00320038,$00330038,$00340038,$00350038,$00360038,$00370038,
  $00380038,$00390038,$00410038,$00420038,$00430038,$00440038,$00450038,$00460038,
  $00300039,$00310039,$00320039,$00330039,$00340039,$00350039,$00360039,$00370039,
  $00380039,$00390039,$00410039,$00420039,$00430039,$00440039,$00450039,$00460039,
  $00300041,$00310041,$00320041,$00330041,$00340041,$00350041,$00360041,$00370041,
  $00380041,$00390041,$00410041,$00420041,$00430041,$00440041,$00450041,$00460041,
  $00300042,$00310042,$00320042,$00330042,$00340042,$00350042,$00360042,$00370042,
  $00380042,$00390042,$00410042,$00420042,$00430042,$00440042,$00450042,$00460042,
  $00300043,$00310043,$00320043,$00330043,$00340043,$00350043,$00360043,$00370043,
  $00380043,$00390043,$00410043,$00420043,$00430043,$00440043,$00450043,$00460043,
  $00300044,$00310044,$00320044,$00330044,$00340044,$00350044,$00360044,$00370044,
  $00380044,$00390044,$00410044,$00420044,$00430044,$00440044,$00450044,$00460044,
  $00300045,$00310045,$00320045,$00330045,$00340045,$00350045,$00360045,$00370045,
  $00380045,$00390045,$00410045,$00420045,$00430045,$00440045,$00450045,$00460045,
  $00300046,$00310046,$00320046,$00330046,$00340046,$00350046,$00360046,$00370046,
  $00380046,$00390046,$00410046,$00420046,$00430046,$00440046,$00450046,$00460046);

{ Allocate the exact result once and fill it through a raw pointer.  Writing
  Result[I] would ask the managed-string machinery to prove uniqueness for
  every digit; the pointer is safe here because Result has just been created
  and never escapes while it is filled. }
function HexToStrBuf(Value: QWord; Digits: integer): string;
const
  { a Char table: the sysconst HexDigits table holds AnsiChar, and on a
    unicode RTL every read through it paid a char-to-widechar conversion
    call per digit }
  HD: array[0..15] of Char =
    ('0','1','2','3','4','5','6','7','8','9','A','B','C','D','E','F');
var
  P: PChar;
  I, K, Significant, Remaining: integer;
begin
  If Digits<=0 then
    Digits:=1;
  { A full QWord width needs no leading-bit scan.  Sixteen digits are common
    for hashes, identifiers and diagnostics; rendering all eight bytes is
    also correct for a wider padded result. }
  if Digits>=16 then
    begin
      SetLength(Result,Digits);
      P:=PChar(Result);
      for K:=0 to Digits-17 do
        P[K]:='0';
      I:=Digits;
      for K:=1 to 8 do
        begin
          Dec(I,2);
          PCardinal(@P[I])^:=HexPairs[Byte(Value)];
          Value:=Value shr 8;
        end;
      exit;
    end;
  if Value=0 then
    Significant:=1
  else
    Significant:=1+(BsrQWord(Value) shr 2);
  if Digits<Significant then
    Digits:=Significant;
  SetLength(Result,Digits);
  P:=PChar(Result);
  for K:=0 to Digits-Significant-1 do
    P[K]:='0';
  I:=Digits;
  Remaining:=Significant;
  { two nibbles per step halves the loop overhead }
  while Remaining>=2 do
    begin
      Dec(I,2);
      PCardinal(@P[I])^:=HexPairs[Byte(Value)];
      Value:=Value shr 8;
      Dec(Remaining,2);
    end;
  if Remaining<>0 then
    begin
      Dec(I);
      P[I]:=HD[Value and 15];
    end;
end;

function IntToHex(Value: Longint; Digits: integer): string;
var P: PCardinal;
begin
  if Digits=8 then
    begin
      SetLength(Result,8);
      P:=Pointer(Result);
      P[0]:=HexPairs[Cardinal(Value) shr 24];
      P[1]:=HexPairs[(Cardinal(Value) shr 16) and 255];
      P[2]:=HexPairs[(Cardinal(Value) shr 8) and 255];
      P[3]:=HexPairs[Cardinal(Value) and 255];
      exit;
    end;
  { the old code shifted the 32-bit value logically: negatives render
    eight significant digits, not sixteen }
  Result:=HexToStrBuf(Cardinal(Value),Digits);
end;

function IntToHex(Value: int64; Digits: integer): string;
begin
  Result:=HexToStrBuf(QWord(Value),Digits);
end;

function IntToHex(Value: QWord; Digits: integer): string;
begin
  Result:=HexToStrBuf(Value,Digits);
end;

function IntToHex(Value: Int8): string;
begin
  Result:=IntToHex(LongInt(Value) and $ff, 2*SizeOf(Int8));
end;

function IntToHex(Value: UInt8): string;
begin
  Result:=IntToHex(Value, 2*SizeOf(UInt8));
end;

function IntToHex(Value: Int16): string;
begin
  Result:=IntToHex(LongInt(Value) and $ffff, 2*SizeOf(Int16));
end;

function IntToHex(Value: UInt16): string;
begin
  Result:=IntToHex(Value, 2*SizeOf(UInt16));
end;

function IntToHex(Value: Int32): string;
begin
  Result:=IntToHex(Value, 2*SizeOf(Int32));
end;

function IntToHex(Value: UInt32): string;
begin
  Result:=IntToHex(LongInt(Value), 2*SizeOf(UInt32));
end;

function IntToHex(Value: Int64): string;
begin
  Result:=IntToHex(Value, 2*SizeOf(Int64));
end;

function IntToHex(Value: UInt64): string;
begin
  Result:=IntToHex(Value, 2*SizeOf(UInt64));
end;

{ Direct integer parser with Delphi semantics: leading spaces, a sign,
  a hex prefix ($, x, X, 0x) and digits, nothing else.  The former Val
  route copied the string into a stack ShortString and walked the
  all-bases parser per call; it also accepted the FPC-only %/& prefixes
  and tabs that Delphi rejects. }
function TryStrToUInt64Core(const s: string; out U: QWord; out Neg, Hex: Boolean): boolean; inline;
var
  P, PEnd, PDigits: PChar;
  D: Cardinal;
begin
  Result := false;
  U := 0;
  Neg := false;
  Hex := false;
  P := PChar(Pointer(s));
  PEnd := P + Length(s);
  while (P < PEnd) and (P^ = ' ') do
    Inc(P);
  if P < PEnd then
    case P^ of
      '-': begin
             Neg := true;
             Inc(P);
           end;
      '+': Inc(P);
    end;
  if P < PEnd then
    case P^ of
      '$', 'x', 'X':
        begin
          Hex := true;
          Inc(P);
        end;
      '0':
        if (P + 1 < PEnd) and ((P[1] = 'x') or (P[1] = 'X')) then
          begin
            Hex := true;
            Inc(P, 2);
          end;
    end;
  if P >= PEnd then
    exit;
  PDigits := P;
  if Hex then
    repeat
      D := Cardinal(Ord(P^));
      case P^ of
        '0'..'9': Dec(D, Ord('0'));
        'A'..'F': Dec(D, Ord('A') - 10);
        'a'..'f': Dec(D, Ord('a') - 10);
      else
        begin
          { Delphi treats an embedded NUL as the end of numeric input, but a
            NUL before the first digit is still not a number. }
          if (P^ = #0) and (P > PDigits) then
            exit(true);
          exit;
        end;
      end;
      if U > (High(QWord) shr 4) then
        exit;
      U := (U shl 4) or D;
      Inc(P);
    until P >= PEnd
  else
    repeat
      D := Cardinal(Ord(P^)) - Cardinal(Ord('0'));
      if D > 9 then
        begin
          if (P^ = #0) and (P > PDigits) then
            exit(true);
          exit;
        end;
      { the cutoff test folds overflow detection into two compares }
      if (U > High(QWord) div 10) or
         ((U = High(QWord) div 10) and (D > Cardinal(High(QWord) mod 10))) then
        exit;
      U := U * 10 + D;
      Inc(P);
    until P >= PEnd;
  Result := true;
end;

function TryStrToInt(const s: string; out i : Longint) : boolean;
var
  U: QWord;
  Neg, Hex: Boolean;
begin
  i := 0;
  Result := TryStrToUInt64Core(s, U, Neg, Hex);
  if not Result then
    exit;
  if Hex then
    begin
      { hex reinterprets the full unsigned range ($FFFFFFFF = -1) and a
        negative hex wraps modulo 2^32: Delphi accepts -$80000001 as
        2147483647 }
      if U > QWord($FFFFFFFF) then
        exit(false);
      if Neg then
        i := Longint(Cardinal(0) - Cardinal(U))
      else
        i := Longint(U);
    end
  else if Neg then
    begin
      if U > QWord($80000000) then
        exit(false);
      i := Longint(0 - U);
    end
  else
    begin
      if U > QWord($7FFFFFFF) then
        exit(false);
      i := Longint(U);
    end;
end;


{   StrToInt converts the string S to an integer value,
    if S does not represent a valid integer value EConvertError is raised  }
function StrToInt(const S: string): Longint;
begin
  if not(TryStrToInt(s,Result)) then
    raise EConvertError.createfmt(SInvalidInteger,[S]);
end;

function StrToInt64(const S: string): int64;
begin
  if not(TryStrToInt64(s,Result)) then
    raise EConvertError.createfmt(SInvalidInteger,[S]);
end;

function TryDecimalInt64(const S: string; out Value: Int64): Boolean;
var
  Accumulator, Cutoff: QWord;
  CutLimit, Digit: Cardinal;
  Index, Len: SizeInt;
  Negative: Boolean;
begin
  Result:=False;
  Len:=Length(S);
  if Len=0 then
    Exit;
  Index:=1;
  Negative:=S[Index]='-';
  if Negative then
    begin
    Inc(Index);
    if Index>Len then
      Exit;
    CutLimit:=8;
    end
  else
    CutLimit:=7;
  Cutoff:=QWord(High(Int64)) div 10;
  Accumulator:=0;
  while Index<=Len do
    begin
    Digit:=Ord(S[Index])-Ord('0');
    if Digit>9 then
      Exit;
    if (Accumulator>Cutoff) or
       ((Accumulator=Cutoff) and (Digit>CutLimit)) then
      Exit;
    Accumulator:=Accumulator*10+Digit;
    Inc(Index);
    end;
  if Negative then
    if Accumulator=QWord(High(Int64))+1 then
      Value:=Low(Int64)
    else
      Value:=-Int64(Accumulator)
  else
    Value:=Int64(Accumulator);
  Result:=True;
end;

function TryStrToInt64(const s: string; Out i : int64) : boolean;
var
  U: QWord;
  Neg, Hex: Boolean;
begin
  { plain decimal is the dominant shape: the specialized scanner decides
    it without the sign/prefix dispatch; everything it rejects (spaces,
    +, hex prefixes, garbage) falls through to the general core }
  if TryDecimalInt64(s, i) then
    exit(true);
  i := 0;
  Result := TryStrToUInt64Core(s, U, Neg, Hex);
  if not Result then
    exit;
  if Hex then
    begin
      { hex reinterprets the full unsigned range; negative hex wraps }
      if Neg then
        i := Int64(QWord(0) - U)
      else
        i := Int64(U);
    end
  else if Neg then
    begin
      if U > QWord($8000000000000000) then
        exit(false);
      i := Int64(0 - U);
    end
  else
    begin
      if U > QWord($7FFFFFFFFFFFFFFF) then
        exit(false);
      i := Int64(U);
    end;
end;

function StrToQWord(const s: string): QWord;
begin
  if not(TryStrToQWord(s,Result)) then
    raise EConvertError.createfmt(SInvalidInteger,[S]);
end;

function StrToUInt64(const s: string): UInt64;
begin
  result:=StrToQWord(s);
end;

function StrToDWord(const s: string): DWord;
begin
  if not(TryStrToDWord(s,Result)) then
    raise EConvertError.createfmt(SInvalidInteger,[S]);
end;

function TryStrToDWord(const s: string; Out D: DWord): boolean;
var
  U: QWord;
  Neg, Hex: Boolean;
begin
  Result:=TryStrToUInt64Core(s,U,Neg,Hex) and not Neg and (U<=High(DWord));
  if Result then
    D:=DWord(U);
end;

function StrToUInt(const s: string): Cardinal;
begin
  StrToUInt:=StrToDWord(s);
end;

function TryStrToUInt(const s: string; out C: Cardinal): Boolean;
begin
  TryStrToUInt:=TryStrToDWord(s, C);
end;

function TryStrToQWord(const s: string; Out Q: QWord): boolean;
var
  U: QWord;
  Neg, Hex: Boolean;
begin
  Result:=TryStrToUInt64Core(s,U,Neg,Hex) and not Neg;
  if Result then
    Q:=U;
end;

function TryStrToUInt64(const s: string; Out u: UInt64): boolean;
begin
  result:=TryStrToQWord(s,u);
end;

{   StrToIntDef converts the string S to an integer value,
    Default is returned in case S does not represent a valid integer value  }
function StrToIntDef(const S: string; Default: Longint): Longint;
begin
  if not(TryStrToInt(s,Result)) then
    result := Default;
end;

{   StrToDWordDef converts the string S to an DWord value,
    Default is returned in case S does not represent a valid DWord value  }
function StrToDWordDef(const S: string; Default: DWord): DWord;
begin
  if not(TryStrToDWord(s,Result)) then
    result := Default;
end;

function StrToUIntDef(const S: string; Default: Cardinal): Cardinal;
begin
  Result:=StrToDWordDef(S, Default);
end;

{   StrToInt64Def converts the string S to an int64 value,
    Default is returned in case S does not represent a valid int64 value  }
function StrToInt64Def(const S: string; Default: int64): int64;
begin
  if not(TryStrToInt64(s,Result)) then
    result := Default;
end;

{   StrToQWordDef converts the string S to an QWord value,
    Default is returned in case S does not represent a valid QWord value  }
function StrToQWordDef(const S: string; Default: QWord): QWord;
begin
  if not(TryStrToQWord(s,Result)) then
    result := Default;
end;

function StrToUInt64Def(const S: string; Default: UInt64): UInt64;
begin
  result:=StrToQWordDef(S,Default);
end;

{   LoadStr returns the string resource Ident (Delphi's; it returned '' before 2026-12-21). A string table holds
    16 strings a block: block Ident div 16 + 1, each string its length in UTF-16 units and then its units.
    Through System's resource functions, the same on every system.   }

function LoadStr(Ident: integer): string;
var
  Info: TFPResourceHandle;
  Data: TFPResourceHGLOBAL;
  Entry: PWord;
  Skip: Integer;
begin
  result:='';
  if Ident<0 then
    exit;
  { System's, by name: the Win32 headers' FindResourceW (PWSTR) is in scope too; type 6 is RT_STRING }
  Info:=System.FindResource(ProgramInstance,PAnsiChar(PtrUInt(Ident shr 4+1)),PAnsiChar(PtrUInt(6)));
  if Info=0 then
    exit;
  Data:=System.LoadResource(ProgramInstance,Info);
  if Data=0 then
    exit;
  try
    Entry:=System.LockResource(Data);
    if Entry=nil then
      exit;
    for Skip:=1 to Ident and 15 do
      Inc(Entry,Entry^+1);
    SetString(result,PWideChar(Entry+1),Entry^);
  finally
    System.FreeResource(Data);
  end;
end;

{   FmtLoadStr returns the string resource Ident and formats it accordingly   }


function FmtLoadStr(Ident: integer; const Args: array of const): string;
begin
  result:='';
end;

Const
  feInvalidFormat   = 1;
  feMissingArgument = 2;
  feInvalidArgIndex = 3;

{$ifdef fmtdebug}
Procedure Log (Const S: String);
begin
 Writeln (S);
end;
{$endif}


Procedure DoFormatError (ErrCode : Longint;const fmt:ansistring);
Var
  S : String;
begin
  //!! must be changed to contain format string...
  S:=fmt;
  Case ErrCode of
   feInvalidFormat : raise EConvertError.Createfmt(SInvalidFormat,[s]);
   feMissingArgument : raise EConvertError.Createfmt(SArgumentMissing,[s]);
   feInvalidArgIndex : raise EConvertError.Createfmt(SInvalidArgIndex,[s]);
 end;
end;

{ we've no templates, but with includes we can simulate this :) }

{$macro on}
{$define INFORMAT}
{$define TFormatString:=ansistring}
{$define TFormatChar:=AnsiChar}

Function Format (Const Fmt : AnsiString; const Args : Array of const; const FormatSettings: TFormatSettings) : AnsiString;
{$i System.SysUtils.Format.inc}

{$undef TFormatString}
{$undef TFormatChar}
{$undef INFORMAT}
{$macro off}

Function Format (Const Fmt : AnsiString; const Args : Array of const) : AnsiString;

begin
  Result:=Format(Fmt,Args,DefaultFormatSettings);
end;

function SafeFormat (const Fmt: AnsiString;const Args: array of const): UTF8String;

begin
  Result:=SafeFormat(Fmt,Args,DefaultFormatSettings);
end;

function SafeFormat (const Fmt: AnsiString;const Args: array of const; const FormatSettings: TFormatSettings): UTF8String;

begin
  try
    Result:=Format(Fmt,Args,FormatSettings);
  except
    On E : Exception do
      Result:='Error "'+E.ClassName+'" during format('''+Fmt+''',['+ArrayOfConstToStr(Args,',','{','}')+']) : '+E.Message;
  end;
end;

Function FormatBuf (Var Buffer; BufLen : Cardinal; Const Fmt; fmtLen : Cardinal; Const Args : Array of const; Const FormatSettings: TFormatSettings) : Cardinal;

Var S,F : AnsiString;

begin
  Setlength(F,fmtlen);
  if fmtlen > 0 then
    Move(fmt,F[1],fmtlen);
  S:=Format (F,Args,FormatSettings);
  If Cardinal(Length(S))<Buflen then
    Result:=Length(S)
  else
    Result:=Buflen;
  Move(S[1],Buffer,Result);
end;

Function FormatBuf (Var Buffer; BufLen : Cardinal;
                     Const Fmt; fmtLen : Cardinal;
                     Const Args : Array of const) : Cardinal;

begin
  Result:=FormatBuf(Buffer,BufLen,Fmt,FmtLen,Args,DefaultFormatSettings);
end;

Procedure FmtStr(Var Res: string; const Fmt : string; Const args: Array of const; Const FormatSettings: TFormatSettings);

begin
  Res:=Format(fmt,Args,FormatSettings);
end;

Procedure FmtStr(Var Res: String; Const Fmt : String; Const args: Array of const);

begin
  FmtStr(Res,Fmt,Args,DefaultFormatSettings);
end;


Function StrFmt(Buffer,Fmt : PChar; Const args: Array of const) : PChar;

begin
  Result:=StrFmt(Buffer,Fmt,Args,DefaultFormatSettings);
end;

Function StrFmt(Buffer,Fmt : PChar; Const Args: Array of const; Const FormatSettings: TFormatSettings): PChar;

Var
  Len : Integer;

begin
{$if SIZEOF(Char)=2}
  Len:=UnicodeFormatBuf(Buffer^,Maxint,Fmt^,strlen(fmt),args,FormatSettings);
{$ELSE}
  Len:=FormatBuf(Buffer^,Maxint,Fmt^,strlen(fmt),args,FormatSettings);
{$ENDIF}
  Buffer[Len]:=#0;
  Result:=Buffer;
end;

Function StrLFmt(Buffer : PChar; Maxlen : Cardinal;Fmt : PChar; Const args: Array of const) : PChar;

begin
  Result:=StrLFmt(Buffer,MaxLen,Fmt,Args,DefaultFormatSettings);
end;

Function StrLFmt(Buffer : PChar; Maxlen : Cardinal;Fmt : PChar; Const args: Array of const; Const FormatSettings: TFormatSettings) : PChar;

var
  Len : integer;

begin
  {$if SIZEOF(Char)=2}
  Len:=UnicodeFormatBuf(Buffer^,MaxLen,Fmt^,strlen(fmt),args,FormatSettings);
  {$ELSE}
  Len:=FormatBuf(Buffer^,MaxLen,Fmt^,strlen(fmt),args,FormatSettings);
  {$ENDIF}
  Buffer[Len]:=#0;
  Result:=Buffer;
end;


{$ifdef FPC_HAS_TYPE_EXTENDED}
{ where Currency is a float for the compiler, Val reads one as an Extended: an amount beyond the ends was the lowest one
  and no error, and a half went to the even neighbour. This is the routine it calls elsewhere }
function ValCurrency(const S: ShortString; out Code: ValSInt): Currency; external name 'FPC_VAL_CURRENCY_SHORTSTR';
{$endif}

{ The number in S: the ends trimmed, the decimal separator (the first one) as its point.  Nothing is allocated on the
  way - the trim is a pair of bounds.  The separator is not whitespace, whatever it is otherwise, so the trim stops there.

  False: a thousand separator in the text or a point where the locale separator is not a point, and Value is left alone;
  or what is left is no number, and Value is 0.  A Double or a Single is the one nearest to the text
  (System.Internal.FloatText, not Val). }
Function InternalTextToFloat(Const S: String; Out Value; ValueType: TFloatValue;
  Const FormatSettings: TFormatSettings): Boolean;

Var
  L,Lo,Hi,P,E : Integer;
  DS,TS,Point : Char;
  Buf : ShortString;
  I : Integer;
{$ifdef FPC_HAS_TYPE_EXTENDED}
  Number : Double;
  Code : ValSInt;
{$endif}

Begin
  L:=Length(S);
  if L=0 then
    exit(false);
  DS:=FormatSettings.DecimalSeparator;
  TS:=FormatSettings.ThousandSeparator;
  //ThousandSeparator not allowed as by Delphi specs
  if TS<>DS then
    if Pos(TS,S)<>0 then
      exit(False);
  P:=0;
  if DS<>'.' then
    begin
      if Pos('.',S)<>0 then
        exit(False);
      P:=Pos(DS,S);
    end;
  Lo:=1;
  while (Lo<=L) and (Lo<>P) and (S[Lo]<=' ') do
    Inc(Lo);
  Hi:=L;
  while (Hi>=Lo) and (Hi<>P) and (S[Hi]<=' ') do
    Dec(Hi);
  L:=Hi-Lo+1;
  if P>0 then
    Point:=DS
  else
    Point:='.';

  case ValueType of
{$ifdef FPC_HAS_TYPE_EXTENDED}
    { an Extended of 80 bits (not the Double it is on Win64): the Double that is read, widened }
    fvExtended:
      begin
        Number:=0;
        Result:=TextToDouble(PChar(Pointer(S))+(Lo-1),L,Point,0,Number);
        Extended(Value):=Number;
      end;
    fvDouble,fvReal:
{$else}
    fvDouble,fvExtended,fvReal:
{$endif}
      Result:=TextToDouble(PChar(Pointer(S))+(Lo-1),L,Point,0,Double(Value));
    fvSingle:
      Result:=TextToSingle(PChar(Pointer(S))+(Lo-1),L,Point,0,Single(Value));
  else
    { a whole number of ten thousandths (Currency) or of ones (Comp): Val }
    if L>High(Buf) then
      L:=0;
    for I:=1 to L do
      begin
        if Ord(S[Lo+I-1])>$7f then
          begin
            L:=0;
            break;
          end;
        Buf[I]:=AnsiChar(Ord(S[Lo+I-1]));
      end;
    if (P>0) and (L>0) then
      Buf[P-Lo+1]:='.';
    Buf[0]:=AnsiChar(L);
    if ValueType=fvCurrency then
{$ifdef FPC_HAS_TYPE_EXTENDED}
      begin
        Currency(Value):=ValCurrency(Buf,Code);
        E:=Code;
      end
{$else}
      Val(Buf,Currency(Value),E)
{$endif}
    else
      Val(Buf,Comp(Value),E);
    Result:=(E=0);
  end;
End;

Function InternalTextToFloat(Const S: String; Out Value: Extended;
  Const FormatSettings: TFormatSettings): Boolean;

Begin
  Result:=InternalTextToFloat(S,Value,fvExtended,FormatSettings);
End;

{$IF SIZEOF(CHAR)=2}

Function TextToFloat(Buffer: PAnsiChar; Out Value; ValueType: TFloatValue): Boolean;

begin
  Result:=TextToFloat(Buffer,Value,ValueType,DefaultFormatSettings);
end;

Function TextToFloat(Buffer: PAnsiChar; Out Value; ValueType: TFloatValue; Const FormatSettings: TFormatSettings): Boolean;

Begin
  Result:=InternalTextToFloat(String(StrPas(Buffer)),Value,ValueType,FormatSettings);
End;
{$ENDIF}

Function StrToFloat(Const S: String): Extended;

begin
  Result:=StrToFloat(S,DefaultFormatSettings);
end;

Function StrToFloat(Const S : String; Const FormatSettings: TFormatSettings) : Extended;

Begin
  If Not InternalTextToFloat(S,Result,FormatSettings) then
    Raise EConvertError.createfmt(SInValidFLoat,[S]);
End;

function StrToFloatDef(const S: string; const Default: Extended): Extended;

begin
  Result:=StrToFloatDef(S,Default,DefaultFormatSettings);
end;

Function StrToFloatDef(Const S: String; Const Default: Extended; Const FormatSettings: TFormatSettings): Extended;

begin
   if not InternalTextToFloat(S,Result,fvExtended,FormatSettings) then
     Result:=Default;
end;

Function TextToFloat(Buffer: PChar; Out Value: Extended; Const FormatSettings: TFormatSettings): Boolean;
begin
  Result := InternalTextToFloat(StrPas(Buffer), Value, FormatSettings);
End;


Function TextToFloat(Buffer: PChar; Out Value: Extended): Boolean;

begin
  Result:=InternalTextToFloat(StrPas(Buffer),Value,DefaultFormatSettings);
end;

Function TextToFloat(Buffer: PChar; Out Value; ValueType: TFloatValue): Boolean;

begin
  Result:=TextToFloat(Buffer,Value,ValueType,DefaultFormatSettings);
end;

Function TextToFloat(Buffer: PChar; Out Value; ValueType: TFloatValue; Const FormatSettings: TFormatSettings): Boolean;
Begin
  Result := InternalTextToFloat(StrPas(Buffer), Value, ValueType, FormatSettings);
End;

Function TryStrToFloat(Const S : String; Out Value: Single): Boolean;

begin
  Result:=TryStrToFloat(S,Value,DefaultFormatSettings);
end;

Function TryStrToFloat(Const S : String; Out Value: Single; Const FormatSettings: TFormatSettings): Boolean;
Begin
  Result := InternalTextToFloat(S, Value, fvSingle,FormatSettings);
End;

Function TryStrToFloat(Const S : String; Out Value: Double): Boolean;

begin
  Result:=TryStrToFloat(S,Value,DefaultFormatSettings);
end;

Function TryStrToFloat(Const S : String; Out Value: Double; Const FormatSettings: TFormatSettings): Boolean;
Begin
  Result := InternalTextToFloat(S, Value, fvDouble,FormatSettings);
End;

{$ifdef FPC_HAS_TYPE_EXTENDED}
Function TryStrToFloat(Const S : String; Out Value: Extended): Boolean;

begin
  Result:=TryStrToFloat(S,Value,DefaultFormatSettings);
end;

Function TryStrToFloat(Const S : String; Out Value: Extended; Const FormatSettings: TFormatSettings): Boolean;
Begin
  Result := InternalTextToFloat(S, Value,FormatSettings);
End;
{$endif FPC_HAS_TYPE_EXTENDED}


const
  { Delphi's default, also where Extended has 80 bits }
  maxdigits = 15;
  { what a Double needs to read back as the same value; Delphi gives as many
    when asked: Format('%.17g', [1/3]) is 0.33333333333333331 }
  maxdoubledigits = 17;

Function FloatToStrFIntl(const Value; format: TFloatFormat; Precision, Digits: Integer; ValueType: TFloatValue; Const FormatSettings: TFormatSettings): String;
Var
  P, Q: Integer;
  PrecisionLimit: Integer;
  Negative: Boolean;
  DS: Char;
  GeneralText: ShortString;

  procedure SetAsciiResult(const Source: ShortString);
  var
    I, L: SizeInt;
{$if SizeOf(Char)=2}
    Pair: Word;
{$endif}
  begin
{$if SizeOf(Char)=2}
    L:=Length(Source);
    SetLength(Result,L);
    I:=0;
    while I+1<L do
      begin
      Pair:=PWord(@Source[I+1])^;
      PCardinal(@Result[I+1])^:=Cardinal(Pair and $ff) or
        (Cardinal(Pair and $ff00) shl 8);
      Inc(I,2);
      end;
    while I<L do
      begin
      Result[I+1]:=Char(Byte(Source[I+1]));
      Inc(I);
      end;
{$else}
    Result:=Source;
{$endif}
  end;

  { the number with Digits places after the point }
  procedure SetFixedResult;
  begin
    if ValueType=fvCurrency then
      Str(Currency(Aligned(Value)):0:Digits, Result)
    else
      begin
      FixedText(Extended(Aligned(Value)),ValueType=fvSingle,Digits,GeneralText);
      SetAsciiResult(GeneralText);
      end;
  end;

  procedure SetGeneralResult(const Source: ShortString);
  var
    C: AnsiChar;
    DecimalPos,DigitIndex,DigitLimit,DotPos,EPos,I,OutPos,StartPos: Integer;
    Exponent,ExponentDigits,ExponentValue: Integer;
    Negative,NonZero: Boolean;
    Output: ShortString;

    procedure Put(C: AnsiChar); inline;
    begin
      Inc(OutPos);
      Output[OutPos]:=C;
    end;

    procedure PutMantissaDigit;
    begin
      while (DigitIndex<DigitLimit) and (Source[DigitIndex]='.') do
        Inc(DigitIndex);
      if DigitIndex<DigitLimit then
        begin
        Put(Source[DigitIndex]);
        Inc(DigitIndex);
        end
      else
        Put('0');
    end;

  begin
    StartPos:=1;
    while (StartPos<=Length(Source)) and (Source[StartPos]=' ') do
      Inc(StartPos);
    DotPos:=0;
    EPos:=0;
    for I:=StartPos to Length(Source) do
      if Source[I]='.' then
        DotPos:=I
      else if Source[I]='E' then
        begin
        EPos:=I;
        break;
        end;
    if (DotPos=0) or (EPos=0) then
      begin
      Output[0]:=AnsiChar(Length(Source)-StartPos+1);
      for I:=StartPos to Length(Source) do
        Output[I-StartPos+1]:=Source[I];
      SetAsciiResult(Output);
      exit;
      end;

    Negative:=Source[StartPos]='-';
    if Negative then
      Inc(StartPos);
    Exponent:=0;
    for I:=EPos+2 to Length(Source) do
      Exponent:=Exponent*10+Ord(Source[I])-Ord('0');
    if Source[EPos+1]='-' then
      Exponent:=-Exponent;

    DigitLimit:=EPos;
    while (DigitLimit>StartPos) and
          ((Source[DigitLimit-1]='0') or (Source[DigitLimit-1]='.')) do
      Dec(DigitLimit);
    NonZero:=False;
    for I:=StartPos to DigitLimit-1 do
      if (Source[I]>='1') and (Source[I]<='9') then
        begin
        NonZero:=True;
        break;
        end;
    if not NonZero then
      begin
      SetAsciiResult('0');
      exit;
      end;

    OutPos:=0;
    DecimalPos:=0;
    if Negative then
      Put('-');
    DigitIndex:=StartPos;
    if (Exponent>=-4) and (Exponent<EPos-DotPos) then
      if Exponent>=0 then
        begin
        for I:=0 to Exponent do
          PutMantissaDigit;
        while (DigitIndex<DigitLimit) and (Source[DigitIndex]='.') do
          Inc(DigitIndex);
        if DigitIndex<DigitLimit then
          begin
          Put('.');
          DecimalPos:=OutPos;
          while DigitIndex<DigitLimit do
            begin
            C:=Source[DigitIndex];
            Inc(DigitIndex);
            if C<>'.' then
              Put(C);
            end;
          end;
        end
      else
        begin
        Put('0');
        Put('.');
        DecimalPos:=OutPos;
        for I:=1 to -Exponent-1 do
          Put('0');
        while DigitIndex<DigitLimit do
          begin
          C:=Source[DigitIndex];
          Inc(DigitIndex);
          if C<>'.' then
            Put(C);
          end;
        end
    else
      begin
      PutMantissaDigit;
      while (DigitIndex<DigitLimit) and (Source[DigitIndex]='.') do
        Inc(DigitIndex);
      if DigitIndex<DigitLimit then
        begin
        Put('.');
        DecimalPos:=OutPos;
        while DigitIndex<DigitLimit do
          begin
          C:=Source[DigitIndex];
          Inc(DigitIndex);
          if C<>'.' then
            Put(C);
          end;
        end;
      Put('E');
      ExponentValue:=Exponent;
      if ExponentValue<0 then
        begin
        Put('-');
        ExponentValue:=-ExponentValue;
        end;
      ExponentDigits:=1;
      I:=ExponentValue;
      while I>=10 do
        begin
        I:=I div 10;
        Inc(ExponentDigits);
        end;
      Inc(OutPos,ExponentDigits);
      I:=OutPos;
      repeat
        Output[I]:=AnsiChar(Ord('0')+ExponentValue mod 10);
        ExponentValue:=ExponentValue div 10;
        Dec(I);
      until ExponentValue=0;
      end;
    Output[0]:=AnsiChar(OutPos);
    SetAsciiResult(Output);
    if DecimalPos<>0 then
      Result[DecimalPos]:=DS;
  end;

  function RemoveLeadingNegativeSign(var AValue: String): Boolean;
  // removes negative sign in case when result is zero eg. -0.00
  var
    i: PtrInt;
    TS: Char;
    StartPos: PtrInt;
  begin
    Result := False;
    if Format = ffCurrency then
      StartPos := 1
    else
      StartPos := 2;
    TS := FormatSettings.ThousandSeparator;
    for i := StartPos to length(AValue) do
    begin
      Result := (AValue[i] = '0') or (AValue[i] = DS) or
        (AValue[i] = 'E') or (AValue[i] = '+') or (AValue[i] = TS);
      if not Result then
        break;
    end;
    if (Result) and (Format <> ffCurrency) then
      Delete(AValue, 1, 1);
  end;

Begin
  DS:=FormatSettings.DecimalSeparator;
  { Nan and the infinities are the same text in every format }
  if (ValueType<>fvCurrency) and
{$ifdef FPC_HAS_TYPE_EXTENDED}
     { every caller passes an Extended, here one of 80 bits }
     (TExtended80Rec(Value).Exp = $7FFF) then
{$else}
     (PQWord(@Value)^ and $7FF0000000000000=$7FF0000000000000) then
{$endif}
    begin
    FixedText(Extended(Aligned(Value)),False,0,GeneralText);
    SetAsciiResult(GeneralText);
    exit;
    end;
  { more digits than the default only where they are asked for, and not of a Currency, which keeps the limit it had }
  if ValueType=fvCurrency then
    PrecisionLimit := maxdigits
  else
    PrecisionLimit := maxdoubledigits;
  Case format Of

    ffGeneral:

      Begin
        case ValueType of
          fvCurrency:
              If (Precision = -1) Or (Precision > 19) Then Precision := 19;
          else
              If Precision = -1 Then
                Precision := maxdigits
              Else If Precision > PrecisionLimit Then
                Precision := PrecisionLimit;
        end;
        { First convert to scientific format, with correct precision }
        if ValueType=fvCurrency then
          Str(Currency(Aligned(Value)):precision+6, GeneralText)
        else
          ExponentText(Extended(Aligned(Value)),ValueType=fvSingle,Precision,GeneralText);
        SetGeneralResult(GeneralText);
      End;

    ffExponent:

      Begin
        If Precision = -1 Then
          Precision := maxdigits
        Else If Precision > PrecisionLimit Then
          Precision := PrecisionLimit;
        if ValueType=fvCurrency then
          Str(Currency(Aligned(Value)):Precision+6, Result)
        else
          begin
          ExponentText(Extended(Aligned(Value)),ValueType=fvSingle,Precision,GeneralText);
          SetAsciiResult(GeneralText);
          end;
        { Delete leading spaces with a single move. }
        P:=1;
        Q:=Length(Result);
        while (P<=Q) and (Result[P]=' ') do
          Inc(P);
        if P>1 then
          System.Delete(Result,1,P-1);

        if (Result[1]='-') and
          { not Nan etc.? }
          (Result[3]='.') then
          Result[3] := DS
        else if Result[2]='.' then
          Result[2] := DS;

        P:=Pos('E',Result);
        if P <> 0 then
          begin
            Inc(P, 2);
            if Digits > 4 then
              Digits:=4;
            Digits:=Length(Result) - P - Digits + 1;
            if Digits < 0 then
              insert(copy('0000',1,-Digits),Result,P)
            else
              while (Digits > 0) and (Result[P] = '0') do
                begin
                  System.Delete(Result, P, 1);
                  if P > Length(Result) then
                    begin
                      System.Delete(Result, P - 2, 2);
                      break;
                    end;
                  Dec(Digits);
                end;
          end;
      End;

    ffFixed:

      Begin
        If Digits = -1 Then Digits := 2
        Else If Digits > 18 Then Digits := 18;
        SetFixedResult;
        If Result[1] = ' ' Then
          System.Delete(Result, 1, 1);
        P := Pos('.', Result);
        If P <> 0 Then Result[P] := DS;
      End;

    ffNumber:

      Begin
        If Digits = -1 Then Digits := 2
        Else If Digits > PrecisionLimit Then Digits := PrecisionLimit;
        SetFixedResult;
        If Result[1] = ' ' Then System.Delete(Result, 1, 1);
        P := Pos('.', Result);
        If P <> 0 Then
          Result[P] := DS
        else
          P := Length(Result)+1;
        Dec(P, 3);
        While (P > 1) Do
        Begin
          If (Result[P - 1] <> '-') And (FormatSettings.ThousandSeparator <> #0) Then
            Insert(FormatSettings.ThousandSeparator, Result, P);
          Dec(P, 3);
        End;
      End;

    ffCurrency:

      Begin
        If Digits = -1 Then Digits := FormatSettings.CurrencyDecimals
        Else If Digits > 18 Then Digits := 18;
        SetFixedResult;
        Negative:=Result[1] = '-';
        if Negative then
          System.Delete(Result, 1, 1);
        P := Pos('.', Result);
        If P <> 0 Then Result[P] := DS else P := Length(Result)+1;
        Dec(P, 3);
        While (P > 1) Do
        Begin
          If FormatSettings.ThousandSeparator<>#0 Then
            Insert(FormatSettings.ThousandSeparator, Result, P);
          Dec(P, 3);
        End;

        if Negative then
          Negative := not RemoveLeadingNegativeSign(Result);

        If Not Negative Then
        Begin
          Case FormatSettings.CurrencyFormat Of
            0: Result := FormatSettings.CurrencyString + Result;
            1: Result := Result + FormatSettings.CurrencyString;
            2: Result := FormatSettings.CurrencyString + ' ' + Result;
            3: Result := Result + ' ' + FormatSettings.CurrencyString;
          End
        End
        Else
        Begin
          Case FormatSettings.NegCurrFormat Of
            0: Result := '(' + FormatSettings.CurrencyString + Result + ')';
            1: Result := '-' + FormatSettings.CurrencyString + Result;
            2: Result := FormatSettings.CurrencyString + '-' + Result;
            3: Result := FormatSettings.CurrencyString + Result + '-';
            4: Result := '(' + Result + FormatSettings.CurrencyString + ')';
            5: Result := '-' + Result + FormatSettings.CurrencyString;
            6: Result := Result + '-' + FormatSettings.CurrencyString;
            7: Result := Result + FormatSettings.CurrencyString + '-';
            8: Result := '-' + Result + ' ' + FormatSettings.CurrencyString;
            9: Result := '-' + FormatSettings.CurrencyString + ' ' + Result;
            10: Result := Result + ' ' + FormatSettings.CurrencyString + '-';
            11: Result := FormatSettings.CurrencyString + ' ' + Result + '-';
            12: Result := FormatSettings.CurrencyString + ' ' + '-' + Result;
            13: Result := Result + '-' + ' ' + FormatSettings.CurrencyString;
            14: Result := '(' + FormatSettings.CurrencyString + ' ' + Result + ')';
            15: Result := '(' + Result + ' ' + FormatSettings.CurrencyString + ')';
          End;
        End;
      End;
  End;
  if not (format in [ffCurrency]) and (length(Result) > 1) and (Result[1] = '-') then
    RemoveLeadingNegativeSign(Result);
End;
{$macro off}

{$ifdef FPC_HAS_TYPE_EXTENDED}
Function FloatToStr(Value: Extended; Const FormatSettings: TFormatSettings): String;
Begin
  Result := FloatToStrFIntl(Value, ffGeneral, 15, 0, fvExtended,FormatSettings);
End;


Function FloatToStr(Value: Extended): String;

begin
  Result:=FloatToStr(Value,DefaultFormatSettings);
end;
{$endif FPC_HAS_TYPE_EXTENDED}


Function FloatToStr(Value: Currency; Const FormatSettings: TFormatSettings): String;
Begin
  Result := FloatToStrFIntl(Value, ffGeneral, 15, 0, fvCurrency,FormatSettings);
End;


Function FloatToStr(Value: Currency): String;

begin
  Result:=FloatToStr(Value,DefaultFormatSettings);
end;


Function FloatToStr(Value: Double; Const FormatSettings: TFormatSettings): String;
var
  e: Extended;
Begin
  e := Value;
  Result := FloatToStrFIntl(e, ffGeneral, 15, 0, fvDouble,FormatSettings);
End;


Function FloatToStr(Value: Double): String;

begin
  Result:=FloatToStr(Value,DefaultFormatSettings);
end;


Function FloatToStr(Value: Single; Const FormatSettings: TFormatSettings): String;
var
  e: Extended;
Begin
  e := Value;
  Result := FloatToStrFIntl(e, ffGeneral, 15, 0, fvSingle,FormatSettings);
End;


Function FloatToStr(Value: Single): String;

begin
  Result:=FloatToStr(Value,DefaultFormatSettings);
end;


Function FloatToStr(Value: Comp; Const FormatSettings: TFormatSettings): String;
var
  e: Extended;
Begin
  e := Value;
  Result := FloatToStrFIntl(e, ffGeneral, 15, 0, fvComp,FormatSettings);
End;


Function FloatToStr(Value: Comp): String;

begin
  Result:=FloatToStr(Value,DefaultFormatSettings);
end;



Function FloatToStoredStr(const Value: Double; Const FormatSettings: TFormatSettings): String;

begin
  if PInt64(@Value)^=Low(Int64) then
    Result:='-0'
  else
    Result:=Value.ToString(FormatSettings);
end;


Function FloatToStoredStr(const Value: Double): String;

begin
  Result:=FloatToStoredStr(Value,DefaultFormatSettings);
end;


Function FloatToText(Buffer: PAnsiChar; Value: Extended; format: TFloatFormat; Precision, Digits: Integer; Const FormatSettings: TFormatSettings): Longint;
Var
  Tmp: String[40];
Begin
  Tmp := FloatToStrF(Value, format, Precision, Digits,FormatSettings);
  Result := Length(Tmp);
  Move(Tmp[1], Buffer[0], Result);
End;

Function FloatToText(Buffer: PWideChar; Value: Extended; format: TFloatFormat; Precision, Digits: Integer; Const FormatSettings: TFormatSettings): Longint;
Var
  Tmp: UnicodeString;
Begin
  Tmp := FloatToStrF(Value, format, Precision, Digits,FormatSettings);
  Result := Length(Tmp);
  Move(Tmp[1], Buffer[0], Result*SizeOf(WideChar));
End;


Function FloatToText(Buffer: PAnsiChar; Value: Extended; format: TFloatFormat; Precision, Digits: Integer): Longint;

begin
  Result:=FloatToText(Buffer,Value,Format,Precision,Digits,DefaultFormatSettings);
end;

Function FloatToText(Buffer: PWideChar; Value: Extended; format: TFloatFormat; Precision, Digits: Integer): Longint;

begin
  Result:=FloatToText(Buffer,Value,Format,Precision,Digits,DefaultFormatSettings);
end;



{$ifdef FPC_HAS_TYPE_EXTENDED}
Function FloatToStrF(Value: Extended; format: TFloatFormat; Precision, Digits: Integer; Const FormatSettings: TFormatSettings): String;
begin
  Result := FloatToStrFIntl(value,format,precision,digits,fvExtended,FormatSettings);
end;


Function FloatToStrF(Value: Extended; format: TFloatFormat; Precision, Digits: Integer): String;

begin
  Result:=FloatToStrF(Value,Format,Precision,Digits,DefaultFormatSettings);
end;
{$endif}


Function FloatToStrF(Value: Currency; format: TFloatFormat; Precision, Digits: Integer; Const FormatSettings: TFormatSettings): String;
begin
  Result := FloatToStrFIntl(value,format,precision,digits,fvCurrency,FormatSettings);
end;


Function FloatToStrF(Value: Currency; format: TFloatFormat; Precision, Digits: Integer): String;

begin
  Result:=FloatToStrF(Value,format,Precision,Digits,DefaultFormatSettings);
end;


Function FloatToStrF(Value: Double; format: TFloatFormat; Precision, Digits: Integer; Const FormatSettings: TFormatSettings): String;
var
  e: Extended;
begin
  e := Value;
  result := FloatToStrFIntl(e,format,precision,digits,fvDouble,FormatSettings);
end;


Function FloatToStrF(Value: Double; format: TFloatFormat; Precision, Digits: Integer): String;

begin
  Result:= FloatToStrF(Value,Format,Precision,Digits,DefaultFormatSettings);
end;


Function FloatToStrF(Value: Single; format: TFloatFormat; Precision, Digits: Integer; Const FormatSettings: TFormatSettings): String;

var
  e: Extended;
begin
  e:=Value;
  result := FloatToStrFIntl(e,format,precision,digits,fvSingle,FormatSettings);
end;


Function FloatToStrF(Value: Single; format: TFloatFormat; Precision, Digits: Integer): String;

begin
  Result:= FloatToStrF(Value,Format,Precision,Digits,DefaultFormatSettings);
end;


Function FloatToStrF(Value: Comp; format: TFloatFormat; Precision, Digits: Integer; Const FormatSettings: TFormatSettings): String;

var
  e: Extended;
begin
  e := Value;
  Result := FloatToStrFIntl(e,format,precision,digits,fvComp,FormatSettings);
end;


Function FloatToStrF(Value: Comp; format: TFloatFormat; Precision, Digits: Integer): String;

begin
  Result:=FloatToStrF(Value,Format,Precision,Digits,DefaultFormatSettings);
end;





Function CurrToStrF(Value: Currency; Format: TFloatFormat; Digits: Integer; Const FormatSettings: TFormatSettings): string;

begin
  result:=FloatToStrF(Value,Format,19,Digits,FormatSettings);
end;


Function CurrToStrF(Value: Currency; Format: TFloatFormat; Digits: Integer): string;

begin
  Result:=CurrToStrF(Value,Format,Digits,DefaultFormatSettings);
end;


Function FloatToDateTime (Const Value : Extended) : TDateTime;
begin
  If (Value<MinDateTime) or (Value>MaxDateTime) then
    Raise EConvertError.CreateFmt (SInvalidDateTimeFloat,[Value]);
  Result:=Value;
end;

function TryFloatToCurr(const Value: Extended; var AResult: Currency): Boolean;

var
  Number : Double;
  Bits, Scaled, Rest, Half : QWord;
  Exponent, Shift : Integer;

begin
  Number := Value;
  Bits := QWord(PInt64(@Number)^) and $7FFFFFFFFFFFFFFF;
  Exponent := Integer(Bits shr 52);
  { 922337203685477.5 is the largest Double a Currency takes; an infinity and a NaN have the exponent $7FF }
  Result := (Exponent <> $7FF) and (Abs(Number) <= 922337203685477.5);
  if not Result then
    Exit;
  { |Number| = Mantissa * 2^(Exponent - 1075), so the exact product is
    Mantissa * 625 * 2^(Exponent - 1071); Mantissa * 625 is below 2^63 }
  Scaled := ((Bits and $000FFFFFFFFFFFFF) or $0010000000000000) * 625;
  Shift := 1071 - Exponent;
  if (Exponent = 0) or (Shift >= 64) then
    Scaled := 0
  else if Shift <= 0 then
    Scaled := Scaled shl (-Shift)
  else
    begin
      Rest := Scaled and ((QWord(1) shl Shift) - 1);
      Half := QWord(1) shl (Shift - 1);
      Scaled := Scaled shr Shift;
      if (Rest > Half) or ((Rest = Half) and Odd(Scaled)) then
        Inc(Scaled);
    end;
  if Number < 0 then
    PInt64(@AResult)^ := -Int64(Scaled)
  else
    PInt64(@AResult)^ := Int64(Scaled);
end;

function CurrToFloat(const Value: Currency): Double;

const
  ExactLimit = Int64(1) shl 53;

var
  Raw, Whole, Part, Bits : Int64;
  Shift : Integer;

begin
  Raw := PInt64(@Value)^;
  if (Raw >= -ExactLimit) and (Raw <= ExactLimit) then
    begin
      { both operands are exact: one rounding }
      Result := Double(Raw) / 10000.0;
      Exit;
    end;
  if Raw mod 10000 = 0 then
    begin
      Result := Raw div 10000;
      Exit;
    end;
  { the amount in binary, with bits to spare and the lowest one set when digits were left out: the conversion to a
    Double is then the only rounding }
  Whole := Abs(Raw div 10000);
  Part := Abs(Raw mod 10000);
  if Whole >= Int64(1) shl 42 then
    Shift := 13
  else
    Shift := 21;
  Bits := (Whole shl Shift) + (Part shl Shift) div 10000;
  if (Part shl Shift) mod 10000 <> 0 then
    Bits := Bits or 1;
  Result := Double(Bits) / Double(Int64(1) shl Shift);
  if Raw < 0 then
    Result := -Result;
end;

function FloatToAmount(const Value: Double): Currency;

var
  Digits : Integer;
  Near : Currency;

begin
  Result := FloatToCurr(Value);
  if (Abs(Value) < 549755813888.0) or (Frac(Value) = 0.0) or (CurrToFloat(Result) <> Value) then
    Exit;
  for Digits := 15 to 17 do
    if TryStrToCurr(FloatToStrF(Value, ffGeneral, Digits, 0, TFormatSettings.Invariant), Near, TFormatSettings.Invariant) and
      (CurrToFloat(Near) = Value) then
      Exit(Near);
end;

function CurrFitsFloat(const Value: Currency): Boolean;

var
  Number : Double;
  Back : Currency;

begin
  Number := CurrToFloat(Value);
  { the largest amounts round up to a Double beyond a Currency }
  Result := TryFloatToCurr(Number, Back);
  if Result then
    begin
      if Abs(Number) >= 549755813888.0 then
        Back := FloatToAmount(Number);
      Result := PInt64(@Back)^ = PInt64(@Value)^;
    end;
end;

function TryCurrBeyondFloat(const S: string; const Value: Double; out AResult: Currency;
  const FormatSettings: TFormatSettings): Boolean;

var
  Near : Currency;
  Position, Decimals : Integer;

begin
  AResult := 0;
  Result := False;
  { written so that a NaN leaves here too }
  if not ((Abs(Value) >= 549755813888.0) and (Abs(Value) <= 922337203685478.0)) then
    Exit;
  if Frac(Value) = 0.0 then
    begin
      { most likely a whole amount: the text has no decimals }
      if Pos(FormatSettings.DecimalSeparator, S) = 0 then
        Exit;
    end;
  if not TryStrToCurr(S, AResult, FormatSettings) then
    Exit;
  if TryFloatToCurr(Value, Near) then
    begin
      Near := FloatToAmount(Value);
      if PInt64(@Near)^ = PInt64(@AResult)^ then
        Exit;
    end;
  { digits past the fourth decimal belong to the Double, not to an amount }
  Position := Pos(FormatSettings.DecimalSeparator, S);
  if Position = 0 then
    Exit;
  Decimals := 0;
  for Position := Position + 1 to Length(S) do
    case S[Position] of
      '0': Inc(Decimals);
      '1'..'9':
        begin
          Inc(Decimals);
          if Decimals > 4 then
            Exit;
        end;
      ' ': ;
    else
      Exit;
    end;
  Result := True;
end;

function FloatToCurr(const Value: Extended): Currency;

begin
  if not TryFloatToCurr(Value, Result) then
    Raise EConvertError.CreateFmt(SInvalidCurrency, [FloatToStr(Value)]);
end;


Function CurrToStr(Value: Currency): string;
begin
  Result:=FloatToStrF(Value,ffGeneral,-1,0);
end;


Function CurrToStr(Value: Currency; Const FormatSettings: TFormatSettings): string;
begin
  Result:=FloatToStrF(Value,ffGeneral,-1,0,FormatSettings);
end;


function StrToCurr(const S: string): Currency;
begin
  if not InternalTextToFloat(S, Result, fvCurrency, DefaultFormatSettings) then
    Raise EConvertError.createfmt(SInValidFLoat,[S]);
end;


function StrToCurr(const S: string; Const FormatSettings: TFormatSettings): Currency;
begin
  if not InternalTextToFloat(S, Result, fvCurrency,FormatSettings) then
    Raise EConvertError.createfmt(SInValidFLoat,[S]);
end;


Function TryStrToCurr(Const S : String; Out Value: Currency): Boolean;
Begin
  Result := InternalTextToFloat(S, Value, fvCurrency, DefaultFormatSettings);
End;


function TryStrToCurr(const S: string;Out Value : Currency; Const FormatSettings: TFormatSettings): Boolean;
Begin
  Result := InternalTextToFloat(S, Value, fvCurrency,FormatSettings);
End;


function StrToCurrDef(const S: string; Default : Currency): Currency;
begin
  if not InternalTextToFloat(S, Result, fvCurrency, DefaultFormatSettings) then
    Result:=Default;
end;

function StrToCurrDef(const S: string; Default : Currency; Const FormatSettings: TFormatSettings): Currency;
begin
  if not InternalTextToFloat(S, Result, fvCurrency,FormatSettings) then
    Result:=Default;
end;

function AnsiDequotedStr(const S: string; AQuote: Char): string;

var p : PChar;

begin
  p:=PChar(pointer(s)); // work around CONST. Ansiextract is safe for nil
  result:=AnsiExtractquotedStr(p,AQuote);
end;

function StrToBool(const S: string): Boolean;
begin
  if not(TryStrToBool(S,Result,DefaultFormatSettings)) then
    Raise EConvertError.CreateFmt(SInvalidBoolean,[S]);
end;

function StrToBool(const S: string; const FormatSettings: TFormatSettings): Boolean;
begin
  if not(TryStrToBool(S,Result,FormatSettings)) then
    Raise EConvertError.CreateFmt(SInvalidBoolean,[S]);
end;

procedure CheckBoolStrs;
begin
    If Length(TrueBoolStrs)=0 then
      begin
        SetLength(TrueBoolStrs,1);
        TrueBoolStrs[0]:='True';
      end;
    If Length(FalseBoolStrs)=0 then
      begin
        SetLength(FalseBoolStrs,1);
        FalseBoolStrs[0]:='False';
      end;
end;


function BoolToStr(B: Boolean;UseBoolStrs:Boolean=False): string;
begin
 if UseBoolStrs Then
  begin
    CheckBoolStrs;
    if B then
      Result:=TrueBoolStrs[0]
    else
      Result:=FalseBoolStrs[0];
  end
 else
  If B then
    Result:='-1'
  else
    Result:='0';
end;

// from textmode IDE util funcs.
function BoolToStr(B: boolean; const TrueS, FalseS: string): string;
begin
  if B then Result:=TrueS else BoolToStr:=FalseS;
end;

function StrToBoolDef(const S: string; Default: Boolean): Boolean;
begin
  if not(TryStrToBool(S,Result)) then
    Result:=Default;
end;

function StrToBoolDef(const S: string; Default: Boolean; const FormatSettings: TFormatSettings): Boolean;
begin
  if not(TryStrToBool(S,Result,FormatSettings)) then
    Result:=Default;
end;

function TryStrToBool(const S: string; out Value: Boolean): Boolean;

begin
  Result:=TryStrToBool(S,Value,DefaultFormatSettings);
end;

function TryStrToBool(const S: string; out Value: Boolean; const FormatSettings: TFormatSettings): Boolean;
Var
  Temp : String;
  I    : Longint;
  D : Double;
  Code: word;
begin
  Temp:=upcase(S);
  Val(temp,D,code);
  Result:=true;
  If (Code=0) or TryStrToFloat(S,D,FormatSettings) then
    Value:=(D<>0.0)
  else
    begin
      CheckBoolStrs;
      for I:=low(TrueBoolStrs) to High(TrueBoolStrs) do
        if Temp=upcase(TrueBoolStrs[I]) then
          begin
            Value:=true;
            exit;
          end;
      for I:=low(FalseBoolStrs) to High(FalseBoolStrs) do
        if Temp=upcase(FalseBoolStrs[I]) then
          begin
            Value:=false;
            exit;
          end;
      Result:=false;
    end;
end;


Function FloatToTextFmt(Buffer: PChar; Value: Extended; format: PChar): Integer;

begin
  Result:=FloatToTextFmt(Buffer,Value,Format,DefaultFormatSettings);
end;

{$MACRO ON}
{$define FPChar:=PAnsiChar}
{$define FChar:=AnsiChar}
{$define FString:=AnsiString}

{$I System.SysUtils.FormatFloat.inc}
{$undef FPChar}
{$undef FChar}
{$undef FString}

{$MACRO ON}
{$define FPChar:=PWideChar}
{$define FChar:=WideChar}
{$define FString:=UnicodeString}

{$I System.SysUtils.FormatFloat.inc}
{$define FPChar:=PAnsiChar}
{$define FChar:=AnsiChar}
{$define FString:=AnsiString}


Function FloatToTextFmt(Buffer: PChar; Value: Extended; format: PChar; const FormatSettings : TFormatSettings): Integer;

begin
  Result:=IntFloatToTextFmt(Buffer,Value,fvExtended,Format,FormatSettings);
end;

Procedure FloatToDecimal(Out Result: TFloatRec; const Value; ValueType: TFloatValue; Precision, Decimals : integer);
var
  Buffer: String[254];  //Though str func returns only 25 chars, this might change in the future
  InfNan: string[3];
  N, L, Start, C, ExpIdx, ExponentSign: Integer;
  GotNonZeroBeforeDot, BeforeDot : boolean;
  Power: Integer;
  Number: Double;
  Shown: QWord;

begin
  if not (ValueType in [fvCurrency, fvComp]) then
    begin
      { a Double or a Single: what is shown of it is ruled in System.Internal.FloatText, as for FloatToStrF }
      if ValueType = fvSingle then
        Number := Single(Value)
{$ifdef FPC_HAS_TYPE_EXTENDED}
      else if ValueType = fvExtended then
        Number := Extended(Value)
{$endif}
      else
        Number := Double(Value);
      Result.Digits[0] := #0;
      Result.Exponent := 0;
      Result.Negative := Number < 0;
      Shown := PQWord(@Number)^ and $7FFFFFFFFFFFFFFF;
      if Shown >= $7FF0000000000000 then
        begin
          if Shown = $7FF0000000000000 then
            Result.Exponent := 32767
          else
            begin
              Result.Exponent := -32768;
              Result.Negative := False;
            end;
          exit;
        end;
      Shown := ShownDecimal(Number, ValueType = fvSingle, Precision, Decimals, Power);
      { nothing, or a value the decimals round away (1E-17 to 6 places): no digits }
      if Shown = 0 then
        exit;
      { without the zeros at the end }
      while Shown mod 10 = 0 do
        begin
          Shown := Shown div 10;
          Inc(Power);
        end;
      Str(Shown, Buffer);
      N := Length(Buffer);
      Move(Buffer[1], Result.Digits[0], N);
      Result.Digits[N] := #0;
      Result.Exponent := N + Power;
      exit;
    end;

  case ValueType of
    fvCurrency:
      Str(Currency(Value):25, Buffer);
    fvComp:
      Str(Currency(Value):23, Buffer);
  end;

  N := 1;
  L := Byte(Buffer[0]);
  while Buffer[N]=' ' do
    Inc(N);
  Result.Negative := (Buffer[N] = '-');
  if Result.Negative then
    Inc(N)
  else if (Buffer[N] = '+') then
    inc(N);
  { special cases for Inf and Nan }
  if (L>=N+2) then
    begin
      InfNan:=copy(Buffer,N,3);
      if (InfNan='Inf') then
        begin
          Result.Digits[0]:=#0;
          Result.Exponent:=32767;
          exit
        end;
      if (InfNan='Nan') then
        begin
          Result.Digits[0]:=#0;
          Result.Exponent:=-32768;
          exit
        end;
    end;
  Start := N;  //Start of digits
  Result.Exponent := 0; BeforeDot := true;
  GotNonZeroBeforeDot := false;
  while (L>=N) and (Buffer[N]<>'E') do
    begin
      if Buffer[N]='.' then
        BeforeDot := false
      else
        begin
          if BeforeDot then
            begin  // Currently this is always 1 AnsiChar
              Inc(Result.Exponent);
              Result.Digits[N-Start] := Buffer[N];
              if Buffer[N] <> '0' then
                GotNonZeroBeforeDot := true;
            end
          else
            Result.Digits[N-Start-1] := Buffer[N]
        end;
      Inc(N);
    end;
  Inc(N); // Pass through 'E'
  if N<=L then
    begin
      // Scan with a dedicated index: N must stay just past 'E', the digit
      // count below is computed from it.
      ExpIdx := N;
      ExponentSign := 1;
      if Buffer[ExpIdx] = '-' then
        begin
          ExponentSign := -1;
          Inc(ExpIdx);
        end
      else if Buffer[ExpIdx] = '+' then
        Inc(ExpIdx);
      C := 0;
      while (ExpIdx <= L) and (Buffer[ExpIdx] in ['0'..'9']) do
        begin
          C := C * 10 + Ord(Buffer[ExpIdx]) - Ord('0');
          Inc(ExpIdx);
        end;
      Inc(Result.Exponent, ExponentSign * C);
    end;
  // Calculate number of digits we have from str
  if BeforeDot then
    N := N - Start - 1
  else
    N := N - Start - 2;
  L := SizeOf(Result.Digits);
  if N<L then
    FillChar(Result.Digits[N], L-N, '0');  //Zero remaining space
  if Decimals + Result.Exponent < Precision Then //After this it is the same as in FloatToDecimal
    N := Decimals + Result.Exponent
  Else
    N := Precision;
  if N >= L Then
    N := L-1;
  if N = 0 Then
    begin
      if Result.Digits[0] >= '5' Then
        begin
          Result.Digits[0] := '1';
          Result.Digits[1] := #0;
          Inc(Result.Exponent);
        end
      Else
        Result.Digits[0] := #0;
    end  //N=0
  Else if N > 0 Then
    begin
      if Result.Digits[N] >= '5' Then
        begin
          Repeat
            Result.Digits[N] := #0;
            Dec(N);
            Inc(Result.Digits[N]);
          Until (N = 0) Or (Result.Digits[N] < ':');
          If Result.Digits[0] = ':' Then
            begin
              Result.Digits[0] := '1';
              Inc(Result.Exponent);
            end;
        end
      Else
        begin
          Result.Digits[N] := '0';
          While (N > -1) And (Result.Digits[N] = '0') Do
            begin
              Result.Digits[N] := #0;
              Dec(N);
            end;
        end;
      end //N>0
  Else
    Result.Digits[0] := #0;
  if (Result.Digits[0] = #0) and
     not GotNonZeroBeforeDot then
    begin
      Result.Exponent := 0;
      Result.Negative := False;
    end
  else if Result.Digits[0] = #0 then
    { a value the decimals round away (1E-17 to 6 places): no digits, its exponent is a zero's - left at -16,
      FormatFloat('0.######') wrote the optional places as zeros (0.000000 for 0, as Delphi writes) }
    Result.Exponent := 0;
end;


Procedure FloatToDecimal(Out Result: TFloatRec; Value: Extended; Precision, Decimals : integer);

begin
  FloatToDecimal(Result,Value,fvExtended,Precision,Decimals);
end;

Function FormatFloat(Const Format : String; Value : Extended; Const FormatSettings: TFormatSettings) : String;

Var
  buf : Array[0..1024] of Char;
  Len: Integer;

Begin
  Len:=FloatToTextFmt(PChar(@Buf[0]),Value,PChar(Format),FormatSettings);
  Buf[Len]:=#0;
  Result:=StrPas(Pchar(@Buf[0]));
End;

Function FormatFloat(Const format: String; Value: Extended): String;

begin
  Result:=FormatFloat(Format,Value,DefaultFormatSettings);
end;

type
  TNumberFormat = record
    { the section: 0-based places in the format, the end not included }
    First, Last: Integer;
    { placeholders before and after the point }
    Whole, Fraction: Integer;
    { from this many places before the point on a missing digit is a 0; the same after the point }
    WholeZeros, FractionZeros: Integer;
    Grouped, Scientific: Boolean;
    ExponentDigits: Integer;
  end;

{ the section of AFormat with this number, from 0 (above, below, nothing); False: there is none, or it is empty }
function FindFormatSection(const AFormat: string; ANumber: Integer; out ASection: TNumberFormat): Boolean;
var
  Quote, Current: Char;
  I, Number, Start: Integer;
begin
  ASection := Default(TNumberFormat);
  Quote := #0;
  Number := 0;
  Start := 0;
  for I := 0 to Length(AFormat) do
  begin
    Current := #0;
    if I < Length(AFormat) then
      Current := AFormat[I + 1];
    if (I < Length(AFormat)) and (Quote <> #0) then
    begin
      if Current = Quote then
        Quote := #0;
    end
    else if (Current = '"') or (Current = '''') then
      Quote := Current
    else if (I = Length(AFormat)) or (Current = ';') then
    begin
      if Number = ANumber then
      begin
        ASection.First := Start;
        ASection.Last := I;
        Exit(I > Start);
      end;
      Inc(Number);
      Start := I + 1;
    end;
  end;
  Result := False;
end;

procedure ReadFormatSection(const AFormat: string; var ASection: TNumberFormat);
var
  Quote, Current: Char;
  PastPoint: Boolean;
  I: Integer;
begin
  Quote := #0;
  PastPoint := False;
  I := ASection.First;
  while I < ASection.Last do
  begin
    Current := AFormat[I + 1];
    if Quote <> #0 then
    begin
      if Current = Quote then
        Quote := #0;
    end
    else
      case Current of
        '"', '''':
          Quote := Current;
        '.':
          PastPoint := True;
        ',':
          ASection.Grouped := True;
        '0', '#':
          if PastPoint then
          begin
            Inc(ASection.Fraction);
            if Current = '0' then
              ASection.FractionZeros := ASection.Fraction;
          end
          else
          begin
            Inc(ASection.Whole);
            if ASection.WholeZeros > 0 then
              Inc(ASection.WholeZeros)
            else if Current = '0' then
              ASection.WholeZeros := 1;
          end;
        'e', 'E':
          begin
            { E+0 and E-0; anything else after an E is written as it is }
            Inc(I);
            if I + 1 < ASection.Last then
            begin
              ASection.Scientific := (AFormat[I + 1] = '+') or (AFormat[I + 1] = '-');
              if ASection.Scientific then
                while (I + 1 < ASection.Last) and (AFormat[I + 2] = '0') do
                begin
                  Inc(ASection.ExponentDigits);
                  Inc(I);
                end;
            end;
          end;
      end;
    Inc(I);
  end;
  if ASection.ExponentDigits > 4 then
    ASection.ExponentDigits := 4;
end;

{ ADigits stand after the point, moved by APoint: 0.ADigits * 10^APoint. ACount of them are kept, from AFirst on. They are
  rounded in ABuffer when it is enough, in AText when not }
procedure RoundDigits(var ADigits: PChar; var ACount, APoint: Integer; AKept: Integer; ABuffer: PChar; ARoom: Integer;
  var AText: string);
var
  Up: Boolean;
begin
  if AKept < ACount then
  begin
    Up := (AKept >= 0) and (ADigits[AKept] >= '5');
    if AKept < 0 then
      AKept := 0;
    ACount := AKept;
    if Up then
    begin
      while (ACount > 0) and (ADigits[ACount - 1] = '9') do
        Dec(ACount);
      if ACount >= ARoom then
      begin
        SetLength(AText, ACount);
        ABuffer := PChar(AText);
      end;
      if ACount > 0 then
      begin
        Move(ADigits^, ABuffer^, ACount * SizeOf(Char));
        ABuffer[ACount - 1] := Char(Ord(ABuffer[ACount - 1]) + 1);
      end
      else
      begin
        ABuffer[0] := '1';
        ACount := 1;
        Inc(APoint);
      end;
      ADigits := ABuffer;
    end;
  end;
  while (ACount > 0) and (ADigits[ACount - 1] = '0') do
    Dec(ACount);
end;

function FormatDecimalDigits(const AFormat: string; ADigits: PChar; ACount, AExponent: Integer; ANegative: Boolean;
  const ASettings: TFormatSettings): string;
const
  Room = 256;
var
  Section: TNumberFormat;
  { what is written, and what it is written with: no memory is asked for but that of the result }
  Buffer, Rounding: array[0..Room - 1] of Char;
  Long, LongRounding: string;
  Text, Mask: PChar;
  Written, Needed: Integer;
  { the place before the point the next digit has, 0 and below: after it }
  Place: Integer;
  Separator, Quote, Current, Sign: Char;
  Point, Number, Before, Shift, Extra, I, Index, Power, Kept: Integer;
  PowerDigits: string;

  procedure Put(AChar: Char); inline;
  begin
    Text[Written] := AChar;
    Inc(Written);
  end;

  { a placeholder at Place has something to write }
  function PutsZero(AIndex: Integer): Boolean; inline;
  begin
    if Place > 0 then
      Result := (Place <= Before) or (Place <= Section.WholeZeros)
    else
      Result := (AIndex <= ACount) or (1 - Place <= Section.FractionZeros);
  end;

  procedure PutDigit(ADigit: Char);
  begin
    if Place = 0 then
      Put(ASettings.DecimalSeparator);
    Put(ADigit);
    Dec(Place);
    if (Separator <> #0) and (Place > 0) and (Place mod 3 = 0) then
      Put(Separator);
  end;

  procedure Reserve(ACount: Integer);
  begin
    Text := @Buffer[0];
    if ACount > Room then
    begin
      SetLength(Long, ACount);
      Text := PChar(Long);
    end;
  end;

begin
  { 0.Digits * 10^Point, without zeros at either end }
  while (ACount > 0) and (ADigits^ = '0') do
  begin
    Inc(ADigits);
    Dec(ACount);
  end;
  Point := ACount + AExponent;
  RoundDigits(ADigits, ACount, Point, ACount, @Rounding[0], Room, LongRounding);
  Written := 0;

  Number := 0;
  if ACount = 0 then
    Number := 2
  else if ANegative then
    Number := 1;
  if not FindFormatSection(AFormat, Number, Section) then
  begin
    Number := 0;
    if not FindFormatSection(AFormat, 0, Section) then
    begin
      { no format: the number }
      if ACount = 0 then
        Exit('0');
      Reserve(ACount + Abs(Point) + 3);
      if ANegative then
        Put('-');
      if Point <= 0 then
      begin
        Put('0');
        Put(ASettings.DecimalSeparator);
        for I := Point to -1 do
          Put('0');
      end;
      for I := 0 to ACount - 1 do
      begin
        if (I = Point) and (I > 0) then
          Put(ASettings.DecimalSeparator);
        Put(ADigits[I]);
      end;
      for I := ACount to Point - 1 do
        Put('0');
      SetString(Result, Text, Written);
      Exit;
    end;
  end;

  ReadFormatSection(AFormat, Section);
  if ACount = 0 then
    Point := 0;
  Kept := Section.Fraction + Point;
  if Section.Scientific then
    Kept := Section.Fraction + Section.Whole;
  RoundDigits(ADigits, ACount, Point, Kept, @Rounding[0], Room, LongRounding);
  if ACount = 0 then
    Point := 0;

  { how far the digits go before the point; those the format has no place for come with its first }
  Before := 0;
  if Section.Scientific then
    Before := Section.Whole
  else if Point > 0 then
    Before := Point;
  Shift := 0;
  if not Section.Scientific then
    Shift := Before - Point;
  Place := Section.Whole;
  if Before > Place then
    Place := Before;
  Extra := Place - Section.Whole;
  Separator := #0;
  if Section.Grouped then
    Separator := ASettings.ThousandSeparator;

  { every letter of the section, a separator with each digit, and the sign, the point and an exponent }
  Needed := (Section.Last - Section.First) + 2 * (Place + Section.Fraction) + 24;
  Reserve(Needed);
  if ANegative and (Number = 0) and (ACount > 0) then
    Put('-');

  Mask := PChar(AFormat);
  Quote := #0;
  I := Section.First;
  while I < Section.Last do
  begin
    Current := Mask[I];
    if Quote <> #0 then
    begin
      if Current = Quote then
        Quote := #0
      else
        Put(Current);
    end
    else
      case Current of
        '"', '''':
          Quote := Current;
        '.', ',':
          ;
        '0', '#':
          repeat
            { the digit of this place, from 1 }
            Index := Before - Place + 1 - Shift;
            if (Place <= Before) and (Index >= 1) and (Index <= ACount) then
              PutDigit(ADigits[Index - 1])
            else if PutsZero(Index) then
              PutDigit('0')
            else
              Dec(Place);
            Dec(Extra);
          until Extra < 0;
        'e', 'E':
          begin
            Put(Current);
            Inc(I);
            if I < Section.Last then
            begin
              Sign := Mask[I];
              if not Section.Scientific then
                Put(Sign)
              else if (Sign = '+') or (Sign = '-') then
              begin
                Power := 0;
                if ACount > 0 then
                  Power := Point - Section.Whole;
                if Power < 0 then
                  Put('-')
                else if Sign = '+' then
                  Put('+');
                PowerDigits := IntToStr(Abs(Power));
                for Index := Length(PowerDigits) + 1 to Section.ExponentDigits do
                  Put('0');
                for Index := 1 to Length(PowerDigits) do
                  Put(PowerDigits[Index]);
                while (I + 1 < Section.Last) and (Mask[I + 1] = '0') do
                  Inc(I);
              end;
            end;
          end;
      else
        Put(Current);
      end;
    Inc(I);
  end;
  SetString(Result, Text, Written);
end;

function FormatDecimalDigits(const AFormat, ADigits: string; AExponent: Integer; ANegative: Boolean;
  const ASettings: TFormatSettings): string;
begin
  Result := FormatDecimalDigits(AFormat, PChar(ADigits), Length(ADigits), AExponent, ANegative, ASettings);
end;

Function FormatCurr(const Format: string; Value: Currency; Const FormatSettings: TFormatSettings): string;
var
  Scaled: Int64;
  Rest: UInt64;
  Digits: array[0..23] of Char;
  First: Integer;
begin
  { by its digits: as a Double an amount of more than 15 is another one }
  Scaled := PInt64(@Value)^;
  Rest := UInt64(Scaled);
  if Scaled < 0 then
    Rest := UInt64(not Scaled) + 1;
  First := Length(Digits);
  while Rest > 0 do
  begin
    Dec(First);
    Digits[First] := Char(Ord('0') + Rest mod 10);
    Rest := Rest div 10;
  end;
  Result := FormatDecimalDigits(Format, @Digits[First], Length(Digits) - First, -4, Scaled < 0, FormatSettings);
end;

function FormatCurr(const Format: string; Value: Currency): string;

begin
  Result:=FormatCurr(Format,Value,DefaultFormatSettings);
end;


{==============================================================================}
{   extra functions                                                            }
{==============================================================================}

{   LeftStr returns Count left-most characters from S }

function LeftStr(const S: string; Count: integer): string;
begin
  result := Copy(S, 1, Count);
end ;

{ RightStr returns Count right-most characters from S }

function RightStr(const S: string; Count: integer): string;
begin
   If Count>Length(S) then
     Count:=Length(S);
   result := Copy(S, 1 + Length(S) - Count, Count);
end;

{    BCDToInt converts the BCD value Value to an integer   }

function BCDToInt(Value: integer): integer;
var i, j, digit: integer;
begin
result := 0;
j := 1;

for i := 0 to SizeOf(Value) shl 1 - 1 do begin
   digit := Value and 15;

   if digit > $9 then
   begin
       if i = 0 then
       begin
           if digit in [$B, $D] then j := -1
       end
       else raise EConvertError.createfmt(SInvalidBCD,[Value]);
   end
   else
   begin
      result := result + j * digit;
      j := j * 10;
      end ;
   Value := Value shr 4;
   end ;
end ;

Function LastDelimiter(const Delimiters, S: string): SizeInt;
var
  chs: TSysCharSet;
  I: SizeInt;

begin
  chs := [];
  for I := 1 to Length(Delimiters) do
    Include(chs, Delimiters[I]);
  Result:=Length(S);
  While (Result>0) and not (S[Result] in chs) do
    Dec(Result);
end;

{$macro on}
{$define INSTRINGREPLACE}
{$define SRString:=AnsiString}
{$define SRUpperCase:=AnsiUppercase}
{$define SRPCHAR:=PAnsiChar}
{$define SRCHAR:=AnsiChar}
{$define SRINDEXCHAR:=IndexByte}
{$define SRCOMPARECHAR:=CompareByte}

Function StringReplace(const S, OldPattern, NewPattern: Ansistring;  Flags: TReplaceFlags): Ansistring;

Var
  C : Integer;

begin
  Result:=StringReplace(S,OldPattern,NewPattern,Flags,C);
end;

function StringReplace(const S, OldPattern, NewPattern: Ansistring;  Flags: TReplaceFlags; Out aCount : Integer): Ansistring;

{$i System.SysUtils.StringReplace.inc}

{$undef INSTRINGREPLACE}
{$undef SRString}
{$undef SRUpperCase}
{$undef SRPCHAR}
{$undef SRCHAR}
{$undef SRINDEXCHAR}
{$undef SRCOMPARECHAR}

Function IsDelimiter(const Delimiters, S: string; Index: SizeInt): Boolean;

begin
  Result:=False;
  If (Index>0) and (Index<=Length(S)) then
    Result:=Pos(S[Index],Delimiters)<>0; // Note we don't do MBCS yet
end;

Function ByteToCharLen(const S: string; MaxLen: SizeInt): SizeInt;

begin
  Result:=Length(S);
  If Result>MaxLen then
    Result:=MaxLen;
end;

Function ByteToCharIndex(const S: string; Index: SizeInt): SizeInt;

begin
  Result:=Index;
end;


Function CharToByteLen(const S: string; MaxLen: SizeInt): SizeInt;

begin
  Result:=Length(S);
  If Result>MaxLen then
    Result:=MaxLen;
end;

Function CharToByteIndex(const S: string; Index: SizeInt): SizeInt;

begin
  Result:=Index;
end;

Function ByteType(const S: string; Index: SizeUInt): TMbcsByteType;

begin
  Result:=mbSingleByte;
end;


Function StrByteType(Str: PAnsiChar; Index: SizeUInt): TMbcsByteType;
begin
  Result:=mbSingleByte;
end;


Function StrByteType(Str: PWideChar; Index: Cardinal): TMbcsByteType;
begin
  Result:=mbSingleByte;
  { there is no character before the first }
  if Index=0 then
    exit;
  case Str[Index-1] of
    #$D800..#$DBFF: Result:=mbLeadByte;
    #$DC00..#$DFFF: Result:=mbTrailByte;
  end;
end;


Function StrCharLength(const Str: PAnsiChar): SizeInt;
begin
  result:=widestringmanager.CharLengthPCharProc(Str);
end;


function StrNextChar(const Str: PAnsiChar): PAnsiChar;
begin
  result:=Str+StrCharLength(Str);
end;


{ a high surrogate and the low one after it }
function IsPairAt(Str: PWideChar): Boolean; inline;
begin
  Result:=(Str[0]>=#$D800) and (Str[0]<=#$DBFF) and (Str[1]>=#$DC00) and (Str[1]<=#$DFFF);
end;


Function StrCharLength(const Str: PWideChar): Integer;
begin
  if IsPairAt(Str) then
    Result:=2*SizeOf(WideChar)
  else
    Result:=SizeOf(WideChar);
end;


function StrNextChar(const Str: PWideChar): PWideChar;
begin
  Result:=Str;
  if IsPairAt(Str) then
    Inc(Result,2)
  { not past the end }
  else if Str^<>#0 then
    Inc(Result);
end;



function FindCmdLineSwitch(const Switch: string; var Value: string; IgnoreCase: Boolean = True; const SwitchTypes: TCmdLineSwitchTypes = [clstValueNextParam, clstValueAppended]): Boolean;

const
  SwitchChars = ['-','/'];

Var
  I,L,SL : Integer;
  S,T,R : String;

begin
  Result:=False;
  S:=Switch;
  If IgnoreCase then
    S:=UpperCase(S);
  SL:=Length(S);
  I:=ParamCount;
  While (Not Result) and (I>0) do
    begin
    L:=Length(Paramstr(I));
    If (L>0) and (ParamStr(I)[1] in SwitchChars) then
      begin
      T:=Copy(ParamStr(I),2,SL);
      If IgnoreCase then
        T:=UpperCase(T);
      R:=Copy(ParamStr(I),2+SL);
      Result:=(S=T);
      end;
    If Result then
      begin
      if clstValueAppended in SwitchTypes then
        begin
        if (R<>'') and (R[1]=':') then
          Delete(R,1,1);
        Value:=R;
        end;
      if (R='') and (clstValueNextParam in SwitchTypes) then
        begin
        if (I<ParamCount) then
          Value:=Paramstr(I+1);
        end;
      end;
    Dec(i);
    end;
end;

Function FindCmdLineSwitch(const Switch: string; const Chars: TSysCharSet;IgnoreCase: Boolean): Boolean;

Var
  I,L : Integer;
  S,T : String;

begin
  Result:=False;
  S:=Switch;
  If IgnoreCase then
    S:=UpperCase(S);
  I:=ParamCount;
  While (Not Result) and (I>0) do
    begin
    L:=Length(Paramstr(I));
    If (L>0) and (ParamStr(I)[1] in Chars) then
      begin
      T:=Copy(ParamStr(I),2,L-1);
      If IgnoreCase then
        T:=UpperCase(T);
      Result:=S=T;
      end;
    Dec(i);
    end;
end;

Function FindCmdLineSwitch(const Switch: string; IgnoreCase: Boolean): Boolean;

begin
  Result:=FindCmdLineSwitch(Switch,SwitchChars,IgnoreCase);
end;

Function FindCmdLineSwitch(const Switch: string): Boolean;

begin
  Result:=FindCmdLineSwitch(Switch,SwitchChars,False);
end;

function WrapText(const Line, BreakStr: string; const BreakChars: TSysCharSet;  MaxCol: Integer): string;

const
  Quotes = ['''', '"'];

Var
  L : String;
  C,LQ,BC : AnsiChar;
  P,BLen,Len : Integer;
  HB,IBC : Boolean;

begin
  Result:='';
  L:=Line;
  Blen:=Length(BreakStr);
  If (BLen>0) then
    BC:=BreakStr[1]
  else
    BC:=#0;
  Len:=Length(L);
  While (Len>0) do
    begin
    P:=1;
    LQ:=#0;
    HB:=False;
    IBC:=False;
    While ((P<=Len) and ((P<=MaxCol) or not IBC)) and ((LQ<>#0) or Not HB) do
      begin
      C:=L[P];
      If (C=LQ) then
        LQ:=#0
      else If (C in Quotes) then
        LQ:=C;
      If (LQ<>#0) then
        Inc(P)
      else
        begin
        HB:=((C=BC) and (BreakStr=Copy(L,P,BLen)));
        If HB then
          Inc(P,Blen)
        else
          begin
          If (P>=MaxCol) then
            IBC:=C in BreakChars;
          Inc(P);
          end;
        end;
//      Writeln('"',C,'" : IBC : ',IBC,' HB  : ',HB,' LQ  : ',LQ,' P>MaxCol : ',P>MaxCol);
      end;
    Result:=Result+Copy(L,1,P-1);
    Delete(L,1,P-1);
    Len:=Length(L);
    If (Len>0) and Not HB then
      Result:=Result+BreakStr;
    end;
end;

function WrapText(const Line: string; MaxCol: Integer): string;
begin
  Result:=WrapText(Line,sLineBreak, [' ', '-', #9], MaxCol);
end;


{$ifndef FPC_NOGENERICANSIROUTINES}
{
   Case Translation Tables
   Can be used in internationalization support.

   Although these tables can be obtained through system calls
cd    it is better to not use those, since most implementation are not 100%
   WARNING:
   before modifying a translation table make sure that the current codepage
   of the OS corresponds to the one you make changes to
}



const

   { upper case translation table for character set ISO 8859/1  Latin 1  }
   CPISO88591UCT: array[192..255] of AnsiChar =
   ( #192, #193, #194, #195, #196, #197, #198, #199,
     #200, #201, #202, #203, #204, #205, #206, #207,
     #208, #209, #210, #211, #212, #213, #214, #215,
     #216, #217, #218, #219, #220, #221, #222, #223,
     #192, #193, #194, #195, #196, #197, #198, #199,
     #200, #201, #202, #203, #204, #205, #206, #207,
     #208, #209, #210, #211, #212, #213, #214, #247,
     #216, #217, #218, #219, #220, #221, #222, #89 );

   { lower case translation table for character set ISO 8859/1  Latin 1  }
   CPISO88591LCT: array[192..255] of AnsiChar =
   ( #224, #225, #226, #227, #228, #229, #230, #231,
     #232, #233, #234, #235, #236, #237, #238, #239,
     #240, #241, #242, #243, #244, #245, #246, #215,
     #248, #249, #250, #251, #252, #253, #254, #223,
     #224, #225, #226, #227, #228, #229, #230, #231,
     #232, #233, #234, #235, #236, #237, #238, #239,
     #240, #241, #242, #243, #244, #245, #246, #247,
     #248, #249, #250, #251, #252, #253, #254, #255 );

{$endif FPC_NOGENERICANSIROUTINES}

function sscanf(const s: string; const fmt : string;const Pointers : array of Pointer) : Integer;
  var
    i,j,n,m : SizeInt;
    s1      : string;

  function GetInt(unsigned : boolean=false) : Integer;
    begin
      s1 := '';
      while (Length(s) > n) and (s[n] = ' ') do
        inc(n);
      { read sign }
      if (Length(s)>= n) and (s[n] in ['+', '-']) then
        begin
          { don't accept - when reading unsigned }
          if unsigned and (s[n]='-') then
            begin
              result:=length(s1);
              exit;
            end
          else
            begin
              s1:=s1+s[n];
              inc(n);
            end;
        end;
      { read numbers }
      while (Length(s) >= n) and
            (s[n] in ['0'..'9']) do
        begin
          s1 := s1+s[n];
          inc(n);
        end;
      Result := Length(s1);
    end;


  function GetFloat : Integer;
    begin
      s1 := '';
      while (Length(s) > n) and (s[n] = ' ')  do
        inc(n);
      while (Length(s) >= n) and
            (((s[n] >= '0') and (s[n] <= '9')) or (s[n] = '+') or
             (s[n] = '-') or (s[n] = FormatSettings.DecimalSeparator) or
             (s[n] = 'e') or (s[n] = 'E')) do
        begin
          s1 := s1+s[n];
          inc(n);
        end;
      Result := Length(s1);
    end;


  function GetString : Integer;
    begin
      s1 := '';
      while (Length(s) > n) and (s[n] = ' ') do
        inc(n);
      while (Length(s) >= n) and (s[n] <> ' ')do
        begin
          s1 := s1+s[n];
          inc(n);
        end;
      Result := Length(s1);
    end;


  function ScanStr(c : AnsiChar) : Boolean;
    begin
      while (Length(s) > n) and (s[n] <> c) do
        inc(n);
      inc(n);
      If (n <= Length(s)) then
        Result := True
      else
        Result := False;
    end;


  function GetFmt : Integer;
    begin
      Result := -1;
      while true do
        begin

          while (Length(fmt) > m) and (fmt[m] = ' ') do
            inc(m);

          if (m >= Length(fmt)) then
            break;

          if (fmt[m] = '%') then
            begin
              inc(m);
              case fmt[m] of
                'd':
                  Result:=vtInteger;
                'f':
                  Result:=vtExtended;
                's':
                  Result:=vtString;
                'c':
                  Result:=vtChar;
                else
                  raise EFormatError.CreateFmt(SInvalidFormat,[fmt]);
              end;
              inc(m);
              break;
            end;

          if not(ScanStr(fmt[m])) then
            break;
          inc(m);
        end;
    end;


  begin
    n := 1;
    m := 1;
    Result := 0;

    for i:=0 to High(Pointers) do
      begin
        j := GetFmt;
        case j of
          vtInteger :
            begin
              if GetInt>0 then
                begin
                  pLongint(Pointers[i])^:=StrToInt(s1);
                  inc(Result);
                end
              else
                break;

            end;

          vtchar :
            begin
              if Length(s)>n then
                begin
                  PChar(Pointers[i])^:=s[n];
                  inc(n);
                  inc(Result);
                end
              else
                break;

            end;

          vtExtended :
            begin
              if GetFloat>0 then
                begin
                  pextended(Pointers[i])^:=StrToFloat(s1);
                  inc(Result);
                end
              else
                break;
            end;

          vtString :
            begin
              if GetString > 0 then
                begin
                  pstring(Pointers[i])^:=s1;
                  inc(Result);
                end
              else
                break;
            end;
          else
            break;
        end;
      end;
   end;

{$macro on}
// Ansi version declaration
{$UNDEF SBUNICODE}
{$define SBChar:=AnsiChar}
{$define SBString:=AnsiString}
{$define TSBCharArray:=Array of SBChar}
{$define PSBChar:=PAnsiChar}
{$define SBRAWString:=RawByteString}
{$define TGenericStringBuilder:=TAnsiStringBuilder}

{$i System.SysUtils.StringBuilder.inc}
{$undef SBChar}
{$undef SBString}
{$undef TSBCharArray}
{$undef PSBChar}
{$undef SBRAWString}
{$undef TGenericStringBuilder}

// Unicode version declaration

{$define SBUNICODE}
{$define SBChar:=WideChar}
{$define SBString:=UnicodeString}
{$define TSBCharArray:=Array of SBChar}
{$define PSBChar:=PWideChar}
{$define SBRAWString:=UnicodeString}
{$define TGenericStringBuilder:=TUnicodeStringBuilder}
{$i System.SysUtils.StringBuilder.inc}
{$undef SBChar}
{$undef SBString}
{$undef TSBCharArray}
{$undef PSBChar}
{$undef SBRAWString}
{$undef TGenericStringBuilder}
{$undef SBUNICODE}

  { Read date & Time function implementations }
  {
    *********************************************************************
    Copyright (C) 1997, 1998 Gertjan Schouten

    See the file COPYING.FPC, included in this distribution,
    for details about the copyright.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

 **********************************************************************

    System Utilities For Free Pascal
}

{==============================================================================}
{   internal functions                                                         }
{==============================================================================}

Function DoEncodeDate(Year, Month, Day: Word): longint;

Var
  D : TDateTime;

begin
  If TryEncodeDate(Year,Month,Day,D) then
    Result:=Trunc(D)
  else
    Result:=0;
end;

function DoEncodeTime(Hour, Minute, Second, MilliSecond: word): TDateTime;

begin
  If not TryEncodeTime(Hour,Minute,Second,MilliSecond,Result) then
    Result:=0;
end;

{==============================================================================}
{   Public functions                                                           }
{==============================================================================}

{   ComposeDateTime converts a Date and a Time into one TDateTime   }
function ComposeDateTime(Date,Time : TDateTime) : TDateTime;

begin
  if Date < 0 then Result := trunc(Date) - Abs(frac(Time))
  else Result := trunc(Date) + Abs(frac(Time));
end;

{   DateTimeToTimeStamp converts DateTime to a TTimeStamp   }

function DateTimeToTimeStamp(DateTime: TDateTime): TTimeStamp;

Var
  D : Double;
begin
  D:=DateTime * Single(MSecsPerDay);
  if D<0 then
    D:=D-0.5
  else
    D:=D+0.5;
  result.Time := Abs(Trunc(D)) Mod MSecsPerDay;
  result.Date := DateDelta + Trunc(D) div MSecsPerDay;
end;

{   TimeStampToDateTime converts TimeStamp to a TDateTime value   }

function TimeStampToDateTime(const TimeStamp: TTimeStamp): TDateTime;
begin
  Result := ComposeDateTime(TimeStamp.Date - DateDelta,TimeStamp.Time / MSecsPerDay)
end;

{   MSecsToTimeStamp   }

function MSecsToTimeStamp(MSecs: comp): TTimeStamp;

var
  D1 : Int64;

begin
  D1:=Trunc(msecs);
  Result:=MSecsToTimeStamp(D1);
end;

function MSecsToTimeStamp(MSecs: Double): TTimeStamp;
begin
  Result:=MSecsToTimeStamp(Int64(Trunc(MSecs)));
end;

function MSecsToTimeStamp(MSecs: Int64): TTimeStamp;

begin
  result.Date := MSecs div msecsperday;
  result.Time := MSecs - result.date * msecsperday;
end;

{   TimeStampToMSecs   }

function TimeStampToMSecs(const TimeStamp: TTimeStamp): Int64;
begin
  //  Int64() typecast fixes issues 40522 and 40568 on 32-bit.
  result := TimeStamp.Time + Int64(timestamp.date) * msecsperday;
end;

Function TryEncodeDate(Year,Month,Day : Word; Out Date : TDateTime) : Boolean;

var
  c, ya: cardinal;
begin
  Result:=(Year>0) and (Year<10000) and
          (Month in [1..12]) and
          (Day>0) and (Day<=MonthDays[IsleapYear(Year),Month]);
 If Result then
   begin
     if month > 2 then
      Dec(Month,3)
     else
      begin
        Inc(Month,9);
        Dec(Year);
      end;
     c:= Year DIV 100;
     ya:= Year - 100*c;
     Date := (146097*c) SHR 2 + (1461*ya) SHR 2 + (153*cardinal(Month)+2) DIV 5 + cardinal(Day);
     // Note that this line can't be part of the line above, since TDateTime is
     // signed and c and ya are not
     Date := Date - 693900;
   end
end;

function TryEncodeTime(Hour, Min, Sec, MSec:word; Out Time : TDateTime) : boolean;

begin
  Result:=((Hour<24) and (Min<60) and (Sec<60) and (MSec<1000)) or
    { allow leap second }
    ((Hour=23) and (Min=59) and (Sec=60) and (MSec<1000));
  If Result then
    Time:=TDateTime(cardinal(Hour)*3600000+cardinal(Min)*60000+cardinal(Sec)*1000+MSec)/MSecsPerDay;
end;

{   EncodeDate packs three variables Year, Month and Day into a
    TDateTime value the result is the number of days since 12/30/1899   }

function EncodeDate(Year, Month, Day: word): TDateTime;

begin
  If Not TryEncodeDate(Year,Month,Day,Result) then
    Raise EConvertError.CreateFmt('%d-%d-%d is not a valid date specification',
                              [Year,Month,Day]);
end;

{   EncodeTime packs four variables Hour, Minute, Second and MilliSecond into
    a TDateTime value     }

function EncodeTime(Hour, Minute, Second, MilliSecond:word):TDateTime;

begin
  If not TryEncodeTime(Hour,Minute,Second,MilliSecond,Result) then
    Raise EConvertError.CreateFmt('%d:%d:%d.%d is not a valid time specification',
                              [Hour,Minute,Second,MilliSecond]);
end;


{   DecodeDate unpacks the value Date into three values:
    Year, Month and Day   }

procedure DecodeDate(Date: TDateTime; out Year, Month, Day: word);
var
  ly,ld,lm,j : cardinal;
begin
  if Date <= -datedelta then  // If Date is before 1-1-1 then return 0-0-0
    begin
    Year := 0;
    Month := 0;
    Day := 0;
    end
  else
    begin
    if Date>0 then
      Date:=Date+1/(msecsperday*2)
    else
      Date:=Date-1/(msecsperday*2);
    if Date>MaxDateTime then
      Date:=MaxDateTime;
//       Raise EConvertError.CreateFmt('%f is not a valid TDatetime encoding, maximum value is %f.',[Date,MaxDateTime]);
    j := pred((longint(Trunc(System.Int(Date))) + 693900) SHL 2);
    ly:= j DIV 146097;
    j:= j - 146097 * cardinal(ly);
    ld := j SHR 2;
    j:=(ld SHL 2 + 3) DIV 1461;
    ld:= (cardinal(ld) SHL 2 + 7 - 1461*j) SHR 2;
    lm:=(5 * ld-3) DIV 153;
    ld:= (5 * ld +2 - 153*lm) DIV 5;
    ly:= 100 * cardinal(ly) + j;
    if lm < 10 then
     inc(lm,3)
    else
      begin
        dec(lm,9);
        inc(ly);
      end;
    year:=ly;
    month:=lm;
    day:=ld;
    end;
end;


function DecodeDateFully(const DateTime: TDateTime; out Year, Month, Day, DOW: Word): Boolean;
begin
  DecodeDate(DateTime,Year,Month,Day);
  DOW:=DayOfWeek(DateTime);
  Result:=IsLeapYear(Year);
end;


{   DecodeTime unpacks Time into four values:
    Hour, Minute, Second and MilliSecond    }

procedure DecodeTime(Time: TDateTime; out Hour, Minute, Second, MilliSecond: word);
Var
  l : cardinal;
begin
 l := DateTimeToTimeStamp(Time).Time;
 Hour   := l div 3600000;
 l := l mod 3600000;
 Minute := l div 60000;
 l := l mod 60000;
 Second := l div 1000;
 l := l mod 1000;
 MilliSecond := l;
end;

{   DateTimeToSystemTime converts DateTime value to SystemTime   }

procedure DateTimeToSystemTime(DateTime: TDateTime; out SystemTime: TSystemTime);
begin
  DecodeDateFully(DateTime, SystemTime.Year, SystemTime.Month, SystemTime.Day,SystemTime.DayOfWeek);
  DecodeTime(DateTime, SystemTime.Hour, SystemTime.Minute, SystemTime.Second, SystemTime.MilliSecond);
  Dec(SystemTime.DayOfWeek);
end ;

{   SystemTimeToDateTime converts SystemTime to a TDateTime value   }

function SystemTimeToDateTime(const SystemTime: TSystemTime): TDateTime;
begin
  result := ComposeDateTime(DoEncodeDate(SystemTime.Year, SystemTime.Month, SystemTime.Day),
                            DoEncodeTime(SystemTime.Hour, SystemTime.Minute, SystemTime.Second, SystemTime.MilliSecond));
end ;

{   DayOfWeek returns the Day of the week (sunday is day 1)  }

function DayOfWeek(DateTime: TDateTime): integer;
begin
  Result := 1 + ((Trunc(DateTime) - 1) mod 7);
  If (Result<=0) then
    Inc(Result,7);
end;

{   Date returns the current Date   }

function Date: TDateTime;
var
  SystemTime: TSystemTime;
begin
  GetLocalTime(SystemTime);
  result := DoEncodeDate(SystemTime.Year, SystemTime.Month, SystemTime.Day);
end ;

{   Time returns the current Time   }

function Time: TDateTime;
var
  SystemTime: TSystemTime;
begin
  GetLocalTime(SystemTime);
  Result := DoEncodeTime(SystemTime.Hour,SystemTime.Minute,SystemTime.Second,SystemTime.MilliSecond);
end ;

{   Now returns the current Date and Time    }

function Now: TDateTime;
var
  SystemTime: TSystemTime;
begin
  GetLocalTime(SystemTime);
  result := systemTimeToDateTime(SystemTime);
end;

{   NowUTC returns the current UTC Date and Time if available on the OS. If not, local date is returned   }

function NowUTC: TDateTime;
var
  SystemTime: TSystemTime;
begin
  if not GetUniversalTime(SystemTime) then
    GetLocalTime(SystemTime);
  result := systemTimeToDateTime(SystemTime);
end;

{   IncMonth increments DateTime with NumberOfMonths months,
    NumberOfMonths can be less than zero   }

function IncMonth(const DateTime: TDateTime; NumberOfMonths: integer = 1 ): TDateTime;
var
  Year, Month, Day : word;
begin
  DecodeDate(DateTime, Year, Month, Day);
  IncAMonth(Year, Month, Day, NumberOfMonths);
  result := ComposeDateTime(DoEncodeDate(Year, Month, Day), DateTime);
end ;

{   IncAMonth is the same as IncMonth, but operates on decoded date  }

procedure IncAMonth(var Year, Month, Day: Word; NumberOfMonths: Integer = 1);
var
  TempMonth, S: Integer;
begin
  If NumberOfMonths>=0 then
    s:=1
  else
    s:=-1;
  inc(Year,(NumberOfMonths div 12));
  TempMonth:=Month+(NumberOfMonths mod 12)-1;
  if (TempMonth>11) or
     (TempMonth<0) then
   begin
     Dec(TempMonth, S*12);
     Inc(Year, S);
   end;
  Month:=TempMonth+1;          {   Months from 1 to 12   }
  If (Day>MonthDays[IsLeapYear(Year)][Month]) then
    Day:=MonthDays[IsLeapYear(Year)][Month];
end;

{  IsLeapYear returns true if Year is a leap year   }

function IsLeapYear(Year: Word): boolean;
begin
  If Year mod 100<>0 Then
    Result:=(Year mod 4)=0
  Else
    Result:=(Year mod 16)=0;   { optimized version of (Year mod 400)=0 }
end;

{  DateToStr returns a string representation of Date using ShortDateFormat   }

function DateToStr(Date: TDateTime): string;
begin
  DateTimeToString(Result, 'ddddd', Date);
end ;

function DateToStr(Date: TDateTime; const FormatSettings: TFormatSettings): string;
begin
  DateTimeToString(result, FormatSettings.ShortDateFormat, Date, FormatSettings);
end;

{  TimeToStr returns a string representation of Time using LongTimeFormat   }

function TimeToStr(Time: TDateTime): string;
begin
  DateTimeToString(Result, 'tt', Time);
end ;

function TimeToStr(Time: TDateTime; const FormatSettings: TFormatSettings): string;
begin
  DateTimeToString(Result, FormatSettings.LongTimeFormat, Time, FormatSettings);
end;

{   DateTimeToStr returns a string representation of DateTime using ShortDateFormat and LongTimeFormat   }

Const
  DateTimeToStrFormat : Array[Boolean] of string = ('c','f');

function DateTimeToStr(DateTime: TDateTime; ForceTimeIfZero : Boolean = False): string;
begin
  DateTimeToString(Result, DateTimeToStrFormat[ForceTimeIfZero], DateTime)
end ;

function DateTimeToStr(DateTime: TDateTime; const FormatSettings: TFormatSettings; ForceTimeIfZero : Boolean = False): string;
begin
  DateTimeToString(Result,  DateTimeToStrFormat[ForceTimeIfZero], DateTime ,FormatSettings);
end;

{   StrToDate converts the string S to a TDateTime value
    if S does not represent a valid date value
    an EConvertError will be raised   }

function IntStrToDate(Out ErrorMsg : String; const S: PChar; Len : integer; const useformat : string; const defs:TFormatSettings; separator : Char = #0): TDateTime;

const SInvalidDateFormat = '"%s" is not a valid date format';

  procedure FixErrorMsg(const errm :string;const errmarg : string);

  begin
    errormsg:=format(errm,[errmarg]);
  end;

var
   df:string;
   d,m,y,ly:integer;
   n,i:longint;
   c:word;
   dp,mp,yp,which : Byte;
   s1:string;
   values:array[0..3] of longint;
   LocalTime:tsystemtime;
   YearMoreThenTwoDigits : boolean;

begin
  ErrorMsg:='';   Result:=0;
  While (Len>0) and (S[Len-1] in [' ',#8,#9,#10,#12,#13]) do
    Dec(len);
  if (Len=0) then
    begin
      FixErrorMsg(SInvalidDateFormat,'');
      exit;
    end;
  YearMoreThenTwoDigits := False;
  if separator = #0 then
    separator := defs.DateSeparator;
  df := UpperCase(useFormat);
  { Determine order of D,M,Y }
  yp:=0;
  mp:=0;
  dp:=0;
  Which:=0;
  i:=0;
  while (i<Length(df)) and (Which<3) do
   begin
     inc(i);
     Case df[i] of
       'Y' :
         if yp=0 then
          begin
            Inc(Which);
            yp:=which;
          end;
       'M' :
         if mp=0 then
          begin
            Inc(Which);
            mp:=which;
          end;
       'D' :
         if dp=0 then
          begin
            Inc(Which);
            dp:=which;
          end;
     end;
   end;
  for i := 1 to 3 do
    values[i] := 0;
  s1 := '';
  n := 0;
  dec(len);
  for i := 0 to len do
   begin
     if s[i] in ['0'..'9'] then
      s1 := s1 + s[i];

     { space can be part of the shortdateformat, and is by default in slovak
       windows, therefor it shouldn't be taken as separator (unless so specified)
       and ignored }
     if (Separator <> ' ') and (s[i] = ' ') then
       Continue;

     if (s[i] = separator) or ((i = len) and (s[i] in ['0'..'9'])) then
      begin
        inc(n);
        if n>3 then
          begin
            FixErrorMsg(SInvalidDateFormat,s);
            exit;
          end;
         // Check if the year has more then two digits (if n=yp, then we are evaluating the year.)
        if (n=yp) and (length(s1)>2) then YearMoreThenTwoDigits := True;
        val(s1, values[n], c);
//        Writeln(s1,'->',values[n]);
        if c<>0 then
          begin
            FixErrorMsg(SInvalidDateFormat,s);
            Exit;
          end;
        s1 := '';
      end
     else if not (s[i] in ['0'..'9']) then
       begin
         FixErrorMsg(SInvalidDateFormat,s);
         Exit;
       end;
   end ;
   if (Which<3) and (N>Which) then
    begin
    FixErrorMsg(SInvalidDateFormat,s);
    Exit;
    end;
  // Fill in values.
  getLocalTime(LocalTime);
  ly := LocalTime.Year;
  for I:=1 to 3 do
    if values[i]>high(Word) then
      begin
      errormsg:='Invalid date';
      exit;
      end;
  If N=3 then
   begin
     y:=values[yp];
     m:=values[mp];
     d:=values[dp];
   end
  Else
  begin
    Y:=ly;
    If n<2 then
     begin
       d:=values[1];
       m := LocalTime.Month;
     end
    else
     If dp<mp then
      begin
        d:=values[1];
        m:=values[2];
      end
    else
      begin
        d:=values[2];
        m:=values[1];
      end;
  end;
  if (y >= 0) and (y < 100) and not YearMoreThenTwoDigits then
    begin
    ly := ly - defs.TwoDigitYearCenturyWindow;
    Inc(Y, ly div 100 * 100);
    if (defs.TwoDigitYearCenturyWindow > 0) and (Y < ly) then
      Inc(Y, 100);
    end;

  if not TryEncodeDate(y, m, d, result) then
    errormsg:='Invalid date';
end;

function StrToDate(const S: PChar; Len : integer; const useformat : string; separator : Char = #0): TDateTime;

Var
  MSg : String;

begin
  Result:=IntStrToDate(Msg,S,Len,useFormat,DefaultFormatSettings,Separator);
  If (Msg<>'') then
    Raise EConvertError.Create(Msg);
end;

function StrToDate(const S: string; FormatSettings: TFormatSettings): TDateTime;
var
  Msg: String;
begin
  Result:=IntStrToDate(Msg,PChar(S),Length(S),FormatSettings.ShortDateFormat,FormatSettings);
  if Msg<>'' then
    raise EConvertError.Create(Msg);
end;

function StrToDate(const S: ShortString; const useformat : string; separator : Char = #0): TDateTime;

Var
  SS : String;

begin
  SS:=S;
  result := StrToDate(@SS[1],Length(SS),UseFormat,separator);
end;

function StrToDate(const S: String; const useformat : string; separator : Char = #0): TDateTime;
begin
  result := StrToDate(PChar(S),Length(s),UseFormat,separator);
end;

function StrToDate(const S: ShortString; separator : Char): TDateTime;
begin
  result:=StrToDate(S,DefaultFormatSettings.ShortDateFormat,Separator)
end;

function StrToDate(const S: ShortString): TDateTime;

Var
  SS : String;

begin
  // S[1] always exists for shortstring. Length 0 will trigger an error.
  SS:=S;
  result := StrToDate(@SS[1],Length(SS),DefaultFormatSettings.ShortDateFormat,#0);
end;

function StrToDate(const S: String; separator : Char): TDateTime;
begin
  result := StrToDate(PChar(S),Length(s),DefaultFormatSettings.ShortDateFormat,separator)
end;

function StrToDate(const S: String): TDateTime;
begin
  result := StrToDate(PChar(S),Length(s),DefaultFormatSettings.ShortDateFormat,#0);
end;

{   StrToTime converts the string S to a TDateTime value
    if S does not represent a valid time value an
    EConvertError will be raised   }


function IntStrToTime(Out ErrorMsg : String; const S: PChar; Len : integer;const defs:TFormatSettings; separator : Char = #0): TDateTime;

const
  AMPM_None = 0;
  AMPM_AM = 1;
  AMPM_PM = 2;
  tiHour = 0;
  tiMin = 1;
  tiSec = 2;
  tiMSec = 3;
type
  TTimeValues = array[tiHour..tiMSec] of Word;
var
   AmPm: integer;
   TimeValues: TTimeValues;

    function StrPas(Src : PChar; len: integer = 0) : String;
    begin
        //this is unsafe for len > 255, it will trash memory (I tested this)
        //reducing it is safe, since whenever we use this a string > 255 is invalid anyway
        if len > 255 then len := 255;
        SetLength(Result, len);
        move(Src[0],Result[1],len*sizeOf(Char));
    end;

   function SplitElements(out TimeValues: TTimeValues; out AmPm: Integer): Boolean;
   //Strict version. It does not allow #32 as Separator, it will treat it as whitespace always
   const
     Digits = ['0'..'9'];
   var
      Cur, Offset, ElemLen, Err, TimeIndex, FirstSignificantDigit: Integer;
      Value: Word;
      DigitPending, MSecPending: Boolean;
      AmPmStr: String;
      CurChar: Char;
   begin
     Result := False;
     AmPm := AMPM_None; //No Am or PM in string found yet
     MSecPending := False;
     TimeIndex := 0; //indicating which TTimeValue must be filled next
     FillChar(TimeValues, SizeOf(TTimeValues), 0);
     Cur := 0;
     //skip leading blanks
     While (Cur < Len) and (S[Cur] =#32) do Inc(Cur);
     Offset := Cur;
     //First non-blank cannot be Separator or DecimalSeparator
     if (Cur > Len - 1) or (S[Cur] = Separator) or (S[Cur] = defs.Decimalseparator) then Exit;
     DigitPending := (S[Cur] in Digits);
     While (Cur < Len) do
     begin
       //writeln;
       //writeln('Main While loop:  Cur = ',Cur,' S[Cur] = "',S[Cur],'" Len = ',Len);
       CurChar := S[Cur];
       if CurChar in Digits then
       begin//Digits
         //HH, MM, SS, or Msec?
         //writeln('Digit');
         //Digits are only allowed after starting Am/PM or at beginning of string or after Separator
         //and TimeIndex must be <= tiMSec
         //Uncomment "or (#32 = Separator)" and it will allow #32 as separator
         if (not (DigitPending {or (#32 = Separator)})) or (TimeIndex > tiMSec) then Exit;
         OffSet := Cur;
         if (CurChar <> '0') then FirstSignificantDigit := OffSet else FirstSignificantDigit := -1;
         while (Cur < Len -1) and (S[Cur + 1] in Digits) do
         begin
           //Mark first Digit that is not '0'
           if (FirstSignificantDigit = -1) and (S[Cur] <> '0') then FirstSignificantDigit := Cur;
           Inc(Cur);
         end;
         if (FirstSignificantDigit = -1) then FirstSignificantDigit := Cur;
         ElemLen := 1 + Cur - FirstSignificantDigit;
         //writeln('  S[FirstSignificantDigit] = ',S[FirstSignificantDigit], ' S[Cur] = ',S[Cur],' ElemLen = ',ElemLen,' -> ', StrPas(S + Offset, ElemLen));
         //writeln('  Cur = ',Cur);
         //this way we know that Val() will never overflow Value !
         if (ElemLen <= 2) or ((ElemLen <= 3) and (TimeIndex = tiMSec) ) then
         begin
           Val(StrPas(S + FirstSignificantDigit, ElemLen), Value, Err);
           //writeln('  Value = ',Value,' HH = ',TimeValues[0],' MM = ',TimeValues[1],' SS = ',TimeValues[2],' MSec = ',Timevalues[3]);
           //This is safe now, because we know Value < High(Word)
           TimeValues[TimeIndex] := Value;
           Inc(TimeIndex);
           DigitPending := False;
         end
         else  Exit; //Value to big, so it must be a wrong timestring
       end//Digits
       else if (CurChar = #32) then
       begin
         //writeln('#32');
         //just skip, but we must adress this, or it will be parsed by either AM/PM or Separator
       end
       else if (CurChar = Separator) then
       begin
         //writeln('Separator');
         if DigitPending or (TimeIndex > tiSec) then Exit;
         DigitPending := True;
         MSecPending := False;
       end
       else if (CurChar = defs.DecimalSeparator) then
       begin
         //writeln('DecimalSeparator');
         if DigitPending or MSecPending or (TimeIndex <> tiMSec) then Exit;
         DigitPending := True;
         MSecPending := True;
       end
       else
       begin//AM/PM?
         //None of the above, so this AnsiChar _must_ be the start of AM/PM string
         //If we already have found AM/PM or we expect a digit then then timestring must be wrong at this point
         //writeln('AM/PM?');
         if (AmPm <> AMPM_None) or DigitPending then Exit;
         OffSet := Cur;
         while (Cur < Len -1) and (S[Cur + 1] <> Separator) and
           (S[Cur + 1] <> #32) and (S[Cur + 1] <> defs.DecimalSeparator)
           and not (S[Cur + 1] in Digits) do Inc(Cur);
         ElemLen := 1 + Cur - OffSet;
         //writeln('  S[Offset] = ',S[Offset], ' S[Cur] = ',S[Cur],' ElemLen = ',ElemLen,' -> ', StrPas(S + Offset, ElemLen));
         //writeln('  Cur = ',Cur);
         AmPmStr := StrPas(PChar(S + OffSet), ElemLen);

         //writeln('AmPmStr = ',ampmstr,' (',length(ampmstr),')');
         //We must compare to TimeAMString before hardcoded 'AM' for delphi compatibility
         //Also it is perfectly legal, though insane to have TimeAMString = 'PM' and vice versa
         if (AnsiCompareText(AmPmStr, defs.TimeAMString) = 0) then
           AmPm := AMPM_AM
         else if (AnsiCompareText(AmPmStr, defs.TimePMString) = 0) then
           AmPm := AMPM_PM
         else if (CompareText(AmPmStr, 'AM') = 0) then
           AmPm := AMPM_AM
         else if (CompareText(AmPmStr, 'PM') = 0) then
           AmPm := AMPM_PM
         else
           Exit; //If text does not match any of these, timestring must be wrong;
         //if AM/PM is at beginning of string, then a digit is mandatory after it
         if (TimeIndex = tiHour) then
         begin
           DigitPending := True;
         end
         //otherwise, no more TimeValues allowed after this
         else
         begin
           TimeIndex := tiMSec + 1;
           DigitPending := False;
         end;
       end;//AM/PM
       Inc(Cur)
     end;//while

     //If we arrive here, parsing the elements has been successfull
     //if not at least Hours specified then input is not valid
     //when am/pm is specified Hour must be <= 12 and not 0
     if (TimeIndex = tiHour) or ((AmPm <> AMPM_None) and ((TimeValues[tiHour] > 12) or (TimeValues[tiHour] = 0))) or DigitPending then Exit;
     Result := True;
   end;

begin
  if separator = #0 then
        separator := defs.TimeSeparator;
  AmPm := AMPM_None;
  if not SplitElements(TimeValues, AmPm) then
  begin
    ErrorMsg:=Format(SErrInvalidTimeFormat,[StrPas(S, Len)]);
    Exit;
  end;
  if (AmPm=AMPM_PM) and (TimeValues[tiHour]<>12) then Inc(TimeValues[tiHour], 12)
  else if (AmPm=AMPM_AM) and (TimeValues[tiHour]=12) then TimeValues[tiHour]:=0;

  if not TryEncodeTime(TimeValues[tiHour], TimeValues[tiMin], TimeValues[tiSec], TimeValues[tiMSec], result) Then
    //errormsg:='Invalid time.';
    ErrorMsg:=Format(SErrInvalidTimeFormat,[StrPas(S, Len)]);
end ;

function StrToTime(const S: PChar; Len : integer; separator : Char = #0): TDateTime;

Var
  Msg : String;

begin
  Result:=IntStrToTime(Msg,S,Len,DefaultFormatSettings,Separator);
  If (Msg<>'') then
    Raise EConvertError.Create(Msg);
end;

function StrToTime(const S: string; FormatSettings : TFormatSettings): TDateTime;
Var
  Msg : String;
begin
  Result:=IntStrToTime(Msg, PChar(S), length(S), FormatSettings, #0);
  If (Msg<>'') then
    Raise EConvertError.Create(Msg);
end;

function StrToTime(const s: ShortString; separator : Char): TDateTime;

Var
  SS : String;

begin
  SS:=S;
  result := StrToTime(PChar(SS),length(SS), separator);
end;

function StrToTime(const s: String; separator : Char): TDateTime;
begin
  result := StrToTime(PChar(S), length(s), separator);
end;

function StrToTime(const s: ShortString): TDateTime;

Var
  SS : String;

begin
  SS:=S;
  result := StrToTime(@SS[1], length(SS), #0);
end;

function StrToTime(const s: String): TDateTime;
begin
  result:= StrToTime(PChar(s), length(s), #0);
end;

{   StrToDateTime converts the string S to a TDateTime value
    if S does not represent a valid date and/or time value
    an EConvertError will be raised   }

function SplitDateTimeStr(DateTimeStr: String; const FS: TFormatSettings; out DateStr, TimeStr: String): Integer;

{ Helper function for StrToDateTime
  Pre-condition
    Date is before Time
    If either Date or Time is omitted then see what fits best, a time or a date (issue #0020522)
    Date and Time are separated by whitespace (space Tab, Linefeed or carriage return)
    FS.DateSeparator can be the same as FS.TimeSeparator (issue #0020522)
    If they are both #32 and TrimWhite(DateTimeStr) contains a #32 a date is assumed.
  Post-condition
    DateStr holds date as string or is empty
    TimeStr holds time as string or is empty
    Result = number of strings returned, 0 = error
}
const
  WhiteSpace = [#9,#10,#13,#32];
  Space : String = #32; // String, to avoid error 'Cannot decide what overload to call'

var
  p: Integer;
  DummyDT: TDateTime;
begin
  Result := 0;
  DateStr := '';
  TimeStr := '';
  DateTimeStr := Trim(DateTimeStr);
  if Length(DateTimeStr) = 0 then exit;
  if (FS.DateSeparator = #32) and (FS.TimeSeparator = #32) and (Pos(#32, DateTimeStr) > 0) then
    begin
    DateStr:=DateTimeStr;
    {
      Assume a date: dd [mm [yy]].
      Really fancy would be counting the number of whitespace occurrences and decide
      and split accordingly
    }
    Exit(1);
    end;
  p:=1;
  //find separator
  if Pos(Space,FS.DateSeparator)=0 then
    begin
    while (p<Length(DateTimeStr)) and (not (DateTimeStr[p+1] in WhiteSpace)) do
      Inc(p);
    end
  else
    begin
    p:=Pos(FS.TimeSeparator, DateTimeStr);
    if (p<>0) then
      repeat
        Dec(p);
      until (p=0) or (DateTimeStr[p] in WhiteSpace);
    end;
  //Always fill DateStr, it eases the algorithm later
  if (p=0) then
    p:=Length(DateTimeStr);
  DateStr:=Copy(DateTimeStr,1,p);
  TimeStr:=Trim(Copy(DateTimeStr,p+1,MaxInt));
  if (Length(TimeStr)<>0) then
    Result:=2
  else
    begin
    Result:=1; //found 1 string
    // 2 cases when DateTimeStr only contains a time:
    // Date/time separator differ, and string contains a timeseparator
    // Date/time separators are equal, but transformation to date fails.
    if ((FS.DateSeparator<>FS.TimeSeparator) and (Pos(FS.TimeSeparator,DateStr) > 0))
       or ((FS.DateSeparator=FS.TimeSeparator) and (not TryStrToDate(DateStr, DummyDT, FS)))  then
      begin
      TimeStr := DateStr;
      DateStr := '';
      end;
    end;
end;


function StrToDateTime(const s: String; const FormatSettings : TFormatSettings): TDateTime;
var
  TimeStr, DateStr: String;
  PartsFound: Integer;
begin
  PartsFound := SplitDateTimeStr(S, FormatSettings, DateStr, TimeStr);
  case PartsFound of
    0: Result:=StrToDate('');
    1: if (Length(DateStr) > 0) then
         Result := StrToDate(DateStr, FormatSettings.ShortDateFormat,FormatSettings.DateSeparator)
       else
         Result := StrToTime(TimeStr, FormatSettings);
    2: Result := ComposeDateTime(StrTodate(DateStr,FormatSettings.ShortDateFormat,FormatSettings.DateSeparator),
                                  StrToTime(TimeStr,FormatSettings));
  end;
end;

function StrToDateTime(const s: String): TDateTime;
begin
  Result:=StrToDateTime(S,DefaultFormatSettings);
end;

function StrToDateTime(const s: ShortString; const FormatSettings : TFormatSettings): TDateTime;

var
  A : String;

begin
  A:=S;
  Result:=StrToDateTime(A,FormatSettings);
end;

{   FormatDateTime formats DateTime to the given format string FormatStr   }

function FormatDateTime(const FormatStr: string; DateTime: TDateTime; Options : TFormatDateTimeOptions = []): string;
begin
  DateTimeToString(Result, FormatStr, DateTime, DefaultFormatSettings,Options);
end;

function FormatDateTime(const FormatStr: string; DateTime: TDateTime; const FormatSettings: TFormatSettings; Options : TFormatDateTimeOptions = []): string;
begin
  DateTimeToString(Result, FormatStr, DateTime, FormatSettings,Options);
end;

{   DateTimeToString formats DateTime to the given format in FormatStr   }

procedure DateTimeToString(out Result: string; const FormatStr: string;
  const DateTime: TDateTime; Options : TFormatDateTimeOptions = []);
begin
  DateTimeToString(Result, FormatStr, DateTime, DefaultFormatSettings, Options);
end;

procedure DateTimeToString(out Result: string; const FormatStr: string; const DateTime: TDateTime;
  const FormatSettings: TFormatSettings; Options : TFormatDateTimeOptions = []);
var
  ResultLen: integer;
  ResultBuffer: array[0..255] of Char;
  ResultCurrent: PChar;
  isEnable_E_Format : Boolean;
  isEnable_G_Format : Boolean;
  eastasiainited : boolean;

  procedure InitEastAsia;
  var  {$IFDEF MSWINDOWS}   ALCID : LCID;{$ENDIF}
         PriLangID , SubLangID : Word;

  begin
{$IFDEF MSWINDOWS}
    ALCID := GetThreadLocale;
    PriLangID := ALCID and $3FF;
    if (PriLangID>0) then
       SubLangID := (ALCID and $FFFF) shr 10
      else
        begin
          PriLangID := SysLocale.PriLangID;
          SubLangID := SysLocale.SubLangID;
        end;
{$ELSE}
    PriLangID := SysLocale.PriLangID;
    SubLangID := SysLocale.SubLangID;
{$ENDIF}
    isEnable_E_Format := (PriLangID = LANG_JAPANESE)
                  or
                  (PriLangID = LANG_KOREAN)
                  or
                  ((PriLangID = LANG_CHINESE)
                   and
                   (SubLangID = SUBLANG_CHINESE_TRADITIONAL)
                  );
    isEnable_G_Format := (PriLangID = LANG_JAPANESE)
                  or
                  ((PriLangID = LANG_CHINESE)
                   and
                   (SubLangID = SUBLANG_CHINESE_TRADITIONAL)
                  );
    eastasiainited :=true;
  end;


  procedure StoreStr(Str: PChar; Len: Integer);

  begin
    if ResultLen + Len < SizeOf(ResultBuffer) then
    begin
      StrMove(ResultCurrent, PChar(Str), Len);
      Inc(ResultCurrent,Len);
      Inc(ResultLen,Len);
    end;
  end;

  procedure StoreString(const Str: string);
  var Len: integer;
  begin
   Len := Length(Str);
   if ResultLen + Len < High(ResultBuffer) then
     begin
       StrMove(ResultCurrent, PChar(Str), Len);
       Inc(ResultCurrent,Len);
       Inc(ResultLen,Len);
     end;
  end;

  procedure StoreInt(Value, Digits: Integer);
  var
    Buf: array[0..15] of Char;
    S: string;
    I: integer;
  begin
    { every date/time field allocated a managed string through Str and
      patched its padding character by character; the digits go into a
      stack buffer instead (zero-padded to Digits, wider values keep all
      their digits - same shape the Str path produced) }
    if (Value < 0) or (Digits > High(Buf)) then
      begin
        { not reachable from the format tokens; keep the general path }
        System.Str(Value:Digits, S);
        for I := 1 to Length(S) do
          if S[I] = ' ' then
            S[I] := '0'
          else
            Break;
        StoreStr(PChar(S), Length(S));
        exit;
      end;
    I := High(Buf) + 1;
    repeat
      Dec(I);
      Buf[I] := Char(Ord('0') + Value mod 10);
      Value := Value div 10;
    until Value = 0;
    while High(Buf) + 1 - I < Digits do
      begin
        Dec(I);
        Buf[I] := '0';
      end;
    StoreStr(@Buf[I], High(Buf) + 1 - I);
  end ;

var
  Year, Month, Day, DayOfWeek, Hour, Minute, Second, MilliSecond: word;

  function FullDays(ADateTime: TDateTime): Integer;
  begin
    if ADateTime < 0 then ADateTime := -ADateTime;
    Result := trunc(ADateTime);
    if (frac(ADateTime) > 0.9) and (Hour = 0) and (Minute = 0) and (Second = 0) and (Millisecond = 0) then
      inc(Result);
  end;

  procedure StoreFormat(const FormatStr: string; Nesting: Integer; TimeFlag: Boolean);
  var
    Token, lastformattoken, prevlasttoken: Char;
    FormatCurrent: PChar;
    FormatEnd: PChar;
    Count: integer;
    Clock12: boolean;
    P: PChar;
    tmp: integer;
    isInterval: Boolean;

  begin
    if Nesting > 1 then  // 0 is original string, 1 is included FormatString
      Exit;

    FormatCurrent := PChar(FormatStr);
    FormatEnd := FormatCurrent + Length(FormatStr);
    Clock12 := false;
    isInterval := false;
    P := FormatCurrent;
    // look for unquoted 12-hour clock token
    while P < FormatEnd do
    begin
      Token := P^;
      case Token of
        '''', '"':
        begin
          Inc(P);
          while (P < FormatEnd) and (P^ <> Token) do
            Inc(P);
        end;
        'A', 'a':
        begin
          if (StrLIComp(P, 'A/P', 3) = 0) or
             (StrLIComp(P, 'AMPM', 4) = 0) or
             (StrLIComp(P, 'AM/PM', 5) = 0) then
          begin
            Clock12 := true;
            break;
          end;
        end;
      end;  // case
      Inc(P);
    end ;
    token := #255;
    lastformattoken := ' ';
    prevlasttoken := 'H';
    while FormatCurrent < FormatEnd do
    begin
      Token := UpCase(FormatCurrent^);
      Count := 1;
      P := FormatCurrent + 1;
      case Token of
        '''', '"':
        begin
          while (P < FormatEnd) and (p^ <> Token) do
            Inc(P);
          Inc(P);
          Count := P - FormatCurrent;
          StoreStr(FormatCurrent + 1, Count - 2);
        end ;
        'A':
        begin
          if StrLIComp(FormatCurrent, 'AMPM', 4) = 0 then
          begin
            Count := 4;
            if Hour < 12 then
              StoreString(FormatSettings.TimeAMString)
            else
              StoreString(FormatSettings.TimePMString);
          end
          else if StrLIComp(FormatCurrent, 'AM/PM', 5) = 0 then
          begin
            Count := 5;
            if Hour < 12 then StoreStr(FormatCurrent, 2)
                         else StoreStr(FormatCurrent+3, 2);
          end
          else if StrLIComp(FormatCurrent, 'A/P', 3) = 0 then
          begin
            Count := 3;
            if Hour < 12 then StoreStr(FormatCurrent, 1)
                         else StoreStr(FormatCurrent+2, 1);
          end
          else
            raise EConvertError.Create('Illegal character in format string');
        end ;
        '/': if FormatSettings.DateSeparator<>#0 then StoreStr(@FormatSettings.DateSeparator, 1);
        ':': if FormatSettings.TimeSeparator<>#0 then StoreStr(@FormatSettings.TimeSeparator, 1);
        '[': if (fdoInterval in Options) then isInterval := true else StoreStr(FormatCurrent, 1);
        ']': if (fdoInterval in Options) then isInterval := false else StoreStr(FormatCurrent, 1);
        ' ', 'C', 'D', 'H', 'M', 'N', 'S', 'T', 'Y', 'Z', 'F' , 'G', 'E' :
        begin
          while (P < FormatEnd) and (UpCase(P^) = Token) do
            Inc(P);
          Count := P - FormatCurrent;
          case Token of
            ' ': StoreStr(FormatCurrent, Count);
            'Y': begin
              if Count > 2 then
                StoreInt(Year, 4)
              else
                StoreInt(Year mod 100, 2);
            end;
            'M': begin
              if isInterval and ((prevlasttoken = 'H') or TimeFlag) then
                StoreInt(Minute + (Hour + FullDays(DateTime)*24)*60, 0)
              else
              if (lastformattoken = 'H') or TimeFlag then
              begin
                if Count = 1 then
                  StoreInt(Minute, 0)
                else
                  StoreInt(Minute, 2);
              end
              else
              begin
                case Count of
                  1: StoreInt(Month, 0);
                  2: StoreInt(Month, 2);
                  3: StoreString(FormatSettings.ShortMonthNames[Month]);
                else
                  StoreString(FormatSettings.LongMonthNames[Month]);
                end;
              end;
            end;
            'D': begin
              case Count of
                1: StoreInt(Day, 0);
                2: StoreInt(Day, 2);
                3: StoreString(FormatSettings.ShortDayNames[DayOfWeek]);
                4: StoreString(FormatSettings.LongDayNames[DayOfWeek]);
                5: StoreFormat(FormatSettings.ShortDateFormat, Nesting+1, False);
              else
                StoreFormat(FormatSettings.LongDateFormat, Nesting+1, False);
              end ;
            end ;
            'H':
              if isInterval then
                StoreInt(Hour + FullDays(DateTime)*24, Count)
              else
              if Clock12 then
              begin
                tmp := hour mod 12;
                if tmp=0 then tmp:=12;
                if Count = 1 then
                  StoreInt(tmp, 0)
                else
                  StoreInt(tmp, 2);
              end
              else begin
                if Count = 1 then
                  StoreInt(Hour, 0)
                else
                  StoreInt(Hour, 2);
              end;
            'N': if isInterval then
                   StoreInt(Minute + (Hour + FullDays(DateTime)*24)*60, Count)
                 else
                 if Count = 1 then
                   StoreInt(Minute, 0)
                 else
                   StoreInt(Minute, 2);
            'S': if isInterval then
                   StoreInt(Second + (Minute + (Hour + FullDays(DateTime)*24)*60)*60, Count)
                 else
                 if Count = 1 then
                   StoreInt(Second, 0)
                 else
                   StoreInt(Second, 2);
            'Z': if Count = 1 then
                   StoreInt(MilliSecond, 0)
                 else
                   StoreInt(MilliSecond, 3);
            'T': if Count = 1 then
                   StoreFormat(FormatSettings.ShortTimeFormat, Nesting+1, True)
                 else
                   StoreFormat(FormatSettings.LongTimeFormat, Nesting+1, True);
            'C': begin
                   StoreFormat(FormatSettings.ShortDateFormat, Nesting+1, False);
                   if (Hour<>0) or (Minute<>0) or (Second<>0) then
                     begin
                      StoreString(' ');
                      StoreFormat(FormatSettings.LongTimeFormat, Nesting+1, True);
                     end;
                 end;
            'F': begin
                   StoreFormat(FormatSettings.ShortDateFormat, Nesting+1, False);
                   StoreString(' ');
                   StoreFormat(FormatSettings.LongTimeFormat, Nesting+1, True);
                 end;
            'E':
               begin
                 if not Eastasiainited then InitEastAsia;
                 if Not(isEnable_E_Format) then StoreStr(FormatCurrent, 1)
                  else
                   begin
                     while (P < FormatEnd) and (UpCase(P^) = Token) do
                     P := P + 1;
                     Count := P - FormatCurrent;
                     StoreString(ConvertEraYearString(Count,Year,Month,Day));
                   end;
                 prevlasttoken := lastformattoken;
                 lastformattoken:=token;
               end;
             'G':
               begin
                 if not Eastasiainited then InitEastAsia;
                 if Not(isEnable_G_Format) then StoreStr(FormatCurrent, 1)
                  else
                   begin
                     while (P < FormatEnd) and (UpCase(P^) = Token) do
                     P := P + 1;
                     Count := P - FormatCurrent;
                     StoreString(ConvertEraString(Count,Year,Month,Day));
                   end;
                 prevlasttoken := lastformattoken;
                 lastformattoken:=token;
               end;
          end;
          prevlasttoken := lastformattoken;
          lastformattoken := token;
        end;
        else
          StoreStr(@Token, 1);
      end ;
      Inc(FormatCurrent, Count);
    end;
  end;

begin
  eastasiainited:=false;
  DecodeDateFully(DateTime, Year, Month, Day, DayOfWeek);
  DecodeTime(DateTime, Hour, Minute, Second, MilliSecond);
  ResultLen := 0;
  FillChar(ResultBuffer,SizeOf(ResultBuffer),0);
  ResultCurrent := @ResultBuffer[0];
  if FormatStr <> '' then
    StoreFormat(FormatStr, 0, False)
  else
    StoreFormat('C', 0, False);
  ResultBuffer[ResultLen] := #0;
  {$IF SIZEOF(CHAR)=1}
    result := StrPas(PAnsiChar(@ResultBuffer));
  {$ELSE}
    result := StrPas(PWideChar(@ResultBuffer));
  {$ENDIF}
  if (DateTime < 0) and (fdoInterval in Options) then
    result := '-' + result;
end ;


{$IFDEF MSWINDOWS}
Function DateTimeToFileDate(DateTime : TDateTime) : Int64;

Var YY,MM,DD,H,m,s,msec : Word;

begin
  Decodedate (DateTime,YY,MM,DD);
  DecodeTime (DateTime,h,m,s,msec);
  If (YY<1980) or (YY>2099) then
    Result:=0
  else
    begin
    Result:=(s shr 1) or (m shl 5) or (h shl 11);
    Result:=Result or longint(DD shl 16 or (MM shl 21) or (word(YY-1980) shl 25));
    end;
end;

Function UniversalToFileDate(DateTime : TDateTime) : int64;
begin
  Result := DateTimeToFileDate(UniversalTimeToLocal(DateTime));
end;
{$ELSE}
{$I System.SysUtils.FileDateLinux.inc}
{$ENDIF}

function CurrentYear: Word;
var
  SysTime: TSystemTime;
begin
  GetLocalTime(SysTime);
  Result := SysTime.Year;
end;

{$IFDEF MSWINDOWS}
Function FileDateToDateTime (Filedate : Int64) : TDateTime;

Var Date,Time : Word;

begin
  Date:=FileDate shr 16;
  Time:=FileDate and $ffff;
  Result:=ComposeDateTime(EncodeDate((Date shr 9) + 1980,(Date shr 5) and 15, Date and 31),
          EncodeTime(Time shr 11, (Time shr 5) and 63, (Time and 31) shl 1,0));
end;

Function FileDateToUniversal (Filedate : Int64) : TDateTime;

begin
  Result := LocalTimeToUniversal(FileDateToDateTime(Filedate));
end;
{$ENDIF}

function TryStrToDate(const S: ShortString; out Value: TDateTime): Boolean;
begin
    result := TryStrToDate(S, Value, #0);
end;

function TryStrToDate(const S: ShortString; out Value: TDateTime;
                    const useformat : string; separator : Char = #0): Boolean;

Var
  Msg,SS : String;


begin
  SS:=S;
  Value:=IntStrToDate(Msg,PChar(SS),Length(SS),useformat,defaultformatsettings,separator);
  Result:=(Msg='');
end;

function TryStrToDate(const S: String; out Value: TDateTime;
                    const useformat : string; separator : Char = #0): Boolean;

Var
  Msg : string;

begin
  Result:=Length(S)<>0;
  If Result then
    begin
    Value:=IntStrToDate(Msg,PChar(S),Length(S),useformat,DefaultFormatSettings,Separator);
    Result:=(Msg='');
    end;
end;

function TryStrToDate(const S: ShortString; out Value: TDateTime; separator : Char): Boolean;
begin
  Result:=TryStrToDate(S,Value,DefaultFormatSettings.ShortDateFormat,Separator);
end;


function TryStrToDate(const S: String; out Value: TDateTime): Boolean;
begin
  Result:=TryStrToDate(S,Value,DefaultFormatSettings.ShortDateFormat,#0);
end;

function TryStrToDate(const S: String; out Value: TDateTime; separator : Char): Boolean;

begin
  Result:=TryStrToDate(S,Value,DefaultFormatSettings.ShortDateFormat,Separator);
end;

function TryStrToDate(const S: string; out Value: TDateTime; const FormatSettings: TFormatSettings): Boolean;

Var
  Msg : string;

begin
  Result:=Length(S)<>0;
  If Result then
    begin
      Value:=IntStrToDate(Msg,PChar(S),Length(S),FormatSettings.ShortDateFormat,FormatSettings,#0);
      Result:=(Msg='');
    end;
end;

function TryStrToTime(const S: ShortString; out Value: TDateTime; separator : Char): Boolean;

Var
  SS,Msg : String;

begin
  SS:=S;
  Value:=IntStrToTime(Msg,Pchar(SS),Length(SS),DefaultFormatSettings,Separator);
  result:=(Msg='');
end;

function TryStrToTime(const S: ShortString; out Value: TDateTime): Boolean;
begin
  Result := TryStrToTime(S,Value,#0);
end;

function TryStrToTime(const S: String; out Value: TDateTime; separator : Char): Boolean;

Var
  Msg : String;

begin
  Result:=Length(S)<>0;
  If Result then
    begin
      Value:=IntStrToTime(Msg,PChar(S),Length(S),DefaultFormatSettings,Separator);
      Result:=(Msg='');
    end;
end;

function TryStrToTime(const S: String; out Value: TDateTime): Boolean;
begin
    result := TryStrToTime(S,Value,#0);
end;

function TryStrToTime(const S: string; out Value: TDateTime; const FormatSettings: TFormatSettings): Boolean;

Var
  Msg : String;

begin
  Result:=Length(S)<>0;
  If Result then
    begin
      Value:=IntStrToTime(Msg,PChar(S),Length(S),FormatSettings,#0);
      Result:=(Msg='');
    end;
end;

function TryStrToDateTime(const S: ShortString; out Value: TDateTime): Boolean;
  begin
    result := TryStrToDateTime(S, Value, DefaultFormatSettings);
  end;

function TryStrToDateTime(const S: String; out Value: TDateTime): Boolean;
  begin
    result := TryStrToDateTime(S, Value, DefaultFormatSettings);
  end;

function TryStrToDateTime(const S: string; out Value: TDateTime; const FormatSettings: TFormatSettings): Boolean;
var
  I: integer;
  dtdate, dttime :TDateTime;
begin
  result:=false;
  I:=Pos(FormatSettings.TimeSeparator,S);
  If (I>0) then
    begin
      While (I>0) and (S[I]<>' ') do
        Dec(I);
      If I=0 then
        Exit(TryStrToTime(s,Value,Formatsettings));
      { the date ends at a space before the time; the time can start with its AM/PM ("2025-03-01 오후 2:05:00",
        Korean Windows: "tt h:mm:ss"), so a space further left is tried when the date does not read }
      While I>0 do
        begin
          if TryStrToDate(Copy(S,1,I-1),dtdate,Formatsettings) and
             TryStrToTime(Copy(S,I+1,Length(S)-I),dttime,Formatsettings) then
            begin
              Value:=ComposeDateTime(dtdate,dttime);
              Exit(True);
            end;
          Dec(I);
          While (I>0) and (S[I]<>' ') do
            Dec(I);
        end;
    end
  else
    result:=TryStrToDate(s,Value,Formatsettings);
end;

function StrToDateDef(const S: ShortString; const Defvalue : TDateTime): TDateTime;
begin
   result := StrToDateDef(S,DefValue,#0);
end;

function StrToTimeDef(const S: ShortString; const Defvalue : TDateTime): TDateTime;
begin
   result := StrToTimeDef(S,DefValue,#0);
end;

function StrToDateTimeDef(const S: ShortString; const Defvalue : TDateTime): TDateTime;
begin
  Result:=StrToDateTimeDef(S,DefValue,DefaultFormatSettings);
end;

function StrToDateTimeDef(const S: String; const Defvalue : TDateTime; const FormatSettings: TFormatSettings): TDateTime;
begin
  if not TryStrToDateTime(s,Result,FormatSettings) Then
    result:=defvalue;
end;

function StrToDateDef(const S: ShortString; const Defvalue : TDateTime; separator : AnsiChar): TDateTime;
begin
  if not TryStrToDate(s,Result, separator) Then
    result:=defvalue;
end;

function StrToTimeDef(const S: ShortString; const Defvalue : TDateTime; separator : AnsiChar): TDateTime;
begin
  if not TryStrToTime(s,Result, separator) Then
    result:=defvalue;
end;

function StrToDateDef(const S: String; const Defvalue : TDateTime; const FormatSettings: TFormatSettings): TDateTime;
begin
  if not TryStrToDate(S, Result, FormatSettings) then
    Result := DefValue;
end;

function StrToTimeDef(const S: String; const Defvalue : TDateTime; const FormatSettings: TFormatSettings): TDateTime;
begin
  if not TryStrToTime(S, Result, FormatSettings) then
    Result := DefValue;
end;

function StrToDateDef(const S: String; const Defvalue : TDateTime): TDateTime;
begin
   result := StrToDateDef(S,DefValue,#0);
end;

function StrToTimeDef(const S: String; const Defvalue : TDateTime): TDateTime;
begin
   result := StrToTimeDef(S,DefValue,#0);
end;

function StrToDateTimeDef(const S:  String; const Defvalue : TDateTime): TDateTime;
begin
  if not TryStrToDateTime(s,Result) Then
    result:=defvalue;
end;

function StrToDateDef(const S: String; const Defvalue : TDateTime; separator : Char): TDateTime;
begin
  if not TryStrToDate(S,Result, separator) Then
    result:=defvalue;
end;

function StrToTimeDef(const S: String; const Defvalue : TDateTime; separator : Char): TDateTime;
begin
  if not TryStrToTime(s,Result, separator) Then
    result:=defvalue;
end;

procedure ReplaceTime(var dati:TDateTime; NewTime : TDateTime);inline;
begin
  dati:= ComposeDateTime(dati, newtime);
end;

procedure ReplaceDate(var DateTime: TDateTime; const NewDate: TDateTime); inline;
var
  tmp : TDateTime;
begin
  tmp:=NewDate;
  ReplaceTime(tmp,DateTime);
  DateTime:=tmp;
end;

{$IFNDEF HAS_LOCALTIMEZONEOFFSET}
Function GetLocalTimeOffset : Integer;

begin
  Result:=0;
end;

function GetLocalTimeOffset(const DateTime: TDateTime; const InputIsUTC: Boolean; out Offset: Integer; out isDST : Boolean): Boolean;
begin
  Result:=False;
end;

function GetUniversalTime(var SystemTime: TSystemTime): Boolean;
begin
  Result:=False;
end;
{$ENDIF}

function GetLocalTimeOffset(const DateTime: TDateTime; const InputIsUTC: Boolean; out Offset: Integer): Boolean;

var
  dst : Boolean;

begin
  Result:=GetLocalTimeOffset(DateTime,InputIsUTC,Offset,dst);
end;


function GetLocalTimeOffset(const DateTime: TDateTime; const InputIsUTC: Boolean): Integer;
var
  dst : Boolean;
begin
  if not GetLocalTimeOffset(DateTime, InputIsUTC, Result,dst) then
    raise EConvertError.Create('Cannot resolve the local time zone for this date');
end;


{ Conversion of UTC to local time and vice versa }

function UniversalTimeToLocal(UT: TDateTime): TDateTime;

begin
  Result:=UniversalTimeToLocal(UT,-GetLocalTimeOffset(UT, True));
end;

function UniversalTimeToLocal(UT: TDateTime; TZOffset : Integer): TDateTime;

begin
  if (TZOffset > 0) then
    Result := UT + EncodeTime(TZOffset div 60, TZOffset mod 60, 0, 0)
  else if (TZOffset < 0) then
    Result := UT - EncodeTime(Abs(TZOffset) div 60, Abs(TZOffset) mod 60, 0, 0)
  else
    Result := UT;
end;

Function LocalTimeToUniversal(LT: TDateTime): TDateTime;

begin
  Result:=LocalTimeToUniversal(LT,-GetLocalTimeOffset(LT, False));
end;

Function LocalTimeToUniversal(LT: TDateTime;TZOffset: Integer): TDateTime;

begin
  if (TZOffset > 0) then
    Result := LT - EncodeTime(TZOffset div 60, TZOffset mod 60, 0, 0)
  else if (TZOffset < 0) then
    Result := LT + EncodeTime(Abs(TZOffset) div 60, Abs(TZOffset) mod 60, 0, 0)
  else
    Result := LT;
end;

{$IFNDEF HAS_GETTICKCOUNT}
function GetTickCount: LongWord;
begin
  Result := LongWord(GetTickCount64);
end;
{$ENDIF}

{$IFNDEF HAS_GETTICKCOUNT64}
function GetTickCount64: QWord;
begin
{$IFDEF FPU_NONE}
  {$IFDEF HAS_SYSTIMERTICK}
  Result := SysTimerTick;
  {$ELSE}
  Result := 0;
  {$ENDIF}
{$ELSE}
  Result := Trunc(Now * 24 * 60 * 60 * 1000);
{$ENDIF}
end;
{$ENDIF}

  { Read PAnsiChar handling functions implementation }
  {
    *********************************************************************
    Copyright (C) 1997, 1998 Gertjan Schouten

    See the file COPYING.FPC, included in this distribution,
    for details about the copyright.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

 **********************************************************************

    System Utilities For Free Pascal
}

{  PAnsiChar functions  }

{ Processor dependent part, shared with strings unit }
{$ifdef FPC_USE_LIBC}
{$i cgenstr.inc}
{$endif FPC_USE_LIBC}
{$i System.Internal.Strings.X64.inc }

{ Read generic string functions that are not implemented for the processor }
{$i System.Internal.Strings.GenStr.inc}

{ Processor independent part, shared with strings unit }
{$i System.Internal.Strings.Generic.inc }

{  StrPas converts a PAnsiChar to a pascal string  }

function StrPas(Str: PAnsiChar): string;
begin
  Result:=Str;
end ;



{  AnsiStrAlloc allocates a buffer of Size + 4
   the size of the allocated buffer is stored at result - 4
   StrDispose should be used to destroy the buffer  }

function AnsiStrAlloc(Size: cardinal): PAnsiChar;
begin
  { the size with its own four bytes has to fit in them }
  if Size>High(cardinal)-sizeof(cardinal) then
    OutOfMemoryError;
  inc(size,sizeof(cardinal));
  getmem(result,size);
  cardinal(pointer(result)^):=size;
  inc(result,sizeof(cardinal));
end;


{ Allocates a new string using AnsiStrAlloc, you need StrDispose to dispose the
  string }

function strnew(p : PAnsiChar) : PAnsiChar;
var
  len : longint;
begin
  Result:=nil;
  if p=nil then
   exit;
  len:=strlen(p)+1;
  Result:=AnsiStrAlloc(Len);
  if Result<>nil then
   move(p^,Result^,len);
end;


{  StrPCopy copies the pascal string Source to Dest and returns Dest  }

function StrPCopy(Dest: PAnsiChar; Const Source: RawByteString): PAnsiChar;overload;
begin
  result := StrMove(Dest, PAnsiChar(Source), length(Source)+1);
end ;

{  StrPLCopy copies MaxLen or less characters from the pascal string
   Source to Dest and returns Dest  }

function StrPLCopy(Dest: PAnsiChar; Const Source: RawByteString; MaxLen: SizeUInt): PAnsiChar;overload;
var Count: SizeUInt;
begin
Result := Dest;
if Result <> Nil then
  begin
    Count := Length(Source);
    if Count > MaxLen then
      Count := MaxLen;
    StrMove(Result, PAnsiChar(Source), Count);
    Result[Count] := #0;  { terminate ! }
  end;
end;

{   StrDispose clears the memory allocated with AnsiStrAlloc   }

procedure StrDispose(Str: PAnsiChar);
begin
  if (Str <> Nil) then
   begin
     dec(Str,sizeof(cardinal));
     Freemem(str,cardinal(pointer(str)^));
   end;
end;


{ the StrLower ASCII fold as a character predicate }
function TextCharsEqual(A,B : AnsiChar) : Boolean; inline;
var
  CA,CB : Cardinal;
begin
  CA:=Ord(A);
  CB:=Ord(B);
  if (CA>=Ord('A')) and (CA<=Ord('Z')) then
    Inc(CA,32);
  if (CB>=Ord('A')) and (CB<=Ord('Z')) then
    Inc(CB,32);
  Result:=CA=CB;
end;

function TextPos(Str,SubStr : PAnsiChar) : PAnsiChar;
var
  P,S,Q : PAnsiChar;
begin
  { in-place candidate scan with the StrLower ASCII fold - the old path
    built two heap copies and lowercased both on every call, and a nil
    argument was a raw AV (measured DCC64 does the same - a defect, not a
    canvas: nil and an empty pattern return nil, as DCC measures for the
    empty pattern) }
  Result:=nil;
  if (Str=nil) or (SubStr=nil) or (SubStr^=#0) then
    exit;
  P:=Str;
  while P^<>#0 do
    begin
    S:=P;
    Q:=SubStr;
    while (Q^<>#0) and (S^<>#0) and (TextCharsEqual(S^,Q^)) do
      begin
      Inc(S);
      Inc(Q);
      end;
    if Q^=#0 then
      exit(P);
    Inc(P);
    end;
end;

{  StrBufSize returns the amount of memory allocated for pansichar Str allocated with AnsiStrAlloc  }

function StrBufSize(Str: PAnsiChar): Cardinal;
begin
  if Str <> Nil then
   result := cardinal(pointer(Str - SizeOf(cardinal))^)-sizeof(cardinal)
  else
   result := 0;
end ;

  { generic internationalisation code }
  {
    This file is part of the Free Pascal run time library.
    Copyright (c) 2005 by the Free Pascal development team

    International settings for Sysutils unit.

    See the file COPYING.FPC, included in this distribution,
    for details about the copyright.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

 **********************************************************************}

class function TFormatSettings.Invariant : TFormatSettings;

const
  DefShortMonthNames : TMonthNameArray = ('Jan','Feb','Mar','Apr','May','Jun',
                      'Jul','Aug','Sep','Oct','Nov','Dec');
  DefLongMonthNames : TMonthNameArray = ('January','February','March','April','May','June',
                     'July','August','September','October','November','December');
  DefShortDayNames : TWeekNameArray = ('Sun','Mon','Tue','Wed','Thu','Fri','Sat');
  DefLongDayNames : TWeekNameArray = ('Sunday','Monday','Tuesday','Wednesday','Thursday','Friday','Saturday');

begin
  With Result do
    begin
    CurrencyFormat:=1;
    NegCurrFormat:=5;
    ThousandSeparator:=',';
    DecimalSeparator:='.';
    CurrencyDecimals:=2;
    DateSeparator:='-';
    TimeSeparator:=':';
    ListSeparator:=',';
    CurrencyString:='$';
    ShortDateFormat:='d/m/y';
    LongDateFormat:='dd" "mmmm" "yyyy';
    TimeAMString:='AM';
    TimePMString:='PM';
    ShortTimeFormat:='hh:nn';
    LongTimeFormat:='hh:nn:ss';
    ShortMonthNames:=DefShortMonthNames;
    LongMonthNames:=DefLongMonthNames;
    ShortDayNames:=DefShortDayNames;
    LongDayNames:=DefLongDayNames;
    end;
end;

class function TFormatSettings.Create: TFormatSettings; inline;

begin
  Result:=DefaultFormatSettings;
end;

class function TFormatSettings.Create(const LocaleName: string): TFormatSettings;
begin
  // Catch
  if LocaleName.StartsWith('en-US') then
    Result:=TFormatSettings.Invariant
  else if assigned(InitFormatSettingsHook) then
    InitFormatSettingsHook(LocaleName,Result)
  else
    Raise ENotSupportedException.Create('No support for transforming locale name to format settings')
end;

procedure InitInternationalGeneric;
  begin
    fillchar(SysLocale,sizeof(SysLocale),0);

    { keep these routines out of the executable? }
{$ifndef FPC_NOGENERICANSIROUTINES}
    { don't override a previously installed widestring manager }
    if not assigned(widestringmanager.UpperAnsiStringProc) then
      widestringmanager.UpperAnsiStringProc:=@GenericAnsiUpperCase;
    if not assigned(widestringmanager.LowerAnsiStringProc) then
      widestringmanager.LowerAnsiStringProc:=@GenericAnsiLowerCase;
    if not assigned(widestringmanager.CompareStrAnsiStringProc) then
      widestringmanager.CompareStrAnsiStringProc:=@GenericAnsiCompareStr;
    if not assigned(widestringmanager.CompareTextAnsiStringProc) then
      widestringmanager.CompareTextAnsiStringProc:=@GenericAnsiCompareText;
    if not assigned(widestringmanager.StrCompAnsiStringProc) then
      widestringmanager.StrCompAnsiStringProc:=@GenericAnsiStrComp;
    if not assigned(widestringmanager.StrICompAnsiStringProc) then
      widestringmanager.StrICompAnsiStringProc:=@GenericAnsiStrIComp;
    if not assigned(widestringmanager.StrLCompAnsiStringProc) then
      widestringmanager.StrLCompAnsiStringProc:=@GenericAnsiStrLComp;
    if not assigned(widestringmanager.StrLICompAnsiStringProc) then
      widestringmanager.StrLICompAnsiStringProc:=@GenericAnsiStrLIComp;
    if not assigned(widestringmanager.StrLowerAnsiStringProc) then
      widestringmanager.StrLowerAnsiStringProc:=@GenericAnsiStrLower;
    if not assigned(widestringmanager.StrUpperAnsiStringProc) then
      widestringmanager.StrUpperAnsiStringProc:=@GenericAnsiStrUpper;
{$endif FPC_NOGENERICANSIROUTINES}
  end;

  { wide string functions }
  {
    *********************************************************************
    Copyright (C) 2002-2005 by Florian Klaempfl

    See the file COPYING.FPC, included in this distribution,
    for details about the copyright.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.
    *********************************************************************
}

function IsLeadChar(Ch: WideChar): Boolean;
begin
    Result := (Ch >= #$D800) and (Ch <= #$DFFF);
end;

function Trim(const S: widestring; mode: TTrimMode): widestring;
	var
	  start, ed, ns: SizeInt;
	begin
	  start := 1;
	  ns := Length(S);
	  ed := ns;
	  if mode <> TTrimMode.Right then
	    while (start <= ed) and (S[start] <= ' ') do
	      inc(start);
	  if mode <> TTrimMode.Left then
	    while (start <= ed) and (S[ed] <= ' ') do
	      dec(ed);
	  if (start = 1) and (ed = ns) then
	    Result := S
	  else
	    Result := Copy(S, start, ed - start + 1);
	end;

function Trim(const S: widestring): widestring;
	begin
	  Result := Trim(S, TTrimMode.Both);
	end;


{   TrimLeft returns a copy of S with all blank characters on the left stripped off  }
function TrimLeft(const S: widestring): widestring;
	begin
	  Result := Trim(S, TTrimMode.Left);
	end;


{   TrimRight returns a copy of S with all blank characters on the right stripped off  }
function TrimRight(const S: widestring): widestring;
	begin
	  Result := Trim(S, TTrimMode.Right);
	end;


function WideUpperCase(const s : WideString) : WideString;{$ifdef SYSUTILSINLINE}inline;{$endif}
  begin
    result:=widestringmanager.UpperWideStringProc(s);
  end;


function WideLowerCase(const s : WideString) : WideString;{$ifdef SYSUTILSINLINE}inline;{$endif}
  begin
    result:=widestringmanager.LowerWideStringProc(s);
  end;


function WideCompareStr(const s1, s2 : WideString) : PtrInt;{$ifdef SYSUTILSINLINE}inline;{$endif}
  begin
    result:=widestringmanager.CompareWideStringProc(s1,s2,[]);
  end;


function WideSameStr(const s1, s2 : WideString) : Boolean;{$ifdef SYSUTILSINLINE}inline;{$endif}
  begin
    result:=widestringmanager.CompareWideStringProc(s1,s2,[])=0;
  end;


function WideCompareText(const s1, s2 : WideString) : PtrInt;{$ifdef SYSUTILSINLINE}inline;{$endif}
  begin
    result:=widestringmanager.CompareWideStringProc(s1,s2,[coIgnoreCase]);
  end;


function WideSameText(const s1, s2 : WideString) : Boolean;{$ifdef SYSUTILSINLINE}inline;{$endif}
  begin
    result:=widestringmanager.CompareWideStringProc(s1,s2,[coIgnoreCase])=0;
  end;


{ we've no templates, but with includes we can simulate this :) }
{$macro on}
{$define INWIDEFORMAT}
{$define TFormatString:=widestring}
{$define TFormatChar:=widechar}

Function WideFormat (Const Fmt : WideString; const Args : Array of const; Const FormatSettings: TFormatSettings) : WideString;
{$i System.SysUtils.Format.inc}

{$undef TFormatString}
{$undef TFormatChar}
{$undef INWIDEFORMAT}
{$macro off}

Function WideFormat (Const Fmt : WideString; const Args : Array of const) : WideString;

begin
  Result:=WideFormat(Fmt,Args,DefaultFormatSettings);
end;



Function WideFormatBuf (Var Buffer; BufLen : Cardinal;
                     Const Fmt; fmtLen : Cardinal;
                     Const Args : Array of const; Const FormatSettings: TFormatSettings) : Cardinal;
Var
  S,F : WideString;
begin
  Setlength(F,fmtlen);
  if fmtlen > 0 then
    Move(fmt,F[1],fmtlen*sizeof(Widechar));
  S:=WideFormat (F,Args);
  If Cardinal(Length(S))<Buflen then
    Result:=Length(S)
  else
    Result:=Buflen;
  Move(S[1],Buffer,Result);
end;

Function WideFormatBuf (Var Buffer; BufLen : Cardinal;
                     Const Fmt; fmtLen : Cardinal;
                     Const Args : Array of const) : Cardinal;

begin
  Result:=WideFormatBuf(Buffer,BufLEn,Fmt,FmtLen,Args,DefaultFormatSettings);
end;

Procedure WideFmtStr(Var Res: WideString; Const Fmt : WideString; Const args: Array of const; Const FormatSettings: TFormatSettings);

begin
  Res:=WideFormat(fmt,Args);
end;

Procedure WideFmtStr(Var Res: WideString; Const Fmt : WideString; Const args: Array of const);

begin
  WideFmtStr(Res,Fmt,Args,DefaultFormatSettings);
end;

function StrCopy(Dest, Source: PWideChar): PWideChar; overload;
var
  counter : SizeInt;
begin
  counter := 0;
  while Source[counter] <> #0 do
  begin
    Dest[counter] := widechar(Source[counter]);
    Inc(counter);
  end;
  { terminate the string }
  Dest[counter] := #0;
  StrCopy := Dest;
end;

function StrLCopy(Dest,Source: PWideChar; MaxLen: SizeInt): PWideChar; overload;
var
  counter: SizeInt;
begin
  counter := 0;
  while (Source[counter] <> #0) and (counter < MaxLen) do
  begin
    Dest[counter] := widechar(Source[counter]);
    Inc(counter);
  end;
  { terminate the string }
  Dest[counter] := #0;
  StrLCopy := Dest;
end;

Function CharInSet(Ch:WideChar;Const CSet : TSysCharSet) : Boolean;
begin
  result:=(Ch<=#$FF) and (ansichar(byte(ch)) in CSet);
end;


{$macro on}
{$define INWIDESTRINGREPLACE}
{$define SRString:=WideString}
{$define SRUpperCase:=WideUppercase}
{$define SRPChar:=PWideChar}
{$define SRChar:=WideChar}
{$define SRINDEXCHAR:=IndexWord}
{$define SRCOMPARECHAR:=CompareWord}


Function WideStringReplace(const S, OldPattern, NewPattern: Widestring;  Flags: TReplaceFlags): Widestring;

Var
  C : Integer;

begin
  Result:=WideStringReplace(S,OldPattern,NewPattern,Flags,C);
end;

function WideStringReplace(const S, OldPattern, NewPattern: WideString;  Flags: TReplaceFlags; Out aCount : Integer): WideString;
{$i System.SysUtils.StringReplace.inc}

{$undef INWIDESTRINGREPLACE}
{$undef SRString}
{$undef SRUpperCase}
{$undef SRPChar}
{$undef SRChar}
{$undef SRINDEXCHAR}
{$undef SRCOMPARECHAR}

  { unicode string functions }
  {
    *********************************************************************
    Copyright (C) 2002-2005 by Florian Klaempfl

    See the file COPYING.FPC, included in this distribution,
    for details about the copyright.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.
    *********************************************************************
}

function Trim(const S: unicodestring; mode: TTrimMode): unicodestring;
  var
    start, ed, ns: SizeInt;
  begin
    start := 1;
    ns := Length(S);
    ed := ns;
    if mode <> TTrimMode.Right then
      while (start <= ed) and (S[start] <= ' ') do
        inc(start);
    if mode <> TTrimMode.Left then
      while (start <= ed) and (S[ed] <= ' ') do
        dec(ed);
    if (start = 1) and (ed = ns) then
      Result := S
    else
      Result := Copy(S, start, ed - start + 1);
  end;

function Trim(const S: unicodestring): unicodestring;
  begin
    result := Trim(S, TTrimMode.Both);
  end;


{ TrimLeft returns a copy of S with all blank characters on the left stripped off  }
function TrimLeft(const S: unicodestring): unicodestring;
  begin
    Result := Trim(S, TTrimMode.Left);
  end;


{ TrimRight returns a copy of S with all blank characters on the right stripped off  }
function TrimRight(const S: unicodestring): unicodestring;
  begin
    Result := Trim(S, TTrimMode.Right);
  end;


Function InternalChangeCase(Const S : UnicodeString; FirstChar, LastChar: UnicodeChar): UnicodeString;
  const
    LaneHigh = UInt64($8000800080008000);
    LaneLow = UInt64($7fff7fff7fff7fff);
  var
    Len, Remaining : Integer;
    Src, Dst : PWideChar;
    V, LowBits, GeMask, LeMask, RangeMask, LowRep, HighRep : UInt64;
    C : UnicodeChar;
  begin
    Len:=Length(S);
    SetLength(Result,Len);
    if Len=0 then
      exit;
    Src:=PWideChar(S);
    Dst:=PWideChar(Result);
    Remaining:=Len;
    LowRep:=UInt64(Word(FirstChar))*UInt64($0001000100010001);
    HighRep:=UInt64(Word(LastChar))*UInt64($0001000100010001);
    while Remaining>=4 do
      begin
        V:=PUInt64(Src)^;
        LowBits:=V and LaneLow;
        GeMask:=((LowBits or LaneHigh)-LowRep) and LaneHigh;
        LeMask:=((HighRep or LaneHigh)-LowBits) and LaneHigh;
        RangeMask:=GeMask and LeMask and (not V) and LaneHigh;
        PUInt64(Dst)^:=V xor (RangeMask shr 10);
        Inc(Src,4);
        Inc(Dst,4);
        Dec(Remaining,4);
      end;
    while Remaining<>0 do
      begin
        C:=Src^;
        if (C>=FirstChar) and (C<=LastChar) then
          C:=UnicodeChar(Word(C) xor $20);
        Dst^:=C;
        Inc(Src);
        Inc(Dst);
        Dec(Remaining);
      end;
  end;


{   UpperCase returns a copy of S where all lowercase characters ( from a to z )
    have been converted to uppercase   }
Function UpperCase(Const S : UnicodeString) : UnicodeString;
  begin
    Result:=InternalChangeCase(S,'a','z');
  end;


{   LowerCase returns a copy of S where all uppercase characters ( from A to Z )
    have been converted to lowercase  }
Function Lowercase(Const S : UnicodeString) : UnicodeString;
  begin
    Result:=InternalChangeCase(S,'A','Z');
  end;


function LowerCase(c: UnicodeChar): UnicodeString;
  begin
    if (c>='A') and (c<='Z') then
      c:=UnicodeChar(Ord(c)+32);
    Result:=c;
  end;


function UnicodeUpperCase(const s : UnicodeString) : UnicodeString;{$ifdef SYSUTILSINLINE}inline;{$endif}
  begin
    result:=widestringmanager.UpperUnicodeStringProc(s);
  end;


function UnicodeLowerCase(const s : UnicodeString) : UnicodeString;{$ifdef SYSUTILSINLINE}inline;{$endif}
  begin
    result:=widestringmanager.LowerUnicodeStringProc(s);
  end;


function UnicodeCompareStr(const s1, s2 : UnicodeString) : PtrInt;{$ifdef SYSUTILSINLINE}inline;{$endif}
var
  I, CommonLength, Length1, Length2: SizeInt;
  P1, P2: PUnicodeChar;
begin
  P1:=Pointer(S1);
  P2:=Pointer(S2);
  if P1=P2 then
    Exit(0);

  Length1:=Length(S1);
  Length2:=Length(S2);
  CommonLength:=Length1;
  if Length2<CommonLength then
    CommonLength:=Length2;

  I:=0;
  while I+4<=CommonLength do
    begin
    if PQWord(P1+I)^<>PQWord(P2+I)^ then
      begin
      if P1[I]<>P2[I] then
        Exit(PtrInt(P1[I])-PtrInt(P2[I]));
      if P1[I+1]<>P2[I+1] then
        Exit(PtrInt(P1[I+1])-PtrInt(P2[I+1]));
      if P1[I+2]<>P2[I+2] then
        Exit(PtrInt(P1[I+2])-PtrInt(P2[I+2]));
      Exit(PtrInt(P1[I+3])-PtrInt(P2[I+3]));
      end;
    Inc(I,4);
    end;
  while I<CommonLength do
    begin
    if P1[I]<>P2[I] then
      Exit(PtrInt(P1[I])-PtrInt(P2[I]));
    Inc(I);
    end;
  Result:=Length1-Length2;
end;


function UnicodeSameStr(const s1, s2 : UnicodeString) : Boolean;{$ifdef SYSUTILSINLINE}inline;{$endif}
begin
  Result:=S1=S2;
end;


function UnicodeCompareText(const s1, s2 : UnicodeString) : PtrInt;{$ifdef SYSUTILSINLINE}inline;{$endif}
  begin
    result:=widestringmanager.CompareUnicodeStringProc(s1,s2,[coIgnoreCase]);
  end;


function UnicodeIsPlainAscii(P: PWideChar; Len: SizeInt): Boolean;
const
  NonAscii = QWord($ff80ff80ff80ff80);
  Space = QWord($0020002000200020);
  LaneHigh = QWord($8000800080008000);
  One = QWord($0001000100010001);
  Bit7 = QWord($0080008000800080);
var
  Block: QWord;
var
  I: SizeInt;
  C: Word;
begin
  I:=0;
  { four characters at a time: a lane above $7F, a lane below $20 (the
    subtraction borrows into the next lane only out of a lane that is
    below $20 itself, so a borrow can only send more text to the locale
    routines, never less) or a lane of exactly $7F }
  while I+4<=Len do
    begin
      Block:=PQWord(P+I)^;
      if ((Block and NonAscii)<>0) or
         (((Block-Space) and LaneHigh)<>0) or
         (((Block+One) and Bit7)<>0) then
        Exit(False);
      Inc(I,4);
    end;
  while I<Len do
    begin
      C:=Word(P[I]);
      if (C<$20) or (C>$7E) then
        Exit(False);
      Inc(I);
    end;
  Result:=True;
end;


function UnicodeSameTextBuffer(P1, P2: PWideChar; Len: SizeInt): Boolean;
const
  LaneHigh = QWord($8000800080008000);
  LaneLow = QWord($7fff7fff7fff7fff);
  UpperA = QWord($0041004100410041);
  UpperZ = QWord($005a005a005a005a);
var
  A, B, ALow, BLow, ARange, BRange: QWord;
var
  I: SizeInt;
  CA, CB: Word;
  Tail: UnicodeString;
begin
  if (P1=P2) or (Len<=0) then
    Exit(True);
  if not (UnicodeIsPlainAscii(P1,Len) and UnicodeIsPlainAscii(P2,Len)) then
    begin
      SetString(Tail,P2,Len);
      Exit(widestringmanager.CompareUnicodeBufferToStringProc(P1,Len,Tail,[coIgnoreCase])=0);
    end;
  I:=0;
  { four characters at a time; a differing block is compared again with
    A..Z folded to a..z lane-wise (bit 15 of a lane marks a letter, moved
    down to bit 5, the ASCII case bit) }
  while I+4<=Len do
    begin
      A:=PQWord(P1+I)^;
      B:=PQWord(P2+I)^;
      if A<>B then
        begin
          ALow:=A and LaneLow;
          BLow:=B and LaneLow;
          ARange:=((ALow or LaneHigh)-UpperA) and ((UpperZ or LaneHigh)-ALow) and LaneHigh;
          BRange:=((BLow or LaneHigh)-UpperA) and ((UpperZ or LaneHigh)-BLow) and LaneHigh;
          if (A xor (ARange shr 10))<>(B xor (BRange shr 10)) then
            Exit(False);
        end;
      Inc(I,4);
    end;
  while I<Len do
    begin
      CA:=Word(P1[I]);
      CB:=Word(P2[I]);
      if CA<>CB then
        begin
          if (CA>=Ord('A')) and (CA<=Ord('Z')) then
            Inc(CA,32);
          if (CB>=Ord('A')) and (CB<=Ord('Z')) then
            Inc(CB,32);
          if CA<>CB then
            Exit(False);
        end;
      Inc(I);
    end;
  Result:=True;
end;


function UnicodeSameText(const s1, s2 : UnicodeString) : Boolean;
var
  L1, L2: SizeInt;
begin
  if Pointer(s1)=Pointer(s2) then
    Exit(True);
  L1:=Length(s1);
  L2:=Length(s2);
  if L1=L2 then
    Result:=UnicodeSameTextBuffer(PWideChar(Pointer(s1)),PWideChar(Pointer(s2)),L1)
  else if UnicodeIsPlainAscii(PWideChar(Pointer(s1)),L1) and
          UnicodeIsPlainAscii(PWideChar(Pointer(s2)),L2) then
    { no printable ASCII character is ignorable and none expands, so
      plain-ASCII text of different lengths is never the same text }
    Result:=False
  else
    Result:=widestringmanager.CompareUnicodeStringProc(s1,s2,[coIgnoreCase])=0;
end;


{ we've no templates, but with includes we can simulate this :) }
{$macro on}
{$define INWIDEFORMAT}
{$define INUNICODESTRING}
{$define TFormatString:=unicodestring}
{$define TFormatChar:=unicodechar}

Function UnicodeFormatGeneral (Const Fmt : UnicodeString; const Args : Array of const; Const FormatSettings: TFormatSettings) : UnicodeString;
{$i System.SysUtils.Format.inc}


{$undef TFormatString}
{$undef TFormatChar}
{$undef INUNICODESTRING}
{$undef INWIDEFORMAT}
{$macro off}

Function TryUnicodeFormatSimple(Const Fmt : UnicodeString;
  const Args : Array of const; Const FormatSettings: TFormatSettings;
  Out Value: UnicodeString): Boolean;
var
  ArgIndex,Capacity,DigitCount,I,L,Precision,ResultLength,Start: Integer;
  Digits: Array[0..19] of UnicodeChar;
  Negative: Boolean;
  Part: UnicodeString;
  UnsignedValue: QWord;

  Procedure EnsureCapacity(Additional: Integer); inline;
  var
    Required: Integer;
  begin
    Required:=ResultLength+Additional;
    if Required<=Capacity then
      exit;
    if Capacity=0 then
      Capacity:=L+32;
    if Capacity<64 then
      Capacity:=64;
    while Capacity<Required do
      Capacity:=Capacity*2;
    SetLength(Value,Capacity);
  end;

  Procedure AppendSlice(SliceStart,Count: Integer); inline;
  begin
    if Count<=0 then
      exit;
    EnsureCapacity(Count);
    Move(Fmt[SliceStart],Value[ResultLength+1],Count*SizeOf(UnicodeChar));
    Inc(ResultLength,Count);
  end;

  Procedure AppendPart; inline;
  var
    PartLength: Integer;
  begin
    PartLength:=Length(Part);
    if PartLength=0 then
      exit;
    EnsureCapacity(PartLength);
    Move(Part[1],Value[ResultLength+1],PartLength*SizeOf(UnicodeChar));
    Inc(ResultLength,PartLength);
  end;

  { 8-bit text that is plain ASCII: widened in place, True; other text is left to its code page's conversion }
  Function AppendAscii(Source: PAnsiChar; Count: SizeInt): Boolean;
  var
    Index: SizeInt;
  begin
    Result:=True;
    if Count<=0 then
      exit;
    for Index:=0 to Count-1 do
      if Ord(Source[Index])>=128 then
        exit(False);
    EnsureCapacity(Count);
    for Index:=0 to Count-1 do
      Value[ResultLength+1+Index]:=UnicodeChar(Ord(Source[Index]));
    Inc(ResultLength,Count);
  end;

  Procedure AppendWide(Source: PWideChar; Count: SizeInt);
  begin
    if Count<=0 then
      exit;
    EnsureCapacity(Count);
    Move(Source^,Value[ResultLength+1],Count*SizeOf(UnicodeChar));
    Inc(ResultLength,Count);
  end;

  Procedure AppendUnsigned(Number: QWord; IsNegative: Boolean); inline;
  begin
    DigitCount:=0;
    repeat
      Digits[DigitCount]:=UnicodeChar(Ord('0')+Number mod 10);
      Number:=Number div 10;
      Inc(DigitCount);
    until Number=0;
    EnsureCapacity(DigitCount+Ord(IsNegative));
    if IsNegative then
      begin
      Inc(ResultLength);
      Value[ResultLength]:='-';
      end;
    while DigitCount>0 do
      begin
      Dec(DigitCount);
      Inc(ResultLength);
      Value[ResultLength]:=Digits[DigitCount];
      end;
  end;

begin
  Result:=False;
  L:=Length(Fmt);
  Capacity:=0;
  Value:='';
  ResultLength:=0;
  ArgIndex:=0;
  I:=1;
  Start:=1;
  while I<=L do
    begin
    if Fmt[I]<>'%' then
      begin
      Inc(I);
      continue;
      end;
    AppendSlice(Start,I-Start);
    Inc(I);
    if I>L then
      exit;
    if Fmt[I]='%' then
      begin
      EnsureCapacity(1);
      Inc(ResultLength);
      Value[ResultLength]:='%';
      Inc(I);
      Start:=I;
      continue;
      end;
    if ArgIndex>High(Args) then
      exit;
    Case Fmt[I] of
      'd','D':
        Case Args[ArgIndex].VType of
          vtInteger:
            begin
            Negative:=Args[ArgIndex].VInteger<0;
            if Negative then
              UnsignedValue:=QWord(-(Int64(Args[ArgIndex].VInteger)+1))+1
            else
              UnsignedValue:=Args[ArgIndex].VInteger;
            AppendUnsigned(UnsignedValue,Negative);
            end;
          vtInt64:
            begin
            Negative:=Args[ArgIndex].VInt64^<0;
            if Negative then
              UnsignedValue:=QWord(-(Args[ArgIndex].VInt64^+1))+1
            else
              UnsignedValue:=Args[ArgIndex].VInt64^;
            AppendUnsigned(UnsignedValue,Negative);
            end;
          vtQWord:
            begin
            Negative:=Int64(Args[ArgIndex].VQWord^)<0;
            if Negative then
              UnsignedValue:=QWord(-(Int64(Args[ArgIndex].VQWord^)+1))+1
            else
              UnsignedValue:=Args[ArgIndex].VQWord^;
            AppendUnsigned(UnsignedValue,Negative);
            end;
          else
            exit;
        end;
      'u','U':
        begin
        Case Args[ArgIndex].VType of
          vtInteger:
            UnsignedValue:=Cardinal(Args[ArgIndex].VInteger);
          vtInt64:
            UnsignedValue:=QWord(Args[ArgIndex].VInt64^);
          vtQWord:
            UnsignedValue:=Args[ArgIndex].VQWord^;
          else
            exit;
        end;
        AppendUnsigned(UnsignedValue,False);
        end;
      's','S':
        Case Args[ArgIndex].VType of
          vtUnicodeString:
            begin
            Part:=UnicodeString(Args[ArgIndex].VUnicodeString);
            AppendPart;
            end;
          vtWideChar:
            begin
            EnsureCapacity(1);
            Inc(ResultLength);
            Value[ResultLength]:=UnicodeChar(Args[ArgIndex].VWideChar);
            end;
          { vtAnsiString: an AnsiString argument (a string literal goes as vtUnicodeString where the default
            string is UnicodeString). vtChar: an AnsiChar, or a character literal (Delphi: vtWideChar) }
          vtAnsiString:
            if not AppendAscii(PAnsiChar(Args[ArgIndex].VAnsiString),Length(AnsiString(Args[ArgIndex].VAnsiString))) then
              begin
              Part:=UnicodeString(AnsiString(Args[ArgIndex].VAnsiString));
              AppendPart;
              end;
          vtChar:
            begin
            { by its ordinal value, as Delphi: through the system code page an AnsiChar #128..#255 became '?'
              (code page 949: a lone lead byte) }
            EnsureCapacity(1);
            Inc(ResultLength);
            Value[ResultLength]:=UnicodeChar(Ord(Args[ArgIndex].VChar));
            end;
          vtPChar:
            if (Args[ArgIndex].VPChar<>nil) and
               not AppendAscii(Args[ArgIndex].VPChar,StrLen(Args[ArgIndex].VPChar)) then
              begin
              Part:=UnicodeString(AnsiString(Args[ArgIndex].VPChar));
              AppendPart;
              end;
          vtPWideChar:
            if Args[ArgIndex].VPWideChar<>nil then
              AppendWide(Args[ArgIndex].VPWideChar,StrLen(Args[ArgIndex].VPWideChar));
          vtString:
            if not AppendAscii(@Args[ArgIndex].VString^[1],Length(Args[ArgIndex].VString^)) then
              begin
              Part:=UnicodeString(Args[ArgIndex].VString^);
              AppendPart;
              end;
          else
            exit;
        end;
      'f','F':
        begin
        Precision:=-1;
        Case Args[ArgIndex].VType of
          vtExtended:
            Part:=FloatToStrF(Args[ArgIndex].VExtended^,ffFixed,9999,
              Precision,FormatSettings);
          vtCurrency:
            Part:=FloatToStrF(Args[ArgIndex].VCurrency^,ffFixed,9999,
              Precision,FormatSettings);
          else
            exit;
        end;
        AppendPart;
        end;
      '.':
        begin
        Precision:=0;
        Inc(I);
        Start:=I;
        while (I<=L) and (Fmt[I]>='0') and (Fmt[I]<='9') do
          begin
          if Precision>(High(Integer)-(Ord(Fmt[I])-Ord('0'))) div 10 then
            exit;
          Precision:=Precision*10+Ord(Fmt[I])-Ord('0');
          Inc(I);
          end;
        if (I=Start) or (I>L) or
           ((Fmt[I]<>'f') and (Fmt[I]<>'F')) then
          exit;
        Case Args[ArgIndex].VType of
          vtExtended:
            Part:=FloatToStrF(Args[ArgIndex].VExtended^,ffFixed,9999,
              Precision,FormatSettings);
          vtCurrency:
            Part:=FloatToStrF(Args[ArgIndex].VCurrency^,ffFixed,9999,
              Precision,FormatSettings);
          else
            exit;
        end;
        AppendPart;
        end;
      else
        exit;
    end;
    Inc(ArgIndex);
    Inc(I);
    Start:=I;
    end;
  if Start=1 then
    Value:=Fmt
  else
    begin
    AppendSlice(Start,L-Start+1);
    SetLength(Value,ResultLength);
    end;
  Result:=True;
end;

Function UnicodeFormat (Const Fmt : UnicodeString; const Args : Array of const; Const FormatSettings: TFormatSettings) : UnicodeString;
var
  I,Precision: Integer;
begin
  If Length(Fmt)=0 then
    exit('');
  { Keep the common one-argument forms out of UnicodeFormatGeneral: entering
    that parser would construct its large stack frame and initialize all of
    its managed temporaries before it could take the same decision. }
  If (Length(Fmt)=2) and (High(Args)=0) and (Fmt[1]='%') then
    Case Fmt[2] of
      's','S':
        Case Args[0].VType of
          vtUnicodeString:
            exit(UnicodeString(Args[0].VUnicodeString));
          vtWideChar:
            exit(UnicodeString(WideChar(Args[0].VWideChar)));
        end;
      'd','D':
        Case Args[0].VType of
          vtInteger:
            exit(IntToStr(Args[0].VInteger));
          vtInt64:
            exit(IntToStr(Args[0].VInt64^));
          vtQWord:
            exit(IntToStr(Int64(Args[0].VQWord^)));
        end;
      'u','U':
        Case Args[0].VType of
          vtInteger:
            exit(UIntToStr(Cardinal(Args[0].VInteger)));
          vtInt64:
            exit(UIntToStr(QWord(Args[0].VInt64^)));
          vtQWord:
            exit(UIntToStr(Args[0].VQWord^));
        end;
    end;
  { An exact single fixed-point conversion is another common complete format,
    not a prefix of the general grammar.  Parse it here so FloatToStrF can
    produce the result directly instead of entering the large format parser,
    allocating a second temporary string and copying it into the output. }
  If (High(Args)=0) and (Length(Fmt)>=2) and (Fmt[1]='%') and
     ((Fmt[Length(Fmt)]='f') or (Fmt[Length(Fmt)]='F')) then
    begin
    Precision:=-1;
    if Length(Fmt)=2 then
      I:=Length(Fmt)
    else if (Fmt[2]='.') and (Length(Fmt)>3) then
      begin
      Precision:=0;
      I:=3;
      while (I<Length(Fmt)) and (Fmt[I]>='0') and (Fmt[I]<='9') do
        begin
        if Precision>(High(Integer)-(Ord(Fmt[I])-Ord('0'))) div 10 then
          break;
        Precision:=Precision*10+Ord(Fmt[I])-Ord('0');
        Inc(I);
        end;
      end
    else
      I:=0;
    if I=Length(Fmt) then
      Case Args[0].VType of
        vtExtended:
          exit(FloatToStrF(Args[0].VExtended^,ffFixed,9999,Precision,
            FormatSettings));
        vtCurrency:
          exit(FloatToStrF(Args[0].VCurrency^,ffFixed,9999,Precision,
            FormatSettings));
      end;
    end;
  if TryUnicodeFormatSimple(Fmt,Args,FormatSettings,Result) then
    exit;
  Result:=UnicodeFormatGeneral(Fmt,Args,FormatSettings);
end;

Function UnicodeFormat (Const Fmt : UnicodeString; const Args : Array of const) : UnicodeString;
begin
  Result:=UnicodeFormat(Fmt,Args,DefaultFormatSettings);
end;

Function Format (Const Fmt : UnicodeString; const Args : Array of const; Const FormatSettings: TFormatSettings) : UnicodeString;

begin
  { Format is the Delphi-facing entry point.  Keep its overwhelmingly common
    exact string substitution on this small wrapper instead of paying for the
    numeric dispatch in UnicodeFormat as well. }
  If (Length(Fmt)=2) and (High(Args)=0) and (Fmt[1]='%') and
     ((Fmt[2]='s') or (Fmt[2]='S')) then
    Case Args[0].VType of
      vtUnicodeString:
        exit(UnicodeString(Args[0].VUnicodeString));
      vtWideChar:
        exit(UnicodeString(WideChar(Args[0].VWideChar)));
    end;
  Result:=UnicodeFormat(Fmt,Args,FormatSettings);
end;


Function Format (Const Fmt : UnicodeString; const Args : Array of const) : UnicodeString;
begin
  Result:=UnicodeFormat(Fmt,Args,DefaultFormatSettings);
end;



Function UnicodeFormatBuf (Var Buffer; BufLen : Cardinal;
                     Const Fmt ; fmtLen : Cardinal;
                     Const Args : Array of const; Const FormatSettings: TFormatSettings) : Cardinal;
Var
  S,F : UnicodeString;

begin
  Setlength(F,fmtlen);
  if fmtlen > 0 then
    Move(fmt,F[1],fmtlen*sizeof(Unicodechar));
  S:=UnicodeFormat(F,Args,FormatSettings);
  If Cardinal(Length(S))<Buflen then
    Result:=Length(S)
  else
    Result:=Buflen;
  Move(S[1],Buffer,Result*SizeOf(UnicodeChar));
end;

Function UnicodeFormatBuf (Var Buffer; BufLen : Cardinal;
                     Const Fmt; fmtLen : Cardinal;
                     Const Args : Array of const) : Cardinal;

begin
  Result:=UnicodeFormatBuf(Buffer,BufLEn,Fmt,FmtLen,Args,DefaultFormatSettings);
end;


Procedure UnicodeFmtStr(Var Res: UnicodeString; Const Fmt : UnicodeString; Const args: Array of const; Const FormatSettings: TFormatSettings);
begin
  Res:=UnicodeFormat(Fmt,Args,FormatSettings);
end;


Procedure UnicodeFmtStr(Var Res: UnicodeString; Const Fmt : UnicodeString; Const args: Array of const);
begin
  UnicodeFmtStr(Res,Fmt,Args,DefaultFormatSettings);
end;


function StrMove(dest,source : PWideChar;l : SizeInt) : PWideChar; overload;
 begin
   move(source^,dest^,l*2);
   Result:=dest;
 end;


function StrPLCopy(Dest: PWideChar; const Source: UnicodeString; MaxLen: SizeUInt): PWideChar; overload;
var Len: SizeUInt;
begin
  Len := length(Source);
  if Len > MaxLen then
    Len := MaxLen;
  Move(Source[1], Dest^, Len*sizeof(WideChar));
  Dest[Len] := #0;
  StrPLCopy := Dest;
end;


function StrPCopy(Dest: PWideChar; const Source: UnicodeString): PWideChar; overload;
begin
  StrPCopy := StrPLCopy(Dest, Source, length(Source));
end;


function StrScan(P: PWideChar; C: WideChar): PWideChar;
Var
   count: SizeInt;
Begin
 count := 0;
 { As in Borland Pascal, if looking for NULL return null }
 if C = #0 then
 begin
   StrScan := @(P[StrLen(P)]);
   exit;
 end;
 { Find first matching character of Ch in Str }
 while P[count] <> #0 do
 begin
   if C = P[count] then
    begin
        StrScan := @(P[count]);
        exit;
    end;
   Inc(count);
 end;
 { nothing found. }
 StrScan := nil;
end;


function StrPas(Str: PWideChar): UnicodeString;overload;
begin
  Result:=Str;
end;


function strecopy(dest,source : pwidechar) : pwidechar;
  var
    counter: sizeint;
  begin
    counter := indexword(source^,-1,0);
    { counter+1 will move zero terminator }
    move(source^,dest^,(counter+1)*2);
    result:=dest+counter;
  end;


function strend(p : pwidechar) : pwidechar;
  begin
    result:=p+indexword(p^,-1,0);
  end;


function strcat(dest,source : pwidechar) : pwidechar;
  begin
    strcopy(strend(dest),source);
    strcat:=dest;
  end;


function strcomp(str1,str2 : pwidechar) : SizeInt;
  var
    counter: sizeint;
    c1, c2: widechar;
  begin
    counter:=0;
    repeat
      c1:=str1[counter];
      c2:=str2[counter];
      inc(counter);
    until (c1<>c2) or
          (c1=#0) or
          (c2=#0);
    strcomp:=ord(c1)-ord(c2);
  end;


function strlcomp(str1,str2 : pwidechar;l : SizeInt) : SizeInt;
  var
    counter: sizeint;
    c1, c2: widechar;
  begin
    if l = 0 then
      begin
        strlcomp := 0;
        exit;
      end;
    counter:=0;
    repeat
      c1:=str1[counter];
      c2:=str2[counter];
      inc(counter);
   until (c1<>c2) or (counter>=l) or
         (c1=#0) or (c2=#0);
    strlcomp:=ord(c1)-ord(c2);
  end;


{ the str* functions are not supposed to support internationalisation;
  system.upcase(widechar) does support it (although this is
  Delphi-incompatible) }
function simplewideupcase(w: widechar): widechar;
  begin
    if w in ['a'..'z'] then
      result:=widechar(ord(w)-32)
    else
      result:=w;
  end;


function stricomp(str1,str2 : pwidechar) : SizeInt;
  var
   counter: sizeint;
   c1, c2: widechar;
  begin
    counter := 0;
    c1:=simplewideupcase(str1[counter]);
    c2:=simplewideupcase(str2[counter]);
    while c1=c2 do
      begin
        if (c1=#0) or (c2=#0) then break;
        inc(counter);
        c1:=simplewideupcase(str1[counter]);
        c2:=simplewideupcase(str2[counter]);
      end;
    stricomp:=ord(c1)-ord(c2);
  end;


function strlcat(dest,source : pwidechar;l : SizeInt) : pwidechar;
  var
    destend : pwidechar;
  begin
    destend:=strend(dest);
    dec(l,destend-dest);
    if l>0 then
      strlcopy(destend,source,l);
    strlcat:=dest;
  end;


function strrscan(p : pwidechar;c : widechar) : pwidechar;
  var
   count: sizeint;
   index: sizeint;
  begin
    count:=strlen(p);
    { As in Borland Pascal , if looking for NULL return null }
    if c=#0 then
      begin
        strrscan:=@(p[count]);
        exit;
      end;
    dec(count);
    for index:=count downto 0 do
      begin
        if c=p[index] then
          begin
            strrscan:=@(p[index]);
            exit;
          end;
      end;
    { nothing found. }
    strrscan:=nil;
  end;


function strlower(p : pwidechar) : pwidechar;
  var
   counter: SizeInt;
   c: widechar;
  begin
    counter:=0;
    repeat
      c:=p[counter];
      if c in [#65..#90] then
        p[counter]:=widechar(ord(c)+32);
      inc(counter);
    until c=#0;
    strlower:=p;
  end;


function strupper(p : pwidechar) : pwidechar;
  var
   counter: SizeInt;
   c: widechar;
  begin
    counter:=0;
    repeat
      c:=p[counter];
      if c in [#97..#122] then
        p[counter]:=widechar(ord(c)-32);
      inc(counter);
    until c=#0;
    strupper:=p;
  end;


function strlicomp(str1,str2 : pwidechar;l : SizeInt) : SizeInt;
  var
   counter: sizeint;
   c1, c2: AnsiChar;
  begin
    counter := 0;
    if l=0 then
      begin
        strlicomp := 0;
        exit;
      end;
    repeat
      c1:=simplewideupcase(str1[counter]);
      c2:=simplewideupcase(str2[counter]);
      if (c1=#0) or (c2=#0) then break;
      inc(counter);
    until (c1<>c2) or (counter>=l);
    strlicomp:=ord(c1)-ord(c2);
  end;


function strpos(str1,str2 : pwidechar) : pwidechar;
  var
    p : pwidechar;
    lstr2 : SizeInt;
  begin
    strpos:=nil;
    { an empty text is nowhere: its place would be the end, and a search on from there reads past it }
    if (str1=nil) or (str2=nil) or (str2^=#0) then
      exit;
    p:=strscan(str1,str2^);
    if p=nil then
       exit;
    lstr2:=strlen(str2);
    while p<>nil do
      begin
        if strlcomp(p,str2,lstr2)=0 then
          begin
             strpos:=p;
             exit;
          end;
        inc(p);
        p:=strscan(p,str2^);
      end;
  end;


function strnew(p : pwidechar) : pwidechar; overload;
  var
    len: sizeint;
  begin
    result:=nil;
    if p=nil then
      exit;
    len:=strlen(p)+1;
    result:=WideStrAlloc(Len);
    if result<>nil then
      strmove(result,p,len);
  end;


function WideStrAlloc(Size: cardinal): PWideChar;
  begin
    { the bytes, with the four of the size itself, have to fit in them }
    if Size>(High(cardinal)-sizeof(cardinal)) div sizeof(widechar) then
      OutOfMemoryError;
    getmem(result,size*2+sizeof(cardinal));
    PCardinal(result)^:=size*2+sizeof(cardinal);
    result:=PWideChar(PByte(result)+sizeof(cardinal));
  end;

function StrAlloc(Size: cardinal): PChar;
  begin
    result:=WideStrAlloc(Size);
  end;

function StrBufSize(str: pwidechar): cardinal;
  begin
    if assigned(str) then
      result:=((PCardinal(PByte(str)-sizeof(cardinal))^)-sizeof(cardinal)) div sizeof(widechar)
    else
      result := 0;
  end;

procedure StrDispose(str: pwidechar);
begin
  if assigned(str) then
   begin
     str:=PWideChar(PByte(str)-sizeof(cardinal));
     freemem(str,PCardinal(str)^);
   end;
end;


{ the symmetric simple-wide ASCII fold as a character predicate }
function TextCharsEqual(A,B : WideChar) : Boolean; inline;
var
  CA,CB : Cardinal;
begin
  CA:=Ord(A);
  CB:=Ord(B);
  if (CA>=Ord('A')) and (CA<=Ord('Z')) then
    Inc(CA,32);
  if (CB>=Ord('A')) and (CB<=Ord('Z')) then
    Inc(CB,32);
  Result:=CA=CB;
end;

function TextPos(Str,SubStr : PWideChar) : PWideChar;
var
  P,S,Q : PWideChar;
begin
  { in-place candidate scan with the simple-wide ASCII fold - the old
    path built two heap copies and lowercased both on every call, and a
    nil argument was a raw AV (measured DCC64 does the same - a defect,
    not a canvas: nil and an empty pattern return nil, as DCC measures
    for the empty pattern) }
  Result:=nil;
  if (Str=nil) or (SubStr=nil) or (SubStr^=#0) then
    exit;
  P:=Str;
  while P^<>#0 do
    begin
    S:=P;
    Q:=SubStr;
    while (Q^<>#0) and (S^<>#0) and (TextCharsEqual(S^,Q^)) do
      begin
      Inc(S);
      Inc(Q);
      end;
    if Q^=#0 then
      exit(P);
    Inc(P);
    end;
end;



function BytesOf(const Val: UnicodeString): TBytes;
begin
  Result:=TEncoding.Default.GetBytes(Val);
end;


function BytesOf(const Val: WideChar): TBytes; overload;
begin
  Result:=TEncoding.Default.GetBytes(Val);
end;

function StringOf(const Bytes: TBytes): UnicodeString;
begin
  Result:=TEncoding.Default.GetString(Bytes);
end;


function WideBytesOf(const Value: UnicodeString): TBytes;
var
  Len:Integer;
begin
  Len:=Length(Value)*SizeOf(UnicodeChar);
  SetLength(Result,Len);
  if Len>0 then
    Move(Value[1],Result[0],Len);
end;

function WideStringOf(const Value: TBytes): UnicodeString;
var
  Len:Integer;
begin
  Len:=Length(Value) div SizeOf(UnicodeChar);
  SetLength(Result,Len);
  if Len>0 then
    Move(Value[0],Result[1],Len*SizeOf(UnicodeChar));
end;

function ByteLength(const S: UnicodeString): Integer;
begin
  Result:=Length(S)*SizeOf(UnicodeChar);
end;

{$macro on}
{$define INUNICODESTRINGREPLACE}
{$define SRString:=UnicodeString}
{$define SRUpperCase:=UnicodeUppercase}
{$define SRPCHAR:=PUnicodeChar}
{$define SRCHAR:=UnicodeChar}
{$define SRINDEXCHAR:=IndexWord}
{$define SRCOMPARECHAR:=CompareWord}

{ The two searches the printable-ASCII case-insensitive instance of the
  replace engine below makes instead of IndexWord and CompareWord.  Both texts
  are printable ASCII there - the caller answers for that - so ORing bit 5
  folds a letter onto its lower case and maps nothing else onto it.  Leaves,
  their arguments in registers. }

{ like IndexWord for a letter, given in lower case, found in either case }
function UnicodeFoldIndex(P: PUnicodeChar; Count: SizeInt; Target: Word): SizeInt;
const
  LaneOne = QWord($0001000100010001);
  LaneHigh = QWord($8000800080008000);
  LaneCase = QWord($0020002000200020);
var
  Lanes, X, Z: QWord;
var
  I: SizeInt;
begin
  { a hit where the search starts first: the dense case pays nothing more }
  if (Count>0) and ((Word(P^) or $20)=Target) then
    Exit(0);
  I:=0;
  { four characters a step: a zero lane marks a hit, and the lowest set bit
    of the zero test belongs to the first of them }
  Lanes:=QWord(Target)*LaneOne;
  while I+4<=Count do
    begin
      X:=(PQWord(@P[I])^ or LaneCase) xor Lanes;
      Z:=(X-LaneOne) and not X and LaneHigh;
      if Z<>0 then
        Exit(I+SizeInt(BsfQWord(Z) shr 4));
      Inc(I,4);
    end;
  while I<Count do
    begin
      if (Word(P[I]) or $20)=Target then
        Exit(I);
      Inc(I);
    end;
  Result:=-1;
end;

{ like CompareWord(...)=0 by ASCII case folding: the same character, or the
  same letter in the other case }
function UnicodeFoldSame(A, B: PUnicodeChar; Len: SizeInt): Boolean;
var
  I: SizeInt;
  CA, CB: Word;
begin
  for I:=0 to Len-1 do
    begin
      CA:=Word(A[I]);
      CB:=Word(B[I]);
      if CA<>CB then
        begin
          if (CA or $20)<>(CB or $20) then
            Exit(False);
          if Cardinal((CA or $20)-Ord('a'))>=26 then
            Exit(False);
        end;
    end;
  Result:=True;
end;

{ the printable-ASCII case-insensitive instance, entered from the engine below }
{$define SRASCIIFOLD}
function UnicodeStringReplaceAsciiFold(const S, OldPattern, NewPattern: UnicodeString;
  Flags: TReplaceFlags; Out aCount : Integer): UnicodeString;
{$i System.SysUtils.StringReplace.inc}
{$undef SRASCIIFOLD}

Function UnicodeStringReplace(const S, OldPattern, NewPattern: Unicodestring;  Flags: TReplaceFlags): Unicodestring;

Var
  C : Integer;

begin
  Result:=UnicodeStringReplace(S,OldPattern,NewPattern,Flags,C);
end;

Function StringReplace(const S : UnicodeString; OldPattern, NewPattern: WideChar;  Flags: TReplaceFlags): Unicodestring;

Var
  C : Integer;

begin
  Result:=UnicodeStringReplace(S,OldPattern,NewPattern,Flags,C);
end;

function UnicodeStringReplace(const S, OldPattern, NewPattern: UnicodeString;  Flags: TReplaceFlags; Out aCount : Integer): UnicodeString;
{$i System.SysUtils.StringReplace.inc}

{$undef INUNICODESTRINGREPLACE}
{$undef SRString}
{$undef SRUpperCase}
{$undef SRPCHAR}
{$undef SRCHAR}
{$undef SRINDEXCHAR}
{$undef SRCOMPARECHAR}

function StringReplace(const S, OldPattern, NewPattern: UnicodeString;  Flags: TReplaceFlags): UnicodeString;

begin
  Result:=UnicodeStringReplace(S,OldPattern,NewPattern,Flags);
end;

function StringReplace(const S, OldPattern, NewPattern: UnicodeString;  Flags: TReplaceFlags; Out aCount : Integer): UnicodeString;

begin
  Result:=UnicodeStringReplace(S,OldPattern,NewPattern,Flags,aCount);
end;

function UTF8ArrayToString(const A: array of Byte): UnicodeString;
var
  Len: SizeInt;
  Raw: RawByteString;
begin
  Len := 0;
  while (Len < Length(A)) and (A[Len] <> 0) do
    Inc(Len);
  Result := '';
  if Len > 0 then
  begin
    Raw := '';
    SetString(Raw, PAnsiChar(@A[0]), Len);
    Result := UTF8Decode(Raw);
  end;
end;
  {
    *********************************************************************
    Copyright (C) 2012 Paul Ishenin,
    member of the Free Pascal Development Team

    See the file COPYING.FPC, included in this distribution,
    for details about the copyright.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.
    *********************************************************************
}

{ TEncoding }

class function TEncoding.GetStandard(Se: TStandardEncoding; Ctr: TCreateEncodingProc): TEncoding;
begin
  Result := FStandardEncodings[Se];
  if Assigned(Result) then
  begin
{$ifdef FPC_HAS_FEATURE_THREADING}
    ReadDependencyBarrier; // Read Result contents (by caller) after Result pointer.
{$endif}
    Exit;
  end;

  Result := Ctr();
{$ifdef FPC_HAS_FEATURE_THREADING}
  WriteBarrier; // Write FStandardEncodings[Se] after Result contents.
  if InterlockedCompareExchange(Pointer(FStandardEncodings[Se]), Pointer(Result), nil) <> nil then
  begin
    Result.Free;
    Result := FStandardEncodings[Se];
  end;
{$else}
  FStandardEncodings[Se] := Result;
{$endif}
end;

class function TEncoding.CreateANSI: TEncoding;
var
  Cp: TSystemCodePage;
begin
  Cp := DefaultSystemCodePage;
  if Assigned(widestringmanager.GetStandardCodePageProc) then
    Cp := widestringmanager.GetStandardCodePageProc(scpAnsi);
  Result := TMBCSEncoding.Create(Cp);
end;

class function TEncoding.GetANSI: TEncoding;
begin
  Result := GetStandard(seAnsi, @CreateANSI);
end;

procedure CheckEncodingSourceSpan(Index, Count, SpanLength: Integer;
  CharacterIndex: Boolean); inline;
begin
  if Index<0 then
    begin
    if CharacterIndex then
      raise EEncodingError.CreateFmt(SCharacterIndexOutOfBounds,[Index])
    else
      raise EEncodingError.CreateFmt(SByteIndexOutOfBounds,[Index]);
    end;
  if Count<0 then
    raise EEncodingError.CreateFmt(SInvalidCount,[Count]);
  if Index>SpanLength then
    raise EEncodingError.CreateFmt(SInvalidCount,[Count]);
  if Count>SpanLength-Index then
    raise EEncodingError.CreateFmt(SInvalidCount,[Count]);
end;

function TEncoding.GetAnsiBytes(const S: ansistring): TBytes;
begin
  if S='' then
    Result := nil
  else
    Result := GetAnsiBytes(S, 1, Length(S));
end;

function TEncoding.GetAnsiBytes(const S: ansistring; CharIndex, CharCount: Integer
  ): TBytes;
begin
  if CharIndex<1 then
    raise EEncodingError.CreateFmt(SCharacterIndexOutOfBounds,[CharIndex]);
  CheckEncodingSourceSpan(CharIndex-1,CharCount,Length(S),True);
  if CharCount=0 then
    exit(nil);
  Result := GetAnsiBytes(Pointer(@S[CharIndex]),CharCount);
end;

function TEncoding.GetAnsiString(const Bytes: TBytes): ansistring;
begin
  if Length(Bytes)=0 then
    Result := ''
  else
    Result := GetAnsiString(Bytes, 0, Length(Bytes));
end;

function TEncoding.GetAnsiString(const Bytes: TBytes; ByteIndex,
  ByteCount: Integer): ansistring;
begin
  if (Bytes=nil) and (ByteCount<>0) then
    raise EEncodingError.Create(SInvalidSourceArray);
  CheckEncodingSourceSpan(ByteIndex,ByteCount,Length(Bytes),False);
  if ByteCount=0 then
    Result := ''
  else
    Result := GetAnsiString(Pointer(@Bytes[ByteIndex]),ByteCount);
  SetCodePage(RawByteString(Result), DefaultSystemCodePage, False);
end;

class function TEncoding.CreateASCII: TEncoding;
begin
  Result := TMBCSEncoding.Create(CP_ASCII);
end;

class function TEncoding.GetASCII: TEncoding;
begin
  Result := GetStandard(seAscii, @CreateASCII);
end;

class function TEncoding.CreateBigEndianUnicode: TEncoding;
begin
  Result := TBigEndianUnicodeEncoding.Create;
end;

class function TEncoding.GetBigEndianUnicode: TEncoding;
begin
  Result := GetStandard(seBigEndianUnicode, @CreateBigEndianUnicode);
end;

class function TEncoding.GetDefault: TEncoding;
begin
  Result := GetSystemEncoding;
end;

class function TEncoding.GetSystemEncoding: TEncoding;
var
  Cp: TSystemCodePage;
  Head: TEncoding;
begin
  repeat
    Cp := DefaultSystemCodePage;
    Head := FSystemEncodingsList; // Must not be re-read until InterlockedCompareExchange to guarantee that search was performed against this head.
{$ifdef FPC_HAS_FEATURE_THREADING}
    ReadDependencyBarrier; // Read Head contents after Head pointer.
{$endif}
    Result := Head;
    while Assigned(Result) do
      if Result.CodePage = Cp then
        Exit
      else
        Result := Result.FNext;

    // not found - create new encoding at first position
    Result := TMBCSEncoding.Create(Cp);
    Result.FNext := Head;
{$ifdef FPC_HAS_FEATURE_THREADING}
    WriteBarrier; // Write FSystemEncodingsList after Result contents.
    if InterlockedCompareExchange(Pointer(FSystemEncodingsList), Pointer(Result), Pointer(Head)) = Pointer(Head) then
      break
    else
      Result.Free;
{$else}
    FSystemEncodingsList := Result;
    break;
{$endif}
  until false;
end;

class function TEncoding.CreateUnicode: TEncoding;
begin
  Result := TUnicodeEncoding.Create;
end;

class function TEncoding.GetUnicode: TEncoding;
begin
  Result := GetStandard(seUnicode, @CreateUnicode);
end;

class function TEncoding.CreateUTF7: TEncoding;
begin
  Result := TUTF7Encoding.Create;
end;

class function TEncoding.GetUTF7: TEncoding;
begin
  Result := GetStandard(seUTF7, @CreateUTF7);
end;

class function TEncoding.CreateUTF8: TEncoding;
begin
  Result := TUTF8Encoding.Create;
end;

class function TEncoding.GetUTF8: TEncoding;
begin
  Result := GetStandard(seUTF8, @CreateUTF8);
end;

class destructor TEncoding.Destroy;
var
  E: TStandardEncoding;
  Se: TEncoding;
begin
  { a thread may still run as the program ends, and ask IsStandardEncoding about one of these }
  FStandardEncodingsGone := True;
  WriteBarrier;
  // Synchronization shouldn't be required for class destructors.
  for E := Low(FStandardEncodings) to High(FStandardEncodings) do
    FreeAndNil(FStandardEncodings[E]);
  repeat
    Se := FSystemEncodingsList;
    if not Assigned(Se) then
      break;
    FSystemEncodingsList := Se.FNext;
    Se.Free;
  until false;
end;

function TEncoding.GetMIMEName: UnicodeString;
begin
  case GetCodePage of
    65001: Result := 'utf-8';
    65000: Result := 'utf-7';
    1200: Result := 'utf-16';
    1201: Result := 'unicodeFFFE';
    12000: Result := 'utf-32';
    12001: Result := 'utf-32BE';
    20127: Result := 'us-ascii';
    28591..28599: Result := 'iso-8859-' + UnicodeString(IntToStr(GetCodePage - 28590));
    28603: Result := 'iso-8859-13';
    28605: Result := 'iso-8859-15';
    932: Result := 'shift_jis';
    936: Result := 'gb2312';
    949: Result := 'ks_c_5601-1987';
    950: Result := 'big5';
    51949: Result := 'euc-kr';
    51932: Result := 'euc-jp';
    20866: Result := 'koi8-r';
    54936: Result := 'GB18030';
    874: Result := 'windows-874';
    1250..1258: Result := 'windows-' + UnicodeString(IntToStr(GetCodePage));
  else
    Result := 'windows-' + UnicodeString(IntToStr(GetCodePage));
  end;
end;

function TEncoding.Clone: TEncoding;
begin
  Result := nil;
end;

class function TEncoding.Convert(Source, Destination: TEncoding;
  const Bytes: TBytes): TBytes;
begin
  Result := Destination.GetBytes(Source.GetChars(Bytes));
end;

class function TEncoding.Convert(Source, Destination: TEncoding;
  const Bytes: TBytes; StartIndex, Count: Integer): TBytes;
begin
  Result := Destination.GetBytes(Source.GetChars(Bytes, StartIndex, Count));
end;

class function TEncoding.IsStandardEncoding(AEncoding: TEncoding): Boolean;
var
  Encoding: TEncoding;
begin
  if Assigned(AEncoding) then
  begin
    for Encoding in FStandardEncodings do
      if Encoding = AEncoding then
        Exit(True);
    Encoding := FSystemEncodingsList;
    while Assigned(Encoding) do
      if Encoding = AEncoding then
        Exit(True)
      else
        Encoding := Encoding.FNext;

    { the program is ending: this may be one that is freed already. To free it again is an access violation, to
      leave it costs nothing }
    if FStandardEncodingsGone then
      Exit(True);
  end;
  Result := False;
end;

class function TEncoding.GetBufferEncoding(const Buffer: TBytes; var AEncoding: TEncoding): Integer;
begin
  Result := GetBufferEncoding(Buffer, AEncoding, Default);
end;

class function TEncoding.GetBufferEncoding(const Buffer: TBytes;
  var AEncoding: TEncoding; ADefaultEncoding: TEncoding): Integer;

  function CheckEncoding(AEncoding: TEncoding; out ByteCount: Integer): Boolean;
  var
    Preamble: TBytes;
  begin
    Preamble := AEncoding.GetPreamble;
    ByteCount := Length(Preamble);
    Result := (Length(Buffer) >= ByteCount) and (ByteCount > 0);
    if Result then
      Result := CompareMem(@Preamble[0], @Buffer[0], ByteCount);
  end;

begin
  if Assigned(AEncoding) then
  begin
    if not CheckEncoding(AEncoding, Result) then
      Result := 0;
  end
  else
  if CheckEncoding(Unicode, Result) then
    AEncoding := Unicode
  else
  if CheckEncoding(BigEndianUnicode, Result) then
    AEncoding := BigEndianUnicode
  else
  if CheckEncoding(UTF8, Result) then
    AEncoding := UTF8
  else
  begin
    AEncoding := ADefaultEncoding;
    Result := 0;
  end;
end;

procedure CheckEncodingDestinationIndex(Index, SpanLength: Integer); inline;
begin
  if (Index<0) or (Index>SpanLength) then
    raise EEncodingError.CreateFmt(SInvalidDestinationIndex,[Index]);
end;

function TEncoding.GetByteCount(const Chars: TUnicodeCharArray): Integer;
begin
  if Length(Chars)=0 then
    Result := 0
  else
    Result := GetByteCount(Chars, 0, Length(Chars));
end;

function TEncoding.GetByteCount(const Chars: TUnicodeCharArray; CharIndex,
  CharCount: Integer): Integer;
begin
  CheckEncodingSourceSpan(CharIndex,CharCount,Length(Chars),True);
  if CharCount=0 then
    exit(0);
  Result := GetByteCount(@Chars[CharIndex], CharCount);
end;

function TEncoding.GetByteCount(const S: UnicodeString): Integer;
begin
  if S='' then
    Result := 0
  else
    Result := GetByteCount(PUnicodeChar(S), Length(S));
end;

function TEncoding.GetByteCount(const S: UnicodeString; CharIndex, CharCount: Integer): Integer;
begin
  if CharIndex<1 then
    raise EEncodingError.CreateFmt(SCharacterIndexOutOfBounds, [CharIndex]);
  CheckEncodingSourceSpan(CharIndex-1,CharCount,Length(S),True);
  if CharCount=0 then
    exit(0);
  Result := GetByteCount(@S[CharIndex], CharCount);
end;

function TEncoding.GetBytes(const Chars: TUnicodeCharArray): TBytes;
begin
  SetLength(Result, GetByteCount(Chars));
  if Length(Result)>0 then
    GetBytes(@Chars[0], Length(Chars), @Result[0], Length(Result));
end;

function TEncoding.GetBytes(const Chars: TUnicodeCharArray; CharIndex,
  CharCount: Integer): TBytes;
begin
  SetLength(Result,GetByteCount(Chars,CharIndex,CharCount));
  if (CharCount>0) and (Length(Result)>0) then
    GetBytes(@Chars[CharIndex],CharCount,@Result[0],Length(Result));
end;

function TEncoding.GetBytes(const Chars: TUnicodeCharArray; CharIndex,
  CharCount: Integer; const Bytes: TBytes; ByteIndex: Integer): Integer;
var
  ByteLen,Required: Integer;
begin
  ByteLen := Length(Bytes);
  if (Chars=nil) and (CharCount<>0) then
    raise EEncodingError.Create(SInvalidSourceArray);
  if (Bytes=nil) and (CharCount<>0) then
    raise EEncodingError.Create(SInvalidDestinationArray);
  CheckEncodingSourceSpan(CharIndex,CharCount,Length(Chars),True);
  CheckEncodingDestinationIndex(ByteIndex,ByteLen);
  if CharCount=0 then
    exit(0);
  Required:=GetByteCount(@Chars[CharIndex],CharCount);
  if Required>ByteLen-ByteIndex then
    raise EEncodingError.Create(SInvalidDestinationArray);
  Result:=GetBytes(@Chars[CharIndex],CharCount,@Bytes[ByteIndex],
    ByteLen-ByteIndex);
end;

function TEncoding.GetBytes(const S: UnicodeString): TBytes;
begin
  SetLength(Result, GetByteCount(S));
  if Length(Result)>0 then
    GetBytes(@S[1], Length(S), @Result[0], Length(Result));
end;

function TEncoding.GetBytes(const S: UnicodeString; CharIndex, CharCount: Integer;
  const Bytes: TBytes; ByteIndex: Integer): Integer;
var
  ByteLen,Required: Integer;
begin
  ByteLen := Length(Bytes);
  { Keep Delphi's published diagnostic contract, including its historical
    source-array wording for a nil destination in the string overload. }
  if (Bytes=nil) and (CharCount<>0) then
    raise EEncodingError.Create(SInvalidSourceArray);
  if CharIndex<1 then
    raise EEncodingError.CreateFmt(SCharacterIndexOutOfBounds, [CharIndex]);
  CheckEncodingSourceSpan(CharIndex-1,CharCount,Length(S),True);
  CheckEncodingDestinationIndex(ByteIndex,ByteLen);
  if CharCount=0 then
    exit(0);
  Required:=GetByteCount(@S[CharIndex],CharCount);
  if Required>ByteLen-ByteIndex then
    raise EEncodingError.Create(SInvalidDestinationArray);
  Result:=GetBytes(@S[CharIndex],CharCount,@Bytes[ByteIndex],
    ByteLen-ByteIndex);
end;

function TEncoding.GetCharCount(const Bytes: TBytes): Integer;
begin
  if Length(Bytes)=0 then
    Result := 0
  else
    Result := GetCharCount(@Bytes[0], Length(Bytes));
end;

function TEncoding.GetCharCount(const Bytes: TBytes; ByteIndex,
  ByteCount: Integer): Integer;
begin
  if (Bytes=nil) and (ByteCount<>0) then
    raise EEncodingError.Create(SInvalidSourceArray);
  CheckEncodingSourceSpan(ByteIndex,ByteCount,Length(Bytes),False);
  if ByteCount=0 then
    exit(0);
  Result := GetCharCount(@Bytes[ByteIndex], ByteCount);
end;

function TEncoding.GetChars(const Bytes: TBytes): TUnicodeCharArray;
begin
  SetLength(Result, GetCharCount(Bytes));
  if Length(Result)>0 then
    GetChars(@Bytes[0], Length(Bytes), @Result[0], Length(Result));
end;

function TEncoding.GetChars(const Bytes: TBytes; ByteIndex, ByteCount: Integer): TUnicodeCharArray;
begin
  if (Bytes=nil) and (ByteCount<>0) then
    raise EEncodingError.Create(SInvalidSourceArray);
  CheckEncodingSourceSpan(ByteIndex,ByteCount,Length(Bytes),False);
  if ByteCount=0 then
    begin
    Result:=nil;
    exit;
    end;
  SetLength(Result, GetCharCount(Bytes, ByteIndex, ByteCount));
  if Length(Result)>0 then
    GetChars(@Bytes[ByteIndex],ByteCount,@Result[0],Length(Result));
end;

function TEncoding.GetChars(const Bytes: TBytes; ByteIndex, ByteCount: Integer;
  const Chars: TUnicodeCharArray; CharIndex: Integer): Integer;
var
  CharLen,Required: Integer;
begin
  if (Bytes=nil) and (ByteCount<>0) then
    raise EEncodingError.Create(SInvalidSourceArray);
  CheckEncodingSourceSpan(ByteIndex,ByteCount,Length(Bytes),False);
  CharLen := Length(Chars);
  CheckEncodingDestinationIndex(CharIndex,CharLen);
  if ByteCount=0 then
    exit(0);
  Required:=GetCharCount(@Bytes[ByteIndex],ByteCount);
  if Required>CharLen-CharIndex then
    raise EEncodingError.Create(SInvalidDestinationArray);
  { Required, not the whole rest of the array: the decoded text is all this
    call owns, and the elements behind it belong to the caller. }
  Result:=GetChars(@Bytes[ByteIndex],ByteCount,@Chars[CharIndex],Required);
end;

class function TEncoding.GetEncoding(CodePage: Integer): TEncoding;
begin
  case CodePage of
    CP_UTF16: Result := TUnicodeEncoding.Create;
    CP_UTF16BE: Result := TBigEndianUnicodeEncoding.Create;
    CP_UTF7: Result := TUTF7Encoding.Create;
    CP_UTF8: Result := TUTF8Encoding.Create;
  else
    Result := TMBCSEncoding.Create(CodePage);
  end;
end;

class function TEncoding.GetEncoding(const EncodingName: UnicodeString): TEncoding;
var
  ACodePage: TSystemCodePage;
begin
  ACodePage := CodePageNameToCodePage(AnsiString(EncodingName));
  if ACodePage = $FFFF then
    raise EEncodingError.CreateFmt(SNotValidCodePageName, [EncodingName]);
  Result := GetEncoding(ACodePage);
end;

{ The text is decoded straight into the result string.  Going through a
  TUnicodeCharArray first would allocate the characters twice and copy them
  once more for nothing. }

function TEncoding.GetString(const Bytes: TBytes): UnicodeString;
var
  Len: Integer;
begin
  Len:=Length(Bytes);
  if Len=0 then
    exit('');
  SetLength(Result,GetCharCount(@Bytes[0],Len));
  if Length(Result)=0 then
    exit;
  Len:=GetChars(@Bytes[0],Len,PUnicodeChar(Result),Length(Result));
  if Len<>Length(Result) then
    SetLength(Result,Len);
end;

function TEncoding.GetString(const Bytes: TBytes; ByteIndex, ByteCount: Integer): UnicodeString;
var
  Len: Integer;
begin
  if (Bytes=nil) and (ByteCount<>0) then
    raise EEncodingError.Create(SInvalidSourceArray);
  CheckEncodingSourceSpan(ByteIndex,ByteCount,Length(Bytes),False);
  if ByteCount=0 then
    exit('');
  SetLength(Result,GetCharCount(@Bytes[ByteIndex],ByteCount));
  if Length(Result)=0 then
    exit;
  Len:=GetChars(@Bytes[ByteIndex],ByteCount,PUnicodeChar(Result),Length(Result));
  if Len<>Length(Result) then
    SetLength(Result,Len);
end;

{ TMBCSEncoding }

procedure TMBCSEncoding.ConvertToBytes(Chars: PUnicodeChar; CharCount: Integer; out Value: RawByteString);
{$IFDEF MSWINDOWS}
var
  I: Integer;
{$ENDIF}
begin
  if FWCharToMBFlags<>0 then
    begin
{$IFDEF MSWINDOWS}
    Value:='';
    if CharCount=0 then
      Exit;
    I:=WideCharToMultiByte(CodePage,FWCharToMBFlags,Chars,CharCount,nil,0,nil,nil);
    if I=0 then
      raise EEncodingError.Create('Invalid characters or conversion flags');
    SetLength(Value,I);
    if WideCharToMultiByte(CodePage,FWCharToMBFlags,Chars,CharCount,PAnsiChar(Value),I,nil,nil)=0 then
      raise EEncodingError.Create('Character conversion failed');
    Exit;
{$ELSE}
    raise ENotImplemented.CreateResFmt(@SNotOnThisSystem, ['TMBCSEncoding with conversion flags']);
{$ENDIF}
    end;
  widestringmanager.Unicode2AnsiMoveProc(Chars,Value,CodePage,CharCount);
end;

procedure TMBCSEncoding.ConvertToChars(Bytes: PByte; ByteCount: Integer; out Value: UnicodeString);
{$IFDEF MSWINDOWS}
var
  I: Integer;
{$ENDIF}
begin
  if FMBToWCharFlags<>0 then
    begin
{$IFDEF MSWINDOWS}
    Value:='';
    if ByteCount=0 then
      Exit;
    I:=MultiByteToWideChar(CodePage,FMBToWCharFlags,PAnsiChar(Bytes),ByteCount,nil,0);
    if I=0 then
      raise EEncodingError.Create('Invalid bytes or conversion flags');
    SetLength(Value,I);
    if MultiByteToWideChar(CodePage,FMBToWCharFlags,PAnsiChar(Bytes),ByteCount,PWideChar(Value),I)=0 then
      raise EEncodingError.Create('Byte conversion failed');
    Exit;
{$ELSE}
    raise ENotImplemented.CreateResFmt(@SNotOnThisSystem, ['TMBCSEncoding with conversion flags']);
{$ENDIF}
    end;
  widestringmanager.Ansi2UnicodeMoveProc(PAnsiChar(Bytes),CodePage,Value,ByteCount);
end;

function TMBCSEncoding.GetByteCount(Chars: PUnicodeChar; CharCount: Integer): Integer;
var
  S: RawByteString;
begin
  ConvertToBytes(Chars,CharCount,S);
  Result := Length(S);
end;

function TMBCSEncoding.GetBytes(Chars: PUnicodeChar; CharCount: Integer; Bytes: PByte;
  ByteCount: Integer): Integer;
var
  S: RawByteString;
begin
  ConvertToBytes(Chars,CharCount,S);
  Result := Length(S);
  if ByteCount < Result then
    Result := ByteCount;
  if Result > 0 then
    Move(S[1], Bytes[0], Result);
end;

function TMBCSEncoding.GetCharCount(Bytes: PByte; ByteCount: Integer): Integer;
var
  U: UnicodeString;
begin
  ConvertToChars(Bytes,ByteCount,U);
  Result := Length(U);
end;

function TMBCSEncoding.GetChars(Bytes: PByte; ByteCount: Integer; Chars: PUnicodeChar;
  CharCount: Integer): Integer;
var
  U: UnicodeString;
begin
  ConvertToChars(Bytes,ByteCount,U);
  Result := Length(U);
  if CharCount < Result then
    Result := CharCount;
  if Result > 0 then
    Move(U[1], Chars[0], Result * SizeOf(UnicodeChar));
end;

function TMBCSEncoding.GetCodePage: Cardinal;
begin
  Result := FCodePage;
end;

function TMBCSEncoding.GetEncodingName: UnicodeString;
begin
  Result := UnicodeString(CodePageToCodePageName(CodePage));
end;

constructor TMBCSEncoding.Create;
begin
  Create(DefaultSystemCodePage, 0, 0);
end;

constructor TMBCSEncoding.Create(ACodePage: Integer);
begin
  Create(ACodePage, 0, 0);
end;

constructor TMBCSEncoding.Create(ACodePage, MBToWCharFlags,
  WCharToMBFlags: Integer);
var
  Capabilities: TCodePageCapabilities;
begin
  FCodePage := ACodePage;
  FMBToWCharFlags := MBToWCharFlags;
  FWCharToMBFlags := WCharToMBFlags;
  if Assigned(widestringmanager.GetCodePageCapabilitiesProc) then
    begin
      widestringmanager.GetCodePageCapabilitiesProc(ACodePage,Capabilities);
      FMaxCharSize:=Capabilities.MaxCharSize;
      FIsSingleByte:=Capabilities.IsSingleByte;
    end
  else
    begin
      FMaxCharSize:=1;
      FIsSingleByte:=True;
    end;
  if FMaxCharSize<1 then
    FMaxCharSize:=1;
end;

function TMBCSEncoding.Clone: TEncoding;
begin
  Result := TMBCSEncoding.Create(FCodePage, FMBToWCharFlags, FWCharToMBFlags);
end;

function TMBCSEncoding.GetAnsiBytes(Chars: PAnsiChar; CharCount: Integer): TBytes;
var
  S: RawByteString;
begin
  SetString(S, Chars, CharCount);
  SetCodePage(S, DefaultSystemCodePage, False);
  SetCodePage(S, GetCodePage, True);
  SetLength(Result, Length(S));
  if Length(S)>0 then
    Move(S[1], Result[0], Length(S));
end;

function TMBCSEncoding.GetAnsiString(Bytes: PByte; ByteCount: Integer): ansistring;
begin
  SetString(Result, Pointer(Bytes), ByteCount);
  SetCodePage(RawByteString(Result), GetCodePage, False);
  SetCodePage(RawByteString(Result), DefaultSystemCodePage, True);
end;

function TMBCSEncoding.GetMaxByteCount(CharCount: Integer): Integer;
begin
  if (CharCount>0) and (FMaxCharSize>MaxInt div CharCount) then
    Result:=MaxInt
  else
    Result:=CharCount*FMaxCharSize;
end;

function TMBCSEncoding.GetMaxCharCount(ByteCount: Integer): Integer;
begin
  Result := ByteCount;
end;

function TMBCSEncoding.GetPreamble: TBytes;
begin
  case CodePage of
    CP_UTF8:
    begin
      SetLength(Result, 3);
      Result[0] := $EF;
      Result[1] := $BB;
      Result[2] := $BF;
    end;
    CP_UTF16:
    begin
      SetLength(Result, 2);
      Result[0] := $FF;
      Result[1] := $FE;
    end;
    CP_UTF16BE:
    begin
      SetLength(Result, 2);
      Result[0] := $FE;
      Result[1] := $FF;
    end;
  else
    Result := nil;
  end;
end;

{ TUTF7Encoding }

constructor TUTF7Encoding.Create;
begin
  inherited Create(CP_UTF7);
  FIsSingleByte := False;
end;

function TUTF7Encoding.Clone: TEncoding;
begin
  Result := TUTF7Encoding.Create;
end;

function TUTF7Encoding.GetMaxByteCount(CharCount: Integer): Integer;
begin
  Result := CharCount * 3 + 2;
end;

function TUTF7Encoding.GetMaxCharCount(ByteCount: Integer): Integer;
begin
  Result := ByteCount;
end;

{ TUTF8Encoding }

function TUTF8Encoding.GetByteCount(Chars: PUnicodeChar;
  CharCount: Integer): Integer;
begin
  Result:=UnicodeToUtf8Buffer(nil,0,Chars,CharCount);
end;

function TUTF8Encoding.GetBytes(Chars: PUnicodeChar; CharCount: Integer;
  Bytes: PByte; ByteCount: Integer): Integer;
begin
  Result:=UnicodeToUtf8Buffer(PAnsiChar(Bytes),ByteCount,Chars,CharCount);
end;

{ The other way round the class used to inherit TMBCSEncoding, which hands the
  whole buffer to the code page manager: an OS call (MultiByteToWideChar) and a
  temporary UnicodeString on Windows, and a byte-for-byte widening - that is,
  the wrong text - wherever no manager is installed.  The RTL decoder replaces
  the same invalid sequences with U+FFFD as the OS call does, needs no
  temporary and answers the same on every target.

  UTF-8 is self-synchronizing at every byte below $80 and each such byte is one
  character, so a leading run of them decodes without the per-character
  decision tree - one byte in, one character out - and the rest of the buffer
  still decodes on its own.  The lane takes eight bytes per step, the tail
  walks. }

function Utf8PlainAsciiBytes(Bytes: PByte; Count: Integer): Integer; inline;
const
  HighBits = QWord($8080808080808080);
var
  I: Integer;
begin
  I:=0;
  while (I+8<=Count) and ((PQWord(@Bytes[I])^ and HighBits)=0) do
    Inc(I,8);
  while (I<Count) and (Bytes[I]<$80) do
    Inc(I);
  Result:=I;
end;

procedure Utf8WidenAscii(Bytes: PByte; Chars: PUnicodeChar; Count: Integer);
var
  I: Integer;
  B: Cardinal;
begin
  I:=0;
  while I+4<=Count do
    begin
      B:=PCardinal(@Bytes[I])^;
      PQWord(@Chars[I])^:=QWord(B and $ff) or (QWord((B shr 8) and $ff) shl 16) or
        (QWord((B shr 16) and $ff) shl 32) or (QWord(B shr 24) shl 48);
      Inc(I,4);
    end;
  while I<Count do
    begin
      Chars[I]:=UnicodeChar(Bytes[I]);
      Inc(I);
    end;
end;

function Utf8CharCountWithAsciiLane(Bytes: PByte; ByteCount: Integer): Integer;
var
  Plain: Integer;
begin
  Plain:=Utf8PlainAsciiBytes(Bytes,ByteCount);
  if Plain=ByteCount then
    exit(ByteCount);
  { Utf8ToUnicode counts when Dest is nil; its result leaves room for the
    terminator it would have written. }
  Result:=Plain+Integer(Utf8ToUnicode(nil,0,PAnsiChar(@Bytes[Plain]),ByteCount-Plain))-1;
end;

function Utf8DecodeWithAsciiLane(Bytes: PByte; ByteCount: Integer;
  Chars: PUnicodeChar; CharCount: Integer): Integer;
var
  Plain: Integer;
begin
  Plain:=Utf8PlainAsciiBytes(Bytes,ByteCount);
  if Plain>CharCount then
    Plain:=CharCount;
  Utf8WidenAscii(Bytes,Chars,Plain);
  if (Plain=ByteCount) or (Plain=CharCount) then
    exit(Plain);
  Result:=Plain+Integer(Utf8ToUnicode(@Chars[Plain],CharCount-Plain,
    PAnsiChar(@Bytes[Plain]),ByteCount-Plain))-1;
end;

function TUTF8Encoding.GetCharCount(Bytes: PByte; ByteCount: Integer): Integer;
begin
  if (ByteCount>0) and (Bytes<>nil) then
    Result:=Utf8CharCountWithAsciiLane(Bytes,ByteCount)
  else
    Result:=0;
end;

function TUTF8Encoding.GetChars(Bytes: PByte; ByteCount: Integer;
  Chars: PUnicodeChar; CharCount: Integer): Integer;
begin
  if (ByteCount>0) and (CharCount>0) and (Bytes<>nil) and (Chars<>nil) then
    Result:=Utf8DecodeWithAsciiLane(Bytes,ByteCount,Chars,CharCount)
  else
    Result:=0;
end;

constructor TUTF8Encoding.Create;
begin
  inherited Create(CP_UTF8);
  FIsSingleByte := False;
end;

constructor TUTF8Encoding.Create(AEncoderShouldEmitUTF8Identifier: Boolean);
begin
  Create;
  FNoPreamble := not AEncoderShouldEmitUTF8Identifier;
end;

function TUTF8Encoding.Clone: TEncoding;
begin
  Result := TUTF8Encoding.Create;
end;

function TUTF8Encoding.GetMaxByteCount(CharCount: Integer): Integer;
begin
  Result := CharCount * 3;
end;

function TUTF8Encoding.GetMaxCharCount(ByteCount: Integer): Integer;
begin
  Result := ByteCount;
end;

function TUTF8Encoding.GetPreamble: TBytes;
begin
  if FNoPreamble then
    Exit(nil);
  SetLength(Result, 3);
  Result[0] := $EF;
  Result[1] := $BB;
  Result[2] := $BF;
end;

{ TUnicodeEncoding }

function TUnicodeEncoding.GetByteCount(Chars: PUnicodeChar; CharCount: Integer): Integer;
begin
  Result := CharCount * SizeOf(UnicodeChar);
end;

function TUnicodeEncoding.GetBytes(Chars: PUnicodeChar; CharCount: Integer;
  Bytes: PByte; ByteCount: Integer): Integer;
begin
  Result := CharCount * SizeOf(UnicodeChar);
  if ByteCount < Result then
    Result := ByteCount;
  if Result > 0 then
    Move(Chars[0], Bytes[0], Result);
end;

function TUnicodeEncoding.GetCharCount(Bytes: PByte; ByteCount: Integer): Integer;
begin
  Result := ByteCount div SizeOf(UnicodeChar);
end;

function TUnicodeEncoding.GetChars(Bytes: PByte; ByteCount: Integer;
  Chars: PUnicodeChar; CharCount: Integer): Integer;
begin
  Result := ByteCount div 2;
  if CharCount < Result then
    Result := CharCount;
  Move(Bytes[0], Chars[0], Result * SizeOf(UnicodeChar));
end;

function TUnicodeEncoding.GetCodePage: Cardinal;
begin
  Result := CP_UTF16;
end;

function TUnicodeEncoding.GetEncodingName: UnicodeString;
begin
  Result := UnicodeString(CodePageToCodePageName(CodePage));
end;

constructor TUnicodeEncoding.Create;
begin
  inherited Create;
  FIsSingleByte := False;
  FMaxCharSize := SizeOf(UnicodeChar);
end;

function TUnicodeEncoding.Clone: TEncoding;
begin
  Result := TUnicodeEncoding.Create;
end;

function TUnicodeEncoding.GetAnsiBytes(Chars: PAnsiChar; CharCount: Integer
  ): TBytes;
var
  U: UnicodeString;
begin
  widestringmanager.Ansi2UnicodeMoveProc(Chars, DefaultSystemCodePage, U, CharCount);
  SetLength(Result, Length(U)*SizeOf(UnicodeChar));
  if Length(Result)>0 then
    Move(U[1], Result[0], Length(Result));
end;

function TUnicodeEncoding.GetAnsiString(Bytes: PByte; ByteCount: Integer
  ): ansistring;
begin
  widestringmanager.Unicode2AnsiMoveProc(PUnicodeChar(Bytes), RawByteString(Result), DefaultSystemCodePage, ByteCount div SizeOf(UnicodeChar));
end;

function TUnicodeEncoding.GetMaxByteCount(CharCount: Integer): Integer;
begin
  Result := CharCount * SizeOf(UnicodeChar);
end;

function TUnicodeEncoding.GetMaxCharCount(ByteCount: Integer): Integer;
begin
  Result := ByteCount div SizeOf(UnicodeChar);
end;

function TUnicodeEncoding.GetPreamble: TBytes;
begin
  SetLength(Result, 2);
  Result[0] := $FF;
  Result[1] := $FE;
end;

{ TBigEndianUnicodeEncoding }

function TBigEndianUnicodeEncoding.GetBytes(Chars: PUnicodeChar; CharCount: Integer;
  Bytes: PByte; ByteCount: Integer): Integer;
var
  LastByte: PByte;
begin
  Result := CharCount * SizeOf(UnicodeChar);
  if ByteCount < Result then
    Result := ByteCount;
  LastByte := @Bytes[Result];
  while Bytes < LastByte do
  begin
    Bytes^ := Hi(Word(Chars^));
    inc(Bytes);
    if Bytes < LastByte then
      Bytes^ := Lo(Word(Chars^));
    inc(Bytes);
    inc(Chars);
  end;
end;

function TBigEndianUnicodeEncoding.GetChars(Bytes: PByte; ByteCount: Integer;
  Chars: PUnicodeChar; CharCount: Integer): Integer;
var
  LastChar: PUnicodeChar;
begin
  Result := ByteCount div SizeOf(UnicodeChar);
  if CharCount < Result then
    Result := CharCount;
  LastChar := @Chars[Result];
  while Chars < LastChar do
  begin
    Chars^ := UnicodeChar(Bytes[1] + Bytes[0] shl 8);
    inc(Bytes, SizeOf(UnicodeChar));
    inc(Chars);
  end;
end;

function TBigEndianUnicodeEncoding.GetCodePage: Cardinal;
begin
  Result := CP_UTF16BE;
end;

function TBigEndianUnicodeEncoding.GetEncodingName: UnicodeString;
begin
  Result := UnicodeString(CodePageToCodePageName(CodePage));
end;

function TBigEndianUnicodeEncoding.Clone: TEncoding;
begin
  Result := TBigEndianUnicodeEncoding.Create;
end;

function TBigEndianUnicodeEncoding.GetAnsiBytes(Chars: PAnsiChar; CharCount: Integer
  ): TBytes;
begin
  Result := TEncoding.Unicode.GetAnsiBytes(Chars, CharCount);
  Swap(Result);
end;

function TBigEndianUnicodeEncoding.GetAnsiString(Bytes: PByte;
  ByteCount: Integer): ansistring;
var
  B: TBytes;
begin
  if ByteCount=0 then
    Exit('');

  SetLength(B, ByteCount);
  Move(Bytes^, B[0], ByteCount);
  Swap(B);

  Result := TEncoding.Unicode.GetAnsiString(PByte(@B[0]), ByteCount);
end;

function TBigEndianUnicodeEncoding.GetPreamble: TBytes;
begin
  SetLength(Result, 2);
  Result[0] := $FE;
  Result[1] := $FF;
end;

procedure TBigEndianUnicodeEncoding.Swap(var B: TBytes);
var
  LastB, I: Integer;
  C: Byte;
begin
  LastB := Length(B)-1;
  I := 0;
  while I < LastB do
    begin
      C := B[I];
      B[I] := B[I+1];
      B[I+1] := C;
      Inc(I, 2);
    end;
end;

  { threading stuff }
  {
    This file is part of the Free Pascal run time library.
    Copyright (c) 2005,2009 by the Free Pascal development team

    See the file COPYING.FPC, included in this distribution,
    for details about the copyright.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

 **********************************************************************}

{$ifdef FPC_HAS_FEATURE_THREADING}
constructor TSimpleRWSync.Create;
begin
  System.InitCriticalSection(Crit);
end;

destructor TSimpleRWSync.Destroy;
begin
  System.DoneCriticalSection(Crit);
end;

function  TSimpleRWSync.Beginwrite : boolean;
begin
  System.EnterCriticalSection(Crit);
  result:=true;
end;

procedure  TSimpleRWSync.Endwrite;
begin
  System.LeaveCriticalSection(Crit);
end;

procedure  TSimpleRWSync.Beginread;
begin
  System.EnterCriticalSection(Crit);
end;

procedure  TSimpleRWSync.Endread;
begin
  System.LeaveCriticalSection(Crit);
end;


type
  PMREWThreadInfo = ^TMREWThreadInfo;
  TMREWThreadInfo = record
    Next: PMREWThreadInfo;
    Active: longint;
    RefCount: LongInt;
    ThreadID: TThreadID;
    end;

const
  cInUse: LongInt = MaxInt;
  cAvail: LongInt = 0;

const
  cNewReader : LongInt  = -       $1;
  cNewWriter : LongInt  =     $10000;
  cReadMask  : LongInt  =  $0000FFFF;
  cWriteMask : LongInt  =  $7FFF0000;


constructor TMultiReadExclusiveWriteSynchronizer.Create;
begin
  System.InitCriticalSection(fwritelock);
  fwaitingwriterlock:=RTLEventCreate;
  RTLEventResetEvent(fwaitingwriterlock);
  fwriterequests:=0;
  factivethreads:=0;
  freaderqueue:=BasicEventCreate(nil,true,false,'');
  { synchronize initialization with later reads/writes }
  ReadWriteBarrier;
end;


destructor TMultiReadExclusiveWriteSynchronizer.Destroy;
var
  p,q: PMREWThreadInfo;
  i: integer;
begin
  System.DoneCriticalSection(fwritelock);
  RtlEventDestroy(fwaitingwriterlock);
  BasicEventDestroy(freaderqueue);

  { Clean up thread info }
  for i:=Low(fThreadList) to High(fThreadList) do
    begin
      q:=fThreadList[i];
      fThreadList[i]:=nil;
      while q<>nil do
        begin
          p:=q;
          q:=q^.Next;
          FreeMem(p);
        end;
    end;
end;


function  TMultiReadExclusiveWriteSynchronizer.Beginwrite : boolean;
var
  p: PMREWThreadInfo;
begin
  { Result indicates whether the protected memory was not modified,
    that is, it is set to false if another writer could have changed
    memory}
  Result:=True;

  { for quick checking by candidate-readers -- use interlockedincrement/
    decrement instead of setting 1/0, because a single thread can
    recursively acquire the write lock multiple times }
  { Count pending not granted requests so writes always take priority over
    read requests}
  System.InterlockedIncrement(fwriterequests);

  { Get per thread counter }
  p:=PMREWThreadInfo( GetThreadInfo(True) );

  if System.TryEnterCriticalSection(fwritelock)=0 then
     begin
       { TryEnterCriticalSection failed, so not first in the write lock queue }
       Result:=False;

       { If we hold a read lock, then a deadlock will result.. This is because
         the first thread in the write queue (holding fwritelock) does not have
         mutexes write lock, as it must be waiting on this thread to release
         its' read lock }
       if p^.RefCount > 0 then
          begin
            System.InterlockedDecrement(fwriterequests);
            raise TMREWException.Create('Deadlock detected');
          end;

       { wait for any other writers that may be in progress }
       System.EnterCriticalSection(fwritelock);
     end;

  { Need to synchronize with readers only when this is the first
    write request by this thread }
  if (p^.RefCount and cWriteMask)=0 then
    begin
      { Count active threads rather than readers.  A write request can
        be granted whenever the count has reduced to one }

      { no order vs increment of fwriterequests needed, because we acquired
        a critical section which orders for us }
      if p^.RefCount=0 then
        System.InterlockedIncrement(factivethreads);

      { new readers have to block from now on; writers get priority to avoid
        writer starvation (since they have to compete with potentially many
        concurrent readers and other writers) }
      BasicEventResetEvent(freaderqueue);

      { it is possible that earlier on we missed waiting on the
        fwaitingwriterlock and that it's still set (must be done
        after acquiring the fwritelock, because otherwise one
        writer could reset the fwaitingwriterlock of another one
        that's about to wait on it) }
      RTLeventResetEvent(fwaitingwriterlock);

      { wait until we are the only active thread (no need for memory order
        barriers, because RTLeventResetEvent and RTLEventWaitFor imply a
        full barrier) }
      while System.InterlockedExchangeAdd(factivethreads,0) > 1 do
        RTLEventWaitFor(fwaitingwriterlock);

      { Make sure that out-of-order execution cannot already perform reads
        inside the critical section before the lock has been acquired }
      ReadBarrier;
    end;

  { Count write lock acquisitions by thread  }
  Inc(p^.RefCount,cNewWriter);
end;


procedure  TMultiReadExclusiveWriteSynchronizer.Endwrite;
var
  p: PMREWThreadInfo;
begin
  p:=PMREWThreadInfo( GetThreadInfo(False) );

  { Protect against EndWrite called out of sequence blocking lock }
  if (p<>nil) and
     ((p^.RefCount and cWriteMask)<>0) then
    begin
      { Update per thread counter before releasing next write thread }
      Dec(p^.RefCount,cNewWriter);

      { Finish all writes inside the section, and the update of the RefCount,
        so that everything executing afterwards will certainly see these
        results }
      WriteBarrier;

      { Reduce active thread count assuming it was not previously a read lock }
      if p^.RefCount=0 then
        begin
          System.InterlockedDecrement(factivethreads);
          { order w.r.t. decrement of fwriterequests below }
          WriteBarrier;
        end;

      { signal potential readers that the coast is clear if all recursive
        write locks have been freed }
      { Also test for pending write requests }
      if System.InterlockedDecrement(fwriterequests)=0 then
        begin
          { No more writers pending, wake any pending readers }
          BasicEventSetEvent(freaderqueue);
        end;

      { free the writer lock so another writer can become active }
      System.LeaveCriticalSection(fwritelock);

      { Remove reference to thread if not in use any more }
      if p^.RefCount=0 then
        RemoveThread(p);
    end
  else
    raise TMREWException.Create('EndWrite called before BeginWrite');
end;


procedure  TMultiReadExclusiveWriteSynchronizer.Beginread;
Const
  wrSignaled = 0;
  wrTimeout  = 1;
  wrAbandoned= 2;
  wrError    = 3;
var
  p: PMREWThreadInfo;
begin
  { Check if we already have a lock, if so grant immediate access }
  p:=PMREWThreadInfo( GetThreadInfo(True) );

  if p^.RefCount=0 then
    begin
      { Wanted non-recursive read lock, so increase active threads }
      System.InterlockedIncrement(factivethreads);

      { wait until there are no more writer active or pending }
      ReadWriteBarrier;
      while System.InterlockedExchangeAdd(fwriterequests,0)<>0 do
        begin
          ReadWriteBarrier;
          { This thread is not active }
          if System.InterlockedDecrement(factivethreads)<>0 then
            RTLEventSetEvent(fwaitingwriterlock);

          if (BasicEventWaitFor(high(cardinal),freaderqueue) in [wrAbandoned,wrError]) then
            raise TMREWException.create('BasicEventWaitFor failed in TMultiReadExclusiveWriteSynchronizer.Beginread');

          { Try again to make this thread active }
          System.InterlockedIncrement(factivethreads);
          { order w.r.t. reading fwriterequests }
          ReadWriteBarrier;
        end;

      { Make sure that out-of-order execution cannot perform reads
        inside the critical section before the lock has been acquired }
      ReadBarrier;
    end;
  { Count read lock acquisitions by thread: Inc(p^.RefCount,cNewReader)  }
  Inc(p^.RefCount);
end;


procedure  TMultiReadExclusiveWriteSynchronizer.Endread;
var
  p: PMREWThreadInfo;
begin
  p:=PMREWThreadInfo( GetThreadInfo(False) );
  if (p<>nil) and
     ((p^.RefCount and cReadMask)<>0) then
    begin
      { Update per thread counter: Dec(p^.RefCount,cNewReader) }
      Dec(p^.RefCount);

      { if this is the last recursive call }
      if p^.RefCount=0 then
        begin
          { Thread no longer has an active lock }
          { If no more readers, wake writer in the ready-queue if any.
            Every queued thread requesting a write lock increments fwriterequests,
            and the first queued writer thread checks factivethreads is active
            (will be set already during lock promotion) }
          if System.InterlockedDecrement(factivethreads)=1 then
            begin
              { order w.r.t. access to factivethreads }
              ReadBarrier;
              if fwriterequests>0 then
                RTLEventSetEvent(fwaitingwriterlock);
            end;

          { remove reference to this thread }
          RemoveThread(p);
        end;
    end
  else
    raise TMREWException.Create('EndRead called before BeginRead');
end;

function TMultiReadExclusiveWriteSynchronizer.ThreadIDtoIndex(aThreadID: TThreadID): integer;
begin
  Result:=
    (
     ptruint(aThreadID) xor (ptruint(aThreadID) shr 12)
     xor (ptruint(aThreadID) shr 32) xor (ptruint(aThreadID) shr 36) xor (ptruint(aThreadID) shr 48)
    ) and $FFFF;
  Result:=(Result xor (Result shr 4)) and $0F;         // Return range 0..15
end;

function TMultiReadExclusiveWriteSynchronizer.GetThreadInfo(AutoCreate: Boolean): Pointer;
var
   p: PMREWThreadInfo;
   AThreadID: TThreadID;
   FreeSlot: Boolean;
   OldState: LongInt;
   Index: integer;
begin
  FreeSlot:=False;
  AThreadID:=ThreadID;
  Index:=ThreadIDtoIndex( AThreadID );
  p:=PMREWThreadInfo(fThreadList[Index]);
  while (p<>nil) and
        (p^.ThreadID<>AThreadID) do
    begin
      if p^.Active=cAvail then         // Is slot available for use
        FreeSlot:=True;                // Yes, remember in case we need it as this is a new thread
      p:=p^.Next;
      ReadBarrier;
    end;

  if p=nil then
     begin
       { count threads with locks }
       if FreeSlot then
         begin
           p:=fThreadList[Index];
           while (p<>nil) do
             begin
               if p^.Active=cAvail then
                 begin
                   OldState:=InterlockedExchange( p^.Active, cInUse );
                   if OldState=cAvail then
                     begin
                       p^.ThreadID:=AThreadID;  // Tag to thread
                       Break;
                     end;
                 end;
               p:=p^.Next;
               ReadBarrier;
             end;
         end;

       if p=nil then
          begin
            p:=PMREWThreadInfo(AllocMem(SizeOf(TMREWThreadInfo)));
            p^.ThreadID:=AThreadID;
            p^.RefCount:=0;
            p^.Active:=cInUse;
            { Now insert into the chain header }
            p^.Next:=p;
            WriteBarrier;
            { other threads will spin (loop) after the InterlockedExchange
              until the field "next" is written, then this node is first in
              the forward linked list }

            p^.Next:=System.InterlockedExchange(fThreadList[Index],p);
          end;
     end;

  Result:=p;
end;

procedure TMultiReadExclusiveWriteSynchronizer.RemoveThread(AThreadInfo: Pointer);
var
  p: PMREWThreadInfo;
begin
  p:=PMREWThreadInfo(AThreadInfo);
  if p<>nil then
    begin
      { Prevent matching during GetThreadInfo }
      p^.ThreadID:=tthreadid(-1);
      WriteBarrier;
      { Mark slot available }
      p^.Active:=cAvail;
    end;
end;
{$endif FPC_HAS_FEATURE_THREADING}

  { OS utility code }
  {
    This file is part of the Free Pascal run time library.
    Copyright (c) 1999-2000 by the Free Pascal development team

    <What does this file>

    See the file COPYING.FPC, included in this distribution,
    for details about the copyright.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

 **********************************************************************}

{ ---------------------------------------------------------------------
    Environment variable auxiliary routines
  ---------------------------------------------------------------------}
Const
  FPC_EnvCount : Integer = -1;

Function FPCCountEnvVar(EP : PPAnsiChar) : integer;

begin
  If (FPC_EnvCount=-1) then
    begin
    FPC_EnvCount:=0;
    If (EP<>Nil) then
      While (EP^<>Nil) do
        begin
        Inc(FPC_EnvCount);
        Inc(EP);
        end;
    end;
  Result:=FPC_EnvCount;
end;

Function FPCGetEnvVarFromP(EP : PPAnsiChar; EnvVar : String) : String;

var
  hp         : PPAnsiChar;
  lenvvar,hs : string;
  eqpos      : longint;

begin
  lenvvar:=upcase(envvar);
  hp:=EP;
  Result:='';
  If (hp<>Nil) then
    while assigned(hp^) do
     begin
       hs:=strpas(hp^);
       eqpos:=pos('=',hs);
       if upcase(copy(hs,1,eqpos-1))=lenvvar then
        begin
          Result:=copy(hs,eqpos+1,length(hs)-eqpos);
          exit;
        end;
       inc(hp);
     end;
end;

Function FPCGetEnvStrFromP(EP : PPAnsiChar; Index : Integer) : String;

begin
  Result:='';
  while assigned(EP^) and (Index>1) do
    begin
      dec(Index);
      inc(EP);
    end;
  if Assigned(EP^) then
    Result:=EP^;
end;

{ these are extremely inefficient, but not much we can do about it because
  changing their result type based on the supported OS-interfaces will change
  program behaviour if they are passed as a parameter to overloaded routines }
{$ifndef SYSUTILS_HAS_ANSISTR_ENVVAR_IMPL}
Function GetEnvironmentVariable(Const EnvVar : AnsiString) : AnsiString;
begin
  result:=AnsiString(GetEnvironmentVariable(UnicodeString(EnvVar)));
end;
{$endif not SYSUTILS_HAS_ANSISTR_ENVVAR_IMPL}

{$ifndef SYSUTILS_HAS_UNICODESTR_ENVVAR_IMPL}
Function GetEnvironmentVariable(Const EnvVar : UnicodeString) : UnicodeString;
begin
  result:=UnicodeString(GetEnvironmentVariable(AnsiString(EnvVar)));
end;
{$endif not SYSUTILS_HAS_UNICODESTR_ENVVAR_IMPL}


{ ---------------------------------------------------------------------
    Application name
  ---------------------------------------------------------------------}

Function VendorName : String;

begin
  If Assigned(OnGetVendorName) then
    Result:=OnGetVendorName()
  else
    Result:='';
end;

Function ApplicationName : String;

begin
  If Assigned(OnGetApplicationName) then
    Result:=OnGetApplicationName()
  else
    Result:=ChangeFileExt(ExtractFileName(Paramstr(0)),'');
end;

{ ---------------------------------------------------------------------
    Default implementations for AppConfigDir implementation.
  ---------------------------------------------------------------------}

Function DGetAppConfigDir(Global : Boolean) : String;

begin
  Result:=ExcludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0)));
end;

Function DGetAppConfigFile(Global : Boolean; SubDir : Boolean) : String;

begin
  Result:=IncludeTrailingPathDelimiter(GetAppConfigDir(Global));
  if SubDir then
    Result:=IncludeTrailingPathDelimiter(Result+'Config');
  Result:=Result+ApplicationName+ConfigExtension;
end;

Function GetAppConfigFile(Global : Boolean) : String;

begin
  Result:=GetAppConfigFile(Global,False);
end;

Function DGetUserDir : String;

begin
  Result:=ExtractFilePath(Paramstr(0));
end;


{ ---------------------------------------------------------------------
    Fallback implementations for AppConfigDir implementation.
  ---------------------------------------------------------------------}
{
 If a particular OS does it different:
 - set the HAS_OSCONFIG define before including sysutils.inc.
 - implement the functions.
 Default config assumes a DOS-like configuration.
}

{$ifndef HAS_OSCONFIG}
Function GetAppConfigDir(Global : Boolean) : String;

begin
  Result:=DGetAppConfigDir(Global);
end;

Function GetAppConfigFile(Global : Boolean; SubDir : Boolean) : String;

begin
  Result:=DGetAppConfigFile(Global,Subdir);
end;
{$endif}

{ ---------------------------------------------------------------------
    Fallback implementations for GetUserDir implementation.
  ---------------------------------------------------------------------}
{
 If a particular OS does it different:
 - set the HAVE_OSUSERDIR define before including sysutils.inc.
 - implement the function.
 Default makes it the application directory. Rationale is that the result
 will be used for config files, and it should exist. The application directory
 has this for sure.
}

{$ifndef HAS_OSUSERDIR}
Function GetUserDir : String;

begin
  Result:=DGetUserDir;
end;
{$endif}

{ ---------------------------------------------------------------------
  Get temporary directory name
  ---------------------------------------------------------------------}

{$ifndef HAS_TEMPDIR}
Function GetTempDir(Global : Boolean) : String;

begin
  If Assigned(OnGetTempDir) then
    Result:=OnGetTempDir(Global)
  else
    begin
    Result:=GetEnvironmentVariable('TEMP');
    If (Result='') Then
      Result:=GetEnvironmentVariable('TMP');
    end;
  if (Result<>'') then
    Result:=IncludeTrailingPathDelimiter(Result);
end;
{$endif}

Function GetTempDir : String;

begin
  Result:=GetTempDir(True);
end;

{ ---------------------------------------------------------------------
  Get temporary file name
  ---------------------------------------------------------------------}


{$ifndef HAS_TEMPFILE}
Function GetTempFileName(Const Dir,Prefix : String) : String;

Var
  I : Integer;
  Start : String;

begin
  If Assigned(OnGetTempFile) then
    Result:=OnGetTempFile(Dir,Prefix)
  else
    begin
    If (Dir='') then
      Start:=GetTempDir
    else
      Start:=IncludeTrailingPathDelimiter(Dir);
    If (Prefix='') then
      Start:=Start+'TMP'
    else
      Start:=Start+Prefix;
    I:=0;
    Repeat
      Result:=Format('%s%.5d.tmp',[Start,I]);
      Inc(I);
    Until not (FileExists(Result) or DirectoryExists(Result));
    end;
end;
{$endif}

Function GetTempFileName : String;

begin
  Result:=GetTempFileName('','');
end;

    {$IFDEF CPULLVM}
    // LLVM does not like the constref construction.
    // So when LLVM is used, we keep the untyped version.
    // This allows users of other platforms to enjoy the type safety of FreeAndNil.
    procedure FreeAndNil(var obj);
      var
        temp: tobject;
      begin
        temp:=tobject(obj);
        pointer(obj):=nil;
        temp.free;
      end;
    {$ELSE}
    procedure FreeAndNil(constref obj: TObject);
      type
        PObject = ^TObject;
      var
        temp: tobject;
      begin
        temp:=obj;
        PObject(@obj)^:=nil;
        temp.free;
      end;
    {$ENDIF}

    procedure FreeMemAndNil(var p);

    var
      temp:Pointer;
    begin
      temp := Pointer(p);
      Pointer(P):=nil;
      FreeMem(temp);
    end;

  { Interfaces support }
  {
    *********************************************************************
    Copyright (C) 2002 Peter Vreman,
    member of the Free Pascal Development Team

    See the file COPYING.FPC, included in this distribution,
    for details about the copyright.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.
    *********************************************************************
}

function Supports(const Instance: IInterface; const AClass: TClass; out Obj): Boolean;
begin
  Result := (Instance<>nil) and (Instance.QueryInterface(IObjectInstance,Obj)=S_OK) and (TObject(Obj).InheritsFrom(AClass));
end;

function Supports(const Instance: IInterface; const IID: TGUID; out Intf): Boolean;
begin
  Result:=(Instance<>nil) and (Instance.QueryInterface(IID,Intf)=S_OK);
end;

function Supports(const Instance: TObject; const IID: TGUID; out Intf): Boolean;
var
  Temp: Pointer; // weak
begin
  Result:=(Instance<>nil) and ((Instance.GetInterfaceWeak(IInterface,Temp) and (IInterface(Temp).QueryInterface(IID,Intf)=S_OK))
    or Instance.GetInterface(IID,Intf));
  { Some applications expect that the QueryInterface method is invoked as first priority
    to query for an interface and GetInterface as 2nd priority }
end;

function Supports(const Instance: TObject; const IID: Shortstring; out Intf): Boolean;
begin
  Result:=(Instance<>nil) and Instance.GetInterface(IID,Intf);
end;



function Supports(const Instance: IInterface; const AClass: TClass): Boolean;
var
  Temp: TObject;
begin
  Result:=Supports(Instance,AClass,Temp);
end;

function Supports(const Instance: IInterface; const IID: TGUID): Boolean;
var
  Temp: IInterface;
begin
  Result:=Supports(Instance,IID,Temp);
end;

function Supports(const Instance: TObject; const IID: TGUID): Boolean;
var
  Temp: IInterface;
begin
  Result:=Supports(Instance,IID,Temp);
end;

function Supports(const Instance: TObject; const IID: Shortstring): Boolean;
begin
  Result:=(Instance<>nil) and (Instance.GetInterfaceEntryByStr(IID)<>nil);
end;



function Supports(const AClass: TClass; const IID: TGUID): Boolean;
begin
  Result:=(AClass<>nil) and (AClass.GetInterfaceEntry(IID)<>nil);
end;

function Supports(const AClass: TClass; const IID: Shortstring): Boolean;
begin
  Result:=(AClass<>nil) and (AClass.GetInterfaceEntryByStr(IID)<>nil);
end;



function StringToGUID(const S: string): TGUID;
begin
  if not TryStringToGUID(S, Result) then
    raise EConvertError.CreateFmt(SInvalidGUID, [S]);
end;

function TryStringToGUID(const S: string; out Guid: TGUID): Boolean;

begin
  Result := TGUID.FromString(S,GUID);
end;

function IsEqualGUID(const guid1, guid2: TGUID): Boolean;
begin
  Result:=guid1=guid2;
end;

function GuidCase(const GUID: TGUID; const List: array of TGuid): Integer;
begin
  for Result := High(List) downto 0 do
    if IsEqualGUID(GUID, List[Result]) then
      Exit;
  Result := -1;
end;

function GUIDToString(const GUID: TGUID): string;
begin
  Result := GUID.AsString;
end;

    destructor Exception.Destroy;
    var
      Handled: PExceptObject;
    begin
      { Swallowed inside the except block that still handles the inner one: that block frees it. }
      if Assigned(finnerexception) then
        begin
          Handled:=RaiseList;
          while Assigned(Handled) and (pointer(Handled^.FObject)<>pointer(finnerexception)) do
            Handled:=Handled^.Next;
          if not Assigned(Handled) then
            finnerexception.Free
          else if Handled^.refcount>0 then
            Dec(Handled^.refcount);
          finnerexception:=nil;
        end;
      { EHeapMemoryError instances can survive Destroy and be raised again. }
      FreeAndNil(fdiagnosticcontext);
      if Assigned(fstackinfo) and Assigned(CleanUpStackInfoProc) then
        CleanUpStackInfoProc(fstackinfo);
      fstackinfo:=nil;
      inherited Destroy;
    end;

    procedure Exception.AfterConstruction;
    begin
      inherited AfterConstruction;
      { Delphi asks for the stack when the exception is raised; here it is
        when it is created, which is the raise site for "raise E.Create" }
      if Assigned(GetExceptionStackInfoProc) and not Assigned(fstackinfo) then
        fstackinfo:=GetExceptionStackInfoProc(nil);
    end;

    function Exception.GetStackTrace: string;
    begin
      if Assigned(fstackinfo) and Assigned(GetStackInfoStringProc) then
        Result:=GetStackInfoStringProc(fstackinfo)
      else
        Result:='';
    end;

    procedure Exception.SetDiagnosticContext(Value: TObject);
    var
      Previous: TObject;
    begin
      if fdiagnosticcontext=Value then
        exit;
      Previous:=fdiagnosticcontext;
      fdiagnosticcontext:=Value;
      Previous.Free;
    end;

    constructor Exception.Create(const msg : string);

      begin
         inherited create;
         fmessage:=msg;
      end;


    constructor Exception.CreateFmt(const msg : string; const args : array of const);

      begin
         inherited create;
         fmessage:=Format(msg,args);
      end;


    constructor Exception.CreateRes(ResString: PResStringRec);

      begin
         inherited create;
         fmessage:=ResString^;
      end;


    constructor Exception.CreateResFmt(ResString: PResStringRec; const Args: array of const);

      begin
         inherited create;
         fmessage:=Format(ResString^,args);
      end;


    constructor Exception.CreateHelp(const Msg: string; AHelpContext: Longint);

      begin
         inherited create;
         fmessage:=Msg;
         fhelpcontext:=AHelpContext;
      end;


    constructor Exception.CreateFmtHelp(const Msg: string; const Args: array of const;
      AHelpContext: Longint);

    begin
       inherited create;
       fmessage:=Format(Msg,args);
       fhelpcontext:=AHelpContext;
    end;


    constructor Exception.CreateResHelp(ResString: PResStringRec; AHelpContext: Longint);

    begin
       inherited create;
       fmessage:=ResString^;
       fhelpcontext:=AHelpContext;
    end;


    constructor Exception.CreateResFmtHelp(ResString: PResStringRec; const Args: array of const;
      AHelpContext: Longint);

    begin
       inherited create;
       fmessage:=Format(ResString^,args);
       fhelpcontext:=AHelpContext;
    end;

    Function Exception.ToString : RTLString;
    begin
      Result:=ClassName+': '+Message;
      if Assigned(finnerexception) then
        Result:=Result+sLineBreak+finnerexception.ToString;
    end;

Var OutOfMemory : EOutOfMemory;
    InValidPointer : EInvalidPointer;

    procedure EHeapMemoryError.FreeInstance;
    begin
       if (pointer(self)<>pointer(OutOfMemory)) and (pointer(self)<>pointer(InvalidPointer)) then
         inherited FreeInstance;
    end;


    function Exception.GetBaseException : Exception;
      begin
        Result:=Self;
        while Assigned(Result.finnerexception) do
          Result:=Result.finnerexception;
      end;

    class procedure Exception.TakeHandledException(E: Exception);
      var
        Handled: PExceptObject;
      begin
        Handled:=RaiseList;
        if (E=nil) or Assigned(E.finnerexception) or (Handled=nil) or not (Handled^.FObject is Exception) or
          (pointer(Handled^.FObject)=pointer(E)) then
          exit;
        E.finnerexception:=Exception(AcquireExceptionObject);
      end;

    class procedure Exception.RaiseOuterException(E: Exception);
      begin
        TakeHandledException(E);
        raise E at get_caller_addr(get_frame), get_caller_frame(get_frame);
      end;

    class procedure Exception.ThrowOuterException(E: Exception);
      begin
        TakeHandledException(E);
        raise E at get_caller_addr(get_frame), get_caller_frame(get_frame);
      end;


    Constructor EVariantError.CreateCode (Code : longint);
    begin
       case Code of
         VAR_OK:
           Create(SNoError);
         VAR_PARAMNOTFOUND:
           Create(SVarParamNotFound);
         VAR_TYPEMISMATCH:
           Create(SInvalidVarCast);
         VAR_BADVARTYPE:
           Create(SVarBadType);
         VAR_OVERFLOW:
           Create(SVarOverflow);
         VAR_BADINDEX:
           Create(SVarArrayBounds);
         VAR_ARRAYISLOCKED:
           Create(SVarArrayLocked);
         VAR_NOTIMPL:
           Create(SVarNotImplemented);
         VAR_OUTOFMEMORY:
           Create(SVarOutOfMemory);
         VAR_INVALIDARG:
           Create(SVarInvalid);
         VAR_UNEXPECTED,
         VAR_EXCEPTION:
           Create(SVarUnexpected);
         else
           CreateFmt(SUnknownErrorCode,[Code]);
       end;
       ErrCode:=Code;
    end;


constructor EInOutArgumentException.Create(const aMsg, aPath: string); overload;

begin
  Path:=aPath;
  Inherited Create(aMsg);
end;

constructor EInOutArgumentException.CreateRes(ResStringRec: PResStringRec; const aPath: string); overload;

begin
  Path:=aPath;
  Inherited CreateRes(ResStringRec);
end;

constructor EInOutArgumentException.CreateFmt(const fmt: string;  const args : array of const; const aPath : String);

begin
  Path:=aPath;
  inherited CreateFmt(fmt,args);
end;

{$IFDEF MSWINDOWS}
function EExternal.GetExceptionRecord: PExceptionRecord;
begin
  result:=@FExceptionRecord;
end;
{$ENDIF}

function ExceptionLineAddress(ExceptObject: TObject; ExceptAddr: CodePointer): CodePointer;
begin
  Result:=ExceptAddr;
{$IFDEF MSWINDOWS}
  if (ExceptAddr<>nil) and (ExceptObject is EExternal) and
     (CodePointer(EExternal(ExceptObject).FExceptionRecord.ExceptionAddress)=ExceptAddr) then
    Result:=CodePointer(PtrUInt(ExceptAddr)+1);
{$ENDIF}
end;


{$push}
{$S-}
{ As Delphi's ExceptHandler: report the exception and end the program with
  exit code 1.  The report is written without I/O checks, so that an I/O
  error the program left pending, or a standard error that cannot be
  written, cannot raise a second exception inside it. }
{$push}{$I-}
Procedure CatchUnhandledException (Obj : TObject; Addr: CodePointer; FrameCount: Longint; Frames: PCodePointer);[public,alias:'FPC_BREAK_UNHANDLED_EXCEPTION'];
Var
  i : longint;
  hstdout : ^text;

begin
  if WriteErrorsToStdErr then
    hstdout:=@stderr
  else
    hstdout:=@stdout;
  Writeln(hstdout^,'An unhandled exception occurred at $',HexStr(Addr),':');
  if Obj is exception then
    Writeln(hstdout^,Obj.ClassName,': ',Exception(Obj).Message)
  else if Obj is TObject then
    Writeln(hstdout^,'Exception object ',Obj.ClassName,' is not of class Exception.')
  else
    Writeln(hstdout^,'Exception object is not a valid class.');
{$IFDEF HAS_OSERROR}
 {$IFDEF DEBUG_EXCEPTIONS_LASTOSERROR}
  WriteLn (HStdOut^, 'Last OS error detected in the RTL: ', GetLastOSError);
 {$ENDIF DEBUG_EXCEPTIONS_LASTOSERROR}
{$ENDIF HAS_OSERROR}
  Writeln(hstdout^,BackTraceStrFunc(ExceptionLineAddress(Obj,Addr)));
  if (FrameCount>0) then
    begin
      for i:=0 to FrameCount-1 do
        Writeln(hstdout^,BackTraceStrFunc(Frames[i]));
    end;
  Writeln(hstdout^,'');
  Halt(1);
end;
{$pop}

type
  PExceptMapEntry=^TExceptMapEntry;
  TExceptMapEntry=record
    code: byte;
    cls:  ExceptClass;
{$IFDEF FPC_HAS_FEATURE_RESOURCES}  // This is necessary for 2.4.4, which does not have reasources as a separate feature
    msg:  PResStringRec;
{$else FPC_HAS_FEATURE_RESOURCES}
    msg:  PAnsiString;
{$endif FPC_HAS_FEATURE_RESOURCES}
  end;

const
  exceptmap: array[0..31] of TExceptMapEntry = (
    (code: 200; cls: EDivByZero;     msg: @SDivByZero),
    (code: 201; cls: ERangeError;    msg: @SRangeError),
    (code: 202; cls: EStackOverflow; msg: @SStackOverflow),
    (code: 205; cls: EOverflow;      msg: @SOverflow),
    (code: 206; cls: EUnderflow;     msg: @SUnderflow),
    (code: 207; cls: EInvalidOp;     msg: @SInvalidOp),
    { Delphi distinguishes reDivByZero from reZeroDivide, but maps both to code 200. }
    (code: 208; cls: EZeroDivide;    msg: @SZeroDivide),
    (code: 210; cls: EObjectCheck;   msg: @SObjectCheckError),
    (code: 211; cls: EAbstractError; msg: @SAbstractError),
    (code: 212; cls: EExternalException; msg: @SExternalException),
    (code: 214; cls: EBusError;      msg: @SBusError),
    (code: 215; cls: EIntOverflow;   msg: @SIntOverflow),
    (code: 216; cls: EAccessViolation; msg: @SAccessViolation),
    (code: 217; cls: EControlC;      msg: @SControlC),
    (code: 218; cls: EPrivilege;     msg: @SPrivilege),
    (code: 219; cls: EInvalidCast;   msg: @SInvalidCast),
    (code: 220; cls: EVariantError;  msg: @SInvalidVarCast),
    (code: 221; cls: EVariantError;  msg: @SInvalidVarOp),
    (code: 222; cls: EVariantError;  msg: @SDispatchError),
    (code: 223; cls: EVariantError;  msg: @SVarArrayCreate),
    (code: 224; cls: EVariantError;  msg: @SVarNotArray),
    (code: 225; cls: EVariantError;  msg: @SVarArrayBounds),
    (code: 227; cls: EAssertionFailed; msg: @SAssertionFailed),
    (code: 228; cls: EIntfCastError; msg: @SIntfCastError),
    (code: 229; cls: ESafecallException; msg: @SSafecallException),
    (code: 231; cls: EConvertError;  msg: @SiconvError),
    (code: 232; cls: ENoThreadSupport; msg: @SNoThreadSupport),
    (code: 233; cls: ESigQuit; msg: @SSigQuit),
    (code: 234; cls: ENoWideStringSupport; msg: @SMissingWStringManager),
    (code: 235; cls: ENoDynLibsSupport; msg: @SNoDynLibsSupport),
    (code: 236; cls: EThreadError; msg: @SThreadError),
    (code: 237; cls: EInvalidOpException; msg: @SNullableHasNoValue)
  );

function FindExceptMapEntry(err: longint): PExceptMapEntry;
var
  i: longint;
begin
  for i:=low(exceptmap) to high(exceptmap) do
    if err=exceptmap[i].code then
    begin
      result:=@exceptmap[i];
      exit;
    end;
  result:=nil;
end;

Procedure RunErrorToExcept (ErrNo : Longint; Address : CodePointer; Frame : Pointer);
var
  E: Exception;
  HS: PResStringRec;
  Entry: PExceptMapEntry;
  CastFrom,CastTo : ShortString;
begin
  Case Errno of
   1,203 : E:=OutOfMemory;
   204 : E:=InvalidPointer;
  else
    Entry:=FindExceptMapEntry(ErrNo);
    if Assigned(Entry) then
    begin
      E:=Entry^.cls.CreateRes(Entry^.msg);
      if (ErrNo=219) then
        begin
        TObject.GetLastCastErrorInfo(CastFrom,CastTo);
        E.Message:=E.Message+Format(SInstanceIsNotA,[CastFrom,CastTo]);
        end;
    end
    else
    begin
     HS:=nil;
     Case Errno of
       2 : HS:=@SFileNotFound;
       3 : HS:=@SInvalidFileName;
       4 : HS:=@STooManyOpenFiles;
       5 : HS:=@SAccessDenied;
       6 : HS:=@SInvalidFileHandle;
       15 : HS:=@SInvalidDrive;
       100 : HS:=@SEndOfFile;
       101 : HS:=@SDiskFull;
       102 : HS:=@SFileNotAssigned;
       103 : HS:=@SFileNotOpen;
       104 : HS:=@SFileNotOpenForInput;
       105 : HS:=@SFileNotOpenForOutput;
       106 : HS:=@SInvalidInput;
     end;
     if Assigned(HS) then
       E:=EInOutError.CreateRes(HS)
     else
       E:=EInOutError.CreateResFmt(@SUnknownRunTimeError,[errno]);
     // this routine can be called from FPC_IOCHECK,
     // which clears inoutres and then passes its
     // original value to HandleErrorFrame() (which calls
     // us). So use errno rather than IOResult, and clear
     // InOutRes explicitly in case we can also be called
     // from a place that does not clear InOutRes explicitly
     EInoutError(E).ErrorCode:=errno;
     inoutres:=0;
     end;
  end;
  Raise E at Address,Frame;
end;

{$IFDEF HAS_OSERROR}
Procedure RaiseLastOSError;overload;
begin
  RaiseLastOSError(GetLastOSError);
end;

Procedure RaiseLastOSError(LastError: Integer);overload;
var
  E : EOSError;
begin
  If (LastError<>0) then
    E:=EOSError.CreateFmt(SOSError, [LastError, SysErrorMessage(LastError)])
  else
    E:=EOSError.Create(SUnkOSError);
  E.ErrorCode:=LastError;
  Raise E;
end;

{$else}
Procedure RaiseLastOSError;overload;
begin
  Raise Exception.Create('RaiseLastOSError not implemented on this platform.');
end;

Procedure RaiseLastOSError(LastError: Integer);overload;
begin
  RaiseLastOSError;
end;

{$endif}

procedure CheckOSError(LastError: Integer);
begin
  if LastError <> 0 then
    RaiseLastOSError(LastError);
end;

Procedure AssertErrorHandler (Const Msg,FN : ShortString;LineNo:longint; TheAddr : pointer);
Var
  S : String;
begin
  If Msg='' then
    S:=SAssertionFailed
  else
    S:=Msg;
  Raise EAssertionFailed.Createfmt(SAssertError,[S,Fn,LineNo]) at get_caller_addr(theAddr), get_caller_frame(theAddr);
end;

{$pop} //{$S-} for Error handling functions

procedure RangeIndexError(aIndex, aMaxIndex: SizeInt; aListObj: TObject);

begin
  raise ERangeError.Create(ListIndexErrorMsg(aIndex,aMaxIndex,aListObj));
end;

Procedure InitExceptions;
{
  Must install uncaught exception handler (ExceptProc)
  and install exceptions for system exceptions or signals.
  (e.g: SIGSEGV -> ESegFault or so.)
}
begin
  ExceptionClass := Exception;
  ExceptProc:=@CatchUnhandledException;
  // Create objects that may have problems when there is no memory.
  OutOfMemory:=EOutOfMemory.Create(SOutOfMemory);
  InvalidPointer:=EInvalidPointer.Create(SInvalidPointer);
  AssertErrorProc:=@AssertErrorHandler;
  ErrorProc:=@RunErrorToExcept;
  OnShowException:=Nil;
end;


Procedure DoneExceptions;
begin
  FreeAndNil(OutOfMemory); { These will automatically work as they first set pointer to nil, then free the object. See EHeapMemoryError.FreeInstance. }
  FreeAndNil(InValidPointer);
end;


{ Exception handling routines }

function ExceptObject: TObject;

begin
  If RaiseList=Nil then
    Result:=Nil
  else
    Result:=RaiseList^.FObject;
end;

function ExceptAddr: CodePointer;

begin
  If RaiseList=Nil then
    Result:=Nil
  else
    Result:=RaiseList^.Addr;
end;

function ExceptFrameCount: Longint;

begin
  If RaiseList=Nil then
    Result:=0
  else
    Result:=RaiseList^.Framecount;
end;

function ExceptFrames: PCodePointer;

begin
  If RaiseList=Nil then
    Result:=Nil
  else
    Result:=RaiseList^.Frames;
end;

function ExceptionErrorMessage(ExceptObject: TObject; ExceptAddr: Pointer;
                               Buffer: PAnsiChar; Size: Integer): Integer;

Var
  S : AnsiString;
  Len : Integer;

begin
  S:=Format(SExceptionErrorMessage,[ExceptAddr,ExceptObject.ClassName]);
  If ExceptObject is Exception then
    S:=Format('%s:'#10'%s',[S,Exception(ExceptObject).Message]);
  Len:=Length(S);
  If S[Len]<>'.' then
    begin
    S:=S+'.';
    Inc(len);
    end;
  If Len>Size then
    Len:=Size;
  if Len > 0 then
    Move(S[1],Buffer^,Len);
  Result:=Len;
end;

procedure ShowException(ExceptObject: TObject; ExceptAddr: Pointer);

// use shortstring. On exception, the heap may be corrupt.

Var
  Buf : ShortString;

begin
  SetLength(Buf,ExceptionErrorMessage(ExceptObject,ExceptAddr,@Buf[1],255));
  If IsConsole Then
    writeln(Buf)
  else
    If Assigned(OnShowException) Then
      OnShowException (Buf);
end;

procedure Abort;

begin
  Raise EAbort.Create(SAbortError) at CodePointer(Get_Caller_addr(Get_Frame));
end;

procedure OutOfMemoryError;

begin
  Raise OutOfMemory;
end;

function ListIndexErrorMsg(aIndex, aMaxIndex: SizeInt; const aListObjName: string): string; overload;

begin
  if aMaxIndex<0 then
    Result:=Format(SListIndexErrorEmptyReason,[aListObjName])
  else
    Result:=Format(SListIndexErrorRangeReason,[aListObjName,aMaxIndex]);
  Result:=Format(SListIndexError, [aIndex])+': '+Result;
end;

function ListIndexErrorMsg(AIndex, AMaxIndex: SizeInt; AListObj: TObject): string; overload;

Var
  aName : string;

begin
  if Assigned(aListObj) then
    aName:=aListObj.ClassName
  else
    aName:='<Nil>';
  Result:=ListIndexErrorMsg(aIndex, aMaxIndex, aName);
end;

procedure ListIndexError(aIndex,aMax: Integer; aObj: TObject);

var
 aClassName : string;

begin
  if Assigned(aObj) then
    aClassName:=aObj.ClassName
  else
    aClassName:='<nil>';
  Raise EListError.CreateFmt(SErrListIndexExt,[aIndex,aClassName,aMax])
end;


{ ---------------------------------------------------------------------
    Initialization/Finalization/exit code
  ---------------------------------------------------------------------}

Type
  PPRecord = ^TPRecord;
  TPRecord = Record
    Func : TTerminateProc;
    NextFunc : PPRecord;
  end;

Const
  TPList : PPRecord = Nil;

procedure AddTerminateProc(TermProc: TTerminateProc);

Var
  TPR : PPRecord;

begin
  New(TPR);
  With TPR^ do
    begin
    NextFunc:=TPList;
    Func:=TermProc;
    end;
  TPList:=TPR;
end;

function CallTerminateProcs: Boolean;

Var
  TPR : PPRecord;

begin
  Result:=True;
  TPR:=TPList;
  While Result and (TPR<>Nil) do
    begin
    Result:=TPR^.Func();
    TPR:=TPR^.NextFunc;
    end;
end;

procedure FreeTerminateProcs;
var
  TPR1, TPR2: PPRecord;
begin
  TPR1 := TPList;
  TPList := Nil;
  while Assigned(TPR1) do begin
    TPR2 := TPR1^.NextFunc;
    Dispose(TPR1);
    TPR1 := TPR2;
  end;
end;

{ ---------------------------------------------------------------------
    Diskh functions, OS independent.
  ---------------------------------------------------------------------}

Function GetCurrentDir: UnicodeString;
begin
  GetDir(0,Result);
end;

{ ---------------------------------------------------------------------
    Other functions, OS independent.
  ---------------------------------------------------------------------}

Var
  GUIDCalledRandomize : Boolean = False;

Procedure GetRandomBytes(Var Buf; NBytes : Integer);

Var
  I : Integer;
  P : PByte;

begin
  P:=@Buf;
  If Not GUIDCalledRandomize then
    begin
    Randomize;
    GUIDCalledRandomize:=True;
    end;
  For I:=0 to NBytes-1 do
    P[i]:=Random(256);
end;

{$IFDEF HASCREATEGUID}
Function SysCreateGUID(out GUID : TGUID) : Integer; forward;
{$ENDIF}

Function CreateGUID(out GUID : TGUID) : Integer;
begin
  If Assigned(OnCreateGUID) then
    Result:=OnCreateGUID(GUID)
  else
    begin
    {$IFDEF HASCREATEGUID}
    Result:=SysCreateGUID(GUID);
    {$ELSE}
    GetRandomBytes(GUID,SizeOf(Guid));
    guid.clock_seq_hi_and_reserved:=(guid.clock_seq_hi_and_reserved and $3F) + 64;
    guid.time_hi_and_version      :=(guid.time_hi_and_version and $0FFF)+ $4000;
    Result:=0;
    {$ENDIF}
    end;
end;


{$IFDEF MSWINDOWS}
function SafeLoadLibrary(const FileName: AnsiString; ErrorMode: DWord = SEM_NOOPENFILEERRORBOX): HMODULE;

var
  mode : DWord;

begin
  mode:=SetErrorMode(ErrorMode);
  try
    Result:=System.SafeLoadLibrary(FileName);
  finally
    SetErrorMode(mode);
  end;
end;

{$IFDEF FPC_HAS_FEATURE_UNICODESTRINGS}
function SafeLoadLibrary(const FileName: UnicodeString; ErrorMode: DWord): HMODULE;
var
  Mode: DWord;
begin
  Mode:=SetErrorMode(ErrorMode);
  try
    Result:=System.SafeLoadLibrary(FileName);
  finally
    SetErrorMode(Mode);
  end;
end;
{$ENDIF}

function GetModuleName(Module: HMODULE): string;
var
  ResultLength, BufferLength: DWORD;
  Buffer: UnicodeString;
begin
  BufferLength := MAX_PATH div 2;
  repeat
    Inc(BufferLength, BufferLength);
    SetLength(Buffer, BufferLength);
    ResultLength := GetModuleFileNameW(Module, Pointer(Buffer), BufferLength);
    if ResultLength = 0 then
      Exit('');
  until ResultLength < BufferLength;
  SetLength(Buffer, ResultLength);
  Result := Buffer;
end;
{$ELSE}
{$I System.SysUtils.ModuleLinux.inc}
{$ENDIF}

{ Beep support }

procedure Beep;
begin
  If Assigned(OnBeep) then
    OnBeep;
end;

// OSes that only provide 1 byte versions can enable the following define
{$ifdef executeprocuni}
function ExecuteProcess(Const Path: UnicodeString; Const ComLine: UnicodeString;Flags:TExecuteFlags=[]):integer;
begin
  result:=ExecuteProcess(ToSingleByteFileSystemEncodedFileName(Path),ToSingleByteFileSystemEncodedFileName(ComLine));
end;

function ExecuteProcess(Const Path: UnicodeString; Const ComLine: Array of UnicodeString;Flags:TExecuteFlags=[]):integer;
var
  ComLineA : array of RawByteString;
  I        : Integer;
begin
  SetLength(ComLineA,high(comline)-low(comline)+1);
  For I:=0 to length(ComLineA)-1 Do
    ComLineA[i]:=ToSingleByteFileSystemEncodedFileName(ComLine[I]);
  result:=ExecuteProcess(ToSingleByteFileSystemEncodedFileName(Path),ComLineA);
end;
{$endif}


// generic ifthen..
SYSUTILS_GENERIC function IfThen<T>(val:boolean;const iftrue:T; const iffalse:T) :T; inline; overload;
begin
  if val then
    Result := ifTrue
  else
    Result:=ifFalse;
end;

SYSUTILS_GENERIC function Exchange<T>(var target:T; const newvalue:T) :T;
begin
  Result := target;
  target := newvalue;
end;

SYSUTILS_GENERIC function Extract<T>(var from: T) :T;
type
  RawT = array[0 .. sizeof(T) - 1] of byte;
begin
  Finalize(Result);
  RawT(Result):=RawT(from);
  Initialize(from);
end;

SYSUTILS_GENERIC procedure Swap<T>(var lhs,rhs: T);
type
  RawT = array[0 .. sizeof(T) - 1] of byte;
var
  tmp:RawT;
begin
  tmp:=RawT(lhs);
  RawT(lhs):=RawT(rhs);
  RawT(rhs):=tmp;
end;

Function ArrayOfConstToStrArray(const Args: array of const) : TUTF8StringDynArray;

var
  i: Integer;
  O : TObject;
  C : TClass;
  S : String;

begin
  SetLength(Result,Length(Args));
  for i:=Low(Args) to High(Args) do
    case Args[i].VType of
      vtInteger:      Result[i]:=IntToStr(Args[i].VInteger);
      vtBoolean:      Result[i]:=BoolToStr(Args[i].VBoolean);
      vtChar:         Result[i] := UTF8String(WideChar(Ord(Args[i].VChar)));  { by its ordinal, as Format }
      vtExtended:     Result[i]:= FloatToStr(Args[i].VExtended^);
      vtString:       Result[i] := Args[i].VString^;
      vtPointer:      Result[i] := '0x'+HexStr(PtrInt(Args[i].VPointer),SizeOF(PtrInt));
      vtPChar:        Result[i] := Args[i].VPChar;
      vtObject:
        begin
        O:=Args[i].VObject;
        if Assigned(O) then
          begin
          try
            S:=O.ClassName;
          except
            S:='<Invalid instance>';
          end;
          end
        else
          S:='';
        Result[I] := '<Object '+S+' 0x'+HexStr(PtrInt(O),SizeOF(PtrInt))+'>';
        end;
      vtClass:
        begin
        C:=Args[i].VClass;
        if Assigned(C) then
          begin
          try
            S:=C.ClassName;
          except
            S:='<Invalid Class>';
          end;
          end
        else
          S:='';
        Result[I] := '<Class '+S+' 0x'+HexStr(PtrInt(C),SizeOF(PtrInt))+'>';
        end;
      vtWideChar:     Result[i] := UTF8Encode(Args[i].VWideChar);
      vtPWideChar:    Result[i] := UTF8Encode(Args[i].VPWideChar^);
      vtAnsiString:   Result[i] := AnsiString(Args[i].VAnsiString);
      vtCurrency:     Result[i] := FLoatToSTr(Args[i].VCurrency^);
      vtVariant:      Result[i] := Args[i].VVariant^;
      vtInterface:    Result[I] := '<Interface 0x'+HexStr(PtrInt(Args[i].VInterface),SizeOF(PtrInt))+'>';
      vtWidestring:   Result[i] := UTF8ENcode(WideString(Args[i].VWideString));
      vtInt64:        Result[i] := IntToStr(Args[i].VInt64^);
      vtQWord:        Result[i] := IntToStr(Args[i].VQWord^);
      vtUnicodeString:Result[i] := UTF8Encode(UnicodeString(Args[i].VUnicodeString));
    end;
end;

Function ArrayOfConstToStr(const Args: array of const ; aSeparator : Char = ','; aQuoteBegin : Char = '"'; aQuoteEnd : Char = '"') : UTF8String;

  Procedure Add(s: UTF8String);

  begin
    if aQuoteBegin<>#0 then
      S:=aQuoteBegin+S;
    if aQuoteEnd<>#0 then
      S:=S+aQuoteEnd;
    if Result<>'' then
      Result:=Result+aSeparator;
    Result:=Result+S;
  end;


Var
  S : UTF8String;

begin
  Result:='';
  For S in ArrayOfConstToStrArray(Args) do
    Add(S);
end;

Function GetCompiledArchitecture : TOSVersion.TArchitecture;

begin
  Result:=arOther;
  {$ifdef i386}
  Result:=arIntelX86;
  {$endif i386}

  {$ifdef m68k}
  Result:=arM68k;
  {$endif m68k}

  {$ifdef powerpc}
  Result:=arPowerPC
  {$endif powerpc}

  {$ifdef powerpc64}
  Result:=arPower64
  {$endif powerpc64}

  {$ifdef arm}
  Result:=arARM32;
  {$endif arm}

  {$ifdef aarch64}
  Result:=arARM64
  {$endif aarch64}

  {$ifdef sparc}
  Result:=arSparc;
  {$endif sparc}

  {$ifdef sparc64}
  Result:=arSparc64;
  {$endif sparc64}

  Result:=arIntelX64;

  {$ifdef mipsel}
  Result:=arMipsel
  {$else : not mipsel}
    {$ifdef mips}
      Result:=arMips;
    {$endif mips}
  {$endif not mipsel}

  {$ifdef riscv32}
  Result:=arRiscV32;
  {$endif riscv32}

  {$ifdef riscv64}
  Result:=arRiscV64;
  {$endif riscv64}

  {$ifdef xtensa}
  Result:=arXtensa;
  {$endif xtensa}

  {$ifdef wasm32}
  Result:=arWasm32;
  {$endif wasm32}

  {$ifdef loongarch64}
  Result:=arLoongArch64;
  {$endif loongarch64}
end;

Function GetCompiledPlatform : TOSVersion.TPlatform;

begin
  Result:=pfOther;
  Result:={$IFDEF MSWINDOWS}pfWindows{$ELSE}pfLinux{$ENDIF};
  {$IFDEF Netware}
  Result:=pfNetware;
  {$ENDIF}
  {$IFDEF WDosX}
  Result:=pfWDosX;
  {$ENDIF}
  {$IFDEF EMX}
  Result:=pfEMX;
  {$ENDIF}
  {$IFDEF JAVA}
  Result:=pfJava;
  {$ENDIF}
end;

class constructor TOSVersion.Create;

{$IFNDEF HAS_OSVERSION}
var
  S : String;
{$ENDIF}
begin
  FArchitecture:=GetCompiledArchitecture;
  FPlatform:=GetCompiledPlatform;
  FBuild:=0;
  FMajor:=0;
  FMinor:=0;
  FServicePackMajor:=0;
  FServicePackMinor:=0;
{$IFDEF HAS_OSVERSION}
  InitOSVersion;
{$ELSE}
  WriteStr(S,GetCompiledPlatform);
  FName:=Copy(S,3);
  WriteStr(S,GetCompiledArchitecture);
  FFull:=Copy(S,3)+'-'+FName;
{$ENDIF}
end;

class function TOSVersion.Check(aMajor: Integer): Boolean; overload; static; inline;

begin
  Result:=(Major>=aMajor);
end;


class function TOSVersion.Check(aMajor, aMinor: Integer): Boolean; overload; static; inline;

begin
 Result:=(Major>aMajor)
         or ((Major=aMajor) and (Minor>=aMinor))
end;


class function TOSVersion.Check(aMajor, aMinor, aServicePackMajor: Integer): Boolean; overload; static; inline;

begin
  Result:=(Major>AMajor)
          or ((Major=aMajor) and (Minor>aMinor))
          or ((Major=aMajor) and (Minor=aMinor) and (ServicePackMajor>=aServicePackMajor));
end;


class function TOSVersion.ToString: string; static;

begin
  Result:=FFull;
end;

function SetGrowCollectionFunc(const Value: TGrowCollectionFunc): TGrowCollectionFunc;
begin
  Result:=TGrowCollectionFunc(InterlockedExchange(Pointer(GrowCollectionFunc),Pointer(Value)));
end;

function GrowCollection(OldCapacity, NewCount: NativeInt): NativeInt;
var
  Callback: TGrowCollectionFunc;
  Extra: NativeInt;
begin
  if (OldCapacity<0) or (NewCount<0) then
    raise EArgumentOutOfRangeException.Create('Collection size must not be negative');
  if NewCount<=OldCapacity then
    Exit(OldCapacity);
  Callback:=GrowCollectionFunc;
  if Assigned(Callback) then
    begin
    Result:=Callback(OldCapacity,NewCount);
    if Result<NewCount then
      raise EArgumentOutOfRangeException.Create('Collection growth callback returned insufficient capacity');
    end
  else
    begin
    Extra:=OldCapacity div 2;
    if Extra<4 then
      Extra:=4;
    if OldCapacity>High(NativeInt)-Extra then
      Result:=High(NativeInt)
    else
      Result:=OldCapacity+Extra;
    if Result<NewCount then
      Result:=NewCount;
    end;
end;

{$IFDEF MSWINDOWS}
{ UUID generation. }

function CoCreateGuid(out guid: TGUID): HResult; stdcall; external 'ole32.dll' name 'CoCreateGuid';

function SysCreateGUID(out Guid: TGUID): Integer;
begin
  Result := Integer(CoCreateGuid(Guid));
end;


function ExpandUNCFileName (const filename:rawbytestring) : rawbytestring;
{ returns empty string on errors }
var
  u: unicodestring;
begin
  { prevent data loss due to unsupported characters in ansi code page }
  u:=ExpandUNCFileName(unicodestring(filename));
  widestringmanager.Unicode2AnsiMoveProc(punicodechar(u),result,DefaultRTLFileSystemCodePage,length(u));
end;


function ExpandUNCFileName (const filename:unicodestring) : unicodestring;
{ returns empty string on errors }
var
  s    : unicodestring;
  size : dword;
  rc   : dword;
  buf : pwidechar;
begin
  s := ExpandFileName (filename);

  s := s + #0;

  size := max_path;
  getmem(buf,size);

  try
    rc := WNetGetUniversalNameW (pwidechar(s), UNIVERSAL_NAME_INFO_LEVEL, buf, @size);

    if rc=ERROR_MORE_DATA then
      begin
        buf:=reallocmem(buf,size);
        rc := WNetGetUniversalNameW (pwidechar(s), UNIVERSAL_NAME_INFO_LEVEL, buf, @size);
      end;
    if rc = NO_ERROR then
      Result := PRemoteNameInfoW(buf)^.lpUniversalName
    else if rc = ERROR_NOT_CONNECTED then
      Result := filename
    else
      Result := '';
  finally
    freemem(buf);
  end;
end;


{****************************************************************************
                              File Functions
****************************************************************************}

const
  AccessMode: array[0..2] of Cardinal  = (
    GENERIC_READ,
    GENERIC_WRITE,
    GENERIC_READ or GENERIC_WRITE or FILE_WRITE_ATTRIBUTES);
  ShareModes: array[0..4] of Integer = (
               0,
               0,
               FILE_SHARE_READ,
               FILE_SHARE_WRITE,
               FILE_SHARE_READ or FILE_SHARE_WRITE);


function FileFlush(Handle: THandle): Boolean;
begin
  Result:= FlushFileBuffers(Handle);
end;

Function FileOpen (Const FileName : unicodestring; Mode : Integer) : THandle;
begin
  result := CreateFileW(PWideChar(FileName), dword(AccessMode[Mode and 3]),
                       dword(ShareModes[(Mode and $F0) shr 4]), nil, OPEN_EXISTING,
                       FILE_ATTRIBUTE_NORMAL, 0);
  //if fail api return feInvalidHandle (INVALIDE_HANDLE=feInvalidHandle=-1)
end;

Function FileCreate (Const FileName : UnicodeString) : THandle;
begin
  FileCreate:=FileCreate(FileName, fmShareExclusive, 0);
end;

Function FileCreate (Const FileName : UnicodeString; Rights:longint) : THandle;
begin
  FileCreate:=FileCreate(FileName, fmShareExclusive, Rights);
end;

Function FileCreate (Const FileName : UnicodeString; ShareMode : Integer; Rights : Integer) : THandle;
begin
  Result := CreateFileW(PwideChar(FileName), GENERIC_READ or GENERIC_WRITE,
                       dword(ShareModes[(ShareMode and $F0) shr 4]), nil, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, 0);
end;

Function FileRead (Handle : THandle; out Buffer; Count : longint) : Longint;
Var
  res : dword;
begin
  if ReadFile(Handle, Buffer, Count, res, nil) then
   FileRead:=Res
  else
   FileRead:=-1;
end;


Function FileWrite (Handle : THandle; const Buffer; Count : Longint) : Longint;
Var
  Res : dword;
begin
  if WriteFile(Handle, Buffer, Count, Res, nil) then
   FileWrite:=Res
  else
   FileWrite:=-1;
end;


Function FileSeek (Handle : THandle;FOffset,Origin : Longint) : Longint;
begin
  Result := longint(SetFilePointer(Handle, FOffset, nil, Origin));
end;


Function FileSeek (Handle : THandle; FOffset: Int64; Origin: Longint) : Int64;
var
  rslt: Int64Rec;
begin
  rslt := Int64Rec(FOffset);
  rslt.lo := SetFilePointer(Handle, rslt.lo, @rslt.hi, Origin);
  if (rslt.lo = $FFFFFFFF) and (GetLastError <> 0) then
    rslt.hi := $FFFFFFFF;
  Result := Int64(rslt);
end;


Procedure FileClose (Handle : THandle);
begin
  CloseHandle(Handle);
end;


Function FileTruncate (Handle : THandle;Size: Int64) : boolean;
begin
{
  Result:=longint(SetFilePointer(handle,Size,nil,FILE_BEGIN))<>-1;
}
  if FileSeek (Handle, Size, FILE_BEGIN) = Size then
   Result:=SetEndOfFile(handle)
  else
   Result := false;
end;

Function DosToWinTime (DTime:longint;Var Wtime : TFileTime):longbool;
var
  lft : TFileTime;
begin
  DosToWinTime:=DosDateTimeToFileTime(longrec(dtime).hi,longrec(dtime).lo,@lft) and
                LocalFileTimeToFileTime(lft,Wtime);
end;


Function WinToDosTime (Var Wtime : TFileTime;var DTime:longint):longbool;
var
  lft : TFileTime;
begin
  WinToDosTime:=FileTimeToLocalFileTime(WTime,lft) and
                FileTimeToDosDateTime(lft,Longrec(Dtime).Hi,LongRec(DTIME).lo);
end;


Function FileAge (Const FileName : UnicodeString): Int64;
var
  Handle: THandle;
  FindData: TWin32FindDataW;
  tmpdtime    : longint;
begin
  Handle := FindFirstFileW(Pwidechar(FileName), FindData);
  if Handle <> INVALID_HANDLE_VALUE then
    begin
      System.Internal.WinRtl.FindClose(Handle);
      if (FindData.dwFileAttributes and FILE_ATTRIBUTE_DIRECTORY) = 0 then
        If WinToDosTime(FindData.ftLastWriteTime,tmpdtime) then
          begin
            result:=tmpdtime;
            exit;
          end;
    end;
  Result := -1;
end;


type
  TSymLinkResult = (
    slrOk,
    slrNoSymLink,
    slrError
  );


function FileGetSymLinkTargetInt(const FileName: UnicodeString; out SymLinkRec: TUnicodeSymLinkRec; RaiseErrorOnMissing: Boolean): TSymLinkResult;
{ reparse point specific declarations from Windows headers }
const
  IO_REPARSE_TAG_MOUNT_POINT = $A0000003;
  IO_REPARSE_TAG_SYMLINK = $A000000C;
  ERROR_REPARSE_TAG_INVALID = 4393;
  FSCTL_GET_REPARSE_POINT = $900A8;
  MAXIMUM_REPARSE_DATA_BUFFER_SIZE = 16 * 1024;
  SYMLINK_FLAG_RELATIVE = 1;
  FILE_FLAG_OPEN_REPARSE_POINT = $200000;
  FILE_READ_EA = $8;
type
  TReparseDataBuffer = record
    ReparseTag: ULONG;
    ReparseDataLength: Word;
    Reserved: Word;
    SubstituteNameOffset: Word;
    SubstituteNameLength: Word;
    PrintNameOffset: Word;
    PrintNameLength: Word;
    case ULONG of
      IO_REPARSE_TAG_MOUNT_POINT: (
        PathBufferMount: array[0..4095] of WCHAR);
      IO_REPARSE_TAG_SYMLINK: (
        Flags: ULONG;
        PathBufferSym: array[0..4095] of WCHAR);
  end;

const
  CShareAny = FILE_SHARE_READ or FILE_SHARE_WRITE or FILE_SHARE_DELETE;
  COpenReparse = FILE_FLAG_OPEN_REPARSE_POINT or FILE_FLAG_BACKUP_SEMANTICS;
  CVolumePrefix = 'Volume';
  CGlobalPrefix = '\\?\';
var
  HFile, Handle: THandle;
  PBuffer: ^TReparseDataBuffer;
  BytesReturned: DWORD;
  guid: TGUID;
begin
  Result := slrError;
  SymLinkRec := Default(TUnicodeSymLinkRec);

  HFile := CreateFileW(PUnicodeChar(FileName), FILE_READ_EA, CShareAny, Nil, OPEN_EXISTING, COpenReparse, 0);
  if HFile <> INVALID_HANDLE_VALUE then
    try
      GetMem(PBuffer, MAXIMUM_REPARSE_DATA_BUFFER_SIZE);
      try
        if DeviceIoControl(HFile, FSCTL_GET_REPARSE_POINT, Nil, 0,
             PBuffer, MAXIMUM_REPARSE_DATA_BUFFER_SIZE, @BytesReturned, Nil) then begin
          case PBuffer^.ReparseTag of
            IO_REPARSE_TAG_MOUNT_POINT: begin
              SymLinkRec.TargetName := WideCharLenToString(
                @PBuffer^.PathBufferMount[4 { skip start '\??\' } +
                  PBuffer^.SubstituteNameOffset div SizeOf(WCHAR)],
                PBuffer^.SubstituteNameLength div SizeOf(WCHAR) - 4);
              if (Length(SymLinkRec.TargetName) = Length(CVolumePrefix) + 2 { brackets } + 32 { guid } + 4 { - } + 1 { \ }) and
                  (Copy(SymLinkRec.TargetName, 1, Length(CVolumePrefix)) = CVolumePrefix) and
                  TryStringToGUID(String(Copy(SymLinkRec.TargetName, Length(CVolumePrefix) + 1, Length(SymLinkRec.TargetName) - Length(CVolumePrefix) - 1)), guid) then
                SymLinkRec.TargetName := CGlobalPrefix + SymLinkRec.TargetName;
            end;
            IO_REPARSE_TAG_SYMLINK: begin
              SymLinkRec.TargetName := WideCharLenToString(
                @PBuffer^.PathBufferSym[PBuffer^.PrintNameOffset div SizeOf(WCHAR)],
                PBuffer^.PrintNameLength div SizeOf(WCHAR));
              if (PBuffer^.Flags and SYMLINK_FLAG_RELATIVE) <> 0 then
                SymLinkRec.TargetName := ExpandFileName(ExtractFilePath(ExcludeTrailingPathDelimiter(FileName)) + SymLinkRec.TargetName);
            end;
          end;

          if SymLinkRec.TargetName <> '' then begin
            { the fields of WIN32_FILE_ATTRIBUTE_DATA match with the first fields of WIN32_FIND_DATA }
            if GetFileAttributesExW(PUnicodeChar(SymLinkRec.TargetName), GetFileExInfoStandard, @SymLinkRec.FindData) then begin
              SymLinkRec.Attr := SymLinkRec.FindData.dwFileAttributes;
              SymLinkRec.Size := QWord(SymLinkRec.FindData.nFileSizeHigh) shl 32 + QWord(SymLinkRec.FindData.nFileSizeLow);
            end else if RaiseErrorOnMissing then
              raise EDirectoryNotFoundException.Create(SysErrorMessage(GetLastOSError))
            else
              SymLinkRec.TargetName := '';
          end else begin
            SetLastError(ERROR_REPARSE_TAG_INVALID);
            Result := slrNoSymLink;
          end;
        end else
          SetLastError(ERROR_REPARSE_TAG_INVALID);
      finally
        FreeMem(PBuffer);
      end;
    finally
      CloseHandle(HFile);
    end;

  if SymLinkRec.TargetName <> '' then
    Result := slrOk
end;


function FileGetSymLinkTarget(const FileName: UnicodeString; out SymLinkRec: TUnicodeSymLinkRec): Boolean;
begin
  Result := FileGetSymLinkTargetInt(FileName, SymLinkRec, False) = slrOk;
end;


function FileOrDirExists(const FileOrDirName: UnicodeString; CheckDir: Boolean; FollowLink: Boolean): Boolean;
const
  CDirAttributes: array[Boolean] of DWORD = (0, FILE_ATTRIBUTE_DIRECTORY);

  function FoundByEnum: Boolean;
  var
    FindData: TWin32FindDataW;
    Handle: THandle;
  begin
    { FindFirstFileEx is faster than FindFirstFile }
    Handle := FindFirstFileExW(PUnicodeChar(FileOrDirName), FindExInfoDefaults , @FindData,
                FindExSearchNameMatch, Nil, 0);
    Result := Handle <> INVALID_HANDLE_VALUE;
    if Result then begin
      System.Internal.WinRtl.FindClose(Handle);
      Result := (FindData.dwFileAttributes and FILE_ATTRIBUTE_DIRECTORY) = CDirAttributes[CheckDir];
    end;
  end;

const
  CNotExistsErrors = [
    ERROR_FILE_NOT_FOUND,
    ERROR_PATH_NOT_FOUND,
    ERROR_INVALID_NAME, // protects from names in the form of masks like '*'
    ERROR_INVALID_DRIVE,
    ERROR_NOT_READY,
    ERROR_INVALID_PARAMETER,
    ERROR_BAD_PATHNAME,
    ERROR_BAD_NETPATH,
    ERROR_BAD_NET_NAME
  ];
var
  Attr : DWord;
  slr : TUnicodeSymLinkRec;
  res : TSymLinkResult;
begin
  Attr := GetFileAttributesW(PUnicodeChar(FileOrDirName));
  if Attr = INVALID_FILE_ATTRIBUTES then
    Result := not (GetLastError in CNotExistsErrors) and FoundByEnum
  else begin
    Result := (Attr and FILE_ATTRIBUTE_DIRECTORY) = CDirAttributes[CheckDir];
    if Result and FollowLink and ((Attr and FILE_ATTRIBUTE_REPARSE_POINT) <> 0) then begin
      res := FileGetSymLinkTargetInt(FileOrDirName, slr, False);
      case res of
        slrOk:
          Result := FileOrDirExists(slr.TargetName, CheckDir, False);
        slrNoSymLink:
          Result := True;
        else
          Result := False;
      end;
    end;
  end;
end;


Function FileExists (Const FileName : UnicodeString; FollowLink : Boolean) : Boolean;
begin
  Result := FileOrDirExists(FileName, False, FollowLink);
end;


Function DirectoryExists (Const Directory : UnicodeString; FollowLink : Boolean) : Boolean;
begin
  Result := FileOrDirExists(Directory, True, FollowLink);
end;

Function FindMatch(var f: TAbstractSearchRec; var Name: UnicodeString) : Longint;
var
  tmpdtime : longint;
begin
  { Find file with correct attribute }
  While (F.FindData.dwFileAttributes and cardinal(F.ExcludeAttr))<>0 do
   begin
     if not FindNextFileW (F.FindHandle,F.FindData) then
      begin
        Result:=GetLastError;
        exit;
      end;
   end;
  { Convert some attributes back }
  WinToDosTime(F.FindData.ftLastWriteTime,tmpdtime);
  F.Time:=tmpdtime;
  f.size:=F.FindData.NFileSizeLow+(qword(maxdword)+1)*F.FindData.NFileSizeHigh;
  f.attr:=F.FindData.dwFileAttributes;
  Name:=F.FindData.cFileName;
  Result:=0;
end;

Procedure InternalFindClose (var Handle: THandle; var FindData: TFindData);
begin
   if Handle <> INVALID_HANDLE_VALUE then
    begin
    System.Internal.WinRtl.FindClose(Handle);
    Handle:=INVALID_HANDLE_VALUE;
    end;
end;

type
  TGetFinalPathNameByHandle = function(aHandle : THandle; Buf : LPWSTR; BufSize : DWord; Flags : DWord) : DWORD;
var
  GetFinalPathNameByHandle:TGetFinalPathNameByHandle=nil;

Const
  VOLUME_NAME_NT = $2;

Function FollowSymlink(const aLink: String): String;
Var
  Attrs: Cardinal;
  aHandle: THandle;
  oFlags: DWord;
  Buf : Array[0..Max_Path] of WideChar;
  Len : Integer;

begin
  Result:='';
  FillChar(Buf,SizeOf(Buf),0);
  if Not FileExists(aLink,False) then
    exit;
  if not CheckWin32Version(6, 0) or not(assigned(GetFinalPathNameByHandle)) then
    exit;
  Attrs:=GetFileAttributesW(PWideChar(aLink));
  if (Attrs=INVALID_FILE_ATTRIBUTES) or ((Attrs and faSymLink)=0) then
    exit;
  oFLags:=0;
  // https://learn.microsoft.com/en-us/windows/win32/api/fileapi/nf-fileapi-createfilea
  if (Attrs and faDirectory)=faDirectory then
    oFlags:=FILE_FLAG_BACKUP_SEMANTICS;
  aHandle:=CreateFileW(PWideChar(aLink),GENERIC_READ,FILE_SHARE_READ,nil,OPEN_EXISTING,oFlags,0);
  if aHandle=INVALID_HANDLE_VALUE then
    exit;
  try
    Len:=GetFinalPathNameByHandle(aHandle,@Buf,MAX_PATH,VOLUME_NAME_NT);
    If Len<=0 then
      exit;
    Result:=StrPas(PWideChar(@Buf));
  finally
    CloseHandle(aHandle);
  end;
end;

Function InternalFindFirst (Const Path : UnicodeString; Attr : Longint; out Rslt : TAbstractSearchRec; var Name : UnicodeString) : Longint;
begin
  Name:=Path;
  Rslt.Attr:=attr;
  Rslt.ExcludeAttr:=(not Attr) and ($1e);
                 { $1e = faHidden or faSysFile or faVolumeID or faDirectory }
  { FindFirstFile is a Win32 Call }
  Rslt.FindHandle:=FindFirstFileExW(PUnicodeChar(Path), FindExInfoDefaults , @Rslt.FindData,
                      FindExSearchNameMatch, Nil, FindFirstAdditionalFlags);

  If Rslt.FindHandle=Invalid_Handle_value then
   begin
     Result:=GetLastError;
     exit;
   end;
  { Find file with correct attribute }
  Result:=FindMatch(Rslt,Name);
  if (Result<>0) then
    InternalFindClose(Rslt.FindHandle,Rslt.FindData);
end;

Function InternalFindNext (Var Rslt : TAbstractSearchRec; var Name: UnicodeString) : Longint;
begin
  if FindNextFileW(Rslt.FindHandle, Rslt.FindData) then
    Result := FindMatch(Rslt, Name)
  else
    Result := GetLastError;
end;

function FileGetDateTimeInfo(const FileName: string;
  out DateTime: TDateTimeInfoRec; FollowLink: Boolean = True): Boolean;
var
  Data: TWin32FindDataW;
  FN: unicodestring;
begin
  Result := False;
  SetLastError(ERROR_SUCCESS);
  FN:=FileName;
  if Not GetFileAttributesExW(PWideChar(FN), GetFileExInfoStandard, @Data) then
    exit;
  if ((Data.dwFileAttributes and faSymlink)=faSymlink) then
    begin
    if FollowLink then
      begin
      FN:=FollowSymlink(FileName);
      if FN='' then
        exit;
      if not GetFileAttributesExW(PWideChar(FN), GetFileExInfoStandard, @Data) then
        exit;
      end;
    end;
  DateTime.Data:=Data;
  Result:=True;
end;



Function FileGetDate (Handle : THandle) : Int64;
Var
  FT : TFileTime;
  tmpdtime : longint;
begin
  If GetFileTime(Handle,nil,nil,@ft) and
     WinToDosTime(FT,tmpdtime) then
    begin
      result:=tmpdtime;
      exit;
    end;
  Result:=-1;
end;

Function FileGetDate (Handle : THandle; out FileDateTime: TDateTime) : Boolean;
Var
  FT : TFileTime;
begin
  Result :=
     GetFileTime(Handle,nil,nil,@ft) and
     FindDataTimeToDateTime(FT, FileDateTime);
end;

Function FileGetDateUTC (Handle : THandle; out FileDateTimeUTC: TDateTime) : Boolean;
Var
  FT : TFileTime;
begin
  Result :=
     GetFileTime(Handle,nil,nil,@ft) and
     FindDataTimeToUTC(FT, FileDateTimeUTC);
end;

Function FileSetDate (Handle : THandle;Age : Int64) : Longint;
Var
  FT: TFileTime;
begin
  Result := 0;
  if DosToWinTime(Age,FT) and
    SetFileTime(Handle, nil, nil, @FT) then
    Exit;
  Result := GetLastError;
end;

Function FileSetDate (Handle : THandle; const FileDateTime: TDateTime) : Longint;
var
  FT: TFiletime;
  LT: TFiletime;
  ST: TSystemTime;
begin
  DateTimeToSystemTime(FileDateTime,ST);
  if SystemTimeToFileTime(ST,LT) and LocalFileTimeToFileTime(LT,FT)
    and SetFileTime(Handle,nil,nil,@FT) then
    Result:=0
  else
    Result:=GetLastError;
end;

Function FileSetDateUTC (Handle : THandle; const FileDateTimeUTC: TDateTime) : Longint;
var
  FT: TFiletime;
  ST: TSystemTime;
begin
  DateTimeToSystemTime(FileDateTimeUTC,ST);
  if SystemTimeToFileTime(ST,FT) and SetFileTime(Handle,nil,nil,@FT) then
    Result:=0
  else
    Result:=GetLastError;
end;

{$IFDEF OS_FILESETDATEBYNAME}
Function FileSetDate (Const FileName : UnicodeString;Age : Int64) : Longint;
Var
  fd : THandle;
begin
  FD := CreateFileW (PWideChar (FileName), GENERIC_READ or GENERIC_WRITE,
                     FILE_SHARE_WRITE, nil, OPEN_EXISTING,
                     FILE_FLAG_BACKUP_SEMANTICS, 0);
  If (Fd<>feInvalidHandle) then
    try
      Result:=FileSetDate(fd,Age);
    finally
      FileClose(fd);
    end
  else
    Result:=GetLastOSError;
end;

Function FileSetDate (Const FileName : UnicodeString;const FileDateTime : TDateTime) : Longint;
Var
  fd : THandle;
begin
  FD := CreateFileW (PWideChar (FileName), GENERIC_READ or GENERIC_WRITE,
                     FILE_SHARE_WRITE, nil, OPEN_EXISTING,
                     FILE_FLAG_BACKUP_SEMANTICS, 0);
  If (Fd<>feInvalidHandle) then
    try
      Result:=FileSetDate(fd,FileDateTime);
    finally
      FileClose(fd);
    end
  else
    Result:=GetLastOSError;
end;

Function FileSetDateUTC (Const FileName : UnicodeString;const FileDateTimeUTC : TDateTime) : Longint;
Var
  fd : THandle;
begin
  FD := CreateFileW (PWideChar (FileName), GENERIC_READ or GENERIC_WRITE,
                     FILE_SHARE_WRITE, nil, OPEN_EXISTING,
                     FILE_FLAG_BACKUP_SEMANTICS, 0);
  If (Fd<>feInvalidHandle) then
    try
      Result:=FileSetDateUTC(fd,FileDateTimeUTC);
    finally
      FileClose(fd);
    end
  else
    Result:=GetLastOSError;
end;
{$ENDIF}

Function FileGetAttr (Const FileName : UnicodeString) : Longint;
begin
  Result:=Longint(GetFileAttributesW(PWideChar(FileName)));
end;


Function FileSetAttr (Const Filename : UnicodeString; Attr: longint) : Longint;
begin
  if SetFileAttributesW(PWideChar(FileName), Attr) then
    Result:=0
  else
    Result := GetLastError;
end;


Function DeleteFile (Const FileName : UnicodeString) : Boolean;
begin
  Result:=System.Internal.WinRtl.DeleteFileW(PWidechar(FileName));
end;


Function RenameFile (Const OldName, NewName : UnicodeString) : Boolean;
begin
  Result := MoveFileW(PWideChar(OldName), PWideChar(NewName));
end;


{****************************************************************************
                              Disk Functions
****************************************************************************}

type
   TGetDiskFreeSpaceEx = function(drive:PAnsiChar;var availableforcaller,total,free):longbool;stdcall;

var
 DiskSpaceExAnsi : TGetDiskFreeSpaceEx;

function diskfree(drive : byte) : int64;
var
  disk : array[1..4] of AnsiChar;
  secs,bytes,
  free,total : dword;
  qwtotal,qwfree,qwcaller : int64;
begin
  if drive=0 then
   begin
     disk[1]:='\';
     disk[2]:=#0;
   end
  else
   begin
     disk[1]:=chr(drive+64);
     disk[2]:=':';
     disk[3]:='\';
     disk[4]:=#0;
   end;
  if assigned(DiskSpaceExAnsi) then
    begin
       if DiskSpaceExAnsi(@disk[1],qwcaller,qwtotal,qwfree) then
         diskfree:=qwfree
       else
         diskfree:=-1;
    end
  else
    begin
       if GetDiskFreeSpace(@disk[1],secs,bytes,free,total) then
         diskfree:=int64(free)*secs*bytes
       else
         diskfree:=-1;
    end;
end;


function disksize(drive : byte) : int64;
var
  disk : array[1..4] of AnsiChar;
  secs,bytes,
  free,total : dword;
  qwtotal,qwfree,qwcaller : int64;
begin
  if drive=0 then
   begin
     disk[1]:='\';
     disk[2]:=#0;
   end
  else
   begin
     disk[1]:=chr(drive+64);
     disk[2]:=':';
     disk[3]:='\';
     disk[4]:=#0;
   end;
  if assigned(DiskSpaceExAnsi) then
    begin
       if DiskSpaceExAnsi(@disk[1],qwcaller,qwtotal,qwfree) then
         disksize:=qwtotal
       else
         disksize:=-1;
    end
  else
    begin
       if GetDiskFreeSpace(@disk[1],secs,bytes,free,total) then
         disksize:=int64(total)*secs*bytes
       else
         disksize:=-1;
    end;
end;


{****************************************************************************
                              Time Functions
****************************************************************************}


Procedure GetLocalTime(var SystemTime: TSystemTime);
begin
  System.Internal.WinRtl.Getlocaltime(SystemTime);
end;

function GetUniversalTime(var SystemTime: TSystemTime): Boolean;
begin
  System.Internal.WinRtl.GetSystemTime(SystemTime);
  Result:=True;
end;

function GetLocalTimeOffset: Integer;

var
  TZInfo: TTimeZoneInformation;

begin
   case GetTimeZoneInformation(TZInfo) of
     TIME_ZONE_ID_UNKNOWN:
       Result := TZInfo.Bias;
     TIME_ZONE_ID_STANDARD:
       Result := TZInfo.Bias + TZInfo.StandardBias;
     TIME_ZONE_ID_DAYLIGHT:
       Result := TZInfo.Bias + TZInfo.DaylightBias;
     else
       Result := 0;
   end;
end;


{ Windows time-zone provider shared with the rule-fixture contract test. }

type
  TGetTimeZoneInformationForYear = function(wYear: USHORT; Info: PDynamicTimeZoneInformation;
    var Rules: TTimeZoneInformation): BOOL; stdcall;
  TGetDynamicTimeZoneInformation = function(var Info: TDynamicTimeZoneInformation): DWORD; stdcall;
  TConvertDynamicLocalTime = function(Info: PDynamicTimeZoneInformation; UTC, Local: PSystemTime): BOOL; stdcall;
var
  ConvertDynamicLocalTime: TConvertDynamicLocalTime = nil;
  GetTimeZoneInformationForYear: TGetTimeZoneInformationForYear = nil;
  GetDynamicTimeZoneInformation: TGetDynamicTimeZoneInformation = nil;

function LocalZoneRules(Year: Word; out Rules: TTimeZoneInformation;
  Info: PDynamicTimeZoneInformation = nil): Boolean;
var
  Dynamic: TDynamicTimeZoneInformation;
begin
  Rules:=Default(TTimeZoneInformation);
  if not Assigned(GetTimeZoneInformationForYear) then
    Exit(False);
  if (Info=nil) and Assigned(GetDynamicTimeZoneInformation) then
    begin
    Dynamic:=Default(TDynamicTimeZoneInformation);
    if GetDynamicTimeZoneInformation(Dynamic)=TIME_ZONE_ID_INVALID then
      Exit(False);
    Info:=@Dynamic;
    end;
  Result:=GetTimeZoneInformationForYear(Year,Info,Rules);
  if Result and Assigned(Info) and Info^.DynamicDaylightTimeDisabled then
    begin
    Rules.StandardDate.Month:=0;
    Rules.DaylightDate.Month:=0;
    end;
end;

function ZoneTransition(Year: Word; const Rule: TSystemTime): TDateTime;
var
  Day, Shift: Integer;
  Y, M, D: Word;
begin
  if Rule.Year<>0 then
    Result:=EncodeDate(Rule.Year,Rule.Month,Rule.Day)
  else
    begin
    Result:=EncodeDate(Year,Rule.Month,1);
    Shift:=(Integer(Rule.wDayOfWeek)-(DayOfWeek(Result)-1)+7) mod 7;
    Day:=1+Shift+7*(Rule.Day-1);
    Result:=Result+Day-1;
    DecodeDate(Result,Y,M,D);
    if M<>Rule.Month then
      Result:=Result-7;
    end;
  Result:=ComposeDateTime(Result,EncodeTime(Rule.Hour,Rule.Minute,Rule.Second,Rule.Millisecond));
end;

function GetLocalTimeZoneInfo(const UTC: TDateTime; out OffsetSeconds: Int64;
  out IsDST: Boolean; out ZoneName: string): Boolean;
var
  Dynamic: TDynamicTimeZoneInformation;
  Universal, Local: TSystemTime;
  UniversalStamp, LocalStamp: TTimeStamp;
  Rules: TTimeZoneInformation;
  Seconds: Int64;
  StartLocal, EndLocal, LocalValue: TDateTime;
begin
  OffsetSeconds:=0;
  IsDST:=False;
  ZoneName:='';
  if not Assigned(ConvertDynamicLocalTime) or not Assigned(GetDynamicTimeZoneInformation) then
    Exit(False);
  Dynamic:=Default(TDynamicTimeZoneInformation);
  if GetDynamicTimeZoneInformation(Dynamic)=TIME_ZONE_ID_INVALID then
    Exit(False);
  DateTimeToSystemTime(UTC,Universal);
  if not ConvertDynamicLocalTime(@Dynamic,@Universal,@Local) then
    Exit(False);
  { Windows applies historical rules before we select the local year's name.
    Inferring that year from a standard bias is wrong around New Year in DST,
    and iterating year/bias can oscillate after a political offset change. }
  if not LocalZoneRules(Local.Year,Rules,@Dynamic) then
    Exit(False);
  UniversalStamp:=DateTimeToTimeStamp(SystemTimeToDateTime(Universal));
  LocalStamp:=DateTimeToTimeStamp(SystemTimeToDateTime(Local));
  Seconds:=Int64(LocalStamp.Date-UniversalStamp.Date)*SecsPerDay+
    (LocalStamp.Time-UniversalStamp.Time) div 1000;
  IsDST:=(Rules.DaylightDate.Month<>0) and (Rules.StandardDate.Month<>0) and
    (Rules.DaylightBias<>Rules.StandardBias) and
    (Seconds=-Int64(Rules.Bias+Rules.DaylightBias)*60);
  if (Rules.DaylightDate.Month<>0) and (Rules.StandardDate.Month<>0) and
     (Rules.DaylightBias=Rules.StandardBias) then
    begin
    { Equal offsets can still have distinct seasonal names. There is no fold
      or gap in this case, so compare the actual local date to both rules. }
    LocalValue:=SystemTimeToDateTime(Local);
    StartLocal:=ZoneTransition(Local.Year,Rules.DaylightDate);
    EndLocal:=ZoneTransition(Local.Year,Rules.StandardDate);
    if StartLocal<EndLocal then
      IsDST:=(LocalValue>=StartLocal) and (LocalValue<EndLocal)
    else
      IsDST:=(LocalValue>=StartLocal) or (LocalValue<EndLocal);
    end;
  if IsDST then
    ZoneName:=string(PWideChar(@Rules.DaylightName))
  else
    ZoneName:=string(PWideChar(@Rules.StandardName));
  OffsetSeconds:=Seconds;
  Result:=True;
end;

function GetLocalTimeOffset(const DateTime: TDateTime; const InputIsUTC: Boolean;
  out Offset: Integer; out IsDST: Boolean): Boolean;
var
  Seconds, Candidate: Int64;
  Name: string;
  Rules: TTimeZoneInformation;
  Year, Month, Day: Word;
begin
  Offset:=0;
  IsDST:=False;
  if InputIsUTC then
    Result:=GetLocalTimeZoneInfo(DateTime,Seconds,IsDST,Name)
  else
    begin
    DecodeDate(DateTime,Year,Month,Day);
    if not LocalZoneRules(Year,Rules) then
      Exit(False);
    { Prefer standard time in a fold. A gap has no round-tripping candidate. }
    Candidate:=-Int64(Rules.Bias+Rules.StandardBias)*60;
    Result:=GetLocalTimeZoneInfo(DateTime-Candidate/SecsPerDay,Seconds,IsDST,Name) and (Seconds=Candidate);
    if not Result and (Rules.DaylightDate.Month<>0) then
      begin
      Candidate:=-Int64(Rules.Bias+Rules.DaylightBias)*60;
      Result:=GetLocalTimeZoneInfo(DateTime-Candidate/SecsPerDay,Seconds,IsDST,Name) and (Seconds=Candidate);
      end;
    end;
  if Result then
    Offset:=-Seconds div 60;
end;


function GetTickCount: LongWord;
begin
  Result := System.Internal.WinRtl.GetTickCount;
end;


type
  TGetTickCount64 = function : QWord; stdcall;

var
  WinGetTickCount64: TGetTickCount64 = Nil;

function GetTickCount64: QWord;
begin
  if Assigned(WinGetTickCount64) then
    Exit(WinGetTickCount64());
    Result := System.Internal.WinRtl.GetTickCount;
end;


{****************************************************************************
                              Misc Functions
****************************************************************************}

procedure sysbeep;
begin
  MessageBeep(0);
end;


{****************************************************************************
                              Locale Functions
****************************************************************************}

function GetLocaleStr(LID, LT: Longint; const Def: string): string;
var
  L: Integer;
  Buf: unicodestring;
begin
  L := GetLocaleInfoW(LID, LT, nil, 0);
  if L > 0 then
    begin
      SetLength(Buf,L-1); // L includes terminating NULL
      if l>1 Then
        L := GetLocaleInfoW(LID, LT, @Buf[1], L);
      result:=buf;
    end
  else
    Result := Def;
end;


function GetLocaleChar(LID, LT: Longint; Def: Char): Char;
var
  Buf: array[0..3] of WideChar; // sdate allows 4 chars.
begin
  { the Unicode value: a separator outside the ANSI code page (a narrow no-break space) came back as '?' }
  if GetLocaleInfoW(LID, LT, @Buf[0], Length(Buf)) > 0 then
    Result := Buf[0]
  else
    Result := Def;
end;

function ConvertEraString(Count ,Year,Month,Day : integer) : string;
  var
    ASystemTime: TSystemTime;
    wbuf: array[0..100] of WideChar;
    ALCID : LCID;
begin
  Result := ''; if (Count<=0) then exit;
  DateTimeToSystemTime(EncodeDate(Year,Month,Day),ASystemTime);

  ALCID := GetThreadLocale;
//  ALCID := SysLocale.DefaultLCID;
  if GetDateFormatW(ALCID , DATE_USE_ALT_CALENDAR
      , @ASystemTime, PWChar('gg')
      , @wbuf, SizeOf(wbuf)) > 0 then
  begin
    if Count = 1 then
      wbuf[1] := #0;
    Result := string(WideString(wbuf));
  end;
end;

function ConvertEraYearString(Count ,Year,Month,Day : integer) : string;
  var
    ALCID : LCID;
    ASystemTime : TSystemTime;
    AFormatText : string;
    buf : array[0..100] of AnsiChar;
begin
  Result := '';
  DateTimeToSystemTime(EncodeDate(Year,Month,Day),ASystemTime);

  if Count <= 2 then
    AFormatText := 'yy'
  else
    AFormatText := 'yyyy';

  ALCID := GetThreadLocale;
//  ALCID := SysLocale.DefaultLCID;

  if GetDateFormatA(ALCID, DATE_USE_ALT_CALENDAR
      , @ASystemTime, PAnsiChar(AFormatText)
      , @buf, SizeOf(buf)) > 0 then
  begin
    Result := buf;
    if (Count = 1) and (Result[1] = '0') then
      Result := Copy(Result, 2, Length(Result)-1);
  end;
end;


Function GetLocaleInt(LID,TP,Def: LongInt): LongInt;
Var
  S: String;
  C: Integer;
Begin
  S:=GetLocaleStr(LID,TP,'0');
  Val(S,Result,C);
  If C<>0 Then
    Result:=Def;
End;

function EnumEraNames(Names: PAnsiChar): WINBOOL; stdcall;
var
  i : integer;
begin
  Result := False;
  for i := Low(EraNames) to High(EraNames) do
   if (EraNames[i] = '') then
   begin
     EraNames[i] := Names;
     Result := True;
     break;
   end;
end;

function EnumEraYearOffsets(YearOffsets: PAnsiChar): WINBOOL; stdcall;
var
  i : integer;
begin
  Result := False;
  for i := Low(EraYearOffsets) to High(EraYearOffsets) do
   if (EraYearOffsets[i] = -1) then
   begin
     EraYearOffsets[i] := StrToIntDef(YearOffsets, 0);
     Result := True;
     break;
   end;
end;

procedure GetEraNamesAndYearOffsets;
  var
    ACALID : CALID;
    ALCID : LCID;
    buf : array[0..10] of AnsiChar;
    i : integer;
begin
  for i:= 1 to MaxEraCount do
   begin
     EraNames[i] := '';  EraYearOffsets[i] := -1;
   end;
  ALCID := GetThreadLocale;
  if GetLocaleInfoA(ALCID , LOCALE_IOPTIONALCALENDAR, buf, sizeof(buf)) <= 0 then exit;
  ACALID := StrToIntDef(buf,1);

  if ACALID in [3..5] then
  begin
    EnumCalendarInfoA(@EnumEraNames, ALCID, ACALID , CAL_SERASTRING);
    EnumCalendarInfoA(@EnumEraYearOffsets, ALCID, ACALID, CAL_IYEAROFFSETRANGE);
  end;
(*
1 CAL_GREGORIAN Gregorian (localized)
2 CAL_GREGORIAN_US Gregorian (English strings always)
3 CAL_JAPAN Japanese Emperor Era
4 CAL_TAIWAN Taiwan Calendar
5 CAL_KOREA Korean Tangun Era
6 CAL_HIJRI Hijri (Arabic Lunar)
7 CAL_THAI Thai
8 CAL_HEBREW Hebrew (Lunar)
9 CAL_GREGORIAN_ME_FRENCH Gregorian Middle East French
10 CAL_GREGORIAN_ARABIC Gregorian Arabic
11 CAL_GREGORIAN_XLIT_ENGLISH Gregorian transliterated English
12 CAL_GREGORIAN_XLIT_FRENCH Gregorian transliterated French
23 CAL_UMALQURA Windows Vista or later: Um Al Qura (Arabic lunar) calendar
*)
end;

procedure GetLocaleFormatSettings(LCID: Integer; var FormatSettings: TFormatSettings);
  function FixSeparator(const Format: string; const FromSeparator, ToSeparator: AnsiChar): string;
  var
    R: PAnsiChar;
  begin
    if (Format='') or (FromSeparator=ToSeparator) then
      Exit(Format);
    Result := Copy(Format, 1);
    R := PAnsiChar(Result);
    while R^<>#0 do
      begin
      if R^=FromSeparator then
        R^:=ToSeparator;
      Inc(R);
      end;
  end;
var
  HF  : Shortstring;
  LID : System.Internal.WinRtl.LCID;
  I,Day : longint;
begin
  LID := LCID;
  with FormatSettings do
    begin
  { Date stuff }
      for I := 1 to 12 do
        begin
        ShortMonthNames[I]:=GetLocaleStr(LID,LOCALE_SABBREVMONTHNAME1+I-1,ShortMonthNames[i]);
        LongMonthNames[I]:=GetLocaleStr(LID,LOCALE_SMONTHNAME1+I-1,LongMonthNames[i]);
        end;
      for I := 1 to 7 do
        begin
        Day := (I + 5) mod 7;
        ShortDayNames[I]:=GetLocaleStr(LID,LOCALE_SABBREVDAYNAME1+Day,ShortDayNames[i]);
        LongDayNames[I]:=GetLocaleStr(LID,LOCALE_SDAYNAME1+Day,LongDayNames[i]);
        end;
      DateSeparator := GetLocaleChar(LID, LOCALE_SDATE, '/');
      ShortDateFormat := FixSeparator(GetLocaleStr(LID, LOCALE_SSHORTDATE, 'm/d/yy'), DateSeparator, '/');
      LongDateFormat := FixSeparator(GetLocaleStr(LID, LOCALE_SLONGDATE, 'mmmm d, yyyy'), DateSeparator, '/');
      { Time stuff }
      TimeSeparator := GetLocaleChar(LID, LOCALE_STIME, ':');
      TimeAMString := GetLocaleStr(LID, LOCALE_S1159, 'AM');
      TimePMString := GetLocaleStr(LID, LOCALE_S2359, 'PM');
      if StrToIntDef(GetLocaleStr(LID, LOCALE_ITLZERO, '0'), 0) = 0 then
        HF:='h'
      else
        HF:='hh';
      ShortTimeFormat := HF+':nn';
      LongTimeFormat := HF + ':nn:ss';
      { 12-hour clock: AMPM where the locale puts its marker (LOCALE_ITIMEMARKPOSN, 1 before the time:
        Korean "오후 2:05:00"), as Delphi; always after made Korean times read "2:05:00 오후" }
      if GetLocaleInt(LID, LOCALE_ITIME, 1) = 0 then
      begin
        if GetLocaleInt(LID, $1005 { LOCALE_ITIMEMARKPOSN }, 0) = 1 then
        begin
          LongTimeFormat := 'AMPM ' + LongTimeFormat;
          ShortTimeFormat := 'AMPM ' + ShortTimeFormat;
        end
        else
        begin
          LongTimeFormat := LongTimeFormat + ' AMPM';
          ShortTimeFormat := ShortTimeFormat + ' AMPM';
        end;
      end;

      { Currency stuff }
      CurrencyString:=GetLocaleStr(LID, LOCALE_SCURRENCY, '');
      CurrencyFormat:=StrToIntDef(GetLocaleStr(LID, LOCALE_ICURRENCY, '0'), 0);
      NegCurrFormat:=StrToIntDef(GetLocaleStr(LID, LOCALE_INEGCURR, '0'), 0);
      { Number stuff }
      ThousandSeparator:=GetLocaleChar(LID, LOCALE_STHOUSAND, ',');
      DecimalSeparator:=GetLocaleChar(LID, LOCALE_SDECIMAL, '.');
      CurrencyDecimals:=StrToIntDef(GetLocaleStr(LID, LOCALE_ICURRDIGITS, '0'), 0);
      ListSeparator := GetLocaleChar(LID, LOCALE_SLIST, ',');
    end;
end;

procedure GetFormatSettings;
begin
  GetlocaleFormatSettings(GetThreadLocale, DefaultFormatSettings);
end;

Procedure InitLeadBytes;

var
  I,B,C,E: Byte;
  Info: TCPInfo;

begin
  GetCPInfo(CP_ACP,Info);
  I:=0;
  With Info do
    begin
    B:=LeadByte[i];
    E:=LeadByte[i+1];
    while (I<MAX_LEADBYTES) and (B<>0) and (E<>0) do
      begin
      for C:=B to E do
        Include(LeadBytes,AnsiChar(C));
      Inc(I,2);
      if (I<MAX_LEADBYTES) then
        begin
        B:=LeadByte[i];
        E:=LeadByte[i+1];
        end;
      end;
    end;
end;


Procedure InitInternational;
var
  { A call to GetSystemMetrics changes the value of the 8087 Control Word on
    Pentium4 with WinXP SP2 }
  old8087CW: word;
  DefaultCustomLocaleID : LCID;   // typedef DWORD LCID;
  DefaultCustomLanguageID : Word; // typedef WORD LANGID;
begin
  /// workaround for Windows 7 bug, see bug report #18574
  SetThreadLocale(GetUserDefaultLCID);
  InitInternationalGeneric;
  old8087CW:=Get8087CW;
  SysLocale.MBCS:=GetSystemMetrics(SM_DBCSENABLED)<>0;
  SysLocale.RightToLeft:=GetSystemMetrics(SM_MIDEASTENABLED)<>0;
  SysLocale.DefaultLCID := $0409;
  SysLocale.PriLangID := LANG_ENGLISH;
  SysLocale.SubLangID := SUBLANG_ENGLISH_US;
  // probably needs update with getthreadlocale. post 2.0.2

  DefaultCustomLocaleID := GetThreadLocale;
  if DefaultCustomLocaleID <> 0 then
    begin
      { Locale Identifiers
        +-------------+---------+-------------------------+
        |   Reserved  | Sort ID |      Language ID        |
        +-------------+---------+-------------------------+
        31         20 19      16 15                       0   bit }
      DefaultCustomLanguageID := DefaultCustomLocaleID and $FFFF; // 2^16
      if DefaultCustomLanguageID <> 0 then
        begin
          SysLocale.DefaultLCID := DefaultCustomLocaleID;
          { Language Identifiers
            +-------------------------+-------------------------+
            |     SubLanguage ID      |   Primary Language ID   |
            +-------------------------+-------------------------+
            15                      10  9                         0   bit  }
          SysLocale.PriLangID := DefaultCustomLanguageID and $3ff; // 2^10
          SysLocale.SubLangID := DefaultCustomLanguageID shr 10;
        end;
     end;

  Set8087CW(old8087CW);
  GetFormatSettings;
  if SysLocale.FarEast then GetEraNamesAndYearOffsets;
end;


{****************************************************************************
                           Target Dependent
****************************************************************************}

function SysErrorMessage(ErrorCode: Integer): String;
var
  MsgBuffer: PWideChar;
  Msg: UnicodeString;
  len: longint;
begin
  len := FormatMessageW(FORMAT_MESSAGE_FROM_SYSTEM or
                        FORMAT_MESSAGE_IGNORE_INSERTS or
                        FORMAT_MESSAGE_ALLOCATE_BUFFER,
                        nil,
                        ErrorCode,
                        MakeLangId(LANG_NEUTRAL, SUBLANG_DEFAULT),
                        PWideChar(@MsgBuffer),
                        0,
                        nil);
  // Remove trailing #13#10
  if (len > 1) and (MsgBuffer[len - 2] = #13) and (MsgBuffer[len - 1] = #10) then
    Dec(len, 2);
  SetString(Msg, PUnicodeChar(MsgBuffer), len);
  LocalFree(HLOCAL(MsgBuffer));
  Result := Msg;
end;

{****************************************************************************
                              Initialization code
****************************************************************************}

{$push}
{ GetEnvironmentStrings cannot be checked by CheckPointer function }
{$checkpointer off}

Function GetEnvironmentVariable(Const EnvVar : AnsiString) : AnsiString;

var
   oemenvvar, oemstr : RawByteString;
   i, hplen : longint;
   hp,p : PAnsiChar;
begin
   oemenvvar:=uppercase(envvar);
   SetCodePage(oemenvvar,CP_OEMCP);
   Result:='';
   p:=GetEnvironmentStringsA;
   hp:=p;
   while hp^<>#0 do
     begin
        oemstr:=hp;
        { cache length, may change after uppercasing depending on code page }
        hplen:=length(oemstr);
        { all environment variables are encoded in the oem code page }
        SetCodePage(oemstr,CP_OEMCP,false);
        i:=pos('=',oemstr);
        if uppercase(copy(oemstr,1,i-1))=oemenvvar then
          begin
             Result:=copy(oemstr,i+1,length(oemstr)-i);
             break;
          end;
        { next string entry}
        hp:=hp+hplen+1;
     end;
   FreeEnvironmentStringsA(p);
end;

Function GetEnvironmentVariable(Const EnvVar : UnicodeString) : UnicodeString;

var
   s, upperenv : Unicodestring;
   i : longint;
   hp,p : pwidechar;
begin
   Result:='';
   p:=GetEnvironmentStringsW;
   hp:=p;
   upperenv:=uppercase(envvar);
   while hp^<>#0 do
     begin
        s:=hp;
        i:=pos('=',s);
        if uppercase(copy(s,1,i-1))=upperenv then
          begin
             Result:=copy(s,i+1,length(s)-i);
             break;
          end;
        { next string entry}
        hp:=hp+strlen(hp)+1;
     end;
   FreeEnvironmentStringsW(p);
end;

Function GetEnvironmentVariableCount : Integer;

var
  hp,p : PAnsiChar;
begin
  Result:=0;
  p:=GetEnvironmentStringsA;
  hp:=p;
  If (Hp<>Nil) then
    while hp^<>#0 do
      begin
      Inc(Result);
      hp:=hp+strlen(hp)+1;
      end;
  FreeEnvironmentStringsA(p);
end;

Function GetEnvironmentString(Index : Integer) : RTLString;

var
{$if SIZEOF(CHAR)=2}
  hp,p : PWideChar;
{$else}
  hp,p : PAnsiChar;
{$endif}
begin
  Result:='';
{$if SIZEOF(CHAR)=2}
  p:=GetEnvironmentStringsW;
{$else}
  p:=GetEnvironmentStringsA;
{$endif}
  hp:=p;
  If (Hp<>Nil) then
    begin
      while (hp^<>#0) and (Index>1) do
        begin
          Dec(Index);
          hp:=hp+strlen(hp)+1;
        end;
    If (hp^<>#0) then
      begin
{$if SIZEOF(CHAR)=2}
        Result:=hp;
{$else}
        Result:=hp;
        SetCodePage(RawByteString(Result),CP_OEMCP,false);
{$endif}
      end;
    end;
{$if SIZEOF(CHAR)=2}
  FreeEnvironmentStringsW(p);
{$else}
  FreeEnvironmentStringsA(p);
{$endif}
end;

{$pop}

function ExecuteProcess(Const Path: RawByteString; Const ComLine: RawByteString;Flags:TExecuteFlags=[]):integer;
begin
  result:=ExecuteProcess(Unicodestring(Path),UnicodeString(ComLine),Flags);
end;


function ExecuteProcess(Const Path: UnicodeString; Const ComLine: UnicodeString;Flags:TExecuteFlags=[]):integer;
// win specific  function
var
  SI: TStartupInfoW;
  PI: TProcessInformation;
  Proc : THandle;
  l    : DWord;
  CommandLine : unicodestring;
  e : EOSError;
  ExecInherits : longbool;
begin
  FillChar(SI, SizeOf(SI), 0);
  SI.cb:=SizeOf(SI);
  SI.wShowWindow:=1;
  { always surround the name of the application by quotes
    so that long filenames will always be accepted. But don't
    do it if there are already double quotes, since Win32 does not
    like double quotes which are duplicated!
  }
  if pos('"',path)=0 then
    CommandLine:='"'+path+'"'
  else
    CommandLine:=path;
  if ComLine <> '' then
    CommandLine:=Commandline+' '+ComLine+#0
  else
    CommandLine := CommandLine + #0;

  ExecInherits:=ExecInheritsHandles in Flags;

  if not CreateProcessW(nil, pwidechar(CommandLine),
    Nil, Nil, ExecInherits,$20, Nil, Nil, SI, PI) then
    begin
      e:=EOSError.CreateFmt(SExecuteProcessFailed,[CommandLine,GetLastError]);
      e.ErrorCode:=GetLastError;
      raise e;
    end;
  Proc:=PI.hProcess;
  if WaitForSingleObject(Proc, dword($ffffffff)) <> $ffffffff then
    begin
      GetExitCodeProcess(Proc,l);
      CloseHandle(Proc);
      CloseHandle(PI.hThread);
      result:=l;
    end
  else
    begin
      e:=EOSError.CreateFmt(SExecuteProcessFailed,[CommandLine,GetLastError]);
      e.ErrorCode:=GetLastError;
      CloseHandle(Proc);
      CloseHandle(PI.hThread);
      raise e;
    end;
end;


function ExecuteProcess(Const Path: RawByteString; Const ComLine: Array of RawByteString;Flags:TExecuteFlags=[]):integer;

var
  CommandLine: UnicodeString;
  I: integer;

begin
  Commandline := '';
  for I := 0 to High (ComLine) do
   if Pos (' ', ComLine [I]) <> 0 then
    CommandLine := CommandLine + ' ' + '"' + ComLine [I] + '"'
   else
    CommandLine := CommandLine + ' ' + Comline [I];
  ExecuteProcess := ExecuteProcess (UnicodeString(Path), CommandLine,Flags);
end;

function ExecuteProcess(Const Path: UnicodeString; Const ComLine: Array of UnicodeString;Flags:TExecuteFlags=[]):integer;

var
  CommandLine: UnicodeString;
  I: integer;

begin
  Commandline := '';
  for I := 0 to High (ComLine) do
   if Pos (' ', ComLine [I]) <> 0 then
    CommandLine := CommandLine + ' ' + '"' + ComLine [I] + '"'
   else
    CommandLine := CommandLine + ' ' + Comline [I];
  ExecuteProcess := ExecuteProcess (Path,CommandLine,Flags);
end;

Procedure Sleep(Milliseconds : Cardinal);

begin
  System.Internal.WinRtl.Sleep(MilliSeconds)
end;

Function GetLastOSError : Integer;

begin
  Result:=GetLastError;
end;

{****************************************************************************
                              Initialization code
****************************************************************************}

var
   kernel32dll : THandle;

Procedure LoadVersionInfo;
// and getfreespaceex
Var
   versioninfo : TOSVERSIONINFO;
begin
  DiskSpaceExAnsi:=nil;
  versioninfo:=Default(TOSVERSIONINFO);
  versioninfo.dwOSVersionInfoSize:=sizeof(versioninfo);
  if GetVersionEx(versioninfo) then
    begin
    Win32Platform:=versionInfo.dwPlatformId;
    Win32MajorVersion:=versionInfo.dwMajorVersion;
    Win32MinorVersion:=versionInfo.dwMinorVersion;
    Win32BuildNumber:=versionInfo.dwBuildNumber;
    Win32CSDVersion:=ShortString({$ifdef UNICODE}UnicodeString(PWideChar{$else}AnsiString(PAnsiChar{$endif}(@versioninfo.szCSDVersion)));
    end;
  kernel32dll:=GetModuleHandle('kernel32');
  if kernel32dll<>0 then
    DiskSpaceExAnsi:=TGetDiskFreeSpaceEx(GetProcAddress(kernel32dll,'GetDiskFreeSpaceExA'));
  if Win32MajorVersion<6 then
     FindExInfoDefaults := FindExInfoStandard; // also searches SFNs. XP only.
  if (Win32MajorVersion>6) or ((Win32MajorVersion=6) and (Win32MinorVersion>=1)) then
    FindFirstAdditionalFlags := FIND_FIRST_EX_LARGE_FETCH; // win7 and 2008R2+
  // GetTimeZoneInformationForYear is supported only on Vista and newer
  if kernel32dll<>0 then
    begin
    GetTimeZoneInformationForYear:=TGetTimeZoneInformationForYear(GetProcAddress(kernel32dll,'GetTimeZoneInformationForYear'));
    GetDynamicTimeZoneInformation:=TGetDynamicTimeZoneInformation(GetProcAddress(kernel32dll,'GetDynamicTimeZoneInformation'));
    ConvertDynamicLocalTime:=TConvertDynamicLocalTime(GetProcAddress(kernel32dll,'SystemTimeToTzSpecificLocalTimeEx'));
    WinGetTickCount64:=TGetTickCount64(GetProcAddress(kernel32dll,'GetTickCount64'));
    end;
  if (kernel32dll<>0) then
    GetFinalPathNameByHandle:=TGetFinalPathNameByHandle(GetProcAddress(kernel32dll,'GetFinalPathNameByHandleW'));
end;

Function GetAppConfigDir(Global : Boolean) : String;
begin
  If Global then
    Result:=GetWindowsSpecialDir(CSIDL_COMMON_APPDATA)
  else
    Result:=GetWindowsSpecialDir(CSIDL_LOCAL_APPDATA);
  If (Result<>'') then
    begin
      if VendorName<>'' then
        Result:=IncludeTrailingPathDelimiter(Result+VendorName);
      Result:=IncludeTrailingPathDelimiter(Result+ApplicationName);
    end
  else
    Result:=IncludeTrailingPathDelimiter(DGetAppConfigDir(Global));
end;

Function GetAppConfigFile(Global : Boolean; SubDir : Boolean) : String;

begin
  result:=DGetAppConfigFile(Global,SubDir);
end;

Function GetUserDir : String;

begin
  Result:=GetWindowsSpecialDir(CSIDL_PROFILE);
end;

Procedure InitSysConfigDir;

begin
  SetLength(SysConfigDir, MAX_PATH);
{$if SIZEOF(CHAR)=2}
  SetLength(SysConfigDir, GetWindowsDirectoryW(PWideChar(SysConfigDir), MAX_PATH));
{$else}
  SetLength(SysConfigDir, GetWindowsDirectoryA(PAnsiChar(SysConfigDir), MAX_PATH));
{$endif}
end;

{****************************************************************************
                    Target Dependent WideString stuff
****************************************************************************}

{ This is the case of Win9x. Limited to current locale of course, but it's better
  than not working at all. }
function DoCompareStringA(P1, P2: PWideChar; L1, L2: PtrUInt; Flags: DWORD): PtrInt;
  var
    a1, a2: AnsiString;
  begin
    if L1>0 then
      widestringmanager.Wide2AnsiMoveProc(P1,a1,DefaultSystemCodePage,L1);
    if L2>0 then
      widestringmanager.Wide2AnsiMoveProc(P2,a2,DefaultSystemCodePage,L2);
    SetLastError(0);
    Result:=CompareStringA(LOCALE_USER_DEFAULT,Flags,PAnsiChar(a1),
      length(a1),PAnsiChar(a2),length(a2))-2;
  end;

function DoCompareStringW(P1, P2: PWideChar; L1, L2: PtrUInt; Flags: DWORD): PtrInt;
  begin
    if (P1=P2) and (L1=L2) then
      Exit(0);
    Result:=CompareStringW(LOCALE_USER_DEFAULT,Flags,P1,L1,P2,L2);
    if Result=0 then
      RaiseLastOSError;
    Dec(Result,2);
  end;

const
  WinAPICompareFlags : array [TCompareOption] of LongWord
    = (LINGUISTIC_IGNORECASE,  LINGUISTIC_IGNOREDIACRITIC, NORM_IGNORECASE,
       NORM_IGNOREKANATYPE, NORM_IGNORENONSPACE, NORM_IGNORESYMBOLS, NORM_IGNOREWIDTH,
       NORM_LINGUISTIC_CASING, SORT_DIGITSASNUMBERS, SORT_STRINGSORT);

function Win32CompareWideString(const s1, s2 : WideString; Options : TCompareOptions) : PtrInt;

Var
  O : LongWord;
  CO : TCompareOption;

begin
  if Options=[] then
    O:=0
  else if Options=[coIgnoreCase] then
    O:=NORM_IGNORECASE
  else
    begin
    O:=0;
    for CO in TCompareOption do
      if CO in Options then
        O:=O or WinAPICompareFlags[CO];
    end;
  Result:=DoCompareStringW(PWideChar(s1), PWideChar(s2), Length(s1), Length(s2), O);
end;


function Win32CompareTextWideString(const s1, s2 : WideString) : PtrInt;
  begin
    Result:=DoCompareStringW(PWideChar(s1), PWideChar(s2), Length(s1), Length(s2), NORM_IGNORECASE);
  end;


function Win32AnsiUpperCase(const s: AnsiString): AnsiString;
  begin
    if length(s)>0 then
      begin
        result:=s;
        UniqueString(result);
        CharUpperBuffA(PAnsiChar(result),length(result));
      end
    else
      result:='';
  end;


function Win32AnsiLowerCase(const s: AnsiString): AnsiString;
  begin
    if length(s)>0 then
      begin
        result:=s;
        UniqueString(result);
        CharLowerBuffA(PAnsiChar(result),length(result));
      end
    else
      result:='';
  end;


function Win32AnsiCompareStr(const S1, S2: AnsiString): PtrInt;
  begin
    result:=CompareStringA(LOCALE_USER_DEFAULT,0,PAnsiChar(s1),length(s1),
      PAnsiChar(s2),length(s2))-2;
  end;


function Win32AnsiCompareText(const S1, S2: AnsiString): PtrInt;
  begin
    result:=CompareStringA(LOCALE_USER_DEFAULT,NORM_IGNORECASE,PAnsiChar(s1),length(s1),
      PAnsiChar(s2),length(s2))-2;
  end;


function Win32AnsiStrComp(S1, S2: PAnsiChar): PtrInt;
  begin
    result:=CompareStringA(LOCALE_USER_DEFAULT,0,s1,-1,s2,-1)-2;
  end;


function Win32AnsiStrIComp(S1, S2: PAnsiChar): PtrInt;
  begin
    result:=CompareStringA(LOCALE_USER_DEFAULT,NORM_IGNORECASE,s1,-1,s2,-1)-2;
  end;


function Win32AnsiStrLComp(S1, S2: PAnsiChar; MaxLen: PtrUInt): PtrInt;
  begin
    result:=CompareStringA(LOCALE_USER_DEFAULT,0,s1,maxlen,s2,maxlen)-2;
  end;


function Win32AnsiStrLIComp(S1, S2: PAnsiChar; MaxLen: PtrUInt): PtrInt;
  begin
    result:=CompareStringA(LOCALE_USER_DEFAULT,NORM_IGNORECASE,s1,maxlen,s2,maxlen)-2;
  end;


function Win32AnsiStrLower(Str: PAnsiChar): PAnsiChar;
  begin
    CharLowerA(str);
    result:=str;
  end;


function Win32AnsiStrUpper(Str: PAnsiChar): PAnsiChar;
  begin
    CharUpperA(str);
    result:=str;
  end;

function Win32CompareUnicodeString(const s1, s2 : UnicodeString; Options : TCompareOptions) : PtrInt;

Var
  O : LongWord;
  CO : TCompareOption;

begin
  if Options=[] then
    O:=0
  else if Options=[coIgnoreCase] then
    O:=NORM_IGNORECASE
  else
    begin
    O:=0;
    for CO in TCompareOption do
      if CO in Options then
        O:=O or WinAPICompareFlags[CO];
    end;
  Result:=DoCompareStringW(PWideChar(s1), PWideChar(s2), Length(s1), Length(s2), O);
end;


function Win32CompareUnicodeBufferToString(Buffer: PUnicodeChar;
  BufferLength: SizeInt; const S: UnicodeString;
  Options: TCompareOptions): PtrInt;
var
  O: LongWord;
  CO: TCompareOption;
begin
  if Options=[] then
    O:=0
  else if Options=[coIgnoreCase] then
    O:=NORM_IGNORECASE
  else
    begin
    O:=0;
    for CO in TCompareOption do
      if CO in Options then
        O:=O or WinAPICompareFlags[CO];
    end;
  Result:=DoCompareStringW(Buffer,PWideChar(S),BufferLength,Length(S),O);
end;


function Win32CompareTextUnicodeString(const s1, s2 : UnicodeString) : PtrInt;
  begin
    Result:=DoCompareStringW(PWideChar(s1), PWideChar(s2), Length(s1), Length(s2), NORM_IGNORECASE);
  end;


{ there is a similar procedure in the system unit which inits the fields which
  are relevant already for the system unit }
procedure InitWin32Widestrings;
  begin
    { return value: number of code points in the string. Whenever an invalid
      code point is encountered, all characters part of this invalid code point
      are considered to form one "character" and the next character is
      considered to be the start of a new (possibly also invalid) code point }
//!!!    CharLengthPCharProc : function(const Str: PAnsiChar): PtrInt;
    { return value:
      -1 if incomplete or invalid code point
      0 if NULL character,
      > 0 if that's the length in bytes of the code point }
//!!!!    CodePointLengthProc : function(const Str: PAnsiChar; MaxLookAead: PtrInt): Ptrint;
    widestringmanager.CompareWideStringProc:=@Win32CompareWideString;
    widestringmanager.UpperAnsiStringProc:=@Win32AnsiUpperCase;
    widestringmanager.LowerAnsiStringProc:=@Win32AnsiLowerCase;
    widestringmanager.CompareStrAnsiStringProc:=@Win32AnsiCompareStr;
    widestringmanager.CompareTextAnsiStringProc:=@Win32AnsiCompareText;
    widestringmanager.StrCompAnsiStringProc:=@Win32AnsiStrComp;
    widestringmanager.StrICompAnsiStringProc:=@Win32AnsiStrIComp;
    widestringmanager.StrLCompAnsiStringProc:=@Win32AnsiStrLComp;
    widestringmanager.StrLICompAnsiStringProc:=@Win32AnsiStrLIComp;
    widestringmanager.StrLowerAnsiStringProc:=@Win32AnsiStrLower;
    widestringmanager.StrUpperAnsiStringProc:=@Win32AnsiStrUpper;
    widestringmanager.CompareUnicodeStringProc:=@Win32CompareUnicodeString;
    widestringmanager.CompareUnicodeBufferToStringProc:=
      @Win32CompareUnicodeBufferToString;
  end;

{ Platform-specific exception support }

{ a delayed import that failed (delayed.inc, and Visual C++'s the same way): what could not be found; nil another exception }
function DelayLoadException(const rec: TExceptionRecord): Exception;
const
  { $C06D0000 with ERROR_MOD_NOT_FOUND, ERROR_PROC_NOT_FOUND }
  DelayedLibrary = $C06D007E;
  DelayedFunction = $C06D007F;
type
  { DelayLoadInfo, as delayedh.inc and Visual C++'s delayimp.h have it }
  PDelayedInfo = ^TDelayedInfo;
  TDelayedInfo = record
    Size: LongWord;
    Descriptor, Target: Pointer;
    Dll: PAnsiChar;
    ByName: LongBool;
    { the function's name, or its number }
    Name: PAnsiChar;
    Module: THandle;
    Address: Pointer;
    LastError: LongWord;
  end;
var
  Info: PDelayedInfo;
  Name: string;
begin
  Result := nil;
  if (Cardinal(rec.ExceptionCode) <> DelayedLibrary) and (Cardinal(rec.ExceptionCode) <> DelayedFunction) then
    Exit;
  if rec.NumberParameters < 1 then
    Exit;
  Info := PDelayedInfo(rec.ExceptionInformation[0]);
  if not Assigned(Info) or not Assigned(Info^.Dll) then
    Exit;
  if Info^.ByName then
    Name := string(Info^.Name)
  else
    Name := '#' + IntToStr(PtrUInt(Info^.Name) and $FFFF);
  if Cardinal(rec.ExceptionCode) = DelayedLibrary then
    Exit(EExternalException.CreateResFmt(@SDelayLoadLibrary, [string(Info^.Dll), Name, SysErrorMessage(Info^.LastError)]));
  Result := EExternalException.CreateResFmt(@SDelayLoadFunction, [Name, string(Info^.Dll)]);
end;

function WinExceptionObject(code: Longint; const rec: TExceptionRecord): Exception;
var
  entry: PExceptMapEntry;
begin
  entry := FindExceptMapEntry(code);
  if assigned(entry) then
    result:=entry^.cls.CreateRes(entry^.msg)
  else
    result:=DelayLoadException(rec);
  if not assigned(result) then
    result:=EExternalException.CreateResFmt(@SExternalException,[rec.ExceptionCode]);

  if result is EExternal then
    EExternal(result).FExceptionRecord:=rec;
end;

function WinExceptionClass(code: longint): ExceptClass;
var
  entry: PExceptMapEntry;
begin
  entry := FindExceptMapEntry(code);
  if assigned(entry) then
    result:=entry^.cls
  else
    result:=EExternalException;
end;


Initialization
  InitWin32Widestrings;
  InitExceptions;       { Initialize exceptions. OS independent }
{ Keeps exe size down for systems that do not use SEH }
  ExceptObjProc:=@WinExceptionObject;
  ExceptClsProc:=@WinExceptionClass;
  InitLeadBytes;
  InitInternational;    { Initialize internationalization settings }
  LoadVersionInfo;
  InitSysConfigDir;
  OnBeep:=@SysBeep;
Finalization
  FreeTerminateProcs;
  DoneExceptions;
  if Assigned(ExitLastProc) then
    ExitLastProc();
{$ELSE}
{$I System.SysUtils.Linux.inc}
{$ENDIF}

end.
