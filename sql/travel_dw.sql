-- =====================================================================
-- 旅游问数系统 · 数仓建表脚本（travel_dw）
-- 依据：travel-dw-建模方案-v3.md
-- 内容：1 张事实表 + 7 张维表，共 8 张
-- 执行：mysql -h127.0.0.1 -P3306 -uroot -p < travel_dw.sql
-- 说明：本脚本仅建库建表 + 生成日期维，不写入业务数据（数据由 ETL 写入）
-- =====================================================================

SET NAMES utf8mb4;
SET SESSION cte_max_recursion_depth = 4000;

CREATE DATABASE IF NOT EXISTS `travel_dw`
    DEFAULT CHARACTER SET utf8mb4
    COLLATE utf8mb4_general_ci;

USE `travel_dw`;

-- ---------------------------------------------------------------------
-- 重建开关（默认关闭）
-- 如需清空重建，先取消下面 8 行注释；注意会连同数据一起删除
-- ---------------------------------------------------------------------
-- DROP TABLE IF EXISTS fact_order_item;
-- DROP TABLE IF EXISTS dim_product;
-- DROP TABLE IF EXISTS dim_user;
-- DROP TABLE IF EXISTS dim_supplier;
-- DROP TABLE IF EXISTS dim_area;
-- DROP TABLE IF EXISTS dim_channel;
-- DROP TABLE IF EXISTS dim_currency;
-- DROP TABLE IF EXISTS dim_date;


-- =====================================================================
-- 1. dim_date  日期维（程序生成）
-- =====================================================================
CREATE TABLE IF NOT EXISTS dim_date
(
    date_id       INT          NOT NULL COMMENT '日期ID，格式 yyyyMMdd',
    full_date     DATE         NOT NULL COMMENT '日期',
    year          SMALLINT     NOT NULL COMMENT '年',
    quarter       VARCHAR(2)   NOT NULL COMMENT '季度 Q1-Q4',
    month         TINYINT      NOT NULL COMMENT '月 1-12',
    day           TINYINT      NOT NULL COMMENT '日 1-31',
    month_name    VARCHAR(7)   NOT NULL COMMENT '年月，格式 yyyy-MM，按月分组用',
    week_of_year  TINYINT      NOT NULL COMMENT '一年中的第几周',
    weekday_name  VARCHAR(10)  NOT NULL COMMENT '星期名称，如 星期一',
    is_weekend    TINYINT(1)   NOT NULL DEFAULT 0 COMMENT '是否周末：1是 0否',
    is_holiday    TINYINT(1)   NOT NULL DEFAULT 0 COMMENT '是否法定节假日：1是 0否（当前未填充，见文件末尾说明）',
    holiday_name  VARCHAR(50)  NULL COMMENT '节假日名称，如 国庆节',
    PRIMARY KEY (date_id),
    KEY idx_dim_date_year_month (year, month)
) ENGINE = InnoDB
  DEFAULT CHARSET = utf8mb4 COMMENT = '日期维度表';


-- =====================================================================
-- 2. dim_area  地区维（省/市/区县三级）
-- =====================================================================
CREATE TABLE IF NOT EXISTS dim_area
(
    area_id            BIGINT UNSIGNED NOT NULL COMMENT '地区ID',
    area_code          VARCHAR(20)     NOT NULL COMMENT '地区编码',
    area_name          VARCHAR(100)    NOT NULL COMMENT '地区名称',
    area_level         TINYINT UNSIGNED NOT NULL COMMENT '地区层级：1省 2市 3区县',
    parent_area_id     BIGINT UNSIGNED NULL COMMENT '父级地区ID',
    parent_area_name   VARCHAR(100)    NULL COMMENT '父级地区名称',
    province_name      VARCHAR(100)    NULL COMMENT '所属省份名称，按省分析直接用此列',
    city_name          VARCHAR(100)    NULL COMMENT '所属城市名称',
    PRIMARY KEY (area_id),
    KEY idx_dim_area_province (province_name),
    KEY idx_dim_area_level (area_level)
) ENGINE = InnoDB
  DEFAULT CHARSET = utf8mb4 COMMENT = '地区维度表（省/市/区县三级）';


