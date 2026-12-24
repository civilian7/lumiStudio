//! The microphone on one thread, the noise and Opus on another: a slow moment of the second never loses sound.

use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::mpsc::{channel, Receiver, Sender};
use std::sync::{Arc, Mutex, MutexGuard, PoisonError};
use std::thread::{spawn, JoinHandle};
use std::time::Instant;

use crate::{device, set_error, sound, LumiAudioState};

#[derive(Default)]
struct Shared {
    bytes: Vec<u8>,
    samples: u64,
    peak: f32,
    resting: bool,
    error: Option<String>,
}

pub struct Recorder {
    shared: Arc<Mutex<Shared>>,
    paused: Arc<AtomicBool>,
    stop: Arc<AtomicBool>,
    threads: Vec<JoinHandle<()>>,
}

fn lock(shared: &Mutex<Shared>) -> MutexGuard<'_, Shared> {
    shared.lock().unwrap_or_else(PoisonError::into_inner)
}

impl Recorder {
    pub fn start(id: &str, limit: f32) -> Result<Self, String> {
        let encoder = sound::Recorder::new(limit).map_err(|e| e.to_string())?;
        let shared = Arc::new(Mutex::new(Shared { resting: false, ..Shared::default() }));
        let (paused, stop) = (Arc::new(AtomicBool::new(false)), Arc::new(AtomicBool::new(false)));
        let (send, pcm) = channel();
        let (opened, wait) = channel();
        let (id, to, p, s) = (id.to_owned(), shared.clone(), paused.clone(), stop.clone());
        let capture = spawn(move || {
            if let Err(e) = listen(&id, &send, &opened, &p, &s) {
                lock(&to).error = Some(e.clone());
                let _ = opened.send(Err(e));
            }
        });
        if let Err(e) = wait.recv().unwrap_or_else(|_| Err("the recording thread ended".into())) {
            let _ = capture.join();
            return Err(e);
        }
        let to = shared.clone();
        let encode = spawn(move || {
            if let Err(e) = write(encoder, limit, &pcm, &to) {
                lock(&to).error = Some(e);
            }
        });
        Ok(Self { shared, paused, stop, threads: vec![capture, encode] })
    }

    pub fn pause(&self, on: bool) {
        self.paused.store(on, Ordering::Relaxed);
    }

    pub fn state(&self) -> LumiAudioState {
        let mut s = lock(&self.shared);
        let ms = s.samples / (sound::RATE as u64 / 1000);
        if let Some(e) = &s.error {
            set_error(e);
        }
        LumiAudioState {
            position_ms: ms, length_ms: ms, peak: std::mem::take(&mut s.peak), resting: s.resting.into(),
            status: if s.error.is_some() { 2 } else { self.paused.load(Ordering::Relaxed).into() },
        }
    }

    pub fn take(&self) -> Vec<u8> {
        std::mem::take(&mut lock(&self.shared).bytes)
    }

    fn join(&mut self) {
        self.stop.store(true, Ordering::Relaxed);
        for t in self.threads.drain(..) {
            let _ = t.join();
        }
    }

    /// What was recorded before the microphone was lost is still a whole file: only a failure to write it is an error.
    pub fn finish(mut self) -> Result<Vec<u8>, String> {
        self.join();
        let mut s = lock(&self.shared);
        let bytes = std::mem::take(&mut s.bytes);
        match s.error.take() {
            Some(e) if s.samples == 0 => Err(e),
            _ => Ok(bytes),
        }
    }
}

impl Drop for Recorder {
    fn drop(&mut self) {
        self.join();
    }
}

fn listen(id: &str, send: &Sender<Vec<f32>>, opened: &Sender<Result<(), String>>, paused: &AtomicBool, stop: &AtomicBool) -> Result<(), String> {
    let _com = device::Com::new();
    let mic = device::microphone(id)?;
    mic.run(true)?;
    let _ = opened.send(Ok(()));
    let mut running = true;
    while !stop.load(Ordering::Relaxed) {
        // Stopped, not just ignored: Windows shows that the microphone is in use.
        if paused.load(Ordering::Relaxed) == running {
            running = !running;
            mic.run(running)?;
        }
        mic.wait();
        let mut pcm = Vec::new();
        mic.read(&mut pcm)?;
        if !pcm.is_empty() && send.send(pcm).is_err() {
            break;
        }
    }
    let _ = mic.run(false);
    let mut pcm = Vec::new();
    if running && mic.read(&mut pcm).is_ok() {
        let _ = send.send(pcm);
    }
    Ok(())
}

fn write(mut encoder: sound::Recorder, limit: f32, pcm: &Receiver<Vec<f32>>, shared: &Mutex<Shared>) -> Result<(), String> {
    let (mut samples, mut spent, mut resting) = (0u64, 0f64, limit <= 0.0);
    for part in pcm {
        let from = Instant::now();
        let peak = encoder.push(&part).map_err(|e| e.to_string())?;
        samples += part.len() as u64;
        spent += from.elapsed().as_secs_f64();
        let mut s = lock(shared);
        s.samples = samples;
        s.peak = s.peak.max(peak);
        s.bytes.extend(encoder.take());
        // Five seconds in and close to falling behind: the sound matters more than the noise.
        let seconds = samples as f64 / sound::RATE as f64;
        if !resting && seconds >= 5.0 && spent > seconds * 0.8 {
            encoder.rest();
            (resting, s.resting) = (true, true);
        }
    }
    let last = encoder.finish().map_err(|e| e.to_string())?;
    lock(shared).bytes.extend(last);
    Ok(())
}
