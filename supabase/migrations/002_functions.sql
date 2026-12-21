-- 002_functions.sql
-- Helper functions + business RPCs. Review before applying.

-- Helper: current profile
create or replace function public.current_profile()
returns public.profiles
language sql stable security definer set search_path = public
as $$
  select p.* from public.profiles p where p.id = auth.uid() limit 1;
$$;

create or replace function public.current_role()
returns text
language sql stable security definer set search_path = public
as $$
  select r.name from public.profiles p join public.roles r on r.id = p.role_id where p.id = auth.uid() limit 1;
$$;

create or replace function public.current_branch_id()
returns uuid
language sql stable security definer set search_path = public
as $$
  select p.branch_id from public.profiles p where p.id = auth.uid() limit 1;
$$;

create or replace function public.is_superadmin()
returns boolean
language sql stable security definer set search_path = public
as $$
  select exists (
    select 1 from public.profiles p join public.roles r on r.id = p.role_id
    where p.id = auth.uid() and r.name = 'superadmin' and p.is_active = true
  );
$$;

create or replace function public.has_role(role_names text[])
returns boolean
language sql stable security definer set search_path = public
as $$
  select exists (
    select 1 from public.profiles p join public.roles r on r.id = p.role_id
    where p.id = auth.uid() and p.is_active = true and r.name = any(role_names)
  );
$$;

-- Audit helper
create or replace function public.log_audit(
  p_action text, p_entity_type text, p_entity_id uuid,
  p_branch_id uuid default null, p_old jsonb default null, p_new jsonb default null
) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_org uuid;
  v_actor uuid;
begin
  select organization_id, id into v_org, v_actor from public.profiles where id = auth.uid();
  insert into public.audit_logs(organization_id, branch_id, actor_profile_id, action, entity_type, entity_id, old_data, new_data)
  values (v_org, p_branch_id, v_actor, p_action, p_entity_type, p_entity_id, p_old, p_new);
end; $$;

-- Generate unique 5-digit code for active orders in a branch
create or replace function public.generate_order_code(p_branch_id uuid)
returns char(5)
language plpgsql security definer set search_path = public as $$
declare
  v_code char(5);
  v_try int := 0;
begin
  loop
    v_try := v_try + 1;
    v_code := lpad((floor(random() * 100000))::int::text, 5, '0');
    exit when not exists (
      select 1 from public.orders o
      where o.branch_id = p_branch_id and o.order_code = v_code
        and o.status in ('new','preparing','ready','served','payment_pending')
    );
    if v_try > 50 then
      raise exception 'Unable to generate unique order code';
    end if;
  end loop;
  return v_code;
end; $$;

-- Resolve QR token to branch/table (for public menu)
create or replace function public.resolve_table_by_token(p_token text)
returns table(branch_id uuid, table_id uuid, table_number int, branch_name text)
language sql security definer set search_path = public as $$
  select t.branch_id, t.id as table_id, t.table_number, b.name as branch_name
  from public.qr_codes q
  join public.tables t on t.id = q.table_id
  join public.branches b on b.id = t.branch_id
  where q.token = p_token and q.is_active = true and t.is_active = true and b.is_active = true
  limit 1;
$$;

-- Public menu items for a branch
create or replace function public.get_public_menu(p_branch_id uuid)
returns table(
  menu_item_id uuid, category_id uuid, category_name text, name text, description text,
  image_url text, price numeric, is_available boolean, sort_order int
)
language sql security definer set search_path = public as $$
  select mi.id, c.id, c.name, mi.name, mi.description, mi.image_url,
         coalesce(bmi.price_override, mi.base_price) as price,
         bmi.is_available, c.sort_order
  from public.branch_menu_items bmi
  join public.menu_items mi on mi.id = bmi.menu_item_id
  left join public.categories c on c.id = mi.category_id
  where bmi.branch_id = p_branch_id and mi.is_active = true and (c.is_active is null or c.is_active = true)
  order by c.sort_order nulls last, mi.name;
$$;

-- Create public order (QR). p_items: [{menu_item_id, quantity, note}]
create or replace function public.create_public_order(
  p_table_token text,
  p_items jsonb,
  p_customer_note text default null
) returns table(order_id uuid, order_code char(5), total numeric)
language plpgsql security definer set search_path = public as $$
declare
  v_branch_id uuid;
  v_table_id uuid;
  v_order_id uuid;
  v_code char(5);
  v_subtotal numeric(12,2) := 0;
  v_item jsonb;
  v_qty int;
  v_menu_item_id uuid;
  v_name text;
  v_price numeric(12,2);
  v_line numeric(12,2);
