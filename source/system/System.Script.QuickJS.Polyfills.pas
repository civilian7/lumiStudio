unit System.Script.QuickJS.Polyfills;

/// <summary>
///   Reinforces the standard globals of the general script engine with JS polyfills.
/// </summary>
/// <remarks>
///   On top of the QuickJS core (ES2023) and the lumiquickjs.dll runtime (QJS_InstallRuntime), fills missing web/Node
///   standard APIs in pure JS. No C rebuild is needed.
///   Includes: self/global aliases, TextEncoder/TextDecoder, queueMicrotask, setImmediate/clearImmediate, performance
///   (timeOrigin, mark/measure), structuredClone, navigator, process (nextTick, hrtime, exit), EventEmitter, util
///   (inspect/format), assert, Buffer, path fixes, DOMException-based
///   Event/EventTarget/CustomEvent/AbortController/AbortSignal, WHATWG URL/URLSearchParams, a fetch wrapper with
///   Headers and standard Response, and a console layer formatting with util.inspect.
///
///   Warning: installation is always done after a feature check. Globals the native side (C) already handles are
///   not touched: if native crypto, TextEncoder or URL arrives later, this unit need not change. The only exceptions
///   are the three where the native one exists but is wrong, and those are replaced only after "measuring their
///   behavior" (left alone if they come right later):
///   <code>
///     structuredClone   loses Map and cycles and cannot reject functions (JSON round trip)
///     performance.timeOrigin  tick since boot: the standard is epoch ms
///     path.join/normalize/resolve/basename/dirname/extname  do not normalize
///       (path.join('a','b','../c') -> 'a\b\../c')
///   </code>
///
///   Warning: when editing the JS, do not use Pascal syntax inside the triple-quoted strings below.
///
///   Warning: do not write another triple quote <u>as three characters</u> anywhere in this file: neither in
///   comments nor in code (hence QuotedStr rather than AnsiQuotedStr is used for assembling host info).
///   check-code-style.ps1 skips string blocks by flipping inside/outside on each line where a triple quote
///   appears. With even one more line the pairing is off and the JS gets checked as Pascal (the build stops
///   at every one-line else in JS), and conversely the part after the offset drops out of checking entirely: the
///   latter is worse. If Pascal syntax (<c>else begin … end;</c>) slips in through that gap, a whole polyfill bundle
///   dies while the install failure is silent: hence each bundle leaves its exception in System.Log. After editing,
///   the cheapest check is to take out the bundle and run <c>node --check</c>.
///
///   Layered over the raw fetch/process.env/console installed by QJS_InstallRuntime, so InstallPolyfills must be called
///   after it.
/// </remarks>

interface

{$REGION 'uses'}
uses
  System.Script.QuickJS.Api;
{$ENDREGION}

/// <summary>
///   Installs the standard global polyfills into the given context.
///   Call right after QJS_InstallRuntime (TQuickJSContext.InstallStandardRuntime does so).
/// </summary>
/// <remarks>
///   Evaluates bundle by bundle (core/events/url/fetch/console); if one bundle fails the rest are still installed.
///   Failures go to System.Log with the 'Script' tag.
/// </remarks>
/// <param name="ACtx">
///   Target QuickJS context
/// </param>
procedure InstallPolyfills(ACtx: PJSContext);

/// <summary>
///   Lays a util.inspect based formatting layer over the current context's <c>console</c>.
/// </summary>
/// <remarks>
///   Does not change the output path: it holds the console.log/warn/error from just before as sinks, formats several
///   arguments into one string and passes it on. So the native console callback (QJS_SetConsoleCallback) and the Delphi
///   console (GOnConsoleLog of InstallConsole) both keep working.
///   Warning: call again after replacing the <c>console</c> object: the new object has no formatting layer.
///   <c>System.Script.QuickJS.Console.InstallConsole</c> does so. Does nothing if <c>util</c> does not exist yet.
/// </remarks>
/// <param name="ACtx">Target QuickJS context</param>
procedure InstallConsoleFormatting(ACtx: PJSContext);

/// <summary>
///   Evaluates one JS bundle in this context. On failure logs the exception message to System.Log with the 'Script' tag
///   and returns False (does not raise).
/// </summary>
/// <remarks>
///   Warning: not failing silently is why this function exists. When the polyfills were one lump, a single JS
///   syntax error erased all polyfills with no record anywhere. Public so that other units can add JS under the
///   same rule.
/// </remarks>
/// <param name="ACtx">Target QuickJS context</param>
/// <param name="AName">Bundle name used in failure logs and stack traces</param>
/// <param name="AScript">JS source to evaluate</param>
/// <returns>True if evaluation succeeded</returns>
function EvalPolyfillChunk(ACtx: PJSContext; const AName, AScript: string): Boolean;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  Winapi.Windows,
  System.Log,
  System.Utils;
{$ENDREGION}

