from functools import lru_cache

from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", extra="ignore")

    database_url: str = "sqlite+aiosqlite:///./hiways_dev.db"
    secret_key: str = "dev-only-secret-change-me"
    access_token_expire_minutes: int = 720
    refresh_token_expire_days: int = 30
    cors_origins: str = "http://localhost:5173,http://127.0.0.1:5173"
    seed_demo_accounts: bool = True
    # Testable demo account passwords (overridable via .env).
    # Set SEED_DEMO_ACCOUNTS=false before any public deployment.
    seed_passenger_password: str = "HiWayS"
    seed_driver_password: str = "HiWayS"
    seed_admin_password: str = "HiWayS"

    # v2.0 Security & Feature Flags
    require_driver_verification: bool = True
    require_pickup_pin: bool = True
    uploads_dir: str = "uploads"
    otp_debug_echo: bool = False
    otp_expire_minutes: int = 5
    otp_resend_cooldown_seconds: int = 60

    # OSRM Routing & Open-Meteo Weather
    osrm_enabled: bool = True
    osrm_url: str = "http://localhost:5000"
    osrm_timeout: float = 4.0
    weather_enabled: bool = True
    weather_timeout: float = 4.0

    # Pickup reminders (a background task in this process)
    reminders_enabled: bool = True
    reminder_interval: float = 60.0  # seconds between checks

    # Place search (geocoding). The public OpenStreetMap Nominatim server is fine for development
    # and light use only (max 1 request per second). For a busy production site run your own
    # Nominatim or use a commercial geocoder with a Nominatim-compatible API, and set GEOCODER_URL.
    geocoder_enabled: bool = True
    geocoder_url: str = "https://nominatim.openstreetmap.org"
    geocoder_user_agent: str = "HiWayS/0.1 (intercity carpooling platform)"
    geocoder_email: str = ""  # optional contact address sent to Nominatim, as its usage policy asks for heavy use
    geocoder_country: str = "bd"
    geocoder_min_interval: float = 1.1  # seconds between calls to the upstream server
    geocoder_timeout: float = 6.0

    @property
    def cors_origin_list(self) -> list[str]:
        return [o.strip() for o in self.cors_origins.split(",") if o.strip()]


@lru_cache
def get_settings() -> Settings:
    return Settings()
