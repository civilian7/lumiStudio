/// <summary>
///   Common Oracle types and records.
/// </summary>
unit Data.Sql.Oracle.Types;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Character;
{$ENDREGION}

type
  /// <summary>
  ///   Oracle connection parameters
  /// </summary>
  TOracleConnectionParams = record
    Host: string;
    Password: string;
    Port: Integer;
    Schema: string;
    ServiceName: string;
    SysDBA: Boolean;
    User: string;
  end;

  /// <summary>
  ///   Oracle error exception
  /// </summary>
  EOracleError = class(Exception)
  private
    FErrorCode: Integer;
  public
    constructor Create(AErrorCode: Integer; const AMessage: string);

    /// <summary>Returns the Oracle error code passed when the exception was created.</summary>
    property ErrorCode: Integer read FErrorCode;
  end;

/// <summary>
///   Builds an Oracle connection URI (including the password).
/// </summary>
/// <param name="AParams">
///   Connection parameters
/// </param>
/// <returns>
///   URI of the form oracle://user:password@host:port/service_name?sysdba=1
/// </returns>
function BuildOracleURI(const AParams: TOracleConnectionParams): string; overload;

/// <summary>
///   Builds an Oracle connection URI (without the password, for display).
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
/// <param name="AServiceName">
///   Service name
/// </param>
/// <returns>
///   URI of the form oracle://user@host:port/service_name
/// </returns>
function BuildOracleURI(const AHost: string; APort: Integer; const AUser, AServiceName: string): string; overload;

/// <summary>
///   Parses an Oracle URI.
/// </summary>
/// <param name="AURI">
///   URI of the form oracle://user[:password]@host:port/service_name?sysdba=1
/// </param>
/// <param name="AParams">
///   Parse result (output)
/// </param>
/// <returns>
///   Whether parsing succeeded
/// </returns>
function ParseOracleURI(const AURI: string; out AParams: TOracleConnectionParams): Boolean;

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
function InsertPasswordToOracleURI(const AURI, APassword: string): string;

implementation

{ EOracleError }

constructor EOracleError.Create(AErrorCode: Integer; const AMessage: string);
begin
  inherited Create(AMessage);

  FErrorCode := AErrorCode;
end;

{ URL 인코딩 헬퍼 }

function URIEncodeComponent(const AStr: string): string;
begin
  var LSB := TStringBuilder.Create(AStr.Length * 2);
  try
    var I := 1;
    while I <= AStr.Length do
    begin
      var LCh := AStr[I];
      if CharInSet(LCh, ['A'..'Z', 'a'..'z', '0'..'9', '-', '_', '.', '~']) then
      begin
        LSB.Append(LCh);
        Inc(I);
      end
      else
      begin
        { 비-BMP 문자는 서로게이트 페어(WideChar 2개)로 저장된다. 개별 WideChar 를
          GetBytes 하면 단독 surrogate 가 U+FFFD 로 손상되므로, 코드포인트 단위로 묶어
          한 번에 UTF-8 인코딩한다. }
        { 주의: TCharHelper 인스턴스 메서드를 쓴다 — System.Character 의 같은 이름 함수는
          deprecated 다(W1000). }
        var LLen := 1;
        if LCh.IsHighSurrogate and (I < AStr.Length) and AStr[I + 1].IsLowSurrogate then
        begin
          LLen := 2;
        end;

        var LBytes := TEncoding.UTF8.GetBytes(AStr.Substring(I - 1, LLen));
        for var B in LBytes do
        begin
          LSB.AppendFormat('%%%2.2X', [B]);
        end;

        Inc(I, LLen);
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
  LByteBuf: TBytes;
  LByteCount: Integer;
  I: Integer;
begin
  LSB := TStringBuilder.Create(AStr.Length);
  try
    // %XX 들은 연속 바이트 구간으로 누적했다가, 구간이 끝나는 시점에
    // UTF-8 로 한 번에 디코딩해야 멀티바이트 문자(예: '한')가 깨지지 않는다.
    SetLength(LByteBuf, AStr.Length);
    LByteCount := 0;

    I := 1;
    while I <= AStr.Length do
    begin
      if (AStr[I] = '%') and (I + 2 <= AStr.Length) then
      begin
        var LHex := '$' + AStr[I + 1] + AStr[I + 2];
        var LVal := StrToIntDef(LHex, -1);
        if LVal >= 0 then
        begin
          LByteBuf[LByteCount] := Byte(LVal);
          Inc(LByteCount);
          Inc(I, 3);
          Continue;
        end;
      end;

      // 일반 문자를 만나면 누적된 바이트 구간을 먼저 UTF-8 로 디코딩해 비운다.
      if LByteCount > 0 then
      begin
        LSB.Append(TEncoding.UTF8.GetString(LByteBuf, 0, LByteCount));
        LByteCount := 0;
      end;

      LSB.Append(AStr[I]);
      Inc(I);
    end;

    // 문자열 끝에 남은 바이트 구간 처리
    if LByteCount > 0 then
    begin
      LSB.Append(TEncoding.UTF8.GetString(LByteBuf, 0, LByteCount));
    end;

    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

