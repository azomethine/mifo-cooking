-- カテゴリーを複数選べるように、文字数の上限を広げる（patch-04 を実行済みの場合）
alter table public.recipes drop constraint if exists recipes_category_check;
alter table public.recipes add constraint recipes_category_check check (category is null or char_length(category) <= 200);
