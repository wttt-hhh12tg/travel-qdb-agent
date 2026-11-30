-- =====================================================================
-- 旅游问数系统 · ETL 脚本（travel → travel_dw）
-- 依据：travel-dw-建模方案-v3.md
-- 执行：mysql -h127.0.0.1 -P3306 -uroot -p --default-character-set=utf8mb4 < etl_travel.sql
-- 说明：全量刷新。每个段落开头 TRUNCATE 目标表，可重复执行
-- 顺序：维表优先（dim_area → channel → currency → supplier → user → product）→ 事实表 → 对账
-- =====================================================================

SET NAMES utf8mb4;
SET SESSION sql_mode = 'STRICT_TRANS_TABLES,NO_ENGINE_SUBSTITUTION';
SET SESSION group_concat_max_len = 1000000;

USE travel_dw;


-- =====================================================================
-- 1. dim_area  地区维
--    省/市/区县三级，展开 province_name 与 city_name 便于单表分析
-- =====================================================================
TRUNCATE TABLE dim_area;

INSERT INTO dim_area (area_id, area_code, area_name, area_level,
                      parent_area_id, parent_area_name, province_name, city_name)
SELECT a.id,
       a.area_code,
       -- 直辖市(京/津/沪/渝)的 level=2 "市辖区"是占位节点，上卷显示为直辖市名
       CASE WHEN a.`level` = 2 AND a.area_name = '市辖区' THEN p.area_name
            ELSE a.area_name END AS area_name,
       a.`level`,
       a.parent_id,
       p.area_name,
       CASE a.`level`
           WHEN 1 THEN a.area_name
           WHEN 2 THEN p.area_name
           WHEN 3 THEN pp.area_name
           END AS province_name,
       -- city_name：直辖市的"市辖区"上卷后城市名与直辖市名一致
       CASE
           WHEN a.`level` = 2 AND a.area_name = '市辖区' THEN p.area_name
           WHEN a.`level` = 1 THEN NULL
           WHEN a.`level` = 2 THEN a.area_name
           WHEN a.`level` = 3 THEN p.area_name
           END AS city_name
FROM travel.areas a
         LEFT JOIN travel.areas p ON p.id = a.parent_id
         LEFT JOIN travel.areas pp ON pp.id = p.parent_id;


-- =====================================================================
-- 2. dim_channel  渠道维
-- =====================================================================
TRUNCATE TABLE dim_channel;

INSERT INTO dim_channel (channel_code, channel_name)
SELECT channel_code, channel_name
FROM travel.channels;


-- =====================================================================
-- 3. dim_currency  币种维
-- =====================================================================
TRUNCATE TABLE dim_currency;

INSERT INTO dim_currency (currency_code, currency_name, symbol, precision_scale)
SELECT currency_code, currency_name, symbol, precision_scale
FROM travel.currencies;


-- =====================================================================
-- 4. dim_supplier  供应商维
-- =====================================================================
TRUNCATE TABLE dim_supplier;

INSERT INTO dim_supplier (supplier_id, supplier_code, supplier_name, supplier_type_code,
                          supplier_type_name, area_id, area_name, province_name)
SELECT s.id,
       s.supplier_code,
       s.supplier_name,
       s.supplier_type_code,
       CASE s.supplier_type_code
           WHEN 'hotel' THEN '酒店'
           WHEN 'scenic' THEN '景点'
           WHEN 'flight' THEN '机票'
           WHEN 'train' THEN '火车票'
           WHEN 'bus' THEN '汽车票'
           WHEN 'transfer' THEN '接送'
           ELSE s.supplier_type_code
           END AS supplier_type_name,
       s.area_id,
       a.area_name,
       CASE a.`level`
           WHEN 1 THEN a.area_name
           WHEN 2 THEN pa.area_name
           WHEN 3 THEN ppa.area_name
           END AS province_name
FROM travel.suppliers s
         LEFT JOIN travel.areas a ON a.id = s.area_id
         LEFT JOIN travel.areas pa ON pa.id = a.parent_id
         LEFT JOIN travel.areas ppa ON ppa.id = pa.parent_id;


