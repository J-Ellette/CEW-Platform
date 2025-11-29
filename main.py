"""
CEW Training Platform - Single-Stack Application
FastAPI + Jinja2 Templates + HTMX + SQLite

UPDATED: Added topology editor and simulated terminal
"""
from fastapi import FastAPI, Request, Form, Depends, HTTPException
from fastapi.responses import HTMLResponse, RedirectResponse
from fastapi.staticfiles import StaticFiles
from fastapi.templating import Jinja2Templates
from fastapi.middleware.trustedhost import TrustedHostMiddleware
from starlette.middleware.base import BaseHTTPMiddleware
from sqlalchemy.orm import Session
import json

from database import get_db, init_db, User, Scenario, AuditLog
from auth import (
    hash_password, verify_password, create_session_token,
    get_current_user, require_auth, require_role
)
from simulated_terminal import SimulatedTerminal


class ProxyHeadersMiddleware(BaseHTTPMiddleware):
    """
    Middleware to handle proxy headers from nginx reverse proxy
    """
    async def dispatch(self, request: Request, call_next):
        # Handle X-Forwarded-For header for real client IP
        forwarded_for = request.headers.get("X-Forwarded-For")
        if forwarded_for:
            # Take the first IP (client IP) if there are multiple
            client_ip = forwarded_for.split(",")[0].strip()
            # Store in request state for access in routes
            request.state.client_ip = client_ip
        
        # Handle X-Forwarded-Proto for HTTPS detection
        forwarded_proto = request.headers.get("X-Forwarded-Proto")
        if forwarded_proto:
            request.state.forwarded_proto = forwarded_proto
        
        # Handle X-Forwarded-Host for original host
        forwarded_host = request.headers.get("X-Forwarded-Host")
        if forwarded_host:
            request.state.forwarded_host = forwarded_host
        
        response = await call_next(request)
        return response


# Initialize FastAPI
app = FastAPI(title="CEW Training Platform", version="1.0.0")

# Add proxy headers middleware (should be first)
app.add_middleware(ProxyHeadersMiddleware)

