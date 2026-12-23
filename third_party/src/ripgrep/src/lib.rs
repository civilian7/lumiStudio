//! lumiripgrep — 여러 파일에서 한꺼번에 찾는다(ripgrep 엔진). SC 의 lumi_ripgrep 에서 가져왔다(내보내는 이름 lumi_ripgrep_* 은 그대로).
//!
//! 주의: <b>파일 이름 조건(globs)은 걸러내기다</b> — ripgrep 의 override 로 넘기면 그것이 .gitignore 를 <b>이겨서</b>
//!   `*.pas` 로 찾을 때 무시한 폴더(out 같은)의 .pas 까지 나왔다. 순회는 무시 규칙대로 하고, 남은 파일의 이름만 맞춘다.
//!
//! 주의: <b>rg.exe 를 함께 배포해 프로세스로 모는 길을 버렸다</b>(사용자와 상의 2026-09-12).
//! 「파일에서 찾기」는 결과를 <b>찾는 대로</b> 목록에 채워야 하고, 그 모양은 콜백이 있는
//! DLL 쪽이 훨씬 깔끔하다. 덤으로 배포물이 하나 줄고(exe 를 빠뜨릴 일이 없다) 검색마다
//! 프로세스를 띄우지 않는다.
//!
//! 주의: <b>ripgrep 그 자체가 아니라 그것을 이루는 크레이트</b>를 쓴다 — `grep-searcher`(훑기)
//! `grep-regex`(맞추기) `ignore`(폴더 순회 + `.gitignore`). rg 의 속도는 이 셋에서 나온다.
//!
//! ## 이 DLL 이 지키는 계약 넷
//!
//! 주의: ① <b>콜백은 <u>한 번에 하나</u>만 불린다.</b> 안에서는 여러 스레드가 동시에 훑지만
//!    결과는 락으로 직렬화해 내보낸다. 그러지 않으면 부르는 쪽(델파이)이 제 목록에 락을
//!    걸어야 하고, 그것을 잊으면 <b>목록이 조용히 망가진다</b> — 그 결함은 재현이 어렵다.
//!
//! 주의: ② <b>콜백이 받는 문자열은 그 호출 동안만 산다.</b> 돌아가는 즉시 해제되므로
//!    부르는 쪽이 <b>반드시 복사</b>해야 한다. 결과마다 문자열을 넘겨주고 나중에 해제받는
//!    방식은 수천 건에서 해제를 한 번만 빠뜨려도 새는데, 그 누수는 찾기 어렵다.
//!
//! 주의: ③ <b>패닉이 경계를 넘지 않는다.</b> 러스트 패닉이 C ABI 를 넘어가면 정의되지 않은
//!    동작이다(대개 그 자리에서 프로세스가 죽는다). 모든 진입점을 `catch_unwind` 로 감싼다.
//!
//! 주의: ④ <b>옵션 구조체는 `struct_size` 로 「어디까지 왔는지」를 본다.</b> 옛 exe 가 짧은
//!    구조체를 넘길 수 있고, 그 뒤를 읽으면 남의 스택을 읽는 것이다(sc_webview 의
//!    `WebViewPrintSettings` 와 같은 관례).

use std::ffi::{c_char, c_void, CStr, CString};
use std::panic::{catch_unwind, AssertUnwindSafe};
use std::path::Path;
use std::sync::atomic::{AtomicBool, AtomicI32, AtomicI64, Ordering};
use std::sync::Mutex;

use grep_matcher::Matcher;
use grep_regex::{RegexMatcher, RegexMatcherBuilder};
use grep_searcher::{BinaryDetection, Searcher, SearcherBuilder, Sink, SinkMatch};
use globset::{GlobSet, GlobSetBuilder};
use ignore::{WalkBuilder, WalkState};

const VERSION: &str = concat!("lumi_ripgrep 0.1.0 (rg engine)\0");

