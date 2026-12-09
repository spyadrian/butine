"""LLM: the only module that knows the provider (Claude Haiku 5.5 on the Anthropic API).

The worker receives an `LLM` the way it receives the embedding function, so tests inject a fake.
Each operation asks for a structured output and checks it; an answer off format gives None, and
the worker tries again at its next pass, a few times (paper_queue.OFF_FORMAT_LIMIT).
A provider failure raises.
"""

import json
from dataclasses import dataclass
from typing import Protocol

import anthropic

MODEL = "claude-haiku-5-5"
HEADLINE_MAX_LENGTH = 90  # characters, to read on a phone in place of the title
# The length the model is asked for. Haiku overshoots any length it is given (asked for 90 it
# writes about 130), so it is asked for less than the headline may have.
HEADLINE_TARGET_LENGTH = 70

HEADLINE_INSTRUCTIONS = f"""\
You write the headline of a scientific paper for a reader who follows its field but has not
read it. The headline replaces the paper's title in their morning feed.

- One sentence in plain English, at most {HEADLINE_TARGET_LENGTH} characters.
- State the result: what the paper finds, shows or builds, not what it is about.
- No superlatives and no hype ("breakthrough", "first", "best", "revolutionary").
- Use only numbers that appear in the abstract; never round, combine or invent one.
- Avoid jargon the title would need; keep the precise terms a reader would search for.
"""

HEADLINE_SCHEMA = {
    "type": "object",
    "properties": {"headline": {"type": "string"}},
    "required": ["headline"],
    "additionalProperties": False,
}


KEY_FIGURES_MAX = 2
KEY_FIGURE_VALUE_MAX_LENGTH = 16  # "93.4%", "3.2x", "10^-17"
KEY_FIGURE_LABEL_MAX_LENGTH = 40
# Asked for less than accepted, as for headlines: Haiku writes labels of 41 to 47 characters
# when given 40.
KEY_FIGURE_LABEL_TARGET_LENGTH = 30
AFFILIATION_MAX_LENGTH = 200
# Characters of a top pick's text sent to the model, the rest dropped: about 75k tokens, so
# the longest page stays far inside Claude Haiku 5.5's 1M-token context (and its base price
# tier, up to 100k), and cannot fail every pass. The key figures and the affiliation come early.
FULL_TEXT_MAX_LENGTH = 300_000
CODE_ANSWERS = {"yes": True, "no": False, "unknown": None}

TOP_PICK_INSTRUCTIONS = f"""\
You read a scientific paper for a reader who will only see a few facts about it on a phone.
Report three things, using only what the paper says:

- key_figures: at most {KEY_FIGURES_MAX} numbers that measure the paper's main result, each
  with a value (at most {KEY_FIGURE_VALUE_MAX_LENGTH} characters, e.g. "93.4%", "3.2x",
  "12 ms") and a short label (at most {KEY_FIGURE_LABEL_TARGET_LENGTH} characters, e.g.
  "top-1 accuracy on ImageNet"). Copy numbers as written; never round, combine or invent one.
  A paper without a telling number (theory, a survey, a position) gets an empty list.
- first_author_affiliation: the institution of the first author, as written, or "" when the
  text does not give it.
- code: "yes" when the paper links to its code (a repository, a project page with code),
  "no" when it says the code is not released, "unknown" otherwise.
"""

TOP_PICK_SCHEMA = {
    "type": "object",
    "properties": {
        "key_figures": {
            "type": "array",
            "items": {
                "type": "object",
                "properties": {"value": {"type": "string"}, "label": {"type": "string"}},
                "required": ["value", "label"],
                "additionalProperties": False,
            },
        },
        "first_author_affiliation": {"type": "string"},
        "code": {"type": "string", "enum": list(CODE_ANSWERS)},
    },
    "required": ["key_figures", "first_author_affiliation", "code"],
    "additionalProperties": False,
}


@dataclass(frozen=True)
class KeyFigure:
    value: str  # "93.4%"
    label: str  # "top-1 accuracy on ImageNet"


@dataclass(frozen=True)
class TopPickReading:
    """What Butine keeps from reading a top pick; the text itself is never kept (ADR 0016)."""

    key_figures: list[KeyFigure]  # at most two, none for a paper without a telling number
    affiliation: str | None  # the first author's, None when the text does not give it
    has_code: bool | None  # a link to the code: yes, no, or unknown


