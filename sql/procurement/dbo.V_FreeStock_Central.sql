-- =============================================================================
-- Procurement.dbo.V_FreeStock_Central
-- Назначение: свободный остаток готовой продукции на центральных складах
--             (528, 593, 949) на последний суточный срез EDW.
--             Источник для отчёта "14_Отчет по резервам. Шевчук.xlsx":
--             потребность по хитам сначала закрывается свободным складом,
--             и только потом снимается с резервов.
-- Разработчик: М. Пенкин
-- Дата создания: 07.11.2026
-- Связанные задачи:
-- https://mfportal.by/company/personal/user/7361/tasks/task/view/673320/
--
-- Источник: EDW.core.F_WarehouseStocks — суточные срезы (valid_from = valid_to),
--           ключ уникален по podr_id + model_id + color_id + razmer_fox,
--           stock_type_fox = 0 (1 сорт).
-- Резерв разложен полностью: reserved_qty = transfer + retail + retail_direct_*
--           + marketplace + marketplace_direct + fbs_wb + fbs_ozon + ecom
--           + b2b + other (проверено на срезе 07.11.2026, расхождений нет).
--
-- Мягкий резерв (reserved_qty_soft) — авторезерв маркетплейсов (клиент 4665,
-- карман Лисы под будущие отгрузки). Он не привязан к оформленному документу,
-- поэтому является кандидатом в доноры. Адресные заказы площадок и магазинов
-- (marketplace_direct, retail_direct_*) — уже оформленные отгрузки,
-- донорами считаться не должны (разбор от 29.10.2026).
--
-- free_qty_raw уходит в минус там, где резерв есть, а остатка уже нет
-- (78 строк по 528 на 07.11.2026) — дефект унаследован из F_WarehouseStocks,
-- поэтому free_qty обрезан нулём, а строка помечена is_free_negative = 1.
-- =============================================================================

CREATE OR ALTER VIEW dbo.V_FreeStock_Central
AS
SELECT
      ws.valid_from                                     AS snapshot_date
    , ws.podr_id
    , ws.model_id
    , ws.color_id
    , ws.SKU_id
    , ws.razmer_fox

    , ws.stock_qty
    , ws.reserved_qty

    -- мягкая часть резерва: авторезерв МП (кандидат в доноры)
    , ISNULL(ws.reserved_qty_marketplace, 0)            AS reserved_qty_soft
    -- жёсткая часть: всё, что уже оформлено документами
    , ws.reserved_qty - ISNULL(ws.reserved_qty_marketplace, 0)
                                                        AS reserved_qty_hard

    -- свободный остаток как есть (может быть отрицательным)
    , ws.stock_qty - ws.reserved_qty                    AS free_qty_raw
    -- свободный остаток к использованию
    , CASE WHEN ws.stock_qty - ws.reserved_qty < 0
           THEN 0
           ELSE ws.stock_qty - ws.reserved_qty
      END                                               AS free_qty
    -- свободный остаток с учётом мягкого резерва (потолок донорства)
    , CASE WHEN ws.stock_qty - ws.reserved_qty + ISNULL(ws.reserved_qty_marketplace, 0) < 0
           THEN 0
           ELSE ws.stock_qty - ws.reserved_qty + ISNULL(ws.reserved_qty_marketplace, 0)
      END                                               AS free_qty_with_soft
    , CASE WHEN ws.stock_qty - ws.reserved_qty < 0 THEN 1 ELSE 0 END
                                                        AS is_free_negative

    -- разрезы резерва по каналам
    , ISNULL(ws.reserved_qty_transfer, 0)               AS reserved_qty_transfer
    , ISNULL(ws.reserved_qty_retail, 0)                 AS reserved_qty_retail
    , ISNULL(ws.reserved_qty_retail_direct_by, 0)       AS reserved_qty_retail_direct_by
    , ISNULL(ws.reserved_qty_retail_direct_ru, 0)       AS reserved_qty_retail_direct_ru
    , ISNULL(ws.reserved_qty_retail_direct_kz, 0)       AS reserved_qty_retail_direct_kz
    , ISNULL(ws.reserved_qty_retail_direct_uz, 0)       AS reserved_qty_retail_direct_uz
    , ISNULL(ws.reserved_qty_marketplace, 0)            AS reserved_qty_marketplace
    , ISNULL(ws.reserved_qty_marketplace_direct, 0)     AS reserved_qty_marketplace_direct
    , ISNULL(ws.reserved_qty_fbs_wb, 0)                 AS reserved_qty_fbs_wb
    , ISNULL(ws.reserved_qty_fbs_ozon, 0)               AS reserved_qty_fbs_ozon
    , ISNULL(ws.reserved_qty_ecom, 0)                   AS reserved_qty_ecom
    , ISNULL(ws.reserved_qty_b2b, 0)                    AS reserved_qty_b2b
    , ISNULL(ws.reserved_qty_other, 0)                  AS reserved_qty_other

    , ISNULL(ws.defective_qty, 0)                       AS defective_qty
FROM EDW.core.F_WarehouseStocks AS ws
CROSS JOIN (
    SELECT MAX(valid_from) AS last_date
    FROM EDW.core.F_WarehouseStocks
    WHERE podr_id IN (528, 593, 949)
) AS d
WHERE ws.valid_from = d.last_date
  AND ws.podr_id IN (528, 593, 949)
