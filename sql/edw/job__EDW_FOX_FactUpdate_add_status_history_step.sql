-- Этап 5, доп. правка: core.SP_F_OnlineOrderStatusHistory не была встроена в джоб
-- при первоначальной вставке шагов 15/16 (core/mart funnel) - обнаружено при первой
-- сверке (Этап 6): уровни 2/3/4/6/7 воронки строятся по MIN(event_datetime) из этой
-- таблицы, а без инкрементального обновления её данные замирают на момент
-- первичной заливки. Добавляем шаг перед core.SP_F_EcommerceOrderFunnel/FbsOrderFunnel
-- (текущий шаг 15) - существующие шаги 15+ переномеруются на +1 (тот же безопасный
-- механизм sp_add_jobstep, что и раньше).

USE msdb;
GO

EXEC sp_add_jobstep
    @job_name = N'EDW_FOX_FactUpdate',
    @step_name = N'core.SP_F_OnlineOrderStatusHistory',
    @step_id = 15,
    @subsystem = N'TSQL',
    @database_name = N'EDW',
    @command = N'declare @d int = (select iif(datepart(dw,getdate())<=6,-7,-90))

exec core.SP_F_OnlineOrderStatusHistory @d',
    @on_success_action = 3,
    @on_fail_action = 2,
    @retry_attempts = 0,
    @retry_interval = 0;
GO
