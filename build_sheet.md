# CEW Platform - Simplified Build Guide

A single-stack Cyber & Electronic Warfare training platform using FastAPI + HTMX + SQLite. No separate frontend, no React, no npm, no Docker required.

## Architecture Overview

```bash
┌─────────────────────────────────────────────────────┐
│                    CEW Platform                      │
│                                                      │
│   FastAPI (Python)                                   │
│   ├── Serves HTML templates (Jinja2)                │
│   ├── Handles API routes                            │
│   ├── HTMX for interactivity (no JS framework)      │
│   └── SQLite database (single file)                 │
│                                                      │
│   One command: uvicorn main:app --host 0.0.0.0      │
└─────────────────────────────────────────────────────┘
```

**What you get:**

- Full interactive UI
- User authentication with sessions
- Role-based access (Admin/Instructor/Trainee)
- Scenario management
- Network topology visualization
- Real-time updates via HTMX
- Works on local network out of the box

**What you DON'T need:**

- Node.js / npm
- React / Vue / Angular
- Separate frontend build process
- Docker (optional, not required)
- PostgreSQL / Redis
- Complex deployment

---

## Project Structure

```bash
CEW-Platform/
├── main.py              # Application entry point
├── auth.py              # Authentication logic
├── database.py          # SQLite models & connection
├── requirements.txt     # Python dependencies (~10 packages)
├── cew.db              # SQLite database (auto-created)
├── static/
│   ├── css/
│   │   └── style.css   # Custom styles
│   └── js/
│       └── htmx.min.js # HTMX library (single file)
└── templates/
    ├── base.html        # Base layout
    ├── login.html       # Login page
    ├── dashboard.html   # Main dashboard
    ├── scenarios.html   # Scenario management
    ├── users.html       # User management (admin)
    └── components/
        ├── navbar.html  # Navigation component
        ├── alerts.html  # Alert messages
        └── topology.html # Network visualization
```

---

## Phase 1: Project Setup

### Step 1.1: Create Project Structure

```bash
# Create project directory
mkdir CEW-Platform
cd CEW-Platform

# Create subdirectories
mkdir -p static/css static/js templates/components

# Create requirements.txt
cat > requirements.txt << 'EOF'
fastapi>=0.109.0
uvicorn>=0.27.0
jinja2>=3.1.0
python-multipart>=0.0.6
itsdangerous>=2.1.0
passlib[bcrypt]>=1.7.0
aiosqlite>=0.19.0
sqlalchemy>=2.0.0
EOF
```

### Step 1.2: Download HTMX

```bash
# Download HTMX (single JS file, ~14KB)
curl -o static/js/htmx.min.js https://unpkg.com/htmx.org@1.9.10/dist/htmx.min.js
```

---

## Phase 2: Core Application

### Step 2.1: Database Models (database.py)

```python
cat > database.py << 'EOF'
"""
SQLite database configuration and models.
Single file database - no external server needed.
"""
from sqlalchemy import create_engine, Column, Integer, String, DateTime, Boolean, Text, ForeignKey
from sqlalchemy.ext.declarative import declarative_base
from sqlalchemy.orm import sessionmaker, relationship
from datetime import datetime

# SQLite database - creates file in project directory
DATABASE_URL = "sqlite:///./cew.db"

engine = create_engine(DATABASE_URL, connect_args={"check_same_thread": False})
SessionLocal = sessionmaker(autocommit=False, autoflush=False, bind=engine)
Base = declarative_base()


class User(Base):
    __tablename__ = "users"
    
    id = Column(Integer, primary_key=True, index=True)
    username = Column(String(50), unique=True, index=True, nullable=False)
    email = Column(String(100), unique=True, index=True, nullable=False)
    full_name = Column(String(100), nullable=False)
    hashed_password = Column(String(255), nullable=False)
    role = Column(String(20), nullable=False, default="trainee")  # admin, instructor, trainee
    is_active = Column(Boolean, default=True)
    created_at = Column(DateTime, default=datetime.utcnow)
    
    scenarios = relationship("Scenario", back_populates="creator")


class Scenario(Base):
    __tablename__ = "scenarios"
    
    id = Column(Integer, primary_key=True, index=True)
    name = Column(String(100), nullable=False)
    description = Column(Text)
    topology_json = Column(Text)  # Store network topology as JSON
    status = Column(String(20), default="draft")  # draft, active, archived
    created_by = Column(Integer, ForeignKey("users.id"))
    created_at = Column(DateTime, default=datetime.utcnow)
    updated_at = Column(DateTime, default=datetime.utcnow, onupdate=datetime.utcnow)
    
    creator = relationship("User", back_populates="scenarios")


class AuditLog(Base):
    __tablename__ = "audit_logs"
    
    id = Column(Integer, primary_key=True, index=True)
    user_id = Column(Integer, ForeignKey("users.id"))
    action = Column(String(50), nullable=False)
    details = Column(Text)
    ip_address = Column(String(45))
    timestamp = Column(DateTime, default=datetime.utcnow)


def get_db():
    """Dependency to get database session."""
    db = SessionLocal()
    try:
        yield db
    finally:
        db.close()


def init_db():
    """Initialize database tables."""
    Base.metadata.create_all(bind=engine)
EOF
```

### Step 2.2: Authentication (auth.py)

```python
cat > auth.py << 'EOF'
"""
Session-based authentication.
Simpler than JWT - uses secure cookies.
"""
from passlib.context import CryptContext
from itsdangerous import URLSafeTimedSerializer
from fastapi import Request, HTTPException, Depends
from functools import wraps
import os

# Secret key for sessions - generate a real one for production
SECRET_KEY = os.environ.get("CEW_SECRET_KEY", "dev-secret-key-change-in-production")

pwd_context = CryptContext(schemes=["bcrypt"], deprecated="auto")
serializer = URLSafeTimedSerializer(SECRET_KEY)


def hash_password(password: str) -> str:
    """Hash a password."""
    return pwd_context.hash(password)


def verify_password(plain_password: str, hashed_password: str) -> bool:
    """Verify password against hash."""
    return pwd_context.verify(plain_password, hashed_password)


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
EOF
```

