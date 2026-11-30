import yaml
from langchain_core.output_parsers import StrOutputParser
from langchain_core.prompts import PromptTemplate
from langgraph.runtime import Runtime

from app.agent.context import DataAgentContext
from app.agent.llm import llm
from app.agent.state import DataAgentState
from app.core.log import logger
from app.prompt.prompt_loader import load_prompt

MAX_FAIL_COUNT = 5


async def correct_sql(state: DataAgentState, runtime: Runtime[DataAgentContext]):
    """校正 SQL：根据错误信息修复，超过最大次数则报错"""
    if state["fail_count"] > MAX_FAIL_COUNT:
        raise Exception(
            f"校正SQL失败：已重试 {MAX_FAIL_COUNT} 次仍无法通过校验，"
            f"最后一次错误：{state.get('error')}"
        )

    runtime.stream_writer({"stage": "校正SQL"})

    try:
        query = state["query"]
        table_infos = state["table_infos"]
        metric_infos = state["metric_infos"]
        date_info = state["date_info"]
        db_info = state["db_info"]
        sql = state["sql"]
        error = state["error"]

        template = PromptTemplate(
            template=load_prompt("correct_sql"),
            input_variables=["query", "table_infos", "metric_infos", "date_info", "db_info", "sql", "error"],
        )
        chain = template | llm | StrOutputParser()
        sql: str = await chain.ainvoke({
            "query": query,
            "table_infos": yaml.dump(table_infos, allow_unicode=True, sort_keys=False),
            "metric_infos": yaml.dump(metric_infos, allow_unicode=True, sort_keys=False),
            "date_info": yaml.dump(date_info, allow_unicode=True, sort_keys=False),
            "db_info": yaml.dump(db_info, allow_unicode=True, sort_keys=False),
            "sql": sql,
            "error": error,
        })

        logger.info(f"校正SQL完成：{sql}")
        return {"sql": sql, "error": None}
    except Exception as e:
        logger.error(f"校正SQL失败: {str(e)}")
        raise