{$REGION 'JS 폴리필 원문'}
const
  JS_CORE =
    '''
    (function (g) {
      'use strict';

      // 델파이가 설치 직전에 심어 두는 호스트 정보 — 읽고 나면 지운다(전역을 더럽히지 않게).
      const hostInfo = g.__scHostInfo || {};
      try {
        delete g.__scHostInfo;
      } catch (e) {
        // 삭제 불가(비구성 속성)여도 동작에는 지장 없다.
      }

      // 주의: 네이티브가 심어 둔 전역이 non-configurable 일 수 있다 — defineProperty 가 던지면
      //   평범한 대입으로 물러선다. 여기서 던지면 <b>이 뭉치 전체가 죽어</b> 뒤의 폴리필이
      //   통째로 사라진다(설치 실패는 조용하다).
      const def = (obj, name, value) => {
        try {
          Object.defineProperty(obj, name, { value: value, writable: true, configurable: true, enumerable: false });
        } catch (e) {
          try {
            obj[name] = value;
          } catch (e2) {
            // 읽기 전용 — 네이티브를 그대로 쓴다.
          }
        }
      };

      const domErr = (msg, name) => (typeof g.DOMException === 'function')
        ? new g.DOMException(msg, name)
        : Object.assign(new Error(msg), { name: name });

      // ---- btoa / atob ----
      // 주의: 네이티브 판은 <b>latin1 이 아니라 UTF-8</b> 로 다룬다(실측: btoa('ÿ') === 'w78=',
      //   표준은 '/w=='). 그래서 <b>임의 바이트를 실어 나를 수 없다</b> — 0x80~0xFF 가 두 바이트로
      //   부풀고 atob 는 U+FFFD 를 돌려준다. 이진 프레임·Buffer.toString('base64') 가 조용히
      //   깨지는 자리라 동작을 재어 보고 갈아 끼운다.
      {
        const CHARS = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
        const REV = Object.create(null);
        for (let i = 0; i < 64; i++) REV[CHARS[i]] = i;
        const encode = data => {
          const s = String(data);
          let out = '';
          for (let i = 0; i < s.length; i += 3) {
            const c0 = s.charCodeAt(i);
            const c1 = i + 1 < s.length ? s.charCodeAt(i + 1) : 0;
            const c2 = i + 2 < s.length ? s.charCodeAt(i + 2) : 0;
            if (c0 > 0xFF || c1 > 0xFF || c2 > 0xFF) {
              throw domErr("Failed to execute 'btoa': The string to be encoded contains characters outside of the Latin1 range.", 'InvalidCharacterError');
            }
            const n = (c0 << 16) | (c1 << 8) | c2;
            out += CHARS[(n >> 18) & 63] + CHARS[(n >> 12) & 63] +
              (i + 1 < s.length ? CHARS[(n >> 6) & 63] : '=') +
              (i + 2 < s.length ? CHARS[n & 63] : '=');
          }
          return out;
        };
        const decode = data => {
          let s = String(data).replace(/[\t\n\f\r ]/g, '');
          if (s.length % 4 === 0) s = s.replace(/==?$/, '');
          if (s.length % 4 === 1 || /[^+/0-9A-Za-z]/.test(s)) {
            throw domErr("Failed to execute 'atob': The string to be decoded is not correctly encoded.", 'InvalidCharacterError');
          }
          let out = '';
          let acc = 0;
          let bits = 0;
          for (let i = 0; i < s.length; i++) {
            acc = (acc << 6) | REV[s[i]];
            bits += 6;
            if (bits >= 8) {
              bits -= 8;
              out += String.fromCharCode((acc >> bits) & 0xFF);
            }
          }
          return out;
        };
        let broken = true;
        try {
          broken = g.btoa(String.fromCharCode(255)) !== '/w==' || g.atob('/w==').charCodeAt(0) !== 255;
        } catch (e) {
          broken = true;
        }
        if (typeof g.btoa !== 'function' || typeof g.atob !== 'function' || broken) {
          def(g, 'btoa', encode);
          def(g, 'atob', decode);
        }
      }

      // ---- 전역 별칭 ----
      if (typeof g.self === 'undefined') def(g, 'self', g);
      if (typeof g.global === 'undefined') def(g, 'global', g);

      // ---- TextEncoder / TextDecoder (UTF-8, 네이티브가 없을 때만) ----
      if (typeof g.TextEncoder === 'undefined') {
        const readCp = (s, i) => {
          const c = s.charCodeAt(i);
          if (c >= 0xD800 && c <= 0xDBFF && i + 1 < s.length) {
            const d = s.charCodeAt(i + 1);
            if (d >= 0xDC00 && d <= 0xDFFF) return [0x10000 + ((c - 0xD800) << 10) + (d - 0xDC00), 2];
          }
          if (c >= 0xD800 && c <= 0xDFFF) return [0xFFFD, 1];
          return [c, 1];
        };
        const cpLen = cp => cp < 0x80 ? 1 : cp < 0x800 ? 2 : cp < 0x10000 ? 3 : 4;
        const putCp = (out, n, cp) => {
          if (cp < 0x80) { out[n++] = cp; }
          else if (cp < 0x800) { out[n++] = 0xC0 | (cp >> 6); out[n++] = 0x80 | (cp & 63); }
          else if (cp < 0x10000) { out[n++] = 0xE0 | (cp >> 12); out[n++] = 0x80 | ((cp >> 6) & 63); out[n++] = 0x80 | (cp & 63); }
          else { out[n++] = 0xF0 | (cp >> 18); out[n++] = 0x80 | ((cp >> 12) & 63); out[n++] = 0x80 | ((cp >> 6) & 63); out[n++] = 0x80 | (cp & 63); }
          return n;
        };
        class TextEncoder {
          get encoding() { return 'utf-8'; }
          encode(input = '') {
            const s = String(input);
            const out = new Uint8Array(s.length * 3);
            let n = 0;
            for (let i = 0; i < s.length;) {
              const r = readCp(s, i);
              n = putCp(out, n, r[0]);
              i += r[1];
            }
            return out.slice(0, n);
          }
          encodeInto(src, dest) {
            const s = String(src);
            let read = 0;
            let written = 0;
            for (let i = 0; i < s.length;) {
              const r = readCp(s, i);
              if (written + cpLen(r[0]) > dest.length) break;
              written = putCp(dest, written, r[0]);
              i += r[1];
              read += r[1];
            }
            return { read: read, written: written };
          }
        }
        def(g, 'TextEncoder', TextEncoder);
      }

      if (typeof g.TextDecoder === 'undefined') {
        const UTF8_LABELS = ['utf-8', 'utf8', 'unicode-1-1-utf-8', 'unicode11utf8', 'unicode20utf8', 'x-unicode20utf8'];
        const toBytes = input => {
          if (input == null) return new Uint8Array(0);
          if (input instanceof Uint8Array) return input;
          if (input instanceof ArrayBuffer) return new Uint8Array(input);
          if (ArrayBuffer.isView(input)) return new Uint8Array(input.buffer, input.byteOffset, input.byteLength);
          throw new TypeError('The "input" argument must be an ArrayBuffer or ArrayBufferView');
        };
        const state = new WeakMap();
        class TextDecoder {
          constructor(label = 'utf-8', options = {}) {
            const l = String(label).trim().toLowerCase();
            if (!UTF8_LABELS.includes(l)) throw new RangeError('The "' + label + '" encoding is not supported');
            const o = options || {};
            state.set(this, { fatal: !!o.fatal, ignoreBOM: !!o.ignoreBOM, cp: 0, need: 0, seen: 0, lo: 0x80, hi: 0xBF, bomDone: false });
          }
          get encoding() { return 'utf-8'; }
          get fatal() { return state.get(this).fatal; }
          get ignoreBOM() { return state.get(this).ignoreBOM; }
          decode(input, options) {
            const st = state.get(this);
            const bytes = toBytes(input);
            const stream = !!(options && options.stream);
            const units = [];
            const chunks = [];
            const flush = () => {
              if (units.length) {
                chunks.push(String.fromCharCode.apply(null, units));
                units.length = 0;
              }
            };
            const emit = cp => {
              if (cp > 0xFFFF) {
                cp -= 0x10000;
                units.push(0xD800 + (cp >> 10), 0xDC00 + (cp & 0x3FF));
              } else {
                units.push(cp);
              }
              if (units.length > 8000) flush();
            };
            const fail = () => {
              st.cp = 0; st.need = 0; st.seen = 0; st.lo = 0x80; st.hi = 0xBF;
              if (st.fatal) throw new TypeError('The encoded data was not valid for encoding utf-8');
              emit(0xFFFD);
            };
            for (let i = 0; i < bytes.length; i++) {
              const b = bytes[i];
              if (st.need === 0) {
                if (b <= 0x7F) emit(b);
                else if (b >= 0xC2 && b <= 0xDF) { st.need = 1; st.cp = b & 0x1F; }
                else if (b >= 0xE0 && b <= 0xEF) {
                  if (b === 0xE0) st.lo = 0xA0;
                  if (b === 0xED) st.hi = 0x9F;
                  st.need = 2; st.cp = b & 0xF;
                }
                else if (b >= 0xF0 && b <= 0xF4) {
                  if (b === 0xF0) st.lo = 0x90;
                  if (b === 0xF4) st.hi = 0x8F;
                  st.need = 3; st.cp = b & 7;
                }
                else fail();
                continue;
              }
              if (b < st.lo || b > st.hi) {
                fail();
                i--;
                continue;
              }
              st.lo = 0x80; st.hi = 0xBF;
              st.cp = (st.cp << 6) | (b & 0x3F);
              if (++st.seen === st.need) {
                const cp = st.cp;
                st.cp = 0; st.need = 0; st.seen = 0;
                emit(cp);
              }
            }
            if (!stream && st.need !== 0) fail();
            flush();
            let out = chunks.join('');
            if (!st.ignoreBOM && !st.bomDone && out.length > 0) {
              if (out.charCodeAt(0) === 0xFEFF) out = out.slice(1);
              st.bomDone = true;
            }
            if (!stream) st.bomDone = false;
            return out;
          }
        }
        def(g, 'TextDecoder', TextDecoder);
      }

      // ---- queueMicrotask ----
      if (typeof g.queueMicrotask !== 'function') {
        def(g, 'queueMicrotask', function queueMicrotask(cb) {
          if (typeof cb !== 'function') throw new TypeError('queueMicrotask requires a function');
          Promise.resolve().then(cb);
        });
      }

      // ---- setImmediate / clearImmediate (매크로태스크: setTimeout 0 위에) ----
      if (typeof g.setImmediate !== 'function' && typeof g.setTimeout === 'function') {
        def(g, 'setImmediate', function setImmediate(cb, ...args) {
          if (typeof cb !== 'function') throw new TypeError('The "callback" argument must be of type function');
          return g.setTimeout(() => cb(...args), 0);
        });
        def(g, 'clearImmediate', function clearImmediate(id) {
          g.clearTimeout(id);
        });
      }

      // ---- performance: timeOrigin(에포크 ms) · mark/measure ----
      let perf = g.performance || (g.performance = {});
      if (typeof perf.now !== 'function') {
        const t0 = Date.now();
        perf.now = () => Date.now() - t0;
      }
      // 네이티브 timeOrigin 은 에포크가 아니다(부팅 기준 틱) — 표준은 에포크 ms 다.
      // 주의: QuickJS-ng 의 timeOrigin 은 고칠 수 없는(non-configurable) 속성이라 객체를 새로 만들어 바꾼다.
      if (!(perf.timeOrigin > 1e12)) {
        const native = perf;
        const nativeNow = native.now;
        const replaced = {};
        for (const k of Object.getOwnPropertyNames(native)) {
          if (k === 'timeOrigin' || k === 'now') continue;
          const v = native[k];
          replaced[k] = typeof v === 'function' ? v.bind(native) : v;
        }
        replaced.now = function now() { return nativeNow.call(native); };
        Object.defineProperty(replaced, 'timeOrigin', { value: Date.now() - replaced.now(), enumerable: true });
        def(g, 'performance', replaced);
        perf = replaced;
      }
      if (typeof perf.mark !== 'function') {
        const entries = [];
        const entry = (name, type, start, dur, detail) => Object.freeze({
          name: name, entryType: type, startTime: start, duration: dur, detail: detail === undefined ? null : detail,
          toJSON() { return { name: name, entryType: type, startTime: start, duration: dur, detail: this.detail }; }
        });
        const markTime = name => {
          for (let i = entries.length - 1; i >= 0; i--) {
            if (entries[i].entryType === 'mark' && entries[i].name === name) return entries[i].startTime;
          }
          throw domErr("The mark '" + name + "' does not exist.", 'SyntaxError');
        };
        const toTime = v => typeof v === 'number' ? v : markTime(String(v));
        perf.mark = function mark(name, opts) {
          if (arguments.length === 0) throw new TypeError('The "name" argument must be specified');
          const o = opts || {};
          const e = entry(String(name), 'mark', o.startTime === undefined ? perf.now() : Number(o.startTime), 0, o.detail);
          entries.push(e);
          return e;
        };
        perf.measure = function measure(name, startOrOpts, endMark) {
          let start = 0;
          let end = perf.now();
          let detail;
          if (startOrOpts && typeof startOrOpts === 'object') {
            const o = startOrOpts;
            detail = o.detail;
            if (o.end !== undefined) end = toTime(o.end);
            if (o.start !== undefined) start = toTime(o.start);
            if (o.duration !== undefined) {
              if (o.start !== undefined) end = start + Number(o.duration);
              else start = end - Number(o.duration);
            }
          } else {
            if (startOrOpts !== undefined) start = toTime(startOrOpts);
            if (endMark !== undefined) end = toTime(endMark);
          }
          const e = entry(String(name), 'measure', start, end - start, detail);
          entries.push(e);
          return e;
        };
        perf.getEntries = () => entries.slice();
        perf.getEntriesByType = type => entries.filter(e => e.entryType === type);
        perf.getEntriesByName = (name, type) => entries.filter(e => e.name === name && (type === undefined || e.entryType === type));
        const clear = type => name => {
          for (let i = entries.length - 1; i >= 0; i--) {
            if (entries[i].entryType === type && (name === undefined || entries[i].name === name)) entries.splice(i, 1);
          }
        };
        perf.clearMarks = clear('mark');
        perf.clearMeasures = clear('measure');
        perf.toJSON = () => ({ timeOrigin: perf.timeOrigin });
      }

      // ---- structuredClone ----
      // 네이티브 판이 JSON 왕복이면(Map·순환·함수 거부를 못 하면) 이것으로 바꾼다.
      // 네이티브가 제대로 된 것으로 바뀌면 이 검사를 통과해 그대로 남는다.
      const cloneIsGood = fn => {
        try {
          const m = fn(new Map([[1, 2]]));
          if (!(m instanceof Map) || m.get(1) !== 2) return false;
          try {
            fn(function () {});
            return false;
          } catch (e) {
            return !!e && e.name === 'DataCloneError';
          }
        } catch (e) {
          return false;
        }
      };
      if (typeof g.structuredClone !== 'function' || !cloneIsGood(g.structuredClone)) {
        const ERROR_NAMES = ['Error', 'EvalError', 'RangeError', 'ReferenceError', 'SyntaxError', 'TypeError', 'URIError'];
        const TypedArray = Object.getPrototypeOf(Uint8Array);
        const noClone = what => domErr(what + ' could not be cloned.', 'DataCloneError');
        def(g, 'structuredClone', function structuredClone(value, options) {
          if (arguments.length === 0) throw new TypeError("Failed to execute 'structuredClone': 1 argument required, but only 0 present.");
          const memo = new Map();
          const tag = v => Object.prototype.toString.call(v).slice(8, -1);
          const walk = v => {
            const t = typeof v;
            if (t === 'symbol') throw noClone(String(v));
            if (t === 'function') throw noClone(Function.prototype.toString.call(v).slice(0, 60));
            if (v === null || t !== 'object') return v;
            if (memo.has(v)) return memo.get(v);
            let out;
            const k = tag(v);
            if (k === 'Boolean' || k === 'Number' || k === 'String' || k === 'BigInt') {
              out = Object(v.valueOf());
            } else if (v instanceof Date) {
              out = new Date(v.getTime());
            } else if (v instanceof RegExp) {
              out = new RegExp(v.source, v.flags);
            } else if (v instanceof ArrayBuffer) {
              out = v.slice(0);
            } else if (v instanceof TypedArray) {
              memo.set(v, null);
              const buf = walk(v.buffer);
              out = new v.constructor(buf, v.byteOffset, v.length);
            } else if (v instanceof DataView) {
              out = new DataView(walk(v.buffer), v.byteOffset, v.byteLength);
            } else if (v instanceof Map) {
              out = new Map();
              memo.set(v, out);
              v.forEach((val, key) => out.set(walk(key), walk(val)));
              return out;
            } else if (v instanceof Set) {
              out = new Set();
              memo.set(v, out);
              v.forEach(val => out.add(walk(val)));
              return out;
            } else if (v instanceof Error) {
              let name = 'Error';
              for (let p = Object.getPrototypeOf(v); p; p = Object.getPrototypeOf(p)) {
                if (p.constructor && ERROR_NAMES.includes(p.constructor.name)) {
                  name = p.constructor.name;
                  break;
                }
              }
              if (ERROR_NAMES.includes(v.name)) name = v.name;
              out = new g[name](v.message === undefined ? undefined : String(v.message));
              memo.set(v, out);
              if (v.stack !== undefined) def(out, 'stack', String(v.stack));
              if ('cause' in v) def(out, 'cause', walk(v.cause));
              return out;
            } else if (v instanceof WeakMap || v instanceof WeakSet || v instanceof Promise ||
                       (typeof WeakRef === 'function' && v instanceof WeakRef)) {
              throw noClone('#<' + k + '>');
            } else if (Array.isArray(v)) {
              out = new Array(v.length);
              memo.set(v, out);
              for (const key of Object.keys(v)) out[key] = walk(v[key]);
              return out;
            } else {
              out = {};
              memo.set(v, out);
              for (const key of Object.keys(v)) out[key] = walk(v[key]);
              return out;
            }
            memo.set(v, out);
            return out;
          };
          return walk(value);
        });
      }

      // ---- navigator ----
      if (typeof g.navigator === 'undefined') {
        const lang = String(hostInfo.language || 'ko-KR');
        const langs = [lang];
        const primary = lang.split('-')[0];
        if (primary !== lang) langs.push(primary);
        const nav = {
          userAgent: 'SCQuickJS/' + String(hostInfo.engine || '') + ' (Windows NT; ' + String(hostInfo.arch || 'x64') + ')',
          language: lang,
          languages: Object.freeze(langs),
          hardwareConcurrency: Number(hostInfo.cpuCount) || 1,
          platform: 'Win32',
          onLine: true
        };
        def(g, 'navigator', Object.freeze(nav));
      }

      // ---- process 보강 ----
      const proc = g.process;
      if (proc) {
        // process.env 객체화 (원시 process.env.get 래핑). 쓰기는 이 컨텍스트 안에서만 보인다 —
        // 실제 프로세스 환경 변수를 바꾸는 권한은 주지 않는다.
        if (proc.env && typeof proc.env.get === 'function') {
          const rawGet = proc.env.get.bind(proc.env);
          const overlay = new Map();
          proc.env = new Proxy({}, {
            get(t, prop) {
              if (typeof prop !== 'string') return undefined;
              if (overlay.has(prop)) return overlay.get(prop);
              const v = rawGet(prop);
              return v == null ? undefined : v;
            },
            set(t, prop, value) {
              if (typeof prop === 'string') overlay.set(prop, String(value));
              return true;
            },
            deleteProperty(t, prop) {
              if (typeof prop === 'string') overlay.set(prop, undefined);
              return true;
            },
            has(t, prop) {
              if (typeof prop !== 'string') return false;
              if (overlay.has(prop)) return overlay.get(prop) !== undefined;
              return rawGet(prop) != null;
            },
            ownKeys() {
              return Array.from(overlay.keys()).filter(k => overlay.get(k) !== undefined);
            },
            getOwnPropertyDescriptor(t, prop) {
              if (typeof prop === 'string' && overlay.has(prop) && overlay.get(prop) !== undefined) {
                return { value: overlay.get(prop), writable: true, enumerable: true, configurable: true };
              }
              return undefined;
            }
          });
        }
        if (!Array.isArray(proc.argv)) proc.argv = [];
        if (typeof proc.nextTick !== 'function') {
          proc.nextTick = function nextTick(cb, ...args) {
            if (typeof cb !== 'function') throw new TypeError('The "callback" argument must be of type function');
            g.queueMicrotask(() => cb(...args));
          };
        }
        if (typeof proc.hrtime !== 'function') {
          const hrtime = function hrtime(prev) {
            const t = perf.now();
            let sec = Math.floor(t / 1000);
            let ns = Math.round((t - sec * 1000) * 1e6);
            if (prev) {
              sec -= prev[0];
              ns -= prev[1];
              if (ns < 0) {
                sec--;
                ns += 1e9;
              }
            }
            return [sec, ns];
          };
          hrtime.bigint = () => BigInt(Math.round(perf.now() * 1e6));
          proc.hrtime = hrtime;
        }
        if (typeof proc.uptime !== 'function') proc.uptime = () => perf.now() / 1000;
        if (typeof proc.exit !== 'function') {
          // 주의: 프로세스를 실제로 끝내지 않는다 — 호스트(GUI 앱)까지 죽이면 안 된다.
          //   이름이 'ProcessExit' 인 예외로 스크립트 실행만 끊고, 호스트가 exitCode 를 읽는다.
          proc.exit = function exit(code) {
            if (code !== undefined) proc.exitCode = Number(code) | 0;
            const e = new Error('process.exit(' + (proc.exitCode === undefined ? 0 : proc.exitCode) + ')');
            e.name = 'ProcessExit';
            e.code = proc.exitCode === undefined ? 0 : proc.exitCode;
            throw e;
          };
        }
      }

      // ---- EventEmitter ----
      if (typeof g.EventEmitter === 'undefined') {
        class EventEmitter {
          constructor() { def(this, '_events', Object.create(null)); }
          on(event, fn) { (this._events[event] || (this._events[event] = [])).push(fn); return this; }
          addListener(event, fn) { return this.on(event, fn); }
          prependListener(event, fn) { (this._events[event] || (this._events[event] = [])).unshift(fn); return this; }
          once(event, fn) {
            const self = this;
            function wrap() {
              self.off(event, wrap);
              return fn.apply(this, arguments);
            }
            wrap.listener = fn;
            return this.on(event, wrap);
          }
          off(event, fn) {
            const arr = this._events[event];
            if (arr) {
              const i = arr.findIndex(l => l === fn || l.listener === fn);
              if (i >= 0) arr.splice(i, 1);
            }
            return this;
          }
          removeListener(event, fn) { return this.off(event, fn); }
          removeAllListeners(event) {
            if (event === undefined) def(this, '_events', Object.create(null));
            else delete this._events[event];
            return this;
          }
          emit(event, ...args) {
            const arr = this._events[event];
            if (!arr || !arr.length) {
              if (event === 'error') throw (args[0] instanceof Error ? args[0] : new Error('Unhandled error. (' + args[0] + ')'));
              return false;
            }
            for (const l of arr.slice()) l.apply(this, args);
            return true;
          }
          listeners(event) { return (this._events[event] || []).map(l => l.listener || l); }
          listenerCount(event) { return (this._events[event] || []).length; }
          eventNames() { return Reflect.ownKeys(this._events); }
          setMaxListeners() { return this; }
        }
        def(g, 'EventEmitter', EventEmitter);
      }

      // ---- util (inspect / format / promisify / inherits) ----
      if (typeof g.util === 'undefined') {
        const util = {};
        const customInspect = Symbol.for('nodejs.util.inspect.custom');
        const IDENT = /^[A-Za-z_$][A-Za-z0-9_$]*$/;
        const defaults = { depth: 2, breakLength: 80, compact: 3, maxArrayLength: 100, maxStringLength: 10000, sorted: false, showHidden: false };

        const quote = s => {
          const q = s.includes("'") ? (s.includes('"') ? (s.includes('`') ? "'" : '`') : '"') : "'";
          let r = '';
          for (let i = 0; i < s.length; i++) {
            const ch = s[i];
            const c = s.charCodeAt(i);
            if (ch === q || ch === '\\') r += '\\' + ch;
            else if (ch === '\n') r += '\\n';
            else if (ch === '\t') r += '\\t';
            else if (ch === '\r') r += '\\r';
            else if (ch === '\b') r += '\\b';
            else if (ch === '\f') r += '\\f';
            else if (ch === '\v') r += '\\v';
            else if (c < 0x20 || c === 0x7F) r += '\\x' + c.toString(16).toUpperCase().padStart(2, '0');
            else r += ch;
          }
          return q + r + q;
        };
        const fmtKey = k => typeof k === 'symbol' ? '[' + k.toString() + ']' : (IDENT.test(k) ? k : quote(k));
        const fmtNumber = n => Object.is(n, -0) ? '-0' : String(n);
        const tagOf = v => Object.prototype.toString.call(v).slice(8, -1);
        const ctorName = v => {
          for (let p = Object.getPrototypeOf(v); p; p = Object.getPrototypeOf(p)) {
            const d = Object.getOwnPropertyDescriptor(p, 'constructor');
            if (d && typeof d.value === 'function' && d.value.name) return d.value.name;
          }
          return null;
        };
        const TypedArray = Object.getPrototypeOf(Uint8Array);

        const inspect = function inspect(value, opts) {
          let o = Object.assign({}, defaults);
          if (typeof opts === 'boolean') {
            o.showHidden = opts;
            if (arguments.length > 2 && arguments[2] !== undefined) o.depth = arguments[2];
          } else if (opts && typeof opts === 'object') {
            o = Object.assign(o, opts);
          }
          if (o.depth === null) o.depth = Infinity;
          const seen = [];
          const refs = new Map();
          let refCount = 0;

          const wrap = (braces, entries, indent, prefix) => {
            if (entries.length === 0) return prefix + braces[0] + braces[1];
            const start = prefix + braces[0];
            const oneLine = start + ' ' + entries.join(', ') + ' ' + braces[1];
            const multi = entries.some(e => e.includes('\n'));
            if (!multi && oneLine.length + indent.length <= o.breakLength && o.compact !== false) return oneLine;
            const pad = indent + '  ';
            return start + '\n' + entries.map(e => pad + e.split('\n').join('\n' + pad)).join(',\n') + '\n' + indent + braces[1];
          };

          const fmtError = (e, indent) => {
            let head = '';
            try {
              head = (e.name === undefined ? 'Error' : String(e.name)) + (e.message ? ': ' + e.message : '');
            } catch (ex) {
              head = '[Error]';
            }
            let stack = typeof e.stack === 'string' ? e.stack : '';
            let out;
            if (stack && stack.trimStart().startsWith(head)) out = stack.trimEnd();
            else if (stack) out = head + '\n' + stack.replace(/\s+$/, '');
            else out = head;
            const extra = Object.keys(e).filter(k => k !== 'stack' && k !== 'message');
            if (extra.length) out += ' ' + wrap(['{', '}'], extra.map(k => fmtKey(k) + ': ' + fmt(e[k], 1, indent)), indent, '');
            if ('cause' in e && !extra.includes('cause')) out += '\n' + indent + '  [cause]: ' + fmt(e.cause, 1, indent + '  ');
            return out;
          };

          const propEntries = (v, keys, depth, indent) => keys.map(k => {
            const d = Object.getOwnPropertyDescriptor(v, k);
            let s;
            if (d && (d.get || d.set)) s = d.get && d.set ? '[Getter/Setter]' : d.get ? '[Getter]' : '[Setter]';
            else s = fmt(d ? d.value : v[k], depth + 1, indent + '  ');
            return fmtKey(k) + ': ' + s;
          });

          const ownKeys = (v, skipIndices) => {
            let keys = Object.keys(v);
            if (skipIndices) keys = keys.filter(k => !/^(0|[1-9][0-9]*)$/.test(k));
            const syms = Object.getOwnPropertySymbols(v).filter(s => Object.prototype.propertyIsEnumerable.call(v, s));
            if (o.sorted) keys.sort();
            return keys.concat(syms);
          };

          const fmt = (v, depth, indent) => {
            const t = typeof v;
            if (v === null) return 'null';
            if (t === 'undefined') return 'undefined';
            if (t === 'string') {
              const s = v.length > o.maxStringLength ? v.slice(0, o.maxStringLength) : v;
              return quote(s) + (v.length > o.maxStringLength ? "... " + (v.length - o.maxStringLength) + ' more characters' : '');
            }
            if (t === 'number') return fmtNumber(v);
            if (t === 'bigint') return String(v) + 'n';
            if (t === 'boolean') return String(v);
            if (t === 'symbol') return v.toString();

            if (typeof v[customInspect] === 'function' && v[customInspect] !== inspect) {
              try {
                const r = v[customInspect](o.depth - depth, o, inspect);
                if (r !== v) return typeof r === 'string' ? r : fmt(r, depth, indent);
              } catch (e) {
                // 사용자 inspect 훅이 실패하면 기본 표현으로 넘어간다.
              }
            }

            const si = seen.indexOf(v);
            if (si >= 0) {
              if (!refs.has(v)) refs.set(v, ++refCount);
              return '[Circular *' + refs.get(v) + ']';
            }

            let out;
            seen.push(v);
            try {
              out = fmtObject(v, depth, indent);
            } finally {
              seen.pop();
            }
            if (refs.has(v)) out = '<ref *' + refs.get(v) + '> ' + out;
            return out;
          };

          const fmtObject = (v, depth, indent) => {
            if (typeof v === 'function') {
              const isClass = /^class[\s{]/.test(Function.prototype.toString.call(v));
              const base = isClass ? '[class ' + (v.name || '(anonymous)') + ']' : '[Function: ' + (v.name || '(anonymous)') + ']';
              const keys = ownKeys(v, false);
              if (!keys.length) return isClass || v.name ? base : '[Function (anonymous)]';
              if (depth > o.depth) return base;
              return wrap(['{', '}'], propEntries(v, keys, depth, indent), indent, base + ' ');
            }
            if (v instanceof Error) return fmtError(v, indent);
            if (v instanceof Date) return isNaN(v.getTime()) ? 'Invalid Date' : v.toISOString();
            if (v instanceof RegExp) return v.toString();
            const tag = tagOf(v);
            if (tag === 'String' || tag === 'Number' || tag === 'Boolean' || tag === 'BigInt' || tag === 'Symbol') {
              return '[' + tag + ': ' + fmt(v.valueOf(), depth, indent) + ']';
            }
            if (v instanceof Promise) return 'Promise { <unknown> }';
            if (v instanceof WeakMap) return 'WeakMap { <items unknown> }';
            if (v instanceof WeakSet) return 'WeakSet { <items unknown> }';

            const name = ctorName(v);
            const tooDeep = depth > o.depth;

            if (Array.isArray(v)) {
              if (tooDeep) return '[Array]';
              const entries = [];
              let holes = 0;
              const n = Math.min(v.length, o.maxArrayLength);
              const flushHoles = () => {
                if (holes) {
                  entries.push('<' + holes + ' empty item' + (holes > 1 ? 's' : '') + '>');
                  holes = 0;
                }
              };
              for (let i = 0; i < n; i++) {
                if (!Object.prototype.hasOwnProperty.call(v, i)) {
                  holes++;
                  continue;
                }
                flushHoles();
                entries.push(fmt(v[i], depth + 1, indent + '  '));
              }
              flushHoles();
              if (v.length > n) entries.push('... ' + (v.length - n) + ' more item' + (v.length - n > 1 ? 's' : ''));
              entries.push(...propEntries(v, ownKeys(v, true), depth, indent));
              return wrap(['[', ']'], entries, indent, name && name !== 'Array' ? name + '(' + v.length + ') ' : '');
            }
            if (v instanceof TypedArray) {
              if (tooDeep) return '[' + name + ']';
              const n = Math.min(v.length, o.maxArrayLength);
              const entries = [];
              for (let i = 0; i < n; i++) entries.push(typeof v[i] === 'bigint' ? v[i] + 'n' : fmtNumber(v[i]));
              if (v.length > n) entries.push('... ' + (v.length - n) + ' more item' + (v.length - n > 1 ? 's' : ''));
              return wrap(['[', ']'], entries, indent, name + '(' + v.length + ') ');
            }
            if (v instanceof ArrayBuffer) {
              const bytes = new Uint8Array(v, 0, Math.min(v.byteLength, 50));
              let hex = Array.from(bytes, b => b.toString(16).padStart(2, '0')).join(' ');
              if (v.byteLength > 50) hex += ' ... ' + (v.byteLength - 50) + ' more bytes';
              return 'ArrayBuffer { [Uint8Contents]: <' + hex + '>, byteLength: ' + v.byteLength + ' }';
            }
            if (v instanceof Map) {
              if (tooDeep) return '[Map]';
              const entries = [];
              for (const [k, val] of v) entries.push(fmt(k, depth + 1, indent + '  ') + ' => ' + fmt(val, depth + 1, indent + '  '));
              entries.push(...propEntries(v, ownKeys(v, false), depth, indent));
              return wrap(['{', '}'], entries, indent, (name || 'Map') + '(' + v.size + ') ');
            }
            if (v instanceof Set) {
              if (tooDeep) return '[Set]';
              const entries = [];
              for (const val of v) entries.push(fmt(val, depth + 1, indent + '  '));
              entries.push(...propEntries(v, ownKeys(v, false), depth, indent));
              return wrap(['{', '}'], entries, indent, (name || 'Set') + '(' + v.size + ') ');
            }
            const proto = Object.getPrototypeOf(v);
            let prefix = '';
            if (proto === null) prefix = '[Object: null prototype] ';
            else if (name && name !== 'Object') prefix = name + ' ';
            else if (v[Symbol.toStringTag] && typeof v[Symbol.toStringTag] === 'string') prefix = 'Object [' + v[Symbol.toStringTag] + '] ';
            if (tooDeep) return '[' + (name || 'Object') + ']';
            return wrap(['{', '}'], propEntries(v, ownKeys(v, false), depth, indent), indent, prefix);
          };

          return fmt(value, 0, '');
        };
        inspect.custom = customInspect;
        inspect.defaultOptions = defaults;
        util.inspect = inspect;

        const fmtS = a => {
          if (typeof a === 'string') return a;
          if (typeof a === 'bigint') return a + 'n';
          if (typeof a === 'number') return fmtNumber(a);
          if (typeof a === 'symbol') return a.toString();
          if (a !== null && typeof a === 'object') {
            if (a instanceof Error) return inspect(a);
            const hasOwnToString = typeof a.toString === 'function' && a.toString !== Object.prototype.toString &&
              a.toString !== Array.prototype.toString;
            return hasOwnToString ? String(a) : inspect(a, { depth: 0 });
          }
          return String(a);
        };

        util.format = function format(...args) {
          const fmt0 = args[0];
          if (typeof fmt0 !== 'string') return args.map(a => typeof a === 'string' ? a : inspect(a)).join(' ');
          let i = 1;
          let str = fmt0.replace(/%[sdifjoOc%]/g, m => {
            if (m === '%%') return '%';
            if (i >= args.length) return m;
            const a = args[i++];
            switch (m) {
              case '%s': return fmtS(a);
              case '%d':
                if (typeof a === 'bigint') return a + 'n';
                if (typeof a === 'symbol' || (a !== null && typeof a === 'object')) return 'NaN';
                return fmtNumber(Number(a));
              case '%i':
                if (typeof a === 'bigint') return a + 'n';
                if (typeof a === 'symbol') return 'NaN';
                return fmtNumber(parseInt(a, 10));
              case '%f':
                if (typeof a === 'symbol') return 'NaN';
                return fmtNumber(parseFloat(a));
              case '%j':
                try {
                  return JSON.stringify(a);
                } catch (e) {
                  return '[Circular]';
                }
              case '%o': return inspect(a, { showHidden: true, depth: 4 });
              case '%O': return inspect(a);
              case '%c': return '';
              default: return m;
            }
          });
          for (; i < args.length; i++) {
            const a = args[i];
            str += ' ' + (typeof a === 'string' ? a : inspect(a));
          }
          return str;
        };
        util.formatWithOptions = (opts, ...args) => util.format(...args);

        util.promisify = function promisify(fn) {
          if (typeof fn !== 'function') throw new TypeError('The "original" argument must be of type function');
          return function (...args) {
            return new Promise((resolve, reject) => {
              fn.call(this, ...args, (err, ...rest) => {
                if (err) {
                  reject(err);
                  return;
                }
                resolve(rest.length > 1 ? rest : rest[0]);
              });
            });
          };
        };
        util.inherits = function inherits(ctor, superCtor) {
          def(ctor, 'super_', superCtor);
          Object.setPrototypeOf(ctor.prototype, superCtor.prototype);
        };
        util.isDeepStrictEqual = (a, b) => deepEq(a, b, true);
        util.types = {
          isDate: v => v instanceof Date,
          isRegExp: v => v instanceof RegExp,
          isMap: v => v instanceof Map,
          isSet: v => v instanceof Set,
          isPromise: v => v instanceof Promise,
          isTypedArray: v => v instanceof TypedArray,
          isNativeError: v => v instanceof Error
        };
        if (g.TextEncoder) util.TextEncoder = g.TextEncoder;
        if (g.TextDecoder) util.TextDecoder = g.TextDecoder;
        def(g, 'util', util);
      }

      // ---- assert ----
      function deepEq(a, b, strict, memo) {
        if (strict ? Object.is(a, b) : (a === b || (a !== a && b !== b))) return true;
        if (typeof a !== 'object' || typeof b !== 'object' || a === null || b === null) return strict ? false : a == b;
        if (strict && Object.getPrototypeOf(a) !== Object.getPrototypeOf(b)) return false;
        memo = memo || new Map();
        if (memo.get(a) === b) return true;
        memo.set(a, b);
        if (a instanceof Date && b instanceof Date) return a.getTime() === b.getTime();
        if (a instanceof RegExp && b instanceof RegExp) return a.toString() === b.toString();
        if (Array.isArray(a) !== Array.isArray(b)) return false;
        // 주의: 한쪽만 Map/Set 이면 다르다 — 둘 다 고유 키가 0개라 아래 키 비교로 가면 같다고 나온다.
        if ((a instanceof Map) !== (b instanceof Map) || (a instanceof Set) !== (b instanceof Set)) return false;
        // 객체 원소·키는 동일성이 아니라 내용으로 짝을 찾는다(Node 와 같다). 시험 비교는 memo 를 나누지
        // 않는다 — 실패한 시도가 memo 에 「같다」로 남으면 뒤 비교가 틀린다.
        const takeMatch = (pool, v) => {
          let i = pool.findIndex(w => Object.is(w, v));
          if (i < 0 && typeof v === 'object' && v !== null) i = pool.findIndex(w => deepEq(v, w, strict));
          if (i < 0) return false;
          pool.splice(i, 1);
          return true;
        };
        if (a instanceof Map) {
          if (a.size !== b.size) return false;
          const pool = Array.from(b.keys());
          for (const [k, v] of a) {
            if (b.has(k)) {
              const j = pool.findIndex(w => Object.is(w, k));
              if (j >= 0) pool.splice(j, 1);
              if (!deepEq(v, b.get(k), strict, memo)) return false;
              continue;
            }
            if (typeof k !== 'object' || k === null) return false;
            const i = pool.findIndex(w => deepEq(k, w, strict) && deepEq(v, b.get(w), strict));
            if (i < 0) return false;
            pool.splice(i, 1);
          }
          return true;
        }
        if (a instanceof Set) {
          if (a.size !== b.size) return false;
          const pool = Array.from(b);
          for (const v of a) {
            if (!takeMatch(pool, v)) return false;
          }
          return true;
        }
        const ka = Object.keys(a);
        const kb = Object.keys(b);
        if (ka.length !== kb.length) return false;
        return ka.every(k => Object.prototype.hasOwnProperty.call(b, k) && deepEq(a[k], b[k], strict, memo));
      }

      if (typeof g.assert === 'undefined') {
        class AssertionError extends Error {
          constructor(options) {
            super(options.message);
            this.name = 'AssertionError';
            this.code = 'ERR_ASSERTION';
            this.actual = options.actual;
            this.expected = options.expected;
            this.operator = options.operator;
            this.generatedMessage = !options.userMessage;
          }
        }
        const show = v => (g.util ? g.util.inspect(v) : String(v));
        const afail = (msg, actual, expected, operator, fallback) => {
          if (msg instanceof Error) throw msg;
          throw new AssertionError({ message: msg || fallback, actual: actual, expected: expected, operator: operator, userMessage: !!msg });
        };
        const matches = (err, expected) => {
          if (expected === undefined) return true;
          if (typeof expected === 'function') {
            if (expected.prototype !== undefined && err instanceof expected) return true;
            if (Error.isPrototypeOf(expected) || expected === Error) return false;
            return expected.call({}, err) === true;
          }
          if (expected instanceof RegExp) return expected.test(String(err && err.message !== undefined ? err : err));
          if (typeof expected === 'object') return Object.keys(expected).every(k => expected[k] instanceof RegExp
            ? expected[k].test(err[k]) : deepEq(err[k], expected[k], true));
          return false;
        };
        function assert(value, message) {
          if (!value) afail(message, value, true, '==', 'The expression evaluated to a falsy value');
        }
        assert.AssertionError = AssertionError;
        assert.ok = assert;
        assert.equal = (a, b, m) => { if (!(a == b || (a !== a && b !== b))) afail(m, a, b, '==', show(a) + ' == ' + show(b)); };
        assert.notEqual = (a, b, m) => { if (a == b) afail(m, a, b, '!=', show(a) + ' != ' + show(b)); };
        assert.strictEqual = (a, b, m) => { if (!Object.is(a, b)) afail(m, a, b, 'strictEqual', 'Expected values to be strictly equal:\n\n' + show(a) + ' !== ' + show(b)); };
        assert.notStrictEqual = (a, b, m) => { if (Object.is(a, b)) afail(m, a, b, 'notStrictEqual', 'Expected "actual" to be strictly unequal to: ' + show(b)); };
        assert.deepEqual = (a, b, m) => { if (!deepEq(a, b, false)) afail(m, a, b, 'deepEqual', 'Expected values to be loosely deep-equal:\n\n' + show(a) + '\n\nshould loosely deep-equal\n\n' + show(b)); };
        assert.deepStrictEqual = (a, b, m) => { if (!deepEq(a, b, true)) afail(m, a, b, 'deepStrictEqual', 'Expected values to be strictly deep-equal:\n\n' + show(a) + '\n\nshould equal\n\n' + show(b)); };
        assert.notDeepStrictEqual = (a, b, m) => { if (deepEq(a, b, true)) afail(m, a, b, 'notDeepStrictEqual', 'Expected "actual" not to be strictly deep-equal to: ' + show(b)); };
        assert.throws = (fn, expected, m) => {
          if (typeof expected === 'string') {
            m = expected;
            expected = undefined;
          }
          try {
            fn();
          } catch (e) {
            if (!matches(e, expected)) throw e;
            return;
          }
          afail(m, undefined, expected, 'throws', 'Missing expected exception.');
        };
        assert.doesNotThrow = (fn, m) => {
          try {
            fn();
          } catch (e) {
            afail(typeof m === 'string' ? m : undefined, e, undefined, 'doesNotThrow', 'Got unwanted exception.\nActual message: "' + (e && e.message) + '"');
          }
        };
        assert.rejects = async (p, expected, m) => {
          if (typeof expected === 'string') {
            m = expected;
            expected = undefined;
          }
          try {
            await (typeof p === 'function' ? p() : p);
          } catch (e) {
            if (!matches(e, expected)) throw e;
            return;
          }
          afail(m, undefined, expected, 'rejects', 'Missing expected rejection.');
        };
        assert.match = (s, re, m) => { if (!re.test(s)) afail(m, s, re, 'match', 'The input did not match the regular expression ' + re + '. Input:\n\n' + show(s)); };
        assert.fail = m => afail(m, undefined, undefined, 'fail', 'Failed');
        assert.strict = assert;
        def(g, 'assert', assert);
      }

      // ---- Buffer (Uint8Array 기반, base64/hex/utf8) ----
      if (typeof g.Buffer === 'undefined') {
        class Buffer extends Uint8Array {
          static from(data, enc) {
            if (typeof data === 'string') {
              if (enc === 'base64' || enc === 'base64url') {
                let s = data.replace(/[\s=]/g, '');
                if (enc === 'base64url' || /[-_]/.test(s)) s = s.replace(/-/g, '+').replace(/_/g, '/');
                while (s.length % 4) s += '=';
                const bin = g.atob(s);
                const b = new Buffer(bin.length);
                for (let i = 0; i < bin.length; i++) b[i] = bin.charCodeAt(i);
                return b;
              }
              if (enc === 'hex') {
                const n = data.length >> 1;
                const b = new Buffer(n);
                for (let i = 0; i < n; i++) b[i] = parseInt(data.substr(i * 2, 2), 16);
                return b;
              }
              if (enc === 'latin1' || enc === 'binary' || enc === 'ascii') {
                const b = new Buffer(data.length);
                for (let i = 0; i < data.length; i++) b[i] = data.charCodeAt(i) & 0xFF;
                return b;
              }
              const u = new g.TextEncoder().encode(data);
              return new Buffer(u.buffer, u.byteOffset, u.length);
            }
            if (data instanceof ArrayBuffer) return new Buffer(data, enc, arguments[2]);
            const b = new Buffer(data.length);
            b.set(data);
            return b;
          }
          static alloc(size, fill) {
            const b = new Buffer(size);
            if (fill !== undefined) b.fill(typeof fill === 'string' ? fill.charCodeAt(0) : fill);
            return b;
          }
          static allocUnsafe(size) { return new Buffer(size); }
          static isBuffer(o) { return o instanceof Buffer; }
          static byteLength(s, enc) { return typeof s === 'string' ? Buffer.from(s, enc).length : s.byteLength; }
          static concat(list, total) {
            if (total === undefined) {
              total = 0;
              for (const x of list) total += x.length;
            }
            const b = new Buffer(total);
            let off = 0;
            for (const x of list) {
              if (off >= total) break;
              b.set(x.subarray(0, Math.min(x.length, total - off)), off);
              off += x.length;
            }
            return b;
          }
          toString(enc, start, end) {
            const v = (start !== undefined || end !== undefined) ? this.subarray(start || 0, end === undefined ? this.length : end) : this;
            if (enc === 'base64' || enc === 'base64url') {
              let s = '';
              for (let i = 0; i < v.length; i++) s += String.fromCharCode(v[i]);
              const r = g.btoa(s);
              return enc === 'base64url' ? r.replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '') : r;
            }
            if (enc === 'hex') {
              let s = '';
              for (let i = 0; i < v.length; i++) s += v[i].toString(16).padStart(2, '0');
              return s;
            }
            if (enc === 'latin1' || enc === 'binary' || enc === 'ascii') {
              let s = '';
              for (let i = 0; i < v.length; i++) s += String.fromCharCode(v[i]);
              return s;
            }
            return new g.TextDecoder().decode(v);
          }
          toJSON() { return { type: 'Buffer', data: Array.from(this) }; }
          equals(o) {
            if (o.length !== this.length) return false;
            for (let i = 0; i < this.length; i++) {
              if (this[i] !== o[i]) return false;
            }
            return true;
          }
        }
        def(g, 'Buffer', Buffer);
      }

      // ---- delay (timers/promise) ----
      if (typeof g.delay !== 'function') {
        def(g, 'delay', (ms, value) => new Promise(resolve => g.setTimeout(() => resolve(value), ms)));
      }

      // ---- path (네이티브 path 위에 — 네이티브가 틀린 것만 기능 검사로 골라 덮는다) ----
      if (g.path) {
        const p = g.path;
        const isSep = c => c === '\\' || c === '/';
        const checkStr = (v, name) => {
          if (typeof v !== 'string') throw new TypeError('The "' + name + '" argument must be of type string. Received ' + typeof v);
        };
        // 루트 분해: 'C:\', 'C:', '\\server\share\', '\' 또는 ''.
        const splitRoot = s => {
          if (s.length >= 2 && isSep(s[0]) && isSep(s[1])) {
            const m = /^[\\/]{2}([^\\/]+)[\\/]+([^\\/]+)([\\/]+|$)/.exec(s);
            if (m) return { root: '\\\\' + m[1] + '\\' + m[2] + '\\', rest: s.slice(m[0].length), abs: true, device: '\\\\' + m[1] + '\\' + m[2] };
          }
          if (/^[A-Za-z]:/.test(s)) {
            if (isSep(s[2])) return { root: s.slice(0, 2) + '\\', rest: s.slice(3), abs: true, device: s.slice(0, 2) };
            return { root: s.slice(0, 2), rest: s.slice(2), abs: false, device: s.slice(0, 2) };
          }
          if (isSep(s[0])) return { root: '\\', rest: s.slice(1), abs: true, device: '' };
          return { root: '', rest: s, abs: false, device: '' };
        };
        const normalize = function normalize(s) {
          checkStr(s, 'path');
          if (s === '') return '.';
          const r = splitRoot(s);
          const rooted = r.abs;
          const trailing = s.length > r.root.length && isSep(s[s.length - 1]);
          const out = [];
          for (const part of r.rest.split(/[\\/]+/)) {
            if (part === '' || part === '.') continue;
            if (part === '..') {
              if (out.length && out[out.length - 1] !== '..') out.pop();
              else if (!rooted) out.push('..');
            } else {
              out.push(part);
            }
          }
          let tail = out.join('\\');
          if (tail === '' && !rooted) tail = '.';
          if (trailing && tail !== '' && tail !== '.') tail += '\\';
          else if (trailing && tail === '.' && r.root === '') tail = '.\\';
          return r.root + tail;
        };
        const join = function join(...parts) {
          parts.forEach(x => checkStr(x, 'path'));
          const nonEmpty = parts.filter(x => x.length > 0);
          if (!nonEmpty.length) return '.';
          return normalize(nonEmpty.join('\\'));
        };
        const resolve = function resolve(...parts) {
          parts.forEach(x => checkStr(x, 'path'));
          let device = '';
          let tail = '';
          let absolute = false;
          for (let i = parts.length - 1; i >= -1; i--) {
            let s;
            if (i >= 0) s = parts[i];
            else if (!device) s = g.process && g.process.cwd ? g.process.cwd() : '';
            else {
              const cwd = g.process && g.process.cwd ? g.process.cwd() : '';
              s = cwd.slice(0, 2).toLowerCase() === device.toLowerCase() ? cwd : device + '\\';
            }
            if (!s) continue;
            const r = splitRoot(s);
            if (r.device && device && r.device.toLowerCase() !== device.toLowerCase()) continue;
            if (!device) device = r.device;
            if (!absolute) {
              tail = r.rest + (tail ? '\\' + tail : '');
              absolute = r.abs;
            }
            if (absolute && device) break;
          }
          const root = device ? (/^[A-Za-z]:$/.test(device) ? device + '\\' : device + '\\') : '\\';
          let res = normalize(root + tail);
          if (res.length > root.length && isSep(res[res.length - 1])) res = res.slice(0, -1);
          return res;
        };
        const basename = function basename(s, ext) {
          checkStr(s, 'path');
          const r = splitRoot(s);
          let rest = r.rest.replace(/[\\/]+$/, '');
          const i = Math.max(rest.lastIndexOf('\\'), rest.lastIndexOf('/'));
          let b = rest.slice(i + 1);
          if (typeof ext === 'string' && ext && b.endsWith(ext) && b !== ext) b = b.slice(0, -ext.length);
          return b;
        };
        const dirname = function dirname(s) {
          checkStr(s, 'path');
          const r = splitRoot(s);
          const rest = r.rest.replace(/[\\/]+$/, '');
          const i = Math.max(rest.lastIndexOf('\\'), rest.lastIndexOf('/'));
          if (i < 0) return r.root || '.';
          return r.root + rest.slice(0, i).replace(/[\\/]+$/, '');
        };
        const extname = function extname(s) {
          checkStr(s, 'path');
          const b = basename(s);
          const i = b.lastIndexOf('.');
          if (i <= 0 || b === '..') return '';
          return b.slice(i);
        };
        const safe = f => {
          try {
            return f();
          } catch (e) {
            return undefined;
          }
        };
        if (!p.sep) p.sep = '\\';
        if (!p.delimiter) p.delimiter = ';';
        if (typeof p.normalize !== 'function' || safe(() => p.normalize('a/b/../c/')) !== 'a\\c\\') p.normalize = normalize;
        if (typeof p.join !== 'function' || safe(() => p.join('a', 'b', '../c')) !== 'a\\c' || safe(() => p.join('', '')) !== '.') p.join = join;
        if (typeof p.resolve !== 'function' || safe(() => p.resolve('C:\\x', 'y', '..\\z')) !== 'C:\\x\\z' || safe(() => p.resolve('C:\\x\\')) !== 'C:\\x') p.resolve = resolve;
        if (typeof p.basename !== 'function' || safe(() => p.basename('C:\\a\\b.txt\\', '.txt')) !== 'b') p.basename = basename;
        if (typeof p.dirname !== 'function' || safe(() => p.dirname('C:\\a')) !== 'C:\\' || safe(() => p.dirname('a\\b\\')) !== 'a') p.dirname = dirname;
        if (typeof p.extname !== 'function' || safe(() => p.extname('.bashrc')) !== '' || safe(() => p.extname('a.b\\c')) !== '') p.extname = extname;
        if (typeof p.isAbsolute !== 'function' || safe(() => p.isAbsolute('\\x')) !== true ||
            safe(() => p.isAbsolute('a\\b')) !== false) p.isAbsolute = s => splitRoot(String(s)).abs;
        if (typeof p.relative !== 'function') {
          p.relative = function relative(from, to) {
            const f = p.resolve(from);
            const t = p.resolve(to);
            if (f.toLowerCase() === t.toLowerCase()) return '';
            const fr = splitRoot(f);
            const tr = splitRoot(t);
            if (fr.root.toLowerCase() !== tr.root.toLowerCase()) return t;
            const fa = fr.rest.split('\\').filter(Boolean);
            const ta = tr.rest.split('\\').filter(Boolean);
            let i = 0;
            while (i < fa.length && i < ta.length && fa[i].toLowerCase() === ta[i].toLowerCase()) i++;
            return Array(fa.length - i).fill('..').concat(ta.slice(i)).join('\\');
          };
        }
        if (typeof p.parse !== 'function') {
          p.parse = function parse(s) {
            checkStr(s, 'path');
            const r = splitRoot(s);
            const base = basename(s);
            const ext = extname(s);
            const dir = s === r.root ? r.root : dirname(s);
            return { root: r.root, dir: base ? (dir === '.' && !/[\\/]/.test(s) ? '' : dir) : dir, base: base, ext: ext, name: ext ? base.slice(0, -ext.length) : base };
          };
        }
        if (typeof p.format !== 'function') {
          p.format = function format(o) {
            const dir = o.dir || o.root || '';
            const base = o.base || ((o.name || '') + (o.ext ? (o.ext[0] === '.' ? '' : '.') + o.ext : ''));
            if (!dir) return base;
            return dir === o.root ? dir + base : dir + '\\' + base;
          };
        }
        if (typeof p.toNamespacedPath !== 'function') p.toNamespacedPath = s => s;
        if (!p.win32) p.win32 = p;
      }

    })(globalThis);

    ''';

  JS_EVENTS =
    '''
    (function (g) {
      'use strict';

      const def = (obj, name, value) => {
        try {
          Object.defineProperty(obj, name, { value: value, writable: true, configurable: true, enumerable: false });
        } catch (e) {
          try {
            obj[name] = value;
          } catch (e2) {
            // 읽기 전용 — 네이티브를 그대로 쓴다.
          }
        }
      };
      const constant = (obj, name, value) => Object.defineProperty(obj, name, {
        value: value, writable: false, configurable: false, enumerable: true
      });

      // ---- DOMException (QuickJS-ng 는 내장, 없을 때만) ----
      if (typeof g.DOMException !== 'function') {
        const CODES = {
          IndexSizeError: 1, HierarchyRequestError: 3, WrongDocumentError: 4, InvalidCharacterError: 5,
          NoModificationAllowedError: 7, NotFoundError: 8, NotSupportedError: 9, InvalidStateError: 11,
          SyntaxError: 12, InvalidModificationError: 13, NamespaceError: 14, InvalidAccessError: 15,
          TypeMismatchError: 17, SecurityError: 18, NetworkError: 19, AbortError: 20, URLMismatchError: 21,
          QuotaExceededError: 22, TimeoutError: 23, InvalidNodeTypeError: 24, DataCloneError: 25
        };
        class DOMException extends Error {
          constructor(message = '', name = 'Error') {
            super(String(message));
            def(this, 'name', String(name));
            def(this, 'code', CODES[name] || 0);
          }
        }
        def(g, 'DOMException', DOMException);
      }
      const domErr = (msg, name) => new g.DOMException(msg, name);

      if (typeof g.Event === 'function' && typeof g.EventTarget === 'function' && typeof g.AbortController === 'function') {
        return;
      }

      const PHASES = { NONE: 0, CAPTURING_PHASE: 1, AT_TARGET: 2, BUBBLING_PHASE: 3 };
      const evState = new WeakMap();
      const st = ev => {
        const s = evState.get(ev);
        if (!s) throw new TypeError('Illegal invocation');
        return s;
      };

      class Event {
        constructor(type, init) {
          if (arguments.length === 0) throw new TypeError("Failed to construct 'Event': 1 argument required, but only 0 present.");
          const o = init || {};
          evState.set(this, {
            type: String(type), bubbles: !!o.bubbles, cancelable: !!o.cancelable, composed: !!o.composed,
            canceled: false, stop: false, stopImmediate: false, target: null, currentTarget: null,
            phase: 0, dispatching: false, passive: false, timeStamp: g.performance ? g.performance.now() : Date.now()
          });
        }
        get type() { return st(this).type; }
        get bubbles() { return st(this).bubbles; }
        get cancelable() { return st(this).cancelable; }
        get composed() { return st(this).composed; }
        get defaultPrevented() { return st(this).canceled; }
        get target() { return st(this).target; }
        get srcElement() { return st(this).target; }
        get currentTarget() { return st(this).currentTarget; }
        get eventPhase() { return st(this).phase; }
        get timeStamp() { return st(this).timeStamp; }
        get isTrusted() { return false; }
        get returnValue() { return !st(this).canceled; }
        set returnValue(v) { if (!v) this.preventDefault(); }
        get cancelBubble() { return st(this).stop; }
        set cancelBubble(v) { if (v) st(this).stop = true; }
        composedPath() {
          const s = st(this);
          return s.dispatching && s.currentTarget ? [s.currentTarget] : [];
        }
        preventDefault() {
          const s = st(this);
          if (s.cancelable && !s.passive) s.canceled = true;
        }
        stopPropagation() { st(this).stop = true; }
        stopImmediatePropagation() {
          const s = st(this);
          s.stop = true;
          s.stopImmediate = true;
        }
        get [Symbol.toStringTag]() { return 'Event'; }
      }
      for (const k of Object.keys(PHASES)) {
        constant(Event, k, PHASES[k]);
        constant(Event.prototype, k, PHASES[k]);
      }

      class CustomEvent extends Event {
        constructor(type, init) {
          super(type, init);
          def(this, '_detail', init && init.detail !== undefined ? init.detail : null);
        }
        get detail() { return this._detail; }
        get [Symbol.toStringTag]() { return 'CustomEvent'; }
      }

      class MessageEvent extends Event {
        constructor(type, init) {
          super(type, init);
          const o = init || {};
          def(this, '_m', {
            data: o.data === undefined ? null : o.data, origin: o.origin === undefined ? '' : String(o.origin),
            lastEventId: o.lastEventId === undefined ? '' : String(o.lastEventId), source: o.source || null,
            ports: Object.freeze(Array.from(o.ports || []))
          });
        }
        get data() { return this._m.data; }
        get origin() { return this._m.origin; }
        get lastEventId() { return this._m.lastEventId; }
        get source() { return this._m.source; }
        get ports() { return this._m.ports; }
        get [Symbol.toStringTag]() { return 'MessageEvent'; }
      }

      class CloseEvent extends Event {
        constructor(type, init) {
          super(type, init);
          const o = init || {};
          def(this, '_c', { wasClean: !!o.wasClean, code: o.code === undefined ? 0 : Number(o.code) | 0, reason: o.reason === undefined ? '' : String(o.reason) });
        }
        get wasClean() { return this._c.wasClean; }
        get code() { return this._c.code; }
        get reason() { return this._c.reason; }
        get [Symbol.toStringTag]() { return 'CloseEvent'; }
      }

      class ErrorEvent extends Event {
        constructor(type, init) {
          super(type, init);
          const o = init || {};
          def(this, '_e', {
            message: o.message === undefined ? '' : String(o.message), filename: o.filename === undefined ? '' : String(o.filename),
            lineno: o.lineno | 0, colno: o.colno | 0, error: o.error
          });
        }
        get message() { return this._e.message; }
        get filename() { return this._e.filename; }
        get lineno() { return this._e.lineno; }
        get colno() { return this._e.colno; }
        get error() { return this._e.error; }
        get [Symbol.toStringTag]() { return 'ErrorEvent'; }
      }

      // 리스너 예외는 dispatch 를 끊지 않는다(브라우저와 같다) — 보고만 한다.
      const report = e => {
        if (typeof g.reportError === 'function') {
          g.reportError(e);
        } else if (g.console && typeof g.console.error === 'function') {
          g.console.error('Uncaught', e);
        }
      };

      const listenerMap = new WeakMap();
      const listenersOf = target => {
        let m = listenerMap.get(target);
        if (!m) {
          m = new Map();
          listenerMap.set(target, m);
        }
        return m;
      };
      const flatten = options => typeof options === 'boolean' ? { capture: options } : (options || {});

      class EventTarget {
        constructor() {
          listenersOf(this);
        }
        addEventListener(type, callback, options) {
          if (callback == null) return;
          if (typeof callback !== 'function' && typeof callback !== 'object') {
            throw new TypeError("The \"listener\" argument must be an instance of EventListener.");
          }
          const o = flatten(options);
          const capture = !!o.capture;
          const signal = o.signal;
          if (signal !== undefined && signal !== null && !(signal instanceof AbortSignal)) {
            throw new TypeError('The "options.signal" property must be an instance of AbortSignal.');
          }
          if (signal && signal.aborted) return;
          const m = listenersOf(this);
          const t = String(type);
          let list = m.get(t);
          if (!list) {
            list = [];
            m.set(t, list);
          }
          if (list.some(l => l.callback === callback && l.capture === capture)) return;
          const entry = { callback: callback, capture: capture, once: !!o.once, passive: !!o.passive, removed: false };
          list.push(entry);
          if (signal) {
            signal.addEventListener('abort', () => this.removeEventListener(t, callback, { capture: capture }), { once: true });
          }
        }
        removeEventListener(type, callback, options) {
          const capture = !!flatten(options).capture;
          const list = listenersOf(this).get(String(type));
          if (!list) return;
          const i = list.findIndex(l => l.callback === callback && l.capture === capture);
          if (i >= 0) {
            list[i].removed = true;
            list.splice(i, 1);
          }
        }
        dispatchEvent(event) {
          if (!(event instanceof Event)) throw new TypeError('The "event" argument must be an instance of Event. Received ' + typeof event);
          const s = st(event);
          if (s.dispatching) throw domErr('The event is already being dispatched.', 'InvalidStateError');
          s.dispatching = true;
          s.target = this;
          s.currentTarget = this;
          s.phase = PHASES.AT_TARGET;
          try {
            const list = listenersOf(this).get(s.type);
            if (list && list.length) {
              for (const l of list.slice()) {
                if (l.removed) continue;
                if (s.stopImmediate) break;
                if (l.once) this.removeEventListener(s.type, l.callback, { capture: l.capture });
                s.passive = l.passive;
                try {
                  if (typeof l.callback === 'function') l.callback.call(this, event);
                  else if (l.callback && typeof l.callback.handleEvent === 'function') l.callback.handleEvent(event);
                } catch (e) {
                  report(e);
                } finally {
                  s.passive = false;
                }
              }
            }
          } finally {
            s.dispatching = false;
            s.currentTarget = null;
            s.phase = PHASES.NONE;
          }
          return !s.canceled;
        }
        get [Symbol.toStringTag]() { return 'EventTarget'; }
      }

      // on<이벤트> 핸들러 속성 — 처음 설정될 때 리스너 하나를 걸고, 그 뒤로는 슬롯만 바꾼다.
      const handlerSlots = new WeakMap();
      const defineEventHandlers = (proto, names) => {
        for (const name of names) {
          Object.defineProperty(proto, 'on' + name, {
            configurable: true,
            enumerable: true,
            get() {
              const slots = handlerSlots.get(this);
              return slots && slots[name] ? slots[name].fn : null;
            },
            set(fn) {
              let slots = handlerSlots.get(this);
              if (!slots) {
                slots = Object.create(null);
                handlerSlots.set(this, slots);
              }
              const value = typeof fn === 'function' ? fn : null;
              if (!slots[name]) {
                if (!value) return;
                const slot = { fn: value };
                slots[name] = slot;
                this.addEventListener(name, function (ev) {
                  if (typeof slot.fn === 'function') {
                    const r = slot.fn.call(this, ev);
                    if (r === false) ev.preventDefault();
                  }
                });
              } else {
                slots[name].fn = value;
              }
            }
          });
        }
      };

      // ---- AbortSignal / AbortController ----
      const kCreate = Symbol('create');
      const sigState = new WeakMap();
      const abortError = () => domErr('This operation was aborted', 'AbortError');

      class AbortSignal extends EventTarget {
        constructor(token) {
          if (token !== kCreate) throw new TypeError('Illegal constructor');
          super();
          sigState.set(this, { aborted: false, reason: undefined, timer: null, sources: null });
        }
        get aborted() { return sigState.get(this).aborted; }
        get reason() { return sigState.get(this).reason; }
        throwIfAborted() {
          const s = sigState.get(this);
          if (s.aborted) throw s.reason;
        }
        static abort(reason) {
          const sig = new AbortSignal(kCreate);
          const s = sigState.get(sig);
          s.aborted = true;
          s.reason = reason === undefined ? abortError() : reason;
          return sig;
        }
        // 주의: 타이머는 unref 가 없어 이벤트 루프를 ms 동안 붙잡는다 — fetch 래퍼는 끝나면
        //   AbortSignal[Symbol.for('sc.abortsignal.release')] 로 풀어 준다.
        static timeout(ms) {
          const delay = Number(ms);
          if (!(delay >= 0) || !isFinite(delay)) throw new RangeError('The "delay" argument must be a non-negative finite number');
          const sig = new AbortSignal(kCreate);
          const s = sigState.get(sig);
          s.timer = g.setTimeout(() => {
            s.timer = null;
            signalAbort(sig, domErr('The operation was aborted due to timeout', 'TimeoutError'));
          }, delay);
          return sig;
        }
        static any(signals) {
          const sig = new AbortSignal(kCreate);
          const list = Array.from(signals);
          for (const src of list) {
            if (!(src instanceof AbortSignal)) throw new TypeError('The "signals" argument must be an array of AbortSignal instances.');
            if (src.aborted) {
              const s = sigState.get(sig);
              s.aborted = true;
              s.reason = src.reason;
              return sig;
            }
          }
          sigState.get(sig).sources = list;
          for (const src of list) {
            src.addEventListener('abort', () => signalAbort(sig, src.reason), { once: true });
          }
          return sig;
        }
        get [Symbol.toStringTag]() { return 'AbortSignal'; }
      }
      defineEventHandlers(AbortSignal.prototype, ['abort']);

      function signalAbort(sig, reason) {
        const s = sigState.get(sig);
        if (s.aborted) return;
        s.aborted = true;
        s.reason = reason === undefined ? abortError() : reason;
        if (s.timer !== null) {
          g.clearTimeout(s.timer);
          s.timer = null;
        }
        sig.dispatchEvent(new Event('abort'));
      }

      // 대기 중인 timeout 타이머를 푼다(이벤트 루프가 괜히 기다리지 않게). any() 의 출처까지 따라간다.
      const release = sig => {
        const s = sig && sigState.get(sig);
        if (!s) return;
        if (s.timer !== null) {
          g.clearTimeout(s.timer);
          s.timer = null;
        }
        if (s.sources) s.sources.forEach(release);
      };
      def(AbortSignal, Symbol.for('sc.abortsignal.release'), release);

      const ctlState = new WeakMap();
      class AbortController {
        constructor() {
          ctlState.set(this, new AbortSignal(kCreate));
        }
        get signal() { return ctlState.get(this); }
        abort(reason) { signalAbort(ctlState.get(this), reason); }
        get [Symbol.toStringTag]() { return 'AbortController'; }
      }

      // 다른 설치 단계(WebSocket 등)가 on<이벤트> 속성을 같은 규칙으로 만들 수 있게 공개한다.
      def(EventTarget, Symbol.for('sc.eventtarget.defineHandlers'), defineEventHandlers);

      const put = (name, value) => {
        if (typeof g[name] === 'undefined') def(g, name, value);
      };
      put('Event', Event);
      put('EventTarget', EventTarget);
      put('CustomEvent', CustomEvent);
      put('MessageEvent', MessageEvent);
      put('CloseEvent', CloseEvent);
      put('ErrorEvent', ErrorEvent);
      put('AbortSignal', AbortSignal);
      put('AbortController', AbortController);

    })(globalThis);

    ''';

  JS_URL =
    '''
    (function (g) {
      'use strict';

      // WHATWG URL 표준의 기본 파서(state machine)를 옮긴 것. IDNA 는 소문자화 + NFC + punycode 까지만
      // (UTS#46 매핑표 없음). 네이티브 URL 이 들어오면 이 블록은 통째로 건너뛴다.
      if (typeof g.URL === 'function' && typeof g.URLSearchParams === 'function') return;

      const def = (obj, name, value) => {
        try {
          Object.defineProperty(obj, name, { value: value, writable: true, configurable: true, enumerable: false });
        } catch (e) {
          try {
            obj[name] = value;
          } catch (e2) {
            // 읽기 전용 — 네이티브를 그대로 쓴다.
          }
        }
      };
      const customInspect = Symbol.for('nodejs.util.inspect.custom');

      const SPECIAL = { ftp: 21, file: null, http: 80, https: 443, ws: 80, wss: 443 };
      const isSpecialScheme = s => Object.prototype.hasOwnProperty.call(SPECIAL, s);
      const isSpecial = u => isSpecialScheme(u.scheme);

      // ---- 퍼센트 인코딩 ----
      const utf8 = cp => {
        if (cp >= 0xD800 && cp <= 0xDFFF) cp = 0xFFFD;
        if (cp < 0x80) return [cp];
        if (cp < 0x800) return [0xC0 | (cp >> 6), 0x80 | (cp & 63)];
        if (cp < 0x10000) return [0xE0 | (cp >> 12), 0x80 | ((cp >> 6) & 63), 0x80 | (cp & 63)];
        return [0xF0 | (cp >> 18), 0x80 | ((cp >> 12) & 63), 0x80 | ((cp >> 6) & 63), 0x80 | (cp & 63)];
      };
      const hex2 = b => '%' + (b < 16 ? '0' : '') + b.toString(16).toUpperCase();
      const inC0 = c => c < 0x20 || c > 0x7E;
      const inFragment = c => inC0(c) || c === 0x20 || c === 0x22 || c === 0x3C || c === 0x3E || c === 0x60;
      const inQuery = c => inC0(c) || c === 0x20 || c === 0x22 || c === 0x23 || c === 0x3C || c === 0x3E;
      const inSpecialQuery = c => inQuery(c) || c === 0x27;
      const inPath = c => inQuery(c) || c === 0x3F || c === 0x60 || c === 0x7B || c === 0x7D;
      const inUserinfo = c => inPath(c) || c === 0x2F || c === 0x3A || c === 0x3B || c === 0x3D || c === 0x40 ||
        (c >= 0x5B && c <= 0x5E) || c === 0x7C;
      const encodeCp = (ch, pred) => {
        const cp = ch.codePointAt(0);
        if (!pred(cp)) return ch;
        return utf8(cp).map(hex2).join('');
      };
      const encodeStr = (s, pred) => {
        let out = '';
        for (const ch of s) out += encodeCp(ch, pred);
        return out;
      };
      const toUSV = v => {
        const s = String(v);
        return s.replace(/[\uD800-\uDBFF](?![\uDC00-\uDFFF])|(^|[^\uD800-\uDBFF])[\uDC00-\uDFFF]/g, (m, pre) =>
          (pre === undefined ? '' : pre) + '\uFFFD');
      };
      const isHex = c => (c >= 0x30 && c <= 0x39) || (c >= 0x41 && c <= 0x46) || (c >= 0x61 && c <= 0x66);
      // 문자열을 UTF-8 바이트로 바꾸며 %XX 를 푼다.
      const percentDecode = s => {
        const bytes = [];
        for (const ch of s) {
          const cp = ch.codePointAt(0);
          if (cp < 0x80) bytes.push(cp);
          else bytes.push(...utf8(cp));
        }
        const out = [];
        for (let i = 0; i < bytes.length; i++) {
          const b = bytes[i];
          if (b === 0x25 && i + 2 < bytes.length + 0 && isHex(bytes[i + 1]) && isHex(bytes[i + 2])) {
            out.push(parseInt(String.fromCharCode(bytes[i + 1], bytes[i + 2]), 16));
            i += 2;
          } else {
            out.push(b);
          }
        }
        return new Uint8Array(out);
      };
      const utf8Decode = bytes => {
        if (typeof g.TextDecoder === 'function') return new g.TextDecoder('utf-8', { ignoreBOM: true }).decode(bytes);
        let s = '';
        for (const b of bytes) s += String.fromCharCode(b);
        return s;
      };

      // ---- 호스트 ----
      const FORBIDDEN_HOST = /[\u0000\u0009\u000A\u000D\u0020#/:<>?@[\\\]^|]/;
      const FORBIDDEN_DOMAIN = /[\u0000-\u001F\u0020#%/:<>?@[\\\]^|\u007F]/;

      const punyDigit = d => String.fromCharCode(d + 22 + 75 * (d < 26));
      const punyAdapt = (delta, numPoints, first) => {
        delta = first ? Math.floor(delta / 700) : delta >> 1;
        delta += Math.floor(delta / numPoints);
        let k = 0;
        while (delta > 455) {
          delta = Math.floor(delta / 35);
          k += 36;
        }
        return k + Math.floor(36 * delta / (delta + 38));
      };
      const punycode = input => {
        const cps = Array.from(input, c => c.codePointAt(0));
        let n = 128;
        let delta = 0;
        let bias = 72;
        let out = '';
        for (const c of cps) {
          if (c < 128) out += String.fromCharCode(c);
        }
        const b = out.length;
        let h = b;
        if (b > 0) out += '-';
        while (h < cps.length) {
          let m = Infinity;
          for (const c of cps) {
            if (c >= n && c < m) m = c;
          }
          delta += (m - n) * (h + 1);
          n = m;
          for (const c of cps) {
            if (c < n) delta++;
            if (c === n) {
              let q = delta;
              for (let k = 36; ; k += 36) {
                const t = k <= bias ? 1 : (k >= bias + 26 ? 26 : k - bias);
                if (q < t) break;
                out += punyDigit(t + (q - t) % (36 - t));
                q = Math.floor((q - t) / (36 - t));
              }
              out += punyDigit(q);
              bias = punyAdapt(delta, h + 1, h === b);
              delta = 0;
              h++;
            }
          }
          delta++;
          n++;
        }
        return out;
      };
      const domainToASCII = domain => {
        let d = domain;
        try {
          d = d.normalize('NFC');
        } catch (e) {
          // normalize 가 없는 빌드면 그대로 쓴다.
        }
        d = d.replace(/[\u3002\uFF0E\uFF61]/g, '.').toLowerCase();
        const labels = d.split('.').map(label => /[^\x00-\x7F]/.test(label) ? 'xn--' + punycode(label) : label);
        const r = labels.join('.');
        return r === '' ? null : r;
      };

      const parseIPv4Number = s => {
        if (s === '') return null;
        let radix = 10;
        if (s.length >= 2 && s[0] === '0' && (s[1] === 'x' || s[1] === 'X')) {
          s = s.slice(2);
          radix = 16;
        } else if (s.length >= 2 && s[0] === '0') {
          s = s.slice(1);
          radix = 8;
        }
        if (s === '') return 0;
        const re = radix === 16 ? /^[0-9A-Fa-f]+$/ : radix === 8 ? /^[0-7]+$/ : /^[0-9]+$/;
        if (!re.test(s)) return null;
        return parseInt(s, radix);
      };
      const endsInNumber = s => {
        const parts = s.split('.');
        if (parts[parts.length - 1] === '') {
          if (parts.length === 1) return false;
          parts.pop();
        }
        const last = parts[parts.length - 1];
        if (last !== '' && /^[0-9]+$/.test(last)) return true;
        return parseIPv4Number(last) !== null;
      };
      const parseIPv4 = s => {
        const parts = s.split('.');
        if (parts[parts.length - 1] === '' && parts.length > 1) parts.pop();
        if (parts.length > 4) return null;
        const nums = [];
        for (const p of parts) {
          const n = parseIPv4Number(p);
          if (n === null) return null;
          nums.push(n);
        }
        for (let i = 0; i < nums.length - 1; i++) {
          if (nums[i] > 255) return null;
        }
        if (nums[nums.length - 1] >= Math.pow(256, 5 - nums.length)) return null;
        let ipv4 = nums[nums.length - 1];
        for (let i = 0; i < nums.length - 1; i++) ipv4 += nums[i] * Math.pow(256, 3 - i);
        const out = [];
        for (let i = 0; i < 4; i++) {
          out.unshift(String(ipv4 % 256));
          ipv4 = Math.floor(ipv4 / 256);
        }
        return out.join('.');
      };
      const parseIPv6 = input => {
        const addr = [0, 0, 0, 0, 0, 0, 0, 0];
        let pieceIndex = 0;
        let compress = null;
        let p = 0;
        const cps = Array.from(input);
        const at = i => cps[i];
        if (at(p) === ':') {
          if (at(p + 1) !== ':') return null;
          p += 2;
          pieceIndex++;
          compress = pieceIndex;
        }
        while (at(p) !== undefined) {
          if (pieceIndex === 8) return null;
          if (at(p) === ':') {
            if (compress !== null) return null;
            p++;
            pieceIndex++;
            compress = pieceIndex;
            continue;
          }
          let value = 0;
          let length = 0;
          while (length < 4 && at(p) !== undefined && /[0-9A-Fa-f]/.test(at(p))) {
            value = value * 16 + parseInt(at(p), 16);
            p++;
            length++;
          }
          if (at(p) === '.') {
            if (length === 0) return null;
            p -= length;
            if (pieceIndex > 6) return null;
            let numbersSeen = 0;
            while (at(p) !== undefined) {
              let ipv4Piece = null;
              if (numbersSeen > 0) {
                if (at(p) === '.' && numbersSeen < 4) p++;
                else return null;
              }
              if (at(p) === undefined || !/[0-9]/.test(at(p))) return null;
              while (at(p) !== undefined && /[0-9]/.test(at(p))) {
                const num = parseInt(at(p), 10);
                if (ipv4Piece === null) ipv4Piece = num;
                else if (ipv4Piece === 0) return null;
                else ipv4Piece = ipv4Piece * 10 + num;
                if (ipv4Piece > 255) return null;
                p++;
              }
              addr[pieceIndex] = addr[pieceIndex] * 0x100 + ipv4Piece;
              numbersSeen++;
              if (numbersSeen === 2 || numbersSeen === 4) pieceIndex++;
            }
            if (numbersSeen !== 4) return null;
            break;
          } else if (at(p) === ':') {
            p++;
            if (at(p) === undefined) return null;
          } else if (at(p) !== undefined) {
            return null;
          }
          addr[pieceIndex] = value;
          pieceIndex++;
        }
        if (compress !== null) {
          let swaps = pieceIndex - compress;
          pieceIndex = 7;
          while (pieceIndex !== 0 && swaps > 0) {
            const tmp = addr[compress + swaps - 1];
            addr[compress + swaps - 1] = addr[pieceIndex];
            addr[pieceIndex] = tmp;
            pieceIndex--;
            swaps--;
          }
        } else if (pieceIndex !== 8) {
          return null;
        }
        return addr;
      };
      const serializeIPv6 = addr => {
        let best = -1;
        let bestLen = 1;
        for (let i = 0; i < 8;) {
          if (addr[i] !== 0) {
            i++;
            continue;
          }
          let j = i;
          while (j < 8 && addr[j] === 0) j++;
          if (j - i > bestLen) {
            best = i;
            bestLen = j - i;
          }
          i = j;
        }
        let out = '';
        let ignore0 = false;
        for (let i = 0; i < 8; i++) {
          if (ignore0 && addr[i] === 0) continue;
          ignore0 = false;
          if (best === i) {
            out += i === 0 ? '::' : ':';
            ignore0 = true;
            continue;
          }
          out += addr[i].toString(16);
          if (i !== 7) out += ':';
        }
        return out;
      };
      const parseHost = (input, notSpecial) => {
        if (input[0] === '[') {
          if (input[input.length - 1] !== ']') return null;
          const a = parseIPv6(input.slice(1, -1));
          return a ? '[' + serializeIPv6(a) + ']' : null;
        }
        if (notSpecial) {
          if (FORBIDDEN_HOST.test(input)) return null;
          return encodeStr(input, inC0);
        }
        const domain = utf8Decode(percentDecode(input));
        const ascii = domainToASCII(domain);
        if (ascii === null || FORBIDDEN_DOMAIN.test(ascii)) return null;
        if (endsInNumber(ascii)) return parseIPv4(ascii);
        return ascii;
      };

      // ---- 기본 파서 ----
      const isDriveLetter = s => /^[A-Za-z][:|]$/.test(s);
      const isNormDriveLetter = s => /^[A-Za-z]:$/.test(s);
      const startsWithDrive = (cps, p) => cps.length - p >= 2 && /^[A-Za-z]$/.test(cps[p]) &&
        (cps[p + 1] === ':' || cps[p + 1] === '|') && (cps.length - p === 2 || /^[/\\?#]$/.test(cps[p + 2]));
      const shorten = u => {
        if (u.scheme === 'file' && u.path.length === 1 && isNormDriveLetter(u.path[0])) return;
        u.path.pop();
      };
      const isSingleDot = s => s === '.' || s.toLowerCase() === '%2e';
      const isDoubleDot = s => {
        const l = s.toLowerCase();
        return l === '..' || l === '.%2e' || l === '%2e.' || l === '%2e%2e';
      };
      const newRecord = () => ({ scheme: '', username: '', password: '', host: null, port: null, path: [], opaque: false, query: null, fragment: null });
      const copyRecord = u => Object.assign({}, u, { path: u.opaque ? u.path : u.path.slice() });

      function basicParse(input, base, url, override) {
        if (!url) {
          url = newRecord();
          input = input.replace(/^[\u0000-\u0020]+|[\u0000-\u0020]+$/g, '');
        }
        input = input.replace(/[\t\n\r]/g, '');
        let state = override || 'schemeStart';
        let buffer = '';
        let atSeen = false;
        let inBrackets = false;
        let pwSeen = false;
        const cps = Array.from(input);
        for (let p = 0; ; p++) {
          const c = cps[p];
          const before = p;
          const special = isSpecial(url);
          const slashLike = c === '/' || (special && c === '\\');
          switch (state) {
            case 'schemeStart':
              if (c !== undefined && /^[A-Za-z]$/.test(c)) {
                buffer += c.toLowerCase();
                state = 'scheme';
              } else if (!override) {
                state = 'noScheme';
                p--;
              } else {
                return null;
              }
              break;
            case 'scheme':
              if (c !== undefined && /^[A-Za-z0-9+\-.]$/.test(c)) {
                buffer += c.toLowerCase();
              } else if (c === ':') {
                if (override) {
                  if (isSpecialScheme(url.scheme) !== isSpecialScheme(buffer)) return url;
                  if ((url.username !== '' || url.password !== '' || url.port !== null) && buffer === 'file') return url;
                  if (url.scheme === 'file' && url.host === '') return url;
                }
                url.scheme = buffer;
                if (override) {
                  if (url.port === SPECIAL[url.scheme]) url.port = null;
                  return url;
                }
                buffer = '';
                if (url.scheme === 'file') {
                  state = 'file';
                } else if (isSpecial(url) && base && base.scheme === url.scheme) {
                  state = 'specialRelativeOrAuthority';
                } else if (isSpecial(url)) {
                  state = 'specialAuthoritySlashes';
                } else if (cps[p + 1] === '/') {
                  state = 'pathOrAuthority';
                  p++;
                } else {
                  url.opaque = true;
                  url.path = '';
                  state = 'opaquePath';
                }
              } else if (!override) {
                buffer = '';
                state = 'noScheme';
                p = -1;
              } else {
                return null;
              }
              break;
            case 'noScheme':
              if (!base || (base.opaque && c !== '#')) return null;
              if (base.opaque && c === '#') {
                url.scheme = base.scheme;
                url.path = base.path;
                url.opaque = true;
                url.query = base.query;
                url.fragment = '';
                state = 'fragment';
              } else if (base.scheme !== 'file') {
                state = 'relative';
                p--;
              } else {
                state = 'file';
                p--;
              }
              break;
            case 'specialRelativeOrAuthority':
              if (c === '/' && cps[p + 1] === '/') {
                state = 'specialAuthorityIgnoreSlashes';
                p++;
              } else {
                state = 'relative';
                p--;
              }
              break;
            case 'pathOrAuthority':
              if (c === '/') {
                state = 'authority';
              } else {
                state = 'path';
                p--;
              }
              break;
            case 'relative':
              url.scheme = base.scheme;
              if (c === '/' || (isSpecial(url) && c === '\\')) {
                state = 'relativeSlash';
              } else {
                url.username = base.username;
                url.password = base.password;
                url.host = base.host;
                url.port = base.port;
                url.path = base.path.slice();
                url.query = base.query;
                if (c === '?') {
                  url.query = '';
                  state = 'query';
                } else if (c === '#') {
                  url.fragment = '';
                  state = 'fragment';
                } else if (c !== undefined) {
                  url.query = null;
                  shorten(url);
                  state = 'path';
                  p--;
                }
              }
              break;
            case 'relativeSlash':
              if (isSpecial(url) && (c === '/' || c === '\\')) {
                state = 'specialAuthorityIgnoreSlashes';
              } else if (c === '/') {
                state = 'authority';
              } else {
                url.username = base.username;
                url.password = base.password;
                url.host = base.host;
                url.port = base.port;
                state = 'path';
                p--;
              }
              break;
            case 'specialAuthoritySlashes':
              if (c === '/' && cps[p + 1] === '/') {
                state = 'specialAuthorityIgnoreSlashes';
                p++;
              } else {
                state = 'specialAuthorityIgnoreSlashes';
                p--;
              }
              break;
            case 'specialAuthorityIgnoreSlashes':
              if (c !== '/' && c !== '\\') {
                state = 'authority';
                p--;
              }
              break;
            case 'authority':
              if (c === '@') {
                if (atSeen) buffer = '%40' + buffer;
                atSeen = true;
                for (const bc of buffer) {
                  if (bc === ':' && !pwSeen) {
                    pwSeen = true;
                    continue;
                  }
                  const enc = encodeCp(bc, inUserinfo);
                  if (pwSeen) url.password += enc;
                  else url.username += enc;
                }
                buffer = '';
              } else if (c === undefined || slashLike || c === '?' || c === '#') {
                if (atSeen && buffer === '') return null;
                p -= Array.from(buffer).length + 1;
                buffer = '';
                state = 'host';
              } else {
                buffer += c;
              }
              break;
            case 'host':
            case 'hostname':
              if (override && url.scheme === 'file') {
                p--;
                state = 'fileHost';
              } else if (c === ':' && !inBrackets) {
                if (buffer === '') return null;
                if (override === 'hostname') return null;
                const host = parseHost(buffer, !isSpecial(url));
                if (host === null) return null;
                url.host = host;
                buffer = '';
                state = 'port';
              } else if (c === undefined || slashLike || c === '?' || c === '#') {
                p--;
                if (isSpecial(url) && buffer === '') return null;
                if (override && buffer === '' && (url.username !== '' || url.password !== '' || url.port !== null)) return null;
                const host = parseHost(buffer, !isSpecial(url));
                if (host === null) return null;
                url.host = host;
                buffer = '';
                state = 'pathStart';
                if (override) return url;
              } else {
                if (c === '[') inBrackets = true;
                if (c === ']') inBrackets = false;
                buffer += c;
              }
              break;
            case 'port':
              if (c !== undefined && /^[0-9]$/.test(c)) {
                buffer += c;
              } else if (c === undefined || slashLike || c === '?' || c === '#' || override) {
                if (buffer !== '') {
                  const port = parseInt(buffer, 10);
                  if (port > 65535) return null;
                  url.port = SPECIAL[url.scheme] === port ? null : port;
                  buffer = '';
                  if (override) return url;
                }
                if (override) return null;
                state = 'pathStart';
                p--;
              } else {
                return null;
              }
              break;
            case 'file':
              url.scheme = 'file';
              url.host = '';
              if (c === '/' || c === '\\') {
                state = 'fileSlash';
              } else if (base && base.scheme === 'file') {
                url.host = base.host;
                url.path = base.path.slice();
                url.query = base.query;
                if (c === '?') {
                  url.query = '';
                  state = 'query';
                } else if (c === '#') {
                  url.fragment = '';
                  state = 'fragment';
                } else if (c !== undefined) {
                  url.query = null;
                  if (!startsWithDrive(cps, p)) shorten(url);
                  else url.path = [];
                  state = 'path';
                  p--;
                }
              } else {
                state = 'path';
                p--;
              }
              break;
            case 'fileSlash':
              if (c === '/' || c === '\\') {
                state = 'fileHost';
              } else {
                if (base && base.scheme === 'file') {
                  url.host = base.host;
                  if (!startsWithDrive(cps, p) && base.path.length > 0 && isNormDriveLetter(base.path[0])) url.path.push(base.path[0]);
                }
                state = 'path';
                p--;
              }
              break;
            case 'fileHost':
              if (c === undefined || c === '/' || c === '\\' || c === '?' || c === '#') {
                p--;
                if (!override && isDriveLetter(buffer)) {
                  state = 'path';
                } else if (buffer === '') {
                  url.host = '';
                  if (override) return url;
                  state = 'pathStart';
                } else {
                  let host = parseHost(buffer, false);
                  if (host === null) return null;
                  if (host === 'localhost') host = '';
                  url.host = host;
                  if (override) return url;
                  buffer = '';
                  state = 'pathStart';
                }
              } else {
                buffer += c;
              }
              break;
            case 'pathStart':
              if (isSpecial(url)) {
                state = 'path';
                if (c !== '/' && c !== '\\') p--;
              } else if (!override && c === '?') {
                url.query = '';
                state = 'query';
              } else if (!override && c === '#') {
                url.fragment = '';
                state = 'fragment';
              } else if (c !== undefined) {
                state = 'path';
                if (c !== '/') p--;
              } else if (override && url.host === null) {
                url.path.push('');
              }
              break;
            case 'path':
              if (c === undefined || slashLike || (!override && (c === '?' || c === '#'))) {
                if (isDoubleDot(buffer)) {
                  shorten(url);
                  if (!slashLike) url.path.push('');
                } else if (isSingleDot(buffer) && !slashLike) {
                  url.path.push('');
                } else if (!isSingleDot(buffer)) {
                  if (url.scheme === 'file' && url.path.length === 0 && isDriveLetter(buffer)) buffer = buffer[0] + ':';
                  url.path.push(buffer);
                }
                buffer = '';
                if (c === '?') {
                  url.query = '';
                  state = 'query';
                }
                if (c === '#') {
                  url.fragment = '';
                  state = 'fragment';
                }
              } else {
                buffer += encodeCp(c, inPath);
              }
              break;
            case 'opaquePath':
              if (c === '?') {
                url.query = '';
                state = 'query';
              } else if (c === '#') {
                url.fragment = '';
                state = 'fragment';
              } else if (c !== undefined) {
                url.path += encodeCp(c, inC0);
              }
              break;
            case 'query':
              if ((!override && c === '#') || c === undefined) {
                url.query += encodeStr(buffer, isSpecial(url) ? inSpecialQuery : inQuery);
                buffer = '';
                if (c === '#') {
                  url.fragment = '';
                  state = 'fragment';
                }
              } else {
                buffer += c;
              }
              break;
            case 'fragment':
              if (c !== undefined) url.fragment += encodeCp(c, inFragment);
              break;
          }
          if (c === undefined && p >= before) break;
        }
        return url;
      }

      const pathString = u => u.opaque ? u.path : u.path.map(s => '/' + s).join('');
      const serialize = (u, noFragment) => {
        let out = u.scheme + ':';
        if (u.host !== null) {
          out += '//';
          if (u.username !== '' || u.password !== '') {
            out += u.username;
            if (u.password !== '') out += ':' + u.password;
            out += '@';
          }
          out += u.host;
          if (u.port !== null) out += ':' + u.port;
        } else if (!u.opaque && u.path.length > 1 && u.path[0] === '') {
          out += '/.';
        }
        out += pathString(u);
        if (u.query !== null) out += '?' + u.query;
        if (!noFragment && u.fragment !== null) out += '#' + u.fragment;
        return out;
      };
      const originOf = u => {
        if (u.scheme === 'blob') {
          const inner = basicParse(pathString(u));
          if (inner && (inner.scheme === 'http' || inner.scheme === 'https')) return originOf(inner);
          return 'null';
        }
        if (isSpecial(u) && u.scheme !== 'file') return u.scheme + '://' + u.host + (u.port === null ? '' : ':' + u.port);
        return 'null';
      };

      // ---- application/x-www-form-urlencoded ----
      const parseForm = s => {
        const list = [];
        for (const seq of s.split('&')) {
          if (seq === '') continue;
          const eq = seq.indexOf('=');
          const name = (eq < 0 ? seq : seq.slice(0, eq)).replace(/\+/g, ' ');
          const value = (eq < 0 ? '' : seq.slice(eq + 1)).replace(/\+/g, ' ');
          list.push([utf8Decode(percentDecode(name)), utf8Decode(percentDecode(value))]);
        }
        return list;
      };
      const formKeep = c => (c >= 0x30 && c <= 0x39) || (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A) ||
        c === 0x2A || c === 0x2D || c === 0x2E || c === 0x5F;
      const formEncode = s => {
        let out = '';
        for (const ch of s) {
          const cp = ch.codePointAt(0);
          if (cp === 0x20) out += '+';
          else if (formKeep(cp)) out += ch;
          else out += utf8(cp).map(hex2).join('');
        }
        return out;
      };
      const serializeForm = list => list.map(p => formEncode(p[0]) + '=' + formEncode(p[1])).join('&');

      // ---- URLSearchParams ----
      const spState = new WeakMap();
      const sps = o => {
        const s = spState.get(o);
        if (!s) throw new TypeError('Illegal invocation');
        return s;
      };
      const spUpdate = s => {
        if (!s.url) return;
        const q = serializeForm(s.list);
        s.url.query = q === '' ? null : q;
      };
      const makeIter = (list, kind) => {
        let i = 0;
        const it = {
          next() {
            if (i >= list.length) return { value: undefined, done: true };
            const p = list[i++];
            return { value: kind === 'keys' ? p[0] : kind === 'values' ? p[1] : [p[0], p[1]], done: false };
          },
          [Symbol.iterator]() { return this; }
        };
        Object.defineProperty(it, Symbol.toStringTag, { value: 'URLSearchParams Iterator' });
        return it;
      };

      class URLSearchParams {
        constructor(init = '') {
          const s = { list: [], url: null };
          spState.set(this, s);
          if (init !== null && typeof init === 'object') {
            if (spState.has(init)) {
              s.list = spState.get(init).list.map(p => [p[0], p[1]]);
            } else if (typeof init[Symbol.iterator] === 'function') {
              for (const pair of init) {
                const arr = Array.from(pair);
                if (arr.length !== 2) throw new TypeError('Each query pair must be an iterable [name, value] tuple');
                s.list.push([toUSV(arr[0]), toUSV(arr[1])]);
              }
            } else {
              for (const k of Object.keys(init)) s.list.push([toUSV(k), toUSV(init[k])]);
            }
          } else {
            let str = toUSV(init === undefined ? '' : init);
            if (str[0] === '?') str = str.slice(1);
            s.list = parseForm(str);
          }
        }
        get size() { return sps(this).list.length; }
        append(name, value) {
          const s = sps(this);
          s.list.push([toUSV(name), toUSV(value)]);
          spUpdate(s);
        }
        delete(name, value) {
          const s = sps(this);
          const n = toUSV(name);
          const v = value === undefined ? undefined : toUSV(value);
          s.list = s.list.filter(p => !(p[0] === n && (v === undefined || p[1] === v)));
          spUpdate(s);
        }
        get(name) {
          const n = toUSV(name);
          const f = sps(this).list.find(p => p[0] === n);
          return f ? f[1] : null;
        }
        getAll(name) {
          const n = toUSV(name);
          return sps(this).list.filter(p => p[0] === n).map(p => p[1]);
        }
        has(name, value) {
          const n = toUSV(name);
          const v = value === undefined ? undefined : toUSV(value);
          return sps(this).list.some(p => p[0] === n && (v === undefined || p[1] === v));
        }
        set(name, value) {
          const s = sps(this);
          const n = toUSV(name);
          const v = toUSV(value);
          const i = s.list.findIndex(p => p[0] === n);
          if (i < 0) {
            s.list.push([n, v]);
          } else {
            s.list[i][1] = v;
            s.list = s.list.filter((p, j) => j <= i || p[0] !== n);
          }
          spUpdate(s);
        }
        sort() {
          const s = sps(this);
          // 안정 정렬: UTF-16 코드 단위 순서, 같은 이름은 원래 순서 유지.
          s.list = s.list.map((p, i) => [p, i]).sort((a, b) => (a[0][0] < b[0][0] ? -1 : a[0][0] > b[0][0] ? 1 : a[1] - b[1])).map(x => x[0]);
          spUpdate(s);
        }
        forEach(cb, thisArg) {
          if (typeof cb !== 'function') throw new TypeError('The "callback" argument must be of type function');
          const s = sps(this);
          for (let i = 0; i < s.list.length; i++) cb.call(thisArg, s.list[i][1], s.list[i][0], this);
        }
        keys() { return makeIter(sps(this).list, 'keys'); }
        values() { return makeIter(sps(this).list, 'values'); }
        entries() { return makeIter(sps(this).list, 'entries'); }
        [Symbol.iterator]() { return this.entries(); }
        toString() { return serializeForm(sps(this).list); }
        get [Symbol.toStringTag]() { return 'URLSearchParams'; }
        [customInspect]() {
          const items = sps(this).list.map(p => "'" + p[0] + "' => '" + p[1] + "'");
          return items.length ? 'URLSearchParams { ' + items.join(', ') + ' }' : 'URLSearchParams {}';
        }
      }

      // ---- URL ----
      const urlState = new WeakMap();
      const us = o => {
        const s = urlState.get(o);
        if (!s) throw new TypeError('Illegal invocation');
        return s;
      };
      const cannotHaveCreds = u => u.host === null || u.host === '' || u.scheme === 'file';
      const parseWithBase = (url, base) => {
        let b = null;
        if (base !== undefined) {
          b = basicParse(toUSV(base));
          if (!b) return { error: 'Invalid base URL: ' + base };
        }
        const u = basicParse(toUSV(url), b);
        if (!u) return { error: 'Invalid URL: ' + url };
        return { record: u };
      };
      const syncParams = s => {
        const ps = spState.get(s.params);
        ps.list = s.url.query ? parseForm(s.url.query) : [];
      };

      class URL {
        constructor(url, base) {
          if (arguments.length === 0) throw new TypeError('The "url" argument must be specified');
          const r = parseWithBase(url, base);
          if (r.error) {
            const e = new TypeError(r.error);
            e.code = 'ERR_INVALID_URL';
            e.input = String(url);
            throw e;
          }
          const params = new URLSearchParams();
          const s = { url: r.record, params: params };
          urlState.set(this, s);
          spState.get(params).url = r.record;
          syncParams(s);
        }
        static canParse(url, base) {
          return !parseWithBase(url, base).error;
        }
        static parse(url, base) {
          return parseWithBase(url, base).error ? null : new URL(url, base);
        }
        get href() { return serialize(us(this).url); }
        set href(v) {
          const s = us(this);
          const u = basicParse(toUSV(v));
          if (!u) throw new TypeError('Invalid URL: ' + v);
          s.url = u;
          spState.get(s.params).url = u;
          syncParams(s);
        }
        get origin() { return originOf(us(this).url); }
        get protocol() { return us(this).url.scheme + ':'; }
        set protocol(v) {
          const s = us(this);
          const u = copyRecord(s.url);
          if (basicParse(toUSV(v) + ':', null, u, 'schemeStart')) commit(this, u);
        }
        get username() { return us(this).url.username; }
        set username(v) {
          const u = us(this).url;
          if (cannotHaveCreds(u)) return;
          u.username = encodeStr(toUSV(v), inUserinfo);
        }
        get password() { return us(this).url.password; }
        set password(v) {
          const u = us(this).url;
          if (cannotHaveCreds(u)) return;
          u.password = encodeStr(toUSV(v), inUserinfo);
        }
        get host() {
          const u = us(this).url;
          if (u.host === null) return '';
          return u.port === null ? u.host : u.host + ':' + u.port;
        }
        set host(v) {
          const s = us(this);
          if (s.url.opaque) return;
          const u = copyRecord(s.url);
          if (basicParse(toUSV(v), null, u, 'host')) commit(this, u);
        }
        get hostname() {
          const h = us(this).url.host;
          return h === null ? '' : h;
        }
        set hostname(v) {
          const s = us(this);
          if (s.url.opaque) return;
          const u = copyRecord(s.url);
          if (basicParse(toUSV(v), null, u, 'hostname')) commit(this, u);
        }
        get port() {
          const p = us(this).url.port;
          return p === null ? '' : String(p);
        }
        set port(v) {
          const s = us(this);
          if (cannotHaveCreds(s.url)) return;
          const str = toUSV(v);
          if (str === '') {
            s.url.port = null;
            return;
          }
          const u = copyRecord(s.url);
          if (basicParse(str, null, u, 'port')) commit(this, u);
        }
        get pathname() { return pathString(us(this).url); }
        set pathname(v) {
          const s = us(this);
          if (s.url.opaque) return;
          const u = copyRecord(s.url);
          u.path = [];
          if (basicParse(toUSV(v), null, u, 'pathStart')) commit(this, u);
        }
        get search() {
          const q = us(this).url.query;
          return q === null || q === '' ? '' : '?' + q;
        }
        set search(v) {
          const s = us(this);
          let str = toUSV(v);
          if (str === '') {
            s.url.query = null;
            spState.get(s.params).list = [];
            return;
          }
          if (str[0] === '?') str = str.slice(1);
          const u = copyRecord(s.url);
          u.query = '';
          basicParse(str, null, u, 'query');
          commit(this, u);
        }
        get searchParams() { return us(this).params; }
        get hash() {
          const f = us(this).url.fragment;
          return f === null || f === '' ? '' : '#' + f;
        }
        set hash(v) {
          const s = us(this);
          let str = toUSV(v);
          if (str === '') {
            s.url.fragment = null;
            return;
          }
          if (str[0] === '#') str = str.slice(1);
          const u = copyRecord(s.url);
          u.fragment = '';
          basicParse(str, null, u, 'fragment');
          commit(this, u);
        }
        toString() { return this.href; }
        toJSON() { return this.href; }
        get [Symbol.toStringTag]() { return 'URL'; }
        [customInspect]() {
          const q = v => "'" + v + "'";
          return 'URL {\n' + [
            'href: ' + q(this.href), 'origin: ' + q(this.origin), 'protocol: ' + q(this.protocol),
            'username: ' + q(this.username), 'password: ' + q(this.password), 'host: ' + q(this.host),
            'hostname: ' + q(this.hostname), 'port: ' + q(this.port), 'pathname: ' + q(this.pathname),
            'search: ' + q(this.search), 'searchParams: ' + this.searchParams[customInspect](), 'hash: ' + q(this.hash)
          ].map(x => '  ' + x).join(',\n') + '\n}';
        }
      }
      // 세터가 복사본에서 파싱에 성공했을 때만 반영한다(실패한 세터가 반쯤 바뀐 URL 을 남기지 않게).
      function commit(self, u) {
        const s = us(self);
        s.url = u;
        spState.get(s.params).url = u;
        syncParams(s);
      }

      def(g, 'URLSearchParams', URLSearchParams);
      def(g, 'URL', URL);
    })(globalThis);

    ''';

  JS_FETCH =
    '''
    (function (g) {
      'use strict';

      const def = (obj, name, value) => {
        try {
          Object.defineProperty(obj, name, { value: value, writable: true, configurable: true, enumerable: false });
        } catch (e) {
          try {
            obj[name] = value;
          } catch (e2) {
            // 읽기 전용 — 네이티브를 그대로 쓴다.
          }
        }
      };

      // ---- Headers ----
      if (typeof g.Headers === 'undefined') {
        const TOKEN = /^[!#$%&'*+\-.^_`|~0-9A-Za-z]+$/;
        const hState = new WeakMap();
        const norm = v => String(v).replace(/^[\t\n\r ]+|[\t\n\r ]+$/g, '');
        const checkName = n => {
          const s = String(n);
          if (!TOKEN.test(s)) throw new TypeError('Header name must be a valid HTTP token ["' + s + '"]');
          return s.toLowerCase();
        };
        class Headers {
          constructor(init) {
            hState.set(this, new Map());
            if (init == null) return;
            if (init instanceof Headers) {
              init.forEach((v, k) => this.append(k, v));
            } else if (typeof init === 'object' && typeof init[Symbol.iterator] === 'function') {
              for (const pair of init) {
                const arr = Array.from(pair);
                if (arr.length !== 2) throw new TypeError('Header pair must contain exactly two items');
                this.append(arr[0], arr[1]);
              }
            } else if (typeof init === 'object') {
              for (const k of Object.keys(init)) this.append(k, init[k]);
            } else {
              throw new TypeError('Failed to construct \'Headers\': The provided value is not of type \'HeadersInit\'');
            }
          }
          // 주의: set-cookie 는 배열로 따로 담는다(Fetch 표준) — 쿠키의 Expires 날짜에 쉼표가 있어
          // ', ' 로 이으면 다시 나눌 수 없다. get 만 이어 붙인 값을 주고 getSetCookie·순회는 하나씩 준다.
          append(name, value) {
            const m = hState.get(this);
            const k = checkName(name);
            const v = norm(value);
            if (k === 'set-cookie') {
              m.set(k, (m.get(k) || []).concat([v]));
              return;
            }
            m.set(k, m.has(k) ? m.get(k) + ', ' + v : v);
          }
          delete(name) { hState.get(this).delete(checkName(name)); }
          get(name) {
            const m = hState.get(this);
            const k = checkName(name);
            if (!m.has(k)) return null;
            const v = m.get(k);
            return Array.isArray(v) ? v.join(', ') : v;
          }
          has(name) { return hState.get(this).has(checkName(name)); }
          set(name, value) {
            const k = checkName(name);
            hState.get(this).set(k, k === 'set-cookie' ? [norm(value)] : norm(value));
          }
          getSetCookie() {
            const v = hState.get(this).get('set-cookie');
            return v === undefined ? [] : v.slice();
          }
          forEach(cb, thisArg) {
            for (const [k, v] of this.entries()) cb.call(thisArg, v, k, this);
          }
          *entries() {
            const m = hState.get(this);
            for (const k of Array.from(m.keys()).sort()) {
              const v = m.get(k);
              if (Array.isArray(v)) {
                for (const c of v) yield [k, c];
              } else {
                yield [k, v];
              }
            }
          }
          *keys() {
            for (const e of this.entries()) yield e[0];
          }
          *values() {
            for (const e of this.entries()) yield e[1];
          }
          [Symbol.iterator]() { return this.entries(); }
          get [Symbol.toStringTag]() { return 'Headers'; }
        }
        def(g, 'Headers', Headers);
      }

      // ---- fetch: 원시(네이티브) fetch 를 표준 Response 모양으로 감싼다 ----
      // 취소는 <실제로> 전송을 끊는다. 네이티브 fetch 가 돌려준 Promise 에 __scFetchId 가
      // 달려 있고, __scFetchAbort(id) 가 그 요청의 WinHTTP 핸들을 닫는다.
      // 주의: 네이티브는 signal 을 모른다 — 끊는 것은 네이티브, 어떤 이유로 거절할지(signal.reason)는
      //   이 래퍼가 정한다. 끊긴 뒤 뒤늦게 도착하는 네이티브 거절은 여기서 삼킨다.
      if (typeof g.fetch === 'function' && !g.fetch.__sc_wrapped) {
        const rawFetch = g.fetch;
        const rawAbort = typeof g.__scFetchAbort === 'function' ? g.__scFetchAbort : null;
        const release = g.AbortSignal && g.AbortSignal[Symbol.for('sc.abortsignal.release')];

        const parseRawHeaders = raw => {
          const h = new g.Headers();
          let statusText = '';
          if (typeof raw === 'string') {
            for (const line of raw.split(/\r?\n/)) {
              if (/^HTTP\/\d/i.test(line)) {
                statusText = line.replace(/^HTTP\/[\d.]+\s+\d+\s*/i, '');
                continue;
              }
              const c = line.indexOf(':');
              if (c > 0) {
                try {
                  h.append(line.slice(0, c).trim(), line.slice(c + 1).trim());
                } catch (e) {
                  // 토큰 규칙을 어긴 헤더 줄은 버린다(브라우저와 같다).
                }
              }
            }
          }
          return { headers: h, statusText: statusText };
        };

        const toHeaderString = headers => {
          if (headers == null || typeof headers === 'string') return headers;
          const h = headers instanceof g.Headers ? headers : new g.Headers(headers);
          let s = '';
          h.forEach((v, k) => {
            s += k + ': ' + v + '\r\n';
          });
          return s;
        };

        const makeResponse = (raw, url, text) => {
          const parsed = parseRawHeaders(raw ? raw.headers : '');
          const status = raw ? raw.status : 0;
          let used = false;
          const consume = () => {
            if (used) return Promise.reject(new TypeError('Body is unusable: Body has already been read'));
            used = true;
            return Promise.resolve(text);
          };
          const res = {
            status: status,
            ok: status >= 200 && status < 300,
            statusText: parsed.statusText,
            url: url,
            redirected: false,
            type: 'basic',
            headers: parsed.headers,
            body: null,
            get bodyUsed() { return used; },
            text() { return consume(); },
            json() { return consume().then(t => JSON.parse(t)); },
            arrayBuffer() { return consume().then(t => new g.TextEncoder().encode(t).buffer); },
            bytes() { return consume().then(t => new g.TextEncoder().encode(t)); },
            clone() {
              if (used) throw new TypeError('Response.clone: Body has already been consumed.');
              return makeResponse(raw, url, text);
            }
          };
          Object.defineProperty(res, Symbol.toStringTag, { value: 'Response' });
          return res;
        };

        const wrapped = function fetch(input, init) {
          const url = (input && typeof input === 'object' && typeof input.url === 'string') ? input.url : String(input);
          const o = init && typeof init === 'object' ? init : {};
          const signal = o.signal || (input && typeof input === 'object' ? input.signal : undefined);
          if (signal && signal.aborted) return Promise.reject(signal.reason);

          const opts = {};
          if (o.method !== undefined) opts.method = String(o.method).toUpperCase();
          let headers = o.headers;
          let body = o.body;
          if (body != null && typeof body !== 'string') {
            if (g.URLSearchParams && body instanceof g.URLSearchParams) {
              const h = new g.Headers(headers || undefined);
              if (!h.has('content-type')) h.set('content-type', 'application/x-www-form-urlencoded;charset=UTF-8');
              headers = h;
              body = body.toString();
            } else if (body instanceof ArrayBuffer || ArrayBuffer.isView(body)) {
              // 주의: 네이티브는 문자열 본문만 받는다 — 바이트는 UTF-8 로 해석해 보낸다(이진 본문은 깨진다).
              body = new g.TextDecoder().decode(body);
            } else {
              body = String(body);
            }
          }
          if (body != null) opts.body = body;
          if (headers != null) opts.headers = toHeaderString(headers);
          // 타임아웃(ms)은 네이티브로 그대로 넘긴다 — 없으면 컨텍스트/내장 기본값.
          // timeout 은 <무진척> 기한이다(「이만큼 아무것도 못 받으면 끊는다」) — 느리지만
          // 계속 오고 있는 전송은 끊기지 않는다. 총 기한이 필요하면 totalTimeout 이나
          // 표준 AbortSignal.timeout(ms) 을 쓴다. 만료는 TimeoutError 로 거절된다.
          if (typeof o.timeout === 'number' && o.timeout > 0) opts.timeout = o.timeout;
          if (typeof o.connectTimeout === 'number' && o.connectTimeout > 0) opts.connectTimeout = o.connectTimeout;
          if (typeof o.totalTimeout === 'number' && o.totalTimeout > 0) opts.totalTimeout = o.totalTimeout;
          // redirect 는 네이티브로 그대로 — 'manual' 이면 3xx 를 따라가지 않는다.
          if (o.redirect === 'manual' || o.redirect === 'follow') opts.redirect = o.redirect;

          const rawPromise = rawFetch(url, opts);
          // 네이티브가 준 취소 손잡이. 없으면(구버전 DLL) 예전처럼 Promise 만 거절한다.
          const fetchId = (rawPromise && typeof rawPromise.__scFetchId === 'number') ? rawPromise.__scFetchId : 0;
          const p = Promise.resolve(rawPromise).then(raw => {
            const text = raw && typeof raw.body === 'string' ? raw.body : '';
            return makeResponse(raw, url, text);
          });
          if (!signal) return p;

          return new Promise((resolve, reject) => {
            // 한 번만 정리하고 한 번만 settle 한다 — 취소와 완료가 경주해도 먼저 온 쪽이 이긴다.
            let settled = false;
            const cleanup = () => {
              settled = true;
              try {
                signal.removeEventListener('abort', onAbort);
              } catch (e) {
                // removeEventListener 가 없는 signal(외부 구현)이면 그냥 둔다.
              }
              if (release) release(signal);
            };
            const onAbort = () => {
              if (settled) return;
              // 주의: 거절보다 <먼저> 끊는다. 거절만 하면 전송은 끝까지 돌아 대역을 계속 먹는다.
              if (fetchId && rawAbort) {
                try {
                  rawAbort(fetchId);
                } catch (e) {
                  // 이미 끝난 요청 — 취소는 무해한 no-op 이다.
                }
              }
              cleanup();
              reject(signal.reason);
            };
            signal.addEventListener('abort', onAbort, { once: true });
            p.then(v => {
              if (settled) return;
              cleanup();
              resolve(v);
            }, e => {
              // 취소 뒤 뒤늦게 오는 네이티브 AbortError 는 여기서 삼킨다(미처리 거절 방지).
              if (settled) return;
              cleanup();
              reject(e);
            });
          });
        };
        def(wrapped, '__sc_wrapped', true);
        def(g, 'fetch', wrapped);
      }
    })(globalThis);

    ''';

  JS_CONSOLE =
    '''
    (function (g) {
      'use strict';

      // console.* 를 util.format/inspect 로 서식화한 뒤 <b>원래 console 함수</b>(네이티브 또는 델파이
      // InstallConsole)에 문자열 하나로 넘긴다 — 출력 경로(QJS_SetConsoleCallback·GOnConsoleLog)는
      // 그대로 두고 서식만 바꾼다.
      const c = g.console;
      const util = g.util;
      if (!c || !util || typeof util.format !== 'function' || c.__sc_formatted) return;

      const pick = (name, fallback) => {
        const f = c[name];
        return typeof f === 'function' ? f : fallback;
      };
      const baseLog = pick('log', function () {});
      const sink = {
        log: baseLog,
        info: pick('info', baseLog),
        debug: pick('debug', baseLog),
        warn: pick('warn', baseLog),
        error: pick('error', pick('warn', baseLog)),
        clear: pick('clear', null)
      };

      let indent = '';
      const write = (level, text) => {
        const s = indent ? indent + String(text).split('\n').join('\n' + indent) : String(text);
        sink[level].call(c, s);
      };
      const fmt = args => util.format(...args);
      const def = (name, fn) => Object.defineProperty(c, name, { value: fn, writable: true, configurable: true, enumerable: true });

      def('log', function log(...args) { write('log', fmt(args)); });
      def('info', function info(...args) { write('info', fmt(args)); });
      def('debug', function debug(...args) { write('debug', fmt(args)); });
      def('warn', function warn(...args) { write('warn', fmt(args)); });
      def('error', function error(...args) { write('error', fmt(args)); });
      def('dirxml', function dirxml(...args) { write('log', fmt(args)); });
      def('dir', function dir(obj, options) { write('log', util.inspect(obj, Object.assign({ customInspect: false }, options || {}))); });
      def('trace', function trace(...args) {
        const stack = (new Error().stack || '').split('\n').slice(1).filter(l => l.trim() !== '').join('\n');
        write('error', 'Trace' + (args.length ? ': ' + fmt(args) : '') + (stack ? '\n' + stack : ''));
      });
      def('assert', function assert(cond, ...args) {
        if (cond) return;
        if (args.length === 0) write('error', 'Assertion failed');
        else if (typeof args[0] === 'string') write('error', 'Assertion failed: ' + fmt(args));
        else write('error', 'Assertion failed ' + fmt(args));
      });
      def('clear', function clear() {
        indent = '';
        if (sink.clear) sink.clear.call(c);
      });

      def('group', function group(...args) {
        if (args.length) write('log', fmt(args));
        indent += '  ';
      });
      def('groupCollapsed', c.group);
      def('groupEnd', function groupEnd() { indent = indent.slice(0, -2); });

      const counts = new Map();
      def('count', function count(label) {
        const k = label === undefined ? 'default' : String(label);
        const n = (counts.get(k) || 0) + 1;
        counts.set(k, n);
        write('log', k + ': ' + n);
      });
      def('countReset', function countReset(label) {
        const k = label === undefined ? 'default' : String(label);
        if (!counts.has(k)) {
          write('warn', "Count for '" + k + "' does not exist");
          return;
        }
        counts.set(k, 0);
      });

      const now = () => (g.performance && typeof g.performance.now === 'function') ? g.performance.now() : Date.now();
      const timers = new Map();
      const elapsed = ms => ms >= 1000 ? (ms / 1000).toFixed(3) + 's' : ms.toFixed(3) + 'ms';
      def('time', function time(label) {
        const k = label === undefined ? 'default' : String(label);
        if (timers.has(k)) {
          write('warn', "Label '" + k + "' already exists for console.time()");
          return;
        }
        timers.set(k, now());
      });
      def('timeEnd', function timeEnd(label) {
        const k = label === undefined ? 'default' : String(label);
        if (!timers.has(k)) {
          write('warn', "No such label '" + k + "' for console.timeEnd()");
          return;
        }
        const t = now() - timers.get(k);
        timers.delete(k);
        write('log', k + ': ' + elapsed(t));
      });
      def('timeLog', function timeLog(label, ...data) {
        const k = label === undefined ? 'default' : String(label);
        if (!timers.has(k)) {
          write('warn', "No such label '" + k + "' for console.timeLog()");
          return;
        }
        const t = now() - timers.get(k);
        write('log', k + ': ' + elapsed(t) + (data.length ? ' ' + fmt(data) : ''));
      });

      // ---- console.table (텍스트 표) ----
      const cell = v => {
        if (typeof v === 'string') return util.inspect(v);
        if (v !== null && typeof v === 'object') return util.inspect(v, { depth: 0, breakLength: Infinity });
        return util.inspect(v);
      };
      const width = s => {
        let w = 0;
        for (const ch of s) {
          const cp = ch.codePointAt(0);
          // 한글·CJK·전각은 고정폭 글꼴에서 두 칸을 차지한다.
          w += (cp >= 0x1100 && cp <= 0x115F) || (cp >= 0x2E80 && cp <= 0xA4CF) || (cp >= 0xAC00 && cp <= 0xD7A3) ||
            (cp >= 0xF900 && cp <= 0xFAFF) || (cp >= 0xFE30 && cp <= 0xFE4F) || (cp >= 0xFF00 && cp <= 0xFF60) ||
            (cp >= 0xFFE0 && cp <= 0xFFE6) || (cp >= 0x20000 && cp <= 0x3FFFD) ? 2 : 1;
        }
        return w;
      };
      const renderTable = (head, rows) => {
        const widths = head.map((h, i) => Math.max(width(h), ...rows.map(r => width(r[i] || ''))) + 2);
        const line = (l, m, r) => l + widths.map(w => '─'.repeat(w)).join(m) + r;
        const row = cells => '│' + cells.map((s, i) => {
          const v = s || '';
          const pad = widths[i] - width(v);
          const left = Math.floor(pad / 2);
          return ' '.repeat(left) + v + ' '.repeat(pad - left);
        }).join('│') + '│';
        return [line('┌', '┬', '┐'), row(head), line('├', '┼', '┤'),
          ...rows.map(row), line('└', '┴', '┘')].join('\n');
      };
      def('table', function table(data, properties) {
        if (data === null || typeof data !== 'object') {
          write('log', fmt([data]));
          return;
        }
        const keys = [];
        const addKey = k => {
          if (!keys.includes(k)) keys.push(k);
        };
        let hasValues = false;
        let indexHeader = '(index)';
        let pairs;
        if (data instanceof Map) {
          indexHeader = '(iteration index)';
          pairs = Array.from(data, (kv, i) => [String(i), kv]);
          const rows = pairs.map(p => [p[0], cell(p[1][0]), cell(p[1][1])]);
          write('log', renderTable([indexHeader, 'Key', 'Values'], rows));
          return;
        }
        if (data instanceof Set) {
          indexHeader = '(iteration index)';
          pairs = Array.from(data, (v, i) => [String(i), v]);
        } else {
          pairs = Object.keys(data).map(k => [k, data[k]]);
        }
        for (const [, v] of pairs) {
          if (v !== null && typeof v === 'object' && !(v instanceof Date)) {
            for (const k of Object.keys(v)) {
              if (!properties || properties.includes(k)) addKey(k);
            }
          } else {
            hasValues = true;
          }
        }
        if (properties) {
          keys.length = 0;
          properties.forEach(addKey);
        }
        const head = [indexHeader].concat(keys);
        if (hasValues) head.push('Values');
        const rows = pairs.map(([idx, v]) => {
          const r = [idx];
          const isObj = v !== null && typeof v === 'object' && !(v instanceof Date);
          for (const k of keys) r.push(isObj && Object.prototype.hasOwnProperty.call(v, k) ? cell(v[k]) : '');
          if (hasValues) r.push(isObj ? '' : cell(v));
          return r;
        });
        write('log', renderTable(head, rows));
      });

      Object.defineProperty(c, '__sc_formatted', { value: true, configurable: true });
    })(globalThis);

    ''';
{$ENDREGION}

