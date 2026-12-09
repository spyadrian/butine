"""The LLM module against a simulated Anthropic API: what it accepts from the model."""

import json

import anthropic
import httpx2
import pytest

from app.services.llm import (
    FULL_TEXT_MAX_LENGTH,
    HEADLINE_MAX_LENGTH,
    HEADLINE_TARGET_LENGTH,
    KEY_FIGURE_LABEL_MAX_LENGTH,
    KEY_FIGURE_LABEL_TARGET_LENGTH,
    ClaudeLLM,
    KeyFigure,
    TopPickReading,
)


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


def test_asks_for_a_shorter_headline_once_when_the_first_is_too_long():
    api = FakeAnthropic(message({"headline": "x" * 118}), message({"headline": "Short."}))

    assert api.llm().write_headline("T", "A") == "Short."
    retry = api.requests[1]["messages"]
    assert retry[1] == {"role": "assistant", "content": json.dumps({"headline": "x" * 118})}
    assert "118 characters" in retry[2]["content"]


def test_gives_up_when_the_shorter_headline_is_still_too_long():
    api = FakeAnthropic(message({"headline": "x" * 118}), message({"headline": "x" * 95}))

    assert api.llm().write_headline("T", "A") is None
    assert len(api.requests) == 2


def test_asks_for_fewer_characters_than_it_accepts():
    # Haiku overshoots the length it is given: asked for 90 it writes ~130, for 70 about 85.
    api = FakeAnthropic(message({"headline": "Short."}))

    api.llm().write_headline("T", "A")

    assert f"at most {HEADLINE_TARGET_LENGTH} characters" in api.requests[0]["system"]
    assert HEADLINE_TARGET_LENGTH < HEADLINE_MAX_LENGTH


def test_accepts_a_headline_of_exactly_90_characters():
    headline = "x" * 90

    assert FakeAnthropic(message({"headline": headline})).llm().write_headline("T", "A") == headline


def test_a_provider_failure_raises():
    api = FakeAnthropic(httpx2.Response(500, json={"type": "error", "error": {}}))

    with pytest.raises(anthropic.APIStatusError):
        api.llm().write_headline("T", "A")


def reading(**fields) -> dict:
    return {"key_figures": [], "first_author_affiliation": "", "code": "unknown"} | fields


def test_reads_a_top_pick_into_key_figures_affiliation_and_code():
    api = FakeAnthropic(
        message(
            reading(
                key_figures=[
                    {"value": " 93.4% ", "label": " top-1 accuracy on ImageNet "},
                    {"value": "4x", "label": "less memory"},
                ],
                first_author_affiliation=" ETH Zurich ",
                code="yes",
            )
        )
    )

    result = api.llm().read_top_pick("A title", "An abstract.", "The full text.")

    assert result == TopPickReading(
        key_figures=[
            KeyFigure(value="93.4%", label="top-1 accuracy on ImageNet"),
            KeyFigure(value="4x", label="less memory"),
        ],
        affiliation="ETH Zurich",
        has_code=True,
    )
    assert api.requests[0]["model"] == "claude-haiku-5-5"
    assert "The full text." in api.requests[0]["messages"][0]["content"]


def test_a_top_pick_without_a_telling_number_has_no_key_figures():
    api = FakeAnthropic(message(reading(code="no")))

    result = api.llm().read_top_pick("T", "A", "Text.")

    assert result == TopPickReading(key_figures=[], affiliation=None, has_code=False)


def test_a_long_full_text_is_cut_before_it_is_sent():
    api = FakeAnthropic(message(reading()))
    start, end = "Our method reaches 93.4%. ", "Appendix Z ends here."
    text = start + "x" * FULL_TEXT_MAX_LENGTH + end

    api.llm().read_top_pick("T", "A", text)

    sent = api.requests[0]["messages"][0]["content"]
    assert start in sent
    assert end not in sent
    assert len(sent) < FULL_TEXT_MAX_LENGTH + 100


def test_reads_the_abstract_alone_when_given_no_full_text():
    api = FakeAnthropic(message(reading()))

    result = api.llm().read_top_pick("T", "The abstract.", None)

    assert result == TopPickReading(key_figures=[], affiliation=None, has_code=None)
    assert "The abstract." in api.requests[0]["messages"][0]["content"]


@pytest.mark.parametrize(
    "figure",
    [
        {"value": "", "label": "accuracy"},
        {"value": "12%", "label": "  "},
        {"value": "fast", "label": "speed"},  # no number
        {"value": "1" * 17, "label": "too long a value"},
        {"value": "12%", "label": "x" * 41},
        "12%",
    ],
)
def test_drops_a_key_figure_off_format_and_keeps_the_rest_of_the_reading(figure):
    good = {"value": "93.4%", "label": "top-1 accuracy"}
    api = FakeAnthropic(
        message(reading(key_figures=[figure, good], first_author_affiliation="MIT", code="yes"))
    )

    result = api.llm().read_top_pick("T", "A", "Text.")

    assert result == TopPickReading(
        key_figures=[KeyFigure(value="93.4%", label="top-1 accuracy")],
        affiliation="MIT",
        has_code=True,
    )


def test_keeps_the_first_two_key_figures():
    figures = [{"value": f"{n}%", "label": f"figure {n}"} for n in range(3)]
    api = FakeAnthropic(message(reading(key_figures=figures)))

    result = api.llm().read_top_pick("T", "A", "Text.")

    assert result.key_figures == [KeyFigure("0%", "figure 0"), KeyFigure("1%", "figure 1")]


def test_drops_an_affiliation_too_long_and_keeps_the_rest_of_the_reading():
    api = FakeAnthropic(message(reading(first_author_affiliation="x" * 201, code="no")))

    result = api.llm().read_top_pick("T", "A", "Text.")

    assert result == TopPickReading(key_figures=[], affiliation=None, has_code=False)


def test_asks_for_shorter_key_figure_labels_than_it_accepts():
    # Haiku overshoots the length it is given, as with headlines.
    api = FakeAnthropic(message(reading()))

    api.llm().read_top_pick("T", "A", "Text.")

    assert f"(at most {KEY_FIGURE_LABEL_TARGET_LENGTH} characters" in api.requests[0]["system"]
    assert KEY_FIGURE_LABEL_TARGET_LENGTH < KEY_FIGURE_LABEL_MAX_LENGTH


@pytest.mark.parametrize(
    "reply",
    [
        message(reading(key_figures="12%")),
        message(reading(code="maybe")),
        message(reading(first_author_affiliation=3)),
        message({"key_figures": []}),
        message("not json"),
        message(reading(), stop_reason="max_tokens"),
    ],
)
def test_rejects_a_reading_off_format(reply):
    assert FakeAnthropic(reply).llm().read_top_pick("T", "A", "Text.") is None


def test_a_provider_failure_while_reading_raises():
    api = FakeAnthropic(httpx2.Response(500, json={"type": "error", "error": {}}))

    with pytest.raises(anthropic.APIStatusError):
        api.llm().read_top_pick("T", "A", "Text.")
