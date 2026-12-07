import uuid

import pytest

from app.models import User
from app.services.plan import DrawerLimitReached, active_drawers, add_drawer, set_plan


@pytest.fixture
def user(session):
    user = User(id=uuid.uuid4())
    session.add(user)
    session.flush()
    return user


def add(session, user, prompt="p"):
    return add_drawer(session, user, name="d", icon="science", prompt=prompt)


def active(session, user):
    return list(session.scalars(active_drawers(user)))


def test_free_plan_allows_two_drawers(session, user):
    add(session, user)
    add(session, user)

    with pytest.raises(DrawerLimitReached):
        add(session, user)


def test_back_to_free_keeps_the_two_oldest_drawers_active(session, user):
    set_plan(session, user.id, "paid")
    first, second, third = (add(session, user) for _ in range(3))
    assert active(session, user) == [first.id, second.id, third.id]

    set_plan(session, user.id, "free")

    assert active(session, user) == [first.id, second.id]


def test_deleting_an_active_drawer_reactivates_the_oldest_frozen_one(session, user):
    set_plan(session, user.id, "paid")
    first, second, third = (add(session, user) for _ in range(3))
    set_plan(session, user.id, "free")

    session.delete(first)
    session.flush()

    assert active(session, user) == [second.id, third.id]


def test_frozen_drawers_count_towards_the_limit(session, user):
    set_plan(session, user.id, "paid")
    for _ in range(3):
        add(session, user)
    set_plan(session, user.id, "free")

    with pytest.raises(DrawerLimitReached):
        add(session, user)


def test_paid_plan_allows_ten_drawers(session, user):
    set_plan(session, user.id, "paid")
    for _ in range(10):
        add(session, user)

    with pytest.raises(DrawerLimitReached):
        add(session, user)
