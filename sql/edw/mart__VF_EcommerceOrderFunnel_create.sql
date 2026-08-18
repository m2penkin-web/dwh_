-- Полная витрина воронки заказов ИМ (Этап 3 целиком). Ядро (даты/id/суммы/шаг воронки/
-- товарные группы/НДС/магазин/цвет/причина отмены) - см. историю коммитов, добавлено
-- 2026-08-18: Сутки до статуса, дней обработки, дата исполнения, Накликано/Реализация/
-- Отгружено BYN (self-join по ITEM_ID), точная закупочная сумма на дату заказа через
-- core.VF_PriceHistory (price_type=1: current_price->"опт", first_price->"розница",
-- как определено анализом DWH.fact.www_cost), признак "новый товар"
-- (core.D_ProductColorSiteDebut, врем. источник), блок веб-трафика (core.VF_WebTraffic,
-- lvl=0, аналог DWH v_traffic - виден только в этом view, не персистится в mart.F_...).
--
-- Менеджер = brandmanager (решение от 2026-08-18).
--
-- ВАЖНО: UNION ALL требует позиционного соответствия колонок. В обеих ветках ниже
-- каждое значение стоит на отдельной строке с комментарием - имя целевой колонки,
-- чтобы не размножить сдвиг при правке.

CREATE OR ALTER VIEW mart.VF_EcommerceOrderFunnel
AS
WITH execution_date AS (   -- аналог ВоронкаЗаказовИМtabular_www_zakaz_history
    SELECT zakaz_id, MIN(event_datetime) AS execution_datetime
    FROM core.F_OnlineOrderStatusHistory WHERE [status] IN (0, -1, -2) GROUP BY zakaz_id
)
SELECT
    f.order_date                                                            AS [дата заказа],            -- 1
    f.event_date                                                            AS [дата события],           -- 2
    f.event_date                                                            AS [дата события время],     -- 3
    CAST(DATEDIFF(MINUTE, f.order_date, f.event_date) AS float) / 24. / 60. AS [Сутки до статуса],        -- 4
    f.zakaz_id                                                              AS ZAKAZ_ID,                  -- 5
    f.zakaz1_id                                                             AS ITEM_ID,                   -- 6
    f.country                                                               AS [страна],                  -- 7
    f.quantity                                                              AS [кол-во],                  -- 8
    f.amount                                                                AS [сумма],                   -- 9
    f.amount_byn                                                            AS [сумма BYN],               -- 10
    f.lvl                                                                   AS lvl,                       -- 11
    CAST(f.lvl AS nvarchar(10)) + N'-' + ISNULL(ols.status_text, N'')       AS [шаг воронки],             -- 12
    aux.name                                                                AS [название],                -- 13
    aux.[group]                                                             AS [группа],                  -- 14
    ISNULL(f.cogs_byn, 0)                                                   AS [себестоимость BYN],       -- 15
    ff.fullfillment_type                                                    AS DELIVERYTYPE,              -- 16
    o.www_number                                                            AS WWW_NUMBER,                -- 17
    o.process_type                                                          AS PROCESS_TYPE,              -- 18
    o.promocode                                                             AS PROMOCODE,                 -- 19
    YEAR(f.order_date)                                                      AS [год],                     -- 20
    MONTH(f.order_date)                                                     AS [месяц],                   -- 21
    DAY(f.order_date)                                                       AS [день],                    -- 22
    i.model_id                                                              AS MODEL_ID,                  -- 23
    i.color_id                                                              AS COLOR_ID,                  -- 24
    sku.size_id                                                             AS SIZE_ID,                   -- 25
    CASE f.country
        WHEN 'BY' THEN dp.vat_by WHEN 'RU' THEN dp.vat_ru
        WHEN 'KZ' THEN dp.vat_kz WHEN 'UZ' THEN dp.vat_uz
        ELSE dp.vat_by
    END                                                                     AS [Ставка НДС],              -- 26
    f.amount / (1 + ISNULL(CASE f.country
        WHEN 'BY' THEN dp.vat_by WHEN 'RU' THEN dp.vat_ru
        WHEN 'KZ' THEN dp.vat_kz WHEN 'UZ' THEN dp.vat_uz
        ELSE dp.vat_by END, 0))                                            AS [сумма без НДС],           -- 27
    f.amount_byn / (1 + ISNULL(CASE f.country
        WHEN 'BY' THEN dp.vat_by WHEN 'RU' THEN dp.vat_ru
        WHEN 'KZ' THEN dp.vat_kz WHEN 'UZ' THEN dp.vat_uz
        ELSE dp.vat_by END, 0))                                            AS [сумма BYN без НДС],       -- 28
    CASE WHEN ISNULL(f.cogs_byn, 0) <> 0 THEN f.cogs_byn
         ELSE ISNULL(price.current_price, 0) * f.quantity
    END                                                                     AS [Сумма закупки в оптовых ценах без НДС],   -- 29
    CASE WHEN ISNULL(f.cogs_byn, 0) <> 0 THEN f.cogs_byn
         ELSE ISNULL(price.first_price, 0) * f.quantity
    END                                                                     AS [Сумма закупки в розничных ценах без НДС], -- 30
    CASE WHEN o.[status] IN ('-2', '-1', '0') THEN N'Да' ELSE NULL END      AS [Заказ обработан],         -- 31
    CASE WHEN f.lvl = 1 THEN f.amount_byn ELSE 0 END                        AS [Накликано BYN],           -- 32
    CASE WHEN f.lvl = 1 THEN ISNULL(realized.amount_byn, 0) ELSE 0 END      AS [Реализация BYN],          -- 33
    CASE WHEN f.lvl = 1 THEN ISNULL(shipped.amount_byn, 0) ELSE 0 END       AS [Отгружено BYN],           -- 34
    CASE WHEN f.lvl = 90 AND f.quantity > 0 THEN DATEDIFF(dd, f.order_date, f.event_date) ELSE NULL END AS [дней обработки], -- 35
    dp.group1                                                               AS group1,                    -- 36
    dp.group2                                                               AS group2,                    -- 37
    dp.group3                                                               AS group3,                    -- 38
    dp.group4                                                               AS group4,                    -- 39
    dp.model                                                                AS MODEL,                     -- 40
    dp.art                                                                  AS ART,                       -- 41
    dp.brandmanager                                                         AS [менеджер],                -- 42
    nd.node                                                                 AS [Магазин],                 -- 43
    dp.color                                                                AS color,                     -- 44
    dp.color_group                                                         AS [группа цветов],            -- 45
    CASE WHEN f.lvl IN (90, 99) THEN i.rej_reas ELSE 0 END                  AS [Статус отмены],           -- 46
    CASE
        WHEN f.lvl IN (90, 99) THEN
            CASE o.[status]
                WHEN '-2' THEN N'Просрочен'
                WHEN '-1' THEN N'Отказ'
                ELSE rr.rej
            END
        ELSE NULL
    END                                                                     AS [Причина отмены],          -- 47
    execution_date.execution_datetime                                      AS [дата исполнения],         -- 48
    CASE WHEN DATEDIFF(dd, debut.first_seen_date, f.order_date) <= 14 THEN N'Да' ELSE N'Нет' END AS [новый товар], -- 49
    CAST(NULL AS nvarchar(200))                                             AS [Источник трафика],        -- 50
    CAST(NULL AS bigint)                                                    AS [Посетители],              -- 51
    CAST(NULL AS bigint)                                                    AS [Визиты],                  -- 52
    CAST(NULL AS money)                                                     AS [Отказы (трафик)],         -- 53
    CAST(NULL AS bigint)                                                   AS [Транзакции],               -- 54
    CAST(NULL AS money)                                                     AS [Конверсия]                -- 55