### Step 2.3: Main Application (main.py)

```python
cat > main.py << 'EOF'
"""
CEW Training Platform - Single-Stack Application
FastAPI + Jinja2 Templates + HTMX + SQLite
"""
from fastapi import FastAPI, Request, Form, Depends, HTTPException
from fastapi.responses import HTMLResponse, RedirectResponse
from fastapi.staticfiles import StaticFiles
from fastapi.templating import Jinja2Templates
from sqlalchemy.orm import Session
import json

from database import get_db, init_db, User, Scenario, AuditLog
from auth import (
    hash_password, verify_password, create_session_token,
    get_current_user, require_auth, require_role
)

# Initialize FastAPI
app = FastAPI(title="CEW Training Platform", version="1.0.0")

# Mount static files and templates
app.mount("/static", StaticFiles(directory="static"), name="static")
templates = Jinja2Templates(directory="templates")


# ============ Startup ============

@app.on_event("startup")
async def startup():
    """Initialize database and create default users on startup."""
    init_db()
    
    # Create default users if they don't exist
    db = next(get_db())
    
    default_users = [
        {"username": "admin", "password": "admin123", "email": "admin@cew.local", 
         "full_name": "System Administrator", "role": "admin"},
        {"username": "instructor", "password": "instructor123", "email": "instructor@cew.local",
         "full_name": "Training Instructor", "role": "instructor"},
        {"username": "trainee", "password": "trainee123", "email": "trainee@cew.local",
         "full_name": "Training Participant", "role": "trainee"},
    ]
    
    for user_data in default_users:
        existing = db.query(User).filter(User.username == user_data["username"]).first()
        if not existing:
            user = User(
                username=user_data["username"],
                email=user_data["email"],
                full_name=user_data["full_name"],
                hashed_password=hash_password(user_data["password"]),
                role=user_data["role"]
            )
            db.add(user)
    
    db.commit()
    db.close()
    print("✓ Database initialized")
    print("✓ Default users created")
    print("✓ CEW Platform ready at http://0.0.0.0:8000")


# ============ Authentication Routes ============

@app.get("/", response_class=HTMLResponse)
async def root(request: Request):
    """Redirect to dashboard or login."""
    user = await get_current_user(request)
    if user:
        return RedirectResponse(url="/dashboard", status_code=302)
    return RedirectResponse(url="/login", status_code=302)


@app.get("/login", response_class=HTMLResponse)
async def login_page(request: Request):
    """Show login page."""
    user = await get_current_user(request)
    if user:
        return RedirectResponse(url="/dashboard", status_code=302)
    return templates.TemplateResponse("login.html", {"request": request})


@app.post("/login")
async def login(
    request: Request,
    username: str = Form(...),
    password: str = Form(...),
    db: Session = Depends(get_db)
):
    """Process login form."""
    user = db.query(User).filter(User.username == username).first()
    
    if not user or not verify_password(password, user.hashed_password):
        return templates.TemplateResponse("login.html", {
            "request": request,
            "error": "Invalid username or password"
        })
    
    if not user.is_active:
        return templates.TemplateResponse("login.html", {
            "request": request,
            "error": "Account is disabled"
        })
    
    # Create session and log
    token = create_session_token(user.id, user.username, user.role)
    
    log = AuditLog(
        user_id=user.id,
        action="login",
        details=f"User {username} logged in",
        ip_address=request.client.host
    )
    db.add(log)
    db.commit()
    
    response = RedirectResponse(url="/dashboard", status_code=302)
    response.set_cookie(
        key="session",
        value=token,
        httponly=True,
        max_age=86400,  # 24 hours
        samesite="lax"
    )
    return response


@app.get("/logout")
async def logout(request: Request, db: Session = Depends(get_db)):
    """Log out user."""
    user = await get_current_user(request)
    if user:
        log = AuditLog(
            user_id=user["user_id"],
            action="logout",
            details=f"User {user['username']} logged out",
            ip_address=request.client.host
        )
        db.add(log)
        db.commit()
    
    response = RedirectResponse(url="/login", status_code=302)
    response.delete_cookie("session")
    return response


# ============ Dashboard ============

@app.get("/dashboard", response_class=HTMLResponse)
async def dashboard(request: Request, db: Session = Depends(get_db)):
    """Main dashboard."""
    user = await get_current_user(request)
    if not user:
        return RedirectResponse(url="/login", status_code=302)
    
    # Get stats
    scenario_count = db.query(Scenario).count()
    active_scenarios = db.query(Scenario).filter(Scenario.status == "active").count()
    user_count = db.query(User).count()
    
    # Recent activity
    recent_logs = db.query(AuditLog).order_by(AuditLog.timestamp.desc()).limit(10).all()
    
    return templates.TemplateResponse("dashboard.html", {
        "request": request,
        "user": user,
        "stats": {
            "total_scenarios": scenario_count,
            "active_scenarios": active_scenarios,
            "total_users": user_count
        },
        "recent_activity": recent_logs
    })


# ============ Scenarios ============

@app.get("/scenarios", response_class=HTMLResponse)
async def scenarios_page(request: Request, db: Session = Depends(get_db)):
    """Scenario management page."""
    user = await get_current_user(request)
    if not user:
        return RedirectResponse(url="/login", status_code=302)
    
    scenarios = db.query(Scenario).order_by(Scenario.updated_at.desc()).all()
    
    return templates.TemplateResponse("scenarios.html", {
        "request": request,
        "user": user,
        "scenarios": scenarios
    })


@app.post("/scenarios/create")
async def create_scenario(
    request: Request,
    name: str = Form(...),
    description: str = Form(""),
    db: Session = Depends(get_db)
):
    """Create new scenario (HTMX endpoint)."""
    user = await require_role(request, ["admin", "instructor"])
    
    scenario = Scenario(
        name=name,
        description=description,
        created_by=user["user_id"],
        topology_json=json.dumps({"nodes": [], "connections": []})
    )
    db.add(scenario)
    db.commit()
    
    # Log action
    log = AuditLog(
        user_id=user["user_id"],
        action="create_scenario",
        details=f"Created scenario: {name}",
        ip_address=request.client.host
    )
    db.add(log)
    db.commit()
    
    # Return updated scenario list (HTMX will swap this in)
    scenarios = db.query(Scenario).order_by(Scenario.updated_at.desc()).all()
    return templates.TemplateResponse("components/scenario_list.html", {
        "request": request,
        "scenarios": scenarios,
        "user": user
    })


@app.delete("/scenarios/{scenario_id}")
async def delete_scenario(
    request: Request,
    scenario_id: int,
    db: Session = Depends(get_db)
):
    """Delete scenario (HTMX endpoint)."""
    user = await require_role(request, ["admin", "instructor"])
    
    scenario = db.query(Scenario).filter(Scenario.id == scenario_id).first()
    if not scenario:
        raise HTTPException(status_code=404, detail="Scenario not found")
    
    db.delete(scenario)
    
    # Log action
    log = AuditLog(
        user_id=user["user_id"],
        action="delete_scenario",
        details=f"Deleted scenario: {scenario.name}",
        ip_address=request.client.host
    )
    db.add(log)
    db.commit()
    
    # Return updated list
    scenarios = db.query(Scenario).order_by(Scenario.updated_at.desc()).all()
    return templates.TemplateResponse("components/scenario_list.html", {
        "request": request,
        "scenarios": scenarios,
        "user": user
    })


@app.post("/scenarios/{scenario_id}/status")
async def update_scenario_status(
    request: Request,
    scenario_id: int,
    status: str = Form(...),
    db: Session = Depends(get_db)
):
    """Update scenario status (HTMX endpoint)."""
    user = await require_role(request, ["admin", "instructor"])
    
    scenario = db.query(Scenario).filter(Scenario.id == scenario_id).first()
    if not scenario:
        raise HTTPException(status_code=404, detail="Scenario not found")
    
    scenario.status = status
    
    log = AuditLog(
        user_id=user["user_id"],
        action="update_scenario",
        details=f"Changed {scenario.name} status to {status}",
        ip_address=request.client.host
    )
    db.add(log)
    db.commit()
    
    scenarios = db.query(Scenario).order_by(Scenario.updated_at.desc()).all()
    return templates.TemplateResponse("components/scenario_list.html", {
        "request": request,
        "scenarios": scenarios,
        "user": user
    })


# ============ User Management (Admin) ============

@app.get("/users", response_class=HTMLResponse)
async def users_page(request: Request, db: Session = Depends(get_db)):
    """User management page (admin only)."""
    user = await get_current_user(request)
    if not user:
        return RedirectResponse(url="/login", status_code=302)
    
    if user["role"] != "admin":
        return RedirectResponse(url="/dashboard", status_code=302)
    
    users = db.query(User).order_by(User.created_at.desc()).all()
    
    return templates.TemplateResponse("users.html", {
        "request": request,
        "user": user,
        "users": users
    })


@app.post("/users/create")
async def create_user(
    request: Request,
    username: str = Form(...),
    email: str = Form(...),
    full_name: str = Form(...),
    password: str = Form(...),
    role: str = Form("trainee"),
    db: Session = Depends(get_db)
):
    """Create new user (admin only, HTMX endpoint)."""
    current_user = await require_role(request, ["admin"])
    
    # Check if username exists
    existing = db.query(User).filter(User.username == username).first()
    if existing:
        return HTMLResponse('<div class="alert error">Username already exists</div>')
    
    user = User(
        username=username,
        email=email,
        full_name=full_name,
        hashed_password=hash_password(password),
        role=role
    )
    db.add(user)
    
    log = AuditLog(
        user_id=current_user["user_id"],
        action="create_user",
        details=f"Created user: {username} ({role})",
        ip_address=request.client.host
    )
    db.add(log)
    db.commit()
    
    users = db.query(User).order_by(User.created_at.desc()).all()
    return templates.TemplateResponse("components/user_list.html", {
        "request": request,
        "users": users
    })


@app.post("/users/{user_id}/toggle")
async def toggle_user_status(
    request: Request,
    user_id: int,
    db: Session = Depends(get_db)
):
    """Toggle user active status (admin only)."""
    current_user = await require_role(request, ["admin"])
    
    user = db.query(User).filter(User.id == user_id).first()
    if not user:
        raise HTTPException(status_code=404, detail="User not found")
    
    user.is_active = not user.is_active
    
    log = AuditLog(
        user_id=current_user["user_id"],
        action="toggle_user",
        details=f"{'Enabled' if user.is_active else 'Disabled'} user: {user.username}",
        ip_address=request.client.host
    )
    db.add(log)
    db.commit()
    
    users = db.query(User).order_by(User.created_at.desc()).all()
    return templates.TemplateResponse("components/user_list.html", {
        "request": request,
        "users": users
    })


# ============ API Health Check ============

@app.get("/health")
async def health_check():
    """Health check endpoint."""
    return {"status": "healthy", "service": "cew-training-platform"}


@app.get("/api/stats")
async def get_stats(request: Request, db: Session = Depends(get_db)):
    """Get platform stats (HTMX polling endpoint)."""
    user = await get_current_user(request)
    if not user:
        raise HTTPException(status_code=401)
    
    return {
        "scenarios": db.query(Scenario).count(),
        "active": db.query(Scenario).filter(Scenario.status == "active").count(),
        "users": db.query(User).count()
    }


# ============ Run Server ============

if __name__ == "__main__":
    import uvicorn
    uvicorn.run(
        "main:app",
        host="0.0.0.0",  # Listen on all interfaces (local network accessible)
        port=8000,
        reload=True
    )
EOF
```

