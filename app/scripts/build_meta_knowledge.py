import asyncio

from app.clients.embedding_client_manager import embedding_client_manager
from app.clients.es_client_manager import es_client_manager
from app.clients.mysql_client_manager import dw_mysql_client_manager, meta_mysql_client_manager
from app.clients.qdrant_client_manager import qdrant_client_manager
from app.core.log import logger
from app.repositories.es.value_es_repository import ValueESRepository
from app.repositories.mysql.dw_mysql_repository import DWMysqlRepository
from app.repositories.mysql.meta_mysql_repository import MetaMysqlRepository
from app.repositories.qdrant.column_qdrant_repository import ColumnQdrantRepository
from app.repositories.qdrant.metric_qdrant_repository import MetricQdrantRepository
from app.services.meta_knowledge_service import MetaKnowledgeService

"""
构建知识库入口：
1. 初始化客户端
2. 创建 session 与持久层对象
3. 调用构建业务方法
4. 成功后提交 meta 库事务，失败回滚
5. 无论成败都关闭客户端
"""


async def start_build():
    logger.info("启动知识库构建")

    # 1. 初始化客户端
    embedding_client_manager.init_client()
    dw_mysql_client_manager.init_client()
    meta_mysql_client_manager.init_client()
    qdrant_client_manager.init_client()
    es_client_manager.init_client()

    try:
        # 2. 创建 session 与持久层
        assert dw_mysql_client_manager.session_factory
        async with (
                dw_mysql_client_manager.session_factory() as dw_session,
                meta_mysql_client_manager.session_factory() as meta_session,
        ):
            # 2.1 清理 travel_meta 四张表，保证脚本可重复执行（只清 meta，不动 dw）
            from sqlalchemy import text
            await meta_session.execute(text("DELETE FROM column_metric"))
            await meta_session.execute(text("DELETE FROM metric_info"))
            await meta_session.execute(text("DELETE FROM column_info"))
            await meta_session.execute(text("DELETE FROM table_info"))
            await meta_session.commit()
            logger.info("已清空 travel_meta 四张表")

            service = MetaKnowledgeService(
                dw_mysql_repo=DWMysqlRepository(dw_session),
                meta_mysql_repo=MetaMysqlRepository(meta_session),
                value_es_repo=ValueESRepository(es_client_manager.client),
                column_qdrant_repo=ColumnQdrantRepository(qdrant_client_manager.client),
                metric_qdrant_repo=MetricQdrantRepository(qdrant_client_manager.client),
                embedding_client=embedding_client_manager.client,
            )

            # 3. 构建
            await service.build()

            # 4. 提交 meta 库事务
            await meta_session.commit()
            logger.info("知识库构建完成")
    except Exception as e:
        logger.error(f"构建知识库失败: {str(e)}")
        raise
    finally:
        # 5. 关闭客户端
        await dw_mysql_client_manager.close()
        await meta_mysql_client_manager.close()
        await qdrant_client_manager.close()
        await es_client_manager.close()


if __name__ == "__main__":
    asyncio.run(start_build())
