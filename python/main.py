# pyrefly: ignore[missing-import]
from fastapi import FastAPI
# pyrefly: ignore[missing-import]
from user.addUser import router as user_router
# pyrefly: ignore[missing-import]
from user.getUser import router as get_user_router

app = FastAPI(title="ft_transcendence")
app.include_router(user_router)
app.include_router(get_user_router)


@app.get("/")
def root():
    return {"status": "ok"}
