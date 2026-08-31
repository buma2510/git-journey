// ============================================================
// prod environment parameters
// Deploy: az deployment sub create \
//   --location eastus \
//   --template-file ../main.bicep \
//   --parameters prod.bicepparam
// ============================================================
using '../main.bicep'

param location = 'eastus'
param envName = 'prod'

// Networking – 10.3.0.0/16 reserved for prod spoke
param spokeVnetAddressPrefix = '10.3.0.0/16'
param databricksHostSubnetPrefix = '10.3.0.0/24'       // snet-dbw-host-prod
param databricksContainerSubnetPrefix = '10.3.1.0/24'  // snet-dbw-container-prod
param privateEndpointSubnetPrefix = '10.3.2.0/24'      // snet-private-endpoints-prod

// Services (names must be globally unique – update as required)
param storageAccountName = 'stadaprod001'
param keyVaultName = 'kv-ada-prod-001'
param sqlServerName = 'sql-ada-prod-001'
param sqlEntraAdminName = 'Platform Engineers'

// Replace with real Entra ID object IDs before deploying
param sqlEntraAdminObjectId = '<platform-engineers-group-object-id>'
param dataEngineersGroupObjectId = '<data-engineers-group-object-id>'
param platformEngineersGroupObjectId = '<platform-engineers-group-object-id>'