-- =====================================================================
-- 5. dim_user  用户维（users + member_accounts 打宽）
--    注：user_profiles.residence_city_name 是自由文本，不可靠，不采用
-- =====================================================================
TRUNCATE TABLE dim_user;

INSERT INTO dim_user (user_id, nickname, gender_code, gender_name, age, age_band,
                      register_area_id, register_area_name, register_province_name,
                      member_level_code, member_level_name, points_balance, growth_value,
                      user_status_code, register_date)
SELECT u.id,
       u.nickname,
       u.gender_code,
       CASE u.gender_code
           WHEN 'male' THEN '男'
           WHEN 'female' THEN '女'
           ELSE '未知'
           END AS gender_name,
       u.age,
       CASE
           WHEN u.age IS NULL THEN NULL
           WHEN u.age < 18 THEN '18岁以下'
           WHEN u.age <= 25 THEN '18-25'
           WHEN u.age <= 35 THEN '26-35'
           WHEN u.age <= 45 THEN '36-45'
           WHEN u.age <= 55 THEN '46-55'
           ELSE '55岁以上'
           END AS age_band,
       u.register_area_id,
       a.area_name,
       CASE a.`level`
           WHEN 1 THEN a.area_name
           WHEN 2 THEN pa.area_name
           WHEN 3 THEN ppa.area_name
           END AS register_province_name,
       ma.member_level_code,
       CASE ma.member_level_code
           WHEN 'normal' THEN '普通会员'
           WHEN 'silver' THEN '银卡会员'
           WHEN 'gold' THEN '金卡会员'
           ELSE ma.member_level_code
           END AS member_level_name,
       ma.points_balance,
       ma.growth_value,
       u.status_code,
       DATE(u.created_at)
FROM (SELECT id, nickname, gender_code, register_area_id, status_code, created_at,
             TIMESTAMPDIFF(YEAR, birth_date, CURDATE()) AS age
      FROM travel.users) u
         LEFT JOIN travel.member_accounts ma ON ma.user_id = u.id
         LEFT JOIN travel.areas a ON a.id = u.register_area_id
         LEFT JOIN travel.areas pa ON pa.id = a.parent_id
         LEFT JOIN travel.areas ppa ON ppa.id = pa.parent_id;


-- =====================================================================
-- 6. dim_product  商品维（归集粒度：product_sk = 类型:归集键）
--    六类商品 UNION ALL 统一，差异属性放宽为可空列
--    hotel_room       → 酒店编码 + 房型编码
--    scenic_ticket    → 景区编码 + 票种编码
--    flight_cabin     → 航线编码 + 舱位（需去重，源表是航班实例级）
--    train_seat       → 车次号 + 席别（需去重）
--    bus_seat         → 线路编码 + 席别（需去重）
--    transfer_service → 服务编码
-- =====================================================================
TRUNCATE TABLE dim_product;

INSERT INTO dim_product (product_sk, product_type_code, product_type_name, product_name,
                         supplier_id, supplier_name,
                         area_id, area_name, province_name,
                         hotel_type_code, star_rating_code, room_type_category_code,
                         scenic_type_code, rating_code, ticket_category_code,
                         airline_code,
                         departure_area_id, departure_area_name,
                         arrival_area_id, arrival_area_name,
                         cabin_class_code, seat_class_code,
                         transfer_service_type_code, vehicle_type_code)
SELECT u.product_sk,
       u.product_type_code,
       u.product_type_name,
       u.product_name,
       u.supplier_id,
       s.supplier_name,
       u.area_id,
       a.area_name,
       CASE a.`level`
           WHEN 1 THEN a.area_name
           WHEN 2 THEN pa.area_name
           WHEN 3 THEN ppa.area_name
           END AS province_name,
       u.hotel_type_code,
       u.star_rating_code,
       u.room_type_category_code,
       u.scenic_type_code,
       u.rating_code,
       u.ticket_category_code,
       u.airline_code,
       u.departure_area_id,
       da.area_name,
       u.arrival_area_id,
       aa.area_name,
       u.cabin_class_code,
       u.seat_class_code,
       u.transfer_service_type_code,
       u.vehicle_type_code
