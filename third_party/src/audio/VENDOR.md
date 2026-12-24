# lumiaudio.dll — 출처와 재현

마이크 소리를 잡음을 줄여 Ogg Opus 로 녹음하고, 그 파일을 재생한다. C ABI(`src\lib.rs`: `lumi_audio_*`)이고,
`source\system\System.Audio.pas` 가 실행 중에 불러 쓴다. LumiGenogram 의 상담 녹음에서 가져왔다.

| 폴더 | 무엇 | 출처 |
|---|---|---|
| `src` | C ABI, WASAPI 녹음과 재생(공유 모드, 48kHz 한 채널) | 새로 씀 |
| `sound` | 잡음 제거 + Opus + Ogg | LumiGenogram `crates\genogram-audio` 그대로(웹 쪽만 뺌) |
| `dfn3_rs` | DeepFilterNet3 추론과 모델 | crates.io `dfn3_rs 0.1.2` 를 **고친 사본**: `simd.rs` 의 GEMM 고리, `expand_finite` |

- 사용권: dfn3_rs 는 MIT OR Apache-2.0(모델의 고지는 `dfn3_rs\NOTICE`), opus-pure 는 BSD-3-Clause, windows 는 MIT OR Apache-2.0.
  전문은 `licenses` 와 `dfn3_rs` 에 있다.
- 소리는 이 DLL 밖으로 나가지 않는다. 네트워크도 파일도 쓰지 않는다.
- 콜백이 없다. 호스트가 타이머로 상태를 묻는다. 패닉은 경계를 넘지 않는다.
- `LumiAudioBytes` 는 `lumi_audio_free` 로 돌려준다. `lumi_audio_recorder_finish` 는 성공하든 실패하든 핸들을 없앤다.
- 재생 빠르기 조절은 없다(음 높이를 지키는 처리가 따로 필요하다). 자동 음량 조절도 없다.

빌드: `third_party\src\build.ps1 -Only audio`. 시험: `cargo test --release`, `tests\rtl\audio`(`AudioCheck device` 는 실제 장치까지).
