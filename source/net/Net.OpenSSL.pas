{******************************************************************************}
{                                                                              }
{       Delphi network library                                                          }
{                                                                              }
{       Copyright (c) 2017 WiNDDRiVER(soulawing@gmail.com)                     }
{                                                                              }
{       Homepage: https://github.com/winddriver/Delphi-Cross-Socket            }
{                                                                              }
{******************************************************************************}
unit Net.OpenSSL;

{
  본 유닛은 openssl 1.1 이상 버전을 지원한다

  OpenSSL 다운로드:
  https://wiki.openssl.org/index.php/Binaries
  https://indy.fulgan.com/SSL/
  https://github.com/leenjewel/openssl_for_ios_and_android

  OpenSSL iOS 정적 라이브러리 다운로드:
  https://indy.fulgan.com/SSL/OpenSSLStaticLibs.7z

  LibreSSL 다운로드:
  http://ftp.openbsd.org/pub/OpenBSD/LibreSSL/

  Linux 에서는 libssl 개발 패키지를 설치해야 한다
  sudo apt-get install libssl-dev

  보충 설명:
    운영체제마다 함께 제공되는 openssl 런타임 라이브러리 버전이 서로 다르기 때문에,
    본 유닛은 런타임 라이브러리의 경로와 이름을 사용자가 지정할 수 있도록 몇 개의 변수를 제공한다
    openssl 라이브러리를 처음 로드하기 전에 지정하면 된다

    // ssl 라이브러리 경로 수동 지정
    TSSLTools.LibPath: string;

    // libssl 라이브러리 이름 수동 지정
    TSSLTools.LibSSL: string;

    // libcrypto 라이브러리 이름 수동 지정
    TSSLTools.LibCRYPTO: string;
}

interface

uses
  Winapi.Windows,

  System.SysUtils,
  System.IOUtils;

const
  LIBSSL_NAME =
      {$IFDEF CPUX86}
      'libssl-3.dll'
      {$ENDIF}
      {$IFDEF CPUX64}
      'libssl-3-x64.dll'
      {$ENDIF};

  LIBCRYPTO_NAME =
      {$IFDEF CPUX86}
      'libcrypto-3.dll'
      {$ENDIF}
      {$IFDEF CPUX64}
      'libcrypto-3-x64.dll'
      {$ENDIF};

  SSL_ERROR_NONE                              = 0;
  SSL_ERROR_SSL                               = 1;
  SSL_ERROR_WANT_READ                         = 2;
  SSL_ERROR_WANT_WRITE                        = 3;
  SSL_ERROR_WANT_X509_LOOKUP                  = 4;
  SSL_ERROR_SYSCALL                           = 5;
  SSL_ERROR_ZERO_RETURN                       = 6;
  SSL_ERROR_WANT_CONNECT                      = 7;
  SSL_ERROR_WANT_ACCEPT                       = 8;

  // SSL_get_shutdown 의 비트
  SSL_SENT_SHUTDOWN                           = 1;
  SSL_RECEIVED_SHUTDOWN                       = 2;

  SSL_ST_CONNECT                              = $1000;
  SSL_ST_ACCEPT                               = $2000;
  SSL_ST_MASK                                 = $0FFF;
  /// <summary>SSL_ST_CONNECT 와 SSL_ST_ACCEPT 를 합친 초기화 상태 값.</summary>
  SSL_ST_INIT                                 = (SSL_ST_CONNECT or SSL_ST_ACCEPT);

  BIO_CTRL_EOF     = 2;
  BIO_CTRL_INFO		 = 3;
  BIO_CTRL_PENDING = 10;
  SSL_VERIFY_NONE                             = 0;
  SSL_VERIFY_PEER                             = 1;
  SSL_VERIFY_FAIL_IF_NO_PEER_CERT             = 2;
  SSL_VERIFY_CLIENT_ONCE                      = 4;

  SSL_CTRL_NEED_TMP_RSA                       = 1;
  SSL_CTRL_SET_TMP_RSA                        = 2;
  SSL_CTRL_SET_TMP_DH                         = 3;
  SSL_CTRL_SET_TMP_ECDH                       = 4;
  SSL_CTRL_SET_TMP_RSA_CB                     = 5;
  SSL_CTRL_SET_TMP_DH_CB                      = 6;
  SSL_CTRL_SET_TMP_ECDH_CB                    = 7;
  SSL_CTRL_GET_SESSION_REUSED                 = 8;
  SSL_CTRL_GET_CLIENT_CERT_REQUEST            = 9;
  SSL_CTRL_GET_NUM_RENEGOTIATIONS             = 10;
  SSL_CTRL_CLEAR_NUM_RENEGOTIATIONS           = 11;
  SSL_CTRL_GET_TOTAL_RENEGOTIATIONS           = 12;
  SSL_CTRL_GET_FLAGS                          = 13;
  SSL_CTRL_EXTRA_CHAIN_CERT                   = 14;
  SSL_CTRL_SET_MSG_CALLBACK                   = 15;
  SSL_CTRL_SET_MSG_CALLBACK_ARG               = 16;
  SSL_CTRL_SET_MTU                            = 17;

  SSL_CTRL_SESS_NUMBER                        = 20;
  SSL_CTRL_SESS_CONNECT                       = 21;
  SSL_CTRL_SESS_CONNECT_GOOD                  = 22;
  SSL_CTRL_SESS_CONNECT_RENEGOTIATE           = 23;
  SSL_CTRL_SESS_ACCEPT                        = 24;
  SSL_CTRL_SESS_ACCEPT_GOOD                   = 25;
  SSL_CTRL_SESS_ACCEPT_RENEGOTIATE            = 26;
  SSL_CTRL_SESS_HIT                           = 27;
  SSL_CTRL_SESS_CB_HIT                        = 28;
  SSL_CTRL_SESS_MISSES                        = 29;
  SSL_CTRL_SESS_TIMEOUTS                      = 30;
  SSL_CTRL_SESS_CACHE_FULL                    = 31;
  SSL_CTRL_OPTIONS                            = 32;
  SSL_CTRL_MODE                               = 33;
  SSL_CTRL_GET_READ_AHEAD                     = 40;
  SSL_CTRL_SET_READ_AHEAD                     = 41;
  SSL_CTRL_SET_SESS_CACHE_SIZE                = 42;
  SSL_CTRL_GET_SESS_CACHE_SIZE                = 43;
  SSL_CTRL_SET_SESS_CACHE_MODE                = 44;
  SSL_CTRL_GET_SESS_CACHE_MODE                = 45;
  SSL_CTRL_GET_MAX_CERT_LIST                  = 50;
  SSL_CTRL_SET_MAX_CERT_LIST                  = 51;
  SSL_CTRL_SET_MAX_SEND_FRAGMENT              = 52;
  SSL_CTRL_GET_RI_SUPPORT                     = 76;
  SSL_CTRL_CLEAR_OPTIONS                      = 77;
  SSL_CTRL_CLEAR_MODE                         = 78;
  SSL_CTRL_GET_EXTRA_CHAIN_CERTS              = 82;
  SSL_CTRL_CLEAR_EXTRA_CHAIN_CERTS            = 83;
  SSL_CTRL_CHAIN                              = 88;
  SSL_CTRL_CHAIN_CERT                         = 89;
  SSL_CTRL_GET_CURVES                         = 90;
  SSL_CTRL_SET_CURVES                         = 91;
  SSL_CTRL_SET_CURVES_LIST                    = 92;
  SSL_CTRL_GET_SHARED_CURVE                   = 93;
  SSL_CTRL_SET_ECDH_AUTO                      = 94;
  SSL_CTRL_SET_SIGALGS                        = 97;
  SSL_CTRL_SET_SIGALGS_LIST                   = 98;
  SSL_CTRL_CERT_FLAGS                         = 99;
  SSL_CTRL_CLEAR_CERT_FLAGS                   = 100;
  SSL_CTRL_SET_CLIENT_SIGALGS                 = 101;
  SSL_CTRL_SET_CLIENT_SIGALGS_LIST            = 102;
  SSL_CTRL_GET_CLIENT_CERT_TYPES              = 103;
  SSL_CTRL_SET_CLIENT_CERT_TYPES              = 104;
  SSL_CTRL_BUILD_CERT_CHAIN                   = 105;
  SSL_CTRL_SET_VERIFY_CERT_STORE              = 106;
  SSL_CTRL_SET_CHAIN_CERT_STORE               = 107;
  SSL_CTRL_GET_PEER_SIGNATURE_NID             = 108;
  SSL_CTRL_GET_SERVER_TMP_KEY                 = 109;
  SSL_CTRL_GET_RAW_CIPHERLIST                 = 110;
  SSL_CTRL_GET_EC_POINT_FORMATS               = 111;
  SSL_CTRL_GET_CHAIN_CERTS                    = 115;
  SSL_CTRL_SELECT_CURRENT_CERT                = 116;
  SSL_CTRL_SET_CURRENT_CERT                   = 117;
  SSL_CTRL_SET_DH_AUTO                        = 118;
  SSL_CTRL_CHECK_PROTO_VERSION                = 119;
  DTLS_CTRL_SET_LINK_MTU                      = 120;
  DTLS_CTRL_GET_LINK_MIN_MTU                  = 121;
  SSL_CTRL_GET_EXTMS_SUPPORT                  = 122;
  SSL_CTRL_SET_MIN_PROTO_VERSION              = 123;
  SSL_CTRL_SET_MAX_PROTO_VERSION              = 124;
  SSL_CTRL_SET_SPLIT_SEND_FRAGMENT            = 125;
  SSL_CTRL_SET_MAX_PIPELINES                  = 126;

  SSL_CTRL_SET_TLSEXT_HOSTNAME                = 55;
  TLSEXT_NAMETYPE_host_name                   = 0;

  SSL_MODE_ENABLE_PARTIAL_WRITE       = $00000001;
  SSL_MODE_ACCEPT_MOVING_WRITE_BUFFER = $00000002;
  SSL_MODE_AUTO_RETRY                 = $00000004;
  SSL_MODE_NO_AUTO_CHAIN              = $00000008;
  SSL_MODE_RELEASE_BUFFERS            = $00000010;

  // 재협상(TLS 1.2 이하)을 거부한다 — 상대의 HelloRequest·ClientHello 에 no_renegotiation 경고로 답한다
  SSL_OP_NO_RENEGOTIATION                     = $40000000;

  SSL_OP_MICROSOFT_SESS_ID_BUG                = $00000001;
  SSL_OP_NETSCAPE_CHALLENGE_BUG               = $00000002;
  SSL_OP_NETSCAPE_REUSE_CIPHER_CHANGE_BUG     = $00000008;
  SSL_OP_TLSEXT_PADDING                       = $00000010;
  SSL_OP_SSLREF2_REUSE_CERT_TYPE_BUG          = $00000000;
  SSL_OP_MICROSOFT_BIG_SSLV3_BUFFER           = $00000020;
  SSL_OP_SAFARI_ECDHE_ECDSA_BUG               = $00000040;
  SSL_OP_MSIE_SSLV2_RSA_PADDING               = $00000000;
  SSL_OP_SSLEAY_080_CLIENT_DH_BUG             = $00000080;
  SSL_OP_TLS_D5_BUG                           = $00000100;
  SSL_OP_TLS_BLOCK_PADDING_BUG                = $00000200;
  SSL_OP_DONT_INSERT_EMPTY_FRAGMENTS          = $00000800;
  SSL_OP_ALL                                  = $00000BFF;
  SSL_OP_NO_QUERY_MTU                         = $00001000;
  SSL_OP_COOKIE_EXCHANGE                      = $00002000;
  SSL_OP_NO_TICKET                            = $00004000;
  SSL_OP_CISCO_ANYCONNECT                     = $00008000;
  SSL_OP_NO_SESSION_RESUMPTION_ON_RENEGOTIATION  = $00010000;
  SSL_OP_NO_COMPRESSION                       = $00020000;
  SSL_OP_ALLOW_UNSAFE_LEGACY_RENEGOTIATION    = $00040000;
  SSL_OP_SINGLE_ECDH_USE                      = $0;
  SSL_OP_SINGLE_DH_USE                        = $00100000;
  SSL_OP_EPHEMERAL_RSA                        = $00200000;
  SSL_OP_CIPHER_SERVER_PREFERENCE             = $00400000;
  SSL_OP_TLS_ROLLBACK_BUG                     = $00800000;
  SSL_OP_NO_SSLv2                             = $0;
  SSL_OP_NO_SSLv3                             = $02000000;
  SSL_OP_NO_TLSv1                             = $04000000;
  SSL_OP_NO_TLSv1_2                           = $08000000;
  SSL_OP_NO_TLSv1_1                           = $10000000;
  SSL_OP_NO_TLSv1_3                           = $20000000;
  SSL_OP_PKCS1_CHECK_1                        = $00000000;
  SSL_OP_PKCS1_CHECK_2                        = $00000000;
  SSL_OP_NETSCAPE_CA_DN_BUG                   = $20000000;
  SSL_OP_NETSCAPE_DEMO_CIPHER_CHANGE_BUG      = $40000000;
  SSL_OP_CRYPTOPRO_TLSEXT_BUG                 = $80000000;

  NID_X9_62_prime192v1            = 409;
  NID_X9_62_prime192v2            = 410;
  NID_X9_62_prime192v3            = 411;
  NID_X9_62_prime239v1            = 412;
  NID_X9_62_prime239v2            = 413;
  NID_X9_62_prime239v3            = 414;
  NID_X9_62_prime256v1            = 415;

  CRYPTO_LOCK		= 1;
  CRYPTO_UNLOCK	= 2;
  CRYPTO_READ   = 4;
  CRYPTO_WRITE  = 8;

  BIO_FLAGS_READ                          = 1;
  BIO_FLAGS_WRITE                         = 2;
  BIO_FLAGS_IO_SPECIAL                    = 4;
  /// <summary>읽기·쓰기·특수 I/O 플래그를 모두 합친 값.</summary>
  BIO_FLAGS_RWS                           = (BIO_FLAGS_READ or
                                             BIO_FLAGS_WRITE or
                                             BIO_FLAGS_IO_SPECIAL);
  BIO_FLAGS_SHOULD_RETRY                  = 8;

  OSSL_VER_0908  = $00908000;
  OSSL_VER_1000  = $10000000;
  OSSL_VER_1001  = $10001000;
  OSSL_VER_1002  = $10002000;
  OSSL_VER_1100  = $10100000;

  SSL3_VERSION                                = $0300;
  SSL3_VERSION_MAJOR                          = $03;
  SSL3_VERSION_MINOR                          = $00;

  TLS1_VERSION                                = $0301;
  TLS1_VERSION_MAJOR                          = $03;
  TLS1_VERSION_MINOR                          = $01;

  TLS1_1_VERSION                              = $0302;
  TLS1_1_VERSION_MAJOR                        = $03;
  TLS1_1_VERSION_MINOR                        = $02;

  TLS1_2_VERSION                              = $0303;
  TLS1_2_VERSION_MAJOR                        = $03;
  TLS1_2_VERSION_MINOR                        = $03;

  TLS1_3_VERSION                              = $0304;
  TLS1_3_VERSION_MAJOR                        = $03;
  TLS1_3_VERSION_MINOR                        = $04;

  TLS_MAX_VERSION                             = TLS1_3_VERSION;
  // Special value for method supporting multiple versions
  TLS_ANY_VERSION                             = $10000;

  DTLS1_VERSION                               = $FEFF;
  DTLS1_2_VERSION                             = $FEFD;
  DTLS_MAX_VERSION                            = DTLS1_2_VERSION;
  DTLS1_VERSION_MAJOR                         = $FE;
  DTLS1_BAD_VER                               = $0100;
  // Special value for method supporting multiple versions
  DTLS_ANY_VERSION                            = $1FFFF;

  OPENSSL_INIT_NO_LOAD_SSL_STRINGS            = $00100000;
  OPENSSL_INIT_LOAD_SSL_STRINGS               = $00200000;

  TLS_ST_OK                                   = 1;

  OPENSSL_INIT_NO_LOAD_CRYPTO_STRINGS = $00000001;
  OPENSSL_INIT_LOAD_CRYPTO_STRINGS    = $00000002;
  OPENSSL_INIT_ADD_ALL_CIPHERS        = $00000004;
  OPENSSL_INIT_ADD_ALL_DIGESTS        = $00000008;
  OPENSSL_INIT_NO_ADD_ALL_CIPHERS     = $00000010;
  OPENSSL_INIT_NO_ADD_ALL_DIGESTS     = $00000020;
  OPENSSL_INIT_LOAD_CONFIG            = $00000040;
  OPENSSL_INIT_NO_LOAD_CONFIG         = $00000080;
  OPENSSL_INIT_ASYNC                  = $00000100;
  OPENSSL_INIT_ENGINE_RDRAND          = $00000200;
  OPENSSL_INIT_ENGINE_DYNAMIC         = $00000400;
  OPENSSL_INIT_ENGINE_OPENSSL         = $00000800;
  OPENSSL_INIT_ENGINE_CRYPTODEV       = $00001000;
  OPENSSL_INIT_ENGINE_CAPI            = $00002000;
  OPENSSL_INIT_ENGINE_PADLOCK         = $00004000;
  OPENSSL_INIT_ENGINE_AFALG           = $00008000;

  // CMS 플래그(openssl/cms.h, S/MIME 용)
  CMS_TEXT                  = $1;
  CMS_NOCERTS               = $2;
  CMS_NO_CONTENT_VERIFY     = $4;
  CMS_NO_ATTR_VERIFY        = $8;
  /// <summary>CMS 서명 검사를 모두 끄는 플래그. 내용 검증과 속성 검증을 함께 끈다.</summary>
  CMS_NOSIGS                = (CMS_NO_CONTENT_VERIFY or CMS_NO_ATTR_VERIFY);
  CMS_NOINTERN              = $10;
  CMS_NO_SIGNER_CERT_VERIFY = $20;
  CMS_DETACHED              = $40;
  CMS_BINARY                = $80;
  CMS_NOATTR                = $100;
  CMS_NOSMIMECAP            = $200;
  CMS_STREAM                = $1000;
  CMS_PARTIAL               = $4000;

type
  size_t = NativeUInt;

  {$REGION 'SSL'}
  PSSL_CTX = Pointer;
  PSSL = Pointer;
  PSSL_METHOD = Pointer;

  PBIO = Pointer;
  PPBIO = ^PBIO;

  PEVP_PKEY = Pointer;
  PPEVP_PKEY = ^PEVP_PKEY;

  PX509_STORE_CTX = Pointer;
  PX509_STORE = Pointer;

  PX509 = Pointer;
  PPX509 = ^PX509;

  TSetVerifyCb = function(Ok: Integer; StoreCtx: PX509_STORE_CTX): Integer; cdecl;
  {$ENDREGION}

  {$REGION 'LIBSSL'}
  PCRYPTO_THREADID = Pointer;
  PBIO_METHOD = Pointer;
  PX509_NAME = Pointer;
  PSTACK = Pointer;
  PEC_KEY = Pointer;

  // CMS / S/MIME 용 불투명 포인터 타입
  PCMS_ContentInfo = Pointer;
  PPKCS12 = Pointer;
  PEVP_CIPHER = Pointer;

  TPemPasswordCb = function(buf: Pointer; size: Integer; rwflag: Integer; userdata: Pointer): Integer; cdecl;
  {$ENDREGION}

/// <summary>임시 RSA 키가 필요한지 SSL_CTX_ctrl 로 묻는다.</summary>
function SSL_CTX_need_tmp_rsa(ctx: PSSL_CTX): Integer; inline;
/// <summary>임시 RSA 키(RSA 객체 포인터)를 컨텍스트에 설정한다.</summary>
function SSL_CTX_set_tmp_rsa(ctx: PSSL_CTX; rsa: MarshaledAString): Integer; inline;
/// <summary>임시 DH 매개변수(DH 객체 포인터)를 컨텍스트에 설정한다.</summary>
function SSL_CTX_set_tmp_dh(ctx: PSSL_CTX; dh: MarshaledAString): Integer; inline;
/// <summary>임시 ECDH 키(EC_KEY 포인터)를 컨텍스트에 설정한다.</summary>
function SSL_CTX_set_tmp_ecdh(ctx: PSSL_CTX; ecdh: PEC_KEY): Integer; inline;
/// <summary>추가 체인 인증서를 컨텍스트에 붙인다. 주의: 참조를 올리지 않으므로 cert 는 호출측이 해제하지 않는다. 컨텍스트가 해제될 때 함께 해제된다.</summary>
function SSL_CTX_add_extra_chain_cert(ctx: PSSL_CTX; cert: PX509): Integer; inline;
/// <summary>연결에 임시 RSA 키가 필요한지 SSL_ctrl 로 묻는다.</summary>
function SSL_need_tmp_rsa(ssl: PSSL): Integer; inline;
/// <summary>연결에 임시 RSA 키(RSA 객체 포인터)를 설정한다.</summary>
function SSL_set_tmp_rsa(ssl: PSSL; rsa: MarshaledAString): Integer; inline;
/// <summary>연결에 임시 DH 매개변수(DH 객체 포인터)를 설정한다.</summary>
function SSL_set_tmp_dh(ssl: PSSL; dh: MarshaledAString): Integer; inline;
/// <summary>연결에 임시 ECDH 키(EC_KEY 포인터)를 설정한다.</summary>
function SSL_set_tmp_ecdh(ssl: PSSL; ecdh: MarshaledAString): Integer; inline;

/// <summary>컨텍스트가 허용할 최소 TLS 프로토콜 버전을 정한다.</summary>
function SSL_CTX_set_min_proto_version(ctx: PSSL_CTX; version: Integer): Integer; inline;
/// <summary>컨텍스트가 허용할 최대 TLS 프로토콜 버전을 정한다.</summary>
function SSL_CTX_set_max_proto_version(ctx: PSSL_CTX; version: Integer): Integer; inline;
/// <summary>컨텍스트의 모드 플래그(SSL_MODE_*)를 켜고, 켠 뒤의 전체 모드 값을 돌려준다.</summary>
function SSL_CTX_set_mode(ctx: PSSL_CTX; op: Integer): Integer; inline;
/// <summary>컨텍스트의 모드 플래그(SSL_MODE_*)를 끄고, 끈 뒤의 전체 모드 값을 돌려준다.</summary>
function SSL_CTX_clear_mode(ctx: PSSL_CTX; op: Integer): Integer; inline;
/// <summary>컨텍스트의 현재 모드 플래그(SSL_MODE_*) 값을 돌려준다.</summary>
function SSL_CTX_get_mode(ctx: PSSL_CTX): Integer; inline;

/// <summary>클라이언트 SNI(서버 이름 표시) 설정. 핸드셰이크 전에 호출</summary>
function SSL_set_tlsext_host_name(ssl: PSSL; const AHostName: string): Integer;

/// <summary>BIO 가 EOF 에 도달했는지 BIO_ctrl 로 묻는다.</summary>
function BIO_eof(bp: PBIO): Boolean; inline;
/// <summary>BIO 에 아직 읽지 않은 바이트 수를 돌려준다.</summary>
function BIO_pending(bp: PBIO): Integer; inline;
/// <summary>메모리 BIO 의 바이트 수를 돌려주고, parg 가 가리키는 변수에 데이터 포인터를 넣는다.</summary>
function BIO_get_mem_data(bp: PBIO; parg: Pointer): Integer; inline;
/// <summary>마지막 BIO 연산이 재시도(읽기·쓰기 대기)를 요구하는지 돌려준다.</summary>
function BIO_should_retry(b: PBIO): Boolean; inline;

/// <summary>체인(중간) 인증서 목록을 비운다(현재 인증서 기준).</summary>
function SSL_CTX_clear_chain_certs(ctx: PSSL_CTX): Integer; inline;
/// <summary>현재 인증서의 체인에 중간 인증서를 더한다. 참조를 하나 올리므로 호출측은 제 참조를 따로 해제한다.</summary>
function SSL_CTX_add1_chain_cert(ctx: PSSL_CTX; cert: PX509): Integer; inline;

/// <summary>SSL_get_error 코드가 연결을 끊어야 할 치명적 오류인지 돌려준다. 재시도 대기 코드와 SSL_ERROR_NONE 은 치명적이지 않다.</summary>
function SSL_is_fatal_error(ssl_error: Integer): Boolean;
/// <summary>SSL_get_error 가 돌려준 코드(SSL_ERROR_*)의 이름.</summary>
function SSL_error_message(ssl_error: Integer): string;
/// <summary>ERR_get_error 계열이 돌려준 오류 코드를 OpenSSL 의 설명 문자열로 바꾼다.</summary>
function ERR_error_message(err: Cardinal): string;
/// <summary>현재 스레드의 OpenSSL 오류 큐를 모두 꺼내(비우며) 설명 문자열 목록으로 돌려준다.</summary>
function ERR_drain_messages: TArray<string>;

type
  /// <summary>SSL 래퍼가 던지는 예외의 기반 클래스.</summary>
  ESsl = class(Exception);
  /// <summary>SSL 라이브러리(libssl·libcrypto)를 찾지 못했을 때 던지는 예외.</summary>
  ESslInvalidLib = class(ESsl);
  /// <summary>SSL 함수 포인터를 라이브러리에서 얻지 못했을 때 던지는 예외.</summary>
  ESslInvalidProc = class(ESsl);

  // FPC 에서는 반드시 TLibHandle 을 사용하여 동적 라이브러리의 핸들을 저장해야 한다
  // 그렇지 않으면 일부 운영체제에서 GetProcAddress 호출 시 예외가 발생한다
  // 현재 테스트 결과 Linux-LoongArch64 에서 해당 예외가 발생하는 것으로 확인되었다
  TLibHandle = THandle;

  {$REGION 'SSLTools'}
  /// <summary>OpenSSL 라이브러리 로드·해제와 SSL 컨텍스트·인증서·개인 키 설정을 묶은 정적 도구 클래스.</summary>
  TSSLTools = class
  private
    class var FRef: Integer;
    class var FSslVersion: Longword;
    // LoadSSL/UnloadSSL 을 한 줄로 세운다(아래 LoadSSL 의 주의 참조)
    class var FLoadLock: TRTLCriticalSection;
    class var FLoaded: Boolean;   // 로드·초기화를 끝까지 마쳤는가(FLoadLock 안에서만)
    // Windows 신뢰 저장소에서 읽어 둔 인증서. 프로세스에 한 번만 읽는다(FRootLock 안에서만)
    class var FRootLock: TRTLCriticalSection;
    class var FRootCerts: TArray<PX509>;
    class var FRootsLoaded: Boolean;

    class constructor Create;
    class destructor Destroy;

    class var FLibPath, FLibSSL, FLibCRYPTO: string;
    class var FSslLibHandle, FCryptoLibHandle: TLibHandle;

    class function GetSslLibPath: string; static;
    class function GetSslLibProc(const ALibHandle: TLibHandle;
      const AProcName: string): Pointer; static;
    class function LoadSslLib(const ALibName: string): TLibHandle; static;
    class procedure LoadSslLibs; static;
    class procedure UnloadSslLibs; static;

    class procedure SslInit; static;
    class procedure SslUninit; static;
  public
    // SSL 라이브러리 로드
    /// <summary>라이브러리 참조 카운트를 올리고, 처음이면 OpenSSL 을 로드하고 초기화한다. UnloadSSL 과 짝을 맞춘다.</summary>
    class procedure LoadSSL; static;

    // SSL 라이브러리 언로드
    /// <summary>참조 카운트를 내리고, 마지막 참조가 없어지면 라이브러리를 언로드한다.</summary>
    class procedure UnloadSSL; static;

    // SSL 버전 번호
    /// <summary>로드된 OpenSSL 의 버전 번호(OpenSSL_version_num 값)를 돌려준다.</summary>
    class function SSLVersion: Longword; static;

    // 새 SSL 컨텍스트 객체 생성
    /// <summary>새 SSL 컨텍스트를 만든다. AMeth 가 nil 이면 TLS_method 를 쓴다.</summary>
    class function NewCTX(AMeth: PSSL_METHOD = nil): PSSL_CTX; static;

    // SSL 컨텍스트 객체 해제
    /// <summary>SSL 컨텍스트를 해제하고 AContext 를 nil 로 비운다.</summary>
    class procedure FreeCTX(var AContext: PSSL_CTX); static;

    /// <summary>
    ///   Windows 시스템 신뢰저장소(ROOT/CA)의 인증서를 OpenSSL 컨텍스트의
    ///   X509_STORE 로 가져온다(서버 인증서 검증용).
    /// </summary>
    /// <remarks>
    ///   주의: Windows 저장소는 프로세스에서 처음 부를 때 한 번만 읽어 둔다. 그 뒤에 저장소에 더한 인증서는
    ///   프로세스를 다시 띄워야 보인다. 컨텍스트마다 더하는 일은 남으므로 같은 컨텍스트에 거듭 부르지 않는다.
    /// </remarks>
    class procedure LoadSystemRootCerts(const ACtx: PSSL_CTX); static;

    /// <summary>PEM CA 인증서(들)를 신뢰 저장소에 추가(mTLS 클라 인증서 검증용).</summary>
    class procedure AddTrustedCert(const ACtx: PSSL_CTX; const ACertPem: string); static;

    // 인증서 로드
    /// <summary>메모리 버퍼의 PEM 인증서를 컨텍스트에 설정한다. 뒤에 이어진 블록은 중간 인증서로 체인에 붙는다. 읽지 못하면 ESsl 을 던진다.</summary>
    class procedure SetCertificate(AContext: PSSL_CTX; ACertBuf: Pointer; ACertBufSize: Integer); overload; static;
    /// <summary>바이트 배열의 인증서를 컨텍스트에 설정한다.</summary>
    class procedure SetCertificate(AContext: PSSL_CTX; const ACertBytes: TBytes); overload; static;
    /// <summary>ANSI 인코딩 문자열의 인증서를 컨텍스트에 설정한다.</summary>
    class procedure SetCertificate(AContext: PSSL_CTX; const ACertStr: string); overload; static;
    /// <summary>파일에서 읽은 인증서를 컨텍스트에 설정한다.</summary>
    class procedure SetCertificateFile(AContext: PSSL_CTX; const ACertFile: string); static;

    // 개인 키 로드
    /// <summary>메모리 버퍼의 PEM 개인 키를 컨텍스트에 설정한다. 인증서가 먼저 설정돼 있어야 하며, 공개 키가 맞지 않으면 ESsl 을 던진다.</summary>
    class procedure SetPrivateKey(AContext: PSSL_CTX; APKeyBuf: Pointer; APKeyBufSize: Integer); overload; static;
    /// <summary>바이트 배열의 개인 키를 컨텍스트에 설정한다.</summary>
    class procedure SetPrivateKey(AContext: PSSL_CTX; const APKeyBytes: TBytes); overload; static;
    /// <summary>ANSI 인코딩 문자열의 개인 키를 컨텍스트에 설정한다.</summary>
    class procedure SetPrivateKey(AContext: PSSL_CTX; const APKeyStr: string); overload; static;
    /// <summary>파일에서 읽은 개인 키를 컨텍스트에 설정한다.</summary>
    class procedure SetPrivateKeyFile(AContext: PSSL_CTX; const APKeyFile: string); static;

    // ssl 라이브러리 경로 수동 지정
    /// <summary>libssl·libcrypto 를 찾을 경로를 수동 지정한다. 비우면 기본 검색 경로를 쓴다.</summary>
    class property LibPath: string read FLibPath write FLibPath;

    // libssl 라이브러리 이름 수동 지정
    /// <summary>libssl 라이브러리 파일 이름을 수동 지정한다.</summary>
    class property LibSSL: string read FLibSSL write FLibSSL;

    // libcrypto 라이브러리 이름 수동 지정
    /// <summary>libcrypto 라이브러리 파일 이름을 수동 지정한다.</summary>
    class property LibCRYPTO: string read FLibCRYPTO write FLibCRYPTO;
  end;
  {$ENDREGION}

var
  {$REGION 'LIBCRYPTO-FUNC'}
  OpenSSL_version_num: function: Longword; cdecl;
  OPENSSL_init_crypto: function(opts: UInt64; settings: Pointer): Integer; cdecl;
  OPENSSL_cleanup: procedure; cdecl;

  ERR_error_string_n: procedure(err: Cardinal; buf: MarshaledAString; len: size_t); cdecl;
  ERR_get_error: function: Cardinal; cdecl;
  ERR_peek_last_error: function: Cardinal; cdecl;
  ERR_clear_error: procedure; cdecl;

  EVP_PKEY_free: procedure(pkey: PEVP_PKEY); cdecl;

  // RS256(JWT) 서명 검증용 (RSA 공개키 + EVP_DigestVerify, SHA-256)
  EVP_MD_CTX_new: function: Pointer; cdecl;
  EVP_MD_CTX_free: procedure(ctx: Pointer); cdecl;
  EVP_sha256: function: Pointer; cdecl;
  EVP_DigestVerifyInit: function(ctx: Pointer; ppctx: Pointer; atype: Pointer; e: Pointer; pkey: PEVP_PKEY): Integer; cdecl;
  EVP_DigestUpdate: function(ctx: Pointer; const d: Pointer; cnt: NativeUInt): Integer; cdecl;
  EVP_DigestVerifyFinal: function(ctx: Pointer; const sig: Pointer; siglen: NativeUInt): Integer; cdecl;
  // RS256 서명 발급용(개인키 → JWT 서명)
  EVP_DigestSignInit: function(ctx: Pointer; ppctx: Pointer; atype: Pointer; e: Pointer; pkey: PEVP_PKEY): Integer; cdecl;
  EVP_DigestSignFinal: function(ctx: Pointer; sig: Pointer; var siglen: NativeUInt): Integer; cdecl;
  // JWK(n,e) → RSA 공개키 (legacy 경로; OpenSSL 3.x 에서도 export 확인됨)
  BN_bin2bn: function(const s: Pointer; len: Integer; ret: Pointer): Pointer; cdecl;
  BN_free: procedure(a: Pointer); cdecl;
  RSA_new: function: Pointer; cdecl;
  RSA_free: procedure(r: Pointer); cdecl;
  RSA_set0_key: function(r: Pointer; n: Pointer; e: Pointer; d: Pointer): Integer; cdecl;
  EVP_PKEY_new: function: PEVP_PKEY; cdecl;
  EVP_PKEY_assign: function(pkey: PEVP_PKEY; atype: Integer; key: Pointer): Integer; cdecl;

  BIO_new: function(BioMethods: PBIO_METHOD): PBIO; cdecl;
  BIO_ctrl: function(bp: PBIO; cmd: Integer; larg: Longint; parg: Pointer): Longint; cdecl;
  BIO_new_mem_buf: function(buf: Pointer; len: Integer): PBIO; cdecl;
  BIO_free: function(b: PBIO): Integer; cdecl;
  BIO_s_mem: function: PBIO_METHOD; cdecl;
  BIO_read: function(b: PBIO; Buf: Pointer; Len: Integer): Integer; cdecl;
  BIO_write: function(b: PBIO; Buf: Pointer; Len: Integer): Integer; cdecl;
  BIO_test_flags: function(const b: PBIO; flags: Integer): Integer; cdecl;

  EC_KEY_new_by_curve_name: function(nid: Integer): PEC_KEY; cdecl;
  EC_KEY_free: procedure(key: PEC_KEY); cdecl;

  X509_get_issuer_name: function(cert: PX509): PX509_NAME; cdecl;
  X509_get_subject_name: function(cert: PX509): PX509_NAME; cdecl;
  X509_free: procedure(cert: PX509); cdecl;
  X509_NAME_print_ex: function(bout: PBIO; nm: PX509_NAME; indent: Integer; flags: Cardinal): Integer; cdecl;
  X509_get_ext_d2i: function(x: PX509; nid: Integer; var crit, idx: Integer): Pointer; cdecl;

  X509_check_private_key: function(cert: PX509; pkey: PEVP_PKEY): Integer; cdecl;

  X509_STORE_add_cert: function(Store: PX509_STORE; Cert: PX509): Integer; cdecl;
  // 검증할 피어 IP(문자열 "127.0.0.1"·"::1"). 인증서의 IP SAN 과 맞아야 검증이 통과한다
  X509_VERIFY_PARAM_set1_ip_asc: function(param: Pointer; const ipasc: PAnsiChar): Integer; cdecl;

  OPENSSL_sk_num: function(stack: PSTACK): Integer; cdecl;
  OPENSSL_sk_pop: function(stack: PSTACK): Pointer; cdecl;

  PEM_read_bio_X509: function(bp: PBIO; x: PPX509; cb: TPemPasswordCb; u: Pointer): PX509; cdecl;
  PEM_read_bio_X509_AUX: function(bp: PBIO; x: PPX509; cb: TPemPasswordCb; u: Pointer): PX509; cdecl;
  PEM_read_bio_PrivateKey: function(bp: PBIO; x: PPEVP_PKEY; cb: TPemPasswordCb; u: Pointer): PEVP_PKEY; cdecl;

  // CMS / S/MIME (openssl/cms.h)
  CMS_sign: function(signcert: PX509; pkey: PEVP_PKEY; certs: PSTACK; data: PBIO; flags: Cardinal): PCMS_ContentInfo; cdecl;
  CMS_encrypt: function(certs: PSTACK; data: PBIO; cipher: PEVP_CIPHER; flags: Cardinal): PCMS_ContentInfo; cdecl;
  CMS_verify: function(cms: PCMS_ContentInfo; certs: PSTACK; store: PX509_STORE; indata: PBIO; outdata: PBIO; flags: Cardinal): Integer; cdecl;
  CMS_decrypt: function(cms: PCMS_ContentInfo; pkey: PEVP_PKEY; cert: PX509; dcont: PBIO; outdata: PBIO; flags: Cardinal): Integer; cdecl;
  CMS_ContentInfo_free: procedure(cms: PCMS_ContentInfo); cdecl;
  SMIME_write_CMS: function(bio: PBIO; cms: PCMS_ContentInfo; data: PBIO; flags: Cardinal): Integer; cdecl;
  SMIME_read_CMS: function(bio: PBIO; bcont: PPBIO): PCMS_ContentInfo; cdecl;

  // PKCS#12 (openssl/pkcs12.h)
  d2i_PKCS12_bio: function(bp: PBIO; p12: PPointer): PPKCS12; cdecl;
  PKCS12_parse: function(p12: PPKCS12; pass: PAnsiChar; var pkey: PEVP_PKEY; var cert: PX509; var ca: PSTACK): Integer; cdecl;
  PKCS12_free: procedure(p12: PPKCS12); cdecl;

  // STACK_OF(X509) 조작 (openssl/safestack.h → OPENSSL_sk_*)
  OPENSSL_sk_new_null: function: PSTACK; cdecl;
  OPENSSL_sk_push: function(stack: PSTACK; data: Pointer): Integer; cdecl;
  OPENSSL_sk_free: procedure(stack: PSTACK); cdecl;
  OPENSSL_sk_pop_free: procedure(stack: PSTACK; func: Pointer); cdecl;

  // 암호 알고리즘 (openssl/evp.h)
  EVP_aes_256_cbc: function: PEVP_CIPHER; cdecl;
  {$ENDREGION}

  {$REGION 'SSL-FUNC'}
  OPENSSL_init_ssl: function(opts: UInt64; settings: Pointer): Integer; cdecl;

  TLS_method: function: PSSL_METHOD; cdecl;
  TLS_client_method: function: PSSL_METHOD; cdecl;
  TLS_server_method: function: PSSL_METHOD; cdecl;

  SSL_CTX_new: function(meth: PSSL_METHOD): PSSL_CTX; cdecl;
  SSL_CTX_free: procedure(ctx: PSSL_CTX); cdecl;
  SSL_CTX_ctrl: function(ctx: PSSL_CTX; Cmd: Integer; LArg: Integer; PArg: MarshaledAString): Integer; cdecl;
  // 주의: 옵션은 SSL_CTX_ctrl(SSL_CTRL_OPTIONS) 로 다루지 않는다 — 그 명령은 1.1.0 에서 없어져
  //   조용히 0 을 돌려줄 뿐 아무 비트도 켜지 않았다. 3.x 의 실제 함수이고 인자·반환이 uint64_t 다.
  SSL_CTX_set_options: function(ctx: PSSL_CTX; op: UInt64): UInt64; cdecl;
  SSL_CTX_clear_options: function(ctx: PSSL_CTX; op: UInt64): UInt64; cdecl;
  SSL_CTX_get_options: function(const ctx: PSSL_CTX): UInt64; cdecl;
  SSL_set_options: function(s: PSSL; op: UInt64): UInt64; cdecl;
  SSL_clear_options: function(s: PSSL; op: UInt64): UInt64; cdecl;
  SSL_get_options: function(const s: PSSL): UInt64; cdecl;
  SSL_CTX_set_verify: procedure(ctx: PSSL_CTX; mode: Integer; callback: TSetVerifyCb); cdecl;
  SSL_CTX_set_cipher_list: function(ctx: PSSL_CTX; CipherString: MarshaledAString): Integer; cdecl;
  // TLS 1.3 전용 암호군 설정(set_cipher_list 는 TLS 1.2 이하만 적용됨)
  SSL_CTX_set_ciphersuites: function(ctx: PSSL_CTX; CipherSuites: MarshaledAString): Integer; cdecl;
  SSL_CTX_use_PrivateKey: function(ctx: PSSL_CTX; pkey: PEVP_PKEY): Integer; cdecl;
  SSL_CTX_use_certificate: function(ctx: PSSL_CTX; cert: PX509): Integer; cdecl;
  SSL_CTX_check_private_key: function(ctx: PSSL_CTX): Integer; cdecl;
  SSL_CTX_get0_certificate: function(const ctx: PSSL_CTX): PX509; cdecl;

  SSL_new: function(ctx: PSSL_CTX): PSSL; cdecl;
  SSL_set_bio: procedure(s: PSSL; rbio, wbio: PBIO); cdecl;
  SSL_get_error: function(s: PSSL; ret_code: Integer): Integer; cdecl;

  SSL_ctrl: function(S: PSSL; Cmd: Integer; LArg: Integer; PArg: Pointer): Integer; cdecl;
  // 서버 인증서의 호스트명(SAN/CN) 검증 대상 설정. 검증이 켜져 있을 때만 효력
  SSL_set1_host: function(s: PSSL; const hostname: PAnsiChar): Integer; cdecl;
  // 연결의 검증 매개변수(X509_VERIFY_PARAM). SSL 이 소유하므로 해제하지 않는다
  SSL_get0_param: function(s: PSSL): Pointer; cdecl;
  // DER(바이너리) 인증서를 X509 객체로 파싱 (Windows 신뢰저장소 -> OpenSSL)
  d2i_X509: function(a: Pointer; var ppin: PByte; len: LongInt): PX509; cdecl;

  SSL_shutdown: function(s: PSSL): Integer; cdecl;
  SSL_free: procedure(s: PSSL); cdecl;

  SSL_set_connect_state: procedure(s: PSSL); cdecl;
  SSL_set_accept_state: procedure(s: PSSL); cdecl;
  SSL_set_fd : function(s: PSSL; fd: Integer): Integer cdecl;
  SSL_accept: function(S: PSSL): Integer; cdecl;
  SSL_connect: function(S: PSSL): Integer; cdecl;
  SSL_do_handshake: function(S: PSSL): Integer; cdecl;
  SSL_read: function(s: PSSL; buf: Pointer; num: Integer): Integer; cdecl;
  SSL_write: function(s: PSSL; const buf: Pointer; num: Integer): Integer; cdecl;
  SSL_pending: function(s: PSSL): Integer; cdecl;
  SSL_is_init_finished: function (s: PSSL): Integer; cdecl;
  // 핸드셰이크(첫 핸드셰이크·재협상) 중이면 1
  SSL_in_init: function(const s: PSSL): Integer; cdecl;
  // 주고받은 close_notify(SSL_SENT_SHUTDOWN·SSL_RECEIVED_SHUTDOWN 비트)
  SSL_get_shutdown: function(const s: PSSL): Integer; cdecl;
  // 세션 재개를 이 컨텍스트의 세션끼리로 묶는다. 서버가 SSL_VERIFY_PEER 면 비워 둘 수 없다
  SSL_CTX_set_session_id_context: function(ctx: PSSL_CTX; const sid_ctx: PByte; sid_ctx_len: Cardinal): Integer; cdecl;

  SSL_CTX_get_cert_store: function(const Ctx: PSSL_CTX): PX509_STORE; cdecl;
  SSL_CTX_add_client_CA: function(C: PSSL_CTX; CaCert: PX509): Integer; cdecl;

  // ALPN(Application-Layer Protocol Negotiation, RFC 7301) — HTTP/2 등 차상위 프로토콜 협상
  SSL_CTX_set_alpn_protos: function(ctx: PSSL_CTX; const protos: PByte; protos_len: Cardinal): Integer; cdecl;
  SSL_CTX_set_alpn_select_cb: procedure(ctx: PSSL_CTX; cb: Pointer; arg: Pointer); cdecl;
  SSL_get0_alpn_selected: procedure(ssl: PSSL; var data: PByte; var len: Cardinal); cdecl;
  {$ENDREGION}

const
  SSL_TLSEXT_ERR_OK          = 0;   // ALPN select 콜백: 선택 성공
  SSL_TLSEXT_ERR_ALERT_FATAL = 2;   // ALPN select 콜백: 치명적 거부(no_application_protocol alert)
  SSL_TLSEXT_ERR_NOACK       = 3;   // ALPN select 콜백: 무응답(클라가 강제 h2 등이면 실패)

type
  /// <summary>ALPN 서버 선택 콜백(SSL_CTX_set_alpn_select_cb 에 전달). out/outlen=선택된 프로토콜,
  ///   in/inlen=클라가 보낸 ALPN 리스트(wire 포맷). 반환=SSL_TLSEXT_ERR_OK/NOACK/ALERT_FATAL.</summary>
  TAlpnSelectCb = function(s: PSSL; var outp: PByte; var outlen: Byte;
    const inp: PByte; inlen: Cardinal; arg: Pointer): Integer; cdecl;

/// <summary>TArray&lt;string&gt;(예 ['h2','http/1.1']) → ALPN wire 포맷(각 항목 앞 1바이트 길이).</summary>
function EncodeAlpnList(const AProtocols: TArray<string>): TBytes;
/// <summary>핸드셰이크 후 SSL 에서 협상된 ALPN 프로토콜 문자열을 읽음(없으면 빈 문자열).</summary>
function AlpnNegotiated(const ASSL: PSSL): string;

implementation

{$REGION 'uses'}
uses
  System.DllLoader;
{$ENDREGION}

{$REGION 'ALPN helpers'}
function EncodeAlpnList(const AProtocols: TArray<string>): TBytes;
var
  I, LLen, LPos: Integer;
  LProto: TBytes;
begin
  // 각 항목 = [길이(1B)][바이트들]. ASCII 만 합법.
  LLen := 0;
  for I := 0 to High(AProtocols) do
    Inc(LLen, 1 + Length(AProtocols[I]));
  SetLength(Result, LLen);
  LPos := 0;
  for I := 0 to High(AProtocols) do
  begin
    // ASCII 0x21-0x7E 만 허용(IANA registry). TEncoding.ASCII 가 비-ASCII 를 '?' 로 치환하는
    // silent corruption 차단.
    for var J := 1 to Length(AProtocols[I]) do
    begin
      var LC := Ord(AProtocols[I][J]);
      if (LC < $21) or (LC > $7E) then
        raise Exception.CreateFmt('ALPN protocol contains non-printable ASCII at %d: %s', [J, AProtocols[I]]);
    end;
    LProto := TEncoding.ASCII.GetBytes(AProtocols[I]);
    if (Length(LProto) > 255) then
      raise Exception.Create('ALPN protocol name too long: ' + AProtocols[I]);
    if (Length(LProto) = 0) then
      raise Exception.Create('ALPN protocol name empty');
    Result[LPos] := Byte(Length(LProto));
    Inc(LPos);
    Move(LProto[0], Result[LPos], Length(LProto));
    Inc(LPos, Length(LProto));
  end;
end;

function AlpnNegotiated(const ASSL: PSSL): string;
var
  LData: PByte;
  LLen: Cardinal;
  LBytes: TBytes;
begin
  Result := '';
  if (ASSL = nil) or not Assigned(SSL_get0_alpn_selected) then Exit;
  LData := nil;
  LLen := 0;
  SSL_get0_alpn_selected(ASSL, LData, LLen);
  if (LData = nil) or (LLen = 0) then Exit;
  SetLength(LBytes, LLen);
  Move(LData^, LBytes[0], LLen);
  Result := TEncoding.ASCII.GetString(LBytes);
end;
{$ENDREGION}

{$REGION 'WinCrypt (시스템 신뢰저장소)'}
const
  CRYPT32 = 'crypt32.dll';

type
  PWinCertContext = ^TWinCertContext;
  TWinCertContext = record
    dwCertEncodingType: DWORD;
    pbCertEncoded: PByte;
    cbCertEncoded: DWORD;
    pCertInfo: Pointer;
    hCertStore: Pointer;
  end;

function CertOpenSystemStoreW(hProv: Pointer; szSubsystemProtocol: PWideChar): Pointer; stdcall; external CRYPT32;
function CertEnumCertificatesInStore(hCertStore: Pointer; pPrevCertContext: PWinCertContext): PWinCertContext; stdcall; external CRYPT32;
function CertCloseStore(hCertStore: Pointer; dwFlags: DWORD): BOOL; stdcall; external CRYPT32;
{$ENDREGION}

function SSL_CTX_need_tmp_rsa(ctx: PSSL_CTX): Integer;
begin
  Result := SSL_CTX_ctrl(ctx, SSL_CTRL_NEED_TMP_RSA, 0, nil);
end;

function SSL_CTX_set_tmp_rsa(ctx: PSSL_CTX; rsa: MarshaledAString): Integer;
begin
  Result := SSL_CTX_ctrl(ctx, SSL_CTRL_SET_TMP_RSA, 0, rsa);
end;

function SSL_CTX_set_tmp_dh(ctx: PSSL_CTX; dh: MarshaledAString): Integer;
begin
  Result := SSL_CTX_ctrl(ctx, SSL_CTRL_SET_TMP_DH, 0, dh);
end;

function SSL_CTX_set_tmp_ecdh(ctx: PSSL_CTX; ecdh: PEC_KEY): Integer;
begin
  Result := SSL_CTX_ctrl(ctx, SSL_CTRL_SET_TMP_ECDH, 0, MarshaledAString(ecdh));
end;

function SSL_CTX_add_extra_chain_cert(ctx: PSSL_CTX; cert: PX509): Integer;
begin
  Result := SSL_CTX_ctrl(ctx, SSL_CTRL_EXTRA_CHAIN_CERT, 0, MarshaledAString(cert));
end;

function SSL_need_tmp_rsa(ssl: PSSL): Integer;
begin
  Result := SSL_ctrl(ssl, SSL_CTRL_NEED_TMP_RSA, 0, nil);
end;

function SSL_set_tmp_rsa(ssl: PSSL; rsa: MarshaledAString): Integer;
begin
  Result := SSL_ctrl(ssl, SSL_CTRL_SET_TMP_RSA, 0, rsa);
end;

function SSL_set_tmp_dh(ssl: PSSL; dh: MarshaledAString): Integer;
begin
  Result := SSL_ctrl(ssl, SSL_CTRL_SET_TMP_DH, 0, dh);
end;

function SSL_set_tmp_ecdh(ssl: PSSL; ecdh: MarshaledAString): Integer;
begin
  Result := SSL_ctrl(ssl, SSL_CTRL_SET_TMP_ECDH, 0, ecdh);
end;

function SSL_CTX_set_min_proto_version(ctx: PSSL_CTX; version: Integer): Integer;
begin
  Result := SSL_CTX_ctrl(ctx, SSL_CTRL_SET_MIN_PROTO_VERSION, version, nil);
end;

function SSL_CTX_set_max_proto_version(ctx: PSSL_CTX; version: Integer): Integer;
begin
  Result := SSL_CTX_ctrl(ctx, SSL_CTRL_SET_MAX_PROTO_VERSION, version, nil);
end;

function SSL_CTX_set_mode(ctx: PSSL_CTX; op: Integer): Integer;
begin
  Result := SSL_CTX_ctrl(ctx, SSL_CTRL_MODE, op, nil);
end;

function SSL_CTX_clear_mode(ctx: PSSL_CTX; op: Integer): Integer;
begin
  Result := SSL_CTX_ctrl(ctx, SSL_CTRL_CLEAR_MODE, op, nil);
end;

function SSL_CTX_get_mode(ctx: PSSL_CTX): Integer;
begin
  Result := SSL_CTX_ctrl(ctx, SSL_CTRL_MODE, 0, nil);
end;

function SSL_set_tlsext_host_name(ssl: PSSL; const AHostName: string): Integer;
var
  LHost: RawByteString;
begin
  // OpenSSL 이 이름 문자열을 내부 복사하므로 호출 동안만 유효하면 됨
  LHost := UTF8Encode(AHostName);
  Result := SSL_ctrl(ssl, SSL_CTRL_SET_TLSEXT_HOSTNAME, TLSEXT_NAMETYPE_host_name,
    PAnsiChar(LHost));
end;

function BIO_eof(bp: PBIO): Boolean;
begin
  Result := (BIO_ctrl(bp, BIO_CTRL_EOF, 0, nil) <> 0);
end;

function BIO_pending(bp: PBIO): Integer;
begin
  Result := BIO_ctrl(bp, BIO_CTRL_PENDING, 0, nil);
end;

function BIO_get_mem_data(bp: PBIO; parg: Pointer): Integer;
begin
  Result := BIO_ctrl(bp, BIO_CTRL_INFO, 0, parg);
end;

function BIO_should_retry(b: PBIO): Boolean;
begin
  // 주의: 구조체 오프셋을 짐작해 flags 를 읽던 BIO_get_flags 는 버렸다 — bio_st 는 1.1.0 부터
  //   불투명해 배치가 바뀌면 엉뚱한 칸을 읽는다. 공개 접근자로 묻는다.
  Result := (BIO_test_flags(b, BIO_FLAGS_SHOULD_RETRY) <> 0);
end;

function SSL_CTX_clear_chain_certs(ctx: PSSL_CTX): Integer;
begin
  // SSL_CTX_set0_chain(ctx, NULL) 과 같다
  Result := SSL_CTX_ctrl(ctx, SSL_CTRL_CHAIN, 0, nil);
end;

function SSL_CTX_add1_chain_cert(ctx: PSSL_CTX; cert: PX509): Integer;
begin
  Result := SSL_CTX_ctrl(ctx, SSL_CTRL_CHAIN_CERT, 1, MarshaledAString(cert));
end;

function SSL_is_fatal_error(ssl_error: Integer): Boolean;
begin
	case ssl_error of
		SSL_ERROR_NONE,
		SSL_ERROR_WANT_READ,
		SSL_ERROR_WANT_WRITE,
		SSL_ERROR_WANT_CONNECT,
		SSL_ERROR_WANT_ACCEPT: Result := False;
  else
    Result := True;
	end;
end;

function SSL_error_message(ssl_error: Integer): string;
begin
  // 주의: SSL_get_error 의 코드(1..8)는 ERR 큐의 코드가 아니다 — ERR_error_string_n 에
  //   넘기면 「error:00000001:lib(0)::reason(1)」 같은 무의미한 글자가 나온다.
  case ssl_error of
    SSL_ERROR_NONE:
    begin
      Result := 'SSL_ERROR_NONE';
    end;
    SSL_ERROR_SSL:
    begin
      Result := 'SSL_ERROR_SSL';
    end;
    SSL_ERROR_WANT_READ:
    begin
      Result := 'SSL_ERROR_WANT_READ';
    end;
    SSL_ERROR_WANT_WRITE:
    begin
      Result := 'SSL_ERROR_WANT_WRITE';
    end;
    SSL_ERROR_WANT_X509_LOOKUP:
    begin
      Result := 'SSL_ERROR_WANT_X509_LOOKUP';
    end;
    SSL_ERROR_SYSCALL:
    begin
      Result := 'SSL_ERROR_SYSCALL';
    end;
    SSL_ERROR_ZERO_RETURN:
    begin
      Result := 'SSL_ERROR_ZERO_RETURN';
    end;
    SSL_ERROR_WANT_CONNECT:
    begin
      Result := 'SSL_ERROR_WANT_CONNECT';
    end;
    SSL_ERROR_WANT_ACCEPT:
    begin
      Result := 'SSL_ERROR_WANT_ACCEPT';
    end;
  else
    Result := Format('SSL_ERROR(%d)', [ssl_error]);
  end;
end;

function ERR_error_message(err: Cardinal): string;
begin
  var LBuf: array[0..511] of AnsiChar;
  ERR_error_string_n(err, @LBuf[0], Length(LBuf));
  Result := string(AnsiString(PAnsiChar(@LBuf[0])));
end;

function ERR_drain_messages: TArray<string>;
begin
  Result := nil;
  if not Assigned(ERR_get_error) then
  begin
    Exit;
  end;

  var LErr := ERR_get_error();
  while (LErr <> 0) do
  begin
    Result := Result + [ERR_error_message(LErr)];
    LErr := ERR_get_error();
  end;
end;

// 예외 메시지에 붙일 OpenSSL 사유(큐를 비운다). 비어 있으면 '알 수 없음'
function _ERR_drain_text: string;
begin
  Result := string.Join('; ', ERR_drain_messages);
  if (Result = '') then
  begin
    Result := '알 수 없음';
  end;
end;

// PEM 을 더 읽을 블록이 없을 때(뒤의 공백·다른 종류 블록 포함) 나는 오류인가.
// 주의: 오류 코드의 비트 배치가 3.0 에서 바뀌었다(라이브러리 24→23 비트, 사유 12→23 비트).
function _IsPemNoStartLine(AErr: Cardinal): Boolean;
const
  ERR_LIB_PEM = 9;
  PEM_R_NO_START_LINE = 108;
begin
  if (AErr = 0) then
  begin
    Exit(False);
  end;

  if (TSSLTools.SSLVersion >= $30000000) then
  begin
    // 최상위 비트는 시스템 오류 표식
    if ((AErr and $80000000) <> 0) then
    begin
      Exit(False);
    end;

    Result := (((AErr shr 23) and $FF) = ERR_LIB_PEM) and ((AErr and $7FFFFF) = PEM_R_NO_START_LINE);
  end
  else
  begin
    Result := (((AErr shr 24) and $FF) = ERR_LIB_PEM) and ((AErr and $FFF) = PEM_R_NO_START_LINE);
  end;
end;

{ TSSLTools }

class function TSSLTools.NewCTX(AMeth: PSSL_METHOD): PSSL_CTX;
begin
  if (AMeth = nil) then
    AMeth := TLS_method();
  Result := SSL_CTX_new(AMeth);
end;

class function TSSLTools.SSLVersion: Longword;
begin
  Result := FSslVersion;
end;

class constructor TSSLTools.Create;
begin
  InitializeCriticalSection(FLoadLock);
  InitializeCriticalSection(FRootLock);
end;

class destructor TSSLTools.Destroy;
begin
  // 주의: FLoadLock 은 지우지 않는다 — 이 유닛이 정리된 뒤에 늦게 풀리는 소켓이 UnloadSSL 을 부르면
  //   지운 잠금에 들어가 종료 시 AV 가 난다. 프로세스가 끝나며 OS 가 회수한다.
  // OpenSSL 1.1+/3.x 는 프로세스 종료 시 자동(atexit)으로 정리되므로 OPENSSL_cleanup 을
  // 명시 호출하지 않는다.
  // (마지막 SSL 소켓 해제 시 UnloadSslLibs 가 DLL 을 FreeLibrary 하면 OPENSSL_cleanup
  //  함수 포인터가 dangling 이 되어, 여기서 호출하면 종료 시 AV 가 발생했었음.
  //  SslUninit 주석대로 명시 정리는 불필요하며 재초기화도 방해함)
end;

class procedure TSSLTools.FreeCTX(var AContext: PSSL_CTX);
begin
  SSL_CTX_free(AContext);
  AContext := nil;
end;

class procedure TSSLTools.LoadSystemRootCerts(const ACtx: PSSL_CTX);
const
  STORE_NAMES: array[0..1] of string = ('ROOT', 'CA');  // 신뢰 앵커 + 중간 CA
var
  LX509Store: PX509_STORE;
  LWinStore: Pointer;
  LCertCtx: PWinCertContext;
  LX509: PX509;
  LP: PByte;
  LName: string;
  LCerts: TArray<PX509>;
begin
  if (ACtx = nil) or (not Assigned(d2i_X509)) then Exit;

  LX509Store := SSL_CTX_get_cert_store(ACtx);
  if (LX509Store = nil) then Exit;

  // 주의: 저장소 전체(수백 개)를 열어 DER 을 푸는 일이 비싸다 — 연결마다 컨텍스트를 만드는 클라이언트가
  //   매번 하지 않게 프로세스에 한 번만 읽어 두고, 컨텍스트에는 참조만 더한다(X509_STORE_add_cert 가 참조를 올린다).
  //   읽어 둔 것은 풀지 않는다 — OpenSSL DLL 도 프로세스가 끝날 때까지 남는다(UnloadSslLibs 참조).
  EnterCriticalSection(FRootLock);
  try
    if not FRootsLoaded then
    begin
      for LName in STORE_NAMES do
      begin
        LWinStore := CertOpenSystemStoreW(nil, PWideChar(LName));
        if (LWinStore = nil) then Continue;
        try
          LCertCtx := CertEnumCertificatesInStore(LWinStore, nil);
          while (LCertCtx <> nil) do
          begin
            LP := LCertCtx.pbCertEncoded;
            LX509 := d2i_X509(nil, LP, LCertCtx.cbCertEncoded);
            if (LX509 <> nil) then
            begin
              FRootCerts := FRootCerts + [LX509];
            end;

            LCertCtx := CertEnumCertificatesInStore(LWinStore, LCertCtx);
          end;
        finally
          CertCloseStore(LWinStore, 0);
        end;
      end;

      FRootsLoaded := True;
    end;

    LCerts := FRootCerts;
  finally
    LeaveCriticalSection(FRootLock);
  end;

  for LX509 in LCerts do
  begin
    // 중복 인증서는 X509_STORE_add_cert 가 실패를 반환하지만 무시(이미 존재)
    X509_STORE_add_cert(LX509Store, LX509);
  end;

  // 중복으로 쌓인 오류가 다음 SSL_get_error 의 판정에 섞이지 않게 비운다
  ERR_clear_error();
end;

class procedure TSSLTools.LoadSSL;
begin
  // 주의: <b>참조 카운트만 원자적으로 올려서는 안 된다.</b> 두 스레드가 동시에 들어오면 둘째는 카운트가 1 이
  //   아니라서 곧바로 돌아가는데, 그때 첫째는 아직 함수 포인터를 채우는 중이다 — 둘째가 nil 포인터를 부른다.
  //   잠금 안에서 초기화를 끝낸 뒤에야 둘째가 나간다.
  // 주의: 로드가 실패해도 카운트는 올린 채 둔다 — 소켓 생성자가 실패하면 소멸자가 UnloadSSL 을 부르므로 짝이 맞는다.
  //   대신 FLoaded 가 False 로 남아 다음 호출이 다시 로드한다.
  EnterCriticalSection(FLoadLock);
  try
    Inc(FRef);
    if FLoaded then Exit;

    LoadSslLibs;

    SslInit;

    FLoaded := True;
  finally
    LeaveCriticalSection(FLoadLock);
  end;
end;

class procedure TSSLTools.UnloadSSL;
begin
  EnterCriticalSection(FLoadLock);
  try
    if (FRef <= 0) then Exit;

    Dec(FRef);
    if (FRef <> 0) or not FLoaded then Exit;

    FLoaded := False;

    SslUninit;

    UnloadSslLibs;
  finally
    LeaveCriticalSection(FLoadLock);
  end;
end;

class procedure TSSLTools.SetCertificate(AContext: PSSL_CTX; ACertBuf: Pointer;
  ACertBufSize: Integer);
begin
  // 앞선 호출이 남긴 오류가 이번 실패 사유로 섞여 나오지 않게 비운다
  ERR_clear_error();

  var LBIOCert := BIO_new_mem_buf(ACertBuf, ACertBufSize);
  if (LBIOCert = nil) then
  begin
    raise ESsl.Create('인증서 버퍼를 할당하지 못했습니다.');
  end;

  var LLeaf: PX509 := nil;
  var LChain: TArray<PX509> := nil;
  try
    LLeaf := PEM_read_bio_X509_AUX(LBIOCert, nil, nil, nil);
    if (LLeaf = nil) then
    begin
      raise ESsl.CreateFmt('인증서를 읽지 못했습니다: %s', [_ERR_drain_text]);
    end;

    // 나머지는 중간 인증서다. 주의: BIO_eof 로 끝을 재면 PEM 뒤의 줄바꿈 하나에도 「다음 인증서
    //   읽기 실패」로 예외가 났다. 블록이 더 없다는 NO_START_LINE 만 정상 끝으로 본다
    //   (뒤에 붙은 개인 키 블록도 여기에 해당한다).
    while True do
    begin
      var LNext := PEM_read_bio_X509(LBIOCert, nil, nil, nil);
      if (LNext = nil) then
      begin
        if not _IsPemNoStartLine(ERR_peek_last_error()) then
        begin
          raise ESsl.CreateFmt('중간 인증서를 읽지 못했습니다: %s', [_ERR_drain_text]);
        end;

        ERR_clear_error();
        Break;
      end;

      LChain := LChain + [LNext];
    end;

    // 다 읽은 뒤에야 컨텍스트를 바꾼다 — 중간에 실패하면 옛 설정이 그대로 남는다
    if (SSL_CTX_use_certificate(AContext, LLeaf) <= 0) then
    begin
      raise ESsl.CreateFmt('인증서를 설정하지 못했습니다: %s', [_ERR_drain_text]);
    end;

    // 주의: 중간 인증서는 X509_STORE 가 아니라 「이 인증서의 체인」으로 싣는다. 저장소는 피어 검증의
    //   신뢰 앵커 자리라, 거기 넣으면 중간 CA 가 루트처럼 신뢰되어 SetVerifyCert·
    //   RequireClientCert 의 검증이 넓어진다. 완전한 체인은 ssllabs A 등급 조건이기도 하다.
    if (SSL_CTX_clear_chain_certs(AContext) <= 0) then
    begin
      raise ESsl.CreateFmt('인증서 체인을 비우지 못했습니다: %s', [_ERR_drain_text]);
    end;

    for var LChainCert in LChain do
    begin
      if (SSL_CTX_add1_chain_cert(AContext, LChainCert) <= 0) then
      begin
        raise ESsl.CreateFmt('중간 인증서를 체인에 넣지 못했습니다: %s', [_ERR_drain_text]);
      end;
    end;
  finally
    for var LOwned in LChain do
    begin
      X509_free(LOwned);
    end;

    if (LLeaf <> nil) then
    begin
      X509_free(LLeaf);
    end;

    BIO_free(LBIOCert);
  end;
end;

class procedure TSSLTools.SetCertificate(AContext: PSSL_CTX;
  const ACertBytes: TBytes);
begin
  SetCertificate(AContext, Pointer(ACertBytes), Length(ACertBytes));
end;

class procedure TSSLTools.AddTrustedCert(const ACtx: PSSL_CTX; const ACertPem: string);
var
  LBytes: TBytes;
  LBIO: PBIO;
  LX509: PX509;
  LStore: PX509_STORE;
begin
  if (ACtx = nil) or (Trim(ACertPem) = '') then Exit;

  LStore := SSL_CTX_get_cert_store(ACtx);
  if (LStore = nil) then
    raise ESsl.Create('Failed to retrieve certificate store.');

  LBytes := TEncoding.UTF8.GetBytes(ACertPem);
  LBIO := BIO_new_mem_buf(Pointer(LBytes), Length(LBytes));
  if (LBIO = nil) then
    raise ESsl.Create('Failed to allocate CA cert buffer.');
  try
    // PEM 에 여러 CA 가 연결될 수 있으므로 EOF 까지 반복
    while not BIO_eof(LBIO) do
    begin
      LX509 := PEM_read_bio_X509(LBIO, nil, nil, nil);
      if (LX509 = nil) then Break;
      X509_STORE_add_cert(LStore, LX509);   // 중복은 실패 반환→무시
      X509_free(LX509);
    end;
  finally
    BIO_free(LBIO);
  end;
end;

class procedure TSSLTools.SetCertificate(AContext: PSSL_CTX;
  const ACertStr: string);
begin
  SetCertificate(AContext, TEncoding.ANSI.GetBytes(ACertStr));
end;

class procedure TSSLTools.SetCertificateFile(AContext: PSSL_CTX;
  const ACertFile: string);
begin
  SetCertificate(AContext, TFile.ReadAllBytes(ACertFile));
end;

class procedure TSSLTools.SetPrivateKey(AContext: PSSL_CTX; APKeyBuf: Pointer;
  APKeyBufSize: Integer);
begin
  ERR_clear_error();

  var LBIOKey := BIO_new_mem_buf(APKeyBuf, APKeyBufSize);
  if (LBIOKey = nil) then
  begin
    raise ESsl.Create('개인 키 버퍼를 할당하지 못했습니다.');
  end;

  try
    var LSSLPKey := PEM_read_bio_PrivateKey(LBIOKey, nil, nil, nil);
    if (LSSLPKey = nil) then
    begin
      raise ESsl.CreateFmt('개인 키를 읽지 못했습니다: %s', [_ERR_drain_text]);
    end;

    try
      // 주의: 설치하기 <u>전에</u> 인증서와 맞춰 본다. 설치한 뒤에 검사하면 예외가 나도
      //   맞지 않는 키가 컨텍스트에 남아 이후 핸드셰이크가 전부 실패한다.
      //   인증서가 없으면 맞춰 볼 수 없으므로 거부한다(check_private_key 도 실패한다).
      var LCert := SSL_CTX_get0_certificate(AContext);
      if (LCert = nil) then
      begin
        raise ESsl.Create('개인 키보다 인증서를 먼저 설정해야 합니다.');
      end;

      if (X509_check_private_key(LCert, LSSLPKey) <> 1) then
      begin
        raise ESsl.CreateFmt('개인 키가 인증서의 공개 키와 맞지 않습니다: %s', [_ERR_drain_text]);
      end;

      if (SSL_CTX_use_PrivateKey(AContext, LSSLPKey) <= 0) then
      begin
        raise ESsl.CreateFmt('개인 키를 설정하지 못했습니다: %s', [_ERR_drain_text]);
      end;
    finally
      EVP_PKEY_free(LSSLPKey);
    end;
  finally
    BIO_free(LBIOKey);
  end;

  if (SSL_CTX_check_private_key(AContext) <= 0) then
  begin
    raise ESsl.CreateFmt('개인 키가 인증서의 공개 키와 맞지 않습니다: %s', [_ERR_drain_text]);
  end;
end;

class procedure TSSLTools.SetPrivateKey(AContext: PSSL_CTX;
  const APKeyBytes: TBytes);
begin
  SetPrivateKey(AContext, Pointer(APKeyBytes), Length(APKeyBytes));
end;

class procedure TSSLTools.SetPrivateKey(AContext: PSSL_CTX;
  const APKeyStr: string);
begin
  SetPrivateKey(AContext, TEncoding.ANSI.GetBytes(APKeyStr));
end;

class procedure TSSLTools.SetPrivateKeyFile(AContext: PSSL_CTX;
  const APKeyFile: string);
begin
  SetPrivateKey(AContext, TFile.ReadAllBytes(APKeyFile));
end;

class procedure TSSLTools.SslInit;
begin
  if (FSslLibHandle = 0) or (FCryptoLibHandle = 0) then Exit;

  // OpenSSL 라이브러리의 SSL/TLS 부분 초기화
  OPENSSL_init_ssl(
    OPENSSL_INIT_LOAD_SSL_STRINGS,
    nil);

  // OpenSSL 의 암호화 및 암호학 라이브러리 초기화
  OPENSSL_init_crypto(
    OPENSSL_INIT_LOAD_CRYPTO_STRINGS or
    OPENSSL_INIT_ADD_ALL_CIPHERS or
    OPENSSL_INIT_ADD_ALL_DIGESTS,
    nil);

  // OpenSSL 버전 번호 가져오기
  FSslVersion := OpenSSL_version_num();
end;

class procedure TSSLTools.SslUninit;
begin
  if (FSslLibHandle = 0) or (FCryptoLibHandle = 0) then Exit;

  // 리소스 회수
  // openssl 1.1.0 이상 버전에서는 더 이상 OPENSSL_cleanup() 을 명시적으로 호출하여 리소스를 해제할 필요가 없다
  // ssl 라이브러리가 언로드될 때 리소스가 자동으로 회수된다
  // 여기서 명시적으로 호출하면 오히려 OPENSSL_init_ssl() 과 OPENSSL_init_crypto() 의 재실행이 실패하게 된다
end;

class function TSSLTools.GetSslLibPath: string;
begin
  if (FLibPath <> '') then
    Result := IncludeTrailingPathDelimiter(FLibPath)
  else
    Result := FLibPath;
end;

class function TSSLTools.LoadSslLib(const ALibName: string): TLibHandle;
begin
  if FLibPath <> '' then
  begin
    Result := SafeLoadLibrary(GetSslLibPath + ALibName);
    Exit;
  end;

  // 경로를 정하지 않았으면 이름으로 먼저, 실패하면 PATH 아래 비트수에 맞는 사본(32비트는 win32\)을 읽는다.
  Result := TDllLoader.Load(ALibName);
end;

class function TSSLTools.GetSslLibProc(const ALibHandle: TLibHandle; const AProcName: string): Pointer;
begin
  Result := GetProcAddress(ALibHandle, PChar(AProcName));

  if (Result = nil) then
    raise ESslInvalidProc.CreateFmt('Invalid SSL interface function: %s', [AProcName]);
end;

class procedure TSSLTools.LoadSslLibs;
var
  LCryptoLibName, LSslLibName: string;
  LCryptoLibs, LSslLibs: TArray<string>;
begin
  if (FCryptoLibHandle = 0) then
  begin
    if (FLibCRYPTO <> '') then
      LCryptoLibs := [FLibCRYPTO]
    else if (LIBCRYPTO_NAME <> '') then
      LCryptoLibs := [LIBCRYPTO_NAME]
    else
      LCryptoLibs := ['libcrypto.so.3', 'libcrypto.so.1.1', 'libcrypto.so'];

    FCryptoLibHandle := 0;
    for LCryptoLibName in LCryptoLibs do
    begin
      FCryptoLibHandle := LoadSslLib(LCryptoLibName);
      if (FCryptoLibHandle > 0) then
      begin
        FLibCRYPTO := LCryptoLibName;
        Break;
      end;
    end;
    if (FCryptoLibHandle = 0) then
      raise ESslInvalidLib.Create('No available libcrypto library.');

    @OpenSSL_version_num := GetSslLibProc(FCryptoLibHandle, 'OpenSSL_version_num');
    @OPENSSL_init_crypto := GetSslLibProc(FCryptoLibHandle, 'OPENSSL_init_crypto');
    @OPENSSL_cleanup := GetSslLibProc(FCryptoLibHandle, 'OPENSSL_cleanup');

    @ERR_error_string_n := GetSslLibProc(FCryptoLibHandle, 'ERR_error_string_n');
    @ERR_get_error := GetSslLibProc(FCryptoLibHandle, 'ERR_get_error');
    @ERR_peek_last_error := GetSslLibProc(FCryptoLibHandle, 'ERR_peek_last_error');
    @ERR_clear_error := GetSslLibProc(FCryptoLibHandle, 'ERR_clear_error');

    @EVP_PKEY_free := GetSslLibProc(FCryptoLibHandle, 'EVP_PKEY_free');

    @EVP_MD_CTX_new := GetSslLibProc(FCryptoLibHandle, 'EVP_MD_CTX_new');
    @EVP_MD_CTX_free := GetSslLibProc(FCryptoLibHandle, 'EVP_MD_CTX_free');
    @EVP_sha256 := GetSslLibProc(FCryptoLibHandle, 'EVP_sha256');
    @EVP_DigestVerifyInit := GetSslLibProc(FCryptoLibHandle, 'EVP_DigestVerifyInit');
    @EVP_DigestUpdate := GetSslLibProc(FCryptoLibHandle, 'EVP_DigestUpdate');
    @EVP_DigestVerifyFinal := GetSslLibProc(FCryptoLibHandle, 'EVP_DigestVerifyFinal');
    @EVP_DigestSignInit := GetSslLibProc(FCryptoLibHandle, 'EVP_DigestSignInit');
    @EVP_DigestSignFinal := GetSslLibProc(FCryptoLibHandle, 'EVP_DigestSignFinal');
    @BN_bin2bn := GetSslLibProc(FCryptoLibHandle, 'BN_bin2bn');
    @BN_free := GetSslLibProc(FCryptoLibHandle, 'BN_free');
    @RSA_new := GetSslLibProc(FCryptoLibHandle, 'RSA_new');
    @RSA_free := GetSslLibProc(FCryptoLibHandle, 'RSA_free');
    @RSA_set0_key := GetSslLibProc(FCryptoLibHandle, 'RSA_set0_key');
    @EVP_PKEY_new := GetSslLibProc(FCryptoLibHandle, 'EVP_PKEY_new');
    @EVP_PKEY_assign := GetSslLibProc(FCryptoLibHandle, 'EVP_PKEY_assign');

    @BIO_new := GetSslLibProc(FCryptoLibHandle, 'BIO_new');
    @BIO_ctrl := GetSslLibProc(FCryptoLibHandle, 'BIO_ctrl');
    @BIO_new_mem_buf := GetSslLibProc(FCryptoLibHandle, 'BIO_new_mem_buf');
    @BIO_free := GetSslLibProc(FCryptoLibHandle, 'BIO_free');
    @BIO_s_mem := GetSslLibProc(FCryptoLibHandle, 'BIO_s_mem');
    @BIO_read := GetSslLibProc(FCryptoLibHandle, 'BIO_read');
    @BIO_write := GetSslLibProc(FCryptoLibHandle, 'BIO_write');
    @BIO_test_flags := GetSslLibProc(FCryptoLibHandle, 'BIO_test_flags');

    @EC_KEY_new_by_curve_name := GetSslLibProc(FCryptoLibHandle, 'EC_KEY_new_by_curve_name');
    @EC_KEY_free := GetSslLibProc(FCryptoLibHandle, 'EC_KEY_free');

    @X509_get_issuer_name := GetSslLibProc(FCryptoLibHandle, 'X509_get_issuer_name');
    @X509_get_subject_name := GetSslLibProc(FCryptoLibHandle, 'X509_get_subject_name');
    @X509_free := GetSslLibProc(FCryptoLibHandle, 'X509_free');
    @X509_NAME_print_ex := GetSslLibProc(FCryptoLibHandle, 'X509_NAME_print_ex');
    @X509_get_ext_d2i := GetSslLibProc(FCryptoLibHandle, 'X509_get_ext_d2i');

    @X509_check_private_key := GetSslLibProc(FCryptoLibHandle, 'X509_check_private_key');
    @X509_STORE_add_cert := GetSslLibProc(FCryptoLibHandle, 'X509_STORE_add_cert');
    @X509_VERIFY_PARAM_set1_ip_asc := GetSslLibProc(FCryptoLibHandle, 'X509_VERIFY_PARAM_set1_ip_asc');
    @d2i_X509 := GetSslLibProc(FCryptoLibHandle, 'd2i_X509');

    @OPENSSL_sk_num := GetSslLibProc(FCryptoLibHandle, 'OPENSSL_sk_num');
    @OPENSSL_sk_pop := GetSslLibProc(FCryptoLibHandle, 'OPENSSL_sk_pop');

    @PEM_read_bio_X509 := GetSslLibProc(FCryptoLibHandle, 'PEM_read_bio_X509');
    @PEM_read_bio_X509_AUX := GetSslLibProc(FCryptoLibHandle, 'PEM_read_bio_X509_AUX');
    @PEM_read_bio_PrivateKey := GetSslLibProc(FCryptoLibHandle, 'PEM_read_bio_PrivateKey');

    @CMS_sign := GetSslLibProc(FCryptoLibHandle, 'CMS_sign');
    @CMS_encrypt := GetSslLibProc(FCryptoLibHandle, 'CMS_encrypt');
    @CMS_verify := GetSslLibProc(FCryptoLibHandle, 'CMS_verify');
    @CMS_decrypt := GetSslLibProc(FCryptoLibHandle, 'CMS_decrypt');
    @CMS_ContentInfo_free := GetSslLibProc(FCryptoLibHandle, 'CMS_ContentInfo_free');
    @SMIME_write_CMS := GetSslLibProc(FCryptoLibHandle, 'SMIME_write_CMS');
    @SMIME_read_CMS := GetSslLibProc(FCryptoLibHandle, 'SMIME_read_CMS');

    @d2i_PKCS12_bio := GetSslLibProc(FCryptoLibHandle, 'd2i_PKCS12_bio');
    @PKCS12_parse := GetSslLibProc(FCryptoLibHandle, 'PKCS12_parse');
    @PKCS12_free := GetSslLibProc(FCryptoLibHandle, 'PKCS12_free');

    @OPENSSL_sk_new_null := GetSslLibProc(FCryptoLibHandle, 'OPENSSL_sk_new_null');
    @OPENSSL_sk_push := GetSslLibProc(FCryptoLibHandle, 'OPENSSL_sk_push');
    @OPENSSL_sk_free := GetSslLibProc(FCryptoLibHandle, 'OPENSSL_sk_free');
    @OPENSSL_sk_pop_free := GetSslLibProc(FCryptoLibHandle, 'OPENSSL_sk_pop_free');

    @EVP_aes_256_cbc := GetSslLibProc(FCryptoLibHandle, 'EVP_aes_256_cbc');
  end;

  if (FSslLibHandle = 0) then
  begin
    if (FLibSSL <> '') then
      LSslLibs := [FLibSSL]
    else if (LIBSSL_NAME <> '') then
      LSslLibs := [LIBSSL_NAME]
    else
      LSslLibs := ['libssl.so.3', 'libssl.so.1.1', 'libssl.so'];

    FSslLibHandle := 0;
    for LSslLibName in LSslLibs do
    begin
      FSslLibHandle := LoadSslLib(LSslLibName);
      if (FSslLibHandle > 0) then
      begin
        FLibSSL := LSslLibName;
        Break;
      end;
    end;
    if (FSslLibHandle = 0) then
      raise ESslInvalidLib.Create('No available libssl library.');

    @OPENSSL_init_ssl := GetSslLibProc(FSslLibHandle, 'OPENSSL_init_ssl');

    @TLS_method := GetSslLibProc(FSslLibHandle, 'TLS_method');
    @TLS_client_method := GetSslLibProc(FSslLibHandle, 'TLS_client_method');
    @TLS_server_method := GetSslLibProc(FSslLibHandle, 'TLS_server_method');

    @SSL_CTX_new := GetSslLibProc(FSslLibHandle, 'SSL_CTX_new');
    @SSL_CTX_free := GetSslLibProc(FSslLibHandle, 'SSL_CTX_free');
    @SSL_CTX_ctrl := GetSslLibProc(FSslLibHandle, 'SSL_CTX_ctrl');
    @SSL_CTX_set_options := GetSslLibProc(FSslLibHandle, 'SSL_CTX_set_options');
    @SSL_CTX_clear_options := GetSslLibProc(FSslLibHandle, 'SSL_CTX_clear_options');
    @SSL_CTX_get_options := GetSslLibProc(FSslLibHandle, 'SSL_CTX_get_options');
    @SSL_set_options := GetSslLibProc(FSslLibHandle, 'SSL_set_options');
    @SSL_clear_options := GetSslLibProc(FSslLibHandle, 'SSL_clear_options');
    @SSL_get_options := GetSslLibProc(FSslLibHandle, 'SSL_get_options');
    @SSL_CTX_set_verify := GetSslLibProc(FSslLibHandle, 'SSL_CTX_set_verify');
    @SSL_CTX_set_cipher_list := GetSslLibProc(FSslLibHandle, 'SSL_CTX_set_cipher_list');
    @SSL_CTX_set_ciphersuites := GetSslLibProc(FSslLibHandle, 'SSL_CTX_set_ciphersuites');
    @SSL_CTX_use_PrivateKey := GetSslLibProc(FSslLibHandle, 'SSL_CTX_use_PrivateKey');
    @SSL_CTX_use_certificate := GetSslLibProc(FSslLibHandle, 'SSL_CTX_use_certificate');
    @SSL_CTX_check_private_key := GetSslLibProc(FSslLibHandle, 'SSL_CTX_check_private_key');
    @SSL_CTX_get0_certificate := GetSslLibProc(FSslLibHandle, 'SSL_CTX_get0_certificate');

    @SSL_new := GetSslLibProc(FSslLibHandle, 'SSL_new');
    @SSL_set_bio := GetSslLibProc(FSslLibHandle, 'SSL_set_bio');
    @SSL_get_error := GetSslLibProc(FSslLibHandle, 'SSL_get_error');

    @SSL_ctrl := GetSslLibProc(FSslLibHandle, 'SSL_ctrl');
    @SSL_set1_host := GetSslLibProc(FSslLibHandle, 'SSL_set1_host');
    @SSL_get0_param := GetSslLibProc(FSslLibHandle, 'SSL_get0_param');

    @SSL_shutdown := GetSslLibProc(FSslLibHandle, 'SSL_shutdown');
    @SSL_free := GetSslLibProc(FSslLibHandle, 'SSL_free');

    @SSL_set_connect_state := GetSslLibProc(FSslLibHandle, 'SSL_set_connect_state');
    @SSL_set_accept_state := GetSslLibProc(FSslLibHandle, 'SSL_set_accept_state');
    @SSL_set_fd := GetSslLibProc(FSslLibHandle, 'SSL_set_fd');
    @SSL_accept := GetSslLibProc(FSslLibHandle, 'SSL_accept');
    @SSL_connect := GetSslLibProc(FSslLibHandle, 'SSL_connect');
    @SSL_do_handshake := GetSslLibProc(FSslLibHandle, 'SSL_do_handshake');
    @SSL_read := GetSslLibProc(FSslLibHandle, 'SSL_read');
    @SSL_write := GetSslLibProc(FSslLibHandle, 'SSL_write');
    @SSL_pending := GetSslLibProc(FSslLibHandle, 'SSL_pending');
    @SSL_is_init_finished := GetSslLibProc(FSslLibHandle, 'SSL_is_init_finished');
    @SSL_in_init := GetSslLibProc(FSslLibHandle, 'SSL_in_init');
    @SSL_get_shutdown := GetSslLibProc(FSslLibHandle, 'SSL_get_shutdown');
    @SSL_CTX_set_session_id_context := GetSslLibProc(FSslLibHandle, 'SSL_CTX_set_session_id_context');

    @SSL_CTX_get_cert_store := GetSslLibProc(FSslLibHandle, 'SSL_CTX_get_cert_store');
    @SSL_CTX_add_client_CA := GetSslLibProc(FSslLibHandle, 'SSL_CTX_add_client_CA');

    @SSL_CTX_set_alpn_protos := GetSslLibProc(FSslLibHandle, 'SSL_CTX_set_alpn_protos');
    @SSL_CTX_set_alpn_select_cb := GetSslLibProc(FSslLibHandle, 'SSL_CTX_set_alpn_select_cb');
    @SSL_get0_alpn_selected := GetSslLibProc(FSslLibHandle, 'SSL_get0_alpn_selected');
  end;
end;

class procedure TSSLTools.UnloadSslLibs;
begin
  // OpenSSL DLL 은 한 번 로드되면 프로세스 수명 동안 유지한다(FreeLibrary 하지 않음).
  // 비동기 구조상 SSL 연결/컨텍스트가 소켓·라이브러리보다 늦게 해제될 수 있는데,
  // 여기서 FreeLibrary 로 언로드하면 이후의 SSL_free/SSL_CTX_free 등이 언로드된 모듈을
  // 호출하여 종료 시 AV 가 발생한다. 라이브러리 메모리는 프로세스 종료 시 OS 가 회수한다.
  // (재로드 비용 절감 효과도 있음)
end;

end.
