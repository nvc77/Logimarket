-- GIAI ĐOẠN 8: thời hạn khiếu nại, tiền về chưa khớp, giới hạn tốc độ, đồng ý điều khoản, xuất/xoá dữ liệu cá nhân. Chạy sau phase7.sql.

-- ===== Cài đặt + thời hạn khiếu nại =====
create table app_settings(key text primary key, value text not null);
insert into app_settings values ('dispute_window_days','7');
alter table app_settings enable row level security;
create policy p_settings on app_settings for select using (true);
create function admin_set_setting(p_key text, p_value text) returns void language plpgsql security definer set search_path=public as $$
begin
  if not is_admin() then raise exception 'Chỉ quản trị viên'; end if;
  if p_key<>'dispute_window_days' or p_value is null or p_value !~ '^[0-9]{1,2}$' then raise exception 'Cài đặt không hợp lệ'; end if;
  if p_value::int not between 1 and 90 then raise exception 'Thời hạn phải từ 1 đến 90 ngày'; end if;
  update app_settings set value=p_value where key=p_key;
end$$;

alter table orders add column done_at timestamptz;
update orders set done_at=created_at where status='done' and done_at is null;
create function t_done_at() returns trigger language plpgsql as $$
begin if new.status='done' and old.status is distinct from 'done' then new.done_at:=now(); end if; return new; end$$;
create trigger order_done_at before update of status on orders for each row execute function t_done_at();

create or replace function open_dispute(p_order uuid, p_reason text) returns uuid language plpgsql security definer set search_path=public as $$
declare o orders; d uuid; r record; other uuid;
begin
  select * into o from orders where id=p_order;
  if o.id is null or (auth.uid() is distinct from o.shipper_id and auth.uid() is distinct from o.carrier_id) then raise exception 'Bạn không thuộc đơn này'; end if;
  if o.status not in ('assigned','transit','done') then raise exception 'Chỉ khiếu nại được đơn đã chọn xe'; end if;
  if o.status='done' and o.done_at is not null
     and o.done_at < now() - make_interval(days => coalesce((select value::int from app_settings where key='dispute_window_days'),7))
    then raise exception 'Đã quá thời hạn khiếu nại sau khi giao hàng'; end if;
  if char_length(trim(coalesce(p_reason,'')))<10 then raise exception 'Hãy mô tả lý do (ít nhất 10 ký tự)'; end if;
  if exists(select 1 from disputes where order_id=p_order and status='open') then raise exception 'Đơn đã có khiếu nại đang xử lý'; end if;
  insert into disputes(order_id,opener_id,reason) values(p_order,auth.uid(),left(trim(p_reason),1000)) returning id into d;
  other := case when auth.uid()=o.shipper_id then o.carrier_id else o.shipper_id end;
  if other is not null then perform push_notify(other,'Đơn '||o.code||' có khiếu nại','Mở app để xem và phản hồi'); end if;
  for r in select id from profiles where role='admin' loop perform push_notify(r.id,'Khiếu nại mới: đơn '||o.code,left(trim(p_reason),80)); end loop;
  return d;
end$$;

-- ===== Tiền về nhưng không khớp (thiếu tiền, đơn đã huỷ, sai mã...) =====
create table unmatched_payments(id bigint generated always as identity primary key, provider text, gw_code bigint, ref text,
  amount numeric, raw jsonb, created_at timestamptz not null default now(), handled boolean not null default false, note text);
alter table unmatched_payments enable row level security;
create policy p_unm on unmatched_payments for select using (is_admin());
create function gateway_record(p_provider text, p_gw_code bigint, p_ref text, p_amount numeric, p_raw jsonb) returns text language plpgsql security definer set search_path=public as $$
begin
  if gateway_mark_paid(p_gw_code,p_ref,p_amount) then return 'paid'; end if;
  if exists(select 1 from payments where status='paid' and ((p_gw_code is not null and gw_code=p_gw_code) or (p_ref is not null and ref_code=p_ref)))
    then return 'duplicate'; end if;   -- webhook gửi lặp: bỏ qua
  insert into unmatched_payments(provider,gw_code,ref,amount,raw) values(p_provider,p_gw_code,p_ref,p_amount,p_raw);
  return 'unmatched';
