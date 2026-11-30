import httpx

from app.conf.app_config import app_config
from app.core.log import logger


class TEIEmbeddings:
    """
    连接 Docker 本地 TEI（Text Embeddings Inference）服务的 embedding 客户端。
    TEI 暴露 /embed 原生端点，返回 JSON 数组；本类封装为 langchain 兼容接口
    （embed_documents / embed_query / aembed_documents）。
    """

    def __init__(self, base_url: str):
        self.base_url = base_url.rstrip("/")
        self._client = httpx.AsyncClient(timeout=60.0)

    async def _embed(self, texts: list[str]) -> list[list[float]]:
        resp = await self._client.post(
            f"{self.base_url}/embed",
            json={"inputs": texts},
        )
        resp.raise_for_status()
        data = resp.json()
        # 单个文本时 TEI 可能返回一维数组，统一为二维
        if isinstance(data[0], float):
            return [data]
        return data

    async def aembed_documents(self, texts: list[str]) -> list[list[float]]:
        return await self._embed(texts)

    async def aembed_query(self, text: str) -> list[float]:
        result = await self._embed([text])
        return result[0]

    def embed_documents(self, texts: list[str]) -> list[list[float]]:
        import asyncio
        return asyncio.run(self._embed(texts))

    def embed_query(self, text: str) -> list[float]:
        import asyncio
        return asyncio.run(self._embed([text]))[0]

    async def close(self):
        await self._client.aclose()


class EmbeddingClientManager:
    """Embedding 客户端管理器"""

    def __init__(self):
        self.client = None

    def init_client(self):
        cfg = app_config.embedding
        base_url = f"http://{cfg.host}:{cfg.port}"
        self.client = TEIEmbeddings(base_url=base_url)
        logger.info(f"Embedding 客户端初始化完成: {cfg.model} @ {base_url}")

    async def close(self):
        if self.client:
            await self.client.close()
            self.client = None
            logger.info("Embedding 客户端已关闭")


# 全局单例
embedding_client_manager = EmbeddingClientManager()
