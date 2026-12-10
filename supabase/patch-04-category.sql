-- レシピにカテゴリーを付ける
alter table public.recipes add column if not exists category text check (category is null or char_length(category) <= 20);
