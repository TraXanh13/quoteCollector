CREATE SCHEMA IF NOT EXISTS gold;
CREATE EXTENSION IF NOT EXISTS pg_cron;

-- 1. One Big Table: Quotes
create materialized view gold.obt_quotes as
with
    rating_stats as (
        select
            quote_id,
            count(rating)                                           as rating_count,
            round(avg(rating), 2)                                   as avg_rating
        from
            silver.fact_ratings
        group by
            quote_id
    )
select
    q.quote_id,
    q.quote_text,
    q.word_count,
    q.character_count,
    q.is_anon,
    q.created_at,
    q.updated_at,
    g.group_name,
    case
        when author.is_registered_user then author.username
        else author.full_name
    end                                                                 AS author,
    case
        when q.is_anon then 'Anonymous'
        when recorder.is_registered_user then recorder.username
        else recorder.full_name
    end                                                                 AS recorder,
    coalesce(rs.rating_count, 0)                                        AS rating_count,
    rs.avg_rating,
    q.group_id,
    q.author_id,
    case
        when q.is_anon then null
        else q.recorder_id
    end                                                                 AS recorder_id
from
    silver.fact_quotes q
    join silver.dim_groups g on q.group_id = g.group_id
    join silver.dim_profiles author on q.author_id = author.profile_id
    join silver.dim_profiles recorder on q.recorder_id = recorder.profile_id
    left join rating_stats rs on q.quote_id = rs.quote_id
where
    not q.is_deleted;

-- 2. Aggregate: Group Leaderboards
create materialized view gold.agg_group_leaderboards as
with
    authored_stats as (
        select
            q.group_id,
            q.author_id,
            count(distinct q.quote_id) as quotes_said,
            round(avg(r.rating), 2) as avg_quote_rating
        from 
            silver.fact_quotes q
            left join silver.fact_ratings r on q.quote_id = r.quote_id
        where
            not q.is_deleted
        group by
            q.group_id,
            q.author_id
    ),
    recorded_stats as (
    select
        q.group_id,
        q.recorder_id,
        count(distinct q.quote_id) as quotes_recorded
    from
        silver.fact_quotes q
    where
        not q.is_deleted
        and not q.is_anon
    group by
        q.group_id,
        q.recorder_id
    )

select
    bm.group_id,
    bm.profile_id,
    g.group_name,
    case
        when p.is_registered_user then p.username
        else p.full_name
    end as member_name,
    bm.role,
    p.is_registered_user,
    coalesce(a.quotes_said, 0) as quotes_said,
    coalesce(r.quotes_recorded, 0) as quotes_recorded,
    a.avg_quote_rating,
    dense_rank() over (
        partition by
            bm.group_id
        order by
            coalesce(a.quotes_said, 0) desc
    ) as rank_authored,
    dense_rank() over (
        partition by
            bm.group_id
        order by
            coalesce(r.quotes_recorded, 0) desc
    ) as rank_recorded
from
    silver.bridge_group_members bm
    join silver.dim_groups g on bm.group_id = g.group_id
    join silver.dim_profiles p on bm.profile_id = p.profile_id
    left join authored_stats a on bm.group_id = a.group_id
    and bm.profile_id = a.author_id
    left join recorded_stats r on bm.group_id = r.group_id
    and bm.profile_id = r.recorder_id;

-- 3. Create indexes for the materialized views
CREATE UNIQUE INDEX idx_gold_obt_quotes_id ON gold.obt_quotes(quote_id);
CREATE UNIQUE INDEX idx_gold_agg_group_leaderboards_pk ON gold.agg_group_leaderboards(group_id, profile_id);

-- 4. Schedule refreshes for the materialized views
SELECT cron.schedule(
    'refresh-gold-obt-quotes-weekly',                             -- Unique job name
    '0 9 * * 0',                                                  -- Every Sunday at 09:00 UTC (2:00 AM Calgary) - min, hour, day of month, month, day of week
    $$REFRESH MATERIALIZED VIEW CONCURRENTLY gold.obt_quotes;$$   -- SQL command to execute
);

select cron.schedule (
    'refresh-gold-group-leaderboards-daily',
    '0 9 * * *', -- Daily at 09:00 UTC (2:00 AM MST / 3:00 AM MDT Calgary)
    $$REFRESH MATERIALIZED VIEW CONCURRENTLY gold.agg_group_leaderboards;$$
);