end$$;
revoke all on function gateway_record(text,bigint,text,numeric,jsonb) from public, anon, authenticated;
grant execute on function gateway_record(text,bigint,text,numeric,jsonb) to service_role;
create function admin_handle_unmatched(p_id bigint, p_note text) returns void language plpgsql security definer set search_path=public as $$
begin
  if not is_admin() then raise exception 'Chỉ quản trị viên'; end if;
  update unmatched_payments set handled=true, note=p_note where id=p_id;
end$$;

-- ===== Giới hạn tốc độ cho Edge Functions =====
create table rate_limits(key text primary key, window_start timestamptz not null, n int not null);
alter table rate_limits enable row level security;   -- không có policy: chỉ hàm bên dưới truy cập
create function rate_limit_hit(p_key text, p_max int, p_seconds int) returns boolean language plpgsql security definer set search_path=public as $$
declare r rate_limits;
begin
  insert into rate_limits(key,window_start,n) values(p_key,now(),1)
  on conflict(key) do update set
    window_start=case when rate_limits.window_start < now()-make_interval(secs=>p_seconds) then now() else rate_limits.window_start end,
    n=case when rate_limits.window_start < now()-make_interval(secs=>p_seconds) then 1 else rate_limits.n+1 end
  returning * into r;
  return r.n<=p_max;   -- true = còn được phép
end$$;
revoke all on function rate_limit_hit(text,int,int) from public, anon, authenticated;
grant execute on function rate_limit_hit(text,int,int) to service_role;

-- ===== Đồng ý điều khoản =====
create table consents(id bigint generated always as identity primary key, user_id uuid not null references profiles on delete cascade,
  doc text not null, version text not null, accepted_at timestamptz not null default now());
alter table consents enable row level security;
create policy p_consent on consents for select using (user_id=auth.uid() or is_admin());
create or replace function handle_new_user() returns trigger language plpgsql security definer set search_path=public as $$
declare r user_role := (case when new.raw_user_meta_data->>'role'='carrier' then 'carrier' else 'shipper' end)::user_role;
begin
  insert into profiles(id,role,full_name,phone,tax_code,vehicle_plate) values(new.id,r,
    coalesce(new.raw_user_meta_data->>'full_name',''),new.raw_user_meta_data->>'phone',
    new.raw_user_meta_data->>'tax_code',upper(new.raw_user_meta_data->>'vehicle_plate'));
  if r='carrier' then insert into subscriptions(carrier_id) values(new.id); end if;
  if new.raw_user_meta_data->>'terms_version' is not null then
    insert into consents(user_id,doc,version) values(new.id,'terms+privacy',new.raw_user_meta_data->>'terms_version'); end if;
  return new;
end$$;

-- profile_guard: cho phép người dùng XOÁ (đặt null) tax_name khi ẩn danh hoá; không cho tự đặt giá trị mới
create or replace function profile_guard() returns trigger language plpgsql as $$
declare priv boolean := coalesce(auth.role(),'service_role')='service_role' or is_admin(); ok boolean;
begin
  if not priv then
    if tg_op='UPDATE' then
      new.role:=old.role; new.manual_verify:=old.manual_verify; new.manual_note:=old.manual_note;
      new.tax_name:=case when new.tax_name is null then null else old.tax_name end;
      new.tax_checked:=case when new.tax_code is distinct from old.tax_code then false else old.tax_checked end;
    else new.tax_checked:=false; new.tax_name:=null; new.manual_verify:=null; new.manual_note:=null; end if;
  end if;
  if new.role='carrier' then
    ok := coalesce(new.phone ~ '^(0|\+84)[0-9]{9}$' and new.tax_code ~ '^[0-9]{10}(-[0-9]{3})?$'
          and new.vehicle_plate ~ '^[0-9]{2}[A-Z]{1,2}-?[0-9]{4,6}(\.[0-9]{2})?$', false);
    new.verify_status := (case when not ok then 'rejected' when new.tax_checked then 'verified' else 'pending' end)::verify_status;
    new.verify_note := case when not ok then 'SĐT, MST hoặc biển số sai định dạng' when new.tax_checked then 'Đã xác minh MST: '||coalesce(new.tax_name,'') else 'Chờ tra cứu MST' end;
  elsif new.role='shipper' then
    new.verify_status := (case when coalesce(new.phone ~ '^(0|\+84)[0-9]{9}$',false) then 'verified' else 'pending' end)::verify_status;
  else new.verify_status:='verified'; end if;
  if new.manual_verify is not null then
    new.verify_status:=new.manual_verify; new.verify_note:='Quản trị viên: '||coalesce(new.manual_note,'');
  end if;
  return new;
