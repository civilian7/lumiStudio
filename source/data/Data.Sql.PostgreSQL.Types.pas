/// <summary>
///   Common PostgreSQL types and records.
/// </summary>
unit Data.Sql.PostgreSQL.Types;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  /// <summary>
  ///   PostgreSQL connection parameters
  /// </summary>
  TPgConnectionParams = record
    Database: string;
    Host: string;
    Password: string;
    Port: Integer;
    Schema: string;       { Default schema. Executes SET search_path TO "<schema>", public right after connecting. }
    SSLMode: string;      { '' | disable | prefer | require | verify-ca | verify-full }
    SSLRootCert: string;  { CA certificate file path (for verify-* modes, optional) }
    User: string;
  end;

  /// <summary>
  ///   PostgreSQL error exception
  /// </summary>
  EPgError = class(Exception)
  private
    FErrorCode: Integer;
  public
    constructor Create(AErrorCode: Integer; const AMessage: string);

    /// <summary>Returns the integer error code passed when the exception was created.</summary>
    property ErrorCode: Integer read FErrorCode;
  end;

/// <summary>
///   Builds a PostgreSQL connection URI (including the password).
/// </summary>
/// <param name="AParams">
///   Connection parameters
/// </param>
/// <returns>
///   URI of the form postgresql://user:password@host:port/dbname?ssl=1
/// </returns>
function BuildPgURI(const AParams: TPgConnectionParams): string; overload;

/// <summary>
///   Builds a PostgreSQL connection URI (without the password, for display).
/// </summary>
/// <param name="AHost">
///   Host name
/// </param>
/// <param name="APort">
///   Port number
/// </param>
/// <param name="AUser">
///   User name
/// </param>
/// <param name="ADatabase">
///   Database name
/// </param>
/// <returns>
///   URI of the form postgresql://user@host:port/dbname
/// </returns>
function BuildPgURI(const AHost: string; APort: Integer;
  const AUser, ADatabase: string): string; overload;

/// <summary>
///   Parses a PostgreSQL URI.
/// </summary>
/// <param name="AURI">
///   URI of the form postgresql://user[:password]@host:port/dbname?ssl=1
/// </param>
/// <param name="AParams">
///   Parse result (output)
/// </param>
/// <returns>
///   Whether parsing succeeded
/// </returns>
function ParsePgURI(const AURI: string;
  out AParams: TPgConnectionParams): Boolean;

/// <summary>
///   Inserts a password into a URI.
/// </summary>
/// <param name="AURI">
///   URI without a password
/// </param>
/// <param name="APassword">
///   Password to insert
/// </param>
/// <returns>
///   URI containing the password
/// </returns>
function InsertPasswordToPgURI(const AURI, APassword: string): string;

implementation

{$REGION 'uses'}
uses
  System.Generics.Collections;
{$ENDREGION}

{ EPgError }

constructor EPgError.Create(AErrorCode: Integer; const AMessage: string);
begin
  inherited Create(AMessage);
  FErrorCode := AErrorCode;
end;

{ URL 인코딩 헬퍼 }

function URIEncodeComponent(const AStr: string): string;
var
  LSB: TStringBuilder;
begin
  LSB := TStringBuilder.Create(AStr.Length * 2);
  try
    var I := 1;
    while I <= AStr.Length do
    begin
      var C := AStr[I];
      if CharInSet(C, ['A'..'Z', 'a'..'z', '0'..'9', '-', '_', '.', '~']) then
      begin
        LSB.Append(C);
        Inc(I);
      end
      else
      begin
        { 서로게이트 쌍(비-BMP 코드포인트, 예: 이모지)은 UTF-16 코드유닛 2개가 코드포인트
          1개를 이룬다. 낱개 문자를 각각 UTF8.GetBytes 하면 단독 서로게이트는 유효한
          코드포인트가 아니라 U+FFFD 대체문자로 손상된다 — 쌍을 함께 묶어 인코딩한다. }
        var LCharLen := 1;
        if (Ord(C) >= $D800) and (Ord(C) <= $DBFF) and (I < AStr.Length) and
           (Ord(AStr[I + 1]) >= $DC00) and (Ord(AStr[I + 1]) <= $DFFF) then
        begin
          LCharLen := 2;
        end;

        var LBytes := TEncoding.UTF8.GetBytes(AStr.Substring(I - 1, LCharLen));
        for var B in LBytes do
          LSB.AppendFormat('%%%2.2X', [B]);

        Inc(I, LCharLen);
      end;
    end;

    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

