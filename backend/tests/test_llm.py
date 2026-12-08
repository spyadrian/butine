"""The LLM module against a simulated Anthropic API: what it accepts from the model."""

import json

import anthropic
import httpx2
import pytest

from app.services.llm import ClaudeLLM


class FakeAnthropic:
    """The Messages API answering each request with the next queued reply."""

    def __init__(self, *replies: httpx2.Response):
        self.replies = list(replies)
        self.requests: list[dict] = []

    def handle(self, request: httpx2.Request) -> httpx2.Response:
        self.requests.append(json.loads(request.content))
        return self.replies.pop(0)

    def llm(self) -> ClaudeLLM:
        http = httpx2.Client(transport=httpx2.MockTransport(self.handle))
        return ClaudeLLM(anthropic.Anthropic(api_key="test", http_client=http, max_retries=0))


def message(output: dict | str, stop_reason: str = "end_turn") -> httpx2.Response:
    text = output if isinstance(output, str) else json.dumps(output)
    return httpx2.Response(
        200,
        json={
            "id": "msg_1",
            "type": "message",
            "role": "assistant",
            "model": "claude-haiku-5-5",
            "content": [{"type": "text", "text": text}],
            "stop_reason": stop_reason,
            "stop_sequence": None,
            "usage": {"input_tokens": 300, "output_tokens": 20},
        },
    )


def test_writes_the_headline_with_claude_haiku():
    api = FakeAnthropic(message({"headline": "  Small models learn to fold proteins.  "}))

    headline = api.llm().write_headline("A title", "An abstract.")

    assert headline == "Small models learn to fold proteins."
    assert api.requests[0]["model"] == "claude-haiku-5-5"


@pytest.mark.parametrize(
    "reply",
    [
        message({"headline": "x" * 91}),  # too long
        message({"headline": "   "}),  # empty
        message({"headline": "Two lines.\nNot one."}),
        message({"other": "field"}),
        message("not json"),
        message({"headline": "Cut short"}, stop_reason="max_tokens"),
        message({"headline": "Declined"}, stop_reason="refusal"),
    ],
)
def test_rejects_an_answer_off_format(reply):
    assert FakeAnthropic(reply).llm().write_headline("T", "A") is None


def test_accepts_a_headline_of_exactly_90_characters():
    headline = "x" * 90

    assert FakeAnthropic(message({"headline": headline})).llm().write_headline("T", "A") == headline


def test_a_provider_failure_raises():
    api = FakeAnthropic(httpx2.Response(500, json={"type": "error", "error": {}}))

    with pytest.raises(anthropic.APIStatusError):
        api.llm().write_headline("T", "A")
