/// <summary>
///   ODBC 공통 타입 및 레코드.
/// </summary>
unit Data.Sql.Odbc.Types;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  /// <summary>
  ///   ODBC 연결 파라미터
  /// </summary>
  TOdbcConnectionParams = record
    Database: string;
    Driver: string;
    DSN: string;
    Encrypt: string;
    Host: string;
    Password: string;
    Port: Integer;
    /// <summary>
    ///   URI 스킴 (mssql, firebird 등). 빈 문자열이면 기본값 'mssql'.
    /// </summary>
    Scheme: string;
    TrustServerCertificate: string;
    TrustedConnection: Boolean;
    User: string;
  end;

  /// <summary>
  ///   ODBC 에러 예외
  /// </summary>
  EOdbcError = class(Exception)
  private
    FErrorCode: Integer;
  public
    constructor Create(AErrorCode: Integer; const AMessage: string);

    /// <summary>예외를 생성할 때 전달한 ODBC 오류 코드를 반환합니다.</summary>
    property ErrorCode: Integer read FErrorCode;
  end;

/// <summary>
///   ODBC 연결 URI를 생성합니다 (password 포함).
/// </summary>
/// <param name="AParams">
///   연결 파라미터. Scheme이 비어있으면 'mssql' 사용.
/// </param>
/// <returns>
///   scheme://user:password@host:port/dbname?driver=... 형식 URI
/// </returns>
function BuildOdbcURI(const AParams: TOdbcConnectionParams): string; overload;

/// <summary>
///   ODBC 연결 URI를 생성합니다 (password 미포함, 표시용).
/// </summary>
/// <param name="AScheme">
///   URI 스킴 (mssql, firebird 등)
/// </param>
/// <param name="AHost">
///   호스트명
/// </param>
/// <param name="APort">
///   포트 번호
/// </param>
/// <param name="AUser">
///   사용자명
/// </param>
/// <param name="ADatabase">
///   데이터베이스명
/// </param>
/// <returns>
///   scheme://user@host:port/dbname 형식 URI
/// </returns>
function BuildOdbcURI(const AScheme, AHost: string; APort: Integer; const AUser, ADatabase: string): string; overload;

/// <summary>
///   ODBC URI를 파싱합니다. scheme://... 또는 레거시 odbc:// 모두 지원.
/// </summary>
/// <param name="AURI">
///   scheme://user[:password]@host:port/dbname?driver=... 형식 URI
/// </param>
/// <param name="AParams">
///   파싱 결과 (출력). Scheme 필드에 스킴이 저장됩니다.
/// </param>
/// <returns>
///   파싱 성공 여부
/// </returns>
function ParseOdbcURI(const AURI: string; out AParams: TOdbcConnectionParams): Boolean;

/// <summary>
///   SQL Server 연결인데 암호화를 정하지 않아 평문으로 열리면 True 입니다. 서버가 암호화를 강제하는지는 보지 않습니다.
/// </summary>
/// <remarks>
///   <c>encrypt</c> 를 적었거나, 다른 데이터베이스의 드라이버·DSN 이거나, 스스로 암호화하는 ODBC Driver 18 을 적었으면 False 입니다.
/// </remarks>
function OpensSqlServerUnencrypted(const AParams: TOdbcConnectionParams): Boolean;

/// <summary>
///   URI에 password를 삽입합니다.
/// </summary>
/// <param name="AURI">
///   password 없는 URI
/// </param>
/// <param name="APassword">
///   삽입할 password
/// </param>
/// <returns>
///   password가 포함된 URI
/// </returns>
/// <remarks>
///   원본 URI가 trusted_connection=yes(통합 인증)인 경우, 통합 인증은
///   자격증명을 사용하지 않으므로 주입한 password는 출력 URI에 반영되지
///   않고 무시됩니다. trusted 연결에 password를 강제로 넣어야 한다면
///   호출측에서 trusted_connection을 제거한 URI를 먼저 만들어야 합니다.
/// </remarks>
function InsertPasswordToOdbcURI(const AURI, APassword: string): string;

implementation

{$REGION 'uses'}
uses
  System.Character;
{$ENDREGION}

{ EOdbcError }

constructor EOdbcError.Create(AErrorCode: Integer; const AMessage: string);
begin
  inherited Create(AMessage);
  FErrorCode := AErrorCode;
end;

{ URL 인코딩 헬퍼 }