function URIDecodeComponent(const AStr: string): string;
var
  LSB: TStringBuilder;
  LByteBuf: TList<Byte>;
  I: Integer;
begin
  LSB := TStringBuilder.Create(AStr.Length);
  try
    // 연속된 %XX 바이트를 누적했다가, %XX 가 끊기는 지점에서
    // UTF-8 로 한 번에 디코드한다 (멀티바이트 문자 라운드트립 보장).
    LByteBuf := TList<Byte>.Create;
    try
      I := 1;
      while I <= AStr.Length do
      begin
        if (AStr[I] = '%') and (I + 2 <= AStr.Length) then
        begin
          var LHex := '$' + AStr[I + 1] + AStr[I + 2];
          var LVal := StrToIntDef(LHex, -1);
          if (LVal >= 0) and (LVal <= 255) then
          begin
            LByteBuf.Add(Byte(LVal));
            Inc(I, 3);
            Continue;
          end;
        end;

        // 비-%XX 문자를 만났으므로 누적된 바이트를 UTF-8 로 flush.
        if LByteBuf.Count > 0 then
        begin
          LSB.Append(TEncoding.UTF8.GetString(LByteBuf.ToArray));
          LByteBuf.Clear;
        end;

        LSB.Append(AStr[I]);
        Inc(I);
      end;

      // 문자열 끝에 남은 바이트 flush.
      if LByteBuf.Count > 0 then
      begin
        LSB.Append(TEncoding.UTF8.GetString(LByteBuf.ToArray));
      end;

      Result := LSB.ToString;
    finally
      LByteBuf.Free;
    end;
  finally
    LSB.Free;
  end;
end;

{ URI 함수 }

function BuildPgURI(const AParams: TPgConnectionParams): string;
var
  LURI: string;
  LQuery: string;

  procedure Add(const AKey, AValue: string);
  begin
    if AValue = '' then
    begin
      Exit;
    end;

    if LQuery <> '' then
      LQuery := LQuery + '&';
    LQuery := LQuery + AKey + '=' + URIEncodeComponent(AValue);
  end;

begin
  LURI := 'postgresql://' + URIEncodeComponent(AParams.User);
  if AParams.Password <> '' then
    LURI := LURI + ':' + URIEncodeComponent(AParams.Password);
  // Database 는 예약문자('?' 등) 포함 시 URI 가 손상되므로 인코딩한다.
  // Host 는 IPv6 리터럴([::1])·포트 구분 ':' 등 구조 문자를 포함할 수 있어 raw 유지.
  LURI := LURI + '@' + AParams.Host + ':' + IntToStr(AParams.Port) + '/' + URIEncodeComponent(AParams.Database);

  { 쿼리 파라미터 — sslmode / sslrootcert / schema (Supabase/멀티 스키마용).
    schema 는 우리 약속 — DLL 로 전달되지 않고 Delphi 가 연결 직후
    SET search_path TO "<schema>", public 로 변환 적용. }
  LQuery := '';
  if AParams.SSLMode <> '' then
    Add('sslmode', AParams.SSLMode);
  Add('sslrootcert', AParams.SSLRootCert);
  Add('schema', AParams.Schema);

  if LQuery <> '' then
    LURI := LURI + '?' + LQuery;

  Result := LURI;
end;

function BuildPgURI(const AHost: string; APort: Integer;
  const AUser, ADatabase: string): string;
begin
  Result := Format('postgresql://%s@%s:%d/%s',
    [URIEncodeComponent(AUser), AHost, APort, URIEncodeComponent(ADatabase)]);
