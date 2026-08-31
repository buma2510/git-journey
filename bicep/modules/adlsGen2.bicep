// ============================================================
// ADLS Gen2 Storage Account Module
// Creates a storage account with hierarchical namespace enabled
// (ADLS Gen2) and a default data container.
// Network access is restricted to private endpoints only.
// ============================================================

@description('Azure region.')
param location string

@description('Short environment name, e.g. dev | stage | prod.')
param envName string

@description('Storage account name must be globally unique, 3-24 lowercase alphanumeric.')
param storageAccountName string

@description('Name of the default ADLS Gen2 container / file system.')
param containerName string = 'data'

@description('Tags to apply to the storage account.')
param tags object = {}

@description('Object ID of the Entra ID group that should have Storage Blob Data Contributor rights.')
param dataEngineersGroupObjectId string

@description('Object ID of the Entra ID group that should have Storage Blob Data Reader rights.')
param platformEngineersGroupObjectId string

// ---------------------------------------------------------------------------
// Storage Account
// ---------------------------------------------------------------------------
resource storageAccount 'Microsoft.Storage/storageAccounts@2023-01-01' = {
  name: storageAccountName
  location: location
  tags: tags
  kind: 'StorageV2'
  sku: {
    name: 'Standard_LRS'
  }
  properties: {
    isHnsEnabled: true           // Hierarchical namespace = ADLS Gen2
    minimumTlsVersion: 'TLS1_2'
    supportsHttpsTrafficOnly: true
    allowBlobPublicAccess: false
    networkAcls: {
      bypass: 'AzureServices'
      defaultAction: 'Deny'     // All traffic via private endpoint only
      ipRules: []
      virtualNetworkRules: []
    }
    encryption: {
      services: {
        blob: { enabled: true }
        file: { enabled: true }
      }
      keySource: 'Microsoft.Storage'
    }
  }
}

// Default container (file system)
resource blobService 'Microsoft.Storage/storageAccounts/blobServices@2023-01-01' = {
  name: 'default'
  parent: storageAccount
}

resource dataContainer 'Microsoft.Storage/storageAccounts/blobServices/containers@2023-01-01' = {
  name: containerName
  parent: blobService
  properties: {
    publicAccess: 'None'
  }
}

// ---------------------------------------------------------------------------
// RBAC – Entra ID groups
// ---------------------------------------------------------------------------
// Storage Blob Data Contributor – data engineers can read & write
var storageBlobDataContributorRoleId = 'ba92f5b4-2d11-453d-a403-e96b0029c9fe'
resource dataEngContributorAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(storageAccount.id, dataEngineersGroupObjectId, storageBlobDataContributorRoleId)
  scope: storageAccount
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', storageBlobDataContributorRoleId)
    principalId: dataEngineersGroupObjectId
    principalType: 'Group'
  }
}

// Storage Blob Data Reader – platform engineers have read-only access
var storageBlobDataReaderRoleId = '2a2b9908-6ea1-4ae2-8e65-a410df84e7d1'
resource platformEngReaderAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(storageAccount.id, platformEngineersGroupObjectId, storageBlobDataReaderRoleId)
  scope: storageAccount
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', storageBlobDataReaderRoleId)
    principalId: platformEngineersGroupObjectId
    principalType: 'Group'
  }
}

// ---------------------------------------------------------------------------
// Outputs
// ---------------------------------------------------------------------------
output storageAccountId string = storageAccount.id
output storageAccountName string = storageAccount.name
output dfsEndpoint string = storageAccount.properties.primaryEndpoints.dfs
output blobEndpoint string = storageAccount.properties.primaryEndpoints.blob