/// 한 건의 결과. <b>콜백이 도는 동안만</b> 유효하다(계약 ②).
#[repr(C)]
pub struct ScRgHit {
    /// 파일의 전체 경로 — UTF-8.
    pub path: *const c_char,
    /// 1부터 세는 줄 번호.
    pub line_number: u64,
    /// 그 줄의 내용 — UTF-8, 줄바꿈은 떼어 낸다.
    pub line: *const c_char,
    /// 줄 안에서 맞은 자리 — <b>바이트</b> 오프셋이다(글자 수가 아니다).
    ///
    /// 주의: 한글은 UTF-8 에서 <b>세 바이트</b>다. 델파이가 이 값을 UTF-16 문자열의
    /// 인덱스로 그대로 쓰면 <b>엉뚱한 자리가 강조된다</b> — 래퍼가 변환해야 한다.
    pub match_start: u32,
    pub match_end: u32,
}

/// 결과 하나를 받는다. <b>0 을 돌려주면 검색을 멈춘다</b>(사용자가 취소한 경우).
pub type ScRgHitCallback = extern "C" fn(hit: *const ScRgHit, user_data: *mut c_void) -> i32;

/// 검색 옵션. 0 은 대체로 「끄기」이고, 그것이 무난한 기본값이 되도록 뜻을 정했다.
#[repr(C)]
pub struct ScRgOptions {
    /// `std::mem::size_of::<ScRgOptions>()` — 계약 ④.
    pub struct_size: i32,
    /// 훑기 시작할 폴더 — UTF-8.
    pub root: *const c_char,
    /// 찾을 말 — UTF-8.
    pub pattern: *const c_char,
    /// 대소문자를 가리는가.
    pub case_sensitive: i32,
    /// 낱말 단위로만 맞추는가.
    pub whole_word: i32,
    /// 정규식인가. 0 이면 <b>있는 그대로</b> 찾는다(특수문자를 글자로 본다).
    pub regex: i32,
    /// 파일 이름 걸러내기 — `*.md;*.txt` 처럼 <b>세미콜론</b>으로 나눈다. 비면 전부.
    pub globs: *const c_char,
    /// 이 개수를 채우면 멈춘다. 0 이하면 제한 없음.
    pub max_results: i32,
    /// 이 크기를 넘는 파일은 건너뛴다(바이트). 0 이하면 제한 없음.
    pub max_filesize: i64,
    /// 바로 가기(심볼릭 링크)를 따라가는가. 주의: 켜면 <b>고리에 빠질 수</b> 있다.
    pub follow_links: i32,
    /// 숨김 파일·폴더도 뒤지는가.
    pub hidden: i32,
    /// `.gitignore`·`.ignore` 를 <b>무시</b>하는가(1 이면 무시하고 전부 뒤진다).
    pub no_ignore: i32,
    /// 여러 줄에 걸쳐 맞추는가. 주의: `.` 이 줄바꿈까지 먹으므로 느려진다.
    pub multiline: i32,
    /// 동시에 훑을 스레드 수. 0 이면 CPU 수만큼.
    pub threads: i32,
    /// 폴더를 몇 겹까지 내려갈까. `0` 이하면 제한 없음, `1` 이면 <b>시작 폴더 바로 아래</b>만.
    ///
    /// 주의: <b>이 칸은 `threads` 뒤에 붙었다</b>(2026-09-21) — 옛 호출자는 여기까지 넘기지
    ///   않으므로 `struct_size` 로 <b>있는지 확인한 뒤에만</b> 읽는다(계약 ④). 그래서 옛
    ///   exe 는 고치지 않아도 그대로 돈다.
    pub max_depth: i32,
    /// 취소 표지 — 부르는 쪽이 가진 i32 를 가리킨다. <b>0 이 아니게 되면 멈춘다.</b> 널이면 없다.
    ///
    /// 주의: <b>결과 콜백만으로는 멈출 수 없었다</b>(2026-09-23) — 콜백은 <b>맞은 줄이 나올 때만</b> 불리므로
    ///   거의 안 맞는 검색은 트리를 다 훑을 때까지 취소를 볼 기회가 없었다(C:\ 면 몇 분).
    ///   이 표지는 <b>파일 하나를 볼 때마다</b> 읽는다.
    /// 주의: 부르는 쪽은 그 정수를 검색이 끝날 때까지 살려 두어야 한다(보통 검색 한 판의 객체 안에 둔다).
    /// 주의: max_depth 와 같이 맨 뒤에 붙었다 — struct_size 로 있을 때만 읽는다(계약 ④).
    pub cancel_flag: *const i32,
    /// BOM 이 없고 UTF-8 로 풀리지 않는 파일을 읽을 코드 페이지(949·932·1252 …). <b>0 이면 시스템 ANSI 코드 페이지</b>.
    ///
    /// 주의: <b>오래된 델파이 소스는 BOM 없는 ANSI(한국어 Windows 면 CP949)가 많다.</b> 이것이 없으면 그런 파일의
    ///   한글 줄이 UTF-8 로 풀리지 않아 <b>조용히 빠졌다</b>. 파일마다 UTF-8 로 맞는지 먼저 보고, 아니면 이 코드 페이지로
    ///   풀어 찾는다 — 결과의 줄과 자리는 풀린 UTF-8 기준이다.
    /// 주의: cancel_flag 뒤에 붙었다 — struct_size 로 있을 때만 읽는다(계약 ④). 없으면 옛 동작(UTF-8 만)이다.
    pub ansi_codepage: i32,
}

