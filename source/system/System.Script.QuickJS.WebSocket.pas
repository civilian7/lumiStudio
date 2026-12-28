unit System.Script.QuickJS.WebSocket;

/// <summary>
///   네이티브 WebSocket 클라이언트(<c>Net.WebSocket.Client</c>)를 JS 의 표준 <c>WebSocket</c> 으로 노출한다.
/// </summary>
/// <remarks>
///   두 겹이다. 아래는 네이티브 WebSocket 을 Bridge(RTTI 클래스 노출) + Events(JS
///   함수 ↔ Delphi 이벤트)로 감싼 <c>TJSWebSocket</c>(JS 전역 이름도 같다). 그 위에
///   JS 폴리필이 표준 <c>WebSocket</c> 클래스를 얹는다 — readyState 상수,
///   addEventListener/onopen/onmessage/onclose/onerror, 이벤트 객체(<c>{data}</c>·
///   CloseEvent.code/reason), <c>close(code, reason)</c>, binaryType, protocol.
///   lumiquickjs.dll(C)은 변경하지 않는다.
///
///   주의: <b>open 은 진짜 핸드셰이크 완료다</b>. 클라이언트가 101 응답과
///   <c>Sec-WebSocket-Accept</c> 를 확인하고 연결을 붙인 뒤에 OnOpen 을 내므로 <c>onopen</c> 안에서
///   곧바로 <c>send</c> 해도 첫 메시지가 사라지지 않는다.
///   보내기 큐는 <b>안전망으로 남겨 둔다</b> — 순서 보장과, 전송이 일시적으로 거부될 때의
///   재시도용이다(정상 경로에서는 첫 시도에 나가므로 타이머가 돌지 않는다).
///
///   주의: <b>이진 프레임은 바이트가 보존된다</b>. 브리지가 문자열만 나르므로
///   델파이↔JS 경계는 여전히 base64 지만, 그 앞뒤로 바이트가 손상되지 않는다.
///   <c>binaryType</c> 은 <c>'arraybuffer'</c>(기본)·<c>'blob'</c>·<c>'nodebuffer'</c> 를 받는다.
///   주의: 이 런타임에는 <c>Blob</c> 이 없다 — <c>'blob'</c> 은 <c>Uint8Array</c> 를 준다(<c>'nodebuffer'</c> 와 같다).
///
///   주의: <b>InstallStandardRuntime 보다 먼저 부르면 표준 WebSocket 이 서지 않는다</b> —
///   EventTarget/URL/MessageEvent 가 폴리필에서 오기 때문이다. 그때는 조용히 넘어가지
///   않고 console.error 를 남긴다.
///
///   주의: 네이티브 클라이언트의 콜백은 IO 스레드에서 온다. 그래서 이 유닛이 모든 이벤트를
///   <c>TThread.Queue</c> 로 메인 VCL 스레드에 넘긴 뒤 JS 콜백을 부른다 — QuickJS 컨텍스트는
///   메인 스레드 전용이다. 콘솔·서비스 호스트는 <c>CheckSynchronize</c> 를 돌려야 이벤트가 온다.
///   JS 사용 예:
///   <code>
///     const ws = new WebSocket('wss://host/path', ['chat']);
///     ws.addEventListener('open', () =&gt; ws.send('hello'));
///     ws.onmessage = ev =&gt; console.log(ev.data);
///     ws.onclose = ev =&gt; console.log(ev.code, ev.reason);
///   </code>
/// </remarks>

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Net.WebSocket.Client,
  Net.WebSocket.Links,
  System.Script.QuickJS.Api;
{$ENDREGION}

