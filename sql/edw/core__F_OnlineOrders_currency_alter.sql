-- raw.FOX_OnlineOrders несёт собственные currency_id/currency_rate_bank (аналог DWH
-- www_zakaz1.VALUTA_ID/KURS_BANK), но core.F_OnlineOrders их не наследовал - воронка
-- пыталась вывести валюту через D_Customer, что для интернет-магазина даёт всегда
-- один и тот же "виртуальный" клиент (канал 11, BY) независимо от реальной страны заказа.

ALTER TABLE core.F_OnlineOrders ADD currency_id int NULL, currency_rate_bank float NULL;
GO

ALTER TABLE core.F_FbsOrders ADD currency_id int NULL, currency_rate_bank float NULL;
GO
