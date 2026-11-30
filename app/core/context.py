from contextvars import ContextVar

# 请求 ID，贯穿整个请求生命周期，便于日志追踪
_request_id_var: ContextVar[str] = ContextVar("request_id", default="N/A")


def set_request_id(request_id: str):
    _request_id_var.set(request_id)


def get_request_id() -> str:
    return _request_id_var.get()
