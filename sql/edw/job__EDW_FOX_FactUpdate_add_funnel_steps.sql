-- Встраивание расчёта воронки в джоб EDW_FOX_FactUpdate, сразу после шага 14
-- (core.SP_F_OnlineSales/FbsSales) - воронке нужны их результаты (lvl=90).
-- Все существующие шаги используют on_success_action=3 (следующий шаг),
-- on_fail_action=2 (прервать джоб) - без явных ссылок на step_id, поэтому
-- вставка через sp_add_jobstep с существующим @step_id безопасно
-- переномерует последующие шаги (стандартное поведение SQL Server Agent).
-- @d - тот же паттерн инкремента, что и в соседних шагах 13/14 (-90 дней в будни,
-- -7 по субботам/воскресеньям - см. datepart(dw,...)<=6).

USE msdb;
GO

EXEC sp_add_jobstep
    @job_name = N'EDW_FOX_FactUpdate',
    @step_name = N'core.SP_F_EcommerceOrderFunnel and core.SP_F_FbsOrderFunnel',
    @step_id = 15,
    @subsystem = N'TSQL',
    @database_name = N'EDW',
    @command = N'declare @d int = (select iif(datepart(dw,getdate())<=6,-7,-90))

exec core.SP_F_EcommerceOrderFunnel @d
exec core.SP_F_FbsOrderFunnel @d',
    @on_success_action = 3,
    @on_fail_action = 2,
    @retry_attempts = 0,
    @retry_interval = 0;
GO

EXEC sp_add_jobstep
    @job_name = N'EDW_FOX_FactUpdate',
    @step_name = N'mart.SP_F_EcommerceOrderFunnel and mart.SP_F_FbsOrderFunnel',
    @step_id = 16,
    @subsystem = N'TSQL',
    @database_name = N'EDW',
    @command = N'declare @d int = (select iif(datepart(dw,getdate())<=6,-7,-90))

exec mart.SP_F_EcommerceOrderFunnel @d
exec mart.SP_F_FbsOrderFunnel @d',
    @on_success_action = 3,
    @on_fail_action = 2,
    @retry_attempts = 0,
    @retry_interval = 0;
GO
