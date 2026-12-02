from langchain.chat_models import init_chat_model

from app.conf.app_config import app_config

# provider=local 时走本机 OpenAI 兼容端点；默认 deepseek 走云端，配置与原来完全一致
if app_config.llm.provider == "local":
    llm = init_chat_model(
        model=app_config.llm.local_model,
        # 必须显式指定 provider，否则 init_chat_model 会按模型名前缀推断而失败
        model_provider="openai",
        base_url=app_config.llm.local_base_url,
        api_key="sk-local",
        temperature=0,   # 稳定输出，不要创意
        timeout=600.0,   # 本地推理较慢，放宽超时
        max_retries=1,   # 本地失败重试意义不大，避免长时间挂起
    )
else:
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