#[link(name = "kernel32")]
extern "system" {
    fn GetACP() -> u32;
}

/// 코드 페이지 → encoding_rs 이름. 모르는 것은 windows-1252.
fn encoding_label(codepage: u32) -> &'static str {
    match codepage {
        949 => "euc-kr",
        932 => "shift_jis",
        936 => "gbk",
        950 => "big5",
        874 => "windows-874",
        1250 => "windows-1250",
        1251 => "windows-1251",
        1253 => "windows-1253",
        1254 => "windows-1254",
        1255 => "windows-1255",
        1256 => "windows-1256",
        1257 => "windows-1257",
        1258 => "windows-1258",
        _ => "windows-1252",
    }
}

/// UTF-8·UTF-16 BOM 이 있는가 — 있으면 searcher 가 알아서 푼다.
fn has_bom(head: &[u8]) -> bool {
    head.starts_with(&[0xEF, 0xBB, 0xBF]) || head.starts_with(&[0xFF, 0xFE]) || head.starts_with(&[0xFE, 0xFF])
}

thread_local! {
    static LAST_ERROR: std::cell::RefCell<Option<CString>> = const { std::cell::RefCell::new(None) };
}

fn set_error(msg: impl Into<String>) {
    let text = msg.into();

    LAST_ERROR.with(|slot| {
        *slot.borrow_mut() = CString::new(text).ok();
    });
}

fn clear_error() {
    LAST_ERROR.with(|slot| {
        *slot.borrow_mut() = None;
    });
}

/// C 문자열을 러스트 문자열로. 널이거나 UTF-8 이 아니면 `None`.
unsafe fn to_str<'a>(p: *const c_char) -> Option<&'a str> {
    if p.is_null() {
        return None;
    }

    CStr::from_ptr(p).to_str().ok()
}

/// 이 필드까지 구조체가 왔는가 — 계약 ④.
fn has_field(size: i32, offset_end: usize) -> bool {
    size >= offset_end as i32
}

/// 검색 한 번이 들고 다니는 것 — 여러 스레드가 나눠 쓴다.
struct Shared {
    /// 주의: <b>콜백을 직렬화하는 자물쇠</b>(계약 ①). 이 락 안에서만 콜백을 부른다.
    sink_lock: Mutex<()>,
    callback: ScRgHitCallback,
    user_data: usize,
    /// 지금까지 찾은 수 — 상한 판정과 반환값에 함께 쓴다.
    found: AtomicI64,
    max_results: i64,
    /// 멈춰야 하는가(취소 또는 상한 도달).
    stop: AtomicBool,
    /// 부르는 쪽의 취소 표지(ScRgOptions::cancel_flag) — 없으면 0.
    cancel_flag: usize,
}

