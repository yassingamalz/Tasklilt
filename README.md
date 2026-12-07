# Tasklilt

Tasklilt turns a recording into editable tasks. Speak Italian, English or Egyptian Arabic, including a mix in one recording. Review the transcript and suggested dates and projects before saving.

## Run locally

Dependencies are Flutter 3.50.2, Python 3.12 and a modern browser.

```sh
python3 -m venv .venv
. .venv/bin/activate
pip install -r backend/requirements.txt
(cd app && flutter pub get && flutter build web --no-web-resources-cdn)
python -m uvicorn backend.main:app --host 127.0.0.1 --port 3000 --env-file .env
```

Create `.env` from `.env.example` before using `--env-file`, or omit the flag for the demo. Open `http://localhost:3000` and choose **Try a sample** to test the full review and save flow without credentials. Add `--dart-define=TASKLILT_SAMPLE_DATA=true` to the Flutter build to populate the dashboard with a sample workspace on first launch.

Set `CO_API_KEY` in the backend environment for live capture. The backend sends recorded audio to Cohere Transcribe 2 and the transcript and category aliases to Cohere Command A+ for task extraction. Recordings are not kept by Tasklilt. Tasks and projects are stored locally on the device or in browser SQLite. Browser microphone access requires HTTPS or localhost.

## Mobile

Use `flutter run --dart-define=TASKLILT_API_URL=https://your-backend.example` from `app/`. Use an HTTPS backend reachable from the device. Android debug builds can also use `http://10.0.2.2:3000` with an emulator and the host backend. Android uses a JDK (JDK 21 was used for development), SDK 37 and the NDK declared by Flutter. iOS requires macOS and Xcode.

Mobile reminders use device notifications. Android uses inexact delivery, which the operating system may delay. Web reminders appear in the open app.

## Checks

```sh
python -m unittest discover -s backend/tests -v
(cd app && flutter analyze && flutter test)
```

Live code-switching quality should be evaluated with real mixed-language recordings and technical names. The sample is a fixed example for testing editing and saving. The backend tests simulate the provider response and exercise task and temporal validation.

## Assets

The brand mark and voice artwork were generated for Tasklilt. Manrope and Noto Sans Arabic are distributed under their included SIL Open Font licenses. The web SQLite runtime and worker come from the sqlite3.dart 3.9.3 and Drift 2.35.4 releases with their included licenses.
