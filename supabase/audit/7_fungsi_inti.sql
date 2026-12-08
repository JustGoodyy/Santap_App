select p.proname as name, pg_get_functiondef(p.oid) as definition
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.proname in ('_place_order', 'trg_order_status', 'trg_wa_dispatch', 'trg_orders_paid', 'my_role', 'today_wib')
order by p.proname;
