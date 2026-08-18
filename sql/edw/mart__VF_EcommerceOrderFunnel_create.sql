-- Ядро витрины воронки заказов ИМ (Этап 3, "v1" по решению от 2026-08-18): даты, id,
-- количества/суммы, шаг воронки, товарные группы и менеджер, НДС, магазин, группа
-- доставки, цвет, причина отмены. Русские алиасы - для совместимости с SSAS-моделью
-- куба (см. решение 6, docs/voronka-zakazov-edw-razbor-i-plan.md).
--
-- Сознательно ОТЛОЖЕНО до отдельного шага (решение от 2026-08-18): "Сутки до статуса"
-- в минутах-днях без артефакта времени продажи (+22ч из DWH - косметика, не переносим),
-- "дней обработки", "дата исполнения", "Накликано/Реализация/Отгружено BYN"
-- (кросс-lvl агрегаты по ITEM_ID), точная закупочная сумма на дату заказа через
-- core.VF_PriceHistory, признак "новый товар" (core.D_ProductColorSiteDebut - источник
-- уже готов, join не сделан), блок веб-трафика (core.VF_WebTraffic - готов, не подключен).
--
-- Менеджер = brandmanager (решение от 2026-08-18).

CREATE OR ALTER VIEW mart.VF_EcommerceOrderFunnel
AS
SELECT
    f.order_date                                   AS [дата заказа],
    f.event_date                                    AS [дата события],
    f.zakaz_id                                       AS ZAKAZ_ID,
    f.zakaz1_id                                      AS ITEM_ID,
    f.country                                        AS [страна],
    f.quantity                                       AS [кол-во],
    f.amount                                         AS [сумма],
    f.amount_byn                                     AS [сумма BYN],
    f.lvl                                             AS lvl,
    CAST(f.lvl AS nvarchar(10)) + N'-' + ISNULL(ols.status_text, N'')  AS [шаг воронки],
    aux.name                                         AS [название],
    aux.[group]                                       AS [группа],
    ISNULL(f.cogs_byn, 0)                             AS [себестоимость BYN],
    ff.fullfillment_type                              AS DELIVERYTYPE,
    o.www_number                                      AS WWW_NUMBER,
    o.process_type                                    AS PROCESS_TYPE,
    o.promocode                                       AS PROMOCODE,
    YEAR(f.order_date)                                AS [год],
    MONTH(f.order_date)                               AS [месяц],
    DAY(f.order_date)                                 AS [день],
    i.model_id                                        AS MODEL_ID,
    i.color_id                                        AS COLOR_ID,
    sku.size_id                                       AS SIZE_ID,
    CASE f.country
        WHEN 'BY' THEN dp.vat_by WHEN 'RU' THEN dp.vat_ru
        WHEN 'KZ' THEN dp.vat_kz WHEN 'UZ' THEN dp.vat_uz
        ELSE dp.vat_by
    END                                                AS [Ставка НДС],
    f.amount / (1 + ISNULL(CASE f.country
        WHEN 'BY' THEN dp.vat_by WHEN 'RU' THEN dp.vat_ru
        WHEN 'KZ' THEN dp.vat_kz WHEN 'UZ' THEN dp.vat_uz
        ELSE dp.vat_by END, 0))                        AS [сумма без НДС],
    f.amount_byn / (1 + ISNULL(CASE f.country
        WHEN 'BY' THEN dp.vat_by WHEN 'RU' THEN dp.vat_ru
        WHEN 'KZ' THEN dp.vat_kz WHEN 'UZ' THEN dp.vat_uz
        ELSE dp.vat_by END, 0))                        AS [сумма BYN без НДС],
    dp.group1                                         AS group1,
    dp.group2                                         AS group2,
    dp.group3                                         AS group3,
    dp.group4                                         AS group4,
    dp.model                                          AS MODEL,
    dp.art                                             AS ART,
    dp.brandmanager                                   AS [менеджер],
    nd.node                                           AS [Магазин],
    dp.color                                          AS color,
    dp.color_group                                    AS [группа цветов],
    CASE WHEN f.lvl IN (90, 99) THEN i.rej_reas ELSE 0 END AS [Статус отмены],
    CASE
        WHEN f.lvl IN (90, 99) THEN
            CASE o.[status]
                WHEN '-2' THEN N'Просрочен'
                WHEN '-1' THEN N'Отказ'
                ELSE rr.rej
            END
        ELSE NULL
    END                                                AS [Причина отмены],
    CASE WHEN o.[status] IN ('-2', '-1', '0') THEN N'Да' ELSE NULL END AS [Заказ обработан]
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
GO
