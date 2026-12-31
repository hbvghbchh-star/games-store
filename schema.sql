-- GAMES STORE initial production schema (Supabase / PostgreSQL)
-- Run in Supabase SQL Editor. Then create the manager in Auth and add their UUID to public.admin_users.
create extension if not exists pgcrypto;

create table if not exists public.admin_users (
  user_id uuid primary key references auth.users(id) on delete cascade,
  email text,
  created_at timestamptz not null default now()
);

create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path=public
as $$ select exists(select 1 from public.admin_users a where a.user_id=auth.uid()) $$;

create table if not exists public.games (
  id uuid primary key default gen_random_uuid(),
  slug text unique not null,
  name text not null,
  name_en text,
  description text,
  cover_url text,
  tag text,
  sort_order integer not null default 0,
  is_active boolean not null default true,
  created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);

create table if not exists public.categories (
  id uuid primary key default gen_random_uuid(),
  name text not null, name_en text, slug text unique not null,
  sort_order integer not null default 0, is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.suppliers (
  id uuid primary key default gen_random_uuid(), name text not null,
  phone text, telegram text, notes text, is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.products (
  id uuid primary key default gen_random_uuid(),
  game_id uuid references public.games(id) on delete set null,
  category_id uuid references public.categories(id) on delete set null,
  supplier_id uuid references public.suppliers(id) on delete set null,
  slug text unique,
  name text not null, name_en text, description text, description_en text,
  category text, image_url text,
  price numeric(12,2) not null check(price >= 0), cost_price numeric(12,2) check(cost_price >= 0),
  currency text not null default 'EGP', delivery_method text not null default 'manual',
  warranty_days integer not null default 0, warranty_terms text,
  required_fields jsonb not null default '[]'::jsonb,
  is_featured boolean not null default false, is_active boolean not null default true,
  created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);

create table if not exists public.orders (
  id uuid primary key default gen_random_uuid(),
  order_number text unique not null,
  customer_name text,
  customer_phone text not null,
  notes text,
  status text not null default 'pending_availability' check(status in ('pending_availability','available','unavailable','payment_review','processing','ready_for_delivery','completed','rejected')),
  payment_status text not null default 'unpaid' check(payment_status in ('unpaid','under_review','confirmed','rejected')),
  total_amount numeric(12,2) not null default 0 check(total_amount >= 0),
  currency text not null default 'EGP', internal_notes text,
  created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);

create table if not exists public.order_items (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  product_id uuid references public.products(id) on delete set null,
  product_name text not null, quantity integer not null check(quantity > 0),
  unit_price numeric(12,2) not null check(unit_price >= 0),
  line_total numeric(12,2) not null check(line_total >= 0),
  created_at timestamptz not null default now()
);

create table if not exists public.payment_proofs (
  id uuid primary key default gen_random_uuid(), order_id uuid not null references public.orders(id) on delete cascade,
  storage_path text not null, transfer_from text not null,
  review_status text not null default 'pending' check(review_status in ('pending','approved','rejected')),
  created_at timestamptz not null default now()
);

create table if not exists public.deliveries (
  id uuid primary key default gen_random_uuid(), order_id uuid not null references public.orders(id) on delete cascade,
  delivery_text text, file_paths jsonb not null default '[]'::jsonb,
  created_at timestamptz not null default now()
);

create table if not exists public.activity_logs (
  id uuid primary key default gen_random_uuid(), actor_id uuid,
  action text not null, entity_type text, entity_id text, details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create table if not exists public.store_settings (
  key text primary key, value jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);

create index if not exists orders_order_number_idx on public.orders(order_number);
create index if not exists orders_phone_idx on public.orders(customer_phone);
create index if not exists orders_created_idx on public.orders(created_at desc);
create index if not exists products_game_idx on public.products(game_id);
create index if not exists order_items_order_idx on public.order_items(order_id);

-- Public, narrowly-scoped order creation. Prices are read from the database, not trusted from the browser.
create or replace function public.create_guest_order(p_name text, p_phone text, p_notes text, p_items jsonb)
returns jsonb language plpgsql security definer set search_path=public
as $$
declare v_order public.orders; v_item jsonb; v_product public.products; v_qty integer; v_total numeric(12,2):=0; v_number text;
begin
  if p_phone is null or length(trim(p_phone)) < 7 then raise exception 'رقم الهاتف غير صالح'; end if;
  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items)=0 or jsonb_array_length(p_items)>30 then raise exception 'السلة غير صالحة'; end if;
  v_number := 'GS-' || to_char(now(),'YYYY') || '-' || upper(substr(replace(gen_random_uuid()::text,'-',''),1,8));
  insert into public.orders(order_number,customer_name,customer_phone,notes,total_amount)
  values(v_number,nullif(trim(p_name),''),trim(p_phone),nullif(trim(p_notes),''),0) returning * into v_order;
  for v_item in select value from jsonb_array_elements(p_items) loop
    select * into v_product from public.products where id=(v_item->>'product_id')::uuid and is_active=true;
    if not found then raise exception 'أحد المنتجات لم يعد متاحاً'; end if;
    v_qty := greatest(1,least(10,coalesce((v_item->>'quantity')::integer,1)));
    insert into public.order_items(order_id,product_id,product_name,quantity,unit_price,line_total)
    values(v_order.id,v_product.id,v_product.name,v_qty,v_product.price,v_product.price*v_qty);
    v_total := v_total + v_product.price*v_qty;
  end loop;
  update public.orders set total_amount=v_total where id=v_order.id;
  insert into public.activity_logs(action,entity_type,entity_id,details)
  values('guest_order_created','order',v_order.id::text,jsonb_build_object('order_number',v_number));
  return jsonb_build_object('id',v_order.id,'order_number',v_number,'total_amount',v_total,'status','pending_availability','payment_status','unpaid');
end; $$;

-- Tracking returns only customer-safe fields after matching BOTH order number and phone.
create or replace function public.track_guest_order(p_order_number text, p_phone text)
returns jsonb language plpgsql security definer set search_path=public
as $$ declare v_order public.orders; v_items jsonb; v_delivery jsonb;
begin
  select * into v_order from public.orders where order_number=trim(p_order_number) and customer_phone=trim(p_phone);
  if not found then return null; end if;
  select coalesce(jsonb_agg(jsonb_build_object('product_name',product_name,'quantity',quantity,'unit_price',unit_price,'line_total',line_total)), '[]'::jsonb)
  into v_items from public.order_items where order_id=v_order.id;
  select coalesce(jsonb_agg(jsonb_build_object('delivery_text',delivery_text,'created_at',created_at)), '[]'::jsonb)
  into v_delivery from public.deliveries where order_id=v_order.id;
  return jsonb_build_object('id',v_order.id,'order_number',v_order.order_number,'customer_name',v_order.customer_name,
    'total_amount',v_order.total_amount,'status',v_order.status,'payment_status',v_order.payment_status,
    'created_at',v_order.created_at,'order_items',v_items,'deliveries',v_delivery);
end; $$;

create or replace function public.submit_guest_payment_proof(p_order_number text,p_phone text,p_storage_path text,p_transfer_from text)
returns boolean language plpgsql security definer set search_path=public
as $$ declare v_order public.orders;
begin
  select * into v_order from public.orders where order_number=trim(p_order_number) and customer_phone=trim(p_phone) for update;
  if not found then raise exception 'الطلب غير موجود'; end if;
  if v_order.status <> 'available' then raise exception 'لا يمكن إرسال إثبات الدفع قبل تأكيد توفر المنتج'; end if;
  insert into public.payment_proofs(order_id,storage_path,transfer_from) values(v_order.id,p_storage_path,trim(p_transfer_from));
  update public.orders set status='payment_review',payment_status='under_review' where id=v_order.id;
  insert into public.activity_logs(action,entity_type,entity_id,details)
  values('payment_proof_submitted','order',v_order.id::text,'{}'::jsonb);
  return true;
end; $$;

alter table public.admin_users enable row level security;
alter table public.games enable row level security;
alter table public.categories enable row level security;
alter table public.suppliers enable row level security;
alter table public.products enable row level security;
alter table public.orders enable row level security;
alter table public.order_items enable row level security;
alter table public.payment_proofs enable row level security;
alter table public.deliveries enable row level security;
alter table public.activity_logs enable row level security;
alter table public.store_settings enable row level security;

-- Public catalog is read-only. All writes are restricted to an explicitly allowlisted admin.
create policy "public read active games" on public.games for select using (is_active=true or public.is_admin());
create policy "admin manage games" on public.games for all using(public.is_admin()) with check(public.is_admin());
create policy "public read active categories" on public.categories for select using(is_active=true or public.is_admin());
create policy "admin manage categories" on public.categories for all using(public.is_admin()) with check(public.is_admin());
create policy "public read active products" on public.products for select using(is_active=true or public.is_admin());
create policy "admin manage products" on public.products for all using(public.is_admin()) with check(public.is_admin());
create policy "admin manage suppliers" on public.suppliers for all using(public.is_admin()) with check(public.is_admin());
create policy "admin read orders" on public.orders for select using(public.is_admin());
create policy "admin update orders" on public.orders for update using(public.is_admin()) with check(public.is_admin());
create policy "admin read order items" on public.order_items for select using(public.is_admin());
create policy "admin manage order items" on public.order_items for all using(public.is_admin()) with check(public.is_admin());
create policy "admin read payment proofs" on public.payment_proofs for select using(public.is_admin());
create policy "admin manage payment proofs" on public.payment_proofs for all using(public.is_admin()) with check(public.is_admin());
create policy "admin manage deliveries" on public.deliveries for all using(public.is_admin()) with check(public.is_admin());
create policy "admin read activity logs" on public.activity_logs for select using(public.is_admin());
create policy "admin insert activity logs" on public.activity_logs for insert with check(public.is_admin());
create policy "admin manage settings" on public.store_settings for all using(public.is_admin()) with check(public.is_admin());
create policy "admin read own admin row" on public.admin_users for select using(user_id=auth.uid());

-- RPCs are intentionally executable by anon/authenticated; they expose only limited guest-safe operations.
grant execute on function public.create_guest_order(text,text,text,jsonb) to anon, authenticated;
grant execute on function public.track_guest_order(text,text) to anon, authenticated;
grant execute on function public.submit_guest_payment_proof(text,text,text,text) to anon, authenticated;

-- Create these private buckets in Storage if they do not exist; upload policy restricts payment proof uploads.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('payment-proofs','payment-proofs',false,5242880,array['image/jpeg','image/png','image/webp'])
on conflict(id) do nothing;
create policy "guest upload payment proof" on storage.objects for insert to anon, authenticated
with check(bucket_id='payment-proofs' and (storage.extension(name) in ('jpg','jpeg','png','webp')));
create policy "admin read payment proofs files" on storage.objects for select to authenticated
using(bucket_id='payment-proofs' and public.is_admin());

-- IMPORTANT: After creating the manager account in Supabase Authentication, run:
-- insert into public.admin_users(user_id,email) values ('AUTH_USER_UUID','manager@example.com');

-- Starter catalog records (sample game pages only; add real products and verified prices yourself).
insert into public.games(slug,name,name_en,description,cover_url,tag,sort_order)
values
('pubg-mobile','PUBG Mobile','PUBG Mobile','منتجات وشحن PUBG Mobile','https://images.unsplash.com/photo-1542751371-adc38448a05e?auto=format&fit=crop&w=1200&q=85','الأكثر طلباً',1),
('free-fire','Free Fire','Free Fire','منتجات وشحن Free Fire','https://images.unsplash.com/photo-1511512578047-dfb367046420?auto=format&fit=crop&w=1200&q=85','شحن ألعاب',2),
('valorant','VALORANT','VALORANT','منتجات VALORANT','https://images.unsplash.com/photo-1547394765-185e1e68f34e?auto=format&fit=crop&w=1200&q=85','Gaming',3),
('steam','Steam','Steam','بطاقات وأكواد Steam','https://images.unsplash.com/photo-1493711662062-fa541adb3fc8?auto=format&fit=crop&w=1200&q=85','بطاقات رقمية',4)
on conflict(slug) do nothing;

-- Customers may read only the public payment-method instructions; secrets remain server-side.
create policy "public read payment methods" on public.store_settings for select using (key='payment_methods' or public.is_admin());

-- Record important order state transitions for the manager's audit trail.
create or replace function public.log_order_state_change() returns trigger
language plpgsql security definer set search_path=public
as $$
begin
  if old.status is distinct from new.status or old.payment_status is distinct from new.payment_status then
    insert into public.activity_logs(actor_id,action,entity_type,entity_id,details)
    values(auth.uid(),'order_state_changed','order',new.id::text,
      jsonb_build_object('old_status',old.status,'new_status',new.status,'old_payment_status',old.payment_status,'new_payment_status',new.payment_status));
  end if;
  new.updated_at=now();
  return new;
end; $$;
drop trigger if exists trg_order_state_change on public.orders;
create trigger trg_order_state_change before update on public.orders
for each row execute function public.log_order_state_change();
