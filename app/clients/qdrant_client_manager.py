from qdrant_client import AsyncQdrantClient

from app.conf.app_config import app_config
from app.core.log import logger


class QdrantClientManager:
    """Qdrant 向量库客户端管理器"""

    def __init__(self):
        self.client = None

    def init_client(self):
        cfg = app_config.qdrant
        self.client = AsyncQdrantClient(host=cfg.host, port=cfg.port)
        logger.info(f"Qdrant 客户端初始化完成: {cfg.host}:{cfg.port}")

    async def close(self):
        if self.client:
            await self.client.close()
            logger.info("Qdrant 客户端已关闭")


# 全局单例
qdrant_client_manager = QdrantClientManager()
