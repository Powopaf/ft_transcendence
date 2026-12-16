# pyrefly: ignore[missing-import]
from fastapi import APIRouter
from pydantic import BaseModel

router = APIRouter()

class GetUser(BaseModel):
    #add user class
    id: int

@router.post("/get-user", response_model = GetUser, status_code = 201)
def get_user():
    #send user json
    return 1
