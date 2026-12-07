CREATE TABLE public.profiles (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  first_name character varying NOT NULL,
  last_name character varying,
  username character varying UNIQUE,
  user_id uuid,
  CONSTRAINT profiles_pkey PRIMARY KEY (id),
  CONSTRAINT profiles_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id)
);
CREATE TABLE public.groups (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  name character varying NOT NULL,
  description character varying,
  CONSTRAINT groups_pkey PRIMARY KEY (id)
);
CREATE TABLE public.group_members (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  group_id uuid NOT NULL,
  profile_id uuid NOT NULL,
  role character varying NOT NULL DEFAULT 'member'::character varying,
  CONSTRAINT group_members_pkey PRIMARY KEY (group_id, profile_id),
  CONSTRAINT group_members_group_id_fkey FOREIGN KEY (group_id) REFERENCES public.groups(id),
  CONSTRAINT group_members_user_id_fkey1 FOREIGN KEY (profile_id) REFERENCES public.profiles(id)
);
CREATE TABLE public.quotes (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  author_id uuid NOT NULL,
  recorder_id uuid NOT NULL,
  group_id uuid NOT NULL,
  is_anon boolean NOT NULL DEFAULT false,
  quote character varying NOT NULL,
  updated_at timestamp with time zone NOT NULL DEFAULT now(),
  deleted_on timestamp with time zone,
  CONSTRAINT quotes_pkey PRIMARY KEY (id),
  CONSTRAINT quotes_author_id_fkey FOREIGN KEY (author_id) REFERENCES public.profiles(id),
  CONSTRAINT quotes_group_id_fkey FOREIGN KEY (group_id) REFERENCES public.groups(id),
  CONSTRAINT quotes_record_id_fkey FOREIGN KEY (recorder_id) REFERENCES public.profiles(id)
);
CREATE TABLE public.ratings (
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  quote_id uuid NOT NULL,
  profile_id uuid NOT NULL,
  rating numeric NOT NULL DEFAULT '0'::numeric CHECK (rating >= 1::numeric AND rating <= 5::numeric),
  updated_at timestamp with time zone DEFAULT now(),
  CONSTRAINT ratings_pkey PRIMARY KEY (quote_id, profile_id),
  CONSTRAINT ratings_quote_id_fkey FOREIGN KEY (quote_id) REFERENCES public.quotes(id),
  CONSTRAINT ratings_profile_id_fkey FOREIGN KEY (profile_id) REFERENCES public.profiles(id)
);

CREATE INDEX idx_group_members_profile_id ON public.group_members(profile_id);
CREATE INDEX idx_quotes_group_id ON public.quotes(group_id);
CREATE INDEX idx_quotes_author_id ON public.quotes(author_id);
CREATE INDEX idx_quotes_recorder_id ON public.quotes(recorder_id);
CREATE INDEX idx_ratings_profile_id ON public.ratings(profile_id);
