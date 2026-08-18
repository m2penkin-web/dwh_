-- Загрузка core.F_FbsOrderFunnel: события (1,2,3,4,6,7,99) из core.VF_FbsOrderFunnelEvents
-- + уровень 90 (продажа) из core.F_FbsSales, которая уже покрывает все три маркетплейса
-- (Kaspi/WB/Ozon) с чистым ключом zakaz1_id - подтверждено сверкой (см. план, раздел 8).
-- Глубина истории - с 2025-01-01, как и у ИМ-воронки.

CREATE OR ALTER PROCEDURE core.SP_F_FbsOrderFunnel
    @step INT = -90
AS
SET NOCOUNT ON
SET TRANSACTION ISOLATION LEVEL READ COMMITTED

DECLARE @date DATE = GETDATE()
DECLARE @floor DATE = '2025-01-01'

DELETE core.F_FbsOrderFunnel
WHERE order_date >= DATEADD(dd, @step, @date) OR order_date < @floor

INSERT INTO core.F_FbsOrderFunnel (order_date, event_date, zakaz_id, zakaz1_id, country, marketplace, quantity, amount, amount_byn, lvl)
SELECT order_datetime, event_datetime, zakaz_id, zakaz1_id, country, marketplace, quantity, amount, amount_byn, lvl
FROM core.VF_FbsOrderFunnelEvents
WHERE order_date >= DATEADD(dd, @step, @date) AND order_date >= @floor

INSERT INTO core.F_FbsOrderFunnel (order_date, event_date, zakaz_id, zakaz1_id, country, marketplace, quantity, amount, amount_byn, lvl, cogs_byn)
SELECT
    a.order_datetime,
    a.sales_datetime,
    a.zakaz_id,
    a.zakaz1_id,
    CASE a.currency_id
        WHEN 1 THEN 'BY' WHEN 2 THEN 'RU' WHEN 3 THEN 'US'
        WHEN 6 THEN 'EU' WHEN 7 THEN 'KZ' WHEN 8 THEN 'UZ'
        ELSE NULL
    END,
    o.saletype,
    a.sales_qty,
    a.sales_amount_vat,
    a.sales_amount_vat * a.currency_rate_bank,
    90,
    a.retail_cost_amount * a.currency_rate_bank
FROM core.F_FbsSales a
INNER JOIN core.F_FbsOrders o ON o.zakaz_id = a.zakaz_id
WHERE a.order_date >= DATEADD(dd, @step, @date) AND a.order_date >= @floor
GO
