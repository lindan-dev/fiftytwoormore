-- Feature flag management for the admin website (Flags tab).
--   1. admin_flags_list():       every flag with its mode, last change and how many accounts it reaches.
--   2. admin_set_flag(key, mode): change a flag's mode (off / beta / on), logged in admin_audit_log.
--   3. admin_beta_users():        every account and whether it has the beta_user role.
--   4. admin_set_beta_user(id, on): give or take away the beta_user role, logged.
--   5. admin_flag_log_recent():   the latest flag and beta changes, for the website.
--   6. admin_audit_recent():      re-stated so the "Recent deletions" list keeps showing only deletions.
--
-- Every function checks that the caller is a superuser (admin_is_superuser) and refuses anyone else.
-- Nothing here creates flags: a flag exists only when a migration inserts it into feature_flags.
-- The log rows hold ids, flag names and modes only: no names, no emails.

-- ---------------------------------------------------------------------------
-- 1. All flags
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.admin_flags_list()
RETURNS TABLE (
  key text,
  mode text,
  updated_at timestamptz,
  beta_members bigint,
  applies_to bigint
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  beta_count bigint;
  all_count bigint;
BEGIN
  IF NOT public.admin_is_superuser() THEN
    RAISE EXCEPTION 'not authorized' USING ERRCODE = '42501';
  END IF;

  -- Superusers always see a beta feature (see feature_enabled), so they count as beta members.
  SELECT count(DISTINCT r.user_id) INTO beta_count
    FROM public.user_roles r
   WHERE r.role IN ('beta_user', 'superuser');
  SELECT count(*) INTO all_count FROM auth.users;

  RETURN QUERY
  SELECT
    f.key,
    f.mode,
    f.updated_at,
    beta_count,
    CASE f.mode WHEN 'on' THEN all_count WHEN 'beta' THEN beta_count ELSE 0::bigint END
  FROM public.feature_flags f
  ORDER BY f.key;
END;
$$;

-- ---------------------------------------------------------------------------
-- 2. Change a flag
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.admin_set_flag(p_key text, p_mode text)
RETURNS TABLE (
  key text,
  mode text,
  updated_at timestamptz,
  changed boolean
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  old_mode text;
  stamp timestamptz;
BEGIN
  IF NOT public.admin_is_superuser() THEN
    RAISE EXCEPTION 'not authorized' USING ERRCODE = '42501';
  END IF;
  IF p_mode IS NULL OR p_mode NOT IN ('off', 'beta', 'on') THEN
    RAISE EXCEPTION 'mode must be off, beta or on' USING ERRCODE = '22023';
  END IF;

  -- Lock the row so the logged "from" value is the one that was really replaced.
  SELECT f.mode, f.updated_at INTO old_mode, stamp
    FROM public.feature_flags f
   WHERE f.key = p_key
   FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'unknown flag' USING ERRCODE = '02000';
  END IF;

  -- Setting the mode it already has changes nothing and writes no log row.
  IF old_mode = p_mode THEN
    RETURN QUERY SELECT p_key, old_mode, stamp, false;
    RETURN;
  END IF;

  UPDATE public.feature_flags f
     SET mode = p_mode, updated_at = now()
   WHERE f.key = p_key
  RETURNING f.updated_at INTO stamp;

  INSERT INTO public.admin_audit_log (action, actor_user_id, details)
  VALUES ('feature_flag_set', auth.uid(), jsonb_build_object('key', p_key, 'from', old_mode, 'to', p_mode));

  RETURN QUERY SELECT p_key, p_mode, stamp, true;
END;
$$;

-- ---------------------------------------------------------------------------
-- 3. Accounts and their beta status
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.admin_beta_users()
RETURNS TABLE (
  user_id uuid,
  email text,
  name text,
  created_at timestamptz,
  is_beta boolean,
  is_test boolean,
  is_superuser boolean
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, auth
AS $$
BEGIN
  IF NOT public.admin_is_superuser() THEN
    RAISE EXCEPTION 'not authorized' USING ERRCODE = '42501';
  END IF;
  RETURN QUERY
  SELECT
    u.id,
    u.email::text,
    p.name,
    u.created_at,
    EXISTS (SELECT 1 FROM public.user_roles r WHERE r.user_id = u.id AND r.role = 'beta_user'),
    EXISTS (SELECT 1 FROM public.user_roles r WHERE r.user_id = u.id AND r.role = 'test_user'),
    EXISTS (SELECT 1 FROM public.user_roles r WHERE r.user_id = u.id AND r.role = 'superuser')
  FROM auth.users u
  LEFT JOIN public.profiles p ON p.user_id = u.id
  ORDER BY u.created_at DESC;
END;
$$;

-- ---------------------------------------------------------------------------
-- 4. Give or take away beta access
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.admin_set_beta_user(p_user_id uuid, p_on boolean)
RETURNS boolean   -- true if something changed
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  has_it boolean;
BEGIN
  IF NOT public.admin_is_superuser() THEN
    RAISE EXCEPTION 'not authorized' USING ERRCODE = '42501';
  END IF;
  IF p_user_id IS NULL OR p_on IS NULL THEN
    RAISE EXCEPTION 'user and on/off are required' USING ERRCODE = '22023';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM auth.users u WHERE u.id = p_user_id) THEN
    RAISE EXCEPTION 'unknown account' USING ERRCODE = '02000';
  END IF;
  -- Team accounts always see beta features, so a separate role would only be noise.
  IF EXISTS (SELECT 1 FROM public.user_roles r WHERE r.user_id = p_user_id AND r.role = 'superuser') THEN
    RAISE EXCEPTION 'team accounts always have beta access' USING ERRCODE = '22023';
  END IF;

  has_it := EXISTS (SELECT 1 FROM public.user_roles r WHERE r.user_id = p_user_id AND r.role = 'beta_user');
  IF has_it = p_on THEN
    RETURN false;
  END IF;

  IF p_on THEN
    INSERT INTO public.user_roles (user_id, role) VALUES (p_user_id, 'beta_user');
  ELSE
    DELETE FROM public.user_roles r WHERE r.user_id = p_user_id AND r.role = 'beta_user';
  END IF;

  INSERT INTO public.admin_audit_log (action, actor_user_id, target_user_id, details)
  VALUES ('beta_user_set', auth.uid(), p_user_id, jsonb_build_object('on', p_on));

  RETURN true;
END;
$$;

-- ---------------------------------------------------------------------------
-- 5. Recent flag and beta changes
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.admin_flag_log_recent()
RETURNS TABLE (
  created_at timestamptz,
  action text,
  actor_email text,
  target_user_id uuid,
  details jsonb
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, auth
AS $$
BEGIN
  IF NOT public.admin_is_superuser() THEN
    RAISE EXCEPTION 'not authorized' USING ERRCODE = '42501';
  END IF;
  RETURN QUERY
  SELECT l.created_at, l.action, au.email::text, l.target_user_id, l.details
    FROM public.admin_audit_log l
    LEFT JOIN auth.users au ON au.id = l.actor_user_id
   WHERE l.action IN ('feature_flag_set', 'beta_user_set')
   ORDER BY l.created_at DESC
   LIMIT 30;
END;
$$;

-- ---------------------------------------------------------------------------
-- 6. The deletions list must not fill up with flag changes.
--    Same signature as before, so existing callers keep working.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.admin_audit_recent()
RETURNS TABLE (
  created_at timestamptz,
  action text,
  actor_email text,
  target_user_id uuid,
  details jsonb
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, auth
AS $$
BEGIN
  IF NOT public.admin_is_superuser() THEN
    RAISE EXCEPTION 'not authorized' USING ERRCODE = '42501';
  END IF;
  RETURN QUERY
  SELECT l.created_at, l.action, au.email::text, l.target_user_id, l.details
    FROM public.admin_audit_log l
    LEFT JOIN auth.users au ON au.id = l.actor_user_id
   WHERE l.action NOT IN ('feature_flag_set', 'beta_user_set')
   ORDER BY l.created_at DESC
   LIMIT 30;
END;
$$;

-- Only logged-in users may even try (the functions then check the role).
REVOKE ALL ON FUNCTION
  public.admin_flags_list(),
  public.admin_set_flag(text, text),
  public.admin_beta_users(),
  public.admin_set_beta_user(uuid, boolean),
  public.admin_flag_log_recent(),
  public.admin_audit_recent()
FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION
  public.admin_flags_list(),
  public.admin_set_flag(text, text),
  public.admin_beta_users(),
  public.admin_set_beta_user(uuid, boolean),
  public.admin_flag_log_recent(),
  public.admin_audit_recent()
TO authenticated;