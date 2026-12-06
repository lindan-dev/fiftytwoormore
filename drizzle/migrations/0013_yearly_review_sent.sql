CREATE TABLE public.yearly_review_sent (
  user_id uuid NOT NULL REFERENCES public.profiles(user_id) ON DELETE CASCADE,
  year integer NOT NULL,
  sent_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, year)
);

REVOKE ALL ON public.yearly_review_sent FROM PUBLIC, anon, authenticated;
GRANT ALL ON public.yearly_review_sent TO service_role;

ALTER TABLE public.yearly_review_sent ENABLE ROW LEVEL SECURITY;

COMMENT ON TABLE public.yearly_review_sent IS 'One row per person and review year once the Year in Review email has gone out. Service role only; no policies on purpose.';