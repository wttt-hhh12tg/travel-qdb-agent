# 旅游问数系统（travel-agent）

面向旅游出行场景的智能问数系统：业务人员用自然语言查询订单、收入、退款、优惠、转化等经营指标，系统自动生成 SQL 并执行。

## 技术栈

- **框架**：FastAPI + LangGraph（问数状态机）
- **数据**：MySQL（travel_dw 数仓 + travel_meta 元数据）
- **检索**：Qdrant（字段/指标向量召回）+ Elasticsearch（枚举值全文索引）
- **模型**：DeepSeek（SQL 生成）+ bge-large-zh-v1.5（向量化，Docker 本地服务）

## 架构

```
业务库 travel ──ETL──> travel_dw（星型数仓，8 表）
                          │
                          └──构建──> travel_meta（语义字典 4 表）
                                        ├──> Qdrant（字段/指标向量）
                                        └──> ES（枚举值全文索引）

用户提问 ──> query_router ──> QueryService ──> LangGraph 12 节点
                  extract_keywords → recall_column/metric/value → merge
                  → filter_metric/table → add_context → generate_sql
                  → validate_sql → correct_sql/execute_sql
```

## 目录结构

```
travel-agent/
├── app/
│   ├── core/            # 配置加载、日志、lifespan
│   ├── conf/            # 配置数据类
│   ├── clients/         # mysql/qdrant/es/embedding 连接管理
│   ├── models/          # 数据实体（mysql/qdrant/es）
│   ├── repositories/    # 持久层
│   ├── services/        # 业务层（知识库构建、查询）
│   ├── scripts/         # 构建脚本入口
│   ├── agent/           # LangGraph 问数状态机
│   └── api/             # FastAPI 接口
├── conf/                # yaml 配置（app_config / meta_config）
├── prompts/             # LLM 提示词模板
└── sql/                 # 建表与 ETL 脚本
```

## 快速开始

```bash
uv sync                          # 安装依赖（隔离虚拟环境）
cp .env.example .env             # 配置环境变量
uv run -m app.scripts.build_meta_knowledge   # 构建知识库
uv run -m main                   # 启动服务
```

## 前置依赖

- MySQL（travel_dw / travel_meta 已建表并灌数）
- Docker 服务：qdrant(:6333)、elasticsearch(:9200)、embedding(:8081)
