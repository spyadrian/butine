from datetime import datetime
from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, ConfigDict, StringConstraints
from sqlalchemy import delete, func, select
from sqlalchemy.orm import Session

from app.api.v1.users import current_user
from app.db import get_session
from app.models import DRAWER_LIMITS, Drawer, User

router = APIRouter()


class DrawerIn(BaseModel):
    name: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=24)]
    icon: Annotated[str, StringConstraints(pattern=r"^[a-z0-9_]{1,40}$")]
    prompt: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=500)]


class DrawerOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    name: str
    icon: str
    prompt: str
    created_at: datetime
    status: str  # "pending" until the worker embeds the prompt, then "ready"


@router.post("/drawers", status_code=201)
def create_drawer(
    body: DrawerIn,
    user: Annotated[User, Depends(current_user)],
    session: Annotated[Session, Depends(get_session)],
) -> DrawerOut:
    # Row lock: two concurrent requests must not both pass the limit check.
    session.execute(select(User).where(User.id == user.id).with_for_update())
    count = session.scalar(select(func.count()).where(Drawer.user_id == user.id))
    if count >= DRAWER_LIMITS[user.plan]:
        raise HTTPException(403, f"{user.plan} plan allows {DRAWER_LIMITS[user.plan]} drawers")
    drawer = Drawer(user_id=user.id, name=body.name, icon=body.icon, prompt=body.prompt)
    session.add(drawer)
    session.commit()
    return drawer


@router.get("/drawers")
def list_drawers(
    user: Annotated[User, Depends(current_user)],
    session: Annotated[Session, Depends(get_session)],
) -> list[DrawerOut]:
    return session.scalars(
        select(Drawer).where(Drawer.user_id == user.id).order_by(Drawer.created_at, Drawer.id)
    ).all()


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