function EvalPolyfillChunk(ACtx: PJSContext; const AName, AScript: string): Boolean;
begin
  var LUtf8 := UTF8String(AScript);
  var LName := UTF8String('<sc-polyfill:' + AName + '>');
  var LRaw := JS_Eval(ACtx, PAnsiChar(LUtf8), NativeUInt(Length(LUtf8)), PAnsiChar(LName), JS_EVAL_TYPE_GLOBAL);
  try
    Result := not JS_IsException_(LRaw);
    if Result then
      Exit;

    var LMessage := '';
    var LExc := JS_GetException(ACtx);
    try
      var LStr := JS_ToCString(ACtx, LExc);
      if LStr <> nil then
      begin
        try
          LMessage := string(UTF8String(LStr));
        finally
          JS_FreeCString(ACtx, LStr);
        end;
      end;
    finally
      JS_FreeValue(ACtx, LExc);
    end;

    LMessage := Format('폴리필 설치 실패: %s — %s', [AName, LMessage]);
    ODS('[Polyfills] %s', [LMessage]);
    TLog.Instance.Error(LMessage, 'Script');
  finally
    JS_FreeValue(ACtx, LRaw);
  end;
end;

procedure InstallConsoleFormatting(ACtx: PJSContext);
begin
  EvalPolyfillChunk(ACtx, 'console', JS_CONSOLE);