type
  /// <summary>
  ///   WebSocket open 이벤트. 인자는 협상된 서브프로토콜(없으면 빈 문자열).
  /// </summary>
  TWSOpenEvent = procedure(const AProtocol: string) of object;

  /// <summary>
  ///   WebSocket 메시지 수신 이벤트.
  /// </summary>
  /// <remarks>
  ///   주의: <c>AIsBinary</c> 가 True 면 <c>AData</c> 는 <b>base64 문자열</b>이다.
  ///   브리지가 문자열만 나르는데 이진 프레임을 UTF-8/UTF-16 으로 풀어 넘기면
  ///   임의 바이트가 복원되지 않는다. 표준 WebSocket 계층이 이 값을 ArrayBuffer 로 되돌린다.
  /// </remarks>
  TWSMessageEvent = procedure(const AData: string; AIsBinary: Boolean) of object;

  /// <summary>
  ///   WebSocket close 이벤트. RFC 6455 코드와 사유를 함께 받는다
  ///   (1005=상태 없이 닫힘, 1006=닫기 프레임을 주고받지 못한 비정상 종료).
  /// </summary>
  TWSCloseEvent = procedure(ACode: Integer; const AReason: string) of object;

  /// <summary>
  ///   WebSocket error 이벤트. 핸드셰이크가 HTTP 상태로 거절됐으면 메시지 끝에
  ///   <c>(HTTP 401)</c> 처럼 그 상태가 붙는다.
  /// </summary>
  TWSErrorEvent = procedure(const AError: string) of object;

  /// <summary>
  ///   JS 에 노출되는 저수준 WebSocket 클래스. 네이티브 WebSocket 을 래핑한다.
  ///   스크립트는 보통 이것을 직접 쓰지 않고 표준 <c>WebSocket</c> 을 쓴다.
  /// </summary>
  {$RTTI EXPLICIT METHODS([vcPublic]) PROPERTIES([vcPublished])}
  {$M+} // published 프로퍼티 RTTI 를 명시적으로 활성화 — QuickJS 브리지가 GetProperties 로 열거
  TJSWebSocket = class
  private
    { 핸드셰이크 응답의 HTTP 상태. 응답을 못 받았으면 0. }
    FHandshakeStatus: Integer;
    FProtocol: string;
    FSerial: Int64;
    FReadyState: Integer;
    FUrl: string;
    { 받은 것을 넘기는 동안의 연결. 해제해도 닫기를 마칠 때까지는 남는다(FreeAfterClose). }
    FClient: TWebSocketClient;

    FOnClose: TWSCloseEvent;
    FOnError: TWSErrorEvent;
    FOnMessage: TWSMessageEvent;
    FOnOpen: TWSOpenEvent;

    procedure HandleClosed(const AEnd: TWebSocketEnd);
    procedure HandleMessage(const AMessage: TWebSocketMessage);
    procedure HandleOpen(const AProtocol: string);
  public
    /// <summary>지정 URL(ws:// 또는 wss://)로 WebSocket 연결을 시작합니다.</summary>
    /// <param name="AUrl">접속 URL</param>
    /// <param name="AProtocols">쉼표로 이은 서브프로토콜 제안 목록. 빈 문자열이면 제안하지 않습니다.</param>
    constructor Create(const AUrl: string; const AProtocols: string);
    destructor Destroy; override;

    /// <summary>닫기 코드 1005(상태 없음)로 연결을 닫습니다.</summary>
    procedure Close;
    /// <summary>닫기 코드·사유를 실어 연결을 닫습니다.</summary>
    /// <param name="ACode">RFC 6455 코드. 1005 는 「상태 없이」 닫습니다.</param>
    /// <param name="AReason">사유. UTF-8 123바이트를 넘으면 글자 경계에서 잘립니다.</param>
    procedure CloseWith(ACode: Integer; const AReason: string);
    /// <summary>텍스트 메시지를 전송합니다. 연결이 열려있고 성공하면 True.</summary>
    /// <param name="AData">전송 텍스트</param>
    /// <returns>전송 성공 여부</returns>
    function Send(const AData: string): Boolean;
    /// <summary>이진 메시지를 전송합니다.</summary>
    /// <param name="ABase64">전송할 바이트를 base64 로 인코딩한 문자열</param>
    /// <returns>전송 성공 여부. base64 가 아니면 False</returns>
    function SendBinary(const ABase64: string): Boolean;
  published
    /// <summary>접속 URL.</summary>
    property Url: string read FUrl;

    /// <summary>협상된 서브프로토콜. 열리기 전이거나 협상되지 않았으면 빈 문자열.</summary>
    property Protocol: string read FProtocol;

    /// <summary>연결 상태: 0=CONNECTING, 1=OPEN, 2=CLOSING, 3=CLOSED.</summary>
    property ReadyState: Integer read FReadyState;

    /// <summary>연결이 닫혔을 때 호출되는 JS 콜백. 인자는 (코드, 사유).</summary>
    property OnClose: TWSCloseEvent read FOnClose write FOnClose;
    /// <summary>오류 발생 시 호출되는 JS 콜백. 인자로 오류 메시지(string).</summary>
    property OnError: TWSErrorEvent read FOnError write FOnError;
    /// <summary>핸드셰이크가 끝났을 때 호출되는 JS 콜백. 인자는 협상된 서브프로토콜.</summary>
    property OnOpen: TWSOpenEvent read FOnOpen write FOnOpen;
    /// <summary>메시지 수신 시 호출되는 JS 콜백. 인자는 (데이터, 이진여부).</summary>
    property OnMessage: TWSMessageEvent read FOnMessage write FOnMessage;
  end;
  {$M-}

