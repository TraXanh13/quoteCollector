CREATE SCHEMA IF NOT EXISTS silver;

-- 1. Dimension: Profiles
create or replace view silver.dim_profiles as
select
    id                                                                  AS profile_id,
    created_at,
    user_id                                                             AS auth_user_id,
    trim(first_name)                                                    AS first_name,
    trim((coalesce(first_name, '') || ' ' || coalesce(last_name, '')))  AS full_name,
    lower(trim(username))                                               AS username,
    case
        when user_id is not null then true
        else false
    end                                                                 AS is_registered_user
from
    public.profiles;


-- 2. Dimension: Groups
create or replace view silver.dim_groups as
select
    id                                                                  AS group_id,
    trim(name)                                                          AS group_name,
    coalesce(nullif(trim(description), ''), 'No description')           AS group_description,
    created_at
from
    public.groups;

-- 3. Fact: Quotes
create or replace view silver.fact_quotes as
select
    id                                                                  AS quote_id,
    trim(quote)                                                         AS quote_text,
    (array_length(regexp_split_to_array(trim(quote), '\s+'), 1))        AS word_count,
    length(trim(quote))                                                 AS character_count,
    is_anon,
    created_at,
    updated_at,
    group_id,
    author_id,
    recorder_id,
    deleted_on,
    (deleted_on is not null)                                            AS is_deleted
from
    public.quotes;

-- 4. Fact: Ratings
create or replace view silver.fact_ratings as
select 
    quote_id,
    profile_id,
    rating,
    created_at,
    updated_at
from
    public.ratings
where
    rating between 1 and 5;

-- 5. Bridge: Group Members
create or replace view silver.bridge_group_members as
select
    group_id,
    profile_id,
    lower(trim(role))                                                   AS role,
    created_at
from
    public.group_members;