class LLM(Protocol):
    def write_headline(self, title: str, abstract: str) -> str | None:
        """A headline for the paper, or None when the answer was off format (retry later)."""
        ...

    def read_top_pick(
        self, title: str, abstract: str, full_text: str | None
    ) -> TopPickReading | None:
        """Read a top pick (its abstract alone when `full_text` is None); None when off format."""
        ...


def _key_figure(item) -> KeyFigure | None:
    if not isinstance(item, dict):
        return None
    value, label = item.get("value"), item.get("label")
    if not isinstance(value, str) or not isinstance(label, str):
        return None
    value, label = value.strip(), label.strip()
    if not any(c.isdigit() for c in value) or len(value) > KEY_FIGURE_VALUE_MAX_LENGTH:
        return None
    if not label or len(label) > KEY_FIGURE_LABEL_MAX_LENGTH:
        return None
    return KeyFigure(value=value, label=label)


def _top_pick_reading(output: dict) -> TopPickReading | None:
    """The reading in `output`, or None when its shape is off format.

    A key figure or an affiliation off format is dropped, not the whole reading: one label a
    few characters too long would otherwise lose the other figure, the affiliation and the code.
    """
    items, affiliation, code = (
        output.get("key_figures"),
        output.get("first_author_affiliation"),
        output.get("code"),
    )
    if not isinstance(items, list) or not isinstance(affiliation, str) or code not in CODE_ANSWERS:
        return None
    figures = [f for f in map(_key_figure, items) if f is not None][:KEY_FIGURES_MAX]
    affiliation = affiliation.strip()
    if len(affiliation) > AFFILIATION_MAX_LENGTH:
        affiliation = ""
    return TopPickReading(
        key_figures=figures, affiliation=affiliation or None, has_code=CODE_ANSWERS[code]
    )


def _headline(output: dict | None) -> str | None:
    """The headline in the model's answer, of any length, or None when it is off format."""
    headline = (output or {}).get("headline")
    if not isinstance(headline, str):
        return None
    headline = headline.strip()
    return headline if headline and "\n" not in headline else None


def _paper(title: str, abstract: str) -> str:
    """The paper as both operations show it to the model."""
    return f"Title: {title}\n\nAbstract: {abstract}"


class ClaudeLLM:
    """The LLM on the Anthropic API, with a client built from the key in the environment."""

    def __init__(self, client: anthropic.Anthropic):
        self.client = client

    def _structured(self, instructions: str, messages: list[dict], schema: dict) -> dict | None:
        """The model's JSON answer to `messages`, or None when it is cut short or declined."""
        response = self.client.messages.create(
            model=MODEL,
            max_tokens=2048,  # adaptive thinking counts too
            system=instructions,
            messages=messages,
            output_config={"effort": "low", "format": {"type": "json_schema", "schema": schema}},
        )
        if response.stop_reason != "end_turn":  # max_tokens, refusal: the JSON is not whole
            return None
        text = next((block.text for block in response.content if block.type == "text"), "")
        try:
            output = json.loads(text)
        except json.JSONDecodeError:
            return None
        return output if isinstance(output, dict) else None

    def write_headline(self, title: str, abstract: str) -> str | None:
        messages = [{"role": "user", "content": _paper(title, abstract)}]
        output = self._structured(HEADLINE_INSTRUCTIONS, messages, HEADLINE_SCHEMA)
        headline = _headline(output)
        if headline is None or len(headline) <= HEADLINE_MAX_LENGTH:
            return headline
        # Too long, the usual miss: asked once for a shorter one, told by how much.
        messages += [
            {"role": "assistant", "content": json.dumps(output)},
            {
                "role": "user",
                "content": f"That headline is {len(headline)} characters. Write a shorter one, "
                f"at most {HEADLINE_TARGET_LENGTH} characters.",
            },
        ]
        headline = _headline(self._structured(HEADLINE_INSTRUCTIONS, messages, HEADLINE_SCHEMA))
        return headline if headline is not None and len(headline) <= HEADLINE_MAX_LENGTH else None

    def read_top_pick(
        self, title: str, abstract: str, full_text: str | None
    ) -> TopPickReading | None:
        content = _paper(title, abstract)
        if full_text is not None:
            content += f"\n\nFull text:\n{full_text[:FULL_TEXT_MAX_LENGTH]}"
        output = self._structured(
            TOP_PICK_INSTRUCTIONS, [{"role": "user", "content": content}], TOP_PICK_SCHEMA
        )
        return _top_pick_reading(output) if output is not None else None
