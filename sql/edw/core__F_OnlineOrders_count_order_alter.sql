-- Правило количества воронки (уровни 2-7, 99) использует COUNT_ORDER на уровне заказа
-- (не строки), которого нет в core.F_OnlineOrders/F_FbsOrders. Источник: raw.FOX_OnlineOrders.count_order.

ALTER TABLE core.F_OnlineOrders ADD count_order smallint NULL;
GO

ALTER TABLE core.F_FbsOrders ADD count_order smallint NULL;
GO
