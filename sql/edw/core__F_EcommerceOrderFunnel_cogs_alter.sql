-- Себестоимость (нужна только для lvl=90) храним прямо в таблице воронки, а не
-- через повторный join к core.F_OnlineSales в mart-витрине - у одной строки zakaz1_id
-- в F_OnlineSales может быть несколько записей (реализация/возврат в разные даты),
-- повторный join по (zakaz1_id, event_date) рискует размножить строки витрины.

ALTER TABLE core.F_EcommerceOrderFunnel ADD cogs_byn money NULL;
GO