end;

function ParsePgURI(const AURI: string;
  out AParams: TPgConnectionParams): Boolean;
var
  LWork, LUserPart, LHostPort, LHost: string;
  LAtPos, LSlashPos, LColonPos: Integer;
begin
  AParams := Default(TPgConnectionParams);
  AParams.Port := 5432;
  Result := False;

  { postgresql:// 접두어 제거 }
  if not AURI.StartsWith('postgresql://', True) then
    Exit;

  LWork := AURI.Substring(13); { 'postgresql://' 이후 }

  { user[:password]@host:port/dbname 파싱 — userinfo 는 마지막 '@' 로 분리(RFC 3986).
    비밀번호에 인코딩되지 않은 raw '@' 가 있어도 호스트 경계를 올바로 잡는다. }
  LAtPos := LWork.LastIndexOf('@');
  if LAtPos < 0 then
    Exit;

  LUserPart := LWork.Substring(0, LAtPos);
  LWork := LWork.Substring(LAtPos + 1);

  { user:password 분리 }
  LColonPos := LUserPart.IndexOf(':');
  if LColonPos >= 0 then
  begin
    AParams.User := URIDecodeComponent(LUserPart.Substring(0, LColonPos));
    AParams.Password := URIDecodeComponent(LUserPart.Substring(LColonPos + 1));
  end
  else
    AParams.User := URIDecodeComponent(LUserPart);

  { host:port/dbname?ssl=1 }
  LSlashPos := LWork.IndexOf('/');
  if LSlashPos < 0 then
  begin
    LHostPort := LWork;
    AParams.Database := '';
  end
  else
  begin
    LHostPort := LWork.Substring(0, LSlashPos);
    AParams.Database := LWork.Substring(LSlashPos + 1);
  end;

  { 쿼리 파라미터: sslmode / sslrootcert (+ legacy ssl=0/1 매핑) }
  var LQuery := '';
  var LQPos := AParams.Database.IndexOf('?');
  if LQPos >= 0 then
  begin
    LQuery := AParams.Database.Substring(LQPos + 1);
    AParams.Database := AParams.Database.Substring(0, LQPos);
  end;

  { BuildPgURI 가 Database 세그먼트를 URIEncodeComponent 로 인코딩하므로
    파싱 시 반드시 디코드해야 한다. 디코드하지 않으면 왕복(round-trip) 시
    이미 인코딩된 값이 다시 인코딩되는 이중 인코딩이 발생한다. }
  AParams.Database := URIDecodeComponent(AParams.Database);

  if LQPos >= 0 then
  begin
    for var LPair in LQuery.Split(['&']) do
    begin
      var LEq := LPair.IndexOf('=');
      if LEq < 0 then
        Continue;

      var LKey := LPair.Substring(0, LEq);
      var LVal := URIDecodeComponent(LPair.Substring(LEq + 1));
      if SameText(LKey, 'sslmode') then
        AParams.SSLMode := LVal
      else
      if SameText(LKey, 'sslrootcert') then
        AParams.SSLRootCert := LVal
      else
      if SameText(LKey, 'schema') then
        AParams.Schema := LVal
      else
      if SameText(LKey, 'ssl') and (LVal = '1') and (AParams.SSLMode = '') then
        AParams.SSLMode := 'require';
    end;
  end;

  { host:port }
  LColonPos := LHostPort.IndexOf(':');
  if LColonPos < 0 then
    LHost := LHostPort
  else
  begin
    LHost := LHostPort.Substring(0, LColonPos);
    AParams.Port := StrToIntDef(LHostPort.Substring(LColonPos + 1), 5432);
  end;

  AParams.Host := LHost;
  Result := (AParams.Host <> '') and (AParams.User <> '');
end;

function InsertPasswordToPgURI(const AURI, APassword: string): string;
var
  LParams: TPgConnectionParams;
begin
  if not ParsePgURI(AURI, LParams) then
    Exit(AURI);
  LParams.Password := APassword;
  Result := BuildPgURI(LParams);
end;

end.
