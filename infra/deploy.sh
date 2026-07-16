#!/bin/bash
set -e

# ============================================================
# CONFIG — change these values before running
# ============================================================
RESOURCE_GROUP="rg-simple-aca-demo"
LOCATION="centralindia"
ACR_NAME="acrsimpledemo$RANDOM"          # must be globally unique
ENVIRONMENT_NAME="aca-env-demo"
ADMIN_APP_NAME="admin-app"
CUSTOMER_APP_NAME="customer-app"
APIM_NAME="apim-simple-demo$RANDOM"      # must be globally unique
APIM_PUBLISHER_EMAIL="you@example.com"
APIM_PUBLISHER_NAME="YourCompany"
APIM_SKU="Developer"                     # cheapest usable SKU, ~45 min to provision

echo "=== 1. Resource group ==="
az group create --name $RESOURCE_GROUP --location $LOCATION

echo "=== 2. Azure Container Registry ==="
az acr create --resource-group $RESOURCE_GROUP --name $ACR_NAME --sku Basic --admin-enabled true

echo "=== 3. Build & push both images to ACR ==="
az acr build --registry $ACR_NAME --image admin-app:v1 ../admin-app
az acr build --registry $ACR_NAME --image customer-app:v1 ../customer-app

echo "=== 4. Container Apps environment ==="
az extension add --name containerapp --upgrade
az provider register --namespace Microsoft.App
az provider register --namespace Microsoft.OperationalInsights

az containerapp env create \
  --name $ENVIRONMENT_NAME \
  --resource-group $RESOURCE_GROUP \
  --location $LOCATION

ACR_SERVER=$(az acr show --name $ACR_NAME --query loginServer -o tsv)
ACR_USERNAME=$(az acr credential show --name $ACR_NAME --query username -o tsv)
ACR_PASSWORD=$(az acr credential show --name $ACR_NAME --query "passwords[0].value" -o tsv)

echo "=== 5. Deploy admin container app ==="
az containerapp create \
  --name $ADMIN_APP_NAME \
  --resource-group $RESOURCE_GROUP \
  --environment $ENVIRONMENT_NAME \
  --image $ACR_SERVER/admin-app:v1 \
  --target-port 8000 \
  --ingress internal \
  --registry-server $ACR_SERVER \
  --registry-username $ACR_USERNAME \
  --registry-password $ACR_PASSWORD \
  --min-replicas 1 --max-replicas 1

echo "=== 6. Deploy customer container app ==="
az containerapp create \
  --name $CUSTOMER_APP_NAME \
  --resource-group $RESOURCE_GROUP \
  --environment $ENVIRONMENT_NAME \
  --image $ACR_SERVER/customer-app:v1 \
  --target-port 8000 \
  --ingress internal \
  --registry-server $ACR_SERVER \
  --registry-username $ACR_USERNAME \
  --registry-password $ACR_PASSWORD \
  --min-replicas 1 --max-replicas 1

ADMIN_FQDN=$(az containerapp show --name $ADMIN_APP_NAME --resource-group $RESOURCE_GROUP --query properties.configuration.ingress.fqdn -o tsv)
CUSTOMER_FQDN=$(az containerapp show --name $CUSTOMER_APP_NAME --resource-group $RESOURCE_GROUP --query properties.configuration.ingress.fqdn -o tsv)

echo "Admin FQDN:    $ADMIN_FQDN"
echo "Customer FQDN: $CUSTOMER_FQDN"

echo "=== 7. Create APIM instance (this step takes ~30-45 min) ==="
az apim create \
  --name $APIM_NAME \
  --resource-group $RESOURCE_GROUP \
  --publisher-email $APIM_PUBLISHER_EMAIL \
  --publisher-name "$APIM_PUBLISHER_NAME" \
  --sku-name $APIM_SKU \
  --location $LOCATION

echo "=== 8. Add Admin API to APIM (path: /admin) ==="
az apim api create \
  --resource-group $RESOURCE_GROUP \
  --service-name $APIM_NAME \
  --api-id admin-api \
  --path admin \
  --display-name "Admin API" \
  --service-url "https://$ADMIN_FQDN"

echo "=== 9. Add Customer API to APIM (path: /customer) ==="
az apim api create \
  --resource-group $RESOURCE_GROUP \
  --service-name $APIM_NAME \
  --api-id customer-api \
  --path customer \
  --display-name "Customer API" \
  --service-url "https://$CUSTOMER_FQDN"

echo "=== 10. Add wildcard operations so sub-paths pass through ==="
az apim api operation create \
  --resource-group $RESOURCE_GROUP \
  --service-name $APIM_NAME \
  --api-id admin-api \
  --url-template "/*" \
  --method GET \
  --display-name "Admin passthrough" \
  --operation-id admin-passthrough

az apim api operation create \
  --resource-group $RESOURCE_GROUP \
  --service-name $APIM_NAME \
  --api-id customer-api \
  --url-template "/*" \
  --method GET \
  --display-name "Customer passthrough" \
  --operation-id customer-passthrough

echo "=== DONE ==="
echo "Resource Group: $RESOURCE_GROUP"
echo "ACR:            $ACR_NAME"
echo "APIM:           $APIM_NAME"
echo "Admin app FQDN (internal): $ADMIN_FQDN"
echo "Customer app FQDN (internal): $CUSTOMER_FQDN"
echo ""
echo "Once APIM finishes provisioning, test with:"
echo "  curl https://$APIM_NAME.azure-api.net/admin/health"
echo "  curl https://$APIM_NAME.azure-api.net/customer/health"
