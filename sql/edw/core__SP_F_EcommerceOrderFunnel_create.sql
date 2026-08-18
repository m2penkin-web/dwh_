-- Замена заготовки [SP_F_EcommerceOrderFunnelLoad (в разработке)]: грузит
-- core.F_EcommerceOrderFunnel из core.VF_EcommerceOrderFunnelEvents (уровни 1,2,3,4,6,7,99)
-- и напрямую из core.F_OnlineSales (уровень 90 - продажа), минуя промежуточный
-- "сырой www_sale"-этап, которого нет в core-слое (упрощение архитектуры DWH,
-- см. docs/voronka-zakazov-edw-razbor-i-plan.md). Глубина истории - с 2025-01-01
-- (решение по проекту, в DWH lvl=90 начинался с 2024-01-01 - расхождение сознательное).
-- cogs_byn заполняется только для lvl=90 (себестоимость реализации), для остальных
-- уровней NULL (аналог DWH "себестоимость=0").

CREATE OR ALTER PROCEDURE core.SP_F_EcommerceOrderFunnel
    @step INT = -90
AS
SET NOCOUNT ON
SET TRANSACTION ISOLATION LEVEL READ COMMITTED

DECLARE @date DATE = GETDATE()
DECLARE @floor DATE = '2025-01-01'

DELETE core.F_EcommerceOrderFunnel
WHERE order_date >= DATEADD(dd, @step, @date) OR order_date < @floor

INSERT INTO core.F_EcommerceOrderFunnel (order_date, event_date, zakaz_id, zakaz1_id, country, quantity, amount, amount_byn, lvl)
SELECT order_datetime, event_datetime, zakaz_id, zakaz1_id, country, quantity, amount, amount_byn, lvl
FROM core.VF_EcommerceOrderFunnelEvents
WHERE order_date >= DATEADD(dd, @step, @date) AND order_date >= @floor

INSERT INTO core.F_EcommerceOrderFunnel (order_date, event_date, zakaz_id, zakaz1_id, country, quantity, amount, amount_byn, lvl, cogs_byn)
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
    a.sales_qty,
    a.sales_amount_vat,
    a.sales_amount_vat * a.currency_rate_bank,
    90,
    a.retail_cost_amount * a.currency_rate_bank
FROM core.F_OnlineSales a
WHERE a.order_date >= DATEADD(dd, @step, @date) AND a.order_date >= @floor
GO
