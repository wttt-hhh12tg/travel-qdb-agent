from datetime import datetime

from langgraph.runtime import Runtime

from app.agent.context import DataAgentContext
from app.agent.state import DataAgentState, DateInfoState, DBInfoState
from app.core.log import logger


async def add_extra_context(state: DataAgentState, runtime: Runtime[DataAgentContext]):
    """补充上下文：当前日期信息 + 数据库方言版本"""
    runtime.stream_writer({"stage": "补充上下文"})

    try:
        dw_mysql_repo = runtime.context["dw_mysql_repo"]

        today = datetime.today()
        date_info = DateInfoState(
            date=today.strftime("%Y-%m-%d"),
            weekday=today.strftime("%A"),
            quarter=f"Q{(today.month + 2) // 3}",
        )

        db_info_dict = await dw_mysql_repo.get_db_info()
        db_info = DBInfoState(**db_info_dict)

        logger.info(f"补充上下文完成: {date_info} -- {db_info}")
        return {"date_info": date_info, "db_info": db_info}
    except Exception as e:
        logger.error(f"补充上下文失败: {str(e)}")
        raise
