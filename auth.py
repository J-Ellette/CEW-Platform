"""
Session-based authentication.
Simpler than JWT - uses secure cookies.
"""
from itsdangerous import URLSafeTimedSerializer
from fastapi import Request, HTTPException, Depends
from functools import wraps
import os
import hashlib
import secrets

# Secret key for sessions - generate a real one for production
SECRET_KEY = os.environ.get("CEW_SECRET_KEY", "dev-secret-key-change-in-production")

serializer = URLSafeTimedSerializer(SECRET_KEY)


def hash_password(password: str) -> str:
    """Hash a password using SHA-256 with salt (development demo only)."""
    # For demo purposes, using SHA-256 with salt
    # In production, use bcrypt, scrypt, or argon2
    salt = secrets.token_hex(16)
    password_hash = hashlib.sha256((password + salt + SECRET_KEY).encode()).hexdigest()
    return f"{salt}:{password_hash}"


def verify_password(plain_password: str, hashed_password: str) -> bool:
    """Verify password against hash."""
    try:
        salt, stored_hash = hashed_password.split(':', 1)
        password_hash = hashlib.sha256((plain_password + salt + SECRET_KEY).encode()).hexdigest()
        return password_hash == stored_hash
    except ValueError:
        return False


def create_session_token(user_id: int, username: str, role: str) -> str:
    """Create a session token."""
    return serializer.dumps({"user_id": user_id, "username": username, "role": role})


def verify_session_token(token: str, max_age: int = 86400) -> dict:
    """Verify and decode session token. Default max age: 24 hours."""
    try:
        return serializer.loads(token, max_age=max_age)
    except Exception:
        return None


async def get_current_user(request: Request) -> dict:
    """Get current user from session cookie."""
    token = request.cookies.get("session")
    if not token:
        return None
    return verify_session_token(token)


async def require_auth(request: Request) -> dict:
    """Require authentication - raises exception if not logged in."""
    user = await get_current_user(request)
    if not user:
        raise HTTPException(status_code=401, detail="Not authenticated")
    return user


async def require_role(request: Request, allowed_roles: list) -> dict:
    """Require specific role(s)."""
    user = await require_auth(request)
    if user["role"] not in allowed_roles:
        raise HTTPException(status_code=403, detail="Insufficient permissions")
    return user


def require_admin(request: Request):
    """Shortcut for admin-only routes."""
    return require_role(request, ["admin"])


def require_instructor(request: Request):
    """Shortcut for instructor+ routes."""
    return require_role(request, ["admin", "instructor"])