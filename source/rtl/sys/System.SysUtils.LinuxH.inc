{ System.SysUtils, interface: the target's defines on Linux (System.SysUtils.pas has Windows' own). }

uses
  { TSystemTime, the same record as on Windows (the units above the platform take it) }
  System.Internal.SharedTypes;

{$DEFINE HAS_SLEEP}
{$DEFINE HAS_OSERROR}
{$DEFINE HAS_OSCONFIG}
{$DEFINE HAS_OSUSERDIR}
{$DEFINE HAS_CREATEGUID}
{$DEFINE HAS_TEMPDIR}
{$DEFINE HAS_LOCALTIMEZONEOFFSET}
{$DEFINE HAS_GETTICKCOUNT64}
{$DEFINE HAS_FILEDATETIME}
{$DEFINE HAS_FILEGETDATETIMEINFO}
{$DEFINE OS_FILESETDATEBYNAME}
{$DEFINE HAS_INVALIDHANDLE}
{ this target has a FileFlush of its own }
{$DEFINE SYSUTILS_HAS_FILEFLUSH_IMPL}
{ file names and environment variables are single byte (UTF-8) }
{$define SYSUTILS_HAS_ANSISTR_FILEUTIL_IMPL}
{$define SYSUTILS_HAS_ANSISTR_ENVVAR_IMPL}
{ the UnicodeString ExecuteProcess are the common ones over the single byte }
{$define executeprocuni}

const
  INVALID_HANDLE_VALUE = -1;
  { SafeLoadLibrary's parameter; Linux shows no error box, so it has no effect }
  SEM_NOOPENFILEERRORBOX = $8000;
