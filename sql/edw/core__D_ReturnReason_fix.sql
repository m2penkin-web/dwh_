-- Приведение core.D_ReturnReason к полному списку причин отмен из DWH.dbo.[Причины отмен].
-- Было 9 строк (1..9), в DWH их 12 (0,1..11); строка 8 в EDW имела иной смысл ("Комментарий
-- клиента на сайте" вместо "Отмена в ЛК"), строка 5 содержала опечатку.
-- 129 094 строк core.F_OnlineOrderItems сейчас ссылаются на rej_reas=8 — их подпись изменится.

ALTER TABLE core.D_ReturnReason ALTER COLUMN rej varchar(60) NOT NULL;
GO

UPDATE core.D_ReturnReason SET rej = N'Несоответствие ожиданиям' WHERE rej_reas = 5;
UPDATE core.D_ReturnReason SET rej = N'Отмена в ЛК' WHERE rej_reas = 8;

INSERT INTO core.D_ReturnReason (rej_reas, rej) VALUES
    (0,  N'Не указано'),
    (10, N'Отмена на кассе'),
    (11, N'Нет на остатке (Если по 1С остаток 0)');
GO
