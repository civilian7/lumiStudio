//! lumiaudio.dll: the microphone to Ogg Opus with its noise taken out (DeepFilterNet3), and such a file played.
//!
//! C ABI, polled: nothing calls back into the host, so no host code ever runs on a thread of this DLL. A form asks for
//! the state on a timer. Every function may be called from any thread; panics do not cross the boundary.
//!
//! Return values: 0 done, -1 bad arguments, 1 failed. After anything but 0, `lumi_audio_last_error` has the reason
//! (UTF-8, this thread's, valid until the thread's next call).

mod device;
mod player;
mod recorder;

use std::cell::RefCell;
use std::ffi::{c_char, CString};
use std::panic::{catch_unwind, AssertUnwindSafe};
use std::ptr::null_mut;
use std::slice;

use genogram_audio as sound;
pub use player::Player;
pub use recorder::Recorder;

pub const OK: i32 = 0;
pub const FAILED: i32 = 1;
pub const BAD_ARGS: i32 = -1;

/// Bytes the DLL gives: hand them back to `lumi_audio_free`.
#[repr(C)]
pub struct LumiAudioBytes {
    pub data: *mut u8,
    pub len: usize,
}

#[repr(C)]
#[derive(Clone, Copy, Default)]
pub struct LumiAudioState {
    /// Recorder: the sound taken so far. Player: the position. Milliseconds.
    pub position_ms: u64,
    /// Player: the whole length. Recorder: the same as the position.
    pub length_ms: u64,
    /// The loudest sample (0..1) since the last call.
    pub peak: f32,
    /// 0 running, 1 paused, 2 stopped by an error (the text: `lumi_audio_last_error`), 3 the player is at the end.
    pub status: i32,
    /// Recorder: 1 when the machine is too slow and the noise is no longer taken out.
    pub resting: i32,
}

thread_local! {
    static ERROR: RefCell<CString> = RefCell::new(CString::default());
}

pub(crate) fn set_error(text: &str) {
    ERROR.with(|e| *e.borrow_mut() = CString::new(text.replace('\0', " ")).unwrap_or_default());
}

fn guard(work: impl FnOnce() -> Result<(), String>) -> i32 {
    match catch_unwind(AssertUnwindSafe(work)) {
        Ok(Ok(())) => OK,
        Ok(Err(e)) => {
            set_error(&e);
            FAILED
        }
        Err(_) => {
            set_error("internal error");
            FAILED
        }
    }
}

fn bad() -> i32 {
    set_error("bad arguments");
    BAD_ARGS
}

fn give<T>(items: Vec<T>) -> (*mut u8, usize) {
    let mut bytes = Vec::with_capacity(size_of_val(items.as_slice()));
    // SAFETY: plain numbers (u8, f32), read as bytes.
    bytes.extend_from_slice(unsafe { slice::from_raw_parts(items.as_ptr().cast::<u8>(), size_of_val(items.as_slice())) });
    let bytes = bytes.into_boxed_slice();
    let len = bytes.len();
    (Box::into_raw(bytes).cast(), len)
}

unsafe fn put<T>(out: *mut LumiAudioBytes, items: Vec<T>) {
    let (data, len) = give(items);
    out.write(LumiAudioBytes { data, len });
}

unsafe fn view<'a, T>(data: *const T, len: usize) -> Option<&'a [T]> {
    match (data.is_null(), len) {
        (_, 0) => Some(&[]),
        (true, _) => None,
        _ => Some(slice::from_raw_parts(data, len)),
    }
}

/// "lumiaudio 0.1.0". Static.
#[no_mangle]
pub extern "C" fn lumi_audio_version() -> *const c_char {
    concat!("lumiaudio ", env!("CARGO_PKG_VERSION"), "\0").as_ptr().cast()
}

#[no_mangle]
pub extern "C" fn lumi_audio_last_error() -> *const c_char {
    ERROR.with(|e| e.borrow().as_ptr())
}

