-- Материализация mart.VF_EcommerceOrderFunnel в таблицу для производительности SSAS-куба.
-- Схема выводится из view (SELECT TOP 0 INTO), чтобы не дублировать вручную 55 типов колонок
-- и не разойтись с view при будущих правках.

DROP TABLE IF EXISTS mart.F_EcommerceOrderFunnel;
GO

SELECT TOP (0) * INTO mart.F_EcommerceOrderFunnel FROM mart.VF_EcommerceOrderFunnel;
GO

CREATE CLUSTERED INDEX IX_F_EcommerceOrderFunnel_order_lvl
    ON mart.F_EcommerceOrderFunnel ([дата заказа], lvl);
GO
