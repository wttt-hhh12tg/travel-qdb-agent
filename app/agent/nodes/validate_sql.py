from langgraph.runtime import Runtime

from app.agent.context import DataAgentContext
from app.agent.state import DataAgentState
from app.core.log import logger


async def validate_sql(state: DataAgentState, runtime: Runtime[DataAgentContext]):
    """校验 SQL：用 explain 校验语法，不真正执行"""
    runtime.stream_writer({"stage": "校验SQL"})

    try:
        sql = state["sql"]
        dw_mysql_repo = runtime.context["dw_mysql_repo"]

        await dw_mysql_repo.validate_sql(sql)
        logger.info("SQL 校验通过")
        return {"error": None}
    except Exception as e:
        logger.error(f"校验SQL失败: {str(e)}")
        return {"error": f"校验SQL失败: {str(e)}", "fail_count": state["fail_count"] + 1}
