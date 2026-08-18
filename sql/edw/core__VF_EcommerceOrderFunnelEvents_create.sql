-- Аналог DWH.dbo.[ВоронкаИМ]: 7 блоков UNION ALL, гранулярность - строка заказа (zakaz1_id).
-- Не воспроизводит lvl=90 (продажа берётся отдельно из core.F_OnlineSales/F_FbsSales
-- на уровне процедуры воронки, как и в DWH v_ВоронкаЗаказовИМtabular) и не воспроизводит
-- колонки "следующий шаг" (кол-во 1/сумма 1/lvl 1) из p_ВоронкаЗаказовИМ - в текущей
-- версии DWH-витрины они не используются (мёртвый код).
--
-- Валюта берётся напрямую с заказа (raw.FOX_OnlineOrders.currency_id -> core.F_OnlineOrders,
-- аналог DWH www_zakaz1.VALUTA_ID). D_Customer/D_Channel для этого НЕ подходят: у интернет-
-- магазина customer_id - служебное поле, не привязка к стране, из-за чего join через
-- D_Customer давал один и тот же канал (BY) для всех стран - обнаружено при сверке с DWH.
-- Курс BYN - НЕ из raw.FOX_OnlineOrders.currency_rate_bank (поле ненадёжно: для большинства
-- строк содержит 1 независимо от валюты, обнаружено при сверке сумм с DWH), а из
-- core.R_ExchangeRates: последний известный курс на дату заказа или раньше (как в DWH
-- dim.valuta1: top 1 ... where date<=order_date order by date desc).
-- Страна выводится из currency_id как в DWH: 1->BY,2->RU,3->US,6->EU,7->KZ,8->UZ.
--
-- COUNT_ORDER в правиле количества (lvl 2-7,99) - поле DWH.fact.www_zakaz1 (уровень
-- СТРОКИ заказа), а не www_zakaz (сам заказ) - подтверждено позицией колонки в схеме
-- (между PRICE и FIRST_PRICE). Эквивалент в EDW - core.F_OnlineOrderItems.order_qty
-- (совпадает по позиции с raw.FOX_OnlineOrderItems), а НЕ raw.FOX_OnlineOrders.count_order
-- (это другое поле, уровня заказа, ошибочно использовалось в первой версии - исправлено
-- после того, как сверка с DWH показала кратный рост количества на lvl 4/6/7/99).

CREATE OR ALTER VIEW core.VF_EcommerceOrderFunnelEvents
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
    FROM core.F_OnlineOrders o
    INNER JOIN core.F_OnlineOrderItems i ON i.zakaz_id = o.zakaz_id
    OUTER APPLY (
        SELECT TOP 1 er.currency_rate_bank
        FROM core.R_ExchangeRates er
        WHERE er.currency_id = o.currency_id AND er.[date] <= o.order_date
        ORDER BY er.[date] DESC
    ) r
    WHERE ISNULL(o.saletype, '') NOT IN ('Ozon', 'wildberries', 'Yandex')
      AND NOT (o.klient_naim = N'Kaspi Пользователь' OR o.klient_tel = '+77272585955' OR o.mail LIKE '%kaspi-pickup@markformelle.by%')
      AND NOT (o.klient_naim = N'Борисов-FBS WB')
),
resv AS (   -- lvl=2: min(event_datetime) по статусу 2
    SELECT zakaz_id, MIN(event_datetime) AS event_datetime
    FROM core.F_OnlineOrderStatusHistory WHERE [status] = 2 GROUP BY zakaz_id
),
inwork AS ( -- lvl=3: статус 3
    SELECT zakaz_id, MIN(event_datetime) AS event_datetime
    FROM core.F_OnlineOrderStatusHistory WHERE [status] = 3 GROUP BY zakaz_id
),
assembled AS ( -- lvl=4: статусы 4,5
    SELECT zakaz_id, MIN(event_datetime) AS event_datetime
    FROM core.F_OnlineOrderStatusHistory WHERE [status] IN (4, 5) GROUP BY zakaz_id
),
delivery AS ( -- lvl=6: статус 6
    SELECT zakaz_id, MIN(event_datetime) AS event_datetime
    FROM core.F_OnlineOrderStatusHistory WHERE [status] = 6 GROUP BY zakaz_id
),
inshop AS ( -- lvl=7: статус 7
    SELECT zakaz_id, MIN(event_datetime) AS event_datetime
    FROM core.F_OnlineOrderStatusHistory WHERE [status] = 7 GROUP BY zakaz_id
),
cancelled AS ( -- lvl=99: статусы -1,-2
    SELECT zakaz_id, MIN(event_datetime) AS event_datetime
    FROM core.F_OnlineOrderStatusHistory WHERE [status] IN (-1, -2) GROUP BY zakaz_id
),
has_assembled_flag AS (  -- признак "был статус 4/5" для правила COUNT_ZAK=0
    SELECT DISTINCT zakaz_id FROM core.F_OnlineOrderStatusHistory WHERE [status] IN (4, 5)
)

-- lvl = 1: К обработке
SELECT
    b.order_datetime, b.order_date, b.order_datetime AS event_datetime, b.order_date AS event_date,
    b.zakaz_id, b.zakaz1_id, b.country,
    b.item_count AS quantity,
    b.item_price * b.item_count AS amount,
    b.item_price * b.item_count * b.currency_rate_bank AS amount_byn,
    CAST(1 AS smallint) AS lvl
FROM base b
WHERE b.item_count <> 0

UNION ALL
-- lvl = 2: Зарезервирован
SELECT
    b.order_datetime, b.order_date, e.event_datetime, CAST(e.event_datetime AS date),
    b.zakaz_id, b.zakaz1_id, b.country,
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
-- lvl = 3: В работе
SELECT
    b.order_datetime, b.order_date, e.event_datetime, CAST(e.event_datetime AS date),
    b.zakaz_id, b.zakaz1_id, b.country,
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
-- lvl = 4: Собран
SELECT
    b.order_datetime, b.order_date, e.event_datetime, CAST(e.event_datetime AS date),
    b.zakaz_id, b.zakaz1_id, b.country,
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
-- lvl = 6: Доставка
SELECT
    b.order_datetime, b.order_date, e.event_datetime, CAST(e.event_datetime AS date),
    b.zakaz_id, b.zakaz1_id, b.country,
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
-- lvl = 7: В магазине
SELECT
    b.order_datetime, b.order_date, e.event_datetime, CAST(e.event_datetime AS date),
    b.zakaz_id, b.zakaz1_id, b.country,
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
-- lvl = 99: Отменен (искл.: Pickup + заказ до 2025-06-09 -> item_count)
SELECT
    b.order_datetime, b.order_date, e.event_datetime, CAST(e.event_datetime AS date),
    b.zakaz_id, b.zakaz1_id, b.country,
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