end$$;

-- ===== Quyền của chủ thể dữ liệu: xuất và xoá (ẩn danh hoá) =====
create function export_my_data() returns json language plpgsql stable security definer set search_path=public as $$
declare me uuid := auth.uid();
begin
  if me is null then raise exception 'Chưa đăng nhập'; end if;
  return json_build_object('exported_at',now(),
    'profile',(select to_json(p) from profiles p where p.id=me),
    'orders',(select coalesce(json_agg(o),'[]'::json) from orders o where o.shipper_id=me or o.carrier_id=me),
    'bids',(select coalesce(json_agg(b),'[]'::json) from bids b where b.carrier_id=me),
    'payments',(select coalesce(json_agg(x),'[]'::json) from payments x where x.payer_id=me),
    'refunds',(select coalesce(json_agg(r),'[]'::json) from refunds r where r.payer_id=me),
    'ledger',(select coalesce(json_agg(l),'[]'::json) from ledger l where l.user_id=me),
    'reviews_given',(select coalesce(json_agg(v),'[]'::json) from reviews v where v.reviewer_id=me),
    'reviews_received',(select coalesce(json_agg(v),'[]'::json) from reviews v where v.reviewee_id=me),
    'consents',(select coalesce(json_agg(c),'[]'::json) from consents c where c.user_id=me),
    'gps_points',(select coalesce(json_agg(g),'[]'::json) from gps_points g where g.carrier_id=me),
    'warehouses',(select coalesce(json_agg(w),'[]'::json) from warehouses w where w.owner_id=me));
end$$;

-- Giữ lại bản ghi giao dịch (cần cho kế toán/đối soát), xoá thông tin định danh. Hàm Edge delete-account sau đó khoá đăng nhập.
create function anonymize_my_account() returns void language plpgsql security definer set search_path=public as $$
declare me uuid := auth.uid();
begin
  if me is null then raise exception 'Chưa đăng nhập'; end if;
  if exists(select 1 from profiles where id=me and role='admin') then raise exception 'Không áp dụng cho quản trị viên'; end if;
  if exists(select 1 from orders where (shipper_id=me or carrier_id=me) and status in ('open','assigned','transit'))
    then raise exception 'Còn đơn đang xử lý: hãy hoàn tất hoặc huỷ trước khi xoá tài khoản'; end if;
  if exists(select 1 from disputes d join orders o on o.id=d.order_id where d.status='open' and (o.shipper_id=me or o.carrier_id=me))
    then raise exception 'Còn khiếu nại đang xử lý'; end if;
  if exists(select 1 from refunds where payer_id=me and status='pending') then raise exception 'Còn khoản hoàn tiền đang chờ'; end if;
  if coalesce((select sum(amount) from ledger where user_id=me),0)<>0 then raise exception 'Còn công nợ với sàn: cần đối soát trước khi xoá tài khoản'; end if;
  delete from push_subs where user_id=me; delete from device_tokens where user_id=me;
  delete from gps_points where carrier_id=me; delete from notifications where user_id=me;
  delete from warehouses where owner_id=me;
  update bids set carrier_name='Người dùng đã xoá' where carrier_id=me;
  update profiles set full_name='Người dùng đã xoá', phone=null, tax_code=null, vehicle_plate=null, tax_name=null where id=me;
end$$;