-- =====================================================================
-- 3. dim_channel  渠道维
-- =====================================================================
CREATE TABLE IF NOT EXISTS dim_channel
(
    channel_code VARCHAR(20) NOT NULL COMMENT '渠道编码',
    channel_name VARCHAR(50) NOT NULL COMMENT '渠道名称，如 App、Web、小程序',
    PRIMARY KEY (channel_code)
) ENGINE = InnoDB
  DEFAULT CHARSET = utf8mb4 COMMENT = '渠道维度表';


-- =====================================================================
-- 4. dim_currency  币种维
-- =====================================================================
CREATE TABLE IF NOT EXISTS dim_currency
(
    currency_code   VARCHAR(10) NOT NULL COMMENT '币种编码，如 CNY',
    currency_name   VARCHAR(50) NOT NULL COMMENT '币种名称',
    symbol          VARCHAR(10) NOT NULL COMMENT '币种符号，如 ¥',
    precision_scale TINYINT UNSIGNED NOT NULL DEFAULT 2 COMMENT '金额精度位数',
    PRIMARY KEY (currency_code)
) ENGINE = InnoDB
  DEFAULT CHARSET = utf8mb4 COMMENT = '币种维度表';


-- =====================================================================
-- 5. dim_supplier  供应商维
-- =====================================================================
CREATE TABLE IF NOT EXISTS dim_supplier
(
    supplier_id        BIGINT UNSIGNED NOT NULL COMMENT '供应商ID',
    supplier_code      VARCHAR(30)     NOT NULL COMMENT '供应商编码',
    supplier_name      VARCHAR(200)    NOT NULL COMMENT '供应商名称',
    supplier_type_code VARCHAR(30)     NOT NULL COMMENT '供应商类型：hotel/scenic/flight/train/bus/transfer',
    supplier_type_name VARCHAR(30)     NOT NULL COMMENT '供应商类型中文名',
    area_id            BIGINT UNSIGNED NULL COMMENT '所属地区ID',
    area_name          VARCHAR(100)    NULL COMMENT '所属地区名称',
    province_name      VARCHAR(100)    NULL COMMENT '所属省份名称',
    PRIMARY KEY (supplier_id),
    KEY idx_dim_supplier_type (supplier_type_code)
) ENGINE = InnoDB
  DEFAULT CHARSET = utf8mb4 COMMENT = '供应商维度表';


-- =====================================================================
-- 6. dim_user  用户维（users + user_profiles + member_accounts 打宽）
-- =====================================================================
CREATE TABLE IF NOT EXISTS dim_user
(
    user_id              BIGINT UNSIGNED NOT NULL COMMENT '用户ID',
    nickname             VARCHAR(100)    NOT NULL COMMENT '用户昵称',
    gender_code          VARCHAR(20)     NOT NULL COMMENT '性别编码：male/female/unknown',
    gender_name          VARCHAR(10)     NOT NULL COMMENT '性别中文名',
    age                  TINYINT UNSIGNED NULL COMMENT '年龄，由出生日期计算',
    age_band             VARCHAR(20)     NULL COMMENT '年龄段，如 18-25、26-35',
    register_area_id     BIGINT UNSIGNED NULL COMMENT '注册地区ID',
    register_area_name   VARCHAR(100)    NULL COMMENT '注册地区名称',
    register_province_name VARCHAR(100)  NULL COMMENT '注册省份名称',
    member_level_code    VARCHAR(30)     NULL COMMENT '会员等级编码：normal/silver/gold',
    member_level_name    VARCHAR(30)     NULL COMMENT '会员等级中文名',
    points_balance       INT             NULL COMMENT '当前积分余额',
    growth_value         INT             NULL COMMENT '成长值',
    user_status_code     VARCHAR(20)     NOT NULL COMMENT '用户状态：normal/vip/inactive',
    register_date        DATE            NULL COMMENT '注册日期',
    PRIMARY KEY (user_id),
    KEY idx_dim_user_level (member_level_code),
    KEY idx_dim_user_province (register_province_name)
) ENGINE = InnoDB
  DEFAULT CHARSET = utf8mb4 COMMENT = '用户维度表（含性别/年龄/等级/注册地）';


