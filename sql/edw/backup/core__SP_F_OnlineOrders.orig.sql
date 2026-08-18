



CREATE PROCEDURE [core].[SP_F_OnlineOrders]

@step INT =-90

AS

set nocount on
set transaction isolation level read committed

declare @date date = getdate()
--@step int =-90


delete core.F_OnlineOrders where order_date>=dateadd(dd,@step,@date)
insert into core.F_OnlineOrders 
select order_date,cast(order_date as date) as date
,b.channel_id,a.customer_id,a.fullfillment_id,coalesce(c1.node_id,c2.node_id,1) as node_id
,a.zakaz_id
,a.www_number 
,a.[status]
,a.marh_avto_id
,a.klient_naim
,a.klient_tel
,a.mail
,a.saletype
,a.promocode 
,a.process_type 
,getdate()
from [raw].FOX_OnlineOrders a
left join core.D_Customer b on a.customer_id=b.customer_id
left join core.D_Node c1 on a.delivery=c1.customer_id
	 left join core.D_FullFillment c2 on a.fullfillment_id=c2.fullfillment_id
where order_date>=dateadd(dd,@step,@date)
and isnull(saletype,'') not in ('Ozon' )
and not (klient_naim = 'Kaspi Пользователь' or  klient_tel = '+77272585955' or mail like '%kaspi-pickup@markformelle.by%')
and not (klient_naim = 'Борисов-FBS WB')
and  isnull(saletype,'') not in ('Ozon','wildberries') 

delete core.F_OnlineOrderItems where zakaz_id in (select distinct zakaz_id from core.F_OnlineOrders)
insert into core.F_OnlineOrderItems 
select zakaz1_id
,a.zakaz_id
,a.model_id
,a.color_id
,c.SKU_id
,a.rej_reas
,price
,order_qty
,getdate()
from [raw].FOX_OnlineOrderItems a
inner join core.F_OnlineOrders  b on a.zakaz_id=b.zakaz_id
left join core.D_SKU c on a.model_id=c.model_id and a.color_id=c.color_id and a.size=c.size
where a.zakaz_id IN (SELECT DISTINCT zakaz_id FROM core.F_OnlineOrders )