FROM (
         -- ---------- 酒店房型 ----------
         SELECT CONCAT('hotel_room:', h.hotel_code, ':', hrt.room_type_code) AS product_sk,
                'hotel_room'                                                 AS product_type_code,
                '酒店房型'                                                     AS product_type_name,
                CONCAT(h.hotel_name, ' - ', hrt.room_type_name)               AS product_name,
                h.supplier_id,
                h.area_id,
                NULL                                                         AS departure_area_id,
                NULL                                                         AS arrival_area_id,
                h.hotel_type_code,
                h.star_rating_code,
                hrt.room_type_category_code,
                NULL                                                         AS scenic_type_code,
                NULL                                                         AS rating_code,
                NULL                                                         AS ticket_category_code,
                NULL                                                         AS airline_code,
                NULL                                                         AS cabin_class_code,
                NULL                                                         AS seat_class_code,
                NULL                                                         AS transfer_service_type_code,
                NULL                                                         AS vehicle_type_code
         FROM travel.hotel_room_types hrt
                  JOIN travel.hotels h ON h.id = hrt.hotel_id

         UNION ALL

         -- ---------- 景点门票 ----------
         SELECT CONCAT('scenic_ticket:', ss.scenic_code, ':', stt.ticket_type_code),
                'scenic_ticket',
                '景点门票',
                CONCAT(ss.scenic_name, ' - ', stt.ticket_type_name),
                ss.supplier_id,
                ss.area_id,
                NULL,
                NULL,
                NULL,
                NULL,
                NULL,
                ss.scenic_type_code,
                ss.rating_code,
                stt.ticket_category_code,
                NULL,
                NULL,
                NULL,
                NULL,
                NULL
         FROM travel.scenic_ticket_types stt
                  JOIN travel.scenic_spots ss ON ss.id = stt.scenic_spot_id

         UNION ALL

         -- ---------- 机票（航班实例 × 舱位，去重到 航线+舱位） ----------
         SELECT DISTINCT CONCAT('flight_cabin:', fr.route_code, ':', fci.cabin_class_code),
                         'flight_cabin',
                         '机票',
                         CONCAT(da.area_name, '→', aa.area_name, ' ',
                                CASE fci.cabin_class_code
                                    WHEN 'economy' THEN '经济舱'
                                    WHEN 'business' THEN '商务舱'
                                    ELSE fci.cabin_class_code END),
                         fr.supplier_id,
                         fr.arrival_area_id,
                         fr.departure_area_id,
                         fr.arrival_area_id,
                         NULL,
                         NULL,
                         NULL,
                         NULL,
                         NULL,
                         NULL,
                         fr.airline_code,
                         fci.cabin_class_code,
                         NULL,
                         NULL,
                         NULL
         FROM travel.flight_cabin_inventory fci
                  JOIN travel.flight_departures fd ON fd.id = fci.flight_departure_id
                  JOIN travel.flight_routes fr ON fr.id = fd.flight_route_id
                  LEFT JOIN travel.areas da ON da.id = fr.departure_area_id
                  LEFT JOIN travel.areas aa ON aa.id = fr.arrival_area_id

         UNION ALL

         -- ---------- 火车票（车次实例 × 席位，去重到 车次+席别） ----------
         SELECT DISTINCT CONCAT('train_seat:', tr.train_no, ':', tsi.seat_class_code),
                         'train_seat',
                         '火车票',
                         CONCAT(tr.train_no, ' ', da.area_name, '→', aa.area_name, ' ',
                                CASE tsi.seat_class_code
                                    WHEN 'second_class' THEN '二等座'
                                    WHEN 'first_class' THEN '一等座'
                                    WHEN 'business' THEN '商务座'
                                    ELSE tsi.seat_class_code END),
                         tr.supplier_id,
                         tr.arrival_area_id,
                         tr.departure_area_id,
                         tr.arrival_area_id,
                         NULL,
                         NULL,
                         NULL,
                         NULL,
                         NULL,
                         NULL,
                         NULL,
                         NULL,
                         tsi.seat_class_code,
                         NULL,
                         NULL
         FROM travel.train_seat_inventory tsi
                  JOIN travel.train_departures td ON td.id = tsi.train_departure_id
                  JOIN travel.train_routes tr ON tr.id = td.train_route_id
                  LEFT JOIN travel.areas da ON da.id = tr.departure_area_id
                  LEFT JOIN travel.areas aa ON aa.id = tr.arrival_area_id

         UNION ALL

         -- ---------- 汽车票（班次实例 × 席位，去重到 线路+席别） ----------
         SELECT DISTINCT CONCAT('bus_seat:', br.route_code, ':', bsi.seat_class_code),
                         'bus_seat',
                         '汽车票',
                         CONCAT(br.route_name, ' ',
                                CASE bsi.seat_class_code
                                    WHEN 'coach' THEN '大巴'
                                    ELSE bsi.seat_class_code END),
                         br.supplier_id,
                         br.arrival_area_id,
                         br.departure_area_id,
                         br.arrival_area_id,
                         NULL,
                         NULL,
                         NULL,
                         NULL,
                         NULL,
                         NULL,
                         NULL,
                         NULL,
                         NULL,
                         bsi.seat_class_code,
                         NULL
         FROM travel.bus_seat_inventory bsi
                  JOIN travel.bus_departures bd ON bd.id = bsi.bus_departure_id
                  JOIN travel.bus_routes br ON br.id = bd.bus_route_id

         UNION ALL

         -- ---------- 接送服务 ----------
         SELECT CONCAT('transfer_service:', ts.service_code),
                'transfer_service',
                '接送服务',
                ts.service_name,
                ts.supplier_id,
                ts.area_id,
                NULL,
                NULL,
                NULL,
                NULL,
                NULL,
                NULL,
                NULL,
                NULL,
                NULL,
                NULL,
                NULL,
                ts.service_type_code,
                ts.vehicle_type_code
         FROM travel.transfer_services ts
     ) u
         LEFT JOIN travel.suppliers s ON s.id = u.supplier_id
         LEFT JOIN travel.areas a ON a.id = u.area_id
         LEFT JOIN travel.areas pa ON pa.id = a.parent_id
         LEFT JOIN travel.areas ppa ON ppa.id = pa.parent_id
         LEFT JOIN travel.areas da ON da.id = u.departure_area_id
         LEFT JOIN travel.areas aa ON aa.id = u.arrival_area_id;


