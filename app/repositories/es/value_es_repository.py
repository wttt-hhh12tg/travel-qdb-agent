from elasticsearch import AsyncElasticsearch

from app.conf.app_config import app_config
from app.models.es.value_info_es import ValueInfoES

"""
操作 ES 字段值全文索引的持久层
"""


class ValueESRepository:
    def __init__(self, client: AsyncElasticsearch):
        self.client = client
        self.index_name = app_config.es.index_name

    mappings = {
        "dynamic": False,
        "properties": {
            "id": {"type": "keyword", "index": False},
            "value": {"type": "text", "analyzer": "ik_max_word", "index": True},
            "type": {"type": "keyword", "index": False},
            "column_id": {"type": "keyword", "index": False},
            "column_name": {"type": "keyword", "index": False},
            "table_id": {"type": "keyword", "index": False},
            "table_name": {"type": "keyword", "index": False},
        }
    }

    # 创建索引库（存在则先删除重建）
    async def _create_index(self):
        if await self.client.indices.exists(index=self.index_name):
            await self.client.indices.delete(index=self.index_name)
        await self.client.indices.create(index=self.index_name, mappings=self.mappings)

    # 批量保存字段值文档
    async def insert_value_infos(self, value_infos: list[ValueInfoES]):
        await self._create_index()

        batch_size = 50
        for i in range(0, len(value_infos), batch_size):
            batch = value_infos[i:i + batch_size]
            operations = []
            for value_info in batch:
                operations.append({"index": {"_index": self.index_name}})
                operations.append(value_info)
            await self.client.bulk(operations=operations)

    # 搜索
    async def search(self, keyword: str) -> list[ValueInfoES]:
        result = await self.client.search(
            index=self.index_name,
            query={"match": {"value": keyword}},
        )
        return [ValueInfoES(**item["_source"]) for item in result["hits"]["hits"]]
