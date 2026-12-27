{******************************************************************************}
{                                                                              }
{       Delphi network library                                                          }
{                                                                              }
{       Copyright (c) 2017 WiNDDRiVER(soulawing@gmail.com)                     }
{                                                                              }
{       Homepage: https://github.com/winddriver/Delphi-Cross-Socket            }
{                                                                              }
{******************************************************************************}
unit Net.HttpParams;

interface

uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Generics.Defaults,
  System.DateUtils,
  System.Math,

  System.Diagnostics,
  System.SyncObjs,

  Net.HttpUtils,

  System.IOUtils,
  System.SyncObjsExt,
  System.Utils;

type
  /// <summary>이름과 값을 묶은 레코드입니다.</summary>
  TNameValue = record
    Name, Value: string;
    constructor Create(const AName, AValue: string);
  end;

  INameValueComparer = IComparer<TNameValue>;
  TNameValueComparison = TComparison<TNameValue>;
  TNameValueComparer = TDelegatedComparer<TNameValue>;

  /// <summary>
  ///   파라미터 기반 클래스
  /// </summary>
  /// <remarks>
  ///   [스레드 안전성] 이 클래스(및 THttpHeader 등 파생 클래스)는 내부 TList 를
  ///   잠금 없이 사용하므로 스레드 안전하지 않습니다. 동일 요청 수명주기 동안
  ///   반드시 단일 스레드에서만 변경/조회해야 합니다. 특히 요청 헤더 빌드 경로
  ///   (THttpClientConnection._CreateRequestHeader)는 FReqLock 보호 하에서만
  ///   접근해야 하며, IO/호출자/타이머 스레드가 동시에 헤더를 변경해서는 안 됩니다.
  /// </remarks>
  TBaseParams = class
  private type
    TEnumerator = class
    private
      FIndex: Integer;
      FParams: TBaseParams;
    public
      constructor Create(const AParams: TBaseParams);
      function GetCurrent: TNameValue; inline;
      function MoveNext: Boolean; inline;
      /// <summary>현재 위치의 이름-값 쌍을 반환합니다.</summary>
      property Current: TNameValue read GetCurrent;
    end;
  private
    FParams: TList<TNameValue>;

    function GetParamIndex(const AName: string): Integer;
    function GetParam(const AName: string): string;
    procedure SetParam(const AName, AValue: string);
    function GetCount: Integer;
    function GetItem(AIndex: Integer): TNameValue;
    procedure SetItem(AIndex: Integer; const AValue: TNameValue);
  public
    constructor Create; overload; virtual;
    constructor Create(const AEncodedParams: string); overload; virtual;
    destructor Destroy; override;

    /// <summary>
    ///   열거자
    /// </summary>
    function GetEnumerator: TEnumerator; inline;

    /// <summary>
    ///   원본 객체로부터 데이터를 설정합니다
    /// </summary>
    procedure Assign(const ASource: TBaseParams);

    /// <summary>
    ///   파라미터를 추가합니다
    /// </summary>
    procedure Add(const AParamValue: TNameValue); overload;

    /// <summary>
    ///   파라미터를 추가합니다
    /// </summary>
    /// <param name="AName">
    ///   파라미터 이름
    /// </param>
    /// <param name="AValue">
    ///   파라미터 값
    /// </param>
    /// <param name="ADupAllowed">
    ///   중복 이름의 파라미터를 허용할지 여부
    /// </param>
    procedure Add(const AName, AValue: string; ADupAllowed: Boolean = False); overload;

    /// <summary>
    ///   인코딩된 파라미터를 추가합니다
    /// </summary>
    /// <param name="AEncodedParams">
    ///   인코딩된 파라미터 문자열
    /// </param>
    procedure Add(const AEncodedParams: string); overload;

    /// <summary>
    ///   이름으로 지정된 파라미터를 삭제합니다
    /// </summary>
    /// <param name="AName">
    ///   파라미터 이름
    /// </param>
    procedure Remove(const AName: string); overload;

    /// <summary>
    ///   순번으로 지정된 파라미터를 삭제합니다
    /// </summary>
    /// <param name="AIndex">
    ///   파라미터 순번
    /// </param>
    procedure Remove(AIndex: Integer); overload;

    /// <summary>
    ///   모든 파라미터를 제거합니다
    /// </summary>
    procedure Clear;

    /// <summary>
    ///   파라미터를 정렬합니다
    /// </summary>
    procedure Sort(const AComparison: TNameValueComparison = nil);

    /// <summary>
    ///   인코딩된 문자열로부터 디코딩합니다
    /// </summary>
    /// <param name="AEncodedParams">
    ///   인코딩된 문자열
    /// </param>
    /// <param name="AClear">
    ///   기존 데이터를 제거할지 여부
    /// </param>
    function Decode(const AEncodedParams: string; AClear: Boolean = True): Boolean; virtual; abstract;

    /// <summary>
    ///   문자열로 인코딩합니다
    /// </summary>
    function Encode: string; virtual; abstract;

    /// <summary>
    ///   파라미터 값을 가져옵니다
    /// </summary>
    function GetParamValue(const AName: string; out AValue: string): Boolean;

    /// <summary>
    ///   파라미터가 존재하는지 여부
    /// </summary>
    function ExistsParam(const AName: string): Boolean;

    /// <summary>지정 이름의 파라미터가 등장한 횟수(중복 헤더 검출용)</summary>
    /// <param name="AName">파라미터/헤더 이름(대소문자 무시)</param>
    /// <returns>해당 이름의 등장 횟수(없으면 0)</returns>
    function CountParam(const AName: string): Integer;

    /// <summary>
    ///   이름으로 파라미터에 접근합니다
    /// </summary>
    property Params[const AName: string]: string read GetParam write SetParam; default;

    /// <summary>
    ///   순번으로 파라미터에 접근합니다
    /// </summary>
    property Items[AIndex: Integer]: TNameValue read GetItem write SetItem;

    /// <summary>
    ///   파라미터 개수
    /// </summary>
    property Count: Integer read GetCount;
  end;

  /// <summary>
  ///   Url 파라미터 클래스
  /// </summary>
  THttpUrlParams = class(TBaseParams)
  private
    FEncodeName: Boolean;
    FEncodeValue: Boolean;
  public
    constructor Create; override;

    /// <summary>
    ///   인코딩된 문자열로부터 디코딩합니다
    /// </summary>
    /// <param name="AEncodedParams">
    ///   인코딩된 문자열
    /// </param>
    /// <param name="AClear">
    ///   기존 데이터를 제거할지 여부
    /// </param>
    function Decode(const AEncodedParams: string; AClear: Boolean = True): Boolean; override;

    /// <summary>
    ///   문자열로 인코딩합니다
    /// </summary>
    function Encode: string; override;

    /// <summary>
    ///   이름을 인코딩할지 여부(기본 True)
    /// </summary>
    property EncodeName: Boolean read FEncodeName write FEncodeName;

    /// <summary>
    ///   값을 인코딩할지 여부
    /// </summary>
    property EncodeValue: Boolean read FEncodeValue write FEncodeValue;
  end;

  /// <summary>
  ///   HTTP 헤더 클래스
  /// </summary>
  THttpHeader = class(TBaseParams)
  public
    /// <summary>
    ///   인코딩된 문자열로부터 디코딩합니다
    /// </summary>
    /// <param name="AEncodedParams">
    ///   인코딩된 문자열
    /// </param>
    /// <param name="AClear">
    ///   기존 데이터를 제거할지 여부
    /// </param>
    function Decode(const AEncodedParams: string; AClear: Boolean = True): Boolean; override;

    /// <summary>
    ///   문자열로 인코딩합니다
    /// </summary>
    function Encode: string; override;
  end;

  {$REGION 'Documentation'}
  /// <summary>
  ///   x-www-form-urlencoded 형식 파라미터
  /// </summary>
  {$ENDREGION}
  TFormUrlEncoded = class(THttpUrlParams);

  /// <summary>
  ///   구분자가 있는 파라미터
  /// </summary>
  TDelimitParams = class(TBaseParams)
  private
    FDelimiter: Char;
    FUrlEncode: Boolean;
  public
    constructor Create(const ADelimiter: Char; const AUrlEncode: Boolean = False); reintroduce; overload; virtual;
    constructor Create(const AEncodedParams: string; const ADelimiter: Char; const AUrlEncode: Boolean = False); reintroduce; overload; virtual;

    /// <summary>
    ///   인코딩된 문자열로부터 디코딩합니다
    /// </summary>
    /// <param name="AEncodedParams">
    ///   인코딩된 문자열
    /// </param>
    /// <param name="AClear">
    ///   기존 데이터를 제거할지 여부
    /// </param>
    function Decode(const AEncodedParams: string; AClear: Boolean = True): Boolean; override;

    /// <summary>
    ///   문자열로 인코딩합니다
    /// </summary>
    function Encode: string; override;

    /// <summary>
    ///   구분 문자
    /// </summary>
    property Delimiter: Char read FDelimiter write FDelimiter;

    /// <summary>
    ///   URL 인코딩/디코딩을 수행할지 여부
    /// </summary>
    property UrlEncode: Boolean read FUrlEncode write FUrlEncode;
  end;

  {$REGION 'Documentation'}
  /// <summary>
  ///   클라이언트 요청 헤더의 Cookies
  /// </summary>
  /// <remarks>
  ///   <para>
  ///     형식은 다음과 같습니다
  ///   </para>
  ///   <para>
  ///     Cookie: name1=value1; name2=value2; ...
  ///   </para>
  /// </remarks>
  {$ENDREGION}
  TRequestCookies = class(TBaseParams)
  public
    /// <summary>
    ///   인코딩된 문자열로부터 디코딩합니다
    /// </summary>
    /// <param name="AEncodedParams">
    ///   인코딩된 문자열
    /// </param>
    /// <param name="AClear">
    ///   기존 데이터를 제거할지 여부
    /// </param>
    function Decode(const AEncodedParams: string; AClear: Boolean = True): Boolean; override;

    /// <summary>
    ///   문자열로 인코딩합니다
    /// </summary>
    function Encode: string; override;
  end;


  /// <summary>쿠키의 <c>SameSite</c> 속성. 크로스사이트 요청에 쿠키를 붙일지 정한다.</summary>
  /// <remarks>
  ///   주의: <c>ssmUnset</c> 이면 속성을 <b>붙이지 않는다</b> — 기존 호출부의 출력을 바꾸지 않기
  ///   위한 기본값이다(브라우저 기본 동작에 맡긴다).
  ///   주의: <c>ssmNone</c> 은 <c>Secure</c> 없이는 <b>현대 브라우저가 쿠키를 거부한다</b>
  ///   (RFC 6265bis). 둘을 함께 세울 것.
  /// </remarks>
  TSameSiteMode = (
    ssmUnset,
    ssmStrict,
    ssmLax,
    ssmNone
  );

  {$REGION 'Documentation'}
  /// <summary>
  ///   응답 헤더의 Cookie
  /// </summary>
  /// <remarks>
  ///   <para>
  ///     형식은 다음과 같습니다
  ///   </para>
  ///   <para>
  ///     Set-Cookie: name=value; [expires=date;] [path=path;]
  ///     [domain=domain;] [secure;] [HttpOnly;] <br />
  ///   </para>
  /// </remarks>
  {$ENDREGION}
  TResponseCookie = record
    /// <summary>
    ///   Cookie 이름
    /// </summary>
    Name: string;

    /// <summary>
    ///   Cookie 데이터
    /// </summary>
    Value: string;

    /// <summary>
    ///   Cookie 유효 기간(초), 0으로 설정하면 브라우저가 닫힌 후 해당 Cookie가 즉시 만료됩니다
    /// </summary>
    MaxAge: Integer;

    /// <summary>
    ///   도메인 적용 범위
    /// </summary>
    /// <remarks>
    ///   Cookie의 유효 적용 범위를 정의합니다. 도메인과 경로가 동시에 만족될 때만 브라우저가 Cookie를 Server로 전송합니다.
    ///   Domain과 Path를 설정하지 않으면 현재 요청 페이지에 해당하는 값이 기본값으로 사용됩니다
    /// </remarks>
    Domain: string;

    /// <summary>
    ///   경로 적용 범위
    /// </summary>
    /// <remarks>
    ///   Cookie의 유효 적용 범위를 정의합니다. 도메인과 경로가 동시에 만족될 때만 브라우저가 Cookie를 Server로 전송합니다.
    ///   Domain과 Path를 설정하지 않으면 현재 요청 페이지에 해당하는 값이 기본값으로 사용됩니다
    /// </remarks>
    Path: string;

    /// <summary>
    ///   HttpOnly 활성화 여부
    /// </summary>
    /// <remarks>
    ///   HttpOnly 필드는 HTTP 프로토콜에서만 사용하고 브라우저 스크립트에는 보이지 않도록 브라우저에 지시하므로, 크로스 사이트 스크립팅 공격 시에도 탈취되지 않습니다
    /// </remarks>
    HttpOnly: Boolean;

    /// <summary>
    ///   Secure 활성화 여부
    /// </summary>
    /// <remarks>
    ///   Secure 필드는 https 채널에서 Cookie를 안전하게 암호화하도록 브라우저에 지시하므로, 해커가 도청하더라도 cookie 내용을 얻을 수 없습니다
    /// </remarks>
    Secure: Boolean;

    /// <summary>
    ///   SameSite 속성. 크로스사이트 요청에 이 쿠키를 붙일지 정한다.
    /// </summary>
    /// <remarks>
    ///   주의: <c>ssmStrict</c> 는 CSRF 1차 방어다. 다만 <b>그것만 믿지 않는다</b> —
    ///   상태를 바꾸는 요청에는 토큰 검사(더블 서브밋)를 함께 둔다.
    /// </remarks>
    SameSite: TSameSiteMode;

    constructor Create(const AName, AValue: string; AMaxAge: Integer;
      const APath: string = ''; const ADomain: string = '';
      AHttpOnly: Boolean = False; ASecure: Boolean = False;
      ASameSite: TSameSiteMode = ssmUnset); overload;

    constructor Create(const ACookieData: string; const ADomain: string = ''); overload;

    /// <summary>Set-Cookie 헤더 값 문자열을 만듭니다. 이름·경로·도메인에서 CR, LF, NUL 을 제거해 응답 분리를 막습니다.</summary>
    function Encode: string;
  end;

  /// <summary>
  ///   Cookie 클래스
  /// </summary>
  TResponseCookies = class(TList<TResponseCookie>)
  private
    function GetCookieIndex(const AName: string): Integer;
    function GetCookie(const AName: string): TResponseCookie;
    procedure SetCookie(const AName: string; const Value: TResponseCookie);
  public
    /// <summary>같은 이름의 쿠키가 있으면 값을 바꾸고, 없으면 새로 추가합니다.</summary>
    procedure AddOrSet(const AName, AValue: string; AMaxAge: Integer;
      const APath: string = ''; const ADomain: string = '';
      AHttpOnly: Boolean = False; ASecure: Boolean = False;
      ASameSite: TSameSiteMode = ssmUnset);
    /// <summary>이름이 일치하는 쿠키를 목록에서 제거합니다. 없으면 아무 일도 하지 않습니다.</summary>
    procedure Remove(const AName: string);

    /// <summary>이름으로 쿠키에 접근합니다.</summary>
    /// <remarks>
    ///   주의: 읽을 때 같은 이름의 쿠키가 없으면 빈 값 쿠키를 만들어 목록에 추가하고 돌려줍니다.
    ///   존재 여부만 확인하려면 이 속성을 읽지 않는다.
    /// </remarks>
    property Cookies[const AName: string]: TResponseCookie read GetCookie write SetCookie;
  end;

  /// <summary>multipart 폼의 한 필드(일반 값 또는 업로드 파일)입니다.</summary>
  TFormField = class
  private
    FName: string;
    FValue: TStream;
    FFileName: string;
    FFilePath: string;
    FContentType: string;
    FContentTransferEncoding: string;
    FValueOwned, FIsTempFile: Boolean;
  public
    constructor Create; overload;
    destructor Destroy; override;

    /// <summary>
    ///   원본 객체로부터 데이터를 설정합니다
    /// </summary>
    procedure Assign(const ASource: TFormField);

    /// <summary>
    ///   데이터를 바이트로 변환합니다
    /// </summary>
    function AsBytes: TBytes;

    /// <summary>
    ///   데이터를 문자열로 변환합니다
    /// </summary>
    /// <param name="AEncoding">
    ///   문자열 인코딩
    /// </param>
    function AsString(AEncoding: TEncoding = nil): string;

    /// <summary>
    ///   스트림 데이터를 해제합니다
    /// </summary>
    procedure FreeValue;

    /// <summary>
    ///   이름
    /// </summary>
    property Name: string read FName;

    /// <summary>
    ///   원본 스트림 데이터
    /// </summary>
    property Value: TStream read FValue;

    /// <summary>
    ///   파일명(파일인 경우에만 이 속성을 가집니다)
    /// </summary>
    property FileName: string read FFileName;

    /// <summary>
    ///   파일 저장 경로(파일인 경우에만 이 속성을 가집니다)
    /// </summary>
    property FilePath: string read FFilePath;

    /// <summary>
    ///   콘텐츠 타입(파일인 경우에만 이 속성을 가집니다)
    /// </summary>
    property ContentType: string read FContentType;
    /// <summary>파트 헤더의 Content-Transfer-Encoding 값입니다.</summary>
    property ContentTransferEncoding: string read FContentTransferEncoding;
  end;

  /// <summary>
  ///   FormData 디코딩 결과
  /// </summary>
  TFormDataDecodeResult = (frContinue, frComplete, frFailed);

  /// <summary>
  ///   MultiPartFormData 클래스
  /// </summary>
  THttpMultiPartFormData = class
  private type
    TEnumerator = class
    private
      FList: TList<TFormField>;
      FIndex: Integer;
    public
      constructor Create(const AList: TList<TFormField>);
      function GetCurrent: TFormField; inline;
      function MoveNext: Boolean; inline;
      /// <summary>현재 위치의 필드를 반환합니다.</summary>
      property Current: TFormField read GetCurrent;
    end;
  public type
    TDecodeState = (dsBoundary, dsDetect, dsPartHeader, dsPartData, dsEpilogue);

    /// <summary>경계(--boundary) 바로 뒤를 읽는 상태.</summary>
    TPostBoundaryState = (
      pbsStart,      // 경계 직후: '-'(끝) · CR(다음 파트) · SP/HT(패딩)
      pbsPadding,    // 경계 뒤 공백(RFC 2046 transport-padding)
      pbsCR,         // CR 을 봤다 — LF 여야 한다
      pbsDash,       // '-' 하나를 봤다 — '-' 여야 끝
      pbsTailCR,     // 닫는 경계(--boundary--) 뒤: CR 이어야 한다
      pbsTailLF,     // 닫는 경계 뒤 CR 을 봤다 — LF 여야 한다
      pbsTailAny     // 에필로그: 무시
    );
  private const
    MAX_PART_HEADER: Integer = 64 * 1024;
    MAX_PARTS: Integer = 1024;   // 단일 multipart 요청당 최대 파트 수(디스크 폭주 차단)
  private
    FBoundary, FStoragePath: string;
    FFirstBoundaryBytes, FBoundaryBytes: TBytes;
    FFirstBoundaryFail: TArray<Integer>;   // FFirstBoundaryBytes 의 KMP 실패 함수(서문 안 경계 탐색)
    FBoundaryIndex: Integer;
    FDecodeState: TDecodeState;
    FPostBoundaryState: TPostBoundaryState;
    FHeaderEol: Integer;   // 파트 헤더 줄 끝 상태(0 줄 안, 1 CR, 2 CRLF, 3 CRLF CR, 4 끝)
    FPartFields: TObjectList<TFormField>;
    FCurrentPartHeader: TMemoryStream;
    FCurrentPartField: TFormField;
    FAutoDeleteFiles: Boolean;

    function GetItemIndex(const AName: string): Integer;
    function GetItem(AIndex: Integer): TFormField;
    function GetCount: Integer;
    function GetDataSize: Int64;
    function GetField(const AName: string): TFormField;
    procedure SetBoundary(const AValue: string);
  public
    constructor Create; virtual;
    destructor Destroy; override;

    {$REGION 'Documentation'}
    /// <summary>
    ///   열거자
    /// </summary>
    {$ENDREGION}
    function GetEnumerator: TEnumerator; inline;

    {$REGION 'Documentation'}
    /// <summary>
    ///   원본 객체로부터 데이터를 설정합니다
    /// </summary>
    {$ENDREGION}
    procedure Assign(const ASource: THttpMultiPartFormData);

    {$REGION 'Documentation'}
    /// <summary>
    /// Boundary를 초기화합니다(Decode 전에 호출)
    /// </summary>
    {$ENDREGION}
    procedure InitWithBoundary(const ABoundary: string);

    {$REGION 'Documentation'}
    /// <summary>
    ///   메모리에서 디코딩합니다(반드시 먼저 InitWithBoundary를 호출해야 함)
    /// </summary>
    /// <param name="ABuf">
    ///   디코딩할 데이터
    /// </param>
    /// <param name="ALen">
    ///   데이터 길이
    /// </param>
    {$ENDREGION}
    function Decode(const ABuf: Pointer; ALen: Integer): TFormDataDecodeResult; overload;

    {$REGION 'Documentation'}
    /// <summary>
    ///   데이터 스트림에서 디코딩합니다(반드시 먼저 InitWithBoundary를 호출해야 함)
    /// </summary>
    /// <param name="AStream">
    ///   디코딩할 데이터 스트림
    /// </param>
    {$ENDREGION}
    function Decode(const AStream: TStream): TFormDataDecodeResult; overload;

    {$REGION 'Documentation'}
    /// <summary>
    /// 모든 Items를 제거합니다
    /// </summary>
    {$ENDREGION}
    procedure Clear;

    {$REGION 'Documentation'}
    /// <summary>
    ///   필드를 추가합니다
    /// </summary>
    /// <param name="AField">
    ///   필드 객체
    /// </param>
    {$ENDREGION}
    function AddField(const AField: TFormField): TFormField; overload;

    {$REGION 'Documentation'}
    /// <summary>
    ///   필드를 추가합니다
    /// </summary>
    /// <param name="AFieldName">
    ///   필드명
    /// </param>
    /// <param name="AValue">
    ///   필드 값
    /// </param>
    {$ENDREGION}
    function AddField(const AFieldName: string; const AValue: TBytes): TFormField; overload;

    {$REGION 'Documentation'}
    /// <summary>
    ///   필드를 추가합니다
    /// </summary>
    /// <param name="AFieldName">
    ///   필드명
    /// </param>
    /// <param name="AValue">
    ///   필드 값
    /// </param>
    {$ENDREGION}
    function AddField(const AFieldName, AValue: string): TFormField; overload;

    {$REGION 'Documentation'}
    /// <summary>
    ///   파일 필드를 추가합니다
    /// </summary>
    /// <param name="AFieldName">
    ///   필드명
    /// </param>
    /// <param name="AFileName">
    ///   파일명
    /// </param>
    /// <param name="AStream">
    ///   파일 스트림
    /// </param>
    /// <param name="AOwned">
    ///   자동 해제 여부
    /// </param>
    {$ENDREGION}
    function AddFile(const AFieldName, AFileName: string;
      const AStream: TStream; const AOwned: Boolean = False): TFormField; overload;

    {$REGION 'Documentation'}
    /// <summary>
    ///   파일 필드를 추가합니다
    /// </summary>
    /// <param name="AFieldName">
    ///   필드명
    /// </param>
    /// <param name="AFileName">
    ///   파일명
    /// </param>
    {$ENDREGION}
    function AddFile(const AFieldName, AFileName: string): TFormField; overload;

    {$REGION 'Documentation'}
    /// <summary>
    ///   이름으로 지정된 필드를 삭제합니다
    /// </summary>
    /// <param name="AFieldName">
    ///   필드명
    /// </param>
    {$ENDREGION}
    procedure Remove(const AFieldName: string); overload;

    {$REGION 'Documentation'}
    /// <summary>
    ///   순번으로 지정된 필드를 삭제합니다
    /// </summary>
    /// <param name="AIndex">
    ///   필드 순번
    /// </param>
    {$ENDREGION}
    procedure Remove(AIndex: Integer); overload;

    {$REGION 'Documentation'}
    /// <summary>
    /// 파라미터를 찾습니다
    /// </summary>
    {$ENDREGION}
    function FindField(const AFieldName: string; out AField: TFormField): Boolean;

    /// <summary>이름의 필드 값을 바이트 배열로 읽습니다. 필드가 있으면 True 를 반환합니다.</summary>
    function AsBytes(const AFieldName: string; out AValue: TBytes): Boolean; overload;
    /// <summary>이름의 필드 값을 바이트 배열로 읽습니다. 없거나 값이 비어 있으면 nil 을 반환합니다.</summary>
    function AsBytes(const AFieldName: string): TBytes; overload;

    /// <summary>이름의 필드 값 스트림을 가져옵니다. 필드가 있으면 True 를 반환하며 스트림 위치는 처음으로 되돌립니다.</summary>
    /// <remarks>
    ///   주의: 복사본이 아니라 필드가 가진 스트림을 그대로 돌려준다. 호출자가 해제하지 않는다.
    /// </remarks>
    function AsStream(const AFieldName: string; out AValue: TStream): Boolean; overload;
    /// <summary>이름의 필드 값 스트림을 가져옵니다. 없으면 nil 을 반환합니다.</summary>
    /// <remarks>
    ///   주의: 복사본이 아니라 필드가 가진 스트림을 그대로 돌려준다. 호출자가 해제하지 않는다.
    /// </remarks>
    function AsStream(const AFieldName: string): TStream; overload;

    /// <summary>이름의 필드 값을 지정한 인코딩으로 문자열로 읽습니다. 필드가 있으면 True 를 반환합니다.</summary>
    function AsString(const AFieldName: string; const AEncoding: TEncoding; out AValue: string): Boolean; overload;
    /// <summary>이름의 필드 값을 문자열로 읽습니다. 필드가 있으면 True 를 반환합니다.</summary>
    function AsString(const AFieldName: string; out AValue: string): Boolean; overload;
    /// <summary>이름의 필드 값을 문자열로 읽습니다. 없으면 빈 문자열을 반환합니다.</summary>
    function AsString(const AFieldName: string; const AEncoding: TEncoding = nil): string; overload;

    {$REGION 'Documentation'}
    /// <summary>
    /// Boundary 식별 문자열
    /// </summary>
    {$ENDREGION}
    property Boundary: string read FBoundary write SetBoundary;

    {$REGION 'Documentation'}
    /// <summary>
    /// 업로드 파일을 저장할 경로
    /// </summary>
    {$ENDREGION}
    property StoragePath: string read FStoragePath write FStoragePath;

    {$REGION 'Documentation'}
    /// <summary>
    /// 순번으로 파라미터에 접근합니다
    /// </summary>
    {$ENDREGION}
    property Items[AIndex: Integer]: TFormField read GetItem;

    {$REGION 'Documentation'}
    /// <summary>
    ///   이름으로 파라미터에 접근합니다
    /// </summary>
    {$ENDREGION}
    property Fields[const AName: string]: TFormField read GetField;

    {$REGION 'Documentation'}
    /// <summary>
    /// Items 개수(읽기 전용)
    /// </summary>
    {$ENDREGION}
    property Count: Integer read GetCount;

    {$REGION 'Documentation'}
    /// <summary>
    /// 모든 Items 데이터의 총 크기(바이트 수)
    /// </summary>
    {$ENDREGION}
    property DataSize: Int64 read GetDataSize;

    {$REGION 'Documentation'}
    /// <summary>
    /// 객체 해제 시 업로드된 파일을 자동으로 삭제합니다
    /// </summary>
    {$ENDREGION}
    property AutoDeleteFiles: Boolean read FAutoDeleteFiles write FAutoDeleteFiles;
  end;

  {$REGION 'Documentation'}
  /// <summary>
  ///   MultiPartFormData 스트림
  /// </summary>
  /// <remarks>
  ///   메모리에 패키징하지 않고 MultiPartFormData 객체에서 동적으로 데이터를 읽으므로, 디스크에서 초대용량 파일을 로드하는 것을 지원합니다
  /// </remarks>
  {$ENDREGION}
  THttpMultiPartFormStream = class(TStream)
  private type
    TFormFieldEx = record
      Header: TBytes;
      Field: TFormField;
      Offset: Int64;

      /// <summary>파트 헤더의 바이트 수입니다.</summary>
      function HeaderSize: Integer;
      /// <summary>파트 데이터의 바이트 수입니다. 필드 값이 없으면 0 입니다.</summary>
      function DataSize: Int64;
      /// <summary>헤더와 데이터를 합친 바이트 수입니다.</summary>
      function TotalSize: Int64;
    end;

    TFormFieldExArray = TArray<TFormFieldEx>;
  private
    FMultiPartFormData: THttpMultiPartFormData;
    FOwned: Boolean;
    FFormFieldExArray: TFormFieldExArray;
    FMultiPartEnd: TBytes;
    FSize, FPosition, FEndPos: Int64;

    procedure _Init;
    function _GetFiledIndexByOffset(const AOffset: Int64): Integer;
  public
    constructor Create(const AMultiPartFormData: THttpMultiPartFormData;
      const AOwned: Boolean = False); reintroduce;
    destructor Destroy; override;

    /// <summary>스트림 위치부터 ACount 바이트까지 읽어 ABuffer 에 채웁니다. 실제로 채운 바이트 수를 반환하며, 끝에 도달하면 0 을 반환합니다.</summary>
    function Read(var ABuffer; ACount: Longint): Longint; override;
    /// <summary>스트림 위치를 옮기고 새 위치를 반환합니다. 음수 위치는 -1 로, 전체 크기를 넘는 위치는 전체 크기로 맞춥니다.</summary>
    function Seek(const AOffset: Int64; AOrigin: TSeekOrigin): Int64; override;

    /// <summary>읽어올 원본 MultiPart 데이터 객체입니다.</summary>
    property MultiPartFormData: THttpMultiPartFormData read FMultiPartFormData;
  end;

  TSessionsBase = class;
  ISessions = interface;

  /// <summary>
  ///   Session 멤버 인터페이스
  /// </summary>
  ISession = interface
  ['{A3D525A1-C534-4CE6-969B-53C5B8CB77C3}']
    function GetOwner: ISessions;

    /// <summary>Session ID 를 반환합니다.</summary>
    function GetSessionID: string;
    /// <summary>생성 시간을 반환합니다.</summary>
    function GetCreateTime: TDateTime;
    /// <summary>마지막 접근 시간을 반환합니다.</summary>
    function GetLastAccessTime: TDateTime;
    /// <summary>만료 시간(초)을 반환합니다.</summary>
    function GetExpiryTime: Integer;
    /// <summary>AName 키의 값을 반환합니다.</summary>
    function GetValue(const AName: string): string;
    /// <summary>Session ID 를 설정합니다.</summary>
    procedure SetSessionID(const ASessionID: string);
    /// <summary>생성 시간을 설정합니다.</summary>
    procedure SetCreateTime(const ACreateTime: TDateTime);
    /// <summary>마지막 접근 시간을 설정합니다.</summary>
    procedure SetLastAccessTime(const ALastAccessTime: TDateTime);
    /// <summary>만료 시간(초)을 설정합니다.</summary>
    procedure SetExpiryTime(const Value: Integer);
    /// <summary>AName 키에 값을 저장합니다.</summary>
    procedure SetValue(const AName, AValue: string);

    /// <summary>
    ///   마지막 접근 시간을 갱신합니다
    /// </summary>
    procedure Touch;

    /// <summary>
    ///   만료되었는지 여부
    /// </summary>
    function Expired: Boolean;

    /// <summary>
    ///   부모 컨테이너
    /// </summary>
    property Owner: ISessions read GetOwner;

    /// <summary>
    ///   Session ID
    /// </summary>
    property SessionID: string read GetSessionID write SetSessionID;

    /// <summary>
    ///   생성 시간
    /// </summary>
    property CreateTime: TDateTime read GetCreateTime write SetCreateTime;

    /// <summary>
    ///   마지막 접근 시간
    /// </summary>
    property LastAccessTime: TDateTime read GetLastAccessTime write SetLastAccessTime;

    /// <summary>
    ///   Session 만료 시간(초)
    /// </summary>
    /// <remarks>
    ///   <list type="bullet">
    ///     <item>
    ///       값이 0보다 클 때, Session이 설정값(초)을 초과하여 사용되지 않으면 해제됩니다;
    ///     </item>
    ///     <item>
    ///       값이 0일 때, 부모 컨테이너의 타임아웃 설정을 사용합니다
    ///     </item>
    ///     <item>
    ///       값이 0보다 작을 때, Session이 생성된 후 계속 유효합니다
    ///     </item>
    ///   </list>
    /// </remarks>
    property ExpiryTime: Integer read GetExpiryTime write SetExpiryTime;

    /// <summary>
    ///   Session은 KEY-VALUE 구조의 데이터이며, 이 속성은 그 안의 멤버 값에 접근하는 데 사용됩니다
    /// </summary>
    property Values[const AName: string]: string read GetValue write SetValue; default;
  end;

  /// <summary>Session 공통 기반 클래스입니다. 식별자·시간·만료 처리를 담당하고, 값 저장과 get/set 구현은 파생 클래스가 맡습니다.</summary>
  TSessionBase = class abstract(TInterfacedObject, ISession)
  private
    FOwner: TSessionsBase;
  protected
    function GetOwner: ISessions;
    function GetSessionID: string; virtual; abstract;
    function GetCreateTime: TDateTime; virtual; abstract;
    function GetLastAccessTime: TDateTime; virtual; abstract;
    function GetExpiryTime: Integer; virtual; abstract;
    function GetValue(const AName: string): string; virtual; abstract;
    procedure SetSessionID(const ASessionID: string); virtual; abstract;
    procedure SetCreateTime(const ACreateTime: TDateTime); virtual; abstract;
    procedure SetLastAccessTime(const ALastAccessTime: TDateTime); virtual; abstract;
    procedure SetExpiryTime(const Value: Integer); virtual; abstract;
    procedure SetValue(const AName, AValue: string); virtual; abstract;
  public
    constructor Create(const AOwner: TSessionsBase; const ASessionID: string); virtual;

    /// <summary>마지막 접근 시간을 현재 시각으로 갱신합니다.</summary>
    procedure Touch; virtual;
    /// <summary>만료 시간이 지났는지 확인합니다. ExpiryTime 이 0 이하면 만료되지 않습니다.</summary>
    function Expired: Boolean; virtual;

    /// <summary>이 Session 을 담고 있는 컨테이너입니다.</summary>
    property Owner: ISessions read GetOwner;

    /// <summary>Session ID 입니다.</summary>
    property SessionID: string read GetSessionID write SetSessionID;
    /// <summary>생성 시간입니다.</summary>
    property CreateTime: TDateTime read GetCreateTime write SetCreateTime;
    /// <summary>마지막 접근 시간입니다.</summary>
    property LastAccessTime: TDateTime read GetLastAccessTime write SetLastAccessTime;
    /// <summary>만료 시간(초)입니다.</summary>
    property ExpiryTime: Integer read GetExpiryTime write SetExpiryTime;
    /// <summary>KEY-VALUE 값에 접근합니다.</summary>
    property Values[const AName: string]: string read GetValue write SetValue; default;
  end;

  /// <summary>사전(TDictionary) 기반 Session 구현입니다.</summary>
  TSession = class(TSessionBase)
  protected
    FSessionID: string;
    FCreateTime: TDateTime;
    FLastAccessTime: TDateTime;
    FExpire: Integer;
    FValues: TDictionary<string, string>;

    function GetSessionID: string; override;
    function GetCreateTime: TDateTime; override;
    function GetLastAccessTime: TDateTime; override;
    function GetExpiryTime: Integer; override;
    function GetValue(const AName: string): string; override;
    procedure SetSessionID(const ASessionID: string); override;
    procedure SetCreateTime(const ACreateTime: TDateTime); override;
    procedure SetLastAccessTime(const ALastAccessTime: TDateTime); override;
    procedure SetExpiryTime(const AValue: Integer); override;
    procedure SetValue(const AName, AValue: string); override;
  public
    constructor Create(const AOwner: TSessionsBase; const ASessionID: string); override;
    destructor Destroy; override;

    /// <summary>Session ID 입니다.</summary>
    property SessionID: string read GetSessionID write SetSessionID;
    /// <summary>생성 시간입니다.</summary>
    property CreateTime: TDateTime read GetCreateTime write SetCreateTime;
    /// <summary>마지막 접근 시간입니다.</summary>
    property LastAccessTime: TDateTime read GetLastAccessTime write SetLastAccessTime;
    /// <summary>KEY-VALUE 값에 접근합니다.</summary>
    property Values[const AName: string]: string read GetValue write SetValue; default;
  end;

  /// <summary>Session 생성에 쓰는 클래스 참조 타입입니다. TSessions.SessionClass 로 지정합니다.</summary>
  TSessionClass = class of TSessionBase;

  /// <summary>Session 검색/일괄삭제용 술어. True 를 반환하는 Session 이 대상이 됩니다.</summary>
  TSessionPredicate = reference to function(const ASession: ISession): Boolean;

  /// <summary>Session 라이프사이클 이벤트(추가/삭제/만료) 콜백.</summary>
  TSessionEvent = reference to procedure(const ASession: ISession);

  /// <summary>
  ///   Session 관리 인터페이스
  /// </summary>
  ISessions = interface
  ['{5187CA76-4CC4-4986-B67B-BC3E76D6CD74}']
    function GetEnumerator: TEnumerator<ISession>;

    /// <summary>Session 생성에 쓸 클래스를 반환합니다.</summary>
    function GetSessionClass: TSessionClass;
    /// <summary>Session 개수를 반환합니다.</summary>
    function GetCount: Integer;
    /// <summary>순번 AIndex 의 Session 을 반환합니다.</summary>
    function GetItem(const AIndex: Integer): ISession;
    /// <summary>ID 에 해당하는 Session 을 반환합니다.</summary>
    function GetSession(const ASessionID: string): ISession;
    /// <summary>기본 만료 시간(초)을 반환합니다.</summary>
    function GetExpiryTime: Integer;
    /// <summary>Session 추가 이벤트 핸들러를 반환합니다.</summary>
    function GetOnSessionAdded: TSessionEvent;
    /// <summary>Session 만료 이벤트 핸들러를 반환합니다.</summary>
    function GetOnSessionExpired: TSessionEvent;
    /// <summary>Session 삭제 이벤트 핸들러를 반환합니다.</summary>
    function GetOnSessionRemoved: TSessionEvent;
    /// <summary>Session 생성에 쓸 클래스를 설정합니다.</summary>
    procedure SetSessionClass(const Value: TSessionClass);
    /// <summary>기본 만료 시간(초)을 설정합니다.</summary>
    procedure SetExpiryTime(const Value: Integer);
    /// <summary>Session 추가 이벤트 핸들러를 설정합니다.</summary>
    procedure SetOnSessionAdded(const AValue: TSessionEvent);
    /// <summary>Session 만료 이벤트 핸들러를 설정합니다.</summary>
    procedure SetOnSessionExpired(const AValue: TSessionEvent);
    /// <summary>Session 삭제 이벤트 핸들러를 설정합니다.</summary>
    procedure SetOnSessionRemoved(const AValue: TSessionEvent);

    /// <summary>
    ///   쓰기 시작(스레드 동기화용)
    /// </summary>
    procedure BeginWrite;

    /// <summary>
    ///   쓰기 종료(스레드 동기화용)
    /// </summary>
    procedure EndWrite;

    /// <summary>
    ///   읽기 시작(스레드 동기화용)
    /// </summary>
    procedure BeginRead;

    /// <summary>
    ///   읽기 종료(스레드 동기화용)
    /// </summary>
    procedure EndRead;

    /// <summary>
    ///   새 Session ID를 생성합니다
    /// </summary>
    function NewSessionID: string;

    /// <summary>
    ///   지정된 ID의 Session이 존재하는지 확인합니다
    /// </summary>
    /// <param name="ASessionID">
    ///   Session ID
    /// </param>
    /// <param name="ASession">
    ///   지정된 Session이 존재하면 인스턴스를 이 파라미터에 저장합니다
    /// </param>
    function ExistsSession(const ASessionID: string; var ASession: ISession): Boolean; overload;

    /// <summary>
    ///   지정된 ID의 Session이 존재하는지 확인합니다
    /// </summary>
    /// <param name="ASessionID">
    ///   Session ID
    /// </param>
    function ExistsSession(const ASessionID: string): Boolean; overload;

    /// <summary>
    ///   Session을 새로 추가합니다
    /// </summary>
    /// <param name="ASessionID">
    ///   Session ID
    /// </param>
    /// <returns>
    ///   Session 인스턴스
    /// </returns>
    function AddSession(const ASessionID: string): ISession; overload;

    /// <summary>
    ///   Session을 새로 추가합니다
    /// </summary>
    /// <returns>
    ///   Session 인스턴스
    /// </returns>
    function AddSession: ISession; overload;

    /// <summary>
    ///   Session을 새로 추가합니다
    /// </summary>
    /// <param name="ASessionID">
    ///   Session ID
    /// </param>
    /// <param name="ASession">
    ///   Session 인스턴스
    /// </param>
    procedure AddSession(const ASessionID: string; ASession: ISession); overload;

    /// <summary>
    ///   Session을 삭제합니다
    /// </summary>
    /// <param name="ASession">
    ///   Session 객체
    /// </param>
    procedure RemoveSession(const ASession: ISession); overload;

    /// <summary>
    ///   Session을 삭제합니다
    /// </summary>
    /// <param name="ASessionID">
    ///   Session ID
    /// </param>
    procedure RemoveSession(const ASessionID: string); overload;

    /// <summary>
    ///   Session을 일괄 삭제합니다
    /// </summary>
    /// <param name="ASessions">
    ///   Session 객체 데이터
    /// </param>
    procedure RemoveSessions(const ASessions: TArray<ISession>);

    /// <summary>
    ///   모든 Session을 제거합니다
    /// </summary>
    procedure Clear;

    /// <summary>
    ///   지정된 ID의 Session을 조회합니다. Sessions[id] 와 달리 없으면 새로 만들지 않고 False 를 반환합니다.
    /// </summary>
    /// <param name="ASessionID">Session ID</param>
    /// <param name="ASession">존재하면 인스턴스가 저장됩니다(없으면 nil)</param>
    /// <returns>존재 여부</returns>
    function TryGetSession(const ASessionID: string; out ASession: ISession): Boolean;

    /// <summary>
    ///   현재 Session 들의 락-안전 스냅샷 배열을 반환합니다(이후 컨테이너 변경과 무관하게 순회 가능).
    /// </summary>
    function ToArray: TArray<ISession>;

    /// <summary>
    ///   술어를 만족하는 첫 번째 Session 을 반환합니다(없으면 nil).
    /// </summary>
    /// <param name="APredicate">검색 조건</param>
    function Find(const APredicate: TSessionPredicate): ISession;

    /// <summary>
    ///   술어를 만족하는 모든 Session 을 반환합니다.
    /// </summary>
    /// <param name="APredicate">검색 조건</param>
    function FindAll(const APredicate: TSessionPredicate): TArray<ISession>;

    /// <summary>
    ///   특정 Values 멤버가 지정 값과 일치하는 모든 Session 을 반환합니다(예: 'userId'='123').
    /// </summary>
    /// <param name="AName">Values 키</param>
    /// <param name="AValue">비교할 값</param>
    function FindByValue(const AName, AValue: string): TArray<ISession>;

    /// <summary>
    ///   술어를 만족하는 Session 을 모두 삭제하고 삭제된 개수를 반환합니다(예: 한 사용자의 모든 세션 강제 종료).
    /// </summary>
    /// <param name="APredicate">삭제 조건</param>
    /// <returns>삭제된 Session 개수</returns>
    function RemoveWhere(const APredicate: TSessionPredicate): Integer;

    /// <summary>
    ///   Session 클래스
    /// </summary>
    property SessionClass: TSessionClass read GetSessionClass write SetSessionClass;

    /// <summary>
    ///   Session 개수
    /// </summary>
    property Count: Integer read GetCount;

    /// <summary>
    ///   지정된 순번의 Session을 가져오며, 존재하지 않으면 nil을 반환합니다
    /// </summary>
    property Items[const AIndex: Integer]: ISession read GetItem;

    /// <summary>
    ///   지정된 ID의 Session을 가져오며, 존재하지 않으면 새로 생성합니다
    /// </summary>
    /// <param name="ASessionID">
    ///   Session ID
    /// </param>
    property Sessions[const ASessionID: string]: ISession read GetSession; default;

    /// <summary>
    ///   Session 만료 시간(초)
    /// </summary>
    /// <remarks>
    ///   <list type="bullet">
    ///     <item>
    ///       값이 0보다 클 때, Session이 설정값(초)을 초과하여 사용되지 않으면 해제됩니다;
    ///     </item>
    ///     <item>
    ///       값이 0 이하일 때, Session이 생성된 후 계속 유효합니다
    ///     </item>
    ///   </list>
    /// </remarks>
    property ExpiryTime: Integer read GetExpiryTime write SetExpiryTime;

    /// <summary>새 Session 이 추가될 때 발생(Sessions[id] 자동 생성 포함). 락 밖에서 호출됩니다.</summary>
    property OnSessionAdded: TSessionEvent read GetOnSessionAdded write SetOnSessionAdded;
    /// <summary>Session 이 삭제될 때 발생(만료 정리는 제외, OnSessionExpired 사용). 락 밖에서 호출됩니다.</summary>
    property OnSessionRemoved: TSessionEvent read GetOnSessionRemoved write SetOnSessionRemoved;
    /// <summary>Session 이 만료되어 자동 정리될 때 발생. 락 밖에서 호출됩니다.</summary>
    property OnSessionExpired: TSessionEvent read GetOnSessionExpired write SetOnSessionExpired;
  end;

  /// <summary>Session 컨테이너의 공통 기반 클래스입니다. 조회·추가·삭제 골격과 이벤트 발화를 제공하고, 저장소와 잠금은 파생 클래스가 구현합니다.</summary>
  TSessionsBase = class abstract(TInterfacedObject, ISessions)
  private
    FOnSessionAdded: TSessionEvent;
    FOnSessionExpired: TSessionEvent;
    FOnSessionRemoved: TSessionEvent;
  protected
    function GetSessionClass: TSessionClass; virtual; abstract;
    function GetCount: Integer; virtual; abstract;
    function GetItem(const AIndex: Integer): ISession; virtual; abstract;
    function GetSession(const ASessionID: string): ISession; virtual; abstract;
    function GetExpiryTime: Integer; virtual; abstract;
    function GetOnSessionAdded: TSessionEvent;
    function GetOnSessionExpired: TSessionEvent;
    function GetOnSessionRemoved: TSessionEvent;
    procedure SetSessionClass(const Value: TSessionClass); virtual; abstract;
    procedure SetExpiryTime(const Value: Integer); virtual; abstract;
    procedure SetOnSessionAdded(const AValue: TSessionEvent);
    procedure SetOnSessionExpired(const AValue: TSessionEvent);
    procedure SetOnSessionRemoved(const AValue: TSessionEvent);

    /// <summary>이벤트 발화 헬퍼. 파생 클래스가 변경을 마치고 락을 푼 뒤 호출한다.</summary>
    procedure DoSessionAdded(const ASession: ISession);
    procedure DoSessionExpired(const ASession: ISession);
    procedure DoSessionRemoved(const ASession: ISession);
  public
    function GetEnumerator: TEnumerator<ISession>; virtual; abstract;

    /// <summary>쓰기 잠금을 얻습니다(파생 클래스가 구현).</summary>
    procedure BeginWrite; virtual; abstract;
    /// <summary>쓰기 잠금을 해제합니다.</summary>
    procedure EndWrite; virtual; abstract;

    /// <summary>읽기 잠금을 얻습니다(파생 클래스가 구현).</summary>
    procedure BeginRead; virtual; abstract;
    /// <summary>읽기 잠금을 해제합니다.</summary>
    procedure EndRead; virtual; abstract;

    /// <summary>새 Session ID 를 생성합니다.</summary>
    function NewSessionID: string; virtual; abstract;
    /// <summary>ID 에 해당하는 Session 이 있으면 ASession 에 담고 True 를 반환합니다.</summary>
    function ExistsSession(const ASessionID: string; var ASession: ISession): Boolean; overload; virtual; abstract;
    /// <summary>ID 의 Session 이 있는지 확인합니다.</summary>
    function ExistsSession(const ASessionID: string): Boolean; overload; virtual;
    /// <summary>ID 로 새 Session 을 만들어 추가하고 반환합니다. 만료 시간은 컨테이너 기본값을 따릅니다.</summary>
    function AddSession(const ASessionID: string): ISession; overload; virtual;
    /// <summary>새 ID 로 Session 을 만들어 추가하고 반환합니다.</summary>
    function AddSession: ISession; overload;
    /// <summary>이미 만든 Session 을 ID 로 추가합니다.</summary>
    procedure AddSession(const ASessionID: string; ASession: ISession); overload; virtual; abstract;

    /// <summary>지정한 Session 들을 제거합니다.</summary>
    procedure RemoveSessions(const ASessions: TArray<ISession>); virtual; abstract;
    /// <summary>지정한 Session 을 제거합니다.</summary>
    procedure RemoveSession(const ASession: ISession); overload; virtual;
    /// <summary>ID 의 Session 을 제거합니다. 없으면 아무 일도 하지 않습니다.</summary>
    procedure RemoveSession(const ASessionID: string); overload; virtual;

    /// <summary>모든 Session 을 제거합니다.</summary>
    procedure Clear; virtual; abstract;

    // ISessions 정교화 — ToArray 스냅샷 위에서 동작하는 기본 구현(파생이 필요시 override).
    /// <summary>ID 의 Session 을 조회합니다. 없으면 만들지 않고 False 를 반환합니다.</summary>
    function TryGetSession(const ASessionID: string; out ASession: ISession): Boolean; virtual;
    /// <summary>현재 Session 들의 스냅샷 배열을 반환합니다.</summary>
    function ToArray: TArray<ISession>; virtual;
    /// <summary>조건에 맞는 첫 Session 을 반환합니다. 없으면 nil 입니다.</summary>
    /// <remarks>
    ///   스냅샷 위에서 조건을 평가하므로, 조건 안에서 컨테이너를 수정해도 안전합니다.
    /// </remarks>
    function Find(const APredicate: TSessionPredicate): ISession; virtual;
    /// <summary>조건에 맞는 모든 Session 을 배열로 반환합니다.</summary>
    function FindAll(const APredicate: TSessionPredicate): TArray<ISession>; virtual;
    /// <summary>AName 키의 값이 AValue 와 같은 Session 들을 배열로 반환합니다.</summary>
    function FindByValue(const AName, AValue: string): TArray<ISession>; virtual;
    /// <summary>조건에 맞는 Session 들을 제거하고, 대상으로 잡힌 Session 수를 반환합니다.</summary>
    function RemoveWhere(const APredicate: TSessionPredicate): Integer; virtual;

    /// <summary>Session 생성에 쓸 클래스입니다.</summary>
    property SessionClass: TSessionClass read GetSessionClass write SetSessionClass;
    /// <summary>Session 개수입니다(읽기 전용).</summary>
    property Count: Integer read GetCount;
    /// <summary>순번으로 Session 에 접근합니다.</summary>
    property Items[const AIndex: Integer]: ISession read GetItem;
    /// <summary>ID 로 Session 에 접근합니다.</summary>
    /// <remarks>
    ///   주의: TSessions 에서는 없는 ID 를 읽으면 새 Session 을 만들어 돌려줍니다.
    /// </remarks>
    property Sessions[const ASessionID: string]: ISession read GetSession; default;
    /// <summary>새 Session 에 적용할 기본 만료 시간(초)입니다.</summary>
    property ExpiryTime: Integer read GetExpiryTime write SetExpiryTime;
    /// <summary>Session 이 추가된 뒤 발생하는 이벤트입니다.</summary>
    property OnSessionAdded: TSessionEvent read GetOnSessionAdded write SetOnSessionAdded;
    /// <summary>Session 이 제거된 뒤 발생하는 이벤트입니다.</summary>
    property OnSessionRemoved: TSessionEvent read GetOnSessionRemoved write SetOnSessionRemoved;
    /// <summary>Session 이 만료되어 정리될 때 발생하는 이벤트입니다.</summary>
    property OnSessionExpired: TSessionEvent read GetOnSessionExpired write SetOnSessionExpired;
  end;

  /// <summary>메모리 기반 Session 컨테이너입니다.</summary>
  /// <remarks>
  ///   ExpiryTime 이 0보다 크면 1분마다 만료된 Session 을 정리하는 백그라운드 스레드가 돌아갑니다.
  ///   주의: 기본 ExpiryTime 은 1800초(30분), 기본 MaxSessions 는 100000 이다. 0 으로 두면 끝없이
  ///   쌓이므로 그렇게 쓰려면 명시적으로 정한다.
  /// </remarks>
  TSessions = class(TSessionsBase)
  public const
    DEFAULT_EXPIRY_SECONDS = 1800;
    DEFAULT_MAX_SESSIONS = 100000;
  private
    FNewGUIDFunc: TFunc<string>;
    FLocker: IReadWriteLock;
    FSessionClass: TSessionClass;
    FExpire: Integer;
    FMaxSessions: Integer;
    FShutdown, FExpiredProcRunning: Boolean;
    FWake: TEvent;

    procedure _ClearExpiredSessions;
    // 쓰기 잠금 안에서 부른다 — 가장 오래 쓰지 않은 Session 하나를 꺼낸다(상한에 닿았을 때)
    function _EvictOldestLocked: ISession;
  protected
    FSessions: TDictionary<string, ISession>;

    function GetSessionClass: TSessionClass; override;
    function GetCount: Integer; override;
    function GetItem(const AIndex: Integer): ISession; override;
    function GetSession(const ASessionID: string): ISession; override;
    function GetExpiryTime: Integer; override;
    procedure SetSessionClass(const Value: TSessionClass); override;
    procedure SetExpiryTime(const Value: Integer); override;

    procedure BeforeClearExpiredSessions; virtual;
    function OnCheckExpiredSession(const ASession: ISession): Boolean; virtual;
    procedure AfterClearExpiredSessions; virtual;
    procedure CreateExpiredProcThread;
  public
    constructor Create(ANewGUIDFunc: TFunc<string>); overload; virtual;
    constructor Create; overload; virtual;
    destructor Destroy; override;

    function GetEnumerator: TEnumerator<ISession>; override;

    /// <summary>쓰기 잠금을 얻습니다.</summary>
    procedure BeginWrite; override;
    /// <summary>쓰기 잠금을 해제합니다.</summary>
    procedure EndWrite; override;

    /// <summary>읽기 잠금을 얻습니다.</summary>
    procedure BeginRead; override;
    /// <summary>읽기 잠금을 해제합니다.</summary>
    procedure EndRead; override;

    /// <summary>NewGUIDFunc 이 있으면 그것으로, 없으면 GUID 를 소문자로 만들어 새 ID 를 생성합니다.</summary>
    function NewSessionID: string; override;
    /// <summary>ID 의 Session 을 찾아 ASession 에 담습니다. 찾으면 접근 시간을 갱신합니다.</summary>
    /// <remarks>
    ///   주의: 찾을 때 접근 시간이 갱신되므로 만료가 그만큼 미뤄진다.
    /// </remarks>
    function ExistsSession(const ASessionID: string; var ASession: ISession): Boolean; override;
    /// <summary>Session 을 ID 로 등록합니다. 만료 시간이 0 이면 컨테이너 기본값을 적용하고, 등록 뒤 OnSessionAdded 를 발생시킵니다.</summary>
    procedure AddSession(const ASessionID: string; ASession: ISession); override;

    /// <summary>지정한 Session 들을 제거합니다. 실제로 제거된 Session 에만 OnSessionRemoved 가 발생합니다.</summary>
    procedure RemoveSessions(const ASessions: TArray<ISession>); override;

    /// <summary>모든 Session 을 제거합니다.</summary>
    /// <remarks>
    ///   주의: 개별 OnSessionRemoved 는 발생하지 않는다. 이벤트가 필요하면 RemoveWhere 를 쓴다.
    /// </remarks>
    procedure Clear; override;

    /// <summary>새 Session ID 를 만드는 함수입니다. nil 이면 GUID 를 사용합니다.</summary>
    property NewGUIDFunc: TFunc<string> read FNewGUIDFunc write FNewGUIDFunc;

    /// <summary>담아 둘 Session 수 상한. 닿으면 가장 오래 쓰지 않은 것을 내보낸다(OnSessionExpired). 0=제한 없음.</summary>
    property MaxSessions: Integer read FMaxSessions write FMaxSessions;
  end;

implementation

{$REGION 'uses'}
uses
  System.Crypt;
{$ENDREGION}

{ TNameValue }

constructor TNameValue.Create(const AName,
  AValue: string);
begin
  Name := AName;
  Value := AValue;
end;

{ TBaseParams.TEnumerator }

constructor TBaseParams.TEnumerator.Create(const AParams: TBaseParams);
begin
  FParams := AParams;
  FIndex := -1;
end;

function TBaseParams.TEnumerator.GetCurrent: TNameValue;
begin
  Result := FParams.Items[FIndex];
end;

function TBaseParams.TEnumerator.MoveNext: Boolean;
begin
  Inc(FIndex);
  Result := (FIndex < FParams.Count);
end;

{ TBaseParams }

constructor TBaseParams.Create;
begin
  // GetParamIndex 는 수동 SameText 선형탐색, Sort 는 자체 비교자를 생성하므로
  // 생성 시 비교자는 불필요(인스턴스마다 클로저 할당 낭비) → 기본 생성.
  FParams := TList<TNameValue>.Create;
end;

constructor TBaseParams.Create(const AEncodedParams: string);
begin
  Create;
  Decode(AEncodedParams, True);
end;

destructor TBaseParams.Destroy;
begin
  FreeAndNil(FParams);
  inherited;
end;

procedure TBaseParams.Add(const AName, AValue: string; ADupAllowed: Boolean);
begin
  if ADupAllowed then
    FParams.Add(TNameValue.Create(AName, AValue))
  else
    SetParam(AName, AValue);
end;

procedure TBaseParams.Add(const AEncodedParams: string);
begin
  Decode(AEncodedParams, False);
end;

procedure TBaseParams.Assign(const ASource: TBaseParams);
var
  LParamItem: TNameValue;
begin
  Clear;

  if (ASource = nil) or (ASource.Count <= 0) then Exit;

  for LParamItem in ASource do
    Add(LParamItem);
end;

procedure TBaseParams.Add(const AParamValue: TNameValue);
begin
  FParams.Add(AParamValue);
end;

procedure TBaseParams.Clear;
begin
  FParams.Clear;
end;

function TBaseParams.GetParamIndex(const AName: string): Integer;
var
  I: Integer;
begin
  for I := 0 to FParams.Count - 1 do
    if SameText(FParams[I].Name, AName) then Exit(I);
  Result := -1;
end;

function TBaseParams.CountParam(const AName: string): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to FParams.Count - 1 do
    if SameText(FParams[I].Name, AName) then Inc(Result);
end;

function TBaseParams.GetParamValue(const AName: string;
  out AValue: string): Boolean;
var
  I: Integer;
begin
  I := GetParamIndex(AName);
  if (I >= 0) then
  begin
    AValue := FParams[I].Value;
    Exit(True);
  end;

  AValue := '';
  Result := False;
end;

procedure TBaseParams.Remove(const AName: string);
var
  I: Integer;
begin
  I := GetParamIndex(AName);
  if (I >= 0) then
    FParams.Delete(I);
end;

procedure TBaseParams.Remove(AIndex: Integer);
begin
  FParams.Delete(AIndex);
end;

function TBaseParams.GetCount: Integer;
begin
  Result := FParams.Count;
end;

function TBaseParams.GetEnumerator: TEnumerator;
begin
  Result := TEnumerator.Create(Self);
end;

function TBaseParams.GetItem(AIndex: Integer): TNameValue;
begin
  Result := FParams.Items[AIndex];
end;

function TBaseParams.ExistsParam(const AName: string): Boolean;
begin
  Result := (GetParamIndex(AName) >= 0);
end;

function TBaseParams.GetParam(const AName: string): string;
var
  I: Integer;
begin
  I := GetParamIndex(AName);
  if (I >= 0) then
    Exit(FParams[I].Value);
  Result := '';
end;

procedure TBaseParams.SetItem(AIndex: Integer; const AValue: TNameValue);
begin
  FParams[AIndex] := AValue;
end;

procedure TBaseParams.SetParam(const AName, AValue: string);
var
  I: Integer;
  LItem: TNameValue;
begin
  I := GetParamIndex(AName);
  if (I >= 0) then
  begin
    LItem := FParams[I];
    LItem.Value := AValue;
    FParams[I] := LItem;
  end else
    FParams.Add(TNameValue.Create(AName, AValue));
end;

procedure TBaseParams.Sort(const AComparison: TNameValueComparison);
begin
  if Assigned(AComparison) then
    FParams.Sort(TNameValueComparer.Create(AComparison))
  else
    FParams.Sort(TNameValueComparer.Create(
      function(const Left, Right: TNameValue): Integer
      begin
        Result := CompareStr(Left.Name, Right.Name, TLocaleOptions.loInvariantLocale);
      end));
end;

{ THttpUrlParams }

constructor THttpUrlParams.Create;
begin
  inherited Create;

  // 주의: 이름도 인코딩한다 — 이름에 '&'·'=' 가 들어 있으면 그대로 내보낼 때 파라미터가 끼어든다.
  FEncodeName := True;
  FEncodeValue := True;
end;

function THttpUrlParams.Decode(const AEncodedParams: string; AClear: Boolean): Boolean;
var
  p, pEnd, q: PChar;
  LName, LValue: string;
  LSize: Integer;
begin
  if AClear then
    FParams.Clear;

  // WHATWG application/x-www-form-urlencoded 파싱: '&' 로 가르고 빈 조각은 버린다.
  // 조각 안의 <b>첫</b> '=' 만 이름과 값을 가른다 — 'a==b' 의 값은 '=b' 다.
  // 주의: '=' 를 여러 개 건너뛰지 않는다(값이 'b' 가 된다). 앞머리·연속 '&' 로 이름 빈 항목을 만들지 않는다.
  var LAdded := 0;
  p := PChar(AEncodedParams);
  pEnd := p + Length(AEncodedParams);
  while (p < pEnd) do
  begin
    if (p^ = '&') then
    begin
      Inc(p);
      Continue;
    end;

    q := p;
    LSize := 0;
    while (p < pEnd) and (p^ <> '=') and (p^ <> '&') do
    begin
      Inc(LSize);
      Inc(p);
    end;
    SetString(LName, q, LSize);
    LName := THttpUtils.UrlDecode(LName);

    LValue := '';
    if (p < pEnd) and (p^ = '=') then
    begin
      Inc(p);
      q := p;
      LSize := 0;
      while (p < pEnd) and (p^ <> '&') do
      begin
        Inc(LSize);
        Inc(p);
      end;
      SetString(LValue, q, LSize);
      LValue := THttpUtils.UrlDecode(LValue);
    end;

    Add(LName, LValue, True);   // 중복 허용(append) → 디코드 O(n) (중복검사 O(n²) 회피)
    Inc(LAdded);
  end;

  // 이번 호출이 무엇이든 읽었는가 — AClear=False 로 이어 붙일 때 기존 항목 수로 답하지 않는다.
  Result := (LAdded > 0);
end;

function THttpUrlParams.Encode: string;
var
  LSB: TStringBuilder;
  I: Integer;
begin
  LSB := TStringBuilder.Create;
  try
    for I := 0 to FParams.Count - 1 do
    begin
      if (I > 0) then LSB.Append('&');
      if FEncodeName then
        LSB.Append(THttpUtils.UrlEncode(FParams[I].Name))
      else
        LSB.Append(FParams[I].Name);
      LSB.Append('=');
      if FEncodeValue then
        LSB.Append(THttpUtils.UrlEncode(FParams[I].Value))
      else
        LSB.Append(FParams[I].Value);
    end;
    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

{ THttpHeader }

function THttpHeader.Decode(const AEncodedParams: string; AClear: Boolean): Boolean;
var
  p, pEnd, q: PChar;
  LName, LValue: string;
  LSize: Integer;
begin
  if AClear then
    FParams.Clear;

  var LAdded := 0;
  p := PChar(AEncodedParams);
  pEnd := p + Length(AEncodedParams);
  while (p < pEnd) do
  begin
    // 불필요한 #13#10을 건너뜁니다
    while (p < pEnd) and ((p^ = #13) or (p^ = #10)) do
      Inc(p);
    if (p >= pEnd) then Break;

    // 주의: 이름·값 모두 CR 과 LF 에서 끊는다. 값을 CR 에서만 끊으면 bare LF 뒤에 적은
    //   헤더(«X: a\nContent-Length: 5»)가 앞 헤더의 값 속에 숨는다 — 줄을 LF 로 가르는
    //   앞단과 해석이 갈리는 스머글링 통로다. 콜론 없는 줄은 헤더가 아니므로 버린다.
    q := p;
    LSize := 0;
    while (p < pEnd) and (p^ <> ':') and (p^ <> #13) and (p^ <> #10) do
    begin
      Inc(LSize);
      Inc(p);
    end;

    if (p >= pEnd) or (p^ <> ':') then
    begin
      Continue;
    end;

    SetLength(LName, LSize);
    Move(q^, Pointer(LName)^, LSize * SizeOf(Char));

    // 구분 콜론은 하나뿐이다 — 값이 ':' 로 시작할 수 있다(RFC 9110 §5.5). 앞뒤 OWS(SP·HTAB)는 값이 아니다.
    Inc(p);
    while (p < pEnd) and ((p^ = ' ') or (p^ = #9)) do
      Inc(p);

    q := p;
    LSize := 0;
    while (p < pEnd) and (p^ <> #13) and (p^ <> #10) do
    begin
      Inc(LSize);
      Inc(p);
    end;
    SetLength(LValue, LSize);
    Move(q^, Pointer(LValue)^, LSize * SizeOf(Char));

    // 주의: obs-fold(다음 줄이 SP·HTAB 로 시작)는 앞 값의 이어짐이다 — 버리면 값이 잘리고, 따로 읽으면
    //   이어짐 줄이 엉뚱한 헤더가 된다. RFC 9112 §5.2 대로 SP 하나로 이어 붙인다(요청은 파서가 먼저 400 으로 거절한다).
    while (p < pEnd) do
    begin
      var LNext := p;
      if (LNext^ = #13) then
      begin
        Inc(LNext);
      end;
      if (LNext < pEnd) and (LNext^ = #10) then
      begin
        Inc(LNext);
      end;
      if (LNext >= pEnd) or ((LNext^ <> ' ') and (LNext^ <> #9)) then
      begin
        Break;
      end;

      p := LNext;
      while (p < pEnd) and ((p^ = ' ') or (p^ = #9)) do
        Inc(p);
      q := p;
      LSize := 0;
      while (p < pEnd) and (p^ <> #13) and (p^ <> #10) do
      begin
        Inc(LSize);
        Inc(p);
      end;
      var LMore: string;
      SetLength(LMore, LSize);
      if (LSize > 0) then
      begin
        Move(q^, Pointer(LMore)^, LSize * SizeOf(Char));
      end;
      LValue := LValue + ' ' + LMore;
    end;

    LValue := LValue.TrimRight([' ', #9]);
    Add(LName, LValue, True);   // 중복 허용(append) → 디코드 O(n) + 중복 헤더 보존(first-wins)
    Inc(LAdded);

    // 불필요한 #13#10을 건너뜁니다
    while (p < pEnd) and ((p^ = #13) or (p^ = #10)) do
      Inc(p);
  end;

  Result := (LAdded > 0);
end;

function THttpHeader.Encode: string;

  // 응답 헤더 인젝션(response splitting) 방어: 값/이름의 CR·LF 제거. 클린이면 무비용.
  function NoCRLF(const S: string): string;
  begin
    Result := S;
    if (Pos(#13, Result) > 0) or (Pos(#10, Result) > 0) then
    begin
      Result := StringReplace(Result, #13, '', [rfReplaceAll]);
      Result := StringReplace(Result, #10, '', [rfReplaceAll]);
    end;
  end;

var
  LSB: TStringBuilder;
  I: Integer;
begin
  LSB := TStringBuilder.Create;
  try
    for I := 0 to FParams.Count - 1 do
      LSB.Append(NoCRLF(FParams[I].Name)).Append(': ').Append(NoCRLF(FParams[I].Value)).Append(#13#10);
    LSB.Append(#13#10);
    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

{ TDelimitParams }

constructor TDelimitParams.Create(const ADelimiter: Char; const AUrlEncode: Boolean);
begin
  FDelimiter := ADelimiter;
  FUrlEncode := AUrlEncode;

  inherited Create;
end;

constructor TDelimitParams.Create(const AEncodedParams: string;
  const ADelimiter: Char; const AUrlEncode: Boolean);
begin
  FDelimiter := ADelimiter;
  FUrlEncode := AUrlEncode;

  inherited Create(AEncodedParams);
end;

function TDelimitParams.Decode(const AEncodedParams: string; AClear: Boolean): Boolean;
var
  p, pEnd, q: PChar;
  LName, LValue: string;
  LSize: Integer;
begin
  if AClear then
    FParams.Clear;

  var LAdded := 0;
  p := PChar(AEncodedParams);
  pEnd := p + Length(AEncodedParams);
  while (p < pEnd) do
  begin
    // 앞머리·연속 구분자와 공백은 항목이 아니다(이름 빈 항목을 만들지 않는다)
    if (p^ = FDelimiter) or (p^ = ' ') then
    begin
      Inc(p);
      Continue;
    end;

    q := p;
    LSize := 0;
    while (p < pEnd) and (p^ <> '=') and (p^ <> FDelimiter) do
    begin
      Inc(LSize);
      Inc(p);
    end;
    SetLength(LName, LSize);
    Move(q^, Pointer(LName)^, LSize * SizeOf(Char));
    // 이름과 값은 첫 '=' 하나로 가른다 — 값이 '=' 로 시작할 수 있다
    if (p < pEnd) and (p^ = '=') then
      Inc(p);

    q := p;
    LSize := 0;
    while (p < pEnd) and (p^ <> FDelimiter) do
    begin
      Inc(LSize);
      Inc(p);
    end;
    SetLength(LValue, LSize);
    Move(q^, Pointer(LValue)^, LSize * SizeOf(Char));
    if FUrlEncode then
      LValue := THttpUtils.UrlDecode(LValue);
    // 불필요한 구분자를 건너뜁니다
    while (p < pEnd) and ((p^ = FDelimiter) or (p^ = ' ')) do
      Inc(p);

    Add(LName, LValue);
    Inc(LAdded);
  end;

  Result := (LAdded > 0);
end;

function TDelimitParams.Encode: string;
var
  LSB: TStringBuilder;
  I: Integer;
  LValue: string;
begin
  LSB := TStringBuilder.Create;
  try
    for I := 0 to FParams.Count - 1 do
    begin
      if (I > 0) then LSB.Append(FDelimiter).Append(' ');
      LValue := FParams[I].Value;
      if FUrlEncode then
        LValue := THttpUtils.UrlEncode(LValue);
      LSB.Append(FParams[I].Name).Append('=').Append(LValue);
    end;
    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

{ TRequestCookies }

function TRequestCookies.Decode(const AEncodedParams: string; AClear: Boolean): Boolean;
var
  p, pEnd, q: PChar;
  LName, LValue: string;
  LSize: Integer;
begin
  if AClear then
    FParams.Clear;

  var LAdded := 0;
  p := PChar(AEncodedParams);
  pEnd := p + Length(AEncodedParams);
  while (p < pEnd) do
  begin
    // 앞머리·연속 ';' 와 공백은 쿠키가 아니다(이름 빈 항목을 만들지 않는다)
    if (p^ = ';') or (p^ = ' ') then
    begin
      Inc(p);
      Continue;
    end;

    q := p;
    LSize := 0;
    while (p < pEnd) and (p^ <> '=') and (p^ <> ';') do
    begin
      Inc(LSize);
      Inc(p);
    end;
    SetLength(LName, LSize);
    Move(q^, Pointer(LName)^, LSize * SizeOf(Char));
    // 이름과 값은 첫 '=' 하나로 가른다 — 쿠키 값에는 '=' 가 올 수 있다(RFC 6265 cookie-octet)
    if (p < pEnd) and (p^ = '=') then
      Inc(p);

    q := p;
    LSize := 0;
    while (p < pEnd) and (p^ <> ';') do
    begin
      Inc(LSize);
      Inc(p);
    end;
    SetLength(LValue, LSize);
    Move(q^, Pointer(LValue)^, LSize * SizeOf(Char));
    LValue := THttpUtils.UrlDecode(LValue);
    // 불필요한 ';'를 건너뜁니다
    while (p < pEnd) and ((p^ = ';') or (p^ = ' ')) do
      Inc(p);

    Add(LName, LValue, True);   // 중복 허용(append) → 디코드 O(n)
    Inc(LAdded);
  end;

  Result := (LAdded > 0);
end;

function TRequestCookies.Encode: string;
var
  LSB: TStringBuilder;
  I: Integer;
begin
  LSB := TStringBuilder.Create;
  try
    for I := 0 to FParams.Count - 1 do
    begin
      if (I > 0) then LSB.Append('; ');
      LSB.Append(FParams[I].Name).Append('=').Append(THttpUtils.UrlEncode(FParams[I].Value));
    end;
    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

{ TResponseCookie }

constructor TResponseCookie.Create(const AName, AValue: string;
  AMaxAge: Integer; const APath, ADomain: string; AHttpOnly, ASecure: Boolean;
  ASameSite: TSameSiteMode);
begin
  Self.Name := AName;
  Self.Value := AValue;
  Self.MaxAge := AMaxAge;
  Self.Path := APath;
  Self.Domain := ADomain;
  Self.HttpOnly := AHttpOnly;
  Self.Secure := ASecure;
  Self.SameSite := ASameSite;
end;

constructor TResponseCookie.Create(const ACookieData, ADomain: string);
var
  LHasMaxAge: Boolean;

  // 주의: 이 레코드에서 MaxAge 0 은 「세션 쿠키」, 음수는 「지금 지움」이다. 받은 Set-Cookie 의
  //   Max-Age<=0 과 지난 Expires 는 RFC 6265 §5.2.1·§5.2.2 대로 지움이라 -1 로 옮긴다.
  //   Max-Age 가 있으면 Expires 는 보지 않는다(순서와 무관).
  procedure SetExpires(const AValue: string);
  var
    LExpires: TDateTime;
    LSeconds: Int64;
  begin
    if LHasMaxAge then
    begin
      Exit;
    end;

    LExpires := THttpUtils.RFC1123_StrToDate(AValue);
    if (LExpires = 0) then
    begin
      Exit;
    end;

    LSeconds := Round((LExpires - TTimeZone.Local.ToUniversalTime(Now)) * SecsPerDay);
    if (LSeconds <= 0) then
    begin
      Self.MaxAge := -1;
    end
    else
    begin
      Self.MaxAge := Integer(Min(LSeconds, Int64(MaxInt)));
    end;
  end;

  procedure SetMaxAge(const AValue: string);
  var
    LMaxAge: Integer;
  begin
    if TryStrToInt(AValue, LMaxAge) then
    begin
      LHasMaxAge := True;
      if (LMaxAge <= 0) then
      begin
        Self.MaxAge := -1;
      end
      else
      begin
        Self.MaxAge := LMaxAge;
      end;
    end;
  end;

  procedure SetPath(const AValue: string);
  begin
    if (AValue = '') or (AValue[High(AValue)] <> '/') then
      Self.Path := AValue + '/'
    else
      Self.Path := AValue;
  end;

  procedure SetDomain(const AValue: string);
  begin
    if (AValue <> '') then
      Self.Domain := AValue;
  end;

var
  LValues: TArray<string>;
  I: Integer;
  LPos: Integer;
  LName: string;
  LValue: string;
begin
  // 주의: 레코드의 문자열 아닌 필드(MaxAge·HttpOnly·Secure·SameSite)는 저절로 0 이 되지 않는다 —
  //   헤더에 없는 속성이 스택에 남은 값으로 읽혔다(평문 응답의 쿠키가 Secure 로 보여 저장소가 버렸다).
  //   아무것도 읽지 못하고 나가는 경로도 있으므로 맨 먼저 비운다.
  Self := Default(TResponseCookie);

  LHasMaxAge := False;
  LValues := ACookieData.Split([Char(';')], Char('"'));
  if Length(LValues) = 0 then Exit;

  LPos := LValues[0].IndexOf(Char('='));
  if (LPos <= 0) then Exit;

  Self.Name := LValues[0].Substring(0, LPos).Trim;
  // 주의: 값은 받은 그대로 둔다(퍼센트 디코딩하지 않는다). 쿠키 값은 서버만 해석하는 불투명 바이트라
  //   클라이언트가 풀어 두면 되돌려 보낼 때 원래 값과 달라진다(%2B → + 가 서버에서 공백으로 읽힌다).
  Self.Value := LValues[0].Substring(LPos + 1).Trim;
  Self.Path := '/';
  Self.Domain := ADomain;

  for I := 1 to High(LValues) do
  begin
    LPos := LValues[I].IndexOf(Char('='));
    if LPos > 0 then
    begin
      LName := LValues[I].Substring(0, LPos).Trim;
      LValue := LValues[I].Substring(LPos + 1).Trim;
      if (LValue.Length > 1) and (LValue.Chars[0] = '"') and (LValue[High(LValue)] = '"') then
        LValue := LValue.Substring(1, LValue.Length - 2);
    end
    else
    begin
      LName := LValues[I].Trim;
      LValue := '';
    end;

    if SameText(LName, 'Max-Age') then
      SetMaxAge(LValue)
    else if SameText(LName, 'Expires') then
      SetExpires(LValue)
    else if SameText(LName, 'Path') then
      SetPath(LValue)
    else if SameText(LName, 'Domain') then
      SetDomain(LValue)
    else if SameText(LName, 'HttpOnly') then
      Self.HttpOnly := True
    else if SameText(LName, 'Secure') then
      Self.Secure := True;
  end;
end;

function TResponseCookie.Encode: string;

  // CRLF injection 방어(Set-Cookie 도 헤더 라인이므로 응답 분리에 노출).
  function Strip(const S: string): string;
  begin
    Result := S;
    if (Pos(#13, Result) > 0) or (Pos(#10, Result) > 0) or (Pos(#0, Result) > 0) then
    begin
      Result := StringReplace(Result, #13, '', [rfReplaceAll]);
      Result := StringReplace(Result, #10, '', [rfReplaceAll]);
      Result := StringReplace(Result, #0, '', [rfReplaceAll]);
    end;
  end;

begin
  Result := Strip(Self.Name) + '=' + THttpUtils.UrlEncode(Self.Value);

  // 주의: <> 0 이다. > 0 이면 DestroySession 이 넘기는 -1 을 통째로 버려
  //   로그아웃이 브라우저 쿠키를 지우지 못한다. 0 은 «브라우저 세션 쿠키»라는
  //   별도 계약이라 그대로 빠진다.
  if (Self.MaxAge <> 0) then
    Result := Result + '; Max-Age=' + Self.MaxAge.ToString;
  if (Self.Path <> '') then
    Result := Result + '; Path=' + Strip(Self.Path);
  if (Self.Domain <> '') then
    Result := Result + '; Domain=' + Strip(Self.Domain);
  if Self.HttpOnly then
    Result := Result + '; HttpOnly';
  if Self.Secure then
    Result := Result + '; Secure';

  case Self.SameSite of
    ssmStrict: Result := Result + '; SameSite=Strict';
    ssmLax:    Result := Result + '; SameSite=Lax';
    ssmNone:   Result := Result + '; SameSite=None';
  end;
end;

{ TFormField }

constructor TFormField.Create;
begin
  FValueOwned := True;
end;

destructor TFormField.Destroy;
begin
  FreeValue;

  inherited;
end;

procedure TFormField.FreeValue;
begin
  if FValueOwned and Assigned(FValue) then
    FreeAndNil(FValue);
end;

function TFormField.AsBytes: TBytes;
var
  LBufSize: Integer;
begin
  if (FValue = nil) or (FValue.Size <= 0) then Exit(nil);

  if (FValue is TBytesStream) then
  begin
    Result := TBytesStream(FValue).Bytes;
    SetLength(Result, FValue.Size);
  end else
  begin
    FValue.Position := 0;
    LBufSize := FValue.Size;
    SetLength(Result, LBufSize);
    FValue.ReadBuffer(Result, LBufSize);
  end;
end;

procedure TFormField.Assign(const ASource: TFormField);
begin
  FreeValue;

  if (ASource = nil) then Exit;

  FName := ASource.FName;
  FValueOwned := ASource.FValueOwned;
  FIsTempFile := ASource.FIsTempFile;
  FFileName := ASource.FFileName;
  FFilePath := ASource.FFilePath;
  FContentType := ASource.FContentType;
  FContentTransferEncoding := ASource.FContentTransferEncoding;

  if ASource.FValueOwned then
  begin
    if (FFilePath <> '') then
      FValue := TBufferedFileStream.Create(FFilePath, fmOpenRead or fmShareDenyNone)
    else
    begin
      FValue := TBytesStream.Create;
      FValue.CopyFrom(ASource.FValue, 0);
    end;
  end else
  begin
    FValue := ASource.FValue;
  end;
end;

function TFormField.AsString(AEncoding: TEncoding): string;
begin
  Result := TUtils.GetString(FValue, AEncoding);
end;

{ THttpMultiPartFormData.TEnumerator }

constructor THttpMultiPartFormData.TEnumerator.Create(
  const AList: TList<TFormField>);
begin
  inherited Create;
  FList := AList;
  FIndex := -1;
end;

function THttpMultiPartFormData.TEnumerator.GetCurrent: TFormField;
begin
  Result := FList[FIndex];
end;

function THttpMultiPartFormData.TEnumerator.MoveNext: Boolean;
begin
  Inc(FIndex);
  Result := (FIndex < FList.Count);
end;

{ THttpMultiPartFormData }

constructor THttpMultiPartFormData.Create;
begin
  FDecodeState := dsBoundary;
  FCurrentPartHeader := TMemoryStream.Create;
  FPartFields := TObjectList<TFormField>.Create(True);
  FAutoDeleteFiles := True;
end;

function THttpMultiPartFormData.Decode(
  const AStream: TStream): TFormDataDecodeResult;
const
  BUF_SIZE = 1024 * 32;
var
  LBuffer: array [0..BUF_SIZE - 1] of Byte;
  N: Integer;
begin
  while True do
  begin
    N := AStream.Read(LBuffer[0], BUF_SIZE);
    Result := Decode(@LBuffer[0], N);

    if (Result in [frComplete, frFailed])
      or (N < BUF_SIZE) then Exit;
  end;
end;

destructor THttpMultiPartFormData.Destroy;
begin
  Clear;
  FreeAndNil(FCurrentPartHeader);
  FreeAndNil(FPartFields);
  inherited;
end;

function THttpMultiPartFormData.AddField(const AField: TFormField): TFormField;
begin
  FPartFields.Add(AField);
  Result := AField;
end;

function THttpMultiPartFormData.AddField(const AFieldName: string;
  const AValue: TBytes): TFormField;
begin
  Result := TFormField.Create;
  Result.FName := AFieldName;
  Result.FValueOwned := True;
  Result.FValue := TBytesStream.Create(AValue);
  Result.FContentType := TMediaType.APPLICATION_OCTET_STREAM;

  FPartFields.Add(Result);
end;

function THttpMultiPartFormData.AddField(const AFieldName, AValue: string): TFormField;
begin
  Result := TFormField.Create;
  Result.FName := AFieldName;
  Result.FValueOwned := True;
  Result.FValue := TBytesStream.Create(TEncoding.UTF8.GetBytes(AValue));

  FPartFields.Add(Result);
end;

function THttpMultiPartFormData.AddFile(const AFieldName, AFileName: string;
  const AStream: TStream; const AOwned: Boolean): TFormField;
begin
  Result := TFormField.Create;
  Result.FName := AFieldName;
  Result.FFileName := AFileName;
  Result.FValueOwned := AOwned;
  Result.FValue := AStream;
  Result.FContentType := THttpUtils.GetFileMIMEType(AFileName);

  FPartFields.Add(Result);
end;

function THttpMultiPartFormData.AddFile(const AFieldName, AFileName: string): TFormField;
begin
  Result := AddFile(AFieldName,
    ExtractFileName(AFileName),
    TBufferedFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone),
    True);
  Result.FFilePath := AFileName;
end;

procedure THttpMultiPartFormData.Assign(const ASource: THttpMultiPartFormData);
var
  LSrcField, LNewField: TFormField;
begin
  Clear;

  Boundary := ASource.Boundary;

  for LSrcField in ASource do
  begin
    LNewField := TFormField.Create;
    LNewField.Assign(LSrcField);

    AddField(LNewField);
  end;
end;

function THttpMultiPartFormData.AsBytes(const AFieldName: string;
  out AValue: TBytes): Boolean;
var
  LField: TFormField;
begin
  Result := FindField(AFieldName, LField);
  if Result then
    AValue := LField.AsBytes
  else
    AValue := nil;
end;

function THttpMultiPartFormData.AsBytes(const AFieldName: string): TBytes;
begin
  AsBytes(AFieldName, Result);
end;

function THttpMultiPartFormData.AsStream(const AFieldName: string;
  out AValue: TStream): Boolean;
var
  LField: TFormField;
begin
  Result := FindField(AFieldName, LField);
  if Result then
  begin
    AValue := LField.Value;
    if (AValue.Size > 0) then
    AValue.Position := 0;
  end else
    AValue := nil;
end;

function THttpMultiPartFormData.AsStream(const AFieldName: string): TStream;
begin
  AsStream(AFieldName, Result);
end;

function THttpMultiPartFormData.AsString(const AFieldName: string;
  const AEncoding: TEncoding; out AValue: string): Boolean;
var
  LField: TFormField;
begin
  Result := FindField(AFieldName, LField);
  if Result then
    AValue := LField.AsString(AEncoding)
  else
    AValue := '';
end;

function THttpMultiPartFormData.AsString(const AFieldName: string;
  out AValue: string): Boolean;
begin
  Result := AsString(AFieldName, nil, AValue);
end;

function THttpMultiPartFormData.AsString(const AFieldName: string;
  const AEncoding: TEncoding): string;
begin
  AsString(AFieldName, AEncoding, Result);
end;

procedure THttpMultiPartFormData.Clear;
var
  LField: TFormField;
begin
  for LField in FPartFields do
  begin
    // 임시 파일은 항상 삭제하고, 그 외 파일은 AutoDeleteFiles 설정에 따라 삭제
    if (LField.FIsTempFile or FAutoDeleteFiles) then
    begin
      // 삭제 전에 스트림 핸들을 먼저 닫아야 파일 잠금이 해제됨
      LField.FreeValue;

      if (LField.FIsTempFile or FileExists(LField.FilePath)) then
        System.SysUtils.DeleteFile(LField.FilePath);
    end;
  end;

  FPartFields.Clear;
end;

function THttpMultiPartFormData.FindField(const AFieldName: string;
  out AField: TFormField): Boolean;
var
  I: Integer;
begin
  I := GetItemIndex(AFieldName);
  if (I >= 0) then
  begin
    AField := FPartFields[I];
    Exit(True);
  end;

  AField := nil;
  Result := False;
end;

function THttpMultiPartFormData.GetItem(AIndex: Integer): TFormField;
begin
  Result := FPartFields.Items[AIndex];
end;

function THttpMultiPartFormData.GetItemIndex(const AName: string): Integer;
var
  I: Integer;
begin
  for I := 0 to FPartFields.Count - 1 do
    if SameText(FPartFields[I].Name, AName) then Exit(I);
  Result := -1;
end;

function THttpMultiPartFormData.GetCount: Integer;
begin
  Result := FPartFields.Count;
end;

function THttpMultiPartFormData.GetDataSize: Int64;
var
  LPartField: TFormField;
begin
  Result := 0;
  for LPartField in FPartFields do
    if (LPartField.FValue <> nil) then
      Inc(Result, LPartField.FValue.Size);
end;

function THttpMultiPartFormData.GetEnumerator: TEnumerator;
begin
  Result := TEnumerator.Create(FPartFields);
end;

function THttpMultiPartFormData.GetField(const AName: string): TFormField;
var
  I: Integer;
begin
  I := GetItemIndex(AName);
  if (I >= 0) then
    Exit(FPartFields[I]);
  Result := nil;
end;

procedure THttpMultiPartFormData.InitWithBoundary(const ABoundary: string);
begin
  Clear;

  SetBoundary(ABoundary);

  FDecodeState := dsBoundary;
  FBoundaryIndex := 0;
  FPostBoundaryState := pbsStart;
  FHeaderEol := 0;
  FCurrentPartField := nil;
  FCurrentPartHeader.Clear;
end;

procedure THttpMultiPartFormData.Remove(AIndex: Integer);
begin
  FPartFields.Delete(AIndex);
end;

procedure THttpMultiPartFormData.Remove(const AFieldName: string);
var
  I: Integer;
begin
  I := GetItemIndex(AFieldName);
  if (I >= 0) then
    FPartFields.Delete(I);
end;

procedure THttpMultiPartFormData.SetBoundary(const AValue: string);
var
  I: Integer;
  C: Char;
begin
  if (FBoundary <> AValue) then
  begin
    FBoundary := AValue;
    FBoundary := FBoundary.Trim(['"']);

    // RFC 2046 §5.1.1 boundary 문자 검증: 1..70자, ASCII bcharsnospace 영역만.
    // 잘못된 boundary (CR/LF/NUL 포함) 가 들어오면 multipart 파서가 비정형 동작 →
    // 영원히 매칭 안 되거나 임시 파일이 쌓이는 메모리/디스크 폭주.
    if (Length(FBoundary) = 0) or (Length(FBoundary) > 70) then
      raise Exception.Create('multipart boundary length invalid (1..70 required)');
    for I := 1 to Length(FBoundary) do
    begin
      C := FBoundary[I];
      // RFC 2046 bcharsnospace = DIGIT / ALPHA / "'" / "(" / ")" / "+" / "_"
      //   / "," / "-" / "." / "/" / ":" / "=" / "?"
      // 단순화: 인쇄 가능 ASCII 0x21-0x7E 만 허용(CR/LF/NUL 등 차단).
      if (Ord(C) < $21) or (Ord(C) > $7E) then
        raise Exception.CreateFmt('multipart boundary contains forbidden char at %d', [I]);
    end;

    // 첫 번째 데이터 블록은 HTTP HEADER 바로 뒤에 이어지므로, 앞에 불필요한 #13#10이 없습니다
    FFirstBoundaryBytes := TEncoding.ANSI.GetBytes('--' + FBoundary);

    // 두 번째 이후의 데이터 블록은 Boundary 앞에 항상 #13#10이 있습니다
    FBoundaryBytes := TArrayHelper<Byte>.Concat([[13, 10], FFirstBoundaryBytes]);

    // 서문 안에서 첫 경계를 찾을 때 쓰는 KMP 실패 함수 — 경계가 '-' 로 시작하면
    // 단순 되감기(0 으로)로는 「---boundary」 같은 겹친 일치를 놓친다.
    SetLength(FFirstBoundaryFail, Length(FFirstBoundaryBytes));
    FFirstBoundaryFail[0] := 0;
    var LK := 0;
    for var LIdx := 1 to High(FFirstBoundaryBytes) do
    begin
      while (LK > 0) and (FFirstBoundaryBytes[LIdx] <> FFirstBoundaryBytes[LK]) do
      begin
        LK := FFirstBoundaryFail[LK - 1];
      end;

      if (FFirstBoundaryBytes[LIdx] = FFirstBoundaryBytes[LK]) then
      begin
        Inc(LK);
      end;

      FFirstBoundaryFail[LIdx] := LK;
    end;
  end;
end;

// RFC 5987 확장 값(charset'language'퍼센트 인코딩)을 푼다 — filename*=UTF-8''%ED%95%9C.txt
//   모르는 문자셋, 잘못된 %XX, 문자셋에 맞지 않는 바이트는 실패로 돌려준다(호출자가 일반 filename 을 쓴다).
function DecodeExtendedHeaderValue(const AValue: string; out ADecoded: string): Boolean;

  function HexDigit(const ADigit: Char; out ANibble: Integer): Boolean;
  begin
    case ADigit of
      '0'..'9': ANibble := Ord(ADigit) - Ord('0');
      'A'..'F': ANibble := Ord(ADigit) - Ord('A') + 10;
      'a'..'f': ANibble := Ord(ADigit) - Ord('a') + 10;
    else
      ANibble := 0;
      Exit(False);
    end;

    Result := True;
  end;

var
  LBytes: TBytes;
  LHigh, LLow: Integer;
begin
  ADecoded := '';

  var LCharsetEnd := AValue.IndexOf('''');
  if (LCharsetEnd <= 0) then
  begin
    Exit(False);
  end;

  var LLanguageEnd := AValue.IndexOf('''', LCharsetEnd + 1);
  if (LLanguageEnd < 0) then
  begin
    Exit(False);
  end;

  var LCharset := AValue.Substring(0, LCharsetEnd).Trim;
  var LEncoded := AValue.Substring(LLanguageEnd + 1);

  SetLength(LBytes, Length(LEncoded));
  var LCount := 0;
  var LAt := 1;
  while (LAt <= Length(LEncoded)) do
  begin
    var LChar := LEncoded[LAt];
    if (LChar = '%') then
    begin
      if (LAt + 2 > Length(LEncoded)) or not HexDigit(LEncoded[LAt + 1], LHigh)
        or not HexDigit(LEncoded[LAt + 2], LLow) then
      begin
        Exit(False);
      end;

      LBytes[LCount] := Byte(LHigh * 16 + LLow);
      Inc(LAt, 3);
    end
    else
    begin
      // 확장 값은 ASCII 로만 쓴다 — 그 밖의 글자는 퍼센트 인코딩되어 와야 한다
      if (LChar < ' ') or (LChar > '~') then
      begin
        Exit(False);
      end;

      LBytes[LCount] := Byte(Ord(LChar));
      Inc(LAt);
    end;

    Inc(LCount);
  end;

  SetLength(LBytes, LCount);

  if SameText(LCharset, 'UTF-8') then
  begin
    // 주의: 잘못된 UTF-8 을 대체 문자로 바꿔 받지 않는다 — 다시 바이트로 옮겨 같아야 바른 값이다.
    try
      ADecoded := TEncoding.UTF8.GetString(LBytes);
    except
      on EEncodingError do
      begin
        ADecoded := '';
        Exit(False);
      end;
    end;

    var LBack := TEncoding.UTF8.GetBytes(ADecoded);
    if (Length(LBack) <> LCount) or ((LCount > 0) and not CompareMem(@LBack[0], @LBytes[0], LCount)) then
    begin
      ADecoded := '';
      Exit(False);
    end;
  end
  else
  if SameText(LCharset, 'ISO-8859-1') then
  begin
    SetLength(ADecoded, LCount);
    for var I := 0 to LCount - 1 do
    begin
      ADecoded[I + 1] := Char(LBytes[I]);
    end;
  end
  else
  begin
    Exit(False);
  end;

  Result := True;
end;

// Content-Disposition 값에서 name·filename 매개변수를 읽는다(RFC 7578·6266).
//   - 매개변수 이름은 대소문자를 가리지 않는다. 같은 이름이 거듭 오면 처음 것을 쓴다.
//   - 값은 따옴표 문자열이거나 따옴표 없는 토큰이다. 따옴표 안의 ';'·'=' 는 값의 일부다.
//   - 따옴표 안에서는 \" 와 \\ 만 푼다. 그 밖의 '\' 는 글자 그대로 둔다 — 경로를 통째로 보내는
//     클라이언트의 «C:\dir\a.txt» 를 깨지 않는다.
//   - filename*(RFC 5987)이 바르게 풀리면 순서와 무관하게 filename 보다 앞선다.
// AHasFileName 은 filename 이나 filename* 이 있었는지다(값이 빈 글이어도 True).
procedure ParseContentDisposition(const AValue: string; out AName, AFileName: string;
  out AHasFileName: Boolean);
var
  LHasName, LHasPlain, LHasExtended: Boolean;
  LPlainFileName, LExtendedFileName, LDecoded: string;
begin
  AName := '';
  AFileName := '';
  LHasName := False;
  LHasPlain := False;
  LHasExtended := False;

  var LLength := Length(AValue);
  var LAt := 1;

  // 첫 조각은 처분 종류(form-data)다
  while (LAt <= LLength) and (AValue[LAt] <> ';') do
  begin
    Inc(LAt);
  end;

  while (LAt <= LLength) do
  begin
    Inc(LAt);   // ';'

    var LKeyStart := LAt;
    while (LAt <= LLength) and (AValue[LAt] <> '=') and (AValue[LAt] <> ';') do
    begin
      Inc(LAt);
    end;

    var LKey := Copy(AValue, LKeyStart, LAt - LKeyStart).Trim;
    var LText := '';

    if (LAt <= LLength) and (AValue[LAt] = '=') then
    begin
      Inc(LAt);
      while (LAt <= LLength) and ((AValue[LAt] = ' ') or (AValue[LAt] = #9)) do
      begin
        Inc(LAt);
      end;

      if (LAt <= LLength) and (AValue[LAt] = '"') then
      begin
        Inc(LAt);
        var LRunStart := LAt;
        while (LAt <= LLength) and (AValue[LAt] <> '"') do
        begin
          if (AValue[LAt] = '\') and (LAt < LLength) and ((AValue[LAt + 1] = '"') or (AValue[LAt + 1] = '\')) then
          begin
            LText := LText + Copy(AValue, LRunStart, LAt - LRunStart);
            Inc(LAt);
            LRunStart := LAt;
          end;

          Inc(LAt);
        end;

        LText := LText + Copy(AValue, LRunStart, LAt - LRunStart);

        // 닫는 따옴표와 다음 ';' 사이는 버린다
        while (LAt <= LLength) and (AValue[LAt] <> ';') do
        begin
          Inc(LAt);
        end;
      end
      else
      begin
        var LValueStart := LAt;
        while (LAt <= LLength) and (AValue[LAt] <> ';') do
        begin
          Inc(LAt);
        end;

        LText := Copy(AValue, LValueStart, LAt - LValueStart).Trim;
      end;
    end;

    if SameText(LKey, 'name') then
    begin
      if not LHasName then
      begin
        AName := LText;
        LHasName := True;
      end;
    end
    else
    if SameText(LKey, 'filename') then
    begin
      if not LHasPlain then
      begin
        LPlainFileName := LText;
        LHasPlain := True;
      end;
    end
    else
    if SameText(LKey, 'filename*') then
    begin
      if (not LHasExtended) and DecodeExtendedHeaderValue(LText, LDecoded) then
      begin
        LExtendedFileName := LDecoded;
        LHasExtended := True;
      end;
    end;
  end;

  AHasFileName := LHasPlain or LHasExtended;
  if LHasExtended then
  begin
    AFileName := LExtendedFileName;
  end
  else
  begin
    AFileName := LPlainFileName;
  end;
end;

function THttpMultiPartFormData.Decode(const ABuf: Pointer; ALen: Integer): TFormDataDecodeResult;
  function __NewFileID: string;
  begin
    Result := TUtils.GetGUID.ToLower;
  end;

  // Content-Disposition 이 없는 파트는 이름도 값도 정할 수 없다 — 실패로 돌려준다.
  function __InitFormFieldByHeader(AFormField: TFormField; const AHeader: string): Boolean;
  var
    LFieldHeader: THttpHeader;
    LContentDisposition: string;
    LName, LFileName: string;
    LHasFileName: Boolean;
  begin
    Result := False;

    LFieldHeader := THttpHeader.Create;
    try
      LFieldHeader.Decode(AHeader);
      LContentDisposition := LFieldHeader['Content-Disposition'];
      if (LContentDisposition = '') then
      begin
        Exit;
      end;

      AFormField.FContentType := LFieldHeader['Content-Type'];

      ParseContentDisposition(LContentDisposition, LName, LFileName, LHasFileName);
      AFormField.FName := LName;

      // Content-Type을 사용하여 파일로 저장해야 하는지 판단하는 것이 더 정확합니다
      // 프런트엔드가 스트림 방식으로 제출하는 경우, filename 속성을 전달하지 않을 수 있으며,
      // 이 경우 수신되는 AHeader는 다음과 같습니다:
      //   Content-Disposition: form-data; name="test_content"
      //   Content-Type: application/octet-stream
      // 이런 데이터도 파일로 저장할 수 있으며, 임의의 파일명을 할당해 주면 됩니다
      // 반면 일반 텍스트 데이터는 Content-Type이 없습니다:
      //   Content-Disposition: form-data; name="test_text"
      if (AFormField.FContentType <> '') then
      begin
        // filename 속성이 있는 헤더:
        //   Content-Disposition: form-data; name="content"; filename="test.json"
        //   Content-Type: application/json
        if LHasFileName then
        begin
          // 주의: 클라이언트가 준 이름은 경로를 담을 수 있다(«../../x»·«C:\x»). 마지막 조각만 남긴다 —
          //   이 값을 그대로 저장 경로에 쓰는 앱이 있으면 곧 경로 탈출이다. '/' 도 구분자로 본다.
          LFileName := LFileName.Replace('/', '\');
          LFileName := ExtractFileName(LFileName);
          for var LIdx := 1 to Length(LFileName) do
          begin
            if (LFileName[LIdx] < ' ') then
            begin
              LFileName[LIdx] := '_';
            end;
          end;

          AFormField.FFileName := LFileName;
          AFormField.FFilePath := THttpUtils.CombinePath(FStoragePath,
            __NewFileID + ExtractFileExt(AFormField.FFileName), PathDelim);
        end else
        begin
          AFormField.FFileName := __NewFileID + '.bin';
          AFormField.FFilePath := THttpUtils.CombinePath(FStoragePath,
            AFormField.FFileName, PathDelim);
        end;

        AFormField.FIsTempFile := True;
        { no storage folder given: the file goes to the current one }
        if FStoragePath <> '' then
          ForceDirectories(ExtractFilePath(AFormField.FFilePath));
        AFormField.FValue := TBufferedFileStream.Create(AFormField.FFilePath, fmCreate or fmShareDenyWrite);
      end else
        AFormField.FValue := TBytesStream.Create(nil);

      AFormField.FValueOwned := True;
      AFormField.FContentTransferEncoding := LFieldHeader['Content-Transfer-Encoding'];
    finally
      FreeAndNil(LFieldHeader);
    end;

    Result := True;
  end;
var
  C: Byte;
  I: Integer;
  P: PByte;
  LPartHeader: string;
  LRunStart: Integer;

  // 현재 버퍼에서 모아 둔 본문 구간 [LRunStart, AEnd) 를 파트에 쓴다.
  procedure __FlushRun(const AEnd: Integer);
  begin
    if (LRunStart >= 0) and (AEnd > LRunStart) then
    begin
      FCurrentPartField.FValue.Write(P[LRunStart], AEnd - LRunStart);
    end;

    LRunStart := -1;
  end;
begin
  if (FBoundaryBytes = nil) then Exit(frFailed);

  (*
   ***************************************
   ***** multipart/form-data 데이터 형식 *****
   ***************************************

  # 요청 헤더, 이것은 필수이며, Content-Type을 multipart/form-data로 지정하고 고유한 경계값을 지정해야 합니다
  Content-Type: multipart/form-data; boundary=${Boundary}

  # 요청 본문
  --${Boundary}
  Content-Disposition: form-data; name="name of file"
  Content-Type: application/octet-stream

  bytes of file
  --${Boundary}
  Content-Disposition: form-data; name="name of pdf"; filename="pdf-file.pdf"
  Content-Type: application/octet-stream

  bytes of pdf file
  --${Boundary}
  Content-Disposition: form-data; name="key"
  Content-Type: text/plain;charset=UTF-8

  text encoded in UTF-8
  --${Boundary}--
  *)

  P := ABuf;
  I := 0;
  LRunStart := -1;
  while (I < ALen) do
  begin
    C := P[I];
    case FDecodeState of
      // 첫 경계(--Boundary)를 찾는다. 그 앞은 서문(preamble)이라 버린다.
      dsBoundary:
        begin
          while (FBoundaryIndex > 0) and (C <> FFirstBoundaryBytes[FBoundaryIndex]) do
          begin
            FBoundaryIndex := FFirstBoundaryFail[FBoundaryIndex - 1];
          end;

          if (C = FFirstBoundaryBytes[FBoundaryIndex]) then
          begin
            Inc(FBoundaryIndex);
          end;

          if (FBoundaryIndex >= Length(FFirstBoundaryBytes)) then
          begin
            FDecodeState := dsDetect;
            FPostBoundaryState := pbsStart;
            FBoundaryIndex := 0;
          end;
        end;

      // 경계 바로 뒤: CRLF 면 다음 파트, '--' 면 끝. 그 밖의 바이트는 거부한다.
      // 주의: 두 후보를 각자 세다가 둘 다 0 일 때만 거부하면 «-X»·«\r-» 같은 변형이 지나간다.
      dsDetect:
        begin
          case FPostBoundaryState of
            pbsStart, pbsPadding:
              if (C = 13) then
                FPostBoundaryState := pbsCR
              else
              if (C = 32) or (C = 9) then
                FPostBoundaryState := pbsPadding
              else
              if (C = 45) and (FPostBoundaryState = pbsStart) then
                FPostBoundaryState := pbsDash
              else
                Exit(frFailed);

            pbsDash:
              if (C = 45) then
              begin
                // --Boundary-- : 끝. 뒤따르는 CRLF 와 에필로그는 dsEpilogue 가 받는다.
                FDecodeState := dsEpilogue;
                FPostBoundaryState := pbsTailCR;
                Exit(frComplete);
              end
              else
                Exit(frFailed);

            pbsCR:
              if (C = 10) then
              begin
                FCurrentPartHeader.Clear;
                FHeaderEol := 0;
                FDecodeState := dsPartHeader;
              end
              else
                Exit(frFailed);
          else
            Exit(frFailed);
          end;
        end;

      // 파트 헤더: 정확히 CRLFCRLF 로 끝난다. bare CR·LF 는 거부한다(HTTP 헤더와 같은 규칙).
      // 주의: CR 수와 LF 수를 따로 세면 «\r\r\n\n» 도 끝으로 받는다.
      dsPartHeader:
        begin
          case C of
            13:
              if (FHeaderEol = 0) or (FHeaderEol = 2) then
                Inc(FHeaderEol)
              else
                Exit(frFailed);
            10:
              if (FHeaderEol = 1) or (FHeaderEol = 3) then
                Inc(FHeaderEol)
              else
                Exit(frFailed);
          else
            if (FHeaderEol = 1) or (FHeaderEol = 3) then
              Exit(frFailed);
            FHeaderEol := 0;
          end;

          // 헤더 데이터를 캐시 스트림에 저장합니다. 헤더 최대 크기 제한(MAX_PART_HEADER)으로
          // 악의적인 거대 헤더가 메모리를 점유하는 것을 막습니다.
          FCurrentPartHeader.Write(C, 1);
          if (FCurrentPartHeader.Size > MAX_PART_HEADER) then Exit(frFailed);

          // 블록 헤더 종료 #13#10#13#10
          if (FHeaderEol = 4) then
          begin
            // 단일 요청당 파트 수 상한(디스크 폭주/임시 파일 누적 DoS 차단).
            if (FPartFields.Count >= MAX_PARTS) then
            begin
              Exit(frFailed);
            end;

            // 블록 헤더는 보통 UTF8 인코딩을 사용합니다
            LPartHeader := TUtils.GetString(FCurrentPartHeader.Memory, FCurrentPartHeader.Size - 4{#13#10#13#10});
            FCurrentPartHeader.Clear;
            FHeaderEol := 0;

            var LField := TFormField.Create;
            if not __InitFormFieldByHeader(LField, LPartHeader) then
            begin
              // 파일을 이미 열었을 수 있으므로 등록해 두어 Clear 가 지우게 한다
              if Assigned(LField.FValue) then
              begin
                FPartFields.Add(LField);
              end
              else
              begin
                LField.Free;
              end;

              Exit(frFailed);
            end;

            FCurrentPartField := LField;
            FPartFields.Add(FCurrentPartField);

            FDecodeState := dsPartData;
            FBoundaryIndex := 0;
          end;
        end;

      // 파트 본문: CRLF--Boundary 를 찾는다.
      // 주의: 경계 후보로 모아 둔 바이트는 늘 FBoundaryBytes 의 앞부분이므로 따로 보관하지 않는다.
      //   그리고 경계 문자에는 CR 이 없어(SetBoundary 가 검사) 새 일치는 CR 에서만 시작한다 —
      //   불일치가 나면 모아 둔 앞부분을 통째로 본문으로 돌려주고, 이 바이트가 CR 이면 다시
      //   1 부터 센다. 이 계산이 버퍼 경계에서 어긋나면 본문 바이트를 잃거나
      //   음수 길이로 Write 한다.
      dsPartData:
        begin
          if (C = FBoundaryBytes[FBoundaryIndex]) then
          begin
            if (FBoundaryIndex = 0) then
            begin
              __FlushRun(I);
            end;

            Inc(FBoundaryIndex);

            if (FBoundaryIndex >= Length(FBoundaryBytes)) then
            begin
              FCurrentPartField.FValue.Position := 0;
              FCurrentPartField := nil;
              FDecodeState := dsDetect;
              FPostBoundaryState := pbsStart;
              FBoundaryIndex := 0;
            end;
          end
          else
          begin
            if (FBoundaryIndex > 0) then
            begin
              FCurrentPartField.FValue.Write(FBoundaryBytes[0], FBoundaryIndex);
              FBoundaryIndex := 0;

              if (C = FBoundaryBytes[0]) then
              begin
                FBoundaryIndex := 1;
                Inc(I);
                Continue;
              end;
            end;

            if (LRunStart < 0) then
            begin
              LRunStart := I;
            end;
          end;
        end;

      // 닫는 경계 뒤: CRLF 한 번, 그 뒤(에필로그)는 버린다.
      dsEpilogue:
        begin
          case FPostBoundaryState of
            pbsTailCR:
              if (C = 13) then
                FPostBoundaryState := pbsTailLF
              else
                Exit(frFailed);
            pbsTailLF:
              if (C = 10) then
                FPostBoundaryState := pbsTailAny
              else
                Exit(frFailed);
          else
            // 에필로그는 뜻이 없다 — 남은 입력을 한 번에 넘긴다.
            Exit(frComplete);
          end;
        end;
    end;

    Inc(I);
  end;

  if (FDecodeState = dsPartData) then
  begin
    __FlushRun(ALen);
  end;

  if (FDecodeState = dsEpilogue) then
    Result := frComplete
  else
    Result := frContinue;
end;

{ THttpMultiPartFormStream.TFormFieldEx }

function THttpMultiPartFormStream.TFormFieldEx.DataSize: Int64;
begin
  if (Field <> nil) and (Field.Value <> nil) then
    Result := Field.Value.Size
  else
    Result := 0;
end;

function THttpMultiPartFormStream.TFormFieldEx.HeaderSize: Integer;
begin
  Result := Length(Header);
end;

function THttpMultiPartFormStream.TFormFieldEx.TotalSize: Int64;
begin
  Result := HeaderSize + DataSize;
end;

{ THttpMultiPartFormStream }

constructor THttpMultiPartFormStream.Create(
  const AMultiPartFormData: THttpMultiPartFormData; const AOwned: Boolean);
begin
  FMultiPartFormData := AMultiPartFormData;
  FOwned := AOwned;

  _Init;
end;

destructor THttpMultiPartFormStream.Destroy;
begin
  if FOwned and (FMultiPartFormData <> nil) then
    FreeAndNil(FMultiPartFormData);

  inherited;
end;

function THttpMultiPartFormStream.Read(var ABuffer; ACount: Longint): Longint;
var
  LReadCount, LRequestCount, LPos, LHeaderPos, LDataPos, LCount, LHeaderCount, LDataCount, LEndPos, LEndCount: Int64;
  LFieldIndex: Integer;
  LFieldEx: TFormFieldEx;
  P: PByte;
begin
  Result := 0;
  if (FPosition < 0) or (FPosition >= FSize) or (ACount <= 0) then Exit;

  // 실제로 더 읽을 수 있는 바이트 수를 계산합니다
  if (ACount + FPosition <= FSize) then
    LReadCount := ACount
  else
    LReadCount := FSize - FPosition;

  // 요청한 읽기 바이트 수를 기억해 두고, 실제로 생성한 바이트 수만 반환합니다
  LRequestCount := LReadCount;

  P := @ABuffer;

  {$region 'Field에서 데이터 읽기'}
  while (LReadCount > 0) do
  begin
    LFieldIndex := _GetFiledIndexByOffset(FPosition);
    if (LFieldIndex < 0) then Break;

    LFieldEx := FFormFieldExArray[LFieldIndex];

    // 읽을 데이터가 이 Field에서 갖는 오프셋을 계산합니다
    LPos := FPosition - LFieldEx.Offset;

    // 이 Field에서 몇 바이트를 읽어야 하는지 계산합니다
    LCount := Min(LFieldEx.TotalSize - LPos, LReadCount);

    // Header와 Data에서 각각 몇 바이트를 읽어야 하는지 계산합니다
    if (LPos < LFieldEx.HeaderSize) then
    begin
      LHeaderPos := LPos;
      LDataPos := 0;

      LHeaderCount := Min(LFieldEx.HeaderSize - LHeaderPos, LCount);
      LDataCount := LCount - LHeaderCount;
    end else
    begin
      LHeaderPos := -1;
      LDataPos := LPos - LFieldEx.HeaderSize;

      LHeaderCount := 0;
      LDataCount := LCount - LHeaderCount;
    end;

    // Header 읽기
    if (LHeaderCount > 0) then
    begin
      Move(LFieldEx.Header[LHeaderPos], P^, LHeaderCount);
      Inc(P, LHeaderCount);
      Dec(LReadCount, LHeaderCount);

      Seek(LHeaderCount, soCurrent);
    end;

    // Data 읽기
    if (LDataCount > 0) then
    begin
      LFieldEx.Field.Value.Position := LDataPos;
      LFieldEx.Field.Value.Read(P^, LDataCount);
      Inc(P, LDataCount);
      Dec(LReadCount, LDataCount);

      Seek(LDataCount, soCurrent);
    end;
  end;
  {$endregion}

  // 꼬리 부분에서 데이터를 읽습니다
  if (LReadCount > 0) then
  begin
    LEndPos := FPosition - FEndPos;
    LEndCount := Min(Length(FMultiPartEnd) - LEndPos, LReadCount);

    if (LEndCount > 0) then
    begin
      Move(FMultiPartEnd[LEndPos], P^, LEndCount);
      // Inc(P, LEndCount);   // 마지막 단계 — P 는 더 이상 사용되지 않음(H2077 회피)
      Dec(LReadCount, LEndCount);

      Seek(LEndCount, soCurrent);
    end;
  end;

  // 실제로 버퍼에 채운 바이트 수만 반환합니다(과다 보고 및 미초기화 데이터 방지)
  Result := LRequestCount - LReadCount;
end;

function THttpMultiPartFormStream.Seek(const AOffset: Int64;
  AOrigin: TSeekOrigin): Int64;
begin
  case AOrigin of
    soBeginning: FPosition := AOffset;
    soCurrent: Inc(FPosition, AOffset);
    soEnd: FPosition := FSize + AOffset;
  end;

  if (FPosition < 0) then
    FPosition := -1;

  if (FPosition > FSize) then
    FPosition := FSize;

  Result := FPosition;
end;

function THttpMultiPartFormStream._GetFiledIndexByOffset(
  const AOffset: Int64): Integer;
var
  LOffset: Int64;
  I: Integer;
begin
  Result := -1;
  if (AOffset < 0) or (AOffset >= FSize) then Exit;

  LOffset := 0;

  for I := 0 to High(FFormFieldExArray) do
  begin
    Inc(LOffset, FFormFieldExArray[I].TotalSize);
    if (AOffset < LOffset) then Exit(I);
  end;
end;

procedure THttpMultiPartFormStream._Init;
var
  I: Integer;
  LFormFieldEx: TFormFieldEx;
  LContentType, LPartHeaderStr: string;
  LPartHeaderBytes, LBoundary: TBytes;
  LOffset: Int64;
begin
  {
  --boundary_value
  Content-Disposition: form-data; name="text_field"

  This is a simple text field.

  --boundary_value
  Content-Disposition: form-data; name="binary_data"
  Content-Type: application/octet-stream

  [Binary data goes here]

  --boundary_value
  Content-Disposition: form-data; name="file_field"; filename="example.txt"
  Content-Type: text/plain

  Contents of the example.txt file.

  --boundary_value
  Content-Disposition: form-data; name="image"; filename="image.jpg"
  Content-Type: image/jpeg

  [Binary image data]

  --boundary_value--
  }
  // boundary를 확인하고, 없으면 생성합니다
  if (FMultiPartFormData.Boundary = '') then
  begin
    // 주의: 경계는 추측할 수 없어야 한다 — 본문(업로드 파일)에 같은 줄이 들어 있으면 파트가 잘린다.
    //   Random 은 시드가 시각이라 맞힐 수 있고, 매번 Randomize 하면 전역 RNG 도 흔든다.
    FMultiPartFormData.Boundary := '--DCSFormBoundary'
      + TUtils.BytesToHex(TCrypt.RandomBytes(16));
  end;

  // 종료 데이터
  FMultiPartEnd := TArrayHelper<Byte>.Concat([FMultiPartFormData.FBoundaryBytes, [45, 45, 13, 10]]);

  LOffset := 0;
  FSize := 0;
  FPosition := 0;

  {$region 'Field의 헤더 생성'}
  SetLength(FFormFieldExArray, FMultiPartFormData.Count);

  for I := 0 to FMultiPartFormData.Count - 1 do
  begin
    LFormFieldEx.Offset := LOffset;
    LFormFieldEx.Field := FMultiPartFormData.Items[I];

    if (I = 0) then
      LBoundary := FMultiPartFormData.FFirstBoundaryBytes
    else
      LBoundary := FMultiPartFormData.FBoundaryBytes;

    // 'Content-Disposition: form-data; name="%s"; filename="%s"'#13#10 +
    // 'Content-Type: %s'#13#10#13#10

    LContentType := LFormFieldEx.Field.ContentType;

    LPartHeaderStr := Format(
      'Content-Disposition: form-data; name="%s"', [
        LFormFieldEx.Field.Name
      ]);
    if (LFormFieldEx.Field.FileName <> '') then
    begin
      LPartHeaderStr := LPartHeaderStr
        + Format('; filename="%s"', [LFormFieldEx.Field.FileName]);

      if (LContentType = '') then
        LContentType := THttpUtils.GetFileMIMEType(LFormFieldEx.Field.FileName);
    end;
    LPartHeaderStr := LPartHeaderStr + #13#10;

    if (LContentType <> '') then
    begin
      LPartHeaderStr := LPartHeaderStr
        + Format('Content-Type: %s', [LContentType])
        + #13#10;
    end;
    LPartHeaderStr := LPartHeaderStr + #13#10;

    LPartHeaderBytes := TEncoding.UTF8.GetBytes(LPartHeaderStr);

    LFormFieldEx.Header := TArrayHelper<Byte>.Concat([
      LBoundary, [13, 10], LPartHeaderBytes]);

    Inc(FSize, LFormFieldEx.HeaderSize);
    Inc(FSize, LFormFieldEx.DataSize);
    Inc(LOffset, LFormFieldEx.TotalSize);

    FFormFieldExArray[I] := LFormFieldEx;
  end;
  {$endregion}

  FEndPos := LOffset;
  Inc(FSize, Length(FMultiPartEnd));
end;

{ TResponseCookies }

procedure TResponseCookies.AddOrSet(const AName, AValue: string;
  AMaxAge: Integer; const APath, ADomain: string; AHttpOnly, ASecure: Boolean;
  ASameSite: TSameSiteMode);
begin
  SetCookie(AName, TResponseCookie.Create(AName, AValue, AMaxAge, APath, ADomain,
    AHttpOnly, ASecure, ASameSite));
end;

function TResponseCookies.GetCookieIndex(const AName: string): Integer;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    if SameText(Items[I].Name, AName) then Exit(I);
  Result := -1;
end;

procedure TResponseCookies.Remove(const AName: string);
var
  I: Integer;
begin
  I := GetCookieIndex(AName);
  if (I >= 0) then
    inherited Delete(I);
end;

function TResponseCookies.GetCookie(const AName: string): TResponseCookie;
var
  I: Integer;
begin
  I := GetCookieIndex(AName);
  if (I >= 0) then
    Result := Items[I]
  else
  begin
    Result := TResponseCookie.Create(AName, '', 0);
    Add(Result);
  end;
end;

procedure TResponseCookies.SetCookie(const AName: string;
  const Value: TResponseCookie);
var
  I: Integer;
begin
  I := GetCookieIndex(AName);
  if (I >= 0) then
    Items[I] := Value
  else
    Add(Value);
end;

{ TSessionBase }

constructor TSessionBase.Create(const AOwner: TSessionsBase; const ASessionID: string);
var
  LNow: TDateTime;
begin
  LNow := Now;

  FOwner := AOwner;

  SetSessionID(ASessionID);
  SetCreateTime(LNow);
  SetLastAccessTime(LNow);
end;

function TSessionBase.Expired: Boolean;
begin
  Result := (ExpiryTime > 0) and (IncSecond(LastAccessTime, ExpiryTime) <= Now);
end;

function TSessionBase.GetOwner: ISessions;
begin
  Result := FOwner;
end;

procedure TSessionBase.Touch;
begin
  LastAccessTime := Now;
end;

{ TSession }

constructor TSession.Create(const AOwner: TSessionsBase; const ASessionID: string);
begin
  FValues := TDictionary<string, string>.Create;

  inherited Create(AOwner, ASessionID);
end;

destructor TSession.Destroy;
begin
  FreeAndNil(FValues);
  inherited;
end;

function TSession.GetCreateTime: TDateTime;
begin
  Result := FCreateTime;
end;

function TSession.GetExpiryTime: Integer;
begin
  Result := FExpire;
end;

function TSession.GetLastAccessTime: TDateTime;
begin
  Result := FLastAccessTime;
end;

function TSession.GetSessionID: string;
begin
  Result := FSessionID;
end;

function TSession.GetValue(const AName: string): string;
begin
  if not FValues.TryGetValue(AName, Result) then
    Result := '';
  FLastAccessTime := Now;
end;

procedure TSession.SetCreateTime(const ACreateTime: TDateTime);
begin
  FCreateTime := ACreateTime;
end;

procedure TSession.SetExpiryTime(const AValue: Integer);
begin
  FExpire := AValue;
end;

procedure TSession.SetLastAccessTime(const ALastAccessTime: TDateTime);
begin
  FLastAccessTime := ALastAccessTime;
end;

procedure TSession.SetSessionID(const ASessionID: string);
begin
  FSessionID := ASessionID;
end;

procedure TSession.SetValue(const AName, AValue: string);
begin
  if (AValue <> '') then
    FValues.AddOrSetValue(AName, AValue)
  else
    FValues.Remove(AName);
  FLastAccessTime := Now;
end;

{ TSessionsBase }

function TSessionsBase.AddSession(const ASessionID: string): ISession;
begin
  Result := GetSessionClass.Create(Self, ASessionID);
  Result.ExpiryTime := ExpiryTime;
  AddSession(ASessionID, Result);
end;

function TSessionsBase.AddSession: ISession;
begin
  Result := AddSession(NewSessionID);
end;

function TSessionsBase.ExistsSession(const ASessionID: string): Boolean;
var
  LStuff: ISession;
begin
  Result := ExistsSession(ASessionID, LStuff);
end;

procedure TSessionsBase.RemoveSession(const ASessionID: string);
var
  LSession: ISession;
begin
  if ExistsSession(ASessionID, LSession) then
    RemoveSession(LSession);
end;

procedure TSessionsBase.RemoveSession(const ASession: ISession);
begin
  RemoveSessions([ASession]);
end;

function TSessionsBase.GetOnSessionAdded: TSessionEvent;
begin
  Result := FOnSessionAdded;
end;

function TSessionsBase.GetOnSessionExpired: TSessionEvent;
begin
  Result := FOnSessionExpired;
end;

function TSessionsBase.GetOnSessionRemoved: TSessionEvent;
begin
  Result := FOnSessionRemoved;
end;

procedure TSessionsBase.SetOnSessionAdded(const AValue: TSessionEvent);
begin
  FOnSessionAdded := AValue;
end;

procedure TSessionsBase.SetOnSessionExpired(const AValue: TSessionEvent);
begin
  FOnSessionExpired := AValue;
end;

procedure TSessionsBase.SetOnSessionRemoved(const AValue: TSessionEvent);
begin
  FOnSessionRemoved := AValue;
end;

procedure TSessionsBase.DoSessionAdded(const ASession: ISession);
begin
  if Assigned(FOnSessionAdded) then
    FOnSessionAdded(ASession);
end;

procedure TSessionsBase.DoSessionExpired(const ASession: ISession);
begin
  if Assigned(FOnSessionExpired) then
    FOnSessionExpired(ASession);
end;

procedure TSessionsBase.DoSessionRemoved(const ASession: ISession);
begin
  if Assigned(FOnSessionRemoved) then
    FOnSessionRemoved(ASession);
end;

function TSessionsBase.TryGetSession(const ASessionID: string; out ASession: ISession): Boolean;
begin
  ASession := nil;
  BeginRead;
  try
    // ExistsSession 은 없으면 생성하지 않는 순수 조회(존재 시 Touch).
    Result := ExistsSession(ASessionID, ASession);
  finally
    EndRead;
  end;
end;

function TSessionsBase.ToArray: TArray<ISession>;
var
  LSession: ISession;
  LIndex: Integer;
begin
  BeginRead;
  try
    SetLength(Result, GetCount);
    LIndex := 0;
    for LSession in Self do
    begin
      if (LIndex > High(Result)) then
        Break;

      Result[LIndex] := LSession;
      Inc(LIndex);
    end;
    SetLength(Result, LIndex);
  finally
    EndRead;
  end;
end;

function TSessionsBase.Find(const APredicate: TSessionPredicate): ISession;
var
  LSession: ISession;
begin
  Result := nil;
  // 스냅샷 기반(락 밖 평가) — predicate 안에서 컨테이너를 수정해도 안전.
  for LSession in ToArray do
  begin
    if APredicate(LSession) then
      Exit(LSession);
  end;
end;

function TSessionsBase.FindAll(const APredicate: TSessionPredicate): TArray<ISession>;
var
  LSession: ISession;
begin
  Result := nil;
  for LSession in ToArray do
  begin
    if APredicate(LSession) then
      Result := Result + [LSession];
  end;
end;

function TSessionsBase.FindByValue(const AName, AValue: string): TArray<ISession>;
var
  LName: string;
  LValue: string;
begin
  LName := AName;     // 클로저 캡처용
  LValue := AValue;
  Result := FindAll(
    function(const ASession: ISession): Boolean
    begin
      Result := (ASession.Values[LName] = LValue);
    end);
end;

function TSessionsBase.RemoveWhere(const APredicate: TSessionPredicate): Integer;
var
  LMatched: TArray<ISession>;
begin
  LMatched := FindAll(APredicate);   // 스냅샷 기반 후보 수집
  RemoveSessions(LMatched);          // 실제 삭제 + OnSessionRemoved 발화(자체 락)
  Result := Length(LMatched);
end;

{ TSessions }

constructor TSessions.Create(ANewGUIDFunc: TFunc<string>);
begin
  FNewGUIDFunc := ANewGUIDFunc;
  FSessions := TDictionary<string, ISession>.Create;
  FLocker := TReadWriteLock.Create;
  FSessionClass := TSession;
  FExpire := DEFAULT_EXPIRY_SECONDS;
  FMaxSessions := DEFAULT_MAX_SESSIONS;
  FWake := TEvent.Create(nil, True, False, '');
  CreateExpiredProcThread;
end;

procedure TSessions.Clear;
begin
  // 대량 제거이므로 개별 OnSessionRemoved 는 발화하지 않는다(필요 시 RemoveWhere 사용).
  BeginWrite;
  try
    FSessions.Clear;
  finally
    EndWrite;
  end;
end;

constructor TSessions.Create;
begin
  Create(nil);
end;

destructor TSessions.Destroy;
begin
  FShutdown := True;
  if (FWake <> nil) then
  begin
    FWake.SetEvent;
  end;

  while FExpiredProcRunning do Sleep(1);
  FreeAndNil(FWake);

  BeginWrite;
  FSessions.Clear;
  EndWrite;
  FreeAndNil(FSessions);

  inherited;
end;

procedure TSessions.AddSession(const ASessionID: string; ASession: ISession);
begin
  if (ASession.ExpiryTime = 0) then
    ASession.ExpiryTime := ExpiryTime;

  BeginWrite;
  try
    FSessions.AddOrSetValue(ASessionID, ASession);
  finally
    EndWrite;
  end;

  DoSessionAdded(ASession);   // 락 밖 발화
end;

procedure TSessions.AfterClearExpiredSessions;
begin

end;

procedure TSessions.BeforeClearExpiredSessions;
begin

end;

procedure TSessions.BeginRead;
begin
  FLocker.BeginRead;
end;

procedure TSessions.BeginWrite;
begin
  FLocker.BeginWrite;
end;

procedure TSessions.EndRead;
begin
  FLocker.EndRead;
end;

procedure TSessions.EndWrite;
begin
  FLocker.EndWrite;
end;

function TSessions.ExistsSession(const ASessionID: string;
  var ASession: ISession): Boolean;
begin
  Result := FSessions.TryGetValue(ASessionID, ASession);
  if Result then
    ASession.Touch;
end;

procedure TSessions.CreateExpiredProcThread;
begin
  // 주의: 실행 표시는 스레드를 <b>띄우기 전에</b> 세운다 — 스레드 안에서 세우면 시작 전에 불린
  //   소멸자가 「돌지 않는다」고 보고 객체를 풀어, 뒤늦게 뜬 스레드가 해제된 메모리를 만진다.
  FExpiredProcRunning := True;
  try
    TThread.CreateAnonymousThread(
      procedure
      begin
        try
          // 1분마다 만료된 Session 을 정리한다. 소멸자가 이벤트로 곧바로 깨운다.
          while not FShutdown do
          begin
            if (FWake.WaitFor(60000) = wrSignaled) or FShutdown then
            begin
              Break;
            end;

            if (FExpire > 0) then
            begin
              _ClearExpiredSessions;
            end;
          end;
        finally
          FExpiredProcRunning := False;
        end;
      end).Start;
  except
    FExpiredProcRunning := False;
    raise;
  end;
end;

function TSessions.NewSessionID: string;
begin
  if Assigned(FNewGUIDFunc) then
    Result := FNewGUIDFunc()
  else
    Result := TUtils.GetGUID.ToLower;
end;

function TSessions.OnCheckExpiredSession(const ASession: ISession): Boolean;
begin
  Result := ASession.Expired;
end;

function TSessions.GetCount: Integer;
begin
  Result := FSessions.Count;
end;

function TSessions.GetEnumerator: TEnumerator<ISession>;
begin
  Result := TDictionary<string, ISession>.TValueEnumerator.Create(FSessions);
end;

function TSessions.GetExpiryTime: Integer;
begin
  Result := FExpire;
end;

function TSessions.GetItem(const AIndex: Integer): ISession;
var
  LIndex: Integer;
  LPair: TPair<string, ISession>;
begin
  LIndex := 0;
  for LPair in FSessions do
  begin
    if (LIndex = AIndex) then Exit(LPair.Value);
    Inc(LIndex);
  end;
  Result := nil;
end;

function TSessions.GetSession(const ASessionID: string): ISession;
var
  LSessionID: string;
  LCreated: Boolean;
  LEvicted: ISession;
begin
  LSessionID := ASessionID;
  LCreated := False;
  LEvicted := nil;
  BeginWrite;
  try
    if (LSessionID = '') then
      LSessionID := NewSessionID;

    if not FSessions.TryGetValue(LSessionID, Result) then
    begin
      if (FMaxSessions > 0) and (FSessions.Count >= FMaxSessions) then
      begin
        LEvicted := _EvictOldestLocked;
      end;

      // AddSession 을 호출하면 write 락 안에서 OnSessionAdded 가 발화되므로(재진입+락안 발화),
      // 여기서는 dict 를 직접 갱신하고 플래그만 세운 뒤 락을 푼 다음 발화한다.
      Result := FSessionClass.Create(Self, LSessionID);
      Result.ExpiryTime := ExpiryTime;
      FSessions.AddOrSetValue(LSessionID, Result);
      LCreated := True;
    end;
  finally
    EndWrite;
  end;

  Result.LastAccessTime := Now;

  if (LEvicted <> nil) then
    DoSessionExpired(LEvicted);   // 락 밖 발화

  if LCreated then
    DoSessionAdded(Result);   // 락 밖 발화
end;

function TSessions._EvictOldestLocked: ISession;
var
  LPair: TPair<string, ISession>;
begin
  Result := nil;
  for LPair in FSessions do
  begin
    if (Result = nil) or (LPair.Value.LastAccessTime < Result.LastAccessTime) then
    begin
      Result := LPair.Value;
    end;
  end;

  if (Result <> nil) then
  begin
    FSessions.Remove(Result.SessionID);
  end;
end;

function TSessions.GetSessionClass: TSessionClass;
begin
  Result := FSessionClass;
end;

procedure TSessions.RemoveSessions(const ASessions: TArray<ISession>);
var
  LSession: ISession;
  LRemoved: TArray<ISession>;
begin
  LRemoved := nil;
  BeginWrite;
  try
    for LSession in ASessions do
    begin
      if (LSession <> nil) and FSessions.ContainsKey(LSession.SessionID) then
      begin
        FSessions.Remove(LSession.SessionID);
        LRemoved := LRemoved + [LSession];
      end;
    end;
  finally
    EndWrite;
  end;

  for LSession in LRemoved do
    DoSessionRemoved(LSession);   // 락 밖 발화(실제 제거된 것만)
end;

procedure TSessions.SetExpiryTime(const Value: Integer);
begin
  FExpire := Value;
end;

procedure TSessions.SetSessionClass(const Value: TSessionClass);
begin
  FSessionClass := Value;
end;

procedure TSessions._ClearExpiredSessions;
var
  LPair: TPair<string, ISession>;
  LSession: ISession;
  LExpired: TArray<ISession>;
begin
  LExpired := nil;
  BeginWrite;
  try
    BeforeClearExpiredSessions;

    for LPair in FSessions do
    begin
      if FShutdown then Break;

      if OnCheckExpiredSession(LPair.Value) then
        LExpired := LExpired + [LPair.Value];
    end;

    // RemoveSessions 를 거치지 않고 직접 제거 — 만료는 OnSessionExpired 로 구분 발화한다
    // (RemoveSessions 는 OnSessionRemoved 를 발화하므로 둘이 섞이면 안 됨).
    for LSession in LExpired do
      FSessions.Remove(LSession.SessionID);

    AfterClearExpiredSessions;
  finally
    EndWrite;
  end;

  for LSession in LExpired do
    DoSessionExpired(LSession);   // 락 밖 발화
end;

end.

