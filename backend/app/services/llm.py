"""LLM: the only module that knows the provider (Claude Haiku 5.5 on the Anthropic API).

The worker receives an `LLM` the way it receives the embedding function, so tests inject a fake.
Each operation asks for a structured output and checks it; an answer off format gives None, and
the worker tries again at its next pass. A provider failure raises.
"""

import json
from typing import Protocol

import anthropic

MODEL = "claude-haiku-5-5"
HEADLINE_MAX_LENGTH = 90  # characters, to read on a phone in place of the title

HEADLINE_INSTRUCTIONS = f"""\
You write the headline of a scientific paper for a reader who follows its field but has not
read it. The headline replaces the paper's title in their morning feed.

- One sentence in plain English, at most {HEADLINE_MAX_LENGTH} characters.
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


class LLM(Protocol):
    def write_headline(self, title: str, abstract: str) -> str | None:
        """A headline for the paper, or None when the answer was off format (retry later)."""
        ...


class ClaudeLLM:
    """The LLM on the Anthropic API, with a client built from the key in the environment."""

    def __init__(self, client: anthropic.Anthropic):
        self.client = client

    def _structured(self, instructions: str, content: str, schema: dict) -> dict | None:
        """The model's JSON answer to `content`, or None when it is cut short or declined."""
        response = self.client.messages.create(
            model=MODEL,
            max_tokens=2048,  # adaptive thinking counts too
            system=instructions,
            messages=[{"role": "user", "content": content}],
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
        output = self._structured(
            HEADLINE_INSTRUCTIONS, f"Title: {title}\n\nAbstract: {abstract}", HEADLINE_SCHEMA
        )
        headline = (output or {}).get("headline")
        if not isinstance(headline, str):
            return None
        headline = headline.strip()
        if not headline or len(headline) > HEADLINE_MAX_LENGTH or "\n" in headline:
            return None
        return headline