/// <summary>
///   런타임에 TJSWebSocket 클래스를 등록하고, 그 위에 표준 <c>WebSocket</c> 폴리필을
///   설치합니다.
/// </summary>
/// <remarks>
///   주의: 호출 순서는 <c>InstallStandardRuntime</c> → <c>InstallWebSocket</c> 이다.
/// </remarks>
/// <param name="ACtx">대상 QuickJS 컨텍스트</param>
procedure InstallWebSocket(ACtx: PJSContext);

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.NetEncoding,
  System.SyncObjs,
  System.Generics.Collections,
  Net.Types,
  Net.Http.Headers,
  Net.Http.Client.Tls,
  Net.WebSocket.Wire,
  System.Script.QuickJS.Bridge,
  System.Script.QuickJS.Polyfills;
{$ENDREGION}

const
  WS_CONNECTING = 0;
  WS_OPEN = 1;
  WS_CLOSING = 2;
  WS_CLOSED = 3;

{$REGION 'JS 폴리필 원문'}
const
  JS_WEBSOCKET =
    '''
    (function (g) {
      'use strict';

      // 델파이 TJSWebSocket(브리지 클래스) 위에 표준 WebSocket 을 얹는다. 네이티브 WebSocket 이
      // 이미 있으면 건드리지 않는다.
      const Raw = g.TJSWebSocket;
      if (typeof g.WebSocket !== 'undefined' || typeof Raw !== 'function') return;
      if (typeof g.EventTarget !== 'function' || typeof g.URL !== 'function') {
        // 주의: 조용히 물러나지 않는다 — WebSocket 이 없는 채로 돌면 원인을 찾을 길이 없다.
        if (g.console && g.console.error) {
          g.console.error('[SCQuickJS] WebSocket 폴리필을 설치하지 못했습니다 — InstallStandardRuntime 을 InstallWebSocket 보다 먼저 호출하십시오.');
        }
        return;
      }

      // 폴리필 EventTarget 이 내어 주는 on<이벤트> 정의기. 네이티브 EventTarget 위에서 돌 때를
      // 위해 같은 일을 하는 최소 구현을 예비로 둔다(없으면 onopen 류가 조용히 죽는다).
      const defineHandlers = g.EventTarget[Symbol.for('sc.eventtarget.defineHandlers')] || ((proto, names) => {
        const slots = new WeakMap();
        for (const name of names) {
          Object.defineProperty(proto, 'on' + name, {
            configurable: true,
            enumerable: true,
            get() {
              const m = slots.get(this);
              return m && m[name] ? m[name].fn : null;
            },
            set(fn) {
              let m = slots.get(this);
              if (!m) {
                m = Object.create(null);
                slots.set(this, m);
              }
              const value = typeof fn === 'function' ? fn : null;
              if (!m[name]) {
                if (!value) return;
                const slot = { fn: value };
                m[name] = slot;
                this.addEventListener(name, function (ev) {
                  if (typeof slot.fn === 'function') slot.fn.call(this, ev);
                });
              } else {
                m[name].fn = value;
              }
            }
          });
        }
      });
      const domErr = (msg, name) => new g.DOMException(msg, name);
      const STATES = { CONNECTING: 0, OPEN: 1, CLOSING: 2, CLOSED: 3 };
      const wsState = new WeakMap();
      // 주의: 연결이 살아 있는 동안 GC 가 수거하지 않게 붙잡아 둔다(브라우저도 열린 소켓은 살려 둔다).
      const live = new Set();
      // 상대가 닫기에 답하지 않을 때를 위한 안전망(ms). 정상 경로에서는 답이 먼저 와서 지워진다.
      const CLOSE_FALLBACK_MS = 2000;

      const utf8Len = s => new g.TextEncoder().encode(s).length;
      // 델파이 쪽과 주고받는 이진 프레임은 base64 문자열이다 — 브리지가 문자열만 나르므로
      // UTF-8 왕복으로는 임의 바이트가 복원되지 않는다.
      const toBase64 = bytes => {
        let s = '';
        for (let i = 0; i < bytes.length; i += 8192) s += String.fromCharCode.apply(null, bytes.subarray(i, i + 8192));
        return g.btoa(s);
      };
      const fromBase64 = text => {
        const bin = g.atob(String(text));
        const out = new Uint8Array(bin.length);
        for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
        return out;
      };

      class WebSocket extends g.EventTarget {
        constructor(url, protocols) {
          super();
          if (arguments.length === 0) throw new TypeError("Failed to construct 'WebSocket': 1 argument required, but only 0 present.");
          let u;
          try {
            u = new g.URL(String(url));
          } catch (e) {
            throw domErr("Failed to construct 'WebSocket': The URL '" + url + "' is invalid.", 'SyntaxError');
          }
          if (u.protocol === 'http:') u.protocol = 'ws:';
          else if (u.protocol === 'https:') u.protocol = 'wss:';
          if (u.protocol !== 'ws:' && u.protocol !== 'wss:') {
            throw domErr("Failed to construct 'WebSocket': The URL's scheme must be either 'ws' or 'wss'. '" + u.protocol + "' is not allowed.", 'SyntaxError');
          }
          if (u.hash) {
            throw domErr("Failed to construct 'WebSocket': The URL contains a fragment identifier ('" + u.hash + "'). Fragment identifiers are not allowed in WebSocket URLs.", 'SyntaxError');
          }
          let list = protocols === undefined ? [] : (Array.isArray(protocols) ? protocols.map(String) : [String(protocols)]);
          if (new Set(list).size !== list.length) {
            throw domErr("Failed to construct 'WebSocket': The subprotocol '" + list.join(', ') + "' is duplicated.", 'SyntaxError');
          }
          const s = {
            url: u.href, binaryType: 'arraybuffer', closeCode: null, closeReason: '', closedFired: false,
            errored: false, opened: false, raw: null, protocol: '', queue: [], timer: null, tries: 0,
            closeAfterFlush: false, closeTimer: null, wantCode: 1005, wantReason: ''
          };
          wsState.set(this, s);
          live.add(this);

          // 보내기 큐. open 이 진짜 핸드셰이크 완료이므로 정상 경로에서는 첫 시도에 나가고
          // 타이머는 돌지 않는다 — 큐는 <순서 보장>과 <일시적 전송 거부>를 위한 안전망이다.
          s.pump = () => {
            s.timer = null;
            if (!s.opened) return;
            while (s.queue.length) {
              if (s.closedFired) {
                s.queue.length = 0;
                return;
              }
              const f = s.queue[0];
              if (!(f.bin ? s.raw.SendBinary(f.d) : s.raw.Send(f.d))) {
                if (++s.tries > 500) {
                  // 주의: 머리 프레임 하나만 버리고 이어 간다 — 큐를 통째로 비우고 돌아서면 뒤 메시지와
                  // 미뤄 둔 close 가 함께 사라져 readyState 가 CLOSING 에 머문다.
                  s.tries = 0;
                  s.queue.shift();
                  continue;
                }
                s.timer = g.setTimeout(s.pump, 10);
                return;
              }
              s.tries = 0;
              s.queue.shift();
            }
            if (s.closeAfterFlush) {
              s.closeAfterFlush = false;
              s.doClose();
            }
          };

          const self = this;
          const fireClose = () => {
            if (s.closedFired) return;
            s.closedFired = true;
            s.queue.length = 0;
            if (s.timer !== null) {
              g.clearTimeout(s.timer);
              s.timer = null;
            }
            if (s.closeTimer !== null) {
              g.clearTimeout(s.closeTimer);
              s.closeTimer = null;
            }
            live.delete(self);
            // 코드는 <전선에서 온 것>이다 — 전송 계층이 1005(상태 없음)·1006(비정상)까지 구분해 준다.
            const code = s.closeCode !== null ? s.closeCode : 1006;
            self.dispatchEvent(new g.CloseEvent('close', { code: code, reason: s.closeReason, wasClean: !s.errored && code !== 1006 }));
          };
          s.doClose = () => {
            s.raw.CloseWith(s.wantCode, s.wantReason);
            // 상대가 닫기에 답하면 OnClose 가 코드·사유를 싣고 온다. 답이 없을 때를 위한 안전망만 남긴다.
            if (s.closeTimer === null) s.closeTimer = g.setTimeout(fireClose, CLOSE_FALLBACK_MS);
          };
          const raw = new Raw(s.url, list.join(','));
          s.raw = raw;
          raw.OnOpen = protocol => {
            // 주의: CONNECTING 중에 close() 를 불렀으면 open 을 내지 않는다(WHATWG WebSocket) —
            // 핸드셰이크 완료가 이미 큐에 들어 있어도 그렇다.
            if (s.closedFired || s.closeTimer !== null || s.closeAfterFlush) return;
            s.opened = true;
            s.protocol = protocol || '';
            self.dispatchEvent(new g.Event('open'));
            s.pump();
          };
          raw.OnMessage = (data, isBinary) => {
            if (s.closedFired) return;
            let payload = data;
            if (isBinary) {
              const bytes = fromBase64(data);
              // 주의: 이 런타임에는 Blob 이 없다 — 'blob' 은 'nodebuffer' 와 같이 Uint8Array 를 준다.
              payload = s.binaryType === 'arraybuffer' ? bytes.buffer : bytes;
            }
            self.dispatchEvent(new g.MessageEvent('message', { data: payload, origin: u.origin }));
          };
          raw.OnError = message => {
            s.errored = true;
            const ev = new g.Event('error');
            Object.defineProperty(ev, 'message', { value: String(message), enumerable: true, configurable: true });
            self.dispatchEvent(ev);
          };
          raw.OnClose = (code, reason) => {
            s.closeCode = code;
            s.closeReason = reason || '';
            fireClose();
          };
        }
        get url() { return wsState.get(this).url; }
        get readyState() {
          const s = wsState.get(this);
          if (s.closedFired) return STATES.CLOSED;
          if (s.closeAfterFlush || s.closeTimer !== null) return STATES.CLOSING;
          const r = s.raw ? s.raw.ReadyState : STATES.CLOSED;
          return typeof r === 'number' ? r : STATES.CLOSED;
        }
        get bufferedAmount() {
          const s = wsState.get(this);
          let n = 0;
          for (const f of s.queue) n += f.bin ? (f.d.length / 4) * 3 : utf8Len(f.d);
          return n;
        }
        get extensions() { return ''; }
        get protocol() { return wsState.get(this).protocol; }
        get binaryType() { return wsState.get(this).binaryType; }
        set binaryType(v) {
          if (v === 'arraybuffer' || v === 'blob' || v === 'nodebuffer') wsState.get(this).binaryType = v;
        }
        send(data) {
          const s = wsState.get(this);
          const state = this.readyState;
          if (state === STATES.CONNECTING) throw domErr("Failed to execute 'send' on 'WebSocket': Still in CONNECTING state.", 'InvalidStateError');
          if (state !== STATES.OPEN) return;
          if (data instanceof ArrayBuffer || ArrayBuffer.isView(data)) {
            const bytes = data instanceof ArrayBuffer ? new Uint8Array(data) : new Uint8Array(data.buffer, data.byteOffset, data.byteLength);
            s.queue.push({ bin: true, d: toBase64(bytes) });
          } else {
            s.queue.push({ bin: false, d: String(data) });
          }
          s.pump();
        }
        close(code, reason) {
          const s = wsState.get(this);
          if (code !== undefined) {
            code = Number(code);
            if (code !== 1000 && !(code >= 3000 && code <= 4999)) {
              throw domErr("Failed to execute 'close' on 'WebSocket': The close code must be either 1000, or between 3000 and 4999. " + code + ' is neither.', 'InvalidAccessError');
            }
          }
          const r = reason === undefined ? '' : String(reason);
          if (utf8Len(r) > 123) throw domErr("Failed to execute 'close' on 'WebSocket': The message must not be greater than 123 bytes.", 'SyntaxError');
          const state = this.readyState;
          if (state === STATES.CLOSING || state === STATES.CLOSED) return;
          // 코드를 주지 않으면 <상태 없는> 닫기 프레임을 보낸다(1005) — 브라우저와 같은 모양이고,
          // 상대가 그대로 돌려주므로 CloseEvent.code 도 1005 가 된다.
          s.wantCode = code === undefined ? 1005 : code;
          s.wantReason = r;
          // 아직 못 보낸 것이 있으면 다 보낸 뒤에 닫는다(브라우저도 그렇게 한다).
          if (s.queue.length && s.opened) {
            s.closeAfterFlush = true;
            s.pump();
            return;
          }
          s.doClose();
        }
        get [Symbol.toStringTag]() { return 'WebSocket'; }
      }
      for (const k of Object.keys(STATES)) {
        Object.defineProperty(WebSocket, k, { value: STATES[k], enumerable: true });
        Object.defineProperty(WebSocket.prototype, k, { value: STATES[k], enumerable: true });
      }
      if (typeof defineHandlers === 'function') defineHandlers(WebSocket.prototype, ['open', 'message', 'error', 'close']);

      try {
        Object.defineProperty(g, 'WebSocket', { value: WebSocket, writable: true, configurable: true, enumerable: false });
      } catch (e) {
        g.WebSocket = WebSocket;
      }
    })(globalThis);

    ''';
{$ENDREGION}

