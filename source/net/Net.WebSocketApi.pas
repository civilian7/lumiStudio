// Low-level binding of the Windows WebSocket Protocol Component (websocket.dll, WSPC).
// Handles WebSocket framing on top of http.sys opaque mode.
// Win64 only; structures use the default alignment of the SDK websocket.h.
unit Net.WebSocketApi;

interface

{$REGION 'uses'}
uses
  Winapi.Windows;
{$ENDREGION}

const
  WEBSOCKET_DLL = 'websocket.dll';

const
  // WEB_SOCKET_BUFFER_TYPE: SDK high-bit-set enum values
  WEB_SOCKET_UTF8_MESSAGE_TYPE        = $80000000;
  WEB_SOCKET_UTF8_FRAGMENT_TYPE       = $80000001;
  WEB_SOCKET_BINARY_MESSAGE_TYPE      = $80000002;
  WEB_SOCKET_BINARY_FRAGMENT_TYPE     = $80000003;
  WEB_SOCKET_CLOSE_TYPE               = $80000004;
  WEB_SOCKET_PING_PONG_TYPE           = $80000005;
  WEB_SOCKET_UNSOLICITED_PONG_TYPE    = $80000006;

  // WEB_SOCKET_ACTION — 0..4
  WEB_SOCKET_NO_ACTION                         = 0;
  WEB_SOCKET_SEND_TO_NETWORK_ACTION            = 1;
  WEB_SOCKET_INDICATE_SEND_COMPLETE_ACTION     = 2;
  WEB_SOCKET_RECEIVE_FROM_NETWORK_ACTION       = 3;
  WEB_SOCKET_INDICATE_RECEIVE_COMPLETE_ACTION  = 4;

  // WEB_SOCKET_ACTION_QUEUE: bit flags (1/2/3)
  WEB_SOCKET_SEND_ACTION_QUEUE        = 1;
  WEB_SOCKET_RECEIVE_ACTION_QUEUE     = 2;
  WEB_SOCKET_ALL_ACTION_QUEUE         = 3;   // SEND or RECEIVE

  // WEB_SOCKET_PROPERTY_TYPE — 0..6
  WEB_SOCKET_RECEIVE_BUFFER_SIZE_PROPERTY_TYPE                = 0;
  WEB_SOCKET_SEND_BUFFER_SIZE_PROPERTY_TYPE                   = 1;
  WEB_SOCKET_DISABLE_MASKING_PROPERTY_TYPE                    = 2;
  WEB_SOCKET_ALLOCATED_BUFFER_PROPERTY_TYPE                   = 3;
  WEB_SOCKET_DISABLE_UTF8_VERIFICATION_PROPERTY_TYPE          = 4;
  WEB_SOCKET_KEEPALIVE_INTERVAL_PROPERTY_TYPE                 = 5;
  WEB_SOCKET_SUPPORTED_VERSIONS_PROPERTY_TYPE                 = 6;

  // WEB_SOCKET_CLOSE_STATUS (some)
  WEB_SOCKET_SUCCESS_CLOSE_STATUS              = 1000;
  WEB_SOCKET_ENDPOINT_UNAVAILABLE_CLOSE_STATUS = 1001;
  WEB_SOCKET_PROTOCOL_ERROR_CLOSE_STATUS       = 1002;
  WEB_SOCKET_INVALID_DATA_TYPE_CLOSE_STATUS    = 1003;