---

## Phase 3: Templates

### Step 3.1: Base Template

```html
cat > templates/base.html << 'EOF'
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>{% block title %}CEW Platform{% endblock %}</title>
    <link rel="stylesheet" href="/static/css/style.css">
    <script src="/static/js/htmx.min.js"></script>
</head>
<body>
    {% if user %}
    <nav class="navbar">
        <div class="nav-brand">
            <span class="logo">⚡</span> CEW Training Platform
        </div>
        <div class="nav-links">
            <a href="/dashboard" class="{% if request.url.path == '/dashboard' %}active{% endif %}">Dashboard</a>
            <a href="/scenarios" class="{% if request.url.path == '/scenarios' %}active{% endif %}">Scenarios</a>
            {% if user.role == 'admin' %}
            <a href="/users" class="{% if request.url.path == '/users' %}active{% endif %}">Users</a>
            {% endif %}
        </div>
        <div class="nav-user">
            <span class="user-info">{{ user.username }} <span class="badge {{ user.role }}">{{ user.role }}</span></span>
            <a href="/logout" class="btn btn-sm">Logout</a>
        </div>
    </nav>
    {% endif %}
    
    <main class="container">
        {% block content %}{% endblock %}
    </main>
    
    <footer class="footer">
        <p>CEW Training Platform v1.0 | For Training Purposes Only</p>
    </footer>
</body>
</html>
EOF
```

