-- Витрина mart делает self-join по zakaz1_id (Реализация/Отгружено BYN) - без индекса
-- на zakaz1_id это дорогой скан по кластерному индексу (order_date, lvl) на каждой строке.

CREATE NONCLUSTERED INDEX IX_F_EcommerceOrderFunnel_zakaz1_lvl
    ON core.F_EcommerceOrderFunnel (zakaz1_id, lvl) INCLUDE (amount_byn);
GO

CREATE NONCLUSTERED INDEX IX_F_FbsOrderFunnel_zakaz1_lvl
    ON core.F_FbsOrderFunnel (zakaz1_id, lvl) INCLUDE (amount_byn);
GO