{ URI 함수 }

function BuildOracleURI(const AParams: TOracleConnectionParams): string;
begin
  var LURI := 'oracle://' + URIEncodeComponent(AParams.User);
  if AParams.Password <> '' then
    LURI := LURI + ':' + URIEncodeComponent(AParams.Password);

  // ServiceName 은 '?'/'/' 등 구분자가 들어가면 URI 구조가 깨지므로 인코딩한다.
  LURI := LURI + '@' + AParams.Host + ':' + IntToStr(AParams.Port) + '/' + URIEncodeComponent(AParams.ServiceName);

  var LQueryParts: string := '';
  if AParams.SysDBA then
    LQueryParts := 'sysdba=1';

  if AParams.Schema <> '' then
  begin
    if LQueryParts <> '' then
      LQueryParts := LQueryParts + '&';
    LQueryParts := LQueryParts + 'schema=' + URIEncodeComponent(AParams.Schema);
  end;

  if LQueryParts <> '' then
    LURI := LURI + '?' + LQueryParts;

  Result := LURI;
end;

function BuildOracleURI(const AHost: string; APort: Integer; const AUser, AServiceName: string): string;
begin
  Result := Format('oracle://%s@%s:%d/%s', [URIEncodeComponent(AUser), AHost, APort, URIEncodeComponent(AServiceName)]);
end;

function ParseOracleURI(const AURI: string; out AParams: TOracleConnectionParams): Boolean;
var
  LWork, LUserPart, LHostPort, LHost: string;
  LAtPos, LSlashPos, LColonPos: Integer;
begin
  AParams := Default(TOracleConnectionParams);
  AParams.Port := 1521;
  Result := False;

  { oracle:// 접두어 제거 }
  if not AURI.StartsWith('oracle://', True) then
    Exit;

  LWork := AURI.Substring(9); { 'oracle://' 이후 }

  { user[:password]@host:port/service_name 파싱 }
  LAtPos := LWork.IndexOf('@');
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

  { host:port/service_name?sysdba=1&schema=xxx }
  LSlashPos := LWork.IndexOf('/');
  if LSlashPos < 0 then
  begin
    LHostPort := LWork;
    AParams.ServiceName := '';
  end
  else
  begin
    LHostPort := LWork.Substring(0, LSlashPos);
    AParams.ServiceName := LWork.Substring(LSlashPos + 1);
  end;

  { ?query 파라미터 }
  var LQPos := AParams.ServiceName.IndexOf('?');
  if LQPos >= 0 then
  begin
    var LQuery := AParams.ServiceName.Substring(LQPos + 1);
    AParams.ServiceName := AParams.ServiceName.Substring(0, LQPos);
    AParams.SysDBA := LQuery.Contains('sysdba=1');

    { schema 파라미터 추출 }
    var LSchemaPos := LQuery.IndexOf('schema=');
    if LSchemaPos >= 0 then
    begin
      var LSchemaVal := LQuery.Substring(LSchemaPos + 7);
      var LAmpPos := LSchemaVal.IndexOf('&');
      if LAmpPos >= 0 then
        LSchemaVal := LSchemaVal.Substring(0, LAmpPos);
      AParams.Schema := URIDecodeComponent(LSchemaVal);
    end;
  end;

  // build 측에서 인코딩하므로 round-trip 대칭을 위해 디코딩한다.
  AParams.ServiceName := URIDecodeComponent(AParams.ServiceName);

  { host:port }
  LColonPos := LHostPort.IndexOf(':');
  if LColonPos < 0 then
    LHost := LHostPort
  else
  begin
    LHost := LHostPort.Substring(0, LColonPos);
    AParams.Port := StrToIntDef(LHostPort.Substring(LColonPos + 1), 1521);
  end;

  AParams.Host := LHost;
  Result := (AParams.Host <> '') and (AParams.User <> '');
end;

function InsertPasswordToOracleURI(const AURI, APassword: string): string;
var
  LParams: TOracleConnectionParams;
begin
  if not ParseOracleURI(AURI, LParams) then
    Exit(AURI);

  LParams.Password := APassword;
  Result := BuildOracleURI(LParams);
end;

end.
