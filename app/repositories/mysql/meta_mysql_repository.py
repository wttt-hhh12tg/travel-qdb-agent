from sqlalchemy import Select
from sqlalchemy.ext.asyncio import AsyncSession

from app.models.mysql.column_info_mysql import ColumnInfoMySQL
from app.models.mysql.column_metric_mysql import ColumnMetricMySQL
from app.models.mysql.metric_info_mysql import MetricInfoMySQL
from app.models.mysql.table_info_mysql import TableInfoMySQL

"""
操作 MySQL travel_meta 库的持久层
"""


class MetaMysqlRepository:
    def __init__(self, session: AsyncSession):
        self.session = session

    # 向 table_info 表插入多条数据
    def add_table_infos(self, table_infos: list[TableInfoMySQL]):
        self.session.add_all(table_infos)

    # 向 column_info 表插入多条数据
    def add_column_infos(self, column_infos: list[ColumnInfoMySQL]):
        self.session.add_all(column_infos)

    # 向 metric_info 表插入多条数据
    def add_metric_infos(self, metric_infos: list[MetricInfoMySQL]):
        self.session.add_all(metric_infos)

    # 向 column_metric 表插入多条数据
    def add_column_metrics(self, column_metrics: list[ColumnMetricMySQL]):
        self.session.add_all(column_metrics)

    # 获取指定 id 的字段信息
    async def get_column_info_by_id(self, column_id: str) -> ColumnInfoMySQL:
        return await self.session.get(ColumnInfoMySQL, column_id)

    # 查询指定表的所有主键和外键字段信息列表
    async def get_key_column_infos(self, table_id: str) -> list[ColumnInfoMySQL]:
        result = await self.session.execute(
            Select(ColumnInfoMySQL)
            .where(ColumnInfoMySQL.table_id == table_id)
            .where(ColumnInfoMySQL.role.in_(["primary_key", "foreign_key"]))
        )
        return result.scalars().all()

    # 查询指定表的信息
    async def get_table_info_by_id(self, table_id: str) -> TableInfoMySQL:
        return await self.session.get(TableInfoMySQL, table_id)
