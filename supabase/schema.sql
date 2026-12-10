-- Mifo cooking: データベースの表と権限
-- Supabase の SQL Editor に全部貼り付けて「Run」を押してください（何度実行しても大丈夫です）

-- ===== プロフィール（ログインした人の表示名と、管理者かどうか） =====
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default '',
  is_admin boolean not null default false,
  created_at timestamptz not null default now()
);
alter table public.profiles enable row level security;

-- 管理者（Mifo）かどうかを調べる関数
create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select is_admin from public.profiles where id = auth.uid()), false)
$$;

-- 新しく登録した人のプロフィールを自動で作る
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, display_name)
  values (new.id, coalesce(new.raw_user_meta_data->>'display_name', split_part(new.email, '@', 1)))
  on conflict (id) do nothing;
  return new;
end $$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

drop policy if exists "profiles are public" on public.profiles;
create policy "profiles are public" on public.profiles for select using (true);
drop policy if exists "edit own profile" on public.profiles;
create policy "edit own profile" on public.profiles for update
  using (id = auth.uid()) with check (id = auth.uid());

-- ===== レシピ =====
-- status: draft=非公開(Mifo) / pending=確認待ち / published=公開中 / rejected=見送り
create table if not exists public.recipes (
  id bigint generated always as identity primary key,
  owner uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  is_official boolean not null default false,   -- true = 「Mifoのレシピ」
  status text not null default 'pending' check (status in ('draft','pending','published','rejected')),
  name text not null check (char_length(name) between 1 and 100),
  memo text not null default '',               -- 作り手のひとこと
  time_min int check (time_min is null or time_min between 0 and 1440),
  allergens text not null default '',
  drinks text not null default '',             -- 合うお酒
  cover_url text not null default '',
  ingredients jsonb not null default '[]',     -- [{name, amount, photo}]
  steps jsonb not null default '[]',           -- [{text, tip, media:[{type:'image'|'video', url}]}]
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists recipes_status_idx on public.recipes (status, is_official, created_at desc);
alter table public.recipes enable row level security;

drop policy if exists "read published or own" on public.recipes;
create policy "read published or own" on public.recipes for select
  using (status = 'published' or owner = auth.uid() or public.is_admin());

-- 管理者以外は「記録用」か「確認待ち」でしか保存できず、Mifoのレシピ扱いにもできない
drop policy if exists "insert own" on public.recipes;
create policy "insert own" on public.recipes for insert to authenticated
  with check (owner = auth.uid() and (public.is_admin() or (status in ('draft','pending') and not is_official)));

drop policy if exists "update own or admin" on public.recipes;
create policy "update own or admin" on public.recipes for update to authenticated
  using (owner = auth.uid() or public.is_admin())
  with check (public.is_admin() or (owner = auth.uid() and status in ('draft','pending') and not is_official));

drop policy if exists "delete own or admin" on public.recipes;
create policy "delete own or admin" on public.recipes for delete to authenticated
  using (owner = auth.uid() or public.is_admin());

create or replace function public.touch_updated_at() returns trigger language plpgsql as $$
begin new.updated_at = now(); return new; end $$;
drop trigger if exists recipes_touch on public.recipes;
create trigger recipes_touch before update on public.recipes
  for each row execute function public.touch_updated_at();

-- ===== 原価（作った本人とMifoだけが見られる） =====
create table if not exists public.recipe_costs (
  recipe_id bigint primary key references public.recipes(id) on delete cascade,
  prices jsonb not null default '[]'           -- 材料の順番どおりの金額 [100, 15, ...]
);
alter table public.recipe_costs enable row level security;
drop policy if exists "costs for owner" on public.recipe_costs;
create policy "costs for owner" on public.recipe_costs for all to authenticated
  using (exists (select 1 from public.recipes r where r.id = recipe_id and (r.owner = auth.uid() or public.is_admin())))
  with check (exists (select 1 from public.recipes r where r.id = recipe_id and (r.owner = auth.uid() or public.is_admin())));

-- ===== 感想（ログインなしでも、公開中のレシピに送れる） =====
create table if not exists public.comments (
  id bigint generated always as identity primary key,
  recipe_id bigint not null references public.recipes(id) on delete cascade,
  user_id uuid default auth.uid() references public.profiles(id) on delete set null,
  kind text not null check (kind in ('ate','cooked')),
  stars int not null check (stars between 1 and 5),
  body text not null default '' check (char_length(body) <= 1000),
  name text not null default '' check (char_length(name) <= 40),
  created_at timestamptz not null default now()
);
create index if not exists comments_recipe_idx on public.comments (recipe_id, created_at);
alter table public.comments enable row level security;

drop policy if exists "read comments of visible recipes" on public.comments;
create policy "read comments of visible recipes" on public.comments for select
  using (exists (select 1 from public.recipes r where r.id = recipe_id
                 and (r.status = 'published' or r.owner = auth.uid() or public.is_admin())));
drop policy if exists "comment on published" on public.comments;
create policy "comment on published" on public.comments for insert
  with check ((user_id is null or user_id = auth.uid())
              and exists (select 1 from public.recipes r where r.id = recipe_id and r.status = 'published'));
drop policy if exists "admin deletes comments" on public.comments;
create policy "admin deletes comments" on public.comments for delete to authenticated
  using (public.is_admin() or user_id = auth.uid());

-- ===== APIから使えるようにする =====
grant usage on schema public to anon, authenticated;
grant select on public.profiles, public.recipes, public.comments to anon, authenticated;
grant update (display_name) on public.profiles to authenticated;
grant insert, update, delete on public.recipes to authenticated;
grant select, insert, update, delete on public.recipe_costs to authenticated;
grant insert on public.comments to anon, authenticated;
grant delete on public.comments to authenticated;
grant execute on function public.is_admin() to anon, authenticated;

-- ===== 写真の置き場所（だれでも見られる・ログインした人が自分のフォルダにだけ置ける） =====
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('photos', 'photos', true, 10485760, array['image/jpeg','image/png','image/webp','image/heic','image/heif'])
on conflict (id) do update set public = true, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "upload own photos" on storage.objects;
create policy "upload own photos" on storage.objects for insert to authenticated
  with check (bucket_id = 'photos' and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists "delete own photos" on storage.objects;
create policy "delete own photos" on storage.objects for delete to authenticated
  using (bucket_id = 'photos' and (storage.foldername(name))[1] = auth.uid()::text);

-- ===== 追加：感想を直せるようにする =====
drop policy if exists "edit own comments" on public.comments;
create policy "edit own comments" on public.comments for update to authenticated
  using (user_id = auth.uid() or public.is_admin())
  with check (user_id = auth.uid() or public.is_admin());
grant update (kind, stars, body, name) on public.comments to authenticated;

-- ===== 追加：調理時間に幅 =====
alter table public.recipes add column if not exists time_max integer check (time_max is null or (time_max >= 0 and time_max <= 1440));

-- ===== 追加：カテゴリー =====
alter table public.recipes add column if not exists category text;
alter table public.recipes drop constraint if exists recipes_category_check;
alter table public.recipes add constraint recipes_category_check check (category is null or char_length(category) <= 200);
