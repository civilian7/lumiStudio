//! WASAPI in shared mode: 48 kHz mono f32, converted by Windows from whatever the device runs at.

use windows::core::{Interface, HSTRING, PCWSTR};
use windows::Win32::Devices::FunctionDiscovery::PKEY_Device_FriendlyName;
use windows::Win32::Foundation::{CloseHandle, HANDLE, WAIT_OBJECT_0};
use windows::Win32::Media::Audio::*;
use windows::Win32::Media::Multimedia::WAVE_FORMAT_IEEE_FLOAT;
use windows::Win32::System::Com::*;
use windows::Win32::System::Threading::{CreateEventW, WaitForSingleObject};

pub const RATE: usize = 48_000;
const NOT_FOUND: i32 = 0x8007_0490u32 as i32;
const ACCESS_DENIED: i32 = 0x8007_0005u32 as i32;

pub struct Device {
    pub id: String,
    pub name: String,
    pub default: bool,
}

/// COM for this thread, for as long as it lives.
pub struct Com(bool);
impl Com {
    pub fn new() -> Self {
        // A thread the host has made an STA already is as good: these interfaces are free-threaded.
        Self(unsafe { CoInitializeEx(None, COINIT_MULTITHREADED) }.is_ok())
    }
}
impl Drop for Com {
    fn drop(&mut self) {
        if self.0 {
            unsafe { CoUninitialize() };
        }
    }
}

pub fn text(e: windows::core::Error, playback: bool) -> String {
    match e.code() {
        c if c.0 == NOT_FOUND => if playback { "no speakers were found" } else { "no microphone was found" }.into(),
        c if c.0 == ACCESS_DENIED => "Windows does not let this program use the microphone (Settings, Privacy, Microphone)".into(),
        AUDCLNT_E_DEVICE_INVALIDATED => "the sound device was unplugged".into(),
        AUDCLNT_E_DEVICE_IN_USE => "another program has the sound device to itself".into(),
        _ => e.to_string(),
    }
}

fn take(p: windows::core::PWSTR) -> String {
    let s = unsafe { p.to_string() }.unwrap_or_default();
    unsafe { CoTaskMemFree(Some(p.0 as _)) };
    s
}

fn flow(playback: bool) -> EDataFlow {
    if playback { eRender } else { eCapture }
}

fn enumerator() -> windows::core::Result<IMMDeviceEnumerator> {
    unsafe { CoCreateInstance(&MMDeviceEnumerator, None, CLSCTX_ALL) }
}

pub fn list(playback: bool) -> Result<Vec<Device>, String> {
    let _com = Com::new();
    let work = || -> windows::core::Result<Vec<Device>> {
        unsafe {
            let all = enumerator()?;
            let main = all.GetDefaultAudioEndpoint(flow(playback), eConsole).and_then(|d| d.GetId()).map(take).unwrap_or_default();
            let found = all.EnumAudioEndpoints(flow(playback), DEVICE_STATE_ACTIVE)?;
            (0..found.GetCount()?)
                .map(|i| {
                    let d = found.Item(i)?;
                    let id = take(d.GetId()?);
                    let name = d.OpenPropertyStore(STGM_READ)?.GetValue(&PKEY_Device_FriendlyName)?.to_string();
                    Ok(Device { default: id == main, id, name })
                })
                .collect()
        }
    };
    work().map_err(|e| text(e, playback))
}

struct Event(HANDLE);
impl Drop for Event {
    fn drop(&mut self) {
        let _ = unsafe { CloseHandle(self.0) };
    }
}

/// An open device. It stays on the thread that made it.
pub struct Stream<T> {
    client: IAudioClient,
    service: T,
    ready: Event,
    playback: bool,
    pub frames: usize,
}

