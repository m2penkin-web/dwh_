-- Единая воронка FBS с разрезом по маркетплейсу (решение 1, docs/voronka-zakazov-edw-razbor-i-plan.md,
-- раздел 8) - вместо трёх отдельных версий DWH (Kaspi/WB/Ozon, рассинхронизированных
-- между собой). Зеркало core.VF_EcommerceOrderFunnelEvents на core.F_FbsOrders/Items;
-- статусная история общая (core.F_OnlineOrderStatusHistory - тот же raw-источник для
-- всех online-заказов, включая ставшие FBS). Маркетплейс = o.saletype ('Kaspi'/'WB'/'Ozon'),
-- уже проставлен в core.SP_F_FbsOrders.

CREATE OR ALTER VIEW core.VF_FbsOrderFunnelEvents
AS

WITH base AS (
    SELECT
        o.zakaz_id,
        o.order_datetime,
        o.order_date,
        o.channel_id,
        o.customer_id,
        o.fullfillment_id,
        o.node_id,
        o.saletype AS marketplace,
        i.zakaz1_id,
        i.[count]      AS item_count,
        i.count_zak    AS item_count_zak,
        i.order_qty    AS item_order_qty,
        i.price        AS item_price,
        o.currency_id,
        CASE WHEN o.currency_id = 1 THEN 1. ELSE ISNULL(r.currency_rate_bank, 1) END AS currency_rate_bank,
        CASE o.currency_id
            WHEN 1 THEN 'BY' WHEN 2 THEN 'RU' WHEN 3 THEN 'US'
            WHEN 6 THEN 'EU' WHEN 7 THEN 'KZ' WHEN 8 THEN 'UZ'
            ELSE NULL
        END AS country
    FROM core.F_FbsOrders o
    INNER JOIN core.F_FbsOrderItems i ON i.zakaz_id = o.zakaz_id
    OUTER APPLY (
        SELECT TOP 1 er.currency_rate_bank
        FROM core.R_ExchangeRates er
        WHERE er.currency_id = o.currency_id AND er.[date] <= o.order_date
        ORDER BY er.[date] DESC
    ) r
    WHERE o.saletype IN ('Kaspi', 'WB', 'Ozon')
),
resv AS (
    SELECT zakaz_id, MIN(event_datetime) AS event_datetime
    FROM core.F_OnlineOrderStatusHistory WHERE [status] = 2 GROUP BY zakaz_id
),
inwork AS (
    SELECT zakaz_id, MIN(event_datetime) AS event_datetime
    FROM core.F_OnlineOrderStatusHistory WHERE [status] = 3 GROUP BY zakaz_id
),
assembled AS (
    SELECT zakaz_id, MIN(event_datetime) AS event_datetime
    FROM core.F_OnlineOrderStatusHistory WHERE [status] IN (4, 5) GROUP BY zakaz_id
),
delivery AS (
    SELECT zakaz_id, MIN(event_datetime) AS event_datetime
    FROM core.F_OnlineOrderStatusHistory WHERE [status] = 6 GROUP BY zakaz_id
),
inshop AS (
    SELECT zakaz_id, MIN(event_datetime) AS event_datetime
    FROM core.F_OnlineOrderStatusHistory WHERE [status] = 7 GROUP BY zakaz_id
),
cancelled AS (
    SELECT zakaz_id, MIN(event_datetime) AS event_datetime
    FROM core.F_OnlineOrderStatusHistory WHERE [status] IN (-1, -2) GROUP BY zakaz_id
),
has_assembled_flag AS (
    SELECT DISTINCT zakaz_id FROM core.F_OnlineOrderStatusHistory WHERE [status] IN (4, 5)
)

SELECT
    b.order_datetime, b.order_date, b.order_datetime AS event_datetime, b.order_date AS event_date,
    b.zakaz_id, b.zakaz1_id, b.country, b.marketplace,
    b.item_count AS quantity,
    b.item_price * b.item_count AS amount,
    b.item_price * b.item_count * b.currency_rate_bank AS amount_byn,
    CAST(1 AS smallint) AS lvl
FROM base b
WHERE b.item_count <> 0

UNION ALL
SELECT
    b.order_datetime, b.order_date, e.event_datetime, CAST(e.event_datetime AS date),
    b.zakaz_id, b.zakaz1_id, b.country, b.marketplace,
    q.quantity,
    b.item_price * q.quantity AS amount,
    b.item_price * q.quantity * b.currency_rate_bank AS amount_byn,
    CAST(2 AS smallint) AS lvl
FROM base b
INNER JOIN resv e ON e.zakaz_id = b.zakaz_id
CROSS APPLY (SELECT ISNULL(
    CASE WHEN b.item_count_zak = 0 AND EXISTS (SELECT 1 FROM has_assembled_flag f WHERE f.zakaz_id = b.zakaz_id)
         THEN b.item_order_qty ELSE b.item_count_zak END,
    b.item_count) AS quantity) q

