// ============================================================
// Azure SQL Database Module
// Deploys a logical SQL server and a database.
// Authentication is Entra ID-only (no SQL logins).
// Network access is restricted to private endpoints.
// ============================================================

@description('Azure region.')
param location string

@description('Short environment name, e.g. dev | stage | prod.')
param envName string

@description('SQL logical server name (must be globally unique).')
param sqlServerName string

@description('Database name.')
param databaseName string = 'sqldb-${envName}'

@description('Entra ID admin display name.')
param entraAdminName string

@description('Entra ID admin object ID (user or group).')
param entraAdminObjectId string

@description('Tenant ID for Entra ID admin configuration.')
param tenantId string = tenant().tenantId

@description('Database SKU.')
param databaseSkuName string = 'GP_S_Gen5_2'  // Serverless General Purpose

@description('Tags to apply to SQL resources.')
param tags object = {}

@description('Object ID of the Entra ID group for data engineers (db_datareader + db_datawriter).')
param dataEngineersGroupObjectId string

@description('Object ID of the Entra ID group for platform engineers (db_owner on non-prod / db_datareader on prod).')
param platformEngineersGroupObjectId string

// ---------------------------------------------------------------------------
// SQL Server
// ---------------------------------------------------------------------------
resource sqlServer 'Microsoft.Sql/servers@2023-02-01-preview' = {
  name: sqlServerName
  location: location
  tags: tags
  properties: {
    // Disable SQL authentication – Entra ID only
    administrators: {
      administratorType: 'ActiveDirectory'
      login: entraAdminName
      sid: entraAdminObjectId
      tenantId: tenantId
      azureADOnlyAuthentication: true
    }
    minimalTlsVersion: '1.2'
    publicNetworkAccess: 'Disabled'       // Private endpoint only
    restrictOutboundNetworkAccess: 'Enabled'
  }
}

// Allow Azure services to bypass the firewall (needed for some internal
// Azure integrations; restrict further if not required)
resource allowAzureServices 'Microsoft.Sql/servers/firewallRules@2023-02-01-preview' = {
  name: 'AllowAllWindowsAzureIps'
  parent: sqlServer
  properties: {
    startIpAddress: '0.0.0.0'
    endIpAddress: '0.0.0.0'
  }
}

// ---------------------------------------------------------------------------
// Database
// ---------------------------------------------------------------------------
resource sqlDatabase 'Microsoft.Sql/servers/databases@2023-02-01-preview' = {
  name: databaseName
  location: location
  tags: tags
  parent: sqlServer
  sku: {
    name: databaseSkuName
  }
  properties: {
    collation: 'SQL_Latin1_General_CP1_CI_AS'
    autoPauseDelay: 60       // Auto-pause after 1 hour of inactivity (serverless)
    minCapacity: '0.5'
    requestedBackupStorageRedundancy: 'Local'
  }
}

// ---------------------------------------------------------------------------
// RBAC notes
// Azure SQL DB row-level permissions are granted inside the database via
// T-SQL (CREATE USER FROM EXTERNAL PROVIDER / sp_addrolemember).
// The assignments below grant the Entra ID groups the built-in Azure RBAC
// roles at the server level for control-plane operations (monitoring etc.).
// ---------------------------------------------------------------------------

// SQL DB Contributor – platform engineers can manage the SQL server/db
var sqlDbContributorRoleId = '9b7fa17d-e63e-47b0-bb0a-15c516ac86ec'
resource platformEngSqlContributor 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(sqlServer.id, platformEngineersGroupObjectId, sqlDbContributorRoleId)
  scope: sqlServer
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', sqlDbContributorRoleId)
    principalId: platformEngineersGroupObjectId
    principalType: 'Group'
  }
}

// Reader – data engineers can view the SQL server in the portal
var readerRoleId = 'acdd72a7-3385-48ef-bd42-f606fba81ae7'
resource dataEngSqlReader 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(sqlServer.id, dataEngineersGroupObjectId, readerRoleId)
  scope: sqlServer
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', readerRoleId)
    principalId: dataEngineersGroupObjectId
    principalType: 'Group'
  }
}

// ---------------------------------------------------------------------------
// Outputs
// ---------------------------------------------------------------------------
output sqlServerId string = sqlServer.id
output sqlServerName string = sqlServer.name
output sqlServerFqdn string = sqlServer.properties.fullyQualifiedDomainName
output databaseId string = sqlDatabase.id
output databaseName string = sqlDatabase.name
