from langgraph.runtime import Runtime

from app.agent.context import DataAgentContext
from app.agent.state import DataAgentState
from app.core.log import logger


async def execute_sql(state: DataAgentState, runtime: Runtime[DataAgentContext]):
    """执行 SQL：查询 dw 库并输出结果"""
    runtime.stream_writer({"stage": "执行SQL"})

    try:
        sql = state["sql"]
        dw_mysql_repo = runtime.context["dw_mysql_repo"]

        result = await dw_mysql_repo.execute_sql(sql)
        runtime.stream_writer({"result": result, "sql": sql})

        return {}
    except Exception as e:
        logger.error(f"执行SQL失败: {str(e)}")
        raise