type
  // ^PAnsiChar: for passing the list of selected extensions (in array)
  PPAnsiChar = ^PAnsiChar;

  WEB_SOCKET_HANDLE = Pointer;

  // WEB_SOCKET_PROPERTY
  /// <summary>One property of a WebSocket handle (property type, value, value size).</summary>
  WEB_SOCKET_PROPERTY = record
    PropertyType: Integer;   // WEB_SOCKET_PROPERTY_TYPE
    pvValue: Pointer;
    ulValueSize: ULONG;
  end;
  PWEB_SOCKET_PROPERTY = ^WEB_SOCKET_PROPERTY;

  // WEB_SOCKET_HTTP_HEADER
  /// <summary>One HTTP header used in the handshake (name, value and their lengths).</summary>
  WEB_SOCKET_HTTP_HEADER = record
    pcName: PAnsiChar;
    ulNameLength: ULONG;
    pcValue: PAnsiChar;
    ulValueLength: ULONG;
  end;
  PWEB_SOCKET_HTTP_HEADER = ^WEB_SOCKET_HTTP_HEADER;

  // WEB_SOCKET_BUFFER is a C union.
  //   arm 0 = Data        { PBYTE pbBuffer; ULONG ulBufferLength; }
  //   arm 1 = CloseStatus { PBYTE pbReason; ULONG ulReasonLength; USHORT usStatus; }
  // Both arms start with an 8-byte pointer + ULONG, and only arm 1 adds a Word.
  // A Delphi variant record aligns and sizes by the largest arm (16 bytes on x64), so it
  // models the C union exactly.
  /// <summary>Message buffer. Data frames use the Data side, close frames the CloseStatus side.</summary>
  WEB_SOCKET_BUFFER = record
    case Integer of
      0: (pbBuffer: PByte; ulBufferLength: ULONG);                 // Data
      1: (pbReason: PByte; ulReasonLength: ULONG; usStatus: Word); // CloseStatus
  end;
  PWEB_SOCKET_BUFFER = ^WEB_SOCKET_BUFFER;

/// <summary>Creates a server WebSocket handle.</summary>
function WebSocketCreateServerHandle(pProperties: PWEB_SOCKET_PROPERTY; ulPropertyCount: ULONG;
  out phWebSocket: WEB_SOCKET_HANDLE): HRESULT; stdcall; external WEBSOCKET_DLL;

/// <summary>Frees a WebSocket handle.</summary>
procedure WebSocketDeleteHandle(hWebSocket: WEB_SOCKET_HANDLE); stdcall; external WEBSOCKET_DLL;

/// <summary>Takes request headers and builds the handshake response headers. They are returned in pResponseHeaders.</summary>
function WebSocketBeginServerHandshake(hWebSocket: WEB_SOCKET_HANDLE;
  pszSubprotocolSelected: PAnsiChar; pszExtensionSelected: PPAnsiChar; ulExtensionSelectedCount: ULONG;
  pRequestHeaders: PWEB_SOCKET_HTTP_HEADER; ulRequestHeaderCount: ULONG;
  out pResponseHeaders: PWEB_SOCKET_HTTP_HEADER; out pulResponseHeaderCount: ULONG): HRESULT; stdcall; external WEBSOCKET_DLL;

/// <summary>Called after sending the handshake response to start WebSocket communication.</summary>
function WebSocketEndServerHandshake(hWebSocket: WEB_SOCKET_HANDLE): HRESULT; stdcall; external WEBSOCKET_DLL;

/// <summary>Requests sending one message or frame. Check completion with WebSocketGetAction.</summary>
function WebSocketSend(hWebSocket: WEB_SOCKET_HANDLE; BufferType: Integer;
  pBuffer: PWEB_SOCKET_BUFFER; Context: Pointer): HRESULT; stdcall; external WEBSOCKET_DLL;

/// <summary>Requests a receive. Check completion with WebSocketGetAction.</summary>
function WebSocketReceive(hWebSocket: WEB_SOCKET_HANDLE; pBuffer: PWEB_SOCKET_BUFFER;
  pvContext: Pointer): HRESULT; stdcall; external WEBSOCKET_DLL;

/// <summary>Takes the next action (what to do and buffers) from the action queue.</summary>
function WebSocketGetAction(hWebSocket: WEB_SOCKET_HANDLE; eActionQueue: Integer;
  pDataBuffers: PWEB_SOCKET_BUFFER; var pulDataBufferCount: ULONG; var pAction: Integer;
  var pBufferType: Integer; var pvApplicationContext: Pointer; var pvActionContext: Pointer): HRESULT; stdcall; external WEBSOCKET_DLL;

/// <summary>Reports that an action received by GetAction is done and passes the number of bytes sent or received.</summary>
procedure WebSocketCompleteAction(hWebSocket: WEB_SOCKET_HANDLE; pvActionContext: Pointer;
  ulBytesTransferred: ULONG); stdcall; external WEBSOCKET_DLL;

/// <summary>Aborts all pending actions of the handle.</summary>
procedure WebSocketAbortHandle(hWebSocket: WEB_SOCKET_HANDLE); stdcall; external WEBSOCKET_DLL;

implementation

end.
