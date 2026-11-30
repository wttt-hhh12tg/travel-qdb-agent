from langchain.chat_models import init_chat_model

from app.conf.app_config import app_config

llm = init_chat_model(
    model=app_config.llm.model_name,
    api_key=app_config.llm.api_key,
    temperature=0,  # 稳定输出，不要创意
    timeout=60.0,   # 单次请求超时，避免长时间挂起
    max_retries=3,  # 连接失败自动重试，缓解偶发 "Connection error."
)


if __name__ == "__main__":
    for chunk in llm.stream("你是什么模型？"):
        print(chunk.text, end="", flush=True)