# Add trusted host middleware for security
app.add_middleware(
    TrustedHostMiddleware,
    allowed_hosts=["localhost", "127.0.0.1", "cew-platform.local", "*.cew-platform.local"]
)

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
    
    # Create sample scenario if none exist
    if db.query(Scenario).count() == 0:
        sample_topology = {
            "nodes": [
                {"id": "attacker", "label": "Attacker (Kali)", "type": "attacker", "ip": "10.0.0.100", "x": 100, "y": 200},
                {"id": "router", "label": "Gateway Router", "type": "router", "ip": "192.168.1.1", "x": 300, "y": 200},
                {"id": "webserver", "label": "Web Server", "type": "server", "ip": "192.168.1.10", "x": 500, "y": 100, "services": ["ssh", "http", "https"]},
                {"id": "database", "label": "Database Server", "type": "database", "ip": "192.168.1.20", "x": 500, "y": 300, "services": ["ssh", "mysql"]},
            ],
            "connections": [
                {"from": "attacker", "to": "router"},
                {"from": "router", "to": "webserver"},
                {"from": "router", "to": "database"},
                {"from": "webserver", "to": "database"}
            ]
        }
        
        sample_scenario = Scenario(
            name="Network Penetration Training",
            description="Practice network reconnaissance and web application testing against a simulated corporate network.",
            topology_json=json.dumps(sample_topology),
            status="active",
            created_by=1
        )
        db.add(sample_scenario)
    
    db.commit()
    db.close()
    print("✓ Database initialized")
    print("✓ Default users created")
    print("✓ Sample scenario created")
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
    
    # Default empty topology
    default_topology = {
        "nodes": [
            {"id": "attacker", "label": "Attacker", "type": "attacker", "ip": "10.0.0.100", "x": 100, "y": 200}
        ],
        "connections": []
    }
    
    scenario = Scenario(
        name=name,
        description=description,
        created_by=user["user_id"],
        topology_json=json.dumps(default_topology)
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


# ============ Topology Editor ============

@app.get("/scenarios/{scenario_id}/edit", response_class=HTMLResponse)
async def edit_scenario(request: Request, scenario_id: int, db: Session = Depends(get_db)):
    """Topology editor page."""
    user = await get_current_user(request)
    if not user:
        return RedirectResponse(url="/login", status_code=302)
    
    scenario = db.query(Scenario).filter(Scenario.id == scenario_id).first()
    if not scenario:
        raise HTTPException(status_code=404, detail="Scenario not found")
    
    # Parse topology
    topology = json.loads(scenario.topology_json) if scenario.topology_json else {"nodes": [], "connections": []}
    
    return templates.TemplateResponse("scenario_editor.html", {
        "request": request,
        "user": user,
        "scenario": scenario,
        "topology": topology,
        "topology_json": json.dumps(topology)
    })


@app.post("/scenarios/{scenario_id}/topology")
async def save_topology(
    request: Request,
    scenario_id: int,
    topology: str = Form(...),
    db: Session = Depends(get_db)
):
    """Save topology data (HTMX endpoint)."""
    user = await require_role(request, ["admin", "instructor"])
    
    scenario = db.query(Scenario).filter(Scenario.id == scenario_id).first()
    if not scenario:
        raise HTTPException(status_code=404, detail="Scenario not found")
    
    # Validate JSON
    try:
        json.loads(topology)
    except json.JSONDecodeError:
        return HTMLResponse('<div class="alert error">Invalid topology data</div>')
    
    scenario.topology_json = topology
    
    log = AuditLog(
        user_id=user["user_id"],
        action="update_topology",
        details=f"Updated topology for: {scenario.name}",
        ip_address=request.client.host
    )
    db.add(log)
    db.commit()
    
    return HTMLResponse('<div class="alert success">Topology saved successfully!</div>')


# ============ Scenario Execution (Terminal) ============

@app.get("/scenarios/{scenario_id}/run", response_class=HTMLResponse)
async def run_scenario(request: Request, scenario_id: int, db: Session = Depends(get_db)):
    """Interactive scenario execution view with terminal."""
    user = await get_current_user(request)
    if not user:
        return RedirectResponse(url="/login", status_code=302)
    
    scenario = db.query(Scenario).filter(Scenario.id == scenario_id).first()
    if not scenario:
        raise HTTPException(status_code=404, detail="Scenario not found")
    
    # Parse topology
    topology = json.loads(scenario.topology_json) if scenario.topology_json else {"nodes": [], "connections": []}
    
    # Log scenario start
    log = AuditLog(
        user_id=user["user_id"],
        action="start_scenario",
        details=f"Started scenario: {scenario.name}",
        ip_address=request.client.host
    )
    db.add(log)
    db.commit()
    
    return templates.TemplateResponse("scenario_run.html", {
        "request": request,
        "user": user,
        "scenario": scenario,
        "topology": topology,
        "topology_json": json.dumps(topology)
    })


@app.post("/scenarios/{scenario_id}/terminal")
async def terminal_command(
    request: Request,
    scenario_id: int,
    command: str = Form(...),
    db: Session = Depends(get_db)
):
    """Process terminal command in scenario (HTMX endpoint)."""
    user = await get_current_user(request)
    if not user:
        raise HTTPException(status_code=401, detail="Not authenticated")
    
    scenario = db.query(Scenario).filter(Scenario.id == scenario_id).first()
    if not scenario:
        raise HTTPException(status_code=404, detail="Scenario not found")
    
    # Log the command
    log = AuditLog(
        user_id=user["user_id"],
        action="terminal_command",
        details=f"[{scenario.name}] $ {command}",
        ip_address=request.client.host
    )
    db.add(log)
    db.commit()
    
    # Get scenario context
    topology = json.loads(scenario.topology_json) if scenario.topology_json else {"nodes": [], "connections": []}
    
    # Execute simulated command
    terminal = SimulatedTerminal(topology)
    output = terminal.execute(command)
    
    # Handle special commands
    if output == "__CLEAR__":
        return HTMLResponse('')
    
    # Return formatted output
    return templates.TemplateResponse("components/terminal_output.html", {
        "request": request,
        "command": command,
        "output": output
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


# ============ API Endpoints ============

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