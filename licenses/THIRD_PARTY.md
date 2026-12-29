# Sparrow Hopping 0.11.1 · 내장 구성 요소와 출처

## 모델

- [Cohere Labs, Cohere Transcribe 2.0](https://huggingface.co/CohereLabs/cohere-transcribe-2.0)과 [Handy의 GGUF Q8_0 변환본](https://huggingface.co/handy-computer/cohere-transcribe-2.0-gguf/tree/c5ee570b152bafdede71a08da15a10526d889209). Handy가 배포한 GGUF 파일을 변경 없이 사용합니다. [Apache License 2.0](Apache-2.0.txt).
- [pyannote, Speaker Diarization Community-1](https://huggingface.co/pyannote/speaker-diarization-community-1/tree/3533c8cf8e369892e6b79ff1bf80f7b0286a54ee). [Creative Commons Attribution 4.0 International](https://creativecommons.org/licenses/by/4.0/). Hugo Bredin 및 pyannote 연구진의 화자 구분 모델입니다. 원본 가중치, PLDA, 설정과 출처 문서를 그대로 사용합니다. Sparrow Hopping에서 별도로 만든 파일은 모델의 텐서 위치를 설명하는 tensors.json입니다. 추론, 실시간 처리, 구간 결합과 화자 배정은 Sparrow Hopping의 구현이며 공식 파이프라인과 결과가 다를 수 있습니다.
- [WeSpeaker ResNet34](https://huggingface.co/pyannote/wespeaker-voxceleb-resnet34-LM)와 BUT Speech@FIT PLDA의 세부 출처 및 연구자 표기는 [embedding/README.md](../models/community-1/embedding/README.md) 및 [plda/README.md](../models/community-1/plda/README.md)에 있습니다.

## 추론 프로그램

- [transcribe.cpp 0.6.0](https://github.com/handy-computer/transcribe.cpp/tree/v0.6.0). Copyright © 2026 The transcribe.cpp authors. MIT. ggml을 비롯한 네이티브 라이브러리의 저작권 표기는 transcribe_cpp_native-0.6.0.dist-info/licenses에 있습니다.
- [pyannote.audio](https://github.com/pyannote/pyannote-audio). Copyright © 2019, 2020, 2023 CNRS. [MIT](pyannote-audio-MIT.txt). PyanNet, SincNet과 WeSpeaker 모델의 구조를 참고하여 NumPy 기반의 CPU 추론을 구현했습니다. [Asteroid filterbanks](asteroid-filterbanks-MIT.txt), [WeSpeaker](WeSpeaker.txt)도 참고했습니다.
- [VBx](https://github.com/BUTSpeechFIT/VBx). [Apache License 2.0](Apache-2.0.txt). pyannote.audio 4.2.0에서 제공한 vbx.py를 pyannote_vbx.py라는 이름으로 포함했습니다. 파일 안에 저자와 변경 이력이 있습니다.
- [CPython](https://www.python.org/) 3.13.18, [python-build-standalone](https://github.com/astral-sh/python-build-standalone). [Python 라이선스](../python/lib/python3.13/LICENSE.txt).
- [NumPy](https://numpy.org/) 2.6.0, [SciPy](https://scipy.org/) 1.18.1과 번들 라이브러리의 저작권 및 라이선스는 python/lib/python3.13/site-packages 안의 해당 .dist-info 폴더에서 확인할 수 있습니다.
