-- =====================================================================
-- 旅游问数系统 · 元数据库建表脚本（travel_meta）
-- 依据：travel-dw-建模方案-v3.md + 掌柜问数 meta 库结构
-- 内容：4 张表 —— table_info / column_info / metric_info / column_metric
-- 执行：mysql -h127.0.0.1 -P3306 -uroot -p < travel_meta.sql
-- 说明：本脚本只建表。语义内容（表/字段/指标的口径）由构建脚本写入
-- =====================================================================

SET NAMES utf8mb4;

CREATE DATABASE IF NOT EXISTS `travel_meta`
    DEFAULT CHARACTER SET utf8mb4
    COLLATE utf8mb4_general_ci;

USE `travel_meta`;

-- ---------------------------------------------------------------------
-- 重建开关（默认关闭）
-- ---------------------------------------------------------------------
-- DROP TABLE IF EXISTS column_metric;
-- DROP TABLE IF EXISTS metric_info;
-- DROP TABLE IF EXISTS column_info;
-- DROP TABLE IF EXISTS table_info;


-- =====================================================================
-- 1. table_info  表元信息
--    一行 = 数仓中的一张表（对应 travel_dw 的 8 张表）
-- =====================================================================
CREATE TABLE IF NOT EXISTS table_info
(
    id          VARCHAR(64)  NOT NULL COMMENT '表编号，与数仓表名一致',
    name        VARCHAR(128) NOT NULL COMMENT '表名称',
    `role`      VARCHAR(32)  NOT NULL COMMENT '表类型：fact 事实表 / dim 维度表',
    description TEXT         NULL COMMENT '表描述（业务含义、适用场景）',
    PRIMARY KEY (id)
) ENGINE = InnoDB
  DEFAULT CHARSET = utf8mb4 COMMENT = '表元信息';


-- =====================================================================
-- 2. column_info  字段元信息
--    一行 = 一个字段；id 采用 "表名.字段名" 格式
--    examples 存从 dw 实际抽样得到的值，供"值召回"和"提示模型取值格式"
-- =====================================================================
CREATE TABLE IF NOT EXISTS column_info
(
    id          VARCHAR(64)  NOT NULL COMMENT '列编号，格式 表名.字段名',
    name        VARCHAR(128) NOT NULL COMMENT '列名称',
    `type`      VARCHAR(64)  NOT NULL COMMENT '数据类型，如 varchar(20)、decimal(12,2)',
    `role`      VARCHAR(32)  NOT NULL COMMENT '列类型：primary_key/foreign_key/measure/dimension',
    examples    JSON         NULL COMMENT '数据示例（从数仓抽样，含枚举值）',
    description TEXT         NULL COMMENT '列描述（业务含义、枚举中文映射、计算规则）',
    alias       JSON         NULL COMMENT '列别名（用户可能的叫法）',
    table_id    VARCHAR(64)  NOT NULL COMMENT '所属表编号',
    PRIMARY KEY (id),
    KEY idx_column_info_table (table_id),
    KEY idx_column_info_role (`role`)
) ENGINE = InnoDB
  DEFAULT CHARSET = utf8mb4 COMMENT = '字段元信息';


-- =====================================================================
-- 3. metric_info  指标元信息
--    一行 = 一个业务指标（对应 v3 §5 的 15 个指标）
--    description 必须写全口径公式，否则模型无法正确计算
-- =====================================================================
CREATE TABLE IF NOT EXISTS metric_info
(
    id               VARCHAR(64)  NOT NULL COMMENT '指标编号，与指标名称一致',
    name             VARCHAR(128) NOT NULL COMMENT '指标名称',
    description      TEXT         NULL COMMENT '指标描述，必须包含计算公式与过滤条件',
    relevant_columns JSON         NULL COMMENT '关联的列编号列表',
    alias            JSON         NULL COMMENT '指标别名（用户可能的叫法）',
    PRIMARY KEY (id)
) ENGINE = InnoDB
  DEFAULT CHARSET = utf8mb4 COMMENT = '指标元信息';


-- =====================================================================
-- 4. column_metric  字段与指标关联
--    支撑"召回到指标后反查其关联字段"
-- =====================================================================
CREATE TABLE IF NOT EXISTS column_metric
(
    column_id VARCHAR(64) NOT NULL COMMENT '列编号',
    metric_id VARCHAR(64) NOT NULL COMMENT '指标编号',
    PRIMARY KEY (column_id, metric_id),
    KEY idx_column_metric_metric (metric_id)
) ENGINE = InnoDB
  DEFAULT CHARSET = utf8mb4 COMMENT = '字段与指标关联表';


-- =====================================================================
-- 5. 建表后自检
-- =====================================================================
-- SELECT 'table_info' AS t, COUNT(*) AS c FROM table_info
-- UNION ALL SELECT 'column_info', COUNT(*) FROM column_info
-- UNION ALL SELECT 'metric_info', COUNT(*) FROM metric_info
-- UNION ALL SELECT 'column_metric', COUNT(*) FROM column_metric;


-- =====================================================================
-- 说明：本库只承载元数据，不含业务数据。
-- 后续由构建脚本完成两步写入：
--   1) 读 travel-dw 抽样字段值 → 填 column_info.examples
--   2) 按语义字典（旅游版 meta_config）→ 填 table_info / column_info /
--      metric_info / column_metric
-- 构建完成后，再向量化入 Qdrant、枚举值入 ES。
-- =====================================================================