// 주의: `user_data` 를 `usize` 로 들고 다니는 까닭: 날 포인터(`*mut c_void`)는 `Send` 가
//   아니라 스레드 사이로 옮길 수 없다. 우리는 그 값을 <b>들여다보지 않고</b> 콜백에
//   그대로 돌려주기만 하므로, 정수로 지니는 것이 안전하고 뜻도 분명하다.
unsafe impl Send for Shared {}
unsafe impl Sync for Shared {}

impl Shared {
    /// 멈춰야 하는가 — 상한·콜백의 거절, 또는 <b>부르는 쪽의 취소 표지</b>.
    fn should_stop(&self) -> bool {
        if self.stop.load(Ordering::Relaxed) {
            return true;
        }

        if self.cancel_flag != 0 {
            // 주의: 부르는 쪽이 다른 스레드에서 쓰는 정수다 — 원자적으로 읽는다(i32 는 정렬돼 있다).
            let flag = unsafe { &*(self.cancel_flag as *const AtomicI32) };

            if flag.load(Ordering::Relaxed) != 0 {
                self.stop.store(true, Ordering::Relaxed);

                return true;
            }
        }

        false
    }

    /// 결과 한 건을 내보낸다. 계속해도 되면 `true`.
    fn emit(&self, path: &str, line_number: u64, line: &str, start: u32, end: u32) -> bool {
        if self.should_stop() {
            return false;
        }

        // 주의: 널이 섞인 글자는 C 문자열로 만들 수 없다 — 그 줄만 조용히 건너뛴다.
        //   (이진 파일은 아래 BinaryDetection 이 이미 걸러 내므로 드문 경우다.)
        let (Ok(c_path), Ok(c_line)) = (CString::new(path), CString::new(line)) else {
            return true;
        };

        let hit = ScRgHit {
            path: c_path.as_ptr(),
            line_number,
            line: c_line.as_ptr(),
            match_start: start,
            match_end: end,
        };

        // 주의: <b>락은 콜백을 감싼다</b> — 부르는 쪽은 제 목록에 락을 걸 필요가 없다(계약 ①).
        let _guard = self.sink_lock.lock().unwrap_or_else(|e| e.into_inner());

        let keep = (self.callback)(&hit, self.user_data as *mut c_void) != 0;

        if !keep {
            self.stop.store(true, Ordering::Relaxed);

            return false;
        }

        let n = self.found.fetch_add(1, Ordering::Relaxed) + 1;

        if self.max_results > 0 && n >= self.max_results {
            self.stop.store(true, Ordering::Relaxed);

            return false;
        }

        true
    }
}

/// `grep-searcher` 가 결과를 흘려보내는 자리.
struct HitSink<'a> {
    shared: &'a Shared,
    path: &'a str,
    matcher: &'a RegexMatcher,
}

impl<'a> Sink for HitSink<'a> {
    type Error = std::io::Error;

    fn matched(&mut self, _searcher: &Searcher, mat: &SinkMatch<'_>) -> Result<bool, Self::Error> {
        // 주의: 줄 내용이 UTF-8 이 아니면 건너뛴다 — 여기까지 온 것은 이진 파일이 아니라는
        //   뜻이지만, CP949 같은 옛 인코딩은 여전히 올 수 있다(아래 「한계」 참조).
        let Ok(text) = std::str::from_utf8(mat.bytes()) else {
            return Ok(true);
        };

        let line = text.trim_end_matches(['\r', '\n']);

        // 맞은 자리를 줄 안에서 다시 찾는다 — 없으면 줄 머리로 둔다(강조만 못 할 뿐이다).
        let (start, end) = match self.matcher.find_at(line.as_bytes(), 0) {
            Ok(Some(m)) => (m.start() as u32, m.end() as u32),
            _ => (0, 0),
        };

        let number = mat.line_number().unwrap_or(0);

        Ok(self.shared.emit(self.path, number, line, start, end))
    }
}

