from langchain_core.output_parsers import JsonOutputParser
from langchain_core.prompts import PromptTemplate
from langgraph.runtime import Runtime

from app.agent.context import DataAgentContext
from app.agent.llm import llm
from app.agent.state import DataAgentState
from app.core.log import logger
from app.models.qdrant.metric_info_qdrant import MetricInfoQdrant
from app.prompt.prompt_loader import load_prompt


async def recall_metric(state: DataAgentState, runtime: Runtime[DataAgentContext]):
    """召回指标：LLM 语义扩展关键词 → 向量化 → Qdrant 检索"""
    runtime.stream_writer({"stage": "召回指标"})

    try:
        query = state["query"]
        keywords = state["keywords"]
        embedding_client = runtime.context["embedding_client"]
        metric_qdrant_repo = runtime.context["metric_qdrant_repo"]

        template = PromptTemplate(
            template=load_prompt("extend_keywords_for_metric_recall"),
            input_variables=["query"],
        )
        chain = template | llm | JsonOutputParser()
        result: list[str] = await chain.ainvoke({"query": query})
        keywords = list(set(result + keywords))

        keyword_vectors = await embedding_client.aembed_documents(keywords)

        recall_metrics_dict: dict[str, MetricInfoQdrant] = {}
        for keyword_vector in keyword_vectors:
            metric_infos: list[MetricInfoQdrant] = await metric_qdrant_repo.search(keyword_vector)
            for metric_info in metric_infos:
                recall_metrics_dict[metric_info["id"]] = metric_info

        recall_metrics = list(recall_metrics_dict.values())
        logger.info(f"召回指标完成：{len(recall_metrics)} 个")

        return {"recall_metrics": recall_metrics}
    except Exception as e:
        logger.exception(f"召回指标失败: {e}")
        raise
