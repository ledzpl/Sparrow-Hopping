# Sparrow Hopping 0.13.0

[English](#english) · [한국어](#한국어)

## English

An app for Apple silicon Macs that records a meeting with one microphone and writes down who said what, in 14 languages. The transcript shows the time since the meeting started, the speaker's name and their words, and you can save it as a text file.

- **No network needed.** Recording, speech recognition, speaker separation and voice memory all work with the internet off.
- **Never leaves this Mac.** The app runs in the macOS sandbox without permission to use the network, so macOS itself blocks every connection.
- **Encrypted when saved.** Transcripts, recordings and remembered voices are saved with AES-256. Files you export are not encrypted.

![Sparrow Hopping start screen](docs/idle-en.png)

[Dark mode](docs/idle-dark-en.png) · [Live transcript](docs/live-en.png) · [Saved meetings](docs/library-en.png)

### Get started

1. Download [**Sparrow-Hopping-macOS.zip**](https://github.com/ledzpl/Sparrow-Hopping/releases/latest/download/Sparrow-Hopping-macOS.zip) (1.9 GB) and unzip it. Quit any earlier version with **⌘Q**, move **Sparrow Hopping.app** to Applications and open it. If macOS blocks it, see [Opening it on another Mac](#opening-it-on-another-mac).
2. Choose the meeting room microphone under **Microphone** on the start screen and place it in the middle of the table. Let everyone know you are recording.
3. Under **Language**, choose the language used most in the meeting. Click **Start Meeting** and allow microphone access the first time. Recording starts right away, and once the speech engine has loaded, text appears from the first words. Leave **Max people** on **Auto** unless you know the most people who will attend.
4. Each sparrow on the wire is a participant. Click one, such as **Speaker 1**, to enter a name. It applies to everything that speaker said in this meeting. Hover over a sparrow to highlight that person’s remarks in the transcript and on the timeline.
5. Click **End Meeting** to turn off the mic and start the final analysis. If you cannot wait, **Finish with Live Text** keeps the text shown so far. Use the pencil beside a remark to fix its text or speaker.
6. The transcript and recording are encrypted and kept automatically, titled with the time the meeting started. Click **Meetings** on the start screen to open, play or delete them. Search by date, name or words. Click a timestamp to listen from there. Drag the slider or use the 10-second buttons to choose a position, even before you press Play.
7. To use a file elsewhere, choose **Export**. Exported TXT and M4A files are **not encrypted**.

Requires **macOS 14 or later on Apple silicon**. The models are included, so there is nothing else to install. This build is signed locally and is not notarized by Apple.

### Opening it on another Mac

Because the app is not notarized, macOS may block it the first time. Do this only if you got the ZIP from someone you trust.

1. Open the app once and close the warning.
2. Open **System Settings → Privacy & Security** and scroll down to **Security**.
3. Click **Open Anyway** next to the message about Sparrow Hopping, then confirm with your password or Touch ID. You only need to do this once.

If there is no **Open Anyway** button on a work Mac, your organization may not allow it. Ask your IT team.

### Good to know

- **Language:** the app appears in Korean if Korean is above English in **System Settings → General → Language & Region**, and in English otherwise. You can set the language for this app alone under **Applications** on the same screen.
- **Spoken languages:** Korean, English, Japanese, Chinese, French, German, Italian, Spanish, Portuguese, Greek, Dutch, Polish, Vietnamese and Arabic. The first choice is the language of your Mac, whatever language the app appears in. Choose it yourself when you know it, because **Detect** can misread short remarks.
- **Meetings in two languages:** choose the language used most. Sentences in another supported language are written in that language, and parts the model leaves out are analyzed once more. Foreign words inside a sentence, short remarks and quick changes of language are more likely to be wrong. Nothing is translated.
- **Accuracy:** names, technical terms, distant voices and people talking over each other may be transcribed incorrectly. Words appear a few seconds late and may change until the final analysis is done, so check the final transcript. There, people without a name are numbered again from 1 in the order they first spoke, so a number can differ from the one shown during the meeting. Colors stay the same. A bubble with three dots marks text still being analyzed, and two overlapping bubbles mark people talking at once.
- **Hover over the timeline** to preview the speaker, timestamp and first line of a remark. Click to jump to it, or hold the button down and drag to move through the meeting. The buttons at the top right let you search the transcript, change the text size and hide the sparrows. The timeline stays visible when you hide them. You can preview all four text sizes in **Settings**.
- **Better sound:** distance matters most, so keep the microphone close to the people speaking. Prefer a built-in or USB microphone, because Bluetooth ones have lower quality and favor one person. The app warns you when the input volume is 0, the sound distorts, no sound comes in, or speech hardly rises above the background noise. On a device with several inputs, those that carry only noise are left out. Saved and exported recordings of quiet meetings are made louder for listening; recognition uses the original sound. macOS noise removal such as Voice Isolation is not used, because it is made for calls with one speaker and can remove distant voices.
- **Voice memory:** off until you turn it on in **Settings**, the gear at the top right of the start screen, with the participants' consent. Then, when you name someone who has spoken for about 3 seconds or more, the app saves their name and voice traits (256 numbers) so it can name them in later meetings. The bar at the bottom tells you whether the voice was saved. If a match is not certain, click the sparrow to see a suggested name. Automatic names can be wrong. If you already used it in version 0.9, your choice is kept.
- **What is kept:** every meeting. Files are in `~/Library/Containers/watson.sparrow.hopping/Data/Library/Application Support/Sparrow Hopping/Meetings`, encrypted with AES-256. The key is in your login keychain. **Without the key nothing can be opened**, so make a password-protected copy with **Settings → Key Backup** and keep it somewhere else. If the key is lost and there is no copy, delete the meetings that can't be opened and all saved voices. The app then makes a new key and can save again. **Export All** under **Meetings** saves everything as readable files. The file count, sizes and dates stay visible.
- **Coming from 0.9:** the first start copies your meetings and voices to the new place. The originals in `~/Library/Application Support/Sparrow Hopping` stay unchanged, so 0.9 still works, but new meetings do not appear there. Delete that folder yourself once everything is in place.
- **Prompts after an update:** the app has no Apple certificate, so macOS may ask again about the microphone, the keychain key, or opening a changed app. For the key, enter your Mac password and choose **Always Allow**.
- **If something fails:** text and sound are encrypted and saved about every 30 seconds. After a crash or power cut, the next start recovers the recording. If that fails, for example because you declined the keychain question, the app says so and tries again when you open **Meetings**. If you quit the app during a meeting, everything up to that moment is saved. If the speech engine stops, recording continues while it restarts. If the microphone is disconnected, recording goes on with the system microphone, and the gap is filled with silence. The app keeps showing which microphone is recording, and switches back when the first one is connected again. The app makes a sound if recording has to stop. Recording needs at least 1 GB of free space.
- **Saved voices:** names and voice traits are encrypted with the same key in `~/Library/Containers/watson.sparrow.hopping/Data/Library/Application Support/Sparrow Hopping/voices.json` until you delete them. Voice traits can be sensitive personal data, so get participants' consent first.
- **The sky follows the time of day and the season.** The sun rises, climbs and sets behind the hills at roughly the time it does outside. The app estimates this from the date and your time zone, and never reads your location. A crescent moon replaces the sun at night and in Dark Mode. Clouds drift and the water glitters while the window is in front. They stay still behind other windows, in Low Power Mode and with Reduce Motion. In **Meetings**, each thumbnail shows the sky at the time that meeting started. The app follows the Mac’s appearance and accessibility settings. Differentiate Without Color adds speaker numbers and patterns to the timeline.
- **If the models do not run:** open **Settings** and click **Check** under **Built-in Models**. If files are missing, unzip the original ZIP into a new folder. **Troubleshooting → Save Log** saves error codes for whoever supports you, without names, words or sound.

### Keyboard shortcuts

| Task | Keys |
| --- | --- |
| Start or end a meeting | **⌘R** or **⌘.** |
| New meeting or saved meetings | **⌘N** or **⌘L** |
| Find names, words or timestamps | **⌘F** |
| Next or previous match | **⌘G** or **⇧⌘G** |
| Hide or show speakers while keeping your place in search | **⇧⌘F** |
| Larger, smaller or default transcript text | **⌘+**, **⌘−** or **⌘0** |
| Play or pause | **⌘P** |
| Copy the transcript | **⇧⌘C** |
| Export the transcript or recording | **⌘S** or **⇧⌘S** |
| Settings | **⌘,** |

[Model and library sources and licenses](licenses/THIRD_PARTY.md). The Korean section below has more detail, including how to build and test the app.

## 한국어

회의실에서 마이크 하나로 여러 사람의 발언을 14개 언어로 기록하는 Apple Silicon Mac용 앱입니다. 회의가 시작된 뒤 흐른 시간, 화자 이름, 발언 순서로 전문을 표시하고 저장합니다.

- **네트워크가 필요 없습니다.** 녹음, 음성 인식, 화자 구분, 목소리 기억이 모두 인터넷을 꺼도 작동합니다.
- **이 Mac을 벗어나지 않습니다.** 앱은 네트워크 권한 없이 macOS 샌드박스에서 실행되므로, 모든 연결을 macOS가 차단합니다.
- **암호화해 저장합니다.** 전문, 녹음, 기억한 목소리를 AES-256으로 암호화해 저장합니다. 내보낸 파일은 암호화되지 않습니다.

![Sparrow Hopping의 회의 준비 화면](docs/idle.png)

### 바로 실행하기

1. [**Sparrow-Hopping-macOS.zip**](https://github.com/ledzpl/Sparrow-Hopping/releases/latest/download/Sparrow-Hopping-macOS.zip) (1.9 GB)을 내려받아 압축을 풉니다. 이전 버전이 실행 중이면 **⌘Q**로 종료하고, **Sparrow Hopping.app**을 응용 프로그램 폴더로 옮겨 엽니다. macOS가 실행을 막으면 [다른 Mac에서 처음 열기](#다른-mac에서-처음-열기)를 따르세요.
2. 시작 화면의 **마이크**에서 회의실 마이크를 선택하고 테이블 중앙에 놓습니다. 참석자에게 녹음 사실을 알립니다.
3. **회의 언어**에서 회의에 가장 많이 쓰는 언어를 고릅니다. **회의 시작**을 누르고, 처음이면 마이크 접근을 허용합니다. 녹음은 바로 시작되고, 음성 엔진이 준비되면 첫 발언부터 표시됩니다. **최대 인원**의 기본값은 **자동**입니다. 인원수 상한을 아는 경우에만 바꿉니다.
4. 전깃줄에 앉은 참새가 참여자입니다. **화자 1** 같은 참새를 눌러 이름을 입력합니다. 이 회의에서 같은 화자로 분류된 앞뒤 발언에 모두 적용됩니다. 설정에서 **목소리 기억**을 켜면 다음 회의부터 이름을 자동으로 표시합니다.
5. **회의 종료**를 누르면 마이크가 꺼지고 최종 분석이 시작됩니다. 기다리기 어려우면 **실시간 기록으로 마치기**를 눌러 지금까지 표시된 전문을 쓸 수 있습니다. 발언 오른쪽 연필을 누르면 한 줄의 화자나 문장을 고칠 수 있습니다.
6. 전문과 녹음은 자동으로 암호화해 보관하며, 제목은 **2026년 12월 30일 14시 12분**처럼 회의 시작 시각입니다. 시작 화면의 **회의록**에서 날짜, 이름, 발언으로 찾아 다시 열고, 듣고, 삭제할 수 있습니다. 발언의 시각을 누르면 그 부분부터 재생합니다. 재생 전에도 슬라이더를 끌거나 10초 이동 버튼으로 시작 위치를 고를 수 있습니다.
7. 다른 곳에서 쓸 파일이 필요하면 **내보내기**를 누릅니다. 내보낸 TXT와 M4A는 **암호화되지 않습니다**.

앱에 두 모델과 실행 환경이 들어 있습니다. 첫 실행부터 인터넷, Hugging Face 토큰, Homebrew, uv 또는 별도 Python 설치가 필요 없습니다. **Apple Silicon 칩이 탑재된 macOS 14 이상**에서 사용합니다. 이 빌드는 로컬 임시 서명으로 만들었으며 Apple 공증을 받지 않았습니다.

### 다른 Mac에서 처음 열기

Apple 공증을 받지 않은 앱이라 처음 열 때 macOS가 막을 수 있습니다. 믿을 수 있는 사람에게 받은 ZIP일 때만 진행하세요.

1. 앱을 한 번 열고 경고 창을 닫습니다.
2. **시스템 설정 → 개인정보 보호 및 보안**을 열고 아래쪽 **보안**으로 이동합니다.
3. Sparrow Hopping 안내 옆의 **그래도 열기**를 누르고 암호나 Touch ID로 확인합니다. 한 번만 하면 됩니다.

회사에서 관리하는 Mac에 **그래도 열기**가 보이지 않으면 조직에서 막았을 수 있으니 IT 담당자에게 문의하세요.

[다크 모드](docs/idle-dark.png) · [실시간 기록](docs/live.png) · [회의록 목록](docs/library.png) · [다시 듣기](docs/transcript.png) · [전문 검색](docs/search.png) · [설정](docs/setup.png)

### 화면 읽는 법

- 방금 말한 사람의 참새가 날개를 퍼덕이며 깡충 뜁니다. 사람은 목도리 색으로 구분합니다. 분석을 거친 뒤 움직이므로 실제 말보다 몇 초 늦습니다. 이름 옆 숫자는 전체 발언 시간 중 그 사람의 비율입니다. 참새 위에 포인터를 올리면 해당 화자의 발언과 시간대가 함께 강조됩니다.
- 참새 아래 색 띠에 포인터를 올리면 화자와 시각, 발언의 첫 줄을 미리 볼 수 있습니다. 누르면 해당 발언으로 이동하고, 누른 채 끌면 회의를 따라 훑어볼 수 있습니다. 다른 사람과 겹친 발언은 아래쪽 절반에 표시합니다.
- 회의 화면 오른쪽 위 버튼으로 전문을 검색하고, 글자 크기를 네 단계 중에서 고르고, 참새를 접습니다. 참새를 접어도 [시간대와 전문](docs/folded.png)이 남고 검색 위치가 유지됩니다. **설정**에서는 예문을 보면서 글자 크기를 고를 수 있습니다.
- 시작 화면 아래쪽이나 회의 화면과 회의록 목록 위쪽의 자물쇠를 누르면 오프라인 처리와 암호화에 대한 안내가 열립니다. 좁은 창에서는 위쪽의 **오프라인 · 암호화** 문구 대신 자물쇠만 표시됩니다.
- 화면 언어는 macOS를 따릅니다. **시스템 설정 → 일반 → 언어 및 지역**에서 한국어가 영어보다 위에 있으면 한국어로, 그 외에는 영어로 표시합니다. 같은 화면의 **응용 프로그램**에서 이 앱의 언어만 따로 고를 수 있습니다. [영어 화면](docs/idle-en.png).
- 받아쓰는 언어는 화면 언어와 별개이며 시작 화면의 **회의 언어**에서 고릅니다. 한국어, 영어, 일본어, 중국어, 프랑스어, 독일어, 이탈리아어, 스페인어, 포르투갈어, 그리스어, 네덜란드어, 폴란드어, 베트남어, 아랍어를 지원합니다. 처음에는 Mac의 언어로 정해지고, 0.9의 회의록을 가져왔다면 한국어로 정해집니다. **자동 감지**는 짧은 말을 다른 언어로 적을 수 있으니, 언어를 알면 직접 고르세요.
- 배경의 하늘은 시각과 계절을 따라갑니다. 해가 뜨고 높아졌다가 산 뒤로 지는 때를 날짜와 시간대로 어림하며, 위치 정보는 읽지 않습니다. 밤이나 다크 모드에서는 해 대신 초승달이 뜹니다. 창이 앞에 보이는 동안에는 구름이 천천히 흐르고 물결이 반짝입니다. 다른 창 뒤에 있거나 **저전력 모드** 또는 **동작 줄이기**가 켜져 있으면 멈춥니다. **회의록** 목록의 작은 그림은 각 회의를 시작한 때의 하늘을 보여 줍니다. 라이트 모드와 다크 모드, **동작 줄이기**, **대비 증가**, **투명도 감소**는 macOS 설정을 따릅니다. **색상 없이 구별**을 켜면 화자 번호와 시간대 무늬가 함께 표시됩니다.

### 단축키

| 작업 | 키 |
| --- | --- |
| 회의 시작과 종료 | **⌘R**, **⌘.** |
| 새 회의와 회의록 목록 | **⌘N**, **⌘L** |
| 이름, 발언, 시각 찾기 | **⌘F** |
| 다음 결과와 이전 결과 | **⌘G**, **⇧⌘G** |
| 화자 접기와 펼치기 | **⇧⌘F** |
| 전문 글자 크게, 작게, 기본 크기로 | **⌘+**, **⌘−**, **⌘0** |
| 재생과 일시 정지 | **⌘P** |
| 전문 복사 | **⇧⌘C** |
| 전문과 녹음 내보내기 | **⌘S**, **⇧⌘S** |
| 설정 | **⌘,** |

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
- 내장 또는 USB 마이크를 권합니다. 블루투스 마이크는 음질이 낮고 한 사람의 목소리에 맞춰져 있어, 선택하면 안내를 표시합니다.
- 입력 음량이 0이거나, 소리가 찢어지거나, 들어오지 않거나, 말소리가 주변 소음에 묻히면 알려 줍니다.
- 입력이 여러 개인 오디오 장치에서는 말소리가 크게 들리는 입력을 더 많이 반영합니다. 잡음만 들어오는 입력은 빠지고, 서로 다른 마이크 앞에 앉은 사람은 모두 녹음됩니다.
- 작게 녹음된 회의는 듣기 좋도록 보관본과 내보낸 M4A의 음량을 높입니다. 회의 전체에 같은 배율을 쓰며, 음성 인식에는 원래 소리를 씁니다.
- macOS의 음성 분리 같은 소음 제거는 쓰지 않습니다. 통화하는 한 사람에게 맞춘 기능이라 멀리 있는 참석자의 목소리를 지울 수 있습니다.
- 녹음 중에는 Mac이 저절로 잠들지 않습니다. 덮개를 닫으면 잠들 수 있습니다.

### 목소리 기억

- 기본으로 꺼져 있습니다. 참여자의 동의를 받은 뒤 **설정**에서 켭니다. 0.9에서 이미 쓰고 있었다면 그 설정을 유지합니다. 켜면 이름을 입력한 화자가 약 3초 이상 말하면 이름과 목소리 특징(숫자 256개)을 저장합니다. 목소리와 함께 녹음이나 발언 내용을 저장하지는 않습니다. 저장했는지는 화면 아래 막대에 표시됩니다.
- 다음 회의에서 비슷한 목소리가 약 3초 이상 들리면 이름과 **자동** 표시가 나타납니다. 그 전에는 **화자 1**처럼 보입니다. 비슷한 정도가 낮거나 두 사람과 비슷하면 이름을 붙이지 않습니다. 확실하지 않을 때 참새를 누르면 비슷한 목소리의 이름을 제안합니다. 같은 사람을 두 이름으로 저장했다면 하나를 삭제하세요.
- 자동으로 붙은 이름은 틀릴 수 있습니다. 참새를 눌러 고치거나, 맞으면 그대로 **적용**을 누르세요. 확인한 목소리만 표본으로 추가되며 한 사람당 최근 8개를 보관합니다. TXT에는 자동 표시 없이 이름만 들어갑니다.
- 시작 화면 오른쪽 위의 톱니바퀴를 눌러 **설정**을 열고, **목소리 기억**에서 기능을 켜고 끄거나 저장된 목소리를 삭제합니다. 기능을 꺼도 저장된 목소리는 삭제할 때까지 남습니다.
- `~/Library/Containers/watson.sparrow.hopping/Data/Library/Application Support/Sparrow Hopping/voices.json`에 저장하며 회의록과 같은 키로 암호화합니다. 앱을 지워도 남으므로 필요 없으면 먼저 삭제하세요.
- 사람을 식별하기 위한 목소리 특징은 민감정보에 해당할 수 있습니다. 참여자에게 알리고 동의를 받은 뒤 사용하세요.

### 보관과 문제 해결

- 녹음과 전사는 이 Mac에서 처리합니다. 모든 회의를 `~/Library/Containers/watson.sparrow.hopping/Data/Library/Application Support/Sparrow Hopping/Meetings`에 AES-256으로 암호화해 보관합니다. 파일 개수, 크기, 날짜는 암호화와 관계없이 보입니다.
- **0.9에서 넘어올 때:** 처음 열면 기존 회의록과 목소리를 새 위치로 복사합니다. 원본은 `~/Library/Application Support/Sparrow Hopping`에 그대로 두므로 0.9도 계속 열 수 있지만, 새 회의는 0.9에 보이지 않습니다. 모두 옮겨진 것을 확인한 뒤 필요 없으면 원본 폴더를 직접 지우세요.
- 암호 키는 로그인 키체인에 있습니다. **키가 지워지면 회의록을 열 수 없으니** **설정 → 암호 키 백업**에서 암호로 보호한 백업을 만들어 다른 곳에 보관하세요. 키도 백업도 없다면 열 수 없는 회의록과 저장된 목소리를 모두 삭제하세요. 그러면 새 키를 만들어 다시 저장할 수 있습니다. 회의록의 **모두 내보내기**는 전체를 일반 파일로 저장합니다.
- Apple 인증서 없이 만든 앱이라 업데이트한 뒤 macOS가 마이크, 키체인, 바뀐 앱 실행을 다시 물을 수 있습니다. 키체인은 Mac 암호를 입력하고 **항상 허용**을 누르세요.
- 녹음 중 임시 파일은 암호화하지 않지만, 만든 직후 이름이 제거되어 앱이 비정상 종료되어도 남지 않습니다. 임시 공간은 1시간당 약 350 MB가 필요합니다.
- 회의 중에 전문과 소리를 약 30초마다 암호화해 저장합니다. 앱이나 Mac이 갑자기 꺼지면 다음에 열 때 녹음을 복구합니다. 마지막 30초가량은 남지 않을 수 있습니다. 키체인 접근을 거부하는 등으로 복구하지 못하면 화면에 알리고, **회의록**을 열 때 다시 시도합니다. 회의 중에 앱을 직접 종료하면 그때까지의 소리와 전문을 모두 저장합니다. 회의 중 추가 공간은 1시간당 약 115 MB이고, 회의가 끝나면 압축본으로 바꿉니다. 여유 공간이 1 GB보다 적으면 녹음을 시작하지 않습니다.
- 음성 엔진이 멈추면 녹음을 계속하면서 엔진을 다시 시작합니다. 세 번 넘게 실패하면 실시간 표시만 멈추고, 회의가 끝난 뒤 전체 녹음을 분석합니다.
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

[화면 이미지 갱신 스크립트](scripts/previews.sh)를 실행하면 예제 회의로 이 설명서의 화면 이미지를 다시 만듭니다.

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
