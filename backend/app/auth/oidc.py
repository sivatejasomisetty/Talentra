import jwt
from jwt import PyJWKClient

from app.auth.principal import Principal
from app.core.config import Settings
from app.core.exceptions import AuthenticationError, ServiceUnavailableError


class OIDCTokenVerifier:
    def __init__(self, settings: Settings) -> None:
        self._settings = settings
        self._jwks_client = PyJWKClient(settings.oidc_jwks_url, timeout=5) if settings.oidc_configured else None

    def verify_bearer_token(self, token: str) -> Principal:
        if not self._settings.oidc_configured or self._jwks_client is None:
            raise ServiceUnavailableError("Identity provider is not configured")
        try:
            signing_key = self._jwks_client.get_signing_key_from_jwt(token)
            claims = jwt.decode(
                token,
                signing_key.key,
                algorithms=self._settings.allowed_algorithms,
                audience=self._settings.oidc_audience,
                issuer=self._settings.oidc_issuer,
                options={"require": ["exp", "iat", "iss", "aud", "sub"]},
            )
        except jwt.exceptions.PyJWKClientConnectionError as exc:
            raise ServiceUnavailableError("Identity provider is unreachable") from exc
        except jwt.PyJWTError as exc:
            raise AuthenticationError("Invalid or expired access token") from exc

        # The V025 mapping uses the exact subject and issuer, including case.
        subject = claims.get("sub")
        issuer = claims.get("iss")
        if not isinstance(subject, str) or not subject.strip() or not issuer:
            raise AuthenticationError("Token missing required subject or issuer")

        return Principal(
            issuer=issuer,
            subject=subject,
            email=claims.get("email"),
        )