begin
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then
    raise exception 'Order items required';
  end if;

  select r.branch_id, r.table_id into v_branch_id, v_table_id
  from public.resolve_table_by_token(p_table_token) r;
  if v_branch_id is null then
    raise exception 'Invalid or inactive table token';
  end if;

  v_code := public.generate_order_code(v_branch_id);

  insert into public.orders(branch_id, table_id, order_code, status, customer_note, source)
  values (v_branch_id, v_table_id, v_code, 'new', p_customer_note, 'qr')
  returning id into v_order_id;

  for v_item in select * from jsonb_array_elements(p_items)
  loop
    v_menu_item_id := (v_item->>'menu_item_id')::uuid;
    v_qty := coalesce((v_item->>'quantity')::int, 0);
    if v_qty <= 0 or v_qty > 99 then
      raise exception 'Invalid quantity';
    end if;

    select mi.name, coalesce(bmi.price_override, mi.base_price)
      into v_name, v_price
    from public.branch_menu_items bmi
    join public.menu_items mi on mi.id = bmi.menu_item_id
    where bmi.branch_id = v_branch_id and bmi.menu_item_id = v_menu_item_id
      and bmi.is_available = true and mi.is_active = true
    for update of bmi;

    if v_name is null then
      raise exception 'Menu item not available';
    end if;

    v_line := v_price * v_qty;
    v_subtotal := v_subtotal + v_line;

    insert into public.order_items(order_id, menu_item_id, name_snapshot, unit_price, quantity, note, line_total)
    values (v_order_id, v_menu_item_id, v_name, v_price, v_qty, nullif(v_item->>'note',''), v_line);
  end loop;

  update public.orders
    set subtotal = v_subtotal, discount = 0, total = v_subtotal
  where id = v_order_id;

  insert into public.order_status_history(order_id, branch_id, from_status, to_status, changed_by)
  values (v_order_id, v_branch_id, null, 'new', null);

  return query select v_order_id, v_code, v_subtotal;
end; $$;

-- Kitchen/cashier/admin status update with checks
create or replace function public.update_order_status(p_order_id uuid, p_new_status order_status)
returns void
language plpgsql security definer set search_path = public as $$
declare
  v_order public.orders%rowtype;
  v_role text;
  v_branch uuid;
begin
  v_role := public.current_role();
  v_branch := public.current_branch_id();
  if v_role is null then raise exception 'Not authenticated'; end if;

  select * into v_order from public.orders where id = p_order_id for update;
  if not found then raise exception 'Order not found'; end if;
  if not (public.is_superadmin() or v_order.branch_id = v_branch) then
    raise exception 'Access denied';
  end if;

  -- role transition rules (MVP)
  if v_role = 'kitchen' and p_new_status not in ('preparing','ready') then
    raise exception 'Kitchen cannot set this status';
  end if;
  if v_role = 'cashier' and p_new_status not in ('served','payment_pending','cancelled') then
    raise exception 'Cashier cannot set this status';
  end if;
  if v_role = 'admin' and p_new_status not in ('new','preparing','ready','served','payment_pending','cancelled') then
    raise exception 'Admin cannot set this status';
  end if;
  if v_order.status in ('paid','closed') then
    raise exception 'Closed order cannot be changed';
  end if;

  update public.orders set status = p_new_status,
    closed_at = case when p_new_status in ('cancelled') then now() else closed_at end
  where id = p_order_id;

  insert into public.order_status_history(order_id, branch_id, from_status, to_status, changed_by)
  values (v_order.id, v_order.branch_id, v_order.status, p_new_status, auth.uid());

  perform public.log_audit('order.status_change','order', v_order.id, v_order.branch_id,
    jsonb_build_object('status', v_order.status), jsonb_build_object('status', p_new_status));
end; $$;

