-- Материализованная воронка FBS: единая, с разрезом по маркетплейсу (marketplace).
-- Схема выводится из core.VF_FbsOrderFunnelEvents (SELECT TOP 0 INTO) + добавляем
-- cogs_byn для lvl=90, аналогично core.F_EcommerceOrderFunnel.

DROP TABLE IF EXISTS core.F_FbsOrderFunnel;
GO

SELECT TOP (0)
    order_datetime AS order_date, event_datetime AS event_date, zakaz_id, zakaz1_id,
    country, marketplace, quantity, amount, amount_byn, lvl
INTO core.F_FbsOrderFunnel
FROM core.VF_FbsOrderFunnelEvents;
GO

ALTER TABLE core.F_FbsOrderFunnel ADD cogs_byn money NULL;
GO

CREATE CLUSTERED INDEX IX_F_FbsOrderFunnel_order_lvl
    ON core.F_FbsOrderFunnel (order_date, lvl);
GO
