-- Откат ошибочного добавления: COUNT_ORDER в DWH - поле www_zakaz1 (строка заказа),
-- а не www_zakaz (сам заказ). Верный эквивалент уже существовал в core.F_OnlineOrderItems.order_qty
-- (совпадение по позиции колонок с DWH.fact.www_zakaz1 подтверждено). См. core__VF_EcommerceOrderFunnelEvents_create.sql.

ALTER TABLE core.F_OnlineOrders DROP COLUMN count_order;
GO

ALTER TABLE core.F_FbsOrders DROP COLUMN count_order;
GO
