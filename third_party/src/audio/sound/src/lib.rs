//! 상담 녹음의 소리: 잡음 제거(DeepFilterNet3)와 Ogg Opus.
//!
//! 화면을 막지 않도록 웹뷰의 작업자(Worker)에서 따로 돈다. 문서와는 바이트만 주고받는다.


use dfn3_rs::{Denoiser, FRAME_SIZE};
use opus_pure::{Application, CafOpusWriter, OggOpusReader, OggOpusWriter, OpusEncoder, OpusHead, Signal, Trim, MAX_PACKET_SAMPLES};

pub const RATE: usize = 48_000;
/// 말소리에 넉넉하다. 한 시간에 14MB 쯤이다.
const BITRATE: i32 = 32_000;
/// 20ms.
const FRAME: usize = RATE / 50;
/// 잡음 제거가 소리를 늦추는 만큼. 앞에서 잘라 내어 길이를 맞춘다.
const DELAY: usize = dfn3_rs::ALGORITHM_DELAY;

#[derive(Debug)]
pub struct AudioError(String);

impl std::fmt::Display for AudioError {
    fn fmt(&self, f: &mut std::fmt::Formatter) -> std::fmt::Result {
        f.write_str(&self.0)
    }
}
impl std::error::Error for AudioError {}
impl From<opus_pure::Error> for AudioError {
    fn from(e: opus_pure::Error) -> Self {
        Self(e.to_string())
    }
}
type Result<T> = std::result::Result<T, AudioError>;

/// 48kHz 한 채널의 잡음을 줄인다. 넣은 만큼, 늦어짐 없이 나온다.
pub struct Cleaner {
    model: Denoiser,
    pending: Vec<f32>,
    skip: usize,
    fed: usize,
    given: usize,
}

impl Cleaner {
    /// `limit` 은 가장 많이 줄이는 크기(dB). 100 이면 끝까지 줄인다.
    pub fn new(limit: f32) -> Self {
        let mut model = Denoiser::new();
        model.set_attenuation_limit(limit);
        Self { model, pending: Vec::new(), skip: DELAY, fed: 0, given: 0 }
    }

    pub fn push(&mut self, pcm: &[f32], out: &mut Vec<f32>) {
        self.fed += pcm.len();
        // 숫자가 아닌 값이 하나라도 들어가면 모델의 기억이 끝까지 망가진다.
        self.pending.extend(pcm.iter().map(|v| if v.is_finite() { v.clamp(-1.0, 1.0) } else { 0.0 }));
        let whole = self.pending.len() / FRAME_SIZE * FRAME_SIZE;
        for chunk in self.pending[..whole].chunks_exact(FRAME_SIZE) {
            let mut frame = [0.0; FRAME_SIZE];
            frame.copy_from_slice(chunk);
            self.model.process_frame(&mut frame);
            let skip = self.skip.min(FRAME_SIZE);
            self.skip -= skip;
            out.extend_from_slice(&frame[skip..]);
            self.given += FRAME_SIZE - skip;
        }
        self.pending.drain(..whole);
    }

    /// 늦어진 꼬리를 마저 내보낸다.
    pub fn finish(mut self, out: &mut Vec<f32>) {
        let total = self.fed;
        while self.given < total {
            self.push(&[0.0; FRAME_SIZE], out);
        }
        out.truncate(out.len() - (self.given - total));
    }
}

/// 소리를 받는 대로 Ogg Opus 로 만든다.
pub struct Recorder {
    cleaner: Option<Cleaner>,
    encoder: OpusEncoder,
    writer: OggOpusWriter<Vec<u8>>,
    pending: Vec<f32>,
    samples: u64,
    pre_skip: u64,
}

impl Recorder {
    /// `limit` 이 0 이면 잡음을 줄이지 않는다.
    pub fn new(limit: f32) -> Result<Self> {
        let mut encoder = OpusEncoder::new(RATE as i32, 1, Application::Voip)?;
        encoder.bitrate_bps = BITRATE;
        encoder.signal_type = Some(Signal::Voice);
        let head = OpusHead::for_encoder(&encoder, RATE as u32);
        let pre_skip = head.pre_skip as u64;
        let mut writer = OggOpusWriter::new(Vec::new(), head)?;
        // 반 초쯤마다 내보낸다. 기본값은 몇 초씩 모아, 앱이 죽으면 그만큼을 잃는다.
        writer.set_page_target(2000);
        let cleaner = (limit > 0.0).then(|| Cleaner::new(limit));
        Ok(Self { cleaner, encoder, writer, pending: Vec::new(), samples: 0, pre_skip })
    }

    /// 기기가 느려 따라가지 못할 때 잡음 제거를 쉰다. 소리는 끊기지 않고 이어진다.
    pub fn rest(&mut self) {
        if let Some(c) = &mut self.cleaner {
            c.model.set_attenuation_limit(0.0);
        }
    }

