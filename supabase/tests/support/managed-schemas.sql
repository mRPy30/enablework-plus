-- Test double for managed Supabase schemas ONLY. Never include in application migrations.
-- This allows real PostgreSQL RLS/constraints/functions to run without GoTrue/Storage services.
create role anon nologin;
create role authenticated nologin;
create role service_role nologin bypassrls;
create publication supabase_realtime;
create schema auth;
create table auth.users (id uuid primary key, raw_app_meta_data jsonb not null default '{}', raw_user_meta_data jsonb not null default '{}');
create function auth.uid() returns uuid language sql stable as $$
 select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid;
$$;
grant usage on schema auth, public to anon, authenticated, service_role;
grant execute on function auth.uid() to anon, authenticated, service_role;
create schema storage;
create table storage.buckets (
 id text primary key, name text not null, public boolean not null default false,
 file_size_limit bigint, allowed_mime_types text[]
);
create function storage.foldername(path text) returns text[] language sql immutable as $$
 select (string_to_array(path,'/'))[1:array_length(string_to_array(path,'/'),1)-1]
$$;
create table storage.objects (
 id uuid primary key default gen_random_uuid(), bucket_id text references storage.buckets(id),
 name text not null, owner_id text, metadata jsonb, unique(bucket_id,name)
);
alter table storage.objects enable row level security;
grant usage on schema storage to anon, authenticated, service_role;
grant select, insert, update, delete on storage.objects to anon, authenticated, service_role;