var
  { 살아있는 인스턴스 집합 — 지연 발화 클로저가 이미 해제된 인스턴스를 건드리지
    않도록 가드한다. JS 는 메인 스레드 전용이므로 락 불필요. }
  GLiveSockets: TList<TJSWebSocket>;
  { 인스턴스마다 매기는 번호. 주의: 주소만으로는 가드가 안 된다 — 해제된 자리에 새 인스턴스가 같은 주소로
    잡히면 옛 연결의 지연 이벤트가 새 소켓에 닿는다. 주소와 번호가 함께 맞아야 같은 인스턴스다. }
  GNextSerial: Int64;
  { 끝나지 않은 연결의 클라이언트와, 그 가운데 인스턴스가 없어진 것(끝나면 놓는다) }
  GClientLock: TCriticalSection;
  GRunning: TList<TWebSocketClient>;
  GAbandoned: TList<TWebSocketClient>;

{$REGION 'TJSWebSocket'}
/// <summary>
///   IO 스레드에서 온 이벤트를 메인 스레드로 넘긴다. 그 사이 인스턴스가 해제됐으면 버린다.
/// </summary>
procedure PostToMain(ASocket: TJSWebSocket; ASerial: Int64; const AAction: TProc<TJSWebSocket>);
begin
  TThread.Queue(nil,
    procedure
    begin
      if Assigned(GLiveSockets) and (GLiveSockets.IndexOf(ASocket) >= 0) and (ASocket.FSerial = ASerial) then
      begin
        AAction(ASocket);
      end;
    end);
