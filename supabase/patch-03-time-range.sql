-- 調理時間に幅（〜分）を持たせる
alter table public.recipes add column if not exists time_max integer check (time_max is null or (time_max >= 0 and time_max <= 1440));
