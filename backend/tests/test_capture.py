import json
import os
import unittest
from datetime import datetime, timezone
from unittest.mock import AsyncMock, patch
from zoneinfo import ZoneInfo

import httpx
from fastapi.testclient import TestClient

from backend.main import (
    Candidate, Category, Interpretation, app, category_for, extract, resolve_time,
)


class CaptureTest(unittest.TestCase):
    def setUp(self):
        self.client = TestClient(app)
        self.files = {"audio": ("capture.wav", b"RIFF0000WAVE" + b"\x00" * 36, "audio/wav")}
        self.metadata = {
            "recorded_at": "2026-12-07T09:00:00+01:00",
            "timezone_id": "Europe/Rome",
            "categories": '[{"id":"windchill","name":"Windchill","aliases":["Winchel"]},'
            '{"id":"lambo","name":"Lamborghini","aliases":["لامبورجيني"]}]',
        }

    def test_batch_and_dates(self):
        transcript = (
            "بكرة لازم أراجع الـ document بتاع Lamborghini وبعد كده per Windchill "
            "devo mandare il report entro giovedì, and remind me to call Marco at 3 PM."
        )
        result = Interpretation(tasks=[
            Candidate(title="راجع المستند", category_hint="لامبورجيني", due="",
                      scheduled="2026-12-08T09:00", reminder="", temporal_note=""),
            Candidate(title="Mandare il report", category_hint="Winchel", due="2026-12-10",
                      scheduled="", reminder="", temporal_note=""),
            Candidate(title="Call Marco", category_hint="unknown", due="", scheduled="",
                      reminder="2026-12-07T15:00", temporal_note=""),
        ])
        with patch.dict(os.environ, {"CO_API_KEY": "test-key"}), patch(
            "backend.main.extract", new_callable=AsyncMock, return_value=(transcript, result)
        ) as extract:
            response = self.client.post("/api/v1/capture", data=self.metadata, files=self.files)
        self.assertEqual(response.status_code, 200, response.text)
        self.assertEqual(response.json()["transcript"], transcript)
        first, second, third = response.json()["tasks"]
        self.assertEqual(first["category_id"], "lambo")
        self.assertEqual(first["scheduled_at"], "2026-12-08T09:00:00+01:00")
        self.assertEqual(second["category_id"], "windchill")
        self.assertEqual(second["due_at"], "2026-12-10T23:59:59+01:00")
        self.assertEqual(second["reminder_at"], "2026-12-09T22:59:59Z")
        self.assertIsNone(third["category_id"])
        self.assertEqual(third["reminder_at"], "2026-12-07T15:00:00+01:00")
        self.assertEqual(extract.call_args.args[1]["weekday"], "Monday")

    def test_bad_timezone_and_unconfigured_provider(self):
        result = self.client.post(
            "/api/v1/capture", data={**self.metadata, "timezone_id": "Invalid/Zone"}, files=self.files
        )
        self.assertEqual(result.status_code, 422)
        with patch.dict(os.environ, {"CO_API_KEY": ""}):
            result = self.client.post("/api/v1/capture", data=self.metadata, files=self.files)
        self.assertEqual(result.status_code, 503)

    def test_provider_timeout(self):
        with patch.dict(os.environ, {"CO_API_KEY": "test-key"}), patch(
            "backend.main.extract", new_callable=AsyncMock, side_effect=httpx.ReadTimeout("test")
        ):
            response = self.client.post("/api/v1/capture", data=self.metadata, files=self.files)
        self.assertEqual(response.status_code, 504)

    def test_category_conflict_and_approximate_match(self):
        categories = [Category(id="windchill", name="Windchill", aliases=[])]
        self.assertEqual(category_for("Windchil", categories), "windchill")
        self.assertIsNone(category_for("Home", categories))
        categories.append(Category(id="other", name="Other", aliases=["Windchill"]))
        self.assertIsNone(category_for("Windchill", categories))

    def test_dst_offset_and_nonexistent_local_time(self):
        zone = ZoneInfo("Europe/Rome")
        now = datetime(2026, 3, 29, 0, 30, tzinfo=timezone.utc)
        self.assertEqual(resolve_time("+120m", now, zone).hour, 4)
        with self.assertRaises(ValueError):
            resolve_time("2026-03-29T02:30", now, zone)
        with self.assertRaises(ValueError):
            resolve_time("2026-10-25T02:30", now, zone)


class CohereAdapterTest(unittest.IsolatedAsyncioTestCase):
    async def test_transcribes_with_auto_and_interprets_structured_json(self):
        requests = []
        client_factory = httpx.AsyncClient

        def respond(request: httpx.Request) -> httpx.Response:
            requests.append(request)
            if request.url.path.endswith("/audio/transcriptions"):
                return httpx.Response(200, json={"text": "بكرة call Marco"})
            return httpx.Response(200, json={
                "message": {"content": [{"type": "text", "text": '{"tasks":[]}'}]}
            })

        def mock_client(*args, **kwargs):
            return client_factory(
                *args, **kwargs, transport=httpx.MockTransport(respond)
            )

        with patch("backend.main.httpx.AsyncClient", side_effect=mock_client):
            transcript, result = await extract(b"RIFF", {"timezone": "Europe/Rome"}, "test")
        self.assertEqual(transcript, "بكرة call Marco")
        self.assertEqual(result.tasks, [])
        self.assertEqual([r.url.path for r in requests], ["/v2/audio/transcriptions", "/v2/chat"])
        self.assertIn(b'name="language"\r\n\r\nauto', requests[0].content)
        self.assertIn(b'filename="capture.wav"', requests[0].content)
        chat = json.loads(requests[1].content)
        self.assertEqual(chat["response_format"]["type"], "json_object")
        self.assertIn("بكرة call Marco", chat["messages"][-1]["content"])


if __name__ == "__main__":
    unittest.main()
