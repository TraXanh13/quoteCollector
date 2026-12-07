create or replace function public.get_my_profile_id () returns uuid language sql security definer stable as $$
    select id from public.profiles where user_id = auth.uid() limit 1;
$$;

alter table public.profiles enable row level security;
alter table public.groups enable row level security;
alter table public.group_members enable row level security;
alter table public.ratings enable row level security;
alter table public.quotes enable row level security;

CREATE POLICY "Admins can remove members or users can leave" ON public.group_members FOR DELETE TO authenticated USING (((profile_id = get_my_profile_id()) OR (EXISTS ( SELECT 1
    FROM group_members gm
    WHERE ((gm.group_id = group_members.group_id) AND (gm.profile_id = get_my_profile_id()) AND ((gm.role)::text = 'admin'::text))))));
CREATE POLICY "Enable read access to authenticated users" ON public.group_members FOR SELECT TO authenticated USING (true);
CREATE POLICY "Users can create group as admin or admins can add members" ON public.group_members FOR INSERT TO authenticated WITH CHECK ((((profile_id = get_my_profile_id()) AND ((role)::text = 'admin'::text)) OR (EXISTS ( SELECT 1
    FROM group_members gm
    WHERE ((gm.group_id = group_members.group_id) AND (gm.profile_id = get_my_profile_id()) AND ((gm.role)::text = 'admin'::text))))));
CREATE POLICY "Enable insert for authenticated users only" ON public.groups FOR INSERT TO authenticated WITH CHECK (true);
CREATE POLICY "Enable read access to authenticated users" ON public.groups FOR SELECT TO authenticated USING (true);
CREATE POLICY "Group admins can update groups" ON public.groups FOR UPDATE TO authenticated USING ((EXISTS ( SELECT 1
    FROM group_members gm
    WHERE ((gm.group_id = groups.id) AND (gm.profile_id = get_my_profile_id()) AND ((gm.role)::text = 'admin'::text))))) WITH CHECK ((EXISTS ( SELECT 1
    FROM group_members gm
    WHERE ((gm.group_id = groups.id) AND (gm.profile_id = get_my_profile_id()) AND ((gm.role)::text = 'admin'::text)))));
CREATE POLICY "Enable insert for authenticated users only" ON public.profiles FOR INSERT TO authenticated WITH CHECK (true);
CREATE POLICY "Enable read access for authenticated users" ON public.profiles FOR SELECT TO authenticated USING (true);
CREATE POLICY "Users can update own profile or admins can edit ghost profiles" ON public.profiles FOR UPDATE TO authenticated USING (((user_id = auth.uid()) OR ((user_id IS NULL) AND (EXISTS ( SELECT 1
    FROM (group_members gm_ghost
    JOIN group_members gm_admin ON ((gm_ghost.group_id = gm_admin.group_id)))
    WHERE ((gm_ghost.profile_id = profiles.id) AND (gm_admin.profile_id = get_my_profile_id()) AND ((gm_admin.role)::text = 'admin'::text)))))));
CREATE POLICY "Group members can insert quotes" ON public.quotes FOR INSERT TO authenticated WITH CHECK (((recorder_id = get_my_profile_id()) AND (EXISTS ( SELECT 1
    FROM group_members gm
    WHERE ((gm.group_id = quotes.group_id) AND (gm.profile_id = get_my_profile_id()))))));
CREATE POLICY "Group members can view active quotes" ON public.quotes FOR SELECT TO authenticated USING (((deleted_on IS NULL) AND (EXISTS ( SELECT 1
    FROM group_members gm
    WHERE ((gm.group_id = quotes.group_id) AND (gm.profile_id = get_my_profile_id()))))));
CREATE POLICY "Recorders can update their own quotes" ON public.quotes FOR UPDATE TO authenticated USING ((recorder_id = get_my_profile_id())) WITH CHECK ((recorder_id = get_my_profile_id()));
CREATE POLICY "Group members can insert own ratings" ON public.ratings FOR INSERT TO authenticated WITH CHECK (((profile_id = get_my_profile_id()) AND (EXISTS ( SELECT 1
    FROM (quotes q
    JOIN group_members gm ON ((q.group_id = gm.group_id)))
    WHERE ((q.id = ratings.quote_id) AND (q.deleted_on IS NULL) AND (gm.profile_id = get_my_profile_id()))))));
CREATE POLICY "Group members can view ratings" ON public.ratings FOR SELECT TO authenticated USING ((EXISTS ( SELECT 1
    FROM (quotes q
    JOIN group_members gm ON ((q.group_id = gm.group_id)))
    WHERE ((q.id = ratings.quote_id) AND (q.deleted_on IS NULL) AND (gm.profile_id = get_my_profile_id())))));
CREATE POLICY "Users can delete own ratings" ON public.ratings FOR DELETE TO authenticated USING ((profile_id = get_my_profile_id()));
CREATE POLICY "Users can update own ratings" ON public.ratings FOR UPDATE TO authenticated USING ((profile_id = get_my_profile_id())) WITH CHECK ((profile_id = get_my_profile_id()));

revoke all on schema silver
from
    anon,
    authenticated;

revoke all on schema gold
from
    anon,
    authenticated;

create or replace function public.get_group_leaderboard (target_group_id uuid) returns setof gold.agg_group_leaderboards language plpgsql security definer stable as $$
begin
    -- Verify the requesting user is actually a member of target_group_id
    if not exists (
    select 1 from public.group_members
    where group_id = target_group_id
        and profile_id = public.get_my_profile_id()
    ) then
    raise exception 'Access denied: you are not a member of this group';
    end if;

    return query
    select *
    from gold.agg_group_leaderboards
    where group_id = target_group_id
    order by rank_authored asc, member_name asc;
end;
$$;