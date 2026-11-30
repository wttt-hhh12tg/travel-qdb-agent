from langchain_core.output_parsers import JsonOutputParser
from langchain_core.prompts import PromptTemplate
from langgraph.runtime import Runtime

from app.agent.context import DataAgentContext
from app.agent.llm import llm
from app.agent.state import DataAgentState
from app.core.log import logger
from app.models.es.value_info_es import ValueInfoES
from app.prompt.prompt_loader import load_prompt


async def recall_value(state: DataAgentState, runtime: Runtime[DataAgentContext]):
    """召回字段值：LLM 语义扩展关键词 → ES 全文检索"""
    runtime.stream_writer({"stage": "召回字段值"})

    try:
        query = state["query"]
        keywords = state["keywords"]
        value_es_repo = runtime.context["value_es_repo"]

        template = PromptTemplate(
            template=load_prompt("extend_keywords_for_value_recall"),
            input_variables=["query"],
        )
        chain = template | llm | JsonOutputParser()
        result: list[str] = await chain.ainvoke({"query": query})
        keywords = list(set(result + keywords))

        recall_values_dict: dict[str, ValueInfoES] = {}
        for keyword in keywords:
            value_infos: list[ValueInfoES] = await value_es_repo.search(keyword)
            for value_info in value_infos:
                recall_values_dict[value_info["id"]] = value_info

        recall_values = list(recall_values_dict.values())
        logger.info(f"召回字段值完成：{len(recall_values)} 个")

        return {"recall_values": recall_values}
    except Exception as e:
        logger.exception(f"召回字段值失败: {e}")
        raise
