# Simple Admin/Customer App on Azure Container Apps + APIM

Two minimal FastAPI apps, each a separate container, deployed as separate
Azure Container Apps, exposed publicly through a single Azure API Management
(APIM) instance.

```
Client → APIM (public)
           ├── /admin/*    → admin-app (Container App, internal ingress)
           └── /customer/* → customer-app (Container App, internal ingress)
```

## Folder structure

```
simple-aca-apim/
├── admin-app/
│   ├── main.py
│   ├── requirements.txt
│   └── Dockerfile
├── customer-app/
│   ├── main.py
│   ├── requirements.txt
│   └── Dockerfile
├── infra/
│   └── deploy.sh
├── docker-compose.yml
└── README.md
```

## Step 0 — Test locally first (optional but recommended)

```bash
cd simple-aca-apim
docker compose up --build
```

Then check:
- `http://localhost:8001/health` → admin app
- `http://localhost:8002/health` → customer app

## Step 1 — Prerequisites

- Azure subscription with rights to create resource groups, ACR, Container
  Apps, and APIM
- Azure CLI installed and logged in: `az login`
- Docker installed (only needed for local testing; `az acr build` builds
  remotely so you don't strictly need Docker for the Azure deployment)

## Step 2 — Edit config values

Open `infra/deploy.sh` and adjust:
- `RESOURCE_GROUP`, `LOCATION`
- `APIM_PUBLISHER_EMAIL`, `APIM_PUBLISHER_NAME`
- `APIM_SKU` — `Developer` is cheapest (no SLA, ~45 min to provision).
  For production use `Basic`/`Standard`/`Premium`.

## Step 3 — Run the deployment script

```bash
cd infra
chmod +x deploy.sh
./deploy.sh
```

This script does everything end-to-end:

1. Creates a resource group
2. Creates an Azure Container Registry (ACR)
3. Builds both Docker images directly in ACR (`az acr build` — no local
   Docker required)
4. Creates a Container Apps Environment
5. Deploys `admin-app` as a Container App with **internal-only** ingress
   (not publicly reachable — only APIM can reach it inside the environment)
6. Deploys `customer-app` the same way
7. Creates the APIM instance (this is the slowest step, ~30-45 min)
8. Registers an API in APIM for `/admin` pointing at the admin Container App
9. Registers an API in APIM for `/customer` pointing at the customer
   Container App
10. Adds wildcard operations so any sub-path (e.g. `/admin/info`) passes
    through, not just the root

> Note: step 5/6 use `--ingress internal`, meaning the container apps are
> only reachable from inside the Container Apps environment. APIM reaches
> them over the environment's internal network. If you want to test the
> container apps directly during setup, temporarily switch to
> `--ingress external`, confirm they work, then switch back to `internal`
> for the real deployment.

## Step 4 — Test through APIM

Once APIM finishes provisioning:

```bash
curl https://<your-apim-name>.azure-api.net/admin/health
curl https://<your-apim-name>.azure-api.net/customer/health
curl https://<your-apim-name>.azure-api.net/admin/admin/info
curl https://<your-apim-name>.azure-api.net/customer/customer/info
```

## Step 5 — (Optional) Lock down APIM with a subscription key

By default `az apim api create` creates APIs that still require an APIM
subscription key unless you disable it. To require a key (recommended for
anything beyond a demo):

```bash
az apim api update \
  --resource-group $RESOURCE_GROUP \
  --service-name $APIM_NAME \
  --api-id admin-api \
  --subscription-required true
```

Then pass the key as a header: `Ocp-Apim-Subscription-Key: <key>`

## Cleaning up (avoid ongoing charges)

```bash
az group delete --name rg-simple-aca-demo --yes --no-wait
```

## Notes on "simple by design"

- No database — both apps are stateless, just to prove the routing works.
- No auth beyond APIM subscription keys — add Azure AD/OAuth via APIM
  policies later if needed.
- No Terraform — plain `az cli` so every step is visible and easy to modify.
  Once this works, wrap the same steps in Terraform if you want IaC.
- Single-replica container apps — bump `--min-replicas`/`--max-replicas`
  once you're ready to scale.