/// # Safety
/// `bytes` is null or what a function of this DLL filled in. Freed twice does no harm: it is emptied.
#[no_mangle]
pub unsafe extern "C" fn lumi_audio_free(bytes: *mut LumiAudioBytes) {
    if let Some(b) = bytes.as_mut() {
        if !b.data.is_null() {
            drop(Box::from_raw(std::ptr::slice_from_raw_parts_mut(b.data, b.len)));
        }
        (b.data, b.len) = (null_mut(), 0);
    }
}

/// The devices as UTF-8 JSON: `[{"id":"...","name":"...","default":true}]`. `playback`: 0 microphones, 1 speakers.
///
/// # Safety
/// `out` points at a `LumiAudioBytes`.
#[no_mangle]
pub unsafe extern "C" fn lumi_audio_devices(playback: i32, out: *mut LumiAudioBytes) -> i32 {
    if out.is_null() {
        return bad();
    }
    guard(|| {
        let list: Vec<_> = device::list(playback != 0)?
            .into_iter()
            .map(|d| serde_json::json!({ "id": d.id, "name": d.name, "default": d.default }))
            .collect();
        put(out, serde_json::Value::Array(list).to_string().into_bytes());
        Ok(())
    })
}

/// Starts recording. `device`: an id from `lumi_audio_devices` (UTF-8), empty for the default microphone. `limit_db`: the
/// most the noise is lowered: 0 leaves the sound as it is, 18 is mild, 100 takes all of it.
///
/// # Safety
/// `device` has `device_len` bytes; `out` points at a handle.
#[no_mangle]
pub unsafe extern "C" fn lumi_audio_recorder_start(device: *const u8, device_len: usize, limit_db: f32, out: *mut *mut Recorder) -> i32 {
    let Some(Ok(id)) = view(device, device_len).map(std::str::from_utf8) else { return bad() };
    if out.is_null() || !limit_db.is_finite() || limit_db < 0.0 {
        return bad();
    }
    guard(|| {
        out.write(Box::into_raw(Box::new(Recorder::start(id, limit_db)?)));
        Ok(())
    })
}

/// # Safety
/// `recorder` is a live handle.
#[no_mangle]
pub unsafe extern "C" fn lumi_audio_recorder_pause(recorder: *const Recorder, paused: i32) -> i32 {
    let Some(r) = recorder.as_ref() else { return bad() };
    r.pause(paused != 0);
    OK
}

/// # Safety
/// `recorder` is a live handle; `out` points at a `LumiAudioState`.
#[no_mangle]
pub unsafe extern "C" fn lumi_audio_recorder_state(recorder: *const Recorder, out: *mut LumiAudioState) -> i32 {
    let Some(r) = recorder.as_ref() else { return bad() };
    if out.is_null() {
        return bad();
    }
    out.write(r.state());
    OK
}

/// The bytes made since the last call. Joined in order, they are the file: keep them somewhere and a crash loses about
/// half a second at most.
///
/// # Safety
/// `recorder` is a live handle; `out` points at a `LumiAudioBytes`.
#[no_mangle]
pub unsafe extern "C" fn lumi_audio_recorder_take(recorder: *const Recorder, out: *mut LumiAudioBytes) -> i32 {
    let Some(r) = recorder.as_ref() else { return bad() };
    if out.is_null() {
        return bad();
    }
    put(out, r.take());
    OK
}

/// Stops, and gives the last bytes. The handle is gone whatever is returned.
///
/// # Safety
/// `recorder` is a live handle, not used again; `out` points at a `LumiAudioBytes`.
#[no_mangle]
pub unsafe extern "C" fn lumi_audio_recorder_finish(recorder: *mut Recorder, out: *mut LumiAudioBytes) -> i32 {
    if recorder.is_null() || out.is_null() {
        return bad();
    }
    let r = Box::from_raw(recorder);
    guard(|| {
        put(out, r.finish()?);
        Ok(())
    })
}

/// Stops and throws away what was not taken.
///
/// # Safety
/// `recorder` is null or a live handle, not used again.
#[no_mangle]
pub unsafe extern "C" fn lumi_audio_recorder_free(recorder: *mut Recorder) {
    if !recorder.is_null() {
        let r = Box::from_raw(recorder);
        let _ = catch_unwind(AssertUnwindSafe(|| drop(r)));
    }
}