/// 이 DLL 의 판번호 — 정적 문자열이라 해제하지 않는다.
///
/// # Safety
/// 돌려준 포인터는 프로세스가 사는 동안 유효하다.
#[no_mangle]
pub extern "C" fn lumi_ripgrep_version() -> *const c_char {
    VERSION.as_ptr() as *const c_char
}

/// 마지막 오류 글귀 — 없으면 널. <b>스레드마다 따로</b>이고 다음 호출에서 덮인다.
///
/// # Safety
/// 돌려준 포인터는 <b>같은 스레드에서 다음 호출을 하기 전까지만</b> 유효하다.
#[no_mangle]
pub extern "C" fn lumi_ripgrep_last_error() -> *const c_char {
    LAST_ERROR.with(|slot| match slot.borrow().as_ref() {
        Some(s) => s.as_ptr(),
        None => std::ptr::null(),
    })
}

/// 여러 파일에서 찾는다. <b>다 끝날 때까지 돌아오지 않는다.</b>
///
/// # Safety
/// `options` 는 유효한 [`ScRgOptions`] 를 가리켜야 하고, 그 안의 문자열은 이 호출이
/// 끝날 때까지 살아 있어야 한다.
///
/// # 돌려주는 값
/// 0 이상이면 <b>찾은 건수</b>, 음수면 오류다:
/// * `-1` 인자가 잘못됐다(널·UTF-8 아님·구조체가 너무 짧다)
/// * `-2` 찾을 말이 정규식으로 말이 안 된다
/// * `-3` 시작 폴더를 열 수 없다
/// * `-4` 안에서 패닉이 났다(계약 ③ — 프로세스는 살아 있다)
///
/// # 한계
/// 주의: <b>UTF-8 파일만 제대로 읽는다.</b> CP949(옛 한글 문서)는 그 줄이 UTF-8 로 풀리지
/// 않아 <b>조용히 건너뛴다</b>. 마크다운은 거의 UTF-8 이라 지금은 문제되지 않지만,
/// 옛 문서를 찾아야 하면 `encoding_rs_io` 를 얹어야 한다.
#[no_mangle]
pub unsafe extern "C" fn lumi_ripgrep_search(
    options: *const ScRgOptions,
    callback: ScRgHitCallback,
    user_data: *mut c_void,
) -> i64 {
    clear_error();

    let result = catch_unwind(AssertUnwindSafe(|| search_impl(options, callback, user_data)));

    match result {
        Ok(n) => n,
        Err(_) => {
            // 주의: 패닉을 여기서 삼킨다 — 넘어가면 정의되지 않은 동작이다(계약 ③).
            set_error("lumi_ripgrep: 내부 오류(패닉)");

            -4
        }
    }
}