### Step 3.2: Login Template

```html
cat > templates/login.html << 'EOF'
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Login - CEW Platform</title>
    <link rel="stylesheet" href="/static/css/style.css">
</head>
<body class="login-body">
    <div class="login-container">
        <div class="login-box">
            <div class="login-header">
                <span class="logo-large">⚡</span>
                <h1>CEW Training Platform</h1>
                <p>Cyber & Electronic Warfare Training</p>
            </div>
            
            {% if error %}
            <div class="alert error">{{ error }}</div>
            {% endif %}
            
            <form method="POST" action="/login" class="login-form">
                <div class="form-group">
                    <label for="username">Username</label>
                    <input type="text" id="username" name="username" required autofocus>
                </div>
                
                <div class="form-group">
                    <label for="password">Password</label>
                    <input type="password" id="password" name="password" required>
                </div>
                
                <button type="submit" class="btn btn-primary btn-block">Login</button>
            </form>
            
            <div class="login-footer">
                <p><strong>Default Accounts:</strong></p>
                <table class="credentials-table">
                    <tr><td>admin</td><td>admin123</td><td><span class="badge admin">Admin</span></td></tr>
                    <tr><td>instructor</td><td>instructor123</td><td><span class="badge instructor">Instructor</span></td></tr>
                    <tr><td>trainee</td><td>trainee123</td><td><span class="badge trainee">Trainee</span></td></tr>
                </table>
            </div>
        </div>
    </div>
</body>
</html>
EOF
```

### Step 3.3: Dashboard Template

```html
cat > templates/dashboard.html << 'EOF'
{% extends "base.html" %}

{% block title %}Dashboard - CEW Platform{% endblock %}

{% block content %}
<div class="page-header">
    <h1>Dashboard</h1>
    <p>Welcome back, {{ user.username }}</p>
</div>

<!-- Stats Cards -->
<div class="stats-grid" hx-get="/api/stats" hx-trigger="every 30s" hx-swap="innerHTML">
    <div class="stat-card">
        <div class="stat-icon">📋</div>
        <div class="stat-info">
            <span class="stat-value">{{ stats.total_scenarios }}</span>
            <span class="stat-label">Total Scenarios</span>
        </div>
    </div>
    
    <div class="stat-card">
        <div class="stat-icon">🟢</div>
        <div class="stat-info">
            <span class="stat-value">{{ stats.active_scenarios }}</span>
            <span class="stat-label">Active Scenarios</span>
        </div>
    </div>
    
    <div class="stat-card">
        <div class="stat-icon">👥</div>
        <div class="stat-info">
            <span class="stat-value">{{ stats.total_users }}</span>
            <span class="stat-label">Total Users</span>
        </div>
    </div>
    
    <div class="stat-card">
        <div class="stat-icon">✅</div>
        <div class="stat-info">
            <span class="stat-value">Online</span>
            <span class="stat-label">System Status</span>
        </div>
    </div>
</div>

<!-- Quick Actions -->
<div class="section">
    <h2>Quick Actions</h2>
    <div class="action-grid">
        <a href="/scenarios" class="action-card">
            <span class="action-icon">📋</span>
            <span class="action-title">Manage Scenarios</span>
            <span class="action-desc">Create, edit, and launch training scenarios</span>
        </a>
        
        {% if user.role in ['admin', 'instructor'] %}
        <a href="/scenarios" class="action-card">
            <span class="action-icon">🚀</span>
            <span class="action-title">Launch Training</span>
            <span class="action-desc">Start a new training session</span>
        </a>
        {% endif %}
        
        {% if user.role == 'admin' %}
        <a href="/users" class="action-card">
            <span class="action-icon">👥</span>
            <span class="action-title">User Management</span>
            <span class="action-desc">Add, edit, and manage user accounts</span>
        </a>
        {% endif %}
        
        <div class="action-card">
            <span class="action-icon">📊</span>
            <span class="action-title">View Reports</span>
            <span class="action-desc">Training progress and analytics</span>
        </div>
    </div>
</div>

<!-- Recent Activity -->
<div class="section">
    <h2>Recent Activity</h2>
    <div class="activity-list">
        {% for log in recent_activity %}
        <div class="activity-item">
            <span class="activity-action">{{ log.action }}</span>
            <span class="activity-details">{{ log.details }}</span>
            <span class="activity-time">{{ log.timestamp.strftime('%Y-%m-%d %H:%M') }}</span>
        </div>
        {% else %}
        <p class="empty-state">No recent activity</p>
        {% endfor %}
    </div>
</div>
{% endblock %}
EOF
```