function URIEncodeComponent(const AStr: string): string;
begin
  { UnicodeString 은 UTF-16 코드 유닛 단위라, 대체 문자쌍(surrogate pair)로
    표현되는 문자(BMP 밖 문자, 예: 이모지)를 문자 하나씩(코드 유닛 단위) 잘라
    TEncoding.UTF8.GetBytes 에 넘기면 각 서로게이트 절반이 단독으로는 유효한
    코드포인트가 아니어서 U+FFFD(깨진 문자) 로 개별 치환 인코딩되어 원문이
    손상된다. 서로게이트 쌍은 반드시 두 코드 유닛을 함께 코드포인트 단위로
    묶어 인코딩해야 한다. }
  var LSB := TStringBuilder.Create(AStr.Length * 2);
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
        { 상위 서로게이트 + 다음 문자가 하위 서로게이트이면 코드포인트 단위(2 코드유닛)로,
          아니면 코드유닛 1개 단위로 UTF-8 인코딩한다. }
        { 주의: TCharHelper 인스턴스 메서드를 쓴다 — System.Character 의 같은 이름 함수는
          deprecated 다(W1000). }
        var LCharLen := 1;
        if C.IsHighSurrogate and (I + 1 <= AStr.Length) and AStr[I + 1].IsLowSurrogate then
        begin
          LCharLen := 2;
        end;

        var LBytes := TEncoding.UTF8.GetBytes(AStr.Substring(I - 1, LCharLen));
        for var B in LBytes do
        begin
          LSB.AppendFormat('%%%2.2X', [B]);
        end;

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
  LBytes: TBytes;
begin
  // 퍼센트 디코딩은 바이트 단위로 누적한 뒤 UTF-8 로 한 번에 디코딩한다.
  // (멀티바이트 시퀀스를 Chr 로 코드유닛마다 변환하면 한글 등 비ASCII 가 깨진다)
  SetLength(LBytes, 0);
  var I := 1;
  while I <= AStr.Length do
  begin
    if (AStr[I] = '%') and (I + 2 <= AStr.Length) then
    begin
      var LHex := '$' + AStr[I + 1] + AStr[I + 2];
      var LVal := StrToIntDef(LHex, -1);
      if (LVal >= 0) and (LVal <= 255) then
      begin
        var LLen := Length(LBytes);
        SetLength(LBytes, LLen + 1);
        LBytes[LLen] := Byte(LVal);
        Inc(I, 3);
        Continue;
      end;
    end;

    // 일반 문자는 UTF-8 로 인코딩한 바이트를 동일 스트림에 누적
    var LCharBytes := TEncoding.UTF8.GetBytes(AStr[I]);
    var LLen := Length(LBytes);
    SetLength(LBytes, LLen + Length(LCharBytes));
    for var J := 0 to High(LCharBytes) do
      LBytes[LLen + J] := LCharBytes[J];

    Inc(I);
  end;

  Result := TEncoding.UTF8.GetString(LBytes);
end;

{ URI 함수 }

function BuildOdbcURI(const AParams: TOdbcConnectionParams): string;
begin
  var LScheme := AParams.Scheme;
  if LScheme = '' then
    LScheme := 'mssql';

  var LURI: string;
  if AParams.TrustedConnection then
    LURI := LScheme + '://@' + AParams.Host + ':' + IntToStr(AParams.Port)
  else
  begin
    LURI := LScheme + '://' + URIEncodeComponent(AParams.User);
    if AParams.Password <> '' then
      LURI := LURI + ':' + URIEncodeComponent(AParams.Password);

    LURI := LURI + '@' + AParams.Host + ':' + IntToStr(AParams.Port);
  end;

  // Database 는 '?', '/', '&', 공백 등 구분자가 들어가도 라운드트립이 깨지지 않도록 인코딩
  LURI := LURI + '/' + URIEncodeComponent(AParams.Database);

  { 쿼리 파라미터 }
  var LFirst := True;
  var LQ := '';

  if AParams.Driver <> '' then
  begin
    // 드라이버명에 '&','=' 등 쿼리 구분자나 '+' 가 들어가도 안전하도록 퍼센트 인코딩
    LQ := LQ + 'driver=' + URIEncodeComponent(AParams.Driver);
    LFirst := False;
  end;

  if AParams.DSN <> '' then
  begin
    if not LFirst then
      LQ := LQ + '&';
    LQ := LQ + 'dsn=' + URIEncodeComponent(AParams.DSN);
    LFirst := False;
  end;

  if AParams.TrustedConnection then
  begin
    if not LFirst then
      LQ := LQ + '&';
    LQ := LQ + 'trusted_connection=yes';
    LFirst := False;
  end;

  if AParams.Encrypt <> '' then
  begin
    if not LFirst then
      LQ := LQ + '&';
    LQ := LQ + 'encrypt=' + URIEncodeComponent(AParams.Encrypt);
    LFirst := False;
  end;

  if AParams.TrustServerCertificate <> '' then
  begin
    if not LFirst then
      LQ := LQ + '&';
    LQ := LQ + 'trustservercertificate=' + URIEncodeComponent(AParams.TrustServerCertificate);
  end;

  if LQ <> '' then
    LURI := LURI + '?' + LQ;

  Result := LURI;
end;