-- =====================================================================
-- 7. fact_order_item  订单明细事实表（核心）
--
--    关键逻辑：
--    (1) product_sk：按 6 种类型分支回溯，交通类需 3 跳（inventory → departure → route）
--    (2) area_id：目的地。交通类取 arrival_area_id，其余取各自表的 area_id
--    (3) 优惠：券与促销取明细级真实值（源表带 order_item_id）
--              积分只有订单级真实值（order_point_usages 无 order_item_id），需按 sale_amount 分摊
--    (4) 分摊：金额 × 本行销售额 / 订单销售额合计；同一订单最后一行做差额补齐，保证 SUM 闭合
--             当前数据 1 单 1 明细，分摊为恒等变换
-- =====================================================================
TRUNCATE TABLE fact_order_item;

INSERT INTO fact_order_item (order_item_id, order_id, order_no,
                             date_id, travel_date_id, user_id,
                             product_sk, product_type_code, product_instance_id, product_name,
                             supplier_id, area_id, channel_code, currency_code, order_type_code,
                             sale_amount, coupon_discount_amount, marketing_discount_amount,
                             point_discount_amount, discount_amount,
                             payable_amount, pay_amount, refunded_amount, settlement_amount, item_count,
                             order_status_code, item_status_code,
                             is_paid, is_pending, is_cancelled, is_refunded,
                             order_created_at, paid_at, refunded_at, completed_at, travel_time,
                             etl_loaded_at)
