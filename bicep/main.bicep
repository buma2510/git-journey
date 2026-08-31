// ============================================================
// Main Orchestration Template
//
// Deployment topology
// ───────────────────
//   Subscription
//   ├── rg-hub               – Hub VNet + centralised private DNS zones
//   ├── rg-databricks-dev    – Dev spoke + Databricks workspace + services
//   ├── rg-databricks-stage  – Stage spoke + Databricks workspace + services
//   └── rg-databricks-prod   – Prod spoke + Databricks workspace + services
//
// How to deploy
// ─────────────
//   az deployment sub create \
//     --location eastus \
//     --template-file main.bicep \
//     --parameters @environments/dev.bicepparam
// ============================================================

targetScope = 'subscription'

// ---------------------------------------------------------------------------
// Shared parameters
// ---------------------------------------------------------------------------
@description('Azure region for all resources.')
param location string

@description('Short environment name: dev | stage | prod.')
@allowed(['dev', 'stage', 'prod'])
param envName string

@description('Tags applied to every resource.')
param tags object = {
  environment: envName
  project: 'databricks-platform'
  managedBy: 'bicep'
}

// ---------------------------------------------------------------------------
// Networking parameters
// ---------------------------------------------------------------------------
@description('Hub VNet address prefix.')
param hubVnetAddressPrefix string = '10.0.0.0/16'

@description('Hub shared-services subnet prefix.')
param hubSharedSubnetPrefix string = '10.0.0.0/24'

@description('Spoke VNet address prefix for the selected environment.')
param spokeVnetAddressPrefix string

@description('Databricks host-subnet prefix inside the spoke.')
param databricksHostSubnetPrefix string

@description('Databricks container-subnet prefix inside the spoke.')
param databricksContainerSubnetPrefix string

@description('Private-endpoint subnet prefix inside the spoke.')
param privateEndpointSubnetPrefix string

// ---------------------------------------------------------------------------
// Service parameters
// ---------------------------------------------------------------------------
@description('Globally unique storage account name.')
param storageAccountName string

@description('Globally unique Key Vault name.')
param keyVaultName string

@description('Globally unique SQL logical server name.')
param sqlServerName string

@description('Entra ID admin display name for SQL.')
param sqlEntraAdminName string

@description('Entra ID admin object ID (user or group) for SQL.')
param sqlEntraAdminObjectId string

// ---------------------------------------------------------------------------
// Identity parameters
// ---------------------------------------------------------------------------
@description('Object ID of the Entra ID "Data Engineers" group.')
param dataEngineersGroupObjectId string

@description('Object ID of the Entra ID "Platform Engineers" group.')
param platformEngineersGroupObjectId string

// ---------------------------------------------------------------------------
// Resource groups
// ---------------------------------------------------------------------------
resource rgHub 'Microsoft.Resources/resourceGroups@2023-07-01' = {
  name: 'rg-hub'
  location: location
  tags: tags
}

resource rgSpoke 'Microsoft.Resources/resourceGroups@2023-07-01' = {
  name: 'rg-databricks-${envName}'
  location: location
  tags: tags
}

resource rgDatabricksManaged 'Microsoft.Resources/resourceGroups@2023-07-01' = {
  name: 'rg-dbw-managed-${envName}'
  location: location
  tags: tags
}

// ---------------------------------------------------------------------------
// Hub VNet + private DNS zones
// (deployed first so spoke can reference DNS zone IDs)
// ---------------------------------------------------------------------------
module hub 'modules/hubVnet.bicep' = {
  name: 'hub-vnet'
  scope: rgHub
  params: {
    location: location
    hubVnetAddressPrefix: hubVnetAddressPrefix
    hubSubnetPrefix: hubSharedSubnetPrefix
    tags: tags
    spokeVnetIds: []  // Updated below after spoke is created
  }
}

// ---------------------------------------------------------------------------
// Spoke VNet (Databricks subnets + private-endpoint subnet)
// ---------------------------------------------------------------------------
module spoke 'modules/spokeVnet.bicep' = {
  name: 'spoke-vnet-${envName}'
  scope: rgSpoke
  params: {
    location: location
    envName: envName
    spokeVnetAddressPrefix: spokeVnetAddressPrefix
    databricksHostSubnetPrefix: databricksHostSubnetPrefix
    databricksContainerSubnetPrefix: databricksContainerSubnetPrefix
    privateEndpointSubnetPrefix: privateEndpointSubnetPrefix
    hubVnetId: hub.outputs.hubVnetId
    tags: tags
  }
}

