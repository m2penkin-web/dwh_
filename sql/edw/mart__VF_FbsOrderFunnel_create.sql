-- Витрина FBS-воронки - зеркало mart.VF_EcommerceOrderFunnel + колонка "маркетплейс"
-- (Kaspi/WB/Ozon). Товарные группы/менеджер/НДС/магазин/цвет/причина отмены - та же
-- логика, что и в ИМ-витрине. Веб-трафик к FBS не относится (не подключаем).

CREATE OR ALTER VIEW mart.VF_FbsOrderFunnel
AS
WITH execution_date AS (
    SELECT zakaz_id, MIN(event_datetime) AS execution_datetime
    FROM core.F_OnlineOrderStatusHistory WHERE [status] IN (0, -1, -2) GROUP BY zakaz_id
)
SELECT
    f.order_date                                                            AS [дата заказа],
    f.event_date                                                            AS [дата события],
    f.event_date                                                            AS [дата события время],
    CAST(DATEDIFF(MINUTE, f.order_date, f.event_date) AS float) / 24. / 60. AS [Сутки до статуса],
    f.zakaz_id                                                              AS ZAKAZ_ID,
    f.zakaz1_id                                                             AS ITEM_ID,
    f.country                                                               AS [страна],
    f.marketplace                                                           AS [маркетплейс],
    f.quantity                                                              AS [кол-во],
    f.amount                                                                AS [сумма],
    f.amount_byn                                                            AS [сумма BYN],
    f.lvl                                                                   AS lvl,
    CAST(f.lvl AS nvarchar(10)) + N'-' + ISNULL(ols.status_text, N'')       AS [шаг воронки],
    aux.name                                                                AS [название],
    aux.[group]                                                             AS [группа],
    ISNULL(f.cogs_byn, 0)                                                   AS [себестоимость BYN],
    ff.fullfillment_type                                                    AS DELIVERYTYPE,
    o.www_number                                                            AS WWW_NUMBER,
    o.process_type                                                          AS PROCESS_TYPE,
    o.promocode                                                             AS PROMOCODE,
    YEAR(f.order_date)                                                      AS [год],
    MONTH(f.order_date)                                                     AS [месяц],
    DAY(f.order_date)                                                       AS [день],
    i.model_id                                                              AS MODEL_ID,
    i.color_id                                                              AS COLOR_ID,
    sku.size_id                                                             AS SIZE_ID,
    CASE f.country
        WHEN 'BY' THEN dp.vat_by WHEN 'RU' THEN dp.vat_ru
        WHEN 'KZ' THEN dp.vat_kz WHEN 'UZ' THEN dp.vat_uz
        ELSE dp.vat_by
    END                                                                     AS [Ставка НДС],
    f.amount / (1 + ISNULL(CASE f.country
        WHEN 'BY' THEN dp.vat_by WHEN 'RU' THEN dp.vat_ru
        WHEN 'KZ' THEN dp.vat_kz WHEN 'UZ' THEN dp.vat_uz
        ELSE dp.vat_by END, 0))                                            AS [сумма без НДС],
    f.amount_byn / (1 + ISNULL(CASE f.country
        WHEN 'BY' THEN dp.vat_by WHEN 'RU' THEN dp.vat_ru
        WHEN 'KZ' THEN dp.vat_kz WHEN 'UZ' THEN dp.vat_uz
        ELSE dp.vat_by END, 0))                                            AS [сумма BYN без НДС],
    CASE WHEN ISNULL(f.cogs_byn, 0) <> 0 THEN f.cogs_byn
         ELSE ISNULL(price.current_price, 0) * f.quantity
    END                                                                     AS [Сумма закупки в оптовых ценах без НДС],
    CASE WHEN ISNULL(f.cogs_byn, 0) <> 0 THEN f.cogs_byn
         ELSE ISNULL(price.first_price, 0) * f.quantity
    END                                                                     AS [Сумма закупки в розничных ценах без НДС],
    CASE WHEN o.[status] IN ('-2', '-1', '0') THEN N'Да' ELSE NULL END      AS [Заказ обработан],
    CASE WHEN f.lvl = 1 THEN f.amount_byn ELSE 0 END                        AS [Накликано BYN],
    CASE WHEN f.lvl = 1 THEN ISNULL(realized.amount_byn, 0) ELSE 0 END      AS [Реализация BYN],
    CASE WHEN f.lvl = 1 THEN ISNULL(shipped.amount_byn, 0) ELSE 0 END       AS [Отгружено BYN],
    CASE WHEN f.lvl = 90 AND f.quantity > 0 THEN DATEDIFF(dd, f.order_date, f.event_date) ELSE NULL END AS [дней обработки],
    dp.group1                                                               AS group1,
    dp.group2                                                               AS group2,
    dp.group3                                                               AS group3,
    dp.group4                                                               AS group4,
    dp.model                                                                AS MODEL,
    dp.art                                                                  AS ART,
    dp.brandmanager                                                         AS [менеджер],
    nd.node                                                                 AS [Магазин],
    dp.color                                                                AS color,
    dp.color_group                                                         AS [группа цветов],
    CASE WHEN f.lvl IN (90, 99) THEN i.rej_reas ELSE 0 END                  AS [Статус отмены],
    CASE
        WHEN f.lvl IN (90, 99) THEN
            CASE o.[status]
                WHEN '-2' THEN N'Просрочен'
                WHEN '-1' THEN N'Отказ'
                ELSE rr.rej
            END
        ELSE NULL
    END                                                                     AS [Причина отмены],
    execution_date.execution_datetime                                      AS [дата исполнения],
    CASE WHEN DATEDIFF(dd, debut.first_seen_date, f.order_date) <= 14 THEN N'Да' ELSE N'Нет' END AS [новый товар]
FROM core.F_FbsOrderFunnel f
INNER JOIN core.F_FbsOrders o ON o.zakaz_id = f.zakaz_id
LEFT JOIN core.F_FbsOrderItems i ON i.zakaz1_id = f.zakaz1_id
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
    FROM core.F_FbsOrderFunnel f90
    WHERE f90.zakaz1_id = f.zakaz1_id AND f90.lvl = 90
) realized
OUTER APPLY (
    SELECT TOP 1 f7.amount_byn
    FROM core.F_FbsOrderFunnel f7
    WHERE f7.zakaz1_id = f.zakaz1_id AND f7.lvl = 7
) shipped
GO