SELECT b.order_item_id,
       b.order_id,
       b.order_no,
       b.date_id,
       b.travel_date_id,
       b.user_id,
       b.product_sk,
       b.product_type_code,
       b.product_instance_id,
       b.product_name,
       b.supplier_id,
       b.area_id,
       b.channel_code,
       b.currency_code,
       b.order_type_code,
       b.sale_amount,

       -- 券优惠：真实值优先，缺失则按比例分摊（末条补齐）
       CASE
           WHEN b.coupon_real IS NOT NULL THEN b.coupon_real
           WHEN b.rn = 1
               THEN b.order_coupon_total
                   - (SUM(COALESCE(ROUND(b.order_coupon_total * b.ratio, 2), 0))
                          OVER (PARTITION BY b.order_id)
                       - COALESCE(ROUND(b.order_coupon_total * b.ratio, 2), 0))
           ELSE COALESCE(ROUND(b.order_coupon_total * b.ratio, 2), 0)
           END AS coupon_discount_amount,

       -- 促销优惠：同上
       CASE
           WHEN b.promo_real IS NOT NULL THEN b.promo_real
           WHEN b.rn = 1
               THEN b.order_marketing_total
                   - (SUM(COALESCE(ROUND(b.order_marketing_total * b.ratio, 2), 0))
                          OVER (PARTITION BY b.order_id)
                       - COALESCE(ROUND(b.order_marketing_total * b.ratio, 2), 0))
           ELSE COALESCE(ROUND(b.order_marketing_total * b.ratio, 2), 0)
           END AS marketing_discount_amount,

       -- 积分抵扣：订单级真实值，必分摊（末条补齐）
       CASE
           WHEN b.rn = 1
               THEN b.order_point_total
                   - (SUM(COALESCE(ROUND(b.order_point_total * b.ratio, 2), 0))
                          OVER (PARTITION BY b.order_id)
                       - COALESCE(ROUND(b.order_point_total * b.ratio, 2), 0))
           ELSE COALESCE(ROUND(b.order_point_total * b.ratio, 2), 0)
           END AS point_discount_amount,

       -- 优惠总额
       (CASE
            WHEN b.coupon_real IS NOT NULL THEN b.coupon_real
            WHEN b.rn = 1
                THEN b.order_coupon_total
                    - (SUM(COALESCE(ROUND(b.order_coupon_total * b.ratio, 2), 0))
                           OVER (PARTITION BY b.order_id)
                        - COALESCE(ROUND(b.order_coupon_total * b.ratio, 2), 0))
            ELSE COALESCE(ROUND(b.order_coupon_total * b.ratio, 2), 0)
           END)
           + (CASE
                  WHEN b.promo_real IS NOT NULL THEN b.promo_real
                  WHEN b.rn = 1
                      THEN b.order_marketing_total
                          - (SUM(COALESCE(ROUND(b.order_marketing_total * b.ratio, 2), 0))
                                 OVER (PARTITION BY b.order_id)
                             - COALESCE(ROUND(b.order_marketing_total * b.ratio, 2), 0))
                  ELSE COALESCE(ROUND(b.order_marketing_total * b.ratio, 2), 0)
              END)
           + (CASE
                  WHEN b.rn = 1
                      THEN b.order_point_total
                          - (SUM(COALESCE(ROUND(b.order_point_total * b.ratio, 2), 0))
                                 OVER (PARTITION BY b.order_id)
                             - COALESCE(ROUND(b.order_point_total * b.ratio, 2), 0))
                  ELSE COALESCE(ROUND(b.order_point_total * b.ratio, 2), 0)
              END) AS discount_amount,

       -- 应付（分摊，末条补齐）
       CASE
           WHEN b.rn = 1
               THEN b.order_payable_total
                   - (SUM(COALESCE(ROUND(b.order_payable_total * b.ratio, 2), 0))
                          OVER (PARTITION BY b.order_id)
                       - COALESCE(ROUND(b.order_payable_total * b.ratio, 2), 0))
           ELSE COALESCE(ROUND(b.order_payable_total * b.ratio, 2), 0)
           END AS payable_amount,

       -- 实付（分摊，末条补齐；未支付订单整体为 NULL）
       CASE
           WHEN b.order_pay_total IS NULL THEN NULL
           WHEN b.rn = 1
               THEN b.order_pay_total
                   - (SUM(COALESCE(ROUND(b.order_pay_total * b.ratio, 2), 0))
                          OVER (PARTITION BY b.order_id)
                       - COALESCE(ROUND(b.order_pay_total * b.ratio, 2), 0))
           ELSE COALESCE(ROUND(b.order_pay_total * b.ratio, 2), 0)
           END AS pay_amount,

       b.refunded_amount,
       b.settlement_amount,
       1 AS item_count,

       b.order_status_code,
       b.item_status_code,
       b.is_paid,
       b.is_pending,
       b.is_cancelled,
       b.is_refunded,

       b.order_created_at,
       b.paid_at,
       b.refunded_at,
       b.completed_at,
       b.travel_time,
       NOW() AS etl_loaded_at
