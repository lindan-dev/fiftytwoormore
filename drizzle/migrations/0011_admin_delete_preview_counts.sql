-- Adds Three things answers and planned moments to the delete preview.
-- The return type gains four columns, so the function is replaced rather than altered.
DROP FUNCTION IF EXISTS public.admin_delete_preview(uuid);

CREATE FUNCTION public.admin_delete_preview(_user_id uuid)
RETURNS TABLE (
  user_id uuid, email text, name text, created_at timestamptz, is_superuser boolean, is_self boolean,
  own_activities bigint, partner_user_id uuid, partner_name text, partner_email text,
  partner_activities bigint, invitations bigint, push_tokens bigint,
  own_prompt_answers bigint, partner_prompt_answers bigint,
  own_planned_moments bigint, partner_planned_moments bigint
)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public, auth
AS $$
DECLARE
  partner uuid;
  cid uuid;
BEGIN
  IF NOT public.admin_is_superuser() THEN
    RAISE EXCEPTION 'not authorized' USING ERRCODE = '42501';
  END IF;

  SELECT c.id, CASE WHEN c.user1_id = _user_id THEN c.user2_id ELSE c.user1_id END
    INTO cid, partner
    FROM public.couples c
   WHERE _user_id IN (c.user1_id, c.user2_id)
   LIMIT 1;

  RETURN QUERY
  SELECT
    u.id,
    u.email::text,
    pr.name,
    u.created_at,
    EXISTS (SELECT 1 FROM public.user_roles r WHERE r.user_id = u.id AND r.role = 'superuser'),
    (u.id = auth.uid()),
    (SELECT count(*) FROM public.activities a WHERE a.user_id = u.id),
    partner,
    (SELECT pp.name FROM public.profiles pp WHERE pp.user_id = partner),
    (SELECT pu.email::text FROM auth.users pu WHERE pu.id = partner),
    CASE WHEN partner IS NULL THEN 0::bigint
         ELSE (SELECT count(*) FROM public.activities a2 WHERE a2.user_id = partner) END,
    (SELECT count(*) FROM public.couple_invitations i WHERE i.sender_id = u.id),
    (SELECT count(*) FROM public.push_tokens t WHERE t.user_id = u.id),
    -- The account's own answers go with the account.
    (SELECT count(*) FROM public.prompt_answers pa WHERE pa.user_id = u.id),
    -- The partner's answers go with the couple: rounds cascade from couples, answers from rounds.
    CASE WHEN cid IS NULL THEN 0::bigint
         ELSE (SELECT count(*) FROM public.prompt_answers pa2
                 JOIN public.prompt_rounds rd ON rd.id = pa2.round_id
                WHERE rd.couple_id = cid AND pa2.user_id <> u.id) END,
    (SELECT count(*) FROM public.planned_moments m WHERE m.user_id = u.id),
    CASE WHEN cid IS NULL THEN 0::bigint
         ELSE (SELECT count(*) FROM public.planned_moments m2
                WHERE m2.couple_id = cid AND m2.user_id <> u.id) END
  FROM auth.users u
  LEFT JOIN public.profiles pr ON pr.user_id = u.id
  WHERE u.id = _user_id;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_delete_preview(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_delete_preview(uuid) TO authenticated, service_role;