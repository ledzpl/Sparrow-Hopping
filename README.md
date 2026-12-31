# Sparrow Hopping 0.14.0

[**Download for Mac · Mac용 다운로드**](https://github.com/ledzpl/Sparrow-Hopping/releases/latest/download/Sparrow-Hopping-macOS.zip) · [SHA-256](https://github.com/ledzpl/Sparrow-Hopping/releases/latest/download/Sparrow-Hopping-macOS.zip.sha256) · [Release notes · 변경 내역](https://github.com/ledzpl/Sparrow-Hopping/releases/latest)

Apple silicon · macOS 14+ · 1.9 GB · [English](#english) · [한국어](#한국어)

## English

Record a meeting with one microphone and see who said what, with a timestamp for each remark. Sparrow Hopping transcribes speech in 14 languages. Each speaker has a sparrow on the wire. Its scarf color follows that speaker through the transcript and timeline.

The speech and speaker models run on your Mac, even offline. The app and its bundled engine run in the macOS sandbox without network access. Saved transcripts, recordings and voice profiles are encrypted with AES-256. **Exported TXT and M4A files are unencrypted.**

![Meeting setup with microphone, language, participant limit and Start Meeting](docs/idle-en.png)

[Dark mode](docs/idle-dark-en.png) · [Listening](docs/listening-en.png) · [Search](docs/search-en.png) · [Playback](docs/transcript-en.png) · [List view](docs/library-list-en.png) · [Settings](docs/setup-en.png)

### Get started

1. [Download the Mac ZIP](https://github.com/ledzpl/Sparrow-Hopping/releases/latest/download/Sparrow-Hopping-macOS.zip) and unzip it. If you’re updating, finish your meeting and quit the old app with **⌘Q**. Move **Sparrow Hopping.app** to Applications and open it. The ZIP includes both models and the runtime. You don’t need an account, a token or a separate Python installation. If macOS blocks the app, see [Opening it on another Mac](#opening-it-on-another-mac).
2. Get everyone’s consent before recording. Put the microphone near the center of the table. Choose **Microphone** and the main spoken **Language**. Leave **Max people** on **Auto** unless you know the upper limit.
3. Click **Start Meeting** or press **⌘R**. Allow microphone access the first time. Recording starts while the speech engine loads. You’ll see the first words once it’s ready.
4. Click a sparrow to name a speaker. The name applies to all their remarks in this meeting. To recognize them in later meetings, turn on **Voice Memory** in Settings with their consent.
5. Click **End Meeting** or press **⌘.** to stop recording and start the final analysis. **Finish with Live Text** keeps the current, potentially less accurate transcript. Use the pencil beside a remark to correct its text or speaker.
6. **Meetings** saves each transcript and recording under the meeting’s start date and time. Open a meeting and click a timestamp to listen from there. The slider and 10-second buttons work before you press Play. Use **Export** for one meeting or **Export All** in Meetings for the whole collection.

### Opening it on another Mac

This build is signed locally and hasn’t been notarized by Apple. If macOS blocks the first launch, only proceed if you trust the source of the ZIP.

1. Open the app once and close the warning.
2. Open **System Settings → Privacy & Security** and scroll down to **Security**.
3. Click **Open Anyway** next to Sparrow Hopping and confirm with your password or Touch ID. A managed Mac may require help from your IT team.

To check the download, put the ZIP and its [checksum file](https://github.com/ledzpl/Sparrow-Hopping/releases/latest/download/Sparrow-Hopping-macOS.zip.sha256) in the same folder. Run this command there and look for `Sparrow-Hopping-macOS.zip: OK`.

~~~sh
shasum -a 256 -c Sparrow-Hopping-macOS.zip.sha256
~~~

### Reading a meeting

| [Live transcript](docs/live-en.png) | [Meeting gallery](docs/library-en.png) |
| --- | --- |
| ![A speaker on the wire, their remarks and the live audio meter](docs/live-en.png) | ![Four saved meetings with the sky at the time each began](docs/library-en.png) |

- **Watch the input.** Until the first remark appears, ripples on the lake respond to microphone input. The meter in the bottom bar stays visible during recording, including in Low Power Mode and with Reduce Motion.
- **Follow a speaker.** The percentage beside each name shows their share of speaking time. Hover over a sparrow to highlight their remarks on the page and timeline. Hover over a remark to locate its speaker and time. If you scroll back, use **Follow latest** to return to the conversation.
- **Jump to a remark.** Hover over the timeline to preview the speaker, time and first line. Click or drag to navigate. Overlapping speech appears in the lower lane. In the transcript, overlapping bubbles mark simultaneous speech and a bubble with three dots marks text still being analyzed.
- **Search the transcript.** Use **⌘F** to find a name, phrase or timestamp. Dots on the timeline mark other matches. When a result’s speaker is offscreen, the wire scrolls to show them. Hide the sparrows with **⇧⌘F** to give the [transcript more room](docs/folded-en.png) while keeping the timeline and your search position.
- **Find a saved meeting.** Press **⌘L** on the start screen. Each cover shows the sky when the meeting began, a transcript excerpt and the speakers. Search by date, name, words or timestamp. Choose **Gallery view** or **List view** beside the search field. Narrow windows show a list and restore your choice when widened. **All Meetings** takes you back to your search and position.

### Keyboard shortcuts

| Task | Keys |
| --- | --- |
| Start meeting / stop recording | **⌘R** / **⌘.** |
| New meeting / open or return to Meetings | **⌘N** / **⌘L** |
| Gallery / list in Meetings (wide windows) | **⌘1** / **⌘2** |
| Search the transcript or saved meetings | **⌘F** |
| Next / previous transcript match | **⌘G** / **⇧⌘G** |
| Hide or show speakers | **⇧⌘F** |
| Previous / next remark with the timeline focused | **←** / **→** |
| Larger / smaller / default transcript text | **⌘+** / **⌘−** / **⌘0** |
| Play or pause | **⌘P** |
| Copy the transcript | **⇧⌘C** |
| Export the transcript / recording | **⌘S** / **⇧⌘S** |
| Settings from the start screen | **⌘,** |

### Good to know

**Languages and accuracy**

- The interface follows whichever of Korean or English comes first in your Mac’s preferred languages. You can also set a language just for this app in **System Settings → General → Language & Region**.
- Spoken languages are Korean, English, Japanese, Chinese, French, German, Italian, Spanish, Portuguese, Greek, Dutch, Polish, Vietnamese and Arabic. The first choice follows the Mac’s primary language when supported. Importing meetings from 0.9 defaults to Korean if no language was saved. Select the main language if you know it. **Detect** can misread short remarks. The app transcribes other supported languages as spoken and retries missed stretches of speech. It doesn’t translate.
- Live text can lag by several seconds. Names, technical terms, short phrases, language switches and overlapping speech can be inaccurate. The final analysis revisits the whole recording. Unnamed speakers are renumbered by first appearance, keeping their colors. Review the result before sharing.
- Keep the microphone close to the speakers. A built-in or USB mic often works better for groups. The app warns about zero input volume, distortion, silence or background noise. It weights channels by speech level and leaves out noise-only inputs. Quiet recordings are amplified for listening and export. Recognition uses the original levels.

**Appearance and accessibility**

The sky follows the time of day and season using the date and time zone. No location access is needed. A crescent moon appears at night and in Dark Mode. Clouds and reflections pause when the window is in the background, in Low Power Mode or with Reduce Motion. The app follows Increase Contrast and Reduce Transparency. Differentiate Without Color adds speaker numbers and timeline patterns. Preview all four transcript text sizes in **Settings**.

**Saved meetings and voice memory**

- **Voice Memory** starts off unless you enabled it in 0.9. Get participants’ consent before turning it on. After about three seconds of speech from someone you name, the app can save a voice profile of 256 numbers. The bottom bar reports whether it was saved. Check automatic names and click a sparrow to see suggestions. Turning Voice Memory off keeps saved profiles until you delete them in Settings.
- The app stores meetings in `Meetings` and profiles in `voices.json` under `~/Library/Containers/watson.sparrow.hopping/Data/Library/Application Support/Sparrow Hopping/`. File counts, sizes and dates remain visible. When upgrading from 0.9, the first launch copies your earlier data from `~/Library/Application Support/Sparrow Hopping` and leaves the originals in place.
- **Back up your key.** The encryption key lives in your login keychain. Choose **Settings → Key Backup → Back Up** and keep the password-protected copy somewhere safe. This backs up the key only. To recover it, choose **Restore**. Without the key or a backup, existing encrypted meetings and profiles cannot be opened. Deleting all inaccessible meetings and saved profiles lets the app create a new key, but permanently discards that data.
- After an update, macOS may ask again for permission to open the app, use the microphone or access the keychain. Confirm that the prompt is for Sparrow Hopping before granting access.

**Troubleshooting**

- If a microphone disconnects, the app tries the system microphone, indicates which input it’s using and switches back when the original returns. It fills the gap with silence. If no microphone is available after about 20 seconds, the app sounds an alert and stops recording.
- Keep at least 1 GB free to start recording. During a meeting the app uses temporary, unencrypted audio files whose directory entries are removed on creation. It saves encrypted checkpoints about every 30 seconds. After a crash, recovery runs at launch and retries when you open **Meetings**. The last interval may be lost. Quitting normally during a meeting saves the recording and text up to that point.
- If the speech engine stops, recording continues while it restarts. To check the bundled models without opening the microphone, choose **Settings → Built-in Models → Check**. [See a successful check](docs/checked-en.png). If files are missing, unzip the original ZIP into a new folder. **Troubleshooting → Save Log** exports diagnostic information without names, remarks or audio.

[Model and library sources and licenses](licenses/THIRD_PARTY.md) · [Build and test instructions in Korean](#개발-및-검사)

## 한국어

마이크 하나로 회의를 녹음하면 누가 언제 어떤 말을 했는지 발언별로 기록합니다. 한국어를 포함한 14개 언어를 지원합니다. 전깃줄 위 참새 한 마리가 한 사람을 나타내고, 목도리 색이 전문과 발언 시간대에 이어집니다.

음성 인식과 화자 구분은 인터넷 연결 없이 이 Mac에서 처리합니다. 앱과 내장 엔진은 네트워크 권한이 없는 macOS 샌드박스에서 실행됩니다. 보관하는 전문, 녹음, 목소리 특징은 AES-256으로 암호화합니다. **외부로 내보낸 TXT와 M4A 파일은 암호화되지 않습니다.**

![마이크와 회의 언어, 최대 인원을 선택하고 회의를 시작하는 화면](docs/idle.png)

[다크 모드](docs/idle-dark.png) · [녹음 시작](docs/listening.png) · [전문 검색](docs/search.png) · [다시 듣기](docs/transcript.png) · [회의록 목록](docs/library-list.png) · [설정](docs/setup.png)

### 바로 실행하기

**Apple Silicon Mac과 macOS 14 이상**이 필요합니다. ZIP에 두 모델과 실행 환경이 들어 있어 처음부터 오프라인으로 쓸 수 있습니다. 별도 계정, Hugging Face 토큰, Python 설치는 필요 없습니다.

1. [**Sparrow-Hopping-macOS.zip**](https://github.com/ledzpl/Sparrow-Hopping/releases/latest/download/Sparrow-Hopping-macOS.zip) (1.9 GB)을 받아 압축을 풉니다. 업데이트할 때는 진행 중인 회의를 마치고 이전 앱을 **⌘Q**로 종료하세요. **Sparrow Hopping.app**을 응용 프로그램 폴더로 옮겨 엽니다. macOS가 실행을 막으면 [다른 Mac에서 처음 열기](#다른-mac에서-처음-열기)를 확인하세요.
2. 참석자에게 녹음 동의를 받고 마이크를 테이블 중앙에 놓습니다. 시작 화면에서 **마이크**와 가장 많이 쓸 **회의 언어**를 고릅니다. 참석 인원의 상한을 모르면 **최대 인원**을 **자동**으로 둡니다.
3. **회의 시작**을 누르거나 **⌘R**을 누릅니다. 처음에는 마이크 접근을 허용하세요. 음성 엔진이 준비되는 동안에도 녹음되며, 준비가 끝나면 첫 발언부터 표시됩니다.
4. **화자 1**처럼 표시된 참새를 눌러 이름을 입력합니다. 같은 화자로 분류된 모든 발언에 이름이 적용됩니다. 다음 회의에서도 목소리로 이름을 알아보려면 참여자의 동의를 받고 [목소리 기억](#목소리-기억)을 켭니다.
5. **회의 종료** 또는 **⌘.**으로 녹음을 멈추면 전체 녹음을 다시 분석합니다. **실시간 기록으로 마치기**를 누르면 지금 보이는 전문을 사용하므로 화자나 문장이 덜 정확할 수 있습니다. 발언 옆 연필로 한 줄의 화자와 내용을 고칠 수 있습니다.
6. 전문과 녹음은 회의를 시작한 날짜와 시각으로 자동 보관됩니다. **회의록**에서 회의를 열고 발언 시각을 누르면 그 부분부터 들을 수 있습니다. 재생 전에도 슬라이더와 10초 이동 버튼으로 시작 위치를 정할 수 있습니다. 한 회의는 **내보내기**, 전체는 **회의록 → 모두 내보내기**로 저장합니다.

### 다른 Mac에서 처음 열기

로컬 서명 빌드로, Apple 공증을 받지 않았습니다. macOS가 처음 실행할 때 차단하면 ZIP의 출처를 신뢰할 수 있는 경우에만 아래 순서로 진행하세요.

1. 앱을 한 번 열고 경고 창을 닫습니다.
2. **시스템 설정 → 개인정보 보호 및 보안**에서 아래쪽 **보안**으로 이동합니다.
3. Sparrow Hopping 안내 옆의 **그래도 열기**를 누르고 암호나 Touch ID로 확인합니다. 회사에서 관리하는 Mac에서는 IT 담당자의 도움이 필요할 수 있습니다.

파일이 제대로 내려왔는지 확인하려면 ZIP과 [체크섬 파일](https://github.com/ledzpl/Sparrow-Hopping/releases/latest/download/Sparrow-Hopping-macOS.zip.sha256)을 같은 폴더에 넣고 그 폴더에서 다음 명령을 실행합니다. 파일이 일치하면 `Sparrow-Hopping-macOS.zip: OK`가 표시됩니다.

~~~sh
shasum -a 256 -c Sparrow-Hopping-macOS.zip.sha256
~~~

### 화면 읽는 법

| [실시간 기록](docs/live.png) | [회의록 표지 보기](docs/library.png) |
| --- | --- |
| ![화자별 발언과 발언 시간대, 마이크 입력 막대가 보이는 회의 화면](docs/live.png) | ![회의 시작 시각에 맞춰 하늘이 달라지는 회의록 표지 네 개](docs/library.png) |

- **소리가 들어오는지 확인하기** — 첫 발언이 나타날 때까지 마이크에 들어오는 소리에 맞춰 호수에 잔물결이 퍼집니다. **동작 줄이기**나 **저전력 모드**에서도 하단 막대로 입력 세기를 확인할 수 있습니다.
- **한 사람의 발언 따라가기** — 방금 말한 사람의 참새가 분석이 끝난 뒤 깡충 뜁니다. 이름 옆 백분율은 전체 발언 시간 중 그 사람이 말한 비율입니다. 참새에 포인터를 올리면 그 사람의 발언이, 발언에 올리면 해당 화자와 시간대가 강조됩니다. 지난 발언을 읽다가 **최신 발언으로**를 누르면 다시 실시간 기록을 따라갑니다.
- **원하는 시점으로 이동하기** — 참새 아래 색 띠에 포인터를 올리면 화자와 시각, 발언 첫 줄을 볼 수 있습니다. 클릭하면 그 발언으로 이동하고, 누른 채 끌면 회의를 훑어볼 수 있습니다. 여러 사람이 동시에 말한 구간은 띠 아래쪽에 표시됩니다.
- **전문 검색하기** — **⌘F**로 이름, 발언, 시각을 찾습니다. 시간대 위의 표식으로 검색 결과의 위치를 확인할 수 있습니다. 화면 밖 화자의 발언을 선택하면 참새 줄이 이동해 그 화자를 보여 줍니다. **⇧⌘F**로 참새를 접으면 검색 위치를 유지한 채 [전문을 더 넓게](docs/folded.png) 볼 수 있습니다.
- **회의록 다시 찾기** — 시작 화면에서 **⌘L**을 누르세요. 표지에 회의가 시작된 때의 하늘, 발언 일부, 화자 이름이 표시됩니다. 날짜, 이름, 발언, 시각으로 검색할 수 있습니다. **목록으로**를 누르면 열어 보기 전의 검색어와 위치로 돌아옵니다.
- **표지와 목록 전환하기** — 넓은 창에서는 검색창 옆 버튼이나 **⌘1**과 **⌘2**로 보기를 바꿉니다. 창을 좁히면 목록으로 바뀌고, 다시 넓히면 선택한 보기로 돌아옵니다.

### 화면과 언어 설정

- **설정**에서 예문을 보며 전문 글자 크기를 네 단계로 바꿀 수 있습니다. 시작 화면 하단이나 회의 화면과 회의록 상단의 자물쇠를 누르면 오프라인 처리와 암호화 안내가 열립니다.
- 하늘은 날짜와 시간대로 해 뜨고 지는 때를 어림해 시각과 계절을 반영합니다. 위치 정보는 읽지 않습니다. 밤이나 다크 모드에서는 초승달이 뜹니다. 창이 뒤로 가거나 **저전력 모드** 또는 **동작 줄이기**가 켜지면 구름과 물결의 움직임이 멈춥니다. macOS의 **대비 증가**, **투명도 감소**를 따르며, **색상 없이 구별**을 켜면 화자 번호와 시간대 무늬를 함께 표시합니다.
- 화면 언어는 **시스템 설정 → 일반 → 언어 및 지역**에서 한국어와 영어 중 앞에 있는 언어를 따릅니다. 같은 화면의 **응용 프로그램**에서 이 앱의 언어만 따로 정할 수 있습니다.
- **회의 언어**는 화면 언어와 별개입니다. 한국어, 영어, 일본어, 중국어, 프랑스어, 독일어, 이탈리아어, 스페인어, 포르투갈어, 그리스어, 네덜란드어, 폴란드어, 베트남어, 아랍어를 지원합니다. Mac의 기본 언어가 지원 목록에 없으면 **자동 감지**로 시작합니다. 0.9에서 회의록을 가져오고 이전에 언어를 설정한 적이 없다면 한국어로 시작합니다. 짧은 발언은 언어를 직접 고르면 더 정확합니다.

### 단축키

| 작업 | 키 |
| --- | --- |
| 회의 시작 / 녹음 종료 | **⌘R** / **⌘.** |
| 새 회의 / 회의록 열기 또는 돌아가기 | **⌘N** / **⌘L** |
| 넓은 창에서 회의록 표지 보기 / 목록 보기 | **⌘1** / **⌘2** |
| 전문 또는 회의록 검색 | **⌘F** |
| 전문에서 다음 결과 / 이전 결과 | **⌘G** / **⇧⌘G** |
| 화자 접기와 펼치기 | **⇧⌘F** |
| 발언 시간대에 포커스가 있을 때 이전 발언 / 다음 발언 | **←** / **→** |
| 전문 글자 크게 / 작게 / 기본 크기로 | **⌘+** / **⌘−** / **⌘0** |
| 재생과 일시 정지 | **⌘P** |
| 전문 복사 | **⇧⌘C** |
| 전문 내보내기 / 녹음 내보내기 | **⌘S** / **⇧⌘S** |
| 시작 화면에서 설정 열기 | **⌘,** |

### 전문 형식

~~~text
[00:00:01] 김민서  오늘은 전시회 첫날에 누가 어떤 일을 맡을지 정하면 좋겠어요.
[00:00:07] 이준호  입구 안내는 제가 할게요. 오시는 분들 이름표도 미리 준비해 둘게요.
[00:00:13] 박지윤  포스터는 어디에 붙일까요? 엘리베이터 옆은 어때요?
~~~

UTF-8 텍스트에 시간, 화자 이름과 발언만 들어갑니다. 화면에서 포개진 말풍선은 **겹침**(여러 사람이 동시에 말함), 점 세 개가 든 말풍선은 **잠정**(아직 분석 중)을 뜻하며, 텍스트 파일에는 들어가지 않습니다.

### 표시 시점과 정확도

- 마이크의 소리를 16 kHz 모노로 변환합니다. 앱이 약 3초마다 최근 최대 18초를 겹쳐 분석합니다. 첫 발언은 입력 수집과 연산이 끝나면 나타납니다. Mac 성능과 부하에 따라 표시가 늦어질 수 있습니다.
- [Cohere Transcribe 2.0 GGUF Q6_K](https://huggingface.co/handy-computer/cohere-transcribe-2.0-gguf)를 [transcribe.cpp](https://github.com/handy-computer/transcribe.cpp/blob/v0.6.0/docs/models/cohere-v2.md)에서 고른 회의 언어, 발화 그대로 기록하는 모드, 단어별 시각으로 실행합니다. Mac의 GPU를 사용하고, GPU를 쓸 수 없으면 CPU로 계속합니다.
- [pyannote Community-1](https://huggingface.co/pyannote/speaker-diarization-community-1)의 원본 가중치와 PLDA를 사용합니다. PyTorch를 설치할 필요가 없도록 NumPy와 SciPy로 CPU 추론을 구현했습니다. PyanNet으로 발화 구간을, WeSpeaker로 목소리 특징을 구하고 pyannote의 VBx로 화자를 묶습니다. 쉼 전후의 목소리 비교, 구간 결합과 실시간 화자 추적은 이 앱의 구현이며 공식 파이프라인과 결과가 다를 수 있습니다.
- **두 언어를 섞어 쓰는 회의**에서는 가장 많이 쓰는 언어를 고르세요. 다른 지원 언어로 말한 문장은 그 언어로 적습니다. 언어가 바뀌면 모델이 한쪽을 빠뜨리는 일이 있어, 말소리는 있는데 글자가 없는 1.2초 이상의 구간을 따로 다시 분석합니다. 한 문장에 섞인 외국어 단어, 짧은 말, 빠르게 오가는 대화는 틀리기 쉽습니다. 번역은 하지 않습니다.
- 이름, 전문 용어, 짧은 맞장구, 먼 거리의 목소리, 다른 사람과 겹쳐 말한 내용은 잘못 기록될 수 있습니다. 한 채널에 섞인 여러 목소리를 모두 분리할 수는 없습니다. 화자가 모호한 발언은 **화자 미확인**으로 표시될 수 있습니다.
- 회의 중에도 처음부터 지금까지의 목소리를 약 3초마다 함께 비교해 지난 발언의 화자까지 바로잡습니다. 최근의 발언과 화자는 바뀔 수 있습니다. 회의 종료 후 전체 녹음을 조용한 지점에서 나누어 다시 분석하며 진행률을 표시합니다. 이때 이름이 없는 화자의 번호를 먼저 말한 순서대로 1번부터 다시 매기므로, 회의 중에 보던 번호와 다를 수 있습니다. 색은 그대로입니다. 최종 전문에서 이름과 문장을 확인하세요.

### 마이크 음질

- 가장 큰 차이는 거리에서 납니다. 말하는 사람들과 가깝게 놓으세요.
- 여러 사람의 목소리를 고르게 담으려면 내장 또는 USB 마이크를 권합니다. 블루투스 마이크를 선택하면 시작 화면에 안내가 표시됩니다.
- 입력 음량이 0이거나, 소리가 찢어지거나, 들어오지 않거나, 말소리가 주변 소음에 묻히면 알려 줍니다.
- 입력이 여러 개인 오디오 장치에서는 말소리가 크게 들리는 입력을 더 많이 반영합니다. 잡음만 들어오는 입력은 빠지고, 서로 다른 마이크 앞에 앉은 사람은 모두 녹음됩니다.
- 작게 녹음된 회의는 듣기 좋도록 보관본과 내보낸 M4A의 음량을 높입니다. 회의 전체에 같은 배율을 쓰며, 음성 인식에는 원래 소리를 씁니다.
- macOS의 음성 분리 같은 소음 제거는 쓰지 않습니다. 통화하는 한 사람에게 맞춘 기능이라 멀리 있는 참석자의 목소리를 지울 수 있습니다.
- 녹음 중에는 Mac이 저절로 잠들지 않습니다. 덮개를 닫으면 잠들 수 있습니다.

### 목소리 기억

- 기본으로 꺼져 있습니다. 참여자의 동의를 받은 뒤 **설정**에서 켭니다. 0.9에서 이미 쓰고 있었다면 그 설정을 유지합니다. 이름을 입력한 화자의 발언이 약 3초 이상 쌓이면 이름과 목소리 특징(숫자 256개)을 저장합니다. 목소리 표본에는 녹음이나 발언 내용이 들어가지 않습니다. 저장 여부는 화면 아래 막대에 표시됩니다.
- 다음 회의에서 비슷한 목소리가 약 3초 이상 들리면 이름과 **자동** 표시가 나타납니다. 그 전에는 **화자 1**처럼 보입니다. 비슷한 정도가 낮거나 두 사람과 비슷하면 이름을 붙이지 않습니다. 확실하지 않을 때 참새를 누르면 비슷한 목소리의 이름을 제안합니다. 같은 사람을 두 이름으로 저장했다면 하나를 삭제하세요.
- 자동으로 붙은 이름은 틀릴 수 있습니다. 참새를 눌러 고치거나, 맞으면 그대로 **적용**을 누르세요. 확인한 목소리만 표본으로 추가되며 한 사람당 최근 8개를 보관합니다. TXT에는 자동 표시 없이 이름만 들어갑니다.
- 시작 화면 오른쪽 위의 톱니바퀴를 눌러 **설정**을 열고, **목소리 기억**에서 기능을 켜고 끄거나 저장된 목소리를 삭제합니다. 기능을 꺼도 저장된 목소리는 삭제할 때까지 남습니다.
- `~/Library/Containers/watson.sparrow.hopping/Data/Library/Application Support/Sparrow Hopping/voices.json`에 저장하며 회의록과 같은 키로 암호화합니다. 앱을 지워도 남으므로 필요 없으면 먼저 삭제하세요.
- 사람을 식별하기 위한 목소리 특징은 민감정보에 해당할 수 있습니다. 참여자에게 알리고 동의를 받은 뒤 사용하세요.

### 보관과 문제 해결

**저장 위치와 암호 키**

- 녹음과 전사는 이 Mac에서 처리합니다. 모든 회의를 `~/Library/Containers/watson.sparrow.hopping/Data/Library/Application Support/Sparrow Hopping/Meetings`에 AES-256으로 암호화해 보관합니다. 파일 개수, 크기, 날짜는 암호화와 관계없이 보입니다.
- 0.9에서 업데이트하면 처음 열 때 기존 회의록과 목소리를 새 위치로 복사합니다. 원본은 `~/Library/Application Support/Sparrow Hopping`에 그대로 남습니다. 새 회의는 0.9에 보이지 않습니다.
- **설정 → 암호 키 백업 → 백업**에서 로그인 키체인의 암호 키를 암호로 보호해 다른 곳에 보관하세요. 이 파일에는 키만 들어 있습니다. 필요할 때 같은 화면의 **복원**으로 키를 되찾을 수 있습니다.
- **키와 백업을 모두 잃으면 기존 회의록과 목소리를 열 수 없습니다.** 열 수 없는 회의록과 저장된 목소리를 모두 삭제하면 새 키로 저장을 시작할 수 있지만, 삭제한 데이터는 복구할 수 없습니다.
- 업데이트 뒤 macOS가 앱 실행, 마이크, 키체인 접근을 다시 물을 수 있습니다. 권한을 요청한 앱이 Sparrow Hopping인지 확인하고 허용하세요.

**녹음 중 저장 공간과 복구**

- 녹음 중 임시 파일은 암호화하지 않지만, 만든 직후 이름이 제거되어 앱이 비정상 종료되어도 남지 않습니다. 임시 공간은 1시간당 약 350 MB가 필요합니다.
- 회의 중에 전문과 소리를 약 30초마다 암호화해 저장합니다. 앱이나 Mac이 갑자기 꺼지면 다음에 열 때 녹음을 복구합니다. 마지막 30초가량은 남지 않을 수 있습니다. 키체인 접근을 거부하는 등으로 복구하지 못하면 화면에 알리고, **회의록**을 열 때 다시 시도합니다. 회의 중에 앱을 직접 종료하면 그때까지의 소리와 전문을 모두 저장합니다. 회의 중 추가 공간은 1시간당 약 115 MB이고, 회의가 끝나면 압축본으로 바꿉니다. 여유 공간이 1 GB보다 적으면 녹음을 시작하지 않습니다.
- 음성 엔진이 멈추면 녹음을 계속하면서 엔진을 다시 시작합니다. 세 번 넘게 실패하면 실시간 표시만 멈추고, 회의가 끝난 뒤 전체 녹음을 분석합니다.

**마이크와 내장 모델 점검**

- **설정 → 문제 해결 → 기록 저장**으로 오류 기록을 파일로 만들 수 있습니다. 이름, 발언, 소리는 들어 있지 않습니다.
- 모델이 실행되지 않으면 시작 화면 오른쪽 위의 톱니바퀴를 눌러 **설정**을 열고, **내장 모델**의 **점검**을 누릅니다. 파일 무결성과 두 모델의 실행을 마이크 없이 확인합니다. [점검 완료 화면](docs/checked.png). 파일이 불완전하면 원래 ZIP을 새 폴더에 다시 풀어 주세요.
- 이전 버전의 설치 화면이나 읽기 토큰 입력란이 보인다면 이전 앱을 **⌘Q**로 종료하고 이 폴더의 **Sparrow Hopping.app**을 엽니다.
- 마이크가 인식되지 않으면 **시스템 설정 → 개인정보 보호 및 보안 → 마이크**에서 **Sparrow Hopping**을 허용하고 **사운드 → 입력**에서 신호를 확인합니다. 회의 중에 마이크 연결이 끊기면 원래 마이크나 시스템 마이크로 녹음을 이어가고, 끊긴 동안은 무음으로 채웁니다. 다른 마이크로 넘어가면 그 사실을 화면 아래에 계속 표시하고, 원래 마이크를 다시 연결하면 돌아갑니다. 20초 안에 마이크를 찾지 못하면 소리로 알리고 녹음을 마칩니다.

### 개발 및 검사

사용자가 앱을 열 때는 빌드 과정이 필요 없습니다. 소스에서 빌드하려면 macOS Swift SDK와 [uv](https://docs.astral.sh/uv)가 필요합니다. `bootstrap.sh`가 고정된 CPython 3.13, [해시로 고정한 패키지](engine/requirements.lock), [고정한 모델 원본](engine/assets.py)을 `.runtime`에 준비하고 SHA-256을 검사합니다. HANJARI_PYTHON과 HANJARI_MODELS로 다른 경로를 지정할 수 있습니다. `SPARROW_IDENTITY`에 인증서 이름을 넣으면 앱과 그 안의 모든 프로그램을 그 인증서로 서명합니다.

pyannote 모델을 새로 내려받을 때는 [모델 페이지](https://huggingface.co/pyannote/speaker-diarization-community-1)에서 약관에 동의하고 해당 계정의 읽기 토큰을 `HF_TOKEN` 환경 변수로 설정하세요. `.runtime/models`에 검증된 모델이 있거나 `--models-from`으로 가져오면 토큰 없이 진행할 수 있습니다. 예를 들어 응용 프로그램 폴더에 앱이 설치되어 있다면 아래 첫 명령 대신 `./scripts/bootstrap.sh --models-from "/Applications/Sparrow Hopping.app/Contents/Resources/models"`를 실행하세요.

~~~sh
./scripts/bootstrap.sh
./scripts/build.sh
./scripts/test.sh
./scripts/test-sandbox.sh
./scripts/render.sh
./scripts/package.sh
~~~

`./scripts/render.sh`는 두 언어와 다양한 창 크기, 다크 모드와 고대비 설정을 조합한 화면을 `.build/`에 만듭니다. [`./scripts/previews.sh`](scripts/previews.sh)를 실행하면 예제 회의로 이 문서에서 사용하는 한국어와 영어 화면을 다시 렌더링해 `docs/`에 저장합니다.

검사는 실제 마이크를 열지 않습니다. 실제 모델로 전사하는 검사는 macOS가 네트워크 접근을 모두 차단한 상태에서 실행합니다([offline.sh](scripts/offline.sh)). 이 Mac에 있는 경우 pyannote 예제 녹음과 한국어 시스템 음성 미리듣기, macOS의 여러 언어 음성을 사용합니다. 시험 파일은 앱과 ZIP에 포함하지 않습니다. 패키징 단계에서 새 경로에 ZIP을 풀고 서명과 모델, Swift와 Python 통신, 실시간 결과와 UTF-8 출력을 검사합니다.

`test.sh --fast`는 모델이 필요 없는 검사만 합니다. `test-sandbox.sh`는 완성된 앱과 같은 권한으로 네트워크 차단, 기존 파일 보호, 키체인, 실제 전사를 확인합니다. 지원할 가장 느린 Mac에서는 `tests/soak.py`로 긴 회의의 처리 시간과 메모리를 재 보세요. 화자 구분을 바꿨다면 정답 라벨이 있는 실제 회의 녹음으로 `tests/speakers.py`를 실행해 전후를 비교하세요. 배포할 때는 ZIP과 함께 만들어지는 `.sha256` 파일을 같이 전달합니다. 자동으로 실행되는 검사는 없으므로 올리기 전에 직접 실행하고, 지원하는 이전 macOS(14부터)에서도 따로 확인하세요.

경고 없이 열리는 앱을 배포하려면 Apple Developer ID 인증서로 빌드하고 공증을 받은 뒤 패키징합니다. `notarize.sh`는 앱을 Apple에 올립니다. `--check`를 붙이면 올리지 않고 서명만 확인합니다. 프로필은 `xcrun notarytool store-credentials`로 한 번 만들어 둡니다.

~~~sh
SPARROW_IDENTITY="Developer ID Application: 이름 (팀 ID)" ./scripts/build.sh
SPARROW_NOTARY=프로필 ./scripts/notarize.sh
./scripts/package.sh
~~~

한국어 음성 미리듣기 세 개가 있는 Mac에서는 다음 명령으로 30초간 실제 입력 속도를 재현할 수 있습니다. 음량 차이, 약한 잔향과 잡음을 더한 한 채널 음성을 전송하고, 여섯 발언의 화자 순서와 시각 및 임시 파일 정리를 확인합니다. 실제 회의실에서의 정확도는 마이크와 음향 조건에 따라 달라집니다.

~~~sh
"Sparrow Hopping.app/Contents/Resources/python/bin/python3.13" -IB tests/room_replay.py
~~~

[모델 및 라이브러리 출처와 라이선스](licenses/THIRD_PARTY.md)
