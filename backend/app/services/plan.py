"""Plan: how many drawers a user may have, and which of them are active (the others are frozen)."""

import uuid

from sqlalchemy import Select, case, func, select
from sqlalchemy.orm import Session

from app.models import DRAWER_LIMITS, Drawer, DrawerStatus, User


class DrawerLimitReached(Exception):
    """The user already has as many drawers as their plan allows, frozen ones included."""


def active_drawers(user: User | None = None) -> Select:
    """Ids of the active drawers of `user`, or of every user: each user's oldest drawers, as
    many as their plan allows. The others are frozen."""
    rank = func.row_number().over(
        partition_by=Drawer.user_id, order_by=(Drawer.created_at, Drawer.id)
    )
    ranked = select(Drawer.id, Drawer.created_at, rank.label("rank"), User.plan).join(
        User, User.id == Drawer.user_id
    )
    if user is not None:
        ranked = ranked.where(Drawer.user_id == user.id)
    ranked = ranked.subquery()
    return (
        select(ranked.c.id)
        .where(ranked.c.rank <= case(DRAWER_LIMITS, value=ranked.c.plan))
        .order_by(ranked.c.created_at, ranked.c.id)
    )


def drawer_status(drawer: Drawer, active: bool) -> DrawerStatus:
    """Frozen past the plan's limit, else pending until the worker embeds the prompt, else ready."""
    if not active:
        return DrawerStatus.FROZEN
    return DrawerStatus.PENDING if drawer.embedding is None else DrawerStatus.READY


def add_drawer(session: Session, user: User, name: str, icon: str, prompt: str) -> Drawer:
    """Add a drawer to the user; raises DrawerLimitReached past their plan's limit."""
    # Row lock: two concurrent requests must not both pass the limit check.
    session.execute(select(User).where(User.id == user.id).with_for_update())
    count = session.scalar(select(func.count()).where(Drawer.user_id == user.id))
    if count >= DRAWER_LIMITS[user.plan]:
        raise DrawerLimitReached
    drawer = Drawer(user_id=user.id, name=name, icon=icon, prompt=prompt)
    session.add(drawer)
    session.flush()
    return drawer


def set_plan(session: Session, user_id: uuid.UUID, plan: str) -> bool:
    """Set a user's plan; False when the user does not exist. Nothing to freeze: it is derived."""
    user = session.get(User, user_id)
    if user:
        user.plan = plan
    return user is not None
