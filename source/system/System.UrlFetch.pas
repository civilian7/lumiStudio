/// <summary>
///   Getting the bytes at a URL without depending on a network stack: a package that has one registers a function
///   (nethttp's Net.UrlFetch), and code under it (a control loading a picture from a URL) calls
///   <see cref="TUrlFetch.Get"/>.
/// </summary>
/// <remarks>
///   <para>Note: <b>nothing is registered until a unit that registers is used</b>. A unit in a package is initialized
///   only when the program uses it, so an application that loads URLs puts <c>Net.UrlFetch</c> in its uses.
///   Without it, Get raises EUrlFetchError saying so.</para>
///   <para>Note: the function runs on the caller's thread and blocks until the answer or the time limit.</para>
/// </remarks>
unit System.UrlFetch;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  /// <summary>No function registered, or the URL could not be got (its message says why).</summary>
  EUrlFetchError = class(Exception);

  /// <summary>Gets the bytes at AUrl within ATimeoutMs; raises (EUrlFetchError best) when it cannot.</summary>
  TUrlFetchFunc = reference to function(const AUrl: string; ATimeoutMs: Integer): TBytes;

  TUrlFetch = record
  public
    /// <summary>Sets the function Get calls; nil takes it away (a package's finalization).</summary>
    class procedure Register(const AFetch: TUrlFetchFunc); static;
    /// <summary>A function is registered.</summary>
    class function Available: Boolean; static;
    /// <summary>The bytes at AUrl. Raises EUrlFetchError when nothing is registered, and what the function raises
    /// when it fails.</summary>
    class function Get(const AUrl: string; ATimeoutMs: Integer = 10000): TBytes; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang;
{$ENDREGION}

resourcestring
  SUrlFetchNone = 'URL 을 받을 수단이 없습니다: 프로그램의 uses 에 Net.UrlFetch 를 넣으세요';

var
  GFetch: TUrlFetchFunc;
  GResStrings: array[0..0] of TResStringItem;

class procedure TUrlFetch.Register(const AFetch: TUrlFetchFunc);
begin
  GFetch := AFetch;
end;

class function TUrlFetch.Available: Boolean;
begin
  Result := Assigned(GFetch);
end;

class function TUrlFetch.Get(const AUrl: string; ATimeoutMs: Integer): TBytes;
begin
  var Fetch := GFetch;
  if not Assigned(Fetch) then
    raise EUrlFetchError.Create(SRes(@SUrlFetchNone));
  Result := Fetch(AUrl, ATimeoutMs);
end;

initialization
  GResStrings[0].Res := @SUrlFetchNone; GResStrings[0].Name := 'SUrlFetchNone';
  SCRegisterResStrings('System.UrlFetch', GResStrings);

finalization
  GFetch := nil;
  SCUnregisterResStrings(GResStrings);

end.