impl<T: Interface> Stream<T> {
    fn open(id: &str, playback: bool) -> Result<Self, String> {
        let work = || -> windows::core::Result<Self> {
            unsafe {
                let all = enumerator()?;
                let device = if id.is_empty() { all.GetDefaultAudioEndpoint(flow(playback), eConsole)? } else { all.GetDevice(PCWSTR(HSTRING::from(id).as_ptr()))? };
                let client: IAudioClient = device.Activate(CLSCTX_ALL, None)?;
                let format = WAVEFORMATEX {
                    wFormatTag: WAVE_FORMAT_IEEE_FLOAT as u16, nChannels: 1, nSamplesPerSec: RATE as u32, nAvgBytesPerSec: RATE as u32 * 4,
                    nBlockAlign: 4, wBitsPerSample: 32, cbSize: 0,
                };
                let flags = AUDCLNT_STREAMFLAGS_EVENTCALLBACK | AUDCLNT_STREAMFLAGS_AUTOCONVERTPCM | AUDCLNT_STREAMFLAGS_SRC_DEFAULT_QUALITY;
                // In 100 ns: half a second for the microphone, a tenth for the speakers so that a pause is heard at once.
                client.Initialize(AUDCLNT_SHAREMODE_SHARED, flags, if playback { 1_000_000 } else { 5_000_000 }, 0, &format, None)?;
                let ready = Event(CreateEventW(None, false, false, None)?);
                client.SetEventHandle(ready.0)?;
                let (service, frames) = (client.GetService()?, client.GetBufferSize()? as usize);
                Ok(Self { client, service, ready, playback, frames })
            }
        };
        work().map_err(|e| text(e, playback))
    }

    pub fn run(&self, on: bool) -> Result<(), String> {
        unsafe { if on { self.client.Start() } else { self.client.Stop() } }.map_err(|e| text(e, self.playback))
    }
    /// What was handed over and not heard yet is dropped. Only while stopped.
    pub fn reset(&self) {
        let _ = unsafe { self.client.Reset() };
    }
    /// Waits for the device, a fifth of a second at most.
    pub fn wait(&self) -> bool {
        unsafe { WaitForSingleObject(self.ready.0, 200) == WAIT_OBJECT_0 }
    }
    pub fn queued(&self) -> Result<usize, String> {
        unsafe { self.client.GetCurrentPadding() }.map(|n| n as usize).map_err(|e| text(e, self.playback))
    }
}

pub type Microphone = Stream<IAudioCaptureClient>;
pub type Speakers = Stream<IAudioRenderClient>;

pub fn microphone(id: &str) -> Result<Microphone, String> {
    Stream::open(id, false)
}
pub fn speakers(id: &str) -> Result<Speakers, String> {
    Stream::open(id, true)
}

impl Microphone {
    pub fn read(&self, out: &mut Vec<f32>) -> Result<(), String> {
        let mut work = || -> windows::core::Result<()> {
            unsafe {
                while self.service.GetNextPacketSize()? > 0 {
                    let (mut data, mut frames, mut flags) = (std::ptr::null_mut(), 0, 0);
                    self.service.GetBuffer(&mut data, &mut frames, &mut flags, None, None)?;
                    if flags & AUDCLNT_BUFFERFLAGS_SILENT.0 as u32 != 0 || data.is_null() {
                        out.resize(out.len() + frames as usize, 0.0);
                    } else {
                        out.extend_from_slice(std::slice::from_raw_parts(data.cast::<f32>(), frames as usize));
                    }
                    self.service.ReleaseBuffer(frames)?;
                }
                Ok(())
            }
        };
        work().map_err(|e| text(e, false))
    }
}

impl Speakers {
    pub fn write(&self, pcm: &[f32]) -> Result<(), String> {
        if pcm.is_empty() {
            return Ok(());
        }
        let work = || -> windows::core::Result<()> {
            unsafe {
                let data = self.service.GetBuffer(pcm.len() as u32)?;
                std::slice::from_raw_parts_mut(data.cast::<f32>(), pcm.len()).copy_from_slice(pcm);
                self.service.ReleaseBuffer(pcm.len() as u32, 0)
            }
        };
        work().map_err(|e| text(e, true))
    }
}
