from fastapi import FastAPI

app = FastAPI(title="Admin Service")

@app.get("/")
def root():
    return {"service": "admin", "message": "Hello from the Admin service"}

@app.get("/health")
def health():
    return {"status": "healthy", "service": "admin"}

@app.get("/admin/info")
def admin_info():
    return {
        "service": "admin",
        "description": "This endpoint is only for admin operations",
        "version": "1.0.0"
    }
