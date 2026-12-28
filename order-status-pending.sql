-- Add the unconfirmed order status without changing saved invoices.
begin;
create or replace function public.yallaship_validate_tracking()
returns trigger language plpgsql security invoker set search_path = '' as $$
declare t jsonb; previous jsonb;
begin
  if tg_op='UPDATE' then previous:=old.document->'tracking'; end if;
  if not(new.document ? 'tracking') and previous is not null then
    new.document:=jsonb_set(new.document,'{tracking}',previous);
    return new;
  end if;
  t:=new.document->'tracking';
  if t is null then return new; end if;
  if jsonb_typeof(t)<>'object' or coalesce(t->>'status','') not in ('pending','ordered','production','ready','shipping','lebanon','delivered')
    or coalesce(t->>'method','') not in ('','sea','air')
    or length(coalesce(t->>'note',''))>2000 then
    raise exception 'Invalid order tracking details';
  end if;
  if t->>'status'='shipping' and coalesce(t->>'method','')='' then
    raise exception 'Choose sea or air shipping';
  end if;
  if coalesce(t->>'etaFrom','')<>'' then
    if t->>'etaFrom' !~ '^\d{4}-\d{2}-\d{2}$' then raise exception 'Invalid estimated delivery date'; end if;
    perform (t->>'etaFrom')::date;
  end if;
  if coalesce(t->>'etaTo','')<>'' then
    if coalesce(t->>'etaFrom','')='' or t->>'etaTo' !~ '^\d{4}-\d{2}-\d{2}$' then raise exception 'Invalid delivery date range'; end if;
    if (t->>'etaTo')::date < (t->>'etaFrom')::date then raise exception 'Invalid delivery date range'; end if;
  end if;
  t:=jsonb_build_object('status',t->>'status','method',coalesce(t->>'method',''),
    'etaFrom',coalesce(t->>'etaFrom',''),'etaTo',coalesce(t->>'etaTo',''),'note',coalesce(t->>'note',''));
  t:=t||jsonb_build_object('updatedAt',case when (previous-'updatedAt') is not distinct from t
    then coalesce(previous->>'updatedAt',now()::text) else now()::text end);
  new.document:=jsonb_set(new.document,'{tracking}',t);
  return new;
end;
$$;
notify pgrst,'reload schema';
commit;
