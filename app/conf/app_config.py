# 定义配置数据类模型
from dataclasses import dataclass, field
from pathlib import Path

from dotenv import load_dotenv
from omegaconf import OmegaConf


# ==================== 日志配置模型 ====================
@dataclass
class FileConfig:
    enable: bool
    level: str
    path: str
    rotation: str
    retention: str


@dataclass
class ConsoleConfig:
    enable: bool
    level: str


@dataclass
class LoggingConfig:
    file: FileConfig
    console: ConsoleConfig


# ==================== 数据库配置模型 ====================
@dataclass
class DBConfig:
    host: str
    port: int
    user: str
    password: str
    database: str


# ==================== Qdrant 配置模型 ====================
@dataclass
class QdrantConfig:
    host: str
    port: int
    embedding_size: int
    column_collection: str
    metric_collection: str


# ==================== Embedding 配置模型 ====================
@dataclass
class EmbeddingConfig:
    host: str
    port: int
    model: str


# ==================== ES 配置模型 ====================
@dataclass
class ESConfig:
    host: str
    port: int
    index_name: str


# ==================== LLM 配置模型 ====================
@dataclass
class LLMConfig:
    model_name: str
    api_key: str
    provider: str = "deepseek"          # deepseek | local
    local_model: str = "qwen3-0.6b-local"
    local_base_url: str = "http://127.0.0.1:8080/v1"


# ==================== 应用总配置模型 ====================
@dataclass
class AppConfig:
    logging: LoggingConfig
    db_meta: DBConfig
    db_dw: DBConfig
    qdrant: QdrantConfig
    embedding: EmbeddingConfig
    es: ESConfig
    llm: LLMConfig


# 项目根目录
_project_root = Path(__file__).parents[2]

# 加载 .env 文件（敏感信息：LLM key、数据库密码）
load_dotenv(_project_root / ".env")

# yaml 文件路径
_yaml_path = _project_root / "conf" / "app_config.yaml"

# 加载配置，${oc.env:...} 会从环境变量读取
_yaml_data = OmegaConf.load(_yaml_path)

# 转换为 AppConfig 对象
app_config: AppConfig = OmegaConf.to_object(OmegaConf.merge(AppConfig, _yaml_data))


if __name__ == "__main__":
    print(app_config)
    print("LLM 模型:", app_config.llm.model_name)
    print("DW 库:", app_config.db_dw.database)
    print("Meta 库:", app_config.db_meta.database)