unsafe fn search_impl(
    options: *const ScRgOptions,
    callback: ScRgHitCallback,
    user_data: *mut c_void,
) -> i64 {
    if options.is_null() {
        set_error("옵션이 널이다");

        return -1;
    }

    let opt = &*options;

    // 계약 ④ — 마지막 필드까지 왔는지 본다.
    if !has_field(
        opt.struct_size,
        std::mem::offset_of!(ScRgOptions, threads) + std::mem::size_of::<i32>(),
    ) {
        set_error("옵션 구조체가 너무 짧다 — struct_size 를 확인하라");

        return -1;
    }

    let (Some(root), Some(pattern)) = (to_str(opt.root), to_str(opt.pattern)) else {
        set_error("시작 폴더나 찾을 말이 널이거나 UTF-8 이 아니다");

        return -1;
    };

    if pattern.is_empty() {
        set_error("찾을 말이 비어 있다");

        return -1;
    }

    if !Path::new(root).exists() {
        set_error(format!("시작 폴더가 없다: {root}"));

        return -3;
    }

    // 주의: 정규식이 아니면 <b>있는 그대로</b> 찾는다 — `C++` 이나 `a.b` 를 친 사람은 그것을
    //   글자로 여긴다. 이스케이프해서 넘기면 엔진은 그대로 쓰면서 뜻만 맞는다.
    let expr = if opt.regex != 0 {
        pattern.to_string()
    } else {
        regex::escape(pattern)
    };

    let matcher = match RegexMatcherBuilder::new()
        .case_insensitive(opt.case_sensitive == 0)
        .word(opt.whole_word != 0)
        .multi_line(opt.multiline != 0)
        .dot_matches_new_line(opt.multiline != 0)
        .build(&expr)
    {
        Ok(m) => m,
        Err(e) => {
            set_error(format!("찾을 말을 해석하지 못했다: {e}"));

            return -2;
        }
    };

    let shared = Shared {
        sink_lock: Mutex::new(()),
        callback,
        user_data: user_data as usize,
        found: AtomicI64::new(0),
        max_results: opt.max_results as i64,
        stop: AtomicBool::new(false),
        // 계약 ④ — 그 칸까지 왔을 때만 읽는다.
        cancel_flag: if has_field(
            opt.struct_size,
            std::mem::offset_of!(ScRgOptions, cancel_flag) + std::mem::size_of::<*const i32>(),
        ) {
            opt.cancel_flag as usize
        } else {
            0
        },
    };

    let mut walk = WalkBuilder::new(root);

    walk.hidden(opt.hidden == 0)
        .git_ignore(opt.no_ignore == 0)
        .git_global(opt.no_ignore == 0)
        .git_exclude(opt.no_ignore == 0)
        .ignore(opt.no_ignore == 0)
        .parents(opt.no_ignore == 0)
        .follow_links(opt.follow_links != 0);

    if opt.max_filesize > 0 {
        walk.max_filesize(Some(opt.max_filesize as u64));
    }

    if opt.threads > 0 {
        walk.threads(opt.threads as usize);
    }

    // 주의: <b>깊이는 「그 칸까지 왔을 때」만 읽는다</b> — 계약 ④. `threads` 까지만 넘기는 옛
    //   호출자의 구조체 뒤를 읽으면 남의 스택을 읽는 것이다.
    if has_field(
        opt.struct_size,
        std::mem::offset_of!(ScRgOptions, max_depth) + std::mem::size_of::<i32>(),
    ) && opt.max_depth > 0
    {
        walk.max_depth(Some(opt.max_depth as usize));
    }

    // 파일 이름 걸러내기 — `*.md;*.txt`. 주의: override 가 아니다(머리말) — 무시 규칙이 먼저 거른 파일의 <b>이름</b>에만 맞춘다.
    //   `/` 가 없는 조건(대개 그렇다)은 이름에, 있는 조건은 시작 폴더에서의 상대 경로에 맞춘다. 대소문자는 가리지 않는다(Windows).
    let mut name_globs: Option<GlobSet> = None;
    let mut path_globs: Option<GlobSet> = None;

    if let Some(globs) = to_str(opt.globs) {
        if !globs.trim().is_empty() {
            let mut names = GlobSetBuilder::new();
            let mut paths = GlobSetBuilder::new();
            let (mut any_name, mut any_path) = (false, false);

            for one in globs.split(';') {
                let g = one.trim();

                if g.is_empty() {
                    continue;
                }

                let glob = match globset::GlobBuilder::new(g).case_insensitive(true).literal_separator(true).build() {
                    Ok(glob) => glob,
                    Err(e) => {
                        set_error(format!("파일 이름 조건이 잘못됐다 «{g}»: {e}"));

                        return -1;
                    }
                };

                if g.contains('/') || g.contains('\\') {
                    paths.add(glob);
                    any_path = true;
                } else {
                    names.add(glob);
                    any_name = true;
                }
            }

            match (names.build(), paths.build()) {
                (Ok(n), Ok(p)) => {
                    name_globs = if any_name { Some(n) } else { None };
                    path_globs = if any_path { Some(p) } else { None };
                }
                (Err(e), _) | (_, Err(e)) => {
                    set_error(format!("파일 이름 조건을 세우지 못했다: {e}"));

                    return -1;
                }
            }
        }
    }
    let filtering = name_globs.is_some() || path_globs.is_some();
    let root_path = Path::new(root).to_path_buf();

    // 계약 ④ — 그 칸까지 왔을 때만. 없으면 ANSI 를 풀지 않는다(옛 동작).
    let ansi_label = if has_field(
        opt.struct_size,
        std::mem::offset_of!(ScRgOptions, ansi_codepage) + std::mem::size_of::<i32>(),
    ) {
        let cp = if opt.ansi_codepage > 0 { opt.ansi_codepage as u32 } else { GetACP() };
        Some(encoding_label(cp))
    } else {
        None
    };
    let ansi_proto = ansi_label.and_then(|label| grep_searcher::Encoding::new(label).ok()).map(|enc| {
        SearcherBuilder::new()
            .binary_detection(BinaryDetection::quit(b'\x00'))
            .line_number(true)
            .multi_line(opt.multiline != 0)
            .encoding(Some(enc))
            .build()
    });
    let searcher_proto = SearcherBuilder::new()
        // 주의: <b>이진 파일에서 멈춘다.</b> 이것이 없으면 exe·png 안의 우연한 바이트열이
        //   결과로 올라오고, 그 「줄」은 수 MB 짜리일 수도 있다.
        .binary_detection(BinaryDetection::quit(b'\x00'))
        .line_number(true)
        .multi_line(opt.multiline != 0)
        .build();

    walk.build_parallel().run(|| {
        let shared = &shared;
        let matcher = &matcher;
        let name_globs = &name_globs;
        let path_globs = &path_globs;
        let root_path = &root_path;
        let mut searcher = searcher_proto.clone();
        let mut ansi_searcher = ansi_proto.clone();

        Box::new(move |entry| {
            if shared.should_stop() {
                return WalkState::Quit;
            }

            let Ok(entry) = entry else {
                // 주의: 못 읽는 파일은 <b>조용히 지나간다</b> — 권한 없는 폴더 하나 때문에
                //   검색 전체가 멈추면 쓸 수 없다.
                return WalkState::Continue;
            };

            if !entry.file_type().is_some_and(|t| t.is_file()) {
                return WalkState::Continue;
            }

            let path = entry.path();
            let Some(path_str) = path.to_str() else {
                return WalkState::Continue;
            };

            // 이름 조건 — 하나라도 맞으면 찾는다
            if filtering {
                let by_name = name_globs.as_ref().is_some_and(|set| path.file_name().is_some_and(|name| set.is_match(name)));
                let by_path = !by_name
                    && path_globs.as_ref().is_some_and(|set| path.strip_prefix(root_path).is_ok_and(|rel| set.is_match(rel)));

                if !by_name && !by_path {
                    return WalkState::Continue;
                }
            }

            let mut sink = HitSink {
                shared,
                path: path_str,
                matcher,
            };

            match ansi_searcher.as_mut() {
                None => {
                    let _ = searcher.search_path(matcher, path, &mut sink);
                }
                Some(ansi) => {
                    // 주의: 앞 8KB 에 NUL 이 있으면 이진 파일이다 — 통째로 읽기 전에 거른다(수백 MB exe 를 읽지 않게).
                    //   UTF-16 은 BOM 이 있고 NUL 투성이라 BOM 을 먼저 본다.
                    let Ok(bytes) = std::fs::read(path) else {
                        return WalkState::Continue;
                    };
                    let head = &bytes[..bytes.len().min(8192)];
                    if !has_bom(head) && head.contains(&0) {
                        return WalkState::Continue;
                    }
                    if has_bom(head) || std::str::from_utf8(&bytes).is_ok() {
                        let _ = searcher.search_slice(matcher, &bytes, &mut sink);
                    } else {
                        let _ = ansi.search_slice(matcher, &bytes, &mut sink);
                    }
                }
            }

            if shared.should_stop() {
                WalkState::Quit
            } else {
                WalkState::Continue
            }
        })
    });

    shared.found.load(Ordering::Relaxed)
}
