// ============================================================
// stage environment parameters
// Deploy: az deployment sub create \
//   --location eastus \
//   --template-file ../main.bicep \
//   --parameters stage.bicepparam
// ============================================================
using '../main.bicep'

param location = 'eastus'
param envName = 'stage'

// Networking – 10.2.0.0/16 reserved for stage spoke
param spokeVnetAddressPrefix = '10.2.0.0/16'
param databricksHostSubnetPrefix = '10.2.0.0/24'       // snet-dbw-host-stage
param databricksContainerSubnetPrefix = '10.2.1.0/24'  // snet-dbw-container-stage
param privateEndpointSubnetPrefix = '10.2.2.0/24'      // snet-private-endpoints-stage

// Services (names must be globally unique – update as required)
param storageAccountName = 'stadastage001'
param keyVaultName = 'kv-ada-stage-001'
param sqlServerName = 'sql-ada-stage-001'
param sqlEntraAdminName = 'Platform Engineers'

// Replace with real Entra ID object IDs before deploying
param sqlEntraAdminObjectId = '<platform-engineers-group-object-id>'
param dataEngineersGroupObjectId = '<data-engineers-group-object-id>'
param platformEngineersGroupObjectId = '<platform-engineers-group-object-id>'
