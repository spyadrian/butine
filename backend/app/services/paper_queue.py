"""Paper queue: the matched papers waiting for an LLM step (a headline, a top pick reading),
worked through newest first under a cap, each paper committed at once."""

import logging
from collections.abc import Callable
from dataclasses import dataclass

from sqlalchemy import ColumnElement, exists, func, select, update
from sqlalchemy.orm import InstrumentedAttribute, Session

from app.models import NEWEST_FIRST, Match, Paper
from app.services.plan import active_drawers

# Answers off format after which a paper leaves a queue, so that a paper the model cannot
# answer for does not take a slot of every pass. Provider failures do not count.
OFF_FORMAT_LIMIT = 3


@dataclass(frozen=True)
class Pass:
    """What one pass through a queue did."""

    done: int  # papers the step finished
    failed: bool = False  # stopped by a failure (LLM, arXiv): logged, the papers done stay


@dataclass(frozen=True)
class PaperQueue:
    step: str  # "writing headlines", for the log
    not_done: ColumnElement[bool]  # the papers the step has not finished
    threshold: float  # the score an active drawer's match must reach for the step
    rejections: InstrumentedAttribute[int]  # the paper's count of answers off format

    def waiting(self) -> ColumnElement[bool]:
        """Papers not done yet, not given up on, that an active drawer keeps at `threshold`
        or above."""
        return (
            self.not_done
            & (self.rejections < OFF_FORMAT_LIMIT)
            & exists().where(
                Match.paper_id == Paper.id,
                Match.score >= self.threshold,
                Match.drawer_id.in_(active_drawers()),
            )
        )

    def pending(self, session: Session) -> int:
        return session.scalar(select(func.count()).select_from(Paper).where(self.waiting()))

    def work_through(
        self,
        session: Session,
        columns: tuple,
        limit: int,
        work: Callable[..., dict | None],
    ) -> Pass:
        """Call `work` with the `columns` of up to `limit` waiting papers, newest first, and
        store the values it returns on the paper, committed at once.

        `work` returns None for an answer off format: the paper waits for the next pass, up to
        OFF_FORMAT_LIMIT answers off format.
        A failure it raises stops the pass; the papers done before it stay.
        """
        papers = session.execute(
            select(Paper.id, *columns).where(self.waiting()).order_by(*NEWEST_FIRST).limit(limit)
        ).all()
        done = 0
        try:
            for paper_id, *fields in papers:
                values = work(*fields)
                finished = values is not None
                if not finished:  # off format: counted, tried again next pass
                    values = {self.rejections.key: self.rejections + 1}
                session.execute(update(Paper).where(Paper.id == paper_id).values(**values))
                session.commit()
                done += finished
        except Exception:
            logging.exception("%s failed", self.step)
            session.rollback()
            return Pass(done, failed=True)
        return Pass(done)
