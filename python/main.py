# pyrefly: ignore[missing-import]
from fastapi import FastAPI
# pyrefly: ignore[missing-import]
from addUser import router as user_router

app = FastAPI(title="ft_transcendence")
app.include_router(user_router)


@app.get("/")
def root():
    return {"status": "ok"}
