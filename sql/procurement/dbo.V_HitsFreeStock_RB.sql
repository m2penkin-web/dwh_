-- =============================================================================
-- Procurement.dbo.V_HitsFreeStock_RB
-- Назначение: хиты продаж (Розница РБ и объединённые маркетплейсы) со свободным
--             остатком центральных складов — источник листа "Хиты и свободный склад"
--             отчёта "14_Отчет по резервам. Шевчук.xlsx".
--             Логика ТЗ: потребность по хиту сначала закрывается свободным складом,
--             и только то, что не закрылось, снимается с резервов.
-- Разработчик: М. Пенкин
-- Дата создания: 07.11.2026
-- Связанные задачи:
-- https://mfportal.by/company/personal/user/7361/tasks/task/view/673320/
--
-- Хиты: DWH.report.Nextail_Replacement_Top, срез "За посл.  7 дн." / "Все сезоны",
--       страница 1, позиция < 31 — та же методика, что в запросах файла.
-- Свободный склад: Procurement.dbo.V_FreeStock_Central (срез EDW, склады 528/593/949),
--       свёрнут до модель-цвет.
-- Связка текстовых ключей хитов с идентификаторами — через EDW.core.D_ProductColor
--       по модель + артикул + цвет с collate Cyrillic_General_BIN (как в файле).
-- =============================================================================