FROM core.F_EcommerceOrderFunnel f
INNER JOIN core.F_OnlineOrders o ON o.zakaz_id = f.zakaz_id
LEFT JOIN core.F_OnlineOrderItems i ON i.zakaz1_id = f.zakaz1_id
LEFT JOIN core.D_SKU sku ON sku.SKU_id = i.SKU_id
LEFT JOIN core.D_ProductColor dp ON dp.model_id = i.model_id AND dp.color_id = i.color_id
LEFT JOIN core.D_Node nd ON nd.node_id = o.node_id
LEFT JOIN core.D_FullFillment ff ON ff.fullfillment_id = o.fullfillment_id
LEFT JOIN core.D_ReturnReason rr ON rr.rej_reas = i.rej_reas
LEFT JOIN core.D_OrderLifecycleStage ols ON ols.[status] = CAST(f.lvl AS nvarchar(10))
LEFT JOIN core.D_OrderLifecycleStageAux aux ON aux.funnel_stage = CAST(f.lvl AS nvarchar(10)) + N'-' + ISNULL(ols.status_text, N'')
LEFT JOIN execution_date ON execution_date.zakaz_id = f.zakaz_id
LEFT JOIN core.D_ProductColorSiteDebut debut ON debut.model_id = i.model_id AND debut.color_id = i.color_id
OUTER APPLY (
    SELECT TOP 1 ph.current_price, ph.first_price
    FROM core.VF_PriceHistory ph
    WHERE ph.price_type = 1 AND ph.model_id = i.model_id AND ph.color_id = i.color_id
      AND f.order_date >= ph.valid_from AND (ph.valid_to IS NULL OR f.order_date < ph.valid_to)
    ORDER BY ph.valid_from DESC
) price
OUTER APPLY (
    SELECT TOP 1 f90.amount_byn
    FROM core.F_EcommerceOrderFunnel f90
    WHERE f90.zakaz1_id = f.zakaz1_id AND f90.lvl = 90
) realized
OUTER APPLY (
    SELECT TOP 1 f7.amount_byn
    FROM core.F_EcommerceOrderFunnel f7
    WHERE f7.zakaz1_id = f.zakaz1_id AND f7.lvl = 7
) shipped