    /// 넣은 소리의 가장 큰 값(0~1)을 돌려준다. 화면의 막대가 쓴다.
    pub fn push(&mut self, pcm: &[f32]) -> Result<f32> {
        let from = self.pending.len();
        match &mut self.cleaner {
            Some(c) => c.push(pcm, &mut self.pending),
            None => self.pending.extend_from_slice(pcm),
        }
        self.samples += pcm.len() as u64;
        let peak = self.pending[from..].iter().fold(0f32, |m, v| m.max(v.abs()));
        self.encode()?;
        Ok(peak.min(1.0))
    }

    fn encode(&mut self) -> Result<()> {
        let whole = self.pending.len() / FRAME * FRAME;
        for frame in self.pending[..whole].chunks_exact(FRAME) {
            packet(&mut self.encoder, &mut self.writer, frame, None)?;
        }
        self.pending.drain(..whole);
        Ok(())
    }

    /// 지금까지 만든 바이트를 꺼내 간다. 이어 붙이면 파일이 된다.
    pub fn take(&mut self) -> Vec<u8> {
        self.writer.get_mut().map(std::mem::take).unwrap_or_default()
    }

    pub fn finish(mut self) -> Result<Vec<u8>> {
        if let Some(c) = self.cleaner.take() {
            c.finish(&mut self.pending);
        }
        // 부호기가 머금은 앞쪽 지연만큼 더 밀어 넣고, 마지막 쪽에 정확한 길이를 적는다.
        let end = self.pre_skip + self.samples;
        self.encode()?;
        while (self.writer.granule() as u64) < end {
            let mut frame = std::mem::take(&mut self.pending);
            frame.resize(FRAME, 0.0);
            let left = end - self.writer.granule() as u64;
            packet(&mut self.encoder, &mut self.writer, &frame, Some(left.min(FRAME as u64) as u32))?;
        }
        Ok(self.writer.finish()?)
    }
}

fn packet(encoder: &mut OpusEncoder, writer: &mut OggOpusWriter<Vec<u8>>, frame: &[f32], last: Option<u32>) -> Result<()> {
    let mut data = [0u8; 1500];
    let n = encoder.encode(frame, FRAME, &mut data)?;
    writer.write_packet_with_duration(&data[..n], last.unwrap_or(FRAME as u32))?;
    Ok(())
}

/// 소리는 그대로 두고 그릇만 Core Audio Format 으로 바꾼다. 옛 iPadOS 의 웹뷰는 Ogg 를 틀지 못한다.
pub fn to_caf(ogg: &[u8]) -> Result<Vec<u8>> {
    let mut reader = OggOpusReader::new(ogg)?;
    let mut writer = CafOpusWriter::new(std::io::Cursor::new(Vec::new()), reader.head().clone())?;
    let (mut done, mut waiting) = (0i64, None::<Vec<u8>>);
    // 마지막 꾸러미만 끝에 맞춰 짧게 적는다.
    let mut end = 0;
    for item in reader.packets() {
        let Ok(item) = item else { break };
        if let Some(data) = waiting.replace(item.data) {
            writer.write_packet(&data)?;
            done = writer.granule();
        }
        end = end.max(item.page_granule);
    }
    if let Some(data) = waiting {
        let whole = opus_pure::packet::samples_48k(&data)? as i64;
        let left = if end > done { (end - done).min(whole) } else { whole };
        writer.write_packet_with_duration(&data, left as u32)?;
    }
    Ok(writer.finish()?.into_inner())
}

/// 길이(밀리초). 끝이 잘린 파일도 남은 데까지 잰다.
pub fn duration_ms(ogg: &[u8]) -> Result<u64> {
    let mut reader = OggOpusReader::new(ogg)?;
    let pre_skip = reader.head().pre_skip as i64;
    let end = reader.packets().map_while(|p| p.ok()).map(|p| p.page_granule).max().unwrap_or(0);
    Ok(((end - pre_skip).max(0) as u64) / 48)
}

/// Ogg Opus 를 `rate` 의 한 채널로 푼다. 끝이 잘린 파일도 남은 데까지 푼다.
pub fn decode(bytes: &[u8], rate: usize) -> Result<Vec<f32>> {
    let mut reader = OggOpusReader::new(bytes)?;
    let channels = reader.head().channel_count as usize;
    let mut decoder = reader.head().decoder(rate as i32)?;
    let mut trim = Trim::new(reader.head(), rate as i32, channels)?;
    let mut block = vec![0f32; MAX_PACKET_SAMPLES * channels];
    let mut pcm = Vec::new();
    for item in reader.packets() {
        let Ok(item) = item else { break };
        let n = decoder.decode(&item.data, MAX_PACKET_SAMPLES, &mut block)?;
        let kept = trim.keep(&item, &block[..n * channels]);
        pcm.extend(kept.chunks_exact(channels).map(|c| c.iter().sum::<f32>() / channels as f32));
    }
    Ok(pcm)
}
