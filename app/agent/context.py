from typing import TypedDict

from app.clients.embedding_client_manager import TEIEmbeddings
from app.repositories.es.value_es_repository import ValueESRepository
from app.repositories.mysql.dw_mysql_repository import DWMysqlRepository
from app.repositories.mysql.meta_mysql_repository import MetaMysqlRepository
from app.repositories.qdrant.column_qdrant_repository import ColumnQdrantRepository
from app.repositories.qdrant.metric_qdrant_repository import MetricQdrantRepository


# 自定义上下文：包含不可变的依赖模块对象
class DataAgentContext(TypedDict):
    embedding_client: TEIEmbeddings
    column_qdrant_repo: ColumnQdrantRepository
    metric_qdrant_repo: MetricQdrantRepository
    value_es_repo: ValueESRepository
    meta_mysql_repo: MetaMysqlRepository
    dw_mysql_repo: DWMysqlRepository
