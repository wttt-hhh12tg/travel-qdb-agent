from langgraph.runtime import Runtime

from app.agent.context import DataAgentContext
from app.agent.state import DataAgentState, TableInfoState, ColumnInfoState, MetricInfoState
from app.core.log import logger
from app.models.mysql.column_info_mysql import ColumnInfoMySQL
from app.models.mysql.table_info_mysql import TableInfoMySQL
from app.models.qdrant.column_info_qdrant import ColumnInfoQdrant
from app.models.qdrant.metric_info_qdrant import MetricInfoQdrant


async def merge_retrieved_info(state: DataAgentState, runtime: Runtime[DataAgentContext]):
    """合并召回结果：去重字段、补充主外键、按表分组、生成表与指标信息列表"""
    runtime.stream_writer({"stage": "合并召回"})

    try:
        recall_columns = state["recall_columns"]
        recall_metrics = state["recall_metrics"]
        recall_values = state["recall_values"]
        meta_mysql_repo = runtime.context["meta_mysql_repo"]

        # 1. 收集最完整的字段信息，去重合并
        column_infos_dict: dict[str, ColumnInfoQdrant] = {item["id"]: item for item in recall_columns}

        # 1.2 指标关联的字段
        for recall_metric in recall_metrics:
            for column_id in recall_metric["relevant_columns"]:
                column_info_mysql: ColumnInfoMySQL = await meta_mysql_repo.get_column_info_by_id(column_id)
                if column_info_mysql:
                    column_infos_dict[column_info_mysql.id] = _convert_column_info_mysql_to_qdrant(column_info_mysql)

        # 1.3 字段值对应的字段，并把值写入样例
        for recall_value in recall_values:
            column_id = recall_value["column_id"]
            column_info_mysql: ColumnInfoMySQL = await meta_mysql_repo.get_column_info_by_id(column_id)
            if not column_info_mysql:
                continue
            column_infos_dict[column_info_mysql.id] = _convert_column_info_mysql_to_qdrant(column_info_mysql)
            examples = column_infos_dict[column_info_mysql.id]["examples"]
            value = recall_value["value"]
            if value not in examples:
                examples.append(value)

        # 2. 按表分组
        table_column_infos_dict: dict[str, list[ColumnInfoQdrant]] = {}
        for item in column_infos_dict.values():
            table_id = item["table_id"]
            table_column_infos_dict.setdefault(table_id, []).append(item)

        # 2.2 生成带字段的表信息列表，并补主外键
        table_infos: list[TableInfoState] = []
        for table_id, column_infos in table_column_infos_dict.items():
            key_column_infos: list[ColumnInfoMySQL] = await meta_mysql_repo.get_key_column_infos(table_id)
            for key_column_info_mysql in key_column_infos:
                if key_column_info_mysql.id not in column_infos_dict:
                    column_infos.append(_convert_column_info_mysql_to_qdrant(key_column_info_mysql))

            table_info_mysql: TableInfoMySQL = await meta_mysql_repo.get_table_info_by_id(table_id)
            columns: list[ColumnInfoState] = [
                _convert_column_info_qdrant_to_state(item) for item in column_infos
            ]
            table_infos.append(TableInfoState(
                name=table_info_mysql.name,
                role=table_info_mysql.role,
                description=table_info_mysql.description,
                columns=columns,
            ))

        metric_infos: list[MetricInfoState] = [
            _convert_metric_info_qdrant_to_state(item) for item in recall_metrics
        ]

        logger.info(f"合并召回完成：{len(table_infos)} 表, {len(metric_infos)} 指标")

        return {"table_infos": table_infos, "metric_infos": metric_infos}
    except Exception as e:
        logger.error(f"合并召回失败: {str(e)}")
        raise


def _convert_metric_info_qdrant_to_state(recall_metric: MetricInfoQdrant) -> MetricInfoState:
    return MetricInfoState(
        name=recall_metric["name"],
        description=recall_metric["description"],
        relevant_columns=recall_metric["relevant_columns"],
        alias=recall_metric["alias"],
    )


def _convert_column_info_mysql_to_qdrant(column_info_mysql: ColumnInfoMySQL) -> ColumnInfoQdrant:
    return ColumnInfoQdrant(
        id=column_info_mysql.id,
        name=column_info_mysql.name,
        description=column_info_mysql.description,
        role=column_info_mysql.role,
        type=column_info_mysql.type,
        examples=column_info_mysql.examples,
        table_id=column_info_mysql.table_id,
        alias=column_info_mysql.alias,
    )


def _convert_column_info_qdrant_to_state(column: ColumnInfoQdrant) -> ColumnInfoState:
    return ColumnInfoState(
        name=column["name"],
        type=column["type"],
        role=column["role"],
        examples=column["examples"],
        description=column["description"],
        alias=column["alias"],
    )