-- =====================================================================
-- 7. dim_product  商品维（归集粒度）
--    重要：一行 = 一个"商品品类"，不含具体班次与日期
--    归集键：product_sk = product_type_code:group_key
--    禁止用于回答"某一航班/某一天/某一趟车"的问题
-- =====================================================================
CREATE TABLE IF NOT EXISTS dim_product
(
    product_sk              VARCHAR(64)     NOT NULL COMMENT '商品代理键，格式 type:归集键',
    product_type_code       VARCHAR(30)     NOT NULL COMMENT '商品类型：hotel_room/scenic_ticket/flight_cabin/train_seat/bus_seat/transfer_service',
    product_type_name       VARCHAR(30)     NOT NULL COMMENT '商品类型中文名',
    product_name            VARCHAR(200)    NOT NULL COMMENT '商品名称（归集后）',
    supplier_id             BIGINT UNSIGNED NULL COMMENT '供应商ID',
    supplier_name           VARCHAR(200)    NULL COMMENT '供应商名称',
    area_id                 BIGINT UNSIGNED NULL COMMENT '目的地地区ID（交通类为到达城市）',
    area_name               VARCHAR(100)    NULL COMMENT '目的地地区名称',
    province_name           VARCHAR(100)    NULL COMMENT '目的地省份名称',
    -- 酒店专属
    hotel_type_code         VARCHAR(30)     NULL COMMENT '酒店类型：luxury/business/resort/boutique',
    star_rating_code        VARCHAR(10)     NULL COMMENT '酒店星级：3/4/5',
    room_type_category_code VARCHAR(30)     NULL COMMENT '房型分类：double/twin/suite/family',
    -- 景点专属
    scenic_type_code        VARCHAR(30)     NULL COMMENT '景点类型',
    rating_code             VARCHAR(10)     NULL COMMENT '景区等级：5A/4A/3A',
    ticket_category_code    VARCHAR(30)     NULL COMMENT '票种分类：adult/student/family/night',
    -- 交通专属
    airline_code            VARCHAR(10)     NULL COMMENT '航司代码，如 MU、CA',
    departure_area_id       BIGINT UNSIGNED NULL COMMENT '出发地区ID',
    departure_area_name     VARCHAR(100)    NULL COMMENT '出发地区名称',
    arrival_area_id         BIGINT UNSIGNED NULL COMMENT '到达地区ID',
    arrival_area_name       VARCHAR(100)    NULL COMMENT '到达地区名称',
    cabin_class_code        VARCHAR(30)     NULL COMMENT '舱位等级：economy/business',
    seat_class_code         VARCHAR(30)     NULL COMMENT '席位等级：second_class/first_class/business/coach',
    -- 接送专属
    transfer_service_type_code VARCHAR(30)  NULL COMMENT '接送服务类型：airport_pickup/airport_dropoff/charter_daily/station_transfer',
    vehicle_type_code       VARCHAR(30)     NULL COMMENT '车型：economy/comfort/business/van',
    PRIMARY KEY (product_sk),
    KEY idx_dim_product_type (product_type_code),
    KEY idx_dim_product_area (area_id),
    KEY idx_dim_product_supplier (supplier_id)
) ENGINE = InnoDB
  DEFAULT CHARSET = utf8mb4 COMMENT = '商品维度表（归集粒度：航线+舱位/酒店+房型/景区+票种）';


