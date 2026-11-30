from qdrant_client import AsyncQdrantClient, models

from app.conf.app_config import app_config
from app.models.qdrant.column_info_qdrant import ColumnInfoQdrant

"""
操作 Qdrant 字段向量数据的持久层
"""


class ColumnQdrantRepository:
    def __init__(self, client: AsyncQdrantClient):
        self.client = client
        self.collection_name = app_config.qdrant.column_collection

    # 创建集合（存在则先删除重建）
    async def _create_collection(self):
        if await self.client.collection_exists(collection_name=self.collection_name):
            await self.client.delete_collection(collection_name=self.collection_name)
        await self.client.create_collection(
            collection_name=self.collection_name,
            vectors_config=models.VectorParams(
                size=app_config.qdrant.embedding_size,
                distance=models.Distance.COSINE,
            ),
        )

    # 批量插入字段信息向量
    async def insert_column_info_vectors(self, ids: list[str],
                                         payloads: list[ColumnInfoQdrant],
                                         vectors: list[list[float]]):
        await self._create_collection()

        batch_size = 50
        for i in range(0, len(ids), batch_size):
            batch_ids = ids[i:i + batch_size]
            batch_payloads = payloads[i:i + batch_size]
            batch_vectors = vectors[i:i + batch_size]
            await self.client.upsert(
                collection_name=self.collection_name,
                points=[
                    models.PointStruct(
                        id=batch_ids[j],
                        payload=batch_payloads[j],
                        vector=batch_vectors[j],
                    )
                    for j in range(len(batch_vectors))
                ],
            )

    # 搜索
    async def search(self, keyword_vector: list[float]) -> list[ColumnInfoQdrant]:
        response = await self.client.query_points(
            collection_name=self.collection_name,
            query=keyword_vector,
            score_threshold=0.6,
        )
        return [ColumnInfoQdrant(**point.payload) for point in response.points]