end;

{ 연결이 끝났다. 주인이 이미 없으면 여기서 놓는다. }
procedure ClientEnded(AClient: TWebSocketClient);
begin
  GClientLock.Enter;
  try
    GRunning.Remove(AClient);
    if GAbandoned.Remove(AClient) >= 0 then
      AClient.FreeLater;
  finally
    GClientLock.Leave;
  end;
end;

{ 주인이 놓는다. 닫기를 주고받는 중이면 그것이 끝날 때 없어진다. }
procedure FreeAfterClose(AClient: TWebSocketClient);
begin
  GClientLock.Enter;
  try
    if GRunning.IndexOf(AClient) >= 0 then
      GAbandoned.Add(AClient)
    else
      AClient.FreeLater;
  finally
    GClientLock.Leave;
  end;
end;

constructor TJSWebSocket.Create(const AUrl: string; const AProtocols: string);
var
  LSelf: TJSWebSocket;
  LSerial: Int64;
begin
  inherited Create;
  FUrl := AUrl;
  FReadyState := WS_CONNECTING;
  GLiveSockets.Add(Self);
  Inc(GNextSerial);
  FSerial := GNextSerial;

  LSelf := Self;
  LSerial := FSerial;
  FClient := TWebSocketClient.Create(AUrl);
  if not Assigned(FClient.TlsFactory) then
    FClient.TlsFactory := OpenSslTls;
  { 브라우저의 send 는 거절하지 않는다: 밀린 것에 한도를 두지 않는다 }
  FClient.Transport.MaxPendingSend := 0;

  var LProtocols: TArray<string> := nil;
  for var LItem in AProtocols.Split([',']) do
  begin
    if LItem.Trim <> '' then
    begin
      LProtocols := LProtocols + [LItem.Trim];
    end;
  end;

  FClient.Protocols := LProtocols;

  { 처리기는 묶음의 스레드에서 온다. 인스턴스는 메인 스레드에서 번호로 찾는다. }
  FClient.OnResponse :=
    procedure(AStatus: Integer; const AHeaders: THttpHeaders)
    begin
      PostToMain(LSelf, LSerial,
        procedure(ASocket: TJSWebSocket)
        begin
          ASocket.FHandshakeStatus := AStatus;
        end);
    end;
  FClient.Handlers.OnOpened :=
    procedure(const ALink: TWebSocketLink)
    begin
      var Agreed := ALink.Protocol;
      PostToMain(LSelf, LSerial,
        procedure(ASocket: TJSWebSocket)
        begin
          ASocket.HandleOpen(Agreed);
        end);
    end;
  FClient.Handlers.OnMessage :=
    procedure(const ALink: TWebSocketLink; const AMessage: TWebSocketMessage)
    begin
      var Received := AMessage;
      PostToMain(LSelf, LSerial,
        procedure(ASocket: TJSWebSocket)
        begin
          ASocket.HandleMessage(Received);
        end);
    end;
  var Client := FClient;
  FClient.Handlers.OnClosed :=
    procedure(const ALink: TWebSocketLink; const AEnd: TWebSocketEnd)
    begin
      var Last := AEnd;
      PostToMain(LSelf, LSerial,
        procedure(ASocket: TJSWebSocket)
        begin
          ASocket.HandleClosed(Last);
        end);
      ClientEnded(Client);
    end;

  GClientLock.Enter;
  try
    GRunning.Add(FClient);
  finally
    GClientLock.Leave;
  end;
  var Begun := FClient.Open;
  if not Begun.Ok then
  begin
    { 시작도 못 했으면 처리기는 불리지 않는다 }
    ClientEnded(FClient);
    var Failed := Default(TWebSocketEnd);
    Failed.Code := WsCloseAbnormal;
    Failed.Error := Begun;
    PostToMain(LSelf, LSerial,
      procedure(ASocket: TJSWebSocket)
      begin
        ASocket.HandleClosed(Failed);
      end);
  end;
