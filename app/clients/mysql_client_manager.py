from sqlalchemy.ext.asyncio import (
    AsyncSession,
    async_sessionmaker,
    create_async_engine,
)

from app.conf.app_config import DBConfig
from app.core.log import logger


class MySQLClientManager:
    """MySQL 异步客户端管理器：负责创建引擎与会话工厂"""

    def __init__(self, db_config: DBConfig):
        self.db_config = db_config
        self.engine = None
        self.session_factory = None

    def init_client(self):
        """初始化引擎与会话工厂"""
        cfg = self.db_config
        # asyncmy 异步驱动
        url = (f"mysql+asyncmy://{cfg.user}:{cfg.password}"
               f"@{cfg.host}:{cfg.port}/{cfg.database}?charset=utf8mb4")
        self.engine = create_async_engine(
            url,
            echo=False,
            pool_pre_ping=True,
            pool_recycle=3600,
        )
        self.session_factory = async_sessionmaker(
            self.engine,
            class_=AsyncSession,
            expire_on_commit=False,
        )
        logger.info(f"MySQL 客户端初始化完成: {cfg.database}")

    async def close(self):
        """关闭引擎"""
        if self.engine:
            await self.engine.dispose()
            logger.info(f"MySQL 客户端已关闭: {self.db_config.database}")


from app.conf.app_config import app_config

# 全局单例：数仓库与元数据库两个客户端
dw_mysql_client_manager = MySQLClientManager(app_config.db_dw)
meta_mysql_client_manager = MySQLClientManager(app_config.db_meta)
