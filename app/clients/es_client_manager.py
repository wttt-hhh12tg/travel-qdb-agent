from elasticsearch import AsyncElasticsearch

from app.conf.app_config import app_config
from app.core.log import logger


class ESClientManager:
    """Elasticsearch 客户端管理器"""

    def __init__(self):
        self.client = None

    def init_client(self):
        cfg = app_config.es
        self.client = AsyncElasticsearch(f"http://{cfg.host}:{cfg.port}")
        logger.info(f"Elasticsearch 客户端初始化完成: {cfg.host}:{cfg.port}")

    async def close(self):
        if self.client:
            await self.client.close()
            logger.info("Elasticsearch 客户端已关闭")


# 全局单例
es_client_manager = ESClientManager()
