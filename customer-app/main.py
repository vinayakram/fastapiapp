from fastapi import FastAPI

app = FastAPI(title="Customer Service")

@app.get("/")
def root():
    return {"service": "customer", "message": "Hello from the Customer service"}

@app.get("/health")
def health():
    return {"status": "healthy", "service": "customer"}

@app.get("/customer/info")
def customer_info():
    return {
        "service": "customer",
        "description": "This endpoint is only for customer operations",
        "version": "1.0.0"
    }