// ---------------------------------------------------------------------------
// Hub → Spoke peering (return direction)
// ---------------------------------------------------------------------------
module hubToSpoke 'modules/hubToSpokePeering.bicep' = {
  name: 'hub-to-spoke-${envName}'
  scope: rgHub
  params: {
    hubVnetName: hub.outputs.hubVnetName
    spokeVnetId: spoke.outputs.spokeVnetId
    spokeLabel: envName
  }
  dependsOn: [spoke]
}

// ---------------------------------------------------------------------------
// Re-deploy hub with spoke VNet IDs so DNS zones get linked to the spoke
// ---------------------------------------------------------------------------
module hubWithDnsLinks 'modules/hubVnet.bicep' = {
  name: 'hub-vnet-dns-links'
  scope: rgHub
  params: {
    location: location
    hubVnetAddressPrefix: hubVnetAddressPrefix
    hubSubnetPrefix: hubSharedSubnetPrefix
    tags: tags
    spokeVnetIds: [spoke.outputs.spokeVnetId]
  }
  dependsOn: [spoke]
}

// ---------------------------------------------------------------------------
// Databricks Workspace (VNet injection)
// ---------------------------------------------------------------------------
module databricks 'modules/databricksWorkspace.bicep' = {
  name: 'databricks-${envName}'
  scope: rgSpoke
  params: {
    location: location
    envName: envName
    hostSubnetId: spoke.outputs.databricksHostSubnetId
    hostSubnetName: 'snet-dbw-host-${envName}'
    containerSubnetId: spoke.outputs.databricksContainerSubnetId
    containerSubnetName: 'snet-dbw-container-${envName}'
    managedResourceGroupName: rgDatabricksManaged.name
    publicNetworkAccess: 'Disabled'
    sku: 'premium'
    tags: tags
  }
}

// ---------------------------------------------------------------------------
// ADLS Gen2
// ---------------------------------------------------------------------------
module adls 'modules/adlsGen2.bicep' = {
  name: 'adls-${envName}'
  scope: rgSpoke
  params: {
    location: location
    envName: envName
    storageAccountName: storageAccountName
    containerName: 'data'
    tags: tags
    dataEngineersGroupObjectId: dataEngineersGroupObjectId
    platformEngineersGroupObjectId: platformEngineersGroupObjectId
  }
}

// ---------------------------------------------------------------------------
// Key Vault
// ---------------------------------------------------------------------------
module kv 'modules/keyVault.bicep' = {
  name: 'kv-${envName}'
  scope: rgSpoke
  params: {
    location: location
    envName: envName
    keyVaultName: keyVaultName
    tags: tags
    dataEngineersGroupObjectId: dataEngineersGroupObjectId
    platformEngineersGroupObjectId: platformEngineersGroupObjectId
  }
}

// ---------------------------------------------------------------------------
// SQL Database
// ---------------------------------------------------------------------------
module sql 'modules/sqlDatabase.bicep' = {
  name: 'sql-${envName}'
  scope: rgSpoke
  params: {
    location: location
    envName: envName
    sqlServerName: sqlServerName
    databaseName: 'sqldb-${envName}'
    entraAdminName: sqlEntraAdminName
    entraAdminObjectId: sqlEntraAdminObjectId
    tags: tags
    dataEngineersGroupObjectId: dataEngineersGroupObjectId
    platformEngineersGroupObjectId: platformEngineersGroupObjectId
  }
}

// ---------------------------------------------------------------------------
// Private Endpoints  (deployed into spoke PE subnet, DNS in hub)
// ---------------------------------------------------------------------------

// ADLS Gen2 – DFS endpoint
module peAdlsDfs 'modules/privateEndpoint.bicep' = {
  name: 'pe-adls-dfs-${envName}'
  scope: rgSpoke
  params: {
    location: location
    privateEndpointName: 'pe-adls-dfs-${envName}'
    serviceResourceId: adls.outputs.storageAccountId
    groupId: 'dfs'
    subnetId: spoke.outputs.privateEndpointSubnetId
    privateDnsZoneId: hubWithDnsLinks.outputs.privateDnsZoneIds['privatelink.dfs.core.windows.net']
    tags: tags
  }
}