end;

/// <summary>
///   navigator/userAgent 가 필요로 하는 호스트 정보를 전역에 잠깐 심는다.
///   core 뭉치가 읽고 나서 스스로 지우므로 전역에 남지 않는다.
/// </summary>
procedure InstallHostInfo(ACtx: PJSContext);
var
  LInfo: TSystemInfo;
  LLocale: array[0..LOCALE_NAME_MAX_LENGTH] of WideChar;
begin
  var LLanguage := 'ko-KR';
  if GetUserDefaultLocaleName(LLocale, Length(LLocale)) > 0 then
  begin
    var LName := string(PWideChar(@LLocale[0]));
    if LName <> '' then
      LLanguage := LName;
  end;

  GetSystemInfo(LInfo);
  var LCpuCount := Integer(LInfo.dwNumberOfProcessors);
  if LCpuCount < 1 then
    LCpuCount := 1;

  var LScript := Format('globalThis.__scHostInfo = {language: %s, cpuCount: %d, engine: %s, arch: %s};',
    [QuotedStr(LLanguage), LCpuCount, QuotedStr('1.0'), QuotedStr('x64')]);
  EvalPolyfillChunk(ACtx, 'hostinfo', LScript);
end;

procedure InstallPolyfills(ACtx: PJSContext);
begin
  InstallHostInfo(ACtx);
  EvalPolyfillChunk(ACtx, 'core', JS_CORE);
  EvalPolyfillChunk(ACtx, 'events', JS_EVENTS);
  EvalPolyfillChunk(ACtx, 'url', JS_URL);
  EvalPolyfillChunk(ACtx, 'fetch', JS_FETCH);
  InstallConsoleFormatting(ACtx);
end;

end.