function BuildOdbcURI(const AScheme, AHost: string; APort: Integer; const AUser, ADatabase: string): string;
begin
  var LScheme := AScheme;
  if LScheme = '' then
    LScheme := 'mssql';

  if AUser <> '' then
    Result := Format('%s://%s@%s:%d/%s', [LScheme, URIEncodeComponent(AUser), AHost, APort, URIEncodeComponent(ADatabase)])
  else
    Result := Format('%s://@%s:%d/%s', [LScheme, AHost, APort, URIEncodeComponent(ADatabase)]);
end;

{ lumiodbc_util.cpp 의 BuildOdbcConnStr 와 같은 규칙이다. 드라이버도 DSN 도 없으면 거기서 SQL Server 의 것을 고른다 }
function OpensSqlServerUnencrypted(const AParams: TOdbcConnectionParams): Boolean;
begin
  if (AParams.Encrypt <> '') or (AParams.DSN <> '') then
  begin
    Exit(False);
  end;

  { trustservercertificate 만 있으면 고른 드라이버(18 또는 17)에 따라 다르므로 말하지 않는다 }
  if AParams.Driver = '' then
  begin
    Exit(AParams.TrustServerCertificate = '');
  end;

  var DriverName := AParams.Driver.ToLower;
  Result := DriverName.EndsWith('sql server') and not DriverName.StartsWith('odbc driver 18');
end;

function ParseOdbcURI(const AURI: string; out AParams: TOdbcConnectionParams): Boolean;
var
  LWork, LUserPart, LHostPort, LHost: string;
  LAtPos, LSlashPos, LColonPos, LSchemEnd: Integer;
begin
  AParams := Default(TOdbcConnectionParams);
  AParams.Port := 1433;
  Result := False;

  { scheme:// 접두어 추출 — 어떤 스킴이든 허용 }
  LSchemEnd := AURI.IndexOf('://');
  if LSchemEnd < 1 then
    Exit;

  AParams.Scheme := AURI.Substring(0, LSchemEnd).ToLower;
  LWork := AURI.Substring(LSchemEnd + 3); { '://' 이후 }

  { user[:password]@host:port/dbname 파싱 }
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

  { host:port/dbname?params }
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

  { 쿼리 파라미터 파싱 }
  var LQPos := AParams.Database.IndexOf('?');
  if LQPos >= 0 then
  begin
    var LQuery := AParams.Database.Substring(LQPos + 1);
    AParams.Database := AParams.Database.Substring(0, LQPos);

    { key=value&key=value 파싱 }
    while LQuery <> '' do
    begin
      var LAmpPos := LQuery.IndexOf('&');
      var LPair: string;
      if LAmpPos < 0 then
      begin
        LPair := LQuery;
        LQuery := '';
      end
      else
      begin
        LPair := LQuery.Substring(0, LAmpPos);
        LQuery := LQuery.Substring(LAmpPos + 1);
      end;

      var LEqPos := LPair.IndexOf('=');
      if LEqPos >= 0 then
      begin
        var LKey := LPair.Substring(0, LEqPos).ToLower;
        var LVal := LPair.Substring(LEqPos + 1);

        if LKey = 'driver' then
          // 레거시 '+'→공백 규약을 먼저 적용한 뒤 퍼센트 디코딩 (구버전 URI 호환)
          AParams.Driver := URIDecodeComponent(LVal.Replace('+', ' '))
        else
        if LKey = 'dsn' then
          AParams.DSN := URIDecodeComponent(LVal)
        else
        if (LKey = 'trusted_connection') or (LKey = 'trusted') then
          AParams.TrustedConnection := True
        else
        if LKey = 'encrypt' then
          AParams.Encrypt := URIDecodeComponent(LVal)
        else
        if LKey = 'trustservercertificate' then
          AParams.TrustServerCertificate := URIDecodeComponent(LVal);
      end;
    end;
  end;

  // Database 는 인코딩되어 저장되므로 디코딩하여 원래 이름 복원
  AParams.Database := URIDecodeComponent(AParams.Database);

  { host:port }
  LColonPos := LHostPort.IndexOf(':');
  if LColonPos < 0 then
    LHost := LHostPort
  else
  begin
    LHost := LHostPort.Substring(0, LColonPos);
    AParams.Port := StrToIntDef(LHostPort.Substring(LColonPos + 1), 1433);
  end;

  AParams.Host := LHost;
  Result := AParams.Host <> '';
end;

function InsertPasswordToOdbcURI(const AURI, APassword: string): string;
var
  LParams: TOdbcConnectionParams;
begin
  if not ParseOdbcURI(AURI, LParams) then
    Exit(AURI);

  // 주의: TrustedConnection(통합 인증) URI 에서는 BuildOdbcURI 가 자격증명
  // 분기를 건너뛰므로 여기서 넣은 Password 는 출력에 반영되지 않는다(설계상 의도).
  LParams.Password := APassword;
  Result := BuildOdbcURI(LParams);
end;

end.