FROM (
         SELECT x.*,
                -- 分摊比例：本行销售额 / 本订单销售额合计
                x.sale_amount / NULLIF(SUM(x.sale_amount) OVER (PARTITION BY x.order_id), 0) AS ratio,
                -- 订单内倒序行号，1 = 最后一条明细（用于差额补齐）
                ROW_NUMBER() OVER (PARTITION BY x.order_id ORDER BY x.order_item_id DESC)  AS rn
         FROM (
                  SELECT oi.id                                                                   AS order_item_id,
                         oi.order_id,
                         o.order_no,
                         CAST(DATE_FORMAT(o.created_at, '%Y%m%d') AS UNSIGNED)                   AS date_id,
                         CASE
                             WHEN oi.travel_time IS NULL THEN NULL
                             ELSE CAST(DATE_FORMAT(oi.travel_time, '%Y%m%d') AS UNSIGNED)
                             END                                                                 AS travel_date_id,
                         o.user_id,
                         -- 商品归集键（6 分支）
                         CASE oi.product_type_code
                             WHEN 'hotel_room'
                                 THEN CONCAT('hotel_room:', h.hotel_code, ':', hrt.room_type_code)
                             WHEN 'scenic_ticket'
                                 THEN CONCAT('scenic_ticket:', ss.scenic_code, ':', stt.ticket_type_code)
                             WHEN 'flight_cabin'
                                 THEN CONCAT('flight_cabin:', fr.route_code, ':', fci.cabin_class_code)
                             WHEN 'train_seat'
                                 THEN CONCAT('train_seat:', tr.train_no, ':', tsi.seat_class_code)
                             WHEN 'bus_seat'
                                 THEN CONCAT('bus_seat:', br.route_code, ':', bsi.seat_class_code)
                             WHEN 'transfer_service'
                                 THEN CONCAT('transfer_service:', ts.service_code)
                             END                                                     AS product_sk,
                         oi.product_type_code,
                         oi.product_id                                           AS product_instance_id,
                         oi.product_name,
                         -- 供应商（6 分支）
                         COALESCE(h.supplier_id, ss.supplier_id, fr.supplier_id,
                                  tr.supplier_id, br.supplier_id, ts.supplier_id) AS supplier_id,
                         -- 目的地（交通类取到达城市）
                         COALESCE(h.area_id, ss.area_id,
                                  fr.arrival_area_id, tr.arrival_area_id,
                                  br.arrival_area_id, ts.area_id)                AS area_id,
                         o.source_channel_code                                   AS channel_code,
                         o.currency_code,
                         o.order_type_code,

                         oi.sale_amount,
                         COALESCE(oi.refunded_amount, 0)                         AS refunded_amount,
                         oi.settlement_amount,

                         o.status_code                                           AS order_status_code,
                         oi.status_code                                          AS item_status_code,
                         IF(o.status_code IN ('paid', 'in_progress', 'finished'), 1, 0) AS is_paid,
                         IF(o.status_code = 'pending_payment', 1, 0)             AS is_pending,
                         IF(o.status_code = 'cancelled', 1, 0)                   AS is_cancelled,
                         IF(COALESCE(oi.refunded_amount, 0) > 0, 1, 0)           AS is_refunded,

                         o.created_at                                            AS order_created_at,
                         o.paid_at,
                         oi.refunded_at,
                         oi.completed_at,
                         oi.travel_time,

                         -- 优惠的真实值（明细级）
                         cu.d                                                    AS coupon_real,
                         pu.d                                                    AS promo_real,
                         -- 订单级总额
                         o.coupon_discount_amount                                AS order_coupon_total,
                         o.marketing_discount_amount                             AS order_marketing_total,
                         COALESCE(ptu.d, o.point_discount_amount, 0)             AS order_point_total,
                         o.payable_amount                                        AS order_payable_total,
                         o.paid_amount                                           AS order_pay_total
                  FROM travel.order_items oi
                           JOIN travel.orders o ON o.id = oi.order_id

                           -- 券优惠：按明细聚合真实值
                           LEFT JOIN (SELECT order_item_id, SUM(discount_amount) AS d
                                      FROM travel.order_coupon_usages
                                      WHERE order_item_id IS NOT NULL
                                      GROUP BY order_item_id) cu ON cu.order_item_id = oi.id

                           -- 促销优惠：按明细聚合真实值
                           LEFT JOIN (SELECT order_item_id, SUM(discount_amount) AS d
                                      FROM travel.order_promotion_details
                                      WHERE order_item_id IS NOT NULL
                                      GROUP BY order_item_id) pu ON pu.order_item_id = oi.id

                           -- 积分抵扣：只有订单级，按订单聚合
                           LEFT JOIN (SELECT order_id, SUM(discount_amount) AS d
                                      FROM travel.order_point_usages
                                      GROUP BY order_id) ptu ON ptu.order_id = oi.order_id

                           -- 六类商品回溯
                           LEFT JOIN travel.hotel_room_types hrt
                                     ON oi.product_type_code = 'hotel_room' AND hrt.id = oi.product_id
                           LEFT JOIN travel.hotels h ON h.id = hrt.hotel_id

                           LEFT JOIN travel.scenic_ticket_types stt
                                     ON oi.product_type_code = 'scenic_ticket' AND stt.id = oi.product_id
                           LEFT JOIN travel.scenic_spots ss ON ss.id = stt.scenic_spot_id

                           LEFT JOIN travel.flight_cabin_inventory fci
                                     ON oi.product_type_code = 'flight_cabin' AND fci.id = oi.product_id
                           LEFT JOIN travel.flight_departures fd ON fd.id = fci.flight_departure_id
                           LEFT JOIN travel.flight_routes fr ON fr.id = fd.flight_route_id

                           LEFT JOIN travel.train_seat_inventory tsi
                                     ON oi.product_type_code = 'train_seat' AND tsi.id = oi.product_id
                           LEFT JOIN travel.train_departures td ON td.id = tsi.train_departure_id
                           LEFT JOIN travel.train_routes tr ON tr.id = td.train_route_id

                           LEFT JOIN travel.bus_seat_inventory bsi
                                     ON oi.product_type_code = 'bus_seat' AND bsi.id = oi.product_id
                           LEFT JOIN travel.bus_departures bd ON bd.id = bsi.bus_departure_id
                           LEFT JOIN travel.bus_routes br ON br.id = bd.bus_route_id

                           LEFT JOIN travel.transfer_services ts
                                     ON oi.product_type_code = 'transfer_service' AND ts.id = oi.product_id
              ) x
     ) b;