### Step 3.4: Scenarios Template

```html
cat > templates/scenarios.html << 'EOF'
{% extends "base.html" %}

{% block title %}Scenarios - CEW Platform{% endblock %}

{% block content %}
<div class="page-header">
    <h1>Training Scenarios</h1>
    {% if user.role in ['admin', 'instructor'] %}
    <button class="btn btn-primary" onclick="document.getElementById('create-modal').classList.add('active')">
        + New Scenario
    </button>
    {% endif %}
</div>

<!-- Scenario List -->
<div id="scenario-list">
    {% include "components/scenario_list.html" %}
</div>

<!-- Create Modal -->
{% if user.role in ['admin', 'instructor'] %}
<div id="create-modal" class="modal">
    <div class="modal-content">
        <div class="modal-header">
            <h2>Create New Scenario</h2>
            <button class="modal-close" onclick="document.getElementById('create-modal').classList.remove('active')">&times;</button>
        </div>
        <form hx-post="/scenarios/create" hx-target="#scenario-list" hx-swap="innerHTML"
              hx-on::after-request="document.getElementById('create-modal').classList.remove('active'); this.reset()">
            <div class="form-group">
                <label for="name">Scenario Name</label>
                <input type="text" id="name" name="name" required>
            </div>
            <div class="form-group">
                <label for="description">Description</label>
                <textarea id="description" name="description" rows="3"></textarea>
            </div>
            <div class="modal-actions">
                <button type="button" class="btn" onclick="document.getElementById('create-modal').classList.remove('active')">Cancel</button>
                <button type="submit" class="btn btn-primary">Create Scenario</button>
            </div>
        </form>
    </div>
</div>
{% endif %}
{% endblock %}
EOF
```

### Step 3.5: Scenario List Component

```html
cat > templates/components/scenario_list.html << 'EOF'
<div class="table-container">
    <table class="data-table">
        <thead>
            <tr>
                <th>Name</th>
                <th>Description</th>
                <th>Status</th>
                <th>Created</th>
                {% if user.role in ['admin', 'instructor'] %}
                <th>Actions</th>
                {% endif %}
            </tr>
        </thead>
        <tbody>
            {% for scenario in scenarios %}
            <tr>
                <td><strong>{{ scenario.name }}</strong></td>
                <td>{{ scenario.description or '-' }}</td>
                <td>
                    <span class="status-badge {{ scenario.status }}">{{ scenario.status }}</span>
                </td>
                <td>{{ scenario.created_at.strftime('%Y-%m-%d') }}</td>
                {% if user.role in ['admin', 'instructor'] %}
                <td class="actions">
                    {% if scenario.status == 'draft' %}
                    <form hx-post="/scenarios/{{ scenario.id }}/status" hx-target="#scenario-list" style="display:inline">
                        <input type="hidden" name="status" value="active">
                        <button type="submit" class="btn btn-sm btn-success">Activate</button>
                    </form>
                    {% elif scenario.status == 'active' %}
                    <form hx-post="/scenarios/{{ scenario.id }}/status" hx-target="#scenario-list" style="display:inline">
                        <input type="hidden" name="status" value="archived">
                        <button type="submit" class="btn btn-sm">Archive</button>
                    </form>
                    {% endif %}
                    <button hx-delete="/scenarios/{{ scenario.id }}" hx-target="#scenario-list" 
                            hx-confirm="Delete this scenario?" class="btn btn-sm btn-danger">Delete</button>
                </td>
                {% endif %}
            </tr>
            {% else %}
            <tr>
                <td colspan="5" class="empty-state">No scenarios yet. Create one to get started!</td>
            </tr>
            {% endfor %}
        </tbody>
    </table>
</div>
EOF
```

### Step 3.6: Users Template (Admin)

```html
cat > templates/users.html << 'EOF'
{% extends "base.html" %}

{% block title %}Users - CEW Platform{% endblock %}

{% block content %}
<div class="page-header">
    <h1>User Management</h1>
    <button class="btn btn-primary" onclick="document.getElementById('create-user-modal').classList.add('active')">
        + New User
    </button>
</div>

<!-- User List -->
<div id="user-list">
    {% include "components/user_list.html" %}
</div>

<!-- Create User Modal -->
<div id="create-user-modal" class="modal">
    <div class="modal-content">
        <div class="modal-header">
            <h2>Create New User</h2>
            <button class="modal-close" onclick="document.getElementById('create-user-modal').classList.remove('active')">&times;</button>
        </div>
        <form hx-post="/users/create" hx-target="#user-list" hx-swap="innerHTML"
              hx-on::after-request="document.getElementById('create-user-modal').classList.remove('active'); this.reset()">
            <div class="form-row">
                <div class="form-group">
                    <label for="username">Username</label>
                    <input type="text" id="username" name="username" required>
                </div>
                <div class="form-group">
                    <label for="email">Email</label>
                    <input type="email" id="email" name="email" required>
                </div>
            </div>
            <div class="form-group">
                <label for="full_name">Full Name</label>
                <input type="text" id="full_name" name="full_name" required>
            </div>
            <div class="form-row">
                <div class="form-group">
                    <label for="password">Password</label>
                    <input type="password" id="password" name="password" required>
                </div>
                <div class="form-group">
                    <label for="role">Role</label>
                    <select id="role" name="role">
                        <option value="trainee">Trainee</option>
                        <option value="instructor">Instructor</option>
                        <option value="admin">Admin</option>
                    </select>
                </div>
            </div>
            <div class="modal-actions">
                <button type="button" class="btn" onclick="document.getElementById('create-user-modal').classList.remove('active')">Cancel</button>
                <button type="submit" class="btn btn-primary">Create User</button>
            </div>
        </form>
    </div>
</div>
{% endblock %}
EOF
```

