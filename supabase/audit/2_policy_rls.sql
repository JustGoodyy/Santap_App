select t.tablename, t.rowsecurity as rls_aktif, p.policyname, p.cmd, p.roles::text as roles, p.qual, p.with_check
from pg_tables t
left join pg_policies p on p.schemaname = t.schemaname and p.tablename = t.tablename
where t.schemaname = 'public'
order by t.tablename, p.policyname;