-- =====================================================================
-- 8. fact_order_item  订单明细事实表
--    粒度：一行 = 一条订单明细
--    金额唯一事实源：order_items
--    积分抵扣为订单级真实值，1:N 时需按 sale_amount 占比分摊
-- =====================================================================
CREATE TABLE IF NOT EXISTS fact_order_item
(
    order_item_id   BIGINT UNSIGNED NOT NULL COMMENT '订单明细ID（主键）',
    order_id        BIGINT UNSIGNED NOT NULL COMMENT '订单ID',
    order_no        VARCHAR(50)     NOT NULL COMMENT '订单号',

    -- 维度外键
    date_id         INT             NOT NULL COMMENT '下单日期ID',
    travel_date_id  INT             NULL COMMENT '出行日期ID（可空，JOIN 必须用 LEFT JOIN）',
    user_id         BIGINT UNSIGNED NOT NULL COMMENT '用户ID',
    product_sk      VARCHAR(64)     NOT NULL COMMENT '商品代理键（归集粒度）',
    product_type_code VARCHAR(30)   NOT NULL COMMENT '商品类型（冗余，便于直接分组）',
    product_instance_id BIGINT UNSIGNED NOT NULL COMMENT '原始商品实例ID，仅供排查，禁止用于分析',
    product_name    VARCHAR(200)    NOT NULL COMMENT '商品名称（冗余，免 join 展示）',
    supplier_id     BIGINT UNSIGNED NULL COMMENT '供应商ID',
    area_id         BIGINT UNSIGNED NULL COMMENT '目的地地区ID（交通类为到达城市）',
    channel_code    VARCHAR(20)     NOT NULL COMMENT '渠道编码',
    currency_code   VARCHAR(10)     NOT NULL COMMENT '币种编码',
    order_type_code VARCHAR(30)     NOT NULL COMMENT '订单类型：hotel_room/scenic_ticket/flight_cabin/train_seat/bus_seat/transfer_service',

    -- 金额度量
    sale_amount             DECIMAL(12, 2) NOT NULL DEFAULT 0.00 COMMENT '销售金额（原价，明细自带）',
    coupon_discount_amount  DECIMAL(12, 2) NOT NULL DEFAULT 0.00 COMMENT '券优惠金额（明细级真实值）',
    marketing_discount_amount DECIMAL(12, 2) NOT NULL DEFAULT 0.00 COMMENT '促销优惠金额（明细级真实值）',
    point_discount_amount   DECIMAL(12, 2) NOT NULL DEFAULT 0.00 COMMENT '积分抵扣金额（订单级真实值，1:N 时分摊）',
    discount_amount         DECIMAL(12, 2) NOT NULL DEFAULT 0.00 COMMENT '优惠总额 = 券+促销+积分',
    payable_amount          DECIMAL(12, 2) NULL COMMENT '应付金额（按 sale_amount 占比分摊）',
    pay_amount              DECIMAL(12, 2) NULL COMMENT '实付金额（按 sale_amount 占比分摊）',
    refunded_amount         DECIMAL(12, 2) NOT NULL DEFAULT 0.00 COMMENT '退款金额（明细自带）',
    settlement_amount       DECIMAL(12, 2) NULL COMMENT '结算金额（明细自带）',

    -- 计数
    item_count      INT             NOT NULL DEFAULT 1 COMMENT '明细计数，恒为 1，便于 COUNT/SUM 统一',

    -- 状态与标记
    order_status_code VARCHAR(20)   NOT NULL COMMENT '订单状态：pending_payment/cancelled/paid/in_progress/finished',
    item_status_code  VARCHAR(20)   NOT NULL COMMENT '明细状态：pending_payment/cancelled/paid/ticketed/refunded/completed',
    is_paid         TINYINT(1)      NOT NULL DEFAULT 0 COMMENT '是否已支付过：1是 0否（含后续退款单）',
    is_pending      TINYINT(1)      NOT NULL DEFAULT 0 COMMENT '是否待支付：1是 0否',
    is_cancelled    TINYINT(1)      NOT NULL DEFAULT 0 COMMENT '是否已取消：1是 0否',
    is_refunded     TINYINT(1)      NOT NULL DEFAULT 0 COMMENT '是否发生退款：1是 0否',

    -- 时间戳（退化）
    order_created_at DATETIME       NOT NULL COMMENT '下单时间',
    paid_at          DATETIME       NULL COMMENT '支付时间',
    refunded_at      DATETIME       NULL COMMENT '退款时间',
    completed_at     DATETIME       NULL COMMENT '完成时间',
    travel_time      DATETIME       NULL COMMENT '出行时间',

    -- ETL 审计
    etl_loaded_at    DATETIME       NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT 'ETL 装载时间',

    PRIMARY KEY (order_item_id),
    KEY idx_fact_date (date_id),
    KEY idx_fact_travel_date (travel_date_id),
    KEY idx_fact_product_sk (product_sk),
    KEY idx_fact_product_type (product_type_code),
    KEY idx_fact_user (user_id),
    KEY idx_fact_order (order_id),
    KEY idx_fact_area (area_id),
    KEY idx_fact_supplier (supplier_id)
) ENGINE = InnoDB
  DEFAULT CHARSET = utf8mb4 COMMENT = '订单明细事实表（核心事实表）';


