import uuid
from pathlib import Path

import uvicorn
from fastapi import FastAPI, Request
from fastapi.responses import FileResponse
from fastapi.staticfiles import StaticFiles

from app.api.routers.query_router import query_router
from app.core.context import set_request_id
from app.core.lifespan import lifespan

# 前端静态资源目录
_STATIC_DIR = Path(__file__).parent / "app" / "static"

app = FastAPI(lifespan=lifespan)

app.include_router(query_router)

# 挂载静态资源（css / js）
app.mount("/static", StaticFiles(directory=_STATIC_DIR), name="static")


@app.get("/", include_in_schema=False)
async def index():
    """首页：问数界面"""
    return FileResponse(_STATIC_DIR / "index.html")


@app.middleware("http")
async def request_id_middleware(request: Request, call_next):
    set_request_id(str(uuid.uuid4()))
    return await call_next(request)


if __name__ == "__main__":
    uvicorn.run(app, host="0.0.0.0", port=8000)
