import yaml
from langchain_core.output_parsers import JsonOutputParser
from langchain_core.prompts import PromptTemplate
from langgraph.runtime import Runtime

from app.agent.context import DataAgentContext
from app.agent.llm import llm
from app.agent.state import DataAgentState
from app.core.log import logger
from app.prompt.prompt_loader import load_prompt


async def filter_table(state: DataAgentState, runtime: Runtime[DataAgentContext]):
    """过滤表与字段：LLM 裁剪出回答问题必需的表和字段"""
    runtime.stream_writer({"stage": "过滤表和字段"})

    try:
        query = state["query"]
        table_infos = state["table_infos"]

        template = PromptTemplate(
            template=load_prompt("filter_table_info"),
            input_variables=["query", "table_infos"],
        )
        chain = template | llm | JsonOutputParser()
        result: dict[str, list[str]] = await chain.ainvoke({
            "query": query,
            "table_infos": yaml.dump(table_infos, allow_unicode=True, sort_keys=False),
        })

        # 过滤掉不需要的表和字段（遍历浅拷贝避免删除时跳过）
        for table_info in table_infos[:]:
            table_name = table_info["name"]
            if table_name not in result:
                table_infos.remove(table_info)
            else:
                for column in table_info["columns"][:]:
                    if column["name"] not in result[table_name]:
                        table_info["columns"].remove(column)

        logger.info(f"过滤表和字段完成：{[t['name'] for t in table_infos]}")
        return {"table_infos": table_infos}
    except Exception as e:
        logger.error(f"过滤表和字段失败: {str(e)}")
        raise