-- =====================================================================
-- 8. 对账校验（结果应全部符合预期，否则数据有问题）
-- =====================================================================

SELECT '=== 8.1 表行数 ===' AS check_item;

SELECT 'dim_area' AS tbl, COUNT(*) AS rows_cnt FROM dim_area
UNION ALL SELECT 'dim_channel', COUNT(*) FROM dim_channel
UNION ALL SELECT 'dim_currency', COUNT(*) FROM dim_currency
UNION ALL SELECT 'dim_supplier', COUNT(*) FROM dim_supplier
UNION ALL SELECT 'dim_user', COUNT(*) FROM dim_user
UNION ALL SELECT 'dim_product', COUNT(*) FROM dim_product
UNION ALL SELECT 'fact_order_item', COUNT(*) FROM fact_order_item;

SELECT '=== 8.2 商品类型分布与 product_sk 空值（空值应为 0） ===' AS check_item;

SELECT product_type_code,
       COUNT(*)                        AS rows_cnt,
       COUNT(DISTINCT product_sk)      AS distinct_sk,
       SUM(IF(product_sk IS NULL, 1, 0)) AS null_sk
FROM fact_order_item
GROUP BY product_type_code
ORDER BY rows_cnt DESC;

SELECT '=== 8.3 product_sk 能否全部关联到 dim_product（未匹配应为 0） ===' AS check_item;

