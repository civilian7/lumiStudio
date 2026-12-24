//! Plays an Ogg Opus file from memory. Packets are decoded as they are heard: three hours stay as small as the file.

use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex, MutexGuard, PoisonError};
use std::thread::{spawn, JoinHandle};
use std::time::Duration;

use opus_pure::{packet::samples_48k, OggOpusReader, OpusDecoder, OpusHead, MAX_PACKET_SAMPLES};

use crate::{device, set_error, LumiAudioState};

const PER_MS: u64 = device::RATE as u64 / 1000;
/// Decoded and thrown away before a new place, so that the decoder has settled. RFC 7845 says 80 ms at least; a high
/// tone was still a tenth off after that, and right after 200.
const PREROLL: u64 = 240 * PER_MS;

struct Sound {
    head: OpusHead,
    data: Vec<u8>,
    /// Each packet: where it ends in `data`, and the sample it starts at (counted from the first packet).
    packets: Vec<(usize, u64)>,
    skip: u64,
    /// Samples to be heard.
    length: u64,
}

impl Sound {
    fn new(bytes: &[u8]) -> Result<Self, String> {
        let mut reader = OggOpusReader::new(bytes).map_err(|e| e.to_string())?;
        let head = reader.head().clone();
        let (mut data, mut packets, mut at, mut end) = (Vec::new(), Vec::new(), 0u64, 0i64);
        // A file cut short plays up to the cut.
        for p in reader.packets().map_while(Result::ok) {
            let Ok(n) = samples_48k(&p.data) else { continue };
            data.extend_from_slice(&p.data);
            packets.push((data.len(), at));
            at += n as u64;
            end = end.max(p.page_granule);
        }
        let skip = u64::from(head.pre_skip);
        let length = at.min(end.max(0) as u64).saturating_sub(skip);
        if length == 0 {
            return Err("there is no sound in it".into());
        }
        Ok(Self { head, data, packets, skip, length })
    }
}

/// The place being decoded.
struct Cursor {
    sound: Arc<Sound>,
    decoder: OpusDecoder,
    next: usize,
    /// Samples to throw away first.
    drop: usize,
    block: Vec<f32>,
    ready: Vec<f32>,
    given: u64,
}

impl Cursor {
    fn new(sound: Arc<Sound>, at: u64) -> Result<Self, String> {
        let decoder = sound.head.decoder(device::RATE as i32).map_err(|e| e.to_string())?;
        let target = sound.skip + at.min(sound.length);
        let next = sound.packets.partition_point(|p| p.1 <= target.saturating_sub(PREROLL)).saturating_sub(1);
        let drop = (target - sound.packets[next].1) as usize;
        let block = vec![0.0; MAX_PACKET_SAMPLES * sound.head.channel_count as usize];
        Ok(Self { decoder, next, drop, block, ready: Vec::new(), given: target - sound.skip, sound })
    }

    /// Up to `count` samples; fewer only at the end.
    fn read(&mut self, count: usize) -> Vec<f32> {
        let count = count.min((self.sound.length - self.given) as usize);
        let channels = self.sound.head.channel_count as usize;
        while self.ready.len() < count && self.next < self.sound.packets.len() {
            let from = if self.next == 0 { 0 } else { self.sound.packets[self.next - 1].0 };
            let data = &self.sound.data[from..self.sound.packets[self.next].0];
            // A broken packet is silence of its length: what follows stays in its place.
            let n = self.decoder.decode(data, MAX_PACKET_SAMPLES, &mut self.block).unwrap_or_else(|_| {
                self.block.fill(0.0);
                samples_48k(data).unwrap_or(0)
            });
            self.next += 1;
            let cut = self.drop.min(n);
            self.drop -= cut;
            self.ready.extend(self.block[cut * channels..n * channels].chunks_exact(channels).map(|c| c.iter().sum::<f32>() / channels as f32));
        }
        let mut out: Vec<f32> = self.ready.drain(..count.min(self.ready.len())).collect();
        out.resize(count, 0.0);
        self.given += count as u64;
        out
    }
}

struct Shared {
    playing: bool,
    seek: Option<u64>,
    /// What is heard now, in samples.
    at: u64,
    peak: f32,
    error: Option<String>,
}

pub struct Player {
    sound: Arc<Sound>,
    device: String,
    shared: Arc<Mutex<Shared>>,
    stop: Arc<AtomicBool>,
    thread: Option<JoinHandle<()>>,
}

fn lock(shared: &Mutex<Shared>) -> MutexGuard<'_, Shared> {
    shared.lock().unwrap_or_else(PoisonError::into_inner)
}