### Step 3.7: User List Component

```html
cat > templates/components/user_list.html << 'EOF'
<div class="table-container">
    <table class="data-table">
        <thead>
            <tr>
                <th>Username</th>
                <th>Full Name</th>
                <th>Email</th>
                <th>Role</th>
                <th>Status</th>
                <th>Actions</th>
            </tr>
        </thead>
        <tbody>
            {% for u in users %}
            <tr>
                <td><strong>{{ u.username }}</strong></td>
                <td>{{ u.full_name }}</td>
                <td>{{ u.email }}</td>
                <td><span class="badge {{ u.role }}">{{ u.role }}</span></td>
                <td>
                    {% if u.is_active %}
                    <span class="status-badge active">Active</span>
                    {% else %}
                    <span class="status-badge inactive">Disabled</span>
                    {% endif %}
                </td>
                <td>
                    <button hx-post="/users/{{ u.id }}/toggle" hx-target="#user-list" 
                            class="btn btn-sm {% if u.is_active %}btn-warning{% else %}btn-success{% endif %}">
                        {% if u.is_active %}Disable{% else %}Enable{% endif %}
                    </button>
                </td>
            </tr>
            {% endfor %}
        </tbody>
    </table>
</div>
EOF
```

---

## Phase 4: Styling

### Step 4.1: CSS Stylesheet

