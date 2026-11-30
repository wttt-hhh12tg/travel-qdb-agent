from dataclasses import dataclass, field
from pathlib import Path

from omegaconf import OmegaConf


# ==================== 字段信息配置模型 ====================
@dataclass
class ColumnConfig:
    name: str
    column_type: str
    role: str
    description: str
    alias: list[str]
    sync: bool = False


# ==================== 表信息配置模型 ====================
@dataclass
class TableConfig:
    name: str
    role: str
    description: str
    columns: list[ColumnConfig]


# ==================== 指标信息配置模型 ====================
@dataclass
class MetricConfig:
    name: str
    description: str
    relevant_columns: list[str]
    alias: list[str]


# ==================== 元数据总配置模型 ====================
@dataclass
class MetaConfig:
    tables: list[TableConfig]
    metrics: list[MetricConfig]


# 项目根目录
_project_root = Path(__file__).parents[2]

# yaml 配置文件路径
_yaml_path = _project_root / "conf" / "meta_config.yaml"

# 加载配置
_yaml_data = OmegaConf.load(_yaml_path)

# 转换为 MetaConfig 对象
meta_config: MetaConfig = OmegaConf.to_object(OmegaConf.merge(MetaConfig, _yaml_data))


if __name__ == "__main__":
    print(f"表数量: {len(meta_config.tables)}")
    print(f"指标数量: {len(meta_config.metrics)}")
    print(meta_config.metrics[0])
