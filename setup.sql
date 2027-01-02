-- Paste all of this into Supabase > SQL Editor and press Run (once)
create table profiles(id uuid primary key references auth.users on delete cascade,
 username text unique not null check (username ~ '^[a-z0-9_.]{3,30}$'),
 paid_until date, blocked boolean not null default false,
 whatsapp text check (whatsapp ~ '^[1-9][0-9]{9,14}$'));  -- you fill this in, like 923001234567
create function new_profile() returns trigger language plpgsql security definer set search_path=public as
$$ begin insert into profiles(id,username) values(new.id,lower(new.raw_user_meta_data->>'username')); return new; end $$;
create trigger on_signup after insert on auth.users for each row execute function new_profile();
create function is_active(u uuid) returns boolean language sql stable security definer set search_path=public as
$$ select exists(select 1 from profiles where id=u and not blocked and paid_until>=current_date) $$;
create table products(id bigint generated always as identity primary key,
 seller uuid not null default auth.uid() references profiles on delete cascade,
 name text not null check (length(name) between 1 and 80),
 price int not null check (price between 1 and 10000000),
 discount int not null default 0 check (discount between 0 and 100),
 description text not null default '' check (length(description)<=800),
 stock int not null default 1 check (stock between 0 and 100000),
 images text[] not null check (cardinality(images) between 1 and 10),
 hidden boolean not null default false,
 brand_type text not null default 'reseller' check (brand_type in ('reseller','ds')));  -- only you can set 'ds'
alter table profiles enable row level security;
alter table products enable row level security;
create policy p_read on profiles for select using (true);
create policy read on products for select using ((not hidden and is_active(seller)) or seller=auth.uid());
create policy add on products for insert to authenticated with check (seller=auth.uid() and is_active(auth.uid()));
create policy edit on products for update to authenticated using (seller=auth.uid() and is_active(auth.uid())) with check (seller=auth.uid());
create policy remove on products for delete to authenticated using (seller=auth.uid());
-- resellers can never set "seller" or "hidden"
revoke insert,update on products from anon,authenticated;
grant insert(name,price,discount,description,stock,images), update(name,price,discount,description,stock,images) on products to authenticated;
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values('photos','photos',true,1048576,'{image/jpeg}');
create policy upload on storage.objects for insert to authenticated with check (bucket_id='photos' and (storage.foldername(name))[1]=auth.uid()::text and public.is_active(auth.uid()));
