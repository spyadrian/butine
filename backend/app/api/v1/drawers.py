from datetime import datetime
from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, StringConstraints
from sqlalchemy import delete, select
from sqlalchemy.orm import Session

from app.api.v1.users import current_user
from app.db import get_session
from app.models import Drawer, DrawerStatus, User
from app.services.plan import DrawerLimitReached, active_drawers, add_drawer, drawer_status

router = APIRouter()


class DrawerIn(BaseModel):
    name: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=24)]
    icon: Annotated[str, StringConstraints(pattern=r"^[a-z0-9_]{1,40}$")]
    prompt: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=500)]


class DrawerOut(BaseModel):
    id: int
    name: str
    icon: str
    prompt: str
    created_at: datetime
    status: DrawerStatus


def drawer_out(drawer: Drawer, active: bool) -> DrawerOut:
    return DrawerOut(
        id=drawer.id,
        name=drawer.name,
        icon=drawer.icon,
        prompt=drawer.prompt,
        created_at=drawer.created_at,
        status=drawer_status(drawer, active),
    )


@router.post("/drawers", status_code=201, responses={403: {"description": "Drawer limit reached"}})
def create_drawer(
    body: DrawerIn,
    user: Annotated[User, Depends(current_user)],
    session: Annotated[Session, Depends(get_session)],
) -> DrawerOut:
    try:
        drawer = add_drawer(session, user, body.name, body.icon, body.prompt)
    except DrawerLimitReached:
        raise HTTPException(403, "drawer limit reached") from None
    session.commit()
    return drawer_out(drawer, active=True)  # under the limit, so active


@router.get("/drawers")
def list_drawers(
    user: Annotated[User, Depends(current_user)],
    session: Annotated[Session, Depends(get_session)],
) -> list[DrawerOut]:
    rows = session.execute(
        select(Drawer, Drawer.id.in_(active_drawers(user)))
        .where(Drawer.user_id == user.id)
        .order_by(Drawer.created_at, Drawer.id)
    )
    return [drawer_out(drawer, active) for drawer, active in rows]


@router.delete("/drawers/{drawer_id}", status_code=204)
def delete_drawer(
    drawer_id: int,
    user: Annotated[User, Depends(current_user)],
    session: Annotated[Session, Depends(get_session)],
) -> None:
    deleted = session.execute(
        delete(Drawer).where(Drawer.id == drawer_id, Drawer.user_id == user.id)
    ).rowcount
    if not deleted:
        raise HTTPException(404, "drawer not found")
    session.commit()
