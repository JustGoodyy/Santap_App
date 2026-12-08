begin;

create or replace function public.produksi_rekap(p_tgl date)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if coalesce(public.my_role(), '') not in ('Admin', 'Produksi') then
    raise exception 'Akses ditolak untuk peran Anda.' using errcode = '42501';
  end if;
  return (
    with orders_for_day as materialized (
      select id, kode, status, porsi from public.orders
      where tgl = p_tgl and is_simulated is not true
    ), confirmed as (
      select * from orders_for_day where status in (
        'Pesanan Dikonfirmasi','Masuk Jadwal Produksi','Sedang Diantar','Pengantaran Tertunda','Selesai'
      )
    ), menus as (
      select i.menu_nama as menu, sum(i.qty) as porsi
      from public.order_items i join confirmed c on c.id = i.order_id group by i.menu_nama
    ), notes as (
      select lower(trim(n.catatan)) as catatan, max(n.kategori) as kategori,
             count(*) as jumlah, string_agg(c.kode, ', ' order by c.kode) as kode
      from public.order_notes n join confirmed c on c.id = n.order_id group by lower(trim(n.catatan))
    )
    select jsonb_build_object(
      'tgl', p_tgl, 'pesanan', count(*), 'porsi', coalesce(sum(c.porsi), 0),
      'belum_lunas', (select count(*) from orders_for_day where status = 'Menunggu Pembayaran'),
      'menu', coalesce((select jsonb_agg(m order by m.porsi desc, m.menu) from menus m), '[]'::jsonb),
      'catatan', coalesce((select jsonb_agg(n order by n.jumlah desc, n.catatan) from notes n), '[]'::jsonb)
    ) from confirmed c
  );
end $$;
revoke all on function public.produksi_rekap(date) from public, anon;
grant execute on function public.produksi_rekap(date) to authenticated;

create or replace function public.produksi_orders()
returns table(id uuid, kode text, tgl date, jam time, status text, progres text,
              porsi integer, items jsonb, catatan jsonb)
language plpgsql stable security definer set search_path = '' as $$
begin
  if coalesce(public.my_role(), '') not in ('Admin','Produksi') then
    raise exception 'Akses ditolak untuk peran Anda.' using errcode = '42501';
  end if;
  return query
    select o.id, o.kode, o.tgl, o.jam, o.status, o.progres, o.porsi,
      coalesce((select jsonb_agg(jsonb_build_object('menu', i.menu_nama, 'qty', i.qty))
                from public.order_items i where i.order_id = o.id), '[]'::jsonb),
      coalesce((select jsonb_agg(n.catatan) from public.order_notes n
                where n.order_id = o.id), '[]'::jsonb)
    from public.orders o
    where o.is_simulated is not true and not o.siap
      and o.status in ('Pesanan Dikonfirmasi','Masuk Jadwal Produksi')
    order by o.tgl, o.jam, o.kode;
end $$;
revoke all on function public.produksi_orders() from public, anon;
grant execute on function public.produksi_orders() to authenticated;

commit;
