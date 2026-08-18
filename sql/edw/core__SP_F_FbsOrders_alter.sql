


CREATE OR ALTER PROCEDURE [core].[SP_F_FbsOrders]

@step INT =-90

AS

SET NOCOUNT ON
SET TRANSACTION ISOLATION LEVEL READ COMMITTED

DECLARE @date DATE = GETDATE()
--@step INT =-90


delete core.F_FbsOrders where order_date>=dateadd(dd,@step,@date)
insert into core.F_FbsOrders (order_datetime, order_date, channel_id, customer_id, fullfillment_id, node_id, zakaz_id, www_number, [status], marh_avto_id, klient_naim, klient_tel, mail, saletype, promocode, process_type, insert_datetime, currency_id, currency_rate_bank)
select order_date,cast(order_date as date) as date
,b.channel_id,a.customer_id,a.fullfillment_id,coalesce(c1.node_id,c2.node_id,1) as node_id
,a.zakaz_id
,a.www_number
,a.[status]
,a.marh_avto_id
,a.klient_naim
,a.klient_tel
,a.mail
,case when klient_naim = 'Kaspi Пользователь' or  klient_tel = '+77272585955' or mail like '%kaspi-pickup@markformelle.by%' then 'Kaspi'
      when klient_naim = 'Борисов-FBS WB' or isnull(saletype,'')='wildberries' then 'WB'
	  when isnull(saletype,'')='Ozon' then 'Ozon' else '-' end as saletype
,a.promocode
,a.process_type
,getdate()
,a.currency_id
,a.currency_rate_bank
from [raw].FOX_OnlineOrders a
left join core.D_Customer b on a.customer_id=b.customer_id
left join core.D_Node c1 on a.delivery=c1.customer_id
	 left join core.D_FullFillment c2 on a.fullfillment_id=c2.fullfillment_id
where order_date>=dateadd(dd,@step,@date)
and (isnull(saletype,'') in ('Ozon','wildberries' )
or (klient_naim = 'Kaspi Пользователь' or  klient_tel = '+77272585955' or mail like '%kaspi-pickup@markformelle.by%')
or (klient_naim = 'Борисов-FBS WB'))


delete core.F_FbsOrderItems where zakaz_id in (select distinct zakaz_id from core.F_FbsOrders)
insert into core.F_FbsOrderItems (zakaz1_id, zakaz_id, model_id, color_id, SKU_id, rej_reas, price, order_qty, insert_datetime, [count], count_zak, first_price)
select a.zakaz1_id
,a.zakaz_id
,a.model_id
,a.color_id
,c.SKU_id
,a.rej_reas
,a.price
,a.order_qty
,getdate()
,a.[count]
,a.count_zak
,a.first_price
from [raw].FOX_OnlineOrderItems a
inner join core.F_FbsOrders  b on a.zakaz_id=b.zakaz_id
left join core.D_SKU c on a.model_id=c.model_id and a.color_id=c.color_id and a.size=c.size
where a.zakaz_id IN (SELECT DISTINCT zakaz_id FROM core.F_FbsOrders )




GO
