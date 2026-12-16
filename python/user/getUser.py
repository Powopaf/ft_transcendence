# pyrefly: ignore[missing-import]
from attr import field
from datetime import datetime
from rich.jupyter import display
#pyrefly: ignore[missing-import]
from fastapi import APIRouter, HTTPException
from pydantic import BaseModel
#pyrefly: ignore[missing-import]
import psycopg
import os

router = APIRouter()

class GetUser(BaseModel):
    id: int
    username: str
    email: str
    display_name: str | None
    bio: str | None
    avatar_path: str
    is_online: bool
    last_seen_at: datetime | None
    created_at: datetime
    updated_at: datetime

@router.post("/get-user", response_model = GetUser, status_code = 201)
def get_user(username: str):
    with psycopg.connect(os.environ["DATABASE_URL"]) as conn:
        row = conn.execute(
            """
            SELECT id, username, email, display_name, bio, avatar_path, 
                is_online, last_seen_at, created_at, updated_at
            FROM users
            WHERE username = %s
            """,
            (username)
        ).fetchone()
        if row is None:
            raise HTTPException(status_code=404, detail="User not found")
        fields: list[str] = ["id", "username", "email", "display_name", "bio", "avatar_path",
        "is_online", "last_seen_at", "created_at", "updated_at",]
    return dict(zip(fields, row))