UNION ALL
-- lvl = 0: веб-трафик (аналог DWH v_traffic) - без товарных/заказных атрибутов
SELECT
    t.event_date                    , -- 1  дата заказа
    t.event_date                    , -- 2  дата события
    CAST(t.event_date AS datetime)  , -- 3  дата события время
    CAST(NULL AS float)             , -- 4  Сутки до статуса
    CAST(NULL AS int)               , -- 5  ZAKAZ_ID
    CAST(NULL AS int)               , -- 6  ITEM_ID
    t.country                       , -- 7  страна
    CAST(NULL AS int)               , -- 8  кол-во
    CAST(NULL AS money)             , -- 9  сумма
    CAST(NULL AS money)             , -- 10 сумма BYN
    CAST(0 AS smallint)             , -- 11 lvl
    N'0-На Сайте'                   , -- 12 шаг воронки
    CAST(NULL AS nvarchar(200))     , -- 13 название
    CAST(NULL AS nvarchar(200))     , -- 14 группа
    CAST(NULL AS money)             , -- 15 себестоимость BYN
    CAST(NULL AS varchar(100))      , -- 16 DELIVERYTYPE
    CAST(NULL AS varchar(30))       , -- 17 WWW_NUMBER
    CAST(NULL AS varchar(10))       , -- 18 PROCESS_TYPE
    CAST(NULL AS nvarchar(200))     , -- 19 PROMOCODE
    YEAR(t.event_date)              , -- 20 год
    MONTH(t.event_date)             , -- 21 месяц
    DAY(t.event_date)               , -- 22 день
    CAST(NULL AS int)               , -- 23 MODEL_ID
    CAST(NULL AS bigint)            , -- 24 COLOR_ID
    CAST(NULL AS int)               , -- 25 SIZE_ID
    CAST(NULL AS float)             , -- 26 Ставка НДС
    CAST(NULL AS money)             , -- 27 сумма без НДС
    CAST(NULL AS money)             , -- 28 сумма BYN без НДС
    CAST(NULL AS money)             , -- 29 Сумма закупки в оптовых ценах без НДС
    CAST(NULL AS money)             , -- 30 Сумма закупки в розничных ценах без НДС
    CAST(NULL AS nvarchar(3))       , -- 31 Заказ обработан
    CAST(0 AS money)                , -- 32 Накликано BYN
    CAST(0 AS money)                , -- 33 Реализация BYN
    CAST(0 AS money)                , -- 34 Отгружено BYN
    CAST(NULL AS int)               , -- 35 дней обработки
    CAST(NULL AS varchar(70))       , -- 36 group1
    CAST(NULL AS varchar(70))       , -- 37 group2
    CAST(NULL AS varchar(70))       , -- 38 group3
    CAST(NULL AS varchar(70))       , -- 39 group4
    CAST(NULL AS varchar(25))       , -- 40 MODEL
    CAST(NULL AS varchar(25))       , -- 41 ART
    CAST(NULL AS varchar(100))      , -- 42 менеджер
    CAST(NULL AS varchar(100))      , -- 43 Магазин
    CAST(NULL AS varchar(70))       , -- 44 color
    CAST(NULL AS varchar(70))       , -- 45 группа цветов
    CAST(0 AS smallint)             , -- 46 Статус отмены
    CAST(NULL AS varchar(60))       , -- 47 Причина отмены
    CAST(NULL AS datetime)          , -- 48 дата исполнения
    CAST(NULL AS nvarchar(3))       , -- 49 новый товар
    t.traffic_source                , -- 50 Источник трафика
    t.visitors                      , -- 51 Посетители
    t.visits                        , -- 52 Визиты
    t.bounces                       , -- 53 Отказы (трафик)
    t.transactions                  , -- 54 Транзакции
    t.conversion_rate_pct             -- 55 Конверсия
FROM core.VF_WebTraffic t
GO