end;

destructor TJSWebSocket.Destroy;
begin
  GLiveSockets.Remove(Self);

  if FClient <> nil then
  begin
    FClient.Close(0);
    FreeAfterClose(FClient);
    FClient := nil;
  end;

  inherited;
end;

procedure TJSWebSocket.Close;
begin
  CloseWith(1005, '');
end;

procedure TJSWebSocket.CloseWith(ACode: Integer; const AReason: string);
begin
  if FReadyState in [WS_CLOSING, WS_CLOSED] then
  begin
    Exit;
  end;

  FReadyState := WS_CLOSING;
  if FClient <> nil then
  begin
    // 1005 는 전선에 싣지 않는 값이다 — 코드 0 이 「상태 없는」 닫기 프레임이다.
    if ACode = 1005 then
    begin
      FClient.Close(0);
    end
    else
    begin
      FClient.Close(ACode, AReason);
    end;
  end;
end;

procedure TJSWebSocket.HandleOpen(const AProtocol: string);
begin
  { 주의: 연결 중에 닫기를 시작했으면 늦게 온 open 을 버린다 — 상태를 OPEN 으로 되돌리면
    다음 CloseWith 가 닫기 요청을 한 번 더 보낸다. }
  if FReadyState <> WS_CONNECTING then
  begin
    Exit;
  end;

  FProtocol := AProtocol;
  FReadyState := WS_OPEN;
  if Assigned(FOnOpen) then
  begin
    FOnOpen(FProtocol);
  end;
