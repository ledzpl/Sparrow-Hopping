"""Private protocol for the macOS client. stdin is raw 16 kHz Float32 mono PCM."""

import argparse
import faulthandler
import json
import os
import sys
from pathlib import Path

if __name__ == "__main__":
    sys.path.insert(0, str(Path(__file__).resolve().parent.parent))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("mode", choices=("check", "live"))
    parser.add_argument("directory", type=Path)
    parser.add_argument("--max-speakers", type=int, default=0, choices=range(17))
    parser.add_argument("--language", default="auto")
    args = parser.parse_args()

    # A crash in native code leaves the line it happened on in the local log.
    faulthandler.enable()
    # Native libraries must never write directly into the control stream.
    output = os.fdopen(os.dup(1), "w", encoding="utf-8", buffering=1)
    os.dup2(2, 1)
    os.environ.update(OMP_NUM_THREADS="4", VECLIB_MAXIMUM_THREADS="4",
                      HF_HUB_OFFLINE="1", PYANNOTE_METRICS_ENABLED="0")

    def emit(event, **kwargs):
        print(json.dumps({"event": event, **kwargs}, ensure_ascii=False, allow_nan=False),
              file=output, flush=True)

    from engine.assets import ModelError, say, trace, validate
    try:
        from engine.models import LANGUAGES, LocalModels
        from engine.worker import record
        if args.mode == "check":
            emit("status", message=say("내장 파일을 원본과 대조하고 있습니다.",
                                       "Comparing the built-in files with the originals."))
            validate(args.directory, full=True)
        else:
            emit("status", message=say("Cohere와 pyannote를 불러오고 있습니다.",
                                       "Loading Cohere and pyannote."))
        with LocalModels(args.directory, args.max_speakers,
                         args.language if args.language in LANGUAGES else None) as models:
            if args.mode == "check":
                emit("status", message=say("음성 인식과 화자 구분을 시험하고 있습니다.",
                                           "Testing speech recognition and speaker separation."))
                models.verify()
                emit("checked")
            else:
                record(models, sys.stdin.buffer, emit)
        return 0
    except BrokenPipeError:
        return 1
    except ModelError as exc:
        trace(exc.__cause__ or exc)
        emit("error", message=str(exc))
    except OSError as exc:
        trace(exc)
        if exc.errno == 28:
            emit("error", message=say("저장 공간이 부족합니다. 여유 공간을 확보해 주세요.",
                                      "Not enough storage. Free up some space."))
        else:
            emit("error", message=say("앱 파일이나 임시 녹음을 읽지 못했습니다. 여유 공간과 파일 접근 권한을 확인해 주세요.",
                                      "Couldn't read the app files or the temporary recording. Check free space and file permissions."))
    except MemoryError:
        emit("error", message=say("메모리가 부족합니다. 사용하지 않는 앱을 닫고 다시 시도해 주세요.",
                                  "Not enough memory. Close apps you are not using and try again."))
    except Exception as exc:
        trace(exc)
        # Never forward raw exceptions or meeting contents.
        emit("error", message=say(f"음성 처리 중 오류가 발생했습니다 ({type(exc).__name__}). 설정에서 내장 모델을 점검해 주세요.",
                                  f"Something went wrong while processing speech ({type(exc).__name__}). Check the built-in models in Settings."))
    return 1


if __name__ == "__main__":
    raise SystemExit(main())
