from langgraph.constants import START, END
from langgraph.graph import StateGraph

from app.agent.context import DataAgentContext
from app.agent.state import DataAgentState
from app.agent.nodes.add_extra_context import add_extra_context
from app.agent.nodes.correct_sql import correct_sql
from app.agent.nodes.execute_sql import execute_sql
from app.agent.nodes.extract_keywords import extract_keywords
from app.agent.nodes.filter_metric import filter_metric
from app.agent.nodes.filter_table import filter_table
from app.agent.nodes.generate_sql import generate_sql
from app.agent.nodes.merge_retrieved_info import merge_retrieved_info
from app.agent.nodes.recall_column import recall_column
from app.agent.nodes.recall_metric import recall_metric
from app.agent.nodes.recall_value import recall_value
from app.agent.nodes.validate_sql import validate_sql


# 创建状态图
state_graph = StateGraph(
    state_schema=DataAgentState,
    context_schema=DataAgentContext,
)

# 添加节点
state_graph.add_node("extract_keywords", extract_keywords)
state_graph.add_node("recall_column", recall_column)
state_graph.add_node("recall_metric", recall_metric)
state_graph.add_node("recall_value", recall_value)
state_graph.add_node("merge_retrieved_info", merge_retrieved_info)
state_graph.add_node("filter_metric", filter_metric)
state_graph.add_node("filter_table", filter_table)
state_graph.add_node("add_extra_context", add_extra_context)
state_graph.add_node("generate_sql", generate_sql)
state_graph.add_node("validate_sql", validate_sql)
state_graph.add_node("correct_sql", correct_sql)
state_graph.add_node("execute_sql", execute_sql)

# 添加边
state_graph.add_edge(START, "extract_keywords")
state_graph.add_edge("extract_keywords", "recall_column")
state_graph.add_edge("extract_keywords", "recall_metric")
state_graph.add_edge("extract_keywords", "recall_value")
state_graph.add_edge("recall_column", "merge_retrieved_info")
state_graph.add_edge("recall_metric", "merge_retrieved_info")
state_graph.add_edge("recall_value", "merge_retrieved_info")
state_graph.add_edge("merge_retrieved_info", "filter_metric")
state_graph.add_edge("merge_retrieved_info", "filter_table")
state_graph.add_edge("filter_metric", "add_extra_context")
state_graph.add_edge("filter_table", "add_extra_context")
state_graph.add_edge("add_extra_context", "generate_sql")
state_graph.add_edge("generate_sql", "validate_sql")

# 条件边：校验通过执行，失败校正
state_graph.add_conditional_edges(
    "validate_sql",
    lambda state: "execute_sql" if state.get("error") is None else "correct_sql",
    {"execute_sql": "execute_sql", "correct_sql": "correct_sql"},
)
state_graph.add_edge("correct_sql", "validate_sql")
state_graph.add_edge("execute_sql", END)

# 编译图
compiled_graph = state_graph.compile()
