// ============================================================
// dev environment parameters
// Deploy: az deployment sub create \
//   --location eastus \
//   --template-file ../main.bicep \
//   --parameters dev.bicepparam
// ============================================================
using '../main.bicep'

param location = 'eastus'
param envName = 'dev'

// Networking – 10.1.0.0/16 reserved for dev spoke
param spokeVnetAddressPrefix = '10.1.0.0/16'
param databricksHostSubnetPrefix = '10.1.0.0/24'       // snet-dbw-host-dev
param databricksContainerSubnetPrefix = '10.1.1.0/24'  // snet-dbw-container-dev
param privateEndpointSubnetPrefix = '10.1.2.0/24'      // snet-private-endpoints-dev

// Services (names must be globally unique – update as required)
param storageAccountName = 'stadadev001'          // max 24 chars, lowercase
param keyVaultName = 'kv-ada-dev-001'
param sqlServerName = 'sql-ada-dev-001'
param sqlEntraAdminName = 'Platform Engineers'

// Replace with real Entra ID object IDs before deploying
param sqlEntraAdminObjectId = '<platform-engineers-group-object-id>'
param dataEngineersGroupObjectId = '<data-engineers-group-object-id>'
param platformEngineersGroupObjectId = '<platform-engineers-group-object-id>'