end;

procedure TJSWebSocket.HandleMessage(const AMessage: TWebSocketMessage);
begin
  { 주의: 닫기를 시작한 뒤(CLOSING)에 온 메시지는 내지 않는다(WHATWG WebSocket). 전송 계층은 상대의
    닫기를 기다리는 동안에도 읽으므로 여기서 걸러야 한다. }
  if FReadyState <> WS_OPEN then
  begin
    Exit;
  end;

  if not Assigned(FOnMessage) then
  begin
    Exit;
  end;

  if not AMessage.IsText then
  begin
    // 브리지는 문자열만 나른다 — 바이트를 잃지 않으려면 base64 가 유일한 길이다.
    FOnMessage(TNetEncoding.Base64.EncodeBytesToString(AMessage.Data), True);
  end
  else
  begin
    FOnMessage(AMessage.Text, False);
  end;
end;

procedure TJSWebSocket.HandleClosed(const AEnd: TWebSocketEnd);
begin
  if FReadyState = WS_CLOSED then
  begin
    Exit;
  end;

  var LWasOpen := FReadyState <> WS_CONNECTING;

  { 닫기 프레임을 받았으면 그 코드(빈 닫기 프레임은 1005), 받지 못하고 끊겼으면 1006 이다.
    우리가 닫기를 시작했어도 전송 계층이 상대의 닫기를 기다려 그 코드·사유를 싣는다. }
  var LCode: Integer := AEnd.Code;
  var LReason := AEnd.Reason;

  if (LCode = 1006) and Assigned(FOnError) then
  begin
    if LWasOpen then
    begin
      FOnError('WebSocket connection lost');
    end
    else
    if (FHandshakeStatus > 0) and (FHandshakeStatus <> 101) then
    begin
      // 핸드셰이크가 HTTP 상태로 거절된 경우(401/403/404…) 그 값만이 까닭을 말해 준다 —
      // 메시지에 실어 JS error 이벤트까지 가게 한다.
      FOnError(Format('WebSocket handshake rejected (HTTP %d)', [FHandshakeStatus]));
    end
    else
    begin
      FOnError('WebSocket connection failed');
    end;
  end;

  FReadyState := WS_CLOSED;
  if Assigned(FOnClose) then
  begin
    FOnClose(LCode, LReason);
  end;