SELECT COUNT(*) AS unmatched_product_sk
FROM fact_order_item f
         LEFT JOIN dim_product p ON p.product_sk = f.product_sk
WHERE p.product_sk IS NULL;

SELECT '=== 8.4 日期键能否全部关联到 dim_date（两列未匹配均应为 0） ===' AS check_item;

SELECT SUM(IF(d.date_id IS NULL, 1, 0))        AS unmatched_date_id,
       SUM(IF(f.travel_date_id IS NOT NULL AND td.date_id IS NULL, 1, 0)) AS unmatched_travel_date
FROM fact_order_item f
         LEFT JOIN dim_date d ON d.date_id = f.date_id
         LEFT JOIN dim_date td ON td.date_id = f.travel_date_id;

SELECT '=== 8.5 金额闭合：明细实付合计 应等于 订单实付合计（差额应为 0） ===' AS check_item;

SELECT (SELECT ROUND(SUM(pay_amount), 2) FROM fact_order_item)        AS fact_pay_sum,
       (SELECT ROUND(SUM(paid_amount), 2) FROM travel.orders)         AS src_paid_sum,
       (SELECT ROUND(SUM(payable_amount), 2) FROM fact_order_item)    AS fact_payable_sum,
       (SELECT ROUND(SUM(payable_amount), 2) FROM travel.orders)      AS src_payable_sum;

SELECT '=== 8.6 退款金额一致性（两列应完全相等） ===' AS check_item;

SELECT (SELECT ROUND(SUM(refunded_amount), 2) FROM fact_order_item)     AS fact_refund_sum,
       (SELECT ROUND(SUM(COALESCE(refunded_amount, 0)), 2) FROM travel.order_items) AS src_item_refund_sum,
       (SELECT ROUND(SUM(COALESCE(refunded_amount, 0)), 2) FROM travel.orders)     AS src_order_refund_sum;

SELECT '=== 8.7 优惠金额一致性（fact 合计 应等于 订单表合计） ===' AS check_item;

SELECT (SELECT ROUND(SUM(coupon_discount_amount), 2) FROM fact_order_item)    AS fact_coupon,
       (SELECT ROUND(SUM(coupon_discount_amount), 2) FROM travel.orders)      AS src_coupon,
       (SELECT ROUND(SUM(marketing_discount_amount), 2) FROM fact_order_item) AS fact_marketing,
       (SELECT ROUND(SUM(marketing_discount_amount), 2) FROM travel.orders)   AS src_marketing,
       (SELECT ROUND(SUM(point_discount_amount), 2) FROM fact_order_item)     AS fact_point,
       (SELECT ROUND(SUM(point_discount_amount), 2) FROM travel.orders)       AS src_point;

SELECT '=== 8.8 状态分布与布尔标记（应互斥且覆盖全部） ===' AS check_item;

SELECT order_status_code,
       COUNT(*)                     AS rows_cnt,
       SUM(is_paid)                 AS paid_rows,
       SUM(is_pending)              AS pending_rows,
       SUM(is_cancelled)            AS cancelled_rows,
       SUM(is_refunded)             AS refunded_rows,
       ROUND(SUM(pay_amount), 2)     AS pay_sum
FROM fact_order_item
GROUP BY order_status_code
ORDER BY rows_cnt DESC;

SELECT '=== 8.9 核心指标试算（与 v3 口径对照） ===' AS check_item;

SELECT COUNT(DISTINCT order_id)                                                      AS order_cnt,
       ROUND(SUM(pay_amount), 2)                                                     AS gross_revenue,
       ROUND(SUM(pay_amount) - SUM(refunded_amount), 2)                              AS net_revenue,
       ROUND(SUM(pay_amount) / NULLIF(COUNT(DISTINCT order_id), 0), 2)                AS aov,
       ROUND(SUM(refunded_amount) / NULLIF(SUM(pay_amount), 0) * 100, 2)              AS refund_rate_pct,
       ROUND(COUNT(DISTINCT IF(is_paid = 1, order_id, NULL))
                 / NULLIF(COUNT(DISTINCT order_id), 0) * 100, 2)                     AS pay_conv_rate_pct,
       COUNT(DISTINCT user_id)                                                       AS user_cnt
FROM fact_order_item;
