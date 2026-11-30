import uuid

from app.clients.embedding_client_manager import TEIEmbeddings
from app.conf.meta_config import meta_config, TableConfig, MetricConfig
from app.core.log import logger
from app.models.es.value_info_es import ValueInfoES
from app.models.mysql.column_info_mysql import ColumnInfoMySQL
from app.models.mysql.column_metric_mysql import ColumnMetricMySQL
from app.models.mysql.metric_info_mysql import MetricInfoMySQL
from app.models.mysql.table_info_mysql import TableInfoMySQL
from app.models.qdrant.column_info_qdrant import ColumnInfoQdrant
from app.models.qdrant.metric_info_qdrant import MetricInfoQdrant
from app.repositories.es.value_es_repository import ValueESRepository
from app.repositories.mysql.dw_mysql_repository import DWMysqlRepository
from app.repositories.mysql.meta_mysql_repository import MetaMysqlRepository
from app.repositories.qdrant.column_qdrant_repository import ColumnQdrantRepository
from app.repositories.qdrant.metric_qdrant_repository import MetricQdrantRepository


class MetaKnowledgeService:
    """
    构建知识库的业务层。

    流程：
    1. 处理表和字段信息
       1.1 保存表/字段信息到 travel_meta 库
       1.2 字段信息向量化入 Qdrant
       1.3 枚举字段值入 ES 全文索引
    2. 处理指标信息
       2.1 保存指标信息到 travel_meta 库
       2.2 指标信息向量化入 Qdrant
    """

    def __init__(
            self,
            dw_mysql_repo: DWMysqlRepository,
            meta_mysql_repo: MetaMysqlRepository,
            value_es_repo: ValueESRepository,
            column_qdrant_repo: ColumnQdrantRepository,
            metric_qdrant_repo: MetricQdrantRepository,
            embedding_client: TEIEmbeddings,
    ):
        self.dw_mysql_repo = dw_mysql_repo
        self.meta_mysql_repo = meta_mysql_repo
        self.value_es_repo = value_es_repo
        self.column_qdrant_repo = column_qdrant_repo
        self.metric_qdrant_repo = metric_qdrant_repo
        self.embedding_client = embedding_client

    # 构建知识库的总入口
    async def build(self):
        # 1. 处理表和字段信息
        column_infos: list[ColumnInfoMySQL] = await self._save_table_infos_to_meta(meta_config.tables)
        logger.info("表和字段信息保存到 travel_meta 完成")

        await self._save_column_infos_to_qdrant(column_infos)
        logger.info("字段信息向量化入 Qdrant 完成")

        await self._save_value_infos_to_es(column_infos, meta_config.tables)
        logger.info("字段值入 ES 全文索引完成")

        # 2. 处理指标信息
        metric_infos: list[MetricInfoMySQL] = self._save_metric_infos_to_meta(meta_config.metrics)
        logger.info("指标信息保存到 travel_meta 完成")

        await self._save_metric_infos_to_qdrant(metric_infos)
        logger.info("指标信息向量化入 Qdrant 完成")

    # 1.1 保存表/字段信息到 meta 库
    async def _save_table_infos_to_meta(self, tables: list[TableConfig]) -> list[ColumnInfoMySQL]:
        table_infos: list[TableInfoMySQL] = []
        column_infos: list[ColumnInfoMySQL] = []

        for table in tables:
            table_infos.append(TableInfoMySQL(
                id=table.name,
                name=table.name,
                role=table.role,
                description=table.description,
            ))

            for column in table.columns:
                # 从 dw 库抽样字段值（前 10 个去重值）
                raw_examples = await self.dw_mysql_repo.get_column_values(table.name, column.name)
                # 过滤 None 值后转字符串（可空列的空值不应作为示例值）
                examples = [str(v) for v in raw_examples if v is not None]

                column_infos.append(ColumnInfoMySQL(
                    id=f"{table.name}.{column.name}",
                    name=column.name,
                    type=column.column_type,
                    role=column.role,
                    examples=examples,
                    description=column.description,
                    alias=column.alias,
                    table_id=table.name,
                ))

        self.meta_mysql_repo.add_table_infos(table_infos)
        self.meta_mysql_repo.add_column_infos(column_infos)
        return column_infos

    # 1.2 字段信息向量化入 Qdrant
    async def _save_column_infos_to_qdrant(self, column_infos: list[ColumnInfoMySQL]):
        temp_list: list[dict] = []
        for column_info in column_infos:
            payload = ColumnInfoQdrant(
                id=column_info.id,
                name=column_info.name,
                type=column_info.type,
                role=column_info.role,
                examples=column_info.examples,
                description=column_info.description,
                alias=column_info.alias,
                table_id=column_info.table_id,
            )
            # 名称
            temp_list.append({"id": str(uuid.uuid4()), "text": column_info.name, "payload": payload})
            # 描述
            temp_list.append({"id": str(uuid.uuid4()), "text": column_info.description, "payload": payload})
            # 别名
            for alia in column_info.alias:
                temp_list.append({"id": str(uuid.uuid4()), "text": alia, "payload": payload})

        ids = [item["id"] for item in temp_list]
        payloads = [item["payload"] for item in temp_list]
        texts = [item["text"] for item in temp_list]

        vectors = await self._embed_texts(texts)
        await self.column_qdrant_repo.insert_column_info_vectors(ids, payloads, vectors)

    # 1.3 枚举字段值入 ES
    async def _save_value_infos_to_es(self, column_infos: list[ColumnInfoMySQL], tables: list[TableConfig]):
        # 收集每个字段是否要建全文索引
        column_syncs: dict[str, bool] = {}
        for table in tables:
            for column in table.columns:
                column_syncs[f"{table.name}.{column.name}"] = column.sync

        value_infos: list[ValueInfoES] = []
        for column_info in column_infos:
            if column_syncs.get(column_info.id, False):
                # sync=true：取全部去重值（limit=0）
                values = await self.dw_mysql_repo.get_column_values(column_info.table_id, column_info.name, 0)
                for value in values:
                    if value is None:
                        continue
                    value_infos.append(ValueInfoES(
                        id=f"{column_info.id}.{value}",
                        value=str(value),
                        type=column_info.type,
                        column_id=column_info.id,
                        column_name=column_info.name,
                        table_id=column_info.table_id,
                        table_name=column_info.table_id,
                    ))

        await self.value_es_repo.insert_value_infos(value_infos)
        logger.info(f"写入 ES 的字段值文档数: {len(value_infos)}")

    # 2.1 保存指标信息到 meta 库
    def _save_metric_infos_to_meta(self, metrics: list[MetricConfig]) -> list[MetricInfoMySQL]:
        metric_infos: list[MetricInfoMySQL] = []
        column_metrics: list[ColumnMetricMySQL] = []

        for metric in metrics:
            metric_infos.append(MetricInfoMySQL(
                id=metric.name,
                name=metric.name,
                description=metric.description,
                relevant_columns=metric.relevant_columns,
                alias=metric.alias,
            ))
            for column_id in metric.relevant_columns:
                column_metrics.append(ColumnMetricMySQL(
                    column_id=column_id,
                    metric_id=metric.name,
                ))

        self.meta_mysql_repo.add_metric_infos(metric_infos)
        self.meta_mysql_repo.add_column_metrics(column_metrics)
        return metric_infos

    # 2.2 指标信息向量化入 Qdrant
    async def _save_metric_infos_to_qdrant(self, metric_infos: list[MetricInfoMySQL]):
        temp_list: list[dict] = []
        for metric_info in metric_infos:
            payload = MetricInfoQdrant(
                id=metric_info.id,
                name=metric_info.name,
                description=metric_info.description,
                alias=metric_info.alias,
                relevant_columns=metric_info.relevant_columns,
            )
            temp_list.append({"id": str(uuid.uuid4()), "text": metric_info.name, "payload": payload})
            temp_list.append({"id": str(uuid.uuid4()), "text": metric_info.description, "payload": payload})
            for alia in metric_info.alias:
                temp_list.append({"id": str(uuid.uuid4()), "text": alia, "payload": payload})

        ids = [item["id"] for item in temp_list]
        payloads = [item["payload"] for item in temp_list]
        texts = [item["text"] for item in temp_list]

        vectors = await self._embed_texts(texts)
        await self.metric_qdrant_repo.insert_metric_info_vectors(ids, payloads, vectors)

    # 批量向量化文本
    async def _embed_texts(self, texts: list[str]) -> list[list[float]]:
        batch_size = 16
        vectors: list[list[float]] = []
        for i in range(0, len(texts), batch_size):
            batch = texts[i:i + batch_size]
            batch_vectors = await self.embedding_client.aembed_documents(batch)
            vectors.extend(batch_vectors)
        return vectors