CREATE OR ALTER VIEW dbo.V_HitsFreeStock_RB
AS
WITH src AS (
    SELECT
          COUNTRY, MODEL, ART, COLOR, ITEM_NAME
        , group1, group2, group3
        , ITEM_POSITION_CURRENT, OST, SALE_KOL, MKOL, REST_DAYS_FOR_SALE
    FROM DWH.report.Nextail_Replacement_Top
    WHERE PRD = 'За посл.  7 дн.'
      AND SEASON = 'Все сезоны'
      AND PAGE_NUMBER = 1
      AND ITEM_POSITION_CURRENT < 31
      AND COUNTRY IN ('Розница РБ', 'Объединенные маркетплейсы')
),
hit AS (
    SELECT
          MODEL, ART, COLOR
        , MAX(ITEM_NAME)                                                          AS item_name
        , MAX(group1)                                                             AS group1
        , MAX(group2)                                                             AS group2
        , MAX(group3)                                                             AS group3
        , MAX(CASE WHEN COUNTRY = 'Розница РБ' THEN 1 ELSE 0 END)                 AS pr_retail_RB
        , MAX(CASE WHEN COUNTRY = 'Объединенные маркетплейсы' THEN 1 ELSE 0 END)  AS pr_MP
        , MIN(CASE WHEN COUNTRY = 'Розница РБ' THEN ITEM_POSITION_CURRENT END)    AS position_retail_RB
        , MIN(CASE WHEN COUNTRY = 'Объединенные маркетплейсы' THEN ITEM_POSITION_CURRENT END) AS position_MP
        , MAX(CASE WHEN COUNTRY = 'Розница РБ' THEN OST END)                      AS retail_RB_ost
        , MAX(CASE WHEN COUNTRY = 'Розница РБ' THEN SALE_KOL END)                 AS retail_RB_sale_7d
        , MAX(CASE WHEN COUNTRY = 'Розница РБ' THEN MKOL END)                     AS retail_RB_mkol
        , MAX(CASE WHEN COUNTRY = 'Розница РБ' THEN REST_DAYS_FOR_SALE END)       AS retail_RB_rest_days
    FROM src
    GROUP BY MODEL, ART, COLOR
),
-- Связка текстового ключа хита с идентификаторами. Один хит может
-- соответствовать нескольким model_id (один и тот же модель-артикул-цвет
-- заведён несколькими карточками) — берём все и суммируем остатки.
-- У части хитов артикул приходит как '-' — для них матчим по модель+цвет.
map AS (
    SELECT DISTINCT
          h.MODEL, h.ART, h.COLOR
        , dpc.model_id
        , dpc.color_id
    FROM hit AS h
    INNER JOIN EDW.core.D_ProductColor AS dpc
           ON dpc.model = h.MODEL COLLATE Cyrillic_General_BIN
          AND dpc.color = h.COLOR COLLATE Cyrillic_General_BIN
          AND (LTRIM(RTRIM(h.ART)) = '-'
               OR dpc.art = h.ART COLLATE Cyrillic_General_BIN)
),
dim AS (
    SELECT
          m.MODEL, m.ART, m.COLOR
        , COUNT(*)            AS model_id_cnt
        , MIN(m.model_id)     AS model_id
        , MIN(m.color_id)     AS color_id
        , MIN(dpc.group_path) AS group_path
        , MIN(dpc.season)     AS season
        , MIN(dpc.seasonality) AS seasonality
        , MIN(dpc.risk_status) AS risk_status
    FROM map AS m
    INNER JOIN EDW.core.D_ProductColor AS dpc
            ON dpc.model_id = m.model_id
           AND dpc.color_id = m.color_id
    GROUP BY m.MODEL, m.ART, m.COLOR
),
fs AS (
    SELECT
          model_id
        , color_id
        , MAX(snapshot_date)                  AS snapshot_date
        , SUM(stock_qty)                      AS stock_qty
        , SUM(reserved_qty)                   AS reserved_qty
        , SUM(reserved_qty_soft)              AS reserved_qty_soft
        , SUM(free_qty)                       AS free_qty
        , SUM(free_qty_with_soft)             AS free_qty_with_soft
        , SUM(CASE WHEN podr_id = 528 THEN stock_qty ELSE 0 END)  AS stock_qty_528
        , SUM(CASE WHEN podr_id = 528 THEN free_qty  ELSE 0 END)  AS free_qty_528
        , SUM(reserved_qty_retail)            AS reserved_qty_retail
        , SUM(reserved_qty_retail_direct_by)  AS reserved_qty_retail_direct_by
        , SUM(reserved_qty_retail_direct_ru)  AS reserved_qty_retail_direct_ru
        , SUM(reserved_qty_marketplace)       AS reserved_qty_marketplace
        , SUM(reserved_qty_marketplace_direct) AS reserved_qty_marketplace_direct
        , SUM(reserved_qty_ecom)              AS reserved_qty_ecom
        , SUM(reserved_qty_b2b)               AS reserved_qty_b2b
        , SUM(reserved_qty_other)             AS reserved_qty_other
    FROM dbo.V_FreeStock_Central
    GROUP BY model_id, color_id
),
-- свободный склад, свёрнутый до одного хита
fsh AS (
    SELECT
          m.MODEL, m.ART, m.COLOR
        , MAX(fs.snapshot_date)                    AS snapshot_date
        , SUM(fs.stock_qty)                        AS stock_qty
        , SUM(fs.reserved_qty)                     AS reserved_qty
        , SUM(fs.reserved_qty_soft)                AS reserved_qty_soft
        , SUM(fs.free_qty)                         AS free_qty
        , SUM(fs.free_qty_with_soft)               AS free_qty_with_soft
        , SUM(fs.stock_qty_528)                    AS stock_qty_528
        , SUM(fs.free_qty_528)                     AS free_qty_528
        , SUM(fs.reserved_qty_retail)              AS reserved_qty_retail
        , SUM(fs.reserved_qty_retail_direct_by)    AS reserved_qty_retail_direct_by
        , SUM(fs.reserved_qty_retail_direct_ru)    AS reserved_qty_retail_direct_ru
        , SUM(fs.reserved_qty_marketplace)         AS reserved_qty_marketplace
        , SUM(fs.reserved_qty_marketplace_direct)  AS reserved_qty_marketplace_direct
        , SUM(fs.reserved_qty_ecom)                AS reserved_qty_ecom
        , SUM(fs.reserved_qty_b2b)                 AS reserved_qty_b2b
        , SUM(fs.reserved_qty_other)               AS reserved_qty_other
    FROM map AS m
    INNER JOIN fs
            ON fs.model_id = m.model_id
           AND fs.color_id = m.color_id
    GROUP BY m.MODEL, m.ART, m.COLOR
)
SELECT
      fs.snapshot_date                                        AS [Дата среза]
    , h.MODEL                                                 AS [Модель]
    , h.ART                                                   AS [Артикул]
    , h.COLOR                                                 AS [Цвет]
    , h.item_name                                             AS [Наименование]
    , h.group1
    , h.group2
    , h.group3
    , d.group_path
    , d.season                                                AS [Сезон]
    , d.seasonality                                           AS [Сезонность]
    , d.risk_status
    , d.model_id                                              AS MODEL_ID
    , d.color_id                                              AS PROPER_ID1
    , ISNULL(d.model_id_cnt, 0)                               AS [Карточек model_id]

    , CASE WHEN h.pr_retail_RB = 1 AND h.pr_MP = 1 THEN 'Хит'
           WHEN h.pr_retail_RB = 1 THEN 'Хит Розн РБ'
           WHEN h.pr_MP = 1 THEN 'Хит МП'
           ELSE '-' END                                       AS [Признак хита]
    , CASE WHEN h.pr_retail_RB = 1 THEN 'Хит Розн РБ' ELSE '-' END AS [Хит Розн РБ]
    , CASE WHEN h.pr_MP = 1 THEN 'Хит МП' ELSE '-' END             AS [Хит МП]
    , h.position_retail_RB                                    AS [Позиция в топе Розн РБ]
    , h.position_MP                                           AS [Позиция в топе МП]

    , h.retail_RB_ost                                         AS [Остаток в рознице РБ, шт]
    , h.retail_RB_sale_7d                                     AS [Продажи Розн РБ за 7 дн, шт]
    , h.retail_RB_mkol                                        AS [Продажи на магазин в день, шт]
    , h.retail_RB_rest_days                                   AS [Дней остатка в рознице РБ]

    , ISNULL(fs.stock_qty, 0)                                 AS [Остаток ЦС, шт]
    , ISNULL(fs.stock_qty_528, 0)                             AS [Остаток 528, шт]
    , ISNULL(fs.reserved_qty, 0)                              AS [Резерв всего, шт]
    , ISNULL(fs.reserved_qty_soft, 0)                         AS [Резерв мягкий (авторезерв МП), шт]
    , ISNULL(fs.reserved_qty, 0) - ISNULL(fs.reserved_qty_soft, 0) AS [Резерв жёсткий, шт]
    , ISNULL(fs.free_qty, 0)                                  AS [Свободный остаток, шт]
    , ISNULL(fs.free_qty_528, 0)                              AS [Свободный остаток 528, шт]
    , ISNULL(fs.free_qty_with_soft, 0)                        AS [Свободный остаток с мягким резервом, шт]

    , CASE WHEN ISNULL(fs.free_qty, 0) = 0 THEN 'Нет на свободном складе'
           ELSE 'Есть на свободном складе' END                AS [Свободный склад]
    , CASE WHEN ISNULL(fs.free_qty, 0) = 0 THEN 1 ELSE 0 END  AS [Нет на свободном складе]
    , CASE WHEN ISNULL(fs.free_qty, 0) = 0 THEN ISNULL(fs.reserved_qty_soft, 0) ELSE 0 END
                                                              AS [Можно снять с резерва (мягкий), шт]

    , ISNULL(fs.reserved_qty_retail, 0)                       AS [Резерв розницы, шт]
    , ISNULL(fs.reserved_qty_retail_direct_by, 0)             AS [Резерв адресный розница РБ, шт]
    , ISNULL(fs.reserved_qty_retail_direct_ru, 0)             AS [Резерв адресный розница РФ, шт]
    , ISNULL(fs.reserved_qty_marketplace, 0)                  AS [Резерв МП (авторезерв), шт]
    , ISNULL(fs.reserved_qty_marketplace_direct, 0)           AS [Резерв МП адресный, шт]
    , ISNULL(fs.reserved_qty_ecom, 0)                         AS [Резерв ИМ, шт]
    , ISNULL(fs.reserved_qty_b2b, 0)                          AS [Резерв опт, шт]
    , ISNULL(fs.reserved_qty_other, 0)                        AS [Резерв прочее, шт]
FROM hit AS h
LEFT JOIN dim AS d
       ON d.MODEL = h.MODEL
      AND d.ART   = h.ART
      AND d.COLOR = h.COLOR
LEFT JOIN fsh AS fs
       ON fs.MODEL = h.MODEL
      AND fs.ART   = h.ART
      AND fs.COLOR = h.COLOR
