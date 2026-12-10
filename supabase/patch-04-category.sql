-- レシピにカテゴリーを付ける（複数可。「サラダ,おつまみ」のようにカンマ区切りで保存）
alter table public.recipes add column if not exists category text;
alter table public.recipes drop constraint if exists recipes_category_check;
alter table public.recipes add constraint recipes_category_check check (category is null or char_length(category) <= 200);
