-- 記録用（自分だけ）で保存できるようにする変更
drop policy if exists "insert own" on public.recipes;
create policy "insert own" on public.recipes for insert to authenticated
  with check (owner = auth.uid() and (public.is_admin() or (status in ('draft','pending') and not is_official)));
drop policy if exists "update own or admin" on public.recipes;
create policy "update own or admin" on public.recipes for update to authenticated
  using (owner = auth.uid() or public.is_admin())
  with check (public.is_admin() or (owner = auth.uid() and status in ('draft','pending') and not is_official));