```css
cat > static/css/style.css << 'EOF'
/* ============ Variables ============ */
:root {
    --primary: #3b82f6;
    --primary-dark: #2563eb;
    --success: #22c55e;
    --warning: #f59e0b;
    --danger: #ef4444;
    --gray-50: #f9fafb;
    --gray-100: #f3f4f6;
    --gray-200: #e5e7eb;
    --gray-300: #d1d5db;
    --gray-600: #4b5563;
    --gray-700: #374151;
    --gray-800: #1f2937;
    --gray-900: #111827;
    --radius: 8px;
    --shadow: 0 1px 3px rgba(0,0,0,0.1);
    --shadow-lg: 0 4px 6px rgba(0,0,0,0.1);
}

/* ============ Reset ============ */
*, *::before, *::after {
    box-sizing: border-box;
    margin: 0;
    padding: 0;
}

body {
    font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif;
    background: var(--gray-100);
    color: var(--gray-800);
    line-height: 1.6;
    min-height: 100vh;
}

/* ============ Layout ============ */
.container {
    max-width: 1200px;
    margin: 0 auto;
    padding: 2rem;
}

/* ============ Navbar ============ */
.navbar {
    background: var(--gray-900);
    color: white;
    padding: 0 2rem;
    display: flex;
    align-items: center;
    justify-content: space-between;
    height: 60px;
    position: sticky;
    top: 0;
    z-index: 100;
}

.nav-brand {
    font-size: 1.25rem;
    font-weight: 600;
    display: flex;
    align-items: center;
    gap: 0.5rem;
}

.logo { font-size: 1.5rem; }

.nav-links {
    display: flex;
    gap: 0.5rem;
}

.nav-links a {
    color: var(--gray-300);
    text-decoration: none;
    padding: 0.5rem 1rem;
    border-radius: var(--radius);
    transition: all 0.2s;
}

.nav-links a:hover, .nav-links a.active {
    background: var(--gray-700);
    color: white;
}

.nav-user {
    display: flex;
    align-items: center;
    gap: 1rem;
}

.user-info {
    display: flex;
    align-items: center;
    gap: 0.5rem;
}

/* ============ Buttons ============ */
.btn {
    display: inline-flex;
    align-items: center;
    justify-content: center;
    padding: 0.5rem 1rem;
    border: none;
    border-radius: var(--radius);
    font-size: 0.875rem;
    font-weight: 500;
    cursor: pointer;
    transition: all 0.2s;
    background: var(--gray-200);
    color: var(--gray-700);
    text-decoration: none;
}

.btn:hover { background: var(--gray-300); }
.btn-primary { background: var(--primary); color: white; }
.btn-primary:hover { background: var(--primary-dark); }
.btn-success { background: var(--success); color: white; }
.btn-warning { background: var(--warning); color: white; }
.btn-danger { background: var(--danger); color: white; }
.btn-sm { padding: 0.25rem 0.5rem; font-size: 0.75rem; }
.btn-block { width: 100%; }

/* ============ Badges ============ */
.badge {
    display: inline-block;
    padding: 0.125rem 0.5rem;
    border-radius: 9999px;
    font-size: 0.75rem;
    font-weight: 500;
    text-transform: capitalize;
}

.badge.admin { background: #fef3c7; color: #92400e; }
.badge.instructor { background: #dbeafe; color: #1e40af; }
.badge.trainee { background: #d1fae5; color: #065f46; }

.status-badge {
    display: inline-block;
    padding: 0.25rem 0.75rem;
    border-radius: 9999px;
    font-size: 0.75rem;
    font-weight: 500;
}

.status-badge.draft { background: var(--gray-200); color: var(--gray-600); }
.status-badge.active { background: #d1fae5; color: #065f46; }
.status-badge.archived { background: #fef3c7; color: #92400e; }
.status-badge.inactive { background: #fee2e2; color: #991b1b; }

/* ============ Cards ============ */
.stats-grid {
    display: grid;
    grid-template-columns: repeat(auto-fit, minmax(200px, 1fr));
    gap: 1rem;
    margin-bottom: 2rem;
}

.stat-card {
    background: white;
    padding: 1.5rem;
    border-radius: var(--radius);
    box-shadow: var(--shadow);
    display: flex;
    align-items: center;
    gap: 1rem;
}

.stat-icon { font-size: 2rem; }
.stat-value { font-size: 1.5rem; font-weight: 600; display: block; }
.stat-label { color: var(--gray-600); font-size: 0.875rem; }

.action-grid {
    display: grid;
    grid-template-columns: repeat(auto-fit, minmax(250px, 1fr));
    gap: 1rem;
}

.action-card {
    background: white;
    padding: 1.5rem;
    border-radius: var(--radius);
    box-shadow: var(--shadow);
    text-decoration: none;
    color: inherit;
    transition: all 0.2s;
    display: block;
}

.action-card:hover {
    box-shadow: var(--shadow-lg);
    transform: translateY(-2px);
}

.action-icon { font-size: 2rem; display: block; margin-bottom: 0.5rem; }
.action-title { font-weight: 600; display: block; margin-bottom: 0.25rem; }
.action-desc { color: var(--gray-600); font-size: 0.875rem; }

/* ============ Tables ============ */
.table-container {
    background: white;
    border-radius: var(--radius);
    box-shadow: var(--shadow);
    overflow: hidden;
}

.data-table {
    width: 100%;
    border-collapse: collapse;
}

.data-table th, .data-table td {
    padding: 1rem;
    text-align: left;
    border-bottom: 1px solid var(--gray-200);
}

.data-table th {
    background: var(--gray-50);
    font-weight: 600;
    color: var(--gray-600);
    font-size: 0.875rem;
    text-transform: uppercase;
}

.data-table tr:hover { background: var(--gray-50); }
.data-table .actions { display: flex; gap: 0.5rem; }

/* ============ Forms ============ */
.form-group {
    margin-bottom: 1rem;
}

.form-group label {
    display: block;
    font-weight: 500;
    margin-bottom: 0.5rem;
    color: var(--gray-700);
}

.form-group input, .form-group textarea, .form-group select {
    width: 100%;
    padding: 0.75rem;
    border: 1px solid var(--gray-300);
    border-radius: var(--radius);
    font-size: 1rem;
    transition: border-color 0.2s;
}

.form-group input:focus, .form-group textarea:focus, .form-group select:focus {
    outline: none;
    border-color: var(--primary);
    box-shadow: 0 0 0 3px rgba(59, 130, 246, 0.1);
}

.form-row {
    display: grid;
    grid-template-columns: 1fr 1fr;
    gap: 1rem;
}

/* ============ Modal ============ */
.modal {
    display: none;
    position: fixed;
    top: 0;
    left: 0;
    width: 100%;
    height: 100%;
    background: rgba(0,0,0,0.5);
    z-index: 1000;
    align-items: center;
    justify-content: center;
}

.modal.active { display: flex; }

.modal-content {
    background: white;
    border-radius: var(--radius);
    width: 100%;
    max-width: 500px;
    max-height: 90vh;
    overflow-y: auto;
}

.modal-header {
    display: flex;
    justify-content: space-between;
    align-items: center;
    padding: 1rem 1.5rem;
    border-bottom: 1px solid var(--gray-200);
}

.modal-header h2 { font-size: 1.25rem; }
.modal-close {
    background: none;
    border: none;
    font-size: 1.5rem;
    cursor: pointer;
    color: var(--gray-600);
}

.modal-content form { padding: 1.5rem; }

.modal-actions {
    display: flex;
    gap: 0.5rem;
    justify-content: flex-end;
    margin-top: 1rem;
}

/* ============ Login Page ============ */
.login-body {
    background: linear-gradient(135deg, var(--gray-900), var(--gray-700));
    min-height: 100vh;
    display: flex;
    align-items: center;
    justify-content: center;
}

.login-container { width: 100%; max-width: 400px; padding: 1rem; }

.login-box {
    background: white;
    border-radius: var(--radius);
    box-shadow: var(--shadow-lg);
    overflow: hidden;
}

.login-header {
    text-align: center;
    padding: 2rem;
    background: var(--gray-50);
}

.logo-large { font-size: 3rem; display: block; margin-bottom: 0.5rem; }
.login-header h1 { font-size: 1.5rem; margin-bottom: 0.25rem; }
.login-header p { color: var(--gray-600); }

.login-form { padding: 2rem; }

.login-footer {
    padding: 1rem 2rem 2rem;
    background: var(--gray-50);
    font-size: 0.875rem;
}

.credentials-table {
    width: 100%;
    margin-top: 0.5rem;
    font-size: 0.8rem;
}

.credentials-table td { padding: 0.25rem 0.5rem; }

/* ============ Alerts ============ */
.alert {
    padding: 1rem;
    border-radius: var(--radius);
    margin-bottom: 1rem;
}

.alert.error { background: #fee2e2; color: #991b1b; }
.alert.success { background: #d1fae5; color: #065f46; }

/* ============ Sections ============ */
.section {
    margin-bottom: 2rem;
}

.section h2 {
    margin-bottom: 1rem;
    color: var(--gray-800);
}

.page-header {
    display: flex;
    justify-content: space-between;
    align-items: center;
    margin-bottom: 2rem;
}

.page-header h1 { font-size: 1.75rem; }

/* ============ Activity ============ */
.activity-list {
    background: white;
    border-radius: var(--radius);
    box-shadow: var(--shadow);
}

.activity-item {
    padding: 1rem;
    border-bottom: 1px solid var(--gray-200);
    display: flex;
    gap: 1rem;
    align-items: center;
}

.activity-item:last-child { border-bottom: none; }
.activity-action { font-weight: 500; min-width: 120px; }
.activity-details { flex: 1; color: var(--gray-600); }
.activity-time { color: var(--gray-500); font-size: 0.875rem; }

.empty-state {
    text-align: center;
    padding: 2rem;
    color: var(--gray-500);
}

/* ============ Footer ============ */
.footer {
    text-align: center;
    padding: 1rem;
    color: var(--gray-600);
    font-size: 0.875rem;
    margin-top: 2rem;
}
EOF
```

