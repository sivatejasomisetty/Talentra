CREATE OR REPLACE FUNCTION security.resolve_external_identity(
    p_issuer text,
    p_subject text
)
RETURNS uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $$
    SELECT id
    FROM identity.user_account
    WHERE external_auth_issuer = p_issuer
      AND external_auth_subject = p_subject
      AND account_status_key = 'account_status.active'
      AND deleted_at IS NULL
$$;

REVOKE ALL ON FUNCTION security.resolve_external_identity(text, text) FROM PUBLIC;