end;

function TJSWebSocket.Send(const AData: string): Boolean;
begin
  if (FClient = nil) or (FReadyState <> WS_OPEN) then
  begin
    Result := False;
    Exit;
  end;

  // 연결별 송신 큐에 넣는다 — 호출 순서대로 나간다.
  Result := FClient.Send(AData) = srQueued;
end;

function TJSWebSocket.SendBinary(const ABase64: string): Boolean;
begin
  if (FClient = nil) or (FReadyState <> WS_OPEN) then
  begin
    Result := False;
    Exit;
  end;

  var LBytes: TBytes;
  try
    LBytes := TNetEncoding.Base64.DecodeStringToBytes(ABase64);
  except
    // base64 가 아니면 보낼 것이 없다 — 예외를 QuickJS 스택 너머로 흘리지 않는다.
    on E: Exception do
    begin
      Result := False;
      Exit;
    end;
  end;

  Result := FClient.Send(LBytes) = srQueued;
end;
{$ENDREGION}

procedure InstallWebSocket(ACtx: PJSContext);
begin
  // RegisterClass 는 idempotent(이미 등록됐으면 무시) — 런타임 1회 + 컨텍스트 설치
  TQuickJSBridge.RegisterClass(JS_GetRuntime(ACtx), TJSWebSocket);
  TQuickJSBridge.InstallClass(ACtx, TJSWebSocket);
  EvalPolyfillChunk(ACtx, 'websocket', JS_WEBSOCKET);
end;

initialization
  GLiveSockets := TList<TJSWebSocket>.Create;
  GClientLock := TCriticalSection.Create;
  GRunning := TList<TWebSocketClient>.Create;
  GAbandoned := TList<TWebSocketClient>.Create;

finalization
  { 끝나지 않은 것은 끊는다. Free 는 도는 처리기를 기다리므로 잠금 밖에서 한다. }
  GClientLock.Enter;
  var Left := GRunning.ToArray;
  GRunning.Clear;
  GAbandoned.Clear;
  GClientLock.Leave;
  for var Client in Left do
    Client.Free;
  { FreeLater 로 놓은 것은 네트워크 층이 끝맺는다. 잠금은 남겨 둔다: 그 처리기가 막 빠져나오는 중일 수 있다. }
  FreeAndNil(GAbandoned);
  FreeAndNil(GRunning);
  FreeAndNil(GLiveSockets);

end.
