select p.proname as name, pg_get_functiondef(p.oid) as definition
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.proname in ('buyer_create_order','create_order','buyer_cancel_order','cancel_order','capacity_calendar','buyer_availability')
order by p.proname;