-- =====================================================================
-- 9. 生成 dim_date 数据（2024-01-01 ~ 2027-12-31，共 1461 天）
--    说明：覆盖范围刻意大于"730天历史 + 90天未来"，避免 JOIN 时缺日期
-- =====================================================================
INSERT INTO dim_date (date_id, full_date, year, quarter, month, day,
                      month_name, week_of_year, weekday_name, is_weekend, is_holiday)
WITH RECURSIVE d AS (SELECT DATE('2024-01-01') AS dt
                     UNION ALL
                     SELECT DATE_ADD(dt, INTERVAL 1 DAY)
                     FROM d
                     WHERE dt < DATE('2027-12-31'))
SELECT CAST(DATE_FORMAT(dt, '%Y%m%d') AS UNSIGNED)      AS date_id,
       dt                                                AS full_date,
       YEAR(dt)                                          AS year,
       CONCAT('Q', QUARTER(dt))                          AS quarter,
       MONTH(dt)                                         AS month,
       DAY(dt)                                           AS day,
       DATE_FORMAT(dt, '%Y-%m')                          AS month_name,
       WEEK(dt, 3)                                       AS week_of_year,
       ELT(WEEKDAY(dt) + 1, '星期一', '星期二', '星期三', '星期四', '星期五', '星期六', '星期日') AS weekday_name,
       IF(WEEKDAY(dt) >= 5, 1, 0)                        AS is_weekend,
       0                                                 AS is_holiday
FROM d;


-- =====================================================================
-- 10. 建表后自检
-- =====================================================================
-- SELECT 'dim_date' AS t, COUNT(*) AS c FROM dim_date
-- UNION ALL SELECT 'dim_area', COUNT(*) FROM dim_area
-- UNION ALL SELECT 'dim_channel', COUNT(*) FROM dim_channel
-- UNION ALL SELECT 'dim_currency', COUNT(*) FROM dim_currency
-- UNION ALL SELECT 'dim_supplier', COUNT(*) FROM dim_supplier
-- UNION ALL SELECT 'dim_user', COUNT(*) FROM dim_user
-- UNION ALL SELECT 'dim_product', COUNT(*) FROM dim_product
-- UNION ALL SELECT 'fact_order_item', COUNT(*) FROM fact_order_item;

-- =====================================================================
-- 待补充：节假日日历
-- is_holiday 目前全部为 0。若后续需要"节假日 vs 非节假日"分析，
-- 执行 UPDATE 按法定节假日填充，例如：
-- UPDATE dim_date SET is_holiday = 1, holiday_name = '国庆节'
--  WHERE full_date BETWEEN '2026-10-01' AND '2026-10-07';
-- =====================================================================
