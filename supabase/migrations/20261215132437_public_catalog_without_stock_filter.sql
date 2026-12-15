-- Public catalog: a model stays listed while it is public and not archived, even when the shop has
-- no bag of it left (the shop can fetch it from the supplier). The shop hides it with is_public.
-- Colors are unchanged: only the colors still in stock in the shop are listed.
create or replace function public.get_public_catalog(p_slug text)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_shop public.shops;
begin
  select * into v_shop from public.shops where slug = p_slug and catalog_enabled;
  if v_shop.id is null then
    return null;
  end if;

  return jsonb_build_object(
    'shop', jsonb_build_object(
      'name', v_shop.name,
      'slug', v_shop.slug,
      'logo_path', v_shop.logo_path,
      'whatsapp_phone', v_shop.whatsapp_phone,
      'show_prices', v_shop.show_public_prices
    ),
    'products', coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', p.id,
               'name', p.name,
               'color', p.color,
               'material', p.material,
               'colors', coalesce((
                 select jsonb_agg(v.color order by v.position, v.color)
                 from public.product_variants v
                 where v.product_id = p.id
                   and v.archived_at is null
                   and exists (
                     select 1
                     from public.lots l
                     join public.receptions r on r.id = l.reception_id
                     where l.variant_id = v.id and r.status = 'active'
                       and l.qty_received - l.qty_sold - l.qty_returned > 0
                   )
               ), '[]'::jsonb),
               'description', p.description,
               'category', c.name,
               'price', case when v_shop.show_public_prices then p.suggested_price end,
               'photos', coalesce((
                 select jsonb_agg(ph.storage_path order by ph.position, ph.id)
                 from public.product_photos ph where ph.product_id = p.id
               ), '[]'::jsonb)
             )
             order by c.position nulls last, p.name)
      from public.products p
      left join public.categories c on c.id = p.category_id
      where p.shop_id = v_shop.id
        and p.is_public
        and p.archived_at is null
    ), '[]'::jsonb)
  );
end;
$$;