-- Find active order by 5-digit code for cashier/admin
create or replace function public.find_order_by_code(p_code char(5))
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_role text; v_branch uuid; v_order_id uuid;
begin
  v_role := public.current_role();
  v_branch := public.current_branch_id();
  if v_role not in ('cashier','admin','superadmin') then raise exception 'Access denied'; end if;

  select o.id into v_order_id
  from public.orders o
  where o.order_code = p_code
    and (public.is_superadmin() or o.branch_id = v_branch)
    and o.status in ('new','preparing','ready','served','payment_pending')
  order by o.created_at desc limit 1;

  if v_order_id is null then return null; end if;

  return (
    select jsonb_build_object(
      'order', to_jsonb(o),
      'items', coalesce((select jsonb_agg(to_jsonb(i)) from public.order_items i where i.order_id = o.id), '[]'::jsonb),
      'table', to_jsonb(t)
    )
    from public.orders o left join public.tables t on t.id = o.table_id
    where o.id = v_order_id
  );
end; $$;

-- Atomic payment close
create or replace function public.close_order_payment(
  p_order_id uuid,
  p_method payment_method,
  p_amount numeric default null,
  p_reference text default null,
  p_cash_register_id uuid default null
) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_order public.orders%rowtype;
  v_role text; v_branch uuid; v_payment_id uuid; v_amount numeric(12,2);
begin
  v_role := public.current_role();
  v_branch := public.current_branch_id();
  if v_role not in ('cashier','admin','superadmin') then raise exception 'Access denied'; end if;

  select * into v_order from public.orders where id = p_order_id for update;
  if not found then raise exception 'Order not found'; end if;
  if not (public.is_superadmin() or v_order.branch_id = v_branch) then raise exception 'Access denied'; end if;
  if v_order.status in ('paid','closed','cancelled') then raise exception 'Order already closed'; end if;
  if exists (select 1 from public.payments p where p.order_id = v_order.id and p.status = 'paid') then
    raise exception 'Order already paid';
  end if;

  v_amount := coalesce(p_amount, v_order.total);
  if v_amount <> v_order.total then raise exception 'Amount must match order total'; end if;

  insert into public.payments(order_id, branch_id, cashier_id, cash_register_id, method, amount, status, reference)
  values (v_order.id, v_order.branch_id, auth.uid(), p_cash_register_id, p_method, v_amount, 'paid', p_reference)
  returning id into v_payment_id;

  insert into public.transactions(branch_id, cash_register_id, type, category, amount, description, related_payment_id, created_by)
  values (v_order.branch_id, p_cash_register_id, 'income', 'order_payment', v_amount,
    'Order ' || v_order.order_code || ' payment', v_payment_id, auth.uid());

  update public.orders set status = 'paid', closed_at = now() where id = v_order.id;

  insert into public.order_status_history(order_id, branch_id, from_status, to_status, changed_by)
  values (v_order.id, v_order.branch_id, v_order.status, 'paid', auth.uid());

  perform public.log_audit('order.paid','order', v_order.id, v_order.branch_id,
    jsonb_build_object('status', v_order.status), jsonb_build_object('status','paid','payment_id',v_payment_id,'amount',v_amount));

  return v_payment_id;
end; $$;

-- Employee request review
create or replace function public.review_employee_request(
  p_request_id uuid, p_decision request_status, p_note text default null
) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_req public.employee_requests%rowtype;
  v_employee_id uuid;
begin
  if not public.is_superadmin() then raise exception 'Access denied'; end if;
  if p_decision not in ('approved','rejected') then raise exception 'Invalid decision'; end if;

  select * into v_req from public.employee_requests where id = p_request_id for update;
  if not found then raise exception 'Request not found'; end if;
  if v_req.status <> 'pending' then raise exception 'Request already reviewed'; end if;

  if p_decision = 'approved' then
    insert into public.employee_records(branch_id, first_name, last_name, phone, photo_url, position, salary, bio, status)
    values (v_req.branch_id, v_req.first_name, v_req.last_name, v_req.phone, v_req.photo_url, v_req.position, v_req.salary, v_req.bio, 'active')
    returning id into v_employee_id;
  end if;

  update public.employee_requests
    set status = p_decision, reviewed_by = auth.uid(), reviewed_at = now(), review_note = p_note, created_employee_id = v_employee_id
  where id = p_request_id;

  perform public.log_audit('employee_request.review','employee_request', p_request_id, v_req.branch_id,
    jsonb_build_object('status','pending'), jsonb_build_object('status',p_decision,'employee_id',v_employee_id));

  return v_employee_id;
end; $$;
