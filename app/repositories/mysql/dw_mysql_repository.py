from sqlalchemy import text
from sqlalchemy.ext.asyncio import AsyncSession

"""
操作 MySQL travel_dw 库的持久层
"""


class DWMysqlRepository:
    def __init__(self, session: AsyncSession):
        self.session = session

    # 查询指定表中指定字段的指定数量的去重值列表
    async def get_column_values(self, table_name: str, column_name: str, limit: int = 10) -> list:
        if limit == 0:
            sql = f"select distinct `{column_name}` from `{table_name}`"
        else:
            sql = f"select distinct `{column_name}` from `{table_name}` limit {limit}"

        result = await self.session.execute(text(sql))
        return result.scalars().all()

    # 查询数据库信息（方言与版本）
    async def get_db_info(self) -> dict[str, str]:
        name = self.session.bind.dialect.name
        result = await self.session.execute(text("select version()"))
        version: str = result.scalar()
        return {"dialect": name, "version": version}

    # 校验 SQL（用 explain，不真正执行）
    async def validate_sql(self, sql: str):
        await self.session.execute(text(f"explain {sql}"))

    # 执行查询，返回字典列表
    async def execute_sql(self, sql: str) -> list[dict]:
        result = await self.session.execute(text(sql))
        return [dict(item) for item in result.mappings().all()]
