-- Multiple CBM rates in one invoice. Existing invoices are not changed.
begin;
create or replace function public.yallaship_validate_shipments()
returns trigger language plpgsql security invoker set search_path = '' as $$
declare line jsonb;
begin
  if new.document->>'invoiceType'<>'shipping' then return new; end if;
  if tg_op='UPDATE' and jsonb_typeof(old.document->'shipments')='array' then
    if jsonb_array_length(old.document->'shipments')>1 and not(new.document ? 'shipments') then
      raise exception 'Invoice has multiple shipping lines. Refresh the app before saving.';
    end if;
  end if;
  if not(new.document ? 'shipments') then return new; end if;
  if jsonb_typeof(new.document->'shipments')<>'array' then raise exception 'Invalid shipping lines'; end if;
  if jsonb_array_length(new.document->'shipments') not between 1 and 100 then raise exception 'Add between 1 and 100 shipping lines'; end if;
  for line in select * from jsonb_array_elements(new.document->'shipments') loop
    if jsonb_typeof(line)<>'object' or not(line ?& array['description','cbm','rate']) then
      raise exception 'Invalid shipping line details';
    end if;
  end loop;
  return new;
end;
$$;
revoke all on function public.yallaship_validate_shipments() from public,anon;
create trigger yallaship_validate_shipments before insert or update of document on public.invoices
  for each row execute function public.yallaship_validate_shipments();

create or replace function yallaship_private.customer_orders(p_token text,p_offset integer)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare c public.customers%rowtype; result jsonb; total bigint;
begin
  if p_token is null or p_token !~ '^[a-f0-9]{64}$' or p_offset<0 or p_offset>100000 then return null; end if;
  select * into c from public.customers where share_token=p_token and share_enabled;
  if not found then return null; end if;
  select count(*) into total from public.invoices i where i.owner_id=c.owner_id
    and public.yallaship_customer_key(i.document->>'buyer')=c.name_key;
  select coalesce(jsonb_agg(x.payload order by x.created_at desc,x.id),'[]'::jsonb) into result from (
    select i.id,i.created_at,jsonb_build_object(
      'invoiceNo',i.invoice_no,'date',i.document->>'date',
      'invoiceType',coalesce(i.document->>'invoiceType','commercial'),
      'tracking',jsonb_build_object('status',coalesce(i.document#>>'{tracking,status}','ordered'),
        'method',coalesce(i.document#>>'{tracking,method}',''),
        'etaFrom',coalesce(i.document#>>'{tracking,etaFrom}',''),
        'etaTo',coalesce(i.document#>>'{tracking,etaTo}',''),
        'note',coalesce(i.document#>>'{tracking,note}',''),
        'updatedAt',i.document#>>'{tracking,updatedAt}'),
      'shipment',case when i.document->>'invoiceType'='shipping' then jsonb_build_object(
        'description',i.document#>>'{shipment,description}','cartons',i.document#>>'{shipment,cartons}',
        'cbm',i.document#>>'{shipment,cbm}','weightKg',i.document#>>'{shipment,weightKg}') else null end,
      'shipments',case when i.document->>'invoiceType'='shipping' then (
        select coalesce(jsonb_agg(jsonb_build_object('description',cargo->>'description',
          'cartons',cargo->>'cartons','cbm',cargo->>'cbm','weightKg',cargo->>'weightKg') order by position),'[]'::jsonb)
        from jsonb_array_elements(case when jsonb_typeof(i.document->'shipments')='array'
          then i.document->'shipments' else jsonb_build_array(coalesce(i.document->'shipment','{}'::jsonb)) end)
          with ordinality as rows(cargo,position)
      ) else null end,
      'items',case when i.document->>'invoiceType'='shipping' then '[]'::jsonb else (
        select coalesce(jsonb_agg(jsonb_build_object('name',item->>'name','details',item->>'details',
          'qty',item->>'qty','unit',item->>'unit')),'[]'::jsonb)
        from jsonb_array_elements(i.document->'items') item) end
    ) payload from public.invoices i where i.owner_id=c.owner_id
    and public.yallaship_customer_key(i.document->>'buyer')=c.name_key
    order by i.created_at desc,i.id limit 50 offset p_offset
  )x;
  return jsonb_build_object('customerName',c.name,'invoices',result,'total',total,'hasMore',p_offset+50<total);
end;
$$;
notify pgrst,'reload schema';
commit;
