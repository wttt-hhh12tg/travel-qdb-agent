from jieba.analyse import extract_tags
from langgraph.runtime import Runtime

from app.agent.context import DataAgentContext
from app.agent.state import DataAgentState
from app.core.log import logger


def extract_keywords(state: DataAgentState, runtime: Runtime[DataAgentContext]):
    """提取关键词：jieba 分词 + 保留原始问题本身"""
    runtime.stream_writer({"stage": "提取关键词"})

    try:
        query = state["query"]

        allow_pos = (
            "n", "nr", "ns", "nt", "nz", "v", "vn",
            "a", "an", "eng", "i", "l",
        )
        keywords: list[str] = extract_tags(query, topK=5, allowPOS=allow_pos)
        # 字面提取可能丢失语义，将问题本身加入关键词
        keywords = list(set(keywords + [query]))
        logger.info(f"提取关键词完成：{keywords}")

        return {"keywords": keywords}
    except Exception as e:
        logger.error(f"提取关键词失败: {str(e)}")
        raise
