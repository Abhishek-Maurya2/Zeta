-- Adds Task Categories table and optional tasks.category_id column.
-- Safe and idempotent to run in Supabase SQL Editor.

create table if not exists public.task_categories (
  id uuid primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  name text not null,
  color_value bigint not null,
  icon_key text null,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz null,
  last_synced_at timestamptz null
);

create index if not exists idx_task_categories_user_id
  on public.task_categories (user_id, deleted_at, sort_order);

alter table public.task_categories enable row level security;

drop policy if exists "Users can manage their own task categories" on public.task_categories;
create policy "Users can manage their own task categories"
  on public.task_categories
  for all
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

alter table public.tasks
  add column if not exists category_id uuid null;

create index if not exists idx_tasks_category_id
  on public.tasks (user_id, category_id);
