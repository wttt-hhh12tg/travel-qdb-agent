from fastapi import APIRouter
from fastapi.params import Depends
from starlette.responses import StreamingResponse

from app.api.dependencies import get_query_service
from app.api.schemas.query_schema import QuerySchema
from app.services.query_service import QueryService

query_router = APIRouter()


@query_router.post("/api/query")
def search(query_schema: QuerySchema, service: QueryService = Depends(get_query_service)):
    return StreamingResponse(service.search(query_schema.query), media_type="text/event-stream")
