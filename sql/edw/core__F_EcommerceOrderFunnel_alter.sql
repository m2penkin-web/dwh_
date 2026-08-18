-- Существующая заготовка (28.7 млн строк, 2022-01-01..2025-12-24) отключается: колонки
-- "следующий шаг" (quantity_1/amount_1/amount_byn_1/lvl_1) - мёртвый код, не используются
-- в DWH-витрине (см. core__VF_EcommerceOrderFunnelEvents_create.sql). Данные до 2025-01-01
-- удаляются согласно решению о глубине истории (докс, раздел 8, п.2).

ALTER TABLE core.F_EcommerceOrderFunnel DROP COLUMN quantity_1, amount_1, amount_byn_1, lvl_1;
GO

DELETE FROM core.F_EcommerceOrderFunnel WHERE order_date < '2025-01-01';
GO