impl Player {
    pub fn open(bytes: &[u8], device: &str) -> Result<Self, String> {
        let shared = Shared { playing: false, seek: None, at: 0, peak: 0.0, error: None };
        Ok(Self { sound: Arc::new(Sound::new(bytes)?), device: device.into(), shared: Arc::new(Mutex::new(shared)), stop: Arc::default(), thread: None })
    }

    pub fn play(&mut self, on: bool) -> Result<(), String> {
        let mut s = lock(&self.shared);
        s.playing = on;
        if !on {
            return Ok(());
        }
        if s.at >= self.sound.length {
            (s.at, s.seek) = (0, Some(0));
        }
        // The thread ends when the device fails; playing again tries the device again.
        s.error = None;
        drop(s);
        if self.thread.as_ref().is_some_and(|t| !t.is_finished()) {
            return Ok(());
        }
        if let Some(t) = self.thread.take() {
            let _ = t.join();
        }
        let (sound, shared, stop, id) = (self.sound.clone(), self.shared.clone(), self.stop.clone(), self.device.clone());
        self.thread = Some(spawn(move || {
            if let Err(e) = speak(&id, sound, &shared, &stop) {
                let mut s = lock(&shared);
                (s.playing, s.error) = (false, Some(e));
            }
        }));
        Ok(())
    }

    pub fn seek(&self, ms: u64) {
        let at = ms.saturating_mul(PER_MS).min(self.sound.length);
        let mut s = lock(&self.shared);
        (s.at, s.seek) = (at, Some(at));
    }

    pub fn state(&self) -> LumiAudioState {
        let mut s = lock(&self.shared);
        if let Some(e) = &s.error {
            set_error(e);
        }
        let status = if s.error.is_some() { 2 } else if s.playing { 0 } else if s.at >= self.sound.length { 3 } else { 1 };
        LumiAudioState { position_ms: s.at / PER_MS, length_ms: self.sound.length / PER_MS, peak: std::mem::take(&mut s.peak), status, resting: 0 }
    }
}

impl Drop for Player {
    fn drop(&mut self) {
        self.stop.store(true, Ordering::Relaxed);
        if let Some(t) = self.thread.take() {
            let _ = t.join();
        }
    }
}

fn speak(id: &str, sound: Arc<Sound>, shared: &Mutex<Shared>, stop: &AtomicBool) -> Result<(), String> {
    let _com = device::Com::new();
    let out = device::speakers(id)?;
    let at = lock(shared).at;
    let mut cursor = Cursor::new(sound.clone(), at)?;
    let mut running = false;
    while !stop.load(Ordering::Relaxed) {
        let (playing, seek) = {
            let mut s = lock(shared);
            (s.playing, s.seek.take())
        };
        if let Some(at) = seek {
            if running {
                out.run(false)?;
                running = false;
            }
            out.reset();
            cursor = Cursor::new(sound.clone(), at)?;
        }
        if playing != running {
            out.run(playing)?;
            running = playing;
        }
        if !running {
            std::thread::sleep(Duration::from_millis(15));
            continue;
        }
        let queued = out.queued()?;
        let pcm = cursor.read(out.frames - queued);
        out.write(&pcm)?;
        {
            let mut s = lock(shared);
            // A seek asked for meanwhile has set the place already.
            if s.seek.is_none() {
                s.at = cursor.given.saturating_sub((queued + pcm.len()) as u64);
                s.peak = pcm.iter().fold(s.peak, |m, v| m.max(v.abs())).min(1.0);
                if cursor.given >= sound.length && queued == 0 {
                    (s.at, s.playing) = (sound.length, false);
                }
            }
        }
        out.wait();
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Anywhere sought, the samples are those of the whole decode.
    #[test]
    fn seeks_to_the_sample() {
        let pcm: Vec<f32> = (0..device::RATE * 3).map(|i| ((i as f32) * (0.02 + i as f32 * 1e-7)).sin() * 0.3).collect();
        let mut r = crate::sound::Recorder::new(0.0).unwrap();
        r.push(&pcm).unwrap();
        let sound = Arc::new(Sound::new(&r.finish().unwrap()).unwrap());
        assert_eq!(sound.length, pcm.len() as u64);
        let whole = Cursor::new(sound.clone(), 0).unwrap().read(usize::MAX);
        assert_eq!(whole.len(), pcm.len());
        for at in [0usize, 1, 959, 4000, 48_000, 100_001, 143_000] {
            let part = Cursor::new(sound.clone(), at as u64).unwrap().read(900);
            let off = part.iter().zip(&whole[at..]).map(|(a, b)| (a - b).abs()).fold(0.0, f32::max);
            assert!(off < 0.005, "{at}: {off}");
        }
        assert!(Cursor::new(sound.clone(), sound.length).unwrap().read(100).is_empty());
        assert!(Sound::new(b"not a file").is_err());
    }
}
