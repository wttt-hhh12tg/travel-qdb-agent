from langchain_core.output_parsers import JsonOutputParser
from langchain_core.prompts import PromptTemplate
from langgraph.runtime import Runtime

from app.agent.context import DataAgentContext
from app.agent.llm import llm
from app.agent.state import DataAgentState
from app.core.log import logger
from app.models.qdrant.column_info_qdrant import ColumnInfoQdrant
from app.prompt.prompt_loader import load_prompt


async def recall_column(state: DataAgentState, runtime: Runtime[DataAgentContext]):
    """召回字段：LLM 语义扩展关键词 → 向量化 → Qdrant 检索"""
    runtime.stream_writer({"stage": "召回字段"})

    try:
        query = state["query"]
        keywords = state["keywords"]
        embedding_client = runtime.context["embedding_client"]
        column_qdrant_repo = runtime.context["column_qdrant_repo"]

        # 1. LLM 语义扩展关键词
        template = PromptTemplate(
            template=load_prompt("extend_keywords_for_column_recall"),
            input_variables=["query"],
        )
        chain = template | llm | JsonOutputParser()
        result: list[str] = await chain.ainvoke({"query": query})
        keywords = list(set(result + keywords))

        # 2. 向量化
        keyword_vectors = await embedding_client.aembed_documents(keywords)

        # 3. 逐关键词检索并去重
        recall_columns_dict: dict[str, ColumnInfoQdrant] = {}
        for keyword_vector in keyword_vectors:
            column_infos: list[ColumnInfoQdrant] = await column_qdrant_repo.search(keyword_vector)
            for column_info in column_infos:
                recall_columns_dict[column_info["id"]] = column_info

        recall_columns = list(recall_columns_dict.values())
        logger.info(f"召回字段完成：{len(recall_columns)} 个")

        return {"recall_columns": recall_columns}
    except Exception as e:
        logger.exception(f"召回字段失败: {e}")
        raise
