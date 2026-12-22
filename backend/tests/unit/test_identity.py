from uuid import UUID
from unittest.mock import Mock

import pytest

from app.auth.identity import resolve_internal_user_id
from app.core.exceptions import AuthenticationError


def test_resolve_internal_user_id_uses_database_identity_mapping():
    user_id = UUID("00000000-0000-4000-8000-000000000005")
    session = Mock()
    session.execute.return_value.scalar_one_or_none.return_value = user_id

    assert resolve_internal_user_id(session, "https://issuer.example", "subject-123") == user_id
    session.execute.assert_called_once()
    params = session.execute.call_args.args[1]
    assert params == {"issuer": "https://issuer.example", "subject": "subject-123"}


def test_resolve_internal_user_id_rejects_unlinked_external_identity():
    session = Mock()
    session.execute.return_value.scalar_one_or_none.return_value = None

    with pytest.raises(AuthenticationError, match="not linked"):
        resolve_internal_user_id(session, "https://issuer.example", "unknown-subject")