// ADLS Gen2 – Blob endpoint
module peAdlsBlob 'modules/privateEndpoint.bicep' = {
  name: 'pe-adls-blob-${envName}'
  scope: rgSpoke
  params: {
    location: location
    privateEndpointName: 'pe-adls-blob-${envName}'
    serviceResourceId: adls.outputs.storageAccountId
    groupId: 'blob'
    subnetId: spoke.outputs.privateEndpointSubnetId
    privateDnsZoneId: hubWithDnsLinks.outputs.privateDnsZoneIds['privatelink.blob.core.windows.net']
    tags: tags
  }
}

// Key Vault
module peKv 'modules/privateEndpoint.bicep' = {
  name: 'pe-kv-${envName}'
  scope: rgSpoke
  params: {
    location: location
    privateEndpointName: 'pe-kv-${envName}'
    serviceResourceId: kv.outputs.keyVaultId
    groupId: 'vault'
    subnetId: spoke.outputs.privateEndpointSubnetId
    privateDnsZoneId: hubWithDnsLinks.outputs.privateDnsZoneIds['privatelink.vaultcore.azure.net']
    tags: tags
  }
}

// SQL Server
module peSql 'modules/privateEndpoint.bicep' = {
  name: 'pe-sql-${envName}'
  scope: rgSpoke
  params: {
    location: location
    privateEndpointName: 'pe-sql-${envName}'
    serviceResourceId: sql.outputs.sqlServerId
    groupId: 'sqlServer'
    subnetId: spoke.outputs.privateEndpointSubnetId
    privateDnsZoneId: hubWithDnsLinks.outputs.privateDnsZoneIds['privatelink.database.windows.net']
    tags: tags
  }
}

// Databricks workspace UI/API
module peDbwUiApi 'modules/privateEndpoint.bicep' = {
  name: 'pe-dbw-ui-api-${envName}'
  scope: rgSpoke
  params: {
    location: location
    privateEndpointName: 'pe-dbw-ui-api-${envName}'
    serviceResourceId: databricks.outputs.workspaceResourceId
    groupId: 'databricks_ui_api'
    subnetId: spoke.outputs.privateEndpointSubnetId
    privateDnsZoneId: hubWithDnsLinks.outputs.privateDnsZoneIds['privatelink.azuredatabricks.net']
    tags: tags
  }
}

// Databricks browser authentication
module peDbwBrowserAuth 'modules/privateEndpoint.bicep' = {
  name: 'pe-dbw-browser-${envName}'
  scope: rgSpoke
  params: {
    location: location
    privateEndpointName: 'pe-dbw-browser-${envName}'
    serviceResourceId: databricks.outputs.workspaceResourceId
    groupId: 'browser_authentication'
    subnetId: spoke.outputs.privateEndpointSubnetId
    privateDnsZoneId: hubWithDnsLinks.outputs.privateDnsZoneIds['privatelink.azuredatabricks.net']
    tags: tags
  }
}

// ---------------------------------------------------------------------------
// Entra ID RBAC on the Databricks workspace
// ---------------------------------------------------------------------------
module rbac 'modules/entraIdRbac.bicep' = {
  name: 'rbac-${envName}'
  scope: rgSpoke
  params: {
    envName: envName
    databricksWorkspaceId: databricks.outputs.workspaceId
    dataEngineersGroupObjectId: dataEngineersGroupObjectId
    platformEngineersGroupObjectId: platformEngineersGroupObjectId
  }
}

// ---------------------------------------------------------------------------
// Outputs
// ---------------------------------------------------------------------------
output hubVnetId string = hub.outputs.hubVnetId
output spokeVnetId string = spoke.outputs.spokeVnetId
output databricksWorkspaceUrl string = databricks.outputs.workspaceUrl
output adlsDfsEndpoint string = adls.outputs.dfsEndpoint
output keyVaultUri string = kv.outputs.keyVaultUri
output sqlServerFqdn string = sql.outputs.sqlServerFqdn