UNION ALL
SELECT
    b.order_datetime, b.order_date, e.event_datetime, CAST(e.event_datetime AS date),
    b.zakaz_id, b.zakaz1_id, b.country, b.marketplace,
    q.quantity,
    b.item_price * q.quantity AS amount,
    b.item_price * q.quantity * b.currency_rate_bank AS amount_byn,
    CAST(3 AS smallint) AS lvl
FROM base b
INNER JOIN inwork e ON e.zakaz_id = b.zakaz_id
CROSS APPLY (SELECT ISNULL(
    CASE WHEN b.item_count_zak = 0 AND EXISTS (SELECT 1 FROM has_assembled_flag f WHERE f.zakaz_id = b.zakaz_id)
         THEN b.item_order_qty ELSE b.item_count_zak END,
    b.item_count) AS quantity) q

UNION ALL
SELECT
    b.order_datetime, b.order_date, e.event_datetime, CAST(e.event_datetime AS date),
    b.zakaz_id, b.zakaz1_id, b.country, b.marketplace,
    q.quantity,
    b.item_price * q.quantity AS amount,
    b.item_price * q.quantity * b.currency_rate_bank AS amount_byn,
    CAST(4 AS smallint) AS lvl
FROM base b
INNER JOIN assembled e ON e.zakaz_id = b.zakaz_id
CROSS APPLY (SELECT COALESCE(
    b.item_order_qty,
    CASE WHEN b.item_count_zak = 0 AND EXISTS (SELECT 1 FROM has_assembled_flag f WHERE f.zakaz_id = b.zakaz_id)
         THEN b.item_order_qty ELSE b.item_count_zak END,
    b.item_count) AS quantity) q

UNION ALL
SELECT
    b.order_datetime, b.order_date, e.event_datetime, CAST(e.event_datetime AS date),
    b.zakaz_id, b.zakaz1_id, b.country, b.marketplace,
    q.quantity,
    b.item_price * q.quantity AS amount,
    b.item_price * q.quantity * b.currency_rate_bank AS amount_byn,
    CAST(6 AS smallint) AS lvl
FROM base b
INNER JOIN delivery e ON e.zakaz_id = b.zakaz_id
CROSS APPLY (SELECT COALESCE(
    b.item_order_qty,
    CASE WHEN b.item_count_zak = 0 AND EXISTS (SELECT 1 FROM has_assembled_flag f WHERE f.zakaz_id = b.zakaz_id)
         THEN b.item_order_qty ELSE b.item_count_zak END,
    b.item_count) AS quantity) q

UNION ALL
SELECT
    b.order_datetime, b.order_date, e.event_datetime, CAST(e.event_datetime AS date),
    b.zakaz_id, b.zakaz1_id, b.country, b.marketplace,
    q.quantity,
    b.item_price * q.quantity AS amount,
    b.item_price * q.quantity * b.currency_rate_bank AS amount_byn,
    CAST(7 AS smallint) AS lvl
FROM base b
INNER JOIN inshop e ON e.zakaz_id = b.zakaz_id
CROSS APPLY (SELECT COALESCE(
    b.item_order_qty,
    CASE WHEN b.item_count_zak = 0 AND EXISTS (SELECT 1 FROM has_assembled_flag f WHERE f.zakaz_id = b.zakaz_id)
         THEN b.item_order_qty ELSE b.item_count_zak END,
    b.item_count) AS quantity) q

UNION ALL
SELECT
    b.order_datetime, b.order_date, e.event_datetime, CAST(e.event_datetime AS date),
    b.zakaz_id, b.zakaz1_id, b.country, b.marketplace,
    q.quantity,
    b.item_price * q.quantity AS amount,
    b.item_price * q.quantity * b.currency_rate_bank AS amount_byn,
    CAST(99 AS smallint) AS lvl
FROM base b
INNER JOIN cancelled e ON e.zakaz_id = b.zakaz_id
CROSS APPLY (SELECT
    CASE WHEN EXISTS (
            SELECT 1 FROM core.D_FullFillment ff
            WHERE ff.fullfillment_id = b.fullfillment_id AND ff.fullfillment_type = N'Самовывоз'
         ) AND b.order_date <= '2025-06-09'
    THEN b.item_count
    ELSE COALESCE(
        b.item_order_qty,
        CASE WHEN b.item_count_zak = 0 AND EXISTS (SELECT 1 FROM has_assembled_flag f WHERE f.zakaz_id = b.zakaz_id)
             THEN b.item_order_qty ELSE b.item_count_zak END,
        b.item_count)
    END AS quantity) q
GO