---

## Phase 5: Running the Application

### Step 5.1: Install Dependencies

```bash
# Create virtual environment
python -m venv venv

# Activate it
# On Linux/Mac:
source venv/bin/activate
# On Windows:
venv\Scripts\activate

# Install dependencies
pip install -r requirements.txt
```

### Step 5.2: Run the Application

```bash
# Run with auto-reload for development
python main.py

# OR use uvicorn directly
uvicorn main:app --host 0.0.0.0 --port 8000 --reload
```

### Step 5.3: Access the Platform

- **From the server:** <http://localhost:8000>
- **From other machines on the network:** <http://YOUR_SERVER_IP:8000>

Find your server's IP:

```bash
# Linux/Mac
ip addr | grep inet
# or
hostname -I

# Windows
ipconfig
```

---

## Default Accounts

| Username | Password | Role |
|----------|----------|------|
| admin | admin123 | Administrator |
| instructor | instructor123 | Instructor |
| trainee | trainee123 | Trainee |

---

## File Summary

| File | Lines | Purpose |
|------|-------|---------|
| main.py | ~250 | All routes, endpoints, application logic |
| auth.py | ~60 | Session authentication |
| database.py | ~60 | SQLite models |
| requirements.txt | 8 | Python dependencies |
| templates/*.html | ~300 | All UI templates |
| static/css/style.css | ~350 | All styling |
| static/js/htmx.min.js | (downloaded) | HTMX library |

**Total: ~1,000 lines of code** vs the original ~3,000+ lines

---

## STOP HERE

---

## What's Different From the Original

| Aspect | Original | Simplified |
|--------|----------|------------|
| **Backend** | FastAPI + PostgreSQL + Redis + Alembic | FastAPI + SQLite |
| **Frontend** | Separate React app | Jinja2 templates (same server) |
| **Interactivity** | React + Axios | HTMX (14KB, no build) |
| **Database** | PostgreSQL in Docker | SQLite file |
| **Auth** | JWT tokens | Session cookies |
| **Deployment** | 4 Docker containers | Single Python process |
| **Dependencies** | ~30+ packages | ~8 packages |
| **Build steps** | npm install, npm build, Docker... | pip install, python main.py |
| **Network** | localhost only by default | 0.0.0.0 (LAN accessible) |

---

## Optional: Docker (Single Container)

If you still want Docker, here's a single-container version:

```dockerfile
cat > Dockerfile << 'EOF'
FROM python:3.11-slim

WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY . .
EXPOSE 8000

CMD ["uvicorn", "main:app", "--host", "0.0.0.0", "--port", "8000"]
EOF
```

```bash
# Build and run
docker build -t cew-platform .
docker run -p 8000:8000 cew-platform
```

---

## Next Steps / Enhancements

1. **Add network topology visualization** - Use vis.js or cytoscape.js
2. **Add real-time updates** - Server-Sent Events (SSE) with HTMX
3. **Add file uploads** - Scenario import/export
4. **Add WebSocket support** - For live collaboration
5. ✅ **Add HTTPS** - ✅ COMPLETED: nginx reverse proxy with SSL termination

All of these can be added to the same single-stack architecture.

## HTTPS Implementation Status: ✅ COMPLETED

The HTTPS enhancement (#5) has been successfully implemented with:

### 🔒 What Was Added

- **nginx reverse proxy configuration** with production-ready SSL settings
- **Self-signed SSL certificate generation** for development
- **FastAPI proxy headers middleware** to handle X-Forwarded-* headers
- **Automated startup scripts** (PowerShell, Batch, Linux) for both nginx and FastAPI
- **Security headers** (HSTS, CSP, X-Frame-Options, etc.)
- **Rate limiting** (10 requests/second per IP)
- **HTTP to HTTPS automatic redirection**
- **WebSocket and Server-Sent Events proxying**

### 📁 Files Created

- `nginx/nginx.conf` - Production-ready reverse proxy configuration
- `ssl/cew-platform.crt` & `ssl/cew-platform.key` - Development SSL certificates  
- `generate-certs-simple.ps1` - PowerShell certificate generation
- `generate-ssl-certificates.bat` - Batch certificate generation
- `start-https.ps1` - PowerShell startup script
- `start-https.bat` - Batch startup script  
- `start-https.sh` - Linux startup script
- `HTTPS_SETUP.md` - Complete installation and setup guide

### 🚀 How to Use HTTPS

1. **Generate certificates:** `.\generate-certs-simple.ps1`
2. **Add to hosts file:** `127.0.0.1 cew-platform.local`
3. **Start platform:** `.\start-https.ps1`
4. **Access securely:** <https://cew-platform.local>

The platform now provides enterprise-grade HTTPS security suitable for production deployment with proper CA certificates.