/// Opens an Ogg Opus file held in memory (copied), paused at its start. No sound device is touched before it plays.
///
/// # Safety
/// `data` has `len` bytes; `device` has `device_len` bytes (empty: the default speakers); `out` points at a handle.
#[no_mangle]
pub unsafe extern "C" fn lumi_audio_player_open(data: *const u8, len: usize, device: *const u8, device_len: usize, out: *mut *mut Player) -> i32 {
    let (Some(bytes), Some(Ok(id))) = (view(data, len), view(device, device_len).map(std::str::from_utf8)) else { return bad() };
    if out.is_null() {
        return bad();
    }
    guard(|| {
        out.write(Box::into_raw(Box::new(Player::open(bytes, id)?)));
        Ok(())
    })
}

/// Plays, or pauses. Played at the end, it starts over.
///
/// # Safety
/// `player` is a live handle.
#[no_mangle]
pub unsafe extern "C" fn lumi_audio_player_play(player: *mut Player, playing: i32) -> i32 {
    let Some(p) = player.as_mut() else { return bad() };
    guard(|| p.play(playing != 0))
}

/// # Safety
/// `player` is a live handle.
#[no_mangle]
pub unsafe extern "C" fn lumi_audio_player_seek(player: *const Player, position_ms: u64) -> i32 {
    let Some(p) = player.as_ref() else { return bad() };
    p.seek(position_ms);
    OK
}

/// # Safety
/// `player` is a live handle; `out` points at a `LumiAudioState`.
#[no_mangle]
pub unsafe extern "C" fn lumi_audio_player_state(player: *const Player, out: *mut LumiAudioState) -> i32 {
    let Some(p) = player.as_ref() else { return bad() };
    if out.is_null() {
        return bad();
    }
    out.write(p.state());
    OK
}

/// # Safety
/// `player` is null or a live handle, not used again.
#[no_mangle]
pub unsafe extern "C" fn lumi_audio_player_free(player: *mut Player) {
    if !player.is_null() {
        let p = Box::from_raw(player);
        let _ = catch_unwind(AssertUnwindSafe(|| drop(p)));
    }
}

/// Sound that is not from a microphone: 48 kHz mono samples (-1..1) to an Ogg Opus file, the noise lowered by `limit_db`.
///
/// # Safety
/// `pcm` has `count` samples; `out` points at a `LumiAudioBytes`.
#[no_mangle]
pub unsafe extern "C" fn lumi_audio_encode(pcm: *const f32, count: usize, limit_db: f32, out: *mut LumiAudioBytes) -> i32 {
    let Some(pcm) = view(pcm, count) else { return bad() };
    if out.is_null() || !limit_db.is_finite() || limit_db < 0.0 {
        return bad();
    }
    guard(|| {
        let mut r = sound::Recorder::new(limit_db).map_err(|e| e.to_string())?;
        for part in pcm.chunks(sound::RATE) {
            r.push(part).map_err(|e| e.to_string())?;
        }
        put(out, r.finish().map_err(|e| e.to_string())?);
        Ok(())
    })
}

/// A whole Ogg Opus file to mono `f32` samples at `rate` (8000, 12000, 16000, 24000 or 48000; speech recognition wants
/// 16000). `out.len` is in bytes: four a sample.
///
/// # Safety
/// `data` has `len` bytes; `out` points at a `LumiAudioBytes`.
#[no_mangle]
pub unsafe extern "C" fn lumi_audio_decode(data: *const u8, len: usize, rate: i32, out: *mut LumiAudioBytes) -> i32 {
    let Some(bytes) = view(data, len) else { return bad() };
    if out.is_null() || ![8000, 12000, 16000, 24000, 48000].contains(&rate) {
        return bad();
    }
    guard(|| {
        put(out, sound::decode(bytes, rate as usize).map_err(|e| e.to_string())?);
        Ok(())
    })
}
