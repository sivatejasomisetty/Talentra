from functools import lru_cache
from urllib.parse import parse_qs, urlparse

from pydantic import Field, field_validator
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        extra="ignore",
        hide_input_in_errors=True,
    )

    app_env: str = Field(default="development")
    app_name: str = Field(default="Talentra API")
    log_level: str = Field(default="INFO")

    database_url: str = Field(default="")
    db_pool_size: int = Field(default=5, ge=1, le=50)
    db_max_overflow: int = Field(default=10, ge=0, le=50)
    db_pool_timeout: int = Field(default=30, ge=1)
    db_pool_recycle: int = Field(default=1800, ge=60)

    oidc_browser_client_id: str = Field(default="")
    oidc_issuer: str = Field(default="")
    oidc_audience: str = Field(default="")
    oidc_jwks_url: str = Field(default="")
    oidc_algorithms: str = Field(default="RS256")

    @field_validator("database_url")
    @classmethod
    def validate_database_url(cls, value: str) -> str:
        if not value:
            return value
        parsed = urlparse(value)
        if parsed.scheme not in ("postgresql", "postgresql+psycopg"):
            raise ValueError("DATABASE_URL must use postgresql or postgresql+psycopg scheme")
        qs = parse_qs(parsed.query)
        sslmode = (qs.get("sslmode") or [""])[0].lower()
        if sslmode not in ("require", "verify-ca", "verify-full"):
            raise ValueError("DATABASE_URL must require TLS (sslmode=require|verify-ca|verify-full)")
        return value

    @property
    def oidc_configured(self) -> bool:
        return bool(self.oidc_issuer.strip() and self.oidc_audience.strip() and self.oidc_jwks_url.strip())

    @property
    def allowed_algorithms(self) -> list[str]:
        return [alg.strip() for alg in self.oidc_algorithms.split(",") if alg.strip()]


@lru_cache
def get_settings() -> Settings:
    return Settings()
