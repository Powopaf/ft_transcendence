# pyrefly: ignore[missing-import]
import os
from datetime import datetime
# pyrefly: ignore[missing-import]
import psycopg
# pyrefly: ignore[missing-import]
from argon2 import PasswordHasher
# pyrefly: ignore[missing-import]
from fastapi import APIRouter, HTTPException
from pydantic import BaseModel

router = APIRouter()
password_hasher = PasswordHasher()

class UserCreate(BaseModel):
    username: str
    email: str
    password: str
    display_name: str | None = None
    bio: str | None = None

class User(BaseModel):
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

@router.post("/users", response_model=User, status_code=201)
def create_user(user: UserCreate):
    password_hash = password_hasher.hash(user.password)
    with psycopg.connect(os.environ["DATABASE_URL"]) as conn:
        row = conn.execute( 
        """
        INSERT INTO users (username, email, password_hash, display_name, bio)
        VALUES (%s, %s, %s, %s, %s)
        RETURNING id, username, email, display_name, bio, avatar_path,
                is_online, last_seen_at, created_at, updated_at
        """,
        (
            user.username,
            user.email,
            password_hash,
            user.display_name,
            user.bio,
        ),
        ).fetchone()
    fields: list[str] = [
        "id", "username", "email", "display_name", "bio", "avatar_path",
        "is_online", "last_seen_at", "created_at", "updated_at",
    ]
    return dict(zip(fields, row))

@router.post("/get-user", response_model = User, status_code = 201)
def get_user(username: str):
    with psycopg.connect(os.environ["DATABASE_URL"]) as conn:
        row = conn.execute(
            """
            SELECT id, username, email, display_name, bio, avatar_path, 
                is_online, last_seen_at, created_at, updated_at
            FROM users
            WHERE username = %s
            """,
            (username,)
        ).fetchone()
        if row is None:
            raise HTTPException(status_code=404, detail="User not found")
        fields: list[str] = ["id", "username", "email", "display_name", "bio", "avatar_path",
        "is_online", "last_seen_at", "created_at", "updated_at",]
    return dict(zip(fields, row))