# pyrefly: ignore[missing-import]
from fastapi import FastAPI

app = FastAPI(title="ft_transcendence")


@app.get("/")
def root():
    return {"status": "ok"}
