-- 感想を直せるようにする（書いた本人と、Mifo（管理者））
drop policy if exists "edit own comments" on public.comments;
create policy "edit own comments" on public.comments for update to authenticated
  using (user_id = auth.uid() or public.is_admin())
  with check (user_id = auth.uid() or public.is_admin());
grant update (kind, stars, body, name) on public.comments to authenticated;
