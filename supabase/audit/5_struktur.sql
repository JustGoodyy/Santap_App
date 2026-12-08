select table_name, column_name, is_nullable, column_default
from information_schema.columns
where table_schema = 'public' and table_name in ('orders', 'order_events', 'wa_outbox')
order by table_name, ordinal_position;